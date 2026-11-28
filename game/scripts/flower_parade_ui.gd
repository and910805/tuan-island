extends RefCounted
## 第 19 章「彰化田尾・花車散步日」事件頁。規則在 World／session，這裡只讀快照 own_flower_parade，
## 送 "flower_parade" 動作。三站：board（報名／基本花材）、cart（放花／出發）、finish（看花車／領取／再來一次）。
## 結構只建一次，refresh() 依快照改可見性與文字；縮減動態時直接顯示目前進度。
const Art = preload("res://scripts/flower_parade_art.gd")
const World = preload("res://scripts/world.gd")

const LAYOUT := "flower_parade"
const ACTION := "flower_parade"
const KEY := "own_flower_parade"
const TITLE := "田尾・花車散步日"
const SCENE := "FlowerParadeScene"
const REACH := World.FLOWER_PARADE_VENUE.REACH
const FLOWERS := {"bluebell": "鈴蘭藍花", "orange_blossom": "蜜橙花", "chime_herb": "風鈴香草"}
const THEMES := {"color": "繽紛花色", "scent": "好聞花香", "wind": "風鈴花風"}
const STAGE_NAMES := {"idle": "備花", "decorating": "裝飾", "ready": "出發", "rolling": "遊行", "arrived": "抵達", "celebrated": "慶祝"}
const GUESTS := {"star_he": "星禾", "a_lei": "阿蕾"}
const INK := Color("3b4630")
const GOOD := Color("3e664b")
const WARN := Color("9c4b32")
const PENDING := "parade_pending"
const PAYLOAD := "parade_payload"
const STATION_ACTIONS := {
	"board": ["join", "starter"],
	"cart": ["add:bluebell", "add:orange_blossom", "add:chime_herb", "start"],
	"finish": ["watch", "claim", "restart"],
}
const BUTTON_IDS := {
	"join": "FlowerParadeJoin", "starter": "FlowerParadeStarter", "start": "FlowerParadeStart",
	"watch": "FlowerParadeWatch", "claim": "FlowerParadeClaim", "restart": "FlowerParadeRestart",
}
const CAPTIONS := {
	"join": "加入花車散步", "starter": "領一份基本花材", "start": "推花車出發",
	"watch": "看花車抵達", "claim": "領換花小推車", "restart": "再裝一輛花車",
}
const FALLBACK := "這一步沒有完成，請再試一次。"

# ------------------------------------------------------------ pure helpers --

static func state(s: Dictionary) -> Dictionary:
	var m: Variant = s.get(KEY, {})
	return m if m is Dictionary else {}

static func calendar(s: Dictionary) -> Dictionary:
	var c: Variant = state(s).get("calendar", {})
	return c if c is Dictionary else {}

static func phase(s: Dictionary) -> String:
	return str(calendar(s).get("phase", ""))

static func _dict(m: Dictionary, key: String) -> Dictionary:
	var v: Variant = m.get(key, {})
	return v if v is Dictionary else {}

static func station_of(app) -> String:
	return str(app.modal.get_meta("parade_station", "board")) if is_open(app) else ""

static func _cell(station: String) -> Vector2i:
	var cells: Variant = World.FLOWER_PARADE_VENUE.CELLS
	if cells is Dictionary and (cells as Dictionary).has(station):
		var c: Variant = (cells as Dictionary)[station]
		if c is Vector2i:
			return c
	return Vector2i(-9999, -9999)

static func _near(s: Dictionary, viewer: String, station: String) -> bool:
	var cell := _cell(station)
	var player: Dictionary = s.get("players", {}).get(viewer, {})
	return cell.x > -9999 and not player.is_empty() \
		and Vector2(player.x, player.y).distance_to(Vector2(cell) + Vector2(0.5, 0.5)) <= REACH

## 兩位居民各選一朵本年主題的花，並在最後說一句話（依年份決定，不隨機）。
static func guest_picks(s: Dictionary) -> Dictionary:
	var cal := calendar(s)
	var needs := _dict(state(s), "needs")
	var ids: Array = needs.keys()
	ids.sort()
	if ids.is_empty():
		ids = FLOWERS.keys()
	var year := int(cal.get("year", 0))
	return {"star_he": str(ids[year % ids.size()]), "a_lei": str(ids[(year + 1) % ids.size()])}

