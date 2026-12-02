extends SceneTree
## T074/T092 native companion: keyboard/mouse-opened modals at 1024x640, 125% text, real window.
## D-pad must land focus on a visible, sized, on-screen control inside the modal, and later
## D-pad Down presses must keep moving a visible focus. Saves PNGs when --shots=<dir> is passed.
## Run WITHOUT --headless (render_tests candidate):
## godot --path game --script res://tests/test_modal_controller_native.gd -- --village-art-preview --shots=<dir>
## Success line: MODAL_CONTROLLER_NATIVE checks=N failures=0 (checks=0 is a failure).

const World = preload("res://scripts/world.gd")

var checks := 0
var failures := 0
var shots_dir := ""

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots_dir = arg.trim_prefix("--shots=")
	create_timer(90.0).timeout.connect(func():
		print("MODAL_CONTROLLER_NATIVE timeout checks=%d failures=%d" % [checks, failures])
		quit(2))
	call_deferred("run")

func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL " + message)

func tap(button: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 0
		event.button_index = button
		event.pressed = pressed
		root.push_input(event)
	await process_frame

func settle(frames: int = 5) -> void:
	for i in frames:
		await process_frame

func shot(name: String, focus: Control = null) -> void:
	if shots_dir.is_empty() and focus == null:
		return
	await RenderingServer.frame_post_draw
	var image := root.get_viewport().get_texture().get_image()
	if not shots_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(shots_dir)
		expect(image.save_png("%s/%s.png" % [shots_dir, name]) == OK, "Capture " + name)
	if focus == null:return
	var rect := focus.get_global_rect()
	var y := floori(rect.get_center().y)
	var ink := 0
	var cream := 0
	for x in range(roundi(rect.position.x), roundi(rect.position.x) + 5):
		if x < 0 or x >= image.get_width() or y < 0 or y >= image.get_height():continue
		var pixel := image.get_pixel(x, y).to_html(false)
		if pixel == "263627":ink += 1
		if pixel == "fff3bf":cream += 1
	expect(ink >= 2 and cream >= 2, "%s: both focus strokes render at the left edge (%d dark, %d light)" % [name, ink, cream])

func focus_ok(app, tag: String) -> Control:
	var focus := root.gui_get_focus_owner() as Control
	expect(focus != null and app.modal != null and app.modal.is_ancestor_of(focus), "%s: focus inside modal" % tag)
	if focus == null:
		return null
	expect(focus.is_visible_in_tree(), "%s: focus visible_in_tree" % tag)
	expect(focus.size.x > 0.0 and focus.size.y > 0.0, "%s: focus has non-zero size" % tag)
	var scroll := app.modal.find_child("ModalScroll", true, false) as ScrollContainer
	if scroll != null and scroll.is_ancestor_of(focus):
		await process_frame  # no ensure_control_visible: the rescue itself must bring focus on screen
	var rect := focus.get_global_rect()
	var view := Rect2(Vector2.ZERO, Vector2(root.size))
	expect(view.encloses(rect.grow(-1.0)) or view.intersects(rect) and rect.get_center().x >= 0 and rect.get_center().y >= 0 and rect.get_center().x <= view.size.x and rect.get_center().y <= view.size.y,
		"%s: focus centre inside viewport %s vs %s" % [tag, rect, view])
	if scroll != null and scroll.is_ancestor_of(focus):
		var sr := scroll.get_global_rect()
		expect(sr.has_point(rect.get_center()), "%s: focus centre inside ModalScroll viewport %s vs %s" % [tag, rect, sr])
	return focus

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1024, 640)
	var app = load("res://main.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	await settle()
	app.bindings.load_preferences("user://modal-native-never-written-%d.cfg" % Time.get_ticks_usec())
	var world = World.new()
	world.add_player("tester", "島民")
	app.session.snapshot = world.state
	app.session.own_id = "tester"
	app.session.world = world
	app.session.peers[1] = "tester"
	app.session.set_physics_process(false)
	if app.sound:
		app.sound.volume = 0.0
		app.sound.preferred_text_scale = 3  # TEXT_SCALE_FACTORS[3] == 1.25 (main.gd:102)
		app._apply_font_scale_tree()
	app.playing = true
	app.menu.hide()
	app.hud.show()
	await settle()
	expect(is_equal_approx(app.font_scale_factor(), 1.25), "text scale is 125%")
	expect(not DisplayServer.get_name().to_lower().contains("headless"), "native window (not headless display server)")
	for entry in [["build", "_build_menu"], ["chapter", "_chapter_menu"], ["pause", "_pause_menu"], ["inventory", "_inventory"], ["cooking", "_cooking_relay_menu"]]:
		var tag: String = entry[0]
		app.controller_navigation = false
		app.call(entry[1])
		await settle()
		expect(app.modal != null, "%s: modal opened" % tag)
		if app.modal == null:
			continue
		await create_timer(0.3).timeout
		await shot("%s-1-before" % tag)
		await tap(JOY_BUTTON_DPAD_DOWN)
		await settle()
		var first := await focus_ok(app, tag + " first press")
		await shot("%s-2-after-first-dpad" % tag, first)
		if tag == "inventory":
			var inventory = app.modal
			expect(inventory.control_hint.text.contains("B 返回") and not inventory.control_hint.text.contains("Esc"), "Inventory shows gamepad controls after D-pad input")
			var keyboard := InputEventKey.new()
			keyboard.keycode = KEY_SHIFT
			keyboard.pressed = true
			root.push_input(keyboard)
			await settle()
			expect(inventory.control_hint.text.contains("Tab / Esc 返回") and not inventory.control_hint.text.contains("右搖桿"), "Inventory switches to keyboard and mouse instructions")
			await shot("inventory-keyboard-hint")
			# The held-only grid has one slot on the second row. Reaching its bottom is valid.
			await tap(JOY_BUTTON_DPAD_UP)
			await settle()
			var upper := await focus_ok(app, "inventory up to the first row")
			expect(upper != null and upper != first, "Inventory can return from the end of the held-only grid")
			await tap(JOY_BUTTON_DPAD_RIGHT)
			await settle()
			var adjacent := await focus_ok(app, "inventory across the first row")
			expect(adjacent != null and adjacent != upper, "Inventory can select the second column")
			await tap(JOY_BUTTON_DPAD_DOWN)
			await settle()
			var bottom := await focus_ok(app, "inventory down to the short row")
			expect(bottom == first and bottom != adjacent, "Down selects the nearest item on a short final row")
			await shot("inventory-3-short-row", bottom)
			for i in 3:
				await tap(JOY_BUTTON_DPAD_UP)
			var filter := await focus_ok(app, "inventory header filter")
			expect(filter == inventory.catalogue_toggle, "Up from the first category reaches the catalogue toggle")
			await tap(JOY_BUTTON_DPAD_RIGHT)
			var close := await focus_ok(app, "inventory header Close")
			expect(close == inventory.find_child("CloseInventory", true, false), "Right moves from the filter to Close")
			await shot("inventory-4-close-focus", close)
			await tap(JOY_BUTTON_DPAD_DOWN)
			var category := await focus_ok(app, "inventory last category")
			expect(category == inventory.tabs.back(), "Down from Close reaches the last category")
			await tap(JOY_BUTTON_DPAD_UP)
			await tap(JOY_BUTTON_A)
			await settle()
			expect(app.modal == null, "A closes the inventory from the header button")
			continue
		var moved := 0
		var last := first
		for i in 4:
			await tap(JOY_BUTTON_DPAD_DOWN)
			await settle(3)
			var now := await focus_ok(app, "%s down#%d" % [tag, i + 1])
			if now != null and now != last:
				moved += 1
			last = now
		var focusable := 0
		for c in app.modal.find_children("*", "BaseButton", true, false):
			if c.is_visible_in_tree() and not c.disabled and c.focus_mode == Control.FOCUS_ALL:
				focusable += 1
		if focusable > 1:
			expect(moved >= 1, "%s: later D-pad Down moves focus at least once (moved %d of %d focusable)" % [tag, moved, focusable])
		else:
			expect(focusable == 1 and first != null, "%s: single-focusable modal keeps its only control focused" % tag)
		await shot("%s-3-after-down" % tag)
		app._close_modal()
		await settle()
	app.sound.preferred_text_scale = 1
	app._apply_font_scale_tree()
	app.playing = false
	app.queue_free()
	await settle()
	print("MODAL_CONTROLLER_NATIVE checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 or checks == 0 else 0)
