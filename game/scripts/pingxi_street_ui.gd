extends RefCounted
const World = preload("res://scripts/world.gd")
const Street = World.PINGXI_STREET
const Art = preload("res://scripts/pingxi_street_art.gd")

const LAYOUT := "pingxi_street"
const MAP_BUTTON := "PingxiMap"
const ART_NAME := "PingxiSiteArt"
const STORY_NAME := "PingxiSiteStory"
const MAP_CAPTION := "打開山城地圖"
const MAP_RETURN := "返回平溪手記"
const INK := Color("303e32")
const MUTED := Color("7a6f58")
const MAX_WIDTH := 720.0
const MARGIN := 24.0
const PICTURE_SIZE := Vector2(128, 112)

static func open(app, site: String) -> void:
	var index := Street.ORDER.find(site)
	if index < 0 or app.session.snapshot.get("region_id", "") != Street.REGION:
		return
	var entry: Dictionary = Street.CASE[index]
	var body: VBoxContainer = app._open_modal(str(entry.title), false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	body.add_theme_constant_override("separation", 12)
	_card(app, body, site, entry)
	var map_button: Button = app.button(MAP_CAPTION, app._map_menu.bind(open.bind(app, site), MAP_RETURN))
	map_button.name = MAP_BUTTON
	map_button.focus_mode = Control.FOCUS_ALL
	map_button.custom_minimum_size = Vector2(0, 40)
	map_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(map_button)
	app._layout_preview.call_deferred()

static func _card(app, parent: Control, id: String, entry: Dictionary) -> void:
	var card := PanelContainer.new()
	card.name = "PingxiSiteCard_" + id
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pad := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 10)
	card.add_child(pad)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	pad.add_child(row)
	var art := TextureRect.new()
	art.name = ART_NAME
	art.texture = Art.picture(id)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art.custom_minimum_size = PICTURE_SIZE
	art.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(art)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var story: Label = app.label(str(entry.text).replace(Street.FACT, "").strip_edges(), 17)
	story.name = STORY_NAME
	story.add_theme_color_override("font_color", INK)
	story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(story)
	if id == "lookout":
		var fact: Label = app.label("地方手記　" + Street.FACT, 15)
		fact.add_theme_color_override("font_color", MUTED)
		fact.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(fact)
	var clue := "沿老街往東，去河岸廣場。" if id == "paper" else ("沿步道往東到觀景臺。" if id == "square" else "想回瑞芳，沿老街向西走到十分站。")
	var next_step: Label = app.label(clue, 15)
	next_step.add_theme_color_override("font_color", MUTED)
	next_step.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	next_step.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(next_step)
	parent.add_child(card)

# ------------------------------------------------------------------- layout --

## main._layout_preview：置中、高度跟內容；1024×640 與 1280×800（含放大字）都不超出畫面，
## 內容太高時由 ModalScroll 捲動。
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	if not is_instance_valid(modal):
		return
	var width := maxf(280.0, minf(MAX_WIDTH, bounds.x - MARGIN))
	var cap := maxf(200.0, bounds.y - 16.0)
	modal.size.x = width
	var outer := modal.find_child("ModalScroll", true, false) as Control
	var content := modal.find_child("ModalContent", true, false) as Control
	var height := minf(cap, 520.0)
	if outer != null and content != null:
		var chrome: float = modal.get_combined_minimum_size().y - outer.get_combined_minimum_size().y
		height = minf(cap, chrome + content.get_combined_minimum_size().y + 2.0)
	modal.size = Vector2(width, height)
	modal.position = Vector2(floorf((bounds.x - width) / 2.0), floorf((bounds.y - height) / 2.0))