static func guest_line(guest: String, flower: String) -> String:
	var name: String = FLOWERS.get(flower, "花")
	if guest == "star_he":
		return "星禾　「我選%s。花車慢慢走，整條路都跟著香起來。」" % name
	return "阿蕾　「我挑%s，放在車頭最好看。明年再一起推吧！」" % name

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout", "") == LAYOUT

static func open(app, station: String) -> void:
	if not STATION_ACTIONS.has(station):
		station = "board"
	var body: VBoxContainer = app._open_modal(TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta("parade_station", station)
	body.add_theme_constant_override("separation", 8)
	var scene: Control = Art.new()
	scene.name = SCENE
	scene.set("reduced_motion", bool(app.view.reduced_motion))
	body.add_child(scene)
	var status: Label = app.label("", 19)
	status.name = "FlowerParadeStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_color_override("font_color", INK)
	body.add_child(status)
	var need: Label = app.label("", 16)
	need.name = "FlowerParadeNeeds"
	need.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	need.add_theme_color_override("font_color", INK)
	body.add_child(need)
	var words: Label = app.label("", 16)
	words.name = "FlowerParadeWords"
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_theme_color_override("font_color", INK)
	body.add_child(words)
	var row := HFlowContainer.new()
	row.name = "FlowerParadeActions"
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 6)
	body.add_child(row)
	for extra: String in STATION_ACTIONS[station]:
		if extra.begins_with("add:"):
			var id := extra.trim_prefix("add:")
			_button(app, row, "FlowerParadeAdd_" + id, "放入" + str(FLOWERS[id]), extra)
		else:
			_button(app, row, str(BUTTON_IDS[extra]), str(CAPTIONS[extra]), extra)
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.call_deferred(app)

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

static func _departure_time(s:Dictionary)->bool:
	return bool(state(s).get("can_start",false))

static func _allowed(s: Dictionary, extra: String) -> bool:
	var m := state(s)
	var ph := phase(s)
	var joined := bool(m.get("joined", false))
	var stage := str(m.get("stage", "idle"))
	var needs := _dict(m, "needs")
	var flowers := _dict(m, "flowers")
	if extra == "claim":
		return bool(m.get("earned", false)) and not bool(m.get("claimed", false))
	if extra == "watch":
		return joined and stage == "arrived"
	if ph not in ["open", "replay"]:
		return false
	match extra:
		"join":
			return not joined
		"starter":
			return joined and not bool(m.get("starter", false)) and stage in ["idle", "decorating"]
		"start":
			return joined and stage == "ready" and _departure_time(s)
		"restart":
			return joined and stage == "celebrated"
	if extra.begins_with("add:"):
		var id := extra.trim_prefix("add:")
		return joined and stage in ["idle", "decorating"] and int(needs.get(id, 0)) > int(flowers.get(id, 0))
	return false

static func _send(app, extra: String) -> void:
	if not is_open(app) or app.modal.has_meta(PENDING):
		return
	var s: Dictionary = app.session.snapshot
	var station := station_of(app)
	if not STATION_ACTIONS[station].has(extra) or not _near(s, app.session.own_id, station) or not _allowed(s, extra):
		refresh(app)
		return
	app.modal.set_meta(PENDING, app.session.counter + 1)
	app.modal.set_meta(PAYLOAD, extra)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = ""
	app.session.perform(ACTION, _cell(station), extra)
	refresh(app)

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != ACTION or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	var payload: String = str(app.modal.get_meta(PAYLOAD, ""))
	app.modal.remove_meta(PENDING)
	app.modal.remove_meta(PAYLOAD)
	var ok: bool = bool(result.get("ok", false))
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = str(result.get("message", "" if ok else FALLBACK))
	if ok:
		if app.sound:
			if payload == "claim":
				app.sound.play_cue("reward")
			elif payload == "start" or payload == "watch":
				app.sound.play_cue("warm_lantern")
			else:
				app.sound.defer_action("basket")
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

