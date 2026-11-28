extends RefCounted
## 新北坪林「冬日茶席」事件頁。規則與進度全在伺服器；這裡只讀快照 own_pinglin_winter_tea
## {phase, year, watching, can_brew, can_claim, claimed, own_brew ([] 或 [溫度, 浸泡, 茶源]), gallery, clues (3 句), snack}，
## 並用 session.perform(Event.ACTION, 格子, 動詞) 送 brew:<溫度0..2>:<浸泡0..2>:<茶源0..1> 或 claim。
##
## 四個站點各一頁（open(app, site)），1024×640 放大字也不需捲動：
##   board  木牌：導覽圖與三步說明，可開路線。
##   brew   泡茶桌：選溫度、浸泡、茶源（0 自家山茶、1 霧茶）→ 三條線索＋即時預覽杯 → 「泡這杯」；補辦時段 claim 也在這裡。
##   share  分茶處：17:00 三張茶桌動畫，旁觀者也歡迎；練習過就能在這裡領獎勵。
##   memory 回憶：短插圖與說明，標明資料來源，茶席規則與角色為遊戲原創。
## 結構只建一次，refresh() 只改文字、圖與可見性；送出後以序號擋掉重複與過期回覆（handle_result）。
const Pixel = preload("res://scripts/inventory_pixel_theme.gd")
const Art = preload("res://scripts/pinglin_tea_show_art.gd")
const Event = preload("res://scripts/pinglin_winter_tea.gd")
const Venue = preload("res://scripts/pinglin_tea_street.gd")

const LAYOUT := Event.KEY
const VIEW_KEY := Event.VIEW_KEY
const REGION := Venue.REGION
const TITLE := Event.TITLE
const SITES := ["board", "brew", "share", "memory"]
const SITE_NAMES := {"board": "木牌", "brew": "泡茶桌", "share": "分茶處", "memory": "茶山回憶"}
const REF_URL := "https://www.agriculture.ntpc.gov.tw/infor_detail.php?flag=menu&id=7079&p_id=31"
const REF_TEXT := "坪林是文山包種茶產區，冬季茶市也會展售當地茶品。"
const FICTION_TEXT := "茶席規則、阿霧與茶桌故事為遊戲原創。"
const STORY := [
	"冬天的茶山很安靜，阿霧坐在空茶桌旁，說今天想喝一杯剛剛好的茶。",
	"你泡的茶端上桌，熱氣慢慢升起。阿霧說：「水溫和時間，剛剛好就甜。」",
	"傍晚三張茶桌都坐滿了人。大家安靜地喝茶，山上的茶園也跟著綠起來。",
]
const STEPS := [
	["① 木牌", "看流程與路線"],
	["② 泡茶桌", "選溫度、時間、茶"],
	["③ 分茶處", "17:00 看茶桌"],
	["④ 回憶", "讀一則小故事"],
]
const PHASE_LINES := {
	"upcoming": ["茶席還沒到。", 0],
	"invite": ["明天茶席，記得來坪林茶街。", 0],
	"waiting": ["今天還沒開場，再等一下。", 0],
	"open": ["泡茶桌開放中，17:00 分茶。", 1],
	"show": ["分茶中，三張茶桌都有人。", 1],
	"closed": ["今天的茶席收攤了。", 0],
	"replay": ["補辦時段：泡茶與領取都在泡茶桌。", 1],
}
const SCALE_ROUTE := 5
const SCALE_SHARE := 5
const SCALE_MEMORY := 3
const SITE_META := "pwt_site"
const PENDING := "pwt_pending"
const PENDING_AT := "pwt_pending_at"
const PAYLOAD := "pwt_payload"
const SIG := "pwt_sig"
const PICK_META := "pwt_pick"
const ANIM := "pwt_anim"
const FRAME := "pwt_frame"
const PENDING_TIMEOUT_MS := 6000
const INK := Color("3b2f28")
const MUTED := Color("7a6f58")
const WARN := Color("9c4b32")
const GOOD := Color("3e664b")
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"
const FS := 18

# ------------------------------------------------------------ pure helpers --

static func state(s: Dictionary) -> Dictionary:
	var v: Variant = s.get(VIEW_KEY, {})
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

## [溫度, 浸泡, 茶源]；不合法回空陣列。
static func own_brew(s: Dictionary) -> Array:
	var v: Variant = state(s).get("own_brew", [])
	if v is Array and (v as Array).size() == 3:
		var a: Array = v
		if Art.clean(int(a[0]), int(a[1]), int(a[2])):
			return [int(a[0]), int(a[1]), int(a[2])]
	return []

