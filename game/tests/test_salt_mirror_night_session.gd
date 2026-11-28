extends "res://tests/network_egg_basket.gd"
## 北門・鹽田鏡夜 的伺服器整合：真實 loopback WS 專服 + 兩位 client Session（模式同 test_winter_solstice_session.gd）。
##
## Contract: World.SALT_MIRROR ACTION "salt_mirror_night", VIEW_KEY "own_salt_mirror_night", KEEPSAKE "salt_mirror_tray".
## Join/watch/claim/restart act at the shed (阿曬, SALT_MIRROR_VENUE.SHED); sunny-day adjust acts at the matching
## pool gate (POOLS[i]); rainy-day adjust acts at the shed on a private indoor model. extra = "<action>[:<pool>:<up|down>]".
##
## DISCLOSURE (preseeded fixtures, not played through):
##  - Offline World: chapter story fixture, salt letter, transit home -> 田尾 -> 北門 and salt_intro all go through World.act;
##    each actor's salt_pan record then gets raked=1 WRITTEN directly (not earned via gates/flood/rake). Saved + SaveSchema-validated.
##  - Clock: written forward-only on host.world.state.time to a sunny day (doy 3) and later to a rainy day (doy 5). Inside a
##    weather day, the five settling game minutes are really waited out (server ticks 1 per real second).
##  - Positions: written on host.world.state.players[token].x/y (pools are 10 tiles apart). Cell, reach, gates and every
##    mirror step go through the real network action path.
##  - One temporary raked=0 write on the host proves the experience gate, then it is restored.
const Schema=preload("res://scripts/save_schema.gd")
const M=World.SALT_MIRROR
const Venue=World.SALT_MIRROR_VENUE
const Salt=preload("res://scripts/salt_pan.gd")
const Flower=preload("res://scripts/flower_nursery.gd")
const Tea=preload("res://scripts/tea_ceramics.gd")
const Transit=preload("res://scripts/transit.gd")
const ALPHA:="mirror-net-alpha-4h8s"
const BETA:="mirror-net-beta-9j2q"
const DAY:=1440.0
const SUNNY:=3.0*1440.0+600.0 # cycle index 3 = sunny
const RAINY:=5.0*1440.0+600.0 # cycle index 5 = rainy
const STALL:=Vector2i(43,29)
var completions:Dictionary={}
var serial:=0

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("SALT_MIRROR_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

# ---------------------------------------------------------------- fixture --

func seed_act(w:World,token:String,action:String,p:Vector2i,extra:String="")->bool:
	serial+=1
	var r:Dictionary=w.act(token,"seed-%d"%serial,action,p,extra)
	if not r.ok:push_error("seed step %s failed: %s"%[action,str(r.message)])
	return bool(r.ok)

func story_fixture(w:World,token:String)->void:
	w.state.picnic=true
	w.state.board=true
	w.state.chapter_one.shipped=true
	w.state.chapter_one.watered=true
	var tea:Dictionary=Tea.FRESH.duplicate(true)
	tea.intro=true;tea.potter=true;tea.reused=true;tea.reuse_count=1
	tea.trials={"jar":true,"fiber":true};tea.tea_discussed=true;tea.comparison_complete=true
	w.state.tea_ceramics.players[token]=tea
	var a:Dictionary=Flower.FRESH.duplicate(true)
	a.letter=true;a.intro=true;a.shipped=true;a.complete=true
	for kind in Flower.FLOWERS:
		a.planted[kind]=true;a.harvested[kind]=2;a.saved[kind]=true
	w.state.flower_nursery.players[token]=a
	w.state.players[token].travel_book.visited[Flower.REGION]=true
	if not w.state.flower_nursery.get("garden",{}).get("complete",false):
		w.state.flower_nursery.garden={"given":{"blue_dye":4,"orange_blossom":4,"chime_herb":2},"contributors":{token:10},"complete":true,"completed_at":0.0}

func stand(w:World,token:String,cell:Vector2i)->bool:
	var region:String=w.player_region(token)
	w.switch_region(region)
	var best:=Vector2.ZERO
	var best_d:=INF
	var centre:=Vector2(cell)+Vector2(0.5,0.5)
	for dy in range(-3,4):
		for dx in range(-3,4):
			var pos:=Vector2(cell.x+dx,cell.y+dy)+Vector2(0.5,0.5)
			var d:=pos.distance_to(centre)
			if d<0.9 or d>2.9:continue
			if w.can_stand(pos) and d<best_d:
				best=pos
				best_d=d
	w.switch_region("home")
	if best_d==INF:return false
	w.state.players[token].x=best.x
	w.state.players[token].y=best.y
	return true

func travel(w:World,token:String,destination:String)->bool:
	var points:Dictionary=Transit.points(w.player_region(token))
	if points.is_empty():return false
	var cell:Vector2i=points[points.keys()[0]].cell
	return stand(w,token,cell) and seed_act(w,token,"transit",cell,destination) and w.player_region(token)==destination

func arrive(w:World,token:String)->bool:
	story_fixture(w,token)
	var p:Dictionary=w.state.players[token]
	p["region"]="home"
	p["x"]=float(STALL.x)+0.5
	p["y"]=float(STALL.y)+1.5
	if not seed_act(w,token,"salt_letter",STALL):return false
	if not travel(w,token,Flower.REGION) or not travel(w,token,Salt.REGION):return false
	if not stand(w,token,Salt.SALT_WORKER) or not seed_act(w,token,"salt_intro",Salt.SALT_WORKER):return false
	w.state.salt_pan.players[token].raked=1
	return true

func seed_world()->bool:
	var w:=World.new()
	w.save_path=path
	for token in [ALPHA,BETA]:w.add_player(token,"鏡夜客")
	for token in [ALPHA,BETA]:
		if not arrive(w,token):return false
	w.active_tokens.clear()
	if not w.save():return false
	var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed is Dictionary and not parsed.has(M.KEY) and Schema.validate(parsed,World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME)

# ---------------------------------------------------------------- helpers --

func own(session:Session)->Dictionary:
	var value:Variant=session.snapshot.get(M.VIEW_KEY,{})
	return value if value is Dictionary else {}

func levels_of(session:Session)->Array:
	var v:Variant=own(session).get("levels",[])
	return v if v is Array else []

func held(session:Session)->int:
	return int(session.snapshot.get("players",{}).get(session.own_id,{}).get("inventory",{}).get(M.KEEPSAKE,0))

func place(world:World,token:String,spot:Vector2)->void:
	world.state.players[token].x=spot.x
	world.state.players[token].y=spot.y

func centre(cell:Vector2i)->Vector2:
	return Vector2(cell)+Vector2(0.5,0.5)

func free_port()->int:
	var listener:=TCPServer.new()
	if listener.listen(0,"127.0.0.1")!=OK:return 0
	var port:=listener.get_local_port()
	listener.stop()
	return port

func record(host:Session)->Dictionary:
	var raw:Variant=host.world.state.get(M.KEY,{})
	return raw if raw is Dictionary else {}

func clock(host:Session,to:float,label:String)->bool:
	if not check(to>=float(host.world.state.time),"Clock only moves forward: "+label):return false
	host.world.state.time=to
	return true

func send(session:Session,cell:Vector2i,extra:String)->Dictionary:
	await create_timer(0.12).timeout
	var sequence:=session.perform(M.ACTION,cell,extra)
	if not await wait_for(func():return completions[session].has(sequence)):return {"ok":null}
	return completions[session][sequence]

func ok(session:Session,cell:Vector2i,extra:String)->bool:
	return (await send(session,cell,extra)).get("ok")==true

## Refused and the authoritative record is byte-identical afterwards.
func refused(host:Session,session:Session,cell:Vector2i,extra:String,label:String)->bool:
	var before:=JSON.stringify(record(host))
	var result:=await send(session,cell,extra)
	return check(result.get("ok")==false and JSON.stringify(record(host))==before,"Refused and unchanged: "+label)

## Walk the actor to the right gate then adjust. In fair weather that is the pool; in rain the shed.
func adjust(host:Session,session:Session,token:String,pool:int,dir:String,rain:=false)->bool:
	var cell:Vector2i=Venue.SHED if rain else Venue.POOLS[pool]
	place(host.world,token,centre(cell))
	return await ok(session,cell,"adjust:%d:%s"%[pool,dir])

func leak_free(viewers:Array,label:String)->bool:
	var want:=["available","claimed","earned","joined","levels","minutes","model","stage","targets"]
	for viewer in viewers:
		var text:=JSON.stringify(viewer.snapshot)
		var keys:=own(viewer).keys()
		keys.sort()
		if not check(not viewer.snapshot.has(M.KEY) and not text.contains(ALPHA) and not text.contains(BETA),label+": no raw record or actor token in snapshot"):return false
		if not check(keys==want and not JSON.stringify(own(viewer)).contains("batch") and not JSON.stringify(own(viewer)).contains("models"),label+": own view carries only the contract keys "+str(keys)):return false
	return true

func wait_clock(host:Session,at_least:float)->bool:
	return await wait_for(func():return float(host.world.state.time)>=at_least,15.0)

# -------------------------------------------------------------------- run --

func run()->void:
	if not check(M.ACTION=="salt_mirror_night" and M.KEY=="salt_mirror_night" and M.VIEW_KEY=="own_salt_mirror_night" and M.KEEPSAKE=="salt_mirror_tray","Contract constants"):return
	if not check(Venue.SHED==Vector2i(44,17) and Venue.POOLS==[Vector2i(12,17),Vector2i(22,17),Vector2i(32,17)],"Venue cells"):return
	if not check(not World.SALT_PAN.raining(SUNNY) and World.SALT_PAN.raining(RAINY) and int(SUNNY/DAY)==3 and int(RAINY/DAY)==5,"Fixture days: doy 3 sunny, doy 5 rainy"):return
	if not check(seed_world(),"Seed route, completed nursery, salt record (raked=1) for both; SaveSchema accepts"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("MirrorHost","mirror-host")
	if not check(host.host(port,"鏡夜",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start the dedicated WS room"):return
	if not clock(host,SUNNY,"sunny day"):return
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",ALPHA)
	var beta:=make_session("Beta",BETA)
	for s in [alpha,beta]:
		completions[s]={}
		s.action_completed.connect(func(sequence:int,action:String,result:Dictionary):if action==M.ACTION:completions[s][sequence]=result)
	if not check(alpha.join(address,port,"鏡夜客",ROOM)==OK and beta.join(address,port,"鏡夜客",ROOM)==OK,"Join alpha and beta"):return
	if not check(await wait_for(func():return not own(alpha).is_empty() and not own(beta).is_empty()),"Both clients receive their own mirror view in 北門"):return
	for s in [alpha,beta]:
		if not check(str(s.snapshot.get("region_id",""))==Salt.REGION and own(s).available==true,"Client is in 北門 and the venue is available"):return
		if not check(own(s).model==false and own(s).joined==false and own(s).stage=="idle" and levels_of(s)==[0,3,1] and own(s).targets==[2,1,3],"Fresh sunny view: shared pools, not joined, start levels"):return
	if not leak_free([alpha,beta],"Fresh"):return

	# ---- Preconditions: nothing is written by any refusal.
	var shed:=Venue.SHED
	for token in [ALPHA,BETA]:place(host.world,token,centre(shed))
	host.world.state.salt_pan.players[BETA].raked=0
	if not check(await refused(host,beta,shed,"join","Join without a hand-raked salt"),"Experience gate"):return
	if not check(await wait_for(func():return own(beta).available==false),"Beta's view reports the venue unavailable"):return
	host.world.state.salt_pan.players[BETA].raked=1
	if not check(await wait_for(func():return own(beta).available==true),"Raked restored: available again"):return
	place(host.world,ALPHA,centre(shed)+Vector2(6.0,0.0))
	if not check(await refused(host,alpha,shed,"join","Join from 6 tiles"),"Reach gate"):return
	place(host.world,ALPHA,centre(shed))
	if not check(await refused(host,alpha,shed,"adjust:0:up","Adjust before joining (also wrong cell)"),"Adjust before join"):return
	if not check(await refused(host,alpha,Venue.POOLS[0],"adjust:0:up","Adjust before joining at the pool"),"Adjust before join at pool"):return
	for early in ["watch","claim","restart"]:
		if not check(await refused(host,alpha,shed,early,early+" before joining"),early):return
	for bad in ["join:1","watch:x","claim:x","dance","","adjust","adjust:3:up","adjust:0:left","adjust:0:up:1","adjust:-1:up"]:
		if not check(await refused(host,alpha,shed,bad,"bad extra '%s'"%bad),"bad extra"):return
	for s in [alpha,beta]:
		if not check(await ok(s,shed,"join"),"Join at the shed"):return
	if not check(await wait_for(func():return own(alpha).joined==true and own(beta).joined==true and own(alpha).stage=="tuning" and own(beta).stage=="tuning"),"Both joined and tuning"):return
	if not check(await ok(alpha,shed,"join") and record(host).shared.joined.size()==2,"A repeated join is harmless"):return
	# Pool gates: adjusting from the shed, or at the wrong pool, is refused.
	place(host.world,ALPHA,centre(shed))
	if not check(await refused(host,alpha,Venue.POOLS[0],"adjust:0:up","Adjust at pool 0 while standing at the shed"),"Far from the pool"):return
	place(host.world,ALPHA,centre(Venue.POOLS[1]))
	if not check(await refused(host,alpha,Venue.POOLS[0],"adjust:0:up","Adjust pool 0 while standing at pool 1"),"Wrong pool"):return
	if not check(await refused(host,alpha,Venue.POOLS[1],"adjust:0:up","Pool 0 request sent at pool 1's cell"),"Mismatched cell"):return
	if not check(await refused(host,alpha,shed,"watch","Watch while tuning (at the shed)"),"Too early"):return
	place(host.world,ALPHA,centre(Venue.POOLS[0]))
	if not check(await refused(host,alpha,Venue.POOLS[0],"adjust:0:down","Pool 0 below the minimum"),"Min level"):return
	if not check(levels_of(alpha)==[0,3,1] and levels_of(beta)==[0,3,1],"Nothing moved yet"):return

	# ---- Split adjustments between both actors on the shared pools.
	# Alpha: 0 up, 0 up, 1 down. Beta: 1 down, 2 up, 2 up (last step by beta).
	for step in [[0,"up"],[0,"up"],[1,"down"]]:
		if not check(await adjust(host,alpha,ALPHA,step[0],step[1]),"Alpha adjusts pool %d %s"%[step[0],step[1]]):return
	if not check(await wait_for(func():return levels_of(beta)==[2,2,1]),"Beta sees alpha's three changes on the shared pools"):return
	for step in [[1,"down"],[2,"up"]]:
		if not check(await adjust(host,beta,BETA,step[0],step[1]),"Beta adjusts pool %d %s"%[step[0],step[1]]):return
	if not check(await wait_for(func():return levels_of(alpha)==[2,1,2] and levels_of(beta)==[2,1,2]),"Both see [2,1,2]"):return
	if not check(await adjust(host,beta,BETA,2,"up"),"Beta adjusts pool 2 up (final)"):return
	if not check(await wait_for(func():return levels_of(alpha)==[2,1,3] and levels_of(beta)==[2,1,3] and own(alpha).stage=="settling" and own(beta).stage=="settling"),"Both clients see [2,1,3] settling"):return
	var batch:Array=record(host).shared.batch
	if not check(batch.size()==2 and batch.has(ALPHA) and batch.has(BETA),"The authoritative batch names both adjusters"):return
	var since:=float(record(host).shared.since)
	if not check(own(alpha).minutes>=1 and own(alpha).minutes<=5 and own(alpha).minutes==own(beta).minutes,"Both clients agree on the remaining minutes"):return
	if not check(not own(alpha).earned and not own(beta).earned,"Nobody has earned before watching"):return
	if not check(await refused(host,alpha,shed,"watch","Watch while still settling"),"Settling"):return
	if not check(await refused(host,beta,shed,"claim","Claim before earning"),"Claim before earned"):return
	# Moving a pool back resets the wait: do it and undo it, then wait out five full game minutes again.
	if not check(await adjust(host,alpha,ALPHA,0,"down") and await wait_for(func():return own(beta).stage=="tuning"),"Breaking the balance returns both to tuning"):return
	if not check(await adjust(host,beta,BETA,0,"up") and await wait_for(func():return own(alpha).stage=="settling" and own(beta).stage=="settling"),"Restoring it restarts settling"):return
	var restarted:=float(record(host).shared.since)
	if not check(restarted>=since,"The wait restarts from the latest change"):return
	place(host.world,ALPHA,centre(shed))
	if not check(await refused(host,alpha,shed,"watch","Watch immediately after the last change"),"Restart wait"):return
	# Real five game minutes (the server ticks one game minute per second).
	if not check(await wait_clock(host,restarted+4.0) and float(host.world.state.time)<restarted+5.0+3.0,"Reached 4 game minutes after the last change"):return
	if float(host.world.state.time)<restarted+5.0:
		if not check(await refused(host,beta,shed,"watch","Watch before five full minutes (4)"),"Four minutes"):return
	if not check(await wait_clock(host,restarted+5.0),"Five full game minutes elapsed"):return
	if not check(await wait_for(func():return own(alpha).stage=="ready" and own(beta).stage=="ready"),"Both see the pools ready"):return

	# ---- Watch: shared, credits both adjusters, unique claim.
	place(host.world,BETA,centre(shed))
	if not check(await ok(beta,shed,"watch"),"Beta (not the last adjuster of this batch) watches"):return
	if not check(await wait_for(func():return own(alpha).stage=="watched" and own(beta).stage=="watched" and own(alpha).earned==true and own(beta).earned==true),"Both see the shared watched state and both earned"):return
	if not check(levels_of(alpha)==[2,1,3] and levels_of(alpha)==levels_of(beta),"Shared levels identical on both clients"):return
	if not check(own(alpha).claimed==false and own(beta).claimed==false and held(alpha)==0 and held(beta)==0,"Earned, not yet claimed, no keepsake"):return
	if not check(await ok(alpha,shed,"watch") and (record(host).earned as Array).size()==2,"A rewatch is allowed and credits nothing more"):return
	if not check(await refused(host,alpha,Venue.POOLS[0],"adjust:0:down","Adjust after watching needs a restart"),"Adjust after watch"):return
	if not leak_free([alpha,beta],"Watched"):return

	# Claims: each exactly once; resent sequence grants nothing.
	var claim_seq:=alpha.perform(M.ACTION,shed,"claim")
	if not check(await wait_for(func():return completions[alpha].has(claim_seq)) and completions[alpha][claim_seq].ok==true,"Alpha claims"):return
	if not check(await wait_for(func():return held(alpha)==1 and own(alpha).claimed==true),"Alpha holds one tray"):return
	if not check(await refused(host,alpha,shed,"claim","Second claim") and held(alpha)==1,"A second claim is refused"):return
	alpha.request_action.rpc_id(1,claim_seq,M.ACTION,shed,"claim",str(alpha.snapshot.get("region_id","")),int(alpha.snapshot.players[alpha.own_id].get("travel_epoch",0)))
	for i in range(20):await process_frame
	if not check(int(host.world.state.players[ALPHA].inventory.get(M.KEEPSAKE,0))==1,"A resent claim sequence grants nothing more"):return
	if not check(own(beta).earned==true and own(beta).claimed==false and held(beta)==0,"Beta's earned flag is private and unclaimed"):return
	place(host.world,BETA,centre(shed)+Vector2(6.0,0.0))
	if not check(await refused(host,beta,shed,"claim","Beta claims from afar"),"Claim reach"):return
	place(host.world,BETA,centre(shed))
	if not check(await ok(beta,shed,"claim") and await wait_for(func():return held(beta)==1 and own(beta).claimed==true),"Beta claims"):return
	if not check(await refused(host,beta,shed,"claim","Beta claims twice") and held(beta)==1,"Beta cannot claim twice"):return
	if not check((record(host).earned as Array).is_empty() and (record(host).claimed as Array).size()==2,"Authoritative lists: nothing earned, two claimed"):return
	if not leak_free([alpha,beta],"Claimed"):return

	# Save + reload.
	if not check(host.world.save(),"Host saves"):return
	var saved:=World.new()
	if not check(saved.load_world(path),"Reload the saved room"):return
	var rec:Dictionary=saved.state.get(M.KEY,{})
	var claimed:Array=(rec.get("claimed",[]) as Array).duplicate()
	claimed.sort()
	var want:=[ALPHA,BETA]
	want.sort()
	if not check(M.valid(rec) and claimed==want and (rec.earned as Array).is_empty(),"Reloaded record: both claimed once, none earned"):return
	if not check(int(saved.state.players[ALPHA].inventory.get(M.KEEPSAKE,0))==1 and int(saved.state.players[BETA].inventory.get(M.KEEPSAKE,0))==1,"Reloaded bags hold one tray each"):return
	var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not check(parsed is Dictionary and Schema.validate(parsed,World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME),"Saved file passes SaveSchema"):return
	var shared_before:=JSON.stringify(record(host).shared)

	# ---- Rain: private indoor models at the shed; shared pools untouched; no second award.
	if not clock(host,RAINY,"rainy day"):return
	for token in [ALPHA,BETA]:place(host.world,token,centre(shed))
	if not check(await wait_for(func():return own(alpha).model==true and own(beta).model==true and own(alpha).joined==false and levels_of(alpha)==[0,3,1] and own(alpha).stage=="idle"),"Rain: both see an empty private model"):return
	if not check(own(alpha).claimed==true and own(beta).claimed==true,"Rain: lifetime claim flags carry over"):return
	place(host.world,ALPHA,centre(Venue.POOLS[0]))
	if not check(await refused(host,alpha,Venue.POOLS[0],"adjust:0:up","Rain: pool gates do not work"),"Rain pool gate"):return
	place(host.world,ALPHA,centre(shed))
	if not check(await refused(host,alpha,shed,"adjust:0:up","Rain: adjust before joining the model"),"Rain adjust before join"):return
	for s in [alpha,beta]:
		if not check(await ok(s,shed,"join"),"Rain: join the model"):return
	if not check(await wait_for(func():return own(alpha).joined==true and own(beta).joined==true and own(alpha).stage=="tuning"),"Rain: both joined their own models"):return
	for step in [[0,"up"],[0,"up"],[1,"down"],[1,"down"],[2,"up"],[2,"up"]]:
		if not check(await adjust(host,alpha,ALPHA,step[0],step[1],true),"Rain: alpha adjusts pool %d %s at the shed"%[step[0],step[1]]):return
	if not check(await wait_for(func():return levels_of(alpha)==[2,1,3] and own(alpha).stage=="settling"),"Rain: alpha's model reaches the target"):return
	if not check(levels_of(beta)==[0,3,1] and own(beta).stage=="tuning","Rain: beta's model is private and unmoved"):return
	if not check(JSON.stringify(record(host).shared)==shared_before,"Rain: shared pools never touched"):return
	if not check((record(host).models as Dictionary).has(ALPHA) and (record(host).models as Dictionary).has(BETA),"Rain: one private model each"):return
	if not check(await refused(host,beta,shed,"watch","Rain: beta cannot watch alpha's model"),"Rain beta watch"):return
	var model_since:=float(record(host).models[ALPHA].since)
	if not check(await wait_clock(host,model_since+5.0) and await wait_for(func():return own(alpha).stage=="ready"),"Rain: five game minutes pass"):return
	if not check(await ok(alpha,shed,"watch") and await wait_for(func():return own(alpha).stage=="watched"),"Rain: alpha watches the private model"):return
	if not check(own(beta).stage=="tuning" and levels_of(beta)==[0,3,1] and held(alpha)==1 and held(beta)==1,"Rain: beta untouched; no extra keepsake"):return
	if not check(await refused(host,alpha,shed,"claim","Rain: claim after the lifetime claim") and held(alpha)==1,"Rain: no second tray"):return
	if not check((record(host).earned as Array).is_empty() and (record(host).claimed as Array).size()==2,"Rain: lists unchanged"):return
	if not leak_free([alpha,beta],"Rain"):return
	if not check(host.world.save(),"Host saves after rain"):return
	var after:=World.new()
	var rec2:Dictionary={}
	if not check(after.load_world(path),"Reload after rain"):return
	rec2=after.state.get(M.KEY,{})
	if not check(M.valid(rec2) and rec2.has("shared") and rec2.has("models"),"Reloaded record keeps both variants"):return
	var resumed_shared:=M.view(rec2,ALPHA,float(after.state.time),false)
	var resumed_alpha:=M.view(rec2,ALPHA,float(after.state.time),true)
	var resumed_beta:=M.view(rec2,BETA,float(after.state.time),true)
	if not check(resumed_shared.levels==M.TARGETS and resumed_shared.stage=="watched","Reloaded shared pools preserve their levels and watch state"):return
	if not check((rec2.models as Dictionary).size()==2 and resumed_alpha.levels==M.TARGETS and resumed_alpha.stage=="watched" and resumed_beta.levels==M.START_LEVELS and resumed_beta.stage=="tuning","Reloaded private models keep the two separate boards"):return
	if not check(int(after.state.players[ALPHA].inventory.get(M.KEEPSAKE,0))==1 and int(after.state.players[BETA].inventory.get(M.KEEPSAKE,0))==1,"Final bags: one tray each"):return
	finish(0)
