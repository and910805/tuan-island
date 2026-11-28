extends "res://tests/test_dadaocheng_street_session.gd"
## 新埔柿餅曬秋日的伺服器整合：真實 loopback WS 專服（同機）+ 兩個隔離 client Session。
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true, board=true and chapter_one
## {shipped,watered}=true so the real chapter-one gate (TRANSIT.tea_unlocked) reads "complete"; nobody plays chapter one.
## Alpha and Beta are written straight into region "xinpu" at Xinpu.ARRIVAL with travel_book.visited={home,xinpu}
## (nobody rides the bus) and the world clock set to year 2, autumn 11 (OPEN_FIRST), 14:10 — the scripted local
## Xinpu shower (Weather.xinpu_shower: year 2, from 14:00), so racks are wet and trays go to the shelter.
## Everything else goes through the real Session.perform path and World save/load: split prepare + shelter,
## remote/wrong-site/wrong-region refusals, per-participant annual claim, lifetime basket, private view, reload.
## Host-side shortcuts, all explicit: the clock is advanced by writing host.world.state.time (forward only);
## players are moved by writing region/x/y on the host (walking is not under test).
## The fixture save is the per-process user:// temp file removed in finish(); no player save is read or written.
const Day=World.XINPU_DAY
const Farmer=preload("res://scripts/xinpu_farmer.gd")
const PA:="xinpu-net-alpha-3h8c"
const PB:="xinpu-net-beta-6r2j"
const XR:="xinpu"
const OPEN_DAY:=38

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("XINPU_PERSIMMON_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

func stamp(year:int,day:int,minute:float)->float:
	return float((year-1)*56*1440+day*1440)+minute

## One request at a time, below the production rate limit; returns the server's first notice for it.
func act(session:Session,cell:Vector2i,extra:String,action:String=Day.ACTION)->Dictionary:
	await create_timer(0.15).timeout
	var offset:int=notices[session].size()
	session.perform(action,cell,extra)
	if not await wait_for(func():return notices[session].size()>offset):return {"ok":null,"message":"no notice"}
	return notices[session][offset]

func rec(host:Session)->Dictionary:
	var raw:Variant=host.world.state.get(Day.KEY,{})
	return raw if raw is Dictionary else {"invalid":true}

func own_view(session:Session)->Dictionary:
	var raw:Variant=session.snapshot.get(Day.VIEW_KEY,{})
	return raw if raw is Dictionary else {}

func public_view(session:Session)->Dictionary:
	var raw:Variant=session.snapshot.get(Day.PUBLIC_KEY,{})
	return raw if raw is Dictionary else {}

func snap_time(session:Session)->float:
	return float(session.snapshot.get("time",-1.0))

func has_key(value:Variant,name:String)->bool:
	if value is Dictionary:
		for entry in value:
			if (str(entry)==name and value[entry] is Dictionary) or has_key(value[entry],name):return true
	elif value is Array:
		for item in value:
			if has_key(item,name):return true
	return false

func cell_of(site:String)->Vector2i:
	return Day.SITE_CELLS[site]

func at_site(host:Session,token:String,site:String)->void:
	place(host,token,Vector2(cell_of(site))+Vector2(0.5,0.5))

func baskets(host:Session,token:String)->int:
	return int(host.world.state.players[token].inventory.get(Day.REWARD,0))

func acquired(host:Session,token:String)->bool:
	return host.world.state.players[token].get("collection_acquired",{}).has(Day.REWARD)

func cards_of(record:Dictionary,token:String)->Array:
	var years:Array=record.get("cards",{}).get(token,[])
	return years.map(func(year):return int(year))

func board_json(host:Session)->String:
	return JSON.stringify(Day.state_of(rec(host),float(host.world.state.time)))

func run()->void:
	var t0:=stamp(2,OPEN_DAY,850.0) # year 2, autumn 11, 14:10
	# ---- Contract ----
	if not check(Day.ACTION=="xinpu_persimmon_day" and Day.REGION==XR and Day.OPEN_FIRST==OPEN_DAY and Day.VIEW_KEY=="own_xinpu_persimmon_day" and Day.PUBLIC_KEY=="xinpu_persimmon_day_public" and Day.REWARD=="xinpu_persimmon_basket","Contract: World.XINPU_DAY keys, region and OPEN_FIRST"):return
	if not check(Day.calendar(t0).phase=="open" and Day.calendar(t0).year==2 and World.WEATHER.at(t0,XR).raining and not World.WEATHER.at(t0-60.0,XR).raining and t0<stamp(2,OPEN_DAY,float(Day.SHOW_MINUTE)),"Fixture time is year 2 OPEN_FIRST 14:10: open, before tasting, local Xinpu rain (dry at 13:10)"):return
	# ---- Fixture: valid host world, chapter one preseeded complete ----
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.board=true
	fixture.state.chapter_one.shipped=true
	fixture.state.chapter_one.watered=true
	fixture.state.time=t0
	for token in [PA,PB]:
		fixture.add_player(token,"新埔客")
		var person:Dictionary=fixture.state.players[token]
		person.region=XR
		person.travel_book.visited[XR]=true
		person.x=Day.ARRIVAL.x
		person.y=Day.ARRIVAL.y
	if not check(World.TRANSIT.tea_unlocked(fixture.state) and World.TRANSIT.valid(fixture.state.players[PA].travel_book) and fixture.save(),"Save a world with chapter one complete and both players in xinpu at 14:10 of year 2"):return
	var seeded:=World.new()
	if not check(seeded.load_world(path) and seeded.state.players.size()==2 and seeded.state.players[PA].region==XR and World.TRANSIT.tea_unlocked(seeded.state) and absf(float(seeded.state.time)-t0)<1.0 and seeded.state.get(Day.KEY,{}).is_empty(),"Fixture loads: chapter one complete, two players in xinpu, no persimmon board yet"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("XinpuHost","xinpu-host")
	if not check(host.host(port,"新埔",path,ROOM,"127.0.0.1",true,"websocket")==OK and host.world.save_path==path,"Start the dedicated WS room on the fixture"):return
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",PA)
	var beta:=make_session("Beta",PB)
	if not check(alpha.join(address,port,"新埔客",ROOM)==OK and beta.join(address,port,"新埔客",ROOM)==OK,"Join two isolated clients"):return
	if not check(await wait_for(func():return not alpha.own_id.is_empty() and not beta.own_id.is_empty() and region_of(alpha)==XR and region_of(beta)==XR and not own_view(alpha).is_empty() and not own_view(beta).is_empty() and not public_view(alpha).is_empty()),"Both clients are in xinpu and receive own + public persimmon views"):return
	var players:Dictionary=host.world.state.players
	if not check(players.size()==2 and alpha.own_id!=beta.own_id,"Host holds exactly two players"):return
	if not check(await wait_for(func():return public_view(alpha).get("rainy",false)==true and public_view(beta).get("rainy",false)==true and public_view(alpha).get("phase","")=="open"),"Both clients see an open, rainy Xinpu"):return
	var visitor:=Farmer.visit(alpha.snapshot)
	var other_visitor:=Farmer.visit(beta.snapshot)
	if not check(not visitor.is_empty() and not other_visitor.is_empty() and visitor.name==Day.farmer(2) and visitor.line==other_visitor.line and (visitor.position as Vector2).distance_to(other_visitor.position)<0.7,"Both network clients see the same year-two farmer heading to shelter"):return
	var view_a:=own_view(alpha)
	var pub:=public_view(alpha)
	if not check(pub.year==2 and pub.can_write==true and pub.shelter_open==true and pub.participants==0 and pub.done==false and pub.trays==[0,0,0] and view_a.joined==false and view_a.can_claim==false and view_a.cards==0 and view_a.claimed==false,"Year 2 board is blank and nobody has joined"):return
	if not check(absf(snap_time(alpha)-snap_time(beta))<=3.0 and snap_time(alpha)>=t0-1.0,"Both clients share the same clock"):return
	# ---- Refusals leave record, bag and acquisition untouched ----
	var before_record:=JSON.stringify(rec(host))
	var before_bags:=JSON.stringify([players[PA].inventory,players[PB].inventory])
	var refusals:Array=[
		["prep tray 1 at the racks cell while standing at the prep table",PA,"prep","prep",cell_of("racks"),"prep:0"],
		["prep from the racks while pinned to the prep cell",PA,"racks","prep",cell_of("prep"),"prep:0"],
		["prep from the guide, remote from the prep table",PA,"guide","prep",cell_of("prep"),"prep:0"],
		["claim at the shelter cell",PA,"shelter","claim",cell_of("shelter"),""],
		["claim from the prep table, remote from the table",PA,"prep","claim",cell_of("table"),""],
		["bad tray index",PA,"prep","prep",cell_of("prep"),"prep:7"],
		["unknown verb",PA,"prep","plant",cell_of("prep"),"plant:0"],
		["shelter an unprepared raw tray",PB,"shelter","shelter",cell_of("shelter"),"shelter:1"],
		["dry on a wet rack in the rain",PB,"racks","dry",cell_of("racks"),"dry:1:"+Day.wind(2,1)],
		["claim before taking part",PB,"table","claim",cell_of("table"),""],
	]
	for entry in refusals:
		var who:Session=alpha if entry[1]==PA else beta
		at_site(host,entry[1],entry[2])
		var reply:Dictionary=await act(who,entry[4],entry[5])
		if not check(reply.get("ok")==false and JSON.stringify(rec(host))==before_record and JSON.stringify([players[PA].inventory,players[PB].inventory])==before_bags and not acquired(host,PA) and not acquired(host,PB),"Refused: %s (%s)"%[entry[0],reply.get("message","")]):return
	# ---- Wrong region ----
	players[PB].region=World.REGIONS.HOME
	place(host,PB,Vector2(36.5,34.5))
	if not check(await wait_for(func():return region_of(beta)==World.REGIONS.HOME),"Beta is posed at home for the region check"):return
	var wrong:Dictionary=await act(beta,cell_of("prep"),"prep:1")
	if not check(wrong.get("ok")==false and JSON.stringify(rec(host))==before_record,"Prepare outside xinpu is rejected and changes nothing (%s)"%wrong.get("message","")):return
	if not check(not beta.snapshot.has(Day.VIEW_KEY) and not beta.snapshot.has(Day.PUBLIC_KEY),"Beta's home snapshot carries no persimmon views"):return
	players[PB].region=XR
	at_site(host,PB,"prep")
	if not check(await wait_for(func():return region_of(beta)==XR and not own_view(beta).is_empty()),"Beta is back in xinpu with the view restored"):return
	# ---- Split prepare ----
	at_site(host,PA,"prep")
	var p0:Dictionary=await act(alpha,cell_of("prep"),"prep:0")
	var p1:Dictionary=await act(beta,cell_of("prep"),"prep:1")
	var p2:Dictionary=await act(alpha,cell_of("prep"),"prep:2")
	if not check(p0.get("ok")==true and p1.get("ok")==true and p2.get("ok")==true,"Alpha prepares trays 1 and 3, Beta prepares tray 2 (%s / %s / %s)"%[p0.get("message",""),p1.get("message",""),p2.get("message","")]):return
	var board:Dictionary=rec(host)
	if not check(board.trays==[1,1,1] and board.who.size()==2 and board.who.has(PA) and board.who.has(PB) and board.done==false and board.earned.is_empty(),"Host board: three prepared trays, two participants, not done"):return
	if not check(await wait_for(func():return public_view(alpha).get("participants",0)==2 and own_view(alpha).get("joined",false)==true and own_view(beta).get("joined",false)==true),"Both clients see they joined; public count is two"):return
	# Rain: racks stay refused for a prepared tray.
	at_site(host,PA,"racks")
	var wet:Dictionary=await act(alpha,cell_of("racks"),"dry:0:"+Day.wind(2,0))
	if not check(wet.get("ok")==false and rec(host).trays==[1,1,1],"A wet rack refuses a prepared tray (%s)"%wet.get("message","")):return
	# ---- Shelter, split between participants ----
	at_site(host,PB,"shelter")
	var s0:Dictionary=await act(beta,cell_of("shelter"),"shelter:0")
	var s1:Dictionary=await act(beta,cell_of("shelter"),"shelter:1")
	if not check(s0.get("ok")==true and s1.get("ok")==true and rec(host).trays==[3,3,1] and rec(host).done==false,"Beta shelters trays 1 and 2; board is not done yet"):return
	at_site(host,PA,"shelter")
	var s2:Dictionary=await act(alpha,cell_of("shelter"),"shelter:2")
	if not check(s2.get("ok")==true,"Alpha shelters tray 3 (%s)"%s2.get("message","")):return
	board=rec(host)
	if not check(board.trays==[3,3,3] and board.done==true and board.earned.get(PA)==2 and board.earned.get(PB)==2 and board.cards.is_empty(),"Board done: both participants earned year 2, no card or basket yet"):return
	if not check(baskets(host,PA)==0 and baskets(host,PB)==0 and not acquired(host,PA) and not acquired(host,PB),"Nothing acquired before claiming"):return
	if not check(await wait_for(func():return own_view(alpha).get("earned",false)==true and own_view(alpha).get("can_claim",false)==true and own_view(beta).get("can_claim",false)==true and public_view(alpha).get("done",false)==true),"Both clients may claim; the public board shows done"):return
	# ---- A finished board refuses repeats by qualified players ----
	var done_record:=JSON.stringify(rec(host))
	at_site(host,PA,"prep")
	var repeat:Dictionary=await act(alpha,cell_of("prep"),"prep:0")
	if not check(repeat.get("ok")==false and JSON.stringify(rec(host))==done_record,"An earned player cannot touch the finished board (%s)"%repeat.get("message","")):return
	# ---- Claim: remote refused, then participant claims; lifetime basket once ----
	at_site(host,PA,"shelter")
	var remote:Dictionary=await act(alpha,cell_of("table"),"claim")
	if not check(remote.get("ok")==false and JSON.stringify(rec(host))==done_record and baskets(host,PA)==0,"Claim from the shelter, remote from the table, is refused"):return
	at_site(host,PA,"table")
	var claim_a:Dictionary=await act(alpha,cell_of("table"),"claim")
	if not check(claim_a.get("ok")==true and claim_a.get("message","")==Day.GOT_FIRST,"Alpha's first claim gives the card and basket (%s)"%claim_a.get("message","")):return
	if not check(cards_of(rec(host),PA)==[2] and rec(host).claimed.has(PA) and not rec(host).earned.has(PA) and rec(host).earned.has(PB) and baskets(host,PA)==1 and acquired(host,PA) and baskets(host,PB)==0 and not acquired(host,PB),"Only Alpha holds card [2], one basket and the acquisition; Beta still earned and unpaid"):return
	var claim_again:Dictionary=await act(alpha,cell_of("table"),"claim")
	if not check(claim_again.get("ok")==false and cards_of(rec(host),PA)==[2] and baskets(host,PA)==1,"Alpha cannot claim twice in year 2 (%s)"%claim_again.get("message","")):return
	at_site(host,PB,"table")
	var claim_b:Dictionary=await act(beta,cell_of("table"),"claim")
	if not check(claim_b.get("ok")==true and claim_b.get("message","")==Day.GOT_FIRST and cards_of(rec(host),PB)==[2] and baskets(host,PB)==1 and acquired(host,PB),"Beta claims his own card and basket (%s)"%claim_b.get("message","")):return
	if not check(await wait_for(func():return own_view(alpha).get("card",false)==true and own_view(alpha).get("cards",0)==1 and own_view(alpha).get("claimed",false)==true and own_view(alpha).get("can_claim",true)==false and own_view(beta).get("cards",0)==1 and public_view(alpha).get("finished",0)==2),"Each client's own view shows its one card; public finished count is two"):return
	# ---- Raw record and tokens stay private ----
	for viewer in [alpha,beta]:
		if not check(not has_key(viewer.snapshot,Day.KEY),"A client snapshot never contains the raw %s record"%Day.KEY):return
		var seen:Dictionary=viewer.snapshot.get("players",{})
		for id in seen:
			if not check(not seen[id].has(Day.KEY),"Player entry %s carries no raw persimmon record"%id):return
		var text:=JSON.stringify(viewer.snapshot)
		if not check(not text.contains(PA) and not text.contains(PB),"Snapshots carry no raw token"):return
	for set_of in notices.values():
		for notice in set_of:
			var line:=JSON.stringify(notice)
			if not check(not line.contains(PA) and not line.contains(PB),"Notices carry no raw token"):return
	# ---- Save round trip between the years ----
	if not check(host.world.save(),"Host saves after year 2"):return
	var saved:=World.new()
	if not check(saved.load_world(path),"The completed save can be loaded"):return
	var loaded_record:Dictionary=saved.state.get(Day.KEY,{})
	if not check(not loaded_record.is_empty() and Day.valid(loaded_record,float(saved.state.time)),"Reload has the current validated event record"):return
	if not check(cards_of(loaded_record,PA)==[2] and cards_of(loaded_record,PB)==[2] and int(saved.state.players[PA].inventory.get(Day.REWARD,0))==1 and int(saved.state.players[PB].inventory.get(Day.REWARD,0))==1 and saved.state.players[PA].collection_acquired.has(Day.REWARD),"Reload: card [2] each, one basket each, acquisition kept"):return
	# ---- Year 3: annual card without a second basket; only the participant claims ----
	var year3:=stamp(3,OPEN_DAY,600.0)
	host.world.state.time=year3
	if not check(await wait_for(func():return snap_time(alpha)>=year3-0.5 and public_view(alpha).get("year",0)==3 and own_view(alpha).get("cards",0)==1 and public_view(alpha).get("trays",[1])==[0,0,0]),"Both clients reach year 3 autumn 11 09:xx; fresh board, cards kept"):return
	var rainy3:bool=World.WEATHER.at(year3,XR).raining
	var verb:="shelter" if rainy3 else "dry"
	var site:="shelter" if rainy3 else "racks"
	var winds:Array=Day.winds(3)
	for i in 3:
		at_site(host,PA,"prep")
		var prepped:Dictionary=await act(alpha,cell_of("prep"),"prep:%d"%i)
		if not check(prepped.get("ok")==true,"Year 3: Alpha prepares tray %d (%s)"%[i+1,prepped.get("message","")]):return
	if not rainy3:
		at_site(host,PA,"racks")
		var missing_rack:Dictionary=await act(alpha,cell_of("racks"),"dry:0")
		if not check(missing_rack.get("ok")==false and rec(host).trays==[1,1,1],"A rack direction is required before setting out the trays"):return
		var wrong_rack:Dictionary=await act(alpha,cell_of("racks"),"dry:0:%s"%[Day.RACKS[(Day.RACKS.find(winds[0])+1)%3]])
		if not check(wrong_rack.get("ok")==false and rec(host).trays==[1,1,1],"Year 3: the wrong rack direction is refused and does not lock the tray"):return
	for i in 3:
		at_site(host,PA,site)
		var extra:="%s:%d"%[verb,i]
		if not rainy3:extra+=":"+str(winds[i])
		var moved:Dictionary=await act(alpha,cell_of(site),extra)
		if not check(moved.get("ok")==true,"Year 3: Alpha %s tray %d (%s)"%[verb,i+1,moved.get("message","")]):return
	if not check(rec(host).done==true and rec(host).who.size()==1 and rec(host).earned.has(PA) and not rec(host).earned.has(PB),"Year 3 board done by Alpha alone; Beta did not take part"):return
	at_site(host,PB,"table")
	var no_part:Dictionary=await act(beta,cell_of("table"),"claim")
	if not check(no_part.get("ok")==false and cards_of(rec(host),PB)==[2] and baskets(host,PB)==1,"Beta cannot claim year 3 without taking part (%s)"%no_part.get("message","")):return
	at_site(host,PA,"table")
	var year3_claim:Dictionary=await act(alpha,cell_of("table"),"claim")
	if not check(year3_claim.get("ok")==true and year3_claim.get("message","")==Day.GOT_CARD and cards_of(rec(host),PA)==[2,3] and baskets(host,PA)==1,"Alpha's year 3 card joins the collection; still one lifetime basket (%s)"%year3_claim.get("message","")):return
	if not check(await wait_for(func():return own_view(alpha).get("cards",0)==2 and own_view(beta).get("cards",0)==1 and public_view(alpha).get("finished",0)==1),"Views: Alpha two cards, Beta one card, public finished one"):return
	if not check(not has_key(alpha.snapshot,Day.KEY) and not has_key(beta.snapshot,Day.KEY) and not JSON.stringify(beta.snapshot).contains(PA),"Raw record and tokens remain private through year 3"):return
	# ---- Normal shutdown, then reload into a fresh room ----
	var final_record:=board_json(host)
	if not check(host.world.save(),"Host saves before shutdown"):return
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	await create_timer(0.3).timeout
	var reopened:=World.new()
	if not check(reopened.load_world(path),"The room's save reloads after normal shutdown"):return
	var kept:Dictionary=reopened.state[Day.KEY]
	if not check(Day.valid(kept,float(reopened.state.time)) and cards_of(kept,PA)==[2,3] and cards_of(kept,PB)==[2] and kept.claimed.has(PA) and kept.claimed.has(PB) and int(reopened.state.players[PA].inventory.get(Day.REWARD,0))==1 and int(reopened.state.players[PB].inventory.get(Day.REWARD,0))==1 and reopened.state.players[PA].collection_acquired.has(Day.REWARD) and reopened.state.players[PB].collection_acquired.has(Day.REWARD),"Reload: cards [2,3] and [2], one basket each, acquisition and progress preserved"):return
	if not check(place_and_lift_basket(reopened),"The earned basket can be placed and recovered at home"):return
	var port2:=free_port()
	var host2:=make_session("XinpuHost2","xinpu-host")
	if not check(port2>0 and host2.host(port2,"新埔",path,ROOM,"127.0.0.1",true,"websocket")==OK,"A fresh room hosts the reloaded save"):return
	var alpha2:=make_session("AlphaBack",PA)
	if not check(alpha2.join("ws://127.0.0.1:%d"%port2,port2,"新埔客",ROOM)==OK,"Alpha reconnects to the reloaded room"):return
	if not check(await wait_for(func():return not alpha2.own_id.is_empty() and region_of(alpha2)==XR and own_view(alpha2).get("cards",0)==2),"Reconnected Alpha is in xinpu and sees both cards"):return
	if not check(own_view(alpha2).claimed==true and own_view(alpha2).card==true and own_view(alpha2).can_claim==false and baskets(host2,PA)==1 and acquired(host2,PA),"Reconnect: claim remains settled and one basket is available"):return
	if not check(board_json(host2)==final_record,"The board record is identical after normalizing saved numbers"):return
	at_site(host2,PA,"table")
	var late:Dictionary=await act(alpha2,cell_of("table"),"claim")
	if not check(late.get("ok")==false and baskets(host2,PA)==1 and board_json(host2)==final_record,"After reload a repeat claim is still refused"):return
	if not check(not has_key(alpha2.snapshot,Day.KEY) and not JSON.stringify(alpha2.snapshot).contains(PB),"Reloaded snapshot keeps the record and other tokens private"):return
	finish(0)

func place_and_lift_basket(world:World)->bool:
	world.save_path=""
	var player:Dictionary=world.state.players[PA]
	player.region=World.REGIONS.HOME
	for offset in 25:
		var tile:=Vector2i(48+offset%5,22+floori(float(offset)/5.0))
		var stand:=Vector2(tile+Vector2i.RIGHT)+Vector2(0.5,0.5)
		if not world.can_stand(stand):continue
		player.x=stand.x
		player.y=stand.y
		if not world.act(PA,"xinpu-place-%d"%offset,"build",tile,Day.REWARD).ok:continue
		if world.state.objects.get(World.key(tile),{}).get("type")!=Day.REWARD or int(player.inventory.get(Day.REWARD,0))!=0:return false
		return world.act(PA,"xinpu-lift","remove",tile,"").ok and int(player.inventory.get(Day.REWARD,0))==1
	return false
