extends "res://tests/test_dadaocheng_street_session.gd"
## 新社山城第一階段轉乘的伺服器整合：真實 loopback WS 專服（同機）+ 兩個隔離的 client Session（Alpha、Beta）。
## Reuses hop/region_of/spot/place/others/carried/journey_state/free_port from the Dadaocheng session test.
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true; Alpha and Beta are written straight into region
## "tianwei" standing on the Tianwei transfer point (12,25) with travel_book.visited={home,tianwei}; the Tianwei route
## progression (flower garden, tea, flower nursery, salt letter) comes from test_dongshi_harbor_session's
## seed_salt_access. The fixture save has the "xinshe" region layer REMOVED to prove the pre-Xinshe migration adds a
## fresh, empty layer. Transit, the Market/Transit gates, region-scoped snapshots, refused build/till, return, save and
## reload all go through the real Session.perform network path and World save/load. There is no travel fee in the
## current Transit contract, so the inventories+coins must be exactly unchanged. Fixture save is the per-process
## user:// temp file from network_egg_basket (removed in finish()). No wall clock is used.
const SaltFixture=preload("res://tests/test_dongshi_harbor_session.gd")
const Market=preload("res://scripts/xinshe_market.gd")
const ALPHA_X:="xinshe-net-alpha-6t2d"
const BETA_X:="xinshe-net-beta-1k9r"
const SITE:="xinshe"
const TIANWEI:="tianwei"
const FAIR=World.XINSHE_FAIR
const VENUE=World.XINSHE_FAIR_VENUE
const WORKSHOP=World.XINSHE_MUSHROOM_WORKSHOP
const WORKSHOP_VIEW_FIELDS:=["accepted","can_collect","can_harvest","can_learn","can_start","dried_count","fresh_count","learned","minutes_remaining","unlocked"]
const VIEW_FIELDS:=["can_pick","can_submit","choices","feedback","history","phase","samples","submitted","year"]
var failures:=0

func own_view(session:Session)->Dictionary:
	var view:Variant=session.snapshot.get(FAIR.VIEW_KEY,{})
	return view if view is Dictionary else {}

func fair_record(host:Session,token:String)->String:
	return JSON.stringify(host.world.state.get(FAIR.KEY,{}).get(token,{}))

## The private own view must be the exact whitelisted shape and carry neither raw record keys nor any token.
func view_clean(session:Session)->bool:
	var view:=own_view(session)
	var keys:Array=view.keys()
	keys.sort()
	if keys!=VIEW_FIELDS or session.snapshot.has(FAIR.KEY) or view.has("actor") or view.has("key"):return false
	var text:=JSON.stringify(session.snapshot)
	return not text.contains(ALPHA_X) and not text.contains(BETA_X)

func finish(code:int)->void:
	failures=code
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("XINSHE_MARKET_SESSION checks=%d failures=%d"%[checks,failures])
	quit(code)

func layer_of(host:Session,region:String)->String:
	var world: World = host.world
	var layers: Dictionary = world.state if world._region == region else world.state.regions.get(region, {})
	var layout := {}
	for field: String in World.REGIONS.LAYERS:
		if layers.get(field) is Dictionary:
			layout[field] = layers[field]
	return JSON.stringify(layout)

func layer_is_empty(source:World)->bool:
	var layer:Variant=source.state.get("regions",{}).get(SITE)
	if not layer is Dictionary:return false
	for field:String in World.REGIONS.LAYERS:
		if field.begins_with("next_"):continue
		var value:Variant=(layer as Dictionary).get(field)
		if not (value is Dictionary and (value as Dictionary).is_empty()):return false
	return true

## One network action; returns the server notice's ok (null when no reply arrived).
func attempt(session:Session,name:String,cell:Vector2i,extra:String="")->Variant:
	await create_timer(0.12).timeout
	var offset:int=notices[session].size()
	session.perform(name,cell,extra)
	if not await wait_for(func():return notices[session].size()>offset):return null
	return notices[session][offset].ok

