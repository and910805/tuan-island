extends RefCounted
## 第 19 章「貓空與鶯歌・茶器旅行展」事件頁（規則與進度在伺服器／快照 own_tea_travel_exhibit，
## 這裡只讀快照、送 "tea_travel_exhibit" 動作）。open(app, station) 由世界裡的各站打開，只顯示該站能做的事：
##  start（貓空）加入／重來；kiln（鶯歌）加入、燒青釉 fire:jade／琥珀釉 fire:amber；
##  rack（鶯歌）裝箱 pack:jade|amber；leaf（貓空）放入已烘好的茶 tea:light|deep；
##  table（貓空）送達 deliver、倒茶 serve:<來客>:<茶>:<杯>、領取 claim。格子取 World.TEA_EXHIBIT_VENUE.CELLS[station]。
## 倒茶不設「只有正解」的按鈕：來客、茶（淺焙／深焙）、杯（青釉／琥珀釉）都自由選，
## 配錯時由伺服器回一句軟提示（message），這裡原樣顯示。
## 結構只建一次，refresh() 依快照改文字與可見性；倒茶成功播蒸氣＋蓋章，縮減動態時直接蓋好章。
const World = preload("res://scripts/world.gd")
const Art = preload("res://scripts/tea_travel_exhibit_art.gd")
const TeaPortrait = preload("res://scripts/tea_resident_art.gd")
const XinghePortrait = preload("res://scripts/lanyang_life_art.gd")

const LAYOUT := "tea_travel_exhibit"
const ACTION := "tea_travel_exhibit"
const KEY := "own_tea_travel_exhibit"
const TITLE := "貓空與鶯歌・茶器旅行展"
const SCENE := "TeaExhibitScene"
const PENDING := "tea_exhibit_pending"
const PAYLOAD := "tea_exhibit_payload"
const STATION := "tea_exhibit_station"
const CAPTION := "tea_exhibit_caption"
const PICK_GUEST := "tea_exhibit_guest"
const PICK_TEA := "tea_exhibit_tea"
const PICK_CUP := "tea_exhibit_cup"
const STATIONS := ["start", "kiln", "rack", "leaf", "table"]
const CUPS := ["jade", "amber"]
const TEAS := ["light", "deep"]
const INK := Color("303e32")
const WARN := Color("9c4b32")
const GOOD := Color("3e664b")
const MUTED := Color("6e6551")
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"
const CUP_NAME := {"jade": "青釉", "amber": "琥珀釉"}
const TEA_NAME := {"light": "淺焙", "deep": "深焙"}
## 來客喜好（顯示給玩家看，伺服器仍是唯一判定）、倒茶後的回應與展間留言（皆為本地原創短句）。
const GUESTS := {
	"chacha": {"name": "茶茶", "tea": "light", "cup": "jade",
		"likes": "愛淺焙，配青釉杯",
		"served": "茶茶：「淺焙的香停在青釉上，像貓空傍晚剛起的霧。」",
		"note": "茶茶的留言：「青釉杯裝淺焙，我想留在展間窗邊。」",
		"soft": "茶茶捧著杯子想了想：「今天想喝清一點、配青色的杯。」"},
	"xinghe": {"name": "星禾", "tea": "deep", "cup": "amber",
		"likes": "愛深焙，配琥珀釉杯",
		"served": "星禾：「深焙很踏實，琥珀釉把它暖成花圃收工的顏色。」",
		"note": "星禾的留言：「琥珀釉杯裝深焙，這杯我想帶回花圃旁。」",
		"soft": "星禾看著杯子笑了：「想喝濃一點、配暖色的杯。」"},
}
const STATION_CAPTION := {
	"start": "貓空的展桌要擺上從鶯歌旅行來的茶杯。先加入，再到鶯歌窯邊燒杯。",
	"kiln": "窯火分青釉、琥珀釉兩盞，燒好的杯到旁邊的架子裝箱。",
	"rack": "燒好的杯在這裡裝箱，再帶回貓空的展桌。",
	"leaf": "把已經烘好的茶放進展桌的茶葉罐，淺焙、深焙各自存放。",
	"table": "把杯送上展桌，替來客選一種茶和一只杯。",
}

# ------------------------------------------------------------ pure helpers --

static func state(s: Dictionary) -> Dictionary:
	var m: Variant = s.get(KEY, {})
	return m if m is Dictionary else {}

static func norm_station(station: String) -> String:
	return station if station in STATIONS else "start"

