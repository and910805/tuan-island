extends RefCounted
## 北門「鹽田鏡夜」事件頁（規則與進度在伺服器／快照 own_salt_mirror_night，這裡只讀快照、
## 送 "salt_mirror_night" 動作）。
##  * open(app,-1)：工寮（World.SALT_MIRROR_VENUE.SHED）開始／觀賞／領取／重來；下雨時模型在工寮統一調三池。
##  * open(app,0..2)：戶外鹽池水閘（POOLS[station]），只調那一座，extra＝"adjust:<池>:up|down"。
## 一頁、很少字：夜景（水位格與◆目標）→ 一行提示 → 三池列 → 目前能按的按鈕。
## 結構只建一次，refresh() 依快照改文字與可見性；縮減動態時燈光不呼吸。
const World = preload("res://scripts/world.gd")
const Art = preload("res://scripts/salt_mirror_night_art.gd")

const LAYOUT := "salt_mirror_night"
const ACTION := "salt_mirror_night"
const KEY := "own_salt_mirror_night"
const TITLE := "北門・鹽田鏡夜"
const SCENE := "SaltMirrorScene"
const LEVEL_MAX := World.SALT_MIRROR.MAX_LEVEL
const POOL_COUNT := 3
const MEMORY := preload("res://assets/life-art/festival-scenes/beimen-mirror-memory.webp")
const INK := Color("303e32")
const WARN := Color("9c4b32")
const GOOD := Color("3e664b")
const PENDING := "salt_mirror_pending"
const PAYLOAD := "salt_mirror_payload"
const STATION := "salt_mirror_station"
const STAGES := ["idle", "tuning", "settling", "ready", "watched"]
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"

# ------------------------------------------------------------ pure helpers --

static func state(s: Dictionary) -> Dictionary:
	var m: Variant = s.get(KEY, {})
	return m if m is Dictionary else {}

static func stage_of(s: Dictionary) -> String:
	var v := str(state(s).get("stage", "idle"))
	return v if v in STAGES else "idle"

static func ints(v: Variant) -> Array:
	var out: Array = [0, 0, 0]
	if v is Array:
		for i in mini(POOL_COUNT, (v as Array).size()):
			out[i] = clampi(int(v[i]), 0, LEVEL_MAX)
	return out

static func levels(s: Dictionary) -> Array:
	return ints(state(s).get("levels", []))

static func targets(s: Dictionary) -> Array:
	return ints(state(s).get("targets", []))

static func rainy(s: Dictionary) -> bool:
	return bool(state(s).get("model", false))

static func aligned_count(s: Dictionary) -> int:
	var lv := levels(s)
	var tg := targets(s)
	var n := 0
	for i in POOL_COUNT:
		if int(lv[i]) == int(tg[i]):
			n += 1
	return n

## 水位條與目標，文字也讀得出（不靠顏色）：「水位 ■■□　目標 ◆2」。
static func level_text(level: int, target: int) -> String:
	return "水位 %s%s　目標 ◆%d" % ["■".repeat(level), "□".repeat(LEVEL_MAX - level), target]

static func adjust_extra(pool: int, dir: String) -> String:
	return "adjust:%d:%s" % [pool, dir]

## 這一步現在能不能做：station＝-1 工寮，0..2 戶外水閘。
static func allowed(s: Dictionary, extra: String, station: int) -> bool:
	var m := state(s)
	var joined := bool(m.get("joined", false))
	var stage := stage_of(s)
	var earned := bool(m.get("earned", false))
	var claimed := bool(m.get("claimed", false))
	if extra == "claim":
		return station < 0 and earned and not claimed
	match extra:
		"join":
			return station < 0 and not joined
		"watch":
			return station < 0 and joined and stage == "ready"
		"restart":
			return station < 0 and joined and stage == "watched" and (not earned or claimed)
	var parts := extra.split(":")
	if parts.size() != 3 or parts[0] != "adjust" or not parts[1].is_valid_int() or parts[2] not in ["up", "down"]:
		return false
	var pool := int(parts[1])
	if pool < 0 or pool >= POOL_COUNT or not joined or stage != "tuning":
		return false
	if rainy(s):
		if station >= 0:
			return false
	elif station != pool:
		return false
	var level := int(levels(s)[pool])
	return level < LEVEL_MAX if parts[2] == "up" else level > 0

## 一行提示。
static func status_text(s: Dictionary, station: int) -> Array:
	var m := state(s)
	var joined := bool(m.get("joined", false))
	var stage := stage_of(s)
	var earned := bool(m.get("earned", false))
	var claimed := bool(m.get("claimed", false))
	var wet := rainy(s)
	if not joined:
		return ["夜裡鹽池像鏡子，能映出燈。到工寮加入。" if station < 0 else "先回工寮加入鏡夜。", INK]
	match stage:
		"tuning":
			if wet and station >= 0:
				return ["下雨了，請回工寮用木桿調水。", WARN]
			if not wet and station < 0:
				return ["到鹽池旁轉水閘，調到◆目標。　已對準 %d／3" % aligned_count(s), INK]
			return ["把水位調到◆目標。　已對準 %d／3" % aligned_count(s), INK]
		"settling":
			return ["等水紋慢慢消失，還有約 %d 個遊戲分鐘。" % maxi(1, int(m.get("minutes", 1))), INK]
		"ready":
			return ["水面平了，回工寮看鏡夜。" if station >= 0 else "水面平了，看看鏡夜吧。", GOOD]
		"watched":
			if earned and not claimed:
				return ["阿曬準備了鏡面鹽盤給你。", GOOD]
			if claimed:
				return ["今晚的鏡夜看完了，可以再調一次。", GOOD]
			return ["今晚的鏡夜看完了。", GOOD]
	return ["夜裡鹽池像鏡子，能映出燈。", INK]

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout", "") == LAYOUT

