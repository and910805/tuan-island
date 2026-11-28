extends RefCounted
## 府城七夕祝福小街的操作面板。規則在 fucheng_qixi_day.gd，這裡只讀兩份快照：
##   Rules.VIEW_KEY（只在五條港小街內，自己的今年狀態）與 Rules.JOURNAL_KEY（全域，自己的手帳）。
## 動作一律送 Rules.ACTION，extra 為 "paper:<color>"、"tea"、"watch"，座標是對應地標格（Street.SITES）。
## open(app, site, from_calendar)：site ∈ guide / paper / tea / stage。open_journal(app, back) 是選配手帳。
## 小演出（3 拍，Rules.episode(year)）用 res://assets/fucheng/qixi-scene.png（同一張橫幅，左半＝第一位少年、右半＝第二位）裁切；
## 減少動態（app.view.reduced_motion）時把三拍並排，方便自行閱讀。
const Rules = preload("res://scripts/fucheng_qixi_day.gd")
const Street = preload("res://scripts/fucheng_blessing_street.gd")
const Procession = preload("res://scripts/fucheng_qixi_procession.gd")
const Art = preload("res://scripts/inventory_item_art.gd")
const SCENE = preload("res://assets/fucheng/qixi-scene.png")
const REWARD_ICON = preload("res://assets/fucheng/blessing.png")

const ACTION := Rules.ACTION
const KEY := Rules.VIEW_KEY
const JOURNAL_KEY := Rules.JOURNAL_KEY
const LAYOUT := "fucheng_blessing_street"   # 與 FuchengUI.LAYOUT 相同，由 FuchengUI.layout 轉交

const SITE_META := "fq_site"
const PENDING := "fq_pending"
const PAYLOAD := "fq_payload"
const RESULT_META := "fq_result"
const SERVE_META := "fq_serve"
const REWARD_META := "fq_reward"
const PREVIEW_META := "fq_preview"
const SOURCE_META := "fq_source"
const BACK_META := "fq_back"
const PENDING_TIMEOUT := 8.0

const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"
const NO_VIEW := "七夕祝福小街的資料還沒到，請稍等一下再打開。"
const SCHEDULE := "夏 14 日 15:00–21:30 開張，17:30–18:30 小演出（紙或茶要在演出前選）\n秋 1 日 10:00–17:00 補做：只補選紙或茶，沒有演出"
const INK := Color("5a3a22")
const GOOD := Color("3e664b")
const BAD := Color("9c4b32")
const PAPER_COLORS := {"peach": Color("f2a89b"), "jade": Color("86c3a0"), "gold": Color("e3b653"), "indigo": Color("56649f")}
const SERVES := {"grandma": "阿嬤", "parents": "爸媽", "siblings": "弟妹"}
const SERVE_ORDER := ["grandma", "parents", "siblings"]
const SITE_TITLES := {"guide": "七夕祝福小街", "paper": "祝福紙桌", "tea": "免費茶席", "stage": "巷口小舞台"}
const LIVE_PHASES := ["invite", "open", "catchup"]
const MAX_REPLAYS := 9

## 兩位會走動的主持人（小棠、阿澄）。位置只由另檔 fucheng_qixi_procession.gd 的 cast(snapshot, still) 決定；
## 這裡只把它包成 E 點與一段短對話，對話永遠不送任何站點動作（只指路＋打開周邊地圖）。
## 互動點 key = HOST_PREFIX + id（刻意不以 Street.POINT_PREFIX 開頭，避免被當成地標站）。
const HOST_PREFIX := "fucheng_qixi_host:"
const HOST_IDS := ["xiaotang", "acheng"]
## 比地標的 Street.REACH（2.4）短：走過身邊才會成為 E 對象；呼叫端一律最後才 merge，等距時保留原本的地標。
const HOST_REACH := 1.8
## 各自的攤子：小棠想擺茶席、阿澄想教折紙。
const HOST_META := "fq_host"
const HOST_DEST_META := "fq_host_dest"

# ------------------------------------------------------------------ drawing --

## 一份折好的紙（方勝）：同色、折角與折痕，點擊前就能預覽顏色。
class PaperSwatch extends Control:
	var color := Color("f2a89b")
	var hot := false

	func _init() -> void:
		custom_minimum_size = Vector2(72, 72)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_hot(value: bool) -> void:
		hot = value
		queue_redraw()

	func _draw() -> void:
		var s := minf(size.x, size.y)
		if s < 8.0:
			return
		var o := Vector2((size.x - s) * 0.5, (size.y - s) * 0.5)
		var m := s * 0.12
		var r := Rect2(o + Vector2(m, m), Vector2(s - m * 2.0, s - m * 2.0))
		draw_rect(Rect2(r.position + Vector2(3, 3), r.size), Color(0, 0, 0, 0.18))
		draw_rect(r, color)
		var fold := r.size.x * 0.34
		var corner := r.position + Vector2(r.size.x, 0)
		draw_colored_polygon(PackedVector2Array([corner, corner + Vector2(-fold, 0), corner + Vector2(0, fold)]), color.lightened(0.35))
		draw_line(corner + Vector2(-fold, 0), corner + Vector2(0, fold), color.darkened(0.25), 1.0)
		var mid := r.get_center()
		draw_line(Vector2(r.position.x, mid.y), Vector2(r.end.x, mid.y), color.darkened(0.12), 1.0)
		draw_line(Vector2(mid.x, r.position.y), Vector2(mid.x, r.end.y), color.darkened(0.12), 1.0)
		draw_rect(r, color.darkened(0.45), false, 3.0 if hot else 1.5)

