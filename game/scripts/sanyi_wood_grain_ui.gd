extends RefCounted
## 三義木紋工坊日的本機面板：工坊（刻紋＋蓋章）與展示架（掛窗牌、看匿名樣品），另有本人的窗牌日誌。
## 規則在 sanyi_wood_grain_day.gd（World.SANYI_DAY）；這裡只讀快照裡自己的檢視（VIEW_KEY）並送動作，
## 不自行判斷對錯：選錯刀路的提示由伺服器回覆，留在畫面上，可以立刻重選。

const Rules := preload("res://scripts/sanyi_wood_grain_day.gd")
const Street := preload("res://scripts/sanyi_workshop.gd")
const Art := preload("res://scripts/inventory_item_art.gd")

const LAYOUT := "sanyi_wood_grain"
const ACTION := Rules.ACTION
const REWARD_ICON := "res://assets/sanyi/window-plaque.png"
const SITE_META := "sw_site"
const TAB_META := "sw_tab"
const PENDING := "sw_pending"
const PAYLOAD := "sw_payload"
const RESULT_META := "sw_result"
const OK_META := "sw_ok"
const GALLERY_SIG := "sw_gallery_sig"
const PENDING_TIMEOUT := 6.0
const DEFAULT_FAIL := "動作沒有完成，請再試一次。"
const NOT_SENT := "動作沒有送出，請再試一次。"

const INK := Color("5a3a22")
const GOOD := Color("3e664b")
const BAD := Color("9c4b32")
const STAIN_COLORS := {"natural": Color("d9b27a"), "scrap_brown": Color("8a5a34"), "board_ink": Color("3a2a22")}
const STAIN_CAPTIONS := {"free": "原木本色", "wood": "邊料茶褐", "plank": "木板深墨"}
const COST_ITEMS := {"wood": "木材", "plank": "木板"}
const WORK_CUES := {"carve":"wood_hit","stamp":"build_set","hang":"reward"}
const PHASE_TEXT := {
	"upcoming": "工坊還沒開桌。", "invite": "秋 4 日 10:00 開桌。",
	"open": "工坊開桌中（秋 4 日 10:00–20:00）。", "catchup": "補做時段（秋 6 日 10:00–17:00），沒有計時。",
	"closed": "今年的木紋工坊日結束了，明年換師傅再來。"}


