extends "res://tests/test_spring_garden_scene.gd"
## Native flow for Chapter 19 paper-shade fitting at the three real Huazhai
## stations. Clock, picnic and start position are seeded; every move uses
## World.move_player, E/Esc use input events and the dialog uses its real
## HuazhaiShade_<style> buttons. Runs in an isolated save.

const Festival = World.HUAZHAI
const RULES_PATH := "res://scripts/huazhai_paper_shades.gd"
const SNAPSHOT_KEY := "huazhai_shades"
const STYLES := ["home", "harvest", "friends"]

var Shades: Script
var coins_before := 0
var inventory_before: Dictionary = {}

func day_seconds() -> float:
	return World.WEATHER.DAY_SECONDS

func year_seconds() -> float:
	return day_seconds() * Festival.YEAR_DAYS

func prep_time(year_offset: int) -> float:
	return year_seconds() * year_offset + day_seconds() * Festival.PREP_DAY + 600.0

func open_time(year_offset: int) -> float:
	return year_seconds() * year_offset + day_seconds() * Festival.FEST_DAY + Festival.OPEN_START + 60.0

func shades() -> Dictionary:
	var value: Variant = app.session.snapshot.get(SNAPSHOT_KEY, {})
	return value if value is Dictionary else {}

func same_map(actual: Dictionary, expected: Dictionary) -> bool:
	if actual.size() != expected.size():
		return false
	for stop: Variant in expected:
		if not actual.has(stop) or str(actual[stop]) != str(expected[stop]):
			return false
	return true

func until_map(expected: Dictionary) -> bool:
	for index in 60:
		if same_map(shades(), expected):
			return true
		if index % 10 == 9:
			refresh()
		await process_frame
	return same_map(shades(), expected)

func set_clock(time: float) -> void:
	world.state.time = time
	refresh()
	await settle()

func unaffected(label: String) -> void:
	var person: Dictionary = world.state.players[player_id]
	check(int(person.coins) == coins_before, "Coins are unaffected " + label)
	check(person.inventory.hash() == inventory_before.hash() and person.inventory.size() == inventory_before.size(),
		"Inventory is unaffected " + label)

func dialog_ready() -> bool:
	return is_instance_valid(app.modal) and button("HuazhaiShade_home") != null

func open_stop(stop: int) -> bool:
	if not await walk_to(Festival.STATION_CELLS[stop]):
		return false
	var spot := Vector2(Festival.STATION_CELLS[stop]) + HALF
	check(point().distance_to(spot) <= Festival.REACH, "Player stands at the real station " + str(stop))
	app.toast.hide()
	if is_instance_valid(app.modal) and not dialog_ready():
		await key(KEY_ESCAPE)
	if not dialog_ready():
		await key(KEY_E)
	return check(dialog_ready(), "E opens the shade dialog at station %d" % stop)

func fit_dialog(stop: int) -> void:
	if not check(dialog_ready(), "Shade dialog is open"):
		return
	check(root.get_visible_rect().encloses(app.modal.get_global_rect()), "Shade dialog fits in the window")
	for style: String in STYLES:
		var control := button("HuazhaiShade_" + style)
		if check(control != null and control.visible, "Shade choice " + style + " is visible"):
			check(app.modal.get_global_rect().encloses(control.get_global_rect()), "Shade choice " + style + " stays inside the dialog")
			var ancestor:Node=control.get_parent()
			while ancestor!=null and not ancestor is ScrollContainer:
				ancestor=ancestor.get_parent()
			if ancestor is ScrollContainer:
				check(ancestor.get_global_rect().encloses(control.get_global_rect()), "Shade choice " + style + " is fully visible without scrolling")
	var status := app.modal.find_child("HuazhaiShadeStatus", true, false) as Label
	check(status != null and status.visible and not status.text.strip_edges().is_empty(), "Live installation status is shown")
	if status != null:
		check(app.modal.get_global_rect().encloses(status.get_global_rect()), "Live status stays inside the dialog")
	var art := app.modal.find_child("HuazhaiShadeArt", true, false) as Control
	check(art != null and art.visible and art.size.x > 8.0 and art.size.y > 8.0, "Shade preview art is drawn")
	if art != null:
		check(app.modal.get_global_rect().encloses(art.get_global_rect()), "Shade preview stays inside the dialog")

