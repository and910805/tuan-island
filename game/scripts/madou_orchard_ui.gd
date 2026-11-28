extends RefCounted
## 麻豆柚園「望安月宴年度寄送」事件頁。規則與進度在 World／session，這裡只讀快照 World.MADOU_SUPPLY.VIEW_KEY
## {year, phase, ripe[int], picked[int], packed, dispatched, arrived, remaining}，
## 並對 World.MADOU.SITES[site] 的格子送 World.MADOU_SUPPLY.ACTION 動作：
##   "pick:0".."pick:5"（tree_a 0-1、tree_b 2-3、tree_c 4-5，每棵兩選一）　"pack"（pack）　"dispatch"（dock）。
## 未開放（phase 空或 closed）與 guide 只顯示圖、案例短記與地圖按鈕。
## 結構只建一次，refresh() 只在內容改變時才重排；送出後以 sequence 記 pending，回覆或逾時才解除。
const World = preload("res://scripts/world.gd")

const Art := preload("res://scripts/madou_orchard_art.gd")
const LAYOUT := "madou_orchard"
const KEY := World.MADOU_SUPPLY.VIEW_KEY
const TITLE := "臺南・麻豆柚園"
const SITE_META := "madou_site"
const PENDING := "madou_pending"
const PENDING_CUE := "madou_pending_cue"
const SIG_META := "madou_sig"
const PENDING_TIMEOUT := 8.0
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"
const INK := Color("3a3a30")
const WARN := Color("9c4b32")
const GOOD := Color("3e664b")
const DIM := Color("8a877a")
const TREES := {"tree_a": [0, 1], "tree_b": [2, 3], "tree_c": [4, 5]}
const ROW_NAMES := {"tree_a": "第一列", "tree_b": "第二列", "tree_c": "第三列"}
const STAGES := ["採收", "裝箱", "寄出", "抵達"]
const HINT := "輕托一下，挑果皮黃綠、拿起來沉手的。"

# ------------------------------------------------------------ pure helpers --

static func state(s: Dictionary) -> Dictionary:
	var v: Variant = s.get(KEY, {})
	return v if v is Dictionary else {}

static func is_live(s: Dictionary) -> bool:
	return str(state(s).get("phase", "")) == "open"

static func kind_of(site: String) -> String:
	return site if World.MADOU.SITES.has(site) else "guide"

static func _ints(s: Dictionary, key: String) -> Array:
	var v: Variant = state(s).get(key, [])
	var out := []
	if v is Array:
		for x in v:
			out.append(int(x))
	return out

static func ripe(s: Dictionary) -> Array:
	return _ints(s, "ripe")

static func picked(s: Dictionary) -> Array:
	return _ints(s, "picked")

static func is_ripe(s: Dictionary, index: int) -> bool:
	return index in ripe(s)

static func row_of(index: int) -> int:
	return index / 2

## 該列（0..2）是否已選好一顆。
static func row_done(s: Dictionary, row: int) -> bool:
	for i in picked(s):
		if row_of(i) == row:
			return true
	return false

static func picked_rows(s: Dictionary) -> int:
	var n := 0
	for r in range(3):
		if row_done(s, r):
			n += 1
	return n

static func flag(s: Dictionary, key: String) -> bool:
	return bool(state(s).get(key, false))

static func remaining(s: Dictionary) -> int:
	return maxi(0, int(state(s).get("remaining", 0)))

static func eta_text(minutes: int) -> String:
	if minutes <= 0:
		return "馬上"
	var h := minutes / 60
	var m := minutes % 60
	if h == 0:
		return "%d 分鐘" % m
	if m == 0:
		return "%d 小時" % h
	return "%d 小時 %d 分鐘" % [h, m]

static func allowed(s: Dictionary, extra: String, site: String) -> bool:
	if not is_live(s) or flag(s, "dispatched") or flag(s, "arrived"):
		return false
	if extra == "pack":
		return site == "pack" and picked_rows(s) == 3 and not flag(s, "packed")
	if extra == "dispatch":
		return site == "dock" and flag(s, "packed")
	if extra.begins_with("pick:"):
		if flag(s, "packed") or not TREES.has(site):
			return false
		var i := extra.substr(5).to_int()
		return extra.substr(5).is_valid_int() and i in TREES[site] and not row_done(s, row_of(i))
	return false

