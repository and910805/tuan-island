extends RefCounted
## 新社「香菇與花市」事件頁。規則與進度全在伺服器；這裡只讀快照 own_xinshe_flower_market，
## 並用 session.perform("xinshe_flower_market", 格子, 動詞[:參數]) 送動作。
##
## 四個站點共用同一頁，只顯示該站能做的事：
##   mushrooms 香菇寮 / fruit 水果攤 / flowers 花攤：各挑一樣免費試吃（試看）樣品，送出前可以改（pick:<類別>:<編號>）。
##   basket 市集籃桌：三格籃位對照三站的選擇，三樣都挑好才能按「送出市集籃」（submit）。
## 只有 open（開市）與 replay（補辦）時段能挑選與送出；送出後每年一張紀念卡，歷年紀錄在完成後清楚列出。
## 結構只建一次；選項按鈕只在樣品清單改變時重建；refresh() 其餘只改文字與可見性。
const World = preload("res://scripts/world.gd")
const Pixel = preload("res://scripts/inventory_pixel_theme.gd")
const MushroomWorkshopUI := preload("res://scripts/xinshe_mushroom_workshop_ui.gd")
const MarketArt = preload("res://scripts/xinshe_market_art.gd")

const LAYOUT := "xinshe_flower_market"
const ACTION := "xinshe_flower_market"
const VIEW_KEY := "own_xinshe_flower_market"
const TITLE := "新社・香菇與花市"
const SITES := ["mushrooms", "fruit", "flowers", "basket"]
const CATEGORIES := ["mushrooms", "fruit", "flowers"]
const PHASES := ["invite", "open", "replay", "upcoming", "closed"]
const SITE_META := "xinshe_site"
const PENDING := "xinshe_pending"
const PENDING_AT := "xinshe_pending_at"
const PAYLOAD := "xinshe_payload"
const SIG := "xinshe_sig"
const OPTION_SIG := "xinshe_option_sig"
const HISTORY_SIG := "xinshe_history_sig"
const PENDING_TIMEOUT_MS := 6000
const INK := Color("303e32")
const WARN := Color("9c4b32")
const GOOD := Color("3e664b")
const MUTED := Color("7a6f58")
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"
const CATEGORY_NAMES := {"mushrooms": "香菇", "fruit": "水果", "flowers": "花"}
const STATION_NAMES := {"mushrooms": "香菇寮", "fruit": "水果攤", "flowers": "蘭花花攤", "basket": "市集籃桌"}
const STATION_INTRO := {
	"mushrooms": "挑一朵香菇試試看，摸摸傘面、聞聞香氣。免費，也不會用掉背包的東西。",
	"fruit": "挑一種水果當代表，嚐一小口。免費，之後還能改。",
	"flowers": "挑一種花當代表，在花攤前看一看。免費，之後還能改。",
	"basket": "三站各挑好一樣，就能放進市集籃送出，換一張今年的紀念卡。",
}
const PICTURE_SIZE := Vector2(140, 120)
const BASKET_SIZE := Vector2(140, 100)

# ------------------------------------------------------------ pure helpers --

static func state(s: Dictionary) -> Dictionary:
	var v: Variant = s.get(VIEW_KEY, {})
	return v if v is Dictionary else {}

static func norm_site(site: String) -> String:
	return site if site in SITES else "mushrooms"

static func phase_of(s: Dictionary) -> String:
	var v := str(state(s).get("phase", "upcoming"))
	return v if v in PHASES else "upcoming"

## 開市或補辦時段才能挑選與送出。
static func active(s: Dictionary) -> bool:
	return phase_of(s) in ["open", "replay"]

static func year_of(s: Dictionary) -> int:
	var v: Variant = state(s).get("year", 1)
	return maxi(1, int(v)) if v is int or v is float else 1

static func submitted(s: Dictionary) -> bool:
	var v: Variant = state(s).get("submitted", false)
	return v is bool and v

