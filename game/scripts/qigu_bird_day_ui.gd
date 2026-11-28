extends RefCounted
## 七股・候鳥日（團團島，虛構活動）。規則在 World／session，這裡只讀快照 "own_qigu_bird_day"：
##   {phase, mode, marks[3], can_observe, can_claim, claimed, watching, year}
## 並對站點 cell 送既有動作 "qigu_bird_day"：
##   "observe:<index>:<answeridx>"（戶外只在 scope<index>；mode == "indoor" 時三題都在 shelter）
##   "claim"（只在 board 或 shelter）
## 站點：board（日曆／告示板：活動說明＋路線）、scope0..2、shelter、deck（被動看候鳥歸巢）。
## 縮減動態時畫面完全靜止；全程沒有音效，只有成功時的一聲輕響。
const Art = preload("res://scripts/qigu_bird_show_art.gd")
const Life = preload("res://scripts/lanyang_life_art.gd")

const Bird = preload("res://scripts/qigu_bird_day.gd")
const Wetland = preload("res://scripts/qigu_wetland.gd")
const Flyover = preload("res://scripts/qigu_flyover_ui.gd")
const LAYOUT := Bird.KEY
const ACTION := Bird.ACTION
const KEY := Bird.VIEW_KEY
const SITE_META := "qbd_site"
const SELECTED := "qbd_selected"
const PENDING := "qbd_pending"
const PAYLOAD := "qbd_payload"
const PENDING_TIMEOUT := 8.0
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"
const SCENE := "QiguBirdDayScene"
const SITES := Wetland.ORDER
const CLOSED_PHASES := ["", "closed", "upcoming", "invite"]
const INK := Color("303e32")
static func state(s: Dictionary) -> Dictionary:
	var v: Variant = s.get(KEY, {})
	return v if v is Dictionary else {}

static func marks_of(s: Dictionary) -> Array:
	var v: Variant = state(s).get("marks", [])
	var out: Array = []
	for i in 3:
		out.append(v is Array and i < (v as Array).size() and bool((v as Array)[i]))
	return out

static func marked_count(s: Dictionary) -> int:
	var n := 0
	for b in marks_of(s):
		if b:
			n += 1
	return n

static func year_of(s: Dictionary) -> int:
	return maxi(0, int(state(s).get("year", 0)))

static func clues_of(s: Dictionary) -> Array:
	return state(s).get("cues", Bird.clues(year_of(s)))

static func choices_of(s: Dictionary, index: int) -> Array:
	if index not in range(3):
		return []
	var rows: Array = state(s).get("choices", Bird.choices(year_of(s)))
	return rows[index]

static func normalize_site(site: String) -> String:
	return site if site in SITES else "board"

static func site_scope(site: String) -> int:
	if site.length() == 6 and site.begins_with("scope") and site[5] in ["0", "1", "2"]:
		return int(site[5])
	return -1

static func indoor(s: Dictionary) -> bool:
	return str(state(s).get("mode", "")) == "indoor"

static func is_closed(s: Dictionary) -> bool:
	return str(state(s).get("phase", "")) in CLOSED_PHASES

static func observe_extra(index: int, answer: int) -> String:
	return "observe:%d:%d" % [index, answer]

## 這個站點可以回答的題號：戶外是 scope 對應的那題，室內是 shelter 的三題；否則 -1（shelter 回傳第一題未完成）。
static func site_row(s: Dictionary, site: String, selected: int = -1) -> int:
	var marks := marks_of(s)
	var g := site_scope(site)
	if g >= 0:
		return g
	if site != "shelter":
		return -1
	if selected >= 0 and selected < 3 and not marks[selected]:
		return selected
	for i in 3:
		if not marks[i]:
			return i
	return -1

static func site_observes(s: Dictionary, site: String, index: int) -> bool:
	if indoor(s):
		return site == "shelter"
	return site_scope(site) == index

