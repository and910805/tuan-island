extends RefCounted
## 嘉義新港「陶彩日」事件頁。規則與進度全在伺服器；這裡只讀快照 own_xingang_tile_day
## {phase, year, watching, can_submit, can_claim, claimed, own_tile ([] 或 [釉色, 紋樣]), gallery ([[釉色, 紋樣], …]，沒有身分}，
## 並用 session.perform("xingang_tile_day", 格子, 動詞) 送動作。
##
## 四個站點各一頁（open(app, site)），每頁只放該站能做的事，1024×640 放大字也不需捲動：
##   board  木牌：像素導覽圖（輪廓＋路線）與三步說明。
##   bench  拼陶桌：選一種釉色（3）→ 三種紋樣各有即時像素預覽 → 「做這片」送出 tile:<釉色>:<紋樣>；
##          補辦時段 claim 也在這裡。
##   kiln   開窯處：17:00 開窯後的陶片牆（只有圖樣，沒有人名）；平常日子 claim 在這裡。
##   memory 回憶：短故事＋隨進度修復的插圖；引用 1961 年資料並標明人物與小場景為虛構。
## 結構只建一次，refresh() 只改文字、圖與可見性；送出後以序號擋掉重複與過期回覆（handle_result）。
## 縮減動態時，陶片牆直接顯示完整，不做逐片翻出動畫。
const Pixel = preload("res://scripts/inventory_pixel_theme.gd")
const Art = preload("res://scripts/xingang_tile_show_art.gd")

const Event = preload("res://scripts/xingang_tile_day.gd")
const Venue = preload("res://scripts/xingang_pottery.gd")
const LAYOUT := Event.KEY
const TITLE := Event.TITLE
const SITES := Venue.ORDER
const SITE_NAMES := {"board": "木牌", "bench": "拼陶桌", "kiln": "開窯處", "memory": "老屋簷的回憶"}
const REF_URL := "https://nchdb.boch.gov.tw/city/cyhg/assets/overview/monument/19850819000066/"
const REF_TEXT := "1961 年，新港奉天宮重修三川門剪黏，採用了洪坤福的交趾燒作品。"
const FICTION_TEXT := "阿釉、窯坊與修牆故事為遊戲原創。"
const STORY := [
	"小學徒阿釉抬頭看老屋簷。牆上的彩陶褪了色，還缺了幾片。",
	"今天你燒好的陶片被排進牆裡，缺口亮起一小塊釉色，阿釉笑著說：「這片是你的。」",
	"整面牆終於補齊了。傍晚的光照過去，每一片都不一樣，卻湊成同一幅圖。",
]
const STEPS := [
	["① 木牌", "看流程與路線"],
	["② 拼陶桌", "選釉色與紋樣"],
	["③ 開窯處", "17:00 看陶片牆"],
	["④ 回憶", "讀一則小故事"],
]
const PHASE_LINES := {
	"upcoming": ["陶彩日還沒到。", 0],
	"invite": ["明天陶彩日，記得來新港陶坊。", 0],
	"waiting": ["今天還沒開場，再等一下。", 0],
	"open": ["拼陶桌開放中，17:00 開窯展示。", 1],
	"show": ["開窯展示中，大家的陶片排成一面牆。", 1],
	"closed": ["今天的陶彩日收攤了。", 0],
	"replay": ["補辦時段：拼陶桌與領取都在這裡。", 1],
}
const SCALE_ROUTE := 5
const SCALE_WALL := 5
const SCALE_MEMORY := 3
const SITE_META := "xtd_site"
const PENDING := "xtd_pending"
const PENDING_AT := "xtd_pending_at"
const PAYLOAD := "xtd_payload"
const SIG := "xtd_sig"
const GLAZE_META := "xtd_glaze"
const WALL_SHOWN := "xtd_wall_shown"
const WALL_TWEEN := "xtd_wall_tween"
const KILN_MODE := "xtd_kiln_mode"
const KILN_SEEN := "xtd_kiln_seen"
const KILN_DOOR := "xtd_kiln_door"
const MODE_WALL := "wall"
const MODE_PLAY := "playing"
const MODE_STILL := "still"
const PENDING_TIMEOUT_MS := 6000
const INK := Color("3b2f28")
const MUTED := Color("7a6f58")
const WARN := Color("9c4b32")
const GOOD := Color("3e664b")
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"

