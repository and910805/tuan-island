extends RefCounted
## 秋「望安風鈴交換日」事件頁。規則與進度在 World／session（wangan_chime_fair.gd），這裡只讀
## 快照 "wangan_chime_fair_view"，並對 World.WANGAN_CHIME_CELL 送 "wangan_chime_fair" 動作：
##   "exchange:<guest>:<style>"  交換風鈴　　"show"  聽風鈴　　"photo:<guest>"  拍照留念
## 一頁、很少字：小桌畫面（三只風鈴）→ 一行提示 → 一行居民話 → 交換小卡 → 目前能按的按鈕。
## 結構只建一次（客人／款式列表有變才重建），refresh() 依快照改可見性與文字。
## 風鈴搖擺動畫（約 3.6 秒）只在「show」成功後播放，可略過；縮減動態時直接顯示靜態畫面。
## 小卡來自快照的私人紀念（memento），重開、重播時都看得到。
const World = preload("res://scripts/world.gd")
const Portraits = preload("res://scripts/life_ui_theme.gd")
const Fair = preload("res://scripts/wangan_chime_fair.gd")

const LAYOUT := "wangan_chime_fair"
const SCENE := "WanganChimeFairScene"
const TITLE := "望安風鈴交換日"
const PENDANT := preload("res://assets/life-art/festival-scenes/wangan-chime.png")
const HARBOR := preload("res://assets/ui-life/wangan-arrival-harbor.png")
const INK := Color("303e32")
const GOOD := Color("3e664b")
const DURATION := 3.6
const PENDING_TIMEOUT := 8.0
const PRACTICE_CUES := {"shell":"shell_chime", "wave":"water_chime", "star":"ceramic_chime"}

const GUEST_INFO := {
	"aru": {"name": "阿榆", "tone": Color("d9a066"), "lines": [
		"阿榆　「我的風鈴聲音低低的，掛在門口就好。」",
		"阿榆　「去年換的那只，我還掛在船頭。」"]},
	"milu": {"name": "米露", "tone": Color("e8c35a"), "lines": [
		"米露　「這只我畫進本子了，等風來再對聲音。」",
		"米露　「今年的聲音，比去年亮一點。」"]},
	"xiaoli": {"name": "小栗", "tone": Color("c9704f"), "lines": [
		"小栗　「換來換去，家裡就都是朋友的聲音。」",
		"小栗　「這次換你先挑，我慢慢聽。」"]},
	"achao": {"name": "阿潮", "tone": Color("5c8fa8"), "lines": [
		"阿潮　「退潮的時候聽，最清楚。」",
		"阿潮　「風向變了，聲音也跟著變。」"]},
	"bobo": {"name": "波波", "tone": Color("8a9a6a"), "lines": [
		"波波　「叮——這個我喜歡。」",
		"波波　「再搖一下，再一下就好。」"]},
}
const STYLE_INFO := {
	"shell": {"name": "貝殼", "shape": "shell", "tone": Color("f0d9c0")},
	"wave": {"name": "海浪", "shape": "tube", "tone": Color("8fc6c9")},
	"star": {"name": "星砂", "shape": "bell", "tone": Color("d4a94a")},
	"knot": {"name": "麻繩結", "shape": "shell", "tone": Color("b6885a")},
	"grain": {"name": "木紋", "shape": "tube", "tone": Color("b27b56")},
	"ceramic": {"name": "陶片", "shape": "bell", "tone": Color("c98a5a")},
	"glass": {"name": "玻璃", "shape": "tube", "tone": Color("8fc6c9")},
	"driftwood": {"name": "漂流木", "shape": "tube", "tone": Color("a98458")},
	"bamboo": {"name": "竹片", "shape": "tube", "tone": Color("9bb464")},
	"brass": {"name": "銅片", "shape": "bell", "tone": Color("d4a94a")},
}
const FALLBACK_STYLES := ["shell", "ceramic", "glass"]
const SHAPES := ["shell", "bell", "tube"]
const TONES := [Color("f0d9c0"), Color("c98a5a"), Color("8fc6c9"), Color("d4a94a"), Color("9bb464")]

