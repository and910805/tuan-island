extends "res://tests/network_egg_basket.gd"
## 三義木紋工坊日：三個隔離的 loopback WebSocket 客戶端在三義木雕街。主機時鐘只往前走。
## 驗證：開放與解鎖閘門、精確格子與距離、刀路重試、材料扣除恰好一次、拒絕不推進也不扣、
## 傍晚掛牌、首次窗牌一次、背包滿時不推進、快照不洩漏 raw 紀錄或 token、離開三義不附 view、
## 存檔重載、重連、隔年換師傅不再給獎、窗牌可擺放並拆回。
const F=World.SANYI_DAY
const V=World.SANYI
const DAY:=1440.0
const NAMES:=["wood-grain-alpha","wood-grain-beta","wood-grain-gamma"]
const HALF:=Vector2(0.5,0.5)
const SITE_OF:={"carve":"workshop","stamp":"workshop","hang":"rack"}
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
	var client:=make_session("Wood grain visitor %d"%index,NAMES[index])
	participants[client]=NAMES[index]
	responses[client]={}
	client.action_completed.connect(func(sequence:int,action:String,result:Dictionary):
		if action==F.ACTION:responses[client][sequence]=result)
	return client

func connect_member(client:Session)->bool:
	if not check(client.join("ws://127.0.0.1:%d"%port,port,"木雕客",ROOM)==OK,"Connect a real WebSocket client"):return false
	return check(await wait_for(func():return not view(client).is_empty()),"The client receives its own wood grain view")

## near=true 站在地標旁的可站格（REACH 內）；false 站在站牌（遠）。cell_site 可故意送錯格子。
func send(client:Session,extra:String,near:=true,cell_site:String="")->int:
	var site:String=SITE_OF[extra.get_slice(":",0)]
	var position:=Vector2(V.approach(site))+HALF if near else V.ARRIVAL
	var person:Dictionary=host.world.state.players[participants[client]]
	person.x=position.x
	person.y=position.y
	return client.perform(F.ACTION,V.SITES[cell_site if not cell_site.is_empty() else site],extra)

func result(client:Session,sequence:int)->Dictionary:
	if not await wait_for(func():return responses[client].has(sequence)):return {}
	return responses[client][sequence]

func act(client:Session,extra:String,near:=true,cell_site:String="")->bool:
	await create_timer(0.14).timeout
	return (await result(client,send(client,extra,near,cell_site))).get("ok",false)==true

func bag(token:String,item:String)->int:
	return int(host.world.state.players[token].inventory.get(item,0))

func record()->Dictionary:
	return host.world.state.get(F.KEY,F.fresh())

func plaque(token:String)->Dictionary:
	return record().get("plaques",{}).get(token,{})

func wrong_dir(client:Session)->String:
	var grain:String=view(client).get("clue",{}).get("grain","")
	for d:String in F.DIRS:
		if d!=grain:return d
	return ""

