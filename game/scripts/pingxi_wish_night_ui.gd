extends RefCounted
## 平溪許願夜面板。規則與進度在 World.PINGXI_WISH，這裡只讀快照 Fair.KEY，
## 動作一律走 app.session.perform(Fair.ACTION, Street.SITES.<site>, extra)：
##   紙燈舖 "paper"  ： "paint:<plum|river|star>"
##   河岸廣場 "square"： "release"（後綴留空）
## 19:00 的天燈秀是公開、自動播放的動畫：面板只提示「關上面板、抬頭看天空」，不在面板內播放。
## 錯過秀（秀後才到）只要 can_release 為真，關閉面板前仍可放天燈。
## 空手旁觀者不需要任何物品；沒有 can_paint / can_release 時只顯示說明。
## 版面：life_modal_layout="pingxi_wish_night"，1024×640（大字）與 1280×800 皆可捲動不超出。
const World = preload("res://scripts/world.gd")
const Fair = World.PINGXI_WISH
const Street = World.PINGXI_STREET
const StreetArt = preload("res://scripts/pingxi_street_art.gd")
const WishArt = preload("res://scripts/pingxi_wish_art.gd")

const LAYOUT := "pingxi_wish_night"
const TITLE := "平溪・山城寄願夜"
const SITE_META := "pw_site"
const PENDING := "pw_pending"
const PAYLOAD := "pw_payload"
const STAMP := "pw_stamp"
const CONFIRM := "pw_confirm"
const RELEASE_ANIMATION := "pw_release_animation"
const BODY := "ModalContent"
const MOTIFS := ["plum", "river", "star"]
const MOTIF_NAMES := Fair.PATTERN_NAMES
const PENDING_TIMEOUT := 8.0
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"
const SHOW_HINT := "正場 19:00 燈隊升空。到時關上這張卡，在廣場抬頭看就好。"
const INK := Color("303e32")
const MUTED := Color("7a6f58")
const WARN := Color("9c4b32")
const GOOD := Color("3e664b")
const GOLD := Color("c98a1c")
const MAX_WIDTH := 640.0
const MARGIN := 24.0

# ------------------------------------------------------------ pure helpers --

static func state(app) -> Dictionary:
	var v: Variant = app.session.snapshot.get(Fair.VIEW_KEY, {})
	return v if v is Dictionary else {}

static func norm_site(site: String) -> String:
	return site if site in ["paper", "square"] else "paper"

static func motif_name(id: String) -> String:
	return str(MOTIF_NAMES.get(id, id))

static func history_of(app) -> Array:
	var rows: Variant = state(app).get("history", [])
	if rows is Array and not (rows as Array).is_empty():
		return rows
	var album: Variant = app.session.snapshot.get(Fair.ALBUM_KEY, [])
	return album if album is Array else []

static func extra_for(site: String, motif: String) -> String:
	return "paint:" + motif if site == "paper" else "release"

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta(SITE_META)

static func _site(app) -> String:
	return str(app.modal.get_meta(SITE_META, "paper")) if is_open(app) else "paper"

static func _icon(texture: Texture2D, size: int) -> TextureRect:
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(size, size)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture = texture
	return icon

static func _wrapped(app, parent: Node, text: String, size: int, color: Color = INK, id := "") -> Label:
	var line: Label = app.label(text, size)
	if not id.is_empty():
		line.name = id
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_theme_color_override("font_color", color)
	parent.add_child(line)
	return line

