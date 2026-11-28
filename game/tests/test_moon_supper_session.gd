extends "res://tests/network_egg_basket.gd"
## 中秋・柚香月宴的伺服器整合：真實 loopback WS 專服（同機）+ 兩位 client Session。
##
## Contract (World.MOON_SUPPER = M): ACTION/KEY "moon_supper", VIEW_KEY "own_moon_supper", KEEPSAKE "pomelo_platter".
## Actions at Community.table_cell(state) (HOME, picnic gate, reach AUTUMN_FEAST.REACH 3.2), extra "<action>" or "<action>:<arg>".
## Own view: {calendar, joined, picked, plated, guest, viewing, finished, earned, claimed, table_count}; no identities.
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true and community.table=CANDIDATES[0] are saved;
## the clock is written on host.world.state.time (autumn day 8 = open phase); positions are written on the
## authoritative host.world.state.players[token].x/y (HOME region, nobody walks). Cell, reach, gates and every
## moon-supper step still go through the real network action path. Build/remove uses the host World's existing
## "build"/"remove" actions directly (fixture driver, not network).
const Community=preload("res://scripts/community.gd")
const M=World.MOON_SUPPER
const V=World.MOON_SUPPER_VENUE
const G=World.MOON_SUPPER_GUESTS
const NO_AT:=Vector2i(-99999,-99999)
const ALPHA:="moon-net-alpha-4h7q"
const BETA:="moon-net-beta-8c2n"
const DAY:=1440.0
const YEAR:=56.0*1440.0
const OPEN:=35.0*1440.0+600.0 # autumn day 8
var completions:Dictionary={}
var rid:=0

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("MOON_SUPPER_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

func own(session:Session)->Dictionary:
	var value:Variant=session.snapshot.get(M.VIEW_KEY,{})
	return value if value is Dictionary else {}

func held(session:Session)->int:
	return int(session.snapshot.get("players",{}).get(session.own_id,{}).get("inventory",{}).get(M.KEEPSAKE,0))

func place(world:World,token:String,spot:Vector2)->void:
	world.state.players[token].x=spot.x
	world.state.players[token].y=spot.y

func free_port()->int:
	var listener:=TCPServer.new()
	if listener.listen(0,"127.0.0.1")!=OK:return 0
	var port:=listener.get_local_port()
	listener.stop()
	return port

## One request at the table, paced under the server's 12/s limit, resolved by its exact correlated completion.
func send(session:Session,table:Vector2i,extra:String,at:=NO_AT)->Dictionary:
	await create_timer(0.12).timeout
	var sequence:=session.perform(M.ACTION,table if at==NO_AT else at,extra)
	if not await wait_for(func():return completions[session].has(sequence)):return {"ok":null}
	return completions[session][sequence]

func record(host:Session)->Dictionary:
	var raw:Variant=host.world.state.get(M.KEY,{})
	return raw if raw is Dictionary else {}

func run()->void:
	if not check(M.ACTION=="moon_supper" and M.KEY=="moon_supper" and M.VIEW_KEY=="own_moon_supper" and M.KEEPSAKE=="pomelo_platter","Contract constants"):return
	if not check(Weather_day_is_autumn_8(),"Fixture clock is autumn day 8 (open phase)"):return
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.time=OPEN
	fixture.state.community={"table":Community.cell_key(Community.CANDIDATES[0])}
	for token in [ALPHA,BETA]:
		fixture.add_player(token,"月宴客")
	if not check(Community.valid(fixture.state) and fixture.save(),"Save an autumn day 8 picnic world with a community table"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("MoonHost","moon-host")
	if not check(host.host(port,"月宴",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start the dedicated WS room"):return
	host.world.state.time=OPEN
	var table:=Community.table_cell(host.world.state)
	if not check(table!=Community.NO_CELL,"The community table is placed"):return
	var near:=Vector2(table)+Vector2(0.5,0.5)
	for token in [ALPHA,BETA]:place(host.world,token,near)
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",ALPHA)
	var beta:=make_session("Beta",BETA)
	for s in [alpha,beta]:
		completions[s]={}
		s.action_completed.connect(func(sequence:int,action:String,result:Dictionary):if action==M.ACTION:completions[s][sequence]=result)
	if not check(alpha.join(address,port,"月宴客",ROOM)==OK and beta.join(address,port,"月宴客",ROOM)==OK,"Join alpha and beta on the same machine"):return
	if not check(await wait_for(func():return not own(alpha).is_empty() and not own(beta).is_empty()),"Both clients receive their own moon supper view"):return
	for token in [ALPHA,BETA]:place(host.world,token,near) # re-assert after join
	if not check(own(alpha).calendar.phase=="open" and int(own(alpha).table_count)==0 and own(alpha).joined==false,"Open phase, empty table, nobody joined"):return
	# Distance denial: nothing changes.
	place(host.world,BETA,near+Vector2(5.0,0.0))
	var before:=JSON.stringify(record(host))
	if not check((await send(beta,table,"join")).get("ok")==false and JSON.stringify(record(host))==before,"Join from 5 tiles is refused and writes nothing"):return
	place(host.world,BETA,near)
	# Alpha: join -> pick:yellow -> plate -> gift milu.
	if not check((await send(alpha,table,"pick:yellow")).get("ok")==false,"Pick before joining is refused"):return
	if not check((await send(alpha,table,"join")).get("ok")==true,"Alpha joins"):return
	if not check((await send(alpha,table,"pick:green")).get("ok")==false,"Wrong pick is refused"):return
	if not check((await send(alpha,table,"pick:yellow")).get("ok")==true,"Alpha picks yellow"):return
	if not check((await send(alpha,table,"plate")).get("ok")==true,"Alpha plates"):return
	if not check((await send(alpha,table,"gift:milu")).get("ok")==true,"Alpha gifts milu"):return
	# Beta: same sequence, a different guest.
	for step in ["join","pick:yellow","plate","gift:aru"]:
		if not check((await send(beta,table,step)).get("ok")==true,"Beta %s"%step):return
	if not check(await wait_for(func():return int(own(alpha).table_count)==2 and int(own(beta).table_count)==2),"Both views share a plate count of 2"):return
	if not check(own(alpha).guest=="milu" and own(beta).guest=="aru","Each client's view carries only its own guest"):return
	if not check(not own(beta).earned and not own(beta).claimed and not own(alpha).claimed,"No one has earned or claimed yet"):return
	# Alpha: direct skip, then claim once.
	if not check((await send(alpha,table,"claim")).get("ok")==false and held(alpha)==0,"Claim before finishing is refused"):return
	var skipped:=await send(alpha,table,"finish")
	if not check(skipped.get("ok")==true,"Alpha finishes directly (skip)"):return
	if not check(await wait_for(func():return own(alpha).finished==true and own(alpha).earned==true and own(alpha).claimed==false),"Alpha's view is earned, unclaimed"):return
	if not check(own(beta).finished==false and own(beta).earned==false,"Beta's view is unaffected by Alpha's finish"):return
	var claim_seq:=alpha.perform(M.ACTION,table,"claim")
	if not check(await wait_for(func():return completions[alpha].has(claim_seq)) and completions[alpha][claim_seq].ok==true,"Alpha claims the platter"):return
	if not check(await wait_for(func():return held(alpha)==1 and own(alpha).claimed==true),"Alpha holds exactly one platter and is claimed"):return
	# Repeat reward: new request and a resent sequence both give nothing.
	if not check((await send(alpha,table,"claim")).get("ok")==false and int(host.world.state.players[ALPHA].inventory.get(M.KEEPSAKE,0))==1,"A second claim is refused"):return
	alpha.request_action.rpc_id(1,claim_seq,M.ACTION,table,"claim",str(alpha.snapshot.get("region_id","home")),int(alpha.snapshot.players[alpha.own_id].get("travel_epoch",0)))
	for i in range(20):await process_frame
	if not check(int(host.world.state.players[ALPHA].inventory.get(M.KEEPSAKE,0))==1,"A resent claim sequence grants nothing more"):return
	if not check((await send(beta,table,"claim")).get("ok")==false and held(beta)==0 and own(beta).claimed==false,"Beta (not finished) cannot claim; claim is private"):return
	# Privacy: no raw actor ids, no raw record.
	for viewer in [alpha,beta]:
		var text:=JSON.stringify(viewer.snapshot)
		if not check(not viewer.snapshot.has(M.KEY) and not text.contains(ALPHA) and not text.contains(BETA),"No raw record or actor token in a client snapshot"):return
		if not check(not JSON.stringify(own(viewer)).contains(ALPHA) and not JSON.stringify(own(viewer)).contains(BETA),"Own view holds no identity"):return
	# Chapter 19 mooncake expansion (existing checks above are untouched).
	if not await mooncakes(host,alpha,beta,table,near):return
	# Evening guests: one isolated forward-only clock jump (autumn 8 -> 18:32), still inside year 1.
	if not await evening_guests(host,alpha,beta,table,near):return
	# Disk save + reload preserves progress and the platter.
	if not check(host.world.save(),"Host saves"):return
	var saved:=World.new()
	if not check(saved.load_world(path),"Reload the saved room"):return
	var rec:Dictionary=saved.state.get(M.KEY,{})
	if not check(M.valid(rec) and (rec.table as Array).size()==2 and (rec.claimed as Array).has(ALPHA) and not (rec.earned as Array).has(BETA),"Reloaded record keeps table and claim"):return
	if not check(rec.players[ALPHA].guest=="milu" and rec.players[BETA].guest=="aru" and rec.players[ALPHA].finished==true and rec.players[BETA].finished==false,"Reloaded per-player progress"):return
	if not check(int(saved.state.players[ALPHA].inventory.get(M.KEEPSAKE,0))==1,"Reloaded bag keeps the platter"):return
	var reload_view:=saved.moon_supper_view(ALPHA)
	if not check(reload_view.claimed==true and int(reload_view.table_count)==2,"Reloaded world's view is still claimed with table 2"):return
	# Optional: build the platter at home, then remove for a refund.
	if not build_and_remove(host.world):return
	# First replay year: lifetime claim kept, progress fresh, Alpha cannot claim again.
	host.world.state.time=YEAR+OPEN
	place(host.world,ALPHA,near) # build/remove moved Alpha away from the table
	if not check(await wait_for(func():return int(own(alpha).calendar.year)==2 and own(alpha).claimed==true and own(alpha).joined==false and int(own(alpha).table_count)==0),"Year 2: claim kept, progress and table reset"):return
	if not check((await send(alpha,table,"claim")).get("ok")==false,"Year 2: no second lifetime claim"):return
	if not check((await send(beta,table,"join")).get("ok")==true and await wait_for(func():return own(beta).joined==true and own(beta).plated==false and own(beta).guest==""),"Year 2: Beta starts fresh"):return
	# join/pick also work at the stall (public site), not only the table.
	var stall:Vector2i=V.SITES.stall
	place(host.world,ALPHA,Vector2(stall)+Vector2(0.5,0.5))
	place(host.world,BETA,Vector2(stall)+Vector2(0.5,0.5))
	if not check((await send(alpha,table,"join",stall)).get("ok")==true,"Year 2: Alpha joins at the stall"):return
	if not check((await send(beta,table,"pick:yellow",stall)).get("ok")==true,"Year 2: Beta picks at the stall"):return
	if not await occupied_oven(host,beta,table,near):return
	if not await replay_cakes(host,alpha,beta,table,near):return
	finish(0)

func oven_of(session:Session)->Dictionary:
	var value:Variant=own(session).get("oven",{})
	return value if value is Dictionary else {}

func mooncakes(host:Session,alpha:Session,beta:Session,table:Vector2i,near:Vector2)->bool:
	var oven:Vector2i=V.SITES.oven
	var at_oven:=Vector2(oven)+Vector2(0.5,0.5)
	for token in [ALPHA,BETA]:place(host.world,token,at_oven)
	if not check(await wait_for(func():return oven_of(alpha).get("stage","")=="idle" and oven_of(beta).get("stage","")=="idle"),"Both ovens start idle"):return false
	# Wrong cell: bake at the table and serve at the oven both fail without changing state.
	var before:=JSON.stringify(record(host))
	if not check((await send(alpha,table,"bake:sesame")).get("ok")==false and JSON.stringify(record(host))==before,"Bake away from the oven is refused"):return false
	if not check((await send(alpha,table,"serve_cakes",oven)).get("ok")==false and oven_of(alpha).stage=="idle","Serve at the oven cell is refused"):return false
	place(host.world,ALPHA,near)
	if not check((await send(alpha,table,"serve_cakes")).get("ok")==false,"Serve with nothing baked is refused"):return false
	place(host.world,ALPHA,at_oven)
	# Alpha starts the shared tray, Beta helps carry it to the table.
	if not check((await send(alpha,table,"bake:sesame",oven)).get("ok")==true,"Alpha bakes sesame"):return false
	var baked_at:float=float(host.world.state.time)
	if not check(await wait_for(func():return oven_of(alpha).get("flavor","")=="sesame" and oven_of(beta).get("flavor","")=="sesame"),"Both players see the first tray"):return false
	if not check((await send(beta,table,"bake:bean",oven)).get("ok")==false and oven_of(beta).flavor=="sesame","Cannot overwrite the shared active tray"):return false
	# Active tray survives save + resume.
	if not check(host.world.save(),"Save with active trays"):return false
	var resumed:=World.new()
	if not check(resumed.load_world(path),"Resume the saved room"):return false
	var tray:Dictionary=resumed.moon_supper_view(ALPHA).get("oven",{})
	if not check(tray.get("flavor","")=="sesame" and tray.get("stage","")!="idle","The resumed shared tray is still active"):return false
	# Early serve: 4 game minutes after baking is too soon.
	place(host.world,BETA,near)
	host.world.state.time=baked_at+4.0
	if not check((await send(beta,table,"serve_cakes")).get("ok")==false and int(oven_of(beta).get("served",0))==0,"Early serve (<8 min) is refused"):return false
	host.world.state.time=baked_at+9.0
	var held_before:=held(beta)
	if not check(await wait_for(func():return oven_of(alpha).get("stage","")=="ready" and oven_of(beta).get("stage","")=="ready"),"Both clients see the same tray become ready"):return false
	var serve_seq:=beta.perform(M.ACTION,table,"serve_cakes")
	if not check(await wait_for(func():return completions[beta].has(serve_seq)) and completions[beta][serve_seq].ok==true,"Beta serves the tray that Alpha baked"):return false
	if not check(await wait_for(func():return int(oven_of(alpha).get("served",0))==4 and int(oven_of(beta).get("served",0))==4 and oven_of(beta).stage=="idle"),"Serving adds four to the shared table and resets the tray"):return false
	# Retried request (same sequence) and a second serve add nothing.
	beta.request_action.rpc_id(1,serve_seq,M.ACTION,table,"serve_cakes",str(beta.snapshot.get("region_id","home")),int(beta.snapshot.players[beta.own_id].get("travel_epoch",0)))
	for i in range(20):await process_frame
	if not check(int(oven_of(beta).get("served",0))==4 and held(beta)==held_before,"A retried serve sequence adds nothing"):return false
	if not check((await send(beta,table,"serve_cakes")).get("ok")==true and int(oven_of(beta).get("served",0))==4,"Repeating serve acknowledges the tray without adding cakes"):return false
	for viewer in [alpha,beta]:
		var text:=JSON.stringify(viewer.snapshot)
		if not check(not viewer.snapshot.has(M.KEY) and not text.contains(ALPHA) and not text.contains(BETA),"Mooncake state leaks no raw record or identity"):return false
	return true

## Public shared guest ids (World.MOON_SUPPER_GUESTS.KEY); an absent key means "no guests" (outside the schedule).
func guests_of(session:Session)->Array:
	var value:Variant=session.snapshot.get(G.KEY,[])
	var out:Array=[]
	if value is Array:
		for item in value:out.append(str(item))
	out.sort()
	return out

func guests_valid(session:Session)->bool:
	if not session.snapshot.has(G.KEY):return false
	var value:Variant=session.snapshot[G.KEY]
	if not value is Array:return false
	for item in value:
		if not item is String or (item as String).is_empty():return false
	return true

## Moves the host clock FORWARD only: day 8 morning (~10:00) -> 18:32. Later steps (year 2) only move it further forward.
func evening_guests(host:Session,alpha:Session,beta:Session,table:Vector2i,near:Vector2)->bool:
	var evening:=35.0*DAY+18.0*60.0+32.0
	if not check(float(host.world.state.time)<evening,"Evening subtest only moves the clock forward"):return false
	# Daytime: nobody is invited yet.
	if not check(guests_of(alpha).is_empty() and guests_of(beta).is_empty(),"No public evening guests before 18:00"):return false
	var served_before:=int(oven_of(alpha).get("served",0))
	var count_before:=int(own(alpha).table_count)
	host.world.state.time=evening
	for token in [ALPHA,BETA]:place(host.world,token,near)
	if not check(await wait_for(func():return guests_valid(alpha) and guests_valid(beta)),"Both clients receive the public evening guest list at 18:32"):return false
	var a:=guests_of(alpha)
	var b:=guests_of(beta)
	if not check(a==b and not a.is_empty(),"Both players see the same non-empty guest set"):return false
	if not check(a.has("milu") and a.has("aru"),"The set contains each player's own invited NPC (milu and aru)"):return false
	if not check(own(alpha).guest=="milu" and own(beta).guest=="aru","Each player's private view still carries only its own guest"):return false
	var seen:={}
	for id in a:
		if not check(not seen.has(id) and not str(id).contains(ALPHA) and not str(id).contains(BETA),"Guest ids are unique plain NPC ids, no actor tokens"):return false
		seen[id]=true
	for viewer in [alpha,beta]:
		var text:=JSON.stringify(viewer.snapshot)
		if not check(not viewer.snapshot.has(M.KEY) and not text.contains(ALPHA) and not text.contains(BETA),"Evening snapshot leaks no raw record or identity"):return false
		if not check(guests_valid(viewer) and guests_of(viewer)==a,"The public guest value is only the id array (no relationship fields)"):return false
	# Table and oven reporting stay correct during the evening.
	if not check(int(own(alpha).table_count)==count_before and int(own(beta).table_count)==count_before,"Evening keeps the shared table count"):return false
	if not check(int(oven_of(alpha).get("served",0))==served_before and int(oven_of(beta).get("served",0))==served_before and oven_of(beta).get("stage","")=="idle","Evening keeps the oven served count and idle tray"):return false
	if not check(own(alpha).finished==true and own(alpha).claimed==true and own(beta).finished==false,"Evening keeps per-player progress unchanged"):return false
	return true

func occupied_oven(host:Session,viewer:Session,table:Vector2i,near:Vector2)->bool:
	var cell:Vector2i=V.SITES.oven
	var key:=World.key(cell)
	var placed:Dictionary=host.world.state.objects
	if not check(not placed.has(key),"Fixture oven cell starts free"):return false
	var bench:Dictionary={"type":"bench","owner":BETA}
	placed[key]=bench.duplicate(true)
	place(host.world,BETA,near)
	var moved:=not V.points(host.world.state).has(V.PREFIX+"oven")
	var result:=await send(viewer,table,"bake:sesame")
	var retained:bool=placed.get(key)==bench
	placed.erase(key)
	return check(moved and result.get("ok")==true and retained,"A preexisting bench remains and baking falls back to the long table")

func replay_cakes(host:Session,alpha:Session,beta:Session,table:Vector2i,near:Vector2)->bool:
	var replay:=YEAR+38.0*DAY+600.0
	host.world.state.time=replay
	for token in [ALPHA,BETA]:place(host.world,token,near)
	if not check(await wait_for(func():return own(alpha).calendar.phase=="replay" and oven_of(alpha).served==0 and oven_of(beta).served==0),"The two replay trays start empty"):return false
	if not check(guests_of(alpha).is_empty() and guests_of(beta).is_empty(),"Replay daytime publishes no evening guests (no replay leakage)"):return false
	if not check((await send(alpha,table,"bake:bean")).get("ok")==true,"Alpha bakes privately at the table"):return false
	if not check((await send(beta,table,"bake:sesame")).get("ok")==true,"Beta bakes independently at the table"):return false
	if not check(await wait_for(func():return oven_of(alpha).flavor=="bean" and oven_of(beta).flavor=="sesame"),"The two private recipes remain separate"):return false
	host.world.state.time=replay+10.0
	if not check((await send(alpha,table,"serve_cakes")).get("ok")==true,"Alpha serves a private tray"):return false
	return check(await wait_for(func():return oven_of(alpha).served==4 and oven_of(beta).served==0),"The private serving count only changes for Alpha")

func Weather_day_is_autumn_8()->bool:
	var doy:=int(OPEN/DAY)%56
	return doy==35 and doy>=28 and doy<42

func build_and_remove(world:World)->bool:
	var token:=ALPHA
	var person:Dictionary=world.state.players[token]
	var cell:=Vector2i(-1,-1)
	for probe in range(0,40):
		var c:=Vector2i(50+probe%4,22+probe/4)
		if not world.blocked(c) and not world.state.objects.has(World.key(c)) and not world.state.objects.has(World.key(c+Vector2i(1,0))):
			cell=c
			break
	if not check(cell.x>=0,"Found a free home cell"):return false
	person.x=cell.x+1.5
	person.y=cell.y+0.5
	rid+=1
	var built:=world.act(token,"ms-%d"%rid,"build",cell,M.KEEPSAKE)
	if not check(built.get("ok")==true and str(world.state.objects.get(World.key(cell),{}).get("type",""))==M.KEEPSAKE and int(person.inventory.get(M.KEEPSAKE,0))==0,"Platter placed and consumed: "+str(built.get("message",""))):return false
	rid+=1
	var removed:=world.act(token,"ms-%d"%rid,"remove",cell,"")
	return check(removed.get("ok")==true and int(person.inventory.get(M.KEEPSAKE,0))==1 and not world.state.objects.has(World.key(cell)),"Removing refunds exactly one platter: "+str(removed.get("message","")))
