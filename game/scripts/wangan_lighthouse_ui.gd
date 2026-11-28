extends RefCounted
## 第 19 章「望安燈塔守夜」事件頁。規則與進度在 World／session，這裡只讀快照
## "own_wangan_lighthouse"，並對 World.WANGAN_LIGHTHOUSE_VENUE.cell_for(snapshot, site) 送
## "wangan_lighthouse" 動作：  "inspect:<index>" 看燈　"launch" 放船　"remember" 記下今晚。
## open(app, site)：site 為 "lamp0"/"lamp1"/"lamp2"/"dock"。燈邊只能看那一盞；碼頭放船與記下。
## 一頁：畫面（燈、小船、阿潮）→ 三步進度 → 一行下一步 → 阿潮一句話 → 目前能按的按鈕。
## phase "replay"：只提供本機「練習」（不送任何請求）。縮減動態：畫面完全靜止，小船直接畫在進度位置。
const World = preload("res://scripts/world.gd")
const ACHAO = preload("res://assets/life-art/residents/achao.png")
const LanternArt = preload("res://scripts/warm_lantern_night_art.gd")
const ShoreArt = preload("res://scripts/wangan_lighthouse_art.gd")

const LAYOUT := "wangan_lighthouse"
const ACTION := "wangan_lighthouse"
const KEY := "own_wangan_lighthouse"
const TITLE := "望安燈塔守夜"
const SCENE := "WanganLighthouseScene"
const SITES := ["lamp0", "lamp1", "lamp2", "dock"]
const SITE_META := "wl_site"
const PENDING := "wl_pending"
const PAYLOAD := "wl_payload"
const NEED := 3
const PENDING_TIMEOUT := 8.0
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"
const VOYAGE := preload("res://assets/transit/achao-voyage.png")
const HARBOR := preload("res://assets/ui-life/wangan-arrival-harbor.png")
const INK := Color("303e32")
const WARN := Color("9c4b32")
const GOOD := Color("3e664b")
const LAMP_NAMES := ["沙灣舊燈", "棧道潮燈", "岬角引航燈"]

# ------------------------------------------------------------ pure helpers --

static func state(s: Dictionary) -> Dictionary:
	var v: Variant = s.get(KEY, {})
	return v if v is Dictionary else {}

static func phase_of(s: Dictionary) -> String:
	return str(state(s).get("phase", ""))

static func norm_site(site: String) -> String:
	return site if site in SITES else "dock"

static func lamp_index(site: String) -> int:
	site = norm_site(site)
	return int(site.substr(4)) if site.begins_with("lamp") else -1

static func checked(s: Dictionary) -> Array:
	var flags: Array = state(s).get("points", [])
	var out: Array = []
	for i in mini(flags.size(), NEED):
		if flags[i]:out.append(i)
	return out

static func boat(s: Dictionary) -> float:
	return clampf(float(state(s).get("boat_progress", 0.0)), 0.0, 1.0)

static func inspect_extra(i: int) -> String:
	return "inspect:%d" % i

static func allowed(s: Dictionary, extra: String, site: String) -> bool:
	var page := state(s)
	match extra:
		"launch":
			return site == "dock" and page.get("can_launch", false)
		"remember":
			return site == "dock" and page.get("can_remember", false)
	var i := lamp_index(site)
	return i >= 0 and extra == inspect_extra(i) and page.get("can_inspect", false) and not checked(s).has(i)

