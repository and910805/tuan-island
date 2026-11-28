extends RefCounted
## 冬至長桌旁的坐下聊聊（選配）。只讀快照、不送任何動作到伺服器；看完或按 Esc 都不給任何東西。
## 入口：SolsticeStoriesUI.open(app, back)，back 是呼叫端給的 Callable（回到冬至頁），避免互相 preload。
const Portraits = preload("res://scripts/life_ui_theme.gd")
const Stories = preload("res://scripts/winter_solstice_stories.gd")
const KITCHEN = preload("res://assets/life-art/festival-scenes/solstice-tableside.webp")

const LAYOUT := "winter_solstice_story"
const TITLE := "冬至・桌邊故事"
const ART := "SolsticeStoryArt"
const LINE := "SolsticeStoryLine"
const BACK := "SolsticeStoryBack"
const GUEST := "SolsticeStoryGuest_"
const ART_SIZE := Vector2(0, 176)
const PORTRAIT := 96
const PORTRAIT_AT := Vector2(16, ART_SIZE.y - PORTRAIT - 20)
const INK := Color("303e32")
const DIM := Color("5b6454")
const FRAME := Color("fff8e4")
const EDGE := Color("6b5a3e")

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout", "") == LAYOUT

static func open(app, back: Callable = Callable()) -> void:
	var snapshot: Dictionary = app.session.snapshot
	var ids := Stories.available(snapshot)
	if ids.is_empty():return
	var body: VBoxContainer = app._open_modal(TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta("solstice_story_back", back)
	app.modal.set_meta("solstice_story_year", Stories.year(snapshot))
	body.add_theme_constant_override("separation", 6)

	var art := Control.new()
	art.name = ART
	art.custom_minimum_size = ART_SIZE
	art.clip_contents = true
	body.add_child(art)
	var wide := TextureRect.new()
	wide.texture = KITCHEN
	wide.set_anchors_preset(Control.PRESET_FULL_RECT)
	wide.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wide.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	wide.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	wide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.add_child(wide)
	var frame := PanelContainer.new()
	frame.name = "SolsticeStoryPortraitFrame"
	frame.position = PORTRAIT_AT
	frame.add_theme_stylebox_override("panel", _box(FRAME, 4))
	art.add_child(frame)
	var portrait := TextureRect.new()
	portrait.name = "SolsticeStoryPortrait"
	portrait.custom_minimum_size = Vector2(PORTRAIT, PORTRAIT)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	frame.add_child(portrait)

	var panel := PanelContainer.new()
	panel.name = "SolsticeStoryText"
	panel.add_theme_stylebox_override("panel", _box(FRAME, 10))
	body.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	panel.add_child(col)
	var head: Label = app.label("", 18)
	head.name = "SolsticeStoryTitle"
	head.add_theme_color_override("font_color", INK)
	col.add_child(head)
	var line: Label = app.label("", 17)
	line.name = LINE
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.y = 52
	line.add_theme_color_override("font_color", INK)
	col.add_child(line)
	var aside: Label = app.label("", 15)
	aside.name = "SolsticeStoryAside"
	aside.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	aside.add_theme_color_override("font_color", DIM)
	col.add_child(aside)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	body.add_child(footer)
	var guests := HFlowContainer.new()
	guests.name = "SolsticeStoryGuests"
	guests.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	guests.add_theme_constant_override("h_separation", 8)
	footer.add_child(guests)
	for id in ids:
		var g: Button = app.button(str(Stories.GUESTS[id]), _show.bind(app, id))
		g.name = GUEST + id
		g.toggle_mode = true
		g.focus_mode = Control.FOCUS_ALL
		g.icon = Portraits.icon(id)
		g.add_theme_constant_override("icon_max_width", 28)
		g.add_theme_font_size_override("font_size", 17)
		g.visible = ids.size() > 1
		guests.add_child(g)
	var back_button: Button = app.button("起身回長桌", _leave.bind(app))
	back_button.name = BACK
	back_button.focus_mode = Control.FOCUS_ALL
	back_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	footer.add_child(back_button)
	_show(app, ids[0])
	app._layout_preview.call_deferred()
	var focus_target: Control = (guests.get_child(0) if ids.size() > 1 else back_button) as Control
	focus_target.grab_focus.call_deferred()

static func _box(color: Color, pad: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_border_width_all(2)
	s.border_color = EDGE
	s.set_content_margin_all(pad)
	return s

static func _node(app, id: String) -> Node:
	return app.modal.find_child(id, true, false) if is_open(app) else null

static func _show(app, id: String) -> void:
	if not is_open(app):
		return
	var info := Stories.chapter(id, int(app.modal.get_meta("solstice_story_year")))
	var head := _node(app, "SolsticeStoryTitle") as Label
	var line := _node(app, LINE) as Label
	var aside := _node(app, "SolsticeStoryAside") as Label
	head.text = "%s・%s" % [Stories.GUESTS[id], info.title]
	line.text = info.line
	aside.text = info.aside
	var portrait := _node(app, "SolsticeStoryPortrait") as TextureRect
	var frame := _node(app, "SolsticeStoryPortraitFrame") as Control
	portrait.texture = Portraits.icon(id)
	for b in app.modal.find_children(GUEST + "*", "Button", true, false):
		(b as Button).set_pressed_no_signal(b.name == GUEST + id)
	var panel := _node(app, "SolsticeStoryText") as Control
	if panel.has_meta("reveal"):
		(panel.get_meta("reveal") as Tween).kill()
	frame.position = PORTRAIT_AT
	panel.modulate.a = 1.0
	if bool(app.view.reduced_motion):return
	frame.position.y += 8
	panel.modulate.a = 0.42
	var reveal := panel.create_tween().set_parallel(true).set_ease(Tween.EASE_OUT)
	panel.set_meta("reveal", reveal)
	reveal.tween_property(frame, "position", PORTRAIT_AT, 0.24)
	reveal.tween_property(panel, "modulate:a", 1.0, 0.24)

static func _leave(app) -> void:
	if not is_open(app):
		return
	var back: Variant = app.modal.get_meta("solstice_story_back", Callable())
	if back is Callable and (back as Callable).is_valid():
		(back as Callable).call()
	else:
		app._close_modal()

## main._layout_preview: 置中、依內容高度，1024×640 @125% 不捲動。
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(700.0, bounds.x - 24.0)
	var cap := bounds.y - 16.0
	var height := minf(cap, 500.0)
	modal.size.x = width
	var outer := modal.find_child("ModalScroll", true, false) as Control
	var content := modal.find_child("ModalContent", true, false) as Control
	if outer != null and content != null:
		var chrome: float = modal.get_combined_minimum_size().y - outer.get_combined_minimum_size().y
		height = minf(cap, chrome + content.get_combined_minimum_size().y + 2.0)
	modal.size = Vector2(width, height)
	modal.position = Vector2(floorf((bounds.x - width) / 2.0), floorf((bounds.y - height) / 2.0))