## 同一張橫幅圖的裁切：左半或右半的少年（放大），或整張。圖不在時畫簡單底圖。
class SceneView extends Control:
	var tex: Texture2D = null
	var side := 0
	var beat := "portrait"
	var cover := false
	var zoom := 0.0
	var prop: Texture2D = null
	var name_text := ""

	func _init() -> void:
		custom_minimum_size = Vector2(0, 150)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_beat(b: String, s: int, z: float = 0.0) -> void:
		beat = b
		side = clampi(s, 0, 1)
		zoom = clampf(z, 0.0, 1.0)
		queue_redraw()

	func source_rect() -> Rect2:
		var w := float(tex.get_width())
		var h := float(tex.get_height())
		var r := Rect2(0, 0, w, h)
		var base := 1.0
		if beat != "tea_table" and beat != "whole":
			r = Rect2(w * 0.5 * float(side), 0, w * 0.5, h)
			if beat == "blessing":
				base = 0.78
		var shrink := base - 0.1 * zoom
		var sz := r.size * shrink
		return Rect2(r.get_center() - sz * 0.5, sz)

	func _draw() -> void:
		if size.x < 8.0 or size.y < 8.0:
			return
		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, Color("efe2c0"))
		if tex != null:
			var src := source_rect()
			var k := maxf(size.x / src.size.x, size.y / src.size.y) if cover else minf(size.x / src.size.x, size.y / src.size.y)
			var d := src.size * k
			draw_texture_rect_region(tex, Rect2((size - d) * 0.5, d), src)
		else:
			draw_rect(Rect2(0, 0, size.x, size.y * 0.6), Color("c9dde0"))
			draw_rect(Rect2(0, size.y * 0.6, size.x, size.y * 0.4), Color("b58b62"))
			var font := ThemeDB.fallback_font
			if font != null and name_text != "":
				draw_string(font, Vector2(0, size.y * 0.55), name_text, HORIZONTAL_ALIGNMENT_CENTER, size.x, int(minf(size.y * 0.4, 44.0)), INK)
		if prop != null:
			var p := minf(44.0, size.y * 0.4)
			draw_texture_rect(prop, Rect2(size.x - p - 8.0, size.y - p - 8.0, p, p), false)
		draw_rect(rect, Color("8a5a36"), false, 2.0)

## 3 拍小演出：自動換拍（可跳過、重播）；減少動態時三拍直接排成靜態畫面。
class StoryPlayer extends VBoxContainer:
	const BEAT_SECONDS := 3.8
	var year := 1
	var beats: Array = []
	var snap := false
	var index := 0
	var elapsed := 0.0
	var playing := false
	var side := 0
	var scene_tex: Texture2D = null
	var prop_tea: Texture2D = null
	var prop_paper: Texture2D = null
	var view: SceneView = null
	var caption: Label = null
	var dots: Label = null

	func setup(app, y: int, still: bool, scene: Texture2D, tea: Texture2D, paper: Texture2D) -> void:
		for child in get_children():
			remove_child(child)
			child.queue_free()
		year = y
		snap = still
		scene_tex = scene
		prop_tea = tea
		prop_paper = paper
		beats = Rules.episode(year)
		var pid: String = str(Rules.protagonist_for_year(year).get("id", ""))
		side = 0
		for i in Rules.PROTAGONISTS.size():
			if str(Rules.PROTAGONISTS[i].get("id", "")) == pid:
				side = clampi(i, 0, 1)
		add_theme_constant_override("separation", 6)
		set_process(false)
		if snap:
			var panels := HBoxContainer.new()
			panels.add_theme_constant_override("separation", 10)
			add_child(panels)
			for i in beats.size():
				var card := VBoxContainer.new()
				card.name = "FqStill%d" % i
				card.add_theme_constant_override("separation", 3)
				card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				panels.add_child(card)
				var v := _make_view(str(beats[i].get("beat", "")), 142.0)
				v.name = "FqStillView%d" % i
				card.add_child(v)
				var cap: Label = app.label(str(beats[i].get("text", "")), 16)
				cap.name = "FqStillCaption%d" % i
				cap.add_theme_color_override("font_color", INK)
				card.add_child(cap)
			index = maxi(0, beats.size() - 1)
			playing = false
			return
		view = _make_view("portrait", 252.0)
		view.name = "FqStoryView"
		add_child(view)
		caption = app.label("", 18)
		caption.name = "FqStoryCaption"
		caption.add_theme_color_override("font_color", INK)
		add_child(caption)
		dots = app.label("", 14)
		dots.name = "FqStoryDots"
		add_child(dots)
		play()

	func _make_view(beat: String, height: float) -> SceneView:
		var v := SceneView.new()
		v.tex = scene_tex
		v.cover = true
		v.custom_minimum_size = Vector2(0, height)
		v.name_text = str(Rules.protagonist_for_year(year).get("name", ""))
		v.set_beat(beat, side)
		v.prop = prop_tea if beat == "tea_table" else (prop_paper if beat == "blessing" else null)
		return v

	func play() -> void:
		index = 0
		elapsed = 0.0
		playing = not snap and not beats.is_empty()
		set_process(playing)
		_show()

	func _process(delta: float) -> void:
		advance(delta)

	func advance(dt: float) -> void:
		if not playing:
			return
		elapsed += dt
		if view != null:
			view.zoom = clampf(elapsed / BEAT_SECONDS, 0.0, 1.0)
			view.queue_redraw()
		if elapsed >= BEAT_SECONDS:
			elapsed = 0.0
			if index < beats.size() - 1:
				index += 1
			else:
				playing = false
				set_process(false)
			_show()

	func _show() -> void:
		if snap or view == null or beats.is_empty():
			return
		var beat: Dictionary = beats[clampi(index, 0, beats.size() - 1)]
		var kind := str(beat.get("beat", ""))
		view.prop = prop_tea if kind == "tea_table" else (prop_paper if kind == "blessing" else null)
		view.set_beat(kind, side, 0.0 if not playing else view.zoom)
		caption.text = str(beat.get("text", ""))
		var marks := PackedStringArray()
		for i in beats.size():
			marks.append("●" if i == index else "○")
		dots.text = "　".join(marks) + ("　（演出結束）" if not playing and index == beats.size() - 1 else "")

