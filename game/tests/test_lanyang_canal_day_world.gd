extends "res://tests/network_egg_basket.gd"

const Canal := World.LANYANG_CANAL_DAY
const Venue := World.LANYANG_CANAL_DAY_VENUE
const A := "canal-day-first"
const B := "canal-day-second"

static func unlock_fixture(world: World, actor: String) -> void:
	var life: Dictionary = world.state.lanyang_life
	for cell: Vector2i in World.LANYANG_LIFE.BLOCKAGES:
		life.cleared[World.key(cell)] = true
	life.donations = World.LANYANG_LIFE.REPAIR_COST.duplicate()
	life.repaired = true
	var seen: Array = World.HISTORY_MEMORY.OBSERVATIONS.map(World.key)
	world.state.history_memory = {
		"players":{actor:{"seen":seen,"round":3,"gates":[0,0],"completed":true}},
		"plaque":true,
	}

static func stand(world: World, actor: String, cell: Vector2i) -> void:
	var person: Dictionary = world.state.players[actor]
	person.region = Venue.REGION
	person.x = cell.x + 0.5
	person.y = cell.y + 0.5

func finish(code: int) -> void:
	print("LANYANG_CANAL_DAY_WORLD checks=%d failures=%d" % [checks,code])
	super.finish(code)

func own(client: Session) -> Dictionary:
	return client.snapshot.get(Canal.VIEW_KEY,{})

func step(host: Session, client: Session, actor: String, site: String, extra: String) -> bool:
	var snapshot: Dictionary = host.world.region_snapshot(Venue.REGION)
	var cell := Venue.cell_for(snapshot,site)
	stand(host.world,actor,cell)
	return await action(client,Canal.ACTION,cell,extra)

func run() -> void:
	var world := World.new()
	world.save_path = path
	world.state.time = Canal.OPEN_FIRST * 1440.0 + 1155.0
	for actor: String in [A,B]:
		world.add_player(actor,"圳邊旅人")
		stand(world,actor,Venue.CANDIDATES.board[0])
	if not check(not world.act(A,"locked",Canal.ACTION,Venue.CANDIDATES.gate0[0],"gate:0").get("ok",false),"Water memory is required"):return
	unlock_fixture(world,A)
	if not check(world.save(),"Save a room with the completed history fixture"):return
	var listener := TCPServer.new()
	if not check(listener.listen(0,"127.0.0.1")==OK,"Allocate a local WebSocket port"):return
	var port := listener.get_local_port()
	listener.stop()
	var host := make_session("CanalHost","canal-host")
	if not check(host.host(port,"開水日",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start local WebSocket host"):return
	var a := make_session("CanalFirst",A)
	var b := make_session("CanalSecond",B)
	var url := "ws://127.0.0.1:%d" % port
	if not check(a.join(url,port,"圳邊旅人甲",ROOM)==OK and b.join(url,port,"圳邊旅人乙",ROOM)==OK,"Connect both clients"):return
	if not check(await wait_for(func():return own(a).get("watching",false) and own(b).get("watching",false)),"Both players can watch before opening a gate"):return
	if not check(not await step(host,b,B,"gate1","gate:1"),"Cannot skip the upstream gate"):return
	if not check(not await step(host,a,A,"board","gate:0"),"Cannot open a gate remotely"):return
	if not check(await step(host,a,A,"gate0","gate:0"),"First player opens upstream"):return
	if not check(await step(host,b,B,"gate1","gate:1"),"Second player continues in the middle"):return
	if not check(await step(host,a,A,"gate2","gate:2"),"First player opens the tail gate"):return
	if not check(await wait_for(func():return own(a).get("can_claim",false) and own(b).get("can_claim",false)),"Both contributors are eligible"):return
	if not check(a.snapshot.get(Canal.PUBLIC_KEY,{}).get("next_gate") == 3 and not a.snapshot.has(Canal.KEY) and not JSON.stringify(a.snapshot.get(Canal.PUBLIC_KEY,{})).contains(B),"Public progress stays token-free"):return
	if not check(await step(host,a,A,"board","claim") and await step(host,b,B,"board","claim"),"Each contributor gets a model"):return
	if not check(not await step(host,a,A,"board","claim"),"Duplicate award refused"):return
	if not check(host.world.state.players[A].get("collection_acquired",{}).has(Canal.REWARD),"Earning a model records its collection acquisition"):return
	# Emulate a save from before the festival keepsake catalogue existed.
	host.world.state.players[A].collection_acquired.erase(Canal.REWARD)
	if not check(host.world.save(),"Save awards and time stamps"):return
	var restored := World.new()
	if not check(restored.load_world(path) and Canal.valid(restored.state.get(Canal.KEY,{})),"Reload the completed event"):return
	if not check(restored.state.players[A].collection_acquired.has(Canal.REWARD),"Reload recovers the previously awarded model"):return
	if not check(restored.state.players[A].inventory.get(Canal.REWARD,0) == 1 and restored.state.players[B].inventory.get(Canal.REWARD,0) == 1,"One model each persists"):return
	if not check(place_model(restored),"The model can be placed at home and lifted intact"):return
	host.world.state.time = Canal.REPLAY_FIRST * 1440.0 + 625.0
	if not check(await wait_for(func():return own(a).get("phase") == "replay" and own(b).get("phase") == "replay"),"Clients enter the replay window"):return
	if not check(await step(host,a,A,"gate0","gate:0"),"A player starts a personal replay"):return
	if not check(await wait_for(func():return own(a).get("next_gate") == 1),"The personal route advances"):return
	if not check(own(b).get("next_gate") == 0 and b.snapshot.get(Canal.PUBLIC_KEY,{}).get("next_gate") == 3,"Personal work does not alter other players or the public record"):return
	finish(0)

func place_model(world: World) -> bool:
	var player: Dictionary = world.state.players[A]
	player.region = World.REGIONS.HOME
	world.switch_region(World.REGIONS.HOME)
	for y in range(22,32):
		var cell := Vector2i(50,y)
		if world.blocked(cell) or world.blocked(cell + Vector2i.RIGHT):
			continue
		player.x = cell.x + 1.5
		player.y = cell.y + 0.5
		var result := world.act(A,"canal-build-%d"%y,"build",cell,Canal.REWARD)
		if not result.get("ok",false):continue
		if world.state.objects.get(World.key(cell),{}).get("type") != Canal.REWARD or player.inventory.get(Canal.REWARD,0) != 0:return false
		result = world.act(A,"canal-remove","remove",cell,"")
		return result.get("ok",false) and player.inventory.get(Canal.REWARD,0) == 1
	return false
