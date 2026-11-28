extends "res://tests/test_spring_garden_scene.gd"
## Native Windows acceptance flow for the Dadaocheng street (World.DADAOCHENG_STREET, region "dadaocheng").
## Scope: first daily exploration and transport only (the New Year event is a later chapter).
## Run (normal window, no --headless):
##   Godot.exe --path game --script res://tests/test_dadaocheng_street_scene.gd -- [--capture-dir=<dir>]
## Screenshots default to outputs/dadaocheng-street (prefixed 1024x640_ / 1280x800_).
##
## PRESET (written into state, NOT played; disclosed):
##   * isolated host save in %TEMP%; picnic/board/chapter-one flags set so transit is open;
##   * actor placed at the home ferry landing, then carried home -> Toucheng -> Ruifang by World.act("transit")
##     (the real server rule, same as test_inn_footbath.gd), walking Toucheng street -> rail with World.move_player.
## REALLY EXERCISED (UI): Ruifang rail gate -> Dadaocheng -> Ruifang -> Dadaocheng -> (combined route) home,
##   all through the real E key, SelectRoute_<id> and TravelDepart; World.move_player BFS walking to every site
##   (dock, tea, goods, cloth), the real E key opening DadaochengStreetNote, DadaochengStreetMap, the M map key.
## STATIC/LIVE CHECKS: module constants (bounds, station, sites), river/pier/lane/shop-base collision with
##   world.can_stand, every walkable cell reachable from the arrival, collision against the river, shop bases and
##   the east edge using real movement, an older save without the region loading with a fresh empty layer.
## The imported street facade and cargo sprite are required by the outdoor scene.
## Matrix: 1024x640 @125% text + reduced motion, 1280x800 regular.
## Helper names all start with dd_ so they never shadow test_spring_garden_scene.gd members.

const Street=World.DADAOCHENG_STREET
const Transit=World.TRANSIT
const Regions=World.REGIONS
const DD_SITES:=["dock","tea","goods","cloth"]
const DD_BOUNDS:=Rect2i(13,14,32,20)
const DD_STATION:=Vector2i(19,26)
const DD_RAIL_MODE:="鐵路與市區轉乘"
const DD_REACH:=3.2
const DD_MAP:=Rect2i(0,0,80,60)
var dd_mode:=""
var dd_seq:=0
var dd_temp_dir:=""

func dd_ok(condition:bool,message:String)->bool:
	return check(condition,message+" ["+dd_mode+"]")

func dd_note(message:String)->void:
	print("NOTE dadaocheng %s: %s"%[dd_mode,message])

func capture(name:String)->void:
	if is_instance_valid(app) and is_instance_valid(app.toast):app.toast.hide()
	await super.capture(name)

func dd_center_on(cell:Vector2i)->void:
	app.view.camera=(Vector2(cell)+HALF)*32-Vector2(root.size)/(2.0*app.view.view_zoom())
	app.view.queue_redraw()

func dd_home_view()->void:
	world.switch_region(world.player_region(player_id))

func dd_cell(c:Vector2i)->Vector2:
	return Vector2(c)+HALF

# ------------------------------------------------------------------ static contract

