extends "res://tests/test_wangan_harvest_show_windows.gd"

const Light := World.WANGAN_LIGHTHOUSE
const Venue := World.WANGAN_LIGHTHOUSE_VENUE
const LightUI := preload("res://scripts/wangan_lighthouse_ui.gd")

func light_page() -> Dictionary:
	return app.session.snapshot.get(Light.VIEW_KEY, {})

func approach(site: String) -> bool:
	var at := Venue.cell_for(app.session.snapshot, site)
	if not check(at != Venue.NONE, "Site is available: " + site):
		return false
	if not await walk_to(at):
		return false
	await key(KEY_E)
	return check(LightUI.is_open(app) and app.modal.get_meta(LightUI.SITE_META) == site, "E opens " + site)

func check_lamps(replay: bool) -> bool:
	for index in range(3):
		if not await approach("lamp%d" % index):
			return false
		if index == 0:await shot("01-inspect-first-lamp")
		if not await click_exhibit_button("WanganLighthouseInspect"):
			return false
		if not check(light_page().points[index], "The lamp is checked"):
			return false
		var public_lights: Array = app.session.snapshot[Venue.PUBLIC_KEY].checked
		check(public_lights[index] != replay, "The public light changes only in the evening")
		await key(KEY_ESCAPE)
	return true

func evening() -> bool:
	var start_minute := 1205.0
	set_time(Light.INVITE_DAY, 640.0)
	refresh()
	var letter := Calendar.letter(app.session.snapshot, Light.KEY, app.session.own_id)
	check(letter.get("host") == "阿潮" and letter.get("time") == "18:00–23:00", "The invitation includes the evening hours")
	set_time(Light.OPEN_FIRST, start_minute)
	refresh()
	if not await open_calendar():return false
	if app.modal.get_meta("fc_sel") != Light.KEY:
		if not await press("CalendarTab1") or not await press("CalendarRow_" + Light.KEY):return false
	if not await press("CalendarRoute"):return false
	check(app.map_view.home_route == Light.KEY, "The calendar selects the next coastal stop")
	await shot("00-calendar-route")
	await close_all()
	if not await check_lamps(false) or not await approach("dock"):return false
	await shot("02-three-lamps")
	if not await click_exhibit_button("WanganLighthouseLaunch"):return false
	set_time(Light.OPEN_FIRST, start_minute + 4.0)
	refresh()
	await settle()
	check(is_equal_approx(light_page().boat_progress, 0.5), "The shared boat is halfway home")
	await shot("03-boat-return")
	await key(KEY_ESCAPE)
	await shot("04-shore-view")
	set_time(Light.OPEN_FIRST, start_minute + 8.0)
	refresh()
	check(app.activity_caption.text.contains("漁船靠岸了"), "The arrival caption appears with sound muted")
	if not await approach("dock"):return false
	check(light_page().boat_arrived, "The vessel arrives after eight in-game minutes")
	if not await click_exhibit_button("WanganLighthouseRemember"):return false
	check(light_page().cards.size() == 1, "The first card is awarded")
	await key(KEY_ESCAPE)
	return true

func daylight() -> bool:
	set_time(Light.YEAR_DAYS + Light.REPLAY_FIRST, Light.REPLAY_OPEN + 60.0)
	refresh()
	if not await check_lamps(true) or not await approach("dock"):return false
	check(button("WanganLighthouseLaunch") == null or not button("WanganLighthouseLaunch").visible, "Daytime replay does not launch a public boat")
	if not await click_exhibit_button("WanganLighthouseRemember"):return false
	check(light_page().cards.size() == 2, "The second year's replay adds a second card")
	await key(KEY_ESCAPE)
	preload("res://scripts/life_ui_tasks.gd").journal(app, "")
	await settle()
	if not await press("WanganLighthouseAlbumLink"):return false
	var album_text := ""
	for entry: Label in app.modal.find_children("*", "Label", true, false):
		album_text += entry.text + "\n"
	check(album_text.contains("第 1 年") and album_text.contains("第 2 年") and not album_text.contains("第 0 年"), "Archive shows player-facing years from one")
	await shot("05-memory-album")
	await key(KEY_ESCAPE)
	var saved := World.new()
	check(world.save() and saved.load_world(path), "Save and reopen the island")
	var cards: Array = Light.view(saved.state.get(Light.KEY, {}), player_id, saved.state.time).cards
	check(cards.size() == 2, "Both cards survive reloading")
	return true

func run() -> void:
	create_timer(105.0).timeout.connect(func(): check(false, "Lighthouse native watchdog"); finish())
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output = arg.trim_prefix("--capture-dir=")
	if output.is_empty():output = ProjectSettings.globalize_path("res://../work/verification-current/lighthouse/gallery")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name() != "headless", "Native Windows renderer"):
		finish()
		return
	var temp := OS.get_environment("TEMP")
	path = temp.path_join("wangan-lighthouse-%d.json" % OS.get_process_id())
	settings = temp.path_join("wangan-lighthouse-%d.cfg" % OS.get_process_id())
	app = preload("res://main.tscn").instantiate()
	app.village_art_preview = true
	app.settings_path = settings
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0, "小糰", path) == OK, "Start isolated native island"):
		finish()
		return
	world = app.session.world
	player_id = app.session.profile.token
	world.state.picnic = true
	world.state.board = true
	world.state.chapter_one.watered = true
	world.state.chapter_one.shipped = true
	var start := world.safe_arrival(Vector2(Festival.BOARD) + Vector2(0.5, 1.5), player_id)
	world.state.players[player_id].x = start.x
	world.state.players[player_id].y = start.y
	app.playing = true
	app.menu.hide()
	app.hud.show()
	preload("res://scripts/wangan_opening_ui.gd").dismiss(app)
	root.size = Vector2i(1024, 640)
	size_tag = "1024x640"
	app.sound.preferred_text_scale = 3
	app.sound.activity_captions = true
	app.sound.master_volume = 0.0
	app.view.reduced_motion = true
	app._apply_font_scale_tree()
	await settle()
	if await evening():
		root.size = Vector2i(1280, 800)
		size_tag = "1280x800"
		app.sound.preferred_text_scale = 1
		app.view.reduced_motion = false
		app._apply_font_scale_tree()
		await settle()
		await daylight()
	finish()
