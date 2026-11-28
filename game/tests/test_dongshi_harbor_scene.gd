extends "res://tests/test_dadaocheng_street_scene.gd"
## Native Windows acceptance flow for the Dongshi harbor first stage (region "dongshi", 嘉義・東石漁港).
## Run (normal window, no --headless):
##   Godot.exe --path game --script res://tests/test_dongshi_harbor_scene.gd -- [--capture-dir=<dir>]
## Screenshots default to outputs/dongshi-harbor (prefixed 1024x640_ / 1280x800_).
## Reuses the dd_* UI helpers (tap, page fit, close, ribbon, prompt, push, ride) of the Dadaocheng scene test.
##
## PRESET (written into state, NOT played; disclosed): isolated host save in %TEMP%; picnic/board/chapter-one
##   flags set; the actor is written into region "beimen" on its arrival tile with travel_book.visited =
##   {home,tianwei,beimen}; world time is seeded to daylight AFTER the host starts (hosting reloads the save).
## REALLY EXERCISED (UI): Beimen bus gate -> real E key -> SelectRoute_dongshi -> TravelDepart; then the return
##   from the harbor station by the same real E path; World.move_player/BFS walking to every site (boat, shed,
##   racks), real E opening the site page, the M map key, screenshots at the boat dock and the work shed,
##   real movement colliding with the water.
## STATIC/LIVE: module constants and transit contract, pure geometry over the map, live can_stand grid with
##   reachability from the arrival.
## ASSUMPTIONS (dongshi_harbor.gd / transit not present when written): see test_dongshi_harbor_session.gd; the
##   site interaction focus is POINT_PREFIX+site (default "dongshi:"); a site page is any visible modal.
## Matrix: 1024x640 @125% text + reduced motion, 1280x800 regular.

const Harbor=preload("res://scripts/dongshi_harbor.gd")
const SaltFixture=preload("res://tests/test_dongshi_harbor_session.gd")
const DS_REGION:="dongshi"
const DS_NAME:="嘉義・東石漁港"
const DS_BOUNDS:=Rect2i(12,14,33,21)
const DS_DRY:=Rect2i(20,15,24,18)
const DS_PIER:=Rect2i(15,23,7,3)
const DS_STATION:=Vector2i(21,24)
const DS_ARRIVAL:=Vector2(22.5,24.5)
const DS_SITES:={"boat":Vector2i(17,24),"shed":Vector2i(30,23),"racks":Vector2i(35,22)}
const DS_BEIMEN_BUS:=Vector2i(48,25)
var settings_file:=""

func ds_prefix()->String:
	return Harbor.POINT_PREFIX

func ds_map()->Rect2i:
	var size:Vector2i=Transit.STATIONS.get(DS_REGION,{}).get("size",Vector2i(80,60))
	return Rect2i(Vector2i.ZERO,size)

func ds_gate()->String:
	return Transit.point_at(DS_REGION,DS_STATION)

# ------------------------------------------------------------------ static contract

