extends "res://tests/network_egg_basket.gd"
## 風停後的修繕小日的伺服器整合：真實 loopback WebSocket 專服（同機）+ 三位隔離的 client Session，
## 以及一次真實的斷線／重連。所有動作都走真實的 Session.perform 對應完成路徑，快照取自各 client 自己的 snapshot，
## 存檔是磁碟上的真檔案，重載走 World.load_world。
##
## DISCLOSURE（預先寫入的 fixture，不是玩出來的）：
##  - 存檔時 picnic=true（渡口野餐完成），三位玩家已加入；存檔沒有 wangan_repair_day 鍵（模擬舊存檔）。
##  - 時鐘直接寫在 host.world.state.time（年 1 強風日 doy 21 12:00 → doy 22 等待 → 開張日 doy 24 的各個時間
##    → 18:10；最後年 2 開張日 10:00），每個動作前重寫一次以避免真實時間流逝影響邊界。
##  - 玩家座標直接寫在 host.world.state.players[token].x/y（站到該動作的場地格中心；沒有真的走路）。
##    場地格取自 host.world.wangan_repair_sites()，每次動作前重新讀取。
##  - 「錯誤區域」測試把玩家的 region 暫時寫成 bamboo_grove 再還原；「沒有野餐」測試暫時把 picnic 寫成 false 再還原。
const R=World.WANGAN_REPAIR_DAY
const NO_AT:=Vector2i(-99999,-99999)
const NO_POS:=Vector2(-99999.0,-99999.0)
const ALPHA:="repair-net-alpha-5m2q"
const BETA:="repair-net-beta-9x4k"
const GAMMA:="repair-net-gamma-3w7z"
const TOKENS:=[ALPHA,BETA,GAMMA]
var completions:Dictionary={}
var clock:float=0.0

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
		if FileAccess.file_exists(path+".junk"+suffix):DirAccess.remove_absolute(path+".junk"+suffix)
	print("WANGAN_REPAIR_DAY_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

func T(year:int,doy:int,minute:int)->float:
	return float(R.stamp(year,doy,minute))

func own(session:Session)->Dictionary:
	var value:Variant=session.snapshot.get(R.VIEW_KEY,{})
	return value if value is Dictionary else {}

func pub(session:Session)->Dictionary:
	var value:Variant=session.snapshot.get(R.PUBLIC_KEY,{})
	return value if value is Dictionary else {}

func record(host:Session)->Dictionary:
	var raw:Variant=host.world.state.get(R.KEY,{})
	return raw if raw is Dictionary else {"invalid":true}

func snap_time(session:Session)->float:
	return float(session.snapshot.get("time",-1.0))

func free_port()->int:
	var listener:=TCPServer.new()
	if listener.listen(0,"127.0.0.1")!=OK:return 0
	var port:=listener.get_local_port()
	listener.stop()
	return port

func track(session:Session)->void:
	completions[session]={}
	session.action_completed.connect(func(sequence:int,action:String,result:Dictionary):if action==R.ACTION:completions[session][sequence]=result)

func place(world:World,token:String,spot:Vector2)->void:
	world.state.players[token].x=spot.x
	world.state.players[token].y=spot.y

func site_of(verb:String,arg:String)->String:
	match verb:
		"sign":return "sign"
		"vane":return "vane"
		"rope_take":return "rope"+arg
	return "shed"

## 設定時鐘並等所有 client 追上。
func set_clock(host:Session,t:float,viewers:Array)->bool:
	clock=t
	host.world.state.time=t
	return await wait_for(func():
		for viewer:Session in viewers:
			if snap_time(viewer)<t-1.0:return false
		return true)

## 一個請求：站到（或故意不站到）該場地、重寫時鐘、以正確的 at 送出，等對應的完成結果。
func send(host:Session,session:Session,token:String,extra:String,at:=NO_AT,pos:=NO_POS)->Dictionary:
	await create_timer(0.12).timeout
	host.world.state.time=clock
	var parts:=extra.split(":",true,1)
	var cells:Dictionary=host.world.wangan_repair_sites()
	var cell:Vector2i=cells.get(site_of(parts[0],parts[1] if parts.size()>1 else ""),cells.shed)
	place(host.world,token,(Vector2(cell)+Vector2(0.5,0.5)) if pos==NO_POS else pos)
	var sequence:=session.perform(R.ACTION,cell if at==NO_AT else at,extra)
	if not await wait_for(func():return completions[session].has(sequence)):return {"ok":null}
	return completions[session][sequence]

func refused(host:Session,session:Session,token:String,extra:String,note:String,at:=NO_AT,pos:=NO_POS)->Dictionary:
	var before:=JSON.stringify(record(host))
	var carry_before:=JSON.stringify(host.world.wangan_repair_carry)
	var result:=await send(host,session,token,extra,at,pos)
	if not check(result.get("ok")==false and JSON.stringify(record(host))==before,"Refused (%s): %s"%[note,str(result.get("message",""))]):return {}
	if note.begins_with("keeps carry") and not check(JSON.stringify(host.world.wangan_repair_carry)==carry_before,"Refusal (%s) keeps the carry"%note):return {}
	return result

func accepted(host:Session,session:Session,token:String,extra:String,note:String)->Dictionary:
	var result:=await send(host,session,token,extra)
	check(result.get("ok")==true,"Accepted (%s): %s"%[note,str(result.get("message",""))])
	return result

func clean(viewer:Session)->bool:
	var text:=JSON.stringify(viewer.snapshot)
	# own_festival_access legitimately has a boolean under KEY; the raw record (years/log) must never appear.
	if viewer.snapshot.has(R.KEY) or text.contains("\"log\":{") and text.contains("\"years\":{"):return false
	if viewer.snapshot.get("own_festival_access",{}).get(R.KEY,null)!=true:return false
	for token in TOKENS:
		if text.contains(token):return false
	return true

func fingerprint(host:Session)->String:
	var parts:Array=[]
	for token in TOKENS:
		var player:Dictionary=host.world.state.players[token]
		parts.append(JSON.stringify(player.inventory)+"|"+str(player.coins))
	parts.append(JSON.stringify(host.world.state.crops))
	parts.append(JSON.stringify(host.world.state.objects))
	return "\n".join(parts)

func run()->void:
	path="user://wangan-repair-day-session-%d.json"%OS.get_process_id()
	if not check(R.ACTION=="wangan_repair_day" and R.KEY=="wangan_repair_day" and R.VIEW_KEY=="own_wangan_repair_day" and R.PUBLIC_KEY=="wangan_repair_day_public" and R.REGION=="home","Contract constants"):return
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.time=T(1,21,720)
	for token in TOKENS:fixture.add_player(token,"修繕客")
	if not check(fixture.save() and not fixture.state.has(R.KEY),"Save a picnic world with three players and no repair record (old-save shape)"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("RepairHost","repair-host")
	if not check(host.host(port,"修繕",path,ROOM,"127.0.0.1",true,"websocket")==OK and host.world.save_path==path,"Start the dedicated WS room on the old-shape save (loads without the key)"):return
	host.world.state.time=T(1,21,720)
	clock=T(1,21,720)
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",ALPHA)
	var beta:=make_session("Beta",BETA)
	var gamma:=make_session("Gamma",GAMMA)
	for s in [alpha,beta,gamma]:track(s)
	if not check(alpha.join(address,port,"修繕客",ROOM)==OK and beta.join(address,port,"修繕客",ROOM)==OK and gamma.join(address,port,"修繕客",ROOM)==OK,"Join three isolated clients"):return
	if not check(await wait_for(func():return not alpha.own_id.is_empty() and not beta.own_id.is_empty() and not gamma.own_id.is_empty() and host.peers.size()==3),"All three clients are in the room"):return
	var everyone:=[alpha,beta,gamma]
	var baseline:=fingerprint(host)
	# ---- 強風日：所有日子都有景點；工作被拒 ----
	if not check(await set_clock(host,T(1,21,720),everyone),"Gust day reaches the clients"):return
	if not check(await wait_for(func():return pub(alpha).get("phase","")=="gust" and pub(beta).get("phase","")=="gust" and own(gamma).get("phase","")=="gust"),"Gust day: public + own snapshot blocks exist for every client"):return
	var p:=pub(alpha)
	for key in ["year","phase","minute","gust","announced","open_label","wind_doy","open_doy","wind_day","open_day","sites","sign","ropes","vane","complete","snack","snack_count","helpers","pennants","history","carriers"]:
		if not check(p.has(key),"Public view has key "+key):return
	if not check(p.gust==true and p.sign.tilted==true and p.sign.color=="faded" and p.ropes==["ground","ground","ground"] and p.open_label=="夏 11 日" and p.carriers.is_empty() and p.sites.keys().size()==6,"Gust day public state: tilted faded sign, scattered coils, announced open date"):return
	for key in ["year","phase","carrying","this_year","journal","unlocked","can"]:
		if not check(own(alpha).has(key),"Own view has key "+key):return
	var gust:=await refused(host,alpha,ALPHA,"sign","sign on the gust day")
	if not check(gust.get("message","")==R.TEXT.gust,"Gust-day message"):return
	if not check(await set_clock(host,T(1,22,720),everyone),"Waiting day reaches the clients"):return
	var waiting:=await refused(host,beta,BETA,"vane","vane while waiting")
	if not check(str(waiting.get("message","")).contains("11") and waiting.message==R.TEXT.waiting%11,"Waiting message names 夏 11 日"):return
	# ---- 開張日 09:00 ----
	if not check(await set_clock(host,T(1,24,540),everyone) and await wait_for(func():return pub(alpha).get("phase","")=="open"),"Open day 09:00"):return
	# 錯誤區域 / 沒有野餐 / 距離 / at 不符
	host.world.state.players[GAMMA].region="bamboo_grove"
	await refused(host,gamma,GAMMA,"sign","wrong region")
	host.world.state.players[GAMMA].region="home"
	host.world.state.picnic=false
	await refused(host,gamma,GAMMA,"sign","no picnic")
	host.world.state.picnic=true
	var sign_cell:Vector2i=host.world.wangan_repair_sites().sign
	await refused(host,alpha,ALPHA,"sign","far from the sign",NO_AT,Vector2(sign_cell)+Vector2(6.5,0.5))
	await refused(host,alpha,ALPHA,"sign","wrong cell",sign_cell+Vector2i(3,0))
	await refused(host,alpha,ALPHA,"vane","vane at the sign cell",sign_cell)
	for bad in ["","rope_take","rope_take:3","rope_take:-1","rope_take:x","wave","sign:1x","rope_set:1","rope_take:1:2"]:
		await refused(host,alpha,ALPHA,bad,"malformed '%s'"%bad)
	if not check(record(host).is_empty() and host.world.wangan_repair_carry.is_empty(),"Refusals left the record and the carry empty"):return
	# ---- A 扶正招牌；B 搬繩具 ----
	var sign_ok:=await accepted(host,alpha,ALPHA,"sign","A rights the sign")
	if not check(str(sign_ok.get("event",""))=="sign" or sign_ok.get("ok")==true,"Sign accepted"):return
	if not check(await wait_for(func():return pub(gamma).get("sign",{}).get("done",false)==true and pub(gamma).sign.color=="sea_blue" and pub(gamma).sign.tilted==false),"All clients see the upright sea-blue sign"):return
	await refused(host,beta,BETA,"sign","duplicate sign by another player")
	await refused(host,alpha,ALPHA,"sign","duplicate sign by the same player")
	var take:=await accepted(host,beta,BETA,"rope_take:0","B takes coil 0")
	if not check(await wait_for(func():return pub(alpha).get("ropes",[])==["carried","ground","ground"] and own(beta).get("carrying",-1)==0 and pub(alpha).carriers=={"0":beta.own_id} and pub(gamma).carriers=={"0":beta.own_id}),"Everyone sees coil 0 carried by B's PUBLIC id; B's own view says carrying 0"):return
	if not check(own(alpha).get("carrying",-1)==-1 and clean(alpha) and clean(gamma),"A is not carrying; snapshots carry no token"):return
	await refused(host,beta,BETA,"rope_take:1","B cannot take a second coil")
	await refused(host,alpha,ALPHA,"rope_take:0","A cannot take B's coil")
	await refused(host,alpha,ALPHA,"rope_set","A has no coil to set")
	var shed:Vector2i=host.world.wangan_repair_sites().shed
	await refused(host,beta,BETA,"rope_set","keeps carry: B far from the shed",NO_AT,Vector2(shed)+Vector2(7.5,0.5))
	await refused(host,beta,BETA,"rope_set","keeps carry: B at the wrong cell",shed+Vector2i(2,2))
	if not check(host.world.wangan_repair_carry.has(BETA),"B still carries after the refusals"):return
	# ---- B 斷線：繩具回到地面 ----
	var count:=host.peers.size()
	beta.shutdown()
	if not check(await wait_for(func():return host.peers.size()==count-1),"Host saw B disconnect"):return
	if not check(not host.world.wangan_repair_carry.has(BETA),"B's carry was released on disconnect"):return
	if not check(await wait_for(func():return pub(alpha).get("ropes",[])==["ground","ground","ground"] and pub(alpha).carriers.is_empty()),"The coil is back on the ground for everyone"):return
	var beta2:=make_session("BetaBack",BETA)
	track(beta2)
	if not check(beta2.join(address,port,"修繕客",ROOM)==OK and await wait_for(func():return beta2.own_id==ids_of(beta) and host.peers.size()==count and not own(beta2).is_empty()),"B rejoins; own view is back with no carry"):return
	if not check(own(beta2).carrying==-1 and own(beta2).unlocked==false,"Rejoined B carries nothing and has no journal yet"):return
	everyone=[alpha,beta2,gamma]
	await accepted(host,beta2,BETA,"rope_take:0","B retries coil 0")
	await refused(host,beta2,BETA,"rope_take:0","retrying the same request while carrying")
	await accepted(host,beta2,BETA,"rope_set","B sets coil 0")
	if not check(await wait_for(func():return pub(gamma).get("ropes",[])==["stowed","ground","ground"] and own(beta2).get("unlocked",false)==true),"Coil 0 stowed; B's journal unlocked by the work"):return
	await accepted(host,alpha,ALPHA,"rope_take:1","A takes coil 1")
	await refused(host,beta2,BETA,"rope_take:1","B cannot take the coil A carries")
	await accepted(host,alpha,ALPHA,"rope_set","A sets coil 1")
	await refused(host,gamma,GAMMA,"rope_take:0","stowed coil cannot be taken")
	await accepted(host,beta2,BETA,"rope_take:2","B takes coil 2")
	await accepted(host,beta2,BETA,"rope_set","B sets coil 2")
	var rec:=record(host)
	if not check(rec.years["1"].ropes==[true,true,true] and rec.log[BETA]["1"].ropes==2 and rec.log[ALPHA]["1"].ropes==1 and rec.years["1"].helpers==2 and host.world.wangan_repair_carry.is_empty(),"Ropes 3/3 split across two players; two helpers; nothing carried"):return
	# ---- 風向標 ----
	var vane_cell:Vector2i=host.world.wangan_repair_sites().vane
	await refused(host,gamma,GAMMA,"vane","vane from far away",NO_AT,Vector2(vane_cell)+Vector2(9.5,0.5))
	await accepted(host,alpha,ALPHA,"vane","A cranks the vane")
	if not check(await wait_for(func():return pub(gamma).get("vane",{}).get("done",false)==true and pub(gamma).vane.spins==1 and pub(gamma).complete==true and pub(gamma).ropes==["stowed","stowed","stowed"]),"Vane turned; the day is complete for everyone"):return
	# ---- 點心 ----
	if not check(await set_clock(host,T(1,24,810),everyone),"13:30"):return
	var early:=await refused(host,alpha,ALPHA,"snack","snack before 14:00")
	if not check(early.get("message","")==R.TEXT.snack_early and pub(alpha).snack==false,"Early-snack message; public snack flag still false"):return
	if not check(await set_clock(host,T(1,24,870),everyone) and await wait_for(func():return pub(alpha).get("snack",false)==true),"14:30: snack open"):return
	await accepted(host,alpha,ALPHA,"snack","A eats")
	await accepted(host,alpha,ALPHA,"snack","A again (new request id)")
	if not check(record(host).years["1"].snack==1,"Repeat snack does not double count"):return
	var vane_before:int=int(record(host).years["1"].spins)
	# ---- 旁觀者 C：只用 watch 也解鎖手帳 ----
	if not check(own(gamma).unlocked==false and own(gamma).journal.is_empty(),"C's journal is locked before watching"):return
	await refused(host,gamma,GAMMA,"watch","watch from far away",NO_AT,Vector2(shed)+Vector2(9.5,0.5))
	await accepted(host,gamma,GAMMA,"watch","C watches from the shed")
	await accepted(host,gamma,GAMMA,"watch","C watches again (idempotent)")
	if not check(await wait_for(func():return own(gamma).get("unlocked",false)==true and own(gamma).journal.size()==1 and own(gamma).journal[0].watch==true and own(gamma).journal[0].ropes==0 and own(gamma).journal[0].sign==false),"Watching alone unlocks one journal page without any work credit"):return
	if not check(record(host).years["1"].helpers==2 and int(record(host).years["1"].spins)==vane_before,"Watching creates no helper and no vane spin"):return
	# ---- 收棚：搬運者在 18:00 被釋放，工作被拒，點心／旁觀到 18:30 ----
	if not check(await set_clock(host,T(1,24,1075),everyone),"17:55"):return
	var vane_again:=await accepted(host,gamma,GAMMA,"vane","C cranks at 17:55")
	if not check(record(host).years["1"].spins==vane_before+1 and record(host).years["1"].helpers==3,"A late crank counts: C becomes the third helper"):return
	if not check(await set_clock(host,T(1,24,1090),everyone) and await wait_for(func():return pub(alpha).get("phase","")=="closing"),"18:10 closing"):return
	await refused(host,alpha,ALPHA,"vane","work after 18:00")
	await refused(host,alpha,ALPHA,"rope_take:0","rope_take after 18:00")
	await accepted(host,beta2,BETA,"snack","B eats in the closing window")
	await accepted(host,beta2,BETA,"rope_drop","rope_drop works in any phase")
	if not check(record(host).years["1"].snack==2 and pub(alpha).pennants==true and pub(alpha).sign.tilted==false,"Two snacks counted; pennants still up while closing"):return
	if not check(await set_clock(host,T(1,24,1110),everyone) and await wait_for(func():return pub(alpha).get("phase","")=="closed"),"18:30 closed"):return
	await refused(host,gamma,GAMMA,"snack","snack at 18:30")
	await refused(host,gamma,GAMMA,"watch","watch at 18:30")
	if not check(pub(alpha).pennants==false,"Pennants down after 18:30"):return
	# ---- 清晨起搬運在階段結束時釋放（用一次搬運跨過 18:00 的獨立檢查：回到年 2 開張日再做） ----
	# ---- 隱私與守恆 ----
	for viewer in [alpha,beta2,gamma]:
		if not check(clean(viewer),"Snapshot privacy: no token and no raw record key"):return
	for set_of in completions.values():
		for result in set_of.values():
			var line:=JSON.stringify(result)
			for token in TOKENS:
				if not check(not line.contains(token),"Completion messages carry no raw token"):return
	for set_of in notices.values():
		for notice in set_of:
			for token in TOKENS:
				if not check(not JSON.stringify(notice).contains(token),"Notices carry no raw token"):return
	if not check(fingerprint(host)==baseline,"Inventory, coins, crops and placed objects are exactly unchanged"):return
	# ---- 存檔 / 重載 ----
	# send() rewinds state.time to the fixed fixture clock before each action, so other systems may already hold
	# stamps one tick past it; the schema rejects "future" stamps. Move the clock forward only (18:35, still closed).
	clock=T(1,24,1115)
	host.world.state.time=maxf(float(host.world.state.time),clock)
	if not check(host.world.save(),"Host saves"):return
	var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not check(parsed is Dictionary and parsed.has(R.KEY) and R.valid(parsed[R.KEY]) and parsed[R.KEY].years["1"].sign==true,"The save file holds a valid repair record"):return
	var file_text:=FileAccess.get_file_as_string(path)
	if not check(not file_text.contains("wangan_repair_carry") and not file_text.contains(R.PUBLIC_KEY) and not file_text.contains(R.VIEW_KEY),"No carry or snapshot keys are saved"):return
	var saved:=World.new()
	if not check(saved.load_world(path),"Reload the saved room"):return
	var back:=R.view(saved.state.get(R.KEY,{}),{},ALPHA,float(saved.state.time))
	var gamma_back:=R.view(saved.state.get(R.KEY,{}),{},GAMMA,float(saved.state.time))
	if not check(back.unlocked and back.journal.size()==1 and back.journal[0].color=="sea_blue" and back.journal[0].snack==true and back.journal[0].sign==true and gamma_back.unlocked and gamma_back.journal[0].watch==true and back.carrying==-1,"Reloaded views: journals and sign colour persist, no carry"):return
	if not check(R.public_view(saved.state.get(R.KEY,{}),{},T(2,10,600),saved.wangan_repair_sites()).sign.color=="sea_blue" and saved.wangan_repair_carry.is_empty(),"Reloaded: next year's sign still shows the old colour; carry empty"):return
	var junk:Dictionary=parsed.duplicate(true)
	junk[R.KEY]={"years":5}
	var junk_file:=FileAccess.open(path+".junk",FileAccess.WRITE)
	junk_file.store_string(JSON.stringify(junk))
	junk_file.close()
	var junk_world:=World.new()
	if not check(not junk_world.load_world(path+".junk"),"A malformed repair record is rejected by the save schema"):return
	# ---- 年 2：新顏色、去年進歷史、搬運者在階段結束時釋放 ----
	if not check(await set_clock(host,T(2,24,600),everyone) and await wait_for(func():return pub(alpha).get("year",0)==2 and pub(alpha).get("phase","")=="open"),"Year 2 open day"):return
	if not check(pub(alpha).sign.done==false and pub(alpha).sign.color=="sea_blue" and pub(alpha).ropes==["ground","ground","ground"] and pub(alpha).history.size()==1 and pub(alpha).history[0].year==1 and pub(alpha).history[0].color=="sea_blue" and pub(alpha).history[0].complete==true,"Year 2 starts fresh: old colour until repaired, year 1 in the history"):return
	await accepted(host,beta2,BETA,"rope_take:1","B carries a coil late in year 2")
	await accepted(host,alpha,ALPHA,"sign","A rights year 2's sign")
	if not check(await wait_for(func():return pub(gamma).get("sign",{}).get("color","")=="coral" and own(alpha).journal.size()==2 and own(alpha).journal[0].year==2 and own(alpha).journal[1].year==1 and own(alpha).journal[0].color=="coral"),"Year 2 sign is coral; A's journal lists 2 then 1"):return
	if not check(await set_clock(host,T(2,24,1085),everyone) and await wait_for(func():return pub(alpha).get("phase","")=="closing"),"Year 2 18:05 closing"):return
	if not check(await wait_for(func():return pub(alpha).get("ropes",[])==["ground","ground","ground"]) and pub(alpha).carriers.is_empty() and own(beta2).carrying==-1,"Carry released when the working phase ends"):return
	if not check(await host_clean(host),"Host world carry holds no stale entries"):return
	if not check(fingerprint(host)==baseline,"Still no inventory, coin, crop or object change after year 2"):return
	for viewer in [alpha,beta2,gamma]:
		if not check(clean(viewer),"Final snapshots private"):return
	finish(0)

func ids_of(session:Session)->String:
	return session.own_id

func host_clean(host:Session)->bool:
	host.world.wangan_repair_carry=R.expire(host.world.wangan_repair_carry,float(host.world.state.time))
	return host.world.wangan_repair_carry.is_empty()