# ------------------------------------------------------------ pure helpers --

static func state(s: Dictionary) -> Dictionary:
	var v: Variant = s.get(Event.VIEW_KEY, {})
	return v if v is Dictionary else {}

static func norm_site(site: String) -> String:
	return site if site in SITES else "board"

static func phase_of(s: Dictionary) -> String:
	return str(state(s).get("phase", "upcoming"))

static func flag(s: Dictionary, key: String) -> bool:
	var v: Variant = state(s).get(key, false)
	return v is bool and v

static func year_of(s: Dictionary) -> int:
	var v: Variant = state(s).get("year", 0)
	return int(v) if v is int or v is float else 0

## [釉色, 紋樣]；不合法回空陣列。
static func own_tile(s: Dictionary) -> Array:
	var v: Variant = state(s).get("own_tile", [])
	if v is Array and (v as Array).size() == 2:
		var g: int = int((v as Array)[0])
		var p: int = int((v as Array)[1])
		if Art.clean(g, p):
			return [g, p]
	return []

static func gallery(s: Dictionary) -> Array:
	var v: Variant = state(s).get("gallery", [])
	return Art.clean_gallery(v) if v is Array else []

## 回憶頁插圖的階段：0 褪色、1 做好自己的陶片（或正在看）、2 已領走彩陶牌。
static func story_stage(s: Dictionary) -> int:
	if flag(s, "claimed"):
		return 2
	if not own_tile(s).is_empty() or flag(s, "watching"):
		return 1
	return 0

## 領取在哪一站：補辦時段在拼陶桌，其餘在開窯處（和世界規則一致）。
static func claim_site(s: Dictionary) -> String:
	return "bench" if phase_of(s) == "replay" else "kiln"

static func submit_extra(g: int, p: int) -> String:
	return "tile:%d:%d" % [g, p]

## 這一步在這個站現在能不能送。
static func allowed(s: Dictionary, extra: String, site: String) -> bool:
	site = norm_site(site)
	if extra == "claim":
		return flag(s, "can_claim") and site == claim_site(s)
	var parts := extra.split(":")
	if parts.size() == 3 and parts[0] == "tile" and parts[1].is_valid_int() and parts[2].is_valid_int():
		return site == "bench" and flag(s, "can_submit") and Art.clean(int(parts[1]), int(parts[2]))
	return false

static func cell_for(extra: String, s: Dictionary) -> Vector2i:
	return Venue.SITES[claim_site(s) if extra == "claim" else "bench"]

## 一行狀態與顏色：[文字, Color]。
static func status_text(s: Dictionary, site: String) -> Array:
	site = norm_site(site)
	if site=="memory":return ["屋簷下的舊彩陶",INK]
	if state(s).is_empty():
		return ["新港的陶彩日還沒有消息。", MUTED]
	if site == "kiln" and Venue.host_present(s) and not flag(s,"watching"):
		return ["阿土師：窯還熱著。等到 17:00，再一起來揭曉陶片。", INK]
	var line: Array = PHASE_LINES.get("show" if flag(s,"watching") else phase_of(s), ["陶彩日", 0])
	var base: String = str(line[0])
	if flag(s, "claimed"):
		return ["彩陶牌已經收進背包了。", GOOD]
	if flag(s, "can_claim"):
		var where: String = str(SITE_NAMES[claim_site(s)])
		if site == claim_site(s):
			return ["你的陶片燒好了！在這裡領一塊彩陶牌。", GOOD]
		return ["你的陶片燒好了，到%s領彩陶牌。" % where, GOOD]
	if site == "bench":
		if not own_tile(s).is_empty():
			return ["你已經做好今天的陶片，等 17:00 開窯。", GOOD]
		if flag(s, "can_submit"):
			return ["先選釉色，再選紋樣，每人今天做一片。", INK]
	if site == "kiln" and not flag(s,"watching") and gallery(s).is_empty():
		return ["窯還沒開。17:00 開窯後，這裡會排出陶片牆。", MUTED]
	return [base, INK if int(line[1]) == 1 else MUTED]

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout", "") == LAYOUT

