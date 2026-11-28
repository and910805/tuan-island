extends RefCounted
## 彰化鹿港・午時立蛋的操作面板。規則在 lukang_egg_day.gd，這裡只讀兩份快照：
##   "own_lukang_egg_day"（自己的手帳與目前這顆蛋）與 "lukang_egg_day_public"（桌邊與試飲攤的公開計數，無人名）。
## 動作一律送 "lukang_egg_day"，extra："start:<table>:<mode>"、"nudge:<n>"、"settle"、"cancel"、"taste"。
## open(app, site, from_calendar)：site ∈ board/host/gong/west/east/taste。
## 立蛋成功與否只看伺服器答覆；本機只做即時的傾斜預覽（按下立刻轉，之後以快照為準）與倒數顯示。
## 減少動態（app.view.reduced_motion）時蛋直接到位、鑼聲橫幅與啜飲畫面都是靜態。
const Rules = preload("res://scripts/lukang_egg_day.gd")
const Host = preload("res://scripts/lukang_egg_day_host.gd")
const ART_PATH := "res://scripts/lukang_egg_day_art.gd"
const ACTION := Rules.ACTION
const KEY := Rules.VIEW_KEY
const PUBLIC_KEY := Rules.PUBLIC_KEY
const LAYOUT := "lukang_egg_day"
const SITE_META := "lk_site"
const TABLE_META := "lk_table"
const CALENDAR_META := "lk_calendar"
const PENDING := "lk_pending"
const PAYLOAD := "lk_payload"
const PRE_META := "lk_pre"
const RESULT_META := "lk_result"
const LOCAL_META := "lk_local_tilt"
const EXPECT_META := "lk_expect"
const QUEUE_META := "lk_queue"
const HINT_META := "lk_hint"
const TIMEUP_META := "lk_timeup"
const SOURCE_META := "lk_source"
const REM_BASE_META := "lk_rem_base"
const REM_AT_META := "lk_rem_at"
const REM_SEEN_META := "lk_rem_seen"
const CLOCK_META := "lk_clock"            # 測試用：覆寫本機毫秒時鐘
const SIP_META := "lk_sip"
const GONG_SEEN_META := "lk_gong_seen"
const PENDING_TIMEOUT := 8.0
const QUEUE_MAX := 6
const SIP_SECONDS := 1.4
const GONG_SECONDS := 5.0
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"
const NO_VIEW := "午時立蛋的資訊要到鹿港老街才看得到。"
const NOTE := "老街、人物與立蛋桌是《糰糰島》的縮編原創；午時立蛋在這裡只是民俗遊戲，沒有科學或靈驗的主張，也不是真實活動的重現。"
const SCHEDULE := "夏 5 日 10:00–16:00 立蛋桌與試飲　12:00 午時鑼　夏 6 日同時段補章"
const CLOSED_TABLE := "立蛋桌在夏 5 日 10:00–16:00 擺出來，夏 6 日同時段可以練習補章。"
const HINT_TEXT := "把蛋尖轉到桌面綠線的位置，再按「放手」。上方的小三角是蛋要對準的記號；蛋太斜就多推幾下。標準挑戰要剛好對準，慢慢來差一格也算立好。"
const TIMEUP_TEXT := "時間到！蛋先收回籃子。可以再試一次，也可以改用「慢慢來」。"
const INK := Color("5a3a22")
const GOOD := Color("3e664b")
const BAD := Color("9c4b32")
const PHASE_LINES := {
	"upcoming": "老街的立蛋桌在夏 5 日擺出來，夏 4 日會收到邀請。",
	"invite": "老街快到立蛋日了：夏 5 日 10:00 擺桌，12:00 敲午時鑼。",
	"open": "立蛋日！兩張桌子與麵茶試飲攤都開著，12:00 敲午時鑼。",
	"interval": "今天的桌子收起來了，夏 6 日 10:00 還有補章。",
	"makeup": "補章日：桌子與麵茶試飲照常，慢慢來。",
	"closed": "今年的立蛋日結束了，手帳裡還留著你的章。",
}
const FESTIVAL_PHASES := ["open", "makeup"]

# -------------------------------------------------------------- egg canvas ---

