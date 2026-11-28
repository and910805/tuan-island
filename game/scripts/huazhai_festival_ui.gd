extends RefCounted

const Festival = preload("res://scripts/huazhai_lantern_festival.gd")
const Lamps = preload("res://scripts/warm_lantern_night_art.gd")
const WarmNightUI = preload("res://scripts/warm_lantern_night_ui.gd")
const Venue = preload("res://scripts/huazhai_festival_art.gd")
const World = preload("res://scripts/world.gd")
const Items = preload("res://scripts/inventory_item_art.gd")
const PAGE := "huazhai_festival_page"
const LAYOUT := "huazhai_festival"

static func open_stall(app) -> void:
	var column := _page(app, "手作燈攤", -1)
	var story: Label = app.label("「紙先貼好，燈才耐吹。」", 16)
	story.name = "HuazhaiStallStory"
	story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(story)
	var offers := VBoxContainer.new()
	offers.name = "HuazhaiStallOffers"
	offers.add_theme_constant_override("separation", 6)
	column.add_child(offers)
	refresh(app)

static func _rebuild_offers(app, offers: Dictionary, year: int) -> void:
	var box := app.modal.find_child("HuazhaiStallOffers", true, false) as VBoxContainer
	if box == null:
		return
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()
	for item: String in offers:
		if Festival.STALL_OFFERS.has(item):
			continue
		var card := PanelContainer.new()
		card.name = "HuazhaiSeasonalCard"
		box.add_child(card)
		var display := HBoxContainer.new()
		display.add_theme_constant_override("separation", 14)
		card.add_child(display)
		var art := TextureRect.new()
		art.name = "HuazhaiSeasonalArt"
		art.texture = Items.icon(item)
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		art.custom_minimum_size = Vector2(72, 72)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		display.add_child(art)
		var inner := VBoxContainer.new()
		inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inner.add_theme_constant_override("separation", 4)
		display.add_child(inner)
		var head: Label = app.label("第 %d 年的紙燈" % year, 17)
		head.name = "HuazhaiSeasonalYear"
		inner.add_child(head)
		var note: Label = app.label("每年輪換花色。買下的燈可以擺在家裡。", 15)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		inner.add_child(note)
		_add_action(app, inner, "Buy_" + item,
			"%s  ·  %d 鈴幣" % [World.NAMES.get(item, item), int(offers[item])],
			Festival.STALL_CELL, "buy:" + item)
	var staples := HBoxContainer.new()
	staples.add_theme_constant_override("separation", 8)
	box.add_child(staples)
	for item: String in Festival.STALL_OFFERS:
		var base := _add_action(app, staples, "Buy_" + item,
			"%s  ·  %d 鈴幣" % [World.NAMES.get(item, item), int(offers[item])], Festival.STALL_CELL, "buy:" + item)
		base.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		base.icon = Items.icon(item)
		base.add_theme_constant_override("icon_max_width", 24)

static func _page(app, title: String, stop: int) -> VBoxContainer:
	var column: VBoxContainer = app._open_modal(title, false, true)
	app.modal.set_meta(PAGE, stop)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	var status: Label = app.label("", 17)
	status.name = "FestivalCalendarStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(status)
	return column

static func open(app) -> void:
	var column := _page(app, "渡口節慶日曆", 0)
	var details := VBoxContainer.new()
	details.name = "HuazhaiCalendarDetails"
	details.add_theme_constant_override("separation", 9)
	column.add_child(details)
	details.add_child(app.heading_label("元宵・花宅燈路", 25))
	details.add_child(app.label("望安渡口　春 10 日 18:00–23:00", 17))
	var story: Label = app.label("小栗：「以前提著燈走這條巷子，風一吹，我就用手護著火。今晚換你帶路吧。」", 17)
	story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(story)
	var routes := HBoxContainer.new()
	routes.add_theme_constant_override("separation", 8)
	details.add_child(routes)
	var route: Button = app.button("在地圖找會場", _open_route.bind(app, false))
	route.name = "HuazhaiRoute"
	routes.add_child(route)
	var market: Button = app.button("找手作燈攤", _open_route.bind(app, true))
	market.name = "HuazhaiStallRoute"
	routes.add_child(market)
	_add_action(app, column, "Join", "走進花宅燈路", Festival.BOARD, "join")
	_add_action(app, column, "Finale", "看廣場點燈", Festival.BOARD, "finale")
	_add_action(app, column, "Skip", "略過演出，完成活動", Festival.BOARD, "finale", false)
	var back: Button = app.button("返回公告板", app._board)
	back.name = "HuazhaiReturnToBoard"
	column.add_child(back)
	refresh(app)