## 畫在木片上的紋路與刀痕、印章、掛繩；動畫只是 0.5 秒的小動作，減少動態時直接顯示結果。
class GrainBoard extends Control:
	var grain := "horizontal"
	var stain := ""
	var carved := false
	var hung := false
	var fx := 0.0
	var fx_kind := ""
	var _tween: Tween

	func _init() -> void:
		name = "SanyiWoodBoard"
		custom_minimum_size = Vector2(0, 96)
		clip_contents = true
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	func set_state(new_grain: String, new_carved: bool, new_stain: String, new_hung: bool) -> void:
		if new_grain == grain and new_carved == carved and new_stain == stain and new_hung == hung:
			return
		grain = new_grain
		carved = new_carved
		stain = new_stain
		hung = new_hung
		queue_redraw()

	func play(kind: String, reduced: bool) -> void:
		if _tween != null and _tween.is_valid():
			_tween.kill()
		fx = 0.0
		fx_kind = ""
		if reduced or not is_inside_tree():
			queue_redraw()
			return
		fx_kind = kind
		_tween = create_tween()
		_tween.tween_method(_step, 0.0, 1.0, 0.5)
		_tween.finished.connect(_done)

	func _step(value: float) -> void:
		fx = value
		queue_redraw()

	func _done() -> void:
		fx_kind = ""
		fx = 0.0
		queue_redraw()

	func _groove(w: float, h: float) -> PackedVector2Array:
		match grain:
			"vertical":
				return PackedVector2Array([Vector2(w * 0.5, 12.0), Vector2(w * 0.5, h - 12.0)])
			"rising":
				return PackedVector2Array([Vector2(w * 0.5 - h * 0.5 + 12.0, h - 12.0), Vector2(w * 0.5 + h * 0.5 - 12.0, 12.0)])
		return PackedVector2Array([Vector2(16.0, h * 0.5), Vector2(w - 16.0, h * 0.5)])

	func _draw() -> void:
		var w := minf(244.0, size.x - 24.0)
		var h := size.y - 22.0
		if w < 36.0 or h < 36.0:return
		draw_rect(Rect2(Vector2.ZERO, size), Color("674932"))
		for board_y in [10.0, size.y - 11.0]:
			draw_line(Vector2(0,board_y),Vector2(size.x,board_y),Color("503924"),2.0)
		var plate := Vector2((size.x-w)*0.5,11.0).floor()
		draw_rect(Rect2(plate+Vector2(2,5),Vector2(w,h)),Color("39271b"))
		draw_set_transform(plate)
		draw_rect(Rect2(0,0,w,h), Color("e3c08d"))
		var line := Color("b98a55")
		match grain:
			"vertical":
				var x := 7.0
				while x < w:
					draw_line(Vector2(x, 3.0), Vector2(x + sin(x) * 1.5, h-3.0), line, 1.5)
					x += 12.0
			"rising":
				var x2 := -h
				while x2 < w:
					var low:=maxf(x2,3.0)
					var high:=minf(x2+h,w-3.0)
					if low<high:
						draw_line(Vector2(low,h-(low-x2)),Vector2(high,h-(high-x2)),line,1.5)
					x2 += 14.0
			_:
				var y := 8.0
				while y < h:
					draw_line(Vector2(3.0, y), Vector2(w-3.0, y + sin(y) * 1.5), line, 1.5)
					y += 11.0
		if carved:
			var g := _groove(w,h)
			var progress := fx if fx_kind == "carve" else 1.0
			var head := g[0].lerp(g[1], progress)
			draw_line(g[0], head, Color("6b4526"), 4.0)
			if fx_kind == "carve":
				for i in 5:
					var t := float(i) / 5.0
					var spot := head + Vector2(-9.0 * t, -6.0 - 8.0 * t) + Vector2(0.0, 14.0 * fx * t)
					draw_circle(spot, 2.0, Color(0.55, 0.38, 0.2, 1.0 - fx))
		if stain != "":
			var c: Color = STAIN_COLORS.get(stain, Color("d9b27a"))
			var side := 30.0 * (1.0 + (0.5 * (1.0 - fx) if fx_kind == "stamp" else 0.0))
			var box := Rect2(Vector2(w - 14.0 - side, h - 12.0 - side), Vector2(side, side))
			draw_rect(box, c)
			draw_rect(box, Color("5a3a22"), false, 2.0)
			draw_rect(box.grow(-7.0), Color(1, 1, 1, 0.35), false, 2.0)
		if hung:
			var drop := (1.0 - fx) * -14.0 if fx_kind == "hang" else 0.0
			draw_set_transform(plate+Vector2(0.0, drop))
			draw_line(Vector2(w * 0.5 - 24.0, 0.0), Vector2(w * 0.5, 14.0), Color("5a3a22"), 2.0)
			draw_line(Vector2(w * 0.5 + 24.0, 0.0), Vector2(w * 0.5, 14.0), Color("5a3a22"), 2.0)
			draw_circle(Vector2(w * 0.5, 14.0), 3.0, Color("5a3a22"))
			draw_set_transform(plate)
		draw_rect(Rect2(0,0,w,h), Color("7a5230"), false, 3.0)
		draw_set_transform(Vector2.ZERO)


# ------------------------------------------------------------------ state --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta(SITE_META)

static func _dict(v: Variant) -> Dictionary:
	return v if v is Dictionary else {}

static func own_of(app) -> Dictionary:
	return _dict(app.session.snapshot.get(Rules.VIEW_KEY, {}))

static func _stock(app, id: String) -> int:
	var person := _dict(_dict(app.session.snapshot.get("players", {})).get(app.session.own_id, {}))
	return int(_dict(person.get("inventory", {})).get(id, 0))

## 工坊與展示架在活動時段改開這個面板；平常仍是原本的每日導覽卡。
static func live(app) -> bool:
	return str(own_of(app).get("phase", "")) in ["open", "catchup"]

static func has_journal(app) -> bool:
	var own := own_of(app)
	return not own.is_empty() and (not (own.get("history", []) as Array).is_empty() or live(app))

static func _site(app) -> String:
	return str(app.modal.get_meta(SITE_META, "workshop")) if is_open(app) else "workshop"

static func _node(app, id: String) -> Node:
	return app.modal.find_child(id, true, false) if is_open(app) else null

static func _reduced(app) -> bool:
	if "reduced_motion" in app.view and bool(app.view.reduced_motion):
		return true
	return app.sound != null and "reduced_motion" in app.sound and bool(app.sound.reduced_motion)

static func _texture(id: String) -> Texture2D:
	return Art.icon(id)