static var _swatches: Dictionary = {}

# ------------------------------------------------------------ pure helpers --

static func view(s: Dictionary) -> Dictionary:
	var v: Variant = s.get(Fair.VIEW_KEY, {})
	return v if v is Dictionary else {}

static func phase_active(ph: String) -> bool:
	return ph in ["open","replay"]

## Whether the view says the fair is on (parent may use it for a map route or link).
static func available(s: Dictionary) -> bool:
	return phase_active(str(view(s).get("phase", "")))

static func guest_ids(v: Dictionary) -> Array:
	return v.get("guests", Fair.guests_for(int(v.get("year",1))))

static func style_ids(v: Dictionary) -> Array:
	return v.get("styles", Fair.STYLES)

static func guest_name(id: String) -> String:
	return str(Fair.GUEST_NAMES.get(id,id))

static func guest_line(id: String, year: int) -> String:
	var info: Dictionary = GUEST_INFO.get(id, {})
	var pool: Array = info.get("lines", [])
	if pool.is_empty():
		return "%s　「風來了，就聽得見。」" % guest_name(id)
	return str(pool[(maxi(year, 1) + 1) % pool.size()])

static func style_info(id: String) -> Dictionary:
	if STYLE_INFO.has(id):
		return STYLE_INFO[id]
	var h := absi(id.hash())
	return {"name": id, "shape": SHAPES[h % SHAPES.size()], "tone": TONES[h % TONES.size()]}

static func style_name(id: String) -> String:
	return str(World.WANGAN_CHIME_FAIR.STYLE_NAMES.get(id,id))

static func _swatch(style: String) -> Texture2D:
	if _swatches.has(style):
		return _swatches[style]
	var info := style_info(style)
	var tone: Color = info.tone
	var dark := tone.darkened(0.3)
	var image := Image.create(20, 20, false, Image.FORMAT_RGBA8)
	var cord := Color("6b5a52")
	match str(info.shape):
		"shell":
			for y in 20:
				for x in 20:
					var d := Vector2(x - 9.5, y - 15.0).length()
					if y <= 15 and d <= 9.0:
						image.set_pixel(x, y, dark if (x + y) % 5 == 0 or d > 7.5 else tone)
			image.fill_rect(Rect2i(9, 0, 2, 7), cord)
		"bell":
			for y in range(5, 15):
				var half := 3 + (y - 5)
				for x in range(10 - half, 10 + half):
					if x >= 0 and x < 20:
						image.set_pixel(x, y, dark if x == 10 - half or y == 14 else tone)
			image.fill_rect(Rect2i(9, 0, 2, 5), cord)
			image.fill_rect(Rect2i(9, 15, 2, 4), dark)
		_:
			image.fill_rect(Rect2i(2, 1, 16, 2), cord)
			for i in 3:
				var hgt: int = [9, 14, 11][i]
				image.fill_rect(Rect2i(3 + i * 6, 3, 1, 2), cord)
				image.fill_rect(Rect2i(2 + i * 6, 5, 3, hgt), tone)
				image.fill_rect(Rect2i(2 + i * 6, 5, 1, hgt), dark)
	var texture := ImageTexture.create_from_image(image)
	_swatches[style] = texture
	return texture

static func album_photo(v: Dictionary, offset: int) -> Dictionary:
	var photos: Array = v.get("collage", [])
	return photos[photos.size()-1-clampi(offset,0,photos.size()-1)] if not photos.is_empty() else {}

static func _turn_photo(app, delta: int) -> void:
	var offset := int(app.modal.get_meta("chime_album_offset",0))
	app.modal.set_meta("chime_album_offset",offset+delta)
	app.modal.set_meta("chime_album_viewing",true)
	refresh(app)