static func add_link(app, col: VBoxContainer) -> void:
	var entry: Button = app.button("北門・鹽田鏡夜", open.bind(app))
	entry.name = "SaltMirrorLink"
	col.add_child(entry)

static func _station(app) -> int:
	return int(app.modal.get_meta(STATION, -1)) if is_open(app) else -1

static func open(app, station: int = -1) -> void:
	station = clampi(station, -1, POOL_COUNT - 1)
	var body: VBoxContainer = app._open_modal(TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(STATION, station)
	body.add_theme_constant_override("separation", 6)
	var scene: Control = Art.new()
	scene.name = SCENE
	scene.set("reduced_motion", bool(app.view.reduced_motion))
	body.add_child(scene)
	var status: Label = app.label("", 17)
	status.name = "SaltMirrorStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(status)
	for i in POOL_COUNT:
		var row := HBoxContainer.new()
		row.name = "SaltMirrorPool_%d" % i
		row.add_theme_constant_override("separation", 8)
		body.add_child(row)
		var label: Label = app.label("", 15)
		label.name = "SaltMirrorPoolText_%d" % i
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		_button(app, row, "SaltMirrorAdjust_%d_down" % i, "放水", adjust_extra(i, "down"))
		_button(app, row, "SaltMirrorAdjust_%d_up" % i, "加水", adjust_extra(i, "up"))
	var memory := HBoxContainer.new()
	memory.name = "SaltMirrorMemory"
	memory.add_theme_constant_override("separation", 12)
	body.add_child(memory)
	var photograph := TextureRect.new()
	photograph.texture = MEMORY
	photograph.custom_minimum_size = Vector2(104,68)
	photograph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photograph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	memory.add_child(photograph)
	var words:Label = app.label("阿曬　「那時我第一次巡池，師傅只說，等風歇了，水面會記得燈的樣子。」", 16)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.tooltip_text = "遊戲中的舊照插畫"
	memory.add_child(words)
	var actions := HFlowContainer.new()
	actions.name = "SaltMirrorActions"
	actions.add_theme_constant_override("h_separation", 8)
	actions.add_theme_constant_override("v_separation", 6)
	body.add_child(actions)
	_button(app, actions, "SaltMirrorJoin", "加入鏡夜", "join")
	_button(app, actions, "SaltMirrorWatch", "看鏡夜", "watch")
	_button(app, actions, "SaltMirrorClaim", "領回禮", "claim")
	_button(app, actions, "SaltMirrorRestart", "再調一次", "restart")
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

## 戶外調水用該池水閘的格子；下雨的模型與其他動作都用工寮。
static func _cell_for(s: Dictionary, extra: String, station: int) -> Vector2i:
	var venue = World.SALT_MIRROR_VENUE
	if station >= 0 and extra.begins_with("adjust:") and not rainy(s):
		return venue.POOLS[station]
	return venue.SHED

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
	app.session.perform(ACTION, _cell_for(s, extra, station), extra)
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
		elif payload == "watch" or payload == "join":
			app.sound.play_cue("warm_lantern")
		elif payload.begins_with("adjust:"):
			app.sound.defer_action("water_pour")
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
	var lv := levels(s)
	var tg := targets(s)
	var pending: bool = app.modal.has_meta(PENDING)
	var line := status_text(s, station)
	var status := _node(app, "SaltMirrorStatus") as Label
	if status != null:
		status.text = str(line[0])
		status.add_theme_color_override("font_color", line[1])
	for i in POOL_COUNT:
		var row := _node(app, "SaltMirrorPool_%d" % i)
		var text := _node(app, "SaltMirrorPoolText_%d" % i) as Label
		var here := station < 0 or station == i
		if row != null:
			row.visible = joined and here and stage != "watched"
		if text != null:
			var done := int(lv[i]) == int(tg[i])
			text.text = "%s　%s%s" % [World.SALT_MIRROR.POOL_NAMES[i], level_text(int(lv[i]), int(tg[i])), "　✓" if done else ""]
			text.add_theme_color_override("font_color", GOOD if done else INK)
		var wet := rainy(s)
		var controls := stage == "tuning" and (wet == (station < 0))
		for dir in ["down", "up"]:
			_show(app, "SaltMirrorAdjust_%d_%s" % [i, dir], controls, pending or not allowed(s, adjust_extra(i, dir), station))
	_show(app, "SaltMirrorJoin", allowed(s, "join", station), pending)
	_show(app, "SaltMirrorWatch", allowed(s, "watch", station), pending)
	_show(app, "SaltMirrorClaim", allowed(s, "claim", station), pending)
	_show(app, "SaltMirrorRestart", allowed(s, "restart", station), pending)
	var actions := _node(app, "SaltMirrorActions")
	if actions != null:
		actions.visible = false
		for c in actions.get_children():
			actions.visible = actions.visible or (c as Control).visible
	var memory := _node(app, "SaltMirrorMemory")
	if memory != null:
		memory.visible = station < 0 and stage == "watched"
	var scene := _node(app, SCENE)
	if scene != null:
		var scene_height := 190.0 if station < 0 and stage == "watched" else 132.0
		if scene.custom_minimum_size.y != scene_height:
			scene.custom_minimum_size.y = scene_height
			app._layout_preview.call_deferred()
		scene.call("present", {"levels": lv, "targets": tg, "stage": stage, "joined": joined, "focus": station, "model": rainy(s)})
	if bool(m.get("claimed", false)) and is_instance_valid(app.modal_feedback) and app.modal_feedback.text.is_empty():
		app.modal_feedback.text = "回禮已放進背包。"
	_focus(app)

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
		return
	for b in app.modal.find_children("SaltMirror*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return
