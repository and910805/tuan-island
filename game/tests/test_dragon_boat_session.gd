extends "res://tests/network_egg_basket.gd"
## 第 19 章宜蘭端午・划槳聽鼓的伺服器整合：World.act（真實動作路徑、回收收據、存檔重載、舊存檔）與
## 真實 loopback WS 專服兩位玩家（同機）的本人 view、Session correlation、跨年、重送與保存。
##
## Contract (World.DRAGON_BOAT = D): ACTION/KEY "dragon_boat_festival", VIEW_KEY "own_dragon_boat_festival",
## REGION "lanyang", DOCK (32,23) 河岸公告牌, REACH 3.2, picnic gate. extra "<action>" or "<action>:<arg>".
## First successful claim per identity grants exactly one KEEPSAKE "dragon_boat_model"「端午木船模型」.
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true and player.region are written directly;
## the clock is written on world.state.time (the rules' own BEAT/LEAD/MIN_HITS are untouched); positions are
## written on players[token].x/y (nobody walks). Gates, reach and cells still go through act().
const D=World.DRAGON_BOAT
const ALPHA:="dragon-net-alpha-7f3q"
const BETA:="dragon-net-beta-9k2m"
const GAMMA:="dragon-net-gamma-1x8z"
const DAY:=1440.0
const YEAR:=56.0*1440.0
const OPEN:=17.0*1440.0+600.0
const REPLAY:=20.0*1440.0+600.0
var w:World
var rid:=0
var direct_path:="user://dragon-direct-%d.json"%OS.get_process_id()
var completions:Dictionary={}

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for file in [path,direct_path]:
		for suffix in ["",".bak",".tmp",".bak.staged"]:
			if FileAccess.file_exists(file+suffix):DirAccess.remove_absolute(file+suffix)
	print("DRAGON_BOAT_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

func place(world:World,token:String,at:Variant,offset:=Vector2(0.5,0.5))->void:
	var person:Dictionary=world.state.players[token]
	var spot:Vector2=at if at is Vector2 else Vector2(at)+offset
	person.x=spot.x
	person.y=spot.y

func act(token:String,extra:String,stand:Variant=null,cell:=D.DOCK)->Dictionary:
	place(w,token,cell if stand==null else stand)
	rid+=1
	return w.act(token,"db-%d"%rid,D.ACTION,cell,extra)

func okay(r:Dictionary)->bool:
	return r.get("ok")==true

func record()->Dictionary:
	var raw:Variant=w.state.get(D.KEY,{})
	return raw if raw is Dictionary else {}

func canon(value:Variant)->Variant:
	return JSON.parse_string(JSON.stringify(value))

func bag(token:String)->int:
	return int(w.state.players[token].inventory.get(D.KEEPSAKE,0))

func footprint()->String:
	var people:Dictionary={}
	for t:String in w.state.players:
		var person:Dictionary=w.state.players[t]
		people[t]={"coins":person.get("coins"),"inventory":person.get("inventory")}
	return JSON.stringify({"has":w.state.has(D.KEY),"record":w.state.get(D.KEY,null),"people":people},"",true)

func refused(token:String,extra:String,message:String,stand:Variant=null,cell:=D.DOCK)->bool:
	var before:=footprint()
	var r:=act(token,extra,stand,cell)
	return check(not okay(r) and footprint()==before,message+" (refused, nothing changed): "+str(r.get("message","")))

func new_world(save_path:String)->World:
	var world:=World.new()
	world.save_path=save_path
	world.state.picnic=true
	world.state.time=OPEN
	for token in [ALPHA,BETA,GAMMA]:
		world.add_player(token,"端午客")
		world.state.players[token].region=D.REGION
		place(world,token,D.DOCK)
	return world

## Beat k of the race started at `start` (the rules' own lead-in and beat length).
func beat_time(start:float,k:int)->float:
	return start+float(D.LEAD_BEATS)*D.BEAT+float(k)*D.BEAT

func side_of(k:int)->String:
	return str(D.cue(k).side)

func run()->void:
	if not check(D.ACTION=="dragon_boat_festival" and D.KEY=="dragon_boat_festival" and D.VIEW_KEY=="own_dragon_boat_festival","Contract constants"):return
	if not check(D.REGION=="lanyang" and D.DOCK==Vector2i(32,23) and is_equal_approx(D.REACH,3.2),"Region, dock and reach match the contract"):return
	if not check(D.KEEPSAKE=="dragon_boat_model" and str(World.NAMES.get(D.KEEPSAKE,""))=="端午木船模型" and str(World.BUILD.get(D.KEEPSAKE,{}).get("name",""))=="端午木船模型","Keepsake id and zh-TW name"):return
	if not check(D.MIN_HITS==3 and is_equal_approx(D.BEAT,1.0) and D.LEAD_BEATS==3,"Eligibility and clock are the batch-1 values (not lowered for tests)"):return
	if not direct_world():return
	if not placement():return
	if not old_saves():return
	await network_part()

# ---------------------------------------------------------------- direct World.act
func direct_world()->bool:
	w=new_world(direct_path)
	if not check(w.save(),"Save a fresh fixture"):return false
	# Gates: picnic, region, calendar, cell, reach, malformed extras.
	w.state.picnic=false
	if not refused(ALPHA,"join","Join refused before the picnic"):return false
	w.state.picnic=true
	w.state.players[ALPHA].region="home"
	if not refused(ALPHA,"join","Join refused outside 宜蘭"):return false
	w.state.players[ALPHA].region=D.REGION
	w.state.time=OPEN-2.0*DAY
	if not refused(ALPHA,"join","Join refused before 夏4"):return false
	w.state.time=OPEN
	if not refused(ALPHA,"join","Join refused at another cell",null,D.DOCK+Vector2i(1,0)):return false
	if not refused(ALPHA,"join","Join refused from 3.3 tiles",Vector2(D.DOCK)+Vector2(0.5+3.3,0.5)):return false
	for bad in ["","JOIN","join:","join:paddle:1",":paddle","join:captain","stroke","stroke:up","drum:1","claim:1","tour_start:1","dance","join: paddle"]:
		if not refused(ALPHA,bad,"Malformed extra '%s'"%bad):return false
	if not refused(ALPHA,"claim","Claim before any race"):return false
	if not check(not w.state.has(D.KEY),"No record written by refusals"):return false
	# Reach boundary just inside 3.2.
	var edge:=act(ALPHA,"join:drum",Vector2(D.DOCK)+Vector2(0.5+3.15,0.5))
	if not check(okay(edge),"Alpha joins as drummer from 3.15 tiles: "+str(edge.get("message",""))):return false
	var start:=float(record().race.start)
	if not check(is_equal_approx(start,OPEN),"Race starts at the join time"):return false
	if not check(okay(act(BETA,"join:paddle")) and okay(act(GAMMA,"join")),"Beta and Gamma join as paddlers"):return false
	var seated:=footprint()
	var rejoin:=act(BETA,"join:drum")
	if not check(okay(rejoin) and rejoin.get("rejoined")==true and footprint()==seated,"Rejoining keeps Beta's paddle seat (no second drummer)"):return false
	# Ready phase: strokes refused.
	w.state.time=start+1.0
	if not refused(BETA,"stroke:left","Stroke during the lead-in"):return false
	# Beta hits 3 strong beats, Gamma only 2 (one wrong side), Alpha drums.
	for k in range(3):
		w.state.time=beat_time(start,k)
		var r:=act(BETA,"stroke:"+side_of(k))
		if not check(okay(r) and str(r.get("grade",""))=="strong","Beta strong stroke on beat %d"%k):return false
		if not refused(BETA,"stroke:"+side_of(k),"Beta cannot stroke twice in beat %d"%k):return false
		if k<2:
			if not check(okay(act(GAMMA,"stroke:"+side_of(k))),"Gamma strokes beat %d"%k):return false
		else:
			var wrong:="right" if side_of(k)=="left" else "left"
			if not check(str(act(GAMMA,"stroke:"+wrong).get("grade",""))=="wrong_side","Gamma wrong side on beat %d"%k):return false
		if not check(okay(act(ALPHA,"drum")),"Alpha drums beat %d"%k):return false
	if not refused(ALPHA,"stroke:left","Drummer cannot paddle"):return false
	if not refused(BETA,"drum","Paddler cannot drum"):return false
	# Public projection never carries the raw record; own view is identity-free and has race.start.
	var lanyang:=w.region_snapshot(D.REGION)
	if not check(not lanyang.has(D.KEY) and not JSON.stringify(lanyang).contains(D.KEY),"Region snapshot omits the raw record"):return false
	var vb:=w.dragon_boat_view(BETA)
	if not check(vb.race.get("active")==true and vb.race.get("start") is float and is_equal_approx(float(vb.race.start),start) and int(vb.me.hits)==3,"Own view: active race, float start, own hits"):return false
	for t in [ALPHA,BETA,GAMMA]:
		var text:=JSON.stringify(w.dragon_boat_view(t))
		if not check(not text.contains(ALPHA) and not text.contains(BETA) and not text.contains(GAMMA),"Own view for %s holds no identity"%t):return false
	# Save + reload mid-race (JSON floats normalized back to int).
	if not check(w.save(),"Save mid-race"):return false
	var before_reload:Variant=canon(w.state.get(D.KEY))
	var w2:=World.new()
	if not check(w2.load_world(direct_path),"Reload mid-race"):return false
	var loaded:Dictionary=w2.state.get(D.KEY,{})
	if not check(typeof(loaded.year)==TYPE_INT and typeof(loaded.race.power)==TYPE_INT and typeof(loaded.race.start)==TYPE_FLOAT and typeof((loaded.race.crew[BETA].beats as Array)[0])==TYPE_INT and typeof(loaded.race.crew[BETA].last.beat)==TYPE_INT,"Reload normalizes ints, keeps start float"):return false
	if not check(JSON.stringify(canon(loaded))==JSON.stringify(before_reload),"Reloaded record equals the saved record"):return false
	w=w2
	w.state.time=beat_time(start,3)
	if not check(okay(act(GAMMA,"stroke:"+side_of(3))),"Gamma strokes after reload"):return false
	# Race ends; claim: cap atomic, one reward, receipt replay, Gamma (2 valid hits + 1 after) qualifies too.
	w.state.time=beat_time(start,16)+1.0
	var limit:=World.ITEM_CATALOG.stack_limit(D.KEEPSAKE)
	if not check(limit>=1,"Keepsake has a positive stack limit"):return false
	w.state.players[BETA].inventory[D.KEEPSAKE]=limit
	if not refused(BETA,"claim","Claim refused while the keepsake stack is full"):return false
	w.state.players[BETA].inventory.erase(D.KEEPSAKE)
	var coins_before:=int(w.state.players[BETA].coins)
	place(w,BETA,D.DOCK)
	var fixed:="db-claim-fixed"
	var first:=w.act(BETA,fixed,D.ACTION,D.DOCK,"claim")
	if not check(okay(first) and bag(BETA)==1,"Beta's first claim grants exactly one keepsake: "+str(first.get("message",""))):return false
	var again:=w.act(BETA,fixed,D.ACTION,D.DOCK,"claim")
	if not check(okay(again) and bag(BETA)==1,"Resending the same request id grants nothing more"):return false
	if not refused(BETA,"claim","A second claim gives no second keepsake"):return false
	if not check(int(w.state.players[BETA].coins)==coins_before,"Claim does not change coins"):return false
	if not check(okay(act(GAMMA,"claim")) and bag(GAMMA)==1,"Gamma (3 valid hits) claims one keepsake"):return false
	if not check((record().claimed as Array).has(BETA) and int(record().races)==1 and (record().race as Dictionary).is_empty(),"Race settled into the record"):return false
	# Tour on a replay day, same board.
	w.state.time=REPLAY
	if not check(okay(act(ALPHA,"tour_start")) and okay(act(ALPHA,"tour_stroke:left")) and not okay(act(ALPHA,"tour_stroke:left")),"Replay-day tour at the same board alternates sides"):return false
	if not check(okay(act(ALPHA,"tour_end")),"Tour ends"):return false
	# Next year: lifetime claim kept.
	if not check(w.save(),"Save after claims"):return false
	var w3:=World.new()
	if not check(w3.load_world(direct_path),"Reload after claims"):return false
	w=w3
	w.state.time=YEAR+OPEN
	if not check(okay(act(BETA,"join")),"Beta joins in year 2"):return false
	if not check(int(record().year)==2 and (record().claimed as Array).has(BETA),"Year-2 reset keeps lifetime claims"):return false
	return true

## The keepsake places as a small non-blocking home decoration, returns as itself, never trades.
func placement()->bool:
	if not check(World.BUILD.has(D.KEEPSAKE) and (World.BUILD[D.KEEPSAKE] as Dictionary).size()==2 and int(World.BUILD[D.KEEPSAKE].get(D.KEEPSAKE,0))==1,"Keepsake is a placeable kind built from itself"):return false
	if not check(not World.trade_items().has(D.KEEPSAKE),"Keepsake cannot be traded"):return false
	var boat:Texture2D=preload("res://assets/life-art/festival-scenes/yilan-dragon-boat.png")
	if not check(preload("res://scripts/inventory_item_art.gd").icon(D.KEEPSAKE)==boat,"Bag icon is the existing yilan-dragon-boat PNG"):return false
	w.state.players[BETA].region="home"
	var cell:=Vector2i(-1,-1)
	for probe in range(0,16):
		var c:=Vector2i(50+probe%4,22+probe/4)
		if not w.blocked(c) and not w.state.objects.has(World.key(c)) and not w.state.objects.has(World.key(c+Vector2i(1,0))):
			cell=c
			break
	if not check(cell.x>=0,"Found a free home cell"):return false
	place(w,BETA,cell,Vector2(1.5,0.5))
	rid+=1
	var built:=w.act(BETA,"db-%d"%rid,"build",cell,D.KEEPSAKE)
	if not check(okay(built) and str(w.state.objects.get(World.key(cell),{}).get("type",""))==D.KEEPSAKE and bag(BETA)==0,"Keepsake placed and consumed: "+str(built.get("message",""))):return false
	if not check(not w.blocked(cell),"Placed keepsake does not block"):return false
	if not check(World.SAVE_SCHEMA.validate(canon(w.state),World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME),"Schema accepts the JSON form with the placed boat"):return false
	rid+=1
	var removed:=w.act(BETA,"db-%d"%rid,"remove",cell,"")
	if not check(okay(removed) and bag(BETA)==1 and not w.state.objects.has(World.key(cell)),"Removing returns exactly one keepsake: "+str(removed.get("message",""))):return false
	w.state.players[BETA].region=D.REGION
	return true

func old_saves()->bool:
	# Empty world / old save without the key.
	var old:=World.new()
	old.save_path=direct_path
	if not check(old.save(),"Save an empty old-style world"):return false
	var w4:=World.new()
	if not check(w4.load_world(direct_path) and not w4.state.has(D.KEY),"Old save loads without the record"):return false
	var v:=D.view(w4.state.get(D.KEY,{}),ALPHA,OPEN)
	if not check(v.valid==true and v.me.can_join==true and v.race.active==false,"Old save view is empty and joinable at open"):return false
	var bad_state:Dictionary=canon(w4.state)
	bad_state[D.KEY]={"year":1,"race":{},"races":0,"qualified":[ALPHA],"claimed":[ALPHA],"tours":{}}
	if not check(not World.SAVE_SCHEMA.validate(bad_state,World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME),"Schema rejects a corrupt record"):return false
	var good_state:Dictionary=canon(w4.state)
	good_state[D.KEY]={"year":1.0,"race":{},"races":2.0,"qualified":[],"claimed":[ALPHA],"tours":{BETA:{"step":3.0}}}
	if not check(World.SAVE_SCHEMA.validate(good_state,World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME) and typeof(good_state[D.KEY].tours[BETA].step)==TYPE_INT,"Schema accepts and normalizes a JSON-float record"):return false
	return true

# ---------------------------------------------------------------- loopback WS
func own(session:Session)->Dictionary:
	var value:Variant=session.snapshot.get(D.VIEW_KEY,{})
	return value if value is Dictionary else {}

func free_port()->int:
	var listener:=TCPServer.new()
	if listener.listen(0,"127.0.0.1")!=OK:return 0
	var port:=listener.get_local_port()
	listener.stop()
	return port

## Sends one request and waits for its exact correlated completion (sequence + action).
func perform(session:Session,extra:String,at_time:=-1.0)->Dictionary:
	if at_time>=0.0:sessions[0].world.state.time=at_time
	var sequence:=session.perform(D.ACTION,D.DOCK,extra)
	if not await wait_for(func():return completions[session].has(sequence)):return {"ok":null}
	return completions[session][sequence]

func held(session:Session)->int:
	return int(session.snapshot.get("players",{}).get(session.own_id,{}).get("inventory",{}).get(D.KEEPSAKE,0))

func network_part()->void:
	var fixture:=new_world(path)
	if not check(fixture.save(),"Save the network fixture"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("DragonHost","dragon-host")
	if not check(host.host(port,"端午",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Start the dedicated WS room"):return
	host.world.state.time=OPEN
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",ALPHA)
	var beta:=make_session("Beta",BETA)
	for s in [alpha,beta]:
		completions[s]={}
		s.action_completed.connect(func(sequence:int,action:String,result:Dictionary):if action in [D.ACTION,World.DRAGON_BANK.ACTION]:completions[s][sequence]=result)
	if not check(alpha.join(address,port,"端午客",ROOM)==OK and beta.join(address,port,"端午客",ROOM)==OK,"Join alpha and beta on the same machine"):return
	if not check(await wait_for(func():return not own(alpha).is_empty() and not own(beta).is_empty()),"Both clients receive their own dragon boat view in 宜蘭"):return
	if not check(own(alpha).me.can_join==true and not (own(alpha).race as Dictionary).has("start"),"Open view, no start before a race"):return
	var bank:=World.DRAGON_BANK
	var sites:Dictionary=alpha.snapshot.get("dragon_bank_sites",{})
	if not check(sites.size()==3 and sites==beta.snapshot.get("dragon_bank_sites",{}),"Both clients share identical public bank sites"):return
	var original:Vector2i=sites.snacks
	host.world.state.regions[D.REGION].objects[World.key(original)]={"type":"chair","owner":ALPHA,"items":{}}
	if not check(await wait_for(func():
		var current:Dictionary=alpha.snapshot.get("dragon_bank_sites",{})
		return current.has("snacks") and current.snacks!=original and current==beta.snapshot.get("dragon_bank_sites",{})
	),"Both clients see the same fallback stall when an existing chair occupies the first cell"):return
	var alternative:Vector2i=alpha.snapshot.dragon_bank_sites.snacks
	place(host.world,ALPHA,alternative)
	var purse:=int(host.world.state.players[ALPHA].coins)
	var beta_purse:=int(host.world.state.players[BETA].coins)
	var purchase_seq:=alpha.perform(bank.ACTION,alternative,"snacks:"+bank.SNACK_ITEM)
	if not check(await wait_for(func():return completions[alpha].has(purchase_seq)) and completions[alpha][purchase_seq].ok,"Network stall purchase returns correlated success"):return
	if not check(await wait_for(func():return int(alpha.snapshot.players[alpha.own_id].inventory.get(bank.SNACK_ITEM,0))==1),"Only the buyer receives a dumpling"):return
	if not check(int(host.world.state.players[ALPHA].coins)==purse-bank.SNACK_PRICE and int(host.world.state.players[BETA].coins)==beta_purse and not host.world.state.players[BETA].inventory.has(bank.SNACK_ITEM),"Coins and item change only for the buyer"):return
	place(host.world,ALPHA,D.DOCK)
	# Correlated failure: stroke before joining.
	var miss:=await perform(alpha,"stroke:left")
	if not check(miss.get("ok")==false,"Correlated refusal reaches the requester"):return
	var joined:=await perform(alpha,"join:paddle",OPEN)
	if not check(joined.get("ok")==true,"Alpha joins over the network (correlated ok)"):return
	if not check(await wait_for(func():return own(beta).race.get("start") is float and own(beta).race.active==true),"Beta sees the race start time as a float"):return
	var start:=float(host.world.state[D.KEY].race.start)
	if not check((await perform(beta,"join:drum")).get("ok")==true,"Beta joins as drummer"):return
	for k in range(3):
		if not check((await perform(alpha,"stroke:"+side_of(k),beat_time(start,k))).get("ok")==true,"Alpha strokes beat %d"%k):return
	var late:=await perform(alpha,"stroke:"+side_of(2))
	if not check(late.get("ok")==false,"Same-beat resubmission refused with correlation"):return
	if not check(await wait_for(func():return int(own(alpha).me.hits)==3 and int(own(beta).me.hits)==0),"Own views carry own hits only"):return
	host.world.state.time=beat_time(start,16)+1.0
	var claim_seq:=alpha.perform(D.ACTION,D.DOCK,"claim")
	if not check(await wait_for(func():return completions[alpha].has(claim_seq)) and completions[alpha][claim_seq].ok==true,"Alpha claims over the network"):return
	if not check(await wait_for(func():return held(alpha)==1 and own(alpha).me.claimed==true),"Alpha's snapshot shows one keepsake and the claim"):return
	# Resend the same sequence: the server drops it (no second keepsake).
	alpha.request_action.rpc_id(1,claim_seq,D.ACTION,D.DOCK,"claim",D.REGION,int(alpha.snapshot.players[alpha.own_id].get("travel_epoch",0)))
	for i in range(20):await process_frame
	if not check(int(host.world.state.players[ALPHA].inventory.get(D.KEEPSAKE,0))==1,"Resent sequence grants nothing more"):return
	if not check(own(beta).me.claimed==false,"Beta's view does not show alpha's claim"):return
	# Save on the host, then cross the year.
	if not check(host.world.save(),"Host saves"):return
	var saved:=World.new()
	if not check(saved.load_world(path) and (saved.state[D.KEY].claimed as Array).has(ALPHA),"Saved file holds the claim"):return
	host.world.state.time=YEAR+OPEN
	if not check((await perform(beta,"join")).get("ok")==true,"Beta opens the year-2 race"):return
	if not check(await wait_for(func():return int(own(alpha).calendar.year)==2 and own(alpha).me.claimed==true and own(beta).me.in_race==true),"Year-2 views: claim kept, beta in race"):return
	for viewer in [alpha,beta]:
		var text:=JSON.stringify(viewer.snapshot)
		if not check(not viewer.snapshot.has(D.KEY),"Snapshot carries no raw dragon boat record"):return
		if not check(not text.contains(ALPHA) and not text.contains(BETA),"No raw token in any client snapshot"):return
	finish(0)