static func receipt_text(m: Dictionary, photo: Dictionary) -> String:
	var lines: Array[String] = []
	if not m.is_empty():
		lines.append("初次交換・第 %d 年秋\n和%s交換了%s風鈴。" % [int(m.year), guest_name(str(m.guest)), style_name(str(m.style))])
	if not photo.is_empty():
		lines.append("棧橋合照・第 %d 年秋・%s" % [int(photo.year), guest_name(str(photo.guest))])
	return "\n".join(lines)

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout", "") == LAYOUT

static func open(app) -> void:
	var body: VBoxContainer = app._open_modal(TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	body.add_theme_constant_override("separation", 8)
	var scene := Scene.new()
	scene.name = SCENE
	scene.reduced_motion = bool(app.view.reduced_motion)
	if app.view.character_art:
		var player:Dictionary=app.session.snapshot.get("players",{}).get(app.session.own_id,{})
		scene.player_art=app.view.character_art.workwear_preview(bool(player.get("blue_outfit",false)))
	scene.finished.connect(refresh_open.bind(app))
	body.add_child(scene)
	var status: Label = app.label("", 20)
	status.name = "WanganChimeFairStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_color_override("font_color", INK)
	body.add_child(status)
	var words: Label = app.label("", 17)
	words.name = "WanganChimeFairWords"
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_theme_color_override("font_color", INK)
	body.add_child(words)
	_row(body, "WanganChimeFairGuests")
	_row(body, "WanganChimeFairStyles")
	var acts := _row(body, "WanganChimeFairActions")
	_button(app, acts, "WanganChimeFairExchange", "交換風鈴", "exchange")
	_button(app, acts, "WanganChimeFairShow", "聽棧橋風鈴", "show")
	_button(app, acts, "WanganChimeFairPhoto", "拍照留念", "photo")
	var replay: Button = app.button("再看一次", _replay.bind(app))
	replay.name = "WanganChimeFairReplay"
	replay.focus_mode = Control.FOCUS_ALL
	replay.add_theme_font_size_override("font_size", 17)
	acts.add_child(replay)
	var skip: Button = app.button("略過動畫", _skip.bind(app))
	skip.name = "WanganChimeFairSkip"
	skip.focus_mode = Control.FOCUS_ALL
	skip.add_theme_font_size_override("font_size", 17)
	acts.add_child(skip)
	var practice: Button = app.button("試敲風鈴", _practice_page.bind(app,true))
	practice.name = "WanganChimeFairPractice"
	acts.add_child(practice)
	var notes := _row(body, "WanganChimeFairNotes")
	for id: String in Fair.FREE_STYLES:
		var note: Button = app.button(style_name(id), _ring_note.bind(app,id))
		note.name = "WanganChimeFairNote_" + id
		note.icon = _swatch(id)
		notes.add_child(note)
	var back: Button = app.button("回交換桌", _practice_page.bind(app,false))
	back.name = "WanganChimeFairPracticeBack"
	notes.add_child(back)
	var card := PanelContainer.new()
	card.name = "WanganChimeFairCard"
	var card_text: Label = app.label("", 17)
	card_text.name = "WanganChimeFairReceipt"
	card_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_text.add_theme_color_override("font_color", INK)
	card.add_child(card_text)
	body.add_child(card)
	var album := _row(body, "WanganChimeFairAlbum")
	var older:Button=app.button("上一張", _turn_photo.bind(app,1))
	older.name="WanganChimeFairOlder"
	album.add_child(older)
	var newer:Button=app.button("下一張", _turn_photo.bind(app,-1))
	newer.name="WanganChimeFairNewer"
	album.add_child(newer)
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.call_deferred(app)

static func _row(parent: Node, id: String) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.name = id
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 6)
	parent.add_child(row)
	return row

static func _button(app, parent: Node, id: String, caption: String, extra: String) -> Button:
	var b: Button = app.button(caption, _send.bind(app, extra))
	b.name = id
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", 17)
	parent.add_child(b)
	return b

