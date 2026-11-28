extends VBoxContainer

const Festival = preload("res://scripts/dragon_boat_festival.gd")
const Course = preload("res://scripts/dragon_boat_course.gd")
const POINT := "dragon_boat_dock"
const PANEL := "DragonBoatPanel"
const LAYOUT := "dragon_boat"
const BOARD_APPROACHES := [Vector2i(30, 24), Vector2i(32, 20), Vector2i(30, 21)]

var app
var course: Control
var status: Label
var feedback: Label
var buttons := {}
var race := {}
var me := {}
var calendar := {}
var _world_time := -1.0
var _elapsed := 0.0
var _pending := 0
var _request := ""
var _heard_beat := -1
var _display_beat := -2
var _race_start := -1.0
var _finished_summary := {}

static func points(snapshot: Dictionary) -> Dictionary:
	if snapshot.get("region_id", "") != Festival.REGION or not snapshot.get("picnic", false):
		return {}
	return {POINT: Vector2(board_cell(snapshot)) + Vector2(0.5, 0.5)}

static func board_cell(snapshot: Dictionary) -> Vector2i:
	var objects: Dictionary = snapshot.get("objects", {})
	if not objects.has("%d,%d" % [Festival.DOCK.x, Festival.DOCK.y]):
		return Festival.DOCK
	# Older islands can have a pump on the dock tile. The notice has its own
	# interaction position on the bank so players can still operate the pump.
	for cell: Vector2i in BOARD_APPROACHES:
		if not objects.has("%d,%d" % [cell.x, cell.y]):
			return cell
	return BOARD_APPROACHES[0]

static func open(app) -> void:
	var column: VBoxContainer = app._open_modal("宜蘭端午・划槳聽鼓", false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	var panel = load("res://scripts/dragon_boat_ui.gd").new()
	panel.name = PANEL
	column.add_child(panel)
	panel.setup(app)
	app._layout_preview.call_deferred()

static func refresh_open(app) -> void:
	if not is_instance_valid(app.modal) or app.modal.get_meta("life_modal_layout", "") != LAYOUT:
		return
	var panel = app.modal.find_child(PANEL, true, false)
	if panel != null:
		panel.refresh(app.session.snapshot)

static func handle_gamepad(app, button: JoyButton) -> bool:
	if not is_instance_valid(app.modal) or app.modal.get_meta("life_modal_layout", "") != LAYOUT:
		return false
	var panel = app.modal.find_child(PANEL, true, false)
	return panel != null and panel._gamepad_pressed(button)

func setup(owner) -> void:
	app = owner
	add_theme_constant_override("separation", 10)
	status = app.label("", 19)
	status.name = "DragonBoatCue"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status)

	course = Course.new()
	course.name = "DragonBoatCourse"
	course.reduced_motion = app.view.reduced_motion
	add_child(course)
	course.custom_minimum_size.y = 198

	feedback = app.modal_feedback
	if not is_instance_valid(feedback):
		feedback = app.label("", 17)
		feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(feedback)

	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 6)
	add_child(row)
	_add_button(row, "paddle", "報名槳手", "join:paddle")
	_add_button(row, "drummer", "報名鼓手", "join:drum")
	_add_button(row, "tour", "自由觀景", "tour_start")
	_add_button(row, "left", "左槳 A", "stroke:left")
	_add_button(row, "right", "右槳 D", "stroke:right")
	_add_button(row, "drum", "擊鼓 Space", "drum")
	_add_button(row, "bank", "回到岸邊", "tour_end")
	_add_button(row, "claim", "領端午木船模型", "claim")
	app.session.action_completed.connect(_completed)
	refresh(app.session.snapshot)
	if not str(me.get("message", "")).is_empty():
		feedback.text = str(me.message)

func _add_button(container: Container, id: String, caption: String, request: String) -> void:
	var button: Button = app.button(caption, _submit.bind(request))
	button.name = "DragonBoat_" + id
	buttons[id] = button
	container.add_child(button)

