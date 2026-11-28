extends RefCounted

const STORY_ART := preload("res://assets/life-art/yuanli-heritage/rushgrass-story.png")
const LAYOUT := "yuanli_rushgrass_story"
const STORY := [
	["田裡長出的藺草", "長梗從水田長出，收割後成束。"],
	["院子裡曬草", "曬成淺金色，再按草梗長短分開。"],
	["手指把草交錯", "一束壓下，一束翻起，再收緊邊緣。"],
	["帽蓆跟著人出門", "藺草能編帽子、坐墊，也能編成蓆。"],
]
const SOURCES := [
	["國家文化記憶庫・藺草文化館", "https://tcmb.culture.tw/zh-tw/detail?id=331976&indexCode=Culture_Place"],
	["農業部・藺草原鄉，灣麗之美", "https://www.moa.gov.tw/ws.php?id=7695"],
]

static func open(app, return_to: Callable = Callable()) -> void:
	var body: VBoxContainer = app._open_modal("灣麗的四季藺草", false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	body.add_theme_constant_override("separation", 8)
	var grid := GridContainer.new()
	grid.name = "YuanliRushgrassPanels"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 8)
	body.add_child(grid)
	for index in STORY.size():
		_add_panel(app, grid, index)

	var note: Label = app.label("工藝小記插畫取材自苑裡。編席日的角色及玩法為原創。", 14)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(note)
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 8)
	var scroll := body.get_parent() as ScrollContainer
	if scroll != null:
		var shell := scroll.get_parent()
		shell.add_child(actions)
		shell.move_child(actions, scroll.get_index() + 1)
	else:
		body.add_child(actions)
	var back: Button = app.button("返回編席日", return_to if return_to.is_valid() else app._close_modal)
	back.name = "YuanliRushgrassBack"
	actions.add_child(back)
	if app.controller_navigation:
		back.grab_focus.call_deferred()
	var sources := VBoxContainer.new()
	sources.name = "YuanliRushgrassSources"
	sources.hide()
	var toggle: Button = app.button("工藝資料", func():
		sources.visible = not sources.visible
		if sources.visible and scroll != null:
			scroll.ensure_control_visible.call_deferred(sources)
	)
	toggle.name = "YuanliRushgrassSourceToggle"
	actions.add_child(toggle)
	body.add_child(sources)
	for source in SOURCES:
		var link := LinkButton.new()
		link.text = source[0]
		link.uri = source[1]
		link.focus_mode = Control.FOCUS_ALL
		link.custom_minimum_size.y = 36
		sources.add_child(link)
	app._layout_preview.call_deferred()

static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	modal.size = Vector2(minf(820.0, bounds.x - 30.0), minf(590.0, bounds.y - 26.0))
	modal.position = ((bounds - modal.size) * 0.5).floor()

static func _add_panel(app, grid: GridContainer, index: int) -> void:
	var card := VBoxContainer.new()
	card.name = "YuanliRushgrassPanel%d" % index
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_stretch_ratio = 1.0
	grid.add_child(card)
	var extent := Vector2i(STORY_ART.get_size()) / 2
	var atlas := AtlasTexture.new()
	atlas.atlas = STORY_ART
	atlas.region = Rect2(Vector2(Vector2i(index % 2, index / 2) * extent), Vector2(extent))
	atlas.filter_clip = true
	var image := TextureRect.new()
	image.texture = atlas
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	image.custom_minimum_size = Vector2(180.0, 88.0)
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(image)
	var heading: Label = app.label(STORY[index][0], 17)
	var description: Label = app.label(STORY[index][1], 14)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card.add_child(heading)
	card.add_child(description)