static func _site(app) -> String:
	return str(app.modal.get_meta(SITE_META, "board")) if is_open(app) else "board"

static func _name(node: Control, text: String) -> void:
	node.tooltip_text = text
	if "accessibility_name" in node:
		node.set("accessibility_name", text)

static func open(app, site: String = "board") -> void:
	site = norm_site(site)
	var body: VBoxContainer = app._open_modal(TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(SITE_META, site)
	app.modal.set_meta(GLAZE_META, 0)
	app.modal.set_meta(WALL_SHOWN, -1)
	app.modal.set_meta(KILN_MODE, MODE_WALL)
	app.modal.set_meta(KILN_SEEN, false)
	app.modal.set_meta(KILN_DOOR, false)
	body.add_theme_constant_override("separation", 6)
	var status: Label = app.label("", 17)
	status.name = "XtdStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(status)
	match site:
		"board":
			_build_board(app, body)
		"bench":
			_build_bench(app, body)
		"kiln":
			_build_kiln(app, body)
		_:
			_build_memory(app, body)
	_build_footer(app, body)
	app.modal.set_meta(SIG, 0)
	refresh(app)
	app._layout_preview.call_deferred()
	_focus_start.call_deferred(app)

static func _picture(id: String, scale_px: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.name = id
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.custom_minimum_size = scale_px
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return r

static func _paper(parent: Node, id: String) -> VBoxContainer:
	var card := PanelContainer.new()
	card.name = id
	card.add_theme_stylebox_override("panel", Pixel.paper_style())
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	card.add_child(col)
	return col

static func _label(app, parent: Node, id: String, size: int, color: Color = INK, wrap: bool = false) -> Label:
	var l: Label = app.label("", size)
	l.name = id
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

static func _button(app, parent: Node, id: String, caption: String, extra: String) -> Button:
	var b: Button = app.button(caption, _send.bind(app, extra))
	b.name = id
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 38)
	b.add_theme_font_size_override("font_size", 16)
	parent.add_child(b)
	return b

static func _build_board(app, body: VBoxContainer) -> void:
	var size := Vector2(104, 44) * float(SCALE_ROUTE)
	var pic := _picture("XtdRoute", size)
	pic.texture = Art.route_texture()
	body.add_child(pic)
	_name(pic, "導覽圖：木牌、拼陶桌、開窯處、回憶屋簷，由左到右")
	var steps := HBoxContainer.new()
	steps.name = "XtdSteps"
	steps.custom_minimum_size.x = size.x
	steps.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	steps.add_theme_constant_override("separation", 0)
	body.add_child(steps)
	for i in STEPS.size():
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 0)
		steps.add_child(col)
		var head := _label(app, col, "XtdStepName%d" % i, 15, INK)
		head.text = str(STEPS[i][0])
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var note := _label(app, col, "XtdStepNote%d" % i, 13, MUTED)
		note.text = str(STEPS[i][1])
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var route:Button=app.button("查看會場地圖",app._calendar_open_route.bind(Event.KEY,Venue.REGION))
	route.name="XtdMapButton"
	route.size_flags_horizontal=Control.SIZE_SHRINK_END
	body.add_child(route)

