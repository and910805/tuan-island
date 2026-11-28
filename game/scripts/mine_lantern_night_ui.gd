extends RefCounted
## 金瓜石「礦燈之夜」事件頁（規則與進度在伺服器／快照 own_mine_lantern_night，這裡只讀快照、
## 送 "mine_lantern_night" 動作）。open(app, station) 由世界裡的各站打開，只顯示該站能做的事：
##  board 加入／出發／重來；lamp0..2 掛燈 hang:<i>；switch0..1 撥岔路 switch:<i>:left|right；
##  platform 卸貨 unload／領取 claim。格子取 World.MINE_LANTERN_VENUE.CELLS[station]。
## 夜景（燈會長大、推車依進度前進）→ 兩欄：左 提示＋路線線索＋工班舊照，右 目前站的按鈕。
## 結構只建一次，refresh() 依快照改文字與可見性；縮減動態時不播放動畫。
const World = preload("res://scripts/world.gd")
const Art = preload("res://scripts/mine_lantern_night_art.gd")

const LAYOUT := "mine_lantern_night"
const ACTION := "mine_lantern_night"
const KEY := "own_mine_lantern_night"
const TITLE := "金瓜石・山城礦燈夜"
const SCENE := "MineLanternScene"
const MEMORY_PATH := "res://assets/life-art/festival-scenes/jinguashi-rail-memory.webp"
const CLUE := "第一道靠山（左），第二道朝月台（右）"
const INK := Color("303e32")
const WARN := Color("9c4b32")
const GOOD := Color("3e664b")
const PENDING := "mine_lantern_pending"
const PAYLOAD := "mine_lantern_payload"
const STATION := "mine_lantern_station"
const STATIONS := ["board", "lamp0", "lamp1", "lamp2", "switch0", "switch1", "platform"]
const STAGES := ["idle", "preparing", "ready", "rolling", "arrived", "unloaded"]
const SIDE_NAME := {"left": "靠山（左）", "right": "朝月台（右）", "": "未撥"}
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"

static var _memory: Texture2D
static var _memory_checked := false

# ------------------------------------------------------------ pure helpers --

static func state(s: Dictionary) -> Dictionary:
	var m: Variant = s.get(KEY, {})
	return m if m is Dictionary else {}

static func stage_of(s: Dictionary) -> String:
	var v := str(state(s).get("stage", "idle"))
	return v if v in STAGES else "idle"

static func norm_station(station: String) -> String:
	return station if station in STATIONS else "board"

static func lamps(s: Dictionary) -> Array:
	var v: Variant = state(s).get("lamps", [])
	var out: Array = []
	for i in 3:
		out.append(v is Array and i < (v as Array).size() and bool(v[i]))
	return out

static func _sides(v: Variant) -> Array:
	var out: Array = ["", ""]
	if v is Array:
		for i in mini(2, (v as Array).size()):
			var t := str(v[i])
			out[i] = t if t in ["left", "right"] else ""
	return out

static func switches(s: Dictionary) -> Array:
	return _sides(state(s).get("switches", []))

static func targets(s: Dictionary) -> Array:
	var t := _sides(state(s).get("targets", []))
	return t

static func progress(s: Dictionary) -> float:
	return clampf(float(state(s).get("progress", 0.0)), 0.0, 1.0)

static func hang_extra(i: int) -> String:
	return "hang:%d" % i

static func switch_extra(i: int, side: String) -> String:
	return "switch:%d:%s" % [i, side]

## 燈與岔路的文字摘要（不靠顏色）：「燈 ●●○」「岔路 1 靠山（左） ✓」。
static func lamp_text(s: Dictionary) -> String:
	var out := "燈 "
	for on in lamps(s):
		out += "●" if on else "○"
	return out