func dd_geometry()->void:
	dd_ok(Street.REGION=="dadaocheng","Region id is dadaocheng (%s)"%Street.REGION)
	dd_ok(Street.BOUNDS==DD_BOUNDS,"Bounds are Rect2i(13,14,32,20) (%s)"%str(Street.BOUNDS))
	dd_ok(Street.STATION==DD_STATION,"Station cell is (19,26) (%s)"%str(Street.STATION))
	var keys:Array=Street.SITES.keys()
	keys.sort()
	var want:Array=DD_SITES.duplicate()
	want.sort()
	dd_ok(keys==want,"Sites are dock,tea,goods,cloth (%s)"%str(Street.SITES.keys()))
	for site:String in DD_SITES:
		var entry:Dictionary=Street.CASE.get(site,{})
		dd_ok(not str(entry.get("title","")).is_empty() and not str(entry.get("text","")).is_empty(),"Plaque title and text exist for "+site)
		dd_ok(DD_BOUNDS.has_point(Street.SITES.get(site,Vector2i(-1,-1))),"Site %s lies inside the bounds"%site)
	dd_ok(Street.pier(Street.SITES.dock),"The dock site stands on the pier")
	dd_ok(Street.REGION in Regions.ALL,"REGIONS.ALL lists dadaocheng (saves carry its layer)")
	dd_ok(Regions.exit_cell(Street.REGION)==DD_STATION,"Region exit cell is the station")
	dd_ok(Regions.spawn(Street.REGION)==Street.ARRIVAL,"Region spawn is the arrival")
	dd_ok(Regions.label(Street.REGION)==Street.NAME,"Region label is the street name (%s)"%Regions.label(Street.REGION))
	# transit contract
	dd_ok(Street.REGION in Transit.ROUTE,"Transit.ROUTE lists dadaocheng")
	dd_ok(Transit.CONNECTIONS.get(Street.REGION,[])==["ruifang"],"Dadaocheng connects only to Ruifang (%s)"%str(Transit.CONNECTIONS.get(Street.REGION,[])))
	dd_ok(Street.REGION in Transit.CONNECTIONS.get("ruifang",[]),"Ruifang connects back to Dadaocheng")
	dd_ok(Transit.STATIONS.has(Street.REGION) and Vector2i(Transit.STATIONS.get(Street.REGION,{}).get("cell",Vector2i(-1,-1)))==DD_STATION,"Transit station cell is (19,26)")
	var gate:=Transit.point_at(Street.REGION,DD_STATION)
	dd_ok(not gate.is_empty(),"A transit point sits on the station cell")
	dd_ok(Street.REGION in Transit.points("ruifang").get("rail",{}).get("links",[]),"Ruifang rail gate links Dadaocheng")
	dd_ok(Transit.arrival("ruifang",Street.REGION).distance_to(dd_cell(DD_STATION))<=DD_REACH,"Arrival from Ruifang is within boarding reach of the station")
	dd_ok(Transit.arrival(Street.REGION,"ruifang").distance_to(dd_cell(Transit.points("ruifang").rail.cell))<=DD_REACH,"Return arrival lands within reach of the Ruifang rail gate")
	dd_ok(Transit.options("ruifang",Transit.fresh(),false,"rail").is_empty(),"Before the picnic the Ruifang rail gate offers nothing")
	var book:={"visited":{"home":true,"toucheng":true,"ruifang":true},"legacy_pass":false}
	var outbound:=Transit.options("ruifang",book,true,"rail").filter(func(o):return o.region==Street.REGION)
	dd_ok(outbound.size()==1 and outbound[0].direct and str(outbound[0].mode)==DD_RAIL_MODE,"Ruifang rail offers Dadaocheng directly by %s (%s)"%[DD_RAIL_MODE,JSON.stringify(outbound)])
	if not gate.is_empty():
		var back_book:={"visited":{"home":true,"toucheng":true,"ruifang":true,Street.REGION:true},"legacy_pass":false}
		var back:=Transit.options(Street.REGION,back_book,true,gate)
		var to_ruifang:=back.filter(func(o):return o.region=="ruifang")
		dd_ok(to_ruifang.size()==1 and to_ruifang[0].direct,"Dadaocheng offers a direct return to Ruifang")
		var to_home:=back.filter(func(o):return o.region=="home")
		dd_ok(to_home.size()==1 and not to_home[0].direct and to_home[0].via==["ruifang","toucheng"],"Dadaocheng offers home as a combined route via Ruifang and Toucheng (%s)"%JSON.stringify(to_home))
	dd_ok(Transit.valid({"visited":{"home":true,Street.REGION:true},"legacy_pass":false}),"A travel book that visited Dadaocheng is valid")
	# pure geometry over the whole 80x60 map
	var land_outside:=0
	var both:=0
	var resources:=0
	for y in DD_MAP.size.y:
		for x in DD_MAP.size.x:
			var c:=Vector2i(x,y)
			if not DD_BOUNDS.has_point(c) and Street.land(c):land_outside+=1
			if Street.land(c) and Street.water(c):both+=1
			if not Regions.resource(c,Street.REGION).is_empty():resources+=1
	dd_ok(land_outside==0,"No land outside the bounds (%d)"%land_outside)
	dd_ok(both==0,"Land and river never overlap (%d mixed)"%both)
	dd_ok(resources==0,"The street has no gatherable resources (%d)"%resources)
	for x in range(DD_BOUNDS.position.x,Street.DRY.position.x):
		dd_ok(Street.water(Vector2i(x,20)),"River runs along the west at (%d,20)"%x)
	for c:Vector2i in [DD_STATION,Street.SITES.dock,Vector2i(30,23),Vector2i(30,27)]:
		dd_ok(Regions.protected(c,Street.REGION),"Building is not allowed on %s"%str(c))

