extends "res://tests/test_magong_fireworks_session.gd"
## 馬公黃昏小攤的伺服器整合：真實 loopback WS 專服（同機）+ 兩個隔離 client Session。
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true; two players are written at the home ferry with a
## fresh travel book and ride the real home -> magong ferry (real "transit" action). The world clock is set host-side to
## year 1, summer 3 (day 16) 16:40 and only advanced host-side by writing host.world.state.time; coins are written host-side
## (500 each); players are moved to the stalls by writing x/y on the host. Purchases, refusals, the stale-panel 22:00
## attempt, the forged payloads, the receipt replay, save -> reload and the return ferry go through the real
## Session.perform path (and one raw request_action RPC for the replayed sequence) over the WebSocket.
## The fixture save is a per-process user:// temp file removed in finish(); no player save is read or written.
const Rice:=Vector2i(22,32)
const Tea:=Vector2i(40,32)
const Craft:=Vector2i(50,32)

func finish(code:int)->void:
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(old_path+suffix):DirAccess.remove_absolute(old_path+suffix)
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("MAGONG_STALLS_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

func coins_of(host:Session,token:String)->int:
	return int(host.world.state.players[token].coins)

func bag(host:Session,token:String,item:String)->int:
	return int(host.world.state.players[token].inventory.get(item,0))

func ledger(host:Session,token:String)->String:
	var p:Dictionary=host.world.state.players[token]
	return JSON.stringify([p.coins,p.inventory,host.world.state.get(Day.KEY,{}),p.get("collection_acquired",{})])

func client_coins(session:Session)->int:
	return int(session.snapshot.get("players",{}).get(session.own_id,{}).get("coins",-1))

func client_bag(session:Session,item:String)->int:
	return int(session.snapshot.get("players",{}).get(session.own_id,{}).get("inventory",{}).get(item,0))

func run()->void:
	var t_open:=stamp(1,Day.OPEN_FIRST,1000.0)
	var t_edge:=stamp(1,Day.OPEN_FIRST,1319.5)
	var t_close:=stamp(1,Day.OPEN_FIRST,1320.0)
	if not check(Day.stalls_open(t_open) and Day.stalls_open(t_edge) and not Day.stalls_open(t_close),"Contract: fixture clocks (open, 21:59.5 open, 22:00 closed)"):return
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.time=t_open
	for token in [PA,PB]:
		fixture.add_player(token,"馬公客")
		fixture.state.players[token].x=46.5
		fixture.state.players[token].y=30.5
	if not check(fixture.save(),"Save a world with two home players"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("StallHost","stall-host")
	if not check(host.host(port,"馬公",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start the dedicated WS room"):return
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",PA)
	var beta:=make_session("Beta",PB)
	if not check(alpha.join(address,port,"馬公客",ROOM)==OK and beta.join(address,port,"馬公客",ROOM)==OK,"Join two isolated clients"):return
	if not check(await wait_for(func():return not alpha.own_id.is_empty() and not beta.own_id.is_empty() and region_of(alpha)==World.REGIONS.HOME and region_of(beta)==World.REGIONS.HOME),"Both clients are at home"):return
	# ---- Wrong region first: a stall purchase at home is refused ----
	host.world.state.players[PA].coins=500
	host.world.state.players[PB].coins=500
	var home_ledger:=ledger(host,PA)
	var r:Dictionary=await act(alpha,Rice,"buy:rice")
	if not check(r.get("ok")==false and ledger(host,PA)==home_ledger and bag(host,PA,"star_rice_ball")==0,"Buying at home is refused, nothing changes (%s)"%r.get("message","")):return
	if not check(await travel(host,alpha,PA) and await travel(host,beta,PB),"Alpha and Beta ride the real ferry to magong"):return
	if not check(Day.stalls_open(float(host.world.state.time)),"The host clock is still inside the 16:00-22:00 window"):return
	host.world.state.players[PA].coins=500
	host.world.state.players[PB].coins=500
	if not check(await wait_for(func():return client_coins(alpha)==500 and client_coins(beta)==500),"Client snapshots show 500 coins"):return
	# ---- Forged payloads and wrong cells: refused, no change ----
	at_cell(host,PA,Rice)
	var base:=ledger(host,PA)
	var forged:Array=[
		["empty id",Rice,"buy:"],
		["trailing field",Rice,"buy:rice:x"],
		["upper case",Rice,"buy:RICE"],
		["unknown id",Rice,"buy:soup"],
		["tea payload at rice cell",Rice,"buy:tea"],
		["craft payload at rice cell",Rice,"buy:craft"],
		["rice payload at non-stall cell",Vector2i(30,30),"buy:rice"],
		["rice payload at tea cell",Tea,"buy:rice"],
	]
	for entry in forged:
		r=await act(alpha,entry[1],entry[2])
		if not check(r.get("ok")==false and ledger(host,PA)==base,"Forged payload refused, ledger unchanged: %s (%s)"%[entry[0],r.get("message","")]):return
	place(host,PA,Vector2(30.5,32.5))
	r=await act(alpha,Rice,"buy:rice")
	if not check(r.get("ok")==false and str(r.message)==Day.STALL_FAR and ledger(host,PA)==base,"Buying from far away is refused (%s)"%r.get("message","")):return
	place(host,PA,Vector2(NAN,32.5))
	r=await act(alpha,Rice,"buy:rice")
	if not check(r.get("ok")==false and str(r.message)==Day.STALL_FAR,"A non-finite host position is refused (%s)"%r.get("message","")):return
	at_cell(host,PA,Rice)
	# ---- Real purchase over the WebSocket ----
	r=await act(alpha,Rice,"buy:rice")
	if not check(r.get("ok")==true and str(r.message).contains("阿汐") and coins_of(host,PA)==460 and bag(host,PA,"star_rice_ball")==1,"Alpha buys a rice ball: 460 coins, one item (%s)"%r.get("message","")):return
	if not check(await wait_for(func():return client_coins(alpha)==460 and client_bag(alpha,"star_rice_ball")==1),"Alpha's client snapshot reflects the new coins and inventory"):return
	if not check(not has_key(alpha.snapshot,Day.KEY) and coins_of(host,PB)==500 and bag(host,PB,"star_rice_ball")==0,"Snapshot has no raw fireworks record; Beta untouched"):return
	# ---- Replay of the same request id is not charged twice ----
	var receipts:Dictionary=host.world.state.players[PA].receipts
	var last_key:String=str(receipts.keys().back())
	var cached:Dictionary=receipts[last_key]
	var replay:Dictionary=host.world.act(PA,last_key,Day.ACTION,Rice,"buy:rice")
	if not check(JSON.stringify(replay)==JSON.stringify(cached) and coins_of(host,PA)==460 and bag(host,PA,"star_rice_ball")==1,"Host replay of the same request id returns the receipt, no second charge"):return
	# The same sequence number sent again over the wire is dropped by the session (monotonic sequences).
	var seen:int=notices[alpha].size()
	var repeat_sequence:int=alpha.counter
	alpha.request_action.rpc_id(1,repeat_sequence,Day.ACTION,Rice,"buy:rice",MR,int(host.world.state.players[PA].travel_epoch))
	await create_timer(0.6).timeout
	if not check(coins_of(host,PA)==460 and bag(host,PA,"star_rice_ball")==1,"Replaying the same wire sequence does not charge again"):return
	# A new request id buys another.
	r=await act(alpha,Rice,"buy:rice")
	if not check(r.get("ok")==true and coins_of(host,PA)==420 and bag(host,PA,"star_rice_ball")==2,"A fresh request buys a second rice ball"):return
	# ---- Insufficient coins ----
	host.world.state.players[PA].coins=119
	at_cell(host,PA,Craft)
	base=ledger(host,PA)
	r=await act(alpha,Craft,"buy:craft")
	if not check(r.get("ok")==false and str(r.message).contains("鈴幣不夠") and ledger(host,PA)==base,"119 coins cannot buy the 120 coin garland kit (%s)"%r.get("message","")):return
	host.world.state.players[PA].coins=500
	r=await act(alpha,Craft,"buy:craft")
	if not check(r.get("ok")==true and coins_of(host,PA)==380 and bag(host,PA,"float_garland_kit")==1,"With enough coins the garland kit is bought for 120"):return
	# ---- Stale panel at exactly 22:00 host time ----
	if not check(await clock(host,t_edge,[beta]),"Beta sees 21:59 (panel still open)"):return
	at_cell(host,PB,Tea)
	var beta_before:=ledger(host,PB)
	host.world.state.time=t_close
	var offset:int=notices[beta].size()
	beta.perform(Day.ACTION,Tea,"buy:tea")
	if not check(await wait_for(func():return notices[beta].size()>offset),"Beta's late purchase is answered"):return
	r=notices[beta][offset]
	if not check(r.get("ok")==false and str(r.message)==Day.STALL_CLOSED and ledger(host,PB)==beta_before and coins_of(host,PB)==500 and bag(host,PB,"ginger_tea")==0,"Buying at exactly 22:00 host time is refused with the closed text, nothing changes (%s)"%r.get("message","")):return
	if not check(await wait_for(func():return client_coins(beta)==500 and client_bag(beta,"ginger_tea")==0),"Beta's snapshot still shows 500 coins and no tea"):return
	# ---- Save -> reload keeps the purchases ----
	if not check(host.world.save(),"Host saves"):return
	var saved:=World.new()
	if not check(saved.load_world(path),"The save loads"):return
	if not check(int(saved.state.players[PA].coins)==380 and int(saved.state.players[PA].inventory.get("star_rice_ball",0))==2 and int(saved.state.players[PA].inventory.get("float_garland_kit",0))==1 and int(saved.state.players[PB].coins)==500 and int(saved.state.players[PB].inventory.get("ginger_tea",0))==0,"Reload keeps Alpha's purchases and Beta's untouched wallet"):return
	# ---- Return ferry still works after close ----
	at_cell(host,PA,Day.STATION)
	var home:Dictionary=await hop(alpha,Day.STATION,World.REGIONS.HOME)
	if not check(home.get("ok")==true and await wait_for(func():return region_of(alpha)==World.REGIONS.HOME),"Alpha rides magong -> home after the stalls close"):return
	if not check(coins_of(host,PA)==380 and bag(host,PA,"star_rice_ball")==2,"Alpha keeps the purchased goods at home"):return
	at_cell(host,PB,Day.STATION)
	home=await hop(beta,Day.STATION,World.REGIONS.HOME)
	if not check(home.get("ok")==true and await wait_for(func():return region_of(beta)==World.REGIONS.HOME),"Beta rides magong -> home after the stalls close"):return
	finish(0)
