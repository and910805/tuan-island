extends "res://tests/test_pingxi_wish_night_session.gd"
## 南寮風箏日的伺服器整合：真實 loopback WS 專服（同機）+ 兩個隔離 client Session。
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true, board=true and chapter_one shipped+watered
## (World.TRANSIT.tea_unlocked must hold); Alpha and Beta are written straight into region "nanliao" with
## travel_book.visited={home,yingge,nanliao} (nobody rides the route here) at summer day index 15 (year 1), minute 480.
## Everything else goes through the real Session.perform path and World save/load: choose/launch/indoor, refusals,
## the shared public flight, each player's private view/record, the lifetime charm and the save round trips.
## Host-side shortcuts, all explicit: the world clock is advanced by writing host.world.state.time (forward only);
## players are posed by writing region/x/y on the host (walking is not under test; the sender's own pose is what the
## server must judge). The charm is placed/lifted at home through real "build"/"remove" after an explicit home pose,
## with the same candidate cells the Pingxi lamp case uses.
## Extras are the literals "choose:fish"/"choose:bird", "launch", "indoor"; a blank extra is never sent.
## Normal actions go through the inherited act() (Session.perform, 0.15 s apart, below the 12/s limit).
## The fixture save is the per-process user:// temp file removed in finish(); no player save is read or written.
const KITE=World.NANLIAO_KITE
const HARBOR=World.NANLIAO_HARBOR
const ART=World.NANLIAO_KITE_ART
const NA:="nanliao-kite-alpha-3h8r"
const NB:="nanliao-kite-beta-6c2z"
const FLIGHT_KEY:="nanliao_kite_flight"
var charm_block:="not-run"

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("NANLIAO_KITE_DAY_SESSION checks=%d exit=%d charm_place_remove=%s"%[checks,code,charm_block])
	quit(code)

func krec(host:Session,token:String)->Dictionary:
	var raw:Variant=host.world.state.players[token].get(KITE.KEY,{})
	return raw if raw is Dictionary else {"invalid":true}

func kview(session:Session)->Dictionary:
	var raw:Variant=session.snapshot.get(KITE.VIEW_KEY,{})
	return raw if raw is Dictionary else {}

func kflight(session:Session)->Dictionary:
	var raw:Variant=session.snapshot.get(FLIGHT_KEY,{})
	return raw if raw is Dictionary else {}

func host_flight(host:Session)->Dictionary:
	var raw:Variant=host.world.state.get(FLIGHT_KEY,{})
	return raw if raw is Dictionary else {}

func bag_charms(host:Session,token:String)->int:
	return int(host.world.state.players[token].inventory.get(ART.CHARM,0))

## Bag plus charms placed at home by this owner.
func charms(host:Session,token:String)->int:
	host.world.switch_region(World.REGIONS.HOME)
	var total:=bag_charms(host,token)
	for object in host.world.state.objects.values():
		if object is Dictionary and object.get("type","")==ART.CHARM and object.get("owner",token)==token:total+=1
	return total

func all_at(viewers:Array,t:float)->bool:
	for viewer in viewers:
		if snap_time(viewer)<t:return false
	return true

## Advance the host clock (forward only) and wait until every client's snapshot has reached it.
func clock(host:Session,t:float,viewers:Array)->bool:
	if float(host.world.state.time)>t:return false
	host.world.state.time=t
	return await wait_for(func():return all_at(viewers,t))

