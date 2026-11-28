extends "res://tests/test_dadaocheng_street_session.gd"
## 苑裡・灣麗編席日的伺服器整合：真實 loopback WS 專服（同機）+ 兩個隔離 client Session。
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true, board=true and chapter_one
## {shipped,watered}=true so the real chapter-one gate (TRANSIT.tea_unlocked) reads "complete"; nobody plays chapter one.
## Alpha and Beta are written straight into region "yuanli" at Yuanli.ARRIVAL with travel_book.visited={home,yuanli}
## (nobody rides the bus) and the world clock set to year 1, autumn 2 (OPEN_FIRST), 10:00. Later the clock is set to
## year 2, autumn 2, 10:00 for the two-master variant. Everything else goes through the real Session.perform path and
## World save/load: split sort + weave, forgiving wrong answers, duplicate index/row refusals, out-of-reach and
## wrong-region refusals, per-participant annual claim, lifetime coaster, inventory-full rollback, private view, reload.
## Host-side shortcuts, all explicit: the clock is advanced by writing host.world.state.time (forward only);
## players are moved by writing region/x/y on the host (walking is not under test); the full-bag case is made by
## writing the reward stack to its catalog limit on the host.
## The fixture save is the per-process user:// temp file removed in finish(); no player save is read or written.
const Day=World.YUANLI_DAY
const PA:="yuanli-net-alpha-4k9d"
const PB:="yuanli-net-beta-7m3q"
const XR:="yuanli"
const OPEN_DAY:=29

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("YUANLI_WEAVING_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

func stamp(year:int,day:int,minute:float)->float:
	return float((year-1)*56*1440+day*1440)+minute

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

func coasters(host:Session,token:String)->int:
	return int(host.world.state.players[token].inventory.get(Day.REWARD,0))

func acquired(host:Session,token:String)->bool:
	return host.world.state.players[token].get("collection_acquired",{}).has(Day.REWARD)

func cards_of(record:Dictionary,token:String)->Array:
	var years:Array=record.get("cards",{}).get(token,[])
	return years.map(func(year):return int(year))

func board(host:Session)->Dictionary:
	return Day.state_of(rec(host),float(host.world.state.time))

func board_json(host:Session)->String:
	return JSON.stringify(board(host))

## "<index>:<right bin>" for the bundle currently on the sorting rack.
func good_sort(host:Session,wrong:bool=false)->String:
	var b:=board(host)
	var idx:int=int(b.sorted)
	var right:String=Day.bin_for(Day.bundle_kind(int(b.year),int(b.stack_no),idx))
	var bin:=right
	if wrong:
		for candidate in Day.BINS:
			if candidate!=right:bin=candidate;break
	return "%d:%s"%[idx,bin]

func good_weave(host:Session,wrong:bool=false)->String:
	var b:=board(host)
	var row:int=int(b.loom.row)
	var move:=Day.pattern_move(int(b.year),int(b.loom.mat),row)
	if wrong:move="under" if move=="over" else "over"
	return "%d:%s"%[row,move]

## Alpha (or whoever) sorts three bundles; returns true when every call succeeded.
func sort_stack(host:Session,who:Session,token:String)->bool:
	for i in Day.STACK_BUNDLES:
		at_site(host,token,"sort")
		var reply:Dictionary=await act(who,cell_of("sort"),"sort:"+good_sort(host))
		if reply.get("ok")!=true:return false
	return true

func weave_mat(host:Session,who:Session,token:String)->bool:
	for i in Day.ROWS:
		at_site(host,token,"loom")
		var reply:Dictionary=await act(who,cell_of("loom"),"weave:"+good_weave(host))
		if reply.get("ok")!=true:return false
	return true

func run()->void:
	var t1:=stamp(1,OPEN_DAY,600.0)
	var t2:=stamp(2,OPEN_DAY,600.0)
	# ---- Contract ----
	if not check(Day.ACTION=="yuanli_weaving_day" and Day.REGION==XR and Day.OPEN_FIRST==OPEN_DAY and Day.VIEW_KEY=="own_yuanli_weaving_day" and Day.PUBLIC_KEY=="yuanli_weaving_day_public" and Day.REWARD=="yuanli_rush_coaster","Contract: World.YUANLI_DAY keys, region and OPEN_FIRST"):return
	if not check(Day.calendar(t1).phase=="open" and Day.calendar(t1).year==1 and Day.calendar(t2).phase=="open" and Day.calendar(t2).year==2,"Fixture times are open in year 1 and year 2"):return
	if not check(World.BUILD.has(Day.REWARD) and World.NAMES.get(Day.REWARD,"")==Day.REWARD_NAME,"Reward is a placeable item with a name"):return
	# ---- Fixture ----
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.board=true
	fixture.state.chapter_one.shipped=true
	fixture.state.chapter_one.watered=true
	fixture.state.time=t1
	for token in [PA,PB]:
		fixture.add_player(token,"苑裡客")
		var person:Dictionary=fixture.state.players[token]
		person.region=XR
		person.travel_book.visited[XR]=true
		person.x=Day.ARRIVAL.x
		person.y=Day.ARRIVAL.y
	if not check(World.TRANSIT.tea_unlocked(fixture.state) and World.TRANSIT.valid(fixture.state.players[PA].travel_book) and fixture.save(),"Save a world with chapter one complete and both players in yuanli at year 1 autumn 2 10:00"):return
	var seeded:=World.new()
	if not check(seeded.load_world(path) and seeded.state.players.size()==2 and seeded.state.players[PA].region==XR and absf(float(seeded.state.time)-t1)<1.0 and seeded.state.get(Day.KEY,{}).is_empty(),"Fixture loads: two players in yuanli, no weaving record yet"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("YuanliHost","yuanli-host")
	if not check(host.host(port,"苑裡",path,ROOM,"127.0.0.1",true,"websocket")==OK and host.world.save_path==path,"Start the dedicated WS room on the fixture"):return
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",PA)
	var beta:=make_session("Beta",PB)
	if not check(alpha.join(address,port,"苑裡客",ROOM)==OK and beta.join(address,port,"苑裡客",ROOM)==OK,"Join two isolated clients"):return
	if not check(await wait_for(func():return not alpha.own_id.is_empty() and not beta.own_id.is_empty() and region_of(alpha)==XR and region_of(beta)==XR and not own_view(alpha).is_empty() and not own_view(beta).is_empty() and not public_view(alpha).is_empty()),"Both clients are in yuanli and receive own + public weaving views"):return
	var players:Dictionary=host.world.state.players
	if not check(players.size()==2 and alpha.own_id!=beta.own_id,"Host holds exactly two players"):return
	var pub:=public_view(alpha)
	if not check(pub.year==1 and pub.phase=="open" and pub.prepared==0 and pub.finished==0 and pub.participants==0 and pub.masters==["阿蘭師"] and pub.pattern.id=="plain" and pub.bundle.has("kind_text") and pub.bundle.index==0 and pub.loom.active==false,"Year 1 public view: one master, plain pattern, first bundle shown, nothing prepared"):return
	if not check(own_view(alpha).participated==false and own_view(alpha).cards==[] and own_view(alpha).reward_claimed==false,"Alpha's own view is blank"):return
	# ---- Refusals leave record, bag and acquisition untouched ----
	var before_record:=JSON.stringify(rec(host))
	var before_bags:=JSON.stringify([players[PA].inventory,players[PB].inventory])
	var sort_ok:=good_sort(host)
	var refusals:Array=[
		["sort at the loom cell while standing at the sort rack",PA,"sort","sort",cell_of("loom"),"sort:"+sort_ok],
		["sort pinned to the sort cell while standing at the loom (out of reach)",PA,"loom","sort",cell_of("sort"),"sort:"+sort_ok],
		["sort from the guide, remote from the rack",PA,"guide","sort",cell_of("sort"),"sort:"+sort_ok],
		["claim at the loom cell",PA,"loom","claim",cell_of("loom"),"claim"],
		["claim from the sort rack, remote from the rack",PA,"sort","claim",cell_of("rack"),"claim"],
		["bad bin name",PA,"sort","sort",cell_of("sort"),"sort:0:nope"],
		["bad bundle index",PA,"sort","sort",cell_of("sort"),"sort:9:weave"],
		["unknown verb",PA,"sort","plant",cell_of("sort"),"plant:0"],
		["wrong bin (forgiving hint)",PA,"sort","sort",cell_of("sort"),"sort:"+good_sort(host,true)],
		["warp without any prepared stack",PB,"loom","warp",cell_of("loom"),"warp"],
		["weave with nothing on the loom",PB,"loom","weave",cell_of("loom"),"weave:0:over"],
		["claim before taking part",PB,"rack","claim",cell_of("rack"),"claim"],
	]
	for entry in refusals:
		var who:Session=alpha if entry[1]==PA else beta
		at_site(host,entry[1],entry[2])
		var reply:Dictionary=await act(who,entry[4],entry[5])
		if not check(reply.get("ok")==false and JSON.stringify(rec(host))==before_record and JSON.stringify([players[PA].inventory,players[PB].inventory])==before_bags and not acquired(host,PA) and not acquired(host,PB),"Refused with no state change: %s (%s)"%[entry[0],reply.get("message","")]):return
	# Forgiving wrong-bin hint is a real sentence, not a generic failure.
	at_site(host,PA,"sort")
	var hint:Dictionary=await act(alpha,cell_of("sort"),"sort:"+good_sort(host,true))
	if not check(hint.get("ok")==false and str(hint.get("message","")).contains("再試一次"),"A wrong bin answers with a forgiving retry hint (%s)"%hint.get("message","")):return
	# ---- Wrong region ----
	players[PB].region=World.REGIONS.HOME
	place(host,PB,Vector2(36.5,34.5))
	if not check(await wait_for(func():return region_of(beta)==World.REGIONS.HOME),"Beta is posed at home for the region check"):return
	var wrong:Dictionary=await act(beta,cell_of("sort"),"sort:"+sort_ok)
	if not check(wrong.get("ok")==false and JSON.stringify(rec(host))==before_record,"Sorting outside yuanli is rejected and changes nothing (%s)"%wrong.get("message","")):return
	if not check(not beta.snapshot.has(Day.VIEW_KEY) and not beta.snapshot.has(Day.PUBLIC_KEY),"Beta's home snapshot carries no weaving views"):return
	players[PB].region=XR
	at_site(host,PB,"sort")
	if not check(await wait_for(func():return region_of(beta)==XR and not own_view(beta).is_empty()),"Beta is back in yuanli with the view restored"):return
	# ---- Split sort: alpha bundle 0, beta duplicate refused, beta bundle 1, alpha bundle 2 ----
	at_site(host,PA,"sort")
	var first_arg:=good_sort(host)
	var s0:Dictionary=await act(alpha,cell_of("sort"),"sort:"+first_arg)
	if not check(s0.get("ok")==true and board(host).sorted==1 and board(host).who.has(PA),"Alpha sorts bundle 1 into the right bin (%s)"%s0.get("message","")):return
	at_site(host,PB,"sort")
	var after_first:=JSON.stringify(rec(host))
	var dup:Dictionary=await act(beta,cell_of("sort"),"sort:"+first_arg)
	if not check(dup.get("ok")==false and dup.get("message","")==Day.SORT_DUP and JSON.stringify(rec(host))==after_first,"Beta sorting the same bundle index is refused as already done (%s)"%dup.get("message","")):return
	var s1:Dictionary=await act(beta,cell_of("sort"),"sort:"+good_sort(host))
	at_site(host,PA,"sort")
	var s2:Dictionary=await act(alpha,cell_of("sort"),"sort:"+good_sort(host))
	if not check(s1.get("ok")==true and s2.get("ok")==true and board(host).prepared==1 and board(host).sorted==0 and board(host).stack_no==1 and board(host).who.size()==2,"Beta sorts bundle 2, Alpha bundle 3: one stack prepared, two participants"):return
	if not check(await wait_for(func():return public_view(alpha).get("prepared",0)==1 and public_view(alpha).get("participants",0)==2 and own_view(beta).get("participated",false)==true),"Clients see one prepared stack, two participants"):return
	# ---- Warp (Beta) + weave split with wrong-answer / duplicate-row refusals ----
	at_site(host,PB,"loom")
	var warp:Dictionary=await act(beta,cell_of("loom"),"warp")
	if not check(warp.get("ok")==true and board(host).loom.active==true and board(host).prepared==0 and board(host).loom.row==0,"Beta puts a stack on the loom"):return
	at_site(host,PA,"loom")
	var again:Dictionary=await act(alpha,cell_of("loom"),"warp")
	if not check(again.get("ok")==false and again.get("message","")==Day.LOOM_BUSY,"A second warp while a mat is on the loom is refused"):return
	var mid:=JSON.stringify(rec(host))
	var wrong_move:Dictionary=await act(alpha,cell_of("loom"),"weave:"+good_weave(host,true))
	if not check(wrong_move.get("ok")==false and str(wrong_move.get("message","")).length()>4 and JSON.stringify(rec(host))==mid,"A wrong move is a gentle refusal and leaves the loom unchanged (%s)"%wrong_move.get("message","")):return
	var row0:=good_weave(host)
	var w0:Dictionary=await act(alpha,cell_of("loom"),"weave:"+row0)
	at_site(host,PB,"loom")
	var dup_row:Dictionary=await act(beta,cell_of("loom"),"weave:"+row0)
	if not check(w0.get("ok")==true and dup_row.get("ok")==false and dup_row.get("message","")==Day.ROW_DONE and board(host).loom.row==1,"Alpha weaves row 1; the same row again is refused"):return
	for row in range(1,Day.ROWS):
		var weaver:Session=beta if row%2==1 else alpha
		var token:=PB if row%2==1 else PA
		at_site(host,token,"loom")
		var woven:Dictionary=await act(weaver,cell_of("loom"),"weave:"+good_weave(host))
		if not check(woven.get("ok")==true,"Row %d woven (%s)"%[row+1,woven.get("message","")]):return
	var done:=board(host)
	if not check(done.loom.active==false and done.finished==1 and done.earned.get(PA)==1 and done.earned.get(PB)==1 and done.cards.is_empty(),"Mat finished: both participants earned year 1, no card yet"):return
	if not check(coasters(host,PA)==0 and coasters(host,PB)==0 and not acquired(host,PA) and not acquired(host,PB),"Nothing acquired before claiming"):return
	if not check(await wait_for(func():return own_view(alpha).get("earned",false)==true and own_view(alpha).get("can_claim",false)==true and own_view(beta).get("can_claim",false)==true and public_view(alpha).get("finished",0)==1),"Both clients may claim; public finished count is one"):return
	# ---- Claim: remote refused, full bag rolls back, then claim; lifetime coaster once ----
	at_site(host,PA,"loom")
	var done_record:=JSON.stringify(rec(host))
	var remote:Dictionary=await act(alpha,cell_of("rack"),"claim")
	if not check(remote.get("ok")==false and JSON.stringify(rec(host))==done_record and coasters(host,PA)==0,"Claim from the loom, remote from the rack, is refused"):return
	var limit:=World.ITEM_CATALOG.stack_limit(Day.REWARD)
	if not check(limit>=1,"Reward item has a positive stack limit"):return
	players[PB].inventory[Day.REWARD]=limit
	at_site(host,PB,"rack")
	var full_record:=JSON.stringify(rec(host))
	var full_world:=JSON.stringify(host.world.state.players[PB])
	var full:Dictionary=await act(beta,cell_of("rack"),"claim")
	if not check(full.get("ok")==false and JSON.stringify(rec(host))==full_record and JSON.stringify(host.world.state.players[PB])==full_world and rec(host).earned.has(PB) and not rec(host).cards.has(PB) and not rec(host).claimed.has(PB),"A full reward stack refuses the claim and the record rolls back (%s)"%full.get("message","")):return
	players[PB].inventory.erase(Day.REWARD)
	at_site(host,PA,"rack")
	var claim_a:Dictionary=await act(alpha,cell_of("rack"),"claim")
	if not check(claim_a.get("ok")==true and claim_a.get("message","")==Day.GOT_FIRST,"Alpha's first claim gives the card and coaster (%s)"%claim_a.get("message","")):return
	if not check(cards_of(rec(host),PA)==[1] and rec(host).claimed.has(PA) and not rec(host).earned.has(PA) and rec(host).earned.has(PB) and coasters(host,PA)==1 and acquired(host,PA) and coasters(host,PB)==0 and not acquired(host,PB),"Only Alpha holds card [1], one coaster and the acquisition; Beta still earned and unpaid"):return
	var claim_again:Dictionary=await act(alpha,cell_of("rack"),"claim")
	if not check(claim_again.get("ok")==false and claim_again.get("message","")==Day.CARD_HAVE and cards_of(rec(host),PA)==[1] and coasters(host,PA)==1,"Alpha cannot claim twice in year 1 (%s)"%claim_again.get("message","")):return
	at_site(host,PB,"rack")
	var claim_b:Dictionary=await act(beta,cell_of("rack"),"claim")
	if not check(claim_b.get("ok")==true and claim_b.get("message","")==Day.GOT_FIRST and cards_of(rec(host),PB)==[1] and coasters(host,PB)==1 and acquired(host,PB),"Beta claims his own card and coaster after emptying his bag (%s)"%claim_b.get("message","")):return
	if not check(await wait_for(func():return own_view(alpha).get("card_this_year",false)==true and own_view(alpha).get("cards",[])==[1] and own_view(alpha).get("reward_claimed",false)==true and own_view(alpha).get("can_claim",true)==false and own_view(beta).get("cards",[])==[1]),"Each client's own view shows its one card"):return
	# ---- Raw record and tokens stay private ----
	for viewer in [alpha,beta]:
		if not check(not has_key(viewer.snapshot,Day.KEY),"A client snapshot never contains the raw %s record"%Day.KEY):return
		var seen:Dictionary=viewer.snapshot.get("players",{})
		for id in seen:
			if not check(not seen[id].has(Day.KEY),"Player entry %s carries no raw weaving record"%id):return
		var text:=JSON.stringify(viewer.snapshot)
		if not check(not text.contains(PA) and not text.contains(PB),"Snapshots carry no raw token"):return
	for set_of in notices.values():
		for notice in set_of:
			var line:=JSON.stringify(notice)
			if not check(not line.contains(PA) and not line.contains(PB),"Notices carry no raw token"):return
	# ---- Save round trip: cards persist, no re-grant ----
	if not check(host.world.save(),"Host saves after year 1"):return
	var saved:=World.new()
	if not check(saved.load_world(path),"The completed save can be loaded"):return
	var loaded_record:Dictionary=saved.state.get(Day.KEY,{})
	if not check(not loaded_record.is_empty() and Day.valid(loaded_record,float(saved.state.time)),"Reload has the validated weaving record"):return
	if not check(cards_of(loaded_record,PA)==[1] and cards_of(loaded_record,PB)==[1] and int(saved.state.players[PA].inventory.get(Day.REWARD,0))==1 and int(saved.state.players[PB].inventory.get(Day.REWARD,0))==1 and saved.state.players[PA].collection_acquired.has(Day.REWARD),"Reload: card [1] each, one coaster each, acquisition kept"):return
	# ---- Year 2: two masters, different patterns per mat; Alpha does everything alone ----
	host.world.state.time=t2
	if not check(await wait_for(func():return snap_time(alpha)>=t2-0.5 and public_view(alpha).get("year",0)==2 and own_view(alpha).get("cards",[])==[1] and public_view(alpha).get("prepared",1)==0),"Both clients reach year 2 autumn 2 10:xx; fresh board, cards kept"):return
	var pub2:=public_view(alpha)
	if not check(pub2.masters.size()==2 and pub2.pattern.id=="herringbone" and pub2.pattern.master=="秀枝姨","Year 2 shows two masters and the first mat's pattern (人字紋)"):return
	if not check(await sort_stack(host,alpha,PA) and await sort_stack(host,alpha,PA),"Year 2: Alpha alone sorts two stacks"):return
	if not check(board(host).prepared==2,"Two stacks are prepared"):return
	at_site(host,PA,"loom")
	if not check((await act(alpha,cell_of("loom"),"warp")).get("ok")==true and board(host).loom.mat==0,"Year 2: first mat goes on the loom (mat 0)"):return
	var rows0:Array=Day.pattern(2,0).rows
	if not check(await weave_mat(host,alpha,PA) and board(host).finished==1,"Year 2: Alpha weaves the first mat alone"):return
	at_site(host,PA,"loom")
	if not check((await act(alpha,cell_of("loom"),"warp")).get("ok")==true and board(host).loom.mat==1,"Year 2: second mat goes on the loom (mat 1)"):return
	if not check(await wait_for(func():return public_view(alpha).get("pattern",{}).get("id","")=="return" and public_view(alpha).get("pattern",{}).get("master","")=="阿蘭師"),"Public view switches to the other master's pattern (回字紋)"):return
	if not check(Day.pattern(2,1).rows!=rows0,"The second mat's rows differ from the first"):return
	if not check(await weave_mat(host,alpha,PA) and board(host).finished==2,"Year 2: Alpha weaves the second mat alone"):return
	if not check(rec(host).earned.has(PA) and not rec(host).earned.has(PB) and board(host).who.size()==1,"Year 2: only Alpha took part and earned"):return
	at_site(host,PB,"rack")
	var no_part:Dictionary=await act(beta,cell_of("rack"),"claim")
	if not check(no_part.get("ok")==false and cards_of(rec(host),PB)==[1] and coasters(host,PB)==1,"Beta cannot claim year 2 without taking part (%s)"%no_part.get("message","")):return
	at_site(host,PA,"rack")
	var year2_claim:Dictionary=await act(alpha,cell_of("rack"),"claim")
	if not check(year2_claim.get("ok")==true and year2_claim.get("message","")==Day.GOT_CARD and cards_of(rec(host),PA)==[1,2] and coasters(host,PA)==1,"Alpha's year 2 card joins the collection; still one lifetime coaster (%s)"%year2_claim.get("message","")):return
	if not check(await wait_for(func():return own_view(alpha).get("cards",[])==[1,2] and own_view(beta).get("cards",[])==[1]),"Views: Alpha two cards, Beta one card"):return
	if not check(not has_key(alpha.snapshot,Day.KEY) and not has_key(beta.snapshot,Day.KEY) and not JSON.stringify(beta.snapshot).contains(PA),"Raw record and tokens remain private through year 2"):return
	# ---- Normal shutdown, then reload into a fresh room ----
	var final_record:=board_json(host)
	if not check(host.world.save(),"Host saves before shutdown"):return
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	await create_timer(0.3).timeout
	var reopened:=World.new()
	if not check(reopened.load_world(path),"The room's save reloads after normal shutdown"):return
	var kept:Dictionary=reopened.state[Day.KEY]
	if not check(Day.valid(kept,float(reopened.state.time)) and cards_of(kept,PA)==[1,2] and cards_of(kept,PB)==[1] and kept.claimed.has(PA) and kept.claimed.has(PB) and int(reopened.state.players[PA].inventory.get(Day.REWARD,0))==1 and int(reopened.state.players[PB].inventory.get(Day.REWARD,0))==1 and reopened.state.players[PA].collection_acquired.has(Day.REWARD),"Reload: cards [1,2] and [1], one coaster each, acquisition kept"):return
	if not check(place_and_lift_coaster(reopened),"The earned coaster can be placed and recovered at home"):return
	var port2:=free_port()
	var host2:=make_session("YuanliHost2","yuanli-host")
	if not check(port2>0 and host2.host(port2,"苑裡",path,ROOM,"127.0.0.1",true,"websocket")==OK,"A fresh room hosts the reloaded save"):return
	var alpha2:=make_session("AlphaBack",PA)
	if not check(alpha2.join("ws://127.0.0.1:%d"%port2,port2,"苑裡客",ROOM)==OK,"Alpha reconnects to the reloaded room"):return
	if not check(await wait_for(func():return not alpha2.own_id.is_empty() and region_of(alpha2)==XR and own_view(alpha2).get("cards",[])==[1,2]),"Reconnected Alpha is in yuanli and sees both cards"):return
	if not check(own_view(alpha2).reward_claimed==true and own_view(alpha2).card_this_year==true and own_view(alpha2).can_claim==false and coasters(host2,PA)==1 and acquired(host2,PA),"Reconnect: claim remains settled and one coaster is available"):return
	if not check(board_json(host2)==final_record,"The record is identical after normalizing saved numbers"):return
	at_site(host2,PA,"rack")
	var late:Dictionary=await act(alpha2,cell_of("rack"),"claim")
	if not check(late.get("ok")==false and coasters(host2,PA)==1 and board_json(host2)==final_record,"After reload a repeat claim is refused and nothing is re-granted"):return
	if not check(not has_key(alpha2.snapshot,Day.KEY) and not JSON.stringify(alpha2.snapshot).contains(PB),"Reloaded snapshot keeps the record and other tokens private"):return
	finish(0)

func place_and_lift_coaster(world:World)->bool:
	world.save_path=""
	var player:Dictionary=world.state.players[PA]
	player.region=World.REGIONS.HOME
	for offset in 25:
		var tile:=Vector2i(48+offset%5,22+floori(float(offset)/5.0))
		var stand:=Vector2(tile+Vector2i.RIGHT)+Vector2(0.5,0.5)
		if not world.can_stand(stand):continue
		player.x=stand.x
		player.y=stand.y
		if not world.act(PA,"yuanli-place-%d"%offset,"build",tile,Day.REWARD).ok:continue
		if world.state.objects.get(World.key(tile),{}).get("type")!=Day.REWARD or int(player.inventory.get(Day.REWARD,0))!=0:return false
		return world.act(PA,"yuanli-lift","remove",tile,"").ok and int(player.inventory.get(Day.REWARD,0))==1
	return false