static func _build_bench(app, body: VBoxContainer) -> void:
	var glaze_title := _label(app, body, "XtdGlazeTitle", 15, MUTED)
	glaze_title.text = "① 選釉色"
	var glazes := HBoxContainer.new()
	glazes.name = "XtdGlazes"
	glazes.add_theme_constant_override("separation", 8)
	body.add_child(glazes)
	for g in 3:
		var b: Button = app.button(str(Art.GLAZE_NAMES[g]), _pick_glaze.bind(app, g))
		b.name = "XtdGlaze%d" % g
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_ALL
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 40)
		b.add_theme_font_size_override("font_size", 16)
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 30)
		b.icon = Art.tile_texture(g, 0)
		_name(b, "釉色：%s" % Art.GLAZE_NAMES[g])
		glazes.add_child(b)
	var pat_title := _label(app, body, "XtdPatternTitle", 15, MUTED)
	pat_title.text = "② 選紋樣（預覽會跟著釉色變）"
	var cards := HBoxContainer.new()
	cards.name = "XtdPatterns"
	cards.add_theme_constant_override("separation", 8)
	body.add_child(cards)
	for p in 3:
		var col := _paper(cards, "XtdPattern%d" % p)
		var pic := _picture("XtdPreview%d" % p, Vector2(72, 72))
		col.add_child(pic)
		var cap := _label(app, col, "XtdPatternName%d" % p, 15, INK)
		cap.text = str(Art.PATTERN_NAMES[p])
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var make: Button = app.button("做這片", _make.bind(app, p))
		make.name = "XtdMake%d" % p
		make.focus_mode = Control.FOCUS_ALL
		make.custom_minimum_size = Vector2(0, 38)
		make.add_theme_font_size_override("font_size", 16)
		col.add_child(make)
	var mine := HBoxContainer.new()
	mine.name = "XtdMine"
	mine.add_theme_constant_override("separation", 10)
	body.add_child(mine)
	var mine_pic := _picture("XtdMinePicture", Vector2(48, 48))
	mine.add_child(mine_pic)
	var mine_text := _label(app, mine, "XtdMineText", 15, GOOD)
	mine_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mine_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_button(app, mine, "XtdClaimBench", "領取彩陶牌", "claim")

## 開窯儀式的畫布：只畫 Art.draw_opening，時間只在這個節點裡走，不碰遊戲計時。
class KilnScene extends Control:
	const ArtLib = preload("res://scripts/xingang_tile_show_art.gd")
	signal door_opened
	signal finished
	var elapsed: float = 0.0
	var reduced: bool = false
	var _door: bool = false
	var _done: bool = false

	func _ready() -> void:
		if reduced:
			elapsed = ArtLib.KILN_SEQUENCE_SECONDS
			_done = true
		set_process(not reduced)

	func _process(delta: float) -> void:
		if _done:
			return
		var total: float = ArtLib.KILN_SEQUENCE_SECONDS
		var previous_frame := floori(elapsed * 30.0)
		elapsed = minf(elapsed + delta, total)
		if not _door and elapsed >= ArtLib.KILN_LIFT_SECONDS:
			_door = true
			door_opened.emit()
		if floori(elapsed * 30.0) != previous_frame:
			queue_redraw()
		if elapsed >= total:
			_done = true
			set_process(false)
			finished.emit()

	func _draw() -> void:
		ArtLib.draw_opening(self, size, elapsed, reduced)

static func _build_kiln(app, body: VBoxContainer) -> void:
	var size := Vector2(Art.wall_size()) * float(SCALE_WALL)
	var pic := _picture("XtdWall", size)
	body.add_child(pic)
	var note := _label(app, body, "XtdWallNote", 14, MUTED)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.name = "XtdKilnActions"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	body.add_child(row)
	_button(app, row, "XtdClaimKiln", "領取彩陶牌", "claim")
	_kiln_button(app, row, "XtdWatchKiln", "請陶師開窯", _watch_kiln)
	_kiln_button(app, row, "XtdSkipKiln", "略過動畫", _skip_kiln)
	_kiln_button(app, row, "XtdKilnWall", "看陶片牆", _back_to_wall)