static func counts(m: Dictionary, key: String, names: Array, fallback: int) -> Dictionary:
	var raw: Variant = m.get(key, {})
	var out := {}
	for id in names:
		out[id] = int((raw as Dictionary).get(id, fallback)) if raw is Dictionary else fallback
	return out

static func firing(s: Dictionary) -> Dictionary:
	return counts(state(s), "firing", CUPS, -1)

static func cargo(s: Dictionary) -> Dictionary:
	return counts(state(s), "cargo", CUPS, 0)

static func delivered(s: Dictionary) -> Dictionary:
	return counts(state(s), "delivered", CUPS, 0)

static func tea(s: Dictionary) -> Dictionary:
	return counts(state(s), "tea", TEAS, 0)

static func id_list(s: Dictionary, key: String) -> Array:
	var v: Variant = state(s).get(key, [])
	var out: Array = []
	if v is Array:
		for item in v:
			out.append(str(item))
	return out

static func serve_extra(guest: String, tea_id: String, cup: String) -> String:
	return "serve:%s:%s:%s" % [guest, tea_id, cup]

static func firing_text(minutes: int) -> String:
	if minutes < 0:
		return "空著"
	return "可取" if minutes == 0 else "剩 %d 分" % minutes

## 這一步在這個站現在能不能做（bag 是玩家背包，tea:* 需要背包裡有烘好的茶）。
static func allowed(s: Dictionary, extra: String, station: String, bag: Dictionary = {}) -> bool:
	station = norm_station(station)
	var m := state(s)
	var joined := bool(m.get("joined", false))
	var earned := bool(m.get("earned", false))
	var claimed := bool(m.get("claimed", false))
	match extra:
		"join":
			return station in ["start", "kiln"] and not joined
		"restart":
			return station == "start" and joined and id_list(s, "served").size() == GUESTS.size()
		"deliver":
			return station == "table" and joined and int(cargo(s).jade) + int(cargo(s).amber) > 0
		"claim":
			return station == "table" and joined and earned and not claimed
	var parts := extra.split(":")
	if not joined:
		return false
	if parts.size() == 2:
		var id := parts[1]
		match parts[0]:
			"fire":
				return station == "kiln" and id in CUPS and int(firing(s)[id]) == -1 and int(bag.get("clay",0)) > 0
			"pack":
				return station == "rack" and id in CUPS and int(firing(s)[id]) == 0
			"tea":
				return station == "leaf" and id in TEAS and int(bag.get("tea_" + id, 0)) > 0
	if parts.size() == 4 and parts[0] == "serve":
		return station == "table" and parts[1] in GUESTS and parts[1] not in id_list(s, "served") \
			and parts[2] in TEAS and parts[3] in CUPS \
			and int(tea(s)[parts[2]]) > 0 and int(delivered(s)[parts[3]]) > 0
	return false

## 一行提示。
static func status_text(s: Dictionary, station: String) -> Array:
	station = norm_station(station)
	var m := state(s)
	var joined := bool(m.get("joined", false))
	var earned := bool(m.get("earned", false))
	var claimed := bool(m.get("claimed", false))
	if not joined:
		if station in ["start", "kiln"]:
			return ["到這裡加入茶器旅行展。", INK]
		return ["先到貓空的起點或鶯歌的窯邊加入茶器旅行展。", INK]
	if claimed and id_list(s, "served").size() == GUESTS.size():
		return ["這一席結束了。想再招待客人，可到貓空告示板開下一席。", GOOD]
	if earned and not claimed and station == "table":
		return ["來客替你留了一件回禮。", GOOD]
	match station:
		"kiln":
			return ["窯邊：青釉 %s、琥珀釉 %s。" % [firing_text(int(firing(s).jade)), firing_text(int(firing(s).amber))], INK]
		"rack":
			var ready := int(firing(s).jade) == 0 or int(firing(s).amber) == 0
			if ready:return ["燒好的杯可以裝箱。", GOOD]
			if int(cargo(s).jade)+int(cargo(s).amber)>0:
				return ["帶著杯箱到鶯歌工坊街口，搭車往貓空。", GOOD]
			return ["架上還沒有燒好的杯，先去窯邊看看。", INK]
		"leaf":
			return ["把淺焙茶與深焙茶放進展席的茶罐。缺茶可到附近焙茶。", INK]
		"table":
			var cups := int(delivered(s).jade) + int(delivered(s).amber)
			if int(cargo(s).jade) + int(cargo(s).amber) > 0:
				return ["背包裡的杯可以先送上展桌。", GOOD]
			return ["展桌上有 %d 只杯，選好來客、茶和杯就能倒茶。" % cups if cups > 0 else "展桌還沒有杯，先從鶯歌帶杯回來。", INK]
	return ["到貓空起點準備，再往鶯歌的窯邊走。", INK]