## 類別 → 樣品編號；只留三個已知類別、空值當未選。
static func choices(s: Dictionary) -> Dictionary:
	var out := {}
	var v: Variant = state(s).get("choices", {})
	if v is Dictionary:
		for cat in CATEGORIES:
			var id := str((v as Dictionary).get(cat, ""))
			if id != "":
				out[cat] = id
	return out

## 某類別的樣品：[{id,name,note}]；缺 id 的略過。
static func samples_for(s: Dictionary, cat: String) -> Array:
	var out: Array = []
	var v: Variant = state(s).get("samples", {})
	if v is Dictionary and (v as Dictionary).get(cat, []) is Array:
		for e in (v as Dictionary)[cat]:
			if e is Dictionary and str((e as Dictionary).get("id", "")) != "":
				var id := str(e["id"])
				out.append({"id": id, "name": str(e.get("name", id)), "note": str(e.get("note", ""))})
	return out

static func sample_name(s: Dictionary, cat: String, id: String) -> String:
	for e in samples_for(s, cat):
		if e["id"] == id:
			return str(e["name"])
	return id

static func chosen_count(s: Dictionary) -> int:
	return choices(s).size()

static func complete(s: Dictionary) -> bool:
	return chosen_count(s) == CATEGORIES.size()

static func feedback_of(s: Dictionary) -> String:
	var v: Variant = state(s).get("feedback", "")
	if v is Dictionary:
		return str((v as Dictionary).get("text", (v as Dictionary).get("feedback", "")))
	return str(v)

static func history_of(s: Dictionary) -> Array:
	var v: Variant = state(s).get("history", [])
	return (v as Array).duplicate() if v is Array else []

## main 用：有資料、且是這四個站才開本頁。
static func wants_page(s: Dictionary, site: String) -> bool:
	return SITES.has(site) and not state(s).is_empty()

static func pick_extra(cat: String, id: String) -> String:
	return "pick:%s:%s" % [cat, id]

static func cell_for(site: String) -> Vector2i:
	return World.XINSHE_FAIR_VENUE.cell_for(norm_site(site))

## 這一步在這個站現在能不能送。
static func allowed(s: Dictionary, extra: String, site: String) -> bool:
	site = norm_site(site)
	if not active(s) or submitted(s):
		return false
	if extra == "submit":
		return site == "basket" and complete(s)
	var parts := extra.split(":")
	if parts.size() != 3 or parts[0] != "pick" or site != parts[1] or not CATEGORIES.has(parts[1]):
		return false
	if str(choices(s).get(parts[1], "")) == parts[2]:
		return false
	for e in samples_for(s, parts[1]):
		if e["id"] == parts[2]:
			return true
	return false

## 一行提示與顏色：[文字, Color]。
static func status_text(s: Dictionary, site: String) -> Array:
	site = norm_site(site)
	if state(s).is_empty():
		return ["新社的市集還沒有消息。", MUTED]
	var year := year_of(s)
	if submitted(s):
		if site == "basket" and not s.get(World.XINSHE_MUSHROOM_WORKSHOP.VIEW_KEY, {}).get("accepted", false):
			return ["回憶卡已收好。香菇寮的菇農想教你曬香菇。", GOOD]
		return ["第 %d 年的市集籃送出了，紀念卡已收好。" % year, GOOD]
	match phase_of(s):
		"invite":
			return ["市集明天開張，到時候來香菇寮、水果攤和花攤逛逛。", INK]
		"upcoming":
			return ["新社的香菇與花市還沒到。", MUTED]
		"closed":
			return ["這一年的市集收攤了。", MUTED]
	var n := chosen_count(s)
	if site == "basket":
		if complete(s):
			return ["三樣都挑好了，可以送出市集籃。", GOOD]
		return ["還差 %d 樣：先到各攤各挑一樣。" % (3 - n), INK]
	var cat_name: String = CATEGORY_NAMES[site]
	if choices(s).has(site):
		return ["%s選了「%s」，想換隨時能改。已選 %d／3。" % [cat_name, sample_name(s, site, str(choices(s)[site])), n], GOOD]
	return ["第 %d 年・挑一樣%s樣品。已選 %d／3。" % [year, cat_name, n], INK]

