extends "res://tests/test_huazhai_session.gd"
## 第 19 章元宵・花宅燈路的 8 人 loopback WebSocket 驗收（專服 + 恰好 8 個獨立 MultiplayerAPI 客戶端）。
##
## 流程：8 人在 23:00 關場前加入 → 第 9 人被拒 → 8 人同一格 frame 各自 light:1:1（恰 1 成功）→
## 燈 2/3 分兩組同時點 → 一人斷線重連 → 時鐘推到 23:00 之後（不跨日）→ 已加入者終曲各領一次、
## 未加入者無法進場 → 重送請求與收據不重發 → 存檔重載後紀念品與紀錄不變。
##
## DISCLOSURE（預置的夾具，不是玩出來的；所有項目也會在結尾逐條印出 FIXTURE 行）：
##  * picnic=true、時鐘、玩家座標都直接寫在伺服器 world.state；沒有人走路，通往公告板與燈的路是否暢通未驗證。
##  * 時鐘是「釘住」的：每個階段前設到指定遊戲時刻，真實時間流逝只算階段內漂移（1 單位≈1 真實秒）。
##    整個測試的時間線因此不是連續的一晚；關場後的階段是設鐘到 23:03，並檢查未跨到下一天。
##  * 站位是以燈中心為圓心、半徑 RING 的 8 等分圓周，距離以伺服器端座標在送出前實測並與 H.REACH 比對。
##  * 第 9 人拒絕走真實的 ROOM_CAPACITY，沒有改動核心。
##  * 無頭（headless）執行，不含畫面；Windows 原生視窗未驗。
const NEXT_DAY:=10.0*1440.0
const RING:=1.6
const PLAYERS:=8
const NINTH:="huazhai-eight-ninth-5t2w"
var tokens:Array[String]=[]
var clients:Array=[]
var server:Session
var log_lines:Array[String]=[]
var completions:Dictionary={}
var fired:Dictionary={}
var max_range:=0.0

func finish(code:int)->void:
	for line in log_lines:print(line)
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("HUAZHAI_EIGHT_PLAYERS checks=%d exit=%d max_range=%.3f"%[checks,code,max_range])
	quit(code)

func note(text:String)->void:
	log_lines.append("FIXTURE "+text)

func clock(t:float)->String:
	var sec:=fposmod(t,DAY)
	return "day%d %02d:%02d"%[int(t/DAY),int(sec/60.0),int(fposmod(sec,60.0))]

func retime(t:float,why:String)->void:
	var before:=float(server.world.state.time)
	server.world.state.time=t
	note("host clock %s (%.1f) -> %s (%.1f): %s"%[clock(before),before,clock(t),t,why])

func now_t()->float:
	return float(server.world.state.time)

func track(session:Session)->void:
	completions[session]=[]
	session.action_completed.connect(func(sequence:int,name:String,result:Dictionary):
		completions[session].append({"sequence":sequence,"action":name,"result":result,"host_time":float(server.world.state.time) if server!=null and server.world!=null else -1.0}))

func join_client(token:String,label:String)->Session:
	var session:=make_session(label,token)
	track(session)
	return session

## Sends in the caller's frame (no await); returns the request sequence.
func fire(session:Session,cell:Vector2i,extra:String)->int:
	var sequence:=session.perform(H.ACTION,cell,extra)
	fired[session]=fired.get(session,[])+[sequence]
	return sequence

func completion(session:Session,sequence:int)->Dictionary:
	for entry in completions[session]:
		if int(entry.sequence)==sequence:return entry
	return {}

func all_done(pairs:Array)->bool:
	for pair in pairs:
		if completion(pair[0],int(pair[1])).is_empty():return false
	return true

## Stand the actor on a ring slot around `cell` (server side) and measure the range.
func stand(token:String,cell:Vector2i,slot:int)->void:
	var center:=Vector2(cell)+Vector2(0.5,0.5)
	var spot:=center+Vector2.from_angle(TAU*float(slot)/float(PLAYERS))*RING
	place(server.world,token,spot)

func measured(token:String,cell:Vector2i)->float:
	var person:Dictionary=server.world.state.players[token]
	return Vector2(float(person.x),float(person.y)).distance_to(Vector2(cell)+Vector2(0.5,0.5))

## Place + measure + fire for a set of [client index, cell, extra]; all sends happen in one frame.
func volley(jobs:Array)->Array:
	var pairs:Array=[]
	for job in jobs:
		stand(tokens[job[0]],job[1],job[0])
	for job in jobs:
		var d:=measured(tokens[job[0]],job[1])
		max_range=maxf(max_range,d)
		if not check(d<=H.REACH-1.0,"Measured range %.3f for client %d is within reach %.1f"%[d,job[0],H.REACH]):return []
	var frame:=Engine.get_process_frames()
	for job in jobs:
		pairs.append([clients[job[0]],fire(clients[job[0]],job[1],job[2])])
	if not check(Engine.get_process_frames()==frame,"All %d requests were sent in one frame"%jobs.size()):return []
	return pairs

