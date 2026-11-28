extends RefCounted

const Show = preload("res://scripts/wangan_harvest_show.gd")
const World = preload("res://scripts/world.gd")
const Art = preload("res://scripts/inventory_item_art.gd")
const Album = preload("res://scripts/wangan_harvest_album_ui.gd")
const ThemeArt = preload("res://scripts/life_ui_theme.gd")
const TeaArt = preload("res://scripts/tea_resident_art.gd")
const FlowerArt = preload("res://scripts/flower_resident_art.gd")
const PANEL := "HarvestShowBody"
const LAYOUT := "wangan_harvest_show"

const HOST_PORTRAIT = preload("res://assets/life-art/festival-scenes/wangan-harvest-host.png")
const TABLE = preload("res://assets/ui-life/rounded-wood-table-wide.png")
const PLAQUE = preload("res://assets/ui-life/handcarved-home-sign.png")
const CEREMONY_BODY := "HarvestCeremony"
const RESIDENT_BODY := "HarvestResidentExhibits"

static func open(app, from_host := false) -> void:
	var body: VBoxContainer = app._open_modal("茂叔・望安秋收展" if from_host else "望安秋收展", false, true)
	body.name = PANEL
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta("harvest_from_host", from_host)
	app.modal.set_meta("harvest_picks", PackedStringArray())
	refresh(app)

static func layout(app, bounds: Vector2) -> void:
	if _ceremony_is_open(app):
		_ceremony_layout(app, bounds)
		return
	var modal: Control = app.modal
	var scroll := modal.find_child("ModalScroll", true, false) as Control
	var body := modal.find_child(PANEL, true, false) as Control
	if body == null: body = modal.find_child(RESIDENT_BODY, true, false) as Control
	var width := minf(720.0, bounds.x - 24.0)
	modal.size.x = width
	var height := minf(560.0, bounds.y - 20.0)
	if scroll != null and body != null:
		var chrome := modal.get_combined_minimum_size().y - scroll.get_combined_minimum_size().y
		height = minf(height, chrome + body.get_combined_minimum_size().y + 4.0)
	modal.size = Vector2(width, height)
	modal.position = ((bounds - modal.size) * 0.5).floor()

static func refresh(app) -> void:
	if not is_instance_valid(app.modal): return
	var body := app.modal.find_child(PANEL, true, false) as VBoxContainer
	if body == null: return
	var snapshot: Dictionary = app.session.snapshot
	var player: Dictionary = snapshot.get("players", {}).get(app.session.own_id, {})
	var view: Dictionary = snapshot.get(Show.VIEW_KEY, {})
	var time := float(snapshot.get("time", 0.0))
	var calendar := Show.calendar(time)
	var phase := str(calendar.phase)
	var site := World.harvest_show_cell(snapshot)
	var position := Vector2(float(player.get("x", INF)), float(player.get("y", INF)))
	var near := str(snapshot.get("region_id", "")) == World.REGIONS.HOME and position.distance_to(Vector2(site) + Vector2(0.5, 0.5)) <= World.WANGAN_HARVEST_REACH
	var can_watch := near and Show.ceremony_open(time)
	var bag: Dictionary = player.get("inventory", {})
	var eligible := PackedStringArray()
	for item: String in bag:
		if int(bag[item]) > 0 and not Show.category_of(item).is_empty():
			eligible.append(item)
	eligible.sort()
	var selected: PackedStringArray = app.modal.get_meta("harvest_picks")
	var trimmed := PackedStringArray()
	for item: String in selected:
		if item in eligible: trimmed.append(item)
	selected = trimmed
	app.modal.set_meta("harvest_picks", selected)
	var pending: int = app.modal.get_meta("harvest_pending", 0)
	var resident_fallback: bool = (snapshot.get(World.WANGAN_HARVEST_RESIDENTS_KEY, []) as Array).any(func(row): return not row.has("x"))
	var public_open: bool = not snapshot.get(Show.EXHIBIT_KEY, {}).get("entries", []).is_empty()
	var stamp := [phase, near, site, eligible, view, selected, pending, can_watch, calendar.year, resident_fallback, public_open]
	if app.modal.get_meta("harvest_stamp", []) == stamp: return
	app.modal.set_meta("harvest_stamp", stamp.duplicate(true))
	var focus: Control = body.get_viewport().gui_get_focus_owner()
	var focus_name := String(focus.name) if is_instance_valid(focus) and body.is_ancestor_of(focus) else ""
	for child: Node in body.get_children():
		body.remove_child(child)
		child.queue_free()
	if app.modal.get_meta("harvest_from_host", false) and not view.get("arranged", false):
		_wrap(app, body, "過來看看。每一桌都藏著一點這年秋天的味道。")
	_render(app, body, view, phase, near, eligible, selected, pending, can_watch, int(calendar.year), resident_fallback, public_open)
	if not focus_name.is_empty():
		var next_focus := body.find_child(focus_name, true, false) as Control
		if next_focus != null: next_focus.grab_focus.call_deferred()
	app._layout_preview.call_deferred()

