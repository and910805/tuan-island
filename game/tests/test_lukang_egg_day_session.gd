extends "res://tests/test_dadaocheng_street_session.gd"
## 彰化鹿港・午時立蛋的伺服器整合：真實 loopback WS 專服（同機）+ 四個隔離 client Session。
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true; three players are written at the Tianwei transfer
## point with travel_book.visited={home,tianwei}; all three get the flower letter / route progression from
## test_dongshi_harbor_session.seed_salt_access (flower_open). The world clock is set
## host-side (forward only) to year 1, summer 5 (day 18) 09:00 and advanced by writing host.world.state.time. The host
## monotonic clock is driven by writing host.world.lukang_ms_override (the standard 90 s limit is not waited for).
## Everything else goes through the real Session.perform path: the Tianwei -> lukang shuttle (real "transit" action),
## start / nudge / settle / cancel / taste, refusals, disconnect/rejoin, World save/load and the trips home. Host-side
## shortcuts, all explicit: players are moved by writing x/y; Alpha/Beta/Gamma solve the egg by reading the host's
## runtime attempt (target/tilt) to know how many nudges to send. Fixture saves are per-process user:// temp files.
const Day=World.LUKANG_EGG_DAY
const SaltFixture=preload("res://tests/test_dongshi_harbor_session.gd")
const PA:="lukang-net-alpha-4c8d"
const PB:="lukang-net-beta-7h2q"
const PC:="lukang-net-gamma-3v9k"
const LR:="lukang"
const TW:="tianwei"
var old_path:="user://lukang-old-%d.json"%OS.get_process_id()
var results:Dictionary={}

