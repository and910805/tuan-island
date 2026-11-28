extends RefCounted
## 苗栗苑裡・灣麗編席日的操作面板。規則在 yuanli_weaving_day.gd（World.YUANLI_DAY），這裡只讀兩份快照：
##   "own_yuanli_weaving_day"（自己的卡片與參與狀態）與 "yuanli_weaving_day_public"（全島共用的備料與織架）。
## 動作一律送 "yuanli_weaving_day"，extra 格式：
##   "sort:<index>:<bin>"　"warp"　"weave:<row>:<over|under>"　"claim"
## open(app, site, from_calendar)：site ∈ guide/sort/stack/loom/rack。
## 節拍提示與掛席動畫純屬視覺：不計時、不送出、不擋操作；減少動態時節拍提示隱藏、掛席直接顯示最後一格。
const Day = preload("res://scripts/yuanli_weaving_day.gd")
const Story = preload("res://scripts/yuanli_rushgrass_story.gd")
const ART_PATH := "res://scripts/yuanli_weaving_art.gd"
const ACTION := Day.ACTION
const KEY := Day.VIEW_KEY
const PUBLIC_KEY := Day.PUBLIC_KEY
const LAYOUT := "yuanli_weaving_day"
const SITES := ["guide", "sort", "stack", "loom", "rack"]
const SITE_META := "yw_site"
const CALENDAR_META := "yw_calendar"
const PENDING := "yw_pending"
const PAYLOAD := "yw_payload"
const MAT_META := "yw_mat"          # idle / playing / ended
const BEAT_META := "yw_beat"
const RESULT_META := "yw_result"
const PENDING_TIMEOUT := 8.0
const MAT_SECONDS := 6.0
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"
const SOURCE_URL := "https://tcmb.culture.tw/zh-tw/detail?id=331976&indexCode=Culture_Place"
const SOURCE_LABEL := "文化部國家文化記憶庫・藺草文化館"
const NOTE := "人物與編席日的規則是《糰糰島》原創；只有藺草的在地背景取材自苑裡，並非重現真實的工藝或活動。"
const INK := Color("5a3a22")
const SITE_NAMES := {"guide": "藺草導覽", "sort": "曬草場分草", "stack": "備料架", "loom": "編席工坊", "rack": "巷口掛席"}
const GOLD := Color("d8a640")
const REED := Color("8a6a34")

# ------------------------------------------------------------ pure helpers --

static func title() -> String:
	return Day.TITLE

static func _dict(v: Variant) -> Dictionary:
	return v if v is Dictionary else {}

static func public_of(s: Dictionary) -> Dictionary:
	return _dict(s.get(PUBLIC_KEY, {}))

static func own_of(s: Dictionary) -> Dictionary:
	return _dict(s.get(KEY, {}))

static func kind_of(site: String) -> String:
	return site if site in SITES else "guide"

static func working(s: Dictionary) -> bool:
	return str(public_of(s).get("phase", "")) in ["open", "replay"]

## 掛席可看：17:00 之後的當天、補做日，以及節日結束之後（晚到的人也能重看）。
static func show_available(s: Dictionary) -> bool:
	var pub := public_of(s)
	if pub.is_empty():
		return false
	return bool(pub.get("show", false)) or str(pub.get("phase", "")) in ["replay", "closed"]

static func extra_for(verb: String, a: Variant = "", b: Variant = "") -> String:
	match verb:
		"sort": return "sort:%d:%s" % [int(a), str(b)]
		"weave": return "weave:%d:%s" % [int(a), str(b)]
		"warp": return "warp"
		"claim": return "claim"
	return ""

static func site_for(extra: String) -> String:
	var verb := extra.get_slice(":", 0)
	return str(Day.VERB_SITES.get(verb, ""))

static func allowed(s: Dictionary, extra: String, site: String) -> bool:
	var pub := public_of(s)
	if pub.is_empty() or extra == "" or site_for(extra) != site or not working(s):
		return false
	var verb := extra.get_slice(":", 0)
	var loom := _dict(pub.get("loom", {}))
	match verb:
		"sort":
			var bundle := _dict(pub.get("bundle", {}))
			return not bundle.is_empty() and int(extra.get_slice(":", 1)) == int(bundle.get("index", -1)) and extra.get_slice(":", 2) in Day.BINS
		"warp":
			return not bool(loom.get("active", false)) and int(pub.get("prepared", 0)) >= 1
		"weave":
			return bool(loom.get("active", false)) and int(extra.get_slice(":", 1)) == int(loom.get("row", -1)) and extra.get_slice(":", 2) in Day.MOVES
		"claim":
			return not bool(own_of(s).get("card_this_year", false))
	return false