static func _open_route(app, to_stall: bool) -> void:
	var snapshot: Dictionary = app.session.snapshot
	var state: Dictionary = snapshot.get(Festival.VIEW_KEY, {})
	var prep:=Venue.next_preparation_stop(snapshot) if not to_stall else 0
	var target := "stall" if to_stall else (str(prep) if prep>0 else "board")
	if not to_stall and state.get("current_edition", false) and state.get("joined", false) and Festival.venue_phase(snapshot) == "open":
		for stop: int in Festival.STATION_CELLS:
			if stop not in state.get("lit", []):
				target = str(stop)
				break
	app._map_menu(open.bind(app), "返回節慶日曆")
	app.map_view.select_home_route("huazhai:" + target)

static func open_station(app, stop: int) -> void:
	if not Festival.STOPS.has(stop):
		return
	var state: Dictionary = app.session.snapshot.get(Festival.VIEW_KEY, {})
	for riddle: Dictionary in state.get("riddles", []):
		if int(riddle.stop) != stop:
			continue
		var column := _page(app, str(riddle.title), stop)
		var question: Label = app.label(str(riddle.question), 19)
		question.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(question)
		var choices := HBoxContainer.new()
		choices.add_theme_constant_override("separation", 8)
		column.add_child(choices)
		for index: int in range(riddle.choices.size()):
			var choice := _add_action(app, choices, "Answer%d" % index, str(riddle.choices[index]),
				Festival.STATION_CELLS[stop], "light:%d:%d" % [stop, index + 1])
			choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var point := Vector2(Festival.STATION_CELLS[stop]) + Vector2(0.5, 0.5)
		var winter_points := Lamps.points(app.session.snapshot)
		for label: String in winter_points:
			if winter_points[label] == point:
				column.add_child(app.button("查看冬季暖燈夜", WarmNightUI.open.bind(app, label.get_slice(":", 1))))
		refresh(app)
		return

static func layout(app, bounds: Vector2) -> void:
	var station: bool = int(app.modal.get_meta(PAGE, 0)) > 0
	app.modal.size = Vector2(minf(520.0 if station else 650.0, bounds.x - 48.0),
		minf(360.0 if station else 490.0, bounds.y - 48.0))
	app.modal.position = (bounds - app.modal.size) * 0.5
	if station:
		app.modal.position.y = bounds.y - app.modal.size.y - 24.0

static func _add_action(app, container: Container, key: String, caption: String,
		cell: Vector2i, extra: String, show := true) -> Button:
	var button: Button = app.button(caption, func() -> void:
		if not is_instance_valid(app.modal) or app.modal.has_meta("huazhai_pending"):
			return
		app.modal.set_meta("huazhai_pending", app.session.counter + 1)
		app.modal.set_meta("huazhai_payload", extra if show else "skip")
		app.session.perform(Festival.ACTION, cell, extra)
	)
	button.name = "Huazhai" + key
	container.add_child(button)
	return button