static func local_hint(guest: String, tea_id: String, cup: String) -> String:
	if guest in GUESTS and (tea_id != GUESTS[guest].tea or cup != GUESTS[guest].cup):
		return str(GUESTS[guest].soft)
	return DEFAULT_FAIL

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout", "") == LAYOUT

static func _station(app) -> String:
	return str(app.modal.get_meta(STATION, "start")) if is_open(app) else "start"

static func open(app, station: String = "start") -> void:
	station = norm_station(station)
	var body: VBoxContainer = app._open_modal(TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(STATION, station)
	body.add_theme_constant_override("separation", 6)
	var scene: Control = Art.new()
	scene.name = SCENE
	scene.set("reduced_motion", bool(app.view.reduced_motion))
	body.add_child(scene)
	var columns := GridContainer.new()
	columns.name = "TeaExhibitColumns"
	columns.columns = 2
	columns.add_theme_constant_override("h_separation", 12)
	columns.add_theme_constant_override("v_separation", 6)
	body.add_child(columns)
	var left := VBoxContainer.new()
	left.name = "TeaExhibitInfo"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 4)
	columns.add_child(left)
	_label(app, left, "TeaExhibitStatus", 17)
	_label(app, left, "TeaExhibitSummary", 14, MUTED)
	_label(app, left, "TeaExhibitCaption", 15)
	_label(app, left, "TeaExhibitNotes", 14, GOOD)
	var right := VBoxContainer.new()
	right.name = "TeaExhibitActions"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 5)
	columns.add_child(right)
	_button(app, right, "TeaExhibitJoin", "加入茶器旅行展", func(): _send(app, "join"))
	for cup in CUPS:
		_button(app, right, "TeaExhibitFire_" + cup, "燒%s杯" % CUP_NAME[cup], func(): _send(app, "fire:" + cup))
	for cup in CUPS:
		_button(app, right, "TeaExhibitPack_" + cup, "裝箱%s杯" % CUP_NAME[cup], func(): _send(app, "pack:" + cup))
	for t in TEAS:
		_button(app, right, "TeaExhibitTea_" + t, "放入%s茶" % TEA_NAME[t], func(): _send(app, "tea:" + t))
	_button(app, right, "TeaExhibitDeliver", "把杯送上展桌", func(): _send(app, "deliver"))
	# 倒茶：來客、茶、杯各自獨立選擇，四種搭配全部可選。
	_group_label(app, right, "TeaExhibitGuestTitle", "來客")
	var guests := _row(right, "TeaExhibitGuests")
	for g in GUESTS:
		var guest_button:=_button(app, guests, "TeaExhibitGuest_" + g, str(GUESTS[g].name), func(): _pick(app, PICK_GUEST, g), true)
		guest_button.icon = TeaPortrait.portrait("host") if g=="chacha" else XinghePortrait.portrait()
		guest_button.expand_icon = true
		guest_button.add_theme_constant_override("icon_max_width", 30)
	var teas := _row(right, "TeaExhibitTeas")
	for t in TEAS:
		_button(app, teas, "TeaExhibitPickTea_" + t, str(TEA_NAME[t]), func(): _pick(app, PICK_TEA, t), true)
	var cups := _row(right, "TeaExhibitCups")
	for c in CUPS:
		_button(app, cups, "TeaExhibitPickCup_" + c, str(CUP_NAME[c]), func(): _pick(app, PICK_CUP, c), true)
	_button(app, right, "TeaExhibitServe", "倒茶", func(): _serve(app))
	_button(app, right, "TeaExhibitClaim", "領回禮", func(): _send(app, "claim"))
	_button(app, right, "TeaExhibitRestart", "再辦一次", func(): _send(app, "restart"))
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.call_deferred(app)

static func _label(app, parent: Node, id: String, size: int, color: Color = INK) -> Label:
	var l: Label = app.label("", size)
	l.name = id
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l

static func _group_label(app, parent: Node, id: String, caption: String) -> void:
	var l := _label(app, parent, id, 13, MUTED)
	l.text = caption

static func _row(parent: Node, id: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = id
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	return row

static func _button(app, parent: Node, id: String, caption: String, callback: Callable, toggle: bool = false) -> Button:
	var b: Button = app.button(caption, callback)
	b.name = id
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 32)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 16)
	b.toggle_mode = toggle
	parent.add_child(b)
	return b

