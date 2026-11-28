extends "res://tests/test_dadaocheng_street_session.gd"
## 東石漁港第一階段轉乘的伺服器整合：真實 loopback WS 專服（同機）+ 四個隔離的 client Session。
## Reuses hop/region_of/spot/place/others/carried/journey_state/free_port from the Dadaocheng session test.
##
## DISCLOSURE (preseeded fixtures, not played through): picnic=true; Alpha and Beta are written straight into
## region "beimen" with travel_book.visited={home,tianwei,beimen}, standing on the Beimen bus stop (48,25);
## Gamma stays a fresh home player. The fixture save has the "dongshi" region layer REMOVED to prove the
## migration adds a fresh, empty layer. Transit, gates, region-scoped snapshots, return, save and reload all go
## through the real Session.perform network path and World save/load. Fixture save is the per-process user://
## temp file from network_egg_basket (removed in finish()). No wall clock is used, so no clock fixture is needed.
## ASSUMPTIONS (production not yet present when written): Transit.POINTS.beimen.bus.links gains "dongshi",
## CONNECTIONS dongshi<->beimen, Transit.STATIONS.dongshi = {cell:STATION, arrival:ARRIVAL}, and Dongshi's
## transfer point sits on Harbor.STATION and links "beimen". Both riders have the prior nursery and salt letter.
const Harbor=preload("res://scripts/dongshi_harbor.gd")
const ALPHA_D:="dongshi-net-alpha-4h7c"
const BETA_D:="dongshi-net-beta-8q2w"
const GAMMA_D:="dongshi-net-gamma-3z9n"
const BUS:=Vector2i(48,25)
const PLACE:="dongshi"
const Flower=preload("res://scripts/flower_nursery.gd")
const Tea=preload("res://scripts/tea_ceramics.gd")

static func seed_salt_access(target:World,tokens:Array)->void:
	var contribution:=0
	for count:int in Flower.GARDEN_NEEDS.values():contribution+=count
	target.state.flower_nursery.garden={"given":Flower.GARDEN_NEEDS.duplicate(),
		"contributors":{tokens[0]:contribution},"complete":true,"completed_at":0.0}
	for token:String in tokens:
		target.state.players[token].travel_book.visited[Flower.REGION]=true
		var tea:=Tea.FRESH.duplicate(true)
		tea.intro=true
		tea.potter=true
		tea.reused=true
		tea.reuse_count=1
		tea.trials={"jar":true,"fiber":true}
		tea.tea_discussed=true
		tea.comparison_complete=true
		target.state.tea_ceramics.players[token]=tea
		var flowers:=Flower.FRESH.duplicate(true)
		for milestone:String in ["letter","intro","shipped","complete"]:flowers[milestone]=true
		for kind:String in Flower.FLOWERS:
			flowers.planted[kind]=true
			flowers.harvested[kind]=2
			flowers.saved[kind]=true
		target.state.flower_nursery.players[token]=flowers
		var salt:=World.SALT_PAN.RECORD.duplicate(true)
		salt.letter=true
		target.state.salt_pan.players[token]=salt