static func switch_text(s: Dictionary, i: int) -> String:
	var cur := str(switches(s)[i])
	var mark := ""
	if cur != "":
		mark = "　✓" if cur == str(targets(s)[i]) else "　✗"
	return "岔路 %d　%s%s" % [i + 1, SIDE_NAME[cur], mark]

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
		"send":
			return station == "board" and joined and stage == "ready"
		"restart":
			return station == "board" and joined and stage == "unloaded" and (not earned or claimed)
		"unload":
			return station == "platform" and joined and stage == "arrived"
		"claim":
			return station == "platform" and earned and not claimed
	var parts := extra.split(":")
	if not joined or stage != "preparing" or parts.size() < 2 or not parts[1].is_valid_int():
		return false
	var idx := int(parts[1])
	if parts[0] == "hang" and parts.size() == 2:
		return idx >= 0 and idx < 3 and station == "lamp%d" % idx and not bool(lamps(s)[idx])
	if parts[0] == "switch" and parts.size() == 3 and parts[2] in ["left", "right"]:
		return idx >= 0 and idx < 2 and station == "switch%d" % idx and str(switches(s)[idx]) != parts[2]
	return false

## 一行提示。
static func status_text(s: Dictionary, station: String) -> Array:
	station = norm_station(station)
	var m := state(s)
	var joined := bool(m.get("joined", false))
	var earned := bool(m.get("earned", false))
	var claimed := bool(m.get("claimed", false))
	if not joined and station == "platform":
		return ["礦車正沿著軌道點亮燈架。" if progress(s) < 1.0 else "礦燈照著月台，可以留在這裡看夜景。", GOOD]
	if not joined:
		return ["夜裡的礦車軌道要掛燈。到告示板加入。" if station == "board" else "先回告示板加入礦燈之夜。", INK]
	match stage_of(s):
		"preparing":
			return ["掛好三盞燈、撥好兩個岔路，再回告示板。", INK]
		"ready":
			return ["都準備好了，到告示板送車出發。" if station != "board" else "都準備好了，送車出發吧。", GOOD]
		"rolling":
			return ["礦車正沿著軌道走，%d%%。" % roundi(progress(s) * 100.0), INK]
		"arrived":
			return ["車到月台了，在月台卸貨。" if station == "platform" else "車到月台了，去月台卸貨。", GOOD]
		"unloaded":
			if earned and not claimed:
				return ["工班準備了回禮，在月台領取。", GOOD]
			if claimed:
				return ["今晚的礦燈之夜完成了，可以再跑一次。", GOOD]
			return ["今晚的礦燈之夜完成了。", GOOD]
	return ["夜裡的礦車軌道要掛燈。", INK]

static func memory() -> Texture2D:
	if not _memory_checked:
		_memory_checked = true
		if ResourceLoader.exists(MEMORY_PATH):
			_memory = load(MEMORY_PATH) as Texture2D
	return _memory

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
	var columns := GridContainer.new()
	columns.name = "MineLanternColumns"
	columns.columns = 2
	columns.add_theme_constant_override("h_separation", 12)
	columns.add_theme_constant_override("v_separation", 6)
	body.add_child(columns)
	# 左欄：提示、線索、工班舊照
	var left := VBoxContainer.new()
	left.name = "MineLanternInfo"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 4)
	columns.add_child(left)
	var status: Label = app.label("", 17)
	status.name = "MineLanternStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(status)
	var summary: Label = app.label("", 15)
	summary.name = "MineLanternSummary"
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(summary)
	var clue := HBoxContainer.new()
	clue.name = "MineLanternMemory"
	clue.add_theme_constant_override("separation", 8)
	left.add_child(clue)
	var photograph := TextureRect.new()
	photograph.name = "MineLanternPhoto"
	photograph.texture = memory()
	photograph.custom_minimum_size = Vector2(96, 64)
	photograph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photograph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	photograph.tooltip_text = "遊戲中的工班舊照插畫"
	photograph.visible = photograph.texture != null
	clue.add_child(photograph)
	var words: Label = app.label("工班　「照片背面寫著：%s。」" % CLUE, 15)
	words.name = "MineLanternClueText"
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clue.add_child(words)
	# 右欄：這一站的按鈕
	var right := VBoxContainer.new()
	right.name = "MineLanternActions"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	columns.add_child(right)
	_button(app, right, "MineLanternJoin", "加入礦燈之夜", "join")
	_button(app, right, "MineLanternSend", "送車出發", "send")
	for i in 3:
		_button(app, right, "MineLanternHang%d" % i, "掛上第 %d 盞燈" % (i + 1), hang_extra(i))
	for i in 2:
		for side in ["left", "right"]:
			_button(app, right, "MineLanternSwitch%d_%s" % [i, side], "岔路 %d 撥向%s" % [i + 1, SIDE_NAME[side]], switch_extra(i, side))
	_button(app, right, "MineLanternUnload", "卸貨", "unload")
	_button(app, right, "MineLanternClaim", "領回禮", "claim")
	_button(app, right, "MineLanternRestart", "再跑一次", "restart")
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