static func _kiln_button(app, parent: Node, id: String, caption: String, handler: Callable) -> Button:
	var b: Button = app.button(caption, handler.bind(app))
	b.name = id
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 38)
	b.add_theme_font_size_override("font_size", 16)
	b.visible = false
	parent.add_child(b)
	return b

static func _kiln_mode(app) -> String:
	return str(app.modal.get_meta(KILN_MODE, MODE_WALL)) if is_open(app) else MODE_WALL

## 讓陶師開窯：只有看展中（watching）才有；播放中不重複開始。
static func _watch_kiln(app) -> void:
	if not is_open(app) or _site(app) != "kiln" or not flag(app.session.snapshot, "watching"):
		return
	if _kiln_mode(app) != MODE_WALL:
		return
	_enter_scene(app, MODE_STILL if _reduced(app) else MODE_PLAY)
	if _kiln_mode(app) == MODE_STILL and app.sound:
		app.sound.play_cue("kiln_shutter")
	refresh(app)

static func _enter_scene(app, mode: String) -> void:
	_drop_scene(app)
	var wall := _node(app, "XtdWall")
	if wall == null:
		return
	var scene := KilnScene.new()
	scene.name = "XtdKilnScene"
	scene.custom_minimum_size = Vector2(Art.KILN_W,Art.KILN_H)*3.0
	scene.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	scene.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene.reduced = mode == MODE_STILL
	scene.clip_contents = true
	_name(scene, "開窯動畫：陶師升起窯門，暖光慢慢透出" if mode == MODE_PLAY else "窯門開啟後的靜態畫面")
	app.modal.set_meta(KILN_MODE, mode)
	app.modal.set_meta(KILN_DOOR, mode == MODE_STILL)
	wall.get_parent().add_child(scene)
	wall.get_parent().move_child(scene, wall.get_index() + 1)
	wall.visible = false
	if mode == MODE_PLAY:
		scene.door_opened.connect(_on_door_opened.bind(app))
		scene.finished.connect(_back_to_wall.bind(app))

static func _drop_scene(app) -> void:
	var scene := _node(app, "XtdKilnScene")
	if scene != null:
		scene.get_parent().remove_child(scene)
		scene.queue_free()

static func _on_door_opened(app) -> void:
	if is_open(app) and _kiln_mode(app) == MODE_PLAY:
		app.modal.set_meta(KILN_DOOR, true)
		if app.sound:
			app.sound.play_cue("kiln_shutter")
		refresh(app)

static func _skip_kiln(app) -> void:
	if is_open(app) and _kiln_mode(app) == MODE_PLAY:
		_back_to_wall(app)

## 播完、略過或「看陶片牆」：立刻畫出目前真實的陶片牆，不會再自動重播。
static func _back_to_wall(app) -> void:
	if not is_open(app) or _kiln_mode(app) == MODE_WALL:
		return
	_leave_scene(app)
	app.modal.set_meta(KILN_SEEN, true)
	var tween: Variant = app.modal.get_meta(WALL_TWEEN) if app.modal.has_meta(WALL_TWEEN) else null
	if tween is Tween:
		(tween as Tween).kill()
	var s: Dictionary = app.session.snapshot
	var tiles := gallery(s)
	_paint_wall(app, tiles, own_tile(s), tiles.size())
	refresh(app)

static func _leave_scene(app) -> void:
	_drop_scene(app)
	app.modal.set_meta(KILN_MODE, MODE_WALL)
	app.modal.set_meta(KILN_DOOR, false)
	_set_visible(_node(app, "XtdWall"), true)

