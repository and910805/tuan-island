extends "res://tests/test_dadaocheng_street_session.gd"
## 澎湖・港灣花火夜的伺服器整合：真實 loopback WS 專服（同機）+ 三個隔離 client Session。
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true; three players are written at the home ferry
## (arrival cell) with a fresh travel book; the world clock is set host-side to year 1, summer 3 (day 16) 16:15
## and only ever advanced host-side by writing host.world.state.time (forward only). Everything else goes through
## the real Session.perform path: the home -> magong ferry (real "transit" action), light / watch actions, refusals,
## reward exactly once, reconnect, World save/load and the return trip. Host-side shortcuts, all explicit: players are
## moved around the harbour by writing x/y on the host; the full-bag case is set by writing the reward count on the host.
## Fixture saves are per-process user:// temp files removed in finish(); no player save is read or written.
const Day=World.MAGONG_FIREWORKS
const PA:="magong-net-alpha-4c8d"
const PB:="magong-net-beta-7h2q"
const PC:="magong-net-gamma-3v9k"
const MR:="magong"
const HOME_FERRY:=Vector2i(47,30)
var old_path:="user://magong-old-%d.json"%OS.get_process_id()

func finish(code:int)->void:
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(old_path+suffix):DirAccess.remove_absolute(old_path+suffix)
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("MAGONG_FIREWORKS_SESSION checks=%d exit=%d"%[checks,code])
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

func at_cell(host:Session,token:String,cell:Vector2i)->void:
	place(host,token,Vector2(cell)+Vector2(0.5,0.5))

func lamps(host:Session,token:String)->int:
	return int(host.world.state.players[token].inventory.get(Day.REWARD,0))

func acquired(host:Session,token:String)->bool:
	return host.world.state.players[token].get("collection_acquired",{}).get(Day.REWARD,false)==true

func travel(host:Session,session:Session,token:String)->bool:
	at_cell(host,token,HOME_FERRY)
	var reply:Dictionary=await hop(session,HOME_FERRY,MR)
	if reply.get("ok")!=true:return false
	return await wait_for(func():return region_of(session)==MR and not own_view(session).is_empty() and not public_view(session).is_empty())