class EggView extends Control:
	signal ticked
	var angle := 0.0           # 目前顯示角度（度）
	var goal := 0.0            # 目標角度（度）= tilt * STEP_DEGREES
	var target_deg := 0.0      # 記號角度（度）
	var has_egg := false
	var snap := false          # 減少動態：直接到位
	var manual := false        # 測試：不自動 _process
	var art_egg: Texture2D = null
	var art_table: Texture2D = null

	func _init() -> void:
		name = "LukangEggView"
		custom_minimum_size = Vector2(0, 176)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		clip_contents = true
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		set_process(false)

	func set_goal(g: float, instant: bool = false) -> void:
		goal = g
		if snap or instant:
			angle = g
		set_process(has_egg and not manual)
		queue_redraw()

	func _process(delta: float) -> void:
		advance(delta)

	func advance(dt: float) -> void:
		if snap:
			angle = goal
		elif absf(goal - angle) <= 0.05:
			angle = goal
		else:
			angle = lerpf(angle, goal, 1.0 - exp(-12.0 * dt))
		ticked.emit()
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 8.0 or h < 8.0:
			return
		draw_rect(Rect2(0, 0, w, h), Color("f4e9cf"))
		var table_h := 34.0
		var pivot := Vector2(floorf(w / 2.0), h - table_h + 2.0)
		# 弧形刻度與目標記號
		var radius := 120.0
		for i in range(Rules.TILT_MIN, Rules.TILT_MAX + 1):
			var a := deg_to_rad(float(i) * Rules.STEP_DEGREES)
			var p := pivot + Vector2(sin(a), -cos(a)) * radius
			draw_rect(Rect2(floorf(p.x) - 1.0, floorf(p.y) - 1.0, 3, 3), Color("c4a477"))
		# 中心導引線
		draw_line(Vector2(pivot.x, 10.0), Vector2(pivot.x, pivot.y), Color("3e664b"), 2.0)
		if has_egg:
			var ta := deg_to_rad(target_deg)
			var dir := Vector2(sin(ta), -cos(ta))
			var tip := pivot + dir * (radius - 10.0)
			var base := pivot + dir * (radius + 8.0)
			var side := Vector2(-dir.y, dir.x) * 7.0
			draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), Color("c0392b"))
			draw_polyline(PackedVector2Array([tip, base + side, base - side, tip]), Color("5a1d14"), 1.0)
		# 桌面
		if art_table != null:
			var tw := art_table.get_width() * 1.5
			var th := art_table.get_height() * 1.5
			draw_texture_rect(art_table, Rect2(pivot.x - tw / 2.0, pivot.y - 2.0, tw, th), false)
		else:
			draw_rect(Rect2(0, pivot.y, w, h - pivot.y), Color("8a5a36"))
			draw_rect(Rect2(0, pivot.y, w, 4), Color("b98254"))
			draw_rect(Rect2(0, pivot.y + 4.0, w, 2), Color("5a3a22"))
		# 蛋（繞底部中心旋轉）
		if has_egg:
			draw_set_transform(pivot, deg_to_rad(angle), Vector2.ONE)
			if art_egg != null:
				var ew := art_egg.get_width() * 3.0
				var eh := art_egg.get_height() * 3.0
				draw_texture_rect(art_egg, Rect2(-ew / 2.0, -eh, ew, eh), false)
			else:
				_fallback_egg()
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _fallback_egg() -> void:
		var pts := PackedVector2Array()
		var steps := 28
		for i in steps:
			var t := TAU * float(i) / float(steps)
			var narrow := 0.8 if sin(t) < 0.0 else 1.0   # 上窄下寬
			pts.append(Vector2(cos(t) * 30.0 * narrow, -48.0 + sin(t) * 48.0))
		draw_colored_polygon(pts, Color("f6ecd6"))
		var outline := pts.duplicate()
		outline.append(pts[0])
		draw_polyline(outline, Color("5a3a22"), 2.0)
		draw_rect(Rect2(-12, -66, 5, 8), Color(1, 1, 1, 0.7))

class SipView extends Control:
	var t := 0.0
	var playing := false
	var snap := false
	var manual := false
	var cup_tex: Texture2D = null

	func _init() -> void:
		name = "LukangSip"
		custom_minimum_size = Vector2(0, 88)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		set_process(false)

	func start() -> void:
		t = 0.0
		playing = not snap
		if snap:
			t = SIP_SECONDS
		set_process(playing and not manual)
		queue_redraw()

	func _process(delta: float) -> void:
		advance(delta)

	func advance(dt: float) -> void:
		if not playing:
			return
		t = minf(t + dt, SIP_SECONDS)
		if t >= SIP_SECONDS:
			playing = false
			set_process(false)
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var cx := floorf(w / 2.0)
		var level := 1.0 - clampf(t / SIP_SECONDS, 0.0, 1.0) * 0.55
		var tilt := 0.0 if snap else sin(clampf(t / SIP_SECONDS, 0.0, 1.0) * PI) * 0.35
		draw_set_transform(Vector2(cx, h - 8.0), tilt, Vector2.ONE)
		if cup_tex != null:
			draw_texture_rect(cup_tex, Rect2(-cup_tex.get_width(), -cup_tex.get_height() * 2.0, cup_tex.get_width() * 2.0, cup_tex.get_height() * 2.0), false)
		else:
			draw_rect(Rect2(-18, -42, 36, 42), Color("efe3c6"))
			draw_rect(Rect2(-16, -40.0 * level, 32, 40.0 * level - 2.0), Color("c9a24b"))
			draw_rect(Rect2(18, -34, 8, 22), Color("efe3c6"))
			draw_rect(Rect2(-18, -42, 36, 3), Color("5a3a22"))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# 蒸氣
		if not snap and playing:
			for i in 3:
				var y := h - 56.0 - fposmod(t * 22.0 + float(i) * 9.0, 22.0)
				draw_rect(Rect2(cx - 8.0 + float(i) * 8.0 + sin(t * 4.0 + float(i)) * 2.0, y, 3, 3), Color(1, 1, 1, 0.5))

class KeyCatcher extends Node:
	var handler: Callable

	func _init() -> void:
		name = "LukangKeys"

	func _input(event: InputEvent) -> void:
		if handler.is_valid() and bool(handler.call(event)):
			var vp := get_viewport()
			if vp != null:
				vp.set_input_as_handled()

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

static func attempt_of(s: Dictionary) -> Dictionary:
	return _dict(own_of(s).get("attempt", {}))

static func phase_of(s: Dictionary) -> String:
	var pub := public_of(s)
	return str(pub.get("phase", own_of(s).get("phase", "")))

