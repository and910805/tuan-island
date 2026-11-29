extends "res://tests/network_egg_basket.gd"
## 吉貝・退潮小石滬日 的伺服器整合：真實 loopback WS 專服 + 兩位隔離 client Session
## （模式同 test_flower_parade_session.gd，輔助函式沿用 network_egg_basket.gd）。
##
## Contract: World.JIBEI_WEIR (ACTION/KEY/VIEW_KEY/KEEPSAKE), World.JIBEI_VENUE (CELLS board/model/field0..2).
## Every action is acted at World.JIBEI_VENUE.CELLS[station]; extra = "<kind>[:<arg>]".
##
## DISCLOSURE (preseeded fixtures, not played through):
##  - Offline World: picnic + board + chapter-one flags written directly, dock_stage=2 (+dock_project_started), no weir record.
##    Both actors start at HOME near the ferry (47,30). Saved and SaveSchema-validated.
##  - Travel is REAL: both clients go home -> jibei through session.perform("transit", ferry cell, "jibei").
##  - Clock: state.time is written on the host to pick the condition and only ever moves FORWARD:
##    seed (high tide) -> dry low tide with ~110s left -> high tide on the same dry day.
##  - Positions: written on host.world.state.players[token].x/y before each request (nobody walks).
##  - dock stage 1 / safe ferry spawn / regular Jibei LAND movement use a SEPARATE offline World loaded from the
##    saved room file (never saved), not a third network client.
const Schema=preload("res://scripts/save_schema.gd")
const Weir=World.JIBEI_WEIR
const Venue=World.JIBEI_VENUE
const Shore=World.JIBEI_SHORE
const Coast=preload("res://scripts/wangan_coast.gd")
const ALPHA:="jibei-weir-alpha-3k7d"
const BETA:="jibei-weir-beta-8m1w"
const FERRY:=Vector2i(47,30)
var completions:Dictionary={}
var offline_seq:=0
var day_base:=0.0

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("JIBEI_WEIR_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

# ---------------------------------------------------------------- fixture --

func centre(cell:Vector2i)->Vector2:
	return Vector2(cell)+Vector2(0.5,0.5)

func place(world:World,token:String,spot:Vector2)->void:
	world.state.players[token].x=spot.x
	world.state.players[token].y=spot.y

## First day (from day 3) whose weather at Jibei is dry; tide elapsed is 0 at every day start (1440 = 6*240).
func find_dry_day()->float:
	for day in range(3,60):
		var start:=float(day)*1440.0
		if not Venue.condition(start+70.0).raining and not Venue.condition(start+190.0).raining and not Venue.condition(start+10.0).raining:
			return start
	return -1.0

func seed_world()->bool:
	var w:=World.new()
	w.save_path=path
	w.state.picnic=true
	w.state.board=true
	w.state.chapter_one={"shipped":true,"watered":true,"harvests":{},"starter_claims":{}}
	w.state.dock_project_started=true
	w.state.dock_stage=2
	w.state.time=day_base+10.0
	for token in [ALPHA,BETA]:
		w.add_player(token,"巡滬客")
		w.state.players[token].region=World.REGIONS.HOME
		place(w,token,centre(FERRY)+Vector2(-1.0,0.0))
		w.state.players[token].inventory.erase(str(Weir.KEEPSAKE))
	w.state.erase(Weir.KEY)
	w.state[World.ORE_ROUTE.STATE_KEY]={"players":{ALPHA:{"stage":0,"day":1,"count":1,"total":1}}}
	w.active_tokens.clear()
	if not w.save():return false
	var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed is Dictionary and not parsed.has(Weir.KEY) and Schema.validate(parsed,World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME)

# ---------------------------------------------------------------- helpers --

func own(session:Session)->Dictionary:
	var value:Variant=session.snapshot.get(Weir.VIEW_KEY,{})
	return value if value is Dictionary else {}

func held(session:Session)->int:
	return int(session.snapshot.get("players",{}).get(session.own_id,{}).get("inventory",{}).get(Weir.KEEPSAKE,0))

func free_port()->int:
	var listener:=TCPServer.new()
	if listener.listen(0,"127.0.0.1")!=OK:return 0
	var port:=listener.get_local_port()
	listener.stop()
	return port

func record(host:Session)->Dictionary:
	var raw:Variant=host.world.state.get(Weir.KEY,{})
	return raw if raw is Dictionary else {}

func bag(host:Session,token:String)->Dictionary:
	return host.world.state.players[token].inventory

func stage(session:Session)->String:
	return str(own(session).get("stage",""))

func stations(session:Session)->Array:
	var v:Variant=own(session).get("stations",[])
	return v if v is Array else []

func region_of(session:Session)->String:
	return str(session.snapshot.get("region_id",""))

func set_time(host:Session,value:float)->bool:
	if value<float(host.world.state.time):return false # fixtures only move forward
	host.world.state.time=value
	return true

func send_raw(session:Session,cell:Vector2i,extra:String)->Dictionary:
	await create_timer(0.12).timeout # stay under the server's 12 requests/second limit
	var sequence:=session.perform(Weir.ACTION,cell,extra)
	if not await wait_for(func():return completions[session].has(sequence)):return {"ok":null}
	return completions[session][sequence]

func act(host:Session,session:Session,token:String,station:String,extra:String)->bool:
	place(host.world,token,centre(Venue.CELLS[station]))
	return (await send_raw(session,Venue.CELLS[station],extra)).get("ok")==true

## Refused and the authoritative record plus both bags are byte-identical afterwards.
func refused(host:Session,session:Session,cell:Vector2i,extra:String,label:String)->bool:
	var before:=JSON.stringify([record(host),bag(host,ALPHA),bag(host,BETA)])
	var result:=await send_raw(session,cell,extra)
	return check(result.get("ok")==false and JSON.stringify([record(host),bag(host,ALPHA),bag(host,BETA)])==before,"Refused and unchanged: "+label)

func leak_free(viewers:Array,label:String)->bool:
	for viewer in viewers:
		var text:=JSON.stringify(viewer.snapshot)
		if not check(not viewer.snapshot.has(Weir.KEY) and not text.contains(ALPHA) and not text.contains(BETA),label+": no raw weir record or actor token in snapshot"):return false
		var view:=own(viewer)
		for key in ["members","contributors","earned_by","claimed_by","players","watched_by"]:
			if not check(not view.has(key),label+": own view has no shared table '%s'"%key):return false
		if not check(not JSON.stringify(view).contains("members"),label+": own view carries no member list"):return false
	return true

## Real ferry/harbor transit through the client session; waits for the region switch in the snapshot.
func ride(host:Session,session:Session,token:String,from_cell:Vector2i,destination:String)->bool:
	place(host.world,token,centre(from_cell))
	await create_timer(0.15).timeout
	var epoch_before:=int(host.world.state.players[token].get("travel_epoch",0))
	session.perform("transit",from_cell,destination)
	return await wait_for(func():
		return region_of(session)==destination and str(host.world.state.players[token].region)==destination \
			and int(host.world.state.players[token].get("travel_epoch",0))>epoch_before and not session.snapshot.get("players",{}).is_empty())

## A fresh offline copy of the saved room; never saved.
func offline(token:String,region:String)->World:
	var w:=World.new()
	if not w.load_world(path):return null
	w.state.players[token].region=region
	w.switch_region(region)
	return w

func offline_act(w:World,token:String,action:String,cell:Vector2i,extra:String)->Dictionary:
	offline_seq+=1
	return w.act(token,"jw-offline-%d"%offline_seq,action,cell,extra)

# -------------------------------------------------------------------- run --

func run()->void:
	if not check(Weir.ACTION=="jibei_weir_day" and Weir.KEY=="jibei_weir_day" and Weir.VIEW_KEY=="own_jibei_weir_day" and str(Weir.KEEPSAKE)=="weir_scene_tray","Contract constants"):return
	if not check(Venue.REGION=="jibei" and Venue.CELLS.board==Shore.BOARD and Venue.CELLS.model==Vector2i(19,21) and Venue.CELLS.field0==Vector2i(23,27) and Venue.CELLS.field1==Shore.STOPS[1] and Venue.REACH>0.0,"Venue cells"):return
	day_base=find_dry_day()
	if not check(day_base>0.0,"Find a dry day"):return
	var low_time:=day_base+70.0
	var high_time:=day_base+190.0
	if not check(not Venue.condition(low_time).high_tide and not Venue.condition(low_time).model and Venue.condition(high_time).high_tide and Venue.condition(high_time).model and Coast.high_tide(day_base+10.0),"Fixture clock: dry low tide, then high tide on the same dry day"):return
	if not check(seed_world(),"Seed picnic done + dock stage 2, both at home, no weir record; SaveSchema accepts"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("WeirHost","weir-host")
	if not check(host.host(port,"小石滬日",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start the dedicated WS room"):return
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",ALPHA)
	var beta:=make_session("Beta",BETA)
	for s in [alpha,beta]:
		completions[s]={}
		s.action_completed.connect(func(sequence:int,action:String,result:Dictionary):if action==Weir.ACTION:completions[s][sequence]=result)
	if not check(alpha.join(address,port,"巡滬客",ROOM)==OK and beta.join(address,port,"巡滬客",ROOM)==OK,"Join alpha and beta"):return
	if not check(await wait_for(func():return not alpha.own_id.is_empty() and not beta.own_id.is_empty() and region_of(alpha)=="home" and region_of(beta)=="home"),"Both clients start at home"):return
	if not check(int(host.world.state.dock_stage)==2 and host.world.state.picnic==true,"Host: dock stage 2, picnic done"):return
	var alpha_access:Dictionary=alpha.snapshot.get("own_festival_access",{})
	var beta_access:Dictionary=beta.snapshot.get("own_festival_access",{})
	if not check(alpha_access.get("mine_lantern")==true and beta_access.get("mine_lantern")==false,"Calendar sends only the viewer's eligibility, even from outside Jinguashi"):return
	if not check(alpha_access.get("jibei")==true and beta_access.get("jibei")==true,"The shared dock unlock grants access to both players"):return
	for access:Dictionary in [alpha_access,beta_access]:
		if not check(access.values().all(func(value):return value is bool),"Festival access contains only eligibility flags"):return


	# ---- Real transit home -> jibei at the ferry (47,30).
	if not check(await ride(host,alpha,ALPHA,FERRY,Venue.REGION),"Alpha travels home -> jibei through session.perform transit"):return
	if not check(await ride(host,beta,BETA,FERRY,Venue.REGION),"Beta travels home -> jibei through session.perform transit"):return
	if not check(await wait_for(func():return not own(alpha).is_empty() and not own(beta).is_empty()),"Both clients receive their own weir view in Jibei"):return
	for token in [ALPHA,BETA]:
		var arrival:=Vector2(float(host.world.state.players[token].x),float(host.world.state.players[token].y))
		if not check(Shore.land(Vector2i(floori(arrival.x),floori(arrival.y))) and not Shore.blocked(Vector2i(floori(arrival.x),floori(arrival.y))) and arrival.distance_to(Shore.ARRIVAL)<=2.0,"Safe ferry spawn at the Jibei harbor for "+token):return

	# ---- Dry low tide.
	if not check(set_time(host,low_time),"Move the clock forward to dry low tide"):return
	if not check(await wait_for(func():return own(alpha).get("high_tide",true)==false and own(beta).get("high_tide",true)==false),"Both views show low tide"):return
	for s in [alpha,beta]:
		var v:=own(s)
		if not check(v.available==true and v.joined==false and v.model==false and v.high_tide==false and v.raining==false and str(v.tide_text)!="" and stage(s)=="idle" and v.earned==false and v.claimed==false and stations(s)==["","",""],"Fresh low-tide view: "+str(v)):return
	if not leak_free([alpha,beta],"Fresh"):return
	var board:Vector2i=Venue.CELLS.board
	var model:Vector2i=Venue.CELLS.model
	var field0:Vector2i=Venue.CELLS.field0
	var field1:Vector2i=Venue.CELLS.field1
	var field2:Vector2i=Venue.CELLS.field2

	# ---- Refusals before joining / wrong place.
	place(host.world,ALPHA,centre(field0))
	if not check(await refused(host,alpha,field0,"inspect:0","Inspect before joining"),"Inspect before join"):return
	place(host.world,ALPHA,centre(board))
	if not check(await refused(host,alpha,board,"watch","Watch before joining"),"Watch before join"):return
	if not check(await refused(host,alpha,board,"claim","Claim before earning"),"Claim before earned"):return
	if not check(not host.world.state.has(Weir.KEY),"No weir record created by refusals"):return
	place(host.world,ALPHA,centre(board)+Vector2(Venue.REACH+3.0,0.0))
	if not check(await refused(host,alpha,board,"join","Join from far away"),"Far join"):return
	place(host.world,ALPHA,centre(board))
	if not check(await refused(host,alpha,field0,"join","Join sent at a field cell"),"Join at the field"):return
	if not check(await refused(host,alpha,model,"join","Join sent at the model cell"),"Join at the model"):return
	if not check(await refused(host,alpha,Vector2i(0,0),"join","Join sent at no station"),"Join at no station"):return
	for bad in ["dance","","join:","join:x","inspect","inspect:","inspect:3","inspect:-1","inspect:x","claim:x","watch:1"]:
		if not check(await refused(host,alpha,board,bad,"bad extra '%s' at the board"%bad),"bad extra"):return
	if not check(not host.world.state.has(Weir.KEY),"Still no weir record after refusals"):return

	# ---- Join at the board.
	if not check(await act(host,alpha,ALPHA,"board","join"),"Alpha joins at the board"):return
	if not check(await act(host,beta,BETA,"board","join"),"Beta joins at the board"):return
	if not check(await wait_for(func():return own(alpha).joined==true and own(beta).joined==true),"Both views show joined"):return
	if not check(await refused(host,beta,board,"join","Join twice"),"Join once"):return
	if not check(await refused(host,alpha,board,"watch","Watch with nothing inspected"),"Early watch"):return
	if not check(await refused(host,alpha,board,"restart","Restart before watched"),"Early restart"):return

	# ---- Low tide: field stations; the model station is closed.
	place(host.world,ALPHA,centre(model))
	if not check(await refused(host,alpha,model,"inspect:2","Inspect at the model while it is dry low tide"),"No model at low tide"):return
	place(host.world,ALPHA,centre(field0)+Vector2(Venue.REACH+3.0,0.0))
	if not check(await refused(host,alpha,field0,"inspect:0","Inspect from far away"),"Far inspect"):return
	place(host.world,ALPHA,centre(field1))
	if not check(await refused(host,alpha,field0,"inspect:0","Inspect:0 sent at field0 while standing at field1"),"Inspect out of reach"):return
	if not check(await refused(host,alpha,field1,"inspect:0","Inspect:0 sent at the field1 cell"),"Inspect:0 at the wrong field"):return
	if not check(await act(host,alpha,ALPHA,"field0","inspect:0"),"Alpha inspects field0 (inspect:0 at (23,27))"):return
	if not check(await wait_for(func():return stations(alpha)==["field","",""] and stage(alpha)=="survey"),"Alpha's view: stations [field,,], survey"):return
	if not check(await refused(host,beta,field0,"inspect:0","Beta repeats field0"),"Duplicate field0"):return
	place(host.world,BETA,centre(field1))
	if not check(await act(host,beta,BETA,"field1","inspect:1"),"Beta inspects field1"):return
	if not check(await wait_for(func():return stations(alpha)==["field","field",""] and stations(beta)==["field","field",""]),"Both views show [field,field,]"):return
	if not check(await refused(host,alpha,board,"watch","Watch with two stations"),"Watch needs three"):return
	if not leak_free([alpha,beta],"Surveying"):return

	# ---- Advance to high tide on the same dry day: field refused, model accepts.
	if not check(set_time(host,high_time),"Move the clock forward to high tide"):return
	if not check(await wait_for(func():return own(alpha).get("high_tide",false)==true and own(beta).get("high_tide",false)==true),"Both views show high tide"):return
	for s in [alpha,beta]:
		if not check(own(s).model==true and own(s).raining==false and str(own(s).tide_text)!="" and own(s).available==true,"High-tide view uses the model: "+str(own(s))):return
	place(host.world,ALPHA,centre(field2))
	if not check(await refused(host,alpha,field2,"inspect:2","Field refused at high tide (inspect:2 at field2)"),"Field refused at high tide"):return
	if not check(stations(alpha)==["field","field",""],"Refused field left the stations alone"):return
	place(host.world,ALPHA,centre(field0))
	if not check(await refused(host,alpha,field0,"inspect:2","inspect:2 sent at field0 at high tide"),"Field0 sent for inspect:2"):return
	place(host.world,ALPHA,centre(model)+Vector2(Venue.REACH+3.0,0.0))
	if not check(await refused(host,alpha,model,"inspect:2","Model from far away"),"Far model"):return
	place(host.world,ALPHA,centre(board))
	if not check(await refused(host,alpha,model,"inspect:2","Model sent while standing at the board"),"Model out of reach"):return
	if not check(await refused(host,alpha,board,"inspect:2","inspect:2 sent at the board cell"),"inspect at the board"):return
	var model_spot:=Vector2(19.0,21.0)+Vector2(0.5,1.5) # (19,21) model cell, one step south of its centre
	host.world.state.players[ALPHA].x=model_spot.x
	host.world.state.players[ALPHA].y=model_spot.y
	var model_seq:=0
	await create_timer(0.12).timeout
	model_seq=alpha.perform(Weir.ACTION,model,"inspect:2")
	if not check(await wait_for(func():return completions[alpha].has(model_seq) and completions[alpha][model_seq].ok==true),"Alpha inspects the model at (19,21): inspect:2"):return
	if not check(await wait_for(func():return stations(alpha)==["field","field","model"] and stations(beta)==["field","field","model"] and stage(alpha)=="ready" and stage(beta)=="ready"),"Shared stations [field,field,model] and both ready"):return
	if not check(await refused(host,beta,model,"inspect:2","Model is already taken"),"Model twice"):return
	if not check(await refused(host,beta,field2,"inspect:2","Field2 after the stations are full"),"Full stations"):return
	if not leak_free([alpha,beta],"Ready"):return

	# ---- Watch from the board, then claim once each.
	place(host.world,ALPHA,centre(board)+Vector2(Venue.REACH+3.0,0.0))
	if not check(await refused(host,alpha,board,"watch","Watch from far away"),"Far watch"):return
	place(host.world,ALPHA,centre(board))
	if not check(await refused(host,alpha,model,"watch","Watch sent at the model cell"),"Watch at the model"):return
	if not check(await refused(host,alpha,board,"claim","Claim before watching"),"Claim before watching"):return
	if not check(own(alpha).earned==false and own(beta).earned==false,"Nothing earned before the watch"):return
	if not check(await act(host,alpha,ALPHA,"board","watch"),"Alpha watches from the board"):return
	if not check(await wait_for(func():return stage(alpha)=="watched" and own(alpha).earned==true and own(beta).earned==true and stage(beta)=="watched"),"Both views show watched and earned"):return
	if not check(await refused(host,beta,board,"watch","Watch twice"),"Watch once"):return
	if not check(held(alpha)==0 and held(beta)==0,"Earning alone grants nothing"):return
	if not check(await refused(host,alpha,field0,"inspect:0","No inspect after watched"),"Inspect after watched"):return
	if not leak_free([alpha,beta],"Earned"):return

	place(host.world,ALPHA,centre(board)+Vector2(Venue.REACH+3.0,0.0))
	if not check(await refused(host,alpha,board,"claim","Claim from far away"),"Claim reach"):return
	place(host.world,ALPHA,centre(board))
	if not check(await refused(host,alpha,model,"claim","Claim sent at the model cell"),"Claim wrong cell"):return
	if not check(await refused(host,alpha,board,"claim:x","Claim with an argument"),"Claim argument"):return
	var claim_seq:=alpha.perform(Weir.ACTION,board,"claim")
	if not check(await wait_for(func():return completions[alpha].has(claim_seq) and completions[alpha][claim_seq].ok==true),"Alpha claims"):return
	if not check(await wait_for(func():return held(alpha)==1 and own(alpha).claimed==true),"Alpha holds one tray"):return
	if not check(await refused(host,alpha,board,"claim","Second claim") and held(alpha)==1,"A second claim is refused"):return
	alpha.request_action.rpc_id(1,claim_seq,Weir.ACTION,board,"claim",region_of(alpha),int(alpha.snapshot.players[alpha.own_id].get("travel_epoch",0)))
	for i in range(20):await process_frame
	if not check(int(bag(host,ALPHA).get(Weir.KEEPSAKE,0))==1,"A resent claim sequence grants nothing more"):return
	if not check(own(beta).earned==true and own(beta).claimed==false and held(beta)==0,"Beta's flags are private and untouched by Alpha's claim"):return
	if not check(await act(host,beta,BETA,"board","claim") and await wait_for(func():return held(beta)==1 and own(beta).claimed==true),"Beta claims"):return
	if not check(await refused(host,beta,board,"claim","Beta claims twice") and held(beta)==1,"Beta cannot claim twice"):return
	if not check(own(alpha).claimed==true and own(beta).claimed==true and stations(alpha)==["field","field","model"],"Both views show claimed with the stations kept"):return
	if not leak_free([alpha,beta],"Claimed"):return

	# ---- Save + reload.
	var expect_bags:={}
	for token in [ALPHA,BETA]:expect_bags[token]=JSON.stringify(bag(host,token),"",true)
	if not check(host.world.save(),"Host saves"):return
	var saved:=World.new()
	if not check(saved.load_world(path) and not saved.recovered_from_backup,"Reload the saved room from the primary file"):return
	var rec:Variant=saved.state.get(Weir.KEY,{})
	if not check(rec is Dictionary and Weir.valid(rec),"Reloaded weir record is valid"):return
	for token in [ALPHA,BETA]:
		if not check(int(saved.state.players[token].inventory.get(Weir.KEEPSAKE,0))==1 and JSON.stringify(saved.state.players[token].inventory,"",true)==expect_bags[token],"Reloaded bag matches the live bag, one tray: "+token):return
		var view:Dictionary=Weir.view(rec,token,true)
		if not check(view.claimed==true and view.joined==true and view.earned==true and view.stations==["field","field","model"],"Reloaded view: claimed for "+token):return
	var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not check(parsed is Dictionary and Schema.validate(parsed,World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME),"Saved file passes SaveSchema"):return

	# ---- Return: Jibei harbor -> home, then home -> Jibei again; progress survives.
	var harbor:Vector2i=Shore.HARBOR
	if not check(await ride(host,alpha,ALPHA,harbor,"home"),"Alpha returns jibei -> home through session.perform transit"):return
	if not check(await ride(host,beta,BETA,harbor,"home"),"Beta returns jibei -> home"):return
	for s in [alpha,beta]:
		if not check(not s.snapshot.has(Weir.VIEW_KEY),"No weir view at home"):return
	if not check(await ride(host,alpha,ALPHA,FERRY,Venue.REGION) and await ride(host,beta,BETA,FERRY,Venue.REGION),"Both travel home -> jibei again"):return
	if not check(await wait_for(func():return own(alpha).get("claimed",false)==true and own(beta).get("claimed",false)==true),"Returning clients still see claimed"):return
	if not check(held(alpha)==1 and held(beta)==1 and stations(beta)==["field","field","model"],"Returned: still one tray each"):return
	place(host.world,ALPHA,centre(board))
	if not check(await refused(host,alpha,board,"claim","Claim after returning") and held(alpha)==1,"No second lifetime claim after returning"):return
	if not leak_free([alpha,beta],"Returned"):return

	# ---- Offline checks on a copy of the saved room (never saved).
	var low:=offline(ALPHA,World.REGIONS.HOME)
	if not check(low!=null,"Load an offline copy at home"):return
	# Dock stage 1 cannot offer the destination.
	low.state.dock_stage=1
	if not check(World.TRANSIT.route_options(low.state,ALPHA,"ferry").filter(func(o):return o.region==Venue.REGION).is_empty(),"Dock stage 1: the ferry offers no Jibei option"):return
	place(low,ALPHA,centre(FERRY))
	var refused_ride:=offline_act(low,ALPHA,"transit",FERRY,Venue.REGION)
	if not check(refused_ride.get("ok")==false and low.player_region(ALPHA)==World.REGIONS.HOME,"Dock stage 1: transit to Jibei refused, player stays home"):return
	# Control at stage 2: offered, goes, and lands on a safe walkable cell.
	low.state.dock_stage=2
	if not check(not World.TRANSIT.route_options(low.state,ALPHA,"ferry").filter(func(o):return o.region==Venue.REGION).is_empty(),"Dock stage 2: the ferry offers Jibei"):return
	place(low,ALPHA,centre(FERRY))
	var went:=offline_act(low,ALPHA,"transit",FERRY,Venue.REGION)
	if not check(went.get("ok")==true and low.player_region(ALPHA)==Venue.REGION,"Dock stage 2: offline transit to Jibei works: "+str(went.get("message",""))):return
	var landing_cell:=Vector2i(floori(float(low.state.players[ALPHA].x)),floori(float(low.state.players[ALPHA].y)))
	if not check(Shore.land(landing_cell) and not Shore.blocked(landing_cell),"Safe ferry spawn: landing is a free land cell"):return
	# Regular Jibei LAND movement.
	low.switch_region(Venue.REGION)
	var sand_start:=centre(Vector2i(30,27))
	place(low,ALPHA,sand_start)
	for step in 4:low.move_player(ALPHA,Vector2(1.0,0.0),0.25)
	var walked:=Vector2(float(low.state.players[ALPHA].x),float(low.state.players[ALPHA].y))
	if not check(walked.x>sand_start.x and absf(walked.y-sand_start.y)<0.01 and Shore.land(Vector2i(floori(walked.x),floori(walked.y))),"Regular Jibei movement: walks east along the sand"):return
	place(low,ALPHA,centre(Vector2i(7,25)))
	for step in 12:low.move_player(ALPHA,Vector2(0.0,-1.0),0.25)
	var pier:=Vector2(float(low.state.players[ALPHA].x),float(low.state.players[ALPHA].y))
	if not check(pier.y>=25.0 and Shore.land(Vector2i(floori(pier.x),floori(pier.y))),"Regular Jibei movement: the pier edge stops a walk into the sea"):return
	low.switch_region(Venue.REGION)
	var collision := [low.blocked(Vector2i(0,0)),low.blocked(board),low.blocked(model),low.blocked(field0)]
	if not check(collision==[true,true,true,false],"Jibei blocking (water, board, model, field): "+str(collision)+" in "+low._region):return
	finish(0)
