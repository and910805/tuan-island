extends RefCounted
## 新社香菇工坊（常設）：第一次市集籃之後開放，與季節無關。規則與進度全在伺服器；
## 這裡只讀快照 own_xinshe_mushroom_workshop，並用 session.perform(ACTION, SITES[站], 動詞) 送動作。
##
## 三個站共用同一頁，只顯示該站能做的事：
##   shed 香菇寮：accept 接下故事、learn 學會食譜（需要年度紀念卡）。
##   bed  菇床：harvest 每天採一次，得 2 朵鮮菇。
##   rack 曬菇架：start 用 2 朵鮮菇開始曬（45 遊戲分鐘）、collect 收 1 份菇乾。
## 結構只建一次；refresh() 只改文字、可見性與按鈕可按狀態。
const World = preload("res://scripts/world.gd")
const Pixel = preload("res://scripts/inventory_pixel_theme.gd")
const MarketArt = preload("res://scripts/xinshe_market_art.gd")
const WorkshopArt = preload("res://scripts/xinshe_workshop_art.gd")
const Workshop = World.XINSHE_MUSHROOM_WORKSHOP

const LAYOUT := "xinshe_mushroom_workshop"
const ACTION = Workshop.ACTION
const VIEW_KEY = Workshop.VIEW_KEY
const SITES = Workshop.SITES
const VERB_SITE = Workshop.VERB_SITE
const TITLE := "新社・香菇工坊"
const SITE_LIST := ["shed", "bed", "rack"]
const SITE_VERBS := {"shed": ["accept", "learn"], "bed": ["harvest"], "rack": ["start", "collect"]}
const BUTTONS := {
	"accept": "XinsheWorkshopAccept", "harvest": "XinsheWorkshopHarvest", "start": "XinsheWorkshopStart",
	"collect": "XinsheWorkshopCollect", "learn": "XinsheWorkshopLearn",
}
const CAPTIONS := {
	"accept": "跟菇農學曬香菇", "learn": "學做甘燒乾香菇", "harvest": "採收鮮菇",
	"start": "開始曬菇", "collect": "收菇乾",
}
const STATION_NAMES := {"shed": "香菇寮", "bed": "菇床", "rack": "曬菇架"}
const STATION_INTRO := {
	"shed": "香菇寮的老闆想聽聽你的市集籃故事，也願意教你怎麼把鮮菇曬成菇乾。",
	"bed": "菇床每天可以採一次，一次得 2 朵鮮菇。",
	"rack": "曬菇架用 2 朵鮮菇，曬 45 遊戲分鐘後可以收 1 份菇乾。",
}
const SITE_META := "xinshe_workshop_site"
const PENDING := "xinshe_workshop_pending"
const PENDING_AT := "xinshe_workshop_pending_at"
const PAYLOAD := "xinshe_workshop_payload"
const SIG := "xinshe_workshop_sig"
const PENDING_TIMEOUT_MS := 6000
const INK := Color("303e32")
const WARN := Color("9c4b32")
const GOOD := Color("3e664b")
const MUTED := Color("7a6f58")
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"
const PICTURE_SIZE := Vector2(140, 120)

# ------------------------------------------------------------ pure helpers --

static func state(s: Dictionary) -> Dictionary:
	var v: Variant = s.get(VIEW_KEY, {})
	return v if v is Dictionary else {}

static func norm_site(site: String) -> String:
	return site if site in SITE_LIST else "shed"

static func _flag(s: Dictionary, key: String) -> bool:
	var v: Variant = state(s).get(key, false)
	return v is bool and v

static func _count(s: Dictionary, key: String) -> int:
	var v: Variant = state(s).get(key, 0)
	return maxi(0, int(v)) if v is int or v is float else 0

static func minutes_remaining(s: Dictionary) -> int:
	return _count(s, "minutes_remaining")

static func wants_page(s: Dictionary, site: String) -> bool:
	return site in SITE_LIST and not state(s).is_empty()

static func cell_for(site: String) -> Variant:
	site = norm_site(site)
	if SITES is Dictionary:
		return (SITES as Dictionary).get(site, Vector2i.ZERO)
	return Vector2i.ZERO

## 這個動詞屬於哪一站（以 World 的 VERB_SITE 為準，缺的用本地對照）。
static func site_of_verb(verb: String) -> String:
	if VERB_SITE is Dictionary and (VERB_SITE as Dictionary).has(verb):
		return str((VERB_SITE as Dictionary)[verb])
	for site in SITE_LIST:
		if verb in SITE_VERBS[site]:
			return site
	return ""

