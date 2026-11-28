extends RefCounted
## 澎湖・港灣花火夜的操作面板。規則在 magong_fireworks.gd，這裡只讀兩份快照：
##   "own_magong_fireworks"（自己的手帳）與 "magong_fireworks_public"（全島共用的燈架與看花火進度）。
## 動作一律送 "magong_fireworks"，extra 格式："light:<site>:<color>"、"watch:<spot>"。
## open(app, site, from_calendar)：site ∈ board/host/west/center/east/"watch:<spot>"。
## 花火短片純屬本機：看花火按鈕送出 watch 後，在同一個面板內播放 SHOW_SECONDS 秒像素動畫，
## 不管伺服器是否因重複而婉拒都能播放；減少動態（app.view.reduced_motion）時直接顯示靜態夜景。
const Rules = preload("res://scripts/magong_fireworks.gd")
const Host = preload("res://scripts/magong_fireworks_host.gd")
const Items = preload("res://scripts/inventory_item_art.gd")
const ART_PATH := "res://scripts/magong_fireworks_art.gd"
const ACTION := Rules.ACTION
const KEY := Rules.VIEW_KEY
const PUBLIC_KEY := Rules.PUBLIC_KEY
const LAYOUT := "magong_fireworks"
const SITE_META := "mf_site"
const SPOT_META := "mf_spot"
const CALENDAR_META := "mf_calendar"
const PENDING := "mf_pending"
const PAYLOAD := "mf_payload"
const PRE_META := "mf_pre"
const RESULT_META := "mf_result"
const SHOW_META := "mf_show"       # idle / playing / ended
const STATIC_META := "mf_static"
const PENDING_TIMEOUT := 8.0
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"
const NOTE := "人物、燈色與花火是《糰糰島》原創；只有地區意象取材自澎湖國際海上花火節，並非重現真實的活動或施放。"
const SCHEDULE := "夏 3、4 日　16:00 起掛燈・19:00 開演・22:00 散場"
const INK := Color("5a3a22")
const GOOD := Color("3e664b")
const BAD := Color("9c4b32")
const PHASE_LINES := {
	"upcoming": "港灣花火夜在夏 3、4 日傍晚舉行，夏 2 日會收到邀請。",
	"invite": "港灣花火夜快到了：夏 3 日 16:00 起掛燈，19:00 開演。",
	"prep": "掛燈時間！三座燈架可以挑燈色，19:00 開演前都能改。",
	"show": "花火開演中，燈色已經鎖定。到岸邊觀景處看花火。",
	"interval": "今晚散場了，燈架收起來。隔天傍晚還有一場。",
	"closed": "今年的花火夜結束了，手帳裡還留著你的顏色。",
}
const NO_VIEW := "花火夜的資訊要到澎湖馬公港邊才看得到。"
const NIGHT_NAMES := {"16": "夏 3 日晚", "17": "夏 4 日晚"}
const SHOW_BUTTON_COUNT_CUES := [0, 3, 6, 8]   # 哪幾發花火會出聲（其餘只畫面）
const BURSTS := [
	[0.5, 0.22, 0.34], [1.3, 0.50, 0.24], [2.1, 0.78, 0.36], [2.9, 0.36, 0.20], [3.7, 0.64, 0.30],
	[4.5, 0.18, 0.28], [5.3, 0.82, 0.22], [6.0, 0.50, 0.16], [6.6, 0.30, 0.30],
]
const BURST_LIFE := 1.3

# ------------------------------------------------------------ show canvas ---