# ------------------------------------------------------------ pure helpers --

static func _dict(v: Variant) -> Dictionary:
	return v if v is Dictionary else {}

static func _hhmm(minute: int) -> String:
	return "%02d:%02d" % [posmod(floori(float(minute) / 60.0), 24), posmod(minute, 60)]

## 自己的狀態合併即時時鐘：沒有 VIEW_KEY 就是「不在祝福小街」，回傳 {}。
static func view_of(s: Dictionary) -> Dictionary:
	var own: Dictionary = _dict(s.get(KEY, {}))
	if own.is_empty():
		return {}
	var now := float(s.get("time", 0.0))
	var live: Dictionary = Rules.public_view({}, now)
	var out := own.duplicate()
	for k in ["phase", "minute", "year", "can_write", "show", "pick_open"]:
		out[k] = live[k]
	out["time"] = now
	return out

static func journal_of(s: Dictionary) -> Dictionary:
	return _dict(s.get(JOURNAL_KEY, {}))

static func day_of(v: Dictionary) -> int:
	return posmod(floori(float(v.get("time", 0.0)) / float(Rules.DAY_MINUTES)), Rules.YEAR_DAYS)

## 平日保留街區導覽，請帖、開街和補做期間才換成會場操作。
static func routes(app) -> bool:
	if not is_instance_valid(app) or app.session == null:
		return false
	var v := view_of(app.session.snapshot)
	if v.is_empty():
		return false
	return str(v.get("phase", "")) in LIVE_PHASES

## 現在這個時間做這個動作行不行；回傳空字串表示可以，否則是溫和的原因（與規則同一句話）。
static func precheck(v: Dictionary, verb: String) -> String:
	if v.is_empty():
		return NO_VIEW
	var phase := str(v.get("phase", ""))
	var minute := int(v.get("minute", 0))
	var clock := "（現在 %s）" % _hhmm(minute)
	if not bool(v.get("can_write", false)):
		return Rules.NOT_OPEN + clock
	if verb == "watch":
		if phase == "catchup":
			return Rules.NO_SCENE_CATCHUP
		if minute < Rules.SCENE_MINUTE:
			return Rules.NO_SCENE + clock
		if minute >= Rules.SCENE_END:
			return Rules.SCENE_OVER
		if bool(v.get("watched", false)):
			return Rules.ALREADY_WATCHED
		return ""
	if str(v.get("pick", "")) != "":
		return Rules.ALREADY_PICKED
	if not bool(v.get("pick_open", false)):
		return Rules.PICK_CLOSED
	return ""

static func extra_for(verb: String, arg: String = "") -> String:
	return "paper:%s" % arg if verb == "paper" else verb

static func status_line(v: Dictionary) -> String:
	if v.is_empty():
		return NO_VIEW
	var phase := str(v.get("phase", ""))
	var minute := int(v.get("minute", 0))
	var day := day_of(v)
	var now := "現在 %s・" % _hhmm(minute)
	var catchup := "秋 1 日 10:00–17:00 可以補選紙或茶（沒有演出）。"
	match phase:
		"upcoming":
			return now + "七夕祝福小街還沒開張，夏 14 日 15:00 開張。"
		"invite":
			var when := "今天 15:00" if day == Rules.MAIN_DAY else "明天 15:00"
			return now + "小街準備中，%s開張，17:30 有小演出。" % when
		"open":
			if bool(v.get("show", false)):
				return now + "巷口正在演出，18:30 結束。紙和茶可在秋 1 日補做。"
			if minute < Rules.SCENE_MINUTE:
				return now + "摺紙或奉茶請在 17:30 前完成。巷口演出也在那時開始。"
			return now + "演出結束了，小街開到 21:30。" + catchup
		"catchup":
			return now + "補做日 10:00–17:00：可以補選紙或茶，今天沒有小演出。"
	if day == Rules.MAIN_DAY or (day == Rules.CATCHUP_DAY and minute < Rules.CATCHUP_OPEN):
		return now + "今天收攤了。" + catchup
	return now + Rules.guide_line("closed", int(v.get("year", 1)))

static func side_for(id: String) -> int:
	for i in Rules.PROTAGONISTS.size():
		if str(Rules.PROTAGONISTS[i].get("id", "")) == id:
			return clampi(i, 0, 1)
	return 0

# -------------------------------------------------------------------- hosts --

static func host_profile(id: String) -> Dictionary:
	for p in Rules.PROTAGONISTS:
		if str(p.get("id", "")) == id:
			return (p as Dictionary).duplicate()
	return {}

## 互動點：只收 HOST_REACH 內、位置合法的主持人。hosts 是 world_view.fucheng_hosts() 的結果。
static func host_points(hosts: Dictionary, position: Vector2) -> Dictionary:
	var out := {}
	for id: String in HOST_IDS:
		var host: Dictionary = _dict(hosts.get(id, {}))
		var at: Variant = host.get("position")
		if not (at is Vector2) or not (at as Vector2).is_finite():
			continue
		if position.distance_to(at) <= HOST_REACH:
			out[HOST_PREFIX + id] = at
	return out

