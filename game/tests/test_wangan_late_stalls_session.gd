extends "res://tests/network_egg_basket.gd"

const Stalls = World.WANGAN_LATE_STALLS
var completions: Dictionary = {}

func view_for(client: Session) -> Dictionary:
	return client.snapshot.get(Stalls.VIEW_KEY,{})

func register(client: Session) -> void:
	completions[client]={}
	client.action_completed.connect(func(sequence:int,action_id:String,result:Dictionary):
		if action_id==Stalls.ACTION:completions[client][sequence]=result)

func request(client: Session, cell:Vector2i, stage:String) -> bool:
	await create_timer(0.14).timeout
	var sequence := client.perform(Stalls.ACTION,cell,stage)
	if not await wait_for(func():return completions[client].has(sequence)):return false
	return completions[client][sequence].ok

func run() -> void:
	path="user://late-stalls-%d.json"%OS.get_process_id()
	var fixture := World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.time=float(Stalls.OPEN_FIRST*1440+Stalls.OPEN_MINUTE+6)
	if not check(fixture.save() and not fixture.state.has(Stalls.KEY),"Open the existing save schema without a festival record"):return
	var socket := TCPServer.new()
	if not check(socket.listen(0,"127.0.0.1")==OK,"Allocate test port"):return
	var port := socket.get_local_port()
	socket.stop()
	var host := make_session("LateStallHost","late-host")
	var first := make_session("LateStallFirst",GROWER)
	var second := make_session("LateStallSecond",FRIEND)
	register(first)
	register(second)
	var address := "ws://127.0.0.1:%d"%port
	if not check(host.host(port,"晚班",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Starts a dedicated WS room"):return
	if not check(first.join(address,port,"小雨",ROOM)==OK and second.join(address,port,"阿夏",ROOM)==OK,"Two clients join"):return
	if not check(await wait_for(func():return not view_for(first).is_empty() and not view_for(second).is_empty()),"Both clients get their own views"):return
	var sites:Dictionary = host.world.wangan_late_stall_sites()
	if not check(sites.size()==3 and sites==first.snapshot.get(Stalls.SITES_KEY) and sites==second.snapshot.get(Stalls.SITES_KEY),"Shared stall locations match"):return
	var cell: Vector2i = sites.repair
	var first_person: Dictionary = host.world.state.players[GROWER]
	first_person.x=cell.x+0.5
	first_person.y=cell.y+0.5
	if not check(not await request(first,cell,"2"),"Reject a skipped step"):return
	if not check(not await request(first,sites.snack,"0"),"Reject a repair submitted at the snack stall"):return
	if not check(await request(first,cell,"0"),"First client repairs one stage"):return
	if not check(await wait_for(func():return int(view_for(first).get("stage",-1))==1),"Initiator gets stage 1"):return
	if not check(view_for(second).stage==0 and not first.snapshot.has(Stalls.KEY) and not second.snapshot.has(Stalls.KEY),"Progress and raw player records stay private"):return
	first.shutdown()
	if not check(await wait_for(func():return host.peers.size()==1),"Client disconnects"):return
	var rejoined := make_session("LateStallRejoined",GROWER)
	register(rejoined)
	if not check(rejoined.join(address,port,"小雨",ROOM)==OK and await wait_for(func():return view_for(rejoined).get("stage",-1)==1),"Reconnect restores the correct step"):return
	for stage in ["1","2"]:
		if not check(await request(rejoined,cell,stage),"Complete step "+stage):return
	if not check(await wait_for(func():return view_for(rejoined).get("stamps",[])==[1]),"Completing first year adds one stamp"):return
	if not check(not await request(rejoined,cell,"2") and view_for(second).stamps.is_empty(),"Reject repeats and do not grant other clients stamps"):return
	var disk := World.new()
	if not check(disk.load_world(path) and Stalls.valid(disk.state.get(Stalls.KEY)),"Reload the committed record"):return
	if not check(Stalls.view(disk.state[Stalls.KEY],GROWER,disk.state.time).stamps==[1],"Reload preserves the annual stamp"):return
	finish(0)