static func festival(s: Dictionary) -> bool:
	return phase_of(s) in FESTIVAL_PHASES

## raw → [kind, table]；kind ∈ board/table/taste。host、gong 與未知站點都回到公告板。
static func kind_of(raw: String) -> Array:
	if raw in Rules.TABLES:
		return ["table", raw]
	if raw == "taste":
		return ["taste", ""]
	return ["board", ""]

static func extra_for(verb: String, a: String = "", b: String = "") -> String:
	match verb:
		"start": return "start:%s:%s" % [a, b]
		"nudge": return "nudge:%d" % int(a)
		"settle": return "settle"
		"cancel": return "cancel"
		"taste": return "taste"
	return ""

## 這個操作現在合不合理（只擋明顯不可能的；對錯由規則判斷並給溫和提示）。
static func allowed(s: Dictionary, extra: String, site: String = "") -> bool:
	if extra == "" or (public_of(s).is_empty() and own_of(s).is_empty()):
		return false
	var verb := extra.get_slice(":", 0)
	var att := attempt_of(s)
	match verb:
		"start":
			var table := extra.get_slice(":", 1)
			return festival(s) and table in Rules.TABLES and table == site and extra.get_slice(":", 2) in Rules.MODES
		"nudge":
			return not att.is_empty() and int(extra.get_slice(":", 1)) in Rules.NUDGES and extra.get_slice(":", 1) in ["-2", "-1", "1", "2", "+1", "+2"]
		"settle":
			return not att.is_empty()
		"cancel":
			return not att.is_empty()
		"taste":
			return festival(s) and site == "taste"
	return false

static func cue_for(event: String) -> String:
	return str(Rules.EVENT_CUES.get(event, "action"))

static func seconds_text(ms: int) -> String:
	return "%.1f 秒" % (float(ms) / 1000.0)

static func mode_text(mode: String) -> String:
	return str(Rules.MODE_NAMES.get(mode, "")) if mode != "" else ""

static func table_text(table: String) -> String:
	return str(Rules.SITE_LABELS.get(table, "")) if table != "" else ""

## 手帳每年一行（新到舊，最多 6 年）。
static func log_lines(own: Dictionary) -> Array:
	var lines := []
	var log := _dict(own.get("log", {}))
	var years: Array = []
	for y in log.keys():
		years.append(int(str(y)))
	years.sort()
	years.reverse()
	for y in years.slice(0, 6):
		var rec := _dict(log.get(str(y), {}))
		var bits := PackedStringArray()
		if bool(rec.get("balanced", false)):
			var how := "立好了"
			var detail := PackedStringArray()
			if str(rec.get("table", "")) != "":
				detail.append(table_text(str(rec.get("table", ""))))
			if str(rec.get("mode", "")) != "":
				detail.append(mode_text(str(rec.get("mode", ""))))
			if str(rec.get("mode", "")) == "standard" and int(rec.get("elapsed_ms", -1)) >= 0:
				detail.append(seconds_text(int(rec.get("elapsed_ms", -1))))
			if not detail.is_empty():
				how += "（%s）" % "・".join(detail)
			bits.append(how)
		if bool(rec.get("tasted", false)):
			bits.append("喝過了")
		if bits.is_empty():
			bits.append("來逛過")
		lines.append("遊戲年 %d　%s" % [y, "　".join(bits)])
	return lines

static func assist_text(tilt: int, target: int, tolerance: int) -> String:
	var diff := target - tilt
	if diff == 0:
		return "已經對準了，按「放手」。"
	var side := "往右" if diff > 0 else "往左"
	if absi(diff) <= tolerance:
		return "差 %d 格，夠近了，可以放手（也能再推）。" % absi(diff)
	return "%s推・差 %d 格" % [side, absi(diff)]

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta(SITE_META)

static func _site(app) -> String:
	return str(app.modal.get_meta(SITE_META, "board")) if is_open(app) else "board"

static func _table(app) -> String:
	return str(app.modal.get_meta(TABLE_META, "")) if is_open(app) else ""

static func _cell_of(site: String) -> Vector2i:
	return Rules.SITE_CELLS.get(site, Rules.SITE_CELLS.board)

static func _cell(app) -> Vector2i:
	var site := _site(app)
	if site == "table":
		return _cell_of(_table(app))
	return _cell_of(site)

static func static_mode(app) -> bool:
	return bool(app.view.reduced_motion)

static func clock_ms(app) -> int:
	if is_open(app) and app.modal.has_meta(CLOCK_META):
		return int(app.modal.get_meta(CLOCK_META, 0))
	return Time.get_ticks_msec()

