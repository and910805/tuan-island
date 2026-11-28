extends "res://tests/test_dadaocheng_street_scene.gd"

const Pingxi := World.PINGXI_STREET
const Music := preload("res://scripts/scene_music.gd")
var settings_file := ""

func dd_ticket(origin: String, destination: String) -> void:
	super.dd_ticket(origin,destination)
	var layer := app.modal.find_child("TravelMapMarks", true, false) as Control
	if not dd_ok(layer != null, "The ticket shows the Taiwan map"):return
	var marks: Dictionary = layer.get_meta("travel_marks", {})
	if destination == Pingxi.REGION:
		dd_ok(marks.get("selected_region") == Pingxi.REGION and not marks.get("selected", {}).is_empty(), "The outgoing ticket points at Shifen")
	if origin == Pingxi.REGION:
		dd_ok(marks.get("current_region") == Pingxi.REGION and not marks.get("current", {}).is_empty(), "The return ticket marks Shifen as the current stop")

func visit_sites() -> bool:
	for site: String in Pingxi.ORDER:
		if not await walk_to(Pingxi.SITES[site]):return false
		if site == "paper":await capture("02-old-street")
		if site == "lookout":await capture("03-riverside")
		await key(KEY_E)
		var art := app.modal.find_child("PingxiSiteArt", true, false) as TextureRect if is_instance_valid(app.modal) else null
		var story := app.modal.find_child("PingxiSiteStory", true, false) as Label if is_instance_valid(app.modal) else null
		if not dd_ok(art != null and art.texture != null and story != null and not story.text.is_empty(), "E opens an illustrated note at " + site):return false
		await dd_page_fit(site)
		await capture("04-note-" + site)
		if site == "lookout":
			if not await dd_tap("PingxiMap"):return false
			if not dd_ok(is_instance_valid(app.map_view) and app.map_view.visible, "The note opens the local walking map"):return false
			await capture("05-local-map")
		await dd_close()
	return true

func run() -> void:
	create_timer(95.0).timeout.connect(func(): check(false,"Pingxi scene watchdog");finish())
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output = arg.trim_prefix("--capture-dir=")
	if output.is_empty():output = ProjectSettings.globalize_path("res://../work/verification-current/pingxi/gallery")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name() != "headless", "Native renderer"):
		finish()
		return
	path = OS.get_environment("TEMP").path_join("pingxi-street-%d.json" % OS.get_process_id())
	settings_file = path.get_basename() + ".cfg"
	app = preload("res://main.tscn").instantiate()
	app.village_art_preview = true
	app.settings_path = settings_file
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0, "十分旅人", path) == OK, "Start isolated island"):
		finish()
		return
	world = app.session.world
	player_id = app.session.profile.token
	world.state.picnic = true
	world.state.board = true
	world.state.chapter_one.shipped = true
	world.state.chapter_one.watered = true
	var person: Dictionary = world.state.players[player_id]
	person.region = "ruifang"
	person.x = Transit.STATIONS.ruifang.arrival.x
	person.y = Transit.STATIONS.ruifang.arrival.y
	world.state.time = 630.0
	world.switch_region("ruifang")
	app.playing = true
	app.menu.hide()
	app.hud.show()
	preload("res://scripts/wangan_opening_ui.gd").dismiss(app)
	refresh()
	await settle()
	await dd_clear_ribbon()
	var sizes := [Vector2i(1024, 640), Vector2i(1280, 800)]
	for i in sizes.size():
		var viewport_size: Vector2i = sizes[i]
		root.size = viewport_size
		size_tag = "%dx%d" % [viewport_size.x, viewport_size.y]
		app.sound.preferred_text_scale = 3 if i == 0 else 1
		app.view.reduced_motion = i == 0
		app._apply_font_scale_tree()
		await settle()
		if not await dd_ride(Pingxi.REGION, "00-from-ruifang"):
			finish()
			return
		dd_ok(world.can_stand(Pingxi.ARRIVAL) and not world.can_stand(Vector2(26.5,18.5)) and not world.can_stand(Vector2(56.5,25.5)), "Arrival is walkable and rail and river remain blocked")
		dd_ok(Music.track_for(Pingxi.REGION,630.0) == Pingxi.REGION and ResourceLoader.exists("res://assets/music/pingxi.ogg"), "Shifen has its own imported score")
		await capture("01-arrival")
		if not await walk_to(Vector2i(27,19)):
			finish()
			return
		await capture("01-rail-side")
		if not await visit_sites():
			finish()
			return
		world.switch_region(Regions.HOME)
		var saved := World.new()
		dd_ok(world.save() and saved.load_world(path) and saved.player_region(player_id) == Pingxi.REGION, "The island reopens with the traveler in Shifen")
		if not await dd_ride("ruifang", "06-return-to-ruifang"):
			finish()
			return
	finish()

func finish() -> void:
	if not finished and not settings_file.is_empty() and FileAccess.file_exists(settings_file):
		DirAccess.remove_absolute(settings_file)
	if not finished and is_instance_valid(world):world.switch_region(Regions.HOME)
	if not finished:print("PINGXI_STREET_SCENE checks=%d failures=%d" % [checks,failures])
	super.finish()