static func gallery(s: Dictionary) -> Array:
	var entries: Array = state(s).get("gallery", [])
	var cups: Array = []
	var year := year_of(s)
	for entry: Dictionary in entries:
		cups.append([Event.temp_answer(year), Event.steep_answer(year), int(entry.source)])
	return Art.clean_gallery(cups)

## 三條線索，最多三句、每句截短。
static func clues(s: Dictionary) -> Array:
	var out: Array = []
	var v: Variant = state(s).get("clues", [])
	if v is Array:
		for item in v:
			if out.size() < 3 and item is String and not (item as String).strip_edges().is_empty():
				out.append((item as String).strip_edges().left(40))
	return out

static func snack(s: Dictionary) -> String:
	var v: Variant = state(s).get("snack", "")
	return (v as String).left(30) if v is String else ""

## 回憶頁插圖階段：0 冷清、1 泡過茶或正在看、2 已領獎勵。
static func story_stage(s: Dictionary) -> int:
	if flag(s, "claimed"):
		return 2
	if not own_brew(s).is_empty() or flag(s, "watching"):
		return 1
	return 0

## 領取在哪一站：補辦時段在泡茶桌，其餘在分茶處。
static func claim_site(s: Dictionary) -> String:
	return "brew" if phase_of(s) == "replay" else "share"

static func brew_extra(t: int, st: int, src: int) -> String:
	return "brew:%d:%d:%d" % [t, st, src]

static func allowed(s: Dictionary, extra: String, site: String) -> bool:
	site = norm_site(site)
	if extra == "claim":
		return flag(s, "can_claim") and site == claim_site(s)
	var p := extra.split(":")
	if p.size() == 4 and p[0] == "brew" and p[1].is_valid_int() and p[2].is_valid_int() and p[3].is_valid_int():
		return site == "brew" and flag(s, "can_brew") and Art.clean(int(p[1]), int(p[2]), int(p[3]))
	return false

static func cell_for(extra: String, s: Dictionary) -> Vector2i:
	return Venue.SITES[claim_site(s) if extra == "claim" else "brew"]

static func brew_text(b: Array) -> String:
	return "%s・%s・%s" % [Art.TEMP_NAMES[int(b[0])], Art.STEEP_NAMES[int(b[1])], Art.SOURCE_NAMES[int(b[2])]]

## 一行狀態與顏色：[文字, Color]。
static func status_text(s: Dictionary, site: String) -> Array:
	site = norm_site(site)
	if site == "memory":
		return ["茶山的舊時光", INK]
	if state(s).is_empty():
		return ["坪林的茶席還沒有消息。", MUTED]
	var line: Array = PHASE_LINES.get("show" if flag(s, "watching") else phase_of(s), ["冬日茶席", 0])
	if flag(s, "claimed"):
		return ["茶席獎勵已經收進背包了。", GOOD]
	if flag(s, "can_claim"):
		if site == claim_site(s):
			return ["你的茶泡好了！在這裡領獎勵。", GOOD]
		return ["你的茶泡好了，到%s領獎勵。" % SITE_NAMES[claim_site(s)], GOOD]
	if site == "brew":
		if not own_brew(s).is_empty():
			return ["你已經泡好今天的茶，等 17:00 分茶。", GOOD]
		if flag(s, "can_brew"):
			return ["選溫度、時間、茶，再看線索。", INK]
	if site == "share" and not flag(s, "watching") and gallery(s).is_empty():
		return ["茶桌還空著。17:00 分茶後，這裡會坐滿人。旁觀也歡迎。", MUTED]
	return [str(line[0]), INK if int(line[1]) == 1 else MUTED]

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
	app.modal.set_meta(PICK_META, [1, 1, 0])
	app.modal.set_meta(FRAME, 0)
	body.add_theme_constant_override("separation", 6)
	var status: Label = app.label("", FS)
	status.name = "PwtStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(status)
	match site:
		"board":
			_build_board(app, body)
		"brew":
			_build_brew(app, body)
		"share":
			_build_share(app, body)
		_:
			_build_memory(app, body)
	if site != "brew":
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
	b.custom_minimum_size = Vector2(0, 42)
	b.add_theme_font_size_override("font_size", FS)
	parent.add_child(b)
	return b

