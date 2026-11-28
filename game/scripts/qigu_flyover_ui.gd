extends RefCounted
## 七股・候鳥歸巢（個人觀賞用的 8.4 秒小動畫，團團島虛構活動）。
## 只在快照 region_id == 七股、且 own／public 的 watching == true 時能開啟（哪幾天、17–20 點由 world 決定）。
## 純本機：不呼叫 Session.perform、不暫停遊戲、不移動玩家、不改世界、沒有任何獎勵。
## 動態完全由 stage 節點自己的 _process 計時；modal 關閉（Esc／關閉鈕）節點就釋放，計時一起消失。
## 縮減動態：直接顯示組好的靜態畫面，不開計時、沒有任何動作或閃爍。
## 圖由 qigu_bird_show_art.gd 的 draw_ceremony(canvas, size, elapsed, reduced) 畫；沒有年份文字，每年都適用。
## 「回到觀景台」用 app._qigu_back_to_deck()（由 root 接到 QiguBirdDayUI.open(app, "deck")），避免互相 preload。
##
## 測試用的固定名稱：
##   modal meta  "life_modal_layout" == LAYOUT；SCENE_META（"qigu_flyover"）== true；STATE_META："playing"／"ended"／"still"
##   節點 QiguFlyoverScene（stage）、QiguFlyoverCaption、QiguFlyoverActions、
##        QiguFlyoverSkip、QiguFlyoverReplay、QiguFlyoverBack
const Art = preload("res://scripts/qigu_bird_show_art.gd")
const Wetland = preload("res://scripts/qigu_wetland.gd")
const Bird = preload("res://scripts/qigu_bird_day.gd")

const LAYOUT := "qigu_flyover"
const SCENE_META := "qigu_flyover"
const STATE_META := "qgf_state"
const SCENE := "QiguFlyoverScene"
const TITLE := "候鳥歸巢"
const SECONDS := Art.CEREMONY_SECONDS
const MAX_STEP := 0.25
const ART_FPS := 30.0
const CAPTIONS := [
	"傍晚的風慢下來，候鳥從遠方升起。",
	"牠們掠過紅樹林，翅膀一下一下很輕。",
	"一群接著一群，安靜地飛回濕地。",
]
const CAPTION_END := "最後一群掠過水面，木棧又安靜下來。"
const CAPTION_STILL := "候鳥正成群飛回七股濕地。"
const INK := Color("303e32")

# ---------------------------------------------------------------- conditions --

static func _dict(v: Variant) -> Dictionary:
	return v as Dictionary if v is Dictionary else {}

static func can_watch(snapshot: Dictionary) -> bool:
	if str(snapshot.get("region_id", "")) != Wetland.REGION:
		return false
	if bool(_dict(snapshot.get(Bird.VIEW_KEY, {})).get("watching", false)):
		return true
	return bool(_dict(snapshot.get(Bird.PUBLIC_KEY, {})).get("watching", false))

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta(SCENE_META)

static func _stage(app) -> Stage:
	if not is_open(app):
		return null
	return (app.modal as Control).find_child(SCENE, true, false) as Stage

static func _node(app, id: String) -> Control:
	return (app.modal as Control).find_child(id, true, false) as Control if is_open(app) else null

# ----------------------------------------------------------------- structure --

static func open(app) -> void:
	if not can_watch(app.session.snapshot):
		return
	var reduced := bool(app.view.reduced_motion)
	var body: VBoxContainer = app._open_modal(TITLE, false, false)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(SCENE_META, true)
	body.add_theme_constant_override("separation", 6)
	var stage := Stage.new()
	stage.name = SCENE
	stage.reduced_motion = reduced
	body.add_child(stage)
	var caption: Label = app.label("", 17)
	caption.name = "QiguFlyoverCaption"
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.custom_minimum_size.y = 46
	caption.add_theme_color_override("font_color", INK)
	body.add_child(caption)
	var acts := HFlowContainer.new()
	acts.name = "QiguFlyoverActions"
	acts.add_theme_constant_override("h_separation", 8)
	acts.add_theme_constant_override("v_separation", 6)
	body.add_child(acts)
	_button(app, acts, "QiguFlyoverSkip", "略過動畫", _skip.bind(app))
	_button(app, acts, "QiguFlyoverReplay", "重看一次", _replay.bind(app))
	_button(app, acts, "QiguFlyoverBack", "回到木棧", _back.bind(app))
	stage.caption_changed.connect(_set_caption.bind(app))
	stage.state_changed.connect(_on_state.bind(app))
	stage.begin()
	app._layout_preview.call_deferred()