func choose(style: String, expected: Dictionary, note: String) -> bool:
	if not dialog_ready():
		return check(false, "Dialog open before choosing " + style)
	if not await press("HuazhaiShade_" + style):
		return false
	var landed: bool = await until_map(expected)
	check(landed, note + " -> " + str(shades()))
	if landed and style in STYLES:
		var status := app.modal.find_child("HuazhaiShadeStatus", true, false) as Label if is_instance_valid(app.modal) else null
		check(status == null or not status.text.strip_edges().is_empty(), "Status stays readable after choosing " + style)
	return landed

func record() -> Dictionary:
	var raw: Variant = world.state.get(Shades.KEY, {})
	return raw if raw is Dictionary else {}

func close_dialog() -> void:
	if is_instance_valid(app.modal):
		await key(KEY_ESCAPE)

func board_join() -> bool:
	if not await walk_to(Festival.BOARD):
		return false
	await key(KEY_E)
	return await press("FestivalCalendarLink") and await press("CalendarRow_huazhai") and await press("CalendarGuide") and await press("HuazhaiJoin")

func exercise_shades() -> void:
	world.state.erase(Shades.KEY)
	world.state.erase(Festival.KEY)
	var person: Dictionary = world.state.players[player_id]
	person.coins = 500
	var seed_item: String = Festival.STALL_OFFERS.keys().front()
	person.inventory = {seed_item: 2}
	coins_before = int(person.coins)
	inventory_before = person.inventory.duplicate(true)
	await close_dialog()
	await set_clock(prep_time(0))
	check(shades().is_empty(), "Preparation starts with every stop bare")
	check(Shades.valid(record()), "Fresh save root is valid")
	if not await walk_to(Festival.BOARD):
		return
	await key(KEY_E)
	if not (await press("FestivalCalendarLink") and await press("CalendarRow_huazhai") and await press("CalendarRoute")):
		return
	check(is_instance_valid(app.map_view) and app.map_view.festival_pin == Festival.STATION_CELLS[1]
		and app.map_view.home_route == "huazhai:1", "The calendar marks a walking route to the first shade station")
	await capture("00-prep-route")
	await close_dialog()

	# Fill: one real shade per station, walking the real route between them.
	var expected: Dictionary = {}
	var pick := {1: "home", 2: "harvest", 3: "friends"}
	var last_cell: Vector2i = Vector2i(point().floor())
	for stop: int in Festival.STATION_CELLS:
		if not await open_stop(stop):
			return
		if stop != 1:
			check(Vector2i(point().floor()) != last_cell, "Route moved the player to station " + str(stop))
		last_cell = Vector2i(point().floor())
		fit_dialog(stop)
		if stop == 1:
			await capture("01-prep-dialog")
		expected[str(stop)] = pick[stop]
		if not await choose(pick[stop], expected, "Station %d accepts %s" % [stop, pick[stop]]):
			return
		unaffected("after fitting station %d" % stop)
		if stop == 1:
			await capture("02-fitted")
		await close_dialog()
	check(Shades.valid(record()) and Shades.view(record(), world.state.time).size() == 3,
		"Server record holds the three installed shades")

	# Change: replace station 1 and keep the others.
	if not await open_stop(1):
		return
	expected["1"] = "friends"
	if not await choose("friends", expected, "Station 1 can switch to friends"):
		return
	unaffected("after changing a shade")
	var identical := button("HuazhaiShade_friends")
	if identical != null and not identical.disabled:
		identical.pressed.emit()
		await settle()
	check(same_map(shades(), expected), "Choosing the identical shade changes nothing")
	await capture("03-changed")
	await close_dialog()

	# The world shows all three installed shades with the dialog closed.
	var site: Vector2i = Festival.STATION_CELLS[2]
	app.view.camera = (Vector2(site) + HALF) * 32 - Vector2(root.size) / (2.0 * app.view.view_zoom())
	app.view.queue_redraw()
	app.toast.hide()
	await capture("04-world")

	# Wrap year: last year's shades are not shown and a new edition starts clean.
	var old_year: int = int(record().get("year", 0))
	await set_clock(prep_time(1))
	check(shades().is_empty(), "A new year shows no shade from last year")
	check(Shades.valid(record()) and int(record().get("year", 0)) == old_year, "Old record stays valid until it is rewritten")
	if not await open_stop(1):
		return
	fit_dialog(1)
	expected = {"1": "harvest"}
	if not await choose("harvest", expected, "A new year can be fitted again"):
		return
	check(int(record().get("year", 0)) == old_year + 1, "Fitting in the new year rewrites the record year")
	unaffected("after wrapping the year")
	await capture("05-new-year")
	await close_dialog()

	# Open night: join after 18:00, then E is the ordinary riddle, not the fitting dialog.
	await set_clock(open_time(1))
	if not await board_join():
		return
	check(app.session.snapshot[Festival.VIEW_KEY].joined, "Festival is joined at 18:00")
	await key(KEY_ESCAPE)
	check(same_map(shades(), expected), "Joining keeps the fitted shade")
	if not await walk_to(Festival.STATION_CELLS[1]):
		return
	app.toast.hide()
	if is_instance_valid(app.modal):
		await key(KEY_ESCAPE)
	await key(KEY_E)
	if check(is_instance_valid(app.modal) and int(app.modal.get_meta("huazhai_festival_page", 0)) == 1,
			"E opens the normal riddle after the festival opens"):
		check(button("HuazhaiShade_home") == null, "The fitting dialog is gone once the festival is open")
		check(root.get_visible_rect().encloses(app.modal.get_global_rect()), "Riddle fits in the window")
		await capture("06-open-riddle")
	unaffected("after joining and opening the riddle")
	await close_dialog()
	check(same_map(shades(), expected), "Opening the riddle leaves the shade untouched")
	check(not app.session.snapshot.get("huazhai_public_show", false), "Turtle waits for the finale")
	if not await walk_to(Festival.BOARD):
		return
	app.toast.hide()
	await capture("07-before-show")
	await key(KEY_E)
	if not (await press("FestivalCalendarLink") and await press("CalendarRow_huazhai") and await press("CalendarGuide") and await press("HuazhaiSkip")):
		return
	check(app.session.snapshot.get("huazhai_public_show", false), "Finishing turns on the public turtle")
	await close_dialog()
	app.toast.hide()
	await capture("08-public-show")