static func reward_texture() -> Texture2D:
	if ResourceLoader.exists(REWARD_ICON):
		var t: Variant = load(REWARD_ICON)
		if t is Texture2D:
			return t
	return Art.icon("plank")


# ------------------------------------------------------------------- build --

static func _label(app, parent: Node, id: String, size: int, dim: bool) -> Label:
	var l: Label = app.label("", size)
	l.name = id
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if dim:
		l.add_theme_color_override("font_color", INK)
	parent.add_child(l)
	return l

static func _flow(parent: Node, id: String) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.name = id
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 6)
	parent.add_child(f)
	return f

static func _button(app, parent: Node, id: String, caption: String, callback: Callable) -> Button:
	var b: Button = app.button(caption, callback)
	b.name = id
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 36)
	b.add_theme_font_size_override("font_size", 16)
	parent.add_child(b)
	return b

static func _icon_row(app, parent: Node, id: String, texture: Texture2D, text_id: String) -> Label:
	var row := HBoxContainer.new()
	row.name = id
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var pic := TextureRect.new()
	pic.name = id + "Icon"
	pic.texture = texture
	pic.custom_minimum_size = Vector2(32, 32)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	row.add_child(pic)
	var text := _label(app, row, text_id, 15, true)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return text

## site：workshop／rack；tab：work／journal。
static func open(app, site: String = "workshop", tab: String = "work", back: Callable = Callable()) -> void:
	if not Street.SITES.has(site) or site == "guide":
		site = "workshop"
	var body: VBoxContainer = app._open_modal("三義木紋日誌" if tab == "journal" else Rules.TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(SITE_META, site)
	app.modal.set_meta(TAB_META, tab)
	body.add_theme_constant_override("separation", 6)
	_label(app, body, "SanyiWoodStatus", 16, true)
	if tab == "journal":
		_label(app, body, "SanyiWoodJournalHead", 17, false)
		var list := VBoxContainer.new()
		list.name = "SanyiWoodJournalList"
		list.add_theme_constant_override("separation", 6)
		body.add_child(list)
		var links := _flow(body, "SanyiWoodLinks")
		if back.is_valid():
			_button(app, links, "SanyiWoodBack", "回島民手帳", back)
		else:
			_button(app, links, "SanyiWoodBack", "回%s" % Street.SITE_LABELS[site], open.bind(app, site, "work"))
	else:
		var board := GrainBoard.new()
		body.add_child(board)
		_label(app, body, "SanyiWoodClue", 16, false)
		_label(app, body, "SanyiWoodSteps", 15, true)
		_icon_row(app, body, "SanyiWoodReward", reward_texture(), "SanyiWoodRewardText").get_parent().visible = false
		if site == "workshop":
			var carve_box := VBoxContainer.new()
			carve_box.name = "SanyiWoodCarveBox"
			body.add_child(carve_box)
			_label(app, carve_box, "SanyiWoodCarveHead", 15, true).text = "刀路（看木片上的紋路再選，選錯可再試）"
			var carve := _flow(carve_box, "SanyiWoodCarve")
			for dir in Rules.DIRS:
				_button(app, carve, "SanyiWoodCarve_%s" % dir, str(Rules.DIR_NAMES[dir]), _send.bind(app, "carve:%s" % dir))
			var stamp_box := VBoxContainer.new()
			stamp_box.name = "SanyiWoodStampBox"
			body.add_child(stamp_box)
			_label(app, stamp_box, "SanyiWoodStampHead", 15, true).text = "蓋章顏色（免費原木色就能完成）"
			var stamp := _flow(stamp_box, "SanyiWoodStamp")
			for arg in Rules.STAIN_ARGS:
				_button(app, stamp, "SanyiWoodStamp_%s" % arg, "", _send.bind(app, "stamp:%s" % arg))
		else:
			var hang := _flow(body, "SanyiWoodHangRow")
			_button(app, hang, "SanyiWoodHang", "把窗牌掛上展示架", _send.bind(app, "hang"))
			_label(app, body, "SanyiWoodGalleryHead", 16, false)
			var gallery := VBoxContainer.new()
			gallery.name = "SanyiWoodGallery"
			gallery.add_theme_constant_override("separation", 4)
			body.add_child(gallery)
		var nav := _flow(body, "SanyiWoodLinks")
		_button(app, nav, "SanyiWoodJournal", "木紋日誌", open.bind(app, site, "journal"))
		_button(app, nav, "SanyiWoodMap", "周邊地圖", app._map_menu.bind(Callable(), ""))
	refresh(app)
	app._layout_preview.call_deferred()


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


# ----------------------------------------------------------------- actions --

static func _result(app, text: String, ok: bool) -> void:
	if not is_open(app):
		return
	app.modal.set_meta(RESULT_META, text)
	app.modal.set_meta(OK_META, ok)
	_show_result(app)

static func _show_result(app) -> void:
	var text := str(app.modal.get_meta(RESULT_META, ""))
	var color := GOOD if bool(app.modal.get_meta(OK_META, true)) else BAD
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = text if text != "" else "Esc 回到街上"
		app.modal_feedback.add_theme_color_override("font_color", color)

static func _clear_pending(app, sequence: int) -> void:
	if is_open(app) and int(app.modal.get_meta(PENDING, 0)) == sequence:
		app.modal.remove_meta(PENDING)
		app.modal.remove_meta(PAYLOAD)

static func _expire(app, sequence: int) -> void:
	if not is_instance_valid(app) or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	_clear_pending(app, sequence)
	_result(app, DEFAULT_FAIL, false)
	refresh(app)

static func _send(app, payload: String) -> void:
	if not is_open(app) or app.modal.has_meta(PENDING):
		return
	var site := _site(app)
	var verb := payload.get_slice(":", 0)
	var want := "rack" if verb == "hang" else "workshop"
	if site != want:
		return
	var sequence: int = app.session.counter + 1
	app.modal.set_meta(PENDING, sequence)
	app.modal.set_meta(PAYLOAD, payload)
	_result(app, "", true)
	if int(app.session.perform(Rules.ACTION, Street.SITES[site], payload)) == 0:
		_clear_pending(app, sequence)
		_result(app, NOT_SENT, false)
	else:
		app.get_tree().create_timer(PENDING_TIMEOUT).timeout.connect(_expire.bind(app, sequence))
	refresh(app)

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != ACTION or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	var payload := str(app.modal.get_meta(PAYLOAD, ""))
	_clear_pending(app, sequence)
	var ok := bool(result.get("ok", false))
	_result(app, str(result.get("message", "" if ok else DEFAULT_FAIL)), ok)
	refresh(app)
	if ok:
		var verb:=payload.get_slice(":",0)
		app.sound.defer_action(WORK_CUES[verb])
		var board := _node(app, "SanyiWoodBoard") as GrainBoard
		if board != null:
			board.play(verb, _reduced(app))

static func refresh_open(app) -> void:
	if is_open(app):
		refresh(app)


# ------------------------------------------------------------------ refresh --

static func _text(app, id: String, value: String) -> void:
	var l := _node(app, id) as Label
	if l != null:
		l.text = value
		l.visible = value != ""

static func _mark(done: bool) -> String:
	return "✓" if done else "○"

static func _swatch(app, parent: Node, stain: String, text: String, size: int) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var chip := ColorRect.new()
	chip.color = STAIN_COLORS.get(stain, Color("d9b27a"))
	chip.custom_minimum_size = Vector2(18, 18)
	row.add_child(chip)
	var l: Label = app.label(text, size)
	l.add_theme_color_override("font_color", INK)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)

