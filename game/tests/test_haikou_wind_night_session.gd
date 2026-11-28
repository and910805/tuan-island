extends "res://tests/test_dadaocheng_street_session.gd"
## 屏東車城・海口聽風夜的伺服器整合：真實 loopback WS 專服（同機）+ 兩個隔離 client Session。
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true, board=true and chapter_one {shipped,watered}=true;
## the Salt Pan route letter is seeded with SaltFixture.seed_salt_access (the gate the Donggang route uses, route_open).
## Alpha and Beta are written straight into region "haikou" at Haikou.ARRIVAL with travel_book.visited={home,haikou}
## (nobody rides the bus to get there) and the world clock set to year 1, winter 1 (invite) 10:00; it is advanced
## by writing host.world.state.time (forward only). Everything else goes through the real Session.perform path and
## World save/load: daily reads, refusals, split station building (north is built by both clients), finale memories,
## seats (sit / same-seat refusal / seen by the peer / move clears / transit blocked until stand / phase close clears /
## save drops them), year rollover, protected-region refusals, old-save load without the key.
## Host-side shortcuts, all explicit: players are moved by writing x/y (and region) on the host; walking for the
## "move clears seat" case is host.world.move_player (the same call Session.movement drives).
## The fixture saves are per-process user:// temp files removed in finish(); no player save is read or written.
const Day=World.HAIKOU_WIND
const SaltFixture=preload("res://tests/test_dongshi_harbor_session.gd")
const PA:="haikou-net-alpha-2f7c"
const PB:="haikou-net-beta-8j4w"
const HR:="haikou"
var old_path:="user://haikou-old-%d.json"%OS.get_process_id()

func finish(code:int)->void:
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(old_path+suffix):DirAccess.remove_absolute(old_path+suffix)
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("HAIKOU_WIND_SESSION checks=%d exit=%d"%[checks,code])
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

func cell_of(site:String)->Vector2i:
	return Day.SITE_CELLS[site]

func at_site(host:Session,token:String,site:String)->void:
	place(host,token,Vector2(cell_of(site))+Vector2(0.5,0.5))

func at_seat(host:Session,token:String,seat:Vector2i)->void:
	place(host,token,Vector2(seat)+Vector2(0.5,0.5))

func seat_of(host:Session,token:String)->String:
	return str(host.world.state.players[token].get(World.RESIDENT_GOALS.MASTER_BENCH_SEAT,{}).get("cell",""))

func peer_seat(viewer:Session,other:Session)->String:
	return str(viewer.snapshot.get("players",{}).get(other.own_id,{}).get(World.RESIDENT_GOALS.MASTER_BENCH_SEAT,{}).get("cell",""))

func site_of(host:Session,site:String)->Dictionary:
	return Day.state_of(rec(host),float(host.world.state.time)).get("sites",{}).get(site,{})

func ph(year:int,site:String,slot:int)->String:
	return "%d:%s"%[slot,Day.phrase(year,site)[slot]]

## One action at a station; the caller stands there first. Returns the notice.
func do(host:Session,who:Session,token:String,site:String,extra:String)->Dictionary:
	at_site(host,token,site)
	return await act(who,cell_of(site),extra)