func run()->void:
	const transit=World.TRANSIT
	var tianwei_cell:Vector2i=transit.points(TIANWEI).transfer.cell
	if not check(Market.REGION==SITE and SITE in transit.points(TIANWEI).transfer.links and transit.point_at(SITE,Market.STATION)!="" and TIANWEI in transit.points(SITE)[transit.point_at(SITE,Market.STATION)].links,"Contract: Tianwei transfer links xinshe and the Xinshe station links back"):return
	if not check(not Market.blocked(Market.ARRIVAL) and Market.protected(Vector2i(31,26)) and path.begins_with("user://egg-network-"),"Market.ARRIVAL is walkable, the market is protected, the fixture save is the isolated temp path"):return
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	for token in [ALPHA_X,BETA_X]:fixture.add_player(token,"新社客")
	SaltFixture.seed_salt_access(fixture,[ALPHA_X,BETA_X])
	for token in [ALPHA_X,BETA_X]:
		var person:Dictionary=fixture.state.players[token]
		person.region=TIANWEI
		person.travel_book.visited[TIANWEI]=true
		person.x=float(tianwei_cell.x)+0.5
		person.y=float(tianwei_cell.y)+0.5
	fixture.state.regions.erase(SITE) # pre-Xinshe save: the migration must add the layer
	if not check(not fixture.state.regions.has(SITE) and fixture.save(),"Save a pre-Xinshe picnic world: Alpha+Beta in Tianwei with established route progression"):return
	var migrated:=World.new()
	if not check(migrated.load_world(path) and layer_is_empty(migrated) and migrated.state.players.size()==2 and not migrated.state.players[ALPHA_X].travel_book.visited.has(SITE),"Pre-Xinshe fixture loads via migration with a fresh, empty xinshe layer"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("XinsheHost","xinshe-host")
	if not check(host.host(port,"新社",path,ROOM,"127.0.0.1",true,"websocket")==OK and host.world.save_path==path,"Start the dedicated WS room on the temp save"):return
	if not check(layer_is_empty(host.world),"The hosted room has a fresh, empty xinshe layer"):return
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",ALPHA_X)
	var beta:=make_session("Beta",BETA_X)
	if not check(alpha.join(address,port,"新社客",ROOM)==OK and beta.join(address,port,"新社客",ROOM)==OK,"Join two isolated clients"):return
	if not check(await wait_for(func():return not alpha.own_id.is_empty() and not beta.own_id.is_empty() and region_of(alpha)==TIANWEI and region_of(beta)==TIANWEI),"Alpha+Beta enter Tianwei"):return
	var players:Dictionary=host.world.state.players
	place(host,ALPHA_X,Vector2(tianwei_cell)+Vector2(0.5,0.5))
	place(host,BETA_X,Vector2(tianwei_cell)+Vector2(0.5,0.5))
	if not check(players.size()==2 and await wait_for(func():return others(alpha).size()==1 and others(beta).size()==1),"Alpha and Beta see each other in Tianwei"):return
	var alpha_gear:=carried(host,ALPHA_X)
	var beta_gear:=carried(host,BETA_X)
	var xinshe_layer:=layer_of(host,SITE)
	var tianwei_layer:=layer_of(host,TIANWEI)
	# Refusals: not a station cell, and an unvisited, unrelated destination.
	var alpha_before:=journey_state(players[ALPHA_X])
	if not check((await hop(alpha,tianwei_cell+Vector2i(6,0),SITE)).get("ok")==false and journey_state(players[ALPHA_X])==alpha_before,"Transit from a non-station cell is refused"):return
	if not check((await hop(alpha,tianwei_cell,"dongshi")).get("ok")==false and journey_state(players[ALPHA_X])==alpha_before,"An unlinked, unvisited destination from Tianwei is refused"):return
	# Alpha travels Tianwei -> Xinshe over the network.
	if not check((await hop(alpha,tianwei_cell,SITE)).get("ok")==true and await wait_for(func():return region_of(alpha)==SITE),"Alpha transits Tianwei -> xinshe"):return
	var arrived:=spot(host,ALPHA_X)
	if not check(players[ALPHA_X].region==SITE and not Market.blocked(arrived) and arrived.distance_to(Market.ARRIVAL)<=3.0,"Alpha arrives on safe ground beside Market.ARRIVAL"):return
	if not check(players[ALPHA_X].travel_book.visited.has(SITE) and players[ALPHA_X].travel_book.visited.has(TIANWEI) and int(players[ALPHA_X].travel_epoch)==1 and transit.valid(players[ALPHA_X].travel_book),"Alpha's travel book gains xinshe; epoch advanced once; book valid"):return
	if not check(carried(host,ALPHA_X)==alpha_gear,"Alpha's inventory and coins are unchanged by the trip (no fee)"):return
	# Region-scoped public snapshots: Alpha in Xinshe, Beta still in Tianwei.
	if not check(await wait_for(func():return others(alpha).is_empty() and others(beta).is_empty()),"Alpha alone in Xinshe; Beta no longer sees Alpha"):return
	if not check(region_of(alpha)==SITE and region_of(beta)==TIANWEI and region_of(alpha)!=region_of(beta) and alpha.snapshot.get("players",{}).size()==1 and beta.snapshot.get("players",{}).size()==1,"Local snapshots are distinct: xinshe vs tianwei, one public player each"):return
	if not check(players[BETA_X].region==TIANWEI and int(players[BETA_X].travel_epoch)==0 and carried(host,BETA_X)==beta_gear and not players[BETA_X].travel_book.visited.has(SITE),"Beta stays in Tianwei with the same epoch, bag and book"):return
	# Public market: no build, no tilling (Alpha, from a walkable lane cell).
	var lane:=Vector2i(31,26)
	place(host,ALPHA_X,Vector2(lane)+Vector2(0.5,0.5))
	var market_state:=journey_state(players[ALPHA_X])
	var object_count:int=host.world.state.objects.size()
	var crop_count:int=host.world.state.crops.size()
	if not check(await attempt(alpha,"build",lane,"bench")==false and await attempt(alpha,"hoe",lane)==false,"Build and till are refused in the public market"):return
	if not check(journey_state(players[ALPHA_X])==market_state and carried(host,ALPHA_X)==alpha_gear and layer_of(host,SITE)==xinshe_layer and host.world.state.objects.size()==object_count and host.world.state.crops.size()==crop_count,"Refused build/till change no inventory, objects, crops or Xinshe layer"):return
	# Second client follows and the pair meets in Xinshe.
	if not check((await hop(beta,tianwei_cell,SITE)).get("ok")==true and await wait_for(func():return region_of(beta)==SITE),"Beta follows to xinshe"):return
	if not check(await wait_for(func():return others(beta).size()==1 and others(alpha).size()==1),"Alpha and Beta see each other in Xinshe"):return
	if not check(not Market.blocked(spot(host,BETA_X)) and int(players[BETA_X].travel_epoch)==1 and carried(host,BETA_X)==beta_gear,"Beta stands on safe ground; epoch 1; bag unchanged"):return
	# Beta reconnects while in Xinshe and is restored there, still seeing Alpha.
	var beta_spot:=spot(host,BETA_X)
	beta.shutdown()
	await create_timer(0.3).timeout
	var back:=make_session("BetaBack",BETA_X)
	if not check(back.join(address,port,"新社客",ROOM)==OK and await wait_for(func():return not back.own_id.is_empty() and region_of(back)==SITE),"Beta reconnects into xinshe"):return
	if not check(players.size()==2 and spot(host,BETA_X).distance_to(beta_spot)<0.01 and int(players[BETA_X].travel_epoch)==1 and carried(host,BETA_X)==beta_gear,"Reconnect: same spot, epoch and bag; still two players"):return
	if not check(await wait_for(func():return others(back).size()==1 and others(alpha).size()==1),"Reconnected Beta and Alpha meet again in Xinshe"):return
	if not check(await attempt(back,"hoe",lane)==false and carried(host,BETA_X)==beta_gear and layer_of(host,SITE)==xinshe_layer,"Beta cannot till the market either"):return
	# ---- Autumn Xinshe basket: seeded to Fair.OPEN_FIRST 10:00 (no wall clock) ----
	host.world.state.time=float(FAIR.OPEN_FIRST*World.WEATHER.DAY_SECONDS+600)
	if not check(await wait_for(func():return own_view(alpha).get("phase","")=="open" and own_view(back).get("phase","")=="open"),"Seeded autumn open window reaches both clients' own views"):return
	for pair:Array in [[alpha,"Alpha"],[back,"Beta"]]:
		var first:Dictionary=own_view(pair[0])
		if not check(view_clean(pair[0]) and first.choices.is_empty() and first.history.is_empty() and not first.submitted and first.can_pick==true and first.can_submit==false and int(first.year)==1 and first.samples==FAIR.samples() and VENUE.active(pair[0].snapshot),"%s own view: exact fields, empty basket, no raw record/token leak, venue active"%pair[1]):return
	var fair_alpha0:=fair_record(host,ALPHA_X)
	var fair_beta0:=fair_record(host,BETA_X)
	var venue_layer_before := layer_of(host, SITE)
	var venue_objects_before: Dictionary = alpha.snapshot.get("objects", {}).duplicate(true)
	var venue_crops_before: Dictionary = alpha.snapshot.get("crops", {}).duplicate(true)
	var sites:Dictionary=Market.SITES
	var ACT:String=FAIR.ACTION
	# Refusals leave every record, view and bag untouched.
	place(host,ALPHA_X,Vector2(lane)+Vector2(0.5,0.5))
	if not check(await attempt(alpha,ACT,sites.fruit,"pick:fruit:grape")==false,"Pick from out of reach of the stall is refused"):return
	place(host,ALPHA_X,Vector2(sites.fruit)+Vector2(0.5,0.5))
	if not check(await attempt(alpha,ACT,sites.flowers,"pick:fruit:grape")==false and await attempt(alpha,ACT,sites.fruit,"pick:fruit:lily")==false and await attempt(alpha,ACT,sites.fruit,"pick:bogus:grape")==false and await attempt(alpha,ACT,sites.fruit,"pick:fruit")==false and await attempt(alpha,ACT,sites.fruit,"wave:fruit:grape")==false,"Wrong cell, unknown sample, unknown stall, malformed pick and unknown verb are refused"):return
	place(host,ALPHA_X,Vector2(VENUE.BASKET)+Vector2(0.5,0.5))
	if not check(await attempt(alpha,ACT,VENUE.BASKET,"submit")==false and await attempt(alpha,ACT,VENUE.BASKET,"submit:now")==false and await attempt(alpha,ACT,sites.fruit,"submit")==false,"Incomplete basket, submit with argument and submit away from the table are refused"):return
	if not check(fair_record(host,ALPHA_X)==fair_alpha0 and fair_record(host,BETA_X)==fair_beta0 and carried(host,ALPHA_X)==alpha_gear and carried(host,BETA_X)==beta_gear,"Refusals change no basket record or inventory"):return
	# Independent picks (Beta changes his mind once before settling).
	var alpha_picks:={"mushrooms":"thick_cap","fruit":"grape","flowers":"oncidium"}
	var beta_picks:={"mushrooms":"crackle_cap","fruit":"persimmon","flowers":"lily"}
	place(host,BETA_X,Vector2(sites.fruit)+Vector2(0.5,0.5))
	if not check(await attempt(back,ACT,sites.fruit,"pick:fruit:grape")==true and await attempt(back,ACT,sites.fruit,"pick:fruit:persimmon")==true,"Beta picks, then changes the fruit sample"):return
	if not check(await wait_for(func():return own_view(back).choices=={"fruit":"persimmon"}) and own_view(alpha).choices.is_empty() and fair_record(host,ALPHA_X)==fair_alpha0,"Beta's pick is private: Alpha's basket stays empty"):return
	for category:String in FAIR.CATEGORIES:
		place(host,ALPHA_X,Vector2(sites[category])+Vector2(0.5,0.5))
		place(host,BETA_X,Vector2(sites[category])+Vector2(0.5,0.5))
		if not check(await attempt(alpha,ACT,sites[category],"pick:%s:%s"%[category,alpha_picks[category]])==true and await attempt(back,ACT,sites[category],"pick:%s:%s"%[category,beta_picks[category]])==true,"Both pick %s at its own stall"%category):return
	if not check(await wait_for(func():return own_view(alpha).choices==alpha_picks and own_view(back).choices==beta_picks),"Each client's view shows only its own three picks"):return
	if not check(own_view(alpha).can_submit==true and own_view(back).can_submit==true and not own_view(alpha).submitted and not own_view(back).submitted and view_clean(alpha) and view_clean(back),"Full baskets can be submitted; views still clean"):return
	# Alpha submits at the basket; Beta is unaffected.
	place(host,ALPHA_X,Vector2(VENUE.BASKET)+Vector2(0.5,0.5))
	var beta_mid:=fair_record(host,BETA_X)
	if not check(await attempt(alpha,ACT,VENUE.BASKET,"submit")==true and await wait_for(func():return own_view(alpha).submitted==true),"Alpha submits at the basket table"):return
	var alpha_view:=own_view(alpha)
	if not check(alpha_view.history.size()==1 and alpha_view.history[0].memory==FAIR.memory_id(1) and int(alpha_view.history[0].year)==1 and alpha_view.history[0].choices==alpha_picks and alpha_view.feedback==FAIR.feedback_for(alpha_picks) and alpha_view.history[0].feedback==alpha_view.feedback and alpha_view.can_pick==false,"Alpha's view: submitted, one year-1 memory, matching feedback, picking closed"):return
	if not check(fair_record(host,BETA_X)==beta_mid and not own_view(back).submitted and own_view(back).history.is_empty() and own_view(back).choices==beta_picks and own_view(back).can_submit==true,"Alpha's submit leaves Beta's basket and (empty) history untouched"):return
	place(host,ALPHA_X,Vector2(sites.fruit)+Vector2(0.5,0.5))
	var alpha_done:=fair_record(host,ALPHA_X)
	if not check(await attempt(alpha,ACT,sites.fruit,"pick:fruit:persimmon")==false and (await attempt(alpha,ACT,VENUE.BASKET,"submit"))==false and fair_record(host,ALPHA_X)==alpha_done,"A submitted basket refuses further picks and a second submit"):return
	place(host,BETA_X,Vector2(VENUE.BASKET)+Vector2(0.5,0.5))
	if not check(await attempt(back,ACT,VENUE.BASKET,"submit")==true and await wait_for(func():return own_view(back).submitted==true),"Beta submits at the basket table"):return
	var beta_view:=own_view(back)
	if not check(beta_view.history.size()==1 and beta_view.history[0].choices==beta_picks and beta_view.feedback==FAIR.feedback_for(beta_picks) and beta_view.feedback!=alpha_view.feedback and fair_record(host,ALPHA_X)==alpha_done,"Beta's own memory and feedback differ from Alpha's; Alpha's record unchanged"):return
	if not check(not JSON.stringify(beta_view).contains(str(alpha_view.feedback)) and not JSON.stringify(own_view(alpha)).contains(str(beta_view.feedback)) and view_clean(alpha) and view_clean(back),"Neither view carries the other's feedback; still no raw record/token"):return
	# Same shared layout and inventories; notices carry no token.
	if not check(carried(host,ALPHA_X)==alpha_gear and carried(host,BETA_X)==beta_gear,"Baskets do not consume inventory or coins"):return
	if not check(layer_of(host,SITE)==venue_layer_before and alpha.snapshot.get("objects",{})==venue_objects_before and alpha.snapshot.get("crops",{})==venue_crops_before,"Baskets do not change the canonical Xinshe layer or visible objects and crops"):return
	if not check(region_of(alpha)==region_of(back) and JSON.stringify(alpha.snapshot.get("objects",{}))==JSON.stringify(back.snapshot.get("objects",{})) and JSON.stringify(alpha.snapshot.get("crops",{}))==JSON.stringify(back.snapshot.get("crops",{})),"Both clients see the same shared Xinshe layout"):return
	# ---- Permanent mushroom workshop (Alpha plays it through; Beta never accepts) ----
	var WACT:String=WORKSHOP.ACTION
	var wsites:Dictionary=WORKSHOP.SITES
	var alpha_bag:Dictionary=players[ALPHA_X].inventory
	var beta_bag:Dictionary=players[BETA_X].inventory
	var original_alpha_bag:Dictionary=alpha_bag.duplicate(true)
	var workshop_layer:=layer_of(host,SITE)
	var workshop_objects:=JSON.stringify(alpha.snapshot.get("objects",{}))
	var workshop_crops:=JSON.stringify(alpha.snapshot.get("crops",{}))
	if not check(await wait_for(func():return alpha.snapshot.has(WORKSHOP.VIEW_KEY) and back.snapshot.has(WORKSHOP.VIEW_KEY)),"Both clients receive their own workshop view in Xinshe"):return
	var wview:Dictionary=alpha.snapshot[WORKSHOP.VIEW_KEY]
	var wkeys:Array=wview.keys()
	wkeys.sort()
	if not check(wkeys==WORKSHOP_VIEW_FIELDS and wview.unlocked==true and wview.accepted==false and wview.can_harvest==false and wview.can_start==false and wview.can_collect==false and wview.can_learn==false and not alpha.snapshot.has(WORKSHOP.KEY) and not alpha.snapshot.has("own_xinshe_recipe") and World.xinshe_workshop_points(alpha.snapshot).is_empty(),"Alpha's workshop view: exact fields, unlocked by the submitted basket, nothing accepted, no stage points"):return
	# Gates before accepting: nothing works, nothing is granted.
	var gate_state:=JSON.stringify([players[ALPHA_X].get(WORKSHOP.KEY,{}),alpha_bag])
	place(host,ALPHA_X,Vector2(wsites.bed)+Vector2(0.5,0.5))
	if not check(await attempt(alpha,WACT,wsites.bed,"harvest")==false,"Harvest before accepting is refused"):return
	place(host,ALPHA_X,Vector2(wsites.rack)+Vector2(0.5,0.5))
	if not check(await attempt(alpha,WACT,wsites.rack,"start")==false and await attempt(alpha,WACT,wsites.rack,"collect")==false,"Start and collect before accepting are refused"):return
	place(host,ALPHA_X,Vector2(wsites.shed)+Vector2(0.5,0.5))
	if not check(await attempt(alpha,WACT,wsites.shed,"learn")==false and await attempt(alpha,WACT,wsites.shed,"bogus")==false and await attempt(alpha,WACT,wsites.shed,"")==false,"Learn before accepting, an unknown verb and an empty verb are refused"):return
	place(host,ALPHA_X,Vector2(Market.STATION)+Vector2(0.5,0.5))
	if not check(await attempt(alpha,WACT,wsites.shed,"accept")==false,"Accept from out of reach of the shed is refused"):return
	place(host,ALPHA_X,Vector2(wsites.shed)+Vector2(0.5,0.5))
	if not check(await attempt(alpha,WACT,wsites.bed,"accept")==false,"Accept at the wrong cell is refused"):return
	if not check(JSON.stringify([players[ALPHA_X].get(WORKSHOP.KEY,{}),alpha_bag])==gate_state,"Refused workshop actions change neither record nor bag"):return
	# Accept -> harvest -> start.
	if not check(await attempt(alpha,WACT,wsites.shed,"accept")==true and await wait_for(func():return alpha.snapshot[WORKSHOP.VIEW_KEY].accepted==true),"Alpha accepts the workshop at the shed"):return
	if not check(await attempt(alpha,WACT,wsites.shed,"accept")==false,"Accepting twice is refused"):return
	if not check(World.xinshe_workshop_points(alpha.snapshot)=={"xinshe_workshop:bed":wsites.bed,"xinshe_workshop:rack":wsites.rack} and World.xinshe_workshop_points(back.snapshot).is_empty(),"Only Alpha's snapshot shows the workshop stage points"):return
	place(host,ALPHA_X,Vector2(wsites.rack)+Vector2(0.5,0.5))
	if not check(await attempt(alpha,WACT,wsites.rack,"start")==false and await attempt(alpha,WACT,wsites.rack,"collect")==false,"Start without fresh shiitake and collect with nothing drying are refused"):return
	place(host,ALPHA_X,Vector2(wsites.shed)+Vector2(0.5,0.5))
	if not check(await attempt(alpha,WACT,wsites.shed,"learn")==false,"Learn before the first batch is refused"):return
	place(host,ALPHA_X,Vector2(lane)+Vector2(0.5,0.5))
	if not check(await attempt(alpha,WACT,wsites.bed,"harvest")==false and int(alpha_bag.get(WORKSHOP.FRESH,0))==0,"Harvest from out of reach is refused"):return
	place(host,ALPHA_X,Vector2(wsites.bed)+Vector2(0.5,0.5))
	if not check(await attempt(alpha,WACT,wsites.bed,"harvest")==true and int(alpha_bag.get(WORKSHOP.FRESH,0))==2 and await wait_for(func():return alpha.snapshot[WORKSHOP.VIEW_KEY].fresh_count==2),"Alpha harvests 2 fresh shiitake"):return
	if not check(await attempt(alpha,WACT,wsites.bed,"harvest")==false and int(alpha_bag.get(WORKSHOP.FRESH,0))==2,"A second harvest on the same day is refused"):return
	place(host,ALPHA_X,Vector2(wsites.rack)+Vector2(0.5,0.5))
	if not check(await attempt(alpha,WACT,wsites.rack,"start")==true and int(alpha_bag.get(WORKSHOP.FRESH,0))==0 and await wait_for(func():return alpha.snapshot[WORKSHOP.VIEW_KEY].minutes_remaining>0),"Alpha starts drying: 2 fresh consumed, countdown shown"):return
	var minutes_left:int=int(alpha.snapshot[WORKSHOP.VIEW_KEY].minutes_remaining)
	if not check(minutes_left>=1 and minutes_left<=int(WORKSHOP.DRY_MINUTES) and await attempt(alpha,WACT,wsites.rack,"start")==false and await attempt(alpha,WACT,wsites.rack,"collect")==false and int(alpha_bag.get(WORKSHOP.DRIED,0))==0,"Starting again and collecting early are refused; no dried yet"):return
	# Fast-forward the game clock by 45 minutes (1 s = 1 game minute); no wall clock.
	host.world.state.time=float(host.world.state.time)+WORKSHOP.DRY_MINUTES
	if not check(await wait_for(func():return alpha.snapshot[WORKSHOP.VIEW_KEY].can_collect==true),"After +45 game minutes Alpha's view says the batch is ready"):return
	if not check(await attempt(alpha,WACT,wsites.rack,"collect")==true and int(alpha_bag.get(WORKSHOP.DRIED,0))==1 and await wait_for(func():return alpha.snapshot[WORKSHOP.VIEW_KEY].dried_count==1),"Alpha collects exactly 1 dried shiitake"):return
	if not check(await attempt(alpha,WACT,wsites.rack,"collect")==false and int(alpha_bag.get(WORKSHOP.DRIED,0))==1,"A second collect is refused; still 1 dried"):return
	place(host,ALPHA_X,Vector2(wsites.shed)+Vector2(0.5,0.5))
	if not check(await attempt(alpha,WACT,wsites.shed,"learn")==true and await wait_for(func():return alpha.snapshot.get("own_xinshe_recipe",false)==true and alpha.snapshot[WORKSHOP.VIEW_KEY].learned==true),"Alpha learns the recipe at the shed"):return
	if not check(await attempt(alpha,WACT,wsites.shed,"learn")==false and int(alpha_bag.get(WORKSHOP.DRIED,0))==1,"Learning twice is refused; learning does not consume the dried shiitake"):return
	# Beta never accepted: no stage, no materials, every verb refused at its own site.
	var beta_bag_before:=JSON.stringify(beta_bag)
	place(host,BETA_X,Vector2(wsites.bed)+Vector2(0.5,0.5))
	var beta_ok:Variant=await attempt(back,WACT,wsites.bed,"harvest")
	place(host,BETA_X,Vector2(wsites.rack)+Vector2(0.5,0.5))
	beta_ok=beta_ok==false and await attempt(back,WACT,wsites.rack,"start")==false and await attempt(back,WACT,wsites.rack,"collect")==false
	place(host,BETA_X,Vector2(wsites.shed)+Vector2(0.5,0.5))
	beta_ok=beta_ok and await attempt(back,WACT,wsites.shed,"learn")==false
	if not check(beta_ok and JSON.stringify(beta_bag)==beta_bag_before and not beta_bag.has(WORKSHOP.FRESH) and not beta_bag.has(WORKSHOP.DRIED) and carried(host,BETA_X)==beta_gear,"Beta's harvest, start, collect and learn are refused; Beta gets no materials"):return
	var beta_wview:Dictionary=back.snapshot.get(WORKSHOP.VIEW_KEY,{})
	var beta_wkeys:Array=beta_wview.keys()
	beta_wkeys.sort()
	if not check(beta_wkeys==WORKSHOP_VIEW_FIELDS and beta_wview.accepted==false and beta_wview.learned==false and beta_wview.can_harvest==false and int(beta_wview.fresh_count)==0 and int(beta_wview.dried_count)==0 and World.xinshe_workshop_points(back.snapshot).is_empty() and not back.snapshot.has("own_xinshe_recipe") and players[BETA_X].get(WORKSHOP.KEY,{}).get("accepted",false)==false,"Beta sees no workshop stage, no recipe, nothing to do"):return
	# Privacy: private view, no raw record, no token anywhere in either snapshot, record or store.
	var alpha_record:Dictionary=players[ALPHA_X].get(WORKSHOP.KEY,{})
	var alpha_wkeys:Array=alpha.snapshot[WORKSHOP.VIEW_KEY].keys()
	alpha_wkeys.sort()
	if not check(alpha_wkeys==WORKSHOP_VIEW_FIELDS and not alpha.snapshot.has(WORKSHOP.KEY) and not back.snapshot.has(WORKSHOP.KEY) and WORKSHOP.valid(alpha_record,float(host.world.state.time)) and alpha_record.accepted==true and alpha_record.learned==true and int(alpha_record.collected)==1 and alpha_record.brewing==false,"Alpha's record is valid: accepted, learned, 1 collected, not brewing; views expose no raw record"):return
	var workshop_texts:Array=[JSON.stringify(alpha.snapshot),JSON.stringify(back.snapshot),JSON.stringify(alpha_record),JSON.stringify(host.world.state.get(WORKSHOP.KEY,{}))]
	for text:String in workshop_texts:
		if not check(not text.contains(ALPHA_X) and not text.contains(BETA_X),"Workshop views, record and store carry no token"):return
	if not check(not host.world.state.has(WORKSHOP.KEY) and not players[BETA_X].get(WORKSHOP.KEY,{}).get("accepted",false) and not JSON.stringify(back.snapshot).contains("own_xinshe_recipe"),"Workshop progress is private per player: no shared store, Beta's record untouched"):return
	if not check(layer_of(host,SITE)==workshop_layer and JSON.stringify(alpha.snapshot.get("objects",{}))==workshop_objects and JSON.stringify(alpha.snapshot.get("crops",{}))==workshop_crops,"The workshop does not change the canonical Xinshe layer or visible objects and crops"):return
	# Later bag assertions: the original contents plus exactly 1 dried shiitake (fresh back to 0).
	var expected_alpha_bag:Dictionary=original_alpha_bag.duplicate(true)
	expected_alpha_bag[WORKSHOP.DRIED]=int(expected_alpha_bag.get(WORKSHOP.DRIED,0))+1
	var actual_alpha_bag:Dictionary=alpha_bag.duplicate(true)
	if actual_alpha_bag.get(WORKSHOP.FRESH,0)==0:actual_alpha_bag.erase(WORKSHOP.FRESH)
	if not check(JSON.stringify(actual_alpha_bag,"",true)==JSON.stringify(expected_alpha_bag,"",true),"Alpha's bag is the original bag plus exactly 1 dried shiitake"):return
	alpha_gear=carried(host,ALPHA_X) # expected bag from here on includes the workshop's dried shiitake
	for session:Session in [alpha,back]:
		for notice in notices[session]:
			var notice_text:=JSON.stringify(notice)
			if not check(not notice_text.contains(ALPHA_X) and not notice_text.contains(BETA_X),"Server notices carry no raw token"):return
	# From Xinshe only Tianwei is linked: refuse unvisited beimen and a non-station cell.
	place(host,ALPHA_X,Vector2(Market.STATION)+Vector2(0.5,0.5))
	var station_before:=journey_state(players[ALPHA_X])
	if not check((await hop(alpha,Market.STATION,"beimen")).get("ok")==false and (await hop(alpha,Market.STATION+Vector2i(0,4),TIANWEI)).get("ok")==false and journey_state(players[ALPHA_X])==station_before,"From xinshe an unvisited beimen and a non-station cell are refused"):return
	# Return both to Tianwei.
	if not check((await hop(alpha,Market.STATION,TIANWEI)).get("ok")==true and await wait_for(func():return region_of(alpha)==TIANWEI),"Alpha returns xinshe -> tianwei"):return
	if not check(players[ALPHA_X].region==TIANWEI and spot(host,ALPHA_X).distance_to(transit.STATIONS.tianwei.arrival)<=3.0 and int(players[ALPHA_X].travel_epoch)==2 and carried(host,ALPHA_X)==alpha_gear,"Alpha is back near the Tianwei arrival, epoch 2, bag unchanged"):return
	if not check(await wait_for(func():return others(alpha).is_empty() and others(back).is_empty()),"Alpha (Tianwei) and Beta (Xinshe) no longer see each other"):return
	if not check(await wait_for(func():return not alpha.snapshot.has(FAIR.VIEW_KEY)) and not VENUE.active(alpha.snapshot) and view_clean(back),"Outside Xinshe the basket view is absent; Beta's stays clean"):return
	var away:=fair_record(host,ALPHA_X)
	if not check(await attempt(alpha,ACT,VENUE.BASKET,"submit")==false and await attempt(alpha,ACT,sites.fruit,"pick:fruit:grape")==false and fair_record(host,ALPHA_X)==away,"Basket actions from Tianwei are refused and change nothing"):return
	place(host,BETA_X,Vector2(Market.STATION)+Vector2(0.5,0.5))
	if not check((await hop(back,Market.STATION,TIANWEI)).get("ok")==true and await wait_for(func():return region_of(back)==TIANWEI and others(alpha).size()==1 and others(back).size()==1),"Beta returns and the pair meets again in Tianwei"):return
	if not check(carried(host,ALPHA_X)==alpha_gear and carried(host,BETA_X)==beta_gear,"After both round trips the original inventories and coins are exactly unchanged"):return
	if not check(layer_of(host,SITE)==xinshe_layer and layer_is_empty(host.world) and layer_of(host,TIANWEI)==tianwei_layer,"Round trips leave the xinshe layer empty and the Tianwei layer untouched"):return
	# Save + reopen keeps the layer, route progression, and both travellers.
	if not check(host.world.save(),"Host saves"):return
	var saved:=World.new()
	if not check(saved.load_world(path) and saved.state.players.size()==2 and layer_is_empty(saved) and saved.state.players[ALPHA_X].region==TIANWEI and saved.state.players[BETA_X].region==TIANWEI,"Reopened save: empty xinshe layer, Alpha+Beta in Tianwei, two players"):return
	for token in [ALPHA_X,BETA_X]:
		var person:Dictionary=saved.state.players[token]
		if not check(person.travel_book.visited.has(SITE) and transit.valid(person.travel_book) and int(person.travel_epoch)==2 and saved.state.salt_pan.players[token].letter==true,"Reopened %s: book valid and remembers xinshe, epoch 2, salt letter kept"%token.left(12)):return
	if not check(JSON.stringify([saved.state.players[ALPHA_X].inventory,saved.state.players[ALPHA_X].coins])==alpha_gear and JSON.stringify([saved.state.players[BETA_X].inventory,saved.state.players[BETA_X].coins])==beta_gear,"Reopened inventories and coins equal the originals"):return
	var saved_records:Dictionary=saved.state.get(FAIR.KEY,{})
	var saved_picks:Dictionary={ALPHA_X:alpha_picks,BETA_X:beta_picks}
	for token in [ALPHA_X,BETA_X]:
		var record:Variant=saved_records.get(token,{})
		if not check(record is Dictionary and FAIR.valid(record) and record.actor==token and record.submitted==true and record.choices==saved_picks[token] and record.history.size()==1 and int(record.history[0].year)==1 and record.history[0].memory==FAIR.memory_id(1),"Reopened %s: valid submitted basket with one year-1 memory"%token.left(12)):return
		var reopened:=FAIR.view(record,token,float(saved.state.time))
		if not check(reopened.submitted==true and reopened.history.size()==1 and reopened.choices==saved_picks[token] and reopened.feedback==FAIR.feedback_for(saved_picks[token]),"Reopened %s view restores the same basket and history"%token.left(12)):return
	var saved_alpha:Dictionary=saved.state.players[ALPHA_X]
	var saved_beta:Dictionary=saved.state.players[BETA_X]
	var saved_workshop:Dictionary=saved_alpha.get(WORKSHOP.KEY,{})
	if not check(WORKSHOP.valid(saved_workshop,float(saved.state.time)) and saved_workshop.accepted==true and saved_workshop.learned==true and int(saved_workshop.collected)==1 and saved_workshop.brewing==false and WORKSHOP.learned(saved_workshop),"Reopened Alpha: valid workshop record, accepted, learned, 1 batch collected, not brewing"):return
	if not check(int(saved_alpha.inventory.get(WORKSHOP.DRIED,0))==1 and int(saved_alpha.inventory.get(WORKSHOP.FRESH,0))==0 and saved.xinshe_workshop_unlocked(ALPHA_X),"Reopened Alpha's saved bag has exactly 1 dried and 0 fresh shiitake"):return
	var saved_beta_record:Variant=saved_beta.get(WORKSHOP.KEY,{})
	if not check(saved_beta_record is Dictionary and WORKSHOP.valid(saved_beta_record,float(saved.state.time)) and not saved_beta_record.get("accepted",false) and not WORKSHOP.learned(saved_beta_record) and not saved_beta.inventory.has(WORKSHOP.FRESH) and not saved_beta.inventory.has(WORKSHOP.DRIED),"Reopened Beta: no accepted workshop, no recipe, no fresh or dried shiitake"):return
	var saved_view:Dictionary=WORKSHOP.view(saved_workshop,saved.xinshe_workshop_unlocked(ALPHA_X),saved_alpha.inventory,float(saved.state.time))
	var saved_beta_view:Dictionary=WORKSHOP.view(saved_beta_record,saved.xinshe_workshop_unlocked(BETA_X),saved_beta.inventory,float(saved.state.time))
	if not check(saved_view.accepted==true and saved_view.learned==true and int(saved_view.dried_count)==1 and saved_view.can_harvest==false and saved_beta_view.accepted==false and saved_beta_view.learned==false and int(saved_beta_view.dried_count)==0 and not saved.state.has(WORKSHOP.KEY) and not JSON.stringify(saved_workshop).contains(ALPHA_X),"Reopened views differ correctly: Alpha learned with 1 dried, Beta untouched; no token in the record or a shared store"):return
	var swapped:=FAIR.view(saved_records[ALPHA_X],BETA_X,float(saved.state.time))
	if not check(swapped.choices.is_empty() and swapped.history.is_empty() and not swapped.submitted,"A record never shows through another player's view after reload"):return
	for result_set in completions.values():
		for result in result_set.values():
			var text:=JSON.stringify(result)
			if not check(not text.contains(ALPHA_X) and not text.contains(BETA_X),"Completion messages carry no raw token"):return
	finish(0)