static func open(app, site: String = "board", from_calendar: bool = false) -> void:
	var cue_event := "host" if site == "host" else ("board" if kind_of(site)[0] == "board" else "panel")
	var kind := kind_of(site)
	var k := str(kind[0])
	var body: VBoxContainer = app._open_modal(title(), false, true)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.hide()
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(SITE_META, k)
	app.modal.set_meta(TABLE_META, str(kind[1]))
	app.modal.set_meta(CALENDAR_META, from_calendar)
	body.add_theme_constant_override("separation", 4 if k == "board" else 6)
	_label(app, body, "LukangStatus", 18, false)
	match k:
		"board":
			var row := HBoxContainer.new()
			row.name = "LukangHostRow"
			row.add_theme_constant_override("separation", 10)
			body.add_child(row)
			row.add_child(_icon_rect("LukangHostPortrait", 48))
			var talk := VBoxContainer.new()
			talk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(talk)
			_label(app, talk, "LukangHostName", 16, false)
			_label(app, talk, "LukangHostLine", 15, true)
			_label(app, body, "LukangSchedule", 14, true)
			_label(app, body, "LukangGongNote", 14, false)
			var stamp_row := HBoxContainer.new()
			stamp_row.name = "LukangStampRow"
			stamp_row.add_theme_constant_override("separation", 8)
			body.add_child(stamp_row)
			stamp_row.add_child(_icon_rect("LukangStampIcon", 32))
			var stamp_line := _label(app, stamp_row, "LukangStampLine", 15, false)
			stamp_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			stamp_line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_label(app, body, "LukangCounts", 14, true)
			_label(app, body, "LukangLog", 14, true)
			var links := _flow(body, "LukangLinks")
			_button(app, links, "LukangSource", "資料來源", _toggle_source.bind(app))
			_label(app, body, "LukangSourceText", 12, true)
			_label(app, body, "LukangNote", 12, true)
		"table":
			_label(app, body, "LukangModeNote", 15, true)
			_label(app, body, "LukangClosed", 15, false)
			_label(app, body, "LukangTimeUp", 17, false).add_theme_color_override("font_color", BAD)
			var modes := _flow(body, "LukangModes")
			_button(app, modes, "LukangStartStandard", "標準挑戰（90 秒）", _start.bind(app, "standard"))
			_button(app, modes, "LukangStartAssisted", "慢慢來（不計時）", _start.bind(app, "assisted"))
			var play := VBoxContainer.new()
			play.name = "LukangPlay"
			play.add_theme_constant_override("separation", 4)
			body.add_child(play)
			_label(app, play, "LukangClock", 16, false)
			var egg := EggView.new()
			egg.ticked.connect(_on_tick.bind(app))
			var sprites: Variant = art()
			if sprites != null and sprites.has_method("egg_texture"):
				egg.art_egg = as_texture(sprites.call("egg_texture"))
			if sprites != null and sprites.has_method("table_top_texture"):
				egg.art_table = as_texture(sprites.call("table_top_texture"))
			play.add_child(egg)
			_label(app, play, "LukangAssist", 16, false)
			_label(app, play, "LukangHintText", 14, true)
			var nudges := _flow(play, "LukangNudges")
			_button(app, nudges, "LukangNudgeL2", "左推 2", _nudge.bind(app, -2))
			_button(app, nudges, "LukangNudgeL1", "左推 1", _nudge.bind(app, -1))
			_button(app, nudges, "LukangNudgeR1", "右推 1", _nudge.bind(app, 1))
			_button(app, nudges, "LukangNudgeR2", "右推 2", _nudge.bind(app, 2))
			var acts := _flow(play, "LukangActions")
			_button(app, acts, "LukangSettle", "放手", _settle.bind(app))
			_button(app, acts, "LukangCancel", "重來／收蛋", _cancel.bind(app))
			_button(app, acts, "LukangHint", "提示", _toggle_hint.bind(app))
			var catcher := KeyCatcher.new()
			catcher.handler = _key.bind(app)
			app.modal.add_child(catcher)
			# 關閉面板時若還有一顆蛋在桌上，通知主機收回（回合只存在於主機記憶體）。
			app.modal.tree_exiting.connect(_on_modal_exit.bind(app, _cell_of(str(kind[1]))))
		"taste":
			_label(app, body, "LukangTasteStory", 15, true)
			var sip := SipView.new()
			var spr: Variant = art()
			if spr != null and spr.has_method("cup_texture"):
				sip.cup_tex = as_texture(spr.call("cup_texture"))
			sip.snap = static_mode(app)
			body.add_child(sip)
			_label(app, body, "LukangTasteClosed", 15, false)
			var tacts := _flow(body, "LukangTasteActions")
			_button(app, tacts, "LukangTaste", "喝一口麵茶", _send_taste.bind(app))
	_label(app, body, "LukangResult", 16, false)
	_play(app, cue_for(cue_event))
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.bind(app, true).call_deferred()

static func _icon_rect(id: String, px: int) -> TextureRect:
	var t := TextureRect.new()
	t.name = id
	t.custom_minimum_size = Vector2(px, px)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return t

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
	var width := minf(640.0, bounds.x - 24.0)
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

static func _play(app, cue: String) -> void:
	if not is_instance_valid(app) or app.sound == null or cue == "":
		return
	app.sound.play_cue(cue)

# ------------------------------------------------------------------ actions --

static func _start(app, mode: String) -> void:
	if not is_open(app) or _site(app) != "table":
		return
	app.modal.remove_meta(LOCAL_META)
	app.modal.remove_meta(EXPECT_META)
	app.modal.remove_meta(QUEUE_META)
	app.modal.set_meta(TIMEUP_META, false)
	app.modal.set_meta(HINT_META, false)
	_submit(app, extra_for("start", _table(app), mode))

static func _shown_tilt(app) -> int:
	var att := attempt_of(app.session.snapshot)
	if app.modal.has_meta(LOCAL_META):
		return int(app.modal.get_meta(LOCAL_META))
	return int(att.get("tilt", 0))