# ------------------------------------------------------------------ live collision in the running world

func dd_collision_grid()->void:
	world.switch_region(Street.REGION)
	var water_walk:=[]
	var base_walk:=[]
	var outside_walk:=[]
	var standable:={}
	for y in DD_MAP.size.y:
		for x in DD_MAP.size.x:
			var c:=Vector2i(x,y)
			var stand:=world.can_stand(dd_cell(c))
			if stand:standable[c]=true
			if stand and Street.water(c):water_walk.append(c)
			if stand and not DD_BOUNDS.has_point(c):outside_walk.append(c)
			if stand:
				for base:Rect2i in Street.BASES:
					if base.has_point(c):base_walk.append(c)
	dd_ok(water_walk.is_empty(),"No river cell is walkable (%s)"%str(water_walk.slice(0,6)))
	dd_ok(base_walk.is_empty(),"No shop base cell is walkable (%s)"%str(base_walk.slice(0,6)))
	dd_ok(outside_walk.is_empty(),"Nothing outside the bounds is walkable (%s)"%str(outside_walk.slice(0,6)))
	var lane_gaps:=[]
	for x in range(Street.DRY.position.x,Street.DRY.end.x):
		for y:int in [22,23,24,27]:
			if not standable.has(Vector2i(x,y)):lane_gaps.append(Vector2i(x,y))
	dd_ok(lane_gaps.is_empty(),"Pedestrian lane rows y22-24 and the packing row y27 are walkable end to end (%s)"%str(lane_gaps.slice(0,6)))
	var pier_gaps:=[]
	for y in range(Street.PIER.position.y,Street.PIER.end.y):
		for x in range(Street.PIER.position.x,Street.PIER.end.x):
			if not standable.has(Vector2i(x,y)):pier_gaps.append(Vector2i(x,y))
	dd_ok(pier_gaps.is_empty(),"The whole pier is walkable (%s)"%str(pier_gaps))
	var arrival_cell:=Vector2i(Street.ARRIVAL.floor())
	dd_ok(standable.has(arrival_cell),"Arrival cell is walkable")
	dd_ok(standable.has(DD_STATION),"Station cell can be approached on foot")
	for site:String in DD_SITES:dd_ok(standable.has(Street.SITES[site]),"Site %s cell is walkable"%site)
	# every walkable cell connects to the arrival: no pockets you can only reach by teleport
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
	dd_ok(pockets.is_empty() and standable.has(arrival_cell),"Every walkable street cell is reachable from the arrival (%d stranded, e.g. %s)"%[pockets.size(),str(pockets.slice(0,6))])
	dd_home_view()

# ------------------------------------------------------------------ older save gets the region lazily

func dd_write(file_path:String,data:Dictionary)->bool:
	var file:=FileAccess.open(file_path,FileAccess.WRITE)
	if file==null:return false
	file.store_string(JSON.stringify(data))
	file.close()
	return true

