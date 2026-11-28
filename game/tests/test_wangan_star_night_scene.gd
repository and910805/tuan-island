extends "res://tests/test_wangan_harvest_show_windows.gd"

const StarNight := World.WANGAN_STAR_NIGHT
const Venue := World.WANGAN_STAR_NIGHT_VENUE
const StarUI := preload("res://scripts/wangan_star_night_ui.gd")
const ChartUI := preload("res://scripts/wangan_star_chart_ui.gd")
const Rooms := preload("res://scripts/house_rooms.gd")
const ROOM_ORIGIN := Vector2i(24,34)
const CHART_CELL := ROOM_ORIGIN + Vector2i(2,2)

func page() -> Dictionary:
	return app.session.snapshot.get(StarNight.VIEW_KEY, {})

func approach() -> bool:
	var target := Venue.cell_for(app.session.snapshot)
	if not await walk_to(target):return false
	await key(KEY_E)
	return check(StarUI.is_open(app), "E opens the coastal star station")

func exercise_stars() -> bool:
	set_time(StarNight.INVITE_DAY, 900.0)
	refresh()
	var letter := Calendar.letter(app.session.snapshot, StarNight.KEY, app.session.own_id)
	check(letter.get("host") == "星禾" and letter.get("time") == "18:00–23:00", "The letter specifies the venue opening hours")
	if not await open_calendar():return false
	if not await press("CalendarTab1") or not await press("CalendarRow_" + StarNight.KEY):return false
	if not await press("CalendarRoute"):return false
	check(app.map_view.home_route == StarNight.KEY, "The map gives the festival walking route")
	await shot("01-route")
	await close_all()
	set_time(StarNight.OPEN_FIRST, 1120.0)
	refresh()
	if not await approach():return false
	check(not page().can_mark and not page().watching, "Visitors may look around before the stars appear")
	set_time(StarNight.OPEN_FIRST, 1160.0)
	refresh()
	await settle()
	await shot("02-stars")
	check(page().watching and page().marks == [false, false, false], "A spectator sees the show without contributing")
	if not await click_exhibit_button("WanganStarNightClueTab2"):return false
	if not await click_exhibit_button("WanganStarNightChoice0"):return false
	check(page().marks == [false, false, false], "A wrong answer is retryable")
	if not await click_exhibit_button("WanganStarNightChoice2"):return false
	check(page().marks == [false, false, true], "Each player may pick a different star to solve")
	if not await click_exhibit_button("WanganStarNightChoice0"):return false
	if not await click_exhibit_button("WanganStarNightChoice1"):return false
	if not await click_exhibit_button("WanganStarNightClaim"):return false
	check(page().claimed and int(world.state.players[player_id].inventory.get(StarNight.REWARD, 0)) == 1, "The reward is placed in the backpack")
	await shot("03-reward")
	await close_all()
	return true

func exercise_shelter() -> void:
	set_time(StarNight.YEAR_DAYS + StarNight.OPEN_FIRST, 1170.0)
	refresh()
	if not await approach():return
	check(page().phase == "open" and page().indoor and not page().watching, "South coast showers use the paper chart")
	await shot("04-rain")
	await close_all()
	set_time(StarNight.YEAR_DAYS + StarNight.REPLAY_FIRST, 800.0)
	refresh()
	if not await approach():return
	check(page().phase == "replay" and page().indoor, "A missed evening can still be played the next day")
	if not await click_exhibit_button("WanganStarNightChoice2"):return
	check(page().marks == [true, false, false] and not page().can_claim, "Rain or replay progress is personal and the reward stays unique")
	await shot("05-replay")

func house_piece(kind: String) -> Dictionary:
	return {"type":kind, "owner":player_id, "items":{}}