static func allowed(s: Dictionary, site: String, extra: String) -> bool:
	var page := state(s)
	if extra == "claim":
		return site in ["board", "shelter"] and bool(page.get("can_claim", false)) and not bool(page.get("claimed", false))
	var parts := extra.split(":")
	if parts.size() != 3 or parts[0] != "observe" or not parts[1].is_valid_int() or not parts[2].is_valid_int():
		return false
	var index := parts[1].to_int()
	var answer := parts[2].to_int()
	if index < 0 or index > 2 or answer < 0 or answer >= choices_of(s,index).size():
		return false
	if extra != observe_extra(index, answer) or not bool(page.get("can_observe", false)):
		return false
	return not marks_of(s)[index] and site_observes(s, site, index)

static func closed_text(s: Dictionary) -> String:
	match str(state(s).get("phase", "")):
		"invite":
			return "候鳥日的邀請已經送到，活動開始後再來七股濕地。"
		"closed":
			return "這一季的候鳥日已經結束了，候鳥明年還會再來。"
	return "候鳥日現在沒有舉辦，等活動日再來七股濕地看看。"

static func status_text(s: Dictionary, site: String) -> String:
	var page := state(s)
	if site == "deck":
		if Flyover.can_watch(s):
			return "阿澤：第一群快到了。準備好了，就一起看看吧。"
		if is_closed(s):
			return closed_text(s)
		if indoor(s):
			return "今天的鳥群演出因雨暫停。可以到重播小屋觀察。"
		return "17:00 來夕陽木棧找阿澤，和他一起看候鳥歸巢。"
	var claimable := bool(page.get("can_claim", false)) and not bool(page.get("claimed", false))
	if claimable:
		return "三項觀察都記下了，可以領取紀念。" if site in ["board", "shelter"] else "三項觀察都記下了。到告示板或觀察棚領取紀念。"
	if is_closed(s):
		return closed_text(s)
	var done := marked_count(s)
	var g := site_scope(site)
	match site:
		"shelter":
			if indoor(s):
				return "雨天在觀察棚翻圖鑑，三項觀察都可以在這裡對照。"
			return "天氣很好，到各座望遠鏡前直接觀察比較準。"
		"board":
			if bool(page.get("claimed", false)):
				return "已領過候鳥紀念。17:00 後還能到觀景台再看一會兒。"
			return "已記下 %d／3 項觀察。" % done
	if g >= 0:
		if marks_of(s)[g]:
			return "這一台望遠鏡的候鳥已經記下了。"
		if indoor(s):
			return "下雨了，望遠鏡起霧。改到觀察棚對照圖鑑。"
		if bool(page.get("can_observe", false)):
			return "從望遠鏡望出去，你觀察到了什麼？"
		return "現在還不能在這裡記錄。"
	return ""

static func outline_text() -> String:
	return "沿濕地走到三台望遠鏡，各完成一項觀察；下雨時改在觀察棚對照圖鑑。17:00 起可到觀景台看候鳥歸巢，不需要任何條件。"

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta(SITE_META)

static func _site(app) -> String:
	return str(app.modal.get_meta(SITE_META, "board")) if is_open(app) else "board"