class ShowView extends Control:
	signal burst(index: int)
	signal finished
	var palette: Array = []
	var t := 0.0
	var playing := false
	var static_frame := false
	var manual := false
	var _fired := 0

	func _init() -> void:
		name = "MagongShowView"
		custom_minimum_size = Vector2(0, 176)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		clip_contents = true
		set_process(false)

	func start() -> void:
		t = 0.0
		_fired = 0
		playing = true
		set_process(not manual)
		queue_redraw()

	func stop() -> void:
		playing = false
		set_process(false)
		queue_redraw()

	func _process(delta: float) -> void:
		advance(delta)

	func advance(dt: float) -> void:
		if not playing:
			return
		t = minf(t + dt, Rules.SHOW_SECONDS)
		while _fired < BURSTS.size() and t >= float(BURSTS[_fired][0]):
			burst.emit(_fired)
			_fired += 1
		if t >= Rules.SHOW_SECONDS:
			playing = false
			set_process(false)
			queue_redraw()
			finished.emit()
			return
		queue_redraw()

	func color_of(i: int) -> Color:
		var id := str(palette[i % palette.size()]) if not palette.is_empty() else Rules.DEFAULT_COLOR
		return Rules.COLOR_RGB.get(id, Rules.COLOR_RGB[Rules.DEFAULT_COLOR])

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 8.0 or h < 8.0:
			return
		var horizon := floorf(h * 0.62)
		var live := playing and not static_frame
		var clock := t if live else 0.0
		# 天空
		for i in 8:
			var k := float(i) / 7.0
			draw_rect(Rect2(0, floorf(horizon * i / 8.0), w, ceilf(horizon / 8.0) + 1.0), Color(0.03 + 0.05 * k, 0.04 + 0.04 * k, 0.12 + 0.10 * k))
		for i in 26:
			var sx := floorf(fposmod(float(i) * 97.0 + 13.0, maxf(w - 4.0, 1.0)))
			var sy := floorf(fposmod(float(i) * 53.0 + 7.0, maxf(horizon - 30.0, 1.0)))
			var tw := 0.55 + 0.35 * sin(clock * 2.0 + float(i)) if live else 0.7
			draw_rect(Rect2(sx, sy, 2, 2), Color(0.9, 0.92, 1.0, tw))
		# 海面
		var water_h := h - horizon
		for i in 6:
			var k2 := float(i) / 5.0
			draw_rect(Rect2(0, horizon + floorf(water_h * i / 6.0), w, ceilf(water_h / 6.0) + 1.0), Color(0.02 + 0.02 * k2, 0.06 + 0.03 * k2, 0.14 + 0.05 * k2))
		# 海堤與燈串
		draw_rect(Rect2(0, horizon - 6.0, w, 8), Color(0.16, 0.14, 0.16))
		draw_rect(Rect2(0, horizon - 6.0, w, 2), Color(0.28, 0.25, 0.27))
		for s in 3:
			_lantern_string(w * (0.2 + 0.3 * s), horizon, s, clock)
		# 花火
		if live:
			for i in BURSTS.size():
				var age := t - float(BURSTS[i][0])
				if age >= 0.0 and age < BURST_LIFE:
					_burst(i, Vector2(w * float(BURSTS[i][1]), horizon * (0.18 + float(BURSTS[i][2]))), age / BURST_LIFE, horizon, clock)
		else:
			for i in 3:
				_burst(i, Vector2(w * (0.25 + 0.25 * i), horizon * (0.34 + 0.12 * (i % 2))), 0.5, horizon, 0.0)

	func _lantern_string(cx: float, horizon: float, site: int, clock: float) -> void:
		var col := color_of(site)
		for i in 7:
			var x := cx - 36.0 + 12.0 * i
			var y := horizon - 14.0 + 5.0 * sin(PI * float(i) / 6.0)
			var glow := 1.0 if static_frame or not playing else 0.85 + 0.15 * sin(clock * 5.0 + float(i + site))
			draw_rect(Rect2(x, y, 4, 5), Color(col.r, col.g, col.b, glow))
			draw_rect(Rect2(x - 2, y - 2, 8, 9), Color(col.r, col.g, col.b, 0.18))
			# 倒影：變暗、左右晃動
			var wobble := 0.0 if clock == 0.0 else sin(clock * 3.0 + float(i)) * 2.0
			draw_rect(Rect2(x + wobble, 2.0 * horizon - y - 2.0, 4, 6), Color(col.r, col.g, col.b, 0.22))

	func _burst(index: int, center: Vector2, p: float, horizon: float, clock: float) -> void:
		var col := color_of(index)
		var radius := (34.0 + 8.0 * float(index % 3)) * (1.0 - pow(1.0 - p, 2.0))
		var alpha := 1.0 - pow(p, 1.5) * 0.9
		if p < 0.15:
			draw_rect(Rect2(center.x - 4, center.y - 4, 8, 8), Color(1, 1, 1, 0.9))
		for r in 16:
			var ang := TAU * float(r) / 16.0
			for step in 3:
				var rr := radius * (0.55 + 0.22 * step)
				var pos := center + Vector2(cos(ang), sin(ang)) * rr + Vector2(0, p * p * 14.0)
				var c := Color(col.r, col.g, col.b, alpha * (1.0 - 0.2 * step))
				draw_rect(Rect2(floorf(pos.x) - 1.0, floorf(pos.y) - 1.0, 3, 3), c)
				var ry := 2.0 * horizon - pos.y
				if ry > horizon + 4.0 and ry < size.y - 1.0:
					var wob := 0.0 if clock == 0.0 else sin(ry * 0.45 + clock * 4.0) * 2.5
					draw_rect(Rect2(floorf(pos.x + wob) - 1.0, floorf(ry), 3, 2), Color(col.r, col.g, col.b, alpha * 0.28))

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
	return str(public_of(s).get("phase", ""))