func furnish_star_room() -> bool:
	for y in 5:
		for x in 5:
			var tile := World.key(ROOM_ORIGIN + Vector2i(x,y))
			world.state.removed[tile] = true
			if x in [1,2,3] and y in [1,2,3]:
				world.state.ground[tile] = house_piece("floor")
				world.state.roofs[tile] = house_piece("roof")
			else:
				world.state.objects[tile] = house_piece("wall")
	var door := house_piece("door")
	door.open = true
	world.state.objects[World.key(ROOM_ORIGIN + Vector2i(2,0))] = door
	world.state.objects[World.key(ROOM_ORIGIN + Vector2i(3,3))] = house_piece("bed")
	check(Rooms.inspect(world.state,CHART_CELL).complete, "The keepsake is placed inside a completed room")
	if not await walk_to(CHART_CELL + Vector2i.LEFT):return false
	var built := world.act(player_id,"star-chart-room-build","build",CHART_CELL,StarNight.REWARD)
	if not check(built.get("ok",false), "Place the earned star chart with the normal build action"):return false
	refresh()
	await settle()
	var restored := World.new()
	return check(world.save() and restored.load_world(path) and restored.state.objects.get(World.key(CHART_CELL),{}).get("type") == StarNight.REWARD, "The star chart in the room survives a save and reload")

func view_room_chart() -> bool:
	await close_all()
	if not await walk_to(CHART_CELL + Vector2i.LEFT):return false
	if not check(app.view.interaction_focus() == World.key(CHART_CELL), "The chart is the focused object in the room"):return false
	app.view.camera = Vector2(ROOM_ORIGIN + Vector2i(2,2)) * 32.0 - Vector2(root.size) / (2.0 * app.view.view_zoom())
	app.view.queue_redraw()
	await shot("06-placed-star-chart")
	var before: Dictionary = world.state.duplicate(true)
	var sequence: int = app.session.counter
	await key(KEY_E)
	if not check(is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout","") == ChartUI.LAYOUT, "E unfolds the placed star chart"):return false
	check(root.get_visible_rect().encloses(app.modal.get_global_rect()), "The unfolded chart fits in the window")
	var diagram := ctl("WanganStarChartMap") as Control
	for star: String in ["Vega","Altair","Deneb"]:
		var caption := ctl("WanganStarChartLabel" + star) as Label
		check(diagram != null and caption != null and caption.text.contains(star) and diagram.get_global_rect().encloses(caption.get_global_rect()), "Readable star label stays on the paper " + star)
	if not await click_exhibit_button("WanganStarChartTabDeneb"):return false
	var detail := ctl("WanganStarChartDetail") as Label
	check(detail != null and detail.text.contains("天鵝座"), "Mouse selection reveals the selected star's note")
	await shot("07-room-star-chart")
	await key(KEY_ESCAPE)
	check(not is_instance_valid(app.modal), "Esc folds the chart and returns to the room")
	return check(world.state == before and app.session.counter == sequence, "Viewing the chart changes no inventory, save state or multiplayer action counter")

func run() -> void:
	create_timer(90.0).timeout.connect(func():check(false, "Star night native watchdog");finish())
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output = arg.trim_prefix("--capture-dir=")
	if output.is_empty():output = ProjectSettings.globalize_path("res://../work/verification-current/wangan-star-night/gallery")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name() != "headless", "Native renderer"):finish();return
	path = OS.get_environment("TEMP").path_join("wangan-stars-%d.json" % OS.get_process_id())
	settings = path + ".cfg"
	app = preload("res://main.tscn").instantiate()
	app.settings_path = settings
	app.village_art_preview = true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0, "觀星試玩", path) == OK, "Start isolated game"):finish();return
	world = app.session.world
	player_id = app.session.profile.token
	world.state.picnic = true
	world.state.board = true
	app.playing = true
	app.menu.hide()
	app.hud.show()
	preload("res://scripts/wangan_opening_ui.gd").dismiss(app)
	root.size = Vector2i(1024, 640)
	size_tag = "1024x640"
	app.sound.preferred_text_scale = 3
	app.view.reduced_motion = true
	app._apply_font_scale_tree()
	refresh()
	await settle()
	if await exercise_stars() and await furnish_star_room() and await view_room_chart():
		root.size = Vector2i(1280, 800)
		size_tag = "1280x800"
		app.sound.preferred_text_scale = 1
		app.view.reduced_motion = false
		app._apply_font_scale_tree()
		await settle()
		await exercise_shelter()
		await view_room_chart()
	finish()