func dd_old_save()->void:
	dd_mode="old save"
	dd_temp_dir=OS.get_environment("TEMP").path_join("dadaocheng-old-save-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(dd_temp_dir)
	var source:=World.new()
	source.add_player("dd_legacy","舊存檔旅人")
	var legacy:Dictionary=source.state.duplicate(true)
	if not dd_ok(legacy.get("regions",{}).has(Street.REGION),"A brand-new world already carries the dadaocheng layer"):return
	var current_path:=dd_temp_dir.path_join("current.json")
	dd_ok(dd_write(current_path,legacy) and World.new().load_world(current_path),"A current save with the dadaocheng layer loads")
	legacy.regions.erase(Street.REGION)
	var old_path:=dd_temp_dir.path_join("before-dadaocheng.json")
	if not dd_ok(dd_write(old_path,legacy),"Write the older save"):return
	var loaded:=World.new()
	if not dd_ok(loaded.load_world(old_path),"An older save without the dadaocheng layer still loads (save_schema must add it lazily; error: %s)"%loaded.save_error):return
	var layer:Variant=loaded.state.get("regions",{}).get(Street.REGION)
	var empty:=layer is Dictionary
	if empty:
		for field:String in Regions.LAYERS:
			if field.begins_with("next_"):continue
			var value:Variant=(layer as Dictionary).get(field)
			empty=empty and value is Dictionary and (value as Dictionary).is_empty()
	dd_ok(empty,"The older save gains a fresh, empty dadaocheng layer")
	# the old traveller can ride there and back with the normal server rule
	var person:Dictionary=loaded.state.players.get("dd_legacy",{})
	if not dd_ok(not person.is_empty(),"The older save keeps its traveller"):return
	dd_ok(not person.get("travel_book",{}).get("visited",{}).has(Street.REGION),"The older travel book has not visited Dadaocheng")
	loaded.state.picnic=true
	loaded.add_player("dd_legacy","舊存檔旅人")
	person=loaded.state.players.dd_legacy
	person.region="ruifang"
	var rail:Vector2i=Transit.points("ruifang").rail.cell
	var stand:=Transit.STATIONS.ruifang.arrival as Vector2
	person.x=stand.x
	person.y=stand.y
	var there:=loaded.act("dd_legacy","dd-old-there","transit",rail,Street.REGION)
	dd_ok(there.ok and loaded.player_region("dd_legacy")==Street.REGION,"Older traveller rides Ruifang -> Dadaocheng (%s)"%str(there.get("message","")))
	dd_ok(person.travel_book.visited.get(Street.REGION,false)==true,"The visit is stamped in the older travel book")
	var back:=loaded.act("dd_legacy","dd-old-back","transit",DD_STATION,"ruifang")
	dd_ok(back.ok and loaded.player_region("dd_legacy")=="ruifang","Older traveller rides back to Ruifang (%s)"%str(back.get("message","")))

func dd_clean_temp()->void:
	if dd_temp_dir.is_empty() or not DirAccess.dir_exists_absolute(dd_temp_dir):return
	for file:String in DirAccess.get_files_at(dd_temp_dir):DirAccess.remove_absolute(dd_temp_dir.path_join(file))
	DirAccess.remove_absolute(dd_temp_dir)

# ------------------------------------------------------------------ optional local art / residents

func dd_artist_props()->void:
	dd_mode="art"
	for file:String in ["street-house.png","shop-crates.png"]:
		var texture:=load("res://assets/life-art/dadaocheng/"+file) as Texture2D
		dd_ok(texture!=null and texture.get_width()>0 and texture.get_height()>0,"Street prop loads: "+file)

# ------------------------------------------------------------------ UI helpers

func dd_tap(id:String)->bool:
	var control:=button(id)
	if not dd_ok(control!=null and control.is_visible_in_tree() and not control.disabled,"Visible, enabled control "+id):return false
	control.grab_focus()
	control.pressed.emit()
	await settle()
	refresh()
	await settle()
	return true

func dd_page_fit(label:String)->void:
	if not dd_ok(is_instance_valid(app.modal) and app.modal.visible,"Page is open ("+label+")"):return
	app._layout_preview()
	await settle()
	var modal:Control=app.modal
	dd_ok(root.get_visible_rect().encloses(modal.get_global_rect()),"Page fits the window ("+label+")")
	for node in modal.find_children("*","Label",true,false):
		var text:=node as Label
		if text.is_visible_in_tree():
			dd_ok(modal.get_global_rect().grow(0.5).encloses(text.get_global_rect()) and text.get_visible_line_count()>=text.get_line_count(),"Label whole inside the page: "+text.text.left(24)+" ("+label+")")
	for node in modal.find_children("*","Button",true,false):
		var control:=node as Button
		if control.is_visible_in_tree():
			dd_ok(modal.get_global_rect().grow(0.5).encloses(control.get_global_rect()),"Button whole inside the page: "+control.text+" ("+label+")")

func dd_close()->void:
	for attempt in 3:
		if not (is_instance_valid(app.modal) and app.modal.visible) and not (is_instance_valid(app.map_view) and app.map_view.is_visible_in_tree()):break
		await key(KEY_ESCAPE)
	dd_ok(not (is_instance_valid(app.modal) and app.modal.visible),"Escape closes the page")

func dd_clear_ribbon()->void:
	var me:String=app.session.own_id
	if app.view.goals.has(me):
		app.view.starts[me]=app.view.goals[me]
		app.view.display_positions[me]=app.view.goals[me]
	var ribbon:Node=app.hud.get_node_or_null("TravelArrival")
	if ribbon!=null:
		app.hud.remove_child(ribbon)
		ribbon.queue_free()
	app.toast.hide()
	await settle()

func dd_prompt_drawn(focus:String)->bool:
	app.toast.hide()
	await create_timer(0.15).timeout
	var scale:float=app.view.view_zoom()
	var screen_box:=Rect2(Vector2.ZERO,Vector2(root.size)/scale)
	for entry:Dictionary in app.view.world_label_placements(screen_box):
		if entry.id==focus:return dd_ok(screen_box.encloses(entry.rect),"Prompt for "+focus+" is inside the window")
	return dd_ok(false,"A visible interaction prompt is drawn for "+focus)

func dd_push(direction:Vector2,seconds:float)->Vector2:
	for step in int(seconds*60.0):world.move_player(player_id,direction,1.0/60.0)
	refresh()
	await settle()
	return point()

# ------------------------------------------------------------------ transit

func dd_act_transit(station:String,destination:String)->bool:
	var origin:=world.player_region(player_id)
	var cell:Vector2i=Transit.points(origin).get(station,{}).get("cell",Vector2i(-1,-1))
	dd_seq+=1
	var result:=world.act(player_id,"dd-seed-%d"%dd_seq,"transit",cell,destination)
	return dd_ok(result.ok and world.player_region(player_id)==destination,"Seed transfer %s -> %s (%s)"%[origin,destination,str(result.get("message",""))])

func dd_gate_toward(region:String,destination:String)->String:
	var fallback:=""
	for id:String in Transit.points(region):
		for option:Dictionary in Transit.route_options(world.state,player_id,id):
			if option.region!=destination:continue
			if option.direct:return id
			if fallback.is_empty():fallback=id
	return fallback

func dd_ticket(origin:String,destination:String)->void:
	var names:=[]
	var ticket:Node=app.modal.find_child("TravelTicket",true,false)
	if ticket!=null:
		for node in ticket.find_children("*","Label",true,false):names.append((node as Label).text)
	var title:=str(Transit.STATIONS.get(destination,{}).get("name",destination))
	dd_ok(names.has(title),"Ticket names %s (%s)"%[title,str(names)])
	var layer:Node=app.modal.find_child("TravelMapMarks",true,false)
	if dd_ok(layer!=null and layer.has_meta("travel_marks"),"Ticket map carries travel marks"):
		var marks:Dictionary=layer.get_meta("travel_marks")
		if destination==Street.REGION:
			dd_ok(str(marks.get("selected_region",""))==Street.REGION and not (marks.get("selected",{}) as Dictionary).is_empty(),"Ticket map has a Dadaocheng destination marker (selected=%s)"%str(marks.get("selected_region","")))
		if origin==Street.REGION:
			dd_ok(str(marks.get("current_region",""))==Street.REGION and not (marks.get("current",{}) as Dictionary).is_empty(),"Ticket map has a Dadaocheng current-place marker")
	var depart:=button("TravelDepart")
	dd_ok(depart!=null and depart.is_visible_in_tree() and not depart.disabled,"Depart is enabled at the gate")

func dd_ride(destination:String,shot:String)->bool:
	var before:=world.player_region(player_id)
	world.switch_region(before)
	var gate_id:=dd_gate_toward(before,destination)
	if not dd_ok(not gate_id.is_empty(),"A transit gate in %s offers %s"%[before,destination]):return false
	var gate:Vector2i=Transit.points(before)[gate_id].cell
	var reached:=false
	for offset:Vector2i in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN]:
		var stand:=gate+offset
		if not world.can_stand(dd_cell(stand)) or route_to(stand).is_empty():continue
		if not await walk_to(stand):return false
		if app.view.interaction_focus()=="transit:"+gate_id:
			reached=true
			break
	if not dd_ok(reached,"Walk to the %s transit prompt in %s (focus '%s')"%[gate_id,before,app.view.interaction_focus()]):return false
	await key(KEY_E)
	if not dd_ok(is_instance_valid(app.modal) and app.modal.visible and app.modal.has_meta("travel_body"),"E opens the travel ticket at "+gate_id):return false
	if not await dd_tap("SelectRoute_"+destination):return false
	dd_ticket(before,destination)
	await dd_page_fit("ticket %s->%s"%[before,destination])
	await capture(shot+"-ticket")
	if not await dd_tap("TravelDepart"):return false
	refresh()
	await settle()
	if not dd_ok(world.player_region(player_id)==destination,"Normal transit carries the actor %s -> %s (now %s)"%[before,destination,world.player_region(player_id)]):return false
	world.switch_region(destination)
	refresh()
	await settle()
	await dd_clear_ribbon()
	return true