static func festival(s: Dictionary) -> bool:
	return phase_of(s) in ["prep", "show"]

## raw → [kind, spot]；kind ∈ board/west/center/east/watch。host 與未知站點都回到看板。
static func kind_of(raw: String) -> Array:
	if raw.begins_with("watch"):
		var spot := raw.trim_prefix("watch").trim_prefix(":")
		return ["watch", spot if Rules.WATCH_SPOTS.has(spot) else str(Rules.WATCH_SPOTS.keys()[0])]
	if raw.begins_with("stall:"):
		var stall := raw.trim_prefix("stall:")
		return ["stall", stall] if Rules.STALL_IDS.has(stall) else ["board", ""]
	if raw in Rules.SITES:
		return [raw, ""]
	return ["board", ""]

## 黃昏小攤營業：實際時間在 prep/show，且公開快照也說正在花火夜。
static func stall_open(s: Dictionary) -> bool:
	return festival(s) and Rules.stalls_open(s.get("time", 0.0))

static func item_name(item: String) -> String:
	var names: Variant = load("res://scripts/world.gd").get_script_constant_map().get("NAMES", {})
	if names is Dictionary and (names as Dictionary).has(item):
		var entry: Variant = (names as Dictionary)[item]
		return str(entry)
	return item

static func wallet_of(app) -> int:
	var players: Variant = app.session.snapshot.get("players", {})
	var me: Variant = (players as Dictionary).get(app.session.own_id, {}) if players is Dictionary else {}
	return int((me as Dictionary).get("coins", 0)) if me is Dictionary else 0

static func palette_of(s: Dictionary) -> Array:
	var out: Array = []
	for c in _arr(public_of(s).get("palette", [])):
		if str(c) in Rules.COLORS:
			out.append(str(c))
	while out.size() < 3:
		out.append(Rules.DEFAULT_COLOR)
	return out.slice(0, 3)

static func lantern_of(s: Dictionary, site: String) -> Dictionary:
	return _dict(_dict(public_of(s).get("lanterns", {})).get(site, {}))

static func extra_for(verb: String, a: String = "", b: String = "") -> String:
	match verb:
		"light": return "light:%s:%s" % [a, b]
		"watch": return "watch:%s" % a
	return ""

## 這個操作現在合不合理（只擋明顯不可能的；對錯由規則判斷並給溫和提示）。
static func allowed(s: Dictionary, extra: String, site: String = "", spot: String = "") -> bool:
	var pub := public_of(s)
	if pub.is_empty() or extra == "":
		return false
	var verb := extra.get_slice(":", 0)
	var phase := str(pub.get("phase", ""))
	match verb:
		"light":
			return phase == "prep" and site in Rules.SITES and extra.get_slice(":", 1) == site and extra.get_slice(":", 2) in Rules.COLORS
		"watch":
			return phase == "show" and Rules.WATCH_SPOTS.has(spot) and extra.get_slice(":", 1) == spot
		"buy":
			return site == "stall" and Rules.STALL_IDS.has(spot) and extra == Rules.buy_extra(spot) and stall_open(s)
	return false

static func night_line(pub: Dictionary, night: String) -> String:
	var n := _dict(_dict(pub.get("nights", {})).get(night, {}))
	if n.is_empty():
		return "%s：還沒有人掛燈" % str(NIGHT_NAMES.get(night, night))
	var state := "已散場" if bool(n.get("finished", false)) else ("進行中" if str(pub.get("night", "")) == night and bool(pub.get("festival", false)) else "")
	return "%s：點亮 %d／3 串・%d 人看了花火%s" % [str(NIGHT_NAMES.get(night, night)), int(n.get("lit", 0)), int(n.get("watchers", 0)), ("・" + state) if state != "" else ""]