## 一排互斥選項（toggle 鈕，帶小圖示）。
static func _choice_row(app, body: Node, title: String, id: String, names: Array, icons: Array, axis: int) -> void:
	var row := HBoxContainer.new()
	row.name = "Pwt%s" % id
	row.add_theme_constant_override("separation", 8)
	body.add_child(row)
	var t := _label(app, row, "PwtTitle%s" % id, 16, MUTED)
	t.text = title
	t.custom_minimum_size.x = 100
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for i in names.size():
		var b: Button = app.button(str(names[i]), _pick.bind(app, axis, i))
		b.name = "Pwt%s%d" % [id, i]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_ALL
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 42)
		b.add_theme_font_size_override("font_size", FS)
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 28)
		b.icon = icons[i]
		_name(b, "%s：%s" % [title, names[i]])
		row.add_child(b)

static func _build_board(app, body: VBoxContainer) -> void:
	var size := Vector2(104, 44) * float(SCALE_ROUTE)
	var pic := _picture("PwtRoute", size)
	pic.texture = Art.route_texture()
	body.add_child(pic)
	_name(pic, "導覽圖：木牌、泡茶桌、分茶處、茶山回憶，由左到右")
	var steps := HBoxContainer.new()
	steps.name = "PwtSteps"
	steps.custom_minimum_size.x = size.x
	steps.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	steps.add_theme_constant_override("separation", 0)
	body.add_child(steps)
	for i in STEPS.size():
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 0)
		steps.add_child(col)
		var head := _label(app, col, "PwtStepName%d" % i, 16, INK)
		head.text = str(STEPS[i][0])
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var note := _label(app, col, "PwtStepNote%d" % i, 14, MUTED)
		note.text = str(STEPS[i][1])
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var route: Button = app.button("查看茶街地圖", app._calendar_open_route.bind(LAYOUT, REGION))
	route.name = "PwtMapButton"
	route.add_theme_font_size_override("font_size", FS)
	route.size_flags_horizontal = Control.SIZE_SHRINK_END
	body.add_child(route)

static func _build_brew(app, body: VBoxContainer) -> void:
	var temp_icons: Array = [Art.temp_icon(0), Art.temp_icon(1), Art.temp_icon(2)]
	var steep_icons: Array = [Art.steep_icon(0), Art.steep_icon(1), Art.steep_icon(2)]
	var src_icons: Array = [Art.source_icon(0), Art.source_icon(1)]
	_choice_row(app, body, "① 水溫", "Temp", Art.TEMP_NAMES, temp_icons, 0)
	_choice_row(app, body, "② 泡多久", "Steep", Art.STEEP_NAMES, steep_icons, 1)
	_choice_row(app, body, "③ 茶葉", "Source", ["茶屋茶葉（免費）", "霧竹茶（背包）"], src_icons, 2)
	var mid := HBoxContainer.new()
	mid.name = "PwtMid"
	mid.add_theme_constant_override("separation", 10)
	body.add_child(mid)
	var cup := _picture("PwtCup", Vector2(24, 22) * 3.0)
	mid.add_child(cup)
	var card := _paper(mid, "PwtClues")
	var head := _label(app, card, "PwtCluesTitle", 15, MUTED)
	head.text = "三條線索"
	for i in 3:
		var l := _label(app, card, "PwtClue%d" % i, 16, INK, true)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.custom_minimum_size.x = 340
	var pick := _label(app, card, "PwtPick", 16, GOOD, true)
	pick.custom_minimum_size.x = 340
	var row := HBoxContainer.new()
	row.name = "PwtBrewActions"
	row.add_theme_constant_override("separation", 8)
	body.add_child(row)
	var brew: Button = app.button("泡這杯", _brew.bind(app))
	brew.name = "PwtBrewButton"
	brew.focus_mode = Control.FOCUS_ALL
	brew.custom_minimum_size = Vector2(0, 42)
	brew.add_theme_font_size_override("font_size", FS)
	row.add_child(brew)
	brew.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var claim := _button(app, row, "PwtClaimBrew", "領取獎勵", "claim")
	claim.size_flags_horizontal = Control.SIZE_EXPAND_FILL

static func _build_share(app, body: VBoxContainer) -> void:
	var size := Vector2(Art.share_size()) * float(SCALE_SHARE)
	var pic := _picture("PwtTables", size)
	body.add_child(pic)
	_name(pic, "17:00 三張茶桌，桌上有大家泡的茶，旁邊有人在看")
	var note := _label(app, body, "PwtTablesNote", 16, MUTED)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var snack_l := _label(app, body, "PwtSnack", 16, GOOD, true)
	snack_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	snack_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.name = "PwtShareActions"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(row)
	_button(app, row, "PwtClaimShare", "領取獎勵", "claim")