## 按下就轉（本機預覽）；一次按鍵一個請求，前一個還沒回來就排隊。
static func _nudge(app, n: int) -> void:
	if not is_open(app) or _site(app) != "table":
		return
	var s: Dictionary = app.session.snapshot
	var extra := extra_for("nudge", str(n))
	if not allowed(s, extra, _table(app)):
		refresh(app)
		return
	var queue: Array = app.modal.get_meta(QUEUE_META, [])
	if app.modal.has_meta(PENDING) and queue.size() >= QUEUE_MAX:
		return
	var base := _shown_tilt(app)
	app.modal.set_meta(LOCAL_META, clampi(base + n, Rules.TILT_MIN, Rules.TILT_MAX))
	var att := attempt_of(s)
	app.modal.set_meta(EXPECT_META, int(app.modal.get_meta(EXPECT_META, int(att.get("nudges", 0)))) + 1)
	if app.modal.has_meta(PENDING):
		queue.append(n)
		app.modal.set_meta(QUEUE_META, queue)
		refresh(app)
		return
	_submit(app, extra)

static func _settle(app) -> void:
	if not is_open(app) or _site(app) != "table":
		return
	_submit(app, extra_for("settle"))

static func _cancel(app) -> void:
	if not is_open(app) or _site(app) != "table":
		return
	app.modal.remove_meta(LOCAL_META)
	app.modal.remove_meta(EXPECT_META)
	app.modal.remove_meta(QUEUE_META)
	app.modal.set_meta(TIMEUP_META, false)
	app.modal.remove_meta(PENDING)
	app.modal.remove_meta(PAYLOAD)
	_submit(app, extra_for("cancel"))

static func _toggle_hint(app) -> void:
	if not is_open(app):
		return
	app.modal.set_meta(HINT_META, not bool(app.modal.get_meta(HINT_META, false)))
	refresh(app)

static func _toggle_source(app) -> void:
	if not is_open(app):
		return
	app.modal.set_meta(SOURCE_META, not bool(app.modal.get_meta(SOURCE_META, false)))
	refresh(app)

static func _send_taste(app) -> void:
	if not is_open(app) or _site(app) != "taste":
		return
	_submit(app, extra_for("taste"))

static func _start_sip(app) -> void:
	var sip := _node(app, "LukangSip") as SipView
	if sip == null:
		return
	sip.snap = static_mode(app)
	sip.start()
	app.modal.set_meta(SIP_META, "static" if sip.snap else "playing")

static func _submit(app, extra: String) -> void:
	if not is_open(app) or app.modal.has_meta(PENDING):
		return
	if not allowed(app.session.snapshot, extra, _table(app) if _site(app) == "table" else _site(app)):
		refresh(app)
		return
	var sequence: int = app.session.counter + 1
	app.modal.set_meta(PENDING, sequence)
	app.modal.set_meta(PAYLOAD, extra)
	app.modal.set_meta(PRE_META, _pre_state(app.session.snapshot))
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
	var l := _node(app, "LukangResult") as Label
	if l != null:
		l.text = text
		l.visible = text != ""
		l.add_theme_color_override("font_color", GOOD if ok else BAD)

static func _clear_pending(app, sequence: int) -> void:
	if is_open(app) and int(app.modal.get_meta(PENDING, 0)) == sequence:
		app.modal.remove_meta(PENDING)
		app.modal.remove_meta(PAYLOAD)

static func _drop_local(app) -> void:
	app.modal.remove_meta(LOCAL_META)
	app.modal.remove_meta(EXPECT_META)
	app.modal.remove_meta(QUEUE_META)

static func _expire(app, sequence: int) -> void:
	if not is_instance_valid(app) or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	_clear_pending(app, sequence)
	_drop_local(app)
	_result(app, DEFAULT_FAIL, false)
	refresh(app)

static func _pre_state(s: Dictionary) -> Dictionary:
	var own := own_of(s)
	return {"stamp": bool(own.get("stamp_this_year", false)), "tasted": bool(own.get("tasted_this_year", false)), "balanced": bool(own.get("balanced_this_year", false))}

## 伺服器通知只帶 {ok, message}（偶爾帶 event）：事件由按下的按鈕、成功與否與送出前的狀態推得。
static func _event_for(payload: String, ok: bool, pre: Dictionary, message: String, result: Dictionary) -> String:
	var given := str(result.get("event", ""))
	if given in Rules.CUE_EVENTS:
		return given
	var timeout := message.contains("時間到")
	match payload.get_slice(":", 0):
		"start": return "start" if ok else "hint"
		"nudge": return "nudge" if ok else ("timeout" if timeout else "hint")
		"settle":
			if ok:
				return "balanced" if bool(pre.get("stamp", false)) else "stamp"
			return "timeout" if timeout else "miss"
		"cancel": return "cancel"
		"taste":
			if not ok:
				return "hint"
			return "stamp" if (not bool(pre.get("stamp", false)) and not bool(pre.get("tasted", false))) else "taste"
	return "hint"

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != ACTION or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	var payload := str(app.modal.get_meta(PAYLOAD, ""))
	var pre: Dictionary = app.modal.get_meta(PRE_META, {})
	_clear_pending(app, sequence)
	var ok := bool(result.get("ok", false))
	var message := str(result.get("message", "" if ok else DEFAULT_FAIL))
	_result(app, message, ok)
	var event := _event_for(payload, ok, pre, message, result)
	var verb := payload.get_slice(":", 0)
	if event == "timeout":
		app.modal.set_meta(TIMEUP_META, true)
		_drop_local(app)
	elif (verb == "nudge" and not ok) or (verb == "settle" and ok) or verb == "cancel" or (verb == "start" and not ok):
		_drop_local(app)
	if verb == "taste" and ok:
		_start_sip(app)
		if event == "stamp":
			_play(app, cue_for("taste"))
	_play(app, cue_for(event))
	# 排隊中的輕推：成功才繼續送。
	var queue: Array = app.modal.get_meta(QUEUE_META, [])
	if ok and verb == "nudge" and not queue.is_empty():
		var n := int(queue.pop_front())
		app.modal.set_meta(QUEUE_META, queue)
		_submit(app, extra_for("nudge", str(n)))
		return
	refresh(app)