static func refresh(app) -> void:
	if not is_open(app):
		return
	var own := own_of(app)
	var site := _site(app)
	var pending: bool = app.modal.has_meta(PENDING)
	_show_result(app)
	if str(app.modal.get_meta(TAB_META, "work")) == "journal":
		var journal := _dict(app.session.snapshot.get(Rules.JOURNAL_KEY, {}))
		_text(app, "SanyiWoodStatus", "")
		_refresh_journal(app, journal if not journal.is_empty() else own)
		return
	if own.is_empty():
		_text(app, "SanyiWoodStatus", "木紋工坊日的資料還沒到，請稍等一下再打開。")
		return
	var phase := str(own.get("phase", ""))
	var status := "%s今年教%s。%s" % [own.get("teacher_name", ""), own.get("pattern_name", ""), PHASE_TEXT.get(phase, "")]
	_text(app, "SanyiWoodStatus", status)
	var clue := _dict(own.get("clue", {}))
	var carved := bool(own.get("carved", false))
	var stain := str(own.get("stain", ""))
	var hung := bool(own.get("hung", false))
	var board := _node(app, "SanyiWoodBoard") as GrainBoard
	if board != null:
		board.set_state(str(clue.get("grain", "horizontal")), carved, _stain_id(own), hung)
	_text(app, "SanyiWoodClue", str(clue.get("text", "")))
	_text(app, "SanyiWoodSteps", "%s 刻紋　%s 蓋章　%s 掛牌" % [_mark(carved), _mark(stain != ""), _mark(hung)])
	var reward := _node(app, "SanyiWoodReward") as Control
	if reward != null:
		reward.visible = hung
		_text(app, "SanyiWoodRewardText", "窗牌已掛上。%s" % ("紀念品：%s" % Rules.REWARD_NAME if bool(own.get("reward_claimed", false)) else ""))
	if site == "workshop":
		var carve_box := _node(app, "SanyiWoodCarveBox") as Control
		var stamp_box := _node(app, "SanyiWoodStampBox") as Control
		carve_box.visible = not carved and not hung
		stamp_box.visible = carved and stain == "" and not hung
		for dir in Rules.DIRS:
			var cb := _node(app, "SanyiWoodCarve_%s" % dir) as Button
			if cb != null:
				cb.disabled = pending or not bool(own.get("can_carve", false))
		for arg in Rules.STAIN_ARGS:
			var sb := _node(app, "SanyiWoodStamp_%s" % arg) as Button
			if sb == null:
				continue
			var caption: String = STAIN_CAPTIONS[arg]
			var short := false
			if Rules.EXTRAS.has(arg):
				var have := _stock(app, arg)
				caption += " · 1 %s（有 %d）" % [COST_ITEMS[arg], have]
				short = have < 1
			else:
				caption += " · 免費"
			sb.text = caption
			sb.disabled = pending or not bool(own.get("can_stamp", false)) or short
			if short and bool(own.get("can_stamp", false)):
				sb.tooltip_text = "背包裡沒有%s" % COST_ITEMS[arg]
		if stain != "" and not hung:
			_text(app, "SanyiWoodClue", "窗牌用%s蓋好章了，到窗牌展示架掛上。" % own.get("stain_name", ""))
	else:
		var hang := _node(app, "SanyiWoodHang") as Button
		if hang != null:
			hang.disabled = pending or not bool(own.get("can_hang", false))
			hang.visible = not hung
		_refresh_gallery(app, own)

