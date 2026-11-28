extends "res://tests/test_festival_calendar_scene.gd"
## Native (non-headless) flow for the 臺南・五條港小街 daily route, patterned after test_sanyi_workshop_scene.
## PRESET (disclosed): an isolated TEMP save with picnic/board done, chapter one shipped+watered and the
## player's own coast letter (SaltPan.route_open, the same per-player gate Madou itself uses); the player is
## written onto the Madou arrival with home/beimen/madou already in the travel book. No festival is active
## and fucheng_qixi_day.gd is not wired. From there every step is real: walk with World.move_player, E at
## the Madou stop, pick the route, depart, walk the alley, E at each anchor, M for the area map, save/reload
## from disk, E at the alley stop and ride back. Runs at 1024x640 (125% text) and 1280x800.

const Street = preload("res://scripts/fucheng_blessing_street.gd")
const Transit = World.TRANSIT
const Madou = preload("res://scripts/madou_orchard.gd")
const TaiwanMap = preload("res://scripts/taiwan_map.gd")
const Music = preload("res://scripts/scene_music.gd")
const CoastFixture = preload("res://tests/test_dongshi_harbor_session.gd")

func travel(destination:String, station:String) -> bool:
	var origin:=world.player_region(player_id)
	var cell:Vector2i=Transit.points(origin)[station].cell
	world.switch_region(origin)
	if not await walk_to(cell):return false
	await key(KEY_E)
	if not check(is_instance_valid(app.modal) and app.modal.has_meta("travel_body"),"E opens the real travel panel at "+origin):return false
	if not check(button("SelectRoute_"+destination)!=null,"The ticket lists "+destination+" from "+origin):return false
	if origin==Street.REGION:
		check(app.modal.find_child("TravelDestinations",true,false).get_child_count()==1,"The alley stop offers only the ride back to Madou")
	if not await press("SelectRoute_"+destination):return false
	if destination==Street.REGION:
		var map:TaiwanMap
		for candidate in app.modal.find_children("*","Control",true,false):
			if candidate is TaiwanMap:
				map=candidate
				break
		check(map!=null and not map.fucheng_marker().is_empty(),"The Taiwan map pins Fucheng")
		var ticket:=app.modal.find_child("TravelTicket",true,false) as Control
		var text:=""
		if ticket!=null:
			for label:Label in ticket.find_children("*","Label",true,false):text+=label.text
		check(text.contains(Transit.FUCHENG_MODE) and text.contains(Street.REGION_NAME),"The ticket names the Fucheng bus and the alley")
		await shot("00-ticket")
	if not await press("TravelDepart"):return false
	if not check(world.player_region(player_id)==destination and app.session.snapshot.region_id==destination,"Arrival is shown in "+destination):return false
	world.switch_region(destination)
	app._refresh_hud()
	await close_all()
	if app.hud.has_node("TravelArrival"):await key(KEY_ESCAPE)
	return true