func ds_geometry()->void:
	dd_ok(Harbor.REGION==DS_REGION and Harbor.NAME==DS_NAME,"Region id and name (%s / %s)"%[Harbor.REGION,Harbor.NAME])
	dd_ok(Harbor.BOUNDS==DS_BOUNDS and Harbor.DRY==DS_DRY and Harbor.PIER==DS_PIER,"Bounds, dry ground and pier rects match")
	dd_ok(Harbor.STATION==DS_STATION and Harbor.ARRIVAL==DS_ARRIVAL,"Station and arrival match")
	dd_ok(Harbor.SITES==DS_SITES,"Sites are boat, shed, racks (%s)"%str(Harbor.SITES))
	for site:String in DS_SITES:
		dd_ok(DS_BOUNDS.has_point(DS_SITES[site]),"Site %s lies inside the bounds"%site)
		var center:=dd_cell(DS_SITES[site])
		dd_ok(not Harbor.points(center).is_empty(),"Harbor.points offers something standing on site "+site)
		dd_ok(Regions.protected(DS_SITES[site],DS_REGION),"Building is not allowed on site "+site)
	dd_ok(Harbor.points(Vector2(12.5,14.5)).is_empty(),"Nothing is offered in the far water corner")
	dd_ok(Harbor.pier(DS_SITES.boat) and Harbor.pier(DS_STATION),"Boat site and station stand on the pier")
	dd_ok(not Harbor.blocked(DS_ARRIVAL) and Harbor.land(DS_ARRIVAL) and not Harbor.water(DS_ARRIVAL),"Arrival is dry and unblocked")
	dd_ok(Regions.protected(DS_STATION,DS_REGION),"Station is protected")
	dd_ok(DS_REGION in Regions.ALL,"REGIONS.ALL lists dongshi")
	dd_ok(Regions.exit_cell(DS_REGION)==DS_STATION and Regions.spawn(DS_REGION)==DS_ARRIVAL and Regions.label(DS_REGION)==DS_NAME,"Region exit, spawn and label")
	# transit: the existing Beimen bus connects both ways
	dd_ok(DS_REGION in Transit.ROUTE,"Transit.ROUTE lists dongshi")
	dd_ok(DS_REGION in Transit.CONNECTIONS.get("beimen",[]) and "beimen" in Transit.CONNECTIONS.get(DS_REGION,[]),"Beimen and Dongshi connect both ways")
	dd_ok(DS_REGION in Transit.points("beimen").get("bus",{}).get("links",[]),"Beimen bus links Dongshi")
	dd_ok(Vector2i(Transit.STATIONS.get(DS_REGION,{}).get("cell",Vector2i(-1,-1)))==DS_STATION,"Transit station cell is the harbor station")
	var gate:=ds_gate()
	dd_ok(not gate.is_empty() and "beimen" in Transit.points(DS_REGION).get(gate,{}).get("links",[]),"A transit point on the station links Beimen (%s)"%gate)
	dd_ok(Transit.arrival("beimen",DS_REGION).distance_to(dd_cell(DS_STATION))<=DD_REACH,"Arrival from Beimen is within boarding reach of the station")
	dd_ok(Transit.arrival(DS_REGION,"beimen").distance_to(dd_cell(DS_BEIMEN_BUS))<=DD_REACH,"Return arrival lands within reach of the Beimen bus stop")
	# pure geometry over the whole map
	var map:=ds_map()
	var land_outside:=0
	var both:=0
	var resources:=0
	for y in map.size.y:
		for x in map.size.x:
			var c:=Vector2i(x,y)
			if not DS_BOUNDS.has_point(c) and Harbor.land(c):land_outside+=1
			if Harbor.land(c) and Harbor.water(c) and not Harbor.pier(c):both+=1
			if not Regions.resource(c,DS_REGION).is_empty():resources+=1
	dd_ok(land_outside==0,"No land outside the bounds (%d)"%land_outside)
	dd_ok(both==0,"Land and water never overlap away from the pier (%d)"%both)
	dd_ok(resources==0,"The harbor has no gatherable resources (%d)"%resources)

# ------------------------------------------------------------------ live collision

func ds_collision_grid()->void:
	world.switch_region(DS_REGION)
	var map:=ds_map()
	var water_walk:=[]
	var outside_walk:=[]
	var standable:={}
	for y in map.size.y:
		for x in map.size.x:
			var c:=Vector2i(x,y)
			if not world.can_stand(dd_cell(c)):continue
			standable[c]=true
			if Harbor.water(c) and not Harbor.pier(c):water_walk.append(c)
			if not DS_BOUNDS.has_point(c):outside_walk.append(c)
	dd_ok(water_walk.is_empty(),"No open-water cell is walkable (%s)"%str(water_walk.slice(0,6)))
	dd_ok(outside_walk.is_empty(),"Nothing outside the bounds is walkable (%s)"%str(outside_walk.slice(0,6)))
	var pier_gaps:=[]
	for y in range(DS_PIER.position.y,DS_PIER.end.y):
		for x in range(DS_PIER.position.x,DS_PIER.end.x):
			var cell:=Vector2i(x,y)
			if cell not in Harbor.SOLID_PROPS and not standable.has(cell):pier_gaps.append(cell)
	dd_ok(pier_gaps.is_empty(),"The pier remains walkable around the posts and crates (%s)"%str(pier_gaps))
	var arrival_cell:=Vector2i(DS_ARRIVAL.floor())
	dd_ok(standable.has(arrival_cell) and not standable.has(DS_STATION),"Arrival is walkable beside the solid station sign")
	for cell:Vector2i in Harbor.SOLID_PROPS:
		dd_ok(not standable.has(cell),"Solid prop blocks walking at "+str(cell))
	dd_ok(not standable.has(Vector2i(35,21)),"The solid display rack blocks walking through it")
	for site:String in DS_SITES:dd_ok(standable.has(DS_SITES[site]),"Site %s cell is walkable"%site)
	var seen:={arrival_cell:true}
	var queue:Array[Vector2i]=[arrival_cell]
	var index:=0
	while index<queue.size():
		var at:=queue[index];index+=1
		for offset:Vector2i in OFFSETS:
			var next:=at+offset
			if standable.has(next) and not seen.has(next):
				seen[next]=true
				queue.append(next)
	var pockets:=standable.keys().filter(func(c):return not seen.has(c))
	dd_ok(pockets.is_empty() and standable.has(arrival_cell),"Every walkable cell is reachable from the arrival (%d stranded, e.g. %s)"%[pockets.size(),str(pockets.slice(0,6))])
	dd_home_view()