## 這個動詞在這個站現在能不能送。
static func allowed(s: Dictionary, verb: String, site: String) -> bool:
	site = norm_site(site)
	if state(s).is_empty() or site_of_verb(verb) != site or not verb in SITE_VERBS[site]:
		return false
	match verb:
		"accept":
			return _flag(s, "unlocked") and not _flag(s, "accepted")
		"learn":
			return _flag(s, "unlocked") and _flag(s, "can_learn")
		"harvest":
			return _flag(s, "can_harvest")
		"start":
			return _flag(s, "can_start")
		"collect":
			return _flag(s, "can_collect")
	return false

## 一行提示與顏色：[文字, Color]。
static func status_text(s: Dictionary, site: String) -> Array:
	site = norm_site(site)
	if state(s).is_empty():
		return ["香菇工坊還沒有消息。", MUTED]
	if not _flag(s, "unlocked"):
		return ["先到市集送出一個市集籃、拿到年度紀念卡，香菇寮才會開門。", MUTED]
	match site:
		"shed":
			if not _flag(s, "accepted"):
				return ["老闆在等你：接下香菇故事吧。", INK]
			if not _flag(s, "learned"):
				return ["第一批曬好了。菇農準備了食譜。" if _flag(s, "can_learn") else "到段木床採 2 朵鮮菇，再帶去曬菇架。", INK]
			return ["已學會甘燒乾香菇。", GOOD]
		"bed":
			if _flag(s, "can_harvest"):
				return ["菇長好了，今天還能採一次。", GOOD]
			return ["今天已經採過了，明天再來。", MUTED]
		_:
			var left := minutes_remaining(s)
			if left > 0:
				return ["菇乾還要曬 %d 遊戲分鐘。" % left, INK]
			if _flag(s, "can_collect"):
				return ["菇乾曬好了，可以收下。", GOOD]
			if _flag(s, "can_start"):
				return ["架子空著，可以用 2 朵鮮菇開始曬。", INK]
			return ["鮮菇不夠：先到菇床採 2 朵。", WARN]

## 常駐的小提醒：鮮菇、菇乾數量與下一步。
static func stock_text(s: Dictionary) -> String:
	return "鮮菇 %d　菇乾 %d" % [_count(s, "fresh_count"), _count(s, "dried_count")]

static func reminder_text(s: Dictionary) -> String:
	if state(s).is_empty() or not _flag(s, "unlocked"):
		return ""
	if _flag(s, "can_learn"):
		return "帶著第一批乾香菇回香菇寮，菇農會教你做菜。"
	if _flag(s, "can_collect"):
		return "提醒：曬菇架有菇乾可收。"
	if _flag(s, "can_start"):
		return "提醒：鮮菇夠了，可以到曬菇架開始曬。"
	if _flag(s, "can_harvest"):
		return "提醒：菇床今天還沒採。"
	return ""

static func _label_for(verb: String) -> String:
	return str(CAPTIONS.get(verb, verb))

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout", "") == LAYOUT

static func _site(app) -> String:
	return str(app.modal.get_meta(SITE_META, "shed")) if is_open(app) else "shed"

static func _name(node: Control, text: String) -> void:
	node.tooltip_text = text
	if "accessibility_name" in node:
		node.set("accessibility_name", text)

static func _picture(parent: Node, id: String, size: Vector2, texture: Texture2D) -> TextureRect:
	var picture := TextureRect.new()
	picture.name = id
	picture.texture = texture
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	picture.custom_minimum_size = size
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(picture)
	return picture

static func open(app, site: String = "shed") -> void:
	site = norm_site(site)
	var body: VBoxContainer = app._open_modal(TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(SITE_META, site)
	body.add_theme_constant_override("separation", 6)
	var status: Label = app.label("", 18)
	status.name = "XinsheWorkshopStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(status)
	var station := HBoxContainer.new()
	station.name = "XinsheWorkshopStation"
	station.add_theme_constant_override("separation", 10)
	body.add_child(station)
	var art := VBoxContainer.new()
	art.add_theme_constant_override("separation", 2)
	station.add_child(art)
	_picture(art, "XinsheWorkshopPicture", PICTURE_SIZE, null)
	_picture(art, "XinsheWorkshopCap", Vector2(140, 64), null)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 6)
	station.add_child(side)
	var intro: Label = app.label("", 16)
	intro.name = "XinsheWorkshopIntro"
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.add_theme_color_override("font_color", MUTED)
	side.add_child(intro)
	var stock: Label = app.label("", 18)
	stock.name = "XinsheWorkshopStock"
	side.add_child(stock)
	for verb in ["accept", "learn", "harvest", "start", "collect"]:
		_button(app, side, str(BUTTONS[verb]), _label_for(verb), verb)
	var reminder: Label = app.label("", 15)
	reminder.name = "XinsheWorkshopReminder"
	reminder.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reminder.add_theme_color_override("font_color", MUTED)
	body.add_child(reminder)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Pixel.paper_style())
	body.add_child(panel)
	var route: Label = app.label("段木床採鮮菇 → 曬菇架收乾菇 → 回香菇寮學做菜", 14)
	route.name = "XinsheWorkshopRoute"
	route.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(route)
	app.modal.set_meta(SIG, 0)
	refresh(app)
	app._layout_preview.call_deferred()
	_focus_start.call_deferred(app)

