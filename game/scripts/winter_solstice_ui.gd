extends RefCounted
## 第 19 章「冬至紅白湯圓」事件頁（規則與進度在 World／session，這裡只讀快照 own_winter_solstice、
## 送 "winter_solstice" 動作）。入口：望安共餐廚房與公告板節慶日曆連結。
## 一頁、很少字：事件畫面（鍋、紅白湯圓、小碗、居民）→ 階段導引 → 一行提示 → 一行居民話 → 目前能按的按鈕。
## 結構只建一次，refresh() 依快照改可見性與文字；縮減動態時湯圓直接顯示最終位置。
const Art = preload("res://scripts/winter_solstice_art.gd")
const Stories = preload("res://scripts/winter_solstice_stories.gd")
const StoryUI = preload("res://scripts/winter_solstice_story_ui.gd")
const Portraits = preload("res://scripts/life_ui_theme.gd")
const Community = preload("res://scripts/community.gd")

const LAYOUT := "winter_solstice"
const ACTION := "winter_solstice"
const KEY := "own_winter_solstice"
const TITLE := "冬至・紅白圓仔日"
const SCENE := "SolsticeScene"
const GUESTS := {"xiaoli": "小栗", "milu": "米露", "aru": "阿榆"}
const COLORS := {"red": "紅", "white": "白"}
const COLOR_RGB := {"red": Color("d9473f"), "white": Color("fbf5e6")}
const NEED := 2
const BOIL_MINUTES := 6
const REACH := 3.2
const STAGES := ["dough", "boiling", "floating", "serving"]
const STAGE_NAMES := {"dough": "搓圓", "boiling": "下鍋", "floating": "浮起", "serving": "分碗"}
const INK := Color("303e32")
const WARN := Color("9c4b32")
const GOOD := Color("3e664b")
const DIM := Color("8a8a7a")
const PENDING := "solstice_pending"
const PAYLOAD := "solstice_payload"
const ACTIONS := ["join", "roll:red", "roll:white", "boil", "scoop", "gift:xiaoli", "gift:milu", "gift:aru", "take:xiaoli", "take:milu", "take:aru", "put_back", "claim", "restart"]
## 冬天的一句話：收到湯圓的居民說的（只顯示最後一位）。
const LINES := {
	"xiaoli": "小栗　「冬至吃了湯圓就長一歲。熱熱的，連海風都變軟了。」",
	"milu": "米露　「紅的像燈，白的像月。我要把這一鍋畫下來。」",
	"aru": "阿榆　「天冷的時候，手心捧著碗，比什麼都踏實。」",
}

static var _swatches: Dictionary = {}

# ------------------------------------------------------------ pure helpers --

static func state(s: Dictionary) -> Dictionary:
	var m: Variant = s.get(KEY, {})
	return m if m is Dictionary else {}

static func calendar(s: Dictionary) -> Dictionary:
	var c: Variant = state(s).get("calendar", {})
	return c if c is Dictionary else {}

static func phase(s: Dictionary) -> String:
	return str(calendar(s).get("phase", ""))

static func batch(s: Dictionary) -> Dictionary:
	var b: Variant = state(s).get("batch", {})
	return b if b is Dictionary else {}

static func served_ids(s: Dictionary) -> Array:
	var v: Variant = batch(s).get("served", [])
	return v if v is Array else []

## 端著的那碗（已知居民 id，否則空字串）與已預約的送達對象。
static func carrying(s: Dictionary) -> String:
	var c := str(state(s).get("carrying", ""))
	return c if GUESTS.has(c) else ""

static func reserved_ids(s: Dictionary) -> Array:
	var v: Variant = state(s).get("carried_destinations", [])
	return v if v is Array else []

static func _swatch(kind: String) -> Texture2D:
	if _swatches.has(kind):
		return _swatches[kind]
	var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	var base: Color = COLOR_RGB.get(kind, Color.WHITE)
	for y in 16:
		for x in 16:
			var d := Vector2(x - 7.5, y - 7.5).length()
			if d <= 7.0:
				image.set_pixel(x, y, base.darkened(0.22) if d > 5.5 else base)
	image.set_pixel(5, 5, Color(1, 1, 1, 0.6))
	var texture := ImageTexture.create_from_image(image)
	_swatches[kind] = texture
	return texture

static func _near(s: Dictionary, viewer: String) -> bool:
	var table := Community.table_cell(s)
	var player: Dictionary = s.get("players", {}).get(viewer, {})
	return table != Community.NO_CELL and s.get("region_id", "home") == "home" and not player.is_empty() \
		and Vector2(player.x, player.y).distance_to(Vector2(table) + Vector2(0.5, 0.5)) <= REACH

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout", "") == LAYOUT