static func _render(app, body: VBoxContainer, view: Dictionary, phase: String, near: bool,
		eligible: PackedStringArray, selected: PackedStringArray, pending: int, can_watch: bool, year: int, resident_fallback: bool, public_open: bool) -> void:
	var assessed: bool = view.get("arranged", false)
	var goods: Array = view.get("items", []) if assessed else Array(selected)
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", ThemeArt.panel_style())
	body.add_child(header)
	var exhibit := VBoxContainer.new()
	exhibit.add_theme_constant_override("separation", 6)
	header.add_child(exhibit)
	var heading: Label = app.heading_label("本屆主題・" + str(Show.program(year).title), 21)
	heading.name = "HarvestTheme"
	exhibit.add_child(heading)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	exhibit.add_child(row)
	for index in Show.MAX_ITEMS:
		var item := str(goods[index]) if index < goods.size() else ""
		var cell := PanelContainer.new()
		cell.custom_minimum_size = Vector2(50, 46)
		var slot_style := StyleBoxFlat.new()
		slot_style.bg_color = Color("e4c196") if item.is_empty() else Color("fff1d4")
		slot_style.border_color = Color("b18559")
		slot_style.set_border_width_all(2)
		cell.add_theme_stylebox_override("panel", slot_style)
		row.add_child(cell)
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(32, 32)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if not item.is_empty():
			icon.texture = Art.icon(item)
			cell.tooltip_text = str(World.NAMES.get(item, item))
		cell.add_child(icon)
	if can_watch and not assessed:
		body.add_child(_watch_button(app))
	if assessed:
		var categories := int(view.get("score", 0))
		exhibit.add_child(app.label("本屆展示　%d 件・涵蓋 %d 類" % [goods.size(), categories], 17))
		_wrap(app, body, Show.COMMENTS[clampi(categories, 0, Show.COMMENTS.size() - 1)])
		_wrap(app, body, "歷年最高 %d 類・參展 %d 屆" % [int(view.get("best", 0)), (view.get("log", []) as Array).size()])
		var from_host := bool(app.modal.get_meta("harvest_from_host", false))
		var album: Button = app.button("看手帳小卡", Album.open.bind(app, open.bind(app, from_host)))
		album.name = "HarvestAlbumFromShow"
		var actions := HBoxContainer.new()
		actions.alignment = BoxContainer.ALIGNMENT_END
		actions.add_theme_constant_override("separation", 8)
		body.add_child(actions)
		if can_watch: actions.add_child(_watch_button(app))
		if resident_fallback: actions.add_child(_browse_button(app))
		if public_open: actions.add_child(_public_button(app))
		actions.add_child(album)
		return
	var categories := {}
	for item in goods:
		categories[Show.category_of(str(item))] = true
	exhibit.add_child(app.label("已挑 %d / %d 件・涵蓋 %d 類" % [goods.size(), Show.MAX_ITEMS, categories.size()], 17))
	if phase not in ["open", "replay"]:
		_wrap(app, body, "秋 5 日早上八點開展，晚上八點收攤。秋 6 日可補展。")
		return
	if not near:
		_wrap(app, body, "到渡口的秋收展桌就能挑選展品。")
		body.add_child(app.button("查看步行路線", app._calendar_open_route.bind(Show.KEY, "home")))
		if resident_fallback: body.add_child(_browse_button(app))
		return
	var instruction := "挑 2–6 件作物或料理給茂叔看。展品會留在背包。"
	if phase == "open":
		instruction = "挑 2–6 件作物或料理。展出會顯示遊戲暱稱，物品仍留在背包。"
	_wrap(app, body, instruction)
	var submit: Button = app.button("等茂叔看一看…" if pending > 0 else "請茂叔看展", _submit.bind(app, selected))
	submit.name = "HarvestSubmit"
	submit.disabled = pending > 0 or goods.size() < Show.MIN_ITEMS
	submit.size_flags_horizontal = Control.SIZE_SHRINK_END
	submit.custom_minimum_size.x = 156
	submit.add_theme_stylebox_override("normal", ThemeArt.surface(Color("405942"), Color("253727"), 12, 6))
	submit.add_theme_stylebox_override("hover", ThemeArt.surface(Color("56734f"), Color("253727"), 12, 6))
	submit.add_theme_color_override("font_color", Color("fff1d5"))
	submit.add_theme_color_override("font_hover_color", Color("fff1d5"))
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 8)
	body.add_child(actions)
	if resident_fallback: actions.add_child(_browse_button(app))
	if public_open: actions.add_child(_public_button(app))
	actions.add_child(submit)
	if eligible.is_empty():
		_wrap(app, body, "背包裡還沒有可展示的農產。可以帶蘿蔔、小麥或家裡做的料理。")
		return
	if eligible.size() < Show.MIN_ITEMS:
		_wrap(app, body, "再帶一種農產或料理，就可以開始展出。")
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	body.add_child(grid)
	for item: String in eligible:
		var name := str(World.NAMES.get(item, item))
		var is_selected := item in selected
		var pick: Button = app.button(("✓ " if is_selected else "") + name, _toggle.bind(app, item))
		pick.name = "HarvestPick_" + item
		pick.icon = Art.icon(item)
		pick.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		pick.add_theme_constant_override("icon_max_width", 32)
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.custom_minimum_size.y = 44
		pick.disabled = pending > 0 or (not is_selected and goods.size() >= Show.MAX_ITEMS)
		pick.tooltip_text = str(Show.CATEGORY_NAMES[Show.category_of(item)])
		grid.add_child(pick)