static func years_text(own: Dictionary) -> String:
	var years := PackedStringArray()
	for year in _arr(own, "cards"):
		years.append(str(int(year)))
	return "編席日卡　遊戲年 %s" % "、".join(years) if not years.is_empty() else ""

static func _arr(page: Dictionary, key: String) -> Array:
	var v: Variant = page.get(key, [])
	return v if v is Array else []

static func times_text() -> String:
	return "秋 2 日 09:00–20:00（17:00 巷口掛席）\n秋 3 日 09:00–17:00 可補做"

static func steps_text() -> String:
	return "① 曬草場分草　② 織架上架　③ 一列一列編　④ 掛席架領卡"

static func status_text(s: Dictionary, site: String) -> String:
	var pub := public_of(s)
	if pub.is_empty():
		return "編席日的資訊要到苑裡才看得到。"
	var own := own_of(s)
	if not working(s) and not (site == "rack" and show_available(s)):
		return str(pub.get("line", "現在不是編席時間。"))
	match site:
		"guide":
			return str(pub.get("line", ""))
		"sort":
			return "三束一堆。長而勻的進編織籃，短的進填芯籃，斷的回田。"
		"stack":
			return "備料架上有 %d 疊草，最多放 %d 疊。" % [int(pub.get("prepared", 0)), Day.MAX_PREPARED]
		"loom":
			var loom := _dict(pub.get("loom", {}))
			if bool(loom.get("active", false)):
				return "第 %d／%d 列，照著圖樣一列挑起或壓下。" % [int(loom.get("row", 0)) + 1, Day.ROWS]
			return "織架空著。備料架上有草就能上架。"
		"rack":
			if bool(own.get("card_this_year", false)):
				return "今年的編席日卡已經收藏了。"
			if bool(own.get("earned", false)):
				return "杯墊編好了，可以領你的編席日卡。"
			return "空手也能來看掛席；動手編過一列就能領卡。"
	return ""

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta(SITE_META)

static func _site(app) -> String:
	return str(app.modal.get_meta(SITE_META, "guide")) if is_open(app) else "guide"

static func _cell(app) -> Vector2i:
	return Day.SITE_CELLS[_site(app)]

static func _from_calendar(app) -> bool:
	return bool(app.modal.get_meta(CALENDAR_META, false)) if is_open(app) else false

static func mat_state(app) -> String:
	return str(app.modal.get_meta(MAT_META, "idle")) if is_open(app) else "idle"