func run()->void:
	var t_invite:=stamp(1,Day.INVITE_DAY,600.0)
	var t_open:=stamp(1,Day.OPEN_FIRST,600.0)
	var t_replay:=stamp(1,Day.REPLAY_FIRST,600.0)
	var t_year2:=stamp(2,Day.OPEN_FIRST,600.0)
	# ---- Contract ----
	if not check(Day.ACTION=="haikou_wind_night" and Day.REGION==HR and Day.VIEW_KEY=="own_haikou_wind_night" and Day.PUBLIC_KEY=="haikou_wind_night_public" and Day.calendar(t_invite).phase=="invite" and Day.calendar(t_open).phase=="open" and Day.calendar(t_replay).phase=="replay" and Day.calendar(t_year2).year==2,"Contract: keys, region, fixture clocks"):return
	# ---- Fixture ----
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.board=true
	fixture.state.chapter_one.shipped=true
	fixture.state.chapter_one.watered=true
	fixture.state.time=t_invite
	for token in [PA,PB]:
		fixture.add_player(token,"海口客")
		var person:Dictionary=fixture.state.players[token]
		person.region=HR
		person.travel_book.visited[HR]=true
		person.x=Day.ARRIVAL.x
		person.y=Day.ARRIVAL.y
	SaltFixture.seed_salt_access(fixture,[PA,PB])
	if not check(World.SALT_PAN.route_open(fixture.state,PA) and fixture.save() and not fixture.state.has(Day.KEY),"Save a world with the salt letter, both players in haikou and no wind record"):return
	var seeded:=World.new()
	if not check(seeded.load_world(path) and seeded.state.players[PA].region==HR and seeded.state.regions.has(HR) and seeded.state.get(Day.KEY,{}).is_empty(),"Fixture loads: players in haikou, regions layer present, no record"):return
	# ---- Old save without the haikou layer / key ----
	var old:=World.new()
	old.save_path=old_path
	old.state.picnic=true
	old.state.regions.erase(HR)
	old.state.erase(Day.KEY)
	if not check(old.save(),"Save an older-shaped world with no haikou layer and no record"):return
	var old_loaded:=World.new()
	if not check(old_loaded.load_world(old_path) and old_loaded.state.regions.has(HR) and not old_loaded.state.has(Day.KEY),"Old save loads; haikou layer is created fresh and no record appears"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("HaikouHost","haikou-host")
	if not check(host.host(port,"海口",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start the dedicated WS room on the fixture"):return
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",PA)
	var beta:=make_session("Beta",PB)
	if not check(alpha.join(address,port,"海口客",ROOM)==OK and beta.join(address,port,"海口客",ROOM)==OK,"Join two isolated clients"):return
	if not check(await wait_for(func():return not alpha.own_id.is_empty() and not beta.own_id.is_empty() and region_of(alpha)==HR and region_of(beta)==HR and not own_view(alpha).is_empty() and not own_view(beta).is_empty() and not public_view(alpha).is_empty()),"Both clients are in haikou and receive own + public views"):return
	var players:Dictionary=host.world.state.players
	var pub:=public_view(alpha)
	if not check(pub.phase=="invite" and not pub.festival and pub.year==1 and pub.theme=="a" and pub.done_count==0 and pub.seated==0 and pub.seats==[] and pub.wind.north.strength=="strong","Invite-phase public view: year 1, theme a, nothing built, nobody seated"):return
	if not check(own_view(alpha).phase=="invite" and own_view(alpha).contributed==false and own_view(alpha).memories==[],"Alpha's own view is blank"):return
	# ---- Daily read works; building does not; no record is created ----
	var read0:Dictionary=await do(host,alpha,PA,"north","read:north")
	if not check(read0.get("ok")==true and str(read0.message).contains("強陣風") and not host.world.state.has(Day.KEY),"A daily read describes the wind and writes nothing (%s)"%read0.get("message","")):return
	var before_record:=JSON.stringify(rec(host))
	var spot0:Dictionary=await do(host,alpha,PA,"north","spot:north:lee")
	if not check(spot0.get("ok")==false and str(spot0.message).contains("冬 2 日") and not host.world.state.has(Day.KEY),"Spot outside the festival is refused with the schedule (%s)"%spot0.get("message","")):return
	var sit0:Dictionary=await act(alpha,Vector2i(24,26),"sit")
	if not check(sit0.get("ok")==false and seat_of(host,PA)=="","Seats are closed outside the festival"):return
	# ---- Open the festival ----
	if not check(await clock(host,t_open,[alpha,beta]),"Advance to winter 2 10:00"):return
	if not check(await wait_for(func():return public_view(alpha).get("phase","")=="open" and public_view(beta).get("festival",false)==true),"Both clients see the festival open"):return
	# ---- Refusals leave the record untouched ----
	var refusals:Array=[
		["wrong station cell for the verb",PA,"north","read:north",cell_of("mid")],
		["out of reach of mid while at north",PA,"north","read:mid",cell_of("mid")],
		["guide cell is not a wind station",PA,"guide","read:guide",cell_of("guide")],
		["unknown verb",PA,"north","dance:north",cell_of("north")],
		["missing site",PA,"north","read",cell_of("north")],
		["spot before reading",PA,"north","spot:north:lee",cell_of("north")],
		["material before spot",PA,"north","material:north:wood",cell_of("north")],
		["hang before material",PA,"north","hang:north:0:long",cell_of("north")],
		["bad spot arg",PA,"north","spot:north:sky",cell_of("north")],
	]
	for entry in refusals:
		at_site(host,entry[1],entry[2])
		var reply:Dictionary=await act(alpha,entry[4],entry[3])
		if not check(reply.get("ok")==false and not host.world.state.has(Day.KEY),"Refused with no record: %s (%s)"%[entry[0],reply.get("message","")]):return
	var unknown:Dictionary=await act(alpha,cell_of("north"),"dance:north")
	if not check(unknown.get("ok")==false and str(unknown.message)==World.fail("請重新選擇要做的事。").message,"Unknown verb gets the generic retry text (%s)"%unknown.get("message","")):return
	# ---- Wrong region ----
	players[PB].region=World.REGIONS.HOME
	place(host,PB,Vector2(36.5,34.5))
	if not check(await wait_for(func():return region_of(beta)==World.REGIONS.HOME),"Beta is posed at home for the region check"):return
	var wrong:Dictionary=await act(beta,cell_of("mid"),"read:mid")
	if not check(wrong.get("ok")==false and not host.world.state.has(Day.KEY),"Reading outside haikou is rejected and writes nothing (%s)"%wrong.get("message","")):return
	if not check(not beta.snapshot.has(Day.VIEW_KEY) and not beta.snapshot.has(Day.PUBLIC_KEY),"Beta's home snapshot carries no haikou views"):return
	players[PB].region=HR
	at_site(host,PB,"mid")
	if not check(await wait_for(func():return region_of(beta)==HR and not own_view(beta).is_empty()),"Beta is back in haikou with the view restored"):return
	# ---- North: Alpha reads, wrong spot hint, right spot, material, two pieces; Beta duplicate + third piece ----
	var r:Dictionary=await do(host,alpha,PA,"north","read:north")
	if not check(r.get("ok")==true and site_of(host,"north").read==true,"Alpha reads the north flag at the festival"):return
	var snap_rec:=JSON.stringify(rec(host))
	r=await do(host,alpha,PA,"north","spot:north:open")
	if not check(r.get("ok")==false and str(r.message).contains("風太強") and JSON.stringify(rec(host))==snap_rec,"Wrong spot: forgiving hint, record unchanged (%s)"%r.get("message","")):return
	r=await do(host,alpha,PA,"north","spot:north:lee")
	if not check(r.get("ok")==true and site_of(host,"north").spot=="lee","Right spot sets"):return
	r=await do(host,alpha,PA,"north","spot:north:lee")
	if not check(r.get("ok")==false and r.message==Day.SPOT_DUP,"Duplicate spot refused"):return
	r=await do(host,alpha,PA,"north","material:north:shell")
	r=await do(host,alpha,PA,"north","material:north:wood")
	if not check(r.get("ok")==true and site_of(host,"north").material=="wood","Material can be switched before hanging"):return
	r=await do(host,alpha,PA,"north","hang:north:"+ph(1,"north",1))
	if not check(r.get("ok")==false and r.message==Day.HANG_AHEAD,"Out-of-order slot refused"):return
	r=await do(host,alpha,PA,"north","hang:north:0:short")
	if not check(r.get("ok")==false and str(r.message).contains("聲音"),"Wrong piece: pitch hint (%s)"%r.get("message","")):return
	r=await do(host,alpha,PA,"north","hang:north:"+ph(1,"north",0))
	r=await do(host,alpha,PA,"north","hang:north:"+ph(1,"north",1))
	if not check(r.get("ok")==true and site_of(host,"north").hung.size()==2,"Alpha hangs two pieces"):return
	r=await do(host,beta,PB,"north","hang:north:"+ph(1,"north",1))
	if not check(r.get("ok")==false and r.message==Day.HANG_DUP and site_of(host,"north").hung.size()==2,"Beta hanging the same slot is refused as already done"):return
	r=await do(host,beta,PB,"north","material:north:shell")
	if not check(r.get("ok")==false and r.message==Day.MATERIAL_LOCKED and site_of(host,"north").material=="wood","Material is locked after the first piece"):return
	r=await do(host,beta,PB,"north","hang:north:"+ph(1,"north",2))
	if not check(r.get("ok")==true and site_of(host,"north").done==true and site_of(host,"north").who.size()==2,"Beta hangs the last piece: north done, two helpers"):return
	if not check(await wait_for(func():return public_view(alpha).get("done_count",0)==1 and public_view(beta).get("sites",{}).get("north",{}).get("helpers",0)==2 and public_view(alpha).get("phrases",{}).has("north")),"Clients see one finished station with two helpers and its phrase"):return
	# ---- Mid by Beta alone (shell) ----
	for step in ["read:mid","spot:mid:open","material:mid:shell"]:
		r=await do(host,beta,PB,"mid",step)
		if not check(r.get("ok")==true,"Beta mid %s (%s)"%[step,r.get("message","")]):return
	for i in 3:
		r=await do(host,beta,PB,"mid","hang:mid:"+ph(1,"mid",i))
		if not check(r.get("ok")==true,"Beta mid piece %d (%s)"%[i+1,r.get("message","")]):return
	# ---- South: Alpha builds two pieces now, the last on the replay day ----
	for step in ["read:south","spot:south:lee","material:south:mixed","hang:south:"+ph(1,"south",0),"hang:south:"+ph(1,"south",1)]:
		r=await do(host,alpha,PA,"south",step)
		if not check(r.get("ok")==true,"Alpha south %s (%s)"%[step,r.get("message","")]):return
	if not check(not public_view(alpha).complete and site_of(host,"south").hung.size()==2 and rec(host).memories.is_empty(),"Two stations done, south unfinished: no finale, no memories yet"):return
	# ---- Seats ----
	var seat_a:=Vector2i(24,26)
	var seat_b:=Vector2i(24,27)
	at_seat(host,PA,seat_a)
	at_seat(host,PB,seat_a+Vector2i(0,1))
	if not check((await act(alpha,seat_a,"sit")).get("ok")==true and seat_of(host,PA)=="24,26","Alpha sits on the first seaside seat"):return
	var denied:Dictionary=await act(beta,seat_a,"sit")
	if not check(denied.get("ok")==false and seat_of(host,PB)=="","Beta cannot take Alpha's seat (%s)"%denied.get("message","")):return
	var far:Dictionary=await act(beta,Vector2i(24,33),"sit")
	if not check(far.get("ok")==false and seat_of(host,PB)=="","A seat out of reach is refused"):return
	var nonseat:Dictionary=await act(beta,Vector2i(25,27),"sit")
	if not check(nonseat.get("ok")==false and seat_of(host,PB)=="","A non-seat cell is refused"):return
	if not check((await act(beta,seat_b,"sit")).get("ok")==true and seat_of(host,PB)=="24,27","Beta sits on a different seat"):return
	if not check(await wait_for(func():return public_view(alpha).get("seated",0)==2 and public_view(beta).get("seated",0)==2 and public_view(alpha).get("seats",[])==["24,26","24,27"]),"Both clients see two seated and the occupied seat keys"):return
	if not check(peer_seat(beta,alpha)=="24,26" and peer_seat(alpha,beta)=="24,27","Each client sees the other's seat pose"):return
	var blocked:Dictionary=await do(host,alpha,PA,"north","read:north")
	at_seat(host,PA,seat_a)
	if not check(blocked.get("ok")==false and str(blocked.message).contains("起身") and seat_of(host,PA)=="24,26","Actions are blocked while seated until standing (%s)"%blocked.get("message","")):return
	var standing_copy:=World.new()
	if not check(host.world.save() and standing_copy.load_world(path) and not standing_copy.state.players[PA].has(World.RESIDENT_GOALS.MASTER_BENCH_SEAT) and not standing_copy.state.players[PB].has(World.RESIDENT_GOALS.MASTER_BENCH_SEAT) and seat_of(host,PA)=="24,26","A disk save drops seats while the live room keeps them"):return
	var wrong_stand:Dictionary=await act(alpha,seat_b,"stand")
	if not check(wrong_stand.get("ok")==false and seat_of(host,PA)=="24,26","Standing at another seat cell is refused"):return
	# movement clears Alpha's seat
	host.world.move_player(PA,Vector2.RIGHT,0.1)
	if not check(seat_of(host,PA)=="" and await wait_for(func():return public_view(beta).get("seated",9)==1 and public_view(beta).get("seats",[])==["24,27"]),"Walking clears the seat and the count drops to one"):return
	# transit is blocked while seated, works after standing, and leaves no seat
	var hop_seated:Dictionary=await hop(beta,World.TRANSIT.HAIKOU_STATION,World.TRANSIT.DONGGANG_REGION)
	if not check(hop_seated.get("ok")==false and region_of(beta)==HR and seat_of(host,PB)=="24,27","Travel is refused while seated (%s)"%hop_seated.get("message","")):return
	if not check((await act(beta,seat_b,"stand")).get("ok")==true and seat_of(host,PB)=="" and await wait_for(func():return public_view(alpha).get("seated",9)==0),"Beta stands up on request; nobody is seated"):return
	var again:Dictionary=await act(beta,seat_b,"stand")
	if not check(again.get("ok")==false,"Standing when not seated is refused"):return
	place(host,PB,Vector2(World.TRANSIT.HAIKOU_STATION)+Vector2(0.5,0.5))
	var hop_out:Dictionary=await hop(beta,World.TRANSIT.HAIKOU_STATION,World.TRANSIT.DONGGANG_REGION)
	if not check(hop_out.get("ok")==true and region_of(beta)==World.TRANSIT.DONGGANG_REGION and seat_of(host,PB)=="","Travel after standing works and carries no seat"):return
	players[PB].region=HR
	at_seat(host,PB,seat_b)
	if not check(await wait_for(func():return region_of(beta)==HR and not own_view(beta).is_empty()),"Beta is back in haikou (host-side return)"):return
	# phase close clears seats
	at_seat(host,PA,seat_a)
	if not check((await act(alpha,seat_a,"sit")).get("ok")==true and (await act(beta,seat_b,"sit")).get("ok")==true,"Both sit again before closing"):return
	if not check(await clock(host,stamp(1,Day.OPEN_FIRST,float(Day.CLOSE_MINUTE)-1.0),[alpha,beta]),"Approach 21:00 on winter 2"):return
	if not check(await wait_for(func():return public_view(alpha).get("phase","")=="closed" and seat_of(host,PA)=="" and seat_of(host,PB)=="" and public_view(alpha).get("seated",9)==0 and not alpha.snapshot.players.get(alpha.own_id,{}).has(World.RESIDENT_GOALS.MASTER_BENCH_SEAT)),"Closing releases every seat in the live clients"):return
	if not check((await act(alpha,seat_a,"sit")).get("ok")==false,"A closed night offers no seats"):return
	var closed:Dictionary=await do(host,alpha,PA,"south","hang:south:"+ph(1,"south",2))
	if not check(closed.get("ok")==false and str(closed.message).contains("冬 3 日") and site_of(host,"south").hung.size()==2,"Between the open day and the replay, building is refused"):return
	# ---- Replay day: the build persists (no day reset); finish south ----
	if not check(await clock(host,t_replay,[alpha,beta]),"Advance to winter 3 10:00"):return
	if not check(await wait_for(func():return public_view(alpha).get("phase","")=="replay" and public_view(alpha).get("done_count",0)==2 and public_view(alpha).get("show",false)==true),"Replay: both stations persisted, show is on"):return
	r=await do(host,beta,PB,"south","hang:south:"+ph(1,"south",2))
	if not check(r.get("ok")==true and str(r.message).contains("入夜到海堤聽合奏"),"Beta hangs south's last piece on the replay day: finale (%s)"%r.get("message","")):return
	var done_rec:=Day.state_of(rec(host),float(host.world.state.time))
	if not check(done_rec.memories.get(PA,[])==[1] and done_rec.memories.get(PB,[])==[1] and done_rec.archive.has("1") and done_rec.archive["1"].sites.south.material=="mixed","Both helpers keep a year-1 memory and the archive holds the arrangement"):return
	if not check(await wait_for(func():return public_view(alpha).get("complete",false)==true and own_view(alpha).get("memories",[])==[1] and own_view(beta).get("this_year",false)==true and public_view(alpha).get("archive",{}).has("1")),"Clients see the complete flag and their own memory"):return
	# ---- Privacy ----
	for viewer in [alpha,beta]:
		if not check(not has_key(viewer.snapshot,Day.KEY),"A client snapshot never contains the raw %s record"%Day.KEY):return
		var text:=JSON.stringify(viewer.snapshot)
		if not check(not text.contains(PA) and not text.contains(PB),"Snapshots carry no raw token"):return
	for set_of in notices.values():
		for notice in set_of:
			var line:=JSON.stringify(notice)
			if not check(not line.contains(PA) and not line.contains(PB),"Notices carry no raw token"):return
	# ---- Seat once more, then save -> reload: memories/archive kept, seats dropped ----
	at_seat(host,PA,seat_a)
	if not check((await act(alpha,seat_a,"sit")).get("ok")==true,"Alpha sits on the replay day"):return
	if not check(host.world.save(),"Host saves"):return
	var saved:=World.new()
	if not check(saved.load_world(path),"The save loads"):return
	var kept:Dictionary=saved.state.get(Day.KEY,{})
	if not check(Day.valid(kept,float(saved.state.time)) and Day.state_of(kept,float(saved.state.time)).memories.get(PA,[])==[1] and Day.state_of(kept,float(saved.state.time)).memories.get(PB,[])==[1] and kept.archive.has("1"),"Reload keeps the validated record with memories and archive"):return
	if not check(not saved.state.players[PA].has(World.RESIDENT_GOALS.MASTER_BENCH_SEAT) and not saved.state.players[PB].has(World.RESIDENT_GOALS.MASTER_BENCH_SEAT),"Reload drops temporary seats"):return
	if not check(JSON.stringify(Day.state_of(kept,float(saved.state.time)))==JSON.stringify(Day.state_of(rec(host),float(host.world.state.time))),"Reloaded record equals the live one after normalising numbers"):return
	if not check((await act(alpha,seat_a,"stand")).get("ok")==true,"Alpha stands"):return
	# ---- Protected region: no build / dig at a station cell ----
	at_site(host,PA,"mid")
	var tile:Vector2i=cell_of("mid")+Vector2i(1,0)
	players[PA].inventory["wood"]=20
	players[PA].inventory["stone"]=20
	var objects_before:=JSON.stringify(host.world.state.objects)
	for pair in [["build","wood"],["build","plank"],["dig",""],["till",""],["plant","wheat_seed"]]:
		var res:Dictionary=host.world.act(PA,"hk-protect-%s"%pair[0],pair[0],tile,pair[1])
		if not check(not res.get("ok",false),"Protected: %s refused at a station-adjacent cell (%s)"%[pair[0],res.get("message","")]):return
	var res2:Dictionary=host.world.act(PA,"hk-protect-site","build",cell_of("mid"),"wood")
	if not check(not res2.get("ok",false) and JSON.stringify(host.world.state.objects)==objects_before and World.REGIONS.protected(tile,HR) and World.REGIONS.protected(cell_of("north"),HR),"Protected: build on the station cell refused, objects unchanged, region protected"):return
	# ---- Year 2: sites reset, memories/archive stay, different theme ----
	if not check(await clock(host,t_year2,[alpha,beta]),"Advance to year 2 winter 2 10:00"):return
	if not check(await wait_for(func():return public_view(alpha).get("year",0)==2 and public_view(alpha).get("done_count",9)==0 and public_view(alpha).get("theme","")=="b" and public_view(alpha).get("archive",{}).has("1") and own_view(alpha).get("memories",[])==[1] and own_view(alpha).get("this_year",true)==false and public_view(alpha).get("wind",{}).get("north",{}).get("strength","")=="gentle"),"Year 2: stations reset, theme b and gentle north wind, year-1 archive and memory remain"):return
	r=await do(host,alpha,PA,"north","read:north")
	if not check(r.get("ok")==true and str(r.message).contains("和緩海風"),"Year 2 reads the new wind (%s)"%r.get("message","")):return
	r=await do(host,alpha,PA,"north","spot:north:lee")
	if not check(r.get("ok")==false and str(r.message).contains("風很輕"),"Year 2 north wants the open spot (gentle hint)"):return
	var y2:=Day.state_of(rec(host),float(host.world.state.time))
	if not check(y2.year==2 and y2.memories.get(PA,[])==[1] and y2.archive.has("1") and y2.sites.north.read==true,"Record rolled to year 2 keeping memories and archive"):return
	finish(0)
