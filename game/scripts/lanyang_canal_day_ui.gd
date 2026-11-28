extends RefCounted
## 蘭陽渠水節（團團島，虛構活動）。規則在 World／session，這裡只讀快照 "own_lanyang_canal_day"，
## 並對 Venue.cell_for(snapshot, site) 送既有動作 "lanyang_canal_day"：
##   "gate:<id>"（只在對應的 gate<id> 站點、且 next_gate == id 時）　"claim"（只在 board、可領取時）
## open(app, site="board", overview=false)：overview=true 是日曆說明頁（路線縮圖、條件、時間，無遠端動作）。
## 夜間 19:00 後在 board 可被動欣賞燈影倒映；縮減動態時畫面完全靜止。
const Venue := preload("res://scripts/lanyang_canal_day_venue.gd")
const Art = preload("res://scripts/lanyang_canal_day_art.gd")
const Life = preload("res://scripts/lanyang_life_art.gd")

const LAYOUT := "lanyang_canal_day"
const ACTION := "lanyang_canal_day"
const KEY := "own_lanyang_canal_day"
const TITLE := Venue.Event.TITLE
const OVERVIEW_META := "lcd_overview"
const SITE_META := "lcd_site"
const PENDING := "lcd_pending"
const PAYLOAD := "lcd_payload"
const PENDING_TIMEOUT := 8.0
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"
const SCENE := "LanyangCanalDayScene"
const INK := Color("303e32")
const GATE_NAMES := ["圳頭閘", "分水閘", "田尾閘"]
const GATE_STORIES := [
	"這座渠頭水門，是一群撐竹篙的鄰居輪流看顧的。誰先到，誰就先清開落葉。",
	"渠中這座，由住在轉彎處的人家管。他們說水走到這裡會喘口氣，要輕輕開。",
	"渠尾水門最後守著田。管門的人要等每塊田都喝到水，才肯把木閂放下。",
]

# ------------------------------------------------------------ pure helpers --

static func title() -> String:
	return TITLE

static func state(s: Dictionary) -> Dictionary:
	var v: Variant = s.get(KEY, {})
	return v if v is Dictionary else {}

static func next_gate(s: Dictionary) -> int:
	return clampi(int(state(s).get("next_gate", 0)), 0, 3)

static func gate_extra(id: int) -> String:
	return "gate:%d" % id

static func site_gate(site: String) -> int:
	if site.length() == 5 and site.begins_with("gate") and site[4] in ["0", "1", "2"]:
		return int(site[4])
	return -1

static func allowed(s: Dictionary, site: String, extra: String) -> bool:
	var page := state(s)
	if extra == "claim":
		return site == "board" and bool(page.get("can_claim", false)) and not bool(page.get("claimed", false))
	var g := site_gate(site)
	return g >= 0 and page.get("phase") in ["open","replay"] and extra == gate_extra(g) and next_gate(s) == g

static func clock(minute: int) -> String:
	minute = posmod(minute, 1440)
	return "%02d:%02d" % [minute / 60, minute % 60]

static func status_text(s: Dictionary, site: String) -> String:
	var page := state(s)
	var ng := next_gate(s)
	if bool(page.get("claimed", false)):
		return "已領過木製水閘模型，還能沿圳走走或賞燈。"
	if bool(page.get("can_claim", false)):
		return "三座水門都開好了。回告示板領紀念吧。" if site != "board" else "三座水門都開好了，可以領取紀念。"
	if site == "board":
		if bool(page.get("watching",false)):
			return "田邊亮燈了，坐在橋邊看水面的倒影吧。"
		if ng >= 3:
			return "水已經流到渠尾。"
		return "下一站：%s。沿著水路走過去。" % GATE_NAMES[ng]
	var g := site_gate(site)
	if g < 0:
		return ""
	if ng == g:
		return "輪到這座水門了，慢慢拉開閘板。"
	if ng > g:
		return "這座水門已經開好，水順利流過去了。"
	return "還沒輪到這裡，先去%s。" % GATE_NAMES[clampi(ng, 0, 2)]

static func schedule_text() -> String:
	return "春 5 日　發出邀請\n春 6 日　09:00–23:00 水節（19:00 燈影倒映）\n春 7–8 日　09:00–19:00 個人重溫（白天）"

static func requirement_text() -> String:
	return "完成水圳回憶並在橋邊立起紀念牌後開放。依序走到圳頭、分水與田尾三道閘，再回集合處。"

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta(OVERVIEW_META)

static func _overview(app) -> bool:
	return bool(app.modal.get_meta(OVERVIEW_META, false)) if is_open(app) else false

static func _site(app) -> String:
	return str(app.modal.get_meta(SITE_META, "board")) if is_open(app) else "board"