func refresh(snapshot: Dictionary) -> void:
	var view: Dictionary = snapshot.get(Festival.VIEW_KEY, {})
	race = view.get("race", {})
	me = view.get("me", {})
	calendar = view.get("calendar", {})
	if race.get("phase") == "done" and not str(me.get("role", "")).is_empty():
		_finished_summary = {
			"grade": str(race.get("grade_label", "慢慢划")), "hits": int(me.get("hits", 0)),
			"crew_count": int(race.get("crew_count", 0)), "has_drummer": bool(race.get("has_drummer", false)),
		}
	var now: float = float(snapshot.get("time", 0.0))
	if now != _world_time:
		_world_time = now
		_elapsed = 0.0
	var start: float = float(race.get("start", -1.0))
	if start != _race_start:
		_race_start = start
		_display_beat = -2
		_heard_beat = -1
	if me.get("touring", false):
		course.set_crew(1, false)
		course.present(float(me.get("tour_step", 0)) / float(Festival.TOTAL_BEATS))
	elif not _finished_summary.is_empty():
		_present_crew(_finished_summary)
		course.present(1.0)
	else:
		_present_crew(race)
		if not me.get("in_race", false) and race.get("active", false):
			course.present(float(maxi(0, int(race.get("beat", -1)) + 1)) / float(Festival.TOTAL_BEATS))
	_update_controls()

func _present_crew(state: Dictionary) -> void:
	var count := int(state.get("crew_count", 0))
	var is_drummer := bool(state.get("has_drummer", false))
	course.set_crew(maxi(0, count - int(is_drummer)), is_drummer or count == 1)

func _process(delta: float) -> void:
	if not is_instance_valid(status) or not me.get("in_race", false) or _race_start < 0.0:
		return
	_elapsed = minf(_elapsed + delta, Festival.BEAT)
	_update_controls()

func _update_controls() -> void:
	var touring: bool = me.get("touring", false)
	var racing: bool = me.get("in_race", false)
	var role: String = str(me.get("role", ""))
	var cue: Dictionary = race
	if racing and _race_start >= 0.0:
		cue = Festival.beat_info(_race_start, _world_time + _elapsed)
	var phase: String = str(cue.get("phase", "none"))
	var beat: int = int(cue.get("beat", -1))
	var live: bool = phase in ["stroke", "switch"]
	var offset: float = float(cue.get("offset", 0.0))
	var centered: bool = live and offset >= 0.0 and offset <= Festival.STRONG_WINDOW
	var side: String = str(me.get("tour_side", "")) if touring else str(cue.get("side", ""))
	var target := "左" if side == "left" else "右"
	var can_join: bool = me.get("can_join", false)
	var near_now: bool = _pending == 0
	_set_button("paddle", can_join, near_now)
	_set_button("drummer", can_join and not race.get("has_drummer", false), near_now)
	_set_button("tour", me.get("can_tour", false), near_now)
	var stroke_ready: bool = near_now and (touring or live)
	if int(race.get("beat", -1)) == beat and me.get("submitted_this_beat", false) and not touring:
		stroke_ready = false
	_set_button("left", touring or (racing and role == "paddle"), stroke_ready)
	_set_button("right", touring or (racing and role == "paddle"), stroke_ready)
	_set_button("drum", racing and role == "drum", stroke_ready)
	_set_button("bank", touring, near_now)
	_set_button("claim", me.get("can_claim", false), near_now)
	buttons.left.text = "左槳 LB" if app.controller_navigation else "左槳 A"
	buttons.right.text = "右槳 RB" if app.controller_navigation else "右槳 D"
	buttons.drum.text = "擊鼓 X" if app.controller_navigation else "擊鼓 Space"

	var caption := "正式活動在夏 4–6 日。夏 7 日起可在河岸公告牌補辦。"
	if touring:
		caption = "觀景  %d / %d     下一槳：%s" % [me.get("tour_step", 0), Festival.TOTAL_BEATS, target]
	elif racing and phase == "ready":
		caption = "準備上船   %d     聽到鼓聲再動作" % int(cue.get("countdown", 1))
	elif racing and live:
		var leg: Dictionary = Festival.cue(beat)
		var instruction := "擊鼓" if role == "drum" else "換%s槳" % target if phase == "switch" else "%s槳" % target
		caption = "%s   %s   %d / %d" % ["◎ 鼓點" if centered else "○ 等鼓點", instruction, beat + 1, Festival.TOTAL_BEATS]
		caption += "   ·   " + str(leg.get("name", ""))
		if _display_beat != beat:
			_display_beat = beat
			course.present(float(beat + 1) / float(Festival.TOTAL_BEATS))
		if _heard_beat != beat and offset >= 0.0:
			_heard_beat = beat
			app.sound.play_dragon_drum()
			course.show_drumbeat()
	elif not _finished_summary.is_empty():
		caption = "%s   ·   命中 %d 拍" % [_finished_summary.grade, _finished_summary.hits]
		if me.get("claimed", false):
			caption += "   ·   已收藏船模"
	elif race.get("active", false):
		caption = "河岸觀賽  ·  %d 人在船上  ·  %d / %d 拍" % [
			race.get("crew_count", 0), maxi(0, int(race.get("beat", -1)) + 1), Festival.TOTAL_BEATS,
		]
	elif can_join:
		caption = "補辦端午   ·   可報名或自由觀景" if calendar.get("phase") == "replay" else "夏季端午正場   ·   可報名或自由觀景"
	if status.text != caption:
		status.text = caption
		status.add_theme_color_override("font_color", Color("8c4d21") if centered else Color("303e32"))