static func _card(color: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.border_color = border
	s.set_border_width_all(2)
	s.set_corner_radius_all(6)
	s.set_content_margin_all(8)
	return s

# ---------------------------------------------------------------- structure --

static func open(app, site: String = "paper") -> void:
	if app.session.snapshot.get("region_id", "") != Street.REGION:
		return
	site = norm_site(site)
	var body: VBoxContainer = app._open_modal(TITLE, false, true)
	body.name = BODY
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(SITE_META, site)
	body.add_theme_constant_override("separation", 8)
	refresh(app, true)
	app._layout_preview.call_deferred()
	_focus.call_deferred(app)

static func refresh_open(app) -> void:
	if is_open(app):
		refresh(app)

## 內容很小，簽章變了才整頁重建；焦點交給還在的按鈕。
static func refresh(app, force := false) -> void:
	if not is_open(app):
		return
	var body := app.modal.find_child(BODY, true, false) as VBoxContainer
	if body == null:
		return
	var page := state(app)
	var pending: bool = app.modal.has_meta(PENDING)
	var site := _site(app)
	var stamp := JSON.stringify([site, pending, page, history_of(app), str(app.modal.get_meta(CONFIRM, ""))])
	if not force and str(app.modal.get_meta(STAMP, "")) == stamp:
		return
	app.modal.set_meta(STAMP, stamp)
	var focus: Control = body.get_viewport().gui_get_focus_owner()
	var focus_name := String(focus.name) if is_instance_valid(focus) and body.is_ancestor_of(focus) else ""
	for child: Node in body.get_children():
		body.remove_child(child)
		child.queue_free()
	_render(app, body, site, page, pending)
	if not focus_name.is_empty():
		var next := body.find_child(focus_name, true, false) as Control
		if next != null and next.is_visible_in_tree() and not (next is Button and (next as Button).disabled):
			next.grab_focus.call_deferred()
		else:
			_focus.call_deferred(app)
	app._layout_preview.call_deferred()

static func _render(app, body: VBoxContainer, site: String, page: Dictionary, pending: bool) -> void:
	var pattern := str(page.get("pattern", ""))
	var can_paint := bool(page.get("can_paint", false))
	var can_release := bool(page.get("can_release", false))
	var finished := bool(page.get("finished", false))
	var history := history_of(app)

	# 標題卡：圖、地點、阿桂／老陳的話
	var head := PanelContainer.new()
	head.name = "PingxiWishHead"
	head.add_theme_stylebox_override("panel", _card(Color("f7ecc8"), Color("c98a1c")))
	body.add_child(head)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	head.add_child(row)
	var picture: Texture2D = StreetArt.picture(site)
	row.add_child(_icon(picture if picture != null else WishArt.icon("lamp"), 64 if picture != null else 32))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 6)
	col.add_child(title_row)
	if picture != null:
		title_row.add_child(_icon(WishArt.icon("lamp"), 32))
	_wrapped(app, title_row, "紙燈舖・畫紙燈" if site == "paper" else "河岸廣場・放天燈", 20, INK, "PingxiWishTitle")
	var host := str(page.get("host", ""))
	if not host.is_empty() and not finished:
		_wrapped(app, col, host, 16, INK, "PingxiWishHost")
	var story := str(page.get("story", ""))
	if not story.is_empty():
		_wrapped(app, col, story, 15, MUTED, "PingxiWishStory")

	# 今年的狀態
	var confirm := str(app.modal.get_meta(CONFIRM, ""))
	if not finished or confirm.is_empty():
		var status := _status_line(site, pattern, can_paint, can_release, finished)
		_wrapped(app, body, status, 17, GOOD if (finished or not pattern.is_empty()) else INK, "PingxiWishStatus")
	if not confirm.is_empty():
		var box := PanelContainer.new()
		box.name = "PingxiWishConfirmBox"
		box.add_theme_stylebox_override("panel", _card(Color("e4f0d6"), GOOD))
		body.add_child(box)
		var feedback := HBoxContainer.new()
		feedback.add_theme_constant_override("separation", 10)
		box.add_child(feedback)
		if pattern in MOTIFS and app.modal.get_meta(RELEASE_ANIMATION,false):
			_add_lantern_release(app,feedback,pattern)
		_wrapped(app, feedback, confirm, 17, GOOD, "PingxiWishConfirm")

	# 動作
	if site == "paper":
		if can_paint:
			var acts := HFlowContainer.new()
			acts.name = "PingxiWishPaints"
			acts.add_theme_constant_override("h_separation", 8)
			acts.add_theme_constant_override("v_separation", 6)
			body.add_child(acts)
			for id: String in MOTIFS:
				var chosen := id == pattern
				var b: Button = app.button(("✓ " if chosen else "") + motif_name(id), _send.bind(app, id))
				b.name = "PingxiPaint_" + id
				b.icon = WishArt.icon(id)
				b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				b.add_theme_constant_override("icon_max_width", 32)
				b.add_theme_font_size_override("font_size", 17)
				b.focus_mode = Control.FOCUS_ALL
				b.custom_minimum_size = Vector2(132, 44)
				b.disabled = pending
				b.tooltip_text = "畫上%s的紙燈" % motif_name(id)
				acts.add_child(b)
		elif pattern.is_empty():
			_wrapped(app, body, "今晚不能畫紙燈。紙燈舖開著的時候再來，空手也能看。", 15, MUTED, "PingxiWishPaintReason")
	else:
		if can_release:
			var release: Button = app.button("放天燈", _send.bind(app, ""))
			release.name = "PingxiRelease"
			release.icon = WishArt.icon("lamp")
			release.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			release.add_theme_constant_override("icon_max_width", 32)
			release.add_theme_font_size_override("font_size", 18)
			release.focus_mode = Control.FOCUS_ALL
			release.custom_minimum_size = Vector2(180, 46)
			release.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			release.disabled = pending
			body.add_child(release)
		elif not finished:
			var reason := "先到紙燈舖畫好一盞紙燈，再回廣場。" if pattern.is_empty() else "紙燈畫好了，先在廣場等到 19:00。"
			_wrapped(app, body, reason, 15, MUTED, "PingxiWishReleaseReason")

	# 19:00 公開動畫提示
	if not finished:
		_wrapped(app, body, "今天可以補放自己的紙燈。燈隊演出在春 7 日晚上。" if page.get("phase")=="replay" else SHOW_HINT, 15, MUTED, "PingxiWishShowHint")

	# 第一次放燈後的節慶紀念
	if finished or not history.is_empty():
		_keepsake(app, body, history, pattern if finished else "")