static func _fruit_basket() -> Texture2D:
	var sheet := load(MarketArt.FRUIT_BASKET_PATH) as Texture2D if ResourceLoader.exists(MarketArt.FRUIT_BASKET_PATH) else null
	if sheet == null:
		return null
	var atlas := AtlasTexture.new()
	atlas.atlas = sheet
	atlas.region = Rect2(MarketArt.FRUIT_BASKET_REGION)
	return atlas

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout", "") == LAYOUT

static func _site(app) -> String:
	return str(app.modal.get_meta(SITE_META, "mushrooms")) if is_open(app) else "mushrooms"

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

static func open(app, site: String = "mushrooms") -> void:
	site = norm_site(site)
	var body: VBoxContainer = app._open_modal(TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(SITE_META, site)
	body.add_theme_constant_override("separation", 6)
	var status: Label = app.label("", 17)
	status.name = "XinsheStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(status)
	_build_station(app, body)
	if site == "mushrooms" and app.session.snapshot.get(World.XINSHE_MUSHROOM_WORKSHOP.VIEW_KEY, {}).get("unlocked", false):
		var workshop: Button = app.button("找菇農學曬香菇", MushroomWorkshopUI.open.bind(app, "shed"))
		workshop.name = "XinsheWorkshopDoor"
		workshop.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		body.add_child(workshop)
	_build_basket(app, body)
	var history_title: Label = app.label("歷年紀念卡", 15)
	history_title.name = "XinsheHistoryTitle"
	history_title.add_theme_color_override("font_color", MUTED)
	body.add_child(history_title)
	var history := VBoxContainer.new()
	history.name = "XinsheHistory"
	history.add_theme_constant_override("separation", 4)
	body.add_child(history)
	app.modal.set_meta(SIG, 0)
	app.modal.set_meta(OPTION_SIG, "")
	app.modal.set_meta(HISTORY_SIG, 0)
	refresh(app)
	app._layout_preview.call_deferred()
	_focus_start.call_deferred(app)

## 三個挑選站共用：左邊站點小圖（水果攤加竹籃圖），右邊說明與樣品。
static func _build_station(app, body: VBoxContainer) -> void:
	var station := HBoxContainer.new()
	station.name = "XinsheStation"
	station.add_theme_constant_override("separation", 10)
	body.add_child(station)
	var art := VBoxContainer.new()
	art.name = "XinsheArt"
	art.add_theme_constant_override("separation", 2)
	station.add_child(art)
	_picture(art, "XinshePicture", PICTURE_SIZE, null)
	_picture(art, "XinsheFruitBasket", BASKET_SIZE, _fruit_basket())
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 6)
	station.add_child(side)
	var intro: Label = app.label("", 15)
	intro.name = "XinsheIntro"
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.add_theme_color_override("font_color", MUTED)
	side.add_child(intro)
	var options := VBoxContainer.new()
	options.name = "XinsheOptions"
	options.add_theme_constant_override("separation", 6)
	side.add_child(options)

static func _build_basket(app, body: VBoxContainer) -> void:
	var basket := VBoxContainer.new()
	basket.name = "XinsheBasket"
	basket.add_theme_constant_override("separation", 6)
	body.add_child(basket)
	var intro: Label = app.label(str(STATION_INTRO["basket"]), 15)
	intro.name = "XinsheBasketIntro"
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.add_theme_color_override("font_color", MUTED)
	basket.add_child(intro)
	var row := HBoxContainer.new()
	row.name = "XinsheSlots"
	row.add_theme_constant_override("separation", 8)
	basket.add_child(row)
	for cat in CATEGORIES:
		var panel := PanelContainer.new()
		panel.name = "XinsheSlot_%s" % cat
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var paper := Pixel.paper_style()
		paper.set_content_margin(SIDE_TOP, 4)
		paper.set_content_margin(SIDE_BOTTOM, 6)
		panel.add_theme_stylebox_override("panel", paper)
		row.add_child(panel)
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 0)
		panel.add_child(cell)
		_picture(cell, "Picture", Vector2(0, 84), MarketArt.picture(cat))
		var head: Label = app.label(str(CATEGORY_NAMES[cat]), 13)
		head.name = "Head"
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		head.add_theme_color_override("font_color", MUTED)
		cell.add_child(head)
		var pick: Label = app.label("", 15)
		pick.name = "Pick"
		pick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pick.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cell.add_child(pick)
	var table := HBoxContainer.new()
	table.add_theme_constant_override("separation", 10)
	basket.add_child(table)
	_picture(table, "XinsheTable", Vector2(84, 60), _fruit_basket())
	var submit := _button(app, table, "XinsheSubmit", "送出市集籃", "submit")
	submit.size_flags_vertical = Control.SIZE_SHRINK_CENTER