func _set_button(id: String, shown: bool, enabled: bool) -> void:
	var button: Button = buttons[id]
	button.visible = shown
	button.disabled = not enabled

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var keys := {KEY_A: ["left", "stroke:left"], KEY_D: ["right", "stroke:right"], KEY_SPACE: ["drum", "drum"]}
	var input: Array = keys.get(event.physical_keycode if event.physical_keycode != 0 else event.keycode, [])
	if input.is_empty():
		return
	var button: Button = buttons.get(input[0])
	if is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled:
		get_viewport().set_input_as_handled()
		_submit(input[1])

func _gamepad_pressed(button: JoyButton) -> bool:
	var controls := {
		JOY_BUTTON_LEFT_SHOULDER: ["left", "stroke:left"],
		JOY_BUTTON_RIGHT_SHOULDER: ["right", "stroke:right"],
		JOY_BUTTON_X: ["drum", "drum"],
	}
	var control: Array = controls.get(button, [])
	if control.is_empty():
		return false
	var target: Button = buttons[control[0]]
	if not target.is_visible_in_tree():
		return false
	_update_controls()
	if not target.disabled:
		_submit(control[1])
	return true

func _submit(request: String) -> void:
	if _pending != 0:
		return
	_request = request.replace("stroke:", "tour_stroke:") if me.get("touring", false) and request.begins_with("stroke:") else request
	_pending = app.session.counter + 1
	if request in ["join:paddle", "join:drum", "tour_start"]:
		_finished_summary.clear()
		course.present(0.0)
	feedback.text = ""
	app.session.perform(Festival.ACTION, Festival.DOCK, _request)
	_update_controls()

func _completed(sequence: int, action: String, result: Dictionary) -> void:
	if action != Festival.ACTION or sequence != _pending:
		return
	_pending = 0
	feedback.text = str(result.get("message", "動作未完成，請再試一次。"))
	if result.get("ok", false):
		app.sound.cancel_pending_action()
		if _request.begins_with("tour_stroke:"):
			course.present(float(result.get("step", 0)) / float(Festival.TOTAL_BEATS), 0.8, _request.get_slice(":", 1))
			app.sound.play_cue("dragon_paddle")
		elif _request.begins_with("stroke:") and result.get("grade", "") != "wrong_side":
			course.present(float(int(result.get("beat", -1)) + 1) / float(Festival.TOTAL_BEATS), 1.0, _request.get_slice(":", 1))
			app.sound.play_cue("dragon_paddle")
		elif _request == "drum":
			course.show_drumbeat()
			app.sound.play_cue("dragon_drum")
		elif _request == "claim":
			app.sound.play_cue("reward")
	refresh(app.session.snapshot)