static func _wrap(app, body: VBoxContainer, value: String) -> void:
	var line: Label = app.label(value, 17)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(line)

static func _watch_button(app) -> Button:
	var button: Button = app.button("看茂叔掛牌", open_ceremony.bind(app))
	button.name = "HarvestCeremonyEnter"
	return button

static func _browse_button(app) -> Button:
	var from_host := bool(app.modal.get_meta("harvest_from_host", false))
	var button: Button = app.button("看居民展品", open_residents.bind(app, "", from_host))
	button.name = "HarvestResidentBrowse"
	return button

static func _public_button(app) -> Button:
	var button: Button = app.button("看玩家展品", _open_public.bind(app))
	button.name = "HarvestPublicBrowse"
	return button

static func _open_public(app) -> void:
	var snapshot: Dictionary = app.session.snapshot
	var exhibit: Dictionary = snapshot.get(Show.EXHIBIT_KEY, {})
	var entries: Array = exhibit.get("entries", [])
	if exhibit.get("phase") != "open" or entries.is_empty(): return
	var picks: PackedStringArray = app.modal.get_meta("harvest_picks", PackedStringArray())
	var back := _restore_picks.bind(app, picks, bool(app.modal.get_meta("harvest_from_host", false)))
	_public_page(app, exhibit, Show.exhibit_index(float(snapshot.time), entries.size()), back)

