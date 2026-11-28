extends RefCounted
## 望安・風停後的修繕小日的操作面板。規則在 wangan_repair_day.gd，這裡只讀兩份快照：
##   "own_wangan_repair_day"（自己的手帳、搬運狀態）與 "wangan_repair_day_public"（公開進度與場地格，無人名）。
## 動作一律送 "wangan_repair_day"，`at` 為該站點在公開快照裡的格子，extra：
##   "sign"、"rope_take:<i>"、"rope_set"、"rope_drop"、"vane"、"snack"、"watch"。
## open(app, site, from_calendar)：site ∈ sign/vane/shed/rope0..2/journal。
## 成功與否只看伺服器答覆；本機只做即時的招牌扶正／風向標轉動預覽。減少動態（app.view.reduced_motion）時
## 預覽直接到位、陣風橫幅與手帳重播都是靜態（重播改成 2×2 靜態格）。
## 美術（wangan_repair_day_art.gd）一律執行時 load，缺檔就用程式畫的簡單替代。
const Rules = preload("res://scripts/wangan_repair_day.gd")
const ART_PATH := "res://scripts/wangan_repair_day_art.gd"
const STORY_PATH := "res://scripts/wangan_repair_story.gd"
const ACTION := Rules.ACTION
const KEY := Rules.VIEW_KEY
const PUBLIC_KEY := Rules.PUBLIC_KEY
const LAYOUT := "wangan_repair_day"
const SITE_META := "rp_site"
const BACK_META := "rp_back"
const CALENDAR_META := "rp_calendar"
const RESULT_META := "rp_result"
const CODA_META := "rp_coda_shown"
const PENDING := "rp_pending"          # 掛在 app 上：HUD 的「放下繩具」沒有面板也要能等答覆
const PAYLOAD := "rp_payload"
const GUST_SEEN_META := "rp_gust_seen"
const CODA_SEEN_META := "rp_coda_seen"
const PENDING_TIMEOUT := 8.0
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"
const NO_VIEW := "修繕小日的資訊要回到望安家園才看得到。"
const NOTE := "原創的小故事：沒有真實地點或紀錄的宣稱，也不發物品或鈴幣，只留一頁手帳與招牌的顏色。"
const LOCKED_TEXT := "參與、旁觀或吃過點心的修繕小日，手帳就會多一頁；現在還沒有。"
const STORY_SECONDS := 1.6
const STORY_FRAMES := 4
const GUST_SECONDS := 5.0
const GUST_BANNER_TEXT := "港邊強風・風停見藍旗"
const CODA_BANNER_TEXT := "辛苦了・新招牌留在南巷"
const CODA_SECONDS := 9.0
const TILT_DEGREES := -24.0
const SETTLE_SECONDS := 0.6
const CRANK_SECONDS := 1.0
const INK := Color("5a3a22")
const GOOD := Color("3e664b")
const BAD := Color("9c4b32")
const KINDS := ["sign", "rope", "vane", "shed", "journal"]
const HUD_INDICATOR := "RepairCarryIndicator"
const HUD_TRACKER := "RepairTracker"

# ------------------------------------------------------------------ canvases --