func run() -> void:
	create_timer(150.0).timeout.connect(func(): check(false, "Native suite watchdog"); finish())
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			output = arg.trim_prefix("--capture-dir=")
	if output.is_empty():
		output = ProjectSettings.globalize_path("res://../outputs/huazhai-shades")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name() != "headless", "Native renderer"):
		finish()
		return
	if not check(ResourceLoader.exists(RULES_PATH), "Rules module exists"):
		finish()
		return
	Shades = load(RULES_PATH)
	path = OS.get_environment("TEMP").path_join("huazhai-shades-native-%d.json" % OS.get_process_id())
	app = preload("res://main.tscn").instantiate()
	app.village_art_preview = true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0, "遮光試裝島民", path) == OK, "Start isolated native save"):
		finish()
		return
	world = app.session.world
	player_id = app.session.profile.token
	world.state.picnic = true
	world.state.board = true
	world.state.time = prep_time(0)
	var safe: Vector2 = world.safe_arrival(Vector2(Festival.BOARD) + Vector2(0.5, 1.5), player_id)
	world.state.players[player_id].x = safe.x
	world.state.players[player_id].y = safe.y
	app.playing = true
	refresh()
	await settle()
	if app.WanganUI.card_open(app):
		await key(KEY_E)
	for extent: Vector2i in [Vector2i(1024, 640), Vector2i(1280, 800)]:
		root.size = extent
		size_tag = "%dx%d" % [extent.x, extent.y]
		app.sound.preferred_text_scale = 3 if extent.x == 1024 else 1
		app._apply_font_scale_tree()
		await exercise_shades()
	finish()

func finish() -> void:
	if finished:
		return
	finished = true
	if is_instance_valid(app):
		app.session.shutdown()
	for suffix: String in ["", ".bak", ".writer-lock"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	print("HUAZHAI_SHADES_SCENE checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0 or checks == 0))
