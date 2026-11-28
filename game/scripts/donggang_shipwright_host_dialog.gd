extends RefCounted

const Host := preload("res://scripts/donggang_shipwright_host.gd")
const Portrait := preload("res://scripts/donggang_shipwright_host_art.gd")
const MemoryPage := preload("res://scripts/donggang_history_ui.gd")
const HistoryIndex := preload("res://scripts/history_index.gd")
const LAYOUT := "donggang_shipwright_host"
const INK := Color("3e664b")
const DIRECTIONS := {
	"guide": "導覽牌在站牌東邊，可以先看看港口往事。",
	"paint": "沿港邊往東，找到上漆工作台。",
	"flags": "上漆台再往東，是掛旗的木架。",
	"pier": "沿港邊走到東側的試航碼頭。",
}

static func open(app) -> void:
	var visit := Host.visit(app.session.snapshot)
	if visit.is_empty():return
	var body: VBoxContainer = app._open_modal("船匠・%s" % visit.name, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	body.add_theme_constant_override("separation", 12)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	body.add_child(row)
	var portrait := TextureRect.new()
	portrait.name = "DonggangHostPortrait"
	portrait.texture = Portrait.portrait()
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.custom_minimum_size = Vector2(80, 80)
	row.add_child(portrait)

	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 6)
	row.add_child(text)
	var caption: Label = app.label(str(visit.caption), 15)
	caption.name = "DonggangHostCaption"
	caption.add_theme_color_override("font_color", INK)
	text.add_child(caption)
	var line: Label = app.label(str(visit.line), 18)
	line.name = "DonggangHostLine"
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(line)

	var hint: Label = app.label(str(DIRECTIONS.get(visit.site, DIRECTIONS.guide)), 15)
	hint.name = "DonggangHostHint"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_color", INK)
	body.add_child(hint)
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 8)
	actions.add_theme_constant_override("v_separation", 6)
	body.add_child(actions)
	var map: Button = app.button("看港口地圖", func():app._map_menu(open.bind(app), "回到阿榮"))
	map.name = "DonggangHostMap"
	actions.add_child(map)
	var memory: Button = app.button("阿海的回憶", func():MemoryPage.open(app,HistoryIndex.DONGGANG_STORY_ID,open.bind(app)))
	memory.name = "DonggangHostMemory"
	actions.add_child(memory)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = "Esc 回到港邊"
	app._layout_preview.call_deferred()
	if app.controller_navigation:map.grab_focus.call_deferred()

static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(540.0, bounds.x - 24.0)
	modal.size.x = width
	var content := modal.find_child("ModalContent", true, false) as Control
	var scroll := modal.find_child("ModalScroll", true, false) as Control
	var target := 270.0
	if content != null and scroll != null:
		target = modal.get_combined_minimum_size().y - scroll.get_combined_minimum_size().y
		target += content.get_combined_minimum_size().y + 3.0
	modal.size = Vector2(width, minf(target, bounds.y - 16.0))
	modal.position = ((bounds - modal.size) * 0.5).floor()