# ------------------------------------------------------------------ seed and flow

func dd_seed_ruifang()->bool:
	if is_instance_valid(app.modal):app._close_modal()
	var person:Dictionary=world.state.players[player_id]
	person.region=Regions.HOME
	world.switch_region(Regions.HOME)
	var landing:Vector2=Transit.STATIONS.home.arrival
	person.x=landing.x
	person.y=landing.y
	if not dd_act_transit("ferry","toucheng"):return false
	world.switch_region("toucheng")
	refresh()
	await settle()
	if not await walk_to(Transit.points("toucheng").rail.cell):return false
	if not dd_act_transit("rail","ruifang"):return false
	world.switch_region("ruifang")
	refresh()
	await settle()
	await dd_clear_ribbon()
	return dd_ok(app.session.snapshot.get("region_id","")=="ruifang","The view shows Ruifang after the seeded approach")

func dd_arrival_checks(label:String)->void:
	var person:Dictionary=world.state.players[player_id]
	dd_ok(app.session.snapshot.get("region_id","")==Street.REGION,"Snapshot region is dadaocheng ("+label+")")
	dd_ok(person.get("travel_book",{}).get("visited",{}).get(Street.REGION,false)==true,"Travel book stamps Dadaocheng ("+label+")")
	dd_ok(point().distance_to(Street.ARRIVAL)<=1.5,"Arrival lands by the station (%s, %s)"%[str(point()),label])
	dd_ok(Street.land(point()) and not Street.water(point()) and world.can_stand(point()),"Arrival is on dry walkable ground ("+label+")")

