extends RefCounted
## 澎湖吉貝「退潮巡滬日」事件頁（規則與進度在伺服器／快照 own_jibei_weir_day，這裡只讀快照、
## 送 "jibei_weir_day" 動作）。open(app, station) 由世界裡的各站打開，只顯示該站能做的事：
##  board 加入／看潮 watch／領取 claim／重來 restart（也說明實地與模型的差別、共同紀錄）；
##  model 模型桌 inspect:0..2（漲潮或下雨時看）；field0..2 滬邊實地 inspect:<該站路線>（退潮且沒下雨時看）。
## 格子取 World.JIBEI_VENUE.CELLS[station]。
## 一頁：畫面（滬、潮水、路線旗）→ 提示與潮況 → 三條路線的共同紀錄 → 阿滬的話 → 目前能按的按鈕。
## 結構只建一次，refresh() 依快照改文字與可見性；縮減動態時潮水直接畫最後一格。
const World = preload("res://scripts/world.gd")
const Art = preload("res://scripts/jibei_weir_day_art.gd")

const LAYOUT := "jibei_weir_day"
const ACTION := "jibei_weir_day"
const KEY := "own_jibei_weir_day"
const TITLE := "澎湖吉貝・退潮巡滬日"
const SCENE := "JibeiScene"
const INK := Color("303e32")
const WARN := Color("9c4b32")
const GOOD := Color("3e664b")
const PENDING := "jibei_pending"
const PAYLOAD := "jibei_payload"
const STATION := "jibei_station"
const STATIONS := ["board", "model", "field0", "field1", "field2"]
const STAGES := ["idle", "survey", "ready", "watched"]
const ROUTES := ["滬牆", "滬口", "滬內水窪"]
const HOW := {"": "還沒記錄", "field": "實地看過 ✓", "model": "看模型記下 ✓"}
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"

# ------------------------------------------------------------ pure helpers --

static func state(s: Dictionary) -> Dictionary:
	var m: Variant = s.get(KEY, {})
	return m if m is Dictionary else {}

static func stage_of(s: Dictionary) -> String:
	var v := str(state(s).get("stage", "idle"))
	return v if v in STAGES else "idle"

static func norm_station(station: String) -> String:
	return station if station in STATIONS else "board"

## 這一刻只能看模型（漲潮或下雨），否則到滬邊實地看。
static func model_day(s: Dictionary) -> bool:
	return bool(state(s).get("model", false))

static func records(s: Dictionary) -> Array:
	var v: Variant = state(s).get("stations", [])
	var out: Array = ["", "", ""]
	if v is Array:
		for i in mini(3, (v as Array).size()):
			var t := str(v[i])
			out[i] = t if t in ["field", "model"] else ""
	return out

static func recorded_count(s: Dictionary) -> int:
	var n := 0
	for r in records(s):
		if str(r) != "":
			n += 1
	return n

static func inspect_extra(i: int) -> String:
	return "inspect:%d" % i

## 該站負責哪一條路線：field0..2 → 0..2，其他 → -1。
static func field_index(station: String) -> int:
	station = norm_station(station)
	return int(station.substr(5)) if station.begins_with("field") else -1

static func route_text(s: Dictionary, i: int) -> String:
	return "%s　%s" % [ROUTES[i], HOW[str(records(s)[i])]]

## 這一步在這個站現在能不能做。
static func allowed(s: Dictionary, extra: String, station: String) -> bool:
	station = norm_station(station)
	var m := state(s)
	var joined := bool(m.get("joined", false))
	var stage := stage_of(s)
	var earned := bool(m.get("earned", false))
	var claimed := bool(m.get("claimed", false))
	match extra:
		"join":
			return station == "board" and not joined
		"watch":
			return station == "board" and joined and stage == "ready"
		"claim":
			return station == "board" and earned and not claimed
		"restart":
			return station == "board" and joined and stage == "watched" and (not earned or claimed)
	var parts := extra.split(":")
	if parts.size() != 2 or parts[0] != "inspect" or not parts[1].is_valid_int():
		return false
	var i := int(parts[1])
	if i < 0 or i > 2 or not joined or stage != "survey" or str(records(s)[i]) != "":
		return false
	if station == "model":
		return model_day(s)
	return station == "field%d" % i and not model_day(s)

