extends "res://tests/network_egg_basket.gd"
## Three real loopback WebSocket clients. The fixture pre-opens the salt route and
## places two players in Dongshi. The host clock advances across actual event windows.
const E=preload("res://scripts/dongshi_oyster_day.gd")
const Harbor=preload("res://scripts/dongshi_harbor.gd")
const Fixture=preload("res://tests/test_dongshi_harbor_session.gd")
const NAMES:=["oyster-net-alpha","oyster-net-beta","oyster-net-other"]
const HALF:=Vector2(0.5,0.5)
const DAY:=1440.0
var host:Session
var participants:Dictionary={}
var responses:Dictionary={}

func at(day:int,minute:float)->float:
	return float(day)*DAY+minute

func view(client:Session)->Dictionary:
	return client.snapshot.get(E.VIEW_KEY,{})

func clock(time:float)->void:
	host.world.state.time=time

func member(index:int)->Session:
	var client:=make_session("Oyster visitor %d"%index,NAMES[index])
	participants[client]=NAMES[index]
	responses[client]={}
	client.action_completed.connect(func(sequence:int,action:String,result:Dictionary):
		if action==E.ACTION:responses[client][sequence]=result)
	return client

func send(client:Session,verb:String,site:="shed",near:=true,raw:=false)->int:
	var cell:Vector2i=E.SITE_CELLS[site]
	var position:=Vector2(cell)+HALF if near else Harbor.ARRIVAL
	var person:Dictionary=host.world.state.players[participants[client]]
	person.x=position.x
	person.y=position.y
	var payload:=verb if raw else E.request(verb,host.world.dongshi_oyster_view(participants[client]))
	return client.perform(E.ACTION,cell,payload)

func result(client:Session,sequence:int)->Dictionary:
	if not await wait_for(func():return responses[client].has(sequence)):return {}
	return responses[client][sequence]

func act(client:Session,verb:String,site:="shed",near:=true)->bool:
	await create_timer(0.14).timeout
	return (await result(client,send(client,verb,site,near))).get("ok",false)==true

func race(a:Session,b:Session,verb:String,site:="shed")->int:
	await create_timer(0.14).timeout
	var one:=send(a,verb,site)
	var two:=send(b,verb,site)
	return int((await result(a,one)).get("ok",false)==true)+int((await result(b,two)).get("ok",false)==true)

func bag(client:Session)->int:
	return int(host.world.state.players[participants[client]].inventory.get(E.KEEPSAKE,0))