static func open(app, site: String = "guide", from_calendar: bool = false) -> void:
	site = kind_of(site)
	var body: VBoxContainer = app._open_modal(title(), false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(SITE_META, site)
	app.modal.set_meta(CALENDAR_META, from_calendar)
	app.modal.set_meta(MAT_META, "idle")
	app.modal.set_meta(BEAT_META, false)
	body.add_theme_constant_override("separation", 6)
	_label(app, body, "YuanliStatus", 18, false)
	_label(app, body, "YuanliResult", 16, false)
	match site:
		"guide":
			_label(app, body, "YuanliMasters", 16, false)
			_label(app, body, "YuanliArchive", 14, true)
			if from_calendar:
				_label(app, body, "YuanliTimes", 16, false)
				_label(app, body, "YuanliSteps", 15, true)
			var links := _flow(body, "YuanliLinks")
			_button(app, links, "YuanliShowGuide", "看掛席", _open_show.bind(app))
			_button(app, links, "YuanliStory", "藺草四格小史", _open_story.bind(app, site, from_calendar))
			_button(app, links, "YuanliSource", "資料來源", _open_source)
			_label(app, body, "YuanliNote", 13, true)
		"sort":
			var bundle_row := HBoxContainer.new()
			bundle_row.add_theme_constant_override("separation", 10)
			body.add_child(bundle_row)
			var bundle_picture := TextureRect.new()
			bundle_picture.name = "YuanliBundlePicture"
			bundle_picture.custom_minimum_size = Vector2(48, 48)
			bundle_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			bundle_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			bundle_picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			bundle_row.add_child(bundle_picture)
			var bundle_label := _label(app, bundle_row, "YuanliBundle", 17, false)
			bundle_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bundle_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			var bins := _flow(body, "YuanliBins")
			for i in Day.BINS.size():
				_button(app, bins, "YuanliBin%d" % i, str(Day.BIN_NAMES[Day.BINS[i]]), _send_bin.bind(app, i))
			_label(app, body, "YuanliPrepared", 15, true)
		"stack":
			_label(app, body, "YuanliPrepared", 16, false)
		"loom":
			var pattern := Grid.new()
			pattern.name = "YuanliPattern"
			body.add_child(pattern)
			_label(app, body, "YuanliProgress", 15, true)
			var acts := _flow(body, "YuanliLoomActions")
			_button(app, acts, "YuanliWarp", "上架", _send_warp.bind(app))
			var over := _button(app, acts, "YuanliOver", "挑起 ↑", _send_move.bind(app, "over"))
			var under := _button(app, acts, "YuanliUnder", "壓下 ↓", _send_move.bind(app, "under"))
			for b: Button in [over, under]:
				b.custom_minimum_size = Vector2(150, 52)
				b.add_theme_font_size_override("font_size", 20)
			_button(app, acts, "YuanliBeat", "節拍提示", _toggle_beat.bind(app))
		"rack":
			var mat := Mat.new()
			mat.name = "YuanliMat"
			mat.visible = false
			mat.provider = mat_texture
			mat.finished.connect(_mat_finished.bind(app))
			body.add_child(mat)
			_label(app, body, "YuanliShowLine", 15, true)
			var acts2 := _flow(body, "YuanliRackActions")
			_button(app, acts2, "YuanliClaim", "領編席日卡", _send_claim.bind(app))
			_button(app, acts2, "YuanliShow", "看掛席", _open_show.bind(app))
			_button(app, acts2, "YuanliSkip", "略過", _skip_show.bind(app))
			_button(app, acts2, "YuanliReplay", "重播", _replay_show.bind(app))
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.call_deferred(app)

static func _flow(parent: Node, id: String) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.name = id
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 6)
	parent.add_child(f)
	return f

static func _label(app, parent: Node, id: String, size: int, dim: bool) -> Label:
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
	b.custom_minimum_size = Vector2(0, 32)
	b.add_theme_font_size_override("font_size", 16)
	parent.add_child(b)
	return b

static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(620.0, bounds.x - 24.0)
	var cap := bounds.y - 16.0
	var height := minf(cap, 440.0)
	modal.size.x = width
	var outer := modal.find_child("ModalScroll", true, false) as Control
	var content := modal.find_child("ModalContent", true, false) as Control
	if outer != null and content != null:
		var chrome: float = modal.get_combined_minimum_size().y - outer.get_combined_minimum_size().y
		height = minf(cap, chrome + content.get_combined_minimum_size().y + 2.0)
	modal.size = Vector2(width, height)
	modal.position = Vector2(floorf((bounds.x - width) / 2.0), floorf((bounds.y - height) / 2.0))

# ------------------------------------------------------------------ actions --

static func _bundle_index(app) -> int:
	return int(_dict(public_of(app.session.snapshot).get("bundle", {})).get("index", 0))

static func _send_bin(app, i: int) -> void:
	var bins := _arr(_dict(public_of(app.session.snapshot).get("bundle", {})), "choices")
	if bins.is_empty():
		bins = Day.BINS
	if i < 0 or i >= bins.size():
		return
	_submit(app, extra_for("sort", _bundle_index(app), str(bins[i])))

static func _send_warp(app) -> void:
	_submit(app, "warp")

static func _send_move(app, move: String) -> void:
	var loom := _dict(public_of(app.session.snapshot).get("loom", {}))
	_submit(app, extra_for("weave", int(loom.get("row", 0)), move))

static func _send_claim(app) -> void:
	_submit(app, "claim")

static func _toggle_beat(app) -> void:
	if not is_open(app):
		return
	app.modal.set_meta(BEAT_META, not bool(app.modal.get_meta(BEAT_META, false)))
	refresh(app)

static func _open_source() -> void:
	OS.shell_open(SOURCE_URL)

static func _open_story(app, site: String, from_calendar: bool) -> void:
	Story.open(app, open.bind(app, site, from_calendar))