func finish(code:int)->void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix in ["",".bak",".tmp",".bak.staged"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("DONGSHI_HARBOR_SESSION checks=%d exit=%d"%[checks,code])
	quit(code)

func layer_empty(host:Session)->bool:
	var layer:Variant=host.world.state.get("regions",{}).get(PLACE)
	if not layer is Dictionary:return false
	for field:String in World.REGIONS.LAYERS:
		if field.begins_with("next_"):continue
		var value:Variant=(layer as Dictionary).get(field)
		if not (value is Dictionary and (value as Dictionary).is_empty()):return false
	return true

func layer_json(host:Session,region:String)->String:
	return JSON.stringify(host.world.state.get("regions",{}).get(region,{}))

func run()->void:
	const transit=World.TRANSIT
	if not check(Harbor.REGION==PLACE and transit.points("beimen").get("bus",{}).get("cell",Vector2i.ZERO)==BUS and PLACE in transit.points("beimen").bus.links,"Contract: Beimen bus (48,25) links to dongshi"):return
	if not check(transit.point_at(PLACE,Harbor.STATION)!="" and "beimen" in transit.points(PLACE)[transit.point_at(PLACE,Harbor.STATION)].links,"Contract: Dongshi station cell is a transit point linking beimen"):return
	if not check(not Harbor.blocked(Harbor.ARRIVAL) and path.begins_with("user://egg-network-"),"Harbor.ARRIVAL is walkable and the fixture save is the isolated temp path"):return
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	for token in [ALPHA_D,BETA_D,GAMMA_D]:fixture.add_player(token,"東石客")
	seed_salt_access(fixture,[ALPHA_D,BETA_D])
	for token in [ALPHA_D,BETA_D]:
		var person:Dictionary=fixture.state.players[token]
		person.region="beimen"
		for stop in ["tianwei","beimen"]:person.travel_book.visited[stop]=true
		person.x=float(BUS.x)+0.5
		person.y=float(BUS.y)+0.5
	fixture.state.regions.erase(PLACE) # older save: the migration must add the layer
	if not check(not fixture.state.regions.has(PLACE) and fixture.save(),"Save a picnic world without the dongshi layer: Alpha+Beta at Beimen, Gamma home"):return
	var port:=free_port()
	if not check(port>0,"Allocate a loopback port"):return
	var host:=make_session("DongshiHost","dongshi-host")
	if not check(host.host(port,"東石",path,ROOM,"127.0.0.1",true,"websocket")==OK and host.world.save_path==path,"Start the dedicated WS room on the temp save"):return
	if not check(layer_empty(host),"Migrated save gains a fresh, empty dongshi layer"):return
	var address:="ws://127.0.0.1:%d"%port
	var alpha:=make_session("Alpha",ALPHA_D)
	var beta:=make_session("Beta",BETA_D)
	var gamma:=make_session("Gamma",GAMMA_D)
	if not check(alpha.join(address,port,"東石客",ROOM)==OK and beta.join(address,port,"東石客",ROOM)==OK and gamma.join(address,port,"東石客",ROOM)==OK,"Join three isolated clients"):return
	if not check(await wait_for(func():return not alpha.own_id.is_empty() and not beta.own_id.is_empty() and not gamma.own_id.is_empty() and region_of(alpha)=="beimen" and region_of(beta)=="beimen" and region_of(gamma)=="home"),"Alpha+Beta enter Beimen, Gamma enters home"):return
	var players:Dictionary=host.world.state.players
	place(host,ALPHA_D,Vector2(BUS)+Vector2(0.5,0.5))
	place(host,BETA_D,Vector2(BUS)+Vector2(0.5,0.5))
	if not check(await wait_for(func():return others(alpha).size()==1 and others(beta).size()==1),"Alpha and Beta see each other in Beimen"):return
	if not check(others(gamma).is_empty(),"Gamma at home sees nobody from Beimen"):return
	var alpha_gear:=carried(host,ALPHA_D)
	var beta_gear:=carried(host,BETA_D)
	var beimen_layer:=layer_json(host,"beimen")
	# Refusals: unvisited shortcut from home, and a non-station cell.
	place(host,GAMMA_D,Vector2(transit.points("home").ferry.cell)+Vector2(0.5,0.5))
	var gamma_before:=journey_state(players[GAMMA_D])
	if not check((await hop(gamma,transit.points("home").ferry.cell,PLACE)).get("ok")==false and journey_state(players[GAMMA_D])==gamma_before,"Unvisited home -> dongshi is refused without changing Gamma"):return
	var alpha_before:=journey_state(players[ALPHA_D])
	if not check((await hop(alpha,BUS+Vector2i(6,0),PLACE)).get("ok")==false and journey_state(players[ALPHA_D])==alpha_before,"Transit from a non-station cell is refused"):return
	# Alpha rides the Beimen bus to the harbor.
	if not check((await hop(alpha,BUS,PLACE)).get("ok")==true and await wait_for(func():return region_of(alpha)==PLACE),"Alpha transits Beimen bus -> dongshi"):return
	var arrived:=spot(host,ALPHA_D)
	if not check(players[ALPHA_D].region==PLACE and not Harbor.blocked(arrived) and arrived.distance_to(Harbor.ARRIVAL)<=3.0,"Alpha arrives on safe ground beside Harbor.ARRIVAL"):return
	if not check(players[ALPHA_D].travel_book.visited.has(PLACE) and int(players[ALPHA_D].travel_epoch)==1 and carried(host,ALPHA_D)==alpha_gear,"Travel book stamps dongshi; epoch advanced once; bag unchanged"):return
	# Presence is scoped to the region.
	if not check(await wait_for(func():return others(alpha).is_empty() and others(beta).is_empty()),"Alpha alone in the harbor; Beta no longer sees Alpha in Beimen"):return
	if not check(region_of(beta)=="beimen" and int(players[BETA_D].travel_epoch)==0 and carried(host,BETA_D)==beta_gear and others(gamma).is_empty(),"Beta and Gamma are unaffected"):return
	# Beta follows and they meet in the harbor.
	if not check((await hop(beta,BUS,PLACE)).get("ok")==true and await wait_for(func():return region_of(beta)==PLACE),"Beta follows to dongshi"):return
	if not check(await wait_for(func():return others(beta).size()==1 and others(alpha).size()==1),"Alpha and Beta see each other in the harbor"):return
	if not check(others(gamma).is_empty() and not Harbor.blocked(spot(host,BETA_D)),"Gamma sees nobody; Beta stands on safe ground"):return
	# Only Beimen is linked from the harbor.
	place(host,ALPHA_D,Harbor.ARRIVAL)
	var harbor_before:=journey_state(players[ALPHA_D])
	if not check((await hop(alpha,Harbor.STATION,"ruifang")).get("ok")==false and (await hop(alpha,Harbor.STATION+Vector2i(0,4),"beimen")).get("ok")==false and journey_state(players[ALPHA_D])==harbor_before,"From dongshi an unvisited ruifang and a non-station cell are refused"):return
	# Return both ways: Alpha first, then Beta, and they meet again.
	if not check((await hop(alpha,Harbor.STATION,"beimen")).get("ok")==true and await wait_for(func():return region_of(alpha)=="beimen"),"Alpha returns dongshi -> beimen"):return
	if not check(spot(host,ALPHA_D).distance_to(transit.STATIONS.beimen.arrival)<=3.0 and int(players[ALPHA_D].travel_epoch)==2 and carried(host,ALPHA_D)==alpha_gear,"Alpha is back near the Beimen arrival, epoch 2, bag unchanged"):return
	if not check(await wait_for(func():return others(alpha).is_empty() and others(beta).is_empty()),"Alpha (Beimen) and Beta (harbor) no longer see each other"):return
	place(host,BETA_D,Harbor.ARRIVAL)
	if not check((await hop(beta,Harbor.STATION,"beimen")).get("ok")==true and await wait_for(func():return region_of(beta)=="beimen" and others(alpha).size()==1 and others(beta).size()==1),"Beta returns and the pair meets again in Beimen"):return
	# No pollution: visiting changed neither the harbor layer nor Beimen's.
	if not check(layer_empty(host) and layer_json(host,"beimen")==beimen_layer,"Round trips leave the dongshi layer empty and the Beimen layer untouched"):return
	# Save + reload keeps the layer and both travellers.
	if not check(host.world.save(),"Host saves"):return
	var saved:=World.new()
	if not check(saved.load_world(path) and saved.state.players.size()==3 and saved.state.regions.has(PLACE) and saved.state.players[ALPHA_D].region=="beimen" and saved.state.players[BETA_D].region=="beimen" and saved.state.players[GAMMA_D].region=="home","Reloaded save: dongshi layer present, Alpha+Beta Beimen, Gamma home"):return
	if not check(saved.state.players[ALPHA_D].travel_book.visited.has(PLACE) and transit.valid(saved.state.players[ALPHA_D].travel_book),"Reloaded travel book is valid and remembers dongshi"):return
	if not check(players.size()==3,"Still exactly three players on the host"):return
	for result_set in completions.values():
		for result in result_set.values():
			var text:=JSON.stringify(result)
			if not check(not text.contains(ALPHA_D) and not text.contains(BETA_D) and not text.contains(GAMMA_D),"Completion messages carry no raw token"):return
	finish(0)