## main._layout_preview: centred, as tall as its content; narrow screens fold to one column.
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(680.0, bounds.x - 24.0)
	var columns := modal.find_child("TeaExhibitColumns", true, false) as GridContainer
	if columns != null:
		columns.columns = 1 if width < 520.0 or _station(app) == "table" else 2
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

static func _cell_for(station: String) -> Vector2i:
	return World.TEA_EXHIBIT_VENUE.CELLS[norm_station(station)]

static func _bag(app) -> Dictionary:
	var me: Variant = app.session.snapshot.get("players", {}).get(app.session.own_id, {})
	var inventory: Variant = (me as Dictionary).get("inventory", {}) if me is Dictionary else {}
	return inventory if inventory is Dictionary else {}

static func _pick(app, key: String, value: String) -> void:
	if not is_open(app):
		return
	# 再按一次同一個選項就取消選取。
	app.modal.set_meta(key, "" if str(app.modal.get_meta(key, "")) == value else value)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = ""
	refresh(app)

static func _serve(app) -> void:
	if not is_open(app):
		return
	var guest := str(app.modal.get_meta(PICK_GUEST, ""))
	var tea_id := str(app.modal.get_meta(PICK_TEA, ""))
	var cup := str(app.modal.get_meta(PICK_CUP, ""))
	if guest.is_empty() or tea_id.is_empty() or cup.is_empty():
		if is_instance_valid(app.modal_feedback):
			app.modal_feedback.text = "先選來客、茶和杯。"
		return
	_send(app, serve_extra(guest, tea_id, cup))

static func _send(app, extra: String) -> void:
	if not is_open(app) or app.modal.has_meta(PENDING):
		return
	var station := _station(app)
	if not allowed(app.session.snapshot, extra, station, _bag(app)):
		refresh(app)
		return
	app.modal.set_meta(PENDING, app.session.counter + 1)
	app.modal.set_meta(PAYLOAD, extra)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = ""
	app.session.perform(ACTION, _cell_for(station), extra)
	refresh(app)

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != ACTION or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	var payload: String = str(app.modal.get_meta(PAYLOAD, ""))
	app.modal.remove_meta(PENDING)
	app.modal.remove_meta(PAYLOAD)
	var ok: bool = bool(result.get("ok", false))
	var parts := payload.split(":")
	var message := str(result.get("message", ""))
	if not ok and message.is_empty():
		message = local_hint(parts[1], parts[2], parts[3]) if parts.size() == 4 and parts[0] == "serve" else DEFAULT_FAIL
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = "" if ok and payload != "claim" else message
	if ok and parts.size() == 4 and parts[0] == "serve":
		app.modal.set_meta(CAPTION, str(GUESTS[parts[1]].served) if parts[1] in GUESTS else "")
		app.modal.set_meta(PICK_TEA, "")
		app.modal.set_meta(PICK_CUP, "")
		var scene := _node(app, SCENE)
		if scene != null:
			scene.call("play_serve", parts[3])
	if ok and app.sound:
		match parts[0]:
			"claim":app.sound.play_cue("reward")
			"serve":app.sound.defer_action("water_pour")
			"pack","deliver":app.sound.play_cue("basket")
			_:app.sound.play_cue("build_set")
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
	if node is BaseButton:
		(node as BaseButton).disabled = locked