static func _button(app, parent: Node, id: String, caption: String, callback: Callable) -> Button:
	var b: Button = app.button(caption, callback)
	b.name = id
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 32)
	b.add_theme_font_size_override("font_size", 16)
	parent.add_child(b)
	return b

## 置中；舞台高度隨視窗縮放（1024×640 也放得下），其餘只有一行說明與按鈕。
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(720.0, bounds.x - 24.0)
	var cap := bounds.y - 16.0
	var stage := _stage(app)
	if stage != null:
		stage.custom_minimum_size.y = clampf(bounds.y * 0.42, 150.0, 340.0)
	modal.size.x = width
	var height := minf(cap, 420.0)
	var outer := modal.find_child("ModalScroll", true, false) as Control
	var content := modal.find_child("ModalContent", true, false) as Control
	if outer != null and content != null:
		var chrome: float = modal.get_combined_minimum_size().y - outer.get_combined_minimum_size().y
		height = minf(cap, chrome + content.get_combined_minimum_size().y + 2.0)
	else:
		height = minf(cap, modal.get_combined_minimum_size().y + 2.0)
	modal.size = Vector2(width, height)
	modal.position = Vector2(floorf((bounds.x - width) / 2.0), floorf((bounds.y - height) / 2.0))

# ------------------------------------------------------------------- actions --

static func _skip(app) -> void:
	var stage := _stage(app)
	if stage != null:
		stage.finish()

static func _replay(app) -> void:
	var stage := _stage(app)
	if stage != null and not stage.reduced_motion:
		stage.begin()

static func _back(app) -> void:
	if is_open(app):
		app._qigu_back_to_deck()

static func _set_caption(text: String, app) -> void:
	var l := _node(app, "QiguFlyoverCaption") as Label
	if l != null:
		l.text = text

## 跳過在動畫中顯示、結束後換成重看；縮減動態只有靜態畫面，兩者都不需要。
static func _on_state(state: String, app) -> void:
	if not is_open(app):
		return
	app.modal.set_meta(STATE_META, state)
	var skip := _node(app, "QiguFlyoverSkip") as Button
	var replay := _node(app, "QiguFlyoverReplay") as Button
	var back := _node(app, "QiguFlyoverBack") as Button
	if skip == null or replay == null or back == null:
		return
	var focus: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	skip.visible = state == "playing"
	replay.visible = state == "ended"
	skip.disabled = state != "playing"
	replay.disabled = state != "ended"
	back.visible = true
	if focus == null or not (app.modal as Control).is_ancestor_of(focus) or not focus.is_visible_in_tree():
		var target: Button = skip if skip.visible else (replay if replay.visible else back)
		target.grab_focus.call_deferred()
	app._layout_preview.call_deferred()

# --------------------------------------------------------------------- stage --

class Stage extends Control:
	signal caption_changed(text: String)
	signal state_changed(state: String)

	var reduced_motion := false
	var elapsed := 0.0
	var state := ""

	func _init() -> void:
		custom_minimum_size = Vector2(0, 220)
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		clip_contents = true
		set_process(false)

	## 從頭開始；縮減動態直接是靜態畫面（沒有計時）。
	func begin() -> void:
		if reduced_motion:
			elapsed = SECONDS
			_enter("still", CAPTION_STILL)
			return
		elapsed = 0.0
		_enter("playing", CAPTIONS[0])

	func finish() -> void:
		if state != "playing":
			return
		elapsed = SECONDS
		_enter("ended", CAPTION_END)

	func _enter(new_state: String, text: String) -> void:
		state = new_state
		set_process(new_state == "playing")
		set("accessibility_description", text)
		tooltip_text = text
		caption_changed.emit(text)
		state_changed.emit(new_state)
		queue_redraw()

	func _process(delta: float) -> void:
		if state != "playing":
			set_process(false)
			return
		var before := _caption_index()
		var previous_frame := floori(elapsed * ART_FPS)
		elapsed = minf(elapsed + minf(delta, MAX_STEP), SECONDS)
		if elapsed >= SECONDS:
			finish()
			return
		var now := _caption_index()
		if now != before:
			caption_changed.emit(CAPTIONS[now])
		if floori(elapsed * ART_FPS) != previous_frame:
			queue_redraw()

	func _caption_index() -> int:
		return clampi(int(elapsed / SECONDS * float(CAPTIONS.size())), 0, CAPTIONS.size() - 1)

	func _draw() -> void:
		Art.draw_ceremony(self, size, elapsed, reduced_motion)
