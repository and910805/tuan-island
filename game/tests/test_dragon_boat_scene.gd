extends "res://tests/test_spring_garden_scene.gd"

const Festival = World.DRAGON_BOAT

func summary() -> Dictionary:
	return app.session.snapshot.get(Festival.VIEW_KEY, {})

func approach_dock() -> bool:
	world.switch_region(Festival.REGION)
	if not await walk_to(Festival.DOCK + Vector2i.DOWN):
		return false
	await key(KEY_E)
	return check(is_instance_valid(app.modal) and app.modal.find_child("DragonBoatCourse", true, false) != null,
		"The riverbank notice board opens the dragon boat course")

func set_race_beat(beat: int) -> void:
	var start: float = world.state[Festival.KEY].race.start
	world.state.time = start + (Festival.LEAD_BEATS + beat) * Festival.BEAT
	refresh()
	await settle()

func paddle_input(right: bool, controller: bool) -> void:
	if controller:
		await joy(JOY_BUTTON_RIGHT_SHOULDER if right else JOY_BUTTON_LEFT_SHOULDER)
	else:
		await key(KEY_D if right else KEY_A)

func joy(button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 0
		event.button_index = button
		event.pressed = pressed
		event.pressure = 1.0 if pressed else 0.0
		root.push_input(event)
	await settle()

func paddle_journey(controller: bool) -> void:
	if not await approach_dock():
		return
	await capture("01-registration")
	if not await press("DragonBoat_tour"):
		return
	check(summary().me.touring, "The independent sightseeing route starts")
	await paddle_input(false, controller)
	check(summary().me.tour_step == 1, "A left paddle advances sightseeing")
	if controller:
		check(button("DragonBoat_left").text.contains("LB"), "The controller sees the shoulder-button labels")
	await key(KEY_ESCAPE)
	if not await approach_dock():
		return
	check(summary().me.touring and summary().me.tour_step == 1, "Reopening restores the sightseeing leg")
	if not await press("DragonBoat_bank") or not await press("DragonBoat_paddle"):
		return
	check(summary().me.in_race and summary().race.phase == "ready", "Joining shows the shared countdown")
	var course = app.modal.find_child("DragonBoatCourse", true, false)
	check(course._paddlers == 1 and course._drummer, "A solo paddler and the assisting drummer appear in the boat")
	await capture("02-ready")

	await set_race_beat(0)
	await paddle_input(true, controller)
	check(summary().me.last.get("grade", "") == "wrong_side" and summary().me.hits == 0, "The first hit on the wrong side gives feedback")
	for beat: int in [1, 2, 4]:
		await set_race_beat(beat)
		if beat == 4:
			var prompt := app.modal.find_child("DragonBoatCue", true, false) as Label
			check(prompt != null and prompt.text.contains("換右槳"), "The turn tells the solo player to switch sides")
			await capture("03-switch")
			# Hold the authoritative test clock on the target beat while the capture settles.
			await set_race_beat(4)
		await paddle_input(beat == 4, controller)
		check(summary().me.last.get("beat", -1) == beat and summary().me.last.get("grade", "") == "strong",
			"An on-beat keyboard stroke reaches the host")

	await set_race_beat(Festival.TOTAL_BEATS)
	check(summary().me.can_claim and summary().me.hits == 3, "Three completed strokes qualify for a keepsake")
	if not await press("DragonBoat_claim"):
		return
	var person: Dictionary = world.state.players[player_id]
	check(int(person.inventory.get(Festival.KEEPSAKE, 0)) == 1 and summary().me.claimed, "Claim places one model in the backpack")
	check(not button("DragonBoat_claim").visible, "Claim is no longer offered")
	var result_label := app.modal.find_child("DragonBoatCue", true, false) as Label
	check(result_label != null and result_label.text.contains("命中 3 拍") and result_label.text.contains("已收藏船模"),
		"The race score remains visible after claiming")
	await capture("04-keepsake")
	await key(KEY_ESCAPE)

func controller_drum() -> void:
	world.state.erase(Festival.KEY)
	refresh()
	if not await approach_dock() or not await press("DragonBoat_drummer"):
		return
	await set_race_beat(0)
	await joy(JOY_BUTTON_X)
	var score := summary()
	check(score.me.role == "drum" and score.me.last.get("grade") == "strong",
		"Controller X strikes the active drummer's beat")
	check(button("DragonBoat_drum").text.contains("X"), "The drummer sees the controller's X label")
	await capture("06-controller-drum")
	await key(KEY_ESCAPE)

func watch_crew() -> void:
	world.state.erase(Festival.KEY)
	var paddler := "qa-dragon-guest"
	world.add_player(paddler, "河岸試划同伴")
	var other: Dictionary = world.state.players[paddler]
	other.region = Festival.REGION
	other.x = float(Festival.DOCK.x) + 0.5
	other.y = float(Festival.DOCK.y) + 0.5
	var joined := world.act(paddler, "qa-watch-race", Festival.ACTION, Festival.DOCK, "join:paddle")
	if not check(joined.get("ok", false), "A separate paddler can enter the shared race"):
		return
	refresh()
	if not await approach_dock():
		return
	await set_race_beat(4)
	var panel = app.modal.find_child("DragonBoatPanel", true, false)
	check(panel.status.text.contains("河岸觀賽") and not summary().me.in_race,
		"The unregistered viewer sees the live race without occupying a seat")
	await create_timer(0.45).timeout
	check(panel.course._progress > 0.0 and panel.course._paddlers == 1,
		"A spectator sees the other paddler and the boat moving")
	await capture("07-spectator")
	await key(KEY_ESCAPE)

func continuous_race() -> void:
	world.state.erase(Festival.KEY)
	refresh()
	if not await approach_dock():
		return
	app.session.set_physics_process(true)
	if not await press("DragonBoat_paddle"):
		app.session.set_physics_process(false)
		return
	var ui = app.modal.find_child("DragonBoatPanel", true, false)
	var seen := {}
	var strong := 0
	var deadline := Time.get_ticks_msec() + 25000
	while summary().race.get("phase") != "done" and Time.get_ticks_msec() < deadline:
		if ui.status.text.begins_with("◎") and not seen.has(ui._display_beat):
			seen[ui._display_beat] = true
			await key(KEY_D if ui.status.text.contains("右槳") else KEY_A)
			if summary().me.get("last", {}).get("grade") == "strong":
				strong += 1
		else:
			await process_frame
	app.session.set_physics_process(false)
	check(summary().race.get("phase") == "done", "The continuously ticking race returns to shore")
	check(int(summary().me.get("hits",0)) >= Festival.MIN_HITS, "Reading the live beat cue earns enough hits without stepping the clock")
	check(strong > 0, "The live visual and audio cue can produce a strong host-confirmed stroke")
	await capture("05-live-score")
	await key(KEY_ESCAPE)

func run() -> void:
	create_timer(85.0).timeout.connect(func(): check(false, "Native suite watchdog"); finish())
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			output = arg.trim_prefix("--capture-dir=")
	if output.is_empty():
		output = ProjectSettings.globalize_path("res://../work/verification-current/dragon-boat-scene-latest")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name() != "headless", "Native renderer"):
		finish()
		return
	path = OS.get_environment("TEMP").path_join("dragon-native-%d.json" % OS.get_process_id())
	app = preload("res://main.tscn").instantiate()
	app.village_art_preview = true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0, "試划島民", path) == OK, "Start an isolated native save"):
		finish()
		return
	world = app.session.world
	player_id = app.session.profile.token
	world.state.picnic = true
	world.state.board = true
	var person: Dictionary = world.state.players[player_id]
	person.region = Festival.REGION
	app.playing = true
	app.menu.hide()
	app.hud.show()
	check(app.sound.sounds.dragon_drum.data != app.sound.sounds.dragon_paddle.data, "Drum and paddle have independent sounds")
	for extent: Vector2i in [Vector2i(1024, 640), Vector2i(1280, 800)]:
		root.size = extent
		size_tag = "%dx%d" % [extent.x, extent.y]
		app.sound.preferred_text_scale = 3 if extent.x == 1024 else 1
		app._apply_font_scale_tree()
		app.view.reduced_motion = extent.x == 1024
		world.state.erase(Festival.KEY)
		person.inventory.erase(Festival.KEEPSAKE)
		world.state.time = float(Festival.OPEN_FIRST) * World.WEATHER.DAY_SECONDS + 570.0
		world.switch_region(Festival.REGION)
		var safe: Vector2 = world.safe_arrival(Vector2(Festival.DOCK) + Vector2(-2.5, 2.5), player_id)
		person.x = safe.x
		person.y = safe.y
		refresh()
		await settle()
		await paddle_journey(extent.x == 1024)
	await continuous_race()
	await watch_crew()
	await controller_drum()
	finish()

func finish() -> void:
	if finished:
		return
	finished = true
	if is_instance_valid(app):
		app.session.shutdown()
	for suffix: String in ["", ".bak", ".writer-lock"]:
		if not path.is_empty() and FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	print("DRAGON_SCENE checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0 or checks == 0))