## 唯一的指路目標（Street.SITES 的 key）：自己的攤子，或該去巷口小舞台的時候指小舞台。
static func host_destination(v: Dictionary, id: String) -> String:
	var stall := str(Procession.ACTORS.get(id, {}).get("stall_site", "guide"))
	if str(v.get("phase", "")) != "open":
		return stall
	var minute := int(v.get("minute", 0))
	var picked := str(v.get("pick", "")) != ""
	var watched := bool(v.get("watched", false))
	if bool(v.get("show", false)):
		return stall if watched else "stage"
	if minute < Rules.SCENE_MINUTE and picked:
		return "stage"
	return stall

## 對話文字：{"greeting","timing","follow","memory","pointer","dest"}。純函式，給 UI 與測試用。
## follow：這位是去年的主角時，說 Rules.follow_up 的具體近況；memory：玩家去年對這位做過的事（手帳 trail）。
static func host_lines(v: Dictionary, journal: Dictionary, id: String) -> Dictionary:
	var me := host_profile(id)
	var year := int(v.get("year", 1))
	var star: Dictionary = Rules.protagonist_for_year(year)
	var is_star := str(star.get("id", "")) == id
	var stall := str(Procession.ACTORS.get(id, {}).get("stall_site", "guide"))
	var stall_name := str(Street.SITE_LABELS.get(stall, ""))
	var out := {"greeting": "", "timing": "", "follow": "", "memory": "", "pointer": "", "dest": stall}
	if is_star:
		out.greeting = "今年輪到我站巷口。我%s。" % me.get("aspiration", "")
	elif year > 1:
		out.greeting = "去年是我，今年換%s。我在%s幫忙。" % [star.get("name", ""), stall_name]
	else:
		out.greeting = "今晚輪到%s上台。我先幫忙顧%s，明年就換我上場了。" % [star.get("name", ""), stall_name]
	var follow: Dictionary = Rules.follow_up(year)
	if bool(follow.get("has", false)) and str(follow.get("from", "")) == id:
		out.follow = "（近況）" + str(follow.get("text", ""))
	var trail: Array = journal.get("trail", []) if journal.get("trail", []) is Array else []
	for entry in trail:
		var e: Dictionary = _dict(entry)
		if int(e.get("year", 0)) != year - 1 or str(e.get("protagonist", "")) != id:
			continue
		match str(e.get("pick", "")):
			"paper":
				out.memory = "去年你折給我的%s祝福，我還夾在本子裡。" % e.get("color_name", "")
			"tea":
				out.memory = "去年你替家人端的那杯茶，我一直記得。"
			_:
				out.memory = "去年你站在小舞台旁看完我的演出，謝謝你。"
		break
	if v.is_empty():
		out.timing = NO_VIEW
	else:
		var phase := str(v.get("phase", ""))
		var minute := int(v.get("minute", 0))
		var picked := str(v.get("pick", "")) != ""
		var watched := bool(v.get("watched", false))
		var now := "現在 %s。" % _hhmm(minute)
		match phase:
			"upcoming", "invite":
				out.timing = now + "夏 14 日 15:00 開張，17:30 巷口有小演出。"
			"open":
				if bool(v.get("show", false)):
					out.timing = now + ("今年的演出你看過了，來攤子坐坐吧。" if watched else "小演出正在巷口小舞台，18:30 結束，空手來看就好。")
				elif minute < Rules.SCENE_MINUTE:
					var left := Rules.SCENE_MINUTE - minute
					if picked:
						out.timing = now + "你今年的紙或茶選好了。再 %d 分鐘，巷口小舞台開演。" % left
					else:
						out.timing = now + "紙或茶選一樣，要在 17:30 演出前（還有 %d 分鐘）。" % left
				else:
					out.timing = now + ("演出結束了，今年的心意收到了。" if picked else "演出結束了。秋 1 日 10:00–17:00 還能補選紙或茶。")
			"catchup":
				out.timing = now + ("今天是補做日，你今年已經選過了，來看看就好。" if picked else "補做到 17:00，紙或茶選一樣就好（今天沒有演出）。")
			_:
				out.timing = status_line(v)
	var dest := host_destination(v, id)
	out.dest = dest
	var dest_name := str(Street.SITE_LABELS.get(dest, ""))
	out.pointer = "→ 去%s（%s）" % [dest_name, "我的攤子" if dest == stall else "17:30–18:30 小演出"]
	return out

# ----------------------------------------------------------------- textures --

static func scene_texture() -> Texture2D:
	return SCENE

static func reward_texture() -> Texture2D:
	return REWARD_ICON

static func _icon_rect(id: String, px: int, tex: Texture2D) -> TextureRect:
	var t := TextureRect.new()
	t.name = id
	t.texture = tex
	t.custom_minimum_size = Vector2(px, px)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return t

static func static_mode(app) -> bool:
	return bool(app.view.reduced_motion)

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta(SITE_META)

static func _site(app) -> String:
	return str(app.modal.get_meta(SITE_META, "guide")) if is_open(app) else "guide"

static func _node(app, id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_instance_valid(app.modal) else null

static func _label(app, parent: Node, id: String, size: int, dim: bool = false) -> Label:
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
	b.custom_minimum_size = Vector2(0, 40)
	b.add_theme_font_size_override("font_size", 16)
	parent.add_child(b)
	return b

static func _flow(parent: Node, id: String) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.name = id
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 6)
	parent.add_child(f)
	return f