static func _add_lantern_release(app, parent: Control, pattern: String) -> void:
	var frame := Control.new()
	frame.custom_minimum_size = Vector2(42,48)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(frame)
	var lantern := _icon(WishArt.icon(pattern),32)
	frame.add_child(lantern)
	lantern.position = Vector2(5,3 if app.view.reduced_motion else 15)
	if not app.view.reduced_motion:
		frame.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT).tween_property(lantern,"position:y",3.0,1.4)

static func _status_line(site: String, pattern: String, can_paint: bool, can_release: bool, finished: bool) -> String:
	if finished:
		return "今年的天燈已經放出去了。"
	if can_release:
		return "紙燈畫好了（%s）。到河岸廣場放天燈。" % motif_name(pattern) if site == "paper" else "紙燈已備好（%s）。按下「放天燈」，讓它升上去。" % motif_name(pattern)
	if not pattern.is_empty():
		return "你的紙燈畫著%s。" % motif_name(pattern)
	if can_paint:
		return "挑一種圖樣畫在紙燈上。" if site == "paper" else "先到紙燈舖畫一盞紙燈。"
	return "許願夜在老街進行。"

static func _keepsake(app, body: VBoxContainer, history: Array, current: String) -> void:
	var keep := PanelContainer.new()
	keep.name = "PingxiWishKeepsake"
	keep.add_theme_stylebox_override("panel", _card(Color("f7e3a8"), GOLD))
	body.add_child(keep)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	keep.add_child(row)
	var latest: Dictionary = history[-1] if not history.is_empty() and history[-1] is Dictionary else {}
	var motif := str(latest.get("pattern", current))
	row.add_child(_icon(WishArt.icon(motif if motif in MOTIFS else "lamp"), 32))
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	_wrapped(app, col, "許願夜紀念・已收錄", 17, GOLD, "PingxiWishKeepTitle")
	_wrapped(app, col, "你放過天燈，這張小卡會一直留在你的手帳裡。", 14, MUTED, "PingxiWishKeepLine")
	if not history.is_empty():
		var album: Button = app.button("看歷年小卡", open_album.bind(app))
		album.name = "PingxiWishAlbum"
		album.focus_mode = Control.FOCUS_ALL
		album.custom_minimum_size = Vector2(0, 36)
		album.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		col.add_child(album)

# -------------------------------------------------------------------- album --

