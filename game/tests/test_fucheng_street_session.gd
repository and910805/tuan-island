extends "res://tests/test_sanyi_workshop_session.gd"
## Headless: 臺南・五條港小街 daily route, hosted from an older-shaped save.
## 1. Pure contract: registration, listing gates (same per-player salt_open as Madou), no leaks, layout,
##    travel copy, Taiwan-map pin. No festival module is touched (fucheng_qixi_day.gd stays unwired).
## 2. Legacy save: a room written without the fucheng layer migrates on load; saves standing inside a
##    shophouse or the harbour channel are rejected.
## 3. Real loopback WebSocket host started on that legacy file, with two distinct progression records:
##    a neighbour without the coast letter cannot borrow the traveller's eligibility, the traveller rides
##    Madou -> Fucheng, reconnects there, the save keeps Fucheng, and the Fucheng stop only rides back to
##    Madou. Saves go to user:// and are removed.

const MADOU := "madou"
const FUCHENG := "fucheng"
const TRAVELER := "fucheng-street-traveler"
const NEIGHBOR := "fucheng-street-neighbor"
const CoastFixture := preload("res://tests/test_dongshi_harbor_session.gd")
const SaltPan := preload("res://scripts/salt_pan.gd")
const Street := preload("res://scripts/fucheng_blessing_street.gd")
const Regions := preload("res://scripts/regions.gd")
const Schema := preload("res://scripts/save_schema.gd")
const TravelUI := preload("res://scripts/travel_ui.gd")
const BANNED := ["班次","時刻","票價","航班","分鐘","小時","業者","直達","步行"]

func grant_coast_letter(fixture:World, actor:String) -> void:
	CoastFixture.seed_salt_access(fixture,[actor])

func has_region(options:Array,region:String) -> bool:
	return options.any(func(option):return option.region==region)

func reachable_from(start:Vector2i) -> Dictionary:
	var seen:={start:true}
	var queue:=[start]
	while not queue.is_empty():
		var cur:Vector2i=queue.pop_front()
		for d:Vector2i in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
			var nxt:Vector2i=cur+d
			if not seen.has(nxt) and not Street.blocked(nxt):
				seen[nxt]=true
				queue.append(nxt)
	return seen

func valid_save(state:Dictionary) -> bool:
	return Schema.validate(state,World.CROPS,World.BUILD,World.RECIPES,World.SIZE,World.TREE_TIME)