static func _text(app, id: String, value: String) -> void:
	var l := _node(app, id) as Label
	if l != null:
		l.text = value
		l.visible = value != ""

static func _vis(app, id: String, visible: bool, disabled: bool = false) -> void:
	var c := _node(app, id)
	if c == null:
		return
	c.visible = visible
	if c is Button:
		(c as Button).disabled = disabled

static func _play(app, cue: String = "action") -> void:
	if is_instance_valid(app) and app.sound != null:
		app.sound.play_cue(cue)

static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(620.0, bounds.x - 24.0)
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

static func _begin(app, title: String, site: String) -> VBoxContainer:
	var body: VBoxContainer = app._open_modal(title, false, true)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.hide()
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(SITE_META, site)
	body.add_theme_constant_override("separation", 8)
	return body

# --------------------------------------------------------------------- open --

static func open(app, site: String = "guide", from_calendar: bool = false) -> void:
	if not SITE_TITLES.has(site):
		site = "guide"
	var body := _begin(app, str(SITE_TITLES[site]), site)
	# 共同標頭：今年的少年像、現況、去年的近況。
	var head := HBoxContainer.new()
	head.name = "FqHead"
	head.add_theme_constant_override("separation", 10)
	body.add_child(head)
	var portrait := SceneView.new()
	portrait.name = "FqPortrait"
	portrait.cover = true
	portrait.custom_minimum_size = Vector2(84, 84)
	portrait.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	portrait.tex = scene_texture()
	head.add_child(portrait)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(words)
	_label(app, words, "FqProtagonist", 18)
	_label(app, words, "FqStatus", 15, true)
	_label(app, body, "FqFollowUp", 15, true)
	match site:
		"guide":
			_label(app, body, "FqSchedule", 14, true)
			_label(app, body, "FqProgress", 16)
			_label(app, body, "FqCounts", 14, true)
		"paper":
			_build_paper(app, body)
		"tea":
			_build_tea(app, body)
		"stage":
			_build_stage(app, body)
	var reward := HBoxContainer.new()
	reward.name = "FqReward"
	reward.add_theme_constant_override("separation", 8)
	body.add_child(reward)
	reward.add_child(_icon_rect("FqRewardIcon", 32, reward_texture()))
	var reward_text := _label(app, reward, "FqRewardText", 15)
	reward_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label(app, body, "FqResult", 16)
	var links := _flow(body, "FqLinks")
	_button(app, links, "FqJournal", "我的七夕手帳", open_journal.bind(app, open.bind(app, site, from_calendar)))
	if site == "guide":
		var map_button := _button(app, links, "FuchengAreaMap", "打開周邊地圖", app._map_menu.bind(Callable(), ""))
		map_button.custom_minimum_size = Vector2(0, 40)
	if from_calendar:
		_button(app, links, "FqBackToCalendar", "返回節慶曆", app._festival_calendar_open.bind(Rules.KEY))
	_play(app)
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.bind(app, true).call_deferred()

static func _build_paper(app, body: VBoxContainer) -> void:
	_label(app, body, "FqPaperHint", 15, true)
	var row := HBoxContainer.new()
	row.name = "FqPaperRow"
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(row)
	for c in Rules.COLORS:
		var card := VBoxContainer.new()
		card.name = "FqPaperCard_%s" % c
		card.add_theme_constant_override("separation", 4)
		row.add_child(card)
		var swatch := PaperSwatch.new()
		swatch.name = "FqPaperSwatch_%s" % c
		swatch.color = PAPER_COLORS[c]
		card.add_child(swatch)
		var pick := _button(app, card, "FqPaper_%s" % c, str(Rules.COLOR_NAMES[c]), _send.bind(app, "paper", c))
		pick.focus_entered.connect(_preview.bind(app, c))
		pick.mouse_entered.connect(_preview.bind(app, c))
	var done := HBoxContainer.new()
	done.name = "FqPaperDone"
	done.add_theme_constant_override("separation", 10)
	body.add_child(done)
	var big := PaperSwatch.new()
	big.name = "FqPaperDoneSwatch"
	big.custom_minimum_size = Vector2(88, 88)
	done.add_child(big)
	_label(app, done, "FqPaperDoneText", 16)

static func _build_tea(app, body: VBoxContainer) -> void:
	var feature := HBoxContainer.new()
	feature.name = "FqTeaFeature"
	feature.add_theme_constant_override("separation", 12)
	body.add_child(feature)
	feature.add_child(_icon_rect("FqTeaIcon", 56, Art.icon("tea_leaf")))
	_label(app, feature, "FqTeaHint", 15, true)
	_label(app, body, "FqServeLabel", 16)
	var serve := _flow(body, "FqServeRow")
	for id in SERVE_ORDER:
		var b := _button(app, serve, "FqServe_%s" % id, "給%s" % SERVES[id], _serve.bind(app, id))
		b.toggle_mode = true
	var acts := _flow(body, "FqTeaActions")
	_button(app, acts, "FqTeaPour", "端一杯免費的茶", _send.bind(app, "tea", ""))
	_label(app, body, "FqTeaDone", 16)

static func _build_stage(app, body: VBoxContainer) -> void:
	var scene := SceneView.new()
	scene.name = "FqStageScene"
	scene.custom_minimum_size = Vector2(0, 150)
	scene.tex = scene_texture()
	scene.beat = "whole"
	scene.name_text = "巷口小舞台"
	body.add_child(scene)
	_label(app, body, "FqStageNote", 15, true)
	var acts := _flow(body, "FqStageActions")
	_button(app, acts, "FqWatch", "站在旁邊看小演出", _send.bind(app, "watch", ""))
	_button(app, acts, "FqStoryReplay", "重看今年的小演出", _replay_today.bind(app))