## main._layout_preview: centred, as tall as its content, fits 1024×640 at 125%.
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(700.0, bounds.x - 24.0)
	var cap := bounds.y - 16.0
	var height := minf(cap, 560.0)
	modal.size.x = width
	var outer := modal.find_child("ModalScroll", true, false) as Control
	var content := modal.find_child("ModalContent", true, false) as Control
	if outer != null and content != null:
		var chrome: float = modal.get_combined_minimum_size().y - outer.get_combined_minimum_size().y
		height = minf(cap, chrome + content.get_combined_minimum_size().y + 2.0)
	modal.size = Vector2(width, height)
	modal.position = Vector2(floorf((bounds.x - width) / 2.0), floorf((bounds.y - height) / 2.0))

## Guest / style choice buttons depend on the view's id lists; rebuild only when those change.
static func _build_choices(app, guests: Array, styles: Array) -> void:
	var signature := ",".join(PackedStringArray(guests)) + "|" + ",".join(PackedStringArray(styles))
	if str(app.modal.get_meta("chime_ids", "")) == signature:
		return
	app.modal.set_meta("chime_ids", signature)
	for row_id in ["WanganChimeFairGuests", "WanganChimeFairStyles"]:
		var row := _node(app, row_id)
		for c in row.get_children():
			row.remove_child(c)
			c.queue_free()
	var guest_row := _node(app, "WanganChimeFairGuests")
	for id: String in guests:
		var g: Button = app.button(guest_name(id), _choose.bind(app, "guest", id))
		g.name = "WanganChimeFairGuest_" + id
		g.focus_mode = Control.FOCUS_ALL
		g.add_theme_font_size_override("font_size", 17)
		g.icon = Portraits.icon(id)
		g.add_theme_constant_override("icon_max_width", 28)
		g.tooltip_text = "和%s交換" % guest_name(id)
		guest_row.add_child(g)
	var style_row := _node(app, "WanganChimeFairStyles")
	for id: String in styles:
		var b: Button = app.button(style_name(id) + "風鈴", _choose.bind(app, "style", id))
		b.name = "WanganChimeFairStyle_" + id
		b.focus_mode = Control.FOCUS_ALL
		b.add_theme_font_size_override("font_size", 17)
		b.icon = _swatch(id)
		b.add_theme_constant_override("icon_max_width", 20)
		b.tooltip_text = "拿出%s風鈴" % style_name(id)
		style_row.add_child(b)

# ------------------------------------------------------------------ actions --

static func _near(s: Dictionary, viewer: String) -> bool:
	var player: Dictionary = s.get("players", {}).get(viewer, {})
	if player.is_empty() or s.get("region_id", "home") != "home":
		return false
	var at := Vector2(float(player.get("x", -999)), float(player.get("y", -999)))
	return at.distance_to(Vector2(World.WANGAN_CHIME_CELL) + Vector2(0.5, 0.5)) <= World.WANGAN_CHIME_REACH

static func _choose(app, kind: String, id: String) -> void:
	if not is_open(app):
		return
	var meta := "chime_" + kind
	app.modal.set_meta(meta, "" if str(app.modal.get_meta(meta, "")) == id else id)
	if kind=="guest":app.modal.set_meta("chime_album_viewing",false)
	refresh(app)

## One remote request at a time per page; `extra` is "exchange" (built from the choice), "show" or "photo".
static func _send(app, extra: String) -> void:
	if not is_open(app) or app.modal.has_meta("chime_pending"):
		return
	var snapshot:Dictionary=app.session.snapshot
	if not _near(snapshot,app.session.own_id):return
	var v := view(snapshot)
	if extra == "exchange":
		if not v.get("can_exchange",false):return
		var guest := str(app.modal.get_meta("chime_guest", ""))
		var style := str(app.modal.get_meta("chime_style", ""))
		if guest.is_empty() or style.is_empty():
			return
		extra = "exchange:%s:%s" % [guest, style]
	elif extra == "photo":
		if not v.get("photo",false):return
		var guest := str(app.modal.get_meta("chime_guest", ""))
		if guest.is_empty():guest=str(v.get("exchange",{}).get("guest",""))
		if guest.is_empty():guest=str(guest_ids(v).front())
		extra = "photo:%s" % guest
	elif extra=="show" and (not v.get("can_show",false) or v.get("shown",false)):
		return
	var sequence: int = app.session.counter + 1
	app.modal.set_meta("chime_pending", sequence)
	app.modal.set_meta("chime_payload", extra)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = ""
	if int(app.session.perform(Fair.ACTION, World.WANGAN_CHIME_CELL, extra)) == 0:
		_clear_pending(app, sequence)  # session shutting down: nothing was sent
	else:
		app.get_tree().create_timer(PENDING_TIMEOUT).timeout.connect(_expire.bind(app, sequence))
	refresh(app)

