extends RefCounted
## 望安七夕星光夜（團團島）。規則在 World／session，這裡只讀快照 "own_wangan_star_night"，
## 並對 venue.cell_for(snapshot) 送既有動作 "wangan_star_night"：
##   "mark:<row>:<choice>"（皆從 0 起算）　"claim"
## open(app, overview=false)：overview=true 是日曆／地圖的說明頁（只有時間與路線，沒有任何遠端動作）；
## 在星台旁開啟則是觀星畫面：看星是被動的，只有「目前這一列」的三個選項可按。
## 白天／室內（雨天）改畫紙星圖，不依賴動態；縮減動態時畫面完全靜止。
const Event := preload("res://scripts/wangan_star_night.gd")
const Venue := preload("res://scripts/wangan_star_night_venue.gd")
const Art = preload("res://scripts/wangan_star_night_art.gd")
const Xinghe = preload("res://scripts/lanyang_life_art.gd")

const LAYOUT := "wangan_star_night"
const ACTION := "wangan_star_night"
const KEY := "own_wangan_star_night"
const OVERVIEW_META := "wsn_overview"
const SELECTED := "wsn_selected"
const PENDING := "wsn_pending"
const PAYLOAD := "wsn_payload"
const PENDING_TIMEOUT := 8.0
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"
const SCENE := "WanganStarNightScene"
const SHOW_MINUTE := 19 * 60
const INK := Color("303e32")

# ------------------------------------------------------------ pure helpers --

static func title() -> String:
	return Event.TITLE

static func state(s: Dictionary) -> Dictionary:
	var v: Variant = s.get(KEY, {})
	return v if v is Dictionary else {}

static func clues_of(s: Dictionary) -> Array:
	var v: Variant = state(s).get("clues", [])
	return v if v is Array else []

static func choices_of(s: Dictionary) -> Array:
	var v: Variant = state(s).get("choices", [])
	return v if v is Array else []

static func marks_of(s: Dictionary) -> Array:
	var v: Variant = state(s).get("marks", [])
	return v if v is Array else []

## 目前選取的列：第一條還沒記下的線索；全部完成回 -1。
static func current_row(s: Dictionary) -> int:
	var marks := marks_of(s)
	for i in 3:
		if i >= marks.size() or not marks[i]:
			return i
	return -1

static func mark_extra(row: int, choice: int) -> String:
	return "mark:%d:%d" % [row, choice]

static func allowed(s: Dictionary, extra: String) -> bool:
	var page := state(s)
	if extra == "claim":
		return bool(page.get("can_claim", false)) and not bool(page.get("claimed", false))
	if not bool(page.get("can_mark", false)):
		return false
	var marks := marks_of(s)
	for row in marks.size():
		if marks[row]:
			continue
		for choice in mini(choices_of(s).size(), 3):
			if extra == mark_extra(row, choice):
				return true
	return false

static func clock(minute: int) -> String:
	minute = posmod(minute, 1440)
	return "%02d:%02d" % [minute / 60, minute % 60]

static func status_text(s: Dictionary) -> String:
	var page := state(s)
	if bool(page.get("can_claim", false)):
		return "三顆星都記下了。帶一張手繪星圖回家吧。"
	var minute := int(page.get("minute", 0))
	if bool(page.get("indoor", false)):
		return "白天補畫，用紙星圖找星位。" if page.get("phase") == "replay" else "南岸有陣雨，改到觀星棚畫紙星圖。"
	if page.get("claimed", false) and current_row(s) < 0:
		return "望安手繪星圖已領取。可以留在這裡再看一會兒。"
	if str(page.get("phase", "")) == "replay":
		return "白天彩排：用紙星圖認認星座，晚上不會再考你。"
	if minute < SHOW_MINUTE:
		return "星光秀 19:00 開始，現在先看看星圖就好。"
	if not bool(page.get("watching", false)):
		return "靠近星台，抬頭看海上的星光。"
	return "抬頭看星，想記下哪一顆再選。" if current_row(s) >= 0 else "今晚的星都看過了。"

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta(OVERVIEW_META)

static func _overview(app) -> bool:
	return bool(app.modal.get_meta(OVERVIEW_META, false)) if is_open(app) else false

