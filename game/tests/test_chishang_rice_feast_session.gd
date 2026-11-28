extends "res://tests/network_egg_basket.gd"
## Three isolated loopback WebSocket clients in Chishang. The host clock moves forward only.
const F=World.CHISHANG_FEAST
const V=World.CHISHANG
const DAY:=1440.0
const NAMES:=["rice-feast-alpha","rice-feast-beta","rice-feast-gamma"]
const HALF:=Vector2(0.5,0.5)
var host:Session
var port:=0
var participants:Dictionary={}
var responses:Dictionary={}

func at(day:int,minute:float)->float:
	return float(day)*DAY+minute

func clock(time:float)->void:
	host.world.state.time=time

func view(client:Session)->Dictionary:
	return client.snapshot.get(F.VIEW_KEY,{})

func member(index:int)->Session:
	var client:=make_session("Feast visitor %d"%index,NAMES[index])
	participants[client]=NAMES[index]
	responses[client]={}
	client.action_completed.connect(func(sequence:int,action:String,result:Dictionary):
		if action==F.ACTION:responses[client][sequence]=result)
	return client

func connect_member(client:Session)->bool:
	if not check(client.join("ws://127.0.0.1:%d"%port,port,"池上客",ROOM)==OK,"Connect a real WebSocket client"):return false
	return check(await wait_for(func():return not view(client).is_empty()),"The client receives its own feast view")

func send(client:Session,extra:String,site:String,near:=true,cell_site:String="")->int:
	var target:Vector2i=V.SITES[site]
	var position:=Vector2(target)+HALF if near else V.ARRIVAL
	var person:Dictionary=host.world.state.players[participants[client]]
	person.x=position.x
	person.y=position.y
	return client.perform(F.ACTION,V.SITES[cell_site if not cell_site.is_empty() else site],extra)

func result(client:Session,sequence:int)->Dictionary:
	if not await wait_for(func():return responses[client].has(sequence)):return {}
	return responses[client][sequence]

func act(client:Session,extra:String,site:String,near:=true,cell_site:String="")->bool:
	await create_timer(0.14).timeout
	return (await result(client,send(client,extra,site,near,cell_site))).get("ok",false)==true

func bag(token:String,item:String)->int:
	return int(host.world.state.players[token].inventory.get(item,0))

func record()->Dictionary:
	return host.world.state.get(F.KEY,{})