static func _button(app, parent: Node, id: String, caption: String, verb: String) -> Button:
	var b: Button = app.button(caption, _send.bind(app, verb))
	b.name = id
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 40)
	b.add_theme_font_size_override("font_size", 18)
	b.set_meta("verb", verb)
	parent.add_child(b)
	return b

## main._layout_preview：置中、高度跟著內容；1024×640 放大字也塞得進（超過就捲動）。
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(680.0, bounds.x - 24.0)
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

static func _send(app, verb: String) -> void:
	if not is_open(app) or _pending(app):
		return
	var s: Dictionary = app.session.snapshot
	var site := _site(app)
	if not allowed(s, verb, site):
		refresh(app)
		return
	# 先記下等待中的序號再送：本機工作階段可能在 perform 同一幀就回結果。
	app.modal.set_meta(PENDING, app.session.counter + 1)
	app.modal.set_meta(PENDING_AT, Time.get_ticks_msec())
	app.modal.set_meta(PAYLOAD, verb)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = ""
	app.session.perform(ACTION, cell_for(site), verb)

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != ACTION or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	_clear_pending(app)
	var ok: bool = bool(result.get("ok", false))
	if is_instance_valid(app.modal_feedback):
		var message := str(result.get("message", ""))
		if not ok and message.is_empty():
			message = DEFAULT_FAIL
		app.modal_feedback.text = message
	if ok and app.sound:
		app.sound.play_cue("build_set")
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
	if node is Button and (node as Button).disabled == enabled:
		(node as Button).disabled = not enabled

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var site := _site(app)
	var line := status_text(s, site)
	var status := _node(app, "XinsheWorkshopStatus") as Label
	if status != null:
		_set_text(status, str(line[0]))
		status.add_theme_color_override("font_color", line[1])
	var picture := _node(app, "XinsheWorkshopPicture") as TextureRect
	if picture != null:
		picture.texture = MarketArt.picture("mushrooms")
		_name(picture, "%s的小圖" % STATION_NAMES[site])
	var icon := _node(app, "XinsheWorkshopCap") as TextureRect
	var recipe := site == "shed" and _flag(s, "learned")
	if icon != null:
		var art_id := str({"shed": Workshop.DISH if recipe else Workshop.FRESH, "bed": "cultivated_log", "rack": "drying_rack"}[site])
		icon.texture = WorkshopArt.icon(art_id)
	_set_text(_node(app, "XinsheWorkshopIntro"), "一份新社乾香菇，放進石灶或公共廚房灶台燒約 20 秒。在合作礦場吃一份可恢復 24 點探索體力。" if recipe else str(STATION_INTRO[site]))
	_set_text(_node(app, "XinsheWorkshopStock"), stock_text(s))
	var reminder := reminder_text(s)
	_set_text(_node(app, "XinsheWorkshopReminder"), reminder)
	_set_visible(_node(app, "XinsheWorkshopReminder"), reminder != "")
	var pending := _pending(app)
	var pending_verb := str(app.modal.get_meta(PAYLOAD, ""))
	for verb in BUTTONS:
		var b := _node(app, str(BUTTONS[verb]))
		var available := allowed(s, verb, site)
		_set_visible(b, available or (pending and verb == pending_verb))
		_set_enabled(b, available and not pending)
	var signature := hash([site, line, state(s), pending])
	if signature != int(app.modal.get_meta(SIG, 0)):
		app.modal.set_meta(SIG, signature)
		app._layout_preview.call_deferred()
	_focus(app)

# -------------------------------------------------------------------- focus --

static func _usable(control: Control) -> bool:
	return control != null and control.is_visible_in_tree() and control.focus_mode == Control.FOCUS_ALL \
		and not (control is BaseButton and (control as BaseButton).disabled)

static func _next_control(app) -> Control:
	for verb in SITE_VERBS[_site(app)]:
		var b := _node(app, str(BUTTONS[verb]))
		if _usable(b):
			return b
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
