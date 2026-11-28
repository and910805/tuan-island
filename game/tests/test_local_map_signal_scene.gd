extends "res://tests/test_spring_garden_scene.gd"
## Windows input and viewport regression for direct map marking.
const ORIGIN := Vector2i(39, 33)
const NEAR := ORIGIN + Vector2i.UP
const FAR := ORIGIN + Vector2i(7, 1)
var settings := ""
var baseline := false

func click(at: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event)
	await settle()

func click_button(id: String) -> bool:
	var control := button(id)
	if not check(control != null and control.is_visible_in_tree() and not control.disabled, "Usable button " + id): return false
	var scroll := app.modal.find_child("ModalScroll", true, false) as Control
	var frame: Control = scroll if scroll != null and scroll.is_ancestor_of(control) else app.modal
	if not check(frame.get_global_rect().grow(1.0).encloses(control.get_global_rect()), "Button fully visible " + id): return false
	await click(control.get_global_rect().get_center())
	return true

func cell_point(cell: Vector2i) -> Vector2:
	return app.map_view.get_global_transform_with_canvas() * app.map_view.oar_point(cell)

func joy(index: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = index
		event.pressed = pressed
		root.push_input(event, true)
	await settle()

func wire_signal() -> Dictionary:
	return app.session.map_signals.get(1, {})

func exercise() -> void:
	if is_instance_valid(app.modal): await key(KEY_ESCAPE)
	await key(KEY_M)
	if not check(is_instance_valid(app.map_view), "M opens the local map"): return
	if baseline:
		await capture("00-before")
		await key(KEY_ESCAPE)
		return
	var original_map: Control = app.map_view
	await click(cell_point(NEAR))
	check(wire_signal().is_empty(), "Normal map clicks never share a marker")
	if not await click_button("LocalMapSignalToggle"): return
	var control := button("LocalMapSignal_wood")
	if not check(control != null and control.is_visible_in_tree(), "Map exposes wood, meet and building actions"): return
	await click(cell_point(NEAR))
	await click(cell_point(FAR))
	var target: Vector2i = NEAR
	if size_tag == "1280x800":
		await key(KEY_RIGHT)
		target += Vector2i.RIGHT
	await capture("01-choose")
	if size_tag == "1280x800":
		await key(KEY_TAB)
		if not check(root.gui_get_focus_owner() == button("LocalMapSignal_wood"), "Tab goes directly from the map to the marker buttons"): return
		await key(KEY_ENTER)
	else:
		if not await click_button("LocalMapSignal_wood"): return
	refresh()
	await settle()
	check(is_instance_valid(app.map_view) and app.map_view == original_map, "Sharing keeps this map open")
	check(wire_signal().get("cell") == target and wire_signal().get("kind") == "wood", "Only the nearby selected address is shared")
	check(app.map_view.data.get("map_signals", []).size() == 1, "Pin reaches the displayed view")
	await capture("02-shared")
	var cancel := button("LocalMapSignal_cancel")
	if not check(cancel != null, "Map has its own cancel action"): return
	if not cancel.is_visible_in_tree():
		if not await click_button("LocalMapSignalToggle"): return
	if not await click_button("LocalMapSignal_cancel"): return
	refresh()
	await settle()
	check(wire_signal().is_empty() and app.map_view.data.get("map_signals", []).is_empty(), "Cancel removes the marker from the same map")
	if size_tag == "1280x800":
		if not await click_button("LocalMapSignalToggle"): return
		await joy(JOY_BUTTON_DPAD_RIGHT)
		await joy(JOY_BUTTON_A)
		if not check(root.gui_get_focus_owner() == button("LocalMapSignal_wood"), "Controller A moves from selecting a tile to choosing a marker type"): return
		await joy(JOY_BUTTON_DPAD_RIGHT)
		if not check(root.gui_get_focus_owner() == button("LocalMapSignal_meet"), "Controller can choose a different marker type"): return
		await joy(JOY_BUTTON_A)
		refresh()
		await settle()
		check(wire_signal().get("cell") == ORIGIN + Vector2i.RIGHT and wire_signal().get("kind") == "meet", "Controller shares the selected meeting point")
		if not await click_button("LocalMapSignalToggle"): return
		if not await click_button("LocalMapSignal_cancel"): return
	await key(KEY_ESCAPE)

func run() -> void:
	create_timer(80.0).timeout.connect(func(): check(false, "Local map marker watchdog"); finish())
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--baseline": baseline = true
		if arg.begins_with("--capture-dir="): output = arg.trim_prefix("--capture-dir=")
	if output.is_empty(): output = ProjectSettings.globalize_path("res://../work/verification-current/local-map-signal/native")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name() != "headless", "Native Windows renderer"): finish(); return
	var temp := OS.get_environment("TEMP")
	path = temp.path_join("local-map-signal-%d.json" % OS.get_process_id())
	settings = temp.path_join("local-map-signal-%d.cfg" % OS.get_process_id())
	app = preload("res://main.tscn").instantiate()
	app.village_art_preview = true
	app.settings_path = settings
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0, "島民", path) == OK, "Start isolated game"): finish(); return
	world = app.session.world
	player_id = app.session.profile.token
	world.state.picnic = true
	world.state.board = true
	world.state.players[player_id].x = ORIGIN.x + 0.5
	world.state.players[player_id].y = ORIGIN.y + 0.5
	app.playing = true
	refresh()
	await settle()
	if app.WanganUI.card_open(app): await key(KEY_E)
	var sizes := [Vector2i(1024, 640), Vector2i(1280, 800)]
	for index in sizes.size():
		root.size = sizes[index]
		size_tag = "%dx%d" % [root.size.x, root.size.y]
		app.sound.preferred_text_scale = 3 if index == 0 else 1
		app.sound.reduced_motion = index == 0
		app._apply_font_scale_tree()
		await settle()
		await exercise()
	finish()

func finish() -> void:
	if FileAccess.file_exists(settings): DirAccess.remove_absolute(settings)
	super.finish()