static func _stain_id(own: Dictionary) -> String:
	return str(own.get("stain", ""))

static func _refresh_gallery(app, own: Dictionary) -> void:
	var gallery := _node(app, "SanyiWoodGallery") as Control
	if gallery == null:
		return
	var shelf: Array = own.get("gallery", []) if own.get("gallery", []) is Array else []
	var count := int(own.get("hung_count", 0))
	var open_now := bool(own.get("gallery_open", false))
	if open_now:
		_text(app, "SanyiWoodGalleryHead", "展示架：今年已掛 %d 塊窗牌（匿名樣品，任何人都能看）" % count)
	else:
		_text(app, "SanyiWoodGalleryHead", "展示架傍晚 17:00 起開放，到時可以慢慢看大家的窗牌。")
	var sig := "%s|%d|%s" % [str(open_now), count, str(shelf)]
	if str(app.modal.get_meta(GALLERY_SIG, "")) == sig:
		return
	app.modal.set_meta(GALLERY_SIG, sig)
	for child in gallery.get_children():
		gallery.remove_child(child)
		child.queue_free()
	if not open_now:
		return
	for entry in shelf:
		var e := _dict(entry)
		_swatch(app, gallery, str(e.get("stain", "")), "%s・%s　%s" % [e.get("pattern_name", ""), e.get("stain_name", ""), e.get("line", "")], 14)

static func _refresh_journal(app, own: Dictionary) -> void:
	var made := int(own.get("made", 0))
	_text(app, "SanyiWoodJournalHead", "你做過 %d 塊窗牌。只記錄自己掛上的，下面由新到舊。" % made)
	var list := _node(app, "SanyiWoodJournalList") as Control
	if list == null:
		return
	var cards: Array = own.get("history", [])
	if list.has_meta("cards") and list.get_meta("cards") == cards:
		return
	list.set_meta("cards", cards)
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	if cards.is_empty():
		var empty: Label = app.label("還沒有掛上的窗牌。刻好、蓋章、掛上展示架後，會記在這裡。", 15)
		empty.add_theme_color_override("font_color", INK)
		list.add_child(empty)
		return
	for card in cards:
		var c := _dict(card)
		_swatch(app, list, str(c.get("stain", "")), "第 %d 年・%s教%s・%s" % [int(c.get("year", 0)), c.get("teacher_name", ""), c.get("pattern_name", ""), c.get("stain_name", "")], 15)