static func _submit(app, extra: String) -> void:
	if not is_open(app) or app.modal.has_meta(PENDING):
		return
	if not allowed(app.session.snapshot, extra, _site(app)):
		refresh(app)
		return
	var sequence: int = app.session.counter + 1
	app.modal.set_meta(PENDING, sequence)
	app.modal.set_meta(PAYLOAD, extra)
	_result(app, "", true)
	if int(app.session.perform(ACTION, _cell(app), extra)) == 0:
		_clear_pending(app, sequence)
	else:
		app.get_tree().create_timer(PENDING_TIMEOUT).timeout.connect(_expire.bind(app, sequence))
	refresh(app)

static func _result(app, text: String, ok: bool) -> void:
	if not is_open(app):
		return
	app.modal.set_meta(RESULT_META, text)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = text
		app.modal_feedback.add_theme_color_override("font_color", Color("3e664b") if ok else Color("9c4b32"))
	var l := _node(app, "YuanliResult") as Label
	if l != null:
		l.text = text
		l.visible = text != ""
		l.add_theme_color_override("font_color", Color("3e664b") if ok else Color("9c4b32"))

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

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != ACTION or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	var payload := str(app.modal.get_meta(PAYLOAD, ""))
	_clear_pending(app, sequence)
	var ok := bool(result.get("ok", false))
	_result(app, str(result.get("message", "" if ok else DEFAULT_FAIL)), ok)
	if ok and app.sound:
		app.sound.play_cue("reward" if payload == "claim" else "warm_lantern")
	refresh(app)

static func refresh_open(app) -> void:
	if is_open(app):
		refresh(app)

# -------------------------------------------------------------------- show --