static func open(app, overview: bool = false) -> void:
	var body: VBoxContainer = app._open_modal(title(), false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(OVERVIEW_META, overview)
	body.add_theme_constant_override("separation", 6)
	var scene := Scene.new()
	scene.name = SCENE
	body.add_child(scene)
	_label(app, body, "WanganStarNightStatus", 18, false)
	if overview:
		_label(app, body, "WanganStarNightTimes", 16, false)
		_label(app, body, "WanganStarNightWay", 15, true)
	else:
		var host_row := HBoxContainer.new()
		host_row.add_theme_constant_override("separation", 8)
		body.add_child(host_row)
		var host := TextureRect.new()
		host.texture = Xinghe.portrait()
		host.custom_minimum_size = Vector2(42, 42)
		host.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		host.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		host.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		host_row.add_child(host)
		_label(app, host_row, "WanganStarNightClue", 16, false).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tabs := HBoxContainer.new()
		tabs.add_theme_constant_override("separation", 8)
		body.add_child(tabs)
		for i in 3:
			_button(app, tabs, "WanganStarNightClueTab%d" % i, "星位 %d" % (i + 1), _select_row.bind(app, i))
	var acts := HFlowContainer.new()
	acts.name = "WanganStarNightActions"
	acts.add_theme_constant_override("h_separation", 8)
	acts.add_theme_constant_override("v_separation", 6)
	body.add_child(acts)
	if overview:
		if app.has_method("_calendar_open_route"):
			_button(app, acts, "WanganStarNightRoute", "查看步行路線", _route.bind(app))
	else:
		for c in 3:
			_button(app, acts, "WanganStarNightChoice%d" % c, "", _send.bind(app, c))
		_button(app, acts, "WanganStarNightClaim", "領取星光紀念", _send_claim.bind(app))
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.call_deferred(app)

static func _label(app, parent: Node, id: String, size: int, dim: bool) -> Label:
	var l: Label = app.label("", size)
	l.name = id
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if dim:
		l.add_theme_color_override("font_color", INK)
	parent.add_child(l)
	return l

static func _button(app, parent: Node, id: String, caption: String, callback: Callable) -> Button:
	var b: Button = app.button(caption, callback)
	b.name = id
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 32)
	b.add_theme_font_size_override("font_size", 16)
	parent.add_child(b)
	return b

## 置中、高度跟內容；1024×640 @125% 時外框內可捲動，不會溢出。
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(620.0, bounds.x - 24.0)
	var cap := bounds.y - 16.0
	var height := minf(cap, 440.0)
	modal.size.x = width
	var outer := modal.find_child("ModalScroll", true, false) as Control
	var content := modal.find_child("ModalContent", true, false) as Control
	if outer != null and content != null:
		var chrome: float = modal.get_combined_minimum_size().y - outer.get_combined_minimum_size().y
		height = minf(cap, chrome + content.get_combined_minimum_size().y + 2.0)
	modal.size = Vector2(width, height)
	modal.position = Vector2(floorf((bounds.x - width) / 2.0), floorf((bounds.y - height) / 2.0))

# ------------------------------------------------------------------ actions --

static func _cell(app) -> Vector2i:
	return Venue.cell_for(app.session.snapshot)

static func _send_claim(app) -> void:
	_submit(app, "claim")

static func _send(app, choice: int) -> void:
	_submit(app, mark_extra(_selected_row(app, app.session.snapshot), choice))

static func _selected_row(app, snapshot: Dictionary) -> int:
	var row := int(app.modal.get_meta(SELECTED, -1))
	var marks := marks_of(snapshot)
	if row >= 0 and row < marks.size() and not marks[row]:
		return row
	return current_row(snapshot)

static func _select_row(app, row: int) -> void:
	app.modal.set_meta(SELECTED, row)
	refresh(app)

static func _submit(app, extra: String) -> void:
	if not is_open(app) or _overview(app) or app.modal.has_meta(PENDING):
		return
	if not allowed(app.session.snapshot, extra):
		refresh(app)
		return
	var sequence: int = app.session.counter + 1
	app.modal.set_meta(PENDING, sequence)
	app.modal.set_meta(PAYLOAD, extra)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = ""
	if int(app.session.perform(ACTION, _cell(app), extra)) == 0:
		_clear_pending(app, sequence)
	else:
		app.get_tree().create_timer(PENDING_TIMEOUT).timeout.connect(_expire.bind(app, sequence))
	refresh(app)