func finish(code:int)->void:
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(old_path+suffix):DirAccess.remove_absolute(old_path+suffix)
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("LUKANG_EGG_DAY_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

func stamp(year:int,day:int,minute:float)->float:
	return float((year-1)*56*1440+day*1440)+minute

func watch(session:Session)->Session:
	results[session]={}
	session.action_completed.connect(func(sequence:int,_action:String,result:Dictionary):results[session][sequence]=result)
	return session

func act(session:Session,cell:Vector2i,extra:String,action:String=Day.ACTION)->Dictionary:
	await create_timer(0.15).timeout
	var sequence:=session.perform(action,cell,extra)
	if not await wait_for(func():return results[session].has(sequence)):return {"ok":null,"message":"no completion"}
	return results[session][sequence]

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

func clock(host:Session,t:float,viewers:Array)->bool:
	if float(host.world.state.time)>t:return false
	host.world.state.time=t
	return await wait_for(func():return viewers.all(func(v):return snap_time(v)>=t))

func has_key(value:Variant,name:String)->bool:
	if value is Dictionary:
		for entry in value:
			if (str(entry)==name and value[entry] is Dictionary) or has_key(value[entry],name):return true
	elif value is Array:
		for item in value:
			if has_key(item,name):return true
	return false

func at_cell(host:Session,token:String,cell:Vector2i)->void:
	# Site cells (tables, stall, gong, board) are solid props: stand one cell south of them, still inside REACH.
	place(host,token,Vector2(cell)+(Vector2(0.5,1.5) if Day.site_at(cell)!="" else Vector2(0.5,0.5)))

func ms(host:Session,value:int)->void:
	host.world.lukang_ms_override=value

func gap_of(host:Session,token:String)->int:
	var a:Dictionary=host.world.lukang_attempts[token]
	return int(a.target)-int(a.tilt)

## Nudge (real actions) until |target - tilt| <= stop_at, never overshooting.
func nudge_to(session:Session,host:Session,token:String,cell:Vector2i,stop_at:int)->bool:
	while absi(gap_of(host,token))>stop_at:
		var g:=gap_of(host,token)
		var step:int=clampi(g,-2,2)
		if absi(g)==stop_at+1 and absi(step)==2:step=signi(g)
		var r:Dictionary=await act(session,cell,"nudge:%d"%step)
		if r.get("ok")!=true:return false
	return true

func solve(session:Session,host:Session,token:String,table:String,mode:String,t0:int,elapsed:int)->Dictionary:
	var cell:Vector2i=Day.SITE_CELLS[table]
	at_cell(host,token,cell)
	ms(host,t0)
	var r:Dictionary=await act(session,cell,"start:%s:%s"%[table,mode])
	if r.get("ok")!=true:return r
	if not await nudge_to(session,host,token,cell,0):return {"ok":false,"message":"nudge failed"}
	ms(host,t0+elapsed)
	return await act(session,cell,"settle")

func travel_in(host:Session,session:Session,token:String,tianwei:Vector2i)->bool:
	at_cell(host,token,tianwei)
	var reply:Dictionary=await hop(session,tianwei,LR)
	if reply.get("ok")!=true:return false
	return await wait_for(func():return region_of(session)==LR and not own_view(session).is_empty() and not public_view(session).is_empty())

func travel_out(host:Session,session:Session,token:String)->bool:
	at_cell(host,token,Day.STATION)
	var reply:Dictionary=await hop(session,Day.STATION,TW)
	return reply.get("ok")==true and await wait_for(func():return region_of(session)==TW)

func run()->void:
	var t_invite:=stamp(1,Day.MAIN_DAY,540.0)
	var t_open:=stamp(1,Day.MAIN_DAY,630.0)
	var t_gong:=stamp(1,Day.MAIN_DAY,730.0)
	var t_late:=stamp(1,Day.MAIN_DAY,930.0)
	var t_grace:=stamp(1,Day.MAIN_DAY,970.0)
	var t_after:=stamp(1,Day.MAIN_DAY,991.0)
	var t_makeup:=stamp(1,Day.MAKEUP_DAY,660.0)
	var t_closed:=stamp(1,Day.MAKEUP_DAY+1,720.0)
	var t_year2:=stamp(2,Day.MAIN_DAY,720.0)
	var tianwei:Vector2i=World.TRANSIT.points(TW).transfer.cell
	var here_msg:String=World.fail("先從田尾花圃搭花鄉接駁到鹿港老街。").message
	var near_msg:String=World.fail("走近立蛋桌或試飲攤。").message
	# ---- Contract ----
	if not check(Day.ACTION=="lukang_egg_day" and Day.REGION==LR and Day.calendar(t_invite).phase=="invite" and Day.calendar(t_open).phase=="open" and Day.calendar(t_gong).gong and Day.calendar(t_grace).phase=="interval" and Day.calendar(t_makeup).phase=="makeup" and Day.calendar(t_closed).phase=="closed" and Day.calendar(t_year2).year==2,"Contract: keys, region, fixture clocks"):return
	if not check(World.REGIONS.protected(Day.SITE_CELLS.west,LR) and World.TRANSIT.points(LR).shuttle.cell==Day.STATION and LR in World.TRANSIT.points(TW).transfer.links,"Contract: lukang protected; shuttle station; tianwei links lukang"):return
	# ---- Fixture ----
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.time=t_invite
	for token in [PA,PB,PC]:fixture.add_player(token,"鹿港客")
	SaltFixture.seed_salt_access(fixture,[PA,PB,PC])
	for token in [PA,PB,PC]:
		var person:Dictionary=fixture.state.players[token]
		person.region=TW
		person.travel_book.visited[TW]=true
		person.x=float(tianwei.x)+0.5
		person.y=float(tianwei.y)+0.5
	fixture.state.regions.erase(LR)
	fixture.state.erase(Day.KEY)
	if not check(World.FLOWER_NURSERY.route_open(fixture.state,PA) and fixture.save(),"Save a world: three flower-open players at Tianwei; no lukang layer or record"):return
	var seeded:=World.new()
	if not check(seeded.load_world(path) and seeded.state.regions.has(LR) and not seeded.state.has(Day.KEY) and seeded.lukang_attempts.is_empty(),"Old save loads: lukang layer fresh, no record, no attempts"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("LukangHost","lukang-host")
	if not check(host.host(port,"鹿港",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start the dedicated WS room on the fixture"):return
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=watch(make_session("Alpha",PA))
	var beta:=watch(make_session("Beta",PB))
	var gamma:=watch(make_session("Gamma",PC))
	if not check(alpha.join(address,port,"鹿港客",ROOM)==OK and beta.join(address,port,"鹿港客",ROOM)==OK and gamma.join(address,port,"鹿港客",ROOM)==OK,"Join three isolated clients"):return
	if not check(await wait_for(func():return not alpha.own_id.is_empty() and not beta.own_id.is_empty() and not gamma.own_id.is_empty() and region_of(alpha)==TW and region_of(gamma)==TW),"All clients are at Tianwei"):return
	var players:Dictionary=host.world.state.players
	ms(host,1000000)
	# ---- Wrong region ----
	at_cell(host,PC,Day.SITE_CELLS.west)
	var wrong:Dictionary=await act(gamma,Day.SITE_CELLS.west,"start:west:standard")
	if not check(wrong.get("ok")==false and str(wrong.message)==here_msg and not host.world.state.has(Day.KEY) and host.world.lukang_attempts.is_empty(),"Starting from Tianwei is refused with the shuttle hint (%s)"%wrong.get("message","")):return
	var wrong_t:Dictionary=await act(gamma,Day.SITE_CELLS.taste,"taste")
	if not check(wrong_t.get("ok")==false and not host.world.state.has(Day.KEY) and not gamma.snapshot.has(Day.VIEW_KEY) and not gamma.snapshot.has(Day.PUBLIC_KEY),"Taste from Tianwei refused; no lukang views in the Tianwei snapshot"):return
	# ---- Real shuttle Tianwei -> lukang ----
	if not check(await travel_in(host,alpha,PA,tianwei) and await travel_in(host,beta,PB,tianwei) and await travel_in(host,gamma,PC,tianwei),"Alpha, Beta, Gamma ride the real Tianwei -> lukang shuttle and receive own + public views"):return
	if not check(players[PA].region==LR and Vector2(float(players[PA].x),float(players[PA].y)).distance_to(Day.ARRIVAL)<=3.0 and World.TRANSIT.valid(players[PA].travel_book) and players[PA].travel_book.visited.has(LR),"Alpha arrives near the lukang arrival with a valid travel book"):return
	var pub:=public_view(alpha)
	if not check(pub.phase=="invite" and not pub.festival and not pub.gong and pub.year==1 and pub.host.id=="xiuzhi" and pub.tables.west.playing==0 and pub.tasted==0 and own_view(alpha).phase=="invite" and own_view(alpha).stamp_this_year==false,"Invite-phase views: not festival, nothing played, no stamp"):return
	# ---- Not open yet ----
	at_cell(host,PA,Day.SITE_CELLS.west)
	var early:Dictionary=await act(alpha,Day.SITE_CELLS.west,"start:west:standard")
	if not check(early.get("ok")==false and str(early.message)==Day.NOT_OPEN and host.world.lukang_attempts.is_empty() and not host.world.state.has(Day.KEY),"Starting before 10:00 is refused (%s)"%early.get("message","")):return
	at_cell(host,PC,Day.SITE_CELLS.taste)
	var early_t:Dictionary=await act(gamma,Day.SITE_CELLS.taste,"taste")
	if not check(early_t.get("ok")==false and not host.world.state.has(Day.KEY),"Taste before 10:00 is refused"):return
	if not check(await clock(host,t_open,[alpha,beta,gamma]) and await wait_for(func():return public_view(alpha).get("phase","")=="open" and public_view(alpha).get("festival",false)==true),"Advance to 10:30: views show the festival open"):return
	# ---- Refusals leave record and attempts untouched ----
	at_cell(host,PA,Day.SITE_CELLS.west)
	var refusals:Array=[
		["wrong cell for the table",Day.SITE_CELLS.east,"start:west:standard"],
		["board cell",Day.SITE_CELLS.board,"start:west:standard"],
		["taste cell for a table",Day.SITE_CELLS.taste,"start:west:assisted"],
		["unknown table",Day.SITE_CELLS.west,"start:north:standard"],
		["unknown mode",Day.SITE_CELLS.west,"start:west:fast"],
		["missing mode",Day.SITE_CELLS.west,"start:west"],
		["settle with no attempt",Day.SITE_CELLS.west,"settle"],
		["nudge with no attempt",Day.SITE_CELLS.west,"nudge:1"],
		["nudge out of range",Day.SITE_CELLS.west,"nudge:3"],
		["taste at a table",Day.SITE_CELLS.west,"taste"],
		["bad verb",Day.SITE_CELLS.west,"dance:west"],
	]
	for entry in refusals:
		var reply:Dictionary=await act(alpha,entry[1],entry[2])
		if not check(reply.get("ok")==false and not host.world.state.has(Day.KEY) and host.world.lukang_attempts.is_empty(),"Refused, nothing written: %s (%s)"%[entry[0],reply.get("message","")]):return
	var wrong_cell:Dictionary=await act(alpha,Day.SITE_CELLS.east,"start:west:standard")
	if not check(str(wrong_cell.message)==near_msg,"Wrong-cell start gets the walk-closer hint (%s)"%wrong_cell.get("message","")):return
	place(host,PA,Vector2(30.5,40.5))
	var far:Dictionary=await act(alpha,Day.SITE_CELLS.west,"start:west:standard")
	if not check(far.get("ok")==false and str(far.message)==near_msg and host.world.lukang_attempts.is_empty(),"Out of reach of the table is refused (%s)"%far.get("message","")):return
	# ---- A (standard) and B (assisted) on the SAME table ----
	at_cell(host,PA,Day.SITE_CELLS.west)
	at_cell(host,PB,Day.SITE_CELLS.west)
	ms(host,2000000)
	var r:Dictionary=await act(alpha,Day.SITE_CELLS.west,"start:west:standard")
	if not check(r.get("ok")==true and r.get("event")=="start" and host.world.lukang_attempts.has(PA) and host.world.lukang_attempts[PA].mode=="standard","Alpha starts the west table, standard (%s)"%r.get("message","")):return
	r=await act(beta,Day.SITE_CELLS.west,"start:west:assisted")
	if not check(r.get("ok")==true and r.get("event")=="start" and host.world.lukang_attempts[PB].mode=="assisted" and host.world.lukang_attempts[PB].table=="west" and host.world.lukang_attempts[PA].table=="west","Beta starts the same table, assisted"):return
	if not check(await wait_for(func():return public_view(alpha).get("tables",{}).get("west",{}).get("playing",0)==2 and own_view(alpha).get("attempt",{}).get("mode","")=="standard" and own_view(beta).get("attempt",{}).get("mode","")=="assisted"),"Both see two players at the west table; each own view shows their own mode"):return
	var tilt_b:int=host.world.lukang_attempts[PB].tilt
	var tilt_a:int=host.world.lukang_attempts[PA].tilt
	r=await act(alpha,Day.SITE_CELLS.west,"nudge:1")
	if not check(r.get("ok")==true and r.get("event")=="nudge" and host.world.lukang_attempts[PA].tilt==tilt_a+1 and host.world.lukang_attempts[PA].nudges==1 and host.world.lukang_attempts[PB].tilt==tilt_b and host.world.lukang_attempts[PB].nudges==0,"Alpha's nudge changes only Alpha's egg (isolated attempts)"):return
	if not check(await wait_for(func():return own_view(alpha).get("attempt",{}).get("nudges",-1)==1 and own_view(beta).get("attempt",{}).get("nudges",-1)==0 and own_view(alpha).get("attempt",{}).get("remaining_ms",0)>0),"Own views follow: Alpha nudges 1, Beta nudges 0, standard has remaining time"):return
	if not check(own_view(beta).attempt.limit_ms==0 and own_view(beta).attempt.remaining_ms==-1 and own_view(beta).attempt.tolerance==1 and own_view(alpha).attempt.tolerance==0,"Assisted is untimed with tolerance 1; standard tolerance 0"):return
	if not check(not has_key(alpha.snapshot,"lukang_attempts") and not has_key(beta.snapshot,Day.KEY) and not JSON.stringify(public_view(beta)).contains("target"),"Public view carries no attempt data; no raw record in snapshots"):return
	# ---- Miss keeps the attempt; tolerance 0 for standard ----
	if not check(await nudge_to(alpha,host,PA,Day.SITE_CELLS.west,1),"Alpha nudges to within one notch"):return
	var gap:=gap_of(host,PA)
	if gap==0:
		r=await act(alpha,Day.SITE_CELLS.west,"nudge:1")
	var snap_rec:=JSON.stringify(rec(host))
	r=await act(alpha,Day.SITE_CELLS.west,"settle")
	if not check(r.get("ok")==false and r.get("event")=="miss" and str(r.message).contains("一點") and host.world.lukang_attempts.has(PA) and JSON.stringify(rec(host))==snap_rec,"Standard settle one notch off misses with a hint; attempt kept; record unchanged (%s)"%r.get("message","")):return
	# ---- Alpha succeeds: stamp + woodfish event ----
	if not check(await nudge_to(alpha,host,PA,Day.SITE_CELLS.west,0),"Alpha nudges onto the line"):return
	ms(host,2012300)
	r=await act(alpha,Day.SITE_CELLS.west,"settle")
	if not check(r.get("ok")==true and r.get("event")=="stamp" and r.get("stamp")==true and Day.cue(str(r.event))==Day.WOODFISH_CUE and str(r.message).contains("12.3") and not host.world.lukang_attempts.has(PA),"Alpha settles: stamp event with the woodfish cue, 12.3 s, attempt discarded (%s)"%r.get("message","")):return
	var entry_a:Dictionary=rec(host).log[PA]["1"]
	if not check(rec(host).tables.west.balanced==1 and rec(host).tables.east.balanced==0 and entry_a.balanced and not entry_a.tasted and entry_a.mode=="standard" and entry_a.elapsed_ms==12300 and entry_a.table=="west" and Day.valid(rec(host),float(host.world.state.time)),"Record: west balanced 1, Alpha standard 12300 ms, valid"):return
	if not check(not host.world.state.players[PA].inventory.has("lukang_stamp") and int(host.world.state.players[PA].coins)==int(fixture.state.players[PA].coins),"No item or coin reward"):return
	# ---- Repeat settle: same and new request ids, no double stamp ----
	snap_rec=JSON.stringify(rec(host))
	at_cell(host,PA,Day.SITE_CELLS.west)
	var d1:Dictionary=host.world.act(PA,"lk-dup-1",Day.ACTION,Day.SITE_CELLS.west,"settle")
	var d2:Dictionary=host.world.act(PA,"lk-dup-1",Day.ACTION,Day.SITE_CELLS.west,"settle")
	var d3:Dictionary=host.world.act(PA,"lk-dup-2",Day.ACTION,Day.SITE_CELLS.west,"settle")
	r=await act(alpha,Day.SITE_CELLS.west,"settle")
	if not check(not d1.get("ok",false) and not d2.get("ok",false) and not d3.get("ok",false) and r.get("ok")==false and str(r.message)==Day.NO_ATTEMPT and JSON.stringify(rec(host))==snap_rec and rec(host).tables.west.balanced==1,"Repeated settle (same id, new id, client) is refused: no double count (%s)"%r.get("message","")):return
	# ---- Beta cancels ----
	snap_rec=JSON.stringify(rec(host))
	r=await act(beta,Day.SITE_CELLS.west,"cancel")
	if not check(r.get("ok")==true and r.get("event")=="cancel" and not host.world.lukang_attempts.has(PB) and JSON.stringify(rec(host))==snap_rec,"Beta cancels: attempt gone, record unchanged"):return
	if not check(await wait_for(func():return own_view(beta).get("attempt",{}).is_empty() and public_view(alpha).get("tables",{}).get("west",{}).get("playing",1)==0 and public_view(alpha).get("tables",{}).get("west",{}).get("balanced",0)==1),"Views: Beta has no attempt, nobody playing, west count 1"):return
	r=await act(beta,Day.SITE_CELLS.west,"cancel")
	if not check(r.get("ok")==true,"Cancel without an attempt is harmless"):return
	# ---- Gamma: taste-only gets the stamp ----
	at_cell(host,PC,Day.SITE_CELLS.taste)
	r=await act(gamma,Day.SITE_CELLS.taste,"taste")
	if not check(r.get("ok")==true and r.get("event")=="stamp" and r.get("stamp")==true and rec(host).tasted==1 and rec(host).log[PC]["1"].tasted and not rec(host).log[PC]["1"].balanced,"Gamma tastes only: stamp, tasted 1, no balance"):return
	r=await act(gamma,Day.SITE_CELLS.taste,"taste")
	if not check(r.get("ok")==true and r.get("event")=="taste" and str(r.message)==Day.TASTE_DUP and r.get("stamp")==false and rec(host).tasted==1,"Second sip: friendly note, no second count"):return
	at_cell(host,PC,Day.SITE_CELLS.west)
	r=await act(gamma,Day.SITE_CELLS.taste,"taste")
	if not check(r.get("ok")==false and str(r.message)==near_msg,"Taste away from the stall is refused"):return
	if not check(await wait_for(func():return public_view(alpha).get("tasted",0)==1 and own_view(gamma).get("stamp_this_year",false)==true and own_view(gamma).get("tasted_this_year",false)==true and own_view(gamma).get("balanced_this_year",true)==false and own_view(alpha).get("stamp_this_year",false)==true),"Snapshots: public tasted 1; own stamps for Gamma and Alpha"):return
	# ---- Privacy ----
	for viewer in [alpha,beta,gamma]:
		var text:=JSON.stringify(viewer.snapshot.get(Day.PUBLIC_KEY,{}))+JSON.stringify(viewer.snapshot.get(Day.VIEW_KEY,{}))
		if not check(not has_key(viewer.snapshot,Day.KEY) and not text.contains(PA) and not text.contains(PB) and not text.contains(PC),"Lukang views carry no raw record and no token"):return
	# ---- Noon gong ----
	if not check(await clock(host,t_gong,[alpha,beta,gamma]) and await wait_for(func():return public_view(alpha).get("gong",false)==true and public_view(alpha).get("phase","")=="open"),"12:10: public view shows the gong"):return
	# ---- Protected region: no build / dig ----
	at_cell(host,PC,Day.SITE_CELLS.west)
	var tile:Vector2i=Day.SITE_CELLS.west+Vector2i(1,0)
	players[PC].inventory["wood"]=20
	players[PC].inventory["stone"]=20
	var objects_before:=JSON.stringify(host.world.state.objects)
	for pair in [["build","wood"],["build","plank"],["dig",""],["till",""],["plant","wheat_seed"]]:
		var res:Dictionary=host.world.act(PC,"lk-protect-%s"%pair[0],pair[0],tile,pair[1])
		if not check(not res.get("ok",false),"Protected: %s refused next to the table (%s)"%[pair[0],res.get("message","")]):return
	var res2:Dictionary=host.world.act(PC,"lk-protect-site","build",Day.SITE_CELLS.west,"wood")
	if not check(not res2.get("ok",false) and JSON.stringify(host.world.state.objects)==objects_before,"Protected: build on the table cell refused, objects unchanged"):return
	# ---- Grace window: attempts begun before 16:00 settle until 16:30 ----
	if not check(await clock(host,t_late,[alpha,beta]),"Advance to 15:30"):return
	at_cell(host,PA,Day.SITE_CELLS.east)
	at_cell(host,PB,Day.SITE_CELLS.east)
	ms(host,3000000)
	r=await act(alpha,Day.SITE_CELLS.east,"start:east:standard")
	var r_b:Dictionary=await act(beta,Day.SITE_CELLS.east,"start:east:assisted")
	if not check(r.get("ok")==true and r_b.get("ok")==true,"Alpha and Beta start the east table at 15:30"):return
	if not check(await clock(host,t_grace,[alpha,beta]) and await wait_for(func():return public_view(beta).get("phase","")=="interval"),"Advance to 16:10: interval phase"):return
	if not check(await nudge_to(beta,host,PB,Day.SITE_CELLS.east,1),"Beta nudges during the grace window"):return
	ms(host,3030000)
	r=await act(beta,Day.SITE_CELLS.east,"settle")
	if not check(r.get("ok")==true and r.get("stamp")==true and r.get("event")=="stamp" and rec(host).log[PB]["1"].mode=="assisted" and rec(host).log[PB]["1"].elapsed_ms==-1 and rec(host).tables.east.balanced==1,"Beta settles in grace, assisted within tolerance 1: first stamp (%s)"%r.get("message","")):return
	# ---- 16:31: no grace, tables closed ----
	if not check(await clock(host,t_after,[alpha,beta,gamma]),"Advance to 16:31"):return
	snap_rec=JSON.stringify(rec(host))
	r=await act(alpha,Day.SITE_CELLS.east,"settle")
	if not check(r.get("ok")==false and str(r.message)==Day.CLOSED_TABLE and not host.world.lukang_attempts.has(PA) and JSON.stringify(rec(host))==snap_rec,"Alpha's attempt cannot settle after 16:30 and is discarded (%s)"%r.get("message","")):return
	r=await act(alpha,Day.SITE_CELLS.east,"start:east:assisted")
	if not check(r.get("ok")==false and str(r.message)==Day.NOT_OPEN and host.world.lukang_attempts.is_empty(),"Start at 16:31 is refused"):return
	at_cell(host,PC,Day.SITE_CELLS.taste)
	r=await act(gamma,Day.SITE_CELLS.taste,"taste")
	if not check(r.get("ok")==false and str(r.message)==Day.TASTE_NOT_OPEN and JSON.stringify(rec(host))==snap_rec,"Taste at 16:31 is refused"):return
	# ---- Save -> reload: stamps persist, attempts never saved ----
	if not check(host.world.save(),"Host saves"):return
	var saved:=World.new()
	if not check(saved.load_world(path),"The save loads"):return
	var kept:Dictionary=saved.state.get(Day.KEY,{})
	var saved_time:=float(saved.state.time)
	var file_text:=FileAccess.get_file_as_string(path)
	if not check(Day.valid(kept,saved_time) and kept.log.size()==3 and kept.log.has(PA) and kept.log.has(PB) and kept.log.has(PC) and saved.lukang_attempts.is_empty() and not file_text.contains("lukang_attempts") and not file_text.contains("touch_ms") and not file_text.contains("start_ms"),"Reload keeps three stamps; no attempts in the save or the loaded world"):return
	if not check(JSON.stringify(Day.state_of(kept,saved_time))==JSON.stringify(Day.state_of(rec(host),float(host.world.state.time))) and Day.view(kept,saved.lukang_attempts,PA,saved_time,0).stamp_this_year,"Reloaded record equals the live one; Alpha still stamped"):return
	# ---- Travel home after 16:30 (live and after reload) ----
	if not check(await travel_out(host,alpha,PA) and players[PA].region==TW and not host.world.lukang_attempts.has(PA),"Alpha rides lukang -> Tianwei after 16:30"):return
	saved.state.time=t_after
	saved.state.players[PB].x=Day.STATION.x+0.5
	saved.state.players[PB].y=Day.STATION.y+0.5
	var reload_home:Dictionary=saved.act(PB,"lk-reload-home","transit",Day.STATION,TW)
	if not check(reload_home.get("ok",false)==true and saved.state.players[PB].region==TW,"After reload, lukang -> Tianwei succeeds (%s)"%reload_home.get("message","")):return
	# ---- Makeup day: disconnect discards the attempt; stamp persists across rejoin ----
	if not check(await clock(host,t_makeup,[beta,gamma]) and await wait_for(func():return public_view(beta).get("phase","")=="makeup"),"Advance to summer 6 11:00 (makeup)"):return
	at_cell(host,PB,Day.SITE_CELLS.west)
	ms(host,4000000)
	r=await act(beta,Day.SITE_CELLS.west,"start:west:assisted")
	if not check(r.get("ok")==true and host.world.lukang_attempts.has(PB),"Beta starts a practice egg on the makeup day"):return
	beta.shutdown()
	if not check(await wait_for(func():return PB not in host.peers.values() and not host.world.lukang_attempts.has(PB)),"Beta disconnects: the host discards the runtime attempt"):return
	var back:=watch(make_session("BetaBack",PB))
	if not check(back.join(address,port,"鹿港客",ROOM)==OK and await wait_for(func():return not back.own_id.is_empty() and region_of(back)==LR and not own_view(back).is_empty()),"Beta rejoins in lukang"):return
	if not check(own_view(back).stamp_this_year==true and own_view(back).attempt.is_empty() and own_view(back).log["1"].mode=="assisted","Rejoin: stamp remembered, no attempt, log intact"):return
	r=await act(back,Day.SITE_CELLS.west,"start:west:assisted")
	if not check(r.get("ok")==true and host.world.lukang_attempts.has(PB),"Rejoined Beta can start again"):return
	if not check(await travel_out(host,back,PB) and not host.world.lukang_attempts.has(PB) and region_of(back)==TW,"Travelling out of lukang discards the attempt"):return
	# ---- Closed day: tables closed, travel still works ----
	if not check(await clock(host,t_closed,[gamma]) and await wait_for(func():return public_view(gamma).get("phase","")=="closed"),"Advance to summer 7 12:00 (closed)"):return
	at_cell(host,PC,Day.SITE_CELLS.west)
	r=await act(gamma,Day.SITE_CELLS.west,"start:west:assisted")
	if not check(r.get("ok")==false and str(r.message)==Day.NOT_OPEN,"Closed day: start refused"):return
	if not check(await travel_out(host,gamma,PC),"Gamma rides lukang -> Tianwei on a closed day"):return
	# ---- Year 2: a new stamp, year-1 archive ----
	if not check(await clock(host,t_year2,[gamma]),"Advance to year 2 summer 5 12:00"):return
	if not check(await travel_in(host,gamma,PC,tianwei) and await wait_for(func():return public_view(gamma).get("year",0)==2 and public_view(gamma).get("phase","")=="open"),"Gamma rides back in on year 2's festival day"):return
	if not check(public_view(gamma).host.id=="azhe" and public_view(gamma).archive.has("1") and public_view(gamma).tasted==0 and own_view(gamma).stamp_this_year==false and own_view(gamma).years==[1],"Year 2 views: azhe hosts, year-1 archive, counts reset, stamp open again"):return
	r=await solve(gamma,host,PC,"east","assisted",5000000,0)
	if not check(r.get("ok")==true and r.get("stamp")==true and rec(host).year==2 and rec(host).log[PC].has("1") and rec(host).log[PC].has("2") and rec(host).archive["1"].balanced==2 and rec(host).archive["1"].tasted==1 and rec(host).tables.east.balanced==1,"Year 2: assisted balance stamps again; year 1 archived (balanced 2, tasted 1) (%s)"%r.get("message","")):return
	at_cell(host,PC,Day.SITE_CELLS.taste)
	r=await act(gamma,Day.SITE_CELLS.taste,"taste")
	if not check(r.get("ok")==true and r.get("stamp")==false and r.get("event")=="taste" and rec(host).tasted==1,"Year 2: tasting after balancing counts once, no second stamp"):return
	finish(0)