func finish(code:int)->void:
	for i in range(sessions.size()-1,-1,-1):
		if not sessions[i].shutting_down:sessions[i].shutdown()
	for suffix:String in ["",".bak",".tmp",".bak.staged",".writer-lock"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("CHISHANG_RICE_FEAST_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

func leaks(client:Session)->bool:
	var packet:=JSON.stringify(client.snapshot)
	var feast:=view(client)
	if client.snapshot.has(F.KEY) or feast.has("cards") or feast.has("claimed") and not feast.claimed is bool:return true
	for token:String in NAMES:
		if packet.contains(token):return true
	return false

func run()->void:
	var file:=World.new()
	file.save_path=path
	file.state.picnic=true
	for token:String in NAMES:
		file.add_player(token,"池上客")
		var player:Dictionary=file.state.players[token]
		player.region=V.REGION
		player.x=V.ARRIVAL.x
		player.y=V.ARRIVAL.y
		for stop:String in ["toucheng",V.REGION]:player.travel_book.visited[stop]=true
	file.state.players[NAMES[0]].inventory.sweet_potato=2
	file.state.players[NAMES[1]].inventory.egg=3
	if not check(file.save(),"Save a room with visitors in Chishang"):return
	var listener:=TCPServer.new()
	if not check(listener.listen(0,"127.0.0.1")==OK,"Get a loopback port"):return
	port=listener.get_local_port()
	listener.stop()
	host=make_session("Feast host","rice-feast-network-host")
	if not check(host.host(port,"池上",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start the dedicated room"):return
	clock(at(40,530.0))
	var a:=member(0)
	var b:=member(1)
	var c:=member(2)
	for visitor:Session in [a,b,c]:
		if not await connect_member(visitor):return
	if not check(a.snapshot.get("region_id")==V.REGION and view(a).get("phase")=="waiting","Clients stand in Chishang before opening"):return
	if not check(not await act(a,"thresh","thresh"),"Threshing before 09:00 is refused"):return
	clock(at(40,610.0))
	if not check(await wait_for(func():return view(a).get("phase")=="open"),"The feast opens"):return
	# Wrong range and wrong site are refused with no state change.
	if not check(not await act(a,"thresh","thresh",false),"A distant player cannot thresh"):return
	if not check(not await act(a,"thresh","thresh",true,"kitchen"),"The wrong cell for the verb is refused"):return
	if not check(record().get("cards",{}).is_empty(),"Refused requests leave no feast record"):return
	if not check(not await act(a,"cook:free","kitchen"),"Cooking before threshing is refused"):return
	if not check(await act(a,"thresh","thresh") and await act(b,"thresh","thresh") and await act(c,"thresh","thresh"),"Everyone threshes once"):return
	if not check(not await act(a,"thresh","thresh"),"A repeat thresh is refused"):return
	if not check(not await act(a,"cook:free","kitchen",false),"A distant player cannot cook"):return
	# Unavailable ingredient: gamma has no egg, and nothing is debited.
	if not check(not await act(c,"cook:egg","kitchen") and bag(NAMES[2],"egg")==0 and view(c).get("dish")=="","A missing egg is refused and the free rice is still open"):return
	if not check(await act(c,"cook:tea","kitchen")==false,"An unknown cook option is refused"):return
	# Gamma stays a visitor and does not cook.
	# Exactly one debit.
	if not check(await act(a,"cook:sweet_potato","kitchen"),"Alpha cooks with a sweet potato"):return
	if not check(bag(NAMES[0],"sweet_potato")==1,"Exactly one sweet potato was spent"):return
	if not check(not await act(a,"cook:sweet_potato","kitchen") and not await act(a,"cook:free","kitchen") and bag(NAMES[0],"sweet_potato")==1,"A second cook neither cooks nor debits"):return
	if not check(await act(b,"cook:egg","kitchen") and bag(NAMES[1],"egg")==2,"Beta's egg was debited exactly once"):return
	if not check(await wait_for(func():return view(a).get("dish")=="sweet_potato_rice" and view(b).get("dish")=="egg_rice"),"Each client sees only its own dish"):return
	# Before the show nobody can watch or claim.
	if not check(not await act(a,"watch","table") and not await act(a,"claim","table"),"Watching and claiming wait for 17:30"):return
	clock(at(40,1060.0))
	if not check(await wait_for(func():return view(a).get("show_open")==true),"The show opens"):return
	if not check(not await act(a,"watch","table",false),"A distant player cannot watch"):return
	if not check(await act(a,"watch","table") and not await act(a,"watch","table"),"Watching works once"):return
	if not check(await act(b,"watch","table"),"Beta watches after cooking"):return
	# Claim is exclusive and happens once.
	var one:=send(a,"claim","table")
	var two:=send(a,"claim","table")
	var first:=await result(a,one)
	var second:=await result(a,two)
	if not check(int(first.get("ok",false)==true)+int(second.get("ok",false)==true)==1,"Two claim requests award one basket"):return
	if not check(bag(NAMES[0],F.REWARD)==1,"Alpha holds exactly one rice basket"):return
	if not check(not await act(a,"claim","table") and bag(NAMES[0],F.REWARD)==1,"A repeat claim does not duplicate"):return
	if not check(await wait_for(func():return view(a).get("claimed")==true),"The claim reaches the client view"):return
	if not check(view(b).get("claimed")==false and bag(NAMES[1],F.REWARD)==0,"Beta's view does not inherit the claim"):return
	# Gamma only watches, with no rice cooked.
	if not check(await act(c,"watch","table"),"A visitor watches without cooking"):return
	if not check(view(c).get("clips")==1 and view(c).get("dish")=="" and not await act(c,"claim","table") and bag(NAMES[2],F.REWARD)==0,"The visitor has the show but cannot claim a basket"):return
	# Snapshots never expose the record or tokens.
	for client:Session in [a,b,c]:
		if not check(not leaks(client),"A snapshot carries no raw feast record or token"):return
	# Durability: saved file, reload, and reconnect.
	if not check(host.world.save(),"Save the finished feast"):return
	var saved:=World.new()
	if not check(saved.load_world(path),"Reload the saved room"):return
	var stored:Dictionary=saved.state.get(F.KEY,{})
	if not check(stored.get("claimed",{}).has(NAMES[0]) and not stored.claimed.has(NAMES[1]) and not stored.claimed.has(NAMES[2]),"The save holds one claim for alpha only"):return
	if not check(int(saved.state.players[NAMES[0]].inventory.get(F.REWARD,0))==1 and int(saved.state.players[NAMES[0]].inventory.get("sweet_potato",0))==1 and int(saved.state.players[NAMES[1]].inventory.get("egg",0))==2,"The save keeps the basket and the exact debits"):return
	var recorded:=F.view(stored,NAMES[0],at(40,1060.0))
	if not check(recorded.get("claimed")==true and recorded.get("dish")=="sweet_potato_rice" and recorded.get("attended")==true,"The reloaded record rebuilds alpha's card"):return
	a.shutdown()
	if not check(await wait_for(func():return host.peers.size()==3),"Host saw alpha disconnect"):return
	var returned:=member(0)
	if not await connect_member(returned):return
	if not check(await wait_for(func():return view(returned).get("claimed")==true and view(returned).get("dish")=="sweet_potato_rice"),"Reconnected alpha sees the claim and dish"):return
	if not check(not await act(returned,"claim","table") and bag(NAMES[0],F.REWARD)==1,"A reconnect cannot claim again"):return
	if not check(not leaks(returned),"The reconnected snapshot is also free of the raw record"):return
	# Annual journal: next year's thresh keeps last year's attended card.
	clock(at(96,610.0))
	if not check(await wait_for(func():return view(returned).get("phase")=="open" and view(returned).get("year")==1),"The next year's feast opens"):return
	if not check(await act(returned,"thresh","thresh"),"Alpha starts the new year's card"):return
	if not check(await wait_for(func():return view(returned).get("history",[]).size()==1),"The previous year enters the personal journal"):return
	var journal:Array=view(returned).get("history",[])
	if not check(int(journal[0].year)==0 and view(returned).get("claimed")==true and view(returned).get("threshed")==true and view(returned).get("attended")==false,"The journal keeps year 0 while year 1 starts fresh"):return
	if not check(not await act(returned,"claim","table") and bag(NAMES[0],F.REWARD)==1,"The lifetime basket is not granted twice"):return
	if not check(view(b).get("history",[]).size()==1 and int(view(b).history[0].year)==0,"Beta's journal shows only beta's own year"):return
	if not check(not leaks(b) and not JSON.stringify(view(b)).contains(NAMES[0]),"Another player's journal does not leak"):return
	if not check(host.world.save() and saved.load_world(path) and saved.state[F.KEY].history[NAMES[0]].size()==1,"The journal survives a reload"):return
	finish(0)
