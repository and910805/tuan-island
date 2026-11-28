extends "res://tests/network_egg_basket.gd"
## Dedicated room, isolated save and two real loopback WebSocket clients in Beimen.
## Fixture (seeded, not played through): picnic room, both players hold the salt letter and stand in Beimen,
## the host clock is set to the open day. Alpha carries sea salt, Beta carries none.
const Event=preload("res://scripts/beimen_tasting.gd")
const Venue=preload("res://scripts/beimen_tasting_venue.gd")
const Fixture=preload("res://tests/test_dongshi_harbor_session.gd")
const ALPHA:="beimen-tasting-alpha"
const BETA:="beimen-tasting-beta"
const DAY:=1440.0
var host:Session
var members:Dictionary={}
var responses:Dictionary={}

func at(day:int,minute:float)->float:
	return float(day)*DAY+minute

func view(client:Session)->Dictionary:
	return client.snapshot.get(Event.VIEW_KEY,{})

func member(node_name:String,token:String)->Session:
	var client:=make_session(node_name,token)
	members[client]=token
	responses[client]={}
	client.action_completed.connect(func(sequence:int,action:String,result:Dictionary):
		if action==Event.ACTION:responses[client][sequence]=result)
	return client

func site_cell(site:String)->Vector2i:
	return Venue.sites(float(host.world.state.time))[site]

## Moves the player beside `stand` (host-authoritative) and sends the verb for `target`.
func act(client:Session,verb:String,site:="craft",stand:="")->bool:
	await create_timer(0.14).timeout
	var cell:Vector2i=site_cell(site)
	var near:Vector2i=site_cell(stand if not stand.is_empty() else site)
	var person:Dictionary=host.world.state.players[members[client]]
	person.x=float(near.x)+0.5
	person.y=float(near.y)+0.5
	var sequence:=client.perform(Event.ACTION,cell,verb)
	if not await wait_for(func():return responses[client].has(sequence)):return false
	return responses[client][sequence].get("ok",false)==true

func stock(token:String,item:String)->int:
	return int(host.world.state.players[token].inventory.get(item,0))

func finish(code:int)->void:
	print("BEIMEN_TASTING_SESSION checks=%d failures=%d"%[checks,code])
	super.finish(code)