static func add_kitchen_link(app, col: VBoxContainer) -> void:
	var own := state(app.session.snapshot)
	if phase(app.session.snapshot) not in ["invite", "open", "replay"] and (not own.get("earned", false) or own.get("claimed", false)):
		return
	var entry: Button = app.button("冬至紅白圓仔日", open.bind(app))
	entry.name = "SolsticeKitchenLink"
	col.add_child(entry)

static func _open_route(app) -> void:
	app._map_menu(open.bind(app), "返回冬至湯圓")
	app.map_view.select_home_route(ACTION)

static func open(app) -> void:
	var body: VBoxContainer = app._open_modal(TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	body.add_theme_constant_override("separation", 8)
	var scene: Control = Art.new()
	scene.name = SCENE
	scene.set("reduced_motion", bool(app.view.reduced_motion))
	body.add_child(scene)
	var guide: Label = app.label("", 16)
	guide.name = "SolsticeGuide"
	guide.add_theme_color_override("font_color", INK)
	body.add_child(guide)
	var status: Label = app.label("", 20)
	status.name = "SolsticeStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_color_override("font_color", INK)
	body.add_child(status)
	var words: Label = app.label("", 17)
	words.name = "SolsticeWords"
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_theme_color_override("font_color", INK)
	body.add_child(words)
	var prep := _row(body, "SolsticePrep")
	_button(app, prep, "SolsticeJoin", "加入湯圓", "join")
	for kind: String in COLORS:
		var b := _button(app, prep, "SolsticeRoll" + kind.capitalize(), "搓" + COLORS[kind] + "湯圓", "roll:" + kind)
		b.icon = _swatch(kind)
		b.add_theme_constant_override("icon_max_width", 20)
	_button(app, prep, "SolsticeBoil", "下鍋煮", "boil")
	_button(app, prep, "SolsticeScoop", "撈起來", "scoop")
	var route: Button = app.button("在地圖找長桌", _open_route.bind(app))
	route.name = "SolsticeRoute"
	prep.add_child(route)
	var gifts := _row(body, "SolsticeGifts")
	for id: String in GUESTS:
		var g := _button(app, gifts, "SolsticeGift_" + id, "送給" + GUESTS[id], "gift:" + id)
		g.icon = Portraits.icon(id)
		g.add_theme_constant_override("icon_max_width", 28)
	_button(app, gifts, "SolsticePutBack", "放回長桌", "put_back")
	var end := _row(body, "SolsticeEnd")
	_button(app, end, "SolsticeClaim", "領花紋湯碗", "claim")
	var story: Button = app.button("坐下聽故事", _open_stories.bind(app))
	story.name = "SolsticeStories"
	end.add_child(story)
	_button(app, end, "SolsticeRestart", "再煮一鍋", "restart")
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

static func _open_stories(app) -> void:
	var snapshot: Dictionary = app.session.snapshot
	if not is_open(app) or app.modal.has_meta(PENDING) or not _near(snapshot, app.session.own_id):return
	if carrying(snapshot) != "" or Stories.available(snapshot).is_empty():return
	StoryUI.open(app, open.bind(app))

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
	var width := minf(720.0, bounds.x - 24.0)
	var cap := bounds.y - 16.0
	var height := minf(cap, 520.0)
	modal.size.x = width
	var outer := modal.find_child("ModalScroll", true, false) as Control
	var content := modal.find_child("ModalContent", true, false) as Control
	if outer != null and content != null:
		var chrome: float = modal.get_combined_minimum_size().y - outer.get_combined_minimum_size().y
		height = minf(cap, chrome + content.get_combined_minimum_size().y + 2.0)
	modal.size = Vector2(width, height)
	modal.position = Vector2(floorf((bounds.x - width) / 2.0), floorf((bounds.y - height) / 2.0))

# ------------------------------------------------------------------ actions --

## 只送目前畫面允許的動作；等待回應期間不重送。
static func _allowed(s: Dictionary, extra: String) -> bool:
	if extra not in ACTIONS:
		return false
	var m := state(s)
	var b := batch(s)
	var ph := phase(s)
	var stage := str(b.get("stage", "idle"))
	var joined := bool(m.get("joined", false))
	if extra == "claim":
		return bool(m.get("earned", false)) and not bool(m.get("claimed", false))
	if ph not in ["open", "replay"]:
		return false
	match extra:
		"join":
			return not joined
		"roll:red":
			return joined and stage in ["idle", "dough"] and int(b.get("red", 0)) < NEED
		"roll:white":
			return joined and stage in ["idle", "dough"] and int(b.get("white", 0)) < NEED
		"boil":
			return joined and stage in ["idle", "dough"] and int(b.get("red", 0)) >= NEED and int(b.get("white", 0)) >= NEED
		"scoop":
			return joined and stage == "floating"
		"restart":
			return joined and stage == "serving" and int(b.get("bowls", 0)) == 0
		"put_back":
			return joined and ph == "open" and carrying(s) != ""
		_:
			if extra.begins_with("take:"):
				var tid := extra.trim_prefix("take:")
				return ph == "open" and joined and stage == "serving" and int(b.get("bowls", 0)) > reserved_ids(s).size() \
					and carrying(s) == "" and not served_ids(s).has(tid) and not reserved_ids(s).has(tid)
			var id := extra.trim_prefix("gift:")
			return ph == "replay" and joined and stage == "serving" and int(b.get("bowls", 0)) > 0 and not served_ids(s).has(id)

static func _send(app, extra: String) -> void:
	if not is_open(app) or app.modal.has_meta(PENDING):
		return
	var s: Dictionary = app.session.snapshot
	if extra.begins_with("gift:") and phase(s) == "open":
		extra = "take:" + extra.trim_prefix("gift:")
	var cell := Community.table_cell(s)
	if cell == Community.NO_CELL or not _near(s, app.session.own_id) or not _allowed(s, extra):
		refresh(app)
		return
	app.modal.set_meta(PENDING, app.session.counter + 1)
	app.modal.set_meta(PAYLOAD, extra)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = ""
	app.session.perform(ACTION, cell, extra)
	refresh(app)

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != ACTION or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	var payload: String = str(app.modal.get_meta(PAYLOAD, ""))
	app.modal.remove_meta(PENDING)
	app.modal.remove_meta(PAYLOAD)
	var ok: bool = bool(result.get("ok", false))
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = str(result.get("message", "" if ok else "這一步沒有完成，請再試一次。"))
	if ok and payload.begins_with("gift:"):
		app.modal.set_meta("solstice_chosen", payload.trim_prefix("gift:"))
	if ok and app.sound:
		if payload.begins_with("take:") or payload == "put_back":
			app.sound.defer_action("basket")
		if payload == "claim":
			app.sound.play_cue("reward")
		elif payload == "boil":
			app.sound.defer_action("stove_start")
		elif payload == "scoop":
			app.sound.defer_action("meal_serve")
		elif payload.begins_with("gift:"):
			app.sound.defer_action("meadow_gift")
		elif payload.begins_with("roll:"):
			app.sound.defer_action("basket")
		elif payload == "join":
			app.sound.play_cue("warm_lantern")
	if ok and payload.begins_with("take:"):
		app._close_modal()
		return
	refresh(app)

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

static func _guide(stage: String, joined: bool) -> String:
	var at := -1
	if joined:
		at = 0 if stage in ["idle", "dough"] else STAGES.find(stage)
	var parts: PackedStringArray = []
	for i in STAGES.size():
		var name: String = STAGE_NAMES[STAGES[i]]
		parts.append("【%s】" % name if i == at else name)
	return " → ".join(parts)

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var m := state(s)
	var b := batch(s)
	var ph := phase(s)
	var active := ph in ["open", "replay"]
	var near := _near(s, app.session.own_id)
	var joined := bool(m.get("joined", false))
	var earned := bool(m.get("earned", false))
	var claimed := bool(m.get("claimed", false))
	var stage := str(b.get("stage", "idle"))
	var red := clampi(int(b.get("red", 0)), 0, NEED)
	if stage == "floating" and app.modal.get_meta("solstice_stage", "") == "boiling" and is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = ""
	app.modal.set_meta("solstice_stage", stage)
	var white := clampi(int(b.get("white", 0)), 0, NEED)
	var minutes := int(b.get("minutes", 0))
	var bowls := int(b.get("bowls", 0))
	var served := served_ids(s)
	var holding := carrying(s)
	var reserved := reserved_ids(s)
	var pending: bool = app.modal.has_meta(PENDING)
	var ready_to_claim := earned and not claimed
	var chosen := str(app.modal.get_meta("solstice_chosen", ""))
	if not served.has(chosen):
		chosen = str(served.back()) if not served.is_empty() else ""

	var status := ""
	var color := INK
	var words := ""
	if ph == "invite":
		status = "冬至快到了・共餐廚房要煮紅白湯圓。"
	elif not active and not ready_to_claim:
		status = "冬至時節，到望安共餐廚房煮湯圓。"
	elif not near and not ready_to_claim:
		status = "到共餐長桌旁煮湯圓。"
	elif not active:
		status = "湯圓禮準備好了。"
		color = GOOD
	elif not joined:
		status = "補煮一鍋，只有你的桌子。" if ph == "replay" else "長桌上擺好鍋了。"
	elif stage in ["idle", "dough"]:
		if red >= NEED and white >= NEED:
			status = "湯圓搓好了，下鍋吧。"
			color = GOOD
		else:
			status = "搓紅白湯圓各 %d 顆。　紅 %d／%d　白 %d／%d" % [NEED, red, NEED, white, NEED]
	elif stage == "boiling":
		status = "煮著・還要約 %d 分鐘。" % clampi(minutes, 1, BOIL_MINUTES)
		words = "時間到了，湯圓會浮起來。"
	elif stage == "floating":
		status = "浮起來了！趁熱撈。"
		color = GOOD
	elif bowls > 0:
		status = "盛好 %d 碗，送給誰？" % bowls
	elif ready_to_claim:
		status = "湯圓送完了，領回禮吧。"
		color = GOOD
	else:
		status = "湯圓送完了，謝謝你。"
		color = GOOD
	if not chosen.is_empty() and served.has(chosen):
		words = str(LINES.get(chosen, ""))
	if ph == "open" and near and holding != "":
		status = "給%s的湯圓已在手上。可接著送，或放回長桌。" % GUESTS[holding]
		color = GOOD
	elif ph == "open" and joined and stage == "serving" and bowls > 0 and bowls <= reserved.size():
		status = "剩下的湯圓已有人端走。"
	elif ph == "open" and not served.is_empty():
		status += "　已送 %d 碗" % served.size()
	var guide := _node(app, "SolsticeGuide") as Label
	if guide != null:
		guide.text = _guide(stage, joined and active)
		guide.visible = active
	var status_label := _node(app, "SolsticeStatus") as Label
	if status_label != null:
		status_label.text = status
		status_label.add_theme_color_override("font_color", color)
	var words_label := _node(app, "SolsticeWords") as Label
	if words_label != null:
		words_label.text = words
		words_label.visible = not words.is_empty()

	var can := active and near
	_show(app, "SolsticeJoin", can and _allowed(s, "join"), pending)
	_show(app, "SolsticeRollRed", can and _allowed(s, "roll:red"), pending)
	_show(app, "SolsticeRollWhite", can and _allowed(s, "roll:white"), pending)
	_show(app, "SolsticeBoil", can and _allowed(s, "boil"), pending)
	_show(app, "SolsticeScoop", can and _allowed(s, "scoop"), pending)
	_show(app, "SolsticeRoute", (not near or ph == "invite") and Community.table_cell(s) != Community.NO_CELL and (active or ph == "invite" or ready_to_claim), false)
	var prep := _node(app, "SolsticePrep")
	if prep != null:
		prep.visible = false
		for c in prep.get_children():
			prep.visible = prep.visible or (c as Control).visible
	var gifting := can and stage == "serving" and bowls > (reserved.size() if ph == "open" else 0)
	var putting := can and ph == "open" and holding != ""
	_show(app, "SolsticeGifts", gifting or putting, false)
	for id: String in GUESTS:
		var offer := not served.has(id)
		if ph == "open":
			offer = offer and holding == "" and not reserved.has(id)
		var gift := _node(app, "SolsticeGift_" + id) as Button
		if gift != null:
			gift.text = ("端一碗給" if ph == "open" else "送給") + GUESTS[id]
		_show(app, "SolsticeGift_" + id, gifting and offer, pending)
	_show(app, "SolsticePutBack", putting, pending)
	var back := _node(app, "SolsticePutBack") as Button
	if back != null and holding != "":
		back.text = "放回長桌（取消給%s）" % GUESTS[holding]
	_show(app, "SolsticeClaim", near and _allowed(s, "claim"), pending)
	_show(app, "SolsticeStories", near and holding == "" and not Stories.available(s).is_empty(), pending)
	_show(app, "SolsticeRestart", can and _allowed(s, "restart"), pending)
	var end_row := _node(app, "SolsticeEnd")
	if end_row != null:
		end_row.visible = _node(app, "SolsticeClaim").visible or _node(app, "SolsticeStories").visible or _node(app, "SolsticeRestart").visible
	if claimed and is_instance_valid(app.modal_feedback) and app.modal_feedback.text.is_empty():
		app.modal_feedback.text = "花紋湯碗已放進背包，可以帶回家擺放。"

	var scene := _node(app, SCENE)
	if scene != null:
		scene.call("present", {
			"stage": stage if joined else "idle", "red": red, "white": white, "bowls": bowls,
			"served": served, "chosen": chosen, "joined": joined,
		})
	_focus(app)

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
		return
	for b in app.modal.find_children("Solstice*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return