# ------------------------------------------------------------------ seed and flow

func ds_seed_beimen()->bool:
	if is_instance_valid(app.modal):app._close_modal()
	var person:Dictionary=world.state.players[player_id]
	person.region="beimen"
	for stop in ["home","tianwei","beimen"]:person.travel_book.visited[stop]=true
	var stand:Vector2=Transit.STATIONS.beimen.arrival
	person.x=stand.x
	person.y=stand.y
	world.state.time=maxf(630.0,float(world.state.time))
	world.switch_region("beimen")
	refresh()
	await settle()
	await dd_clear_ribbon()
	return dd_ok(app.session.snapshot.get("region_id","")=="beimen","The view shows Beimen after the seed")

func ds_arrival_checks(label:String)->void:
	var person:Dictionary=world.state.players[player_id]
	dd_ok(app.session.snapshot.get("region_id","")==DS_REGION,"Snapshot region is dongshi ("+label+")")
	dd_ok(person.get("travel_book",{}).get("visited",{}).get(DS_REGION,false)==true,"Travel book stamps dongshi ("+label+")")
	dd_ok(point().distance_to(DS_ARRIVAL)<=1.5,"Arrival lands by the station (%s, %s)"%[str(point()),label])
	dd_ok(Harbor.land(point()) and not Harbor.water(point()) and world.can_stand(point()),"Arrival is on dry walkable ground ("+label+")")
	dd_ok(app.sound.music.scene_id==DS_REGION,"The harbor plays its own soundtrack")
	dd_ok(not app.objective.visible,"The harbor note opens collapsed")

func dd_ticket(origin:String,destination:String)->void:
	super.dd_ticket(origin,destination)
	var layer:=app.modal.find_child("TravelMapMarks",true,false) as Control
	if not dd_ok(layer!=null,"Ticket draws its route on the Taiwan map"):return
	var marks:Dictionary=layer.get_meta("travel_marks",{})
	if destination==DS_REGION:
		dd_ok(marks.get("selected_region")==DS_REGION and not marks.get("selected",{}).is_empty(),"The map points to Dongshi")
	if origin==DS_REGION:
		dd_ok(marks.get("current_region")==DS_REGION and not marks.get("current",{}).is_empty(),"The map shows Dongshi as the current port")

func ds_contact(site:String,index:int,shot:String)->bool:
	var cell:Vector2i=DS_SITES[site]
	if not await walk_to(cell):return false
	var want:String=ds_prefix()+site
	var focus:String=app.view.interaction_focus()
	dd_center_on(cell)
	if dd_ok(focus==want,"Interaction focus at %s is %s (got '%s')"%[site,want,focus]):
		await dd_prompt_drawn(want)
	if site in ["boat","shed"]:
		await capture("%02d-%s-scene"%[index,shot])
	await key(KEY_E)
	if not dd_ok(is_instance_valid(app.modal) and app.modal.visible,"E opens the page for "+site):return false
	var note:=app.modal.find_child("DongshiHarborNote",true,false) as Label
	dd_ok(note!=null and note.text==Harbor.CASE[site].text,"The page describes the selected site")
	var map_link:=button("DongshiHarborMap")
	dd_ok(map_link!=null and app.modal.get_global_rect().encloses(map_link.get_global_rect()),"The map action fits without scrolling")
	await dd_page_fit("page "+site)
	await capture("%02d-%s"%[index,shot])
	await dd_close()
	return true