static func _needs_text(needs: Dictionary, flowers: Dictionary) -> String:
	var parts: PackedStringArray = []
	for id: String in FLOWERS:
		if needs.has(id):
			parts.append("%s %d／%d" % [FLOWERS[id], mini(int(flowers.get(id, 0)), int(needs[id])), int(needs[id])])
	return "　".join(parts)

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var m := state(s)
	var cal := calendar(s)
	var ph := phase(s)
	var station := station_of(app)
	var active := ph in ["open", "replay"]
	var near := _near(s, app.session.own_id, station)
	var joined := bool(m.get("joined", false))
	var earned := bool(m.get("earned", false))
	var claimed := bool(m.get("claimed", false))
	var stage := str(m.get("stage", "idle"))
	var needs := _dict(m, "needs")
	var flowers := _dict(m, "flowers")
	var progress := clampf(float(m.get("progress", 0.0)), 0.0, 1.0)
	var pending: bool = app.modal.has_meta(PENDING)
	var ready_to_claim := earned and not claimed
	var theme := str(THEMES.get(str(m.get("batch_theme",cal.get("theme",""))), ""))

	var status := ""
	var color := INK
	if ph == "upcoming" and not ready_to_claim and stage not in ["rolling","arrived"]:
		status = "春 12–14 日是正場，傍晚五點起發車。夏 1 日起可以補辦。"
	elif not near and not ready_to_claim:
		status = "走近這一站，才能幫花車。"
	elif not active and not ready_to_claim and stage not in ["rolling","arrived"]:
		status = "花車散步日還沒開始。"
	elif not joined and not ready_to_claim:
		status = "今年的主題是「%s」，先到告示牌報名。" % theme if not theme.is_empty() else "先到告示牌報名。"
	elif stage in ["idle", "decorating"]:
		status = "把花一朵朵放上花車。"
	elif stage == "ready":
		status = "花車裝好了。正場傍晚五點起出發。"
		if _departure_time(s):
			status = "花都放好了，可以出發。" if station == "cart" else "花車裝好了，到花車旁出發。"
		color = GOOD
	elif stage == "rolling":
		status = "花車沿園藝街慢慢走，已走 %d%%。" % int(round(progress * 100.0))
	elif stage == "arrived":
		status = "花車到了！看看大家的花。"
		color = GOOD
	elif ready_to_claim:
		status = "遊行完成，領回小推車吧。"
		color = GOOD
	else:
		status = "遊行完成，謝謝你。可以再裝一輛。"
		color = GOOD
	if ph != "upcoming" and not theme.is_empty() and joined:
		status += "　主題：" + theme
	var status_label := _node(app, "FlowerParadeStatus") as Label
	if status_label != null:
		status_label.text = status
		status_label.add_theme_color_override("font_color", color)
	var needs_label := _node(app, "FlowerParadeNeeds") as Label
	if needs_label != null:
		needs_label.text = _needs_text(needs, flowers) if joined and not needs.is_empty() and stage in ["idle", "decorating", "ready"] else ""
		needs_label.visible = not needs_label.text.is_empty()

	var picks := guest_picks(s)
	var words := ""
	var finished := stage in ["arrived", "celebrated"]
	if finished and joined:
		var lines: PackedStringArray = []
		for guest: String in GUESTS:
			lines.append(guest_line(guest, str(picks[guest])))
		words = "\n".join(lines)
	var words_label := _node(app, "FlowerParadeWords") as Label
	if words_label != null:
		words_label.text = words
		words_label.visible = not words.is_empty()

	var can := near and (active or ready_to_claim or stage=="arrived")
	for extra: String in STATION_ACTIONS[station]:
		var id: String = ("FlowerParadeAdd_" + extra.trim_prefix("add:")) if extra.begins_with("add:") else str(BUTTON_IDS[extra])
		_show(app, id, can and _allowed(s, extra), pending)
	var row := _node(app, "FlowerParadeActions")
	if row != null:
		row.visible = false
		for c in row.get_children():
			row.visible = row.visible or (c as Control).visible
	if claimed and is_instance_valid(app.modal_feedback) and app.modal_feedback.text.is_empty():
		app.modal_feedback.text = "換花小推車已放進背包。"

	var scene := _node(app, SCENE)
	if scene != null:
		scene.call("present", {
			"stage": stage if joined else "idle", "progress": progress, "flowers": flowers,
			"needs": needs, "chosen": str(picks.get("star_he", "")), "line": words,
		})
	_focus(app)

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
		return
	for b in app.modal.find_children("FlowerParade*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return