static func _public_page(app, exhibit: Dictionary, index: int, back: Callable) -> void:
	var entries: Array = exhibit.entries
	var authors: Array = exhibit.get("authors", [])
	var body: VBoxContainer = app._open_modal("渡口展桌・玩家展品", false, true)
	body.name = RESIDENT_BODY
	app.modal.set_meta("life_modal_layout", LAYOUT)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", ThemeArt.panel_style())
	body.add_child(frame)
	var card := VBoxContainer.new()
	frame.add_child(card)
	var name: Label = app.heading_label(str(authors[index]) if index < authors.size() else "島民", 21)
	name.name = "HarvestPublicAuthor"
	card.add_child(name)
	_exhibit_goods(app, card, entries[index], "HarvestPublicGoods")
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	body.add_child(actions)
	if entries.size() > 1:
		var next: Button = app.button("下一桌", _public_page.bind(app, exhibit, (index + 1) % entries.size(), back))
		next.name = "HarvestPublicNext"
		actions.add_child(next)
	var close: Button = app.button("回秋收展", back)
	close.name = "HarvestPublicBack"
	actions.add_child(close)
	app._layout_preview.call_deferred()

static func open_residents(app, table_id: String, from_host := false) -> void:
	var rows: Array = app.session.snapshot.get(World.WANGAN_HARVEST_RESIDENTS_KEY, [])
	var displayed := rows.filter(func(row): return table_id.is_empty() or row.id == table_id)
	if displayed.is_empty(): return
	var picks := PackedStringArray()
	if table_id.is_empty() and is_instance_valid(app.modal):
		picks = app.modal.get_meta("harvest_picks", picks)
	app.sound.play_cue("journal_page")
	var heading := "居民展品" if table_id.is_empty() else "%s的秋收展桌" % displayed[0].name
	var body: VBoxContainer = app._open_modal(heading, false, true)
	body.name = RESIDENT_BODY
	app.modal.set_meta("life_modal_layout", LAYOUT)
	var display_parent: Container = body
	if table_id.is_empty():
		var spread := HBoxContainer.new()
		spread.add_theme_constant_override("separation", 10)
		body.add_child(spread)
		display_parent = spread
	for row: Dictionary in displayed:
		var frame := PanelContainer.new()
		frame.add_theme_stylebox_override("panel", ThemeArt.panel_style())
		frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		display_parent.add_child(frame)
		var card := VBoxContainer.new()
		card.add_theme_constant_override("separation", 6)
		frame.add_child(card)
		var compact := table_id.is_empty()
		var speaker_row := HBoxContainer.new()
		speaker_row.add_theme_constant_override("separation", 10)
		card.add_child(speaker_row)
		var portrait := _resident_portrait(str(row.name))
		if portrait != null:
			var portrait_frame := PanelContainer.new()
			portrait_frame.name = "HarvestResidentPortraitFrame"
			portrait_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			portrait_frame.add_theme_stylebox_override("panel", ThemeArt.surface(Color("fff1d4"), Color("b18559"), 8, 3))
			speaker_row.add_child(portrait_frame)
			var picture := TextureRect.new()
			picture.name = "HarvestResidentPortrait"
			picture.texture = portrait
			picture.tooltip_text = str(row.name)
			var extent := 56.0 if compact else 72.0
			picture.custom_minimum_size = Vector2(extent, extent)
			picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
			portrait_frame.add_child(picture)
		var heads := VBoxContainer.new()
		heads.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		heads.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		heads.add_theme_constant_override("separation", 2)
		speaker_row.add_child(heads)
		var speaker: Label = app.label(str(row.name), 16)
		speaker.name = "HarvestResidentSpeaker"
		speaker.add_theme_color_override("font_color", Color("7a4e2b"))
		heads.add_child(speaker)
		var title: Label = app.heading_label(str(row.title), 19 if compact else 21)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title.name = "HarvestResidentTitle"
		heads.add_child(title)
		_exhibit_goods(app, card, row.items, "HarvestResidentGoods")
		var dialogue: Label = app.label("「%s」" % row.line, 16 if compact else 17)
		dialogue.name = "HarvestResidentLine"
		dialogue.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.add_child(dialogue)
	if table_id.is_empty():
		var back: Button = app.button("回秋收展", _restore_picks.bind(app, picks, from_host))
		back.name = "HarvestResidentBack"
		back.size_flags_horizontal = Control.SIZE_SHRINK_END
		body.add_child(back)
	app._layout_preview.call_deferred()