# --------------------------------------------------------------- host talk --

## 走動主持人的短對話：插圖（同一張 qixi-scene 橫幅的左右半）、依時段的一句話、去年近況，
## 加上唯一一個指路按鈕（打開周邊地圖並標出實際目的地，返回鍵回到這段對話）。不送任何動作。
static func open_host(app, id: String) -> void:
	var person := host_profile(id)
	if person.is_empty():
		return
	var body := _begin(app, str(person.get("name", "")), "host")
	app.modal.set_meta(HOST_META, id)
	var head := HBoxContainer.new()
	head.name = "FqHostHead"
	head.add_theme_constant_override("separation", 10)
	body.add_child(head)
	var portrait := SceneView.new()
	portrait.name = "FqHostPortrait"
	portrait.cover = true
	portrait.custom_minimum_size = Vector2(96, 96)
	portrait.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	portrait.tex = scene_texture()
	portrait.name_text = str(person.get("name", ""))
	portrait.set_beat("portrait", side_for(id))
	head.add_child(portrait)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(words)
	_label(app, words, "FqHostGreeting", 17)
	_label(app, words, "FqHostTiming", 15, true)
	_label(app, body, "FqHostFollow", 15, true)
	_label(app, body, "FqHostMemory", 15, true)
	_label(app, body, "FqHostPointer", 16)
	var links := _flow(body, "FqHostLinks")
	_button(app, links, "FqHostMap", "在地圖上看", _host_map.bind(app, id))
	_button(app, links, "FqHostClose", "好，待會見", app._close_modal)
	_play(app, "action")
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.bind(app, true).call_deferred()

static func _refresh_host(app) -> void:
	var id := str(app.modal.get_meta(HOST_META, ""))
	var s: Dictionary = app.session.snapshot
	var lines := host_lines(view_of(s), journal_of(s), id)
	app.modal.set_meta(HOST_DEST_META, str(lines.dest))
	_text(app, "FqHostGreeting", str(lines.greeting))
	_text(app, "FqHostTiming", str(lines.timing))
	_text(app, "FqHostFollow", str(lines.follow))
	_text(app, "FqHostMemory", str(lines.memory))
	_text(app, "FqHostPointer", str(lines.pointer))
	var map_button := _node(app, "FqHostMap") as Button
	if map_button != null:
		map_button.text = "在地圖上看%s" % Street.SITE_LABELS.get(str(lines.dest), "")
	app._layout_preview.call_deferred()

## 打開本區周邊地圖並標出目的地；地圖標題列的返回鍵回到同一位主持人的對話。
static func _host_map(app, id: String) -> void:
	if not is_open(app):
		return
	var dest := str(app.modal.get_meta(HOST_DEST_META, "guide"))
	var person := host_profile(id)
	app._map_menu(open_host.bind(app, id), "返回%s" % person.get("name", ""))
	if is_instance_valid(app.map_view) and Street.SITES.has(dest) and app.map_view.has_method("highlight_festival"):
		app.map_view.highlight_festival(Street.SITES[dest])

# ------------------------------------------------------------------ actions --

static func _preview(app, color: String) -> void:
	if not is_open(app):
		return
	app.modal.set_meta(PREVIEW_META, color)
	_update_hint(app)
	for c in Rules.COLORS:
		var sw := _node(app, "FqPaperSwatch_%s" % c) as PaperSwatch
		if sw != null:
			sw.set_hot(c == color)

static func _serve(app, id: String) -> void:
	if not is_open(app):
		return
	app.modal.set_meta(SERVE_META, id)
	refresh(app)

static func _serve_id(app) -> String:
	var id := str(app.modal.get_meta(SERVE_META, ""))
	return id if SERVES.has(id) else str(SERVE_ORDER[0])

static func _result(app, text: String, ok: bool) -> void:
	if not is_open(app):
		return
	app.modal.set_meta(RESULT_META, [text, ok])
	var l := _node(app, "FqResult") as Label
	if l != null:
		l.text = text
		l.visible = text != ""
		l.add_theme_color_override("font_color", GOOD if ok else BAD)

static func _send(app, verb: String, arg: String) -> void:
	if not is_open(app) or app.modal.has_meta(PENDING):
		return
	var v := view_of(app.session.snapshot)
	var note := precheck(v, verb)
	if note != "":
		_result(app, note, false)
		refresh(app)
		return
	var extra := extra_for(verb, arg)
	var cell: Vector2i = Street.SITES[str(Rules.SITES_BY_VERB[verb])]
	var sequence: int = app.session.counter + 1
	app.modal.set_meta(PENDING, sequence)
	app.modal.set_meta(PAYLOAD, extra)
	if verb == "tea":
		app.modal.set_meta(SERVE_META, _serve_id(app))
	_result(app, "", true)
	if int(app.session.perform(ACTION, cell, extra)) == 0:
		_clear_pending(app, sequence)
		_result(app, DEFAULT_FAIL, false)
	else:
		app.get_tree().create_timer(PENDING_TIMEOUT).timeout.connect(_expire.bind(app, sequence))
	refresh(app)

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
	var message := str(result.get("message", "" if ok else DEFAULT_FAIL))
	var verb := payload.get_slice(":", 0)
	if ok and verb == "tea":
		message = message.replace("正在擺桌的家人", "正在擺桌的" + str(SERVES[_serve_id(app)]))
	_result(app, message, ok)
	if ok:
		match verb:
			"paper": _play(app, "journal_page")
			"tea": _play(app, "water_pour")
			"watch": _play(app, "ceramic_chime")
		if message.contains(Rules.REWARD_NAME):
			app.modal.set_meta(REWARD_META, true)
		if verb == "watch" and _site(app) == "stage":
			_start_story(app)
	refresh(app)