## [文字, 顏色]
static func status_text(s: Dictionary, site: String) -> Array:
	if flag(s, "arrived"):
		return ["合作柚箱已抵達望安。月宴期間可到渡口取用。", GOOD]
	if flag(s, "dispatched"):
		return ["柚箱已上路，約 %s後抵達望安。" % eta_text(remaining(s)), GOOD]
	if not is_live(s):
		return ["秋 5–10 日可以來柚園採收，平時也可走走。", INK]
	var rows := picked_rows(s)
	var kind := kind_of(site)
	match kind:
		"tree_a", "tree_b", "tree_c":
			var row: int = TREES[kind][0] / 2
			if row_done(s, row):
				return ["這一列選好了，換下一列吧。已選 %d/3。" % rows, GOOD]
			if flag(s, "packed"):
				return ["已經裝箱，到轉運台寄出就好。", GOOD]
			return ["%s：兩顆裡選一顆適合的柚子。已選 %d/3。" % [ROW_NAMES[kind], rows], INK]
		"pack":
			if flag(s, "packed"):
				return ["柚子都裝好箱了，到轉運台寄出。", GOOD]
			if rows < 3:
				return ["還差 %d 列沒採。三列各選一顆，才能裝箱。" % (3 - rows), WARN]
			return ["三顆柚子都採好了，裝進貨箱吧。", INK]
		"dock":
			if flag(s, "packed"):
				return ["貨箱備好了，寄出後約 90 分鐘抵達望安月宴。", INK]
			return ["還沒有裝好的貨箱。先採三列柚子，再到包裝台裝箱。", WARN]
	return ["三列果樹各選一顆適合的柚子，到包裝台裝箱，再到轉運台寄出。", INK]

static func note_text(s: Dictionary, site: String) -> String:
	var kind := kind_of(site)
	if flag(s, "arrived"):
		return "在望安文旦攤或補辦長桌取用後，就能放上果盤。"
	if not is_live(s):
		return str(World.MADOU.CASE[World.MADOU.ORDER.find(kind)].text)
	if kind == "guide":
		return str(World.MADOU.CASE[World.MADOU.ORDER.find(kind)].text)
	if kind == "dock" and flag(s, "dispatched"):
		return "寄出後可以離線，貨箱會照時間送到。"
	return ""

static func progress(s: Dictionary) -> Array:
	return [
		["採收 %d/3" % picked_rows(s), picked_rows(s) == 3],
		["裝箱", flag(s, "packed")],
		["寄出", flag(s, "dispatched")],
		["抵達", flag(s, "arrived")],
	]

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta(SITE_META)

static func _site(app) -> String:
	return str(app.modal.get_meta(SITE_META, "guide")) if is_open(app) else "guide"

static func _scene(parent: Node, site: String) -> void:
	var rect := TextureRect.new()
	rect.name = "MadouScene"
	rect.texture = Art.picture(site)
	rect.custom_minimum_size = Vector2(0, 112)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)

static func _button(app, parent: Node, id: String, caption: String, callback: Callable) -> Button:
	var b: Button = app.button(caption, callback)
	b.name = id
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 40)
	b.add_theme_font_size_override("font_size", 16)
	parent.add_child(b)
	return b

static func _label(app, parent: Node, id: String, size: int) -> Label:
	var l: Label = app.label("", size)
	l.name = id
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(l)
	return l

static func _flow(parent: Node, id: String) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.name = id
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 6)
	parent.add_child(f)
	return f