## 一行提示。
static func status_text(s: Dictionary, station: String) -> Array:
	station = norm_station(station)
	var m := state(s)
	var joined := bool(m.get("joined", false))
	var earned := bool(m.get("earned", false))
	var claimed := bool(m.get("claimed", false))
	var wet := model_day(s)
	if not joined:
		return ["退潮的灘上，石滬會露出來。到告示板加入巡滬。" if station == "board" else "先回告示板加入巡滬。", INK]
	match stage_of(s):
		"survey":
			var left := 3 - recorded_count(s)
			if station == "model":
				if wet:
					return ["現在可以用模型觀察，還差 %d 處。" % left, INK]
				return ["現在退潮，可以到滬邊實地看，還差 %d 條。" % left, WARN]
			var f := field_index(station)
			if f >= 0:
				if wet:
					return ["現在看不到滬，請到模型桌。", WARN]
				if str(records(s)[f]) != "":
					return ["這條路線記好了，換別條走。", GOOD]
				return ["在這裡看一看滬石，再記下來。", INK]
			return ["三條路線都看過，再回來看潮。還差 %d 條。" % left, INK]
		"ready":
			return ["三條都記好了，在告示板看潮吧。" if station == "board" else "三條都記好了，回告示板看潮。", GOOD]
		"watched":
			if earned and not claimed:
				return ["阿滬準備了小禮給你。", GOOD]
			if claimed:
				return ["今天的巡滬完成了，可以再走一次。", GOOD]
			return ["今天的巡滬完成了。", GOOD]
	return ["退潮的灘上，石滬會露出來。", INK]

## 告示板上的說明：實地與模型怎麼分、紀錄是共用的。
static func explain_text() -> String:
	return "退潮且沒下雨：到滬邊實地看。漲潮或下雨：到模型桌看。兩種都記進同一份共同紀錄。"

static func story_text(s: Dictionary) -> String:
	match stage_of(s):
		"survey", "ready":
			return "阿滬　「阿公說，三條路都走過，才算認得這座滬。」"
		"watched":
			return "阿滬　「潮水一回來，魚就跟著進滬了。阿公都等這一刻。」"
	return "阿滬　「小時候阿公帶我走滬，說潮退了，石頭會自己講話。」"

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout", "") == LAYOUT

static func _station(app) -> String:
	return str(app.modal.get_meta(STATION, "board")) if is_open(app) else "board"

static func open(app, station: String = "board") -> void:
	station = norm_station(station)
	var body: VBoxContainer = app._open_modal(TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(STATION, station)
	body.add_theme_constant_override("separation", 6)
	var scene: Control = Art.new()
	scene.name = SCENE
	scene.set("reduced_motion", bool(app.view.reduced_motion))
	body.add_child(scene)
	var status: Label = app.label("", 17)
	status.name = "JibeiStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(status)
	var tide: Label = app.label("", 15)
	tide.name = "JibeiTide"
	tide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(tide)
	var explain: Label = app.label(explain_text(), 15)
	explain.name = "JibeiExplain"
	explain.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(explain)
	var record: Label = app.label("", 15)
	record.name = "JibeiRecord"
	record.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(record)
	for i in 3:
		var row := HBoxContainer.new()
		row.name = "JibeiRoute_%d" % i
		row.add_theme_constant_override("separation", 8)
		body.add_child(row)
		var label: Label = app.label("", 15)
		label.name = "JibeiRouteText_%d" % i
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		_button(app, row, "JibeiInspect%d" % i, "查看", inspect_extra(i))
	var story: Label = app.label("", 15)
	story.name = "JibeiStory"
	story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story.tooltip_text = "虛構居民阿滬的回憶"
	body.add_child(story)
	var actions := HFlowContainer.new()
	actions.name = "JibeiActions"
	actions.add_theme_constant_override("h_separation", 8)
	actions.add_theme_constant_override("v_separation", 6)
	body.add_child(actions)
	_button(app, actions, "JibeiJoin", "加入巡滬", "join")
	_button(app, actions, "JibeiWatch", "看潮水漲回來", "watch")
	_button(app, actions, "JibeiClaim", "領小禮", "claim")
	_button(app, actions, "JibeiRestart", "再巡一次", "restart")
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.call_deferred(app)

static func _button(app, parent: Node, id: String, caption: String, extra: String) -> Button:
	var b: Button = app.button(caption, _send.bind(app, extra))
	b.name = id
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 32)
	b.add_theme_font_size_override("font_size", 16)
	parent.add_child(b)
	return b

## main._layout_preview: centred, as tall as its content; fits 1024×640 at 125%.
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(660.0, bounds.x - 24.0)
	var cap := bounds.y - 16.0
	var height := minf(cap, 480.0)
	modal.size.x = width
	var outer := modal.find_child("ModalScroll", true, false) as Control
	var content := modal.find_child("ModalContent", true, false) as Control
	if outer != null and content != null:
		var chrome: float = modal.get_combined_minimum_size().y - outer.get_combined_minimum_size().y
		height = minf(cap, chrome + content.get_combined_minimum_size().y + 2.0)
	modal.size = Vector2(width, height)
	modal.position = Vector2(floorf((bounds.x - width) / 2.0), floorf((bounds.y - height) / 2.0))

# ------------------------------------------------------------------ actions --