## main._layout_preview: centred, as tall as its content; narrow screens fold to one column.
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(680.0, bounds.x - 24.0)
	var columns := modal.find_child("MineLanternColumns", true, false) as GridContainer
	if columns != null:
		columns.columns = 1 if stage_of(app.session.snapshot) == "unloaded" or width < 520.0 else 2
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
	return World.MINE_LANTERN_VENUE.CELLS[norm_station(station)]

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
		elif payload == "send":
			app.sound.play_cart_roll(1.1)
		elif payload.begins_with("switch:"):
			app.sound.play_cue("door_latch")
		elif payload == "unload":
			app.sound.play_cue("build_set")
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
	var pending: bool = app.modal.has_meta(PENDING)
	var line := status_text(s, station)
	var status := _node(app, "MineLanternStatus") as Label
	if status != null:
		status.text = str(line[0])
		status.add_theme_color_override("font_color", line[1])
	var summary := _node(app, "MineLanternSummary") as Label
	if summary != null:
		summary.visible = joined and stage in ["preparing", "ready"]
		summary.text = "%s\n%s\n%s" % [lamp_text(s), switch_text(s, 0), switch_text(s, 1)]
	var clue := _node(app, "MineLanternMemory")
	if clue != null:
		clue.visible = stage == "unloaded" or (not joined and station == "board") or (stage in ["preparing","ready"] and station in ["board","switch0","switch1"])
		var words := _node(app, "MineLanternClueText") as Label
		words.text = "波波：「祖父說，輪子一安靜，就知道有人在月台等他回來。」" if stage == "unloaded" else "工班　「照片背面寫著：%s。」" % CLUE
	var specs := {"join": "MineLanternJoin", "send": "MineLanternSend", "unload": "MineLanternUnload",
		"claim": "MineLanternClaim", "restart": "MineLanternRestart"}
	for extra in specs:
		_show(app, specs[extra], allowed(s, extra, station), pending)
	for i in 3:
		_show(app, "MineLanternHang%d" % i, allowed(s, hang_extra(i), station), pending)
	for i in 2:
		for side in ["left", "right"]:
			var extra := switch_extra(i, side)
			var visible_here := station == "switch%d" % i and joined and stage == "preparing"
			_show(app, "MineLanternSwitch%d_%s" % [i, side], visible_here, pending or not allowed(s, extra, station))
	var actions := _node(app, "MineLanternActions")
	if actions != null:
		actions.visible = false
		for c in actions.get_children():
			actions.visible = actions.visible or (c as Control).visible
	var scene := _node(app, SCENE)
	if scene != null:
		scene.custom_minimum_size.y = 190.0 if stage == "unloaded" else 140.0
		var shown_stage := stage
		if not joined and station == "platform":
			shown_stage = "rolling" if progress(s) < 1.0 else "arrived"
		scene.call("present", {"lamps": lamps(s), "switches": switches(s), "targets": targets(s),
			"stage": shown_stage, "joined": joined, "progress": progress(s), "focus": station})
	if bool(m.get("claimed", false)) and is_instance_valid(app.modal_feedback) and app.modal_feedback.text.is_empty():
		app.modal_feedback.text = "回禮已放進背包。"
	app._layout_preview.call_deferred()
	_focus(app)

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
		return
	for b in app.modal.find_children("MineLantern*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return
