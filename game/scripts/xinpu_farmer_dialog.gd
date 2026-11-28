extends RefCounted
## 新埔柿農對話＋選擇性本地回憶「九降風起時」。
## open(app)：柿農短對話（資料來自 xinpu_farmer.gd 的 visit(snapshot)）。
## open_memory(app, return_to)：回憶預覽頁（導覽用）；按「開始」才播放，約 7 秒的示意動畫。
## 只讀快照、只畫畫面：不寫遊戲時鐘、存檔或多人狀態，也不會自動觸發。
## 模式存在 modal metadata "xfd_mode"（"dialog"／"memory"），動畫狀態在 "xfd_state"。
## 回憶只畫四個分開的階段（採收削皮、圓竹篩、九降風與日曬、金黃柿餅），
## 不標製作時間，也不是歷史影像。資料來源按鈕列出兩個農遊網頁。
const Farmer = preload("res://scripts/xinpu_farmer.gd")
const FarmerArt = preload("res://scripts/xinpu_farmer_art.gd")
const Art = preload("res://scripts/xinpu_yard_art.gd")
const LAYOUT := "xinpu_farmer_dialog"
const MODE_META := "xfd_mode"
const STATE_META := "xfd_state"
const RETURN_META := "xfd_return"
const MODE_DIALOG := "dialog"
const MODE_MEMORY := "memory"
const TITLE := "新埔柿農"
const MEMORY_TITLE := "九降風起時"
const CUE := "xinpu_wind"
const STAGE := "XinpuMemoryStage"
const CAPTION := "XinpuMemoryCaption"
const SECONDS := 7.2
const PHASES := 4
const ART_FPS := 12.0
const MAX_STEP := 0.1
const INK := Color("5a3a22")
const SOURCES := [
	["https://ezgo.ardswc.gov.tw/zh-tw/leisure-area/3366/", "休閒農業區：新埔"],
	["https://ezgo.ardswc.gov.tw/zh-tw/tour/1157/", "旅遊：新埔柿餅"],
]
const CAPTIONS := [
	"秋天採柿，削去外皮。",
	"排上圓竹篩，一顆一顆擺好。",
	"吹上幾天九降風，日曬讓水氣慢慢散去。",
	"慢慢變成金黃柿餅。",
]
const CAPTION_PREVIEW := "按「開始」，看柿子怎麼變成柿餅。"
const CAPTION_END := "金黃柿餅，完成了。"
const CAPTION_STILL := "採柿削皮、圓竹篩、風與日曬、金黃柿餅。"
const NOTE := "新埔曬柿工序節錄"
## 每個階段取用庭院圖上的哪一處當背景（Art.SITES 的索引）。
const BACKDROP_SITES := [0, 2, 3, 5]

# ------------------------------------------------------------ pure helpers --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta(MODE_META)

static func mode(app) -> String:
	return str(app.modal.get_meta(MODE_META, "")) if is_open(app) else ""

static func _stage(app) -> Stage:
	return (app.modal as Control).find_child(STAGE, true, false) as Stage if is_open(app) else null

static func _node(app, id: String) -> Control:
	return (app.modal as Control).find_child(id, true, false) as Control if is_open(app) else null

static func _reduced(app) -> bool:
	return app.view != null and bool(app.view.get("reduced_motion"))

static func _visit(app) -> Dictionary:
	var v: Variant = Farmer.visit(app.session.snapshot)
	return v if v is Dictionary else {}

static func _label(app, parent: Node, id: String, size: int, dim: bool = false) -> Label:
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
	b.custom_minimum_size = Vector2(0, 40)
	b.add_theme_font_size_override("font_size", 18)
	parent.add_child(b)
	return b

# ---------------------------------------------------------------- dialogue --