func exercise_street() -> void:
	if not await travel(Street.REGION,"bus"):return
	var music:Music=app.sound.music
	check(ResourceLoader.exists("res://assets/music/fucheng.ogg"),"The alley has an imported soundtrack")
	check(music.scene_id==Street.REGION and music.current.playing,"The alley's own music plays after arrival")
	check(app.selected_label.text.contains("五條港"),"The arrival shows the alley's interaction hint ("+app.selected_label.text+")")
	check(app.objective.text.contains("紙藝攤") or not app.WanganUI.personal_step(app).is_empty(),"The tracker card points to the stalls unless onboarding owns it")
	check(world.state.players[player_id].travel_book.visited.has(Street.REGION),"Personal travel history remembers Fucheng")
	check(world.can_stand(Street.ARRIVAL),"Arrival is on the stone lane")
	check(not world.can_stand(Vector2(19.5,22.5)),"Red-brick shophouses are solid")
	check(not world.can_stand(Vector2(Street.SITES.stage)+Vector2(0.5,0.5)),"Visitors approach the stage without walking through it")
	check(not world.can_stand(Vector2(29.5,23.5)),"Street lamps are solid")
	check(not world.can_stand(Vector2(30.5,38.5)),"The old harbour channel is not walkable")
	check(world.can_stand(Vector2(30.5,22.5)),"The narrow brick alley between shops is open")
	check(not world.act(player_id,"fucheng-protect-"+size_tag,"hoe",Vector2i(20,29)).ok,"Visitors cannot till the alley")
	await shot("01-arrival")
	for site:String in Street.SITE_ORDER:
		world.switch_region(Street.REGION)
		if not await walk_to(Street.SITES[site]):return
		check(app.view.interaction_focus()==Street.POINT_PREFIX+site,"Named prompt matches "+site+" ("+app.view.interaction_focus()+")")
		await key(KEY_E)
		if not check(is_instance_valid(app.modal) and ctl("FuchengGuideHeading")!=null,"The visitor can read the card at "+site):return
		check(str(app.modal.get_meta("fucheng_site",""))==site,"The card belongs to "+site)
		check(root.get_visible_rect().encloses(app.modal.get_global_rect()),"Card fits the window")
		var scroll:=ctl("ModalScroll") as ScrollContainer
		var map_button:=button("FuchengAreaMap")
		if site=="guide":
			var illustration:=ctl("FuchengStreetIllustration") as TextureRect
			check(illustration!=null and illustration.texture!=null and illustration.is_visible_in_tree(),"The alley guide shows its illustration")
			check(scroll!=null and map_button!=null and not scroll.is_ancestor_of(map_button),"The guide map button stays outside the scroll")
		var directions:=ctl("FuchengGuideLine2") as Label
		check(scroll!=null and directions!=null and scroll.get_global_rect().grow(1.0).encloses(directions.get_global_rect()),"Directions are fully visible at "+site)
		await shot("02-"+site)
		if check(scroll!=null and map_button!=null,"Card has a scroll body and a map button at "+site):
			check(app.modal.get_global_rect().encloses(map_button.get_global_rect()),"Map button is reachable inside the card at "+site)
		if site=="guide":
			if not await press("FuchengAreaMap"):return
			check(is_instance_valid(app.map_view) and app.map_view.data.region_id==Street.REGION,"The guide opens the alley map")
			await shot("03-local-map")
		await close_all()
	# M opens the same local map from the alley.
	world.switch_region(Street.REGION)
	await key(KEY_M)
	check(is_instance_valid(app.map_view) and app.map_view.data.region_id==Street.REGION,"M opens the alley map")
	await shot("04-m-map")
	await close_all()
	# Save on disk while visiting, then read it back with a separate World.
	world.switch_region(World.REGIONS.HOME)
	if check(world.save(),"Save while in the alley "+world.save_error):
		var copy:=World.new()
		check(copy.load_world(path) and copy.player_region(player_id)==Street.REGION and copy.state.players[player_id].travel_book.visited.has(Street.REGION),"The save reloads in the alley")
	world.switch_region(Street.REGION)
	if not await travel(Madou.REGION,Street.STATION_ID):return
	check(world.player_region(player_id)==Madou.REGION,"The alley stop returns to Madou")
	await shot("05-back-in-madou")

func run() -> void:
	create_timer(120.0).timeout.connect(func():check(false,"Fucheng test watchdog");finish())
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../work/verification-current/fucheng-street/native")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native renderer"):finish();return
	path=OS.get_environment("TEMP").path_join("fucheng-route-%d.json"%OS.get_process_id())
	settings=path.get_basename()+".cfg"
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.board=true
	fixture.state.chapter_one.shipped=true
	fixture.state.chapter_one.watered=true
	fixture.state.time=32.0*1440+645
	if not check(fixture.save(),"Persist an isolated island"):finish();return
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	app.settings_path=settings
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"五條港旅人",path)==OK,"Start local game"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	CoastFixture.seed_salt_access(world,[player_id])
	check(preload("res://scripts/salt_pan.gd").route_open(world.state,player_id),"Fixture: the player's own coast letter (Madou's gate) is on")
	var person:Dictionary=world.state.players[player_id]
	for stop:String in ["home","beimen",Madou.REGION]:person.travel_book.visited[stop]=true
	person.region=Madou.REGION
	person.x=Madou.ARRIVAL.x
	person.y=Madou.ARRIVAL.y
	world.switch_region(Madou.REGION)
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
		await exercise_street()
	finish()

func finish() -> void:
	if finished:return
	finished=true
	if is_instance_valid(app):
		if world != null:
			world.switch_region(World.REGIONS.HOME)
		check(app.session.shutdown(),"Close and save the isolated island")
	for suffix:String in ["",".bak",".tmp",".bak.staged",".writer-lock"]:
		if not path.is_empty() and FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	if not settings.is_empty() and FileAccess.file_exists(settings):DirAccess.remove_absolute(settings)
	print("FUCHENG_STREET_SCENE checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))