static func status_text(s: Dictionary, site: String) -> String:
	var page := state(s)
	if page.get("remembered", false):return "這一年的守夜故事已收進手帳。"
	if phase_of(s) not in ["open", "replay"] and not page.get("can_watch", false):
		return "正場在夏 13 日 18:00，夏 14 日白天也能回來補巡。"
	var index := lamp_index(site)
	var lit := checked(s)
	if index >= 0:
		return "這盞燈已經看過了。" if index in lit else "看看燈罩和火苗，給海上的船一點亮光。"
	if phase_of(s) == "replay":
		return "三盞燈都看過了。把這段故事記進手帳吧。" if lit.size() == NEED else "沿岸看三盞燈，再回來找阿潮。"
	if page.get("boat_arrived", false):
		return "小船靠岸了。把今晚的故事記進手帳吧。" if page.get("can_remember", false) else "小船靠岸了。今晚也有人平安回家。"
	if page.get("launched", false):
		return "漁船正循著燈號返航，已走 %d%%。" % roundi(boat(s) * 100.0)
	if lit.size() == NEED:
		return "三盞燈都亮了。到棧橋發出返航信號。"
	return "沿岸巡三盞燈。朋友可以分頭走，也可以留在棧橋等船。"

static func story_text(s: Dictionary) -> String:
	var page := state(s)
	if page.get("remembered", false):
		var cards: Array = page.get("cards", [])
		if not cards.is_empty():return str(cards[-1].get("text", ""))
	if phase_of(s) == "replay":
		return "阿潮　「白天走這段路，能看清海風在燈罩上留下的痕跡。」"
	return "阿潮　「燈罩裡留一點火光，海上就知道家在哪一邊。」"

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta(SITE_META)

static func open_album(app, back: Callable) -> void:
	var body: VBoxContainer = app._open_modal("南岸守夜小卡", false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	var picture := Scene.new()
	picture.reduced_motion = true
	picture.present({"lit": [0, 1, 2], "boat": 1.0, "launched": true})
	body.add_child(picture)
	var cards: Array = app.session.snapshot.get(World.WANGAN_LIGHTHOUSE_VENUE.ALBUM_KEY, [])
	for index in range(cards.size() - 1, -1, -1):
		var card: Dictionary = cards[index]
		body.add_child(app.heading_label("第 %d 年　%s" % [int(card.year) + 1, str(card.title)], 18))
		var description: Label = app.label(str(card.text), 16)
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(description)
	body.add_child(app.button("返回手帳", back))
	app._layout_preview.call_deferred()

static func _site(app) -> String:
	return str(app.modal.get_meta(SITE_META, "dock")) if is_open(app) else "dock"

static func open(app, site: String = "dock") -> void:
	site = norm_site(site)
	var body: VBoxContainer = app._open_modal(TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(SITE_META, site)
	body.add_theme_constant_override("separation", 6)
	var scene := Scene.new()
	scene.name = SCENE
	scene.reduced_motion = bool(app.view.reduced_motion)
	body.add_child(scene)
	var steps: Label = app.label("", 16)
	steps.name = "WanganLighthouseSteps"
	steps.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	steps.add_theme_color_override("font_color", INK)
	body.add_child(steps)
	var bar := ProgressBar.new()
	bar.name = "WanganLighthouseProgress"
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.step = 0.01
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 10)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(bar)
	var status: Label = app.label("", 18)
	status.name = "WanganLighthouseStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(status)
	var story: Label = app.label("", 15)
	story.name = "WanganLighthouseStory"
	story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story.tooltip_text = "虛構居民阿潮的話"
	story.add_theme_color_override("font_color", INK)
	body.add_child(story)
	var acts := HFlowContainer.new()
	acts.name = "WanganLighthouseActions"
	acts.add_theme_constant_override("h_separation", 8)
	acts.add_theme_constant_override("v_separation", 6)
	body.add_child(acts)
	_button(app, acts, "WanganLighthouseInspect", "看這盞燈", _send.bind(app, ""))
	_button(app, acts, "WanganLighthouseLaunch", "發出返航信號", _send.bind(app, "launch"))
	_button(app, acts, "WanganLighthouseRemember", "記進手帳", _send.bind(app, "remember"))
	if app.has_method("_calendar_open_route"):
		_button(app, acts, "WanganLighthouseRoute", "查看步行路線", _route.bind(app))
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.call_deferred(app)

static func _button(app, parent: Node, id: String, caption: String, callback: Callable) -> Button:
	var b: Button = app.button(caption, callback)
	b.name = id
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 32)
	b.add_theme_font_size_override("font_size", 16)
	parent.add_child(b)
	return b

