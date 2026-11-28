extends RefCounted
## 宜蘭端午河岸：粽攤、香包攤與集合處。規則在 dragon_boat_riverbank.gd，這裡只讀快照並送一種動作
## session.perform(Rules.ACTION, 站點格, site + ":" + item)。集合處提供觀賽對話，並連到既有的 DragonBoatUI。
## 1024×640、125% 字級下內容高度固定在一屏內；結構只建一次，商品列依 offers() 在 refresh 時重建。
##
## 節點名稱：DragonBankStatus, DragonBankStoryText, DragonBankBalance, DragonBankOffers,
##   DragonBankRow_<item>, DragonBankBuy_<item>, DragonBankStory, DragonBankRace
const Art = preload("res://scripts/dragon_boat_riverbank_art.gd")
const Rules = preload("res://scripts/dragon_boat_riverbank.gd")
const DragonBoatUI = preload("res://scripts/dragon_boat_ui.gd")
const Items = preload("res://scripts/inventory_item_art.gd")
const Shell = preload("res://scripts/life_ui_shell.gd")
const World = preload("res://scripts/world.gd")

const LAYOUT := "dragon_boat_riverbank"
const PENDING := "dragon_bank_pending"
const PAYLOAD := "dragon_bank_payload"
const SITE_META := "dragon_bank_site"
const SHOWN_META := "dragon_bank_story_shown"
const SHOPS := ["snacks", "crafts"]
const INK := Color("3b4630")
const MUTED := Color("7a6f58")
const GOOD := Color("3e664b")
const WARN := Color("9c4b32")
const FALLBACK := "這一步沒有完成，請再試一次。"

# ------------------------------------------------------------ pure helpers --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout", "") == LAYOUT

static func site_of(app) -> String:
	return str(app.modal.get_meta(SITE_META, "")) if is_open(app) else ""

## offers() 可回傳 {item: price}、{item: {price}} 或 [{item, price}]；統一成 [{item, price}]。
static func entries(offers: Variant) -> Array:
	var out: Array = []
	if offers is Dictionary:
		var keys: Array = (offers as Dictionary).keys()
		keys.sort()
		for key in keys:
			var value: Variant = offers[key]
			var price := int(value.get("price", 0)) if value is Dictionary else int(value)
			out.append({"item": str(key), "price": price})
	elif offers is Array:
		for value in offers:
			if value is Dictionary and not str(value.get("item", "")).is_empty():
				out.append({"item": str(value.item), "price": int(value.get("price", 0))})
	return out

static func _player(s: Dictionary, viewer: String) -> Dictionary:
	var p: Variant = s.get("players", {}).get(viewer, {})
	return p if p is Dictionary else {}

static func _cell(s: Dictionary, site: String) -> Variant:
	var cell: Variant = Rules.sites(s).get(site, null)
	return cell if cell is Vector2i else null

static func _near(s: Dictionary, viewer: String, site: String) -> bool:
	var cell: Variant = _cell(s, site)
	var p := _player(s, viewer)
	return cell != null and not p.is_empty() \
		and Vector2(float(p.get("x", 0.0)), float(p.get("y", 0.0))).distance_to(Vector2(cell) + Vector2(0.5, 0.5)) <= Rules.REACH

static func _near_board(s: Dictionary, viewer: String) -> bool:
	var at: Variant = DragonBoatUI.points(s).get(DragonBoatUI.POINT, null)
	var p := _player(s, viewer)
	return at is Vector2 and not p.is_empty() \
		and Vector2(float(p.get("x", 0.0)), float(p.get("y", 0.0))).distance_to(at) <= Rules.REACH

static func _open_now(s: Dictionary, site: String) -> bool:
	return Rules.is_public(s) and _cell(s, site) != null

static func _offers(s: Dictionary, site: String) -> Array:
	return entries(Rules.offers(site, float(s.get("time", 0.0)))) if site in SHOPS else []

static func _price_of(s: Dictionary, site: String, item: String) -> int:
	for entry: Dictionary in _offers(s, site):
		if entry.item == item:
			return int(entry.price)
	return -1

static func item_name(item: String) -> String:
	return str(World.NAMES.get(item, item))

# ---------------------------------------------------------------- structure --