func route_to(site:Vector2i)->Array[Vector2i]:
	world.switch_region(world.player_region(player_id))
	return super.route_to(site)

func dd_contact(site:String,index:int)->bool:
	var cell:Vector2i=Street.SITES[site]
	if not await walk_to(cell):return false
	var want:String=Street.POINT_PREFIX+site
	var focus:String=app.view.interaction_focus()
	dd_center_on(cell)
	if dd_ok(focus==want,"Interaction focus at %s is %s (got '%s'; world_view needs the street sites)"%[site,want,focus]):
		await dd_prompt_drawn(want)
	await key(KEY_E)
	if not dd_ok(is_instance_valid(app.modal) and app.modal.visible,"E opens the plaque for "+site):return false
	var note:=app.modal.find_child("DadaochengStreetNote",true,false) as Label
	dd_ok(note!=null and note.text==str(Street.CASE[site].text),"Plaque for %s shows its own text"%site)
	await dd_page_fit("plaque "+site)
	var scroll:=app.modal.find_child("ModalScroll",true,false) as ScrollContainer
	var map_button:=button("DadaochengStreetMap")
	dd_ok(scroll!=null and map_button!=null and scroll.get_global_rect().grow(1.0).encloses(map_button.get_global_rect()),"Street map button is completely visible without scrolling")
	await capture("%02d-plaque-%s"%[index,site])
	return true