## main._layout_preview: centred, as tall as its content; fits 1024×640 at 125%.
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(660.0, bounds.x - 24.0)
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

static func _cell_for(app, site: String) -> Vector2i:
	return World.WANGAN_LIGHTHOUSE_VENUE.cell_for(app.session.snapshot, norm_site(site))

static func _send(app, extra: String) -> void:
	if not is_open(app) or app.modal.has_meta(PENDING):
		return
	var s: Dictionary = app.session.snapshot
	var site := _site(app)
	if extra.is_empty():
		extra = inspect_extra(lamp_index(site))
	if not allowed(s, extra, site):
		refresh(app)
		return
	var sequence: int = app.session.counter + 1
	app.modal.set_meta(PENDING, sequence)
	app.modal.set_meta(PAYLOAD, extra)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = ""
	if int(app.session.perform(ACTION, _cell_for(app, site), extra)) == 0:
		_clear_pending(app, sequence)  # session shutting down: nothing was sent
	else:
		app.get_tree().create_timer(PENDING_TIMEOUT).timeout.connect(_expire.bind(app, sequence))
	refresh(app)

static func _clear_pending(app, sequence: int) -> void:
	if is_open(app) and int(app.modal.get_meta(PENDING, 0)) == sequence:
		app.modal.remove_meta(PENDING)
		app.modal.remove_meta(PAYLOAD)

## Lost link: release the page instead of leaving it stuck.
static func _expire(app, sequence: int) -> void:
	if not is_instance_valid(app) or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	_clear_pending(app, sequence)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = DEFAULT_FAIL
	refresh(app)

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != ACTION or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	var payload := str(app.modal.get_meta(PAYLOAD, ""))
	_clear_pending(app, sequence)
	var ok := bool(result.get("ok", false))
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = str(result.get("message", "" if ok else DEFAULT_FAIL))
	if ok and app.sound:
		app.sound.play_cue("reward" if payload == "remember" else "warm_lantern")
	refresh(app)