static func open(app, site: String) -> void:
	if site != "host" and not site in SHOPS:
		site = "host"
	var body: VBoxContainer = app._open_modal(str(Rules.TITLES.get(site, "端午河岸")), false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(SITE_META, site)
	body.add_theme_constant_override("separation", 8)
	var intro:=HBoxContainer.new()
	intro.add_theme_constant_override("separation", 14)
	body.add_child(intro)
	intro.add_child(Shell.picture(Art.stand_icon(site), 96))
	var words:=VBoxContainer.new()
	words.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	words.alignment=BoxContainer.ALIGNMENT_CENTER
	intro.add_child(words)
	var status: Label = app.label("", 18)
	status.name = "DragonBankStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_color_override("font_color", INK)
	words.add_child(status)
	var story: Label = app.label("", 16)
	story.name = "DragonBankStoryText"
	story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story.add_theme_color_override("font_color", MUTED)
	words.add_child(story)
	if site in SHOPS:
		var balance: Label = app.label("", 17)
		balance.name = "DragonBankBalance"
		balance.add_theme_color_override("font_color", INK)
		words.add_child(balance)
		var offers := VBoxContainer.new()
		offers.name = "DragonBankOffers"
		offers.add_theme_constant_override("separation", 6)
		body.add_child(offers)
	else:
		var row := HFlowContainer.new()
		row.name = "DragonBankActions"
		row.add_theme_constant_override("h_separation", 8)
		row.add_theme_constant_override("v_separation", 6)
		body.add_child(row)
		var talk: Button = app.button("聽聽賽事", _talk.bind(app))
		talk.name = "DragonBankStory"
		var race: Button = app.button("前往划槳聽鼓", _race.bind(app))
		race.name = "DragonBankRace"
		for b: Button in [talk, race]:
			b.focus_mode = Control.FOCUS_ALL
			b.add_theme_font_size_override("font_size", 17)
			row.add_child(b)
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.call_deferred(app)

## 可由 main._layout_preview 呼叫：置中、高度貼合內容，1024×640 的 125% 字級放得下。
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(640.0, bounds.x - 24.0)
	var cap := bounds.y - 16.0
	var height := minf(cap, 480.0)
	var outer := modal.find_child("ModalScroll", true, false) as Control
	var content := modal.find_child("ModalContent", true, false) as Control
	if outer != null and content != null:
		var chrome: float = modal.get_combined_minimum_size().y - outer.get_combined_minimum_size().y
		height = minf(cap, chrome + content.get_combined_minimum_size().y + 2.0)
	modal.size = Vector2(width, height)
	modal.position = Vector2(floorf((bounds.x - width) / 2.0), floorf((bounds.y - height) / 2.0))

# ------------------------------------------------------------------ actions --

static func _feedback(app, text: String) -> void:
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = text

static func _talk(app) -> void:
	if not is_open(app) or site_of(app) != "host":
		return
	var s: Dictionary = app.session.snapshot
	if not _open_now(s, "host") or not _near(s, app.session.own_id, "host"):
		refresh(app)
		return
	app.modal.set_meta(SHOWN_META, true)
	refresh(app)

static func _race(app) -> void:
	if not is_open(app) or app.modal.has_meta(PENDING):
		return
	var s: Dictionary = app.session.snapshot
	if not _near_board(s, app.session.own_id):
		_feedback(app, "走到端午河岸公告牌旁，才能報名划槳。")
		refresh(app)
		return
	DragonBoatUI.open(app)

static func _buy(app, item: String) -> void:
	if not is_open(app) or app.modal.has_meta(PENDING):
		return
	var s: Dictionary = app.session.snapshot
	var site := site_of(app)
	var viewer: String = app.session.own_id
	if not site in SHOPS or not _open_now(s, site):
		_feedback(app, "河岸市集今天沒有營業。")
		refresh(app)
		return
	if not _near(s, viewer, site):
		_feedback(app, "再靠近攤位一點。")
		refresh(app)
		return
	var price := _price_of(s, site, item)
	if price < 0:
		_feedback(app, "今年這個攤位換了商品，請看看新的。")
		refresh(app)
		return
	if int(_player(s, viewer).get("coins", 0)) < price:
		_feedback(app, "鈴幣不夠。")
		refresh(app)
		return
	app.modal.set_meta(PENDING, app.session.counter + 1)
	app.modal.set_meta(PAYLOAD, item)
	_feedback(app, "")
	app.session.perform(Rules.ACTION, _cell(s, site), site + ":" + item)
	refresh(app)

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != Rules.ACTION or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	app.modal.remove_meta(PENDING)
	app.modal.remove_meta(PAYLOAD)
	var ok: bool = bool(result.get("ok", false))
	_feedback(app, str(result.get("message", "" if ok else FALLBACK)))
	if ok and app.sound:
		app.sound.defer_action("basket")
	refresh(app)

static func refresh_open(app) -> void:
	if is_open(app):
		refresh(app)

# ------------------------------------------------------------------ updates --

static func _node(app, id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_open(app) else null

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var site := site_of(app)
	var viewer: String = app.session.own_id
	var open_now := _open_now(s, site)
	var near := open_now and _near(s, viewer, site)
	var pending: bool = app.modal.has_meta(PENDING)
	var time := float(s.get("time", 0.0))

	var status := _node(app, "DragonBankStatus") as Label
	var story := _node(app, "DragonBankStoryText") as Label
	var text := ""
	var color := INK
	if not open_now:
		text = "河岸市集收攤了，端午時節再來。"
		color = WARN
	elif not near:
		text = "走近攤位，才能買東西。" if site in SHOPS else "走近集合處，才能和大家聊聊。"
		color = WARN
	else:
		text = "岸邊等鼓聲" if site=="host" else "夏 4–6 日　端午限定"
	if status != null:
		status.text = text
		status.add_theme_color_override("font_color", color)
	if story != null:
		var show_story: bool = open_now and (site in SHOPS or bool(app.modal.get_meta(SHOWN_META, false)))
		story.text = str(Rules.story(site, time)) if show_story else ""
		story.visible = not story.text.is_empty()

	if site in SHOPS:
		_refresh_shop(app, s, site, open_now, near, pending)
	else:
		var talk := _node(app, "DragonBankStory") as Button
		var race := _node(app, "DragonBankRace") as Button
		if talk != null:
			talk.disabled = not near or pending
		if race != null:
			race.disabled = pending or not _near_board(s, viewer)
			race.tooltip_text = "" if not race.disabled else "走到端午河岸公告牌旁才能報名。"
	_focus(app)

static func _refresh_shop(app, s: Dictionary, site: String, open_now: bool, near: bool, pending: bool) -> void:
	var balance := _node(app, "DragonBankBalance") as Label
	var coins := int(_player(s, app.session.own_id).get("coins", 0))
	if balance != null:
		balance.text = "持有鈴幣  %d" % coins
	var box := _node(app, "DragonBankOffers")
	if box == null:
		return
	var wanted: Array = _offers(s, site) if open_now else []
	var signature := str(wanted)
	if box.get_meta("signature", "") != signature:
		box.set_meta("signature", signature)
		for child in box.get_children():
			box.remove_child(child)
			child.free()
		for entry: Dictionary in wanted:
			_build_row(app, box, str(entry.item), int(entry.price))
	for entry: Dictionary in wanted:
		var button := box.find_child("DragonBankBuy_" + str(entry.item), true, false) as Button
		if button == null:
			continue
		var price := int(entry.price)
		button.disabled = pending or not near or coins < price
		button.tooltip_text = "" if not button.disabled or pending else ("鈴幣不夠。" if near else "再靠近攤位一點。")

static func _build_row(app, box: Control, item: String, price: int) -> void:
	var row := HBoxContainer.new()
	row.name = "DragonBankRow_" + item
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	row.add_child(Shell.picture(Items.icon(item), 40))
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	var title: Label = app.label(item_name(item), 17)
	title.add_theme_color_override("font_color", INK)
	info.add_child(title)
	var cost: Label = app.label("%d 鈴幣" % price, 15)
	cost.add_theme_color_override("font_color", MUTED)
	info.add_child(cost)
	var buy: Button = app.button("購買", _buy.bind(app, item))
	buy.name = "DragonBankBuy_" + item
	buy.focus_mode = Control.FOCUS_ALL
	buy.add_theme_font_size_override("font_size", 17)
	row.add_child(buy)

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
		return
	for b in app.modal.find_children("DragonBank*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return