static func _button(app, parent: Node, id: String, caption: String, extra: String) -> Button:
	var b: Button = app.button(caption, _send.bind(app, extra))
	b.name = id
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 36)
	b.add_theme_font_size_override("font_size", 16)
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

static func _send(app, extra: String) -> void:
	if not is_open(app) or _pending(app):
		return
	var s: Dictionary = app.session.snapshot
	var site := _site(app)
	if not allowed(s, extra, site):
		refresh(app)
		return
	# 先記下等待中的序號再送：本機工作階段可能在 perform 同一幀就回結果，handle_result 才對得上。
	app.modal.set_meta(PENDING, app.session.counter + 1)
	app.modal.set_meta(PENDING_AT, Time.get_ticks_msec())
	app.modal.set_meta(PAYLOAD, extra)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = ""
	app.session.perform(ACTION, cell_for(site), extra)

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != ACTION or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	var payload: String = str(app.modal.get_meta(PAYLOAD, ""))
	_clear_pending(app)
	var ok: bool = bool(result.get("ok", false))
	if is_instance_valid(app.modal_feedback):
		var message := str(result.get("message", ""))
		if not ok and message.is_empty():
			message = DEFAULT_FAIL
		elif ok and payload == "submit":
			message = ""
		app.modal_feedback.text = message
	if ok and app.sound:
		app.sound.play_cue("reward" if payload == "submit" else "build_set")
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
	var basket := site == "basket"
	var line := status_text(s, site)
	var status := _node(app, "XinsheStatus") as Label
	if status != null:
		_set_text(status, str(line[0]))
		status.add_theme_color_override("font_color", line[1])
	_set_visible(_node(app, "XinsheStation"), not basket)
	_set_visible(_node(app, "XinsheBasket"), basket and (active(s) or submitted(s)))
	if basket:
		_refresh_basket(app, s)
	else:
		_refresh_station(app, s, site)
	_refresh_history(app, s)
	var signature := hash([site, line, state(s)])
	if signature != int(app.modal.get_meta(SIG, 0)):
		app.modal.set_meta(SIG, signature)
		app._layout_preview.call_deferred()
	_focus(app)

static func _refresh_station(app, s: Dictionary, site: String) -> void:
	var picture := _node(app, "XinshePicture") as TextureRect
	if picture != null:
		picture.texture = MarketArt.picture(site)
		_name(picture, "%s的小圖" % STATION_NAMES[site])
	_set_visible(_node(app, "XinsheFruitBasket"), site == "fruit")
	_set_text(_node(app, "XinsheIntro"), str(STATION_INTRO[site]))
	var options := _node(app, "XinsheOptions")
	if options == null:
		return
	var list := samples_for(s, site)
	var option_sig := hash([site, list])
	if str(app.modal.get_meta(OPTION_SIG, "")) != str(option_sig):
		app.modal.set_meta(OPTION_SIG, str(option_sig))
		for c in options.get_children():
			options.remove_child(c)
			c.queue_free()
		for i in list.size():
			var e: Dictionary = list[i]
			var card := VBoxContainer.new()
			card.name = "XinsheCard%d" % i
			card.add_theme_constant_override("separation", 0)
			options.add_child(card)
			var b := _button(app, card, "XinshePick%d" % i, str(e["name"]), pick_extra(site, str(e["id"])))
			b.set_meta("sample_id", str(e["id"]))
			var note: Label = app.label(str(e["note"]), 14)
			note.name = "Note"
			note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			note.add_theme_color_override("font_color", MUTED)
			note.visible = str(e["note"]) != ""
			card.add_child(note)
	var picked := str(choices(s).get(site, ""))
	for i in list.size():
		var b2 := options.find_child("XinshePick%d" % i, true, false) as Button
		if b2 == null:
			continue
		var id := str(list[i]["id"])
		var shown := str(list[i]["name"])
		_set_text(b2, "已選：%s" % shown if id == picked else shown)
		_name(b2, "%s：%s" % [CATEGORY_NAMES[site], shown])
		_set_enabled(b2, allowed(s, pick_extra(site, id), site))