## 關閉面板：桌上還有蛋就送 cancel（只靠 session 與快照，面板已不在）。
static func _on_modal_exit(app, cell: Vector2i) -> void:
	if not is_instance_valid(app) or app.session == null:
		return
	if attempt_of(app.session.snapshot).is_empty():
		return
	app.session.perform(ACTION, cell, extra_for("cancel"))

static func refresh_open(app) -> void:
	if is_open(app):
		refresh(app)
	check_gong(app)

# --------------------------------------------------------------- keys / tick --

## 方向鍵／D-pad 左右 = 推 ∓1；Shift 或肩鍵 = ∓2。只有桌上有蛋時才接手。
static func _key(event: InputEvent, app) -> bool:
	if not is_instance_valid(app) or not is_open(app) or _site(app) != "table":
		return false
	if attempt_of(app.session.snapshot).is_empty():
		return false
	var n := 0
	var pad := event as InputEventJoypadButton
	var key := event as InputEventKey
	if pad != null and pad.pressed and pad.button_index == JOY_BUTTON_LEFT_SHOULDER:
		n = -2
	elif pad != null and pad.pressed and pad.button_index == JOY_BUTTON_RIGHT_SHOULDER:
		n = 2
	elif event.is_action_pressed("ui_left"):
		n = -1
	elif event.is_action_pressed("ui_right"):
		n = 1
	if n != 0 and key != null and key.shift_pressed and absi(n) == 1:
		n *= 2
	if n == 0:
		return false
	_nudge(app, n)
	return true

static func remaining_ms(app) -> int:
	if not is_open(app) or not app.modal.has_meta(REM_BASE_META):
		return -1
	var base := int(app.modal.get_meta(REM_BASE_META, -1))
	if base < 0:
		return -1
	return base - (clock_ms(app) - int(app.modal.get_meta(REM_AT_META, 0)))

static func _on_tick(app) -> void:
	if not is_open(app) or _site(app) != "table":
		return
	_update_clock(app)

static func _update_clock(app) -> void:
	var att := attempt_of(app.session.snapshot)
	var clock := _node(app, "LukangClock") as Label
	if att.is_empty() or clock == null:
		return
	clock.visible = true
	var mode := str(att.get("mode", ""))
	if mode == "standard":
		var rem := remaining_ms(app)
		if rem <= 0:
			clock.text = "標準挑戰・時間到"
			_text(app, "LukangTimeUp", TIMEUP_TEXT)
		else:
			clock.text = "標準挑戰・剩 %d 秒" % int(ceil(float(rem) / 1000.0))
			if not bool(app.modal.get_meta(TIMEUP_META, false)):
				_text(app, "LukangTimeUp", "")
	else:
		clock.text = "慢慢來・不計時（差 1 格也算立好）"

# ------------------------------------------------------------------ updates --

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

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var pub := public_of(s)
	var own := own_of(s)
	var site := _site(app)
	var pending: bool = app.modal.has_meta(PENDING)
	var phase := phase_of(s)
	var res := _node(app, "LukangResult") as Label
	if res != null:
		res.text = str(app.modal.get_meta(RESULT_META, ""))
		res.visible = res.text != ""
	var have_view := not pub.is_empty() or not own.is_empty()
	var line := str(PHASE_LINES.get(phase, NO_VIEW)) if have_view else NO_VIEW
	match site:
		"board":
			_text(app, "LukangStatus", line)
			var info := Host.visit(pub if not pub.is_empty() else {"year": 1, "phase": "upcoming"})
			var year := maxi(1, int(pub.get("year", 1)))
			_text(app, "LukangHostName", "%s　（遊戲年 %d）" % [str(info.name), year])
			_text(app, "LukangHostLine", "\n".join(info.lines))
			_set_portrait(app, str(info.id))
			_text(app, "LukangSchedule", SCHEDULE)
			_text(app, "LukangGongNote", "現在是午時，鑼聲正響！" if bool(pub.get("gong", false)) else "夏 5 日 12:00–12:30 老街會敲午時鑼。")
			var stamped := bool(own.get("stamp_this_year", false))
			_text(app, "LukangStampLine", ("今年的老街手章：已蓋（%s）" % _stamp_how(own)) if stamped else "今年的老街手章：還沒有。立好一顆蛋，或喝一口麵茶，都能蓋章。")
			var stamp_icon := _node(app, "LukangStampIcon") as TextureRect
			if stamp_icon != null:
				stamp_icon.texture = stamp_texture()
				stamp_icon.modulate = Color(1, 1, 1, 1.0 if stamped else 0.4)
			var counts := ""
			if not pub.is_empty():
				var tables := _dict(pub.get("tables", {}))
				counts = "今年桌邊：西桌立好 %d 顆・東桌立好 %d 顆・喝過麵茶 %d 人" % [int(_dict(tables.get("west", {})).get("balanced", 0)), int(_dict(tables.get("east", {})).get("balanced", 0)), int(pub.get("tasted", 0))]
			_text(app, "LukangCounts", counts)
			var lines := log_lines(own)
			_text(app, "LukangLog", "我的老街手帳\n%s" % "\n".join(lines) if not lines.is_empty() else "我的老街手帳：還沒有記錄，立蛋日到桌邊試試吧。")
			var show_source := bool(app.modal.get_meta(SOURCE_META, false))
			var urls := PackedStringArray()
			for u in Rules.SOURCE_URLS:
				urls.append(str(u))
			_text(app, "LukangSourceText", "%s\n%s\n%s" % [Rules.SOURCE_NAME, "\n".join(urls), Rules.SOURCE_NOTE] if show_source else "")
			_text(app, "LukangNote", NOTE)
			_vis(app, "LukangSource", true, pending)
		"table":
			_refresh_table(app, s, pub, line, pending)
		"taste":
			var year2 := maxi(1, int(pub.get("year", 1)))
			_text(app, "LukangStatus", "%s　%s" % [table_text("taste"), line])
			_text(app, "LukangTasteStory", "\n".join(Host.taste_story(year2)))
			var open_now := festival(s)
			_text(app, "LukangTasteClosed", "" if open_now else "麵茶只在夏 5 日、夏 6 日 10:00–16:00 供應。")
			_vis(app, "LukangTaste", true, pending or not allowed(s, "taste", "taste"))
			var sip := _node(app, "LukangSip") as SipView
			if sip != null:
				sip.snap = static_mode(app)
				sip.visible = str(app.modal.get_meta(SIP_META, "")) != ""
				sip.queue_redraw()
	app._layout_preview.call_deferred()
	_focus(app)