func run()->void:
	var t_prep:=stamp(1,Day.OPEN_FIRST,975.0)
	var t_show:=stamp(1,Day.OPEN_FIRST,1145.0)
	var t_after:=stamp(1,Day.OPEN_FIRST,1330.0)
	var t_prep2:=stamp(1,Day.OPEN_LAST,1000.0)
	var t_show2:=stamp(1,Day.OPEN_LAST,1200.0)
	var t_year2:=stamp(2,Day.OPEN_FIRST,1170.0)
	# ---- Contract ----
	if not check(Day.ACTION=="magong_fireworks" and Day.REGION==MR and Day.VIEW_KEY=="own_magong_fireworks" and Day.PUBLIC_KEY=="magong_fireworks_public" and Day.calendar(t_prep).phase=="prep" and Day.calendar(t_show).phase=="show" and Day.calendar(t_after).phase=="interval" and Day.calendar(t_year2).year==2,"Contract: keys, region, fixture clocks"):return
	if not check(World.REGIONS.protected(Day.SITE_CELLS.west,MR) and World.TRANSIT.points("home").has("ferry") and World.TRANSIT.points("home").ferry.cell==HOME_FERRY and World.TRANSIT.points(MR).ferry.cell==Day.STATION,"Contract: magong protected; ferry cells (home 47,30 <-> magong station)"):return
	# ---- Fixture ----
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.time=t_prep
	for token in [PA,PB,PC]:
		fixture.add_player(token,"馬公客")
		var person:Dictionary=fixture.state.players[token]
		person.x=46.5
		person.y=30.5
	if not check(fixture.save() and not fixture.state.has(Day.KEY),"Save a world with three home players and no record"):return
	var seeded:=World.new()
	if not check(seeded.load_world(path) and seeded.state.regions.has(MR) and seeded.state.get(Day.KEY,{}).is_empty() and seeded.state.players[PA].region==World.REGIONS.HOME,"Fixture loads: magong layer present, no record"):return
	# ---- Old save without the magong layer / key ----
	var old:=World.new()
	old.save_path=old_path
	old.state.picnic=true
	old.state.regions.erase(MR)
	old.state.erase(Day.KEY)
	if not check(old.save(),"Save an older-shaped world with no magong layer and no record"):return
	var old_loaded:=World.new()
	if not check(old_loaded.load_world(old_path) and old_loaded.state.regions.has(MR) and not old_loaded.state.has(Day.KEY),"Old save loads; magong layer fresh, no record"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("MagongHost","magong-host")
	if not check(host.host(port,"馬公",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start the dedicated WS room on the fixture"):return
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",PA)
	var beta:=make_session("Beta",PB)
	var gamma:=make_session("Gamma",PC)
	if not check(alpha.join(address,port,"馬公客",ROOM)==OK and beta.join(address,port,"馬公客",ROOM)==OK and gamma.join(address,port,"馬公客",ROOM)==OK,"Join three isolated clients"):return
	if not check(await wait_for(func():return not alpha.own_id.is_empty() and not beta.own_id.is_empty() and not gamma.own_id.is_empty() and region_of(alpha)==World.REGIONS.HOME and region_of(gamma)==World.REGIONS.HOME),"All clients are at home"):return
	var players:Dictionary=host.world.state.players
	# ---- Wrong region: act at home, nothing written ----
	var wrong:Dictionary=await act(gamma,Day.SITE_CELLS.west,"light:west:warm")
	if not check(wrong.get("ok")==false and not host.world.state.has(Day.KEY) and str(wrong.message)==World.fail("先從望安渡口搭交通船到馬公港邊。").message,"Lighting at home is refused with the ferry hint, no record (%s)"%wrong.get("message","")):return
	var wrong_w:Dictionary=await act(gamma,Day.WATCH_SPOTS.pier,"watch:pier")
	if not check(wrong_w.get("ok")==false and not host.world.state.has(Day.KEY) and lamps(host,PC)==0,"Watching at home is refused, no lamp"):return
	if not check(not gamma.snapshot.has(Day.VIEW_KEY) and not gamma.snapshot.has(Day.PUBLIC_KEY),"Home snapshot carries no magong own view"):return
	# ---- Real ferry home -> magong for A and B ----
	if not check(await travel(host,alpha,PA) and await travel(host,beta,PB),"Alpha and Beta ride the real home -> magong ferry and receive own + public views"):return
	if not check(players[PA].region==MR and players[PB].region==MR and Vector2(float(players[PA].x),float(players[PA].y)).distance_to(Day.ARRIVAL)<=3.0 and World.TRANSIT.valid(players[PA].travel_book) and players[PA].travel_book.visited.has(MR),"Both arrive near the magong ferry arrival with a valid travel book"):return
	var pub:=public_view(alpha)
	if not check(pub.phase=="prep" and pub.festival and not pub.locked and pub.night=="16" and pub.year==1 and pub.host.id=="captain" and pub.palette==["warm","warm","warm"] and not pub.lanterns.west.lit and own_view(alpha).phase=="prep" and own_view(alpha).watched_this_year==false and own_view(alpha).keepsake==false,"Prep-phase views: night 16, defaults, nothing lit, nothing watched"):return
	# ---- Refusals leave the record untouched ----
	at_cell(host,PA,Day.SITE_CELLS.west)
	var refusals:Array=[
		["wrong cell for the site",Day.SITE_CELLS.center,"light:west:warm"],
		["cell is the board",Day.SITE_CELLS.board,"light:west:warm"],
		["site not in the action list",Day.SITE_CELLS.west,"light:board:warm"],
		["bad colour",Day.SITE_CELLS.west,"light:west:pink"],
		["missing colour",Day.SITE_CELLS.west,"light:west"],
		["watch spot far away",Day.WATCH_SPOTS.pier,"watch:pier"],
		["watch outside prep",Day.WATCH_SPOTS.west,"watch:west"],
		["unknown watch spot",Day.WATCH_SPOTS.west,"watch:moon"],
	]
	for entry in refusals:
		var reply:Dictionary=await act(alpha,entry[1],entry[2])
		if not check(reply.get("ok")==false and not host.world.state.has(Day.KEY),"Refused with no record: %s (%s)"%[entry[0],reply.get("message","")]):return
	var unknown:Dictionary=await act(alpha,Day.SITE_CELLS.west,"dance:west")
	if not check(unknown.get("ok")==false and str(unknown.message)==World.fail("請重新選擇要做的事。").message,"Unknown verb gets the generic retry text (%s)"%unknown.get("message","")):return
	place(host,PA,Vector2(40.5,20.5))
	var far:Dictionary=await act(alpha,Day.SITE_CELLS.west,"light:west:warm")
	if not check(far.get("ok")==false and str(far.message)==World.fail("走近燈架或岸邊觀景處。").message and not host.world.state.has(Day.KEY),"Out of reach of the rack is refused (%s)"%far.get("message","")):return
	# ---- A lights west warm, B lights center ocean ----
	at_cell(host,PA,Day.SITE_CELLS.west)
	var r:Dictionary=await act(alpha,Day.SITE_CELLS.west,"light:west:warm")
	if not check(r.get("ok")==true and str(r.message).contains("暖金") and rec(host).nights["16"].lanterns.west.color=="warm" and rec(host).nights["16"].lanterns.west.who.has(PA),"Alpha lights the west rack warm (%s)"%r.get("message","")):return
	at_cell(host,PB,Day.SITE_CELLS.center)
	r=await act(beta,Day.SITE_CELLS.center,"light:center:ocean")
	if not check(r.get("ok")==true and str(r.message).contains("海藍") and rec(host).nights["16"].lanterns.center.color=="ocean","Beta lights the center rack ocean (%s)"%r.get("message","")):return
	if not check(await wait_for(func():return public_view(alpha).get("palette",[])==["warm","ocean","warm"] and public_view(beta).get("palette",[])==["warm","ocean","warm"] and own_view(alpha).get("lit_tonight",[])==["west"] and own_view(beta).get("lit_tonight",[])==["center"]),"Both snapshots show west warm, center ocean; own views list only their own racks"):return
	if not check(JSON.stringify(public_view(alpha))==JSON.stringify(public_view(beta)) and public_view(alpha).lanterns.west.helpers==1 and public_view(alpha).lanterns.center.lit and not public_view(alpha).lanterns.east.lit,"Alpha and Beta receive the same public server state"):return
	# duplicate colour refused, change by the other player allowed
	at_cell(host,PA,Day.SITE_CELLS.west)
	var snap_rec:=JSON.stringify(rec(host))
	r=await act(alpha,Day.SITE_CELLS.west,"light:west:warm")
	if not check(r.get("ok")==false and str(r.message)==Day.SAME_COLOR and JSON.stringify(rec(host))==snap_rec,"Same colour refused, record unchanged"):return
	at_cell(host,PB,Day.SITE_CELLS.west)
	r=await act(beta,Day.SITE_CELLS.west,"light:west:coral")
	if not check(r.get("ok")==true and rec(host).nights["16"].lanterns.west.color=="coral" and rec(host).nights["16"].lanterns.west.who.size()==2,"Beta changes the west colour: two helpers"):return
	if not check(await wait_for(func():return public_view(alpha).get("palette",[])==["coral","ocean","warm"] and public_view(alpha).get("lanterns",{}).get("west",{}).get("helpers",0)==2),"Clients see the changed colour and two helpers"):return
	# ---- 19:00 locks the lanterns ----
	if not check(await clock(host,t_show,[alpha,beta]),"Advance to 19:05 on summer 3"):return
	if not check(await wait_for(func():return public_view(alpha).get("phase","")=="show" and public_view(alpha).get("locked",false)==true and public_view(beta).get("show",false)==true),"Both clients see the show phase and locked lanterns"):return
	snap_rec=JSON.stringify(rec(host))
	at_cell(host,PA,Day.SITE_CELLS.east)
	r=await act(alpha,Day.SITE_CELLS.east,"light:east:warm")
	if not check(r.get("ok")==false and str(r.message)==Day.LOCKED and JSON.stringify(rec(host))==snap_rec,"Lighting after 19:00 is refused, record unchanged (%s)"%r.get("message","")):return
	# ---- Watch at different spots ----
	at_cell(host,PA,Day.WATCH_SPOTS.pier)
	r=await act(alpha,Day.WATCH_SPOTS.pier,"watch:pier")
	if not check(r.get("ok")==true and str(r.message).contains("老船長") and str(r.message).contains(Day.REWARD_NAME) and lamps(host,PA)==1 and acquired(host,PA) and rec(host).keepsake.has(PA),"Alpha watches from the pier: keepsake + one lamp (%s)"%r.get("message","")):return
	at_cell(host,PB,Day.WATCH_SPOTS.west)
	r=await act(beta,Day.WATCH_SPOTS.west,"watch:west")
	if not check(r.get("ok")==true and lamps(host,PB)==1 and rec(host).log[PB]["1"].palette==["coral","ocean","warm"],"Beta watches from the west spot: lamp, palette logged (%s)"%r.get("message","")):return
	if not check(await wait_for(func():return public_view(alpha).get("watchers",0)==2 and own_view(alpha).get("watched_this_year",false)==true and own_view(beta).get("keepsake",false)==true and own_view(alpha).get("years",[])==[1]),"Clients see two watchers; own views show the watch and keepsake"):return
	# wrong distance / cell for watch
	at_cell(host,PB,Day.WATCH_SPOTS.west)
	var bad_watch:Dictionary=await act(beta,Day.WATCH_SPOTS.east,"watch:east")
	if not check(bad_watch.get("ok")==false and str(bad_watch.message)==World.fail("走近燈架或岸邊觀景處。").message,"Watching a spot you are not at is refused (%s)"%bad_watch.get("message","")):return
	# ---- Duplicate watch: no second lamp ----
	snap_rec=JSON.stringify(rec(host))
	at_cell(host,PA,Day.WATCH_SPOTS.pier)
	r=await act(alpha,Day.WATCH_SPOTS.pier,"watch:pier")
	if not check(r.get("ok")==false and str(r.message)==Day.WATCH_DUP and lamps(host,PA)==1 and JSON.stringify(rec(host))==snap_rec,"Duplicate watch refused; still one lamp"):return
	# ---- Full inventory: refused, record unchanged; works after making room ----
	var limit:int=World.ITEM_CATALOG.stack_limit(Day.REWARD)
	players[PC].inventory[Day.REWARD]=limit
	if not check(await travel(host,gamma,PC),"Gamma rides the ferry too"):return
	at_cell(host,PC,Day.WATCH_SPOTS.east)
	snap_rec=JSON.stringify(rec(host))
	r=await act(gamma,Day.WATCH_SPOTS.east,"watch:east")
	if not check(r.get("ok")==false and str(r.message).contains("背包放不下") and JSON.stringify(rec(host))==snap_rec and lamps(host,PC)==limit and not rec(host).keepsake.has(PC) and not rec(host).log.has(PC),"Full bag: watch refused, record NOT saved, no lamp (%s)"%r.get("message","")):return
	players[PC].inventory.erase(Day.REWARD)
	r=await act(gamma,Day.WATCH_SPOTS.east,"watch:east")
	if not check(r.get("ok")==true and lamps(host,PC)==1 and rec(host).keepsake.has(PC),"After making room Gamma watches and receives exactly one lamp"):return
	if not check(await wait_for(func():return public_view(alpha).get("watchers",0)==3),"Public watchers count reaches three"):return
	# ---- Privacy ----
	for viewer in [alpha,beta,gamma]:
		if not check(not has_key(viewer.snapshot,Day.KEY),"A client snapshot never contains the raw %s record"%Day.KEY):return
		var text:=JSON.stringify(viewer.snapshot.get(Day.PUBLIC_KEY,{}))
		if not check(not text.contains(PA) and not text.contains(PB) and not text.contains(PC),"The public view carries no raw token"):return
	# ---- Reconnect Alpha: still one lamp, duplicate still refused ----
	alpha.shutdown()
	if not check(await wait_for(func():return host.peers.size()==3),"Host saw Alpha disconnect"):return
	var back:=make_session("AlphaBack",PA)
	if not check(back.join(address,port,"馬公客",ROOM)==OK,"Reconnect Alpha's profile"):return
	if not check(await wait_for(func():return not back.own_id.is_empty() and region_of(back)==MR and not own_view(back).is_empty()),"Reconnected Alpha is back in magong with views"):return
	if not check(lamps(host,PA)==1 and own_view(back).keepsake==true and own_view(back).watched_this_year==true,"Reconnect: one lamp, views remember the watch"):return
	r=await act(back,Day.WATCH_SPOTS.pier,"watch:pier")
	if not check(r.get("ok")==false and str(r.message)==Day.WATCH_DUP and lamps(host,PA)==1,"After reconnect the duplicate watch is still refused, one lamp"):return
	# ---- Save -> reload ----
	if not check(host.world.save(),"Host saves"):return
	var saved:=World.new()
	if not check(saved.load_world(path),"The save loads"):return
	var kept:Dictionary=saved.state.get(Day.KEY,{})
	var saved_time:=float(saved.state.time)
	if not check(Day.valid(kept,saved_time) and kept.keepsake.size()==3 and Day.state_of(kept,saved_time).log.size()==3 and saved.state.players[PA].inventory.get(Day.REWARD,0)==1 and saved.state.players[PB].inventory.get(Day.REWARD,0)==1 and saved.state.players[PC].inventory.get(Day.REWARD,0)==1,"Reload keeps the validated record and exactly one lamp each"):return
	if not check(JSON.stringify(Day.state_of(kept,saved_time))==JSON.stringify(Day.state_of(rec(host),float(host.world.state.time))) and saved.state.players[PA].collection_acquired.get(Day.REWARD,false)==true,"Reloaded record equals the live one; acquisition flag kept"):return
	saved.state.players[PA].x=Day.WATCH_SPOTS.pier.x+0.5
	saved.state.players[PA].y=Day.WATCH_SPOTS.pier.y+0.5
	var dup_reload:Dictionary=saved.act(PA,"mg-reload-dup2",Day.ACTION,Day.WATCH_SPOTS.pier,"watch:pier")
	if not check(not dup_reload.get("ok",false) and int(saved.state.players[PA].inventory.get(Day.REWARD,0))==1,"After reload the duplicate watch is refused, still one lamp"):return
	# ---- Protected region: no build / dig ----
	at_cell(host,PB,Day.SITE_CELLS.center)
	var tile:Vector2i=Day.SITE_CELLS.center+Vector2i(1,0)
	players[PB].inventory["wood"]=20
	players[PB].inventory["stone"]=20
	var objects_before:=JSON.stringify(host.world.state.objects)
	for pair in [["build","wood"],["build","plank"],["dig",""],["till",""],["plant","wheat_seed"]]:
		var res:Dictionary=host.world.act(PB,"mg-protect-%s"%pair[0],pair[0],tile,pair[1])
		if not check(not res.get("ok",false),"Protected: %s refused next to a rack (%s)"%[pair[0],res.get("message","")]):return
	var res2:Dictionary=host.world.act(PB,"mg-protect-site","build",Day.SITE_CELLS.center,"wood")
	if not check(not res2.get("ok",false) and JSON.stringify(host.world.state.objects)==objects_before and World.REGIONS.protected(tile,MR),"Protected: build on the rack cell refused, objects unchanged"):return
	# ---- After 22:00: lock message, travel home works live and after reload ----
	if not check(await clock(host,t_after,[beta,gamma,back]),"Advance to 22:10 on summer 3"):return
	if not check(await wait_for(func():return public_view(beta).get("phase","")=="interval" and public_view(beta).get("nights",{}).get("16",{}).get("finished",false)==true),"Clients see the night finished"):return
	at_cell(host,PB,Day.SITE_CELLS.east)
	r=await act(beta,Day.SITE_CELLS.east,"light:east:warm")
	if not check(r.get("ok")==false and str(r.message)==Day.OVER,"After the show the racks are packed away (%s)"%r.get("message","")):return
	at_cell(host,PA,Day.STATION)
	var home_a:Dictionary=await hop(back,Day.STATION,World.REGIONS.HOME)
	if not check(home_a.get("ok")==true and await wait_for(func():return region_of(back)==World.REGIONS.HOME),"Alpha rides magong -> home after 22:00"):return
	if not check(players[PA].region==World.REGIONS.HOME and lamps(host,PA)==1,"Alpha is home with the lamp"):return
	saved.state.time=t_after
	saved.state.players[PB].x=Day.STATION.x+0.5
	saved.state.players[PB].y=Day.STATION.y+0.5
	var reload_home:Dictionary=saved.act(PB,"mg-reload-home","transit",Day.STATION,World.REGIONS.HOME)
	if not check(reload_home.get("ok",false)==true and saved.state.players[PB].region==World.REGIONS.HOME,"After reload, travel magong -> home succeeds (%s)"%reload_home.get("message","")):return
	# ---- Night 17 is independent; a second night does not give a second watch; year 2 logs again ----
	if not check(await clock(host,t_prep2,[beta,gamma]),"Advance to 16:40 on summer 4"):return
	at_cell(host,PB,Day.SITE_CELLS.east)
	r=await act(beta,Day.SITE_CELLS.east,"light:east:ocean")
	if not check(r.get("ok")==true and rec(host).nights["17"].lanterns.east.color=="ocean" and rec(host).nights["16"].lanterns.west.color=="coral" and not rec(host).nights["16"].lanterns.has("east"),"Night 17 lights independently of night 16"):return
	if not check(await clock(host,t_show2,[beta,gamma]),"Advance to 20:00 on summer 4"):return
	at_cell(host,PB,Day.WATCH_SPOTS.east)
	r=await act(beta,Day.WATCH_SPOTS.east,"watch:east")
	if not check(r.get("ok")==false and str(r.message)==Day.WATCH_DUP and lamps(host,PB)==1,"Watching the other night in the same year is refused"):return
	if not check(await clock(host,t_year2,[beta,gamma]),"Advance to year 2 summer 3 19:30"):return
	if not check(await wait_for(func():return public_view(beta).get("year",0)==2 and public_view(beta).get("host",{}).get("id","")=="xiaoli" and public_view(beta).get("archive",{}).has("1") and public_view(beta).get("phase","")=="show"),"Year 2 public view: xiaoli hosts, year-1 archive derived"):return
	r=await act(beta,Day.WATCH_SPOTS.east,"watch:east")
	if not check(r.get("ok")==true and not str(r.message).contains(Day.REWARD_NAME) and lamps(host,PB)==1 and rec(host).year==2 and rec(host).log[PB].has("1") and rec(host).log[PB].has("2") and rec(host).archive.has("1"),"Year 2: watch logs again, no second lamp, rollover archived year 1 (%s)"%r.get("message","")):return
	# ---- Beta rides home after the show too (live) ----
	at_cell(host,PB,Day.STATION)
	if not check((await hop(beta,Day.STATION,World.REGIONS.HOME)).get("ok")==true and await wait_for(func():return region_of(beta)==World.REGIONS.HOME),"Beta rides magong -> home in year 2"):return
	finish(0)