func dd_flow()->void:
	dd_mode=size_tag+(" reduced" if app.view.reduced_motion else " regular")
	if not await dd_seed_ruifang():return
	# Ruifang -> Dadaocheng -> Ruifang -> Dadaocheng through the real ticket.
	if not await dd_ride(Street.REGION,"01-ruifang"):return
	dd_arrival_checks("first arrival")
	await capture("02-arrival")
	await key(KEY_M)
	if dd_ok(is_instance_valid(app.map_view) and app.map_view.is_visible_in_tree(),"M opens the map in Dadaocheng"):
		await capture("03-region-map")
	await dd_close()
	if not await dd_ride("ruifang","04-street-gate"):return
	dd_ok(point().distance_to(dd_cell(Transit.points("ruifang").rail.cell))<=DD_REACH,"Back at Ruifang within reach of the rail gate")
	if not await dd_ride(Street.REGION,"05-ruifang-again"):return
	dd_arrival_checks("second arrival")
	# Walk the street and read every plaque with the real E key.
	for index in DD_SITES.size():
		var site:String=DD_SITES[index]
		if not await dd_contact(site,6+index):return
		if site=="dock":
			if await dd_tap("DadaochengStreetMap"):
				if dd_ok(is_instance_valid(app.map_view) and app.map_view.is_visible_in_tree(),"The plaque map button opens the street map"):
					await capture("06b-street-map")
		await dd_close()
	# Between two shops nothing is in reach: E must not open a plaque.
	if await walk_to(Vector2i(28,23)):
		await key(KEY_E)
		var stray:bool=is_instance_valid(app.modal) and app.modal.visible and app.modal.find_child("DadaochengStreetNote",true,false)!=null
		dd_ok(not stray,"E between the tea and goods shops opens no plaque")
		await dd_close()
	# Real movement collides with the river, the shop bases and the east edge.
	if await walk_to(Vector2i(Street.PIER.position.x,26)):
		var at:=await dd_push(Vector2.LEFT,1.0)
		dd_ok(floori(at.x)>=Street.PIER.position.x and world.player_region(player_id)==Street.REGION,"Walking west off the pier stops at the river (%s)"%str(at))
	if await walk_to(Vector2i(25,22)):
		var at:=await dd_push(Vector2.UP,1.0)
		dd_ok(floori(at.y)>=22,"Walking north into the tea shop stops at its base (%s)"%str(at))
	if await walk_to(Vector2i(Street.DRY.end.x-1,23)):
		var at:=await dd_push(Vector2.RIGHT,1.0)
		dd_ok(floori(at.x)<=Street.DRY.end.x-1,"Walking east stops at the street edge (%s)"%str(at))
	# Rendered street: river, lane and shop facade are drawn differently.
	if await walk_to(Vector2i(20,23)):
		await dd_render_probe()
	if await walk_to(Vector2i(31,24)):
		world.state.time=630.0
		refresh()
		var zoom:float=app.view.zoom
		app.view.zoom=1.5
		dd_center_on(Vector2i(31,21))
		await capture("11b-three-shops")
		app.hud.hide()
		await RenderingServer.frame_post_draw
		dd_check_roofs()
		app.hud.show()
		app.view.zoom=zoom
	# Home by the combined route (via Ruifang and Toucheng).
	if not await dd_ride("home","12-street-home"):return
	dd_ok(app.session.snapshot.get("region_id","")==Regions.HOME,"Combined route returns the actor home")