static func refresh(app) -> void:
	if not is_instance_valid(app.modal) or not app.modal.has_meta(PAGE):
		return
	var status := app.modal.find_child("FestivalCalendarStatus", true, false) as Label
	var snapshot: Dictionary = app.session.snapshot
	var state: Dictionary = snapshot.get(Festival.VIEW_KEY, {})
	var date: Dictionary = state.get("calendar", Festival.calendar(float(snapshot.get("time", 0.0))))
	var stop: int = int(app.modal.get_meta(PAGE))
	var pending: bool = app.modal.has_meta("huazhai_pending")
	var venue_open: bool = Festival.venue_phase(snapshot) == "open"
	if stop == -1:
		var player: Dictionary = snapshot.get("players", {}).get(app.session.own_id, {})
		var coins: int = player.get("coins", 0)
		status.text = "隨身鈴幣  %d" % coins if venue_open else "手作燈攤已收攤。"
		var now := float(snapshot.get("time", 0.0))
		var year := int(Festival.calendar(now).year)
		var offers := Festival.stall_offers(now)
		if app.modal.get_meta("huazhai_stall_year", 0) != year:
			app.modal.set_meta("huazhai_stall_year", year)
			_rebuild_offers(app, offers, year)
		for item: String in offers:
			var purchase := app.modal.find_child("HuazhaiBuy_" + item, true, false) as Button
			if purchase != null:
				purchase.disabled = pending or not venue_open or coins < int(offers[item])
		return
	if stop > 0:
		var lit: bool = stop in state.get("lit", [])
		var active: bool = state.get("current_edition", false) and state.get("joined", false)
		if not active:
			status.text = "今年的燈路要先到公告板加入。"
		else:
			status.text = "這盞燈已經亮了。" if lit else "猜一猜，答對就能點亮紙燈。"
		for index: int in range(3):
			var answer := app.modal.find_child("HuazhaiAnswer%d" % index, true, false) as Button
			if answer != null:
				answer.disabled = pending or lit or not active
		return

	var picnic: bool = snapshot.get("picnic", false)
	var joined: bool = state.get("joined", false) and state.get("current_edition", false)
	var previous_edition: bool = state.get("joined", false) and not joined
	var join := app.modal.find_child("HuazhaiJoin", true, false) as Button
	var finale := app.modal.find_child("HuazhaiFinale", true, false) as Button
	var skip := app.modal.find_child("HuazhaiSkip", true, false) as Button
	var details := app.modal.find_child("HuazhaiCalendarDetails", true, false) as Control
	var back := app.modal.find_child("HuazhaiReturnToBoard", true, false) as Button
	var route := app.modal.find_child("HuazhaiRoute", true, false) as Button
	var stall_route := app.modal.find_child("HuazhaiStallRoute", true, false) as Button
	var has_unlit: bool = venue_open and joined and state.get("lit", []).size() < Festival.STATION_CELLS.size()
	var finished: bool = app.modal.has_meta("huazhai_finale_shown")
	details.visible = not finished
	back.visible = not finished
	route.visible = picnic
	route.text = "找下一盞燈" if has_unlit else ("找備燈位置" if Venue.next_preparation_stop(snapshot)>0 else "在地圖找會場")
	stall_route.visible = venue_open
	join.visible = picnic and state.get("can_join", false)
	join.disabled = pending
	join.text = "補辦花宅燈路" if date.replay else "走進花宅燈路"
	finale.visible = picnic and (joined or previous_edition)
	finale.text = "補看上屆點燈" if previous_edition else "看廣場點燈"
	skip.visible = finale.visible and not finished
	skip.text = "略過上屆演出" if previous_edition else "略過演出，完成活動"
	finale.disabled = pending
	skip.disabled = pending
	if not picnic:
		status.text = "完成渡口野餐後開放。"
	elif finished:
		status.text = "巷燈依序亮起，廣場的米龜也亮了。"
		if app.sound and app.sound.activity_captions:status.text = "〔風鈴聲〕" + status.text
		finale.text = "再看一次點燈"
	elif joined:
		status.text = "燈路 %d / 3。可去西北林邊、種子攤南邊與廣場東側猜燈謎，也可以直接在這裡看點燈。" % state.get("lit", []).size()
	else:
		match date.phase:
			"preparation": status.text = "已裝 %d／3 盞燈罩。春 10 日傍晚開場。"%snapshot.get("huazhai_shades",{}).size()
			"open": status.text = "今晚的燈路已開放。"
			"after": status.text = "正場已結束。春 11 日起可在公告板補辦。"
			_: status.text = "春 9 日備燈，隔天傍晚在渡口開場。"

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != Festival.ACTION or not is_instance_valid(app.modal) or int(app.modal.get_meta("huazhai_pending", 0)) != sequence:
		return
	var payload: String = app.modal.get_meta("huazhai_payload", "")
	app.modal.remove_meta("huazhai_pending")
	app.modal.remove_meta("huazhai_payload")
	if result.get("ok", false) and payload == "finale":
		_show_finale(app)
	elif result.get("ok", false) and payload.begins_with("light:") and app.sound:
		app.sound.play_cue("warm_lantern")
	elif result.get("ok", false) and payload.begins_with("buy:") and app.sound:
		app.sound.play_cue("reward")
	refresh(app)

static func _show_finale(app) -> void:
	app.modal.set_meta("huazhai_finale_shown", true)
	var status := app.modal.find_child("FestivalCalendarStatus", true, false) as Label
	var previous := app.modal.find_child("HuazhaiFinaleStage", true, false) as Control
	if previous != null:
		previous.get_parent().remove_child(previous)
		previous.queue_free()
	var scene := VBoxContainer.new()
	scene.name = "HuazhaiFinaleStage"
	status.add_sibling(scene)
	var turtle := TextureRect.new()
	turtle.name = "HuazhaiRiceTurtle"
	turtle.texture = Venue.RICE_TURTLE
	turtle.custom_minimum_size = Vector2(144, 108)
	turtle.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	turtle.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	scene.add_child(turtle)
	var stage := HBoxContainer.new()
	stage.alignment = BoxContainer.ALIGNMENT_CENTER
	stage.add_theme_constant_override("separation", 20)
	scene.add_child(stage)
	if app.sound:
		app.sound.play_cue("warm_lantern")
	var still: bool = app.view.reduced_motion
	var reveal: Tween = stage.create_tween() if not still else null
	turtle.self_modulate = Color.WHITE if still else Color("70576c")
	for tint: Color in [Color("ffab69"), Color("ffd482"), Color("ffbcaa")]:
		var lantern := TextureRect.new()
		lantern.texture = Lamps.LAMP
		lantern.custom_minimum_size = Vector2(39, 51)
		lantern.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lantern.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lantern.self_modulate = tint if still else Color(tint, 0.15)
		stage.add_child(lantern)
		if reveal != null:
			reveal.tween_property(lantern, "self_modulate", tint, 0.28)
	if reveal != null:
		reveal.tween_property(turtle, "self_modulate", Color.WHITE, 0.45)