static func _start_story(app) -> void:
	var year := int(view_of(app.session.snapshot).get("year", 1))
	_open_story(app, year, open.bind(app, "stage", false))

static func _open_story(app, year: int, back: Callable) -> void:
	var person := Rules.protagonist_for_year(year)
	var body := _begin(app, "%s的七夕故事" % person.name, "story")
	var player := StoryPlayer.new()
	player.name = "FqStory"
	body.add_child(player)
	player.setup(app, year, static_mode(app), scene_texture(), Art.icon("tea_leaf"), reward_texture())
	var actions := _flow(body, "FqStoryActions")
	_button(app, actions, "FqStorySkip", "返回" if player.snap else "跳過／返回", back)
	if not player.snap:
		_button(app, actions, "FqStoryAgain", "再看一次", player.play)
	app._layout_preview.call_deferred()
	_focus.bind(app, true).call_deferred()

static func _replay_today(app) -> void:
	if is_open(app):
		_start_story(app)
		refresh(app)

static func refresh_open(app) -> void:
	if is_open(app):
		refresh(app)

# ------------------------------------------------------------------ updates --

static func _update_hint(app) -> void:
	var color := str(app.modal.get_meta(PREVIEW_META, ""))
	if not PAPER_COLORS.has(color):
		_text(app, "FqPaperHint", "挑一張免費的紙，把祝福摺起來。今年可以摺紙或奉茶，選一樣就好。")
		return
	_text(app, "FqPaperHint", "%s：點下去就用這一色折一份祝福。" % Rules.COLOR_NAMES[color])

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var site := _site(app)
	if site in ["journal", "story"]:
		return
	if site == "host":
		_refresh_host(app)
		return
	var v := view_of(s)
	var pending: bool = app.modal.has_meta(PENDING)
	var year := int(v.get("year", 1))
	var prot: Dictionary = Rules.protagonist_for_year(year)
	var portrait := _node(app, "FqPortrait") as SceneView
	if portrait != null:
		portrait.tex = scene_texture()
		portrait.name_text = str(prot.name)
		portrait.set_beat("portrait", side_for(str(prot.id)))
	_text(app, "FqProtagonist", "今年的少年：%s　%s" % [prot.name, prot.aspiration])
	_text(app, "FqStatus", status_line(v))
	var follow: Dictionary = _dict(v.get("follow_up", {}))
	_text(app, "FqFollowUp", "去年的%s：%s" % [follow.get("name", ""), follow.get("text", "")] if bool(follow.get("has", false)) else "")
	var saved: Variant = app.modal.get_meta(RESULT_META, ["", true])
	if saved is Array and (saved as Array).size() == 2 and not pending:
		_result(app, str(saved[0]), bool(saved[1]))
	var picked := str(v.get("pick", ""))
	var color := str(v.get("color", ""))
	var watched := bool(v.get("watched", false))
	var claimed := bool(app.modal.get_meta(REWARD_META, false))
	_vis(app, "FqReward", claimed)
	_text(app, "FqRewardText", "領到「%s」，已放進背包。" % Rules.REWARD_NAME)
	match site:
		"guide":
			_text(app, "FqSchedule", SCHEDULE)
			var parts := PackedStringArray()
			var pick_mark := "還沒選"
			if picked == "paper":
				pick_mark = "折了%s祝福" % v.get("color_name", "")
			elif picked == "tea":
				pick_mark = "幫家人端過茶"
			parts.append("紙或茶：%s" % pick_mark)
			parts.append("小演出：%s" % ("看過了" if watched else "還沒看"))
			if bool(v.get("reward_claimed", false)):
				parts.append("紀念品：已領")
			_text(app, "FqProgress", "今年　" + "　".join(parts))
			_text(app, "FqCounts", "今年小街：折紙 %d 份・端茶 %d 杯・看小演出 %d 人" % [int(v.get("papers", 0)), int(v.get("teas", 0)), int(v.get("watchers", 0))])
		"paper":
			_update_hint(app)
			var choosing := picked == ""
			_vis(app, "FqPaperRow", choosing)
			_vis(app, "FqPaperHint", choosing)
			for c in Rules.COLORS:
				_vis(app, "FqPaper_%s" % c, true, pending)
			_vis(app, "FqPaperDone", not choosing)
			if picked == "paper":
				var big := _node(app, "FqPaperDoneSwatch") as PaperSwatch
				if big != null and PAPER_COLORS.has(color):
					big.color = PAPER_COLORS[color]
					big.queue_redraw()
				_text(app, "FqPaperDoneText", "今年你折了一份%s祝福。\n紙和茶擇一，明年再來折。" % v.get("color_name", ""))
			elif picked == "tea":
				_text(app, "FqPaperDoneText", "今年你選了茶席的一杯茶，紙桌明年再來。")
		"tea":
			var choosing_tea := picked == ""
			_text(app, "FqTeaHint", "白瓷壺旁幾張矮凳。茶是現場免費的，端給誰先挑一位家人。" if choosing_tea else "")
			_text(app, "FqServeLabel", "這杯茶要端給誰？" if choosing_tea else "")
			var chosen := _serve_id(app)
			for id in SERVE_ORDER:
				var sb := _node(app, "FqServe_%s" % id) as Button
				if sb != null:
					sb.visible = choosing_tea
					sb.disabled = pending
					sb.set_pressed_no_signal(id == chosen)
			_vis(app, "FqServeRow", choosing_tea)
			_vis(app, "FqTeaPour", choosing_tea, pending)
			if picked == "tea":
				_text(app, "FqTeaDone", "備桌的家人喝到你端來的茶了。今年的心意已經送到。")
			elif picked == "paper":
				_text(app, "FqTeaDone", "今年你選了紙桌的%s祝福，茶明年再喝。" % v.get("color_name", ""))
			else:
				_text(app, "FqTeaDone", "")
		"stage":
			_text(app, "FqStageNote", "不用準備任何東西，空著手也能站在小舞台旁看。" + ("" if not watched else "（今年已看過）"))
			_vis(app, "FqWatch", not watched, pending)
			_vis(app, "FqStoryReplay", watched, false)
	app._layout_preview.call_deferred()
	_focus(app)