## Existing pixel portraits: Xiao Li / Milu from the resident atlas, Chacha and Alei from their own art.
static func _resident_portrait(resident: String) -> Texture2D:
	match resident:
		"小栗": return ThemeArt.icon("xiaoli")
		"米露": return ThemeArt.icon("milu")
		"茶茶": return TeaArt.portrait("host")
		"阿蕾": return FlowerArt.portrait_texture()
	return null

static func _exhibit_goods(app, card: VBoxContainer, ids: Array, node_name: String) -> void:
	var items := HFlowContainer.new()
	items.name = node_name
	items.alignment = FlowContainer.ALIGNMENT_CENTER
	items.add_theme_constant_override("h_separation", 8)
	card.add_child(items)
	for item: String in ids:
		var exhibit := VBoxContainer.new()
		exhibit.custom_minimum_size.x = 84
		items.add_child(exhibit)
		var icon := TextureRect.new()
		icon.texture = Art.icon(item)
		icon.custom_minimum_size = Vector2(42, 42)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		exhibit.add_child(icon)
		var name: Label = app.label(str(World.NAMES.get(item, item)), 15)
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name.autowrap_mode = TextServer.AUTOWRAP_OFF
		exhibit.add_child(name)

static func _toggle(app, item: String) -> void:
	var selected: PackedStringArray = app.modal.get_meta("harvest_picks")
	var index := selected.find(item)
	if index >= 0:
		selected.remove_at(index)
	elif selected.size() < Show.MAX_ITEMS:
		selected.append(item)
	app.modal.set_meta("harvest_picks", selected)
	refresh(app)

static func _submit(app, selected: PackedStringArray) -> void:
	var sequence: int = app.session.counter + 1
	app.modal.set_meta("harvest_pending", sequence)
	app.session.perform(Show.ACTION, World.harvest_show_cell(app.session.snapshot), "arrange:" + ",".join(selected))
	refresh(app)

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != Show.ACTION or not is_instance_valid(app.modal): return
	if int(app.modal.get_meta("harvest_pending", 0)) != sequence: return
	app.modal.remove_meta("harvest_pending")
	if not bool(result.get("ok", false)):
		app._notice(str(result.get("message", "目前無法送出，請再試一次。")), false)
	else:
		app.sound.play_cue("reward")
	refresh(app)

static func _ceremony_is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta("harvest_ceremony")

static func open_ceremony(app) -> void:
	if not is_instance_valid(app.modal) or _ceremony_is_open(app):
		return
	var snapshot: Dictionary = app.session.snapshot
	var time := float(snapshot.get("time", 0.0))
	var player: Dictionary = snapshot.get("players", {}).get(app.session.own_id, {})
	var position := Vector2(float(player.get("x", INF)), float(player.get("y", INF)))
	var site := World.harvest_show_cell(snapshot)
	if str(snapshot.get("region_id", "")) != World.REGIONS.HOME or not Show.ceremony_open(time):
		return
	if position.distance_to(Vector2(site) + Vector2(0.5, 0.5)) > World.WANGAN_HARVEST_REACH:
		return
	var picks: PackedStringArray = app.modal.get_meta("harvest_picks", PackedStringArray())
	var from_host := bool(app.modal.get_meta("harvest_from_host", false))
	var program := Show.program(int(Show.calendar(time).year))
	var body: VBoxContainer = app._open_modal("茂叔掛上秋收名牌", false, true)
	body.name = CEREMONY_BODY
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta("harvest_ceremony", true)
	body.add_theme_constant_override("separation", 10)

	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", ThemeArt.surface(Color("38291d"), Color("744d2c"), 10, 7))
	body.add_child(frame)
	var scene := HarvestCeremonyPlaque.new()
	scene.name = "HarvestCeremonyPlaque"
	scene.crop = Art.icon(str(program.icon))
	frame.add_child(scene)

	var title: Label = app.heading_label(str(program.title), 15)
	title.name = "HarvestCeremonyTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_color_override("font_color", Color("432511"))
	title.hide()
	scene.add_child(title)
	scene.resized.connect(func(): scene.place_title(title))

	var dialogue: Label = app.label("茂叔　「%s」" % program.dialogue, 18)
	dialogue.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(dialogue)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 8)
	body.add_child(actions)
	var skip: Button = app.button("略過動畫", scene.finish)
	skip.name = "HarvestCeremonySkip"
	actions.add_child(skip)
	var back: Button = app.button("回秋收展", _ceremony_back.bind(app, picks, from_host))
	back.name = "HarvestCeremonyBack"
	actions.add_child(back)
	scene.revealed.connect(func():
		if not _ceremony_is_open(app):
			return
		scene.place_title(title)
		title.show()
		var had_focus := skip.has_focus()
		skip.hide()
		if had_focus:
			back.grab_focus()
		# Immediate reveal can follow the festival notice in reduced motion mode.
		app.sound.play_cue("harvest_plaque", true)
	)
	if app.view.reduced_motion:
		scene.finish()
	else:
		scene.start()
	app._layout_preview.call_deferred()