func ds_flow()->void:
	dd_mode=size_tag+(" reduced" if app.view.reduced_motion else " regular")
	if not await ds_seed_beimen():return
	# Beimen -> Dongshi by the real E key and ticket.
	if not await dd_ride(DS_REGION,"01-beimen"):return
	ds_arrival_checks("first arrival")
	await capture("02-arrival")
	if root.size.x>=1280 and await walk_to(Vector2i(25,24)):
		await capture("02-harbor")
	await key(KEY_M)
	if dd_ok(is_instance_valid(app.map_view) and app.map_view.is_visible_in_tree(),"M opens the map in Dongshi"):
		await capture("03-region-map")
	await dd_close()
	# Sites: the boat dock and the work shed are the documented screenshots.
	var shots:={"boat":"dock","shed":"work-shed","racks":"racks"}
	var order:=["boat","shed","racks"]
	for index in order.size():
		if not await ds_contact(order[index],4+index,shots[order[index]]):return
	# Normal movement into water stops at the pier edge.
	if await walk_to(Vector2i(DS_PIER.position.x,24)):
		var at:=await dd_push(Vector2.LEFT,1.0)
		dd_ok(floori(at.x)>=DS_PIER.position.x and world.player_region(player_id)==DS_REGION,"Walking west off the pier stops at the water (%s)"%str(at))
	if await walk_to(Vector2i(DS_SITES.boat.x,DS_PIER.position.y)):
		var at:=await dd_push(Vector2.UP,1.0)
		dd_ok(floori(at.y)>=DS_PIER.position.y,"Walking north off the pier stops at the water (%s)"%str(at))
	if await walk_to(Vector2i(DS_SITES.boat.x,DS_PIER.end.y-1)):
		var at:=await dd_push(Vector2.DOWN,1.0)
		dd_ok(floori(at.y)<=DS_PIER.end.y-1,"Walking south off the pier stops at the water (%s)"%str(at))
	# Back to Beimen from the harbor station with the real E key.
	if not await dd_ride("beimen","08-harbor-gate"):return
	dd_ok(point().distance_to(dd_cell(DS_BEIMEN_BUS))<=DD_REACH,"Back at Beimen within reach of the bus stop")
	dd_ok(app.session.snapshot.get("region_id","")=="beimen","Return trip lands in Beimen")
	world.switch_region(Regions.HOME)
	if dd_ok(world.save(),"The return trip can be saved in Beimen"):
		var reloaded:=World.new()
		dd_ok(reloaded.load_world(path) and reloaded.player_region(player_id)=="beimen"
			and reloaded.state.players[player_id].travel_book.visited.has(DS_REGION),"The save reloads in Beimen and remembers the harbor")

func run()->void:
	create_timer(300.0).timeout.connect(func():check(false,"Dongshi harbor native watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../outputs/dongshi-harbor")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native renderer"):finish();return
	dd_mode="static"
	ds_geometry()
	# Temp settings and save: nothing of the player's profile is read or written.
	path=OS.get_environment("TEMP").path_join("dongshi-harbor-native-%d.json"%OS.get_process_id())
	settings_file=path.get_basename()+".cfg"
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	app.settings_path=settings_file
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"東石試走",path)==OK,"Start isolated Windows game"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	world.state.picnic=true
	world.state.board=true
	world.state.chapter_one.shipped=true
	world.state.chapter_one.watered=true
	SaltFixture.seed_salt_access(world,[player_id])
	world.state.time=630.0 # seeded after host so the loaded save cannot overwrite it
	app.playing=true
	app.menu.hide()
	app.hud.show()
	preload("res://scripts/wangan_opening_ui.gd").dismiss(app)
	dd_mode="live grid"
	ds_collision_grid()
	for extent:Vector2i in [Vector2i(1024,640),Vector2i(1280,800)]:
		root.size=extent
		size_tag="%dx%d"%[extent.x,extent.y]
		app.sound.preferred_text_scale=3 if extent.x==1024 else 1 # index 3 = 125%
		app._apply_font_scale_tree()
		app.view.reduced_motion=extent.x==1024
		await ds_flow()
		if is_instance_valid(app.modal):await key(KEY_ESCAPE)
	finish()

func finish()->void:
	if finished:return
	finished=true
	if world!=null:world.switch_region(Regions.HOME)
	if is_instance_valid(app):app.session.shutdown()
	for suffix:String in ["",".bak",".bak.staged",".writer-lock"]:
		if not path.is_empty() and FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	for file:String in [settings_file,settings_file.get_basename()+"-festival-notices.cfg"]:
		if not settings_file.is_empty() and FileAccess.file_exists(file):DirAccess.remove_absolute(file)
	print("DONGSHI_HARBOR_SCENE checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))