static func _clear_pending(app, sequence: int) -> void:
	if is_open(app) and int(app.modal.get_meta("chime_pending", 0)) == sequence:
		app.modal.remove_meta("chime_pending")
		app.modal.remove_meta("chime_payload")

## Lost link: the main session never answers, so release the page instead of leaving it stuck.
static func _expire(app, sequence: int) -> void:
	if not is_instance_valid(app) or not is_open(app) or int(app.modal.get_meta("chime_pending", 0)) != sequence:
		return
	_clear_pending(app, sequence)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = "這一步沒有完成，請再試一次。"
	refresh(app)

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != Fair.ACTION or not is_open(app) or int(app.modal.get_meta("chime_pending", 0)) != sequence:
		return
	var payload := str(app.modal.get_meta("chime_payload", ""))
	_clear_pending(app, sequence)
	var ok := bool(result.get("ok", false))
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = str(result.get("message", "" if ok else "這一步沒有完成，請再試一次。"))
	if ok:
		var verb := payload.get_slice(":", 0)
		if verb == "exchange":
			if app.sound:
				app.sound.play_cue("reward")
		elif verb == "photo":
			app.modal.set_meta("chime_album_offset",0)
			app.modal.set_meta("chime_album_viewing",true)
			if app.sound:
				app.sound.play_cue("reward")
		elif verb == "show":
			if app.sound:
				app.sound.play_cue("shell_chime")
			_play(app)
	refresh(app)

static func _scene(app) -> Scene:
	return _node(app, SCENE) as Scene

static func _play(app) -> void:
	var scene := _scene(app)
	if scene != null:
		scene.reduced_motion = bool(app.view.reduced_motion)
		scene.start()

static func _replay(app) -> void:  # Local only: never sends a request.
	if is_open(app) and not app.modal.has_meta("chime_pending"):
		if app.sound:app.sound.play_cue("shell_chime")
		_play(app)
		refresh(app)

static func _skip(app) -> void:
	var scene := _scene(app) if is_open(app) else null
	if scene != null:
		scene.stop()  # emits finished → refresh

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

static func _practice_page(app, enabled: bool) -> void:
	if not is_open(app):
		return
	app.modal.set_meta("chime_practice",enabled)
	_scene(app).clear_note()
	refresh(app)
	app._layout_preview.call_deferred()