func finish(code:int)->void:
	for i in range(sessions.size()-1,-1,-1):
		if not sessions[i].shutting_down:sessions[i].shutdown()
	for suffix:String in ["",".bak",".tmp",".bak.staged",".writer-lock"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("SANYI_WOOD_GRAIN_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

func leaks(client:Session)->bool:
	var packet:=JSON.stringify(client.snapshot)
	var own:=view(client)
	if client.snapshot.has(F.KEY) or client.snapshot.has(F.PUBLIC_KEY):return true
	if own.has("plaques") or own.get("made",0) is Dictionary or not own.get("history",[]) is Array:return true
	for token:String in NAMES:
		if packet.contains(token):return true
	return false

func run()->void:
	path="user://sanyi-wood-grain-session-%d.json"%OS.get_process_id()
	var file:=World.new()
	file.save_path=path
	file.state.picnic=true
	file.state.board=true
	file.state.chapter_one.shipped=true
	file.state.chapter_one.watered=true
	for token:String in NAMES:
		file.add_player(token,"木雕客")
		var player:Dictionary=file.state.players[token]
		player.region=V.REGION
		player.x=V.ARRIVAL.x
		player.y=V.ARRIVAL.y
		for stop:String in ["toucheng","nanliao",V.REGION]:player.travel_book.visited[stop]=true
	file.state.players[NAMES[0]].inventory.wood=3
	file.state.players[NAMES[1]].inventory.plank=1
	file.state.players[NAMES[2]].inventory.wood=0
	file.state.players[NAMES[2]].inventory.plank=0
	if not check(World.TRANSIT.tea_unlocked(file.state) and file.save(),"Save a room with visitors in Sanyi and the tea unlock"):return
	var listener:=TCPServer.new()
	if not check(listener.listen(0,"127.0.0.1")==OK,"Get a loopback port"):return
	port=listener.get_local_port()
	listener.stop()
	host=make_session("Wood grain host","wood-grain-network-host")
	if not check(host.host(port,"三義",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start the dedicated room"):return
	clock(at(F.MAIN_DAY,540.0))
	var a:=member(0)
	var b:=member(1)
	var c:=member(2)
	for visitor:Session in [a,b,c]:
		if not await connect_member(visitor):return
	if not check(a.snapshot.get("region_id")==V.REGION and view(a).get("phase")=="invite","Clients stand in Sanyi before the workshop opens"):return
	if not check(not await act(a,"carve:"+str(view(a).clue.grain)),"Carving before 10:00 is refused"):return
	clock(at(F.MAIN_DAY,610.0))
	if not check(await wait_for(func():return view(a).get("phase")=="open" and view(a).get("can_carve")==true),"The workshop opens"):return
	# 閘門：沒有野餐就不能動手，也收不到 view；恢復後照常。
	host.world.state.picnic=false
	if not check(await wait_for(func():return view(a).is_empty()),"Without the picnic unlock no wood grain view is attached"):return
	if not check(not await act(a,"carve:"+wrong_dir(a)) and plaque(NAMES[0]).is_empty(),"Without the picnic unlock the action is refused"):return
	host.world.state.picnic=true
	if not check(await wait_for(func():return not view(a).is_empty()),"The view returns with the unlock"):return
	var grain:String=view(a).clue.grain
	# 距離、錯格、未知選項：都拒絕，紀錄不變。
	if not check(not await act(a,"carve:"+grain,false),"A distant player cannot carve"):return
	if not check(not await act(a,"carve:"+grain,true,"rack"),"The wrong cell for carving is refused"):return
	if not check(not await act(a,"hang",true,"workshop"),"Hanging at the bench cell is refused"):return
	var dropped:=a.perform(F.ACTION,V.SITES.workshop,"carve:diagonal")
	var dropped_hang:=a.perform(F.ACTION,V.SITES.rack,"hang:")
	await create_timer(0.4).timeout
	if not check(not responses[a].has(dropped) and not responses[a].has(dropped_hang),"Unknown extras are dropped by the transport allowlist"):return
	if not check(record().get("plaques",{}).is_empty(),"Refused requests leave no wood grain record"):return
	if not check(not await act(a,"stamp:free"),"Stamping before carving is refused"):return
	# 刀路選錯可以無限重試，紀錄不變。
	if not check(not await act(a,"carve:"+wrong_dir(a)) and not await act(a,"carve:"+wrong_dir(a)) and plaque(NAMES[0]).is_empty(),"A wrong cut is a friendly retry with no progress"):return
	for visitor:Session in [a,b,c]:
		if not check(await act(visitor,"carve:"+str(view(visitor).clue.grain)),"Each visitor carves along the visible grain"):return
	if not check(not await act(a,"carve:"+grain),"A repeat carve is refused"):return
	# 材料：gamma 沒有邊料，拒絕且不扣不推進；免費原木色可以單人完成。
	if not check(not await act(c,"stamp:wood") and bag(NAMES[2],"wood")==0 and str(plaque(NAMES[2]).get("stain","x"))=="","A missing scrap is refused without progress"):return
	if not check(not await act(c,"stamp:plank",false) and bag(NAMES[2],"plank")==0,"A distant stamp is refused"):return
	if not check(await act(c,"stamp:free"),"Gamma stamps the free natural colour"):return
	if not check(await act(a,"stamp:wood") and bag(NAMES[0],"wood")==2,"Alpha's scrap is debited exactly once"):return
	if not check(not await act(a,"stamp:wood") and not await act(a,"stamp:free") and bag(NAMES[0],"wood")==2,"A second stamp neither progresses nor debits"):return
	if not check(await act(b,"stamp:plank") and bag(NAMES[1],"plank")==0,"Beta's plank is debited exactly once"):return
	if not check(await wait_for(func():return view(a).get("stain")=="scrap_brown" and view(b).get("stain")=="board_ink" and view(c).get("stain")=="natural"),"Each client sees only its own stain"):return
	# 傍晚前不能掛。
	if not check(not await act(a,"hang"),"Hanging waits for 17:00"):return
	clock(at(F.MAIN_DAY,1030.0))
	if not check(await wait_for(func():return view(a).get("gallery_open")==true and view(a).get("can_hang")==true),"The evening gallery opens"):return
	if not check(not await act(a,"hang",false),"A distant player cannot hang"):return
	# 同時兩個掛牌請求：只成功一次、只給一塊窗牌。
	var one:=send(a,"hang")
	var two:=send(a,"hang")
	var first:=await result(a,one)
	var second:=await result(a,two)
	if not check(int(first.get("ok",false)==true)+int(second.get("ok",false)==true)==1,"Two hang requests hang one plaque"):return
	if not check(bag(NAMES[0],F.REWARD)==1 and int(record().made.get(NAMES[0],0))==1,"Alpha holds exactly one window plaque"):return
	# 背包滿：拒絕，不掛、不推進；整理後再掛就成功。
	var limit:int=World.ITEM_CATALOG.stack_limit(F.REWARD)
	host.world.state.players[NAMES[1]].inventory[F.REWARD]=limit
	if not check(not await act(b,"hang") and not bool(plaque(NAMES[1]).get("hung",true)) and not record().made.has(NAMES[1]) and bag(NAMES[1],F.REWARD)==limit,"A full backpack refuses the first hang without progress"):return
	host.world.state.players[NAMES[1]].inventory[F.REWARD]=0
	if not check(await act(b,"hang") and bag(NAMES[1],F.REWARD)==1,"After tidying up beta hangs and receives the plaque"):return
	if not check(await act(c,"hang") and bag(NAMES[2],F.REWARD)==1,"The free natural plaque hangs on its own"):return
	if not check(not await act(a,"hang") and bag(NAMES[0],F.REWARD)==1,"A repeat hang does not duplicate"):return
	if not check(await wait_for(func():return view(a).get("hung")==true and view(a).get("reward_claimed")==true and int(view(a).get("hung_count",0))==3),"The hang and the anonymous gallery reach the client"):return
	if not check((view(a).get("gallery",[]) as Array).size()==3,"The gallery shows three anonymous plaques"):return
	for client:Session in [a,b,c]:
		if not check(not leaks(client),"A snapshot carries no raw wood grain record or token"):return
	# 存檔、重載。
	if not check(host.world.save(),"Save the finished workshop day"):return
	var saved:=World.new()
	if not check(saved.load_world(path),"Reload the saved room"):return
	var stored:Dictionary=saved.state.get(F.KEY,{})
	if not check(F.valid(stored) and stored.made.size()==3 and stored.plaques[NAMES[0]].hung==true and stored.plaques[NAMES[0]].year is int,"The save holds three normalized hung plaques"):return
	if not check(int(saved.state.players[NAMES[0]].inventory.get(F.REWARD,0))==1 and int(saved.state.players[NAMES[0]].inventory.get("wood",0))==2 and int(saved.state.players[NAMES[1]].inventory.get("plank",0))==0,"The save keeps the plaque and the exact debits"):return
	if not check(place_and_lift(saved),"The window plaque places at home and lifts back"):return
	# 重連。
	a.shutdown()
	if not check(await wait_for(func():return host.peers.size()==3),"Host saw alpha disconnect"):return
	var returned:=member(0)
	if not await connect_member(returned):return
	if not check(await wait_for(func():return view(returned).get("hung")==true and view(returned).get("stain")=="scrap_brown"),"Reconnected alpha sees the hung plaque"):return
	if not check(not await act(returned,"hang") and bag(NAMES[0],F.REWARD)==1,"A reconnect cannot hang again"):return
	if not check(not leaks(returned),"The reconnected snapshot is also free of the raw record"):return
	# 離開三義：不附 own view。
	var gamma_person:Dictionary=host.world.state.players[NAMES[2]]
	gamma_person.x=V.ARRIVAL.x
	gamma_person.y=V.ARRIVAL.y
	await create_timer(0.14).timeout
	c.perform("transit",V.STATION,World.TRANSIT.Nanliao.REGION)
	if not check(await wait_for(func():return c.snapshot.get("region_id")==World.TRANSIT.Nanliao.REGION),"Gamma rides the bus back to Nanliao"):return
	if not check(not c.snapshot.has(F.VIEW_KEY) and not c.snapshot.has(F.PUBLIC_KEY) and not c.snapshot.has(F.KEY),"Away from Sanyi no wood grain view is attached"):return
	var journal:Dictionary=c.snapshot.get(F.JOURNAL_KEY,{})
	if not check(journal.size()==2 and journal.get("made")==1 and journal.get("history",[]).size()==1 and journal.history[0].stain=="natural","The departing client retains only its own natural plaque in the handbook"):return
	await create_timer(0.14).timeout
	var away:=c.perform(F.ACTION,V.SITES.workshop,"carve:horizontal")
	if not check((await result(c,away)).get("ok",true)==false,"Away from Sanyi the workshop refuses actions"):return
	# 隔年：換師傅，終身窗牌不再給。
	clock(at(F.YEAR_DAYS+F.MAIN_DAY,1030.0))
	if not check(await wait_for(func():return view(returned).get("year")==2 and view(returned).get("can_carve")==true),"The next year's workshop opens"):return
	if not check(view(returned).get("teacher")!=String(F.teacher_for_year(1).id),"A different teacher leads the new year"):return
	if not check(await act(returned,"carve:"+str(view(returned).clue.grain)),"Alpha carves the new year's grain"):return
	if not check(await wait_for(func():return (view(returned).get("history",[]) as Array).size()==1),"Last year's plaque enters the personal history"):return
	if not check(await act(returned,"stamp:free") and await act(returned,"hang"),"Alpha hangs the new year's plaque"):return
	if not check(bag(NAMES[0],F.REWARD)==1 and int(record().made[NAMES[0]])==2,"The lifetime window plaque is not granted twice"):return
	if not check(not leaks(returned) and not leaks(b),"Next year's snapshots stay free of the raw record"):return
	if not check(host.world.save() and saved.load_world(path) and saved.state[F.KEY].history[NAMES[0]].size()==1,"The history survives a reload"):return
	finish(0)

func place_and_lift(world:World)->bool:
	world.save_path=""
	var token:String=NAMES[0]
	var player:Dictionary=world.state.players[token]
	player.region=World.REGIONS.HOME
	for offset in 25:
		var tile:=Vector2i(48+offset%5,22+floori(float(offset)/5.0))
		var stand:=Vector2(tile+Vector2i.RIGHT)+HALF
		if not world.can_stand(stand):continue
		player.x=stand.x
		player.y=stand.y
		if not world.act(token,"sanyi-place-%d"%offset,"build",tile,F.REWARD).ok:continue
		if world.state.objects.get(World.key(tile),{}).get("type")!=F.REWARD or int(player.inventory.get(F.REWARD,0))!=0:return false
		return world.act(token,"sanyi-lift","remove",tile,"").ok and int(player.inventory.get(F.REWARD,0))==1
	return false