func finish(code:int) -> void:
	for index in range(sessions.size()-1,-1,-1):
		if not sessions[index].shutting_down:sessions[index].shutdown()
	for suffix:String in ["",".bak",".tmp",".bak.staged",".writer-lock"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("FUCHENG_STREET_SESSION checks=%d exit=%d" % [checks,code])
	quit(code)

## Pure model checks; any failure stops the run through check().
func contract() -> bool:
	var route=World.TRANSIT
	if not check(Street.REGION==FUCHENG and route.FUCHENG_REGION==FUCHENG and route.STATIONS.get(FUCHENG,{}).get("name","")==Street.REGION_NAME,"Region id fucheng and station name"):return false
	if not check(route.ROUTE.count(FUCHENG)==1 and Regions.ALL.count(FUCHENG)==1,"ROUTE and Regions.ALL list fucheng once"):return false
	if not check(route.CONNECTIONS[FUCHENG]==[MADOU] and route.CONNECTIONS[MADOU]==["beimen",FUCHENG],"Fucheng connects only to Madou; Madou keeps Beimen first"):return false
	var stop:Dictionary=route.points(FUCHENG)[Street.STATION_ID]
	if not check(stop.cell==Street.STATION and stop.links==[MADOU] and stop.mode==route.FUCHENG_MODE,"The Fucheng stop links only Madou"):return false
	if not check(route.points(MADOU).bus.links==["beimen",FUCHENG],"The Madou stop lists Beimen and Fucheng"):return false
	if not check(Regions.exit_cell(FUCHENG)==Street.STATION and Regions.spawn(FUCHENG)==Street.ARRIVAL and Regions.label(FUCHENG)==Street.REGION_NAME,"Exit, spawn and label follow the station"):return false
	if not check(route.intermediate(MADOU,FUCHENG).is_empty(),"Madou -> Fucheng is a direct leg"):return false
	var book:={"visited":{"home":true,"beimen":true,MADOU:true},"legacy_pass":false}
	var open:Array=route.options(MADOU,book,true,"bus",true,true,true)
	if not check(has_region(open,FUCHENG) and has_region(open,"beimen"),"Madou lists Fucheng beside Beimen once the coast letter is open"):return false
	for option in open:
		if option.region==FUCHENG and not check(option.direct and option.mode==route.FUCHENG_MODE and option.arrival==Street.ARRIVAL and option.via.is_empty(),"Fucheng option mode and arrival"):return false
	if not check(not has_region(route.options(MADOU,book,true,"bus",true,true,false),FUCHENG),"Hidden from Madou without the coast letter"):return false
	if not check(route.options(MADOU,book,false,"bus",true,true,true).is_empty(),"Nothing before the picnic"):return false
	var back:Array=route.options(FUCHENG,book,true,Street.STATION_ID,false,false,false,false,false)
	if not check(back.size()==1 and back[0].region==MADOU and back[0].mode==route.FUCHENG_MODE,"The return needs no letter and only reaches Madou"):return false
	var all_open:Array=route.options(FUCHENG,{"visited":{"home":true,"beimen":true,"yingge":true,MADOU:true,FUCHENG:true}},true,Street.STATION_ID,true,true,true,true,true)
	if not check(all_open.size()==1 and all_open[0].region==MADOU,"With every unlock the Fucheng stop still only rides to Madou"):return false
	var leaks:=0
	for station:String in route.ROUTE:
		if station in [MADOU,FUCHENG]:continue
		for id in route.points(station):
			if has_region(route.options(station,{"visited":{"home":true,"beimen":true,MADOU:true,FUCHENG:true}},true,id,true,true,true,true,true),FUCHENG):leaks+=1
	if not check(leaks==0,"No other station lists Fucheng (leaks=%d)"%leaks):return false
	# Layout and collision.
	var arrival_cell:=Vector2i(Street.ARRIVAL.floor())
	if not check(Regions.land(Street.STATION,FUCHENG) and Regions.land(arrival_cell,FUCHENG) and arrival_cell.distance_squared_to(Street.STATION)==1,"Station and arrival on land, one tile apart"):return false
	if not check(not Regions.water(Vector2i(20,29),FUCHENG) and Regions.protected(Vector2i(20,29),FUCHENG) and Regions.resource(Vector2i(20,29),FUCHENG)=="","Alley is dry, protected, resource free"):return false
	if not check(not Regions.land(Vector2i(20,38),FUCHENG) and not Regions.water(Vector2i(20,38),FUCHENG),"The old harbour channel is solid scenery, not a fishing spot"):return false
	for building:Rect2i in Street.BUILDINGS:
		var solid:=true
		for y in range(building.position.y,building.end.y):
			for x in range(building.position.x,building.end.x):
				solid=solid and Street.blocked(Vector2i(x,y)) and not Regions.land(Vector2i(x,y),FUCHENG)
		if not check(solid,"Shophouse %s is solid"%str(building)):return false
	for cell:Vector2i in Street.PROPS:
		if not check(Street.tile(cell)=="grass" and Street.blocked(cell),"Prop %s is solid and off the paving"%str(cell)):return false
	var lane_open:=true
	for x in range(Street.LANE.position.x,Street.LANE.end.x):
		for y in range(Street.LANE.position.y,Street.LANE.end.y):
			lane_open=lane_open and not Street.blocked(Vector2i(x,y))
	if not check(lane_open,"The stone lane is open end to end"):return false
	var seen:=reachable_from(arrival_cell)
	if not check(seen.has(Street.STATION),"The paved route reaches the return stop"):return false
	for site:String in Street.SITE_ORDER:
		var spot:=Street.approach(site)
		if not check(Street.blocked(Street.SITES[site]) and Street.paved(Street.SITES[site]) and Street.paved(spot),"Anchor %s is solid on paving with a paved approach"%site):return false
		if not check(seen.has(spot) and (Vector2(spot)+Vector2(0.5,0.5)).distance_to(Vector2(Street.SITES[site])+Vector2(0.5,0.5))<=Street.REACH,"The lane reaches %s"%site):return false
		if not check(Vector2(Street.SITES[site]).distance_to(Vector2(Street.STATION))>3.2+Street.REACH,"%s prompt never competes with the bus stop"%site):return false
		for other:String in Street.SITE_ORDER:
			if site<other and not check(Vector2(Street.SITES[site]).distance_to(Vector2(Street.SITES[other]))>2.0*Street.REACH,"%s and %s prompts never overlap"%[site,other]):return false
	if not check(Street.points(Vector2(Street.SITES.paper)+Vector2(0.5,1.5)).keys()==[Street.POINT_PREFIX+"paper"],"Standing at the paper stall focuses only that stall"):return false
	# Art contract (shipped rasters, original code-drawn details).
	var art=preload("res://scripts/fucheng_blessing_street_art.gd")
	if not check(ResourceLoader.exists(art.TERRAIN_PATH) and ResourceLoader.exists(art.PROPS_PATH) and ResourceLoader.exists(art.BUILDINGS_PATH) and ResourceLoader.exists(art.TABLE_PATH),"Street art reuses shipped rasters"):return false
	if not check(art.BUILDING_KINDS.size()==Street.BUILDINGS.size() and art.tile_color("lane")!=art.tile_color("brick") and art.tile_color("brick")!=art.tile_color("building"),"Every footprint has a sprite; map colours separate lane, brick and buildings"):return false
	# Travel copy.
	for key:String in [FUCHENG,"madou>fucheng","fucheng>madou"]:
		var text:=str(TravelUI.NOTES.get(key,TravelUI.ROUTE_NOTES.get(key,"")))
		if not check(not text.is_empty(),"Travel note "+key):return false
		for word:String in BANNED:
			if not check(not text.contains(word),"No 「%s」 in %s"%[word,key]):return false
	if not check(TravelUI.note(MADOU,FUCHENG,route.FUCHENG_MODE).contains("縮短") and TravelUI.note("beimen",MADOU)==TravelUI.ROUTE_NOTES["beimen>madou"],"Outbound ticket says shortened; Madou's own notes unchanged"):return false
	if not check(TravelUI.arrival_art(route.FUCHENG_MODE)==preload("res://scripts/transit_art.gd").icon("bus"),"Bus art on the ticket"):return false
	# Taiwan map pin.
	var map=preload("res://scripts/taiwan_map.gd").new()
	root.add_child(map)
	map.set_meta("travel_book",{"visited":{"home":true,"beimen":true,"dongshi":true,"meinong":true,"donggang":true,MADOU:true,"qigu":true,FUCHENG:true}})
	map.set_meta("salt_open",true)
	var pinned:=true
	for here:String in [MADOU,FUCHENG,"beimen","home"]:
		map.set_meta("current_region",here)
		var marker:Dictionary=map.fucheng_marker()
		if not check(not marker.is_empty() and bool(marker.current)==(here==FUCHENG),"Fucheng pin shown from "+here):return false
		var rects:Dictionary=map.layout_rects()
		var tag:Rect2=rects.get(FUCHENG,Rect2())
		if not check(Rect2(Vector2.ZERO,map.custom_minimum_size).encloses(tag),"Fucheng label inside the map from "+here):return false
		for other:String in ["madou","meinong","qigu","beimen","donggang","home","home_caption","dongshi","中部花木","花東縱谷","legend"]:
			if rects.has(other) and not check(not tag.grow(1).intersects(rects[other]),"Fucheng label clears %s from %s %s vs %s"%[other,here,str(tag),str(rects[other])]):return false
		if not check(not rects["madou"].intersects(rects["fucheng_leader"]) and not rects["meinong"].intersects(rects["fucheng_leader"]),"Fucheng leader clears the Madou and Meinong labels from "+here):return false
		if not check(not rects["home_caption"].intersects(rects["fucheng_pin"]) and not rects["qigu_leader"].intersects(rects["fucheng_pin"]),"The geography pin clears the coast labels and leaders from "+here):return false
	map.set_meta("travel_book",{"visited":{"home":true}})
	map.set_meta("current_region","home")
	pinned=check(map.fucheng_marker().is_empty(),"Pin hidden before Madou")
	map.queue_free()
	return pinned

func run() -> void:
	path="user://fucheng-route-%d.json" % OS.get_process_id()
	if not contract():return
	var bus:Vector2i=World.TRANSIT.points(MADOU).bus.cell
	var return_stop:Vector2i=World.TRANSIT.STATIONS[FUCHENG].cell
	# ---- An older-shaped room: written without the fucheng layer ----
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.board=true
	fixture.state.chapter_one.shipped=true
	fixture.state.chapter_one.watered=true
	for actor:String in [TRAVELER,NEIGHBOR]:
		fixture.add_player(actor,"五條港旅客")
		var person:Dictionary=fixture.state.players[actor]
		person.region=MADOU
		person.travel_book.visited[MADOU]=true
		person.x=float(bus.x)+0.5
		person.y=float(bus.y)+0.5
	grant_coast_letter(fixture,TRAVELER)
	if not check(SaltPan.route_open(fixture.state,TRAVELER) and not SaltPan.route_open(fixture.state,NEIGHBOR),
			"Only the traveler has a coast letter in the isolated fixture"):return
	if not check(fixture.state.regions.get(FUCHENG)==Regions.fresh(),"A new world carries an empty fucheng layer"):return
	var legacy_state:Dictionary=fixture.state.duplicate(true)
	fixture.state.regions.erase(FUCHENG)
	if not check(fixture.save(),"Write a legacy room without the fucheng layer: "+fixture.save_error):return
	var on_disk:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not check(on_disk is Dictionary and on_disk.get("regions") is Dictionary and not on_disk.regions.has(FUCHENG),"The file on disk really lacks the fucheng layer"):return
	var migrated:=World.new()
	if not check(migrated.load_world(path) and migrated.state.regions.get(FUCHENG)==Regions.fresh() and migrated.player_region(TRAVELER)==MADOU,
			"The legacy room loads with a fresh fucheng layer and keeps everyone in Madou"):return
	legacy_state.regions.erase(FUCHENG)
	if not check(valid_save(legacy_state) and legacy_state.regions.get(FUCHENG)==Regions.fresh(),"Schema migration adds an untouched layer in memory"):return
	for bad_spot:Vector2 in [Vector2(19.5,22.5),Vector2(30.5,38.5)]:
		var bad:Dictionary=migrated.state.duplicate(true)
		bad.players[TRAVELER].region=FUCHENG
		bad.players[TRAVELER].travel_book.visited[FUCHENG]=true
		bad.players[TRAVELER].x=bad_spot.x
		bad.players[TRAVELER].y=bad_spot.y
		if not check(not valid_save(bad),"A save standing inside a shophouse or the channel is rejected at "+str(bad_spot)):return
	var good:Dictionary=migrated.state.duplicate(true)
	good.players[TRAVELER].region=FUCHENG
	good.players[TRAVELER].travel_book.visited[FUCHENG]=true
	good.players[TRAVELER].x=Street.ARRIVAL.x
	good.players[TRAVELER].y=Street.ARRIVAL.y
	if not check(valid_save(good),"A save standing on the stone lane validates"):return

	# ---- Host the legacy file over real loopback WebSocket ----
	var listener:=TCPServer.new()
	if not check(listener.listen(0,"127.0.0.1")==OK,"Allocate a loopback port"):return
	var port:=listener.get_local_port()
	listener.stop()
	var host:=make_session("Host","fucheng-route-host")
	if not check(host.host(port,"五條港試玩",path,ROOM,"127.0.0.1",true,"websocket")==OK,"Host a WebSocket room on the legacy save"):return
	if not check(host.world.state.regions.get(FUCHENG)==Regions.fresh(),"The hosted room gained the empty layer"):return
	var traveler:=await connect_visitor("Traveler",TRAVELER,port)
	if traveler==null:return
	var neighbor:=await connect_visitor("Neighbor",NEIGHBOR,port)
	if neighbor==null:return
	if not check(traveler.snapshot.region_id==MADOU and neighbor.snapshot.region_id==MADOU,"Both clients start in Madou"):return
	if not check((await ride(neighbor,bus,FUCHENG)).get("ok")==false and host.world.player_region(NEIGHBOR)==MADOU,
			"A second player cannot borrow the traveler's eligibility"):return
	if not check((await ride(traveler,bus+Vector2i.DOWN,FUCHENG)).get("ok")==false,"The host rejects boarding away from the bus point"):return
	if not check((await ride(traveler,bus,FUCHENG)).get("ok")==true,"A valid letter opens the Madou-to-Fucheng bus"):return
	if not check(await wait_for(func():return traveler.snapshot.region_id==FUCHENG and traveler.snapshot.get("players",{}).size()==1),
			"The Fucheng snapshot excludes the neighbor back in Madou"):return
	var arrived:Dictionary=host.world.state.players[TRAVELER]
	if not check(Vector2(arrived.x,arrived.y)==Street.ARRIVAL and arrived.travel_book.visited.get(FUCHENG,false)==true,"Lands on the alley arrival; the travel book remembers Fucheng"):return
	if not check(neighbor.snapshot.region_id==MADOU,"The neighbor stays in Madou"):return
	var loaded:=World.new()
	if not check(host.world.save() and loaded.load_world(path) and loaded.player_region(TRAVELER)==FUCHENG,
			"The traveler's new region survives a disk load"):return
	var alley:Dictionary=loaded.state.regions[FUCHENG]
	for layer:String in Regions.LAYERS:
		if layer.begins_with("next_"):continue
		if not check(alley[layer].is_empty(),"The public alley still has no player state in "+layer):return
	var peer_count:=host.peers.size()
	traveler.shutdown()
	if not check(await wait_for(func():return host.peers.size()<peer_count),"Register the traveler disconnect"):return
	traveler=await connect_visitor("TravelerAgain",TRAVELER,port)
	if traveler==null:return
	if not check(traveler.snapshot.region_id==FUCHENG,"Reconnect in Fucheng"):return
	if not check((await ride(traveler,return_stop,"beimen")).get("ok")==false and host.world.player_region(TRAVELER)==FUCHENG,"The Fucheng stop cannot skip to Beimen"):return
	if not check((await ride(traveler,return_stop,MADOU)).get("ok")==true,"Return from the Fucheng stop to Madou"):return
	if not check(await wait_for(func():return traveler.snapshot.region_id==MADOU and traveler.snapshot.get("players",{}).size()==2),
			"The two friends see each other again"):return
	var back:=World.new()
	var expected:=World.TRANSIT.arrival(FUCHENG,MADOU)
	if not check(host.world.save() and back.load_world(path) and back.player_region(TRAVELER)==MADOU and Vector2(back.state.players[TRAVELER].x,back.state.players[TRAVELER].y)==expected,
			"The return trip persisted at the Madou stop"):return
	finish(0)