static func palette_text(colors: Array) -> String:
	var names := PackedStringArray()
	for c in colors:
		names.append(str(Rules.COLOR_NAMES.get(str(c), str(c))))
	return "・".join(names)

static func log_lines(own: Dictionary) -> Array:
	var lines := []
	var log := _dict(own.get("log", {}))
	var years: Array = []
	for y in log.keys():
		years.append(int(str(y)))
	years.sort()
	years.reverse()
	for y in years:
		var rec := _dict(log.get(str(y), {}))
		lines.append("遊戲年 %d　%s　%s" % [y, str(NIGHT_NAMES.get(str(rec.get("night", "")), "")), palette_text(_arr(rec.get("palette", [])))])
	return lines

static func rack_hint(phase: String) -> String:
	match phase:
		"prep": return ""
		"show": return "花火已經開演，燈色就照現在的樣子。"
		"interval", "closed": return "今晚的花火已經散場，燈架收起來了。"
	return "港灣花火夜在夏 3、4 日 16:00 起掛燈，19:00–22:00 看花火。"

static func watch_hint(phase: String) -> String:
	match phase:
		"show": return ""
		"prep": return "快開演了，19:00 再回到岸邊。"
	return "花火在夏 3、4 日 19:00–22:00 開演，先到港邊逛逛吧。"

## 優先用 FUTURE_CUES（音效檔有登錄才用），否則退回既有音效。
static func cue_for(event: String, app: Variant = null) -> String:
	var future := str(Rules.FUTURE_CUES.get(event, ""))
	if future != "" and app != null and is_instance_valid(app) and app.sound != null and "sounds" in app.sound and (app.sound.sounds as Dictionary).has(future):
		return future
	return str(Rules.EVENT_CUES.get(event, "action"))

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta(SITE_META)

static func _site(app) -> String:
	return str(app.modal.get_meta(SITE_META, "board")) if is_open(app) else "board"

static func _spot(app) -> String:
	return str(app.modal.get_meta(SPOT_META, "")) if is_open(app) else ""

static func _cell(app) -> Vector2i:
	var site := _site(app)
	if site == "watch":
		return Rules.WATCH_SPOTS.get(_spot(app), Rules.SITE_CELLS.board)
	if site == "stall":
		return Rules.stall_cell(_spot(app))
	return Rules.SITE_CELLS.get(site, Rules.SITE_CELLS.board)

static func show_state(app) -> String:
	return str(app.modal.get_meta(SHOW_META, "idle")) if is_open(app) else "idle"

static func static_mode(app) -> bool:
	return is_open(app) and (bool(app.view.reduced_motion) or bool(app.modal.get_meta(STATIC_META, false)))