static func _refresh_basket(app, s: Dictionary) -> void:
	var picks := choices(s)
	for cat in CATEGORIES:
		var panel := _node(app, "XinsheSlot_%s" % cat)
		if panel == null:
			continue
		var has := picks.has(cat)
		var label := sample_name(s, cat, str(picks[cat])) if has else "還沒選"
		_set_text(panel.find_child("Pick", true, false) as Label, label)
		(panel.find_child("Pick", true, false) as Label).add_theme_color_override("font_color", INK if has else WARN)
		(panel.find_child("Picture", true, false) as TextureRect).modulate = Color.WHITE if has else Color(1, 1, 1, 0.5)
		_name(panel, "%s：%s" % [CATEGORY_NAMES[cat], label])
	var submit := _node(app, "XinsheSubmit")
	_set_visible(submit, not submitted(s))
	_set_enabled(submit, allowed(s, "submit", "basket"))
	_set_visible(_node(app, "XinsheTable"), not submitted(s))
	var done := submitted(s)
	_set_visible(_node(app, "XinsheBasketIntro"), not done)

## 歷年紀念卡：完成（已送出）或市集已結束時清楚列出；挑選途中收起來，讓畫面留給樣品。
static func _refresh_history(app, s: Dictionary) -> void:
	var list := history_of(s)
	var shown := not list.is_empty() and (submitted(s) or not active(s))
	_set_visible(_node(app, "XinsheHistoryTitle"), shown)
	var box := _node(app, "XinsheHistory")
	_set_visible(box, shown)
	if box == null or not shown:
		return
	var sig := hash([list, state(s).get("samples", {})])
	if int(app.modal.get_meta(HISTORY_SIG, 0)) == sig:
		return
	app.modal.set_meta(HISTORY_SIG, sig)
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	for entry in list:
		var text := _history_text(s, entry)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Pixel.paper_style())
		box.add_child(card)
		var label: Label = app.label(text, 14)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.add_child(label)

static func _history_text(s: Dictionary, entry: Variant) -> String:
	if not entry is Dictionary:
		return str(entry)
	var e: Dictionary = entry
	var year := int(e.get("year", 0)) if e.get("year", 0) is int or e.get("year", 0) is float else 0
	var names: Array = []
	var picks: Variant = e.get("choices", {})
	if picks is Dictionary:
		for cat in CATEGORIES:
			if (picks as Dictionary).has(cat):
				names.append(sample_name(s, cat, str(picks[cat])))
	var head := "第 %d 年" % year if year > 0 else "紀念卡"
	if not names.is_empty():
		head += "：" + "、".join(names)
	var note := str(e.get("feedback", e.get("text", "")))
	return head if note == "" else head + "\n" + note

# -------------------------------------------------------------------- focus --

static func _usable(control: Control) -> bool:
	return control != null and control.is_visible_in_tree() and control.focus_mode == Control.FOCUS_ALL \
		and not (control is BaseButton and (control as BaseButton).disabled)

## 這一刻最該按的下一顆：還沒選的樣品，或湊齊後的送出鈕。
static func _next_control(app) -> Control:
	var buttons: Array = []
	if _site(app) == "basket":
		buttons.append(_node(app, "XinsheSubmit"))
	else:
		var options := _node(app, "XinsheOptions")
		if options != null:
			for c in options.get_children():
				buttons.append(c.get_child(0) if c.get_child_count() > 0 else null)
	for b in buttons:
		if _usable(b as Control):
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