static func _ceremony_layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var scroll := modal.find_child("ModalScroll", true, false) as Control
	var body := modal.find_child(CEREMONY_BODY, true, false) as Control
	var width := minf(620.0, bounds.x - 24.0)
	modal.size.x = width
	var chrome := modal.get_combined_minimum_size().y - scroll.get_combined_minimum_size().y
	var height := minf(bounds.y - 20.0, chrome + body.get_combined_minimum_size().y + 4.0)
	modal.size = Vector2(width, height)
	modal.position = ((bounds - modal.size) * 0.5).floor()

static func _ceremony_back(app, picks: PackedStringArray, from_host: bool) -> void:
	if _ceremony_is_open(app):
		_restore_picks(app, picks, from_host)

static func _restore_picks(app, picks: PackedStringArray, from_host: bool) -> void:
	open(app, from_host)
	app.modal.set_meta("harvest_picks", picks)
	refresh(app)

class HarvestCeremonyPlaque extends Control:
	signal revealed
	const DURATION := 0.8
	const HEIGHT := 166.0
	var crop: Texture2D
	var progress := 0.0

	func _init() -> void:
		custom_minimum_size.y = HEIGHT
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		set_process(false)
		resized.connect(queue_redraw)

	func start() -> void:
		set_process(true)
		queue_redraw()

	func finish() -> void:
		if progress >= 1.0:
			return
		progress = 1.0
		set_process(false)
		queue_redraw()
		revealed.emit()

	func _process(delta: float) -> void:
		if progress + delta / DURATION >= 1.0:
			finish()
		else:
			progress += delta / DURATION
			queue_redraw()

	func place_title(title: Label) -> void:
		title.position = Vector2(size.x / 2.0 + 13.0, 25.0)
		title.size = Vector2(minf(160.0, size.x * 0.48) - 10.0, 52.0)

	func _draw() -> void:
		var center := size.x / 2.0
		var portrait_size := minf(HEIGHT, size.x * 0.46)
		draw_texture_rect(HOST_PORTRAIT, Rect2(center - portrait_size - 9.0, HEIGHT - portrait_size,
			portrait_size, portrait_size), false)
		var table_width := minf(160.0, size.x * 0.48)
		draw_texture_rect(TABLE, Rect2(center + 8.0, HEIGHT - 76.0, table_width, 72.0), false)
		if crop != null:
			draw_texture_rect(crop, Rect2(center + table_width * 0.35, HEIGHT - 90.0, 40.0, 40.0), false)
		# The carved board turns in place, edge-on at the midpoint.
		var width := maxf(2.0, (table_width - 10.0) * absf(2.0 * progress - 1.0))
		var face := Color.WHITE if progress >= 0.5 else Color("89705b")
		draw_texture_rect(PLAQUE, Rect2(center + 8.0 + (table_width - width) * 0.5, 25.0,
			width, 52.0), false, face)