static func _open_show(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	if not show_available(s):
		if _site(app) == "guide":
			open(app, "rack", _from_calendar(app))
		_result(app, "巷口掛席從秋 2 日 17:00 開始；補做日與節日後也能再來看。", false)
		return
	if _site(app) != "rack":
		open(app, "rack", false)
	app.modal.set_meta(MAT_META, "ended" if bool(app.view.reduced_motion) else "playing")
	var mat := _node(app, "YuanliMat") as Mat
	if mat != null:
		mat.start(bool(app.view.reduced_motion))
	refresh(app)

static func _skip_show(app) -> void:
	var mat := _node(app, "YuanliMat") as Mat
	if mat != null and mat_state(app) == "playing":
		mat.finish()

static func _replay_show(app) -> void:
	if mat_state(app) == "ended" and not bool(app.view.reduced_motion):
		_open_show(app)

static func _mat_finished(app) -> void:
	if is_open(app) and mat_state(app) == "playing":
		app.modal.set_meta(MAT_META, "ended")
		refresh(app)

# ------------------------------------------------------------------ updates --

static func _node(app, id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_open(app) else null

static func _text(app, id: String, value: String) -> void:
	var l := _node(app, id) as Label
	if l != null:
		l.text = value

static func _vis(app, id: String, visible: bool, disabled: bool = false) -> void:
	var b := _node(app, id) as Control
	if b == null:
		return
	b.visible = visible
	if b is Button:
		(b as Button).disabled = disabled

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var pub := public_of(s)
	var own := own_of(s)
	var site := _site(app)
	var pending: bool = app.modal.has_meta(PENDING)
	var reduced := bool(app.view.reduced_motion)
	var live := working(s)
	_text(app, "YuanliStatus", "%s　%s" % [SITE_NAMES[site], status_text(s, site)] if site != "guide" else status_text(s, site))
	var res := _node(app, "YuanliResult") as Label
	if res != null:
		res.text = str(app.modal.get_meta(RESULT_META, ""))
		res.visible = res.text != ""
	var pattern := _dict(pub.get("pattern", {}))
	match site:
		"guide":
			var masters := PackedStringArray()
			for m in _arr(pub, "masters"):
				masters.append(str(m))
			_text(app, "YuanliMasters", "今年的師傅：%s　圖樣：%s" % ["、".join(masters), str(pattern.get("name", "—"))] if not pub.is_empty() else "")
			var archive := _node(app, "YuanliArchive") as Label
			var years := years_text(own)
			archive.visible = years != ""
			archive.text = years
			_text(app, "YuanliTimes", times_text())
			_text(app, "YuanliSteps", steps_text())
			_text(app, "YuanliNote", NOTE)
			_vis(app, "YuanliShowGuide", show_available(s), pending)
		"sort":
			var bundle := _dict(pub.get("bundle", {}))
			var bins := _arr(bundle, "choices")
			var picture := _node(app, "YuanliBundlePicture") as TextureRect
			var material_art: Variant = art()
			if picture != null:
				picture.visible = not bundle.is_empty()
				picture.texture = material_art.bundle_icon(str(bundle.get("kind", ""))) if material_art != null else null
			if bins.is_empty():
				bins = Day.BINS
			_text(app, "YuanliBundle", "第 %d 束：%s" % [int(bundle.get("index", 0)) + 1, str(bundle.get("kind_text", ""))] if not bundle.is_empty() else "現在沒有需要分的草。")
			for i in Day.BINS.size():
				var b := _node(app, "YuanliBin%d" % i) as Button
				if b == null:
					continue
				b.visible = i < bins.size()
				if i < bins.size():
					b.text = str(Day.BIN_NAMES.get(str(bins[i]), str(bins[i])))
					b.disabled = pending or not allowed(s, extra_for("sort", _bundle_index(app), str(bins[i])), site)
			_text(app, "YuanliPrepared", "備料架：%d／%d 疊" % [int(pub.get("prepared", 0)), Day.MAX_PREPARED])
		"stack":
			_text(app, "YuanliPrepared", "備料架：%d／%d 疊　（到曬草場分好三束成一疊）" % [int(pub.get("prepared", 0)), Day.MAX_PREPARED])
		"loom":
			var loom := _dict(pub.get("loom", {}))
			var active := bool(loom.get("active", false))
			var grid := _node(app, "YuanliPattern") as Grid
			if grid != null:
				grid.reduced_motion = reduced
				grid.swatch = swatch_texture(_arr(pattern, "rows"), 48)
				grid.beat_on = bool(app.modal.get_meta(BEAT_META, false)) and not reduced and active
				grid.present(_arr(pattern, "rows"), int(loom.get("row", 0)) if active else -1, str(pattern.get("name", "")))
			_text(app, "YuanliProgress", "圖樣「%s」　備料 %d 疊　今天已編好 %d 片" % [str(pattern.get("name", "")), int(pub.get("prepared", 0)), int(pub.get("finished", 0))])
			_vis(app, "YuanliWarp", not active, pending or not allowed(s, "warp", site))
			var row := int(loom.get("row", 0))
			_vis(app, "YuanliOver", active, pending or not allowed(s, extra_for("weave", row, "over"), site))
			_vis(app, "YuanliUnder", active, pending or not allowed(s, extra_for("weave", row, "under"), site))
			_vis(app, "YuanliBeat", not reduced and active)
			var beat := _node(app, "YuanliBeat") as Button
			if beat != null:
				beat.text = "節拍提示：%s" % ("開" if app.modal.get_meta(BEAT_META, false) else "關")
		"rack":
			var state := mat_state(app)
			var avail := show_available(s)
			var can_claim := live and not bool(own.get("card_this_year", false))
			_vis(app, "YuanliClaim", can_claim, pending)
			_vis(app, "YuanliShow", avail and state == "idle", pending)
			_vis(app, "YuanliSkip", state == "playing")
			_vis(app, "YuanliReplay", state == "ended" and not reduced)
			var mat := _node(app, "YuanliMat") as Mat
			if mat != null:
				mat.visible = state != "idle"
				mat.pattern_id = str(pattern.get("id", ""))
				mat.reduced_motion = reduced
				mat.queue_redraw()
			var line := _node(app, "YuanliShowLine") as Label
			line.visible = state != "idle"
			line.text = str(pub.get("show_line", ""))
	app._layout_preview.call_deferred()
	_focus(app)

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
		return
	for b in app.modal.find_children("Yuanli*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return

# ----------------------------------------------------------------- art glue --

static func art() -> Variant:
	return load(ART_PATH) if ResourceLoader.exists(ART_PATH) else null

static func as_texture(v: Variant) -> Texture2D:
	if v is Texture2D:
		return v
	if v is Image:
		return ImageTexture.create_from_image(v)
	return null

static func mat_texture(progress: float, pattern_id: String) -> Texture2D:
	var a: Variant = art()
	if a != null and a.has_method("hanging_mat_frame"):
		return as_texture(a.hanging_mat_frame(progress, pattern_id))
	return null

static func swatch_texture(rows: Array, size: int) -> Texture2D:
	var a: Variant = art()
	if a != null and a.has_method("pattern_swatch"):
		return as_texture(a.pattern_swatch(rows, Vector2i(size, size)))
	return null

# ------------------------------------------------------------------ widgets --

## 圖樣格：六列，已編好的列填金色，目前列有外框；節拍提示只是一顆呼吸的小點。
class Grid extends Control:
	const ROW_H := 20.0
	const COLS := 12
	var rows: Array = []
	var current := -1
	var reduced_motion := false
	var beat_on := false
	var swatch: Texture2D = null
	var _t := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(0, ROW_H * 6.0 + 8.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		set_process(false)

	func present(new_rows: Array, new_current: int, label: String) -> void:
		rows = new_rows
		current = new_current
		set("accessibility_description", "圖樣 %s　目前第 %d 列" % [label, new_current + 1])
		set_process(beat_on)
		queue_redraw()

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var side := 56.0 if swatch != null else 0.0
		var cell := (w - 64.0 - side) / float(COLS)
		if swatch != null:
			draw_texture_rect(swatch, Rect2(w - 52.0, 8.0, 48.0, 48.0), false)
		var ink := Color("5a3a22")
		for r in 6:
			var y := 4.0 + r * ROW_H
			var move := str(rows[r]) if r < rows.size() else ""
			var woven := current >= 0 and r < current
			draw_string(ThemeDB.fallback_font, Vector2(2, y + 15), "%d" % (r + 1), HORIZONTAL_ALIGNMENT_LEFT, 20, 14, ink)
			for c in COLS:
				var up := (c + (1 if move == "under" else 0)) % 2 == 0
				var col := Color("e9d49a") if up else Color("b88f48")
				if woven:
					col = GOLD if up else Color("a8761f")
				elif r != current:
					col = col.darkened(0.12)
				draw_rect(Rect2(24.0 + c * cell, y, cell - 1.0, ROW_H - 3.0), col)
			if r == current:
				draw_rect(Rect2(22.0, y - 2.0, cell * COLS + 3.0, ROW_H), Color("3e664b"), false, 2.0)
				if beat_on and not reduced_motion:
					var pulse := 0.5 + 0.5 * sin(_t * TAU)
					draw_circle(Vector2(w - 20.0 - side, y + ROW_H / 2.0 - 1.0), 4.0 + 4.0 * pulse, Color(0.24, 0.4, 0.29, 0.35 + 0.5 * pulse))
				else:
					draw_string(ThemeDB.fallback_font, Vector2(w - 36.0 - side, y + 15), "◀", HORIZONTAL_ALIGNMENT_LEFT, 30, 14, Color("3e664b"))

## 掛席：約六秒的畫面，減少動態或略過時直接顯示最後一格。
class Mat extends Control:
	signal finished
	const FRAMES := 24
	var pattern_id := ""
	var reduced_motion := false
	var playing := false
	var t := 0.0
	var provider := Callable()
	var _cache := {}

	func _init() -> void:
		custom_minimum_size = Vector2(0, 150)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		set_process(false)

	func progress() -> float:
		return clampf(t / MAT_SECONDS, 0.0, 1.0)

	func start(static_final: bool) -> void:
		t = 0.0
		if static_final:
			t = MAT_SECONDS
			playing = false
			set_process(false)
		else:
			playing = true
			set_process(true)
		queue_redraw()

	func finish() -> void:
		t = MAT_SECONDS
		if playing:
			playing = false
			set_process(false)
			finished.emit()
		queue_redraw()

	func _process(delta: float) -> void:
		t += delta
		if t >= MAT_SECONDS:
			finish()
		else:
			queue_redraw()

	func _draw() -> void:
		var p := progress()
		var step := int(round(p * FRAMES))
		var key := "%s:%d" % [pattern_id, step]
		if not _cache.has(key):
			_cache[key] = provider.call(float(step) / float(FRAMES), pattern_id) if provider.is_valid() else null
		var tex: Texture2D = _cache[key]
		var box := Rect2(Vector2.ZERO, size)
		draw_rect(box, Color("2f2a3a"))
		if tex != null:
			var ts := tex.get_size()
			var scale := minf(size.x / ts.x, size.y / ts.y)
			var drawn := ts * scale
			draw_texture_rect(tex, Rect2((size - drawn) / 2.0, drawn), false)
		else:
			# 沒有美術時的樸素替代：一張逐漸織滿的蓆。
			var shown := box.grow(-16.0)
			shown.size.y *= maxf(p, 0.05)
			draw_rect(shown, Color("c9a04e"))
		set("accessibility_description", "巷口掛席：%s" % ("完成" if p >= 1.0 else "展開中"))