func dd_check_roofs()->void:
	var frame:=root.get_texture().get_image()
	var zoom:float=app.view.view_zoom()
	for anchor:Vector2i in Street.ANCHORS:
		var base:Vector2=app.view.screen(Vector2(anchor))+Vector2(16,-92)
		var red:=0
		for dy:int in range(0,16,2):
			for dx:int in range(-32,33,4):
				var pixel:=Vector2i(((base+Vector2(dx,dy))*zoom).round())
				if not Rect2i(Vector2i.ZERO,frame.get_size()).has_point(pixel):continue
				var c:=frame.get_pixelv(pixel)
				if c.r>0.32 and c.r>c.g*1.22 and c.r>c.b*1.22:red+=1
		dd_ok(red>16,"A red-brick roof stays over its own footprint at %s (%d red samples)"%[str(anchor),red])

func dd_render_probe()->void:
	dd_center_on(Vector2i(20,23))
	app.toast.hide()
	app._layout_preview()
	await create_timer(0.24).timeout
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	var zoom:float=app.view.view_zoom()
	var colors:={}
	for entry:Array in [["river",Vector2i(16,22)],["lane",Vector2i(23,24)],["shop",Vector2i(24,20)]]:
		var at:=Vector2i(((app.view.screen(Vector2(entry[1]))+Vector2(16,16))*zoom).floor())
		if not dd_ok(Rect2i(Vector2i.ZERO,image.get_size()).has_point(at),"Probe %s is on screen (%s)"%[entry[0],str(at)]):return
		colors[entry[0]]=image.get_pixelv(at)
	var apart:=func(a:Color,b:Color)->bool:return absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b)>0.06
	dd_ok(apart.call(colors.river,colors.lane),"River and lane are drawn differently (%s / %s)"%[colors.river.to_html(),colors.lane.to_html()])
	dd_ok(apart.call(colors.lane,colors.shop),"Lane and shop facade are drawn differently (%s / %s)"%[colors.lane.to_html(),colors.shop.to_html()])
	await capture("11-street-overview")

func run()->void:
	create_timer(300.0).timeout.connect(func():check(false,"Dadaocheng street native watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../outputs/dadaocheng-street")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native renderer"):finish();return
	dd_mode="static"
	dd_geometry()
	dd_old_save()
	dd_artist_props()
	path=OS.get_environment("TEMP").path_join("dadaocheng-street-native-%d.json"%OS.get_process_id())
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"大稻埕試走",path)==OK,"Start isolated Windows game"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	world.state.picnic=true
	world.state.board=true
	world.state.chapter_one.shipped=true
	world.state.chapter_one.watered=true
	app.playing=true
	app.menu.hide()
	app.hud.show()
	preload("res://scripts/wangan_opening_ui.gd").dismiss(app)
	dd_mode="live grid"
	dd_collision_grid()
	for extent:Vector2i in [Vector2i(1024,640),Vector2i(1280,800)]:
		root.size=extent
		size_tag="%dx%d"%[extent.x,extent.y]
		app.sound.preferred_text_scale=3 if extent.x==1024 else 1 # index 3 = 125%
		app._apply_font_scale_tree()
		app.view.reduced_motion=extent.x==1024
		await dd_flow()
		if is_instance_valid(app.modal):await key(KEY_ESCAPE)
	finish()

func finish()->void:
	if finished:return
	finished=true
	if is_instance_valid(app):app.session.shutdown()
	for suffix:String in ["",".bak",".bak.staged",".writer-lock"]:
		if not path.is_empty() and FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	dd_clean_temp()
	print("DADAOCHENG_STREET_SCENE checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))
