extends "res://tests/test_festival_calendar_scene.gd"

const Valley = World.CHISHANG
const Transit = World.TRANSIT
const TaiwanMap = preload("res://scripts/taiwan_map.gd")
const Music = preload("res://scripts/scene_music.gd")

func travel(destination:String, station:String) -> bool:
	var origin:=world.player_region(player_id)
	var cell:Vector2i=Transit.points(origin)[station].cell
	world.switch_region(origin)
	if not await walk_to(cell):return false
	await key(KEY_E)
	if not check(is_instance_valid(app.modal) and app.modal.has_meta("travel_body"),"E opens the real travel panel at "+origin):return false
	if not await press("SelectRoute_"+destination):return false
	if destination==Valley.REGION:
		var map:TaiwanMap
		for candidate in app.modal.find_children("*","Control",true,false):
			if candidate is TaiwanMap:
				map=candidate
				break
		check(map!=null and not map.chishang_marker().is_empty(),"The Taiwan map labels Chishang")
		await shot("00-ticket")
	if not await press("TravelDepart"):return false
	if not check(world.player_region(player_id)==destination and app.session.snapshot.region_id==destination,"Arrival is shown in "+destination):return false
	world.switch_region(destination)
	await close_all()
	if app.hud.has_node("TravelArrival"):await key(KEY_ESCAPE)
	return true

func exercise_valley() -> void:
	if not await travel("toucheng","ferry"):return
	var approach:=app.TravelUI.route_toward(app.session.snapshot,app.session.own_id,Valley.REGION) as Dictionary
	if not check(approach.get("station")=="rail" and approach.get("selection")==Valley.REGION,"Toucheng rail is the onward connection"):return
	if not await travel(Valley.REGION,"rail"):return
	var music:Music=app.sound.music
	check(music.scene_id==Valley.REGION and music.current.playing,"Chishang's own music plays after arrival")
	check(world.state.players[player_id].travel_book.visited.has(Valley.REGION),"Personal travel history remembers Chishang")
	check(world.can_stand(Valley.ARRIVAL),"Arrival is on the walkable field road")
	check(not world.can_stand(Vector2(40.5,20.5)) and world.can_stand(Vector2(40.5,29.5)),"Water channel and bridge collision match the map")
	check(not world.can_stand(Vector2(16.5,16.5)),"Working rice paddies preserve their edges")
	check(not world.can_stand(Vector2(Valley.SITES.table)+Vector2(0.5,0.5)),"Visitors approach the table without walking through it")
	check(not world.act(player_id,"chishang-protect-"+size_tag,"hoe",Vector2i(20,29)).ok,"Visitors cannot till the public road")
	for site:String in Valley.SITES:
		world.switch_region(Valley.REGION)
		if not await walk_to(Valley.SITES[site]):return
		check(app.view.interaction_focus()==Valley.POINT_PREFIX+site,"Named prompt matches "+site)
		if site=="table":await shot("03-paddies")
		await key(KEY_E)
		if not check(is_instance_valid(app.modal) and ctl("ChishangGuideHeading")!=null,"The visitor can learn about "+site):return
		check(root.get_visible_rect().encloses(app.modal.get_global_rect()),"Guide fits the window")
		if site=="guide":
			await shot("01-guide")
			var scroll:=ctl("ModalScroll") as ScrollContainer
			var map_button:=button("ChishangAreaMap")
			check(scroll!=null and map_button!=null and scroll.get_global_rect().grow(1).encloses(map_button.get_global_rect()),"Map button is readable without scrolling")
			if not await press("ChishangAreaMap"):return
			check(is_instance_valid(app.map_view) and app.map_view.data.region_id==Valley.REGION,"The panel opens the Chishang area map")
			await shot("02-local-map")
		await close_all()
	world.switch_region(Valley.REGION)
	if not await walk_to(Vector2i(41,29)):return
	await shot("04-bridge")
	if not await travel("toucheng",Transit.CHISHANG_STATION_ID):return
	await travel("home","street")

func run() -> void:
	create_timer(105.0).timeout.connect(func():check(false,"Chishang test watchdog");finish())
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../work/verification-current/chishang-valley/native")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native renderer"):finish();return
	path=OS.get_environment("TEMP").path_join("chishang-route-%d.json"%OS.get_process_id())
	settings=path.get_basename()+".cfg"
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.board=true
	fixture.state.time=32.0*1440+645
	if not check(fixture.save(),"Persist an isolated island with the transit prerequisite"):finish();return
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	app.settings_path=settings
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"池上旅人",path)==OK,"Start local game"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	app.playing=true
	refresh()
	await settle()
	if app.WanganUI.card_open(app):await key(KEY_E)
	for window:Vector2i in [Vector2i(1024,640),Vector2i(1280,800)]:
		root.size=window
		size_tag="%dx%d"%[root.size.x,root.size.y]
		app.sound.preferred_text_scale=3 if window.x==1024 else 1
		app._apply_font_scale_tree()
		await settle()
		await exercise_valley()
	finish()
