extends "res://tests/network_egg_basket.gd"
## 府城七夕祝福小街：三個隔離的 loopback WebSocket 客戶端站在臺南・五條港小街，各自持有自己的鹽田來信。
## 主機時鐘只往前走。驗證：開放前／收攤後拒絕、野餐與「本人」來信閘門、實際地標格（Street.SITES）與距離、
## 傳輸白名單、同時重複請求、首次紀念恰好一次並記入收藏、背包滿時整筆拒絕、不同選擇（紙／茶／空手只看）、
## 每個拒絕都有對應序號的回覆、快照不洩漏 raw 紀錄或 token、離開府城不附 view 但帶著本人手札、
## 存檔重載與正規化／舊存檔省略紀錄／壞紀錄拒絕、重連、隔年歸檔不再給獎、紀念可在家園擺放並拆回。
## 夾具（預先寫入，非實際遊玩）：picnic=true，三人都經 test_dongshi_harbor_session.seed_salt_access 取得來信，
## 直接站在五條港小街下車處。
const F=World.FUCHENG_QIXI
const Street=World.FUCHENG
const CoastFixture:=preload("res://tests/test_dongshi_harbor_session.gd")
const Schema:=preload("res://scripts/save_schema.gd")
const DAY:=1440.0
const MADOU:="madou"
const NAMES:=["qixi-street-alpha","qixi-street-beta","qixi-street-gamma"]
const HALF:=Vector2(0.5,0.5)
var host:Session
var port:=0
var participants:Dictionary={}
var responses:Dictionary={}

func at(day:int,minute:float,year:int=1)->float:
	return float((year-1)*F.YEAR_DAYS+day)*DAY+minute

func clock(time:float)->void:
	host.world.state.time=time

func view(client:Session)->Dictionary:
	return client.snapshot.get(F.VIEW_KEY,{})

func journal(client:Session)->Dictionary:
	return client.snapshot.get(F.JOURNAL_KEY,{})

func member(index:int)->Session:
	var client:=make_session("Qixi visitor %d"%index,NAMES[index])
	participants[client]=NAMES[index]
	responses[client]={}
	client.action_completed.connect(func(sequence:int,action:String,result:Dictionary):
		if action==F.ACTION:responses[client][sequence]=result)
	return client

func connect_member(client:Session)->bool:
	if not check(client.join("ws://127.0.0.1:%d"%port,port,"七夕客",ROOM)==OK,"Connect a real WebSocket client"):return false
	return check(await wait_for(func():return not view(client).is_empty()),"The client receives its own blessing street view")

## near=true 站在該動作地標旁的可站格（REACH 內）；false 站在下車處（遠）。cell_site 可故意送錯地標格。
func send(client:Session,extra:String,near:=true,cell_site:String="")->int:
	var site:String=F.SITES_BY_VERB.get(extra.get_slice(":",0),"paper")
	var position:=Vector2(Street.approach(site))+HALF if near else Street.ARRIVAL
	var person:Dictionary=host.world.state.players[participants[client]]
	person.x=position.x
	person.y=position.y
	return client.perform(F.ACTION,Street.SITES[cell_site if not cell_site.is_empty() else site],extra)

func result(client:Session,sequence:int)->Dictionary:
	if not await wait_for(func():return responses[client].has(sequence)):return {}
	return responses[client][sequence]

func outcome(client:Session,extra:String,near:=true,cell_site:String="")->Dictionary:
	await create_timer(0.14).timeout
	return await result(client,send(client,extra,near,cell_site))

func act(client:Session,extra:String,near:=true,cell_site:String="")->bool:
	return (await outcome(client,extra,near,cell_site)).get("ok",false)==true

## 被拒絕且收到「同一序號」的回覆（不是逾時沒回）；message 非空時也比對訊息。
func refused(client:Session,extra:String,message:String="",near:=true,cell_site:String="")->bool:
	var r:=await outcome(client,extra,near,cell_site)
	if not r.has("ok") or r.ok!=false:return false
	return message.is_empty() or str(r.get("message",""))==message

func bag(token:String,item:String)->int:
	return int(host.world.state.players[token].inventory.get(item,0))

