extends "res://tests/test_spring_garden_scene.gd"

const Roads=World.ROAD_PROJECT

func road_view()->Dictionary:
	return app.session.snapshot.get(Roads.VIEW_KEY,{})

func open_project()->bool:
	if not await walk_to(Roads.STOPS.board.cell):return false
	await key(KEY_E)
	return await press("RoadProjectLink")

func buildable(p:Vector2i)->bool:
	return Rect2i(Vector2i.ZERO,World.SIZE).has_point(p) and world.is_land(p) and not world.protected(p) \
		and world.resource(p)=="" and not world.state.objects.has(World.key(p)) and world.can_stand(Vector2(p)+HALF)

func route_to_stop(previous:Array[Vector2i],stop:Vector2i)->Array[Vector2i]:
	var queue:Array[Vector2i]=previous.duplicate()
	var seen:Dictionary={}
	for p:Vector2i in queue:seen[p]=p
	var next_index:=0
	while next_index<queue.size():
		var current:=queue[next_index]
		next_index+=1
		var delta:=current-stop
		if absi(delta.x)+absi(delta.y)<=Roads.STATION_REACH:
			var leg:Array[Vector2i]=[]
			while current!=seen[current]:
				leg.push_front(current)
				current=seen[current]
			return leg
		for direction:Vector2i in OFFSETS:
			var next:=current+direction
			if seen.has(next) or not buildable(next):continue
			seen[next]=current
			queue.append(next)
	return []

func construct()->Vector2i:
	var tiles:Array[Vector2i]=[]
	var start:=Vector2i(-1,-1)
	for offset:Vector2i in [Vector2i(-3,0),Vector2i(0,2),Vector2i(-2,1),Vector2i(0,-3),Vector2i(-1,-2)]:
		var candidate:Vector2i=Roads.STOPS.board.cell+offset
		if buildable(candidate):
			start=candidate
			break
	if not check(buildable(start),"The board approach allows paving"):return Vector2i(-1,-1)
	tiles.append(start)
	for key:String in ["grove","dock","south"]:
		var leg:=route_to_stop(tiles,Roads.STOPS[key].cell)
		if not check(not leg.is_empty(),"Plan a continuous buildable road to "+key):return Vector2i(-1,-1)
		tiles.append_array(leg)
	var character:Dictionary=world.state.players[player_id]
	character.inventory.stone=tiles.size()*2
	character.inventory.clay=tiles.size()
	var id:=0
	for cell:Vector2i in tiles:
		id+=1
		character.x=cell.x+0.5
		character.y=cell.y+0.5
		var kind:="spring_pebble_path" if id%3==0 else "path"
		var receipt:=world.act(player_id,"road-native-%d"%id,"build",cell,kind)
		if not check(receipt.ok,"The normal build action lays road tile %s (%s)"%[str(cell),receipt.message]):return Vector2i(-1,-1)
	return tiles.back()

func exercise()->void:
	if not await open_project():return
	check(road_view().get("ready",true)==false and not button("RoadProjectMap").visible,"The early-game bulletin describes how to unlock the project")
	await key(KEY_ESCAPE)
	world.state.board=true
	world.state.picnic=true
	world.state.erase(World.STONE_WORKSHOP.PROJECT_KEY)
	refresh()
	await settle()
	if not await open_project():return
	check(road_view().get("ready",false) and road_view().connected.is_empty(),"A freshly unlocked map starts without an authored road")
	var map_control:=button("RoadProjectMap")
	var scroll:=app.modal.find_child("ModalScroll",true,false) as Control
	check(scroll.get_global_rect().encloses(map_control.get_global_rect()),"Project instructions and map fit at 125 percent")
	await capture("01-project")
	if not await press("RoadProjectMap"):return
	check(app.map_view.home_route==Roads.ROUTE_PREFIX+"grove" and not app.map_view.home_route_cells.is_empty(),"The map leads to the first unconnected stop")
	await capture("02-route")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	var last:=construct()
	if last.x<0:return
	refresh()
	await settle()
	var woven:=road_view()
	if not check(woven.get("complete",false) and woven.get(Roads.PLAQUES,{}).size()==4,"Four connected stops get four physical plaques"):return
	if not await open_project():return
	await capture("03-complete-project")
	await key(KEY_ESCAPE)
	root.size=Vector2i(1280,800)
	size_tag="1280x800"
	app.sound.preferred_text_scale=1
	app._apply_font_scale_tree()
	var plaque:=Vector2i.ZERO
	for key:String in woven[Roads.PLAQUES]:
		if woven[Roads.PLAQUES][key]=="south":plaque=World.cell(key)
	if not await walk_to(plaque+Vector2i.DOWN):return
	app.view.camera=(Vector2(plaque)+HALF)*32-Vector2(root.size)/(2.0*app.view.view_zoom())
	app.view.queue_redraw()
	app.toast.hide()
	await capture("04-road-plaque")
	if not await walk_to(last):return
	app._perform_build_action("remove",last)
	refresh()
	await settle()
	check(not road_view().get("complete",true) and road_view().get(Roads.PLAQUES,{}).is_empty(),"Breaking the last link immediately withdraws the completion plaques")

func run()->void:
	create_timer(120.0).timeout.connect(func():check(false,"Road project watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../outputs/road-project")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native renderer"):finish();return
	root.size=Vector2i(1024,640)
	size_tag="1024x640"
	path=OS.get_environment("TEMP").path_join("road-project-native-%d.json"%OS.get_process_id())
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"道路試玩",path)==OK,"Start an isolated world"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	world.state.time=720.0
	app.playing=true
	app.menu.hide()
	app.hud.show()
	app.WanganUI.dismiss(app)
	app.sound.preferred_text_scale=3
	app._apply_font_scale_tree()
	refresh()
	await settle()
	await exercise()
	finish()

func finish()->void:
	if finished:return
	finished=true
	if is_instance_valid(app):app.session.shutdown()
	for suffix:String in ["",".bak",".writer-lock"]:
		if not path.is_empty() and FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("ROAD_PROJECT_SCENE checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))