static func open(app, site: String = "board") -> void:
	site = normalize_site(site)
	var body: VBoxContainer = app._open_modal("夕陽木棧" if site == "deck" else Bird.TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(SITE_META, site)
	body.add_theme_constant_override("separation", 6)
	var scene := Scene.new()
	scene.name = SCENE
	scene.deck_preview = site == "deck"
	body.add_child(scene)
	if site == "deck":
		var greeting := HBoxContainer.new()
		greeting.add_theme_constant_override("separation", 10)
		body.add_child(greeting)
		var portrait := TextureRect.new()
		portrait.name = "QiguDeckHost"
		portrait.custom_minimum_size = Vector2(54,54)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if app.view.character_art:
			portrait.texture = app.view.character_art.appearance_preview(Wetland.HOST_LOOK)
		greeting.add_child(portrait)
		_label(app, greeting, "QiguBirdDayStatus", 18, false).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		_label(app, body, "QiguBirdDayStatus", 18, false)
	if site == "board":
		_label(app, body, "QiguBirdDayOutline", 15, true)
	elif site != "deck":
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		body.add_child(row)
		var host := TextureRect.new()
		host.texture = Life.portrait()
		host.custom_minimum_size = Vector2(42, 42)
		host.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		host.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		host.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		row.add_child(host)
		_label(app, row, "QiguBirdDayClue", 16, false).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if site == "shelter":
		var tabs := HBoxContainer.new()
		tabs.add_theme_constant_override("separation", 8)
		body.add_child(tabs)
		for i in 3:
			_button(app, tabs, "QiguBirdDayTab%d" % i, "觀察 %d" % (i + 1), _select_row.bind(app, i))
	var acts := HFlowContainer.new()
	acts.name = "QiguBirdDayActions"
	acts.add_theme_constant_override("h_separation", 8)
	acts.add_theme_constant_override("v_separation", 6)
	body.add_child(acts)
	if site == "deck":
		_button(app, acts, "QiguWatchFlyover", "觀賞候鳥歸巢", Flyover.open.bind(app))
	if site_scope(site) >= 0 or site == "shelter":
		for c in 3:
			_button(app, acts, "QiguBirdDayChoice%d" % c, "", _send.bind(app, c))
	if site in ["board", "shelter"]:
		_button(app, acts, "QiguBirdDayClaim", "領取候鳥紀念", _send_claim.bind(app))
	_button(app, acts, "QiguBirdDayRoute" if site == "board" else "QiguBirdDayNext", "查看路線", _next.bind(app))
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.call_deferred(app)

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

## 置中、高度跟內容；小視窗時外框內可捲動，不會溢出。
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(720.0, bounds.x - 24.0)
	var cap := bounds.y - 16.0
	var height := minf(cap, 420.0)
	modal.size.x = width
	var outer := modal.find_child("ModalScroll", true, false) as Control
	var content := modal.find_child("ModalContent", true, false) as Control
	if outer != null and content != null:
		var chrome: float = modal.get_combined_minimum_size().y - outer.get_combined_minimum_size().y
		height = minf(cap, chrome + content.get_combined_minimum_size().y + 2.0)
	modal.size = Vector2(width, height)
	modal.position = Vector2(floorf((bounds.x - width) / 2.0), floorf((bounds.y - height) / 2.0))

# ------------------------------------------------------------------ actions --

static func _cell(app) -> Vector2i:
	return Wetland.SITES[_site(app)]

static func _selected_row(app) -> int:
	return site_row(app.session.snapshot, _site(app), int(app.modal.get_meta(SELECTED, -1)))

static func _select_row(app, row: int) -> void:
	if not is_open(app):
		return
	app.modal.set_meta(SELECTED, row)
	refresh(app)

static func _send_claim(app) -> void:
	_submit(app, "claim")

static func _send(app, choice: int) -> void:
	if not is_open(app):
		return
	var row := _selected_row(app)
	if row >= 0:
		_submit(app, observe_extra(row, choice))

static func _submit(app, extra: String) -> void:
	if not is_open(app) or app.modal.has_meta(PENDING):
		return
	if not allowed(app.session.snapshot, _site(app), extra):
		refresh(app)
		return
	var sequence: int = app.session.counter + 1
	app.modal.set_meta(PENDING, sequence)
	app.modal.set_meta(PAYLOAD, extra)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = ""
	if int(app.session.perform(ACTION, _cell(app), extra)) == 0:
		_clear_pending(app, sequence)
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
		app.sound.play_cue("reward" if payload == "claim" else "water_chime")
	refresh(app)

const NEXT_CAPTION := {
	"board": "查看解說板路線",
	"scope0": "查看北灘路線",
	"scope1": "查看南灘路線",
	"scope2": "查看潟湖路線",
	"shelter": "查看重播小屋路線",
	"deck": "查看夕陽木棧路線",
}

static func _next(app) -> void:
	if is_open(app):
		app._qigu_open_route()

static func refresh_open(app) -> void:
	if is_open(app):
		refresh(app)

# ------------------------------------------------------------------ updates --

static func _node(app, id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_open(app) else null

static func _text(app, id: String, value: String) -> void:
	var l := _node(app, id) as Label
	if l != null:
		l.text = value

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var page := state(s)
	var site := _site(app)
	var marks := marks_of(s)
	var closed := is_closed(s)
	var line := status_text(s, site)
	var pending: bool = app.modal.has_meta(PENDING)
	var row := _selected_row(app)
	_text(app, "QiguBirdDayStatus", line)
	_text(app, "QiguBirdDayOutline", outline_text())
	if site_scope(site) >= 0 or site == "shelter":
		var clues := clues_of(s)
		var lead := "三項觀察都記下了。"
		if row >= 0:
			var tag := "圖鑑 %d" % (row + 1) if site == "shelter" else "第 %d 台望遠鏡" % (row + 1)
			lead = "%s：%s" % [tag, str(clues[row])]
		var voice := closed_text(s) if closed else lead
		_text(app, "QiguBirdDayClue", voice)
		var choices := choices_of(s,row)
		for c in 3:
			var b := _node(app, "QiguBirdDayChoice%d" % c) as Button
			if b == null:
				continue
			var ok := row >= 0 and c < choices.size() and allowed(s, site, observe_extra(row, c))
			b.text = str(choices[c]) if c < choices.size() else ""
			b.visible = ok
			b.disabled = pending or not ok
	if site == "shelter":
		for i in 3:
			var tab := _node(app, "QiguBirdDayTab%d" % i) as Button
			if tab != null:
				tab.text = "%s觀察 %d" % ["✓ " if marks[i] else ("▸ " if i == row else ""), i + 1]
				tab.disabled = pending or marks[i] or not bool(page.get("can_observe", false)) or not indoor(s)
	var claim := _node(app, "QiguBirdDayClaim") as Button
	if claim != null:
		claim.visible = allowed(s, site, "claim")
		claim.disabled = pending
	var host := _node(app, "QiguDeckHost") as TextureRect
	if host != null:
		host.visible = host.texture != null and Wetland.host_present(s)
	var watch := _node(app, "QiguWatchFlyover") as Button
	if watch != null:
		watch.visible = Flyover.can_watch(s)
	var route := _node(app, "QiguBirdDayRoute" if site == "board" else "QiguBirdDayNext") as Button
	if route != null:
		var target := Wetland.route_target(s)
		route.text = "查看濕地地圖" if site == target else str(NEXT_CAPTION[target])
		if s.get("region_id") != Wetland.REGION:
			route.text = "前往七股"
		route.visible = site == "board" or (target != site and (not closed or page.get("can_claim",false)))
		route.disabled = pending
	var acts := _node(app, "QiguBirdDayActions")
	acts.visible = false
	for child in acts.get_children():
		acts.visible = acts.visible or (child as Control).visible
	var scene := _node(app, SCENE) as Scene
	if scene != null:
		scene.reduced_motion = site == "deck" or bool(app.view.reduced_motion)
		var sel := row if (site_scope(site) >= 0 or site == "shelter") and not closed else -1
		scene.present(Art.mode_for(bool(page.get("watching", false)) and not closed), marks, line, sel,
			site == "shelter" and indoor(s), closed)
	app._layout_preview.call_deferred()
	_focus(app)

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
		return
	for b in app.modal.find_children("QiguBirdDay*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return

# -------------------------------------------------------------------- scene --

class Scene extends Control:
	const HEIGHT := 120.0
	var reduced_motion := false
	var deck_preview := false
	var mode := "day"
	var marks: Array = []
	var selected := -1
	var indoor := false
	var closed := false
	var _t := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(0, HEIGHT)
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		set_process(false)

	func present(new_mode: String, new_marks: Array, label: String, selected_row: int, new_indoor: bool, new_closed: bool) -> void:
		mode = new_mode
		marks = new_marks
		selected = selected_row
		indoor = new_indoor
		closed = new_closed
		set("accessibility_description", label)
		tooltip_text = label
		set_process(not reduced_motion and not closed)
		queue_redraw()

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var viewing_size := Vector2(size.x,HEIGHT)
		if deck_preview and mode == "dusk":
			Art.draw_ceremony(self,viewing_size,Art.CEREMONY_SECONDS,true)
		else:
			Art.draw(self,viewing_size,mode,marks,0.0 if reduced_motion else _t,reduced_motion,selected,indoor,closed)