func run()->void:
	var craft:Vector2i=HARBOR.SITES.craft
	var field:Vector2i=HARBOR.SITES.field
	var craft_pos:=Vector2(craft)+Vector2(0.5,1.5)
	var field_pos:=Vector2(field)+Vector2(0.5,0.5)
	var near_field:=Vector2(field)+Vector2(1.5,1.5)
	var far_pos:=Vector2(HARBOR.STATION)+Vector2(0.5,0.5)
	var t_start:=stamp(1,15,480.0)
	var t_early:=stamp(1,15,520.0)
	var t_lull:=stamp(1,15,540.0)
	var t_steady:=stamp(1,15,548.0)
	var t_gust:=stamp(1,15,554.0)
	var t_next:=stamp(1,15,565.0)
	var t_year2:=stamp(2,16,600.0)
	# ---- Contract ----
	if not check(KITE.ACTION=="nanliao_kite_day" and KITE.VIEW_KEY=="own_nanliao_kite_day" and HARBOR.REGION=="nanliao" and ART.CHARM=="nanliao_kite_charm" and World.NANLIAO_HARBOR==HARBOR,"Contract: World.NANLIAO_KITE/.NANLIAO_HARBOR/.NANLIAO_KITE_ART keys"):return
	if not check(KITE.calendar(t_early).phase=="invite" and KITE.calendar(t_lull).phase=="open" and KITE.wind_at(t_lull,"fine")=="lull" and KITE.wind_at(t_steady,"fine")=="steady" and KITE.wind_at(t_gust,"fine")=="gust" and KITE.wind_at(t_next,"fine")=="steady","Contract: 08:40 invite, 09:00 lull, 09:08 steady, 09:14 gust, 09:25 steady on day 15"):return
	if not check(World.nanliao_kite_weather(t_steady)=="fine" and World.nanliao_kite_weather(t_year2)=="rain" and KITE.calendar(t_year2).phase=="replay" and int(KITE.calendar(t_year2).year)==2 and KITE.wind_at(t_year2,"rain")=="gust","Contract: year 1 day 15 is fair; year 2 day 16 is a rainy replay day"):return
	if not check(not HARBOR.blocked(craft_pos) and not HARBOR.blocked(field_pos) and not HARBOR.blocked(near_field) and not HARBOR.blocked(far_pos),"Fixture poses are walkable"):return
	var reach:=HARBOR.REACH
	if not check(craft_pos.distance_to(Vector2(craft)+Vector2(0.5,0.5))<=reach and field_pos.distance_to(Vector2(field)+Vector2(0.5,0.5))<=reach and near_field.distance_to(Vector2(field)+Vector2(0.5,0.5))<=reach and craft_pos.distance_to(Vector2(field)+Vector2(0.5,0.5))>reach and field_pos.distance_to(Vector2(craft)+Vector2(0.5,0.5))>reach and far_pos.distance_to(Vector2(field)+Vector2(0.5,0.5))>reach,"Fixture poses: craft/field poses reach only their own site; far pose reaches neither"):return
	# ---- Fixture ----
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.board=true
	fixture.state.chapter_one={"shipped":true,"watered":true,"harvests":{},"starter_claims":{}}
	fixture.state.time=t_start
	for token in [NA,NB]:
		fixture.add_player(token,"南寮客")
		var person:Dictionary=fixture.state.players[token]
		person.region=HARBOR.REGION
		person.travel_book.visited["yingge"]=true
		person.travel_book.visited[HARBOR.REGION]=true
		person.x=craft_pos.x
		person.y=craft_pos.y
	if not check(World.TRANSIT.tea_unlocked(fixture.state) and World.TRANSIT.valid(fixture.state.players[NA].travel_book) and fixture.save(),"Save a chapter-1-complete picnic world with both players at the Nanliao craft stall"):return
	var seeded:=World.new()
	if not check(seeded.load_world(path) and seeded.state.players.size()==2 and seeded.state.players[NA].region==HARBOR.REGION and absf(float(seeded.state.time)-t_start)<1.0 and World.TRANSIT.tea_unlocked(seeded.state),"Fixture loads: two players in nanliao, clock at summer day 15 08:00, tea route unlocked"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("KiteHost","kite-host")
	if not check(host.host(port,"南寮",path,ROOM,"127.0.0.1",true,"websocket")==OK and host.world.save_path==path,"Start the dedicated WS room on the fixture"):return
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",NA)
	var beta:=make_session("Beta",NB)
	if not check(alpha.join(address,port,"南寮客",ROOM)==OK and beta.join(address,port,"南寮客",ROOM)==OK,"Join two isolated clients"):return
	if not check(await wait_for(func():return not alpha.own_id.is_empty() and not beta.own_id.is_empty() and region_of(alpha)==HARBOR.REGION and region_of(beta)==HARBOR.REGION and not kview(alpha).is_empty() and not kview(beta).is_empty()),"Both clients are in nanliao and receive their private kite view"):return
	var players:Dictionary=host.world.state.players
	if not check(players.size()==2 and alpha.own_id!=beta.own_id,"Host holds exactly two players"):return
	var viewers:=[alpha,beta]
	place(host,NA,craft_pos)
	place(host,NB,craft_pos)
	# ---- Early (before 09:00) is refused ----
	if not check(await clock(host,t_early,viewers),"Clock to 08:40 for both clients"):return
	if not check(kview(alpha).phase=="invite" and kview(beta).phase=="invite" and kview(alpha).can_choose==false and kview(alpha).pattern=="","Both views: invite phase, nothing choosable"):return
	var early:Dictionary=await act(alpha,KITE.ACTION,craft,"choose:fish")
	if not check(early.get("ok")==false and krec(host,NA)=={} and krec(host,NB)=={} and charms(host,NA)==0,"Refused: choose:fish at 08:40 (%s); records stay empty"%early.get("message","")):return
	# ---- 09:00 lull: choose works, launch does not ----
	if not check(await clock(host,t_lull,viewers),"Clock to 09:00 (lull) for both clients"):return
	if not check(await wait_for(func():return kview(alpha).get("phase","")=="open" and kview(beta).get("phase","")=="open"),"Both views: open phase"):return
	var ta:=snap_time(alpha)
	var tb:=snap_time(beta)
	if not check(absf(ta-tb)<=3.0 and KITE.calendar(ta).phase==KITE.calendar(tb).phase and kview(alpha).wind=="lull" and kview(beta).wind=="lull","Both clients share the clock (%.1f vs %.1f) and see lull wind"%[ta,tb]):return
	# Unparseable extras are refused (a blank extra is deliberately never used).
	var bad_cases:Array=[["choose",craft],["choose:kite",craft],["launch:x",field],["dance",craft]]
	for entry in bad_cases:
		var bad:Dictionary=await act(beta,KITE.ACTION,entry[1],entry[0])
		if not check(bad.get("ok")==false and krec(host,NB)=={},"Refused: Beta extra '%s' leaves his record empty"%entry[0]):return
	var choose_a:Dictionary=await act(alpha,KITE.ACTION,craft,"choose:fish")
	var choose_b:Dictionary=await act(beta,KITE.ACTION,craft,"choose:bird")
	if not check(choose_a.get("ok")==true and choose_b.get("ok")==true and krec(host,NA).get("pattern")=="fish" and krec(host,NB).get("pattern")=="bird" and krec(host,NA).get("history",[1])==[] and krec(host,NB).get("history",[1])==[],"Alpha chooses fish, Beta chooses bird independently (%s / %s)"%[choose_a.get("message",""),choose_b.get("message","")]):return
	if not check(await wait_for(func():return kview(alpha).get("pattern","")=="fish" and kview(beta).get("pattern","")=="bird"),"Each client's own view shows only its own pattern"):return
	if not check(kview(alpha).can_launch==false and kview(beta).can_launch==false and kview(alpha).launched==false,"Lull: chosen but neither view can launch"):return
	# ---- Sender position is judged per sender ----
	place(host,NA,field_pos)
	var a_before:=JSON.stringify(krec(host,NA))
	var b_before:=JSON.stringify(krec(host,NB))
	var wrong_site:Dictionary=await act(alpha,KITE.ACTION,craft,"choose:bird")
	if not check(wrong_site.get("ok")==false and JSON.stringify(krec(host,NA))==a_before,"Refused: Alpha at the field cannot choose at the craft stall, although Beta stands there (%s)"%wrong_site.get("message","")):return
	var low_wind:Dictionary=await act(alpha,KITE.ACTION,field,"launch")
	if not check(low_wind.get("ok")==false and str(low_wind.get("message","")).contains("風還不穩") and JSON.stringify(krec(host,NA))==a_before and host_flight(host).is_empty() and charms(host,NA)==0,"Refused: launch in lull wind at the field (%s); no flight, no charm"%low_wind.get("message","")):return
	# ---- Steady window opens at 09:08 for every client ----
	if not check(await clock(host,t_steady,viewers),"Clock to 09:08 for both clients"):return
	if not check(await wait_for(func():return kview(alpha).get("wind","")=="steady" and kview(beta).get("wind","")=="steady" and kview(alpha).get("can_launch",false)==true and kview(beta).get("can_launch",false)==true),"Both clients see steady wind and can launch at 09:08"):return
	if not check(KITE.wind_at(snap_time(alpha),"fine")=="steady" and KITE.wind_at(snap_time(beta),"fine")=="steady","Each client's own clock reads steady wind"):return
	# Beta is at the craft stall (far from the field) while Alpha stands at the field.
	var far_launch:Dictionary=await act(beta,KITE.ACTION,field,"launch")
	if not check(far_launch.get("ok")==false and JSON.stringify(krec(host,NB))==b_before and host_flight(host).is_empty() and charms(host,NB)==0,"Refused: steady wind, but Beta's own pose is at the craft stall, not the field (%s)"%far_launch.get("message","")):return
	# ---- Alpha launches ----
	var launch_a:Dictionary=await act(alpha,KITE.ACTION,field,"launch")
	if not check(launch_a.get("ok")==true,"Alpha launches in steady wind (%s)"%launch_a.get("message","")):return
	var flight:=host_flight(host)
	var f_start:=float(flight.get("start",-1.0))
	if not check(flight.size()==2 and flight.get("pattern")=="fish" and f_start>=t_steady and f_start<t_steady+3.0,"Host flight: pattern fish, start at 09:08 (%.2f)"%f_start):return
	var a_rec:=krec(host,NA)
	if not check(a_rec.get("history",[]).size()==1 and a_rec.history[0].pattern=="fish" and a_rec.history[0].mode=="field" and int(a_rec.history[0].year)==1 and KITE.valid(a_rec,float(host.world.state.time)),"Alpha's record: one field launch of fish in year 1"):return
	if not check(bag_charms(host,NA)==1 and charms(host,NA)==1 and bag_charms(host,NB)==0,"Alpha received exactly one charm; Beta none"):return
	# ---- Beta near the field sees the same public flight; his own state stays his ----
	place(host,NB,near_field)
	if not check(await wait_for(func():return kflight(alpha).get("pattern","")=="fish" and kflight(beta).get("pattern","")=="fish"),"Both clients receive the public fish flight"):return
	if not check(kflight(alpha)==kflight(beta) and absf(float(kflight(beta).start)-f_start)<0.001 and kflight(beta).size()==2,"Alpha and Beta see the identical flight record {start, pattern}"):return
	if not check(kview(beta).pattern=="bird" and kview(beta).launched==false and kview(beta).history.is_empty() and kview(alpha).pattern=="fish" and kview(alpha).launched==true,"Beta's own view stays bird/unlaunched while the public flight is fish"):return
	# ---- Active flight blocks Beta ----
	if not check(float(host.world.state.time)<f_start+5.0,"Flight is still active on the host clock"):return
	var b_snapshot:=JSON.stringify(krec(host,NB))
	var blocked:Dictionary=await act(beta,KITE.ACTION,field,"launch")
	if not check(blocked.get("ok")==false and str(blocked.get("message","")).contains("還在飛") and JSON.stringify(krec(host,NB))==b_snapshot and host_flight(host)==flight and charms(host,NB)==0,"Refused: Beta cannot launch while Alpha's kite flies (%s); no record change, no charm"%blocked.get("message","")):return
	# ---- start+5: flight over, but the wind decides next ----
	if not check(await clock(host,t_gust,viewers),"Clock to 09:14, past start+5"):return
	if not check(await wait_for(func():return kflight(alpha).is_empty() and kflight(beta).is_empty()),"Both clients drop the finished flight (past start+5)"):return
	var gust:Dictionary=await act(beta,KITE.ACTION,field,"launch")
	if not check(gust.get("ok")==false and str(gust.get("message","")).contains("風還不穩") and JSON.stringify(krec(host,NB))==b_snapshot and charms(host,NB)==0,"Refused: flight is over but 09:14 is gust wind (%s)"%gust.get("message","")):return
	# ---- Next steady window: Beta launches ----
	if not check(await clock(host,t_next,viewers),"Clock to the next steady window 09:25"):return
	if not check(await wait_for(func():return kview(beta).get("wind","")=="steady" and kview(beta).get("can_launch",false)==true),"Beta's view shows steady wind, can launch"):return
	var launch_b:Dictionary=await act(beta,KITE.ACTION,field,"launch")
	if not check(launch_b.get("ok")==true,"Beta launches in the next steady window (%s)"%launch_b.get("message","")):return
	var flight_b:=host_flight(host)
	if not check(flight_b.get("pattern")=="bird" and float(flight_b.get("start",-1.0))>=t_next and float(flight_b.start)>f_start+5.0,"Host flight is now Beta's bird, started after the first flight ended"):return
	var b_rec:=krec(host,NB)
	if not check(b_rec.get("history",[]).size()==1 and b_rec.history[0].pattern=="bird" and b_rec.history[0].mode=="field" and KITE.valid(b_rec,float(host.world.state.time)) and JSON.stringify(krec(host,NA))==JSON.stringify(a_rec),"Beta's record: one field launch of bird; Alpha's record untouched"):return
	if not check(bag_charms(host,NA)==1 and bag_charms(host,NB)==1 and charms(host,NA)==1 and charms(host,NB)==1,"Each player holds exactly one charm"):return
	if not check(await wait_for(func():return kflight(alpha).get("pattern","")=="bird" and kflight(beta).get("pattern","")=="bird" and kview(beta).get("launched",false)==true),"Both clients see the bird flight; Beta's view is launched"):return
	if not check(kview(alpha).pattern=="fish" and kview(beta).pattern=="bird" and kflight(alpha)==kflight(beta),"Public flight is shared; each own view keeps its own pattern"):return
	# ---- No second launch or charm in the same year ----
	var a_done:=JSON.stringify(krec(host,NA))
	var b_done:=JSON.stringify(krec(host,NB))
	place(host,NA,field_pos)
	var again_a:Dictionary=await act(alpha,KITE.ACTION,field,"launch")
	var again_b:Dictionary=await act(beta,KITE.ACTION,field,"launch")
	place(host,NA,craft_pos)
	var calm_indoor:Dictionary=await act(alpha,KITE.ACTION,craft,"indoor")
	var rechoose:Dictionary=await act(alpha,KITE.ACTION,craft,"choose:bird")
	if not check(again_a.get("ok")==false and again_b.get("ok")==false and calm_indoor.get("ok")==false and rechoose.get("ok")==false and JSON.stringify(krec(host,NA))==a_done and JSON.stringify(krec(host,NB))==b_done and charms(host,NA)==1 and charms(host,NB)==1,"Refused: repeat launch, fair-weather indoor and re-choose in year 1; still one charm each"):return
	# ---- Privacy ----
	for viewer in viewers:
		var seen:Dictionary=viewer.snapshot.get("players",{})
		if not check(not viewer.snapshot.has(KITE.KEY),"A client snapshot carries no raw %s record at the top level"%KITE.KEY):return
		for id in seen:
			if not check(not seen[id].has(KITE.KEY),"Player entry %s carries no raw kite record"%id):return
			if id!=viewer.own_id and not check(not seen[id].has("inventory"),"Other player %s's inventory is not shared"%id):return
		var shared:Dictionary=kflight(viewer)
		if not check(shared.size()==2 and shared.has("start") and shared.has("pattern"),"The public flight is only {start, pattern}"):return
	if not check(not JSON.stringify(beta.snapshot).contains(NA) and not JSON.stringify(alpha.snapshot).contains(NB) and not JSON.stringify(beta.snapshot).contains(NB) and not JSON.stringify(alpha.snapshot).contains(NA),"Snapshots carry no raw token of either player"):return
	if not check(kview(alpha).history.size()==1 and kview(alpha).history[0].pattern=="fish" and kview(beta).history.size()==1 and kview(beta).history[0].pattern=="bird","Each view's history holds only its own year-1 launch"):return
	# ---- Save round trip while Beta's flight is active ----
	var saved:=reload(host)
	if not check(saved!=null and saved.state.players.size()==2,"Host saves and the file reloads with two players"):return
	var saved_now:=float(saved.state.time)
	var saved_flight:Variant=saved.state.get(FLIGHT_KEY,{})
	if not check(saved_flight is Dictionary and saved_flight.get("pattern")=="bird" and absf(float(saved_flight.get("start",-1.0))-float(flight_b.start))<0.001 and saved_flight.size()==2,"Reload keeps the active flight (bird, same start)"):return
	if not check(KITE.valid(saved.state.players[NA][KITE.KEY],saved_now) and KITE.valid(saved.state.players[NB][KITE.KEY],saved_now),"Reloaded records are valid for the saved clock"):return
	var ra:Dictionary=KITE.view(saved.state.players[NA][KITE.KEY],saved_now,World.nanliao_kite_weather(saved_now))
	var rb:Dictionary=KITE.view(saved.state.players[NB][KITE.KEY],saved_now,World.nanliao_kite_weather(saved_now))
	if not check(ra.launched==true and ra.pattern=="fish" and ra.history.size()==1 and rb.launched==true and rb.pattern=="bird" and rb.history.size()==1,"Reload: Alpha launched fish, Beta launched bird"):return
	if not check(int(saved.state.players[NA].inventory.get(ART.CHARM,0))==1 and int(saved.state.players[NB].inventory.get(ART.CHARM,0))==1,"Reload: one charm each"):return
	# ---- Home: place and lift the charm (same candidate cells as the Pingxi lamp case) ----
	var placed_at:Array=[]
	var scoped:=false
	for pair in [[alpha,NA],[beta,NB]]:
		var who:Session=pair[0]
		var token:String=pair[1]
		var was_active:bool=not World.nanliao_flight(host_flight(host),float(host.world.state.time)).is_empty()
		players[token].region=World.REGIONS.HOME
		if not check(await wait_for(func():return region_of(who)==World.REGIONS.HOME),"%s is posed at home by the host (explicit)"%token):return
		if was_active and not scoped:
			scoped=true
			if not check(not who.snapshot.has(KITE.VIEW_KEY) and not who.snapshot.has(FLIGHT_KEY),"Region-scoped: the home snapshot carries neither the kite view nor the public flight"):return
		var placed_cell:=Vector2i(-1,-1)
		for cell in HOME_CANDIDATES:
			place(host,token,Vector2(cell)+Vector2(1.5,0.5))
			var attempt:Dictionary=await act(who,"build",cell,ART.CHARM)
			host.world.switch_region(World.REGIONS.HOME)
			if attempt.get("ok")==true and host.world.state.objects.get(World.key(cell),{}).get("type","")==ART.CHARM:
				placed_cell=cell
				break
		if not check(placed_cell.x>=0,"%s: a clear home tile accepts the charm"%token):return
		if not check(bag_charms(host,token)==0 and charms(host,token)==1,"%s placed the charm at %s: out of the bag, one charm in total"%[token,placed_cell]):return
		var lift:Dictionary=await act(who,"remove",placed_cell,"")
		host.world.switch_region(World.REGIONS.HOME)
		if not check(lift.get("ok")==true and not host.world.state.objects.has(World.key(placed_cell)) and bag_charms(host,token)==1 and charms(host,token)==1,"%s lifted the charm: back in the bag, still exactly one"%token):return
		placed_at.append(placed_cell)
		players[token].region=HARBOR.REGION
		place(host,token,craft_pos)
		if not check(await wait_for(func():return region_of(who)==HARBOR.REGION and not kview(who).is_empty()),"%s returns to nanliao with the kite view restored"%token):return
	charm_block="placed+lifted at %s"%[placed_at]
	if not check(JSON.stringify(krec(host,NA))==a_done and JSON.stringify(krec(host,NB))==b_done,"The home detour leaves both kite records untouched"):return
	# ---- Year 2: rainy replay day, indoor at the craft stall, no second charm ----
	if not check(await clock(host,t_year2,viewers),"Clock to year 2, summer day index 16 (replay), rain"):return
	if not check(await wait_for(func():return kview(alpha).get("year",0)==2 and kview(beta).get("year",0)==2 and kview(alpha).get("phase","")=="replay"),"Both clients reach year 2 in the replay phase"):return
	var va:=kview(alpha)
	var vb:=kview(beta)
	if not check(va.pattern=="" and va.launched==false and va.can_choose==true and va.wind=="gust" and va.indoor==false and va.history.size()==1 and vb.pattern=="" and vb.launched==false and vb.history.size()==1,"Year 2 starts fresh for both (rain = gust, history persists)"):return
	if not check(kflight(alpha).is_empty() and kflight(beta).is_empty(),"No public flight is showing in year 2"):return
	var choose_a2:Dictionary=await act(alpha,KITE.ACTION,craft,"choose:bird")
	var choose_b2:Dictionary=await act(beta,KITE.ACTION,craft,"choose:fish")
	if not check(choose_a2.get("ok")==true and choose_b2.get("ok")==true,"Both choose again in the replay (%s / %s)"%[choose_a2.get("message",""),choose_b2.get("message","")]):return
	if not check(await wait_for(func():return kview(alpha).get("pattern","")=="bird" and kview(alpha).get("indoor",false)==true and kview(beta).get("pattern","")=="fish" and kview(beta).get("indoor",false)==true),"Rain: each view offers indoor for its own pattern"):return
	if not check(kview(alpha).can_launch==false and kview(beta).can_launch==false,"Rain: neither view can launch outdoors"):return
	var year1_flight:=host_flight(host)
	place(host,NA,field_pos)
	var rain_launch:Dictionary=await act(alpha,KITE.ACTION,field,"launch")
	place(host,NA,craft_pos)
	if not check(rain_launch.get("ok")==false and host_flight(host)==year1_flight and krec(host,NA).history.size()==1,"Refused: outdoor launch in the rain (%s); no new flight"%rain_launch.get("message","")):return
	var indoor_a:Dictionary=await act(alpha,KITE.ACTION,craft,"indoor")
	var indoor_b:Dictionary=await act(beta,KITE.ACTION,craft,"indoor")
	if not check(indoor_a.get("ok")==true and indoor_b.get("ok")==true,"Both finish year 2 indoors at the craft stall (%s / %s)"%[indoor_a.get("message",""),indoor_b.get("message","")]):return
	var a2:=krec(host,NA)
	var b2:=krec(host,NB)
	if not check(a2.history.size()==2 and a2.history[1].year==2 and a2.history[1].pattern=="bird" and a2.history[1].mode=="indoor" and b2.history.size()==2 and b2.history[1].pattern=="fish" and b2.history[1].mode=="indoor" and a2.history[0].mode=="field" and KITE.valid(a2,float(host.world.state.time)) and KITE.valid(b2,float(host.world.state.time)),"Year 2 adds one indoor row each (Alpha bird, Beta fish); year-1 rows intact"):return
	if not check(bag_charms(host,NA)==1 and bag_charms(host,NB)==1 and charms(host,NA)==1 and charms(host,NB)==1,"No second charm in year 2: still one each"):return
	if not check(host_flight(host)==year1_flight,"Indoor painting starts no public flight"):return
	if not check(await wait_for(func():return kview(alpha).get("launched",false)==true and kview(beta).get("launched",false)==true and kview(alpha).history.size()==2 and kview(beta).history.size()==2 and kview(alpha).indoor==false),"Both views are finished with two years of history"):return
	var a2_done:=JSON.stringify(a2)
	var again_indoor:Dictionary=await act(alpha,KITE.ACTION,craft,"indoor")
	var again_choose:Dictionary=await act(beta,KITE.ACTION,craft,"choose:bird")
	if not check(again_indoor.get("ok")==false and again_choose.get("ok")==false and JSON.stringify(krec(host,NA))==a2_done and charms(host,NA)==1 and charms(host,NB)==1,"Refused: a repeat indoor or re-choose in year 2; still one charm each"):return
	for viewer in viewers:
		var seen2:Dictionary=viewer.snapshot.get("players",{})
		for id in seen2:
			if not check(not seen2[id].has(KITE.KEY),"Year 2: player entry %s carries no raw kite record"%id):return
		if not check(not viewer.snapshot.has(KITE.KEY) and not JSON.stringify(viewer.snapshot).contains(NA) and not JSON.stringify(viewer.snapshot).contains(NB),"Year 2: no raw record or token reaches a client"):return
	# ---- Final round trip ----
	var final:=reload(host)
	if not check(final!=null,"Final save reloads"):return
	var final_now:=float(final.state.time)
	if not check(KITE.valid(final.state.players[NA][KITE.KEY],final_now) and KITE.valid(final.state.players[NB][KITE.KEY],final_now) and KITE.history(final.state.players[NA][KITE.KEY]).size()==2 and KITE.history(final.state.players[NB][KITE.KEY]).size()==2 and KITE.history(final.state.players[NA][KITE.KEY])[1].mode=="indoor","Final reload: two history rows each, valid records"):return
	if not check(int(final.state.players[NA].inventory.get(ART.CHARM,0))==1 and int(final.state.players[NB].inventory.get(ART.CHARM,0))==1,"Final reload: one charm each"):return
	finish(0)