static func _clear_pending(app, sequence: int) -> void:
	if is_open(app) and int(app.modal.get_meta(PENDING, 0)) == sequence:
		app.modal.remove_meta(PENDING)
		app.modal.remove_meta(PAYLOAD)

static func _expire(app, sequence: int) -> void:
	if not is_instance_valid(app) or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	_clear_pending(app, sequence)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = DEFAULT_FAIL
	refresh(app)

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != ACTION or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	var payload := str(app.modal.get_meta(PAYLOAD, ""))
	_clear_pending(app, sequence)
	var ok := bool(result.get("ok", false))
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = str(result.get("message", "" if ok else DEFAULT_FAIL))
	if ok and app.sound:
		app.sound.play_cue("reward" if payload == "claim" else "warm_lantern")
	refresh(app)

static func _route(app) -> void:
	if is_open(app) and app.has_method("_calendar_open_route"):
		app._calendar_open_route(LAYOUT, "home")

static func refresh_open(app) -> void:
	if is_open(app):
		refresh(app)

# ------------------------------------------------------------------ updates --

static func _node(app, id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_open(app) else null

static func _text(app, id: String, value: String) -> void:
	var l := _node(app, id) as Label
	if l != null:
		l.text = value

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var page := state(s)
	var overview := _overview(app)
	var indoor := bool(page.get("indoor", false))
	var minute := int(page.get("minute", 0))
	var marks := marks_of(s)
	var line := status_text(s)
	_text(app, "WanganStarNightStatus", line)
	if overview:
		_text(app, "WanganStarNightTimes", "夏 7 日　18:00–23:00　（19:00 星光秀）\n夏 8–9 日　08:00–20:00　（白天彩排）")
		var target := Venue.route_target(s)
		var place := str(target.get("name", "望安南岸"))
		_text(app, "WanganStarNightWay", "往%s集合。找齊星位可領手繪星圖，也可以只來看星星。" % place)
	else:
		var clues := clues_of(s)
		var row := _selected_row(app, s)
		var pending: bool = app.modal.has_meta(PENDING)
		for i in 3:
			var found := i < marks.size() and bool(marks[i])
			var tab := _node(app, "WanganStarNightClueTab%d" % i) as Button
			tab.text = "%s星位 %d" % ["✓ " if found else ("▸ " if i == row else ""), i + 1]
			tab.disabled = pending or found or not bool(page.get("can_mark", false))
		var lead := str(clues[row]) if row >= 0 and row < clues.size() else "三個星位都找到了。"
		_text(app, "WanganStarNightClue", "星禾　「%s」" % lead)
		var choices := choices_of(s)
		for c in 3:
			var b := _node(app, "WanganStarNightChoice%d" % c) as Button
			if b == null:
				continue
			b.text = str(choices[c]) if c < choices.size() else ""
			b.visible = row >= 0 and c < choices.size()
			b.disabled = pending or not allowed(s, mark_extra(maxi(row, 0), c))
		var claim := _node(app, "WanganStarNightClaim") as Button
		claim.visible = bool(page.get("can_claim", false)) and not bool(page.get("claimed", false))
		claim.disabled = pending
	var acts := _node(app, "WanganStarNightActions")
	acts.visible = false
	for child in acts.get_children():
		acts.visible = acts.visible or (child as Control).visible
	var scene := _node(app, SCENE) as Scene
	if scene != null:
		scene.reduced_motion = bool(app.view.reduced_motion)
		scene.present(Art.mode_for(minute, indoor), marks, line, -1 if overview else _selected_row(app, s))
	app._layout_preview.call_deferred()
	_focus(app)

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
		return
	for b in app.modal.find_children("WanganStarNight*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return

# -------------------------------------------------------------------- scene --

class Scene extends Control:
	const HEIGHT := 112.0
	var reduced_motion := false
	var mode := "day"
	var marks: Array = []
	var selected := -1
	var _t := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(0, HEIGHT)
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		set_process(false)

	func present(new_mode: String, new_marks: Array, label: String, selected_row: int) -> void:
		mode = new_mode
		marks = new_marks
		selected = selected_row
		set("accessibility_description", label)
		tooltip_text = label
		set_process(mode == "night" and not reduced_motion)
		queue_redraw()

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		Art.draw(self, Vector2(size.x, HEIGHT), mode, marks, _t, reduced_motion, selected)
