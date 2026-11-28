extends RefCounted
## 第 21 章「全年溫室」說明面板。
## 後端規則與進度在 year_round_greenhouse.gd（快照 year_round_greenhouse
## {ready, planted, grown, complete, marker}），這裡只讀快照、不送動作。
## 野餐與河灣橋都完成後才解鎖連結。

const Greenhouse = preload("res://scripts/year_round_greenhouse.gd")
const ItemArt = preload("res://scripts/inventory_item_art.gd")
const CropCatalog = preload("res://scripts/crop_catalog.gd")
const World = preload("res://scripts/world.gd")

const LAYOUT := Greenhouse.VIEW_KEY
const TITLE := "全年溫室"

const SEASONS := ["spring", "summer", "autumn", "winter"]
const SEASON_LABEL := {"spring": "春", "summer": "夏", "autumn": "秋", "winter": "冬"}
const SEASON_COLOR := {
	"spring": Color("5e8c50"),
	"summer": Color("b84f20"),
	"autumn": Color("9e6818"),
	"winter": Color("3a6090"),
}

# ------------------------------------------------------------------ board --

static func add_board_link(app, parent: VBoxContainer) -> void:
	var s: Dictionary = app.session.snapshot
	if s.get("region_id","home")!=World.REGIONS.HOME or not s.get("picnic", false) or not World.STONE_WORKSHOP.bridge_open(s):
		return
	var link: Button = app.button(TITLE, open.bind(app))
	link.name = "YearGreenhouseLink"
	parent.add_child(link)

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout", "") == LAYOUT

# ------------------------------------------------------------------ open --

static func open(app) -> void:
	var body: VBoxContainer = app._open_modal(TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	body.add_theme_constant_override("separation", 8)

	var stage: Label = app.label("", 17)
	stage.name = "YearGreenhouseStage"
	stage.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(stage)

	var hint: Label = app.label(
		"用星禾的銅框玻璃屋頂和牆、窗、門圍成一間溫室，關門後種下四種作物。",
		14)
	hint.name = "YearGreenhouseHint"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.add_theme_color_override("font_color", Color("7a6a50"))
	body.add_child(hint)

	var cards := GridContainer.new()
	cards.columns = 2
	cards.add_theme_constant_override("h_separation", 8)
	cards.add_theme_constant_override("v_separation", 8)
	body.add_child(cards)
	for season: String in SEASONS:
		_season_card(app, cards, season)

	var map_btn: Button = app.button("查看溫室位置", _route.bind(app))
	map_btn.name = "YearGreenhouseMap"
	map_btn.custom_minimum_size = Vector2(0, 34)
	map_btn.add_theme_font_size_override("font_size", 15)
	body.add_child(map_btn)

	refresh_open(app)
	app._layout_preview.call_deferred()
	if map_btn.visible:map_btn.grab_focus.call_deferred()

static func _season_card(app, parent: Control, season: String) -> void:
	var panel := PanelContainer.new()
	panel.name = "YearGreenhouseSeason_" + season
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)

	var margin := MarginContainer.new()
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 6)
	panel.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	margin.add_child(row)

	var icon_frame := Control.new()
	icon_frame.custom_minimum_size = Vector2(32, 32)
	icon_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon_frame)

	var crop_id: String = Greenhouse.CROP_FOR.get(season, "")
	var icon_tex: Texture2D = ItemArt.icon(crop_id) if not crop_id.is_empty() else null
	if icon_tex != null:
		var icon := TextureRect.new()
		icon.name = "Icon"
		icon.texture = icon_tex
		icon.size = Vector2(32, 32)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_frame.add_child(icon)

	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_constant_override("separation", 1)
	row.add_child(details)

	var crop_name: String = CropCatalog.CROPS.get(crop_id, {}).get("name", crop_id)
	var title_label: Label = app.label(SEASON_LABEL[season] + "　" + crop_name, 15)
	title_label.name = "CropName"
	title_label.add_theme_color_override("font_color", SEASON_COLOR[season])
	details.add_child(title_label)

	var status_label: Label = app.label("", 14)
	status_label.name = "Status"
	status_label.add_theme_color_override("font_color", Color("6a6050"))
	details.add_child(status_label)

# ---------------------------------------------------------------- refresh --

static func refresh_open(app) -> void:
	if not is_open(app):
		return
	var view: Dictionary = app.session.snapshot.get(Greenhouse.VIEW_KEY, {})
	var ready: bool = view.get("ready", false)
	var complete: bool = view.get("complete", false)
	var planted: Array = view.get("planted", [])
	var grown: Array = view.get("grown", [])

	var stage: Label = app.modal.find_child("YearGreenhouseStage", true, false)
	var hint: Label = app.modal.find_child("YearGreenhouseHint", true, false)
	var map_btn: Button = app.modal.find_child("YearGreenhouseMap", true, false)

	if not ready:
		stage.text = "完成渡口野餐並修好河灣橋，就能開始規劃全年溫室。"
		hint.visible = false
		map_btn.visible = false
		for season: String in SEASONS:
			var card: Control = app.modal.find_child("YearGreenhouseSeason_" + season, true, false)
			if is_instance_valid(card):
				card.visible = false
		return

	hint.visible = true
	for season: String in SEASONS:
		var card: Control = app.modal.find_child("YearGreenhouseSeason_" + season, true, false)
		if not is_instance_valid(card):
			continue
		card.visible = true
		var status: Label = card.find_child("Status", true, false)
		if not is_instance_valid(status):
			continue
		if season in grown:
			status.text = "已成熟"
			status.add_theme_color_override("font_color", Color("3e7040"))
		elif season in planted:
			status.text = "生長中"
			status.add_theme_color_override("font_color", Color("7a6a30"))
		else:
			status.text = "尚未種植"
			status.add_theme_color_override("font_color", Color("75634e"))

	if complete:
		stage.text = "四季都成熟了，屋頂已掛上展示牌。"
	elif planted.is_empty():
		stage.text = "在同一間溫室種齊春、夏、秋、冬。"
	else:
		stage.text = "同一間溫室已種 %d 種，成熟 %d 種。" % [planted.size(), grown.size()]
	hint.text = "想留著讓朋友參觀時，先把成熟作物留在田裡。" if complete else "用星禾的銅框玻璃屋頂和牆、窗、門圍成一間溫室，關門後種下四種作物。"
	map_btn.visible = complete

# ------------------------------------------------------------------ layout --

static func layout(app, bounds: Vector2) -> void:
	var dialog: Control = app.modal
	var width := minf(560.0, bounds.x - 24.0)
	dialog.size.x = width
	var scroll: Control = dialog.find_child("ModalScroll", true, false) as Control
	var content: Control = dialog.find_child("ModalContent", true, false) as Control
	var height := content.get_combined_minimum_size().y + dialog.get_combined_minimum_size().y - scroll.get_combined_minimum_size().y + 4.0
	dialog.size = Vector2(width, minf(height, bounds.y - 20.0))
	dialog.position = ((bounds - dialog.size) / 2.0).floor()

# ------------------------------------------------------------------- route --

static func _route(app) -> void:
	var view: Dictionary = app.session.snapshot.get(Greenhouse.VIEW_KEY, {})
	if not view.get("complete", false):
		return
	app._map_menu(open.bind(app), "返回全年溫室")
	if is_instance_valid(app.map_view):
		app.map_view.select_home_route(Greenhouse.VIEW_KEY)