static func _build_memory(app, body: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.name = "XtdMemory"
	row.add_theme_constant_override("separation", 12)
	body.add_child(row)
	var pic := _picture("XtdMemoryPicture", Vector2(88, 46) * float(SCALE_MEMORY))
	pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(pic)
	var col := _paper(row, "XtdStory")
	for i in STORY.size():
		var line := _label(app, col, "XtdStory%d" % i, 15, INK, true)
		line.text = STORY[i]
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.custom_minimum_size.x = 300
	var fiction := _label(app, col, "XtdFiction", 13, WARN, true)
	fiction.text = FICTION_TEXT
	fiction.custom_minimum_size.x = 300
	var ref := _label(app, col, "XtdRef", 13, MUTED, true)
	ref.text = REF_TEXT
	ref.custom_minimum_size.x = 300
	var link := LinkButton.new()
	link.name = "XtdRefLink"
	link.text = "查看新港奉天宮的文化資產資料"
	link.uri = REF_URL
	link.focus_mode = Control.FOCUS_ALL
	link.add_theme_font_size_override("font_size", 12)
	for key:String in ["font_color","font_focus_color","font_hover_color","font_pressed_color"]:
		link.add_theme_color_override(key,GOOD)
	link.tooltip_text = "開啟嘉義縣文化資產資料頁（會用瀏覽器開啟）"
	col.add_child(link)

static func _build_footer(app, body: VBoxContainer) -> void:
	var foot := HBoxContainer.new()
	foot.name = "XtdFooter"
	foot.alignment = BoxContainer.ALIGNMENT_END
	body.add_child(foot)
	var year := _label(app, foot, "XtdYear", 13, MUTED)
	year.size_flags_horizontal = Control.SIZE_EXPAND_FILL


## main._layout_preview：置中、高度跟著內容；1024×640 放大字也塞得進。
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(700.0, bounds.x - 24.0)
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

static func _pick_glaze(app, g: int) -> void:
	if not is_open(app):
		return
	app.modal.set_meta(GLAZE_META, g)
	refresh(app)

static func _make(app, p: int) -> void:
	_send(app, submit_extra(int(app.modal.get_meta(GLAZE_META, 0)), p))

static func _clear_pending(app) -> void:
	app.modal.remove_meta(PENDING)
	app.modal.remove_meta(PENDING_AT)
	app.modal.remove_meta(PAYLOAD)

static func _pending(app) -> bool:
	if not app.modal.has_meta(PENDING):
		return false
	# 結果一直沒回來（斷線或被丟掉）就放行，避免整頁卡住。
	if Time.get_ticks_msec() - int(app.modal.get_meta(PENDING_AT, 0)) > PENDING_TIMEOUT_MS:
		_clear_pending(app)
		return false
	return true

static func _send(app, extra: String) -> void:
	if not is_open(app) or _pending(app):
		return
	var s: Dictionary = app.session.snapshot
	if not allowed(s, extra, _site(app)):
		refresh(app)
		return
	app.modal.set_meta(PENDING, app.session.counter + 1)
	app.modal.set_meta(PENDING_AT, Time.get_ticks_msec())
	app.modal.set_meta(PAYLOAD, extra)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = ""
	app.session.perform(Event.ACTION, cell_for(extra, s), extra)
	refresh(app)

## 只認「同一個序號、同一個動作」的回覆；別頁、別的動作或過期的結果一律忽略。
static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != Event.ACTION or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	var payload: String = str(app.modal.get_meta(PAYLOAD, ""))
	_clear_pending(app)
	var ok: bool = bool(result.get("ok", false))
	if is_instance_valid(app.modal_feedback):
		var message := str(result.get("message", ""))
		if not ok and message.is_empty():
			message = DEFAULT_FAIL
		app.modal_feedback.text = message
	if ok and app.sound:
		app.sound.play_cue("reward" if payload == "claim" else "build_set")
	refresh(app)
	_focus(app)

static func refresh_open(app) -> void:
	if is_open(app):
		refresh(app)

# ------------------------------------------------------------------ updates --

static func _node(app, id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_open(app) else null

static func _set_text(node: Control, text: String) -> void:
	if node != null and node.get("text") != text:
		node.set("text", text)

static func _set_visible(node: Control, shown: bool) -> void:
	if node != null and node.visible != shown:
		node.visible = shown

static func _set_enabled(node: Control, enabled: bool) -> void:
	if node is BaseButton and (node as BaseButton).disabled == enabled:
		(node as BaseButton).disabled = not enabled

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var site := _site(app)
	var line := status_text(s, site)
	var status := _node(app, "XtdStatus") as Label
	if status != null:
		_set_text(status, str(line[0]))
		status.add_theme_color_override("font_color", line[1])
	var year := year_of(s)
	var footer:="第 %d 年　%s"%[year+1,SITE_NAMES[site]]
	if site in ["board","bench"]:
		var feature:Dictionary=state(s).get("focus",Event.focus(year))
		footer+="　今年主題・%s／%s"%[feature.glaze_name,feature.pattern_name]
	_set_text(_node(app, "XtdYear"),footer)
	var busy:bool = app.modal.has_meta(PENDING)
	match site:
		"bench":
			_refresh_bench(app, s, busy)
		"kiln":
			_refresh_kiln(app, s, busy)
		"memory":
			_refresh_memory(app, s)
	var signature := hash([site, line, state(s)])
	if signature != int(app.modal.get_meta(SIG, 0)):
		app.modal.set_meta(SIG, signature)
		app._layout_preview.call_deferred()
	_focus(app)

static func _refresh_bench(app, s: Dictionary, busy: bool) -> void:
	var glaze: int = clampi(int(app.modal.get_meta(GLAZE_META, 0)), 0, 2)
	var mine := own_tile(s)
	var can_make := flag(s, "can_submit") and mine.is_empty() and not busy
	for g in 3:
		var b := _node(app, "XtdGlaze%d" % g) as Button
		if b != null:
			b.set_pressed_no_signal(g == glaze)
			_set_enabled(b, mine.is_empty())
	for p in 3:
		var pic := _node(app, "XtdPreview%d" % p) as TextureRect
		if pic != null:
			pic.texture = Art.tile_texture(glaze, p)
		var make := _node(app, "XtdMake%d" % p) as Button
		if make != null:
			_set_enabled(make, can_make and allowed(s, submit_extra(glaze, p), "bench"))
			_name(make, "做%s%s" % [Art.GLAZE_NAMES[glaze], Art.PATTERN_NAMES[p]])
	var show_mine := not mine.is_empty()
	_set_visible(_node(app, "XtdMine"), show_mine)
	if show_mine:
		(_node(app, "XtdMinePicture") as TextureRect).texture = Art.tile_texture(int(mine[0]), int(mine[1]))
		_set_text(_node(app, "XtdMineText"), "你的陶片：%s・%s" % [Art.GLAZE_NAMES[int(mine[0])], Art.PATTERN_NAMES[int(mine[1])]])
	var claim := _node(app, "XtdClaimBench")
	_set_visible(claim, show_mine and allowed(s, "claim", "bench"))
	_set_enabled(claim, not busy)

static func _refresh_kiln(app, s: Dictionary, busy: bool) -> void:
	var tiles := gallery(s)
	var mine := own_tile(s)
	var watching := flag(s, "watching")
	var mode := _kiln_mode(app)
	# 不再看展，或縮減動態中途打開：回到牆／改成靜態完成畫面，不留半截動畫。
	if mode != MODE_WALL and not watching:
		_leave_scene(app)
		mode = MODE_WALL
	elif mode == MODE_PLAY and _reduced(app):
		_enter_scene(app, MODE_STILL)
		mode = MODE_STILL
	if mode == MODE_WALL:
		_show_wall(app, tiles, mine)
	_set_visible(_node(app, "XtdStatus"), mode == MODE_WALL)
	var note := ""
	if mode == MODE_PLAY:
		note = "阿土師慢慢升起窯門，火光透了出來。" if bool(app.modal.get_meta(KILN_DOOR, false)) else "阿土師：先讓窯裡的火歇一歇。"
	elif mode == MODE_STILL:
		note = "窯門已經打開。按「看陶片牆」看今天的陶片。"
	elif tiles.is_empty():
		note = "牆上的格子還空著。"
	else:
		note = "今天排上牆的陶片共 %d 片，金框標出你的圖樣。" % tiles.size() if not mine.is_empty() else "今天排上牆的陶片共 %d 片。" % tiles.size()
	_set_text(_node(app, "XtdWallNote"), note)
	var claim := _node(app, "XtdClaimKiln")
	_set_visible(claim, mode == MODE_WALL and allowed(s, "claim", "kiln"))
	_set_enabled(claim, not busy)
	var watch := _node(app, "XtdWatchKiln")
	_set_visible(watch, watching and mode == MODE_WALL)
	_set_text(watch, "重看開窯" if bool(app.modal.get_meta(KILN_SEEN, false)) else "請陶師開窯")
	_set_visible(_node(app, "XtdSkipKiln"), mode == MODE_PLAY)
	_set_visible(_node(app, "XtdKilnWall"), mode == MODE_STILL)

static func _reduced(app) -> bool:
	return app.view != null and bool(app.view.get("reduced_motion"))

static func _paint_wall(app, tiles: Array, mine: Array, shown: int) -> void:
	var pic := _node(app, "XtdWall") as TextureRect
	if pic == null:
		return
	pic.texture = Art.wall_texture(tiles, mine, shown)
	app.modal.set_meta(WALL_SHOWN, shown)

## 第一次打開且有陶片時逐片翻出；縮減動態或已看過就直接顯示。
static func _show_wall(app, tiles: Array, mine: Array) -> void:
	var shown := int(app.modal.get_meta(WALL_SHOWN, -1))
	var target := tiles.size()
	var tween: Variant = app.modal.get_meta(WALL_TWEEN) if app.modal.has_meta(WALL_TWEEN) else null
	if tween is Tween and (tween as Tween).is_running():
		return
	if shown == target:
		return
	if _reduced(app) or target == 0 or shown > target:
		_paint_wall(app, tiles, mine, target)
		return
	var from := maxi(shown, 0)
	var t:Tween = app.modal.create_tween()
	app.modal.set_meta(WALL_TWEEN, t)
	t.tween_method(func(v: float): _paint_wall(app, tiles, mine, int(v)), float(from), float(target), clampf(0.07 * float(target - from), 0.3, 1.6))
	t.tween_callback(func(): _paint_wall(app, tiles, mine, target))

static func _refresh_memory(app, s: Dictionary) -> void:
	var stage := story_stage(s)
	var pic := _node(app, "XtdMemoryPicture") as TextureRect
	if pic != null:
		pic.texture = Art.memory_texture(stage)
		_name(pic, "老屋簷下的陶片牆：%s" % ["褪色又缺片", "左半邊修好了", "整面修復完成"][stage])
	for i in STORY.size():
		_set_visible(_node(app, "XtdStory%d" % i), i <= stage)

# -------------------------------------------------------------------- focus --

static func _usable(control: Control) -> bool:
	return control != null and control.is_visible_in_tree() and control.focus_mode == Control.FOCUS_ALL \
		and not (control is BaseButton and (control as BaseButton).disabled)

## 這一刻最該按的下一顆。
static func _next_control(app) -> Control:
	var order: Array = []
	match _site(app):
		"bench":
			order = ["XtdClaimBench", "XtdMake0", "XtdMake1", "XtdMake2", "XtdGlaze%d" % int(app.modal.get_meta(GLAZE_META, 0))]
		"kiln":
			order = ["XtdSkipKiln", "XtdClaimKiln", "XtdKilnWall", "XtdWatchKiln"]
		"memory":
			order = ["XtdRefLink"]
	order.append("XtdClose")
	for id in order:
		var control := _node(app, str(id))
		if _usable(control):
			return control
	return null

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	# 原控制還能按就不動；焦點不在本頁或原控制已灰掉，才接到下一步。
	if owner != null and app.modal.is_ancestor_of(owner) and _usable(owner):
		return
	var next := _next_control(app)
	if next != null:
		next.grab_focus()

static func _focus_start(app) -> void:
	if not is_open(app):
		return
	var next := _next_control(app)
	if next != null:
		next.grab_focus()
