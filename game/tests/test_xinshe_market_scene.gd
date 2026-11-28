extends "res://tests/test_dongshi_harbor_scene.gd"

const Market := World.XINSHE_MARKET

func dd_ticket(origin: String, destination: String) -> void:
	super.dd_ticket(origin, destination)
	var layer := app.modal.find_child("TravelMapMarks", true, false) as Control
	if not dd_ok(layer != null, "The ticket shows the Taiwan map"):return
	var marks: Dictionary = layer.get_meta("travel_marks", {})
	if destination == Market.REGION:
		dd_ok(marks.get("selected_region") == Market.REGION and not marks.get("selected", {}).is_empty(), "New route points at Xinshe")
	if origin == Market.REGION:
		dd_ok(marks.get("current_region") == Market.REGION and not marks.get("current", {}).is_empty(), "Return ticket marks Xinshe as the current stop")

func stalls() -> bool:
	for site: String in Market.ORDER:
		if not await walk_to(Market.SITES[site]):return false
		await key(KEY_E)
		var note := app.modal.find_child("XinsheVisitNote", true, false) as Label if is_instance_valid(app.modal) else null
		var art := app.modal.find_child("XinsheVisitArt", true, false) as TextureRect if is_instance_valid(app.modal) else null
		if not dd_ok(note != null and art != null and art.texture != null, "E opens an illustrated note at " + site):return false
		await dd_page_fit(site)
		await capture("02-" + site)
		if site == "flowers":
			if not await dd_tap("XinsheMarketMap"):return false
			dd_ok(is_instance_valid(app.map_view) and app.map_view.visible, "The market note opens the local map")
			await capture("03-local-map")
		await dd_close()
	return true

func run() -> void:
	create_timer(100.0).timeout.connect(func(): check(false, "Xinshe scene watchdog"); finish())
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../work/verification-current/xinshe-market/gallery")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name() != "headless", "Native renderer"):
		finish()
		return
	path = OS.get_environment("TEMP").path_join("xinshe-market-%d.json" % OS.get_process_id())
	settings_file = path.get_basename() + ".cfg"
	app = preload("res://main.tscn").instantiate()
	app.village_art_preview = true
	app.settings_path = settings_file
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0, "山城旅人", path) == OK, "Start isolated island"):
		finish()
		return
	world = app.session.world
	player_id = app.session.profile.token
	world.state.picnic = true
	world.state.board = true
	world.state.chapter_one.shipped = true
	world.state.chapter_one.watered = true
	SaltFixture.seed_salt_access(world, [player_id])
	var person: Dictionary = world.state.players[player_id]
	person.region = "tianwei"
	person.x = Transit.STATIONS.tianwei.arrival.x
	person.y = Transit.STATIONS.tianwei.arrival.y
	world.state.time = 630.0
	world.switch_region("tianwei")
	app.playing = true
	app.menu.hide()
	app.hud.show()
	preload("res://scripts/wangan_opening_ui.gd").dismiss(app)
	refresh()
	await settle()
	await dd_clear_ribbon()
	var sizes := [Vector2i(1024, 640), Vector2i(1280, 800)]
	for index in sizes.size():
		var screen_size: Vector2i = sizes[index]
		root.size = screen_size
		size_tag = "%dx%d" % [screen_size.x, screen_size.y]
		app.sound.preferred_text_scale = 3 if index == 0 else 1
		app.view.reduced_motion = index == 0
		app._apply_font_scale_tree()
		await settle()
		if not await dd_ride(Market.REGION, "00-from-tianwei"):
			finish()
			return
		dd_ok(world.can_stand(Market.ARRIVAL) and not world.can_stand(Vector2(Market.SHED.position) + Vector2(0.5, 0.5)), "The arrival lane is clear and the shed has collision")
		await capture("01-arrival")
		if not await stalls():
			finish()
			return
		world.switch_region(Regions.HOME)
		var saved := World.new()
		dd_ok(world.save() and saved.load_world(path) and saved.player_region(player_id) == Market.REGION, "An existing character can reopen their save in Xinshe")
		if not await dd_ride("tianwei", "04-return-to-tianwei"):
			finish()
			return
	finish()

func finish() -> void:
	if not finished:print("XINSHE_MARKET_SCENE checks=%d failures=%d" % [checks, failures])
	super.finish()