static func open(app) -> void:
	var visit := _visit(app)
	if visit.is_empty():
		if is_open(app):app._close_modal()
		return
	var body: VBoxContainer = app._open_modal(TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(MODE_META, MODE_DIALOG)
	body.add_theme_constant_override("separation", 8)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	body.add_child(row)
	var portrait := TextureRect.new()
	portrait.name = "XinpuFarmerPortrait"
	portrait.custom_minimum_size = Vector2(96, 96)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var year: int = visit.year
	portrait.texture = FarmerArt.portrait(year)
	row.add_child(portrait)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	row.add_child(col)
	var role: String = {"invite":"預備開曬","prep":"備果","rack":"看曬架","shelter":"雨棚收柿","tasting":"傍晚試吃","replay":"補做"}.get(visit.role,"")
	var heading: String = visit.name
	if role != "":
		heading += "　" + role
	_label(app, col, "XinpuFarmerName", 20, true).text = heading
	_label(app, col, "XinpuFarmerLine", 22).text = visit.line
	portrait.set("accessibility_description", heading)
	var acts := HFlowContainer.new()
	acts.name = "XinpuFarmerActions"
	acts.add_theme_constant_override("h_separation", 8)
	body.add_child(acts)
	_button(app, acts, "XinpuMemoryStart", "聽九降風的故事", _open_from_dialog.bind(app))
	app._layout_preview.call_deferred()
	_focus.call_deferred(app)

static func _open_from_dialog(app) -> void:
	if is_open(app) and mode(app) == MODE_DIALOG:
		_open_memory(app, open.bind(app), true)

# ------------------------------------------------------------------ memory --

## 導覽用入口：先顯示靜態預覽，按「開始」才播放。
static func open_memory(app, return_to: Callable = Callable()) -> void:
	_open_memory(app, return_to, false)

static func _open_memory(app, return_to: Callable, autostart: bool) -> void:
	var body: VBoxContainer = app._open_modal(MEMORY_TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(MODE_META, MODE_MEMORY)
	app.modal.set_meta(STATE_META, "preview")
	app.modal.set_meta(RETURN_META, return_to)
	body.add_theme_constant_override("separation", 6)
	var stage := Stage.new()
	stage.name = STAGE
	stage.reduced_motion = _reduced(app)
	body.add_child(stage)
	var caption := _label(app, body, CAPTION, 22)
	caption.custom_minimum_size.y = 58
	caption.add_theme_color_override("font_color", INK)
	_label(app, body, "XinpuMemoryNote", 14, true).text = NOTE
	var acts := HFlowContainer.new()
	acts.name = "XinpuMemoryActions"
	acts.add_theme_constant_override("h_separation", 8)
	acts.add_theme_constant_override("v_separation", 6)
	body.add_child(acts)
	_button(app, acts, "XinpuMemoryStart", "開始", _start.bind(app))
	_button(app, acts, "XinpuMemorySkip", "略過動畫", _skip.bind(app))
	_button(app, acts, "XinpuMemoryReplay", "再看一次", _replay.bind(app))
	_button(app, acts, "XinpuMemoryBack", "返回", _back.bind(app))
	_button(app, acts, "XinpuMemorySource", "資料來源", _toggle_source.bind(app))
	var sources := VBoxContainer.new()
	sources.name = "XinpuMemorySourceBox"
	sources.visible = false
	body.add_child(sources)
	for s in SOURCES:
		var link := LinkButton.new()
		link.name = "XinpuMemoryLink%d" % SOURCES.find(s)
		link.text = s[1]
		link.uri = s[0]
		link.tooltip_text=s[0]
		link.focus_mode = Control.FOCUS_ALL
		link.custom_minimum_size = Vector2(0, 32)
		link.add_theme_font_size_override("font_size", 14)
		sources.add_child(link)
	stage.caption_changed.connect(_set_caption.bind(app))
	stage.state_changed.connect(_on_state.bind(app))
	stage.cue.connect(_cue.bind(app))
	stage.preview()
	if autostart:
		stage.begin()
	app._layout_preview.call_deferred()

static func _start(app) -> void:
	var stage := _stage(app)
	if stage != null and stage.state == "preview":
		stage.begin()

static func _skip(app) -> void:
	var stage := _stage(app)
	if stage != null:
		stage.finish()

static func _replay(app) -> void:
	var stage := _stage(app)
	if stage != null and not stage.reduced_motion and stage.state == "ended":
		stage.begin()

static func _back(app) -> void:
	if not is_open(app):
		return
	var back: Variant = app.modal.get_meta(RETURN_META, Callable())
	if back is Callable and (back as Callable).is_valid():
		(back as Callable).call()
	else:
		app._close_modal()

static func _toggle_source(app) -> void:
	var box := _node(app, "XinpuMemorySourceBox")
	if box != null:
		box.visible = not box.visible
		app._layout_preview.call_deferred()

## 只在動畫一開始放一次輕柔提示音。
static func _cue(app) -> void:
	if is_instance_valid(app) and app.sound != null:
		app.sound.play_cue(CUE)

static func _set_caption(text: String, app) -> void:
	var l := _node(app, CAPTION) as Label
	if l != null:
		l.text = text

## 預覽：開始；播放中：略過；結束：再看一次；縮減動態：只有靜態四格。
static func _on_state(state: String, app) -> void:
	if not is_open(app):
		return
	app.modal.set_meta(STATE_META, state)
	var start := _node(app, "XinpuMemoryStart") as Button
	var skip := _node(app, "XinpuMemorySkip") as Button
	var replay := _node(app, "XinpuMemoryReplay") as Button
	var back := _node(app, "XinpuMemoryBack") as Button
	if start == null or skip == null or replay == null or back == null:
		return
	var focus: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	start.visible = state == "preview"
	skip.visible = state == "playing"
	replay.visible = state == "ended"
	start.disabled = state != "preview"
	skip.disabled = state != "playing"
	replay.disabled = state != "ended"
	var ret: Variant = app.modal.get_meta(RETURN_META, Callable())
	back.text = "返回上一頁" if ret is Callable and (ret as Callable).is_valid() else "返回"
	if focus == null or not (app.modal as Control).is_ancestor_of(focus) or not focus.is_visible_in_tree() or (focus is Button and not (focus as Button).visible):
		var target: Button = start if start.visible else (skip if skip.visible else (replay if replay.visible else back))
		target.grab_focus.call_deferred()
	app._layout_preview.call_deferred()

static func _focus(app) -> void:
	if not is_open(app):
		return
	var b := _node(app, "XinpuMemoryStart") as Button
	if b != null and b.is_visible_in_tree():
		b.grab_focus()

## 置中；舞台高度隨視窗縮放，1024x640 也放得下。
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	if not is_instance_valid(modal):
		return
	var memory := mode(app) == MODE_MEMORY
	var width := minf(720.0 if memory else 580.0, bounds.x - 24.0)
	var cap := bounds.y - 16.0
	var stage := _stage(app)
	if stage != null:
		stage.custom_minimum_size.y = clampf(bounds.y * 0.32, 150.0, 220.0)
	modal.size.x = width
	var height := minf(cap, 420.0)
	var outer := modal.find_child("ModalScroll", true, false) as Control
	var content := modal.find_child("ModalContent", true, false) as Control
	if outer != null and content != null:
		var chrome: float = modal.get_combined_minimum_size().y - outer.get_combined_minimum_size().y
		height = minf(cap, chrome + content.get_combined_minimum_size().y + 2.0)
	else:
		height = minf(cap, modal.get_combined_minimum_size().y + 2.0)
	modal.size = Vector2(width, height)
	modal.position = Vector2(floorf((bounds.x - width) / 2.0), floorf((bounds.y - height) / 2.0))

# ------------------------------------------------------------------- stage --

class Stage extends Control:
	signal caption_changed(text: String)
	signal state_changed(state: String)
	signal cue

	var reduced_motion := false
	var elapsed := 0.0
	var state := ""

	func _init() -> void:
		custom_minimum_size = Vector2(0, 190)
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		clip_contents = true
		set_process(false)

	func preview() -> void:
		elapsed = 0.0
		_enter("preview", CAPTION_PREVIEW)

	## 從頭開始。縮減動態：不計時，直接顯示靜態四格。
	func begin() -> void:
		cue.emit()
		if reduced_motion:
			elapsed = SECONDS
			_enter("still", CAPTION_STILL)
			return
		elapsed = 0.0
		_enter("playing", CAPTIONS[0])

	func finish() -> void:
		if state != "playing":
			return
		elapsed = SECONDS
		_enter("ended", CAPTION_END)

	func _enter(new_state: String, text: String) -> void:
		state = new_state
		set_process(new_state == "playing")
		set("accessibility_description", text)
		tooltip_text = text
		caption_changed.emit(text)
		state_changed.emit(new_state)
		queue_redraw()

	func _phase() -> int:
		return clampi(int(elapsed / SECONDS * float(PHASES)), 0, PHASES - 1)

	func _process(delta: float) -> void:
		if state != "playing":
			set_process(false)
			return
		var before := _phase()
		var frame := floori(elapsed * ART_FPS)
		elapsed = minf(elapsed + minf(delta, MAX_STEP), SECONDS)
		if elapsed >= SECONDS:
			finish()
			return
		var now := _phase()
		if now != before:
			caption_changed.emit(CAPTIONS[now])
		if floori(elapsed * ART_FPS) != frame:
			queue_redraw()

	func _draw() -> void:
		var whole := Rect2(Vector2.ZERO, size)
		match state:
			"playing":
				var p := _phase()
				var u := clampf(elapsed / SECONDS * float(PHASES) - float(p), 0.0, 1.0)
				if p > 0 and u < 0.25:
					_scene(whole, p - 1, 1.0, 1.0)
					_scene(whole, p, u, smoothstep(0.0, 0.25, u))
				else:
					_scene(whole, p, u, 1.0)
			"ended":
				_scene(whole, PHASES - 1, 1.0, 1.0)
			"still":
				var half := Vector2(floorf(size.x / 2.0), floorf(size.y / 2.0))
				for i in PHASES:
					var cell := Rect2(Vector2(i % 2, i / 2) * half, half)
					_scene(cell, i, 0.6, 1.0)
					draw_rect(cell, Color(0.23, 0.14, 0.09, 0.85), false, 2.0)
			_:
				_scene(whole, 0, 0.5, 1.0)
				var c := whole.get_center()
				var k := minf(size.y / 200.0, 1.0)
				draw_circle(c, 26.0 * k, Color(0.23, 0.14, 0.09, 0.55))
				draw_colored_polygon(PackedVector2Array([c + Vector2(-8, -13) * k, c + Vector2(-8, 13) * k, c + Vector2(14, 0) * k]), Color(1, 0.93, 0.75, 0.95))

	# 背景取自新埔庭院圖，再疊上階段道具；a 是淡入程度。
	func _scene(r: Rect2, p: int, u: float, a: float) -> void:
		_backdrop(r, p, a)
		var k := minf(r.size.y / 200.0, r.size.x / 520.0)
		var ground := r.position.y + r.size.y * 0.8
		match p:
			0: _harvest(r, k, ground, u, a)
			1: _trays(r, k, ground, u, a)
			2: _wind_sun(r, k, ground, u, a)
			_: _golden(r, k, ground, u, a)

	func _backdrop(r: Rect2, p: int, a: float) -> void:
		var tex := Art.texture()
		var tw := float(tex.get_width())
		var th := float(tex.get_height())
		var cell: Vector2i = Art.SITES[BACKDROP_SITES[p]]
		var cx := float(cell.x - 12) * 16.0 + 8.0
		var cy := float(cell.y - 13) * 16.0
		var sw := minf(320.0, tw)
		var sh := minf(sw * r.size.y / maxf(r.size.x, 1.0), th)
		var sx := clampf(cx - sw / 2.0, 0.0, tw - sw)
		var sy := clampf(cy - sh * 0.7, 0.0, th - sh)
		draw_texture_rect_region(tex, r, Rect2(floorf(sx), floorf(sy), sw, sh), Color(1, 1, 1, a))

	func _c(col: Color, a: float) -> Color:
		return Color(col.r, col.g, col.b, col.a * a)

	func _ell(center: Vector2, rx: float, ry: float, col: Color) -> void:
		var pts := PackedVector2Array()
		for i in 20:
			var an := TAU * float(i) / 20.0
			pts.append(center + Vector2(cos(an) * rx, sin(an) * ry))
		draw_colored_polygon(pts, col)

	func _tray(center: Vector2, k: float, a: float, fruit: Color, count: int) -> void:
		_ell(center + Vector2(0, 3.0 * k), 46.0 * k, 15.0 * k, _c(Art.OUT, a))
		_ell(center, 44.0 * k, 13.0 * k, _c(Art.BAMBOO_DK, a))
		_ell(center + Vector2(0, -1.0 * k), 40.0 * k, 10.0 * k, _c(Art.BAMBOO, a))
		for i in count:
			var x := (float(i) - float(count - 1) / 2.0) * 13.0 * k
			draw_circle(center + Vector2(x, (-3.0 if i % 2 == 0 else 2.0) * k), 7.0 * k, _c(fruit, a))

	# 採收削皮：果子依序被削成淺色，旁邊一條果皮慢慢捲長。
	func _harvest(r: Rect2, k: float, ground: float, u: float, a: float) -> void:
		for i in 5:
			var c := Vector2(r.position.x + r.size.x * (0.2 + 0.15 * float(i)), ground - 16.0 * k)
			var peeled := clampf(u * 5.0 - float(i) * 0.8, 0.0, 1.0)
			draw_circle(c + Vector2(0, 3.0 * k), 15.0 * k, _c(Art.OUT, a))
			draw_circle(c, 14.0 * k, _c(Art.ORANGE_DK.lerp(Art.ORANGE_LT, peeled), a))
			draw_rect(Rect2(c + Vector2(-5, -17) * k, Vector2(10, 4) * k), _c(Art.CALYX, a))
			if peeled > 0.0:
				draw_arc(c + Vector2(20, -2) * k, 9.0 * k, 0.0, TAU * peeled * 0.8, 14, _c(Art.OCHRE, a), maxf(2.0 * k, 1.0))

	# 圓竹篩：三面篩子輪流滑進來。
	func _trays(r: Rect2, k: float, ground: float, u: float, a: float) -> void:
		for i in 3:
			var t := clampf(u * 2.2 - float(i) * 0.45, 0.0, 1.0)
			var slide := (1.0 - t * t * (3.0 - 2.0 * t)) * -60.0 * k
			var c := Vector2(r.position.x + r.size.x * (0.25 + 0.25 * float(i)) + slide, ground - 8.0 * k)
			_tray(c, k, a * maxf(t, 0.15), Art.ORANGE, 5)

	# 九降風與日曬：風線橫過畫面，太陽微亮，果色慢慢變深變金，水氣淡淡升起。
	func _wind_sun(r: Rect2, k: float, ground: float, u: float, a: float) -> void:
		var sun := Vector2(r.position.x + r.size.x * 0.84, r.position.y + r.size.y * 0.2)
		draw_circle(sun, 30.0 * k, Color(1, 0.9, 0.5, 0.18 * a))
		draw_circle(sun, 18.0 * k, Color(1, 0.93, 0.6, 0.85 * a))
		var fruit := Art.ORANGE.lerp(Art.OCHRE, u)
		for i in 3:
			_tray(Vector2(r.position.x + r.size.x * (0.25 + 0.25 * float(i)), ground - 8.0 * k), k, a, fruit, 5)
			var rise := fposmod(u * 1.2 + float(i) * 0.31, 1.0)
			draw_circle(Vector2(r.position.x + r.size.x * (0.25 + 0.25 * float(i)) + 8.0 * k, ground - 28.0 * k - rise * 44.0 * k), 3.0 * k, Color(0.9, 0.96, 1, 0.4 * (1.0 - rise) * a))
		for i in 4:
			var y := r.position.y + r.size.y * (0.28 + 0.1 * float(i))
			var x := r.position.x + fposmod(u * r.size.x * 0.5 + float(i) * r.size.x * 0.23, r.size.x * 1.2) - r.size.x * 0.1
			draw_line(Vector2(x, y), Vector2(x + 54.0 * k, y), Color(1, 1, 1, 0.38 * a), maxf(2.0 * k, 1.0))

	# 金黃柿餅：暖光覆上，中間是庭院的竹篩，兩旁小篩。
	func _golden(r: Rect2, k: float, ground: float, u: float, a: float) -> void:
		draw_rect(r, Color(1.0, 0.82, 0.38, 0.12 * a))
		var gold := Color("e0a830")
		_tray(Vector2(r.position.x + r.size.x * 0.2, ground - 6.0 * k), k * 0.8, a, gold, 5)
		_tray(Vector2(r.position.x + r.size.x * 0.8, ground - 6.0 * k), k * 0.8, a, gold, 5)
		var icon := Art.basket_icon()
		var side := 96.0 * k
		draw_texture_rect(icon, Rect2(r.get_center() + Vector2(-side / 2.0, -side * 0.55), Vector2(side, side)), false, Color(1, 1, 1, a))
		for i in 3:
			var tw := 0.5 + 0.5 * sin(u * TAU * 1.5 + float(i) * 2.1)
			var sp := r.get_center() + Vector2((float(i) - 1.0) * 70.0 * k, -50.0 * k - float(i % 2) * 14.0 * k)
			var col := Color(1, 0.97, 0.75, 0.75 * tw * a)
			draw_line(sp + Vector2(-5, 0) * k, sp + Vector2(5, 0) * k, col, maxf(2.0 * k, 1.0))
			draw_line(sp + Vector2(0, -5) * k, sp + Vector2(0, 5) * k, col, maxf(2.0 * k, 1.0))