static func _build_memory(app, body: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.name = "PwtMemory"
	row.add_theme_constant_override("separation", 12)
	body.add_child(row)
	var pic := _picture("PwtMemoryPicture", Vector2(88, 46) * float(SCALE_MEMORY))
	pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(pic)
	var col := _paper(row, "PwtStory")
	for i in STORY.size():
		var line := _label(app, col, "PwtStory%d" % i, 16, INK, true)
		line.text = STORY[i]
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.custom_minimum_size.x = 300
	var fiction := _label(app, col, "PwtFiction", 14, WARN, true)
	fiction.text = FICTION_TEXT
	fiction.custom_minimum_size.x = 300
	var ref := _label(app, col, "PwtRef", 14, MUTED, true)
	ref.text = REF_TEXT
	ref.custom_minimum_size.x = 300
	var link := LinkButton.new()
	link.name = "PwtRefLink"
	link.text = "查看新北市農業局的坪林茶業介紹"
	link.uri = REF_URL
	link.focus_mode = Control.FOCUS_ALL
	link.add_theme_font_size_override("font_size", 14)
	for key: String in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color"]:
		link.add_theme_color_override(key, GOOD)
	link.tooltip_text = "開啟新北市政府農業局網頁（會用瀏覽器開啟）"
	col.add_child(link)

static func _build_footer(app, body: VBoxContainer) -> void:
	var foot := HBoxContainer.new()
	foot.name = "PwtFooter"
	foot.alignment = BoxContainer.ALIGNMENT_END
	body.add_child(foot)
	var year := _label(app, foot, "PwtYear", 14, MUTED)
	year.size_flags_horizontal = Control.SIZE_EXPAND_FILL

## main._layout_preview：置中、高度跟著內容。
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(720.0, bounds.x - 24.0)
	var cap := bounds.y - 16.0
	var height := minf(cap, 520.0)
	modal.size.x = width
	var outer := modal.find_child("ModalScroll", true, false) as Control
	var content := modal.find_child("ModalContent", true, false) as Control
	if outer != null and content != null:
		var chrome: float = modal.get_combined_minimum_size().y - outer.get_combined_minimum_size().y
		height = minf(cap, chrome + content.get_combined_minimum_size().y + 2.0)
	modal.size = Vector2(width, height)
	modal.position = Vector2(floorf((bounds.x - width) / 2.0), floorf((bounds.y - height) / 2.0))

# ------------------------------------------------------------------ actions --

static func _picks(app) -> Array:
	var v: Variant = app.modal.get_meta(PICK_META, [1, 1, 0])
	return (v as Array).duplicate() if v is Array and (v as Array).size() == 3 else [1, 1, 0]

static func _pick(app, axis: int, value: int) -> void:
	if not is_open(app):
		return
	var p := _picks(app)
	p[clampi(axis, 0, 2)] = value
	app.modal.set_meta(PICK_META, p)
	refresh(app)

static func _brew(app) -> void:
	if not is_open(app):
		return
	var p := _picks(app)
	_send(app, brew_extra(int(p[0]), int(p[1]), int(p[2])))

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
	var status := _node(app, "PwtStatus") as Label
	if status != null:
		_set_text(status, str(line[0]))
		status.add_theme_color_override("font_color", line[1])
	_set_text(_node(app, "PwtYear"), "第 %d 年　%s" % [year_of(s) + 1, SITE_NAMES[site]])
	var busy: bool = app.modal.has_meta(PENDING)
	match site:
		"brew":
			_refresh_brew(app, s, busy)
		"share":
			_refresh_share(app, s, busy)
		"memory":
			_refresh_memory(app, s)
	var signature := hash([site, line, state(s)])
	if signature != int(app.modal.get_meta(SIG, 0)):
		app.modal.set_meta(SIG, signature)
		app._layout_preview.call_deferred()
	_focus(app)

static func _refresh_brew(app, s: Dictionary, busy: bool) -> void:
	var mine := own_brew(s)
	var p := _picks(app)
	if not mine.is_empty():
		p = mine
	var editable := mine.is_empty()
	var rows := [["Temp", 3, 0], ["Steep", 3, 1], ["Source", 2, 2]]
	for r in rows:
		for i in int(r[1]):
			var b := _node(app, "Pwt%s%d" % [r[0], i]) as Button
			if b != null:
				b.set_pressed_no_signal(i == int(p[int(r[2])]))
				_set_enabled(b, editable)
	var leaf := _node(app, "PwtSource1") as Button
	if leaf != null:
		var player: Dictionary = s.get("players", {}).get(app.session.own_id, {})
		var inv: Dictionary = player.get("inventory", {})
		var leaves := int(inv.get(Event.CONSUME_ITEM, 0)) + int(inv.get("quality_mist_tea", 0))
		_set_text(leaf, "霧竹茶 ×%d" % leaves)
		_name(leaf, "背包有 %d 份霧竹茶，成功才使用一份。" % leaves)
	var cup := _node(app, "PwtCup") as TextureRect
	if cup != null:
		cup.texture = Art.cup_texture(int(p[0]), int(p[1]), int(p[2]), int(app.modal.get_meta(FRAME, 0)))
		_name(cup, "預覽：" + brew_text(p))
	var cl := clues(s)
	for i in 3:
		var l := _node(app, "PwtClue%d" % i)
		_set_visible(l, i < cl.size())
		if i < cl.size():
			_set_text(l, "• " + str(cl[i]))
	_set_visible(_node(app, "PwtCluesTitle"), not cl.is_empty())
	# 即時回饋：選了什麼、杯子馬上換樣子
	var prefix := "你的茶：" if not editable else "你選："
	_set_text(_node(app, "PwtPick"), prefix + brew_text(p))
	var brew := _node(app, "PwtBrewButton")
	_set_visible(brew, editable)
	_set_enabled(brew, flag(s, "can_brew") and editable and not busy)
	var claim := _node(app, "PwtClaimBrew")
	_set_visible(claim, allowed(s, "claim", "brew"))
	_set_enabled(claim, not busy)

static func _reduced(app) -> bool:
	return app.view != null and bool(app.view.get("reduced_motion"))

static func _paint_tables(app, s: Dictionary, frame: int) -> void:
	var pic := _node(app, "PwtTables") as TextureRect
	if pic == null:
		return
	pic.texture = Art.share_texture(gallery(s), own_brew(s), frame)
	app.modal.set_meta(FRAME, frame)

static func _refresh_share(app, s: Dictionary, busy: bool) -> void:
	var cups := gallery(s)
	var mine := own_brew(s)
	_paint_tables(app, s, int(app.modal.get_meta(FRAME, 0)))
	_start_anim(app)
	var count := int(state(s).get("gallery_count", cups.size()))
	var note := "旅人端上了 %d 杯茶。" % count if count > 0 else "茶屋已備好三款茶，歡迎一起喝。"
	if mine in cups:
		note += "金框標出你的茶款。"
	_set_text(_node(app, "PwtTablesNote"), note)
	var sn := snack(s)
	var snack_l := _node(app, "PwtSnack")
	_set_visible(snack_l, not sn.is_empty())
	_set_text(snack_l, "今天的茶點：" + sn)
	var claim := _node(app, "PwtClaimShare")
	_set_visible(claim, allowed(s, "claim", "share"))
	_set_enabled(claim, not busy)

## 熱氣與觀眾輕輕晃動；縮減動態時不啟動。動畫掛在視窗上，視窗關閉就停。
static func _start_anim(app) -> void:
	if _reduced(app):
		return
	var t: Variant = app.modal.get_meta(ANIM) if app.modal.has_meta(ANIM) else null
	if t is Tween and (t as Tween).is_valid() and (t as Tween).is_running():
		return
	var tween: Tween = app.modal.create_tween()
	tween.set_loops()
	app.modal.set_meta(ANIM, tween)
	tween.tween_interval(0.35)
	tween.tween_callback(func():
		if is_open(app) and _site(app) == "share":
			_paint_tables(app, app.session.snapshot, (int(app.modal.get_meta(FRAME, 0)) + 1) % Art.FRAMES))

static func _refresh_memory(app, s: Dictionary) -> void:
	var stage := story_stage(s)
	var pic := _node(app, "PwtMemoryPicture") as TextureRect
	if pic != null:
		pic.texture = Art.memory_texture(stage)
		_name(pic, "冬天的茶山：%s" % ["冷清", "茶園轉綠", "滿園綠意與一杯熱茶"][stage])
	for i in STORY.size():
		_set_visible(_node(app, "PwtStory%d" % i), i <= stage)

# -------------------------------------------------------------------- focus --

static func _usable(control: Control) -> bool:
	return control != null and control.is_visible_in_tree() and control.focus_mode == Control.FOCUS_ALL \
		and not (control is BaseButton and (control as BaseButton).disabled)

static func _next_control(app) -> Control:
	var order: Array = []
	match _site(app):
		"board":
			order = ["PwtMapButton"]
		"brew":
			order = ["PwtClaimBrew", "PwtBrewButton", "PwtTemp1", "PwtSteep1", "PwtSource0"]
		"share":
			order = ["PwtClaimShare"]
		"memory":
			order = ["PwtRefLink"]
	for id in order:
		var control := _node(app, str(id))
		if _usable(control):
			return control
	return null

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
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
