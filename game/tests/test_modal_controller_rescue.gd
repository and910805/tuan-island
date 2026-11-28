extends SceneTree
## T074/T092: a modal opened by keyboard/mouse (controller_navigation=false) leaves GUI focus empty.
## Godot's built-in D-pad navigation does nothing without a focus owner, so a player who then
## picks up the pad is stuck (B still closes). The first D-pad press must land focus in the modal.
## Success line: MODAL_CONTROLLER_RESCUE checks=N failures=0 (checks=0 is a failure).
## godot --headless --path game --script res://tests/test_modal_controller_rescue.gd

const World = preload("res://scripts/world.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	create_timer(60.0).timeout.connect(func():
		print("MODAL_CONTROLLER_RESCUE timeout checks=%d failures=%d" % [checks, failures])
		quit(2))
	call_deferred("run")

func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL " + message)

func joy(button: JoyButton, pressed: bool) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = 0
	event.button_index = button
	event.pressed = pressed
	return event

func tap(button: JoyButton) -> void:
	root.push_input(joy(button, true))
	root.push_input(joy(button, false))
	await process_frame

func settle(frames: int = 4) -> void:
	for i in frames:
		await process_frame

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 800)
	var app = load("res://main.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	await settle()
	app.bindings.load_preferences("user://modal-rescue-never-written-%d.cfg" % Time.get_ticks_usec())
	var world = World.new()
	world.add_player("tester", "島民")
	app.session.snapshot = world.state
	app.session.own_id = "tester"
	app.session.world = world
	app.session.peers[1] = "tester"
	app.session.set_physics_process(false)
	if app.sound:
		app.sound.volume = 0.0
	app.playing = true
	app.menu.hide()
	app.hud.show()
	await settle()
	for entry in [["build", "_build_menu"], ["chapter", "_chapter_menu"]]:
		app.controller_navigation = false
		app.call(entry[1])
		await settle()
		expect(app.modal != null, "%s: keyboard-opened modal exists" % entry[0])
		if app.modal == null:
			continue
		var before := root.gui_get_focus_owner()
		expect(before == null or not app.modal.is_ancestor_of(before), "%s: precondition, no focus inside modal" % entry[0])
		await tap(JOY_BUTTON_DPAD_DOWN)
		await settle()
		var after := root.gui_get_focus_owner()
		expect(after != null and app.modal != null and app.modal.is_ancestor_of(after), "%s: first D-pad press focuses a control in the modal" % entry[0])
		expect(app.controller_navigation, "%s: joypad press marks controller navigation" % entry[0])
		app._close_modal()
		await settle()
	app.playing = false
	app.queue_free()
	await settle()
	print("MODAL_CONTROLLER_RESCUE checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 or checks == 0 else 0)