static func open(app, site: String = "board", from_calendar: bool = false) -> void:
	var cue_event := "host" if site == "host" else ("board" if site == "board" else "panel")
	var kind := kind_of(site)
	site = str(kind[0])
	var body: VBoxContainer = app._open_modal(title(), false, true)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.hide()
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(SITE_META, site)
	app.modal.set_meta(SPOT_META, str(kind[1]))
	app.modal.set_meta(CALENDAR_META, from_calendar)
	app.modal.set_meta(SHOW_META, "idle")
	app.modal.set_meta(STATIC_META, false)
	body.add_theme_constant_override("separation", 3 if site == "board" else 6)
	_label(app, body, "MagongStatus", 18, false)
	match site:
		"board":
			var row := HBoxContainer.new()
			row.name = "MagongHostRow"
			row.add_theme_constant_override("separation", 10)
			body.add_child(row)
			var portrait := TextureRect.new()
			portrait.name = "MagongHostPortrait"
			portrait.custom_minimum_size = Vector2(48, 48)
			portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			row.add_child(portrait)
			var talk := VBoxContainer.new()
			talk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(talk)
			_label(app, talk, "MagongHostName", 16, false)
			_label(app, talk, "MagongHostLine", 15, true)
			_label(app, body, "MagongSchedule", 14, true)
			var pal := HBoxContainer.new()
			pal.name = "MagongPaletteRow"
			pal.add_theme_constant_override("separation", 6)
			body.add_child(pal)
			for i in 3:
				var sw := TextureRect.new()
				sw.name = "MagongSwatch%d" % i
				sw.custom_minimum_size = Vector2(28, 28)
				sw.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				sw.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				sw.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				pal.add_child(sw)
			var pal_line := _label(app, pal, "MagongPaletteLine", 15, false)
			pal_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pal_line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_label(app, body, "MagongNights", 14, true)
			_label(app, body, "MagongLog", 14, true)
			_label(app, body, "MagongKeepsake", 14, true)
			var links := _flow(body, "MagongLinks")
			_button(app, links, "MagongSource", "資料來源", _open_source)
			_label(app, body, "MagongNote", 12, true)
		"watch":
			_label(app, body, "MagongWatchLine", 16, false)
			var acts := _flow(body, "MagongWatchActions")
			_button(app, acts, "MagongWatch", "看花火", _send_watch.bind(app))
			var box := VBoxContainer.new()
			box.name = "MagongShowBox"
			box.add_theme_constant_override("separation", 6)
			body.add_child(box)
			var view := ShowView.new()
			view.burst.connect(_on_burst.bind(app))
			view.finished.connect(_on_finished.bind(app))
			box.add_child(view)
			_label(app, box, "MagongShowLine", 15, true)
			var sacts := _flow(box, "MagongShowActions")
			_button(app, sacts, "MagongShowSkip", "略過", _skip_show.bind(app))
			_button(app, sacts, "MagongShowReplay", "重播", _replay_show.bind(app))
			_button(app, sacts, "MagongShowStatic", "靜態畫面", _toggle_static.bind(app))
			_button(app, sacts, "MagongShowBack", "返回", _back.bind(app))
		"stall":
			var dialogue := HBoxContainer.new()
			dialogue.add_theme_constant_override("separation", 12)
			body.add_child(dialogue)
			var portrait := TextureRect.new()
			portrait.name = "MagongStallPortrait"
			portrait.custom_minimum_size = Vector2(56, 56)
			portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			var sprites: Variant = art()
			if sprites != null:
				portrait.texture = as_texture(sprites.call("stall_portrait", _spot(app)))
			dialogue.add_child(portrait)
			_label(app, dialogue, "MagongStallTalk", 15, true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var offer_card := PanelContainer.new()
			var rim := StyleBoxFlat.new()
			rim.bg_color = Color("efdfb9")
			rim.border_color = Color("c4a477")
			rim.set_border_width_all(1)
			rim.content_margin_left = 10
			rim.content_margin_right = 10
			rim.content_margin_top = 5
			rim.content_margin_bottom = 5
			offer_card.add_theme_stylebox_override("panel", rim)
			body.add_child(offer_card)
			var item_row := HBoxContainer.new()
			item_row.name = "MagongStallItemRow"
			item_row.add_theme_constant_override("separation", 8)
			offer_card.add_child(item_row)
			var item_icon := TextureRect.new()
			item_icon.name = "MagongStallIcon"
			item_icon.custom_minimum_size = Vector2(40, 40)
			item_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			item_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			item_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			item_row.add_child(item_icon)
			var item_line := _label(app, item_row, "MagongStallItem", 17, false)
			item_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			item_line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_label(app, body, "MagongStallWallet", 15, true)
			_label(app, body, "MagongStallClosed", 15, false)
			var stall_acts := _flow(body, "MagongStallActions")
			_button(app, stall_acts, "MagongStallBuy", "買一份", _send_buy.bind(app))
		_:
			var rack_row := HBoxContainer.new()
			rack_row.add_theme_constant_override("separation", 8)
			body.add_child(rack_row)
			var cur := TextureRect.new()
			cur.name = "MagongRackIcon"
			cur.custom_minimum_size = Vector2(32, 32)
			cur.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			cur.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			cur.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			rack_row.add_child(cur)
			var rack_line := _label(app, rack_row, "MagongRackLine", 17, false)
			rack_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rack_line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_label(app, body, "MagongRackHint", 15, true)
			var colors := _flow(body, "MagongColors")
			for c in Rules.COLORS:
				_button(app, colors, "MagongColor_%s" % c, str(Rules.COLOR_NAMES[c]), _send_color.bind(app, c))
	_label(app, body, "MagongResult", 16, false)
	_play(app, cue_for(cue_event, app))
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.bind(app, true).call_deferred()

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
	if id.begins_with("MagongColor_"):
		b.icon = color_icon(id.trim_prefix("MagongColor_"))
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

static func _play(app, cue: String, delay: float = 0.0) -> void:
	if not is_instance_valid(app) or app.sound == null or cue == "":
		return
	if delay > 0.0:
		app.get_tree().create_timer(delay).timeout.connect(_play.bind(app, cue))
		return
	app.sound.play_cue(cue)

# ------------------------------------------------------------------ actions --

static func _send_color(app, color: String) -> void:
	_submit(app, extra_for("light", _site(app), color))

static func _send_watch(app) -> void:
	if not is_open(app) or _site(app) != "watch":
		return
	var phase := phase_of(app.session.snapshot)
	_submit(app, extra_for("watch", _spot(app)))
	# 短片不依賴伺服器答覆：任何人在花火時段都能看。
	if phase == "show":
		_start_show(app)

static func _send_buy(app) -> void:
	if not is_open(app) or _site(app) != "stall":
		return
	_submit(app, Rules.buy_extra(_spot(app)))

static func _open_source() -> void:
	OS.shell_open(Rules.SOURCE_URL)

static func _submit(app, extra: String) -> void:
	if not is_open(app) or app.modal.has_meta(PENDING):
		return
	if not allowed(app.session.snapshot, extra, _site(app), _spot(app)):
		refresh(app)
		return
	var sequence: int = app.session.counter + 1
	app.modal.set_meta(PENDING, sequence)
	app.modal.set_meta(PAYLOAD, extra)
	app.modal.set_meta(PRE_META, _pre_state(app.session.snapshot, extra))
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
	var l := _node(app, "MagongResult") as Label
	if l != null:
		l.text = text
		l.visible = text != ""
		l.add_theme_color_override("font_color", GOOD if ok else BAD)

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

static func _pre_state(s: Dictionary, extra: String) -> Dictionary:
	var site := extra.get_slice(":", 1)
	return {"color": str(lantern_of(s, site).get("color", "")) if lantern_of(s, site).get("lit", false) else "", "keepsake": bool(own_of(s).get("keepsake", false))}

## 伺服器通知只帶 {ok, message}：事件由按下的按鈕、成功與否與送出前的狀態推得。
static func _event_for(payload: String, ok: bool, pre: Dictionary, message: String) -> String:
	if not ok:
		return "hint"
	match payload.get_slice(":", 0):
		"light": return "change" if str(pre.get("color", "")) != "" else "light"
		"watch": return "keepsake" if (not bool(pre.get("keepsake", false)) and message.contains(Rules.REWARD_NAME)) else "watch"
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
	if payload.begins_with(Rules.BUY_PREFIX):
		_play(app, "reward" if ok else "notice")
	else:
		_play(app, cue_for(_event_for(payload, ok, pre, message), app))
	refresh(app)

static func refresh_open(app) -> void:
	if is_open(app):
		refresh(app)

# --------------------------------------------------------------------- show --

static func _view(app) -> Control:
	return _node(app, "MagongShowView")

static func _start_show(app) -> void:
	if not is_open(app) or _site(app) != "watch":
		return
	var view := _view(app) as ShowView
	if view == null:
		return
	view.palette = palette_of(app.session.snapshot)
	view.static_frame = static_mode(app)
	if view.static_frame:
		view.stop()
		app.modal.set_meta(SHOW_META, "ended")
		_play(app, cue_for("burst", app))
	else:
		app.modal.set_meta(SHOW_META, "playing")
		view.start()
	refresh(app)

static func _on_burst(index: int, app) -> void:
	if is_open(app) and show_state(app) == "playing" and index in SHOW_BUTTON_COUNT_CUES:
		_play(app, cue_for("burst", app))

static func _on_finished(app) -> void:
	if is_open(app) and show_state(app) == "playing":
		app.modal.set_meta(SHOW_META, "ended")
		refresh(app)

static func _skip_show(app) -> void:
	if not is_open(app) or show_state(app) != "playing":
		return
	var view := _view(app) as ShowView
	if view != null:
		view.stop()
		view.static_frame = true
		view.queue_redraw()
	app.modal.set_meta(SHOW_META, "ended")
	_play(app, cue_for("skip", app))
	refresh(app)

static func _replay_show(app) -> void:
	if not is_open(app) or show_state(app) != "ended":
		return
	_play(app, cue_for("replay", app))
	_start_show(app)

static func _toggle_static(app) -> void:
	if not is_open(app):
		return
	app.modal.set_meta(STATIC_META, not bool(app.modal.get_meta(STATIC_META, false)))
	var view := _view(app) as ShowView
	if view != null:
		view.static_frame = static_mode(app)
		if view.static_frame and show_state(app) == "playing":
			view.stop()
			app.modal.set_meta(SHOW_META, "ended")
		view.queue_redraw()
	refresh(app)

static func _back(app) -> void:
	if not is_open(app):
		return
	var view := _view(app) as ShowView
	if view != null:
		view.stop()
	app.modal.set_meta(SHOW_META, "idle")
	refresh(app)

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
	var phase := str(pub.get("phase", ""))
	var res := _node(app, "MagongResult") as Label
	if res != null:
		res.text = str(app.modal.get_meta(RESULT_META, ""))
		res.visible = res.text != ""
	var line := str(PHASE_LINES.get(phase, NO_VIEW)) if not pub.is_empty() else NO_VIEW
	match site:
		"board":
			_text(app, "MagongStatus", line)
			var info := Host.visit(pub if not pub.is_empty() else {"year": 1, "phase": "upcoming"})
			var talk: Array = info.lines
			var year := maxi(1, int(pub.get("year", 1)))
			_text(app, "MagongHostName", "%s　（%s）" % [str(info.name), "遊戲年 %d" % year])
			_text(app, "MagongHostLine", "\n".join(talk))
			_set_portrait(app, str(info.id))
			_text(app, "MagongSchedule", SCHEDULE)
			var colors := palette_of(s)
			for i in 3:
				var sw := _node(app, "MagongSwatch%d" % i) as TextureRect
				if sw != null:
					sw.texture = color_icon(str(colors[i]))
			_text(app, "MagongPaletteLine", ("今晚的燈色：%s" if bool(pub.get("festival", false)) else "最近一晚的燈色：%s") % palette_text(colors) if not pub.is_empty() else "")
			_text(app, "MagongNights", "\n".join([night_line(pub, "16"), night_line(pub, "17")]) if not pub.is_empty() else "")
			var lines := log_lines(own)
			_text(app, "MagongLog", "我的花火手帳\n%s" % "\n".join(lines) if not lines.is_empty() else "我的花火手帳：還沒有記錄，花火時段到岸邊觀景處看一場吧。")
			_text(app, "MagongKeepsake", "港灣小燈：已收下" if bool(own.get("keepsake", false)) else "港灣小燈：第一次在岸邊看完花火時送你")
			_text(app, "MagongNote", NOTE)
			_vis(app, "MagongSource", true, pending)
		"stall":
			var offer := Rules.stall_offer(_spot(app), maxi(1, int(pub.get("year", 1))))
			var open_now := stall_open(s)
			_text(app, "MagongStatus", "%s　攤主：%s" % [str(offer.get("name", "")), str(offer.get("vendor", ""))])
			_text(app, "MagongStallTalk", "\n".join(offer.get("dialogue", [])))
			var item := str(offer.get("item", ""))
			_text(app, "MagongStallItem", "%s　%d 鈴幣" % [item_name(item), int(offer.get("price", 0))])
			var stall_icon := _node(app, "MagongStallIcon") as TextureRect
			if stall_icon != null:
				stall_icon.texture = Items.icon(item)
			_text(app, "MagongStallWallet", "持有鈴幣　%d" % wallet_of(app))
			_text(app, "MagongStallClosed", "" if open_now else Rules.STALL_CLOSED)
			_vis(app, "MagongStallActions", open_now)
			_vis(app, "MagongStallBuy", open_now, pending or not allowed(s, Rules.buy_extra(_spot(app)), site, _spot(app)))
		"watch":
			var spot := _spot(app)
			var state := show_state(app)
			var live := state != "idle"
			_text(app, "MagongStatus", "" if live else line)
			var hint := watch_hint(phase)
			var watch_prompt := NO_VIEW if pub.is_empty() else "岸邊觀景處　%s" % (hint if hint != "" else "按下去看今晚的花火。")
			_text(app, "MagongWatchLine", "" if live else watch_prompt)
			_vis(app, "MagongWatchActions", not live)
			_vis(app, "MagongWatch", not live, pending or not allowed(s, extra_for("watch", spot), site, spot))
			_vis(app, "MagongShowBox", live)
			var st := static_mode(app)
			_text(app, "MagongShowLine", "靜態夜景：今晚的花火是%s。" % palette_text(palette_of(s)) if st else ("花火正在海上綻放…" if state == "playing" else "花火結束了。想再看一次就按重播。"))
			_vis(app, "MagongShowSkip", state == "playing")
			_vis(app, "MagongShowReplay", state == "ended")
			_vis(app, "MagongShowStatic", live and not bool(app.view.reduced_motion))
			var tog := _node(app, "MagongShowStatic") as Button
			if tog != null:
				tog.text = "播放動畫" if bool(app.modal.get_meta(STATIC_META, false)) else "靜態畫面"
			_vis(app, "MagongShowBack", live)
			var view := _view(app) as ShowView
			if view != null:
				view.static_frame = st
				view.queue_redraw()
		_:
			var lantern := lantern_of(s, site)
			var color := str(lantern.get("color", ""))
			var lit := bool(lantern.get("lit", false))
			_text(app, "MagongStatus", "%s　%s" % [str(Rules.SITE_LABELS.get(site, "")), line])
			if lit and color in Rules.COLORS:
				_text(app, "MagongRackLine", "目前燈色：%s　幫忙的人：%d" % [str(Rules.COLOR_NAMES[color]), int(lantern.get("helpers", 0))])
			else:
				_text(app, "MagongRackLine", "這串燈還沒有人掛，花火裡先以暖金示範。" if not pub.is_empty() else NO_VIEW)
			var icon := _node(app, "MagongRackIcon") as TextureRect
			if icon != null:
				icon.texture = color_icon(color if lit and color in Rules.COLORS else Rules.DEFAULT_COLOR)
				icon.modulate = Color(1, 1, 1, 1.0 if lit else 0.5)
			_text(app, "MagongRackHint", rack_hint(phase) if not pub.is_empty() else "")
			for c in Rules.COLORS:
				var b := _node(app, "MagongColor_%s" % c) as Button
				if b != null:
					b.visible = true
					b.disabled = pending or not allowed(s, extra_for("light", site, str(c)), site)
					b.modulate = Color(0.85, 1.0, 0.85, 1.0) if (lit and color == c) else Color(1, 1, 1, 1)
	app._layout_preview.call_deferred()
	_focus(app)

static func _set_portrait(app, id: String) -> void:
	var t := _node(app, "MagongHostPortrait") as TextureRect
	if t == null:
		return
	var a: Variant = art()
	var tex: Texture2D = null
	if a != null and a.has_method("host_portrait"):
		tex = as_texture(a.call("host_portrait", id))
	t.texture = tex if tex != null else _swatch(Color("c49a7a") if id == "captain" else Color("d87a6a"), 48)

static func _focus(app, force: bool = false) -> void:
	if not is_open(app):
		return
	if not force:
		var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
		if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
			return
	for b in app.modal.find_children("Magong*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return
	# 打烊時沒有 Magong 按鈕可選：焦點給關閉鈕，手把仍能離開。
	for b in app.modal.find_children("*", "Button", true, false):
		var close := b as Button
		if close.text.begins_with("關閉") and close.is_visible_in_tree() and not close.disabled and close.focus_mode == Control.FOCUS_ALL:
			close.grab_focus()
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

static func _swatch(color: Color, px: int = 24) -> Texture2D:
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	img.fill(color)
	return ImageTexture.create_from_image(img)

## 燈色圖示：美術檔到位用 lantern_icon，否則純色方塊。
static func color_icon(color: String) -> Texture2D:
	var a: Variant = art()
	if a != null and a.has_method("lantern_icon"):
		var tex := as_texture(a.call("lantern_icon", color))
		if tex != null:
			return tex
	return _swatch(Rules.COLOR_RGB.get(color, Rules.COLOR_RGB[Rules.DEFAULT_COLOR]))