static func _text(app, id: String, value: String) -> void:
	var l := _node(app, id) as Label
	if l != null:
		l.text = value
		l.visible = not value.is_empty()

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var station := _station(app)
	var m := state(s)
	var joined := bool(m.get("joined", false))
	var served := id_list(s, "served")
	var bag := _bag(app)
	var pending: bool = app.modal.has_meta(PENDING)
	var fire := firing(s)
	var carried := cargo(s)
	var on_table := delivered(s)
	var stock := tea(s)
	var line := status_text(s, station)
	var status := _node(app, "TeaExhibitStatus") as Label
	if status != null:
		status.text = str(line[0])
		status.add_theme_color_override("font_color", line[1])
	var inventory_line := ""
	if joined:
		match station:
			"kiln":inventory_line = "手邊陶土 ×%d・每次入窯用一份陶土" % int(bag.get("clay",0))
			"rack":inventory_line = "杯箱　青釉 ×%d・琥珀釉 ×%d" % [carried.jade,carried.amber]
			"leaf":inventory_line = "展席茶罐　淺焙 ×%d・深焙 ×%d" % [stock.light,stock.deep]
			"table":
				if int(carried.jade)+int(carried.amber)>0:
					inventory_line = "待送上桌　青釉 ×%d・琥珀釉 ×%d" % [carried.jade,carried.amber]
	_text(app, "TeaExhibitSummary", inventory_line)
	var caption := str(app.modal.get_meta(CAPTION, ""))
	_text(app, "TeaExhibitCaption", caption if station == "table" else str(STATION_CAPTION[station]))
	var notes := PackedStringArray()
	for g in id_list(s, "notes"):
		if g in GUESTS:
			notes.append(str(GUESTS[g].note))
	_text(app, "TeaExhibitNotes", "展間留言\n" + "\n".join(notes) if station == "table" and served.size() == GUESTS.size() else "")
	# 一般動作：站對了才顯示；站對了但現在做不了就停用。
	_show(app, "TeaExhibitJoin", station in ["start", "kiln"] and not joined, pending)
	_show(app, "TeaExhibitRestart", allowed(s, "restart", station, bag), pending)
	for cup in CUPS:
		_show(app, "TeaExhibitFire_" + cup, station == "kiln" and joined, pending or not allowed(s, "fire:" + cup, station, bag))
		_show(app, "TeaExhibitPack_" + cup, station == "rack" and joined, pending or not allowed(s, "pack:" + cup, station, bag))
	for t in TEAS:
		_show(app, "TeaExhibitTea_" + t, station == "leaf" and joined, pending or not allowed(s, "tea:" + t, station, bag))
	_show(app, "TeaExhibitDeliver", allowed(s, "deliver", station, bag), pending)
	_show(app, "TeaExhibitClaim", station == "table" and bool(m.get("earned", false)) and not bool(m.get("claimed", false)), pending)
	# 倒茶區：只在展桌顯示，每個選項各自獨立，只依庫存與是否已招待停用。
	var serving := station == "table" and joined and served.size() < GUESTS.size()
	_show(app, "TeaExhibitGuestTitle", serving, false)
	for g in GUESTS:
		var done: bool = g in served
		var node := _node(app, "TeaExhibitGuest_" + g) as Button
		if node != null:
			node.text = "%s　%s" % [GUESTS[g].name, "✓ 已招待" if done else GUESTS[g].likes]
			node.tooltip_text = "%s：%s" % [GUESTS[g].name, GUESTS[g].likes]
			node.set_pressed_no_signal(str(app.modal.get_meta(PICK_GUEST, "")) == g)
		_show(app, "TeaExhibitGuest_" + g, serving, pending or done)
	for t in TEAS:
		var node := _node(app, "TeaExhibitPickTea_" + t) as Button
		if node != null:
			node.text = "%s茶 ×%d" % [TEA_NAME[t], stock[t]]
			node.set_pressed_no_signal(str(app.modal.get_meta(PICK_TEA, "")) == t)
		_show(app, "TeaExhibitPickTea_" + t, serving, pending or int(stock[t]) <= 0)
	for c in CUPS:
		var node := _node(app, "TeaExhibitPickCup_" + c) as Button
		if node != null:
			node.text = "%s杯 ×%d" % [CUP_NAME[c], on_table[c]]
			node.set_pressed_no_signal(str(app.modal.get_meta(PICK_CUP, "")) == c)
		_show(app, "TeaExhibitPickCup_" + c, serving, pending or int(on_table[c]) <= 0)
	var guest := str(app.modal.get_meta(PICK_GUEST, ""))
	var pick_tea := str(app.modal.get_meta(PICK_TEA, ""))
	var pick_cup := str(app.modal.get_meta(PICK_CUP, ""))
	var ready := not guest.is_empty() and not pick_tea.is_empty() and not pick_cup.is_empty() \
		and allowed(s, serve_extra(guest, pick_tea, pick_cup), station, bag)
	_show(app, "TeaExhibitServe", serving, pending or not ready)
	var actions := _node(app, "TeaExhibitActions")
	if actions != null:
		actions.visible = false
		for c in actions.get_children():
			actions.visible = actions.visible or (c as Control).visible
	var scene := _node(app, SCENE)
	if scene != null:
		scene.custom_minimum_size.y = 185.0 if station == "table" and served.size() == GUESTS.size() else 140.0
		scene.call("present", {"station": station, "joined": joined, "firing": fire, "cargo": carried,
			"delivered": on_table, "served": served})
	if bool(m.get("claimed", false)) and is_instance_valid(app.modal_feedback) and app.modal_feedback.text.is_empty():
		app.modal_feedback.text = "回禮已放進背包。"
	app._layout_preview.call_deferred()
	_focus(app)

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is BaseButton and (owner as BaseButton).disabled):
		return
	for b in app.modal.find_children("TeaExhibit*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return