static func _focus(app, force: bool = false) -> void:
	if not is_open(app):
		return
	if not force:
		var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
		if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
			return
	if not bool(app.controller_navigation):
		return
	for b in app.modal.find_children("Fq*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return

# ------------------------------------------------------------------ journal --

## 選配的手帳：每年一列（紙色／茶／演出），看過演出的年份可以重看那一年的 3 拍。
## back 有效時「返回」呼叫它，否則只是關閉。
static func open_journal(app, back: Callable = Callable()) -> void:
	var body := _begin(app, "七夕祝福小街・手帳", "journal")
	app.modal.set_meta(BACK_META, back)
	var journal := journal_of(app.session.snapshot)
	var trail: Array = journal.get("trail", []) if journal.get("trail", []) is Array else []
	var top := HBoxContainer.new()
	top.name = "FqJournalTop"
	top.add_theme_constant_override("separation", 8)
	body.add_child(top)
	var kept := bool(journal.get("kept", false))
	var keepsake := _icon_rect("FqJournalKeepsake", 40, reward_texture())
	keepsake.modulate = Color(1, 1, 1, 1.0 if kept else 0.35)
	top.add_child(keepsake)
	var summary := _label(app, top, "FqJournalSummary", 16)
	summary.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	summary.text = ("紀念品「%s」已經領過。" % Rules.REWARD_NAME) if kept else "紀念品「%s」還沒領。" % Rules.REWARD_NAME
	if trail.is_empty():
		_label(app, body, "FqJournalEmpty", 16).text = "手帳還是空的。七夕那天到五條港小街折一份祝福、帶一杯茶，或只是站著看小演出，都會記在這裡。"
	var list := VBoxContainer.new()
	list.name = "FqJournalList"
	list.add_theme_constant_override("separation", 6)
	body.add_child(list)
	var replays := 0
	for entry in trail:
		var e: Dictionary = _dict(entry)
		var year := int(e.get("year", 0))
		var row := HBoxContainer.new()
		row.name = "FqJournalRow_%d" % year
		row.add_theme_constant_override("separation", 8)
		list.add_child(row)
		match str(e.get("pick", "")):
			"paper":
				var sw := PaperSwatch.new()
				sw.custom_minimum_size = Vector2(40, 40)
				sw.color = PAPER_COLORS.get(str(e.get("color", "")), Color("e3b653"))
				row.add_child(sw)
			"tea":
				row.add_child(_icon_rect("FqJournalIcon_%d" % year, 40, Art.icon("tea_leaf")))
			_:
				row.add_child(_icon_rect("FqJournalIcon_%d" % year, 40, Art.icon("wood")))
		var line: Label = app.label(str(e.get("line", "")), 15)
		line.name = "FqJournalLine_%d" % year
		line.add_theme_color_override("font_color", INK)
		row.add_child(line)
		if bool(e.get("watched", false)) and replays < MAX_REPLAYS and year >= 1:
			replays += 1
			var rb := _button(app, row, "FqReplay_%d" % year, "重看", _journal_replay.bind(app, year))
			rb.size_flags_horizontal = Control.SIZE_SHRINK_END
	var links := _flow(body, "FqJournalLinks")
	_button(app, links, "FqJournalBack", "返回" if back.is_valid() else "關閉", _journal_back.bind(app))
	_button(app, links, "FqSource", "背景資料", _toggle_source.bind(app))
	_label(app, body, "FqSourceText", 12, true)
	_refresh_source(app)
	_play(app, "journal_page")
	app._layout_preview.call_deferred()
	_focus.bind(app, true).call_deferred()

static func _journal_back(app) -> void:
	var back: Variant = app.modal.get_meta(BACK_META, Callable()) if is_open(app) else Callable()
	if back is Callable and (back as Callable).is_valid():
		(back as Callable).call()
	else:
		app._close_modal()

static func _journal_replay(app, year: int) -> void:
	var back: Callable = app.modal.get_meta(BACK_META, Callable())
	_open_story(app, year, open_journal.bind(app, back))

static func _toggle_source(app) -> void:
	if not is_open(app):
		return
	app.modal.set_meta(SOURCE_META, not bool(app.modal.get_meta(SOURCE_META, false)))
	_refresh_source(app)

static func _refresh_source(app) -> void:
	var evidence: Dictionary = _dict(journal_of(app.session.snapshot).get("evidence", Rules.EVIDENCE))
	var on := bool(app.modal.get_meta(SOURCE_META, false))
	_text(app, "FqSourceText", "背景參考：%s\n故事本身是原創虛構，這份資料只作背景，不在遊戲裡引述原文。" % str(evidence.get("source", Rules.EVIDENCE.source)) if on else "")
	app._layout_preview.call_deferred()