func run()->void:
	var file:=World.new()
	file.save_path=path
	file.state.picnic=true
	for token:String in [ALPHA,BETA]:file.add_player(token,"北門客")
	Fixture.seed_salt_access(file,[ALPHA,BETA])
	for token:String in [ALPHA,BETA]:
		var player:Dictionary=file.state.players[token]
		player.region=Event.REGION
		player.travel_book.visited[Event.REGION]=true
		player.inventory.sea_salt=2 if token==ALPHA else 0
	if not check(file.save(),"Save the isolated Beimen fixture"):return
	var server:=TCPServer.new()
	if not check(server.listen(0,"127.0.0.1")==OK,"Allocate a loopback port"):return
	var port:=server.get_local_port()
	server.stop()
	host=make_session("Tasting host","beimen-tasting-host")
	if not check(host.host(port,"試吃桌",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start the dedicated room"):return
	host.world.state.time=at(Event.OPEN_FIRST,700.0)
	var a:=member("Tasting alpha",ALPHA)
	var b:=member("Tasting beta",BETA)
	for client:Session in [a,b]:
		if not check(client.join("ws://127.0.0.1:%d"%port,port,"北門客",ROOM)==OK,"Connect a WebSocket client"):return
	if not check(await wait_for(func():return view(a).get("phase")=="open" and view(b).get("phase")=="open"),"Both clients receive the open Beimen view"):return
	var host_a: Dictionary = a.snapshot.get(World.BEIMEN_TASTING_HOST.ID, {})
	var host_b: Dictionary = b.snapshot.get(World.BEIMEN_TASTING_HOST.ID, {})
	if not check(host_a==host_b and host_a.get("name")=="阿曬" and host_a.get("position") is Vector2,"Both clients see the same public host at the stand"):return
	if not check(view(a).get("available")==true and view(b).get("available")==true and view(a).get("step")=="choose" and view(b).get("step")=="choose","Both eligible players start at their own choose step"):return
	if not check(view(a).get("can_choose_own")==true and view(b).get("can_choose_own")==false,"Own-salt eligibility is per player"):return
	# Rejections: bad site, wrong step, unsupported source, malformed choice.
	if not check(not await act(a,"choose:cracker:own","craft","flag"),"Choosing away from the craft table is rejected"):return
	if not check(view(a).get("step")=="choose" and stock(ALPHA,"sea_salt")==2,"An off-site attempt changes neither step nor salt"):return
	if not check(not await act(a,"shape"),"Shaping before choosing is rejected"):return
	if not check(not await act(b,"choose:cracker:own"),"A player without salt cannot choose own"):return
	if not check(not await act(b,"choose:soup:stall"),"An unknown flavor is rejected"):return
	if not check(view(b).get("step")=="choose","Rejected choices leave Beta at choose"):return
	# Alpha uses its own salt, Beta uses supplied materials.
	if not check(await act(a,"choose:cracker:own"),"Alpha chooses with its own salt"):return
	if not check(await act(b,"choose:rice_ball:stall"),"Beta chooses with supplied salt"):return
	if not check(await wait_for(func():return view(a).get("step")=="shape" and view(b).get("step")=="shape"),"Both clients advance privately to shape"):return
	if not check(view(a).get("flavor")=="cracker" and view(a).get("salt_source")=="own" and view(b).get("flavor")=="rice_ball" and view(b).get("salt_source")=="stall","Each client sees only its own selection"):return
	if not check(stock(ALPHA,"sea_salt")==1 and stock(BETA,"sea_salt")==0,"Only the own-salt chooser pays one salt"):return
	if not check(not await act(a,"choose:cracker:own"),"A repeated choose is rejected"):return
	if not check(not await act(a,"wrap"),"Skipping shape is rejected"):return
	for verb:String in ["shape","wrap"]:
		if not check(await act(a,verb) and await act(b,verb),"Both players complete %s"%verb):return
	if not check(await wait_for(func():return view(a).get("step")=="exchange" and view(b).get("step")=="exchange"),"Both clients reach exchange"):return
	if not check(not await act(a,"exchange","exchange","flag"),"Exchange away from the long table is rejected"):return
	if not check(stock(ALPHA,Venue.TASTING_PACK)==0 and view(a).get("rewarded")==false,"The off-site exchange grants nothing"):return
	if not check(await act(a,"exchange","exchange"),"Alpha exchanges at the long table"):return
	if not check(await wait_for(func():return view(a).get("step")=="done"),"Alpha's client sees done"):return
	if not check(view(b).get("step")=="exchange" and stock(BETA,Venue.TASTING_PACK)==0,"Beta's step and bag are unaffected by Alpha's grant"):return
	if not check(not await act(a,"exchange","exchange") and stock(ALPHA,Venue.TASTING_PACK)==1,"A repeated exchange does not grant a second pack"):return
	if not check(await act(b,"exchange","exchange"),"Beta exchanges independently"):return
	if not check(await wait_for(func():return view(b).get("step")=="done" and view(b).get("rewarded")==true),"Beta's client sees done"):return
	if not check(stock(ALPHA,Venue.TASTING_PACK)==1 and stock(BETA,Venue.TASTING_PACK)==1 and stock(ALPHA,"sea_salt")==1 and stock(BETA,"sea_salt")==0,"Inventories end separate: one pack each, salt only spent by Alpha"):return
	var history_a:Array=view(a).get("history",[])
	var history_b:Array=view(b).get("history",[])
	if not check(history_a.size()==1 and history_b.size()==1 and history_a[0].flavor=="cracker" and history_a[0].salt_source=="own" and history_b[0].flavor=="rice_ball" and history_b[0].salt_source=="stall","Histories are separate and match each player's choices"):return
	if not check(not await act(b,"choose:cracker:stall"),"A finished player cannot restart in the same year"):return
	# Public packets never carry the raw record or tokens.
	for client:Session in [a,b]:
		var text:=JSON.stringify(client.snapshot)
		if not check(not client.snapshot.has(Event.KEY) and not text.contains(ALPHA) and not text.contains(BETA),"Snapshot has no raw Beimen record or player token"):return
		for actor:Variant in client.snapshot.get("players",{}).values():
			if client.snapshot.players.get(client.own_id)==actor:continue
			var packet:String=JSON.stringify(actor)
			if not check(not (actor as Dictionary).has(Event.KEY) and not (actor as Dictionary).has(Event.VIEW_KEY) and not packet.contains("salt_source") and not packet.contains("\"history\"") and not packet.contains("\"actors\""),"Other-actor packets contain no tasting state"):return
	# Persistence keeps the two private records apart.
	if not check(host.world.save(),"Save the finished room"):return
	var restored:=World.new()
	if not check(restored.load_world(path) and Event.valid(restored.state.get(Event.KEY,{})),"Reload a valid tasting record"):return
	var again_a:Dictionary=restored.beimen_tasting_view(ALPHA)
	var again_b:Dictionary=restored.beimen_tasting_view(BETA)
	if not check(again_a.history==history_a and again_b.history==history_b and again_a.flavor=="cracker" and again_b.flavor=="rice_ball","Reload preserves each player's own history"):return
	finish(0)