static func _cell_for(station: String) -> Vector2i:
	return World.JIBEI_VENUE.CELLS[norm_station(station)]

static func _send(app, extra: String) -> void:
	if not is_open(app) or app.modal.has_meta(PENDING):
		return
	var s: Dictionary = app.session.snapshot
	var station := _station(app)
	if not allowed(s, extra, station):
		refresh(app)
		return
	app.modal.set_meta(PENDING, app.session.counter + 1)
	app.modal.set_meta(PAYLOAD, extra)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = ""
	app.session.perform(ACTION, _cell_for(station), extra)
	refresh(app)

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != ACTION or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	var payload: String = str(app.modal.get_meta(PAYLOAD, ""))
	app.modal.remove_meta(PENDING)
	app.modal.remove_meta(PAYLOAD)
	var ok: bool = bool(result.get("ok", false))
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = "" if ok and payload != "claim" else str(result.get("message", "" if ok else DEFAULT_FAIL))
	if ok and app.sound:
		if payload == "claim":
			app.sound.play_cue("reward")
		elif payload == "watch":
			app.sound.defer_action("water_pour")
		else:
			app.sound.play_cue("warm_lantern")
	refresh(app)

static func refresh_open(app) -> void:
	if is_open(app):
		refresh(app)

# ------------------------------------------------------------------ updates --

static func _node(app, id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_open(app) else null

static func _show(app, id: String, shown: bool, locked: bool) -> void:
	var node := _node(app, id)
	if node == null:
		return
	node.visible = shown
	if node is Button:
		(node as Button).disabled = locked

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var station := _station(app)
	var m := state(s)
	var joined := bool(m.get("joined", false))
	var stage := stage_of(s)
	var wet := model_day(s)
	var pending: bool = app.modal.has_meta(PENDING)
	var line := status_text(s, station)
	var status := _node(app, "JibeiStatus") as Label
	if status != null:
		status.text = str(line[0])
		status.add_theme_color_override("font_color", line[1])
	var tide := _node(app, "JibeiTide") as Label
	if tide != null:
		var tide_text := str(m.get("tide_text", ""))
		tide.visible = not tide_text.is_empty() and stage != "watched"
		tide.text = "潮況：%s%s" % [tide_text, "　（現在可看模型）" if wet else ""]
	var explain := _node(app, "JibeiExplain")
	if explain != null:
		explain.visible = station == "board" and stage != "watched"
	var record := _node(app, "JibeiRecord") as Label
	if record != null:
		record.visible = joined and stage != "watched"
		record.text = "共同巡滬紀錄　已記 %d／3" % recorded_count(s)
	var f := field_index(station)
	for i in 3:
		var row := _node(app, "JibeiRoute_%d" % i)
		var text := _node(app, "JibeiRouteText_%d" % i) as Label
		if row != null:
			var here := station in ["board", "model"] or f == i
			row.visible = joined and stage != "watched" and here
		if text != null:
			var done := str(records(s)[i]) != ""
			text.text = route_text(s, i)
			text.add_theme_color_override("font_color", GOOD if done else INK)
		var inspect := _node(app, "JibeiInspect%d" % i) as Button
		if inspect != null:
			inspect.text = "看模型" if station == "model" else "實地查看"
			var can := allowed(s, inspect_extra(i), station)
			inspect.visible = station != "board" and (station == "model" or f == i) and str(records(s)[i]) == "" and stage == "survey"
			inspect.disabled = pending or not can
	var story := _node(app, "JibeiStory") as Label
	if story != null:
		story.visible = station == "board"
		story.text = story_text(s)
	_show(app, "JibeiJoin", allowed(s, "join", station), pending)
	_show(app, "JibeiWatch", allowed(s, "watch", station), pending)
	_show(app, "JibeiClaim", allowed(s, "claim", station), pending)
	_show(app, "JibeiRestart", allowed(s, "restart", station), pending)
	var actions := _node(app, "JibeiActions")
	if actions != null:
		actions.visible = false
		for c in actions.get_children():
			actions.visible = actions.visible or (c as Control).visible
	var scene := _node(app, SCENE)
	if scene != null:
		var scene_height := 170.0 if stage == "watched" else 140.0
		if scene.custom_minimum_size.y != scene_height:
			scene.custom_minimum_size.y = scene_height
		scene.call("present", {"stations": records(s), "stage": stage, "joined": joined,
			"high": bool(m.get("high_tide", false)), "raining": bool(m.get("raining", false)),
			"model": wet, "focus": station})
	if bool(m.get("claimed", false)) and is_instance_valid(app.modal_feedback) and app.modal_feedback.text.is_empty():
		app.modal_feedback.text = "小禮已放進背包。"
	app._layout_preview.call_deferred()
	_focus(app)

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
		return
	for b in app.modal.find_children("Jibei*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return