static func _route(app) -> void:
	if is_open(app) and app.has_method("_calendar_open_route"):
		app._calendar_open_route(LAYOUT, "home")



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

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var site := _site(app)
	var page := state(s)
	var pending: bool = app.modal.has_meta(PENDING)
	var index := lamp_index(site)
	var lit := checked(s)
	var line := status_text(s, site)
	var status := _node(app, "WanganLighthouseStatus") as Label
	status.text = line
	var steps := _node(app, "WanganLighthouseSteps") as Label
	steps.text = "%s　%d／%d 盞燈" % ["白天補巡" if phase_of(s) == "replay" else "南岸守夜", lit.size(), NEED]
	var bar := _node(app, "WanganLighthouseProgress") as ProgressBar
	bar.value = boat(s) if page.get("launched", false) else float(lit.size()) / float(NEED)
	var story := _node(app, "WanganLighthouseStory") as Label
	story.text = story_text(s)
	var inspect := _node(app, "WanganLighthouseInspect") as Button
	if index >= 0:inspect.text = "巡查%s" % LAMP_NAMES[index]
	var can_inspect := allowed(s, inspect_extra(index), site)
	var can_launch := allowed(s, "launch", site)
	var can_remember := allowed(s, "remember", site)
	_show(app, "WanganLighthouseInspect", can_inspect, pending)
	_show(app, "WanganLighthouseLaunch", can_launch, pending)
	_show(app, "WanganLighthouseRemember", can_remember, pending)
	_show(app, "WanganLighthouseRoute", phase_of(s) in ["open", "replay"] and lit.size() < NEED, false)
	var acts := _node(app, "WanganLighthouseActions")
	acts.visible = false
	for child in acts.get_children():
		acts.visible = acts.visible or (child as Control).visible
	var scene := _node(app, SCENE) as Scene
	if scene != null:
		scene.reduced_motion = bool(app.view.reduced_motion)
		scene.present({"lit": lit, "boat": boat(s), "launched": page.get("launched", false), "focus": index, "label": line})
	app._layout_preview.call_deferred()
	_focus(app)

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
		return
	for b in app.modal.find_children("WanganLighthouse*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return

# -------------------------------------------------------------------- scene --

## 夜色海灣：三盞燈（已看過的點亮）、小船沿海面往燈塔走、阿潮站在碼頭。純繪製。
## 縮減動態：不閃爍、不搖；小船直接畫在 boat 進度位置。
class Scene extends Control:
	const HEIGHT := 150.0
	const SKY_TOP := Color("26304f")
	const SKY_LOW := Color("c98a68")
	const POST := Color("5e3b25")

	var reduced_motion := false
	var lit: Array = []
	var boat := 0.0
	var launched := false
	var focus := -1
	var _t := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(0, HEIGHT)
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		set_process(false)

	func present(state: Dictionary) -> void:
		lit = state.get("lit", [])
		boat = clampf(float(state.get("boat", 0.0)), 0.0, 1.0)
		launched = bool(state.get("launched", false))
		focus = int(state.get("focus", -1))
		set("accessibility_description", str(state.get("label", "")))
		tooltip_text = str(state.get("label", ""))
		set_process(not reduced_motion and not lit.is_empty())
		queue_redraw()
		queue_redraw()

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var horizon := HEIGHT * 0.58
		for band in 10:
			var t := float(band) / 9.0
			draw_rect(Rect2(0, band * horizon / 10.0, w, horizon / 10.0 + 1.0), SKY_TOP.lerp(SKY_LOW, t * t))
		draw_texture_rect(HARBOR, Rect2(0, horizon, w, HEIGHT - horizon), false, Color("6f86a8"))
		ShoreArt.tower(self, Vector2(w * 0.9, horizon + 15.0), 72.0, lit.has(2))
		# 三盞燈
		var palette := LanternArt.palette("home")
		for i in 3:
			var x := lerpf(w * 0.14, w * 0.56, float(i) / 2.0)
			var base := Vector2(x, horizon + 6.0).round()
			draw_rect(Rect2(base.x - 2, base.y - 24, 4, 26), POST)
			var on := lit.has(i)
			var at := base + Vector2(-13, -58)
			var glow := LanternArt.flicker(_t, reduced_motion, i) if on else 1.0
			if on:
				var halo: Color = palette.light
				halo.a = 0.28 * glow
				draw_circle(base + Vector2(0, -42), 24.0, halo)
			var tint: Color = palette.paper if on else LanternArt.UNLIT_PAPER.darkened(0.35)
			draw_texture_rect(LanternArt.LAMP, Rect2(at, LanternArt.LAMP_SIZE), false, tint)
			if i == focus:  # 這一站對應的燈：腳下一條亮線，不靠顏色以外的動態
				draw_rect(Rect2(base.x - 12, base.y + 3, 24, 3), Color("fff1b8"))
				draw_rect(Rect2(base.x - 12, base.y + 7, 24, 1), Color("fff1b8", 0.5))
		# 小船：用 achao-voyage 的小船（未放用第一艘，放出後用第二艘）
		var src := Rect2(48, 0, 48, 48)
		var boat_size := src.size * 1.4
		var track_left := w * 0.36
		var track_right := w * 0.82 - boat_size.x
		var bx := lerpf(track_left, track_right, boat) if launched else track_left
		var by := HEIGHT - 14.0 - boat_size.y
		if launched and not reduced_motion and boat < 1.0:
			by += snappedf(sin(_t * 2.4), 1.0)
		draw_texture_rect_region(VOYAGE, Rect2(Vector2(bx, by).round(), boat_size), src)
		draw_texture_rect_region(ACHAO, Rect2(w * 0.78, HEIGHT - 75, 64, 64), Rect2(0, 0, 48, 48))