func finish(code:int)->void:
	for i in range(sessions.size()-1,-1,-1):
		if not sessions[i].shutting_down:sessions[i].shutdown()
	for suffix:String in ["",".bak",".tmp",".bak.staged",".writer-lock"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("DONGSHI_OYSTER_DAY_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

func run()->void:
	var file:=World.new()
	file.save_path=path
	file.state.picnic=true
	for token:String in NAMES:file.add_player(token,"東石客")
	Fixture.seed_salt_access(file,NAMES.slice(0,2))
	for token:String in NAMES.slice(0,2):
		var player:Dictionary=file.state.players[token]
		player.region=Harbor.REGION
		player.x=Harbor.ARRIVAL.x
		player.y=Harbor.ARRIVAL.y
		for stop:String in ["beimen",Harbor.REGION]:player.travel_book.visited[stop]=true
	if not check(file.save(),"Save a world without a seasonal record"):return
	host=make_session("Oyster host","dongshi-oyster-network-host")
	var server:=TCPServer.new()
	if not check(server.listen(0,"127.0.0.1")==OK,"Get a loopback port"):return
	var port:=server.get_local_port()
	server.stop()
	if not check(host.host(port,"蚵棚日",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start the dedicated room"):return
	clock(at(E.OPEN_FIRST,530.0))
	var a:=member(0)
	var b:=member(1)
	var other:=member(2)
	for visitor:Session in [a,b,other]:
		if not check(visitor.join("ws://127.0.0.1:%d"%port,port,"東石客",ROOM)==OK,"Connect a real WebSocket client"):return
	if not check(await wait_for(func():return not view(a).is_empty() and not view(b).is_empty() and not other.own_id.is_empty()),"Both visitors see the workshop"):return
	if not check(not await act(a,"prepare"),"Preparing before opening is refused"):return
	clock(at(E.OPEN_FIRST,570.0))
	if not check(await wait_for(func():return view(a).get("phase")=="open" and view(a).get("rain",false)),"Rainy first day still opens the workshop"):return
	if not check(not await act(a,"prepare","shed",false),"The distant player cannot change the workbench"):return
	if not check(await race(a,b,"prepare")==1,"Simultaneous preparation creates one shared string"):return
	if not check(await wait_for(func():return view(b).get("stage")=="threading"),"Both clients see the same workbench"):return
	var pattern:Array=view(a).get("pattern",[])
	if not check(pattern.size()==4 and pattern[3]=="knot","The clue ends with a knot"):return
	if not check(await race(a,b,"put:"+str(pattern[1]))==1,"The same piece can only be placed once"):return
	if not check(await act(b,"put:"+str(pattern[0])) and await act(a,"put:"+str(pattern[2])) and await act(b,"put:"+str(pattern[3])),"Both visitors add pieces to one string"):return
	if not check(not await act(a,"finish"),"A wrong order leaves the string editable"):return
	var delayed:=E.request("undo:0",host.world.dongshi_oyster_view(NAMES[0]))
	if not check(await act(b,"undo:0") and await act(b,"put:"+str(pattern[1])),"Another visitor replaces the first piece with the same material"):return
	await create_timer(0.14).timeout
	var stale:=await result(a,send(a,delayed,"shed",true,true))
	if not check(stale.get("ok")==false and host.world.dongshi_oyster_view(NAMES[0]).slots[0]==pattern[1],"A stale undo cannot take a newly placed piece, even with the same material"):return
	if not check(host.world.save(),"Save the partly completed workshop"):return
	var reopened:=World.new()
	if not check(reopened.load_world(path) and reopened.dongshi_oyster_view(NAMES[0]).get("slots",[])==[pattern[1],pattern[0],pattern[2],pattern[3]],"The threaded pieces survive reopening before a finish"):return
	if not check(await act(a,"undo:0") and await act(b,"undo:1"),"Either visitor can undo a misplaced piece"):return
	if not check(await act(a,"put:"+str(pattern[0])) and await act(b,"put:"+str(pattern[1])),"The visitors correct the order with the clue"):return
	if not check(await race(a,b,"finish")==1,"A simultaneous finish completes one string"):return
	if not check(await act(a,"claim"),"The first contributor claims the keepsake"):return
	if not check(not await act(a,"claim") and bag(a)==1 and bag(b)==0,"A repeat claim leaves both bags unchanged"):return
	if not check(not await act(a,"watch","boat"),"Rain pauses the dock performance only"):return
	if not check(other.snapshot.get("region_id")=="home" and view(other).is_empty(),"A player in another region gets no workshop state"):return
	for visitor:Session in [a,b]:
		var packet:=JSON.stringify(view(visitor))
		if not check(not visitor.snapshot.has(E.KEY) and not packet.contains(NAMES[0]) and not packet.contains(NAMES[1]),"The projected state excludes private identifiers"):return
	clock(at(E.OPEN_LAST,1017.0))
	if not check(await wait_for(func():return view(a).get("phase")=="open" and not view(a).get("rain",true)),"Second afternoon is dry"):return
	if not check(await race(a,b,"watch","boat")==1,"Friends see one shared boat return"):return
	clock(at(E.OPEN_LAST,1022.0))
	if not check(await wait_for(func():return float(view(b).get("boat_progress",-1.0))>0.0),"The boat finishes its return across closing"):return
	clock(at(E.OPEN_LAST,1030.0))
	if not check(await wait_for(func():return float(view(b).get("boat_progress",1.0))<0.0),"Boat animation returns to idle after the trip"):return
	if not check(not await act(a,"prepare"),"New work is rejected after closing"):return
	if not check(await act(b,"claim") and bag(b)==1,"The second contributor can claim after closing"):return
	clock(at(E.REPLAY_FIRST,570.0))
	if not check(await wait_for(func():return view(a).get("phase")=="replay"),"The late visit opens the replay window"):return
	clock(at(56+E.OPEN_LAST,600.0))
	if not check(await wait_for(func():return view(a).get("stage")=="idle" and view(a).get("can_watch",false)),"A visitor can watch next year without a completed string"):return
	if not check(await act(a,"watch","boat"),"The dock outing is independent of handcraft"):return
	if not check(host.world.save(),"Save the shared room"):return
	var restored:=World.new()
	if not check(restored.load_world(path) and int(restored.state.players[NAMES[0]].inventory.get(E.KEEPSAKE,0))==1
		and int(restored.state.players[NAMES[1]].inventory.get(E.KEEPSAKE,0))==1,"Both unique pendants survive reopening the room"):return
	finish(0)