## 招牌：傾斜 -> 扶正的本機預覽；權威顏色來自快照。
class SignView extends Control:
	var tilted := false
	var color_id := "faded"
	var since := -1.0       # < 0：沒有動畫在跑
	var snap := false
	var manual := false
	var preview := false    # 按下「扶正招牌」之後、伺服器答覆之前

	func _init() -> void:
		name = "RepairSignView"
		custom_minimum_size = Vector2(0, 116)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		clip_contents = true
		set_process(false)

	func view_zoom() -> float:
		return 2.0

	func set_state(is_tilted: bool, color: String, reduced: bool) -> void:
		snap = reduced
		color_id = color
		if tilted and not is_tilted and not preview and since < 0.0:
			since = 0.0        # 權威快照剛翻成「已扶正」：安定動畫
		tilted = is_tilted
		set_process(since >= 0.0 and not snap and not manual)
		queue_redraw()

	func begin_preview() -> void:
		preview = true
		since = 0.0
		set_process(not snap and not manual)
		queue_redraw()

	func end_preview() -> void:
		preview = false
		queue_redraw()

	func angle() -> float:
		var shown_tilted := tilted and not preview
		if shown_tilted:
			return TILT_DEGREES
		if snap or since < 0.0 or since >= SETTLE_SECONDS:
			return 0.0
		var t := clampf(since / SETTLE_SECONDS, 0.0, 1.0)
		var inv := 1.0 - t
		return TILT_DEGREES * inv * inv * inv

	func _process(delta: float) -> void:
		advance(delta)

	func advance(dt: float) -> void:
		if since >= 0.0:
			since += dt
			if since >= SETTLE_SECONDS:
				set_process(false)
		queue_redraw()

	func _draw() -> void:
		if size.x < 8.0:
			return
		var foot := Vector2(floorf(size.x / 2.0), size.y - 6.0)
		draw_rect(Rect2(0, size.y - 8.0, size.x, 8), Color("e8cfa2"))
		var a: Variant = load(ART_PATH) if ResourceLoader.exists(ART_PATH) else null
		if a != null and a.has_method("draw_sign"):
			a.call("draw_sign", self, foot / 2.0, color_id, angle())
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			return
		var col: Color = Rules.COLOR_VALUES.get(color_id, Rules.COLOR_VALUES.faded)
		draw_set_transform(foot, deg_to_rad(angle()), Vector2.ONE)
		draw_rect(Rect2(-3, -80, 6, 80), Color("7a5636"))
		draw_rect(Rect2(-30, -92, 60, 34), col)
		draw_rect(Rect2(-30, -92, 60, 34), Color("4a3426"), false, 2.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## 風向標：慢慢轉；按下「轉動」後本機快轉約 1 秒。
class VaneView extends Control:
	var t := 0.0
	var crank_left := 0.0
	var snap := false
	var manual := false

	func _init() -> void:
		name = "RepairVaneView"
		custom_minimum_size = Vector2(0, 104)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		clip_contents = true
		set_process(false)

	func set_reduced(reduced: bool) -> void:
		snap = reduced
		set_process(not snap and not manual)
		queue_redraw()

	func crank() -> void:
		crank_left = CRANK_SECONDS
		set_process(not snap and not manual)
		queue_redraw()

	func frame_index() -> int:
		if snap:
			return 0
		return int(floorf(t * 6.0)) % 4

	func _process(delta: float) -> void:
		advance(delta)

	func advance(dt: float) -> void:
		if snap:
			t = 0.0
		else:
			t += dt * (4.0 if crank_left > 0.0 else 0.6)
		crank_left = maxf(0.0, crank_left - dt)
		queue_redraw()

	func _draw() -> void:
		if size.x < 8.0:
			return
		var a: Variant = load(ART_PATH) if ResourceLoader.exists(ART_PATH) else null
		var cx := floorf(size.x / 2.0)
		if a != null and a.has_method("vane_frame"):
			var tex: Variant = a.call("vane_frame", frame_index())
			if tex is Texture2D:
				var w := float(tex.get_width()) * 2.0
				var h := float(tex.get_height()) * 2.0
				draw_texture_rect(tex, Rect2(cx - w / 2.0, size.y - h, w, h), false)
				return
		draw_rect(Rect2(cx - 2, size.y - 70, 4, 70), Color("6e7c8c"))
		var ang := float(frame_index()) * PI * 0.5
		var tip := Vector2(cx, size.y - 70) + Vector2(cos(ang), sin(ang)) * 26.0
		draw_line(Vector2(cx, size.y - 70), tip, Rules.PENNANT_COLOR, 4.0)

## 手帳重播：4 格依序；減少動態時改成 2×2 靜態格。
class StoryView extends Control:
	signal ticked
	var t := 0.0
	var playing := false
	var snap := false
	var manual := false

	func _init() -> void:
		name = "RepairStoryReplay"
		custom_minimum_size = Vector2(0, 170)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		clip_contents = true
		set_process(false)

	func frame_index() -> int:
		if snap:
			return STORY_FRAMES - 1
		return clampi(int(floorf(t / STORY_SECONDS)), 0, STORY_FRAMES - 1)

	func play() -> void:
		t = 0.0
		playing = not snap
		set_process(playing and not manual)
		ticked.emit()
		queue_redraw()

	func skip() -> void:
		t = STORY_SECONDS * float(STORY_FRAMES)
		playing = false
		set_process(false)
		ticked.emit()
		queue_redraw()

	func _process(delta: float) -> void:
		advance(delta)

	func advance(dt: float) -> void:
		if not playing:
			return
		t += dt
		if t >= STORY_SECONDS * float(STORY_FRAMES):
			t = STORY_SECONDS * float(STORY_FRAMES)
			playing = false
			set_process(false)
		ticked.emit()
		queue_redraw()

	func _frame_tex(i: int) -> Texture2D:
		var a: Variant = load(ART_PATH) if ResourceLoader.exists(ART_PATH) else null
		if a != null and a.has_method("story_frame"):
			var tex: Variant = a.call("story_frame", i)
			if tex is Texture2D:
				return tex
		return null

	func _paint(i: int, rect: Rect2) -> void:
		var tex := _frame_tex(i)
		if tex != null:
			draw_texture_rect(tex, rect, false)
		else:
			var tones := [Color("c9d6dc"), Color("7d8c99"), Color("a9d3df"), Color("e8d6a2")]
			draw_rect(rect, tones[i % 4])
		draw_rect(rect, Color("5a3a22"), false, 2.0)

	func _draw() -> void:
		if size.x < 8.0:
			return
		if snap:
			var cw := 144.0
			var ch := 81.0
			var gx := floorf((size.x - (cw * 2.0 + 8.0)) / 2.0)
			for i in STORY_FRAMES:
				_paint(i, Rect2(gx + float(i % 2) * (cw + 8.0), 2.0 + float(i / 2) * (ch + 6.0), cw, ch))
		else:
			var w := 288.0
			var h := 162.0
			_paint(frame_index(), Rect2(floorf((size.x - w) / 2.0), 3.0, w, h))

# ------------------------------------------------------------ pure helpers --

static func title() -> String:
	return Rules.TITLE

static func _dict(v: Variant) -> Dictionary:
	return v if v is Dictionary else {}

static func _arr(v: Variant) -> Array:
	return v if v is Array else []

static func public_of(s: Dictionary) -> Dictionary:
	return _dict(s.get(PUBLIC_KEY, {}))

static func own_of(s: Dictionary) -> Dictionary:
	return _dict(s.get(KEY, {}))

static func phase_of(s: Dictionary) -> String:
	return str(public_of(s).get("phase", own_of(s).get("phase", "")))

static func carrying_of(s: Dictionary) -> int:
	return int(own_of(s).get("carrying", -1))

static func in_home(s: Dictionary) -> bool:
	return str(s.get("region_id", "home")) == Rules.REGION

static func kind_of(site: String) -> String:
	if site.begins_with("rope"):
		return "rope"
	return site if site in KINDS else "shed"

## 正規化站點 id：rope0..2 保留，其餘落到 KINDS。
static func site_id(raw: String) -> String:
	if raw in Rules.SITE_IDS or raw == "journal":
		return raw
	return "shed"

static func extra_for(verb: String, arg: int = -1) -> String:
	match verb:
		"rope_take": return "rope_take:%d" % arg
		"sign", "rope_set", "rope_drop", "vane", "snack", "watch": return verb
	return ""

## 公開快照裡的站點格；缺少時 NONE。
static func site_cell_or_none(s: Dictionary, site: String) -> Vector2i:
	var raw: Variant = _dict(public_of(s).get("sites", {})).get(site, null)
	if raw is Array and (raw as Array).size() >= 2:
		return Vector2i(int((raw as Array)[0]), int((raw as Array)[1]))
	if raw is Vector2i:
		return raw
	return Rules.NONE

static func site_cell(s: Dictionary, site: String) -> Vector2i:
	var cell := site_cell_or_none(s, site)
	if cell != Rules.NONE:
		return cell
	return Rules.SITE_FALLBACK.get(site, Rules.NONE)

## 互動點（家園、完成野餐、有公開快照）：招牌/風向標/棚永遠在；繩具只在還躺在地上時。
static func points(s: Dictionary) -> Dictionary:
	var out := {}
	if not in_home(s) or not bool(s.get("picnic", false)):
		return out
	var pub := public_of(s)
	if pub.is_empty():
		return out
	var ropes := _arr(pub.get("ropes", []))
	for site: String in Rules.SITE_IDS:
		var cell := site_cell_or_none(s, site)
		if cell == Rules.NONE:
			continue
		if site.begins_with("rope"):
			var i := int(site.substr(4))
			if i >= ropes.size() or str(ropes[i]) != "ground":
				continue
		out[Rules.POINT_PREFIX + site] = Vector2(cell) + Vector2(0.5, 0.5)
	return out

static func summer_day(pub: Dictionary) -> int:
	return maxi(1, int(pub.get("open_doy", 24)) - 13)

static func stowed_count(pub: Dictionary) -> int:
	var n := 0
	for r in _arr(pub.get("ropes", [])):
		if str(r) == "stowed":
			n += 1
	return n

static func works_left(pub: Dictionary) -> int:
	var left := 3
	if bool(_dict(pub.get("sign", {})).get("done", false)):
		left -= 1
	if stowed_count(pub) >= Rules.ROPE_COUNT:
		left -= 1
	if bool(_dict(pub.get("vane", {})).get("done", false)):
		left -= 1
	return left

static func phase_line(pub: Dictionary) -> String:
	var phase := str(pub.get("phase", ""))
	match phase:
		"gust":
			var line: String = Rules.TEXT.gust
			if bool(pub.get("announced", false)) and str(pub.get("open_label", "")) != "":
				line += "\n開工日：%s 09:00" % str(pub.get("open_label"))
			return line
		"waiting": return Rules.TEXT.waiting % summer_day(pub)
		"upcoming": return Rules.TEXT.upcoming
		"open": return Rules.TEXT.open
		"closing": return Rules.TEXT.closing
		"closed": return Rules.TEXT.closed
	return NO_VIEW

## 為什麼現在不能動手（phase 層級）；空字串 = 可以。
static func phase_reason(pub: Dictionary, allow_closing: bool = false) -> String:
	var phase := str(pub.get("phase", ""))
	if phase == "open" or (allow_closing and phase == "closing"):
		return ""
	match phase:
		"gust", "waiting", "upcoming", "closing", "closed":
			return phase_line(pub)
	return Rules.TEXT.not_open

## 這個動作現在為什麼按不了；空字串 = 可按（距離由伺服器判斷）。
static func reason(s: Dictionary, verb: String, arg: int = -1) -> String:
	var pub := public_of(s)
	var own := own_of(s)
	if pub.is_empty():
		return NO_VIEW
	var carrying := int(own.get("carrying", -1))
	var text := ""
	match verb:
		"sign":
			text = phase_reason(pub)
			if text == "" and bool(_dict(pub.get("sign", {})).get("done", false)):
				text = Rules.TEXT.sign_done
		"rope_take":
			text = phase_reason(pub)
			if text == "":
				if carrying >= 0:
					text = Rules.TEXT.carrying
				else:
					var ropes := _arr(pub.get("ropes", []))
					if arg < 0 or arg >= ropes.size() or str(ropes[arg]) != "ground":
						text = Rules.TEXT.rope_gone
		"rope_set":
			text = phase_reason(pub)
			if text == "" and carrying < 0:
				text = Rules.TEXT.no_rope
		"rope_drop":
			if carrying < 0:
				text = Rules.TEXT.no_rope
		"vane":
			text = phase_reason(pub)
		"watch":
			text = phase_reason(pub, true)
		"snack":
			text = phase_reason(pub, true)
			if text == "":
				if works_left(pub) > 0:
					text = Rules.TEXT.snack_wait % works_left(pub)
				elif int(pub.get("minute", 0)) < int(pub.get("snack_minute", Rules.SNACK_MINUTE)):
					text = Rules.TEXT.snack_early
	return text

static func tracker_text(pub: Dictionary, own: Dictionary = {}) -> String:
	var snack := "✗"
	if bool(_dict(own.get("this_year", {})).get("snack", false)):
		snack = "✓"
	elif bool(pub.get("snack", false)):
		snack = "可以吃"
	return "招牌 %s　繩具 %d/3　風向標 %s　點心 %s" % [
		"✓" if bool(_dict(pub.get("sign", {})).get("done", false)) else "✗", stowed_count(pub),
		"✓" if bool(_dict(pub.get("vane", {})).get("done", false)) else "✗", snack]

static func snack_lines(year: int) -> Array:
	return Rules.SNACK_LINES[posmod(year - 1, Rules.SNACK_LINES.size())]

static func color_name(id: String) -> String:
	return str(Rules.COLOR_NAMES.get(id, id))

## 手帳每年一行描述（無人名）。
static func journal_line(e: Dictionary) -> String:
	var worked := bool(e.get("sign", false)) or int(e.get("ropes", 0)) > 0 or bool(e.get("vane", false))
	var role := "修繕"
	if not worked:
		role = "旁觀" if bool(e.get("watch", false)) else "點心"
	var bits := PackedStringArray()
	if bool(e.get("sign", false)):
		bits.append("扶正招牌")
	if int(e.get("ropes", 0)) > 0:
		bits.append("搬繩具 %d 捆" % int(e.get("ropes", 0)))
	if bool(e.get("vane", false)):
		bits.append("試轉風向標")
	if bool(e.get("watch", false)) and worked:
		bits.append("棚下看大家")
	if bool(e.get("snack", false)):
		bits.append("吃了點心")
	var tail := "（%s）" % "・".join(bits) if not bits.is_empty() else ""
	return "遊戲年 %d　%s%s　招牌：%s" % [int(e.get("year", 1)), role, tail, color_name(str(e.get("color", "faded")))]

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta(SITE_META)

static func _site(app) -> String:
	return str(app.modal.get_meta(SITE_META, "shed")) if is_open(app) else "shed"

static func static_mode(app) -> bool:
	return bool(app.view.reduced_motion)

static func _node(app, id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_instance_valid(app.modal) else null

static func _text(app, id: String, value: String) -> void:
	var l := _node(app, id) as Label
	if l != null:
		l.text = value
		l.visible = value != ""

static func _vis(app, id: String, visible: bool, disabled: bool = false) -> void:
	var b := _node(app, id) as Control
	if b == null:
		return
	b.visible = visible
	if b is Button:
		(b as Button).disabled = disabled

static func open(app, site: String = "shed", from_calendar: bool = false) -> void:
	var sid := site_id(site)
	var kind := kind_of(sid)
	var back := ""
	if is_open(app) and kind == "journal":
		back = _site(app) if _site(app) != "journal" else str(app.modal.get_meta(BACK_META, "shed"))
	var body: VBoxContainer = app._open_modal(title(), false, true)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.hide()
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(SITE_META, sid)
	app.modal.set_meta(BACK_META, back)
	app.modal.set_meta(CALENDAR_META, from_calendar)
	body.add_theme_constant_override("separation", 5)
	if kind != "journal":
		_label(app, body, "RepairStatus", 16, false)
		_label(app, body, "RepairTrackerLine", 15, true)
		_label(app, body, "RepairReason", 14, true)
	match kind:
		"sign":
			var sv := SignView.new()
			body.add_child(sv)
			var row := _flow(body, "RepairSignActions")
			_button(app, row, "RepairSignButton", "扶正招牌", _press.bind(app, "sign", -1))
		"rope":
			_label(app, body, "RepairRopeInfo", 15, true)
			var row2 := _flow(body, "RepairRopeActions")
			_button(app, row2, "RepairRopeTake", "撿起繩具", _press.bind(app, "rope_take", int(sid.substr(4))))
			_button(app, row2, "RepairRopeDrop", "放下繩具", _press.bind(app, "rope_drop", -1))
		"vane":
			var vv := VaneView.new()
			body.add_child(vv)
			_label(app, body, "RepairVaneSpins", 15, true)
			var row3 := _flow(body, "RepairVaneActions")
			_button(app, row3, "RepairVaneCrank", "轉動風向標", _press.bind(app, "vane", -1))
		"shed":
			_label(app, body, "RepairShedInfo", 15, true)
			_label(app, body, "RepairSnackLine", 15, true)
			var row4 := _flow(body, "RepairShedActions")
			_button(app, row4, "RepairRopeSet", "把繩具掛上架", _press.bind(app, "rope_set", -1))
			_button(app, row4, "RepairRopeDrop", "放下繩具", _press.bind(app, "rope_drop", -1))
			_button(app, row4, "RepairSnack", "吃點心", _press.bind(app, "snack", -1))
			_button(app, row4, "RepairWatch", "在棚下看大家修", _press.bind(app, "watch", -1))
		"journal":
			_build_journal(app, body)
	if kind != "journal":
		_label(app, body, "RepairResult", 16, false)
		var links := _flow(body, "RepairLinks")
		_button(app, links, "RepairJournalButton", "我的修繕手帳", _open_journal.bind(app))
		_label(app, body, "RepairNote", 12, true)
	else:
		_label(app, body, "RepairResult", 16, false)
	app.modal.set_meta(RESULT_META, "")
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.bind(app, true).call_deferred()

static func _build_journal(app, body: VBoxContainer) -> void:
	var panel := VBoxContainer.new()
	panel.name = "RepairJournalPanel"
	panel.add_theme_constant_override("separation", 5)
	body.add_child(panel)
	_label(app, panel, "RepairJournalStatus", 16, false)
	var rows := VBoxContainer.new()
	rows.name = "RepairJournalRows"
	rows.add_theme_constant_override("separation", 2)
	panel.add_child(rows)
	var story := StoryView.new()
	story.ticked.connect(_on_story_tick.bind(app))
	panel.add_child(story)
	_label(app, panel, "RepairStoryCaption", 15, true)
	var acts := _flow(panel, "RepairStoryActions")
	_button(app, acts, "RepairStorySkip", "跳到結尾", _story_skip.bind(app))
	_button(app, acts, "RepairStoryReplayAgain", "再看一次", _story_again.bind(app))
	_button(app, acts, "RepairStoryPanel", "大圖重播", _story_panel.bind(app))
	_button(app, acts, "RepairCodaButton", "尾聲", _toggle_coda.bind(app))
	_label(app, panel, "RepairCoda", 15, true)
	var nav := _flow(body, "RepairLinks")
	_button(app, nav, "RepairJournalBack", "回到修繕現場", _back.bind(app))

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
	b.custom_minimum_size = Vector2(0, 36)
	b.add_theme_font_size_override("font_size", 16)
	b.expand_icon = false
	parent.add_child(b)
	return b

static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(600.0, bounds.x - 24.0)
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

# ------------------------------------------------------------------ sound ---

static func cue_for(event: String) -> String:
	var named := str(Rules.CUES.get(event, ""))
	if named != "":
		return named
	return "action" if event in ["rope_take", "rope_drop", "watch", "snack_again"] else ""

static func _play(app, cue: String) -> void:
	if not is_instance_valid(app) or app.sound == null or cue == "":
		return
	app.sound.play_cue(cue)

# ------------------------------------------------------------------ actions --

static func _press(app, verb: String, arg: int) -> void:
	_submit(app, extra_for(verb, arg), _target_site(app, verb, arg))

## 送出時的 `at`：站點格。rope_take 用該捆繩具的格，其餘用目前面板站點；HUD 放下繩具用繩具棚。
static func _target_site(app, verb: String, arg: int) -> String:
	if verb == "rope_take":
		return "rope%d" % arg
	if verb in ["rope_set", "snack", "watch", "rope_drop"]:
		return "shed"
	var here := _site(app) if is_open(app) else "shed"
	return here if here in Rules.SITE_IDS else "shed"

static func _submit(app, extra: String, site: String) -> void:
	if extra == "" or app.has_meta(PENDING):
		return
	var s: Dictionary = app.session.snapshot
	var verb := extra.get_slice(":", 0)
	var arg := int(extra.get_slice(":", 1)) if extra.contains(":") else -1
	if verb != "rope_drop" and reason(s, verb, arg) != "":
		refresh_open(app)
		return
	var sequence: int = app.session.counter + 1
	app.set_meta(PENDING, sequence)
	app.set_meta(PAYLOAD, extra)
	_result(app, "", true)
	if verb == "sign" and is_open(app):
		var sv := _node(app, "RepairSignView") as SignView
		if sv != null:
			sv.snap = static_mode(app)
			sv.begin_preview()
	if verb == "vane" and is_open(app):
		var vv := _node(app, "RepairVaneView") as VaneView
		if vv != null:
			vv.set_reduced(static_mode(app))
			vv.crank()
	if int(app.session.perform(ACTION, site_cell(s, site), extra)) == 0:
		_clear_pending(app, sequence)
	else:
		app.get_tree().create_timer(PENDING_TIMEOUT).timeout.connect(_expire.bind(app, sequence))
	refresh_open(app)

static func _result(app, text: String, ok: bool) -> void:
	if not is_open(app):
		return
	app.modal.set_meta(RESULT_META, text)
	var l := _node(app, "RepairResult") as Label
	if l != null:
		l.text = text
		l.visible = text != ""
		l.add_theme_color_override("font_color", GOOD if ok else BAD)

static func _clear_pending(app, sequence: int) -> void:
	if is_instance_valid(app) and int(app.get_meta(PENDING, 0)) == sequence:
		app.remove_meta(PENDING)
		app.remove_meta(PAYLOAD)

static func _expire(app, sequence: int) -> void:
	if not is_instance_valid(app) or int(app.get_meta(PENDING, 0)) != sequence:
		return
	_clear_pending(app, sequence)
	_result(app, DEFAULT_FAIL, false)
	_end_previews(app)
	refresh_open(app)

static func _end_previews(app) -> void:
	if not is_open(app):
		return
	var sv := _node(app, "RepairSignView") as SignView
	if sv != null:
		sv.end_preview()

## 伺服器通知只帶 {ok, message}（可能帶 event）：事件由送出的動作與成功與否推得。
static func event_for(payload: String, ok: bool, message: String, result: Dictionary) -> String:
	var given := str(result.get("event", ""))
	if given != "":
		return given
	var verb := payload.get_slice(":", 0)
	if verb == "snack" and ok and message.contains("吃過"):
		return "snack_again"
	return verb if ok else ""

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != ACTION or int(app.get_meta(PENDING, 0)) != sequence:
		return
	var payload := str(app.get_meta(PAYLOAD, ""))
	_clear_pending(app, sequence)
	var ok := bool(result.get("ok", false))
	var message := str(result.get("message", "" if ok else DEFAULT_FAIL))
	_result(app, message, ok)
	var event := event_for(payload, ok, message, result)
	if ok:
		_play(app, cue_for(event))
	_end_previews(app)
	refresh_open(app)

static func _open_journal(app) -> void:
	open(app, "journal", bool(app.modal.get_meta(CALENDAR_META, false)) if is_open(app) else false)

static func _back(app) -> void:
	if not is_open(app):
		return
	var back := str(app.modal.get_meta(BACK_META, ""))
	open(app, back if back != "" else "shed")

static func _story_skip(app) -> void:
	var sv := _node(app, "RepairStoryReplay") as StoryView
	if sv != null:
		sv.skip()

static func _story_again(app) -> void:
	var sv := _node(app, "RepairStoryReplay") as StoryView
	if sv != null:
		sv.snap = static_mode(app)
		sv.play()

static func _toggle_coda(app) -> void:
	if not is_open(app):
		return
	app.modal.set_meta(CODA_META, not bool(app.modal.get_meta(CODA_META, false)))
	refresh(app)

static func _story_panel(app) -> void:
	if not ResourceLoader.exists(STORY_PATH):
		return
	var story: Variant = load(STORY_PATH)
	if story != null and story.has_method("open"):
		story.call("open", app, _reopen_journal.bind(app))

static func _reopen_journal(app) -> void:
	open(app, "journal")

static func _on_story_tick(app) -> void:
	_update_story_caption(app)

# ------------------------------------------------------------------ updates --

static func _update_story_caption(app) -> void:
	var sv := _node(app, "RepairStoryReplay") as StoryView
	var cap := _node(app, "RepairStoryCaption") as Label
	if sv == null or cap == null:
		return
	if sv.snap:
		cap.text = "\n".join(PackedStringArray(Rules.STORY_CAPTIONS))
	else:
		cap.text = "%d／%d　%s" % [sv.frame_index() + 1, STORY_FRAMES, str(Rules.STORY_CAPTIONS[sv.frame_index()])]
	cap.visible = sv.visible
	_vis(app, "RepairStorySkip", true, not sv.visible or sv.snap or not sv.playing)

static func refresh_open(app) -> void:
	if not is_instance_valid(app):
		return
	if is_open(app):
		refresh(app)
	update_hud(app)
	check_gust(app)
	check_coda(app)

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var pub := public_of(s)
	var own := own_of(s)
	var site := _site(app)
	var kind := kind_of(site)
	var pending: bool = app.has_meta(PENDING)
	var res := _node(app, "RepairResult") as Label
	if res != null:
		res.text = str(app.modal.get_meta(RESULT_META, ""))
		res.visible = res.text != ""
	var have_view := not pub.is_empty()
	var line := phase_line(pub) if have_view else NO_VIEW
	var phase := str(pub.get("phase", ""))
	var working := phase in ["open", "closing"]
	if kind != "journal":
		var name_line := "%s　%s" % [str(Rules.SITE_LABELS.get(site, "")), line] if Rules.SITE_LABELS.has(site) else line
		_text(app, "RepairStatus", name_line)
		_text(app, "RepairTrackerLine", tracker_text(pub, own) if working else "")
		_text(app, "RepairNote", NOTE)
	var carrying := int(own.get("carrying", -1))
	var reasons: Array = []
	match kind:
		"sign":
			var sv := _node(app, "RepairSignView") as SignView
			var sign := _dict(pub.get("sign", {}))
			if sv != null:
				if not pending:
					sv.end_preview()
				sv.set_state(bool(sign.get("tilted", false)), str(sign.get("color", Rules.COLOR_FADED)), static_mode(app))
			var why := reason(s, "sign")
			_vis(app, "RepairSignButton", true, pending or why != "")
			reasons.append(why)
		"rope":
			var i := int(site.substr(4))
			var ropes := _arr(pub.get("ropes", []))
			var st := str(ropes[i]) if i < ropes.size() else "none"
			var info := {"ground": "散落的繩具：撿起後搬回繩具棚。", "carried": "這捆繩具有人正搬著。", "stowed": "這捆繩具已經收進繩具棚了。"}
			_text(app, "RepairRopeInfo", str(info.get(st, "")))
			var take_why := reason(s, "rope_take", i)
			_vis(app, "RepairRopeTake", true, pending or take_why != "")
			_vis(app, "RepairRopeDrop", carrying >= 0, pending)
			reasons.append(take_why)
		"vane":
			var vv := _node(app, "RepairVaneView") as VaneView
			if vv != null:
				vv.set_reduced(static_mode(app))
			var vane := _dict(pub.get("vane", {}))
			_text(app, "RepairVaneSpins", "風向標：%s　今年已轉 %d 次" % ["試轉過了" if bool(vane.get("done", false)) else "還沒試轉", int(vane.get("spins", 0))] if have_view else "")
			var vane_why := reason(s, "vane")
			_vis(app, "RepairVaneCrank", true, pending or vane_why != "")
			reasons.append(vane_why)
		"shed":
			var set_why := reason(s, "rope_set")
			var snack_why := reason(s, "snack")
			var watch_why := reason(s, "watch")
			var this_year := _dict(own.get("this_year", {}))
			var snacked := bool(this_year.get("snack", false))
			_text(app, "RepairShedInfo", ("繩具架 %d/3 捆　今年來幫忙的鄰居 %d 位　吃過點心 %d 人" % [stowed_count(pub), int(pub.get("helpers", 0)), int(pub.get("snack_count", 0))]) if have_view else "")
			var yr := int(pub.get("year", 1))
			_text(app, "RepairSnackLine", "\n".join(PackedStringArray(snack_lines(yr))) if (snacked or bool(pub.get("snack", false))) and have_view and works_left(pub) == 0 else "")
			_vis(app, "RepairRopeSet", true, pending or set_why != "")
			_vis(app, "RepairRopeDrop", carrying >= 0, pending)
			_vis(app, "RepairSnack", true, pending or snack_why != "")
			_vis(app, "RepairWatch", true, pending or watch_why != "")
			reasons.append(set_why)
			reasons.append(Rules.TEXT.snack_done if snacked else snack_why)
			reasons.append(watch_why)
		"journal":
			_refresh_journal(app, s, own)
	if kind != "journal":
		var seen := PackedStringArray()
		for r in reasons:
			var why_text := str(r)
			if why_text != "" and why_text != line and not seen.has(why_text):
				seen.append(why_text)
		_text(app, "RepairReason", "
".join(seen))
		_vis(app, "RepairJournalButton", true, pending)
	app._layout_preview.call_deferred()
	_focus(app)

static func _refresh_journal(app, s: Dictionary, own: Dictionary) -> void:
	var unlocked := bool(own.get("unlocked", false))
	var entries := _arr(own.get("journal", []))
	var rows := _node(app, "RepairJournalRows")
	var story := _node(app, "RepairStoryReplay") as StoryView
	_text(app, "RepairJournalStatus", ("我的修繕手帳：已有 %d 頁。" % entries.size()) if unlocked else LOCKED_TEXT)
	if rows != null:
		for c in rows.get_children():
			rows.remove_child(c)
			c.queue_free()
		if unlocked:
			var shown := 0
			for raw in entries:
				if shown >= 3:
					break
				var e := _dict(raw)
				var row := HBoxContainer.new()
				row.name = "RepairJournalRow%d" % shown
				row.add_theme_constant_override("separation", 8)
				var sw := ColorRect.new()
				sw.name = "RepairJournalSwatch%d" % shown
				sw.custom_minimum_size = Vector2(20, 20)
				sw.color = Rules.COLOR_VALUES.get(str(e.get("color", "faded")), Rules.COLOR_VALUES.faded)
				row.add_child(sw)
				var l: Label = app.label(journal_line(e), 15)
				l.name = "RepairJournalLine%d" % shown
				l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				l.add_theme_color_override("font_color", INK)
				row.add_child(l)
				rows.add_child(row)
				shown += 1
			if entries.size() > shown:
				var more: Label = app.label("還有 %d 年的紀錄。" % (entries.size() - shown), 14)
				more.name = "RepairJournalMore"
				more.add_theme_color_override("font_color", INK)
				rows.add_child(more)
	if story != null:
		var was_visible := story.visible
		story.visible = unlocked
		story.snap = static_mode(app)
		if unlocked and (not was_visible or story.snap != story.has_meta("rp_snap") or not story.has_meta("rp_started")):
			story.set_meta("rp_started", true)
			story.set_meta("rp_snap", story.snap)
			story.play()
		_update_story_caption(app)
		if not unlocked:
			_text(app, "RepairStoryCaption", "")
	_vis(app, "RepairStorySkip", true, not unlocked or story == null or story.snap or not story.playing)
	_vis(app, "RepairStoryReplayAgain", true, not unlocked)
	_vis(app, "RepairStoryPanel", true, not unlocked or not ResourceLoader.exists(STORY_PATH))
	_vis(app, "RepairCodaButton", true, not unlocked)
	_text(app, "RepairCoda", Rules.CODA if unlocked and bool(app.modal.get_meta(CODA_META, false)) else "")
	_vis(app, "RepairJournalBack", true, false)

static func _focus(app, force: bool = false) -> void:
	if not is_open(app):
		return
	if not force:
		var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
		if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
			return
	for b in app.modal.find_children("Repair*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return
	for b in app.modal.find_children("*", "Button", true, false):
		var close := b as Button
		if close.text.begins_with("關閉") and close.is_visible_in_tree() and not close.disabled and close.focus_mode == Control.FOCUS_ALL:
			close.grab_focus()
			return

# ---------------------------------------------------------------------- HUD --

static func _hud(app) -> Node:
	return app.hud if ("hud" in app and is_instance_valid(app.hud)) else app

static func _banner_box() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color("efdfb9")
	box.border_color = Color("8a5a36")
	box.set_border_width_all(3)
	box.content_margin_left = 14
	box.content_margin_right = 14
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	return box

static func _parent_width(parent: Node) -> float:
	return (parent as Control).size.x if parent is Control and (parent as Control).size.x > 100.0 else 1024.0

static func update_hud(app) -> void:
	if not is_instance_valid(app) or app.session == null:
		return
	var parent := _hud(app)
	var s: Dictionary = app.session.snapshot
	var pub := public_of(s)
	var own := own_of(s)
	var here := in_home(s) and not pub.is_empty()
	var carrying := int(own.get("carrying", -1)) if here else -1
	var phase := str(pub.get("phase", ""))
	var width := _parent_width(parent)
	var tracker := parent.get_node_or_null(HUD_TRACKER) as Label
	var show_tracker := here and phase in ["open", "closing"]
	if show_tracker and tracker == null:
		tracker = app.label("", 15)
		tracker.name = HUD_TRACKER
		tracker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tracker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tracker.autowrap_mode = TextServer.AUTOWRAP_OFF
		tracker.add_theme_stylebox_override("normal", _banner_box())
		tracker.add_theme_color_override("font_color", INK)
		parent.add_child(tracker)
	if tracker != null:
		tracker.visible = show_tracker
		if show_tracker:
			tracker.text = tracker_text(pub, own)
			var tw := minf(width - 24.0, 520.0)
			tracker.size = Vector2(tw, 36)
			tracker.position = Vector2(floorf((width - tw) / 2.0), 64.0)
	var box := parent.get_node_or_null(HUD_INDICATOR) as PanelContainer
	if carrying >= 0 and box == null:
		box = PanelContainer.new()
		box.name = HUD_INDICATOR
		box.add_theme_stylebox_override("panel", _banner_box())
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		box.add_child(hb)
		var icon := TextureRect.new()
		icon.name = "RepairCarryIcon"
		icon.custom_minimum_size = Vector2(32, 24)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.texture = _carry_icon()
		hb.add_child(icon)
		var l: Label = app.label("搬著繩具 → 繩具棚", 16)
		l.name = "RepairCarryText"
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.add_theme_color_override("font_color", INK)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(l)
		var drop: Button = app.button("放下繩具", _drop_from_hud.bind(app))
		drop.name = "RepairRopeDrop"
		drop.focus_mode = Control.FOCUS_ALL
		drop.custom_minimum_size = Vector2(0, 34)
		hb.add_child(drop)
		parent.add_child(box)
	if box != null:
		box.visible = carrying >= 0
		if carrying >= 0:
			var bw := minf(width - 24.0, 380.0)
			box.size = Vector2(bw, 46)
			box.position = Vector2(floorf((width - bw) / 2.0), 104.0)
			var db := box.find_child("RepairRopeDrop", true, false) as Button
			if db != null:
				db.disabled = app.has_meta(PENDING)

static func _carry_icon() -> Texture2D:
	var a: Variant = load(ART_PATH) if ResourceLoader.exists(ART_PATH) else null
	if a != null and a.has_method("rope_carry_texture"):
		var tex: Variant = a.call("rope_carry_texture")
		if tex is Texture2D:
			return tex
	var img := Image.create(16, 12, false, Image.FORMAT_RGBA8)
	img.fill(Color("d8bd86"))
	return ImageTexture.create_from_image(img)

static func _drop_from_hud(app) -> void:
	_submit(app, extra_for("rope_drop"), "shed")

## 每個強風日每個客戶端只出現一次的橫幅（家園、有公開快照時）。
static func check_gust(app) -> void:
	if not is_instance_valid(app) or app.session == null:
		return
	var s: Dictionary = app.session.snapshot
	var pub := public_of(s)
	if pub.is_empty() or not in_home(s) or str(pub.get("phase", "")) != "gust":
		_hide_banner(app, "RepairGustBanner")
		return
	var day_key := "%d:%d" % [int(pub.get("year", 1)), int(pub.get("wind_day", 0))]
	if str(app.get_meta(GUST_SEEN_META, "")) == day_key:
		return
	app.set_meta(GUST_SEEN_META, day_key)
	show_banner(app, "RepairGustBanner", GUST_BANNER_TEXT, GUST_SECONDS, 112.0)

static func show_banner(app, node_name: String, text: String, seconds: float, top: float) -> void:
	var parent := _hud(app)
	var banner := parent.get_node_or_null(node_name) as Label
	if banner == null:
		banner = app.label(text, 18)
		banner.name = node_name
		banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		banner.autowrap_mode = TextServer.AUTOWRAP_OFF
		banner.add_theme_stylebox_override("normal", _banner_box())
		banner.add_theme_color_override("font_color", INK)
		parent.add_child(banner)
	banner.text = text
	var width := _parent_width(parent)
	var bw := minf(width - 24.0, 560.0)
	banner.size = Vector2(maxf(bw, 240.0), 48)
	banner.position = Vector2(floorf((width - banner.size.x) / 2.0), top)
	banner.visible = true
	banner.modulate = Color(1, 1, 1, 1)
	if not static_mode(app) and banner.is_inside_tree():
		banner.modulate = Color(1, 1, 1, 0)
		var tween := banner.create_tween()
		tween.tween_property(banner, "modulate:a", 1.0, 0.35)
	if app.is_inside_tree():
		app.get_tree().create_timer(seconds).timeout.connect(_hide_banner.bind(app, node_name))

static func _hide_banner(app, node_name: String) -> void:
	if not is_instance_valid(app):
		return
	var banner := _hud(app).get_node_or_null(node_name) as Control
	if banner != null:
		banner.visible = false

## 尾聲：自己吃過點心之後；或階段轉為 closing/closed 而今年手帳已有一頁。每年一次。
static func check_coda(app) -> void:
	if not is_instance_valid(app) or app.session == null:
		return
	var s: Dictionary = app.session.snapshot
	var pub := public_of(s)
	if pub.is_empty() or not in_home(s):
		return
	var own := own_of(s)
	var year := int(pub.get("year", 1))
	var seen: Variant = app.get_meta(CODA_SEEN_META, 0)
	if int(seen) == year:
		return
	var this_year := _dict(own.get("this_year", {}))
	var phase := str(pub.get("phase", ""))
	var after_snack := bool(this_year.get("snack", false))
	var after_close := phase in ["closing", "closed"] and not this_year.is_empty()
	if not (after_snack or after_close):
		return
	app.set_meta(CODA_SEEN_META, year)
	show_banner(app, "RepairCoda", CODA_BANNER_TEXT, CODA_SECONDS, 112.0)