## 歷年小卡（只讀自己的資料；ALBUM_KEY 是全域私人，不會顯示別人的）。
static func open_album(app, back: Callable = Callable()) -> void:
	var body: VBoxContainer = app._open_modal("平溪許願夜小卡", false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	body.name = "PingxiWishAlbumBody"
	body.add_theme_constant_override("separation", 8)
	var rows := history_of(app)
	if rows.is_empty():
		_wrapped(app, body, "還沒有小卡。放出第一盞天燈後，這裡會多一張。", 16, MUTED, "PingxiWishAlbumEmpty")
	for index in range(rows.size() - 1, -1, -1):
		if not rows[index] is Dictionary:
			continue
		var card: Dictionary = rows[index]
		var motif := str(card.get("pattern", ""))
		var frame := PanelContainer.new()
		frame.name = "PingxiWishCard_%d" % index
		frame.add_theme_stylebox_override("panel", _card(Color("f7ecc8"), GOLD))
		body.add_child(frame)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		frame.add_child(row)
		row.add_child(_icon(WishArt.icon(motif if motif in MOTIFS else "lamp"), 32))
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		_wrapped(app, col, "第 %d 年　%s紙燈" % [int(card.get("year", 0)), motif_name(motif)], 17, INK)
		_wrapped(app, col, str(card.get("story", "")), 15, MUTED)
	var close: Button = app.button("返回手帳" if back.is_valid() else "關閉", back if back.is_valid() else app._close_modal)
	close.name = "PingxiWishAlbumBack"
	close.focus_mode = Control.FOCUS_ALL
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	body.add_child(close)
	app._layout_preview.call_deferred()
	close.grab_focus.call_deferred()

# ------------------------------------------------------------------ actions --

## motif 空字串＝放天燈（"release"，後綴留空）。pending 一定先記、再送出：
## 主機本機的 perform 可能同步就回結果，先記才對得上序號；遠端則等回覆（逾時自動解鎖）。
static func _send(app, motif: String) -> void:
	if not is_open(app) or app.modal.has_meta(PENDING):
		return
	var site := _site(app)
	var page := state(app)
	if site == "paper":
		if motif not in MOTIFS or not bool(page.get("can_paint", false)):
			refresh(app)
			return
	elif not bool(page.get("can_release", false)):
		refresh(app)
		return
	var extra := extra_for(site, motif)
	var sequence: int = app.session.counter + 1
	app.modal.set_meta(PENDING, sequence)
	app.modal.set_meta(PAYLOAD, extra)
	app.modal.remove_meta(CONFIRM)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = ""
	var sent: int = int(app.session.perform(Fair.ACTION, Street.SITES[site], extra))
	if sent == 0:
		_clear_pending(app, sequence)  # 連線關閉：什麼都沒送出
	elif sent != sequence:
		# 序號預測落空：改記實際序號（若結果已同步回來，pending 早已清掉，不必再補）
		if is_open(app) and app.modal.has_meta(PENDING):
			app.modal.set_meta(PENDING, sent)
			sequence = sent
	if is_open(app) and app.modal.has_meta(PENDING):
		app.get_tree().create_timer(PENDING_TIMEOUT).timeout.connect(_expire.bind(app, sequence))
	refresh(app)

static func _clear_pending(app, sequence: int) -> void:
	if is_open(app) and int(app.modal.get_meta(PENDING, 0)) == sequence:
		app.modal.remove_meta(PENDING)
		app.modal.remove_meta(PAYLOAD)

## 遠端連線遺失回覆：放開頁面，不讓按鈕卡死。
static func _expire(app, sequence: int) -> void:
	if not is_instance_valid(app) or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	_clear_pending(app, sequence)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = DEFAULT_FAIL
	refresh(app)

static func handle_result(app, seq: int, action: String, result: Dictionary) -> void:
	if action != Fair.ACTION or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != seq:
		return
	var payload := str(app.modal.get_meta(PAYLOAD, ""))
	_clear_pending(app, seq)
	var ok := bool(result.get("ok", false))
	var message := str(result.get("message", "" if ok else DEFAULT_FAIL))
	if ok:
		if payload == "release":
			app.modal.set_meta(CONFIRM, "天燈放出去了，今年的小卡收到手帳了。" if message.is_empty() else message)
			app.modal.set_meta(RELEASE_ANIMATION,true)
		else:
			var motif := payload.trim_prefix("paint:")
			app.modal.set_meta(CONFIRM, "已畫好%s紙燈。到河岸廣場就能放天燈。" % motif_name(motif) if message.is_empty() else message)
		if app.sound:
			app.sound.play_cue("reward" if payload == "release" else "journal_page")
	elif is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = message
	refresh(app, true)

# -------------------------------------------------------------------- focus --

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
		return
	for b in app.modal.find_children("Pingxi*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return

# ------------------------------------------------------------------- layout --

## main._layout_preview：置中、高度跟內容；1024×640（大字）與 1280×800 都不超出，太高時 ModalScroll 捲動。
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	if not is_instance_valid(modal):
		return
	var width := maxf(280.0, minf(MAX_WIDTH, bounds.x - MARGIN))
	var cap := maxf(200.0, bounds.y - 16.0)
	modal.size.x = width
	var outer := modal.find_child("ModalScroll", true, false) as Control
	var content := modal.find_child("ModalContent", true, false) as Control
	var height := minf(cap, 480.0)
	if outer != null and content != null:
		var chrome: float = modal.get_combined_minimum_size().y - outer.get_combined_minimum_size().y
		height = minf(cap, chrome + content.get_combined_minimum_size().y + 2.0)
	modal.size = Vector2(width, height)
	modal.position = Vector2(floorf((bounds.x - width) / 2.0), floorf((bounds.y - height) / 2.0))