static func _ring_note(app, id: String) -> void:
	var notes := _node(app,"WanganChimeFairNotes")
	if notes == null or not notes.is_visible_in_tree():
		return
	_scene(app).ring_note(Fair.FREE_STYLES.find(id))
	app.sound.play_cue(PRACTICE_CUES[id],true)
	refresh(app)

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var v := view(s)
	var ph := str(v.get("phase", ""))
	var year := int(v.get("year", 1))
	var active := phase_active(ph)
	var near := _near(s, app.session.own_id)
	var guests := guest_ids(v)
	var styles := style_ids(v)
	_build_choices(app, guests, styles)
	var pending: bool = app.modal.has_meta("chime_pending")
	var scene := _scene(app)
	var playing := scene != null and scene.playing
	var practice_available := ph == "open" and near and not playing and not pending
	var practicing := practice_available and bool(app.modal.get_meta("chime_practice",false))
	if not practice_available and app.modal.has_meta("chime_practice"):
		app.modal.remove_meta("chime_practice")
		scene.clear_note()
	var card: Dictionary = v.get("memento",{})
	var exchange: Dictionary = v.get("exchange",{})
	var photo_count:int=v.get("collage",[]).size()
	var photo_offset:=clampi(int(app.modal.get_meta("chime_album_offset",0)),0,maxi(photo_count-1,0))
	var photo := album_photo(v,photo_offset)
	var has_card := not card.is_empty()
	var sel_guest := str(app.modal.get_meta("chime_guest", ""))
	var sel_style := str(app.modal.get_meta("chime_style", ""))
	if not guests.has(sel_guest):
		sel_guest = ""
		app.modal.set_meta("chime_guest", "")
	if not styles.has(sel_style):
		sel_style = ""
		app.modal.set_meta("chime_style", "")
	var can_show := bool(v.get("can_show", false))
	var photo_open := bool(v.get("photo", false))
	var shown_before := bool(v.get("shown", false)) or not photo.is_empty()
	var can_exchange := bool(v.get("can_exchange", false))

	var status := ""
	var color := INK
	var talker := str(exchange.get("guest",sel_guest))
	if practicing:
		status = "敲一敲，聽聽三只風鈴。" if scene.note_index < 0 else "♪  " + style_name(Fair.FREE_STYLES[scene.note_index]) + "響了。"
	elif near and photo_open and not playing:
		status = "風鈴掛好了，想和誰拍照？"
		color = GOOD
	elif not active:
		status = "小栗請你秋 12 日來棧橋。早上九點開攤。" if ph=="invite" else "秋 12 日在望安棧橋交換風鈴。"
	elif not near:
		status = "走到望安棧橋旁的風鈴交換桌。"
	elif playing:
		status = "風鈴在海風裡輕輕響。"
		color = GOOD
	elif can_show:
		status = "棧橋的風鈴掛好了。想聽就過來坐一會兒。"
		color = GOOD
	elif not exchange.is_empty():
		status = "交換小卡已收好。傍晚六點一起聽風鈴。"
		color = GOOD
	elif not sel_guest.is_empty() and not sel_style.is_empty():
		status = "就這一組：和%s換%s風鈴。" % [guest_name(sel_guest), style_name(sel_style)]
	else:
		status = "挑一位朋友、一種風鈴，換一只回家。"
	var status_label := _node(app, "WanganChimeFairStatus") as Label
	status_label.text = status
	status_label.add_theme_color_override("font_color", color)
	var words := guest_line(talker, year) if not talker.is_empty() and (active or has_card) else ""
	var words_label := _node(app, "WanganChimeFairWords") as Label
	words_label.text = words
	words_label.visible = not practicing and not words.is_empty()

	var choosing := not practicing and active and near and can_exchange and not playing
	_show(app, "WanganChimeFairGuests", choosing or (not practicing and near and photo_open and not playing), false)
	_show(app, "WanganChimeFairStyles", choosing, false)
	for id: String in guests:
		var g := _node(app, "WanganChimeFairGuest_" + id) as Button
		if g != null:
			g.text = ("✓ " if id == sel_guest else "") + guest_name(id)
			g.set_pressed_no_signal(false)
			g.disabled = pending
	for id: String in styles:
		var b := _node(app, "WanganChimeFairStyle_" + id) as Button
		if b != null:
			var material: String = World.WANGAN_CHIME_FAIR.MATERIALS.get(id,"")
			var caption := "" if material.is_empty() else " · "+str(World.NAMES.get(material,material))+"×1"
			b.text = ("✓ " if id == sel_style else "") + style_name(id) + caption
			b.disabled = pending
	_show(app, "WanganChimeFairExchange", choosing, pending or sel_guest.is_empty() or sel_style.is_empty())
	_show(app, "WanganChimeFairShow", not practicing and active and near and can_show and not bool(v.get("shown",false)) and not playing, pending)
	_show(app, "WanganChimeFairPhoto", not practicing and near and photo_open and not playing, pending)
	_show(app, "WanganChimeFairReplay", not practicing and shown_before and not playing and not pending, false)
	_show(app, "WanganChimeFairSkip", playing, false)
	_show(app, "WanganChimeFairPractice", practice_available and not practicing, false)
	_show(app, "WanganChimeFairNotes", practicing, false)
	var acts := _node(app, "WanganChimeFairActions")
	acts.visible = false
	for c in acts.get_children():
		acts.visible = acts.visible or (c as Control).visible

	var card_node := _node(app, "WanganChimeFairCard")
	card_node.visible = not practicing and (has_card or not photo.is_empty())
	(_node(app, "WanganChimeFairReceipt") as Label).text = receipt_text(card, photo)
	_show(app,"WanganChimeFairAlbum",not practicing and photo_count>1 and not playing,false)
	_show(app,"WanganChimeFairOlder",true,photo_offset>=photo_count-1)
	_show(app,"WanganChimeFairNewer",true,photo_offset==0)

	if scene != null:
		var order: Array = []
		var first: String = str(card.get("style", "")) if has_card else sel_style
		if not first.is_empty():
			order.append(first)
		for id: String in styles:
			if not order.has(id):
				order.append(id)
		for id: String in FALLBACK_STYLES:
			if order.size() < 3 and not order.has(id):
				order.append(id)
		if practicing:
			order = Fair.FREE_STYLES
		var chimes: Array = []
		for i in 3:
			var info := style_info(str(order[i]))
			chimes.append({"tone": info.tone, "art": PENDANT})
		var who := str(photo.get("guest","")) if bool(app.modal.get_meta("chime_album_viewing",false)) else sel_guest
		if who.is_empty():who=str(photo.get("guest",exchange.get("guest",card.get("guest",""))))
		if practicing:
			who = ""
		scene.present({"chimes": chimes, "guest": who, "portrait": Portraits.icon(who) if not who.is_empty() else null,
			"photo_pose":bool(app.modal.get_meta("chime_album_viewing",not active)) and not photo.is_empty(),
			"rung": shown_before and not practicing, "label": status if practicing else "三只風鈴掛在橫梁上" + ("，正輕輕搖擺" if playing else "")})
	_focus(app)

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
		return
	for b in app.modal.find_children("WanganChimeFair*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return

# -------------------------------------------------------------------- scene --

## 小桌＋橫梁上三只風鈴。純繪製；start() 播 DURATION 秒搖擺，stop()/播完回到靜態。
## 縮減動態：start() 不搖，直接畫「已響過」的靜態畫面。
class Scene extends Control:
	signal finished
	const HEIGHT := 150.0
	const SKY_TOP := Color("e9b98c")
	const SKY_LOW := Color("f6e1b5")
	const WOOD := Color("8a5a36")
	const WOOD_DARK := Color("5e3b25")
	const CLOTH := Color("f1e6c8")

	var reduced_motion := false
	var playing := false
	var chimes: Array = []
	var portrait: Texture2D = null
	var player_art:Texture2D
	var photo_pose:=false
	var rung := false
	var _t := 0.0
	var note_index := -1
	var note_age := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(0, HEIGHT)
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		set_process(false)

	func present(state: Dictionary) -> void:
		chimes = state.get("chimes", [])
		portrait = state.get("portrait") as Texture2D
		photo_pose=bool(state.get("photo_pose",false))
		rung = bool(state.get("rung", false))
		set("accessibility_description", str(state.get("label", "")))
		tooltip_text = str(state.get("label", ""))
		queue_redraw()

	func start() -> void:
		if reduced_motion:
			rung = true
			queue_redraw()
			return
		_t = 0.0
		playing = true
		rung = true
		set_process(true)
		queue_redraw()

	func stop() -> void:
		var was := playing
		playing = false
		set_process(false)
		queue_redraw()
		if was:
			finished.emit()

	func ring_note(index: int) -> void:
		note_index = index
		note_age = 0.8
		if not reduced_motion:
			set_process(true)
		queue_redraw()

	func clear_note() -> void:
		note_index = -1
		note_age = 0.0
		set_process(playing)
		queue_redraw()

	func _process(delta: float) -> void:
		if not playing:
			note_age = maxf(0.0,note_age-delta)
			set_process(note_age > 0.0)
			queue_redraw()
			return
		_t += delta
		if _t >= DURATION:
			stop()
			return
		queue_redraw()

	func _angle(i: int) -> float:
		if not playing:
			return snappedf(note_age * 0.32 * sin((0.8-note_age)*20.0),0.04) if i == note_index and not reduced_motion else 0.0
		var envelope := sin(PI * clampf(_t / DURATION, 0.0, 1.0))
		var raw := 0.30 * envelope * sin(_t * 5.4 + float(i) * 1.7)
		return snappedf(raw, 0.04)  # 像素風：角度分段，不做平滑

	func _draw() -> void:
		var w := size.x
		var horizon := HEIGHT * 0.6
		for band in 10:
			var t := float(band) / 9.0
			draw_rect(Rect2(0, band * horizon / 10.0, w, horizon / 10.0 + 1.0), SKY_TOP.lerp(SKY_LOW, t))
		draw_texture_rect(HARBOR,Rect2(0,horizon,w,HEIGHT-horizon),false,Color("99b6c6"))
		# 橫梁與兩根柱子
		var left := w * 0.14
		var right := w * 0.86
		draw_rect(Rect2(left, 14, 6, HEIGHT - 44), WOOD_DARK)
		draw_rect(Rect2(right - 6, 14, 6, HEIGHT - 44), WOOD_DARK)
		draw_rect(Rect2(left - 6, 10, right - left + 12, 8), WOOD)
		draw_rect(Rect2(left - 6, 16, right - left + 12, 2), WOOD_DARK)
		# 小桌
		draw_rect(Rect2(left - 14, HEIGHT - 34, right - left + 28, 10), WOOD)
		draw_rect(Rect2(left - 14, HEIGHT - 34, right - left + 28, 3), Color("a9754a"))
		draw_rect(Rect2(left, HEIGHT - 24, 8, 24), WOOD_DARK)
		draw_rect(Rect2(right - 8, HEIGHT - 24, 8, 24), WOOD_DARK)
		draw_rect(Rect2(left + 30, HEIGHT - 38, right - left - 60, 5), CLOTH)
		if portrait != null:
			var s := portrait.get_size() * 1.5
			var center:=w-34.0 if photo_pose else w-30.0
			if photo_pose and player_art:
				draw_texture_rect_region(player_art,Rect2(center-77,HEIGHT-58,54,48),Rect2(6,2,36,32))
			draw_texture_rect(portrait, Rect2(Vector2(center-s.x/2, HEIGHT - 10.0 - s.y).round(), s), false)
		for i in mini(chimes.size(), 3):
			var pivot := Vector2(lerpf(left + 70.0, right - 70.0, float(i) / 2.0), 18.0).round()
			_chime(pivot, chimes[i], _angle(i), i)

	func _chime(pivot: Vector2, chime: Dictionary, angle: float, index: int) -> void:
		var tone: Color = chime.get("tone", Color.WHITE)
		var art: Texture2D = chime.get("art") as Texture2D
		draw_set_transform(pivot, angle, Vector2.ONE)
		var sz := art.get_size() * 2.0
		draw_texture_rect(art, Rect2(Vector2(-sz.x * 0.5, 0), sz), false, Color.WHITE.lerp(tone, 0.32))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# 響過的記號：靜態小亮點（縮減動態時也看得到）
		if (rung or index == note_index) and not playing:
			var tick := Color("fff1b8")
			draw_rect(Rect2(pivot + Vector2(18, 44 + (index % 2) * 6), Vector2(3, 3)), tick)
			draw_rect(Rect2(pivot + Vector2(-22, 52 - (index % 2) * 6), Vector2(3, 3)), tick)