static func _stamp_how(own: Dictionary) -> String:
	var bits := PackedStringArray()
	if bool(own.get("balanced_this_year", false)):
		bits.append("立好了")
	if bool(own.get("tasted_this_year", false)):
		bits.append("喝過了")
	return "・".join(bits) if not bits.is_empty() else "已蓋"

static func _refresh_table(app, s: Dictionary, pub: Dictionary, line: String, pending: bool) -> void:
	var table := _table(app)
	var att := attempt_of(s)
	var here := not att.is_empty() and str(att.get("table", "")) == table
	var open_now := festival(s)
	var queue: Array = app.modal.get_meta(QUEUE_META, [])
	# 本機預覽：在快照追上之前沿用；失敗、換回合或沒有蛋時丟掉。
	if app.modal.has_meta(LOCAL_META):
		if att.is_empty() or (not pending and queue.is_empty() and int(att.get("nudges", 0)) >= int(app.modal.get_meta(EXPECT_META, 0))):
			_drop_local(app)
	var tables := _dict(pub.get("tables", {}))
	var seat := _dict(tables.get(table, {}))
	var status := "%s　%s" % [table_text(table), line]
	if not pub.is_empty():
		status += "（桌邊已立好 %d 顆）" % int(seat.get("balanced", 0))
	_text(app, "LukangStatus", status)
	_text(app, "LukangModeNote", "" if here else "選一種玩法，把蛋放上桌。標準挑戰有 90 秒、要剛好對準；慢慢來不計時、差 1 格也算。")
	_text(app, "LukangClosed", "" if (open_now or here) else CLOSED_TABLE)
	var other := not att.is_empty() and not here
	if other:
		_text(app, "LukangClosed", "你在%s還有一顆蛋；在這裡開始會換成這張桌子的蛋。" % table_text(str(att.get("table", ""))))
	_vis(app, "LukangModes", not here)
	_vis(app, "LukangStartStandard", not here, pending or not allowed(s, extra_for("start", table, "standard"), table))
	_vis(app, "LukangStartAssisted", not here, pending or not allowed(s, extra_for("start", table, "assisted"), table))
	_vis(app, "LukangPlay", here)
	var egg := _node(app, "LukangEggView") as EggView
	if egg != null:
		egg.snap = static_mode(app)
		egg.has_egg = here
		if here:
			var tilt := _shown_tilt(app)
			egg.target_deg = float(int(att.get("target", 0))) * Rules.STEP_DEGREES
			egg.set_goal(float(tilt) * Rules.STEP_DEGREES)
		else:
			egg.set_process(false)
			egg.queue_redraw()
	if here:
		var mode := str(att.get("mode", ""))
		var rem_seen := int(att.get("remaining_ms", -1))
		if not app.modal.has_meta(REM_SEEN_META) or int(app.modal.get_meta(REM_SEEN_META, -2)) != rem_seen:
			app.modal.set_meta(REM_SEEN_META, rem_seen)
			app.modal.set_meta(REM_BASE_META, rem_seen)
			app.modal.set_meta(REM_AT_META, clock_ms(app))
		_update_clock(app)
		if mode != "standard":
			_text(app, "LukangTimeUp", "")
		elif bool(app.modal.get_meta(TIMEUP_META, false)):
			_text(app, "LukangTimeUp", TIMEUP_TEXT)
		if mode == "assisted":
			_text(app, "LukangAssist", assist_text(_shown_tilt(app), int(att.get("target", 0)), int(att.get("tolerance", 1))))
		else:
			_text(app, "LukangAssist", "對準桌面中心的綠線與紅色記號，再按「放手」。")
		_text(app, "LukangHintText", HINT_TEXT if bool(app.modal.get_meta(HINT_META, false)) else "")
		for id in ["LukangNudgeL2", "LukangNudgeL1", "LukangNudgeR1", "LukangNudgeR2", "LukangSettle", "LukangCancel", "LukangHint"]:
			_vis(app, id, true, false)
	else:
		app.modal.remove_meta(REM_SEEN_META)
		app.modal.remove_meta(REM_BASE_META)
		_text(app, "LukangClock", "")
		if bool(app.modal.get_meta(TIMEUP_META, false)):
			_text(app, "LukangTimeUp", TIMEUP_TEXT)
			_vis(app, "LukangTimeUp", true)
		else:
			_text(app, "LukangTimeUp", "")