static func open(app, site: String = "board", overview: bool = false) -> void:
	if site != "board" and site_gate(site) < 0:
		site = "board"
	var body: VBoxContainer = app._open_modal(title(), false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(OVERVIEW_META, overview)
	app.modal.set_meta(SITE_META, site)
	body.add_theme_constant_override("separation", 6)
	var scene := Scene.new()
	scene.name = SCENE
	body.add_child(scene)
	_label(app, body, "LanyangCanalDayStatus", 18, false)
	if overview:
		_label(app, body, "LanyangCanalDayTimes", 16, false)
		_label(app, body, "LanyangCanalDayNeeds", 15, true)
		_label(app, body, "LanyangCanalDayWay", 15, true)
	else:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		body.add_child(row)
		var host := TextureRect.new()
		host.texture = Life.portrait()
		host.custom_minimum_size = Vector2(42, 42)
		host.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		host.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		host.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		row.add_child(host)
		_label(app, row, "LanyangCanalDayVoice", 16, false).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var acts := HFlowContainer.new()
	acts.name = "LanyangCanalDayActions"
	acts.add_theme_constant_override("h_separation", 8)
	acts.add_theme_constant_override("v_separation", 6)
	body.add_child(acts)
	if not overview:
		_button(app, acts, "LanyangCanalDayGate", "開啟水門", _send_gate.bind(app))
		_button(app, acts, "LanyangCanalDayClaim", "領取水節紀念", _send_claim.bind(app))
	if overview or site == "board":
		_button(app, acts, "LanyangCanalDayRoute", "查看路線", _route.bind(app))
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
	return Venue.cell_for(app.session.snapshot, _site(app))

static func _send_claim(app) -> void:
	_submit(app, "claim")

static func _send_gate(app) -> void:
	var g := site_gate(_site(app))
	if g >= 0:
		_submit(app, gate_extra(g))

static func _submit(app, extra: String) -> void:
	if not is_open(app) or _overview(app) or app.modal.has_meta(PENDING):
		return
	if not allowed(app.session.snapshot, _site(app), extra):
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
		app.sound.play_cue("reward" if payload == "claim" else "water_chime")
	refresh(app)

static func _route(app) -> void:
	if is_open(app) and app.has_method("_calendar_open_route"):
		app._calendar_open_route(Venue.Event.KEY, Venue.REGION)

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
	var site := _site(app)
	var minute := int(page.get("minute", 0))
	var phase := str(page.get("phase", ""))
	var ng := next_gate(s)
	var progress := ng
	var line := status_text(s, site)
	if overview:
		line = "沿圳開三道閘，看水慢慢流進秧田。"
		_text(app, "LanyangCanalDayStatus", line)
		_text(app, "LanyangCanalDayTimes", schedule_text())
		_text(app, "LanyangCanalDayNeeds", requirement_text())
		var target := Venue.route_target(s)
		_text(app, "LanyangCanalDayWay", "圳頭 → 分水 → 田尾 → 橋邊集合處。地圖會標出%s。" % str(target.get("name", "蘭陽西岸")))
	else:
		_text(app, "LanyangCanalDayStatus", line)
		var g := site_gate(site)
		var voice := "星禾　「阿泉伯說過，水要慢慢放，才看得清哪一畦還沒喝到。」"
		if g >= 0:
			voice = "星禾　「阿泉伯說，%s」" % GATE_STORIES[g]
		_text(app, "LanyangCanalDayVoice", voice)
		var pending: bool = app.modal.has_meta(PENDING)
		var gate := _node(app, "LanyangCanalDayGate") as Button
		gate.text = "開啟%s" % GATE_NAMES[g] if g >= 0 else "開啟水門"
		gate.visible = g >= 0 and ng == g
		gate.disabled = pending or not allowed(s, site, gate_extra(maxi(g, 0)))
		var claim := _node(app, "LanyangCanalDayClaim") as Button
		claim.visible = allowed(s, site, "claim")
		claim.disabled = pending
		var route := _node(app, "LanyangCanalDayRoute") as Button
		if route != null:route.visible = ng < 3 and phase in ["open","replay"]
	var acts := _node(app, "LanyangCanalDayActions")
	acts.visible = false
	for child in acts.get_children():
		acts.visible = acts.visible or (child as Control).visible
	var scene := _node(app, SCENE) as Scene
	if scene != null:
		scene.reduced_motion = bool(app.view.reduced_motion)
		var reflect := not overview and site == "board" and bool(page.get("watching",false))
		scene.present(Art.mode_for(minute, phase), progress, ng, reflect, line)
	app._layout_preview.call_deferred()
	_focus(app)

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
		return
	for b in app.modal.find_children("LanyangCanalDay*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return

# -------------------------------------------------------------------- scene --

class Scene extends Control:
	const HEIGHT := 128.0
	var reduced_motion := false
	var mode := "day"
	var progress := 0
	var next_gate := 0
	var reflect := false
	var _t := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(0, HEIGHT)
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		set_process(false)

	func present(new_mode: String, new_progress: int, new_next: int, new_reflect: bool, label: String) -> void:
		mode = new_mode
		progress = new_progress
		next_gate = new_next
		reflect = new_reflect
		set("accessibility_description", label)
		tooltip_text = label
		set_process(not reduced_motion and (progress > 0 or reflect))
		queue_redraw()

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		Art.draw(self, Vector2(size.x, HEIGHT), mode, progress, next_gate, 0.0 if reduced_motion else _t, reduced_motion, reflect)