static func open(app, site: String = "guide") -> void:
	site = kind_of(site)
	var body: VBoxContainer = app._open_modal(TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(SITE_META, site)
	body.add_theme_constant_override("separation", 6)
	_scene(body, site)
	var stages := HBoxContainer.new()
	stages.name = "MadouStages"
	stages.add_theme_constant_override("separation", 6)
	body.add_child(stages)
	for i in range(STAGES.size()):
		var chip := _label(app, stages, "MadouStage_%d" % i, 14)
		chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chip.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label(app, body, "MadouStatus", 17)
	_label(app, body, "MadouHint", 14).add_theme_color_override("font_color", INK)
	_label(app, body, "MadouNote", 14).add_theme_color_override("font_color", INK)
	var acts := _flow(body, "MadouActions")
	for i in range(6):
		_button(app, acts, "MadouPick_%d" % i, "", _send.bind(app, "pick:%d" % i))
	_button(app, acts, "MadouPack", "裝箱", _send.bind(app, "pack")).icon = Art.icon("crate")
	_button(app, acts, "MadouDispatch", "寄出", _send.bind(app, "dispatch")).icon = Art.icon("shipped")
	_button(app, acts, "MadouMap", "查看地圖", _map.bind(app)).name = "MadouMap"
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.call_deferred(app)

## main._layout_preview: centred, as tall as its content; fits 1024×640 at 125% and 1280.
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(600.0, bounds.x - 24.0)
	var cap := bounds.y - 16.0
	var height := minf(cap, 460.0)
	modal.size.x = width
	var outer := modal.find_child("ModalScroll", true, false) as Control
	var content := modal.find_child("ModalContent", true, false) as Control
	if outer != null and content != null:
		var chrome: float = modal.get_combined_minimum_size().y - outer.get_combined_minimum_size().y
		height = minf(cap, chrome + content.get_combined_minimum_size().y + 2.0)
	modal.size = Vector2(width, height)
	modal.position = Vector2(floorf((bounds.x - width) / 2.0), floorf((bounds.y - height) / 2.0))

# ------------------------------------------------------------------ actions --

static func _map(app) -> void:
	if is_open(app) and app.has_method("_map_menu"):
		app._map_menu()

static func _send(app, extra: String) -> void:
	if not is_open(app) or app.modal.has_meta(PENDING):
		return
	var site := _site(app)
	if not allowed(app.session.snapshot, extra, site):
		refresh(app)
		return
	var sequence: int = app.session.counter + 1
	app.modal.set_meta(PENDING, sequence)
	app.modal.set_meta(PENDING_CUE, {"pick": "crop_pick", "pack": "basket", "dispatch": "reward"}.get(extra.get_slice(":", 0), ""))
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = ""
	if int(app.session.perform(World.MADOU_SUPPLY.ACTION, World.MADOU.SITES[site], extra)) == 0:
		_clear_pending(app, sequence)  # session shutting down: nothing was sent
	else:
		app.get_tree().create_timer(PENDING_TIMEOUT).timeout.connect(_expire.bind(app, sequence))
	refresh(app)

static func _clear_pending(app, sequence: int) -> void:
	if is_open(app) and int(app.modal.get_meta(PENDING, 0)) == sequence:
		app.modal.remove_meta(PENDING)
		app.modal.remove_meta(PENDING_CUE)

## Lost link: release the page instead of leaving it stuck.
static func _expire(app, sequence: int) -> void:
	if not is_instance_valid(app) or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	_clear_pending(app, sequence)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = DEFAULT_FAIL
	refresh(app)

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != World.MADOU_SUPPLY.ACTION or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	var cue := str(app.modal.get_meta(PENDING_CUE, ""))
	_clear_pending(app, sequence)
	var ok := bool(result.get("ok", false))
	if ok and not cue.is_empty() and app.sound != null:
		app.sound.play_cue(cue)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = str(result.get("message", "" if ok else DEFAULT_FAIL))
	refresh(app)

static func refresh_open(app) -> void:
	if is_open(app):
		refresh(app)

# ------------------------------------------------------------------ updates --

static func _node(app, id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_open(app) else null

static func _set_button(app, id: String, shown: bool, enabled: bool) -> void:
	var b := _node(app, id) as Button
	if b != null:
		b.visible = shown
		b.disabled = not enabled

static func _set_text(l: Label, text: String, color: Color = Color.TRANSPARENT) -> void:
	if l == null:
		return
	if l.text != text:
		l.text = text
	l.visible = not text.is_empty()
	if color.a > 0.0:
		l.add_theme_color_override("font_color", color)

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var site := _site(app)
	var kind := kind_of(site)
	var live := is_live(s)
	var over := flag(s, "dispatched") or flag(s, "arrived")
	var playing := live and not over
	var pending: bool = app.modal.has_meta(PENDING)
	var line := status_text(s, site)
	_set_text(_node(app, "MadouStatus") as Label, str(line[0]), line[1])
	var stages := _node(app, "MadouStages")
	if stages != null:
		stages.visible = live
		var prog := progress(s)
		for i in range(STAGES.size()):
			var chip := _node(app, "MadouStage_%d" % i) as Label
			if chip != null:
				var t := ("✓ " if prog[i][1] else "") + str(prog[i][0])
				if chip.text != t:
					chip.text = t
				chip.add_theme_color_override("font_color", GOOD if prog[i][1] else DIM)
	var on_tree := TREES.has(kind)
	_set_text(_node(app, "MadouHint") as Label, HINT if (on_tree and playing and not flag(s, "packed")) else "")
	_set_text(_node(app, "MadouNote") as Label, note_text(s, site))
	# 採果：每列兩顆並排，點選前兩顆都可選。
	for i in range(6):
		var b := _node(app, "MadouPick_%d" % i) as Button
		var mine: bool = on_tree and i in TREES[kind]
		if b != null:
			var chosen := i in picked(s)
			var good := is_ripe(s, i)
			var side := "左" if i % 2 == 0 else "右"
			var text := "%s果・%s" % [side, "黃綠沉手" if good else "深綠偏輕"] + ("　✓" if chosen else "")
			if b.text != text:
				b.text = text
			b.icon = Art.icon("ripe" if good else "unripe")
			b.tooltip_text = "黃綠・果皮細緻・沉手" if good else "深綠・果皮較粗・偏輕"
		_set_button(app, "MadouPick_%d" % i, playing and mine and not flag(s, "packed"),
			not pending and allowed(s, "pick:%d" % i, site))
	_set_button(app, "MadouPack", playing and kind == "pack" and not flag(s, "packed"),
		not pending and allowed(s, "pack", site))
	var dispatch := _node(app, "MadouDispatch") as Button
	if dispatch != null:
		var text2 := "寄給望安月宴"
		if dispatch.text != text2:
			dispatch.text = text2
	_set_button(app, "MadouDispatch", playing and kind == "dock",
		not pending and allowed(s, "dispatch", site))
	_set_button(app, "MadouMap", not playing or kind == "guide", true)
	var acts := _node(app, "MadouActions")
	if acts != null:
		acts.visible = false
		for c in acts.get_children():
			acts.visible = acts.visible or (c as Control).visible
	# 只有內容尺寸可能改變時才重排。
	var sig := [live, over, kind, pending, str(line[0]), note_text(s, site), picked(s), flag(s, "packed")]
	if app.modal.get_meta(SIG_META, []) != sig:
		app.modal.set_meta(SIG_META, sig)
		app._layout_preview.call_deferred()
	_focus(app)

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
		return
	for b in app.modal.find_children("Madou*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return