static func _set_portrait(app, id: String) -> void:
	var t := _node(app, "LukangHostPortrait") as TextureRect
	if t == null:
		return
	var a: Variant = art()
	var tex: Texture2D = null
	if a != null and a.has_method("host_portrait"):
		tex = as_texture(a.call("host_portrait", id))
	t.texture = tex if tex != null else _swatch(Color("c49a7a") if id == "xiuzhi" else Color("7aa0c4"), 48)

static func _focus(app, force: bool = false) -> void:
	if not is_open(app):
		return
	if not force:
		var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
		if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
			return
	var settle := _node(app, "LukangSettle") as Button
	if settle != null and settle.is_visible_in_tree() and not settle.disabled and settle.focus_mode == Control.FOCUS_ALL:
		settle.grab_focus()
		return
	for b in app.modal.find_children("Lukang*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return
	# 沒有 Lukang 按鈕可選：焦點給關閉鈕，手把仍能離開。
	for b in app.modal.find_children("*", "Button", true, false):
		var close := b as Button
		if close.text.begins_with("關閉") and close.is_visible_in_tree() and not close.disabled and close.focus_mode == Control.FOCUS_ALL:
			close.grab_focus()
			return

# ---------------------------------------------------------------- noon gong --

## 公開快照說 gong=true 時（人在鹿港），每個遊戲日只出現一次的鑼聲橫幅。
static func check_gong(app) -> void:
	if not is_instance_valid(app) or app.session == null:
		return
	var s: Dictionary = app.session.snapshot
	var pub := public_of(s)
	if pub.is_empty() or not bool(pub.get("gong", false)):
		return
	if s.has("region_id") and str(s.get("region_id", "")) != Rules.REGION:
		return
	var day_key := "%d:%d" % [int(pub.get("year", 1)), int(pub.get("day", 0))]
	if str(app.get_meta(GONG_SEEN_META, "")) == day_key:
		return
	app.set_meta(GONG_SEEN_META, day_key)
	show_gong_banner(app)

static func show_gong_banner(app) -> void:
	var parent: Node = app.hud if ("hud" in app and is_instance_valid(app.hud)) else app
	var banner := parent.get_node_or_null("LukangGongBanner") as Label
	if banner == null:
		banner = app.label("午時到了・老街敲鑼", 22)
		banner.name = "LukangGongBanner"
		banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		banner.autowrap_mode = TextServer.AUTOWRAP_OFF
		var box := StyleBoxFlat.new()
		box.bg_color = Color("efdfb9")
		box.border_color = Color("8a5a36")
		box.set_border_width_all(3)
		box.content_margin_left = 16
		box.content_margin_right = 16
		box.content_margin_top = 8
		box.content_margin_bottom = 8
		banner.add_theme_stylebox_override("normal", box)
		banner.add_theme_color_override("font_color", INK)
		parent.add_child(banner)
	var w := minf(560.0, (parent as Control).size.x - 24.0) if parent is Control else 560.0
	banner.size = Vector2(maxf(w, 240.0), 52)
	var parent_w := (parent as Control).size.x if parent is Control else 1280.0
	banner.position = Vector2(floorf((parent_w - banner.size.x) / 2.0), 70.0)
	banner.visible = true
	banner.modulate = Color(1, 1, 1, 1)
	if not static_mode(app) and banner.is_inside_tree():
		banner.modulate = Color(1, 1, 1, 0)
		var tween := banner.create_tween()
		tween.tween_property(banner, "modulate:a", 1.0, 0.35)
	_play(app, cue_for("gong"))
	app.get_tree().create_timer(GONG_SECONDS).timeout.connect(_hide_gong.bind(app))

static func _hide_gong(app) -> void:
	if not is_instance_valid(app):
		return
	var parent: Node = app.hud if ("hud" in app and is_instance_valid(app.hud)) else app
	var banner := parent.get_node_or_null("LukangGongBanner") as Control
	if banner != null:
		banner.visible = false

# ----------------------------------------------------------------- art glue --

static func art() -> Variant:
	return load(ART_PATH) if ResourceLoader.exists(ART_PATH) else null

static func as_texture(v: Variant) -> Texture2D:
	if v is Texture2D:
		return v
	if v is Image:
		return ImageTexture.create_from_image(v)
	return null

static func _swatch(color: Color, px: int = 24) -> Texture2D:
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	img.fill(color)
	return ImageTexture.create_from_image(img)

static func stamp_texture() -> Texture2D:
	var a: Variant = art()
	if a != null and a.has_method("stamp_icon"):
		var tex := as_texture(a.call("stamp_icon"))
		if tex != null:
			return tex
	return _swatch(Color("c0392b"), 32)