func results(pairs:Array)->Array:
	var out:Array=[]
	for pair in pairs:out.append(completion(pair[0],int(pair[1])))
	return out

func successes(pairs:Array)->int:
	var n:=0
	for entry in results(pairs):
		if entry.get("result",{}).get("ok")==true:n+=1
	return n

func lit_everywhere(expect:Array,sessions_to_check:Array)->bool:
	for session:Session in sessions_to_check:
		if own(session).get("lit")!=expect:return false
	return true

func keeps(session:Session)->int:
	return int(inventory(session).get(H.KEEPSAKE,0))

func request_id_for(token:String,sequence:int)->String:
	for id in server.peers:
		if server.peers[id]==token:return "%s-%d-%d"%[server.session_nonce,id,sequence]
	return ""

func run()->void:
	for i in range(PLAYERS):tokens.append("huazhai-eight-%d-9k3x"%i)
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.time=CLOSE1-40.0
	for token in tokens:
		fixture.add_player(token,"花宅客")
		place(fixture,token,H.BOARD)
	if not check(fixture.save(),"Save the 8-token fixture"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	server=make_session("EightHost","huazhai-eight-host-0")
	if not check(server.host(port,"花宅",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start the dedicated WS room"):return
	track(server)
	w=server.world # inherited helpers (record/bag/act) read the live server world
	var address:="ws://127.0.0.1:%d"%port
	retime(CLOSE1-40.0,"stage A: join 22:20-ish window; the real clock then drifts ~1 unit/second")
	for i in range(PLAYERS):
		var c:=join_client(tokens[i],"Eight%d"%i)
		clients.append(c)
		if not check(c.join(address,port,"花宅客",ROOM)==OK,"Client %d connects"%i):return
	if not check(await wait_for(func():
		for c:Session in clients:
			if c.own_id.is_empty() or own(c).is_empty():return false
		return server.peers.size()==PLAYERS,20.0),"Exactly 8 independent clients entered with their own views"):return
	var apis:={}
	for c:Session in clients:apis[c.multiplayer]=true
	if not check(apis.size()==PLAYERS and not apis.has(server.multiplayer),"Eight distinct client MultiplayerAPIs, separate from the host"):return
	if not await stage_ninth_refused(address,port):return
	if not await stage_join():return
	if not await stage_lamps():return
	if not await stage_rejoin(address,port):return
	if not await stage_after_close():return
	if not await stage_nonjoined(address,port):return
	if not await stage_save():return
	finish(0)

func stage_ninth_refused(address:String,port:int)->bool:
	var extra:=join_client(NINTH,"Ninth")
	if not check(extra.join(address,port,"花宅客",ROOM)==OK,"Ninth client opens a socket"):return false
	if not check(await wait_for(func():return not notices[extra].is_empty(),8.0),"Ninth client got a refusal notice"):return false
	if not check(not notices[extra].back().ok and extra.own_id.is_empty() and server.peers.size()==PLAYERS,"Ninth is refused and the room stays at 8: "+str(notices[extra].back().message)):return false
	if not check(not server.world.state.players.has(NINTH),"The refused ninth never became a world player"):return false
	extra.shutdown()
	return await check_room(PLAYERS,"after the ninth left")

func check_room(count:int,label:String)->bool:
	return check(await wait_for(func():return server.peers.size()==count,8.0),"Room has %d peers %s"%[count,label])

func stage_join()->bool:
	retime(CLOSE1-40.0,"stage B: festival join, before venue close")
	var jobs:Array=[]
	for i in range(PLAYERS):jobs.append([i,H.BOARD,"join"])
	var pairs:=volley(jobs)
	if pairs.is_empty():return false
	if not check(await wait_for(func():return all_done(pairs),10.0),"All eight joins answered by sequence"):return false
	for entry in results(pairs):
		if not check(entry.result.ok==true and float(entry.host_time)<CLOSE1,"Join accepted at host time %.1f < close %.1f"%[float(entry.host_time),CLOSE1]):return false
	if not check(await wait_for(func():
		for c:Session in clients:
			if own(c).get("joined")!=true or int(own(c).get("guests",0))!=PLAYERS:return false
		return true),"All eight see themselves joined with 8 guests"):return false
	var record_members:Array=(record().members as Array).duplicate()
	record_members.sort()
	var want:=tokens.duplicate()
	want.sort()
	return check(record_members==want and int(record().year)==1,"Server record has exactly the 8 members in year 1")

func stage_lamps()->bool:
	retime(CLOSE1-40.0,"stage C: lamp 1 race and split lamps 2/3")
	var jobs:Array=[]
	for i in range(PLAYERS):jobs.append([i,H.STATION_CELLS[1],"light:1:1"])
	var pairs:=volley(jobs)
	if pairs.is_empty():return false
	if not check(await wait_for(func():return all_done(pairs),10.0),"All eight lamp-1 requests answered by matching sequence"):return false
	if not check(successes(pairs)==1,"Exactly one lamp-1 success out of eight, got %d"%successes(pairs)):return false
	if not check(await wait_for(func():return lit_everywhere([1],clients)),"All eight see shared lamps [1]"):return false
	var winner:Array=[]
	for pair in pairs:
		if completion(pair[0],int(pair[1])).result.ok==true:winner=pair
	var winner_token:String=tokens[clients.find(winner[0])]
	var replay:Dictionary=server.world.act(winner_token,request_id_for(winner_token,int(winner[1])),H.ACTION,H.STATION_CELLS[1],"light:1:1")
	if not check(replay.get("ok")==true and (record().lit as Array)==[1],"Replaying the winner's request id returns its receipt and lights nothing more"):return false
	# Split: clients 0-3 race lamp 2, clients 4-7 race lamp 3.
	jobs=[]
	for i in range(PLAYERS):
		jobs.append([i,H.STATION_CELLS[2] if i<4 else H.STATION_CELLS[3],"light:2:2" if i<4 else "light:3:3"])
	pairs=volley(jobs)
	if pairs.is_empty():return false
	if not check(await wait_for(func():return all_done(pairs),10.0),"All split lamp requests answered"):return false
	if not check(successes(pairs.slice(0,4))==1 and successes(pairs.slice(4,8))==1,"Exactly one success per split lamp group"):return false
	return check(await wait_for(func():return lit_everywhere([1,2,3],clients)),"All eight see lamps [1,2,3]")

func stage_rejoin(address:String,port:int)->bool:
	var slot:=5
	var token:=tokens[slot]
	var phase_before:String=str(own(clients[0]).calendar.phase)
	clients[slot].shutdown()
	if not await check_room(PLAYERS-1,"after the named token left"):return false
	if not check(lit_everywhere([1,2,3],clients.filter(func(c):return c!=clients[slot])),"Remaining seven still see [1,2,3]"):return false
	var back:=join_client(token,"Returned")
	if not check(back.join(address,port,"花宅客",ROOM)==OK,"Named token reconnects"):return false
	clients[slot]=back
	if not check(await wait_for(func():return own(back).get("joined")==true and own(back).get("lit")==[1,2,3] and int(own(back).get("guests",0))==PLAYERS,10.0),"Returned client still joined with lamps [1,2,3] and 8 guests"):return false
	if not check(str(own(back).calendar.phase)==phase_before and H.venue_phase(back.snapshot)==server.world.huazhai_venue_phase(token),"Shared phase '%s' and venue phase survived the reconnect"%phase_before):return false
	stand(token,H.BOARD,slot)
	var seq:=fire(back,H.BOARD,"join")
	if not check(await wait_for(func():return not completion(back,seq).is_empty()),"Duplicate join answered"):return false
	if not check(completion(back,seq).result.ok!=true and (record().members as Array).size()==PLAYERS,"Returned token cannot join twice"):return false
	return await check_room(PLAYERS,"after rejoin")

func stage_after_close()->bool:
	retime(CLOSE1+3.0,"stage D: just past 23:00, same day (day rolls at %.0f)"%NEXT_DAY)
	if not check(await wait_for(func():
		for c:Session in clients:
			if str(own(c).get("calendar",{}).get("phase",""))!="after":return false
		return true),"All eight see the 'after' phase"):return false
	for i in range(PLAYERS):
		if not check(H.venue_phase(clients[i].snapshot)=="open" and own(clients[i]).get("can_join")==false,"Client %d: joined, unfinished member keeps the personal venue after close"%i):return false
	var jobs:Array=[]
	for i in range(PLAYERS):jobs.append([i,H.BOARD,"finale"])
	var pairs:=volley(jobs)
	if pairs.is_empty():return false
	if not check(await wait_for(func():return all_done(pairs),10.0),"All eight finales answered"):return false
	if not check(successes(pairs)==PLAYERS,"All eight joined players finished after close"):return false
	if not check(await wait_for(func():
		for c:Session in clients:
			if keeps(c)!=1 or own(c).get("finished")!=true or own(c).get("claimed")!=true:return false
		return true),"Each client holds exactly one keepsake and sees itself finished"):return false
	for c:Session in clients:
		if not check(c.snapshot.get("huazhai_public_show",false)!=true,"Public show is a public-night feature, off after close"):return false
	# Duplicates: new sequence (second finale) and the same request id replayed on the server.
	var first_ids:Array=[]
	for i in range(PLAYERS):first_ids.append(request_id_for(tokens[i],int(pairs[i][1])))
	var again:=volley(jobs)
	if again.is_empty():return false
	if not check(await wait_for(func():return all_done(again),10.0),"Second finales answered"):return false
	if not check(successes(again)==PLAYERS,"A second finale is harmless"):return false
	for i in range(PLAYERS):
		var stored:Variant=server.world.state.players[tokens[i]].receipts.get(first_ids[i])
		var replay:Dictionary=server.world.act(tokens[i],first_ids[i],H.ACTION,H.BOARD,"finale")
		if not check(stored!=null and canon(stored)==canon(replay) and bag(tokens[i])==1,"Client %d: replaying the first request id returns the stored receipt, bag stays 1"%i):return false
	if not check(await wait_for(func():
		for c:Session in clients:
			if keeps(c)!=1:return false
		return true),"Clients still see exactly one keepsake each after duplicates"):return false
	var rec:=record()
	if not check((rec.claimed as Array).size()==PLAYERS and (rec.done as Array).size()==PLAYERS and (rec.lit as Array)==[1,2,3],"Record: 8 claimed, 8 done, lamps [1,2,3]"):return false
	return check(now_t()<NEXT_DAY,"Clock %.1f has not rolled into the next day"%now_t())

func stage_nonjoined(address:String,port:int)->bool:
	retime(CLOSE1+3.0,"stage E: nonjoined player after close")
	clients[0].shutdown()
	if not await check_room(PLAYERS-1,"after client 0 left"):return false
	var late:=join_client(NINTH,"Late")
	if not check(late.join(address,port,"花宅客",ROOM)==OK,"Nonjoined player connects to the freed seat"):return false
	if not check(await wait_for(func():return not late.own_id.is_empty() and not own(late).is_empty(),10.0),"Late player entered the room"):return false
	var before:=JSON.stringify(canon(record()))
	var pairs:Array=[]
	# One at a time, standing exactly in range, so each refusal is about the festival rule and not distance.
	for attempt in [[H.BOARD,"join"],[H.BOARD,"finale"],[H.STATION_CELLS[2],"light:2:2"]]:
		stand(NINTH,attempt[0],0)
		max_range=maxf(max_range,measured(NINTH,attempt[0]))
		var seq:=fire(late,attempt[0],attempt[1])
		pairs.append([late,seq])
		if not check(await wait_for(func():return not completion(late,seq).is_empty(),10.0),"Late player's '%s' answered"%attempt[1]):return false
	if not check(successes(pairs)==0,"A nonjoined player cannot join, finish or light after close"):return false
	if not check(str(completion(late,int(pairs[0][1])).result.get("message", "")).contains("春 11 日"),"Late visitors are told when to return for a catch-up"):return false
	if not check(await wait_for(func():return own(late).get("joined")==false and own(late).get("can_join")==false and own(late).get("guests")==PLAYERS),"Late player's view: not joined, cannot join, 8 guests"):return false
	if not check(H.venue_phase(late.snapshot)=="" and keeps(late)==0 and not (record().members as Array).has(NINTH),"No venue, no keepsake, not a member"):return false
	if not check(JSON.stringify(canon(record()))==before,"The shared record is unchanged by the nonjoined player"):return false
	return check(now_t()<NEXT_DAY,"Clock %.1f still the same day"%now_t())

func stage_save()->bool:
	if not check(server.world.save(),"Host saves"):return false
	var saved:=World.new()
	if not check(saved.load_world(path),"Save reloads"):return false
	var live:Variant=canon(server.world.state.get(H.KEY))
	if not check(JSON.stringify(canon(saved.state.get(H.KEY)))==JSON.stringify(live),"Reloaded record equals the live record"):return false
	for token in tokens:
		if not check(int(saved.state.players[token].inventory.get(H.KEEPSAKE,0))==1,"Reloaded %s keeps exactly its original keepsake"%token):return false
	if not check(int(saved.state.players[NINTH].inventory.get(H.KEEPSAKE,0))==0,"Reloaded nonjoined player has none"):return false
	if not check(World.SAVE_SCHEMA.validate(canon(saved.state),World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME),"Schema accepts the reloaded state"):return false
	return true