func collected(token:String)->bool:
	return host.world.state.players[token].get("collection_acquired",{}).get(F.REWARD,false)==true

func record()->Dictionary:
	return host.world.state.get(F.KEY,F.fresh())

func valid_save(state:Dictionary)->bool:
	return Schema.validate(state,World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME)

func finish(code:int)->void:
	for i in range(sessions.size()-1,-1,-1):
		if not sessions[i].shutting_down:sessions[i].shutdown()
	for suffix:String in ["",".bak",".tmp",".bak.staged",".writer-lock"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("FUCHENG_QIXI_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

func leaks(client:Session)->bool:
	var packet:=JSON.stringify(client.snapshot)
	if client.snapshot.has(F.KEY) or client.snapshot.has(F.PUBLIC_KEY):return true
	var own:=view(client)
	var notes:=journal(client)
	for raw_key:String in ["cards","kept","history"]:
		if own.has(raw_key):return true
	# 手札的 kept 只是本人的布林值，不是 raw 的 {token:year}。
	if notes.has("cards") or notes.has("history") or (notes.has("kept") and not notes.kept is bool):return true
	for token:String in NAMES:
		if packet.contains(token):return true
	return false

func run()->void:
	path="user://fucheng-qixi-session-%d.json"%OS.get_process_id()
	var file:=World.new()
	file.save_path=path
	file.state.picnic=true
	file.state.board=true
	file.state.chapter_one.shipped=true
	file.state.chapter_one.watered=true
	for token:String in NAMES:
		file.add_player(token,"七夕客")
		var player:Dictionary=file.state.players[token]
		player.region=Street.REGION
		player.x=Street.ARRIVAL.x
		player.y=Street.ARRIVAL.y
		for stop:String in [MADOU,Street.REGION]:player.travel_book.visited[stop]=true
	CoastFixture.seed_salt_access(file,NAMES)
	var everyone_lettered:=true
	for token:String in NAMES:everyone_lettered=everyone_lettered and World.SALT_PAN.route_open(file.state,token)
	if not check(everyone_lettered and not file.state.has(F.KEY) and file.save(),"Save a room with three lettered visitors on the blessing street and no festival record"):return
	var listener:=TCPServer.new()
	if not check(listener.listen(0,"127.0.0.1")==OK,"Get a loopback port"):return
	port=listener.get_local_port()
	listener.stop()
	host=make_session("Qixi host","qixi-street-network-host")
	if not check(host.host(port,"五條港",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start the dedicated room"):return
	clock(at(F.INVITE_DAY,700.0))
	var a:=member(0)
	var b:=member(1)
	var c:=member(2)
	for visitor:Session in [a,b,c]:
		if not await connect_member(visitor):return
	if not check(a.snapshot.get("region_id")==Street.REGION and view(a).get("phase")=="invite" and view(a).get("can_paper")==false,"Clients stand on the street during the invite day"):return
	if not check(journal(a).is_empty() and not leaks(a),"Nothing done yet: no handbook entry and no raw record"):return
	# 開放前：三個動作都拒絕且有對應回覆，紀錄不變。
	if not check(await refused(a,"paper:jade",F.NOT_OPEN) and await refused(a,"tea",F.NOT_OPEN) and await refused(c,"watch",F.NOT_OPEN),"Every verb is refused before the street opens"):return
	if not check(not host.world.state.has(F.KEY) and bag(NAMES[0],F.REWARD)==0,"Early refusals write no record and give nothing"):return
	clock(at(F.MAIN_DAY,960.0))
	if not check(await wait_for(func():return view(a).get("phase")=="open" and view(a).get("can_paper")==true and view(a).get("can_tea")==true),"The street opens at 15:00"):return
	# 閘門：沒有野餐，誰都收不到 view、也不能動作；恢復後照常。
	host.world.state.picnic=false
	if not check(await wait_for(func():return view(a).is_empty() and view(b).is_empty()),"Without the picnic no blessing street view is attached"):return
	if not check(await refused(a,"tea") and record().cards.is_empty(),"Without the picnic the action is refused"):return
	host.world.state.picnic=true
	if not check(await wait_for(func():return not view(a).is_empty()),"The view returns with the picnic"):return
	# 本人的來信：只拿掉 alpha 的，beta 不受影響；alpha 不能借別人的資格。
	host.world.state.salt_pan.players[NAMES[0]].letter=false
	if not check(await wait_for(func():return view(a).is_empty() and not view(b).is_empty()),"Only the visitor without their own letter loses the view"):return
	if not check(await refused(a,"tea") and not record().cards.has(NAMES[0]),"Another visitor's letter cannot be borrowed"):return
	host.world.state.salt_pan.players[NAMES[0]].letter=true
	if not check(await wait_for(func():return not view(a).is_empty()),"The view returns with the visitor's own letter"):return
	# 距離與錯格：拒絕、有回覆、紀錄不變。
	if not check(await refused(a,"tea","",false),"A distant player cannot take tea"):return
	if not check(await refused(a,"tea","",true,"paper"),"Tea at the paper stall cell is refused"):return
	if not check(await refused(a,"paper:jade","",true,"stage"),"Paper at the stage cell is refused"):return
	if not check(await refused(c,"watch","",true,"tea"),"Watching from the tea stall cell is refused"):return
	if not check(record().cards.is_empty(),"Range and cell refusals leave no record"):return
	# 傳輸白名單：未知顏色、多餘選項、未知動作在消耗序號前就被丟掉（不回覆、不寫入）。
	await create_timer(0.14).timeout
	var dropped:Array=[]
	for bad:Array in [["paper","paper:neon"],["paper","paper:"],["paper","paper"],["tea","tea:"],["stage","watch:now"],["tea","dance"]]:
		dropped.append(a.perform(F.ACTION,Street.SITES[bad[0]],bad[1]))
	await create_timer(0.4).timeout
	if not check(dropped.all(func(s:int):return not responses[a].has(s)),"Malformed extras are dropped by the transport allowlist"):return
	if not check(record().cards.is_empty(),"Dropped requests leave no record"):return
	# 空手來看的人：演出前不能看。
	if not check(await refused(c,"watch",F.NO_SCENE),"The scene waits for 17:30"):return
	# 同時兩個選擇請求：只成功一次、只給一份紀念。
	await create_timer(0.14).timeout
	var one:=send(a,"paper:jade")
	var two:=send(a,"paper:gold")
	var first:=await result(a,one)
	var second:=await result(a,two)
	if not check(first.has("ok") and second.has("ok"),"Both concurrent requests get their own correlated reply"):return
	if not check(int(first.get("ok",false)==true)+int(second.get("ok",false)==true)==1,"Two concurrent picks succeed once"):return
	var won:Dictionary=first if first.ok==true else second
	if not check(str(won.get("message","")).contains(F.REWARD_NAME) and bag(NAMES[0],F.REWARD)==1 and collected(NAMES[0]),"The first pick gives exactly one keepsake and marks the collection"):return
	if not check(int(record().kept.get(NAMES[0],0))==1 and record().cards[NAMES[0]].pick=="paper","The pick and the keepsake year are recorded"):return
	# 重複：換茶或再折一份都拒絕，不再給。
	if not check(await refused(a,"tea",F.ALREADY_PICKED) and await refused(a,"paper:peach",F.ALREADY_PICKED) and bag(NAMES[0],F.REWARD)==1,"A second pick neither switches nor duplicates"):return
	# 背包滿：整筆拒絕（不寫卡、不記紀念、不入收藏）；整理後重試成功。
	var limit:int=World.ITEM_CATALOG.stack_limit(F.REWARD)
	host.world.state.players[NAMES[1]].inventory[F.REWARD]=limit
	if not check(await refused(b,"tea") and not record().cards.has(NAMES[1]) and not record().kept.has(NAMES[1]) and bag(NAMES[1],F.REWARD)==limit and not collected(NAMES[1]),"A full backpack refuses the first pick atomically"):return
	host.world.state.players[NAMES[1]].inventory.erase(F.REWARD)
	if not check(await act(b,"tea") and bag(NAMES[1],F.REWARD)==1 and collected(NAMES[1]) and record().cards[NAMES[1]].pick=="tea","After tidying up beta's retry takes tea and the keepsake"):return
	if not check(await wait_for(func():return view(a).get("pick")=="paper" and view(a).get("color")=="jade" and view(a).get("reward_claimed")==true and view(b).get("pick")=="tea" and view(b).get("color")==""),"Each client sees only its own choice"):return
	if not check(view(c).get("pick")=="" and view(c).get("reward_claimed")==false and int(view(c).get("papers",0))==1 and int(view(c).get("teas",0))==1,"An empty-handed visitor sees anonymous counts only"):return
	if not check(not journal(a).is_empty() and not journal(b).is_empty() and journal(c).is_empty(),"Only visitors who took part carry a handbook entry"):return
	# 演出：空手的人可以看；看過不能再選；看過一次不能再看；不給紀念。
	clock(at(F.MAIN_DAY,1060.0))
	if not check(await wait_for(func():return view(c).get("show")==true and view(c).get("can_watch")==true and view(c).get("can_tea")==false),"The 17:30 scene starts and picks close"):return
	if not check(await refused(c,"watch","",false),"A distant player cannot watch"):return
	if not check(await act(c,"watch") and bag(NAMES[2],F.REWARD)==0 and not collected(NAMES[2]) and not record().kept.has(NAMES[2]),"An empty-handed visitor watches without a keepsake"):return
	if not check(await refused(c,"watch",F.ALREADY_WATCHED) and await refused(c,"tea",F.PICK_CLOSED),"Watch once; the pick is closed during the scene"):return
	if not check(await act(a,"watch") and bag(NAMES[0],F.REWARD)==1,"A visitor who picked can also watch, without a second keepsake"):return
	if not check(await wait_for(func():return view(c).get("watched")==true and (view(c).get("episode",[]) as Array).size()==3 and int(view(a).get("watchers",0))==2),"The scene and the anonymous watcher count reach the clients"):return
	var seen:=journal(c)
	if not check(seen.get("kept")==false and (seen.get("trail",[]) as Array).size()==1 and seen.trail[0].get("watched")==true and seen.trail[0].get("pick")=="","The watcher's own handbook records the scene only"):return
	for client:Session in [a,b,c]:
		if not check(not leaks(client),"A snapshot carries no raw blessing street record or token"):return
	# 收攤後：全部拒絕。
	clock(at(F.MAIN_DAY,1300.0))
	if not check(await wait_for(func():return view(b).get("phase")=="closed"),"The street closes at 21:30"):return
	if not check(await refused(b,"watch",F.NOT_OPEN) and await refused(b,"paper:jade",F.NOT_OPEN),"Every verb is refused after closing"):return
	# 存檔、重載、正規化。
	if not check(host.world.save(),"Save the finished blessing day"):return
	var on_disk:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not check(on_disk is Dictionary and on_disk.get(F.KEY) is Dictionary and on_disk[F.KEY].cards[NAMES[0]].year is float,"The file stores the record as JSON numbers"):return
	var saved:=World.new()
	if not check(saved.load_world(path),"Reload the saved room"):return
	var stored:Dictionary=saved.state.get(F.KEY,{})
	if not check(F.valid(stored) and stored.cards.size()==3 and stored.cards[NAMES[0]].year is int and stored.kept[NAMES[0]] is int,"The save holds three normalized cards"):return
	if not check(stored.kept.size()==2 and not stored.kept.has(NAMES[2]) and stored.cards[NAMES[2]].watched==true,"The save keeps two keepsakes and the watcher's card"):return
	if not check(int(saved.state.players[NAMES[0]].inventory.get(F.REWARD,0))==1 and saved.state.players[NAMES[1]].get("collection_acquired",{}).get(F.REWARD,false)==true,"The save keeps the keepsakes and the collection marks"):return
	# 舊存檔省略紀錄可載入；壞紀錄或未來年度的紀錄被拒絕。
	var legacy:Dictionary=saved.state.duplicate(true)
	legacy.erase(F.KEY)
	if not check(valid_save(legacy) and not legacy.has(F.KEY),"A save without the optional record validates and stays without it"):return
	var broken:Dictionary=saved.state.duplicate(true)
	broken[F.KEY].cards[NAMES[1]].pick="coffee"
	if not check(not valid_save(broken),"A record with an unknown pick is rejected"):return
	var future:Dictionary=saved.state.duplicate(true)
	future[F.KEY].cards[NAMES[2]].year=5
	if not check(not valid_save(future),"A record newer than the save clock is rejected"):return
	if not check(place_and_lift(saved),"The keepsake places at home and lifts back"):return
	# 重連。
	a.shutdown()
	if not check(await wait_for(func():return host.peers.size()==3),"Host saw alpha disconnect"):return
	var returned:=member(0)
	if not await connect_member(returned):return
	if not check(await wait_for(func():return view(returned).get("pick")=="paper" and view(returned).get("watched")==true),"Reconnected alpha sees the paper pick and the watched scene"):return
	if not check(await refused(returned,"paper:gold",F.NOT_OPEN) and bag(NAMES[0],F.REWARD)==1,"A reconnect after closing is refused with a correlated reply and no keepsake"):return
	if not check(not leaks(returned),"The reconnected snapshot is also free of the raw record"):return
	# 離開府城：不附 view，但本人手札隨身。
	var gamma_person:Dictionary=host.world.state.players[NAMES[2]]
	gamma_person.x=Street.ARRIVAL.x
	gamma_person.y=Street.ARRIVAL.y
	await create_timer(0.14).timeout
	c.perform("transit",Street.STATION,MADOU)
	if not check(await wait_for(func():return c.snapshot.get("region_id")==MADOU),"Gamma rides the bus back to Madou"):return
	if not check(await wait_for(func():return view(c).is_empty()) and not c.snapshot.has(F.PUBLIC_KEY) and not c.snapshot.has(F.KEY),"Away from Fucheng no blessing street view is attached"):return
	if not check((journal(c).get("trail",[]) as Array).size()==1 and journal(c).trail[0].watched==true and not leaks(c),"The departing client keeps only its own handbook entry"):return
	await create_timer(0.14).timeout
	var away:=c.perform(F.ACTION,Street.SITES.tea,"tea")
	if not check((await result(c,away)).get("ok",true)==false,"Away from Fucheng the street refuses actions with a correlated reply"):return
	# 隔年：舊卡歸檔，新選擇照常，終身紀念不再給。
	clock(at(F.MAIN_DAY,960.0,2))
	if not check(await wait_for(func():return view(returned).get("year")==2 and view(returned).get("can_tea")==true and view(returned).get("pick")==""),"The next year's street opens fresh"):return
	if not check(view(returned).get("protagonist")!=String(F.protagonist_for_year(1).id) and view(returned).get("follow_up",{}).get("has")==true,"A different protagonist, with last year's follow-up"):return
	if not check(await act(returned,"tea") and await act(b,"paper:peach"),"Alpha and beta switch choices in the new year"):return
	if not check(bag(NAMES[0],F.REWARD)==1 and bag(NAMES[1],F.REWARD)==1 and int(record().kept[NAMES[0]])==1,"The lifetime keepsake is not granted twice"):return
	var archived:Array=record().history.get(NAMES[0],[])
	if not check(archived.size()==1 and int(archived[0].year)==1 and archived[0].pick=="paper" and archived[0].watched==true,"Last year's card is archived"):return
	if not check(await wait_for(func():return (view(returned).get("trail",[]) as Array).size()==2 and (journal(returned).get("trail",[]) as Array).size()==2),"The personal trail shows both years"):return
	if not check(not leaks(returned) and not leaks(b) and not leaks(c),"Next year's snapshots stay free of the raw record"):return
	if not check(host.world.save() and saved.load_world(path) and saved.state[F.KEY].history[NAMES[0]].size()==1 and saved.state[F.KEY].cards[NAMES[0]].year==2,"The archive survives a reload"):return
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
		if not world.act(token,"qixi-place-%d"%offset,"build",tile,F.REWARD).ok:continue
		if world.state.objects.get(World.key(tile),{}).get("type")!=F.REWARD or int(player.inventory.get(F.REWARD,0))!=0:return false
		return world.act(token,"qixi-lift","remove",tile,"").ok and int(player.inventory.get(F.REWARD,0))==1
	return false
