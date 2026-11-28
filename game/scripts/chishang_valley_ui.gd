extends RefCounted

const Valley := preload("res://scripts/chishang_valley.gd")
const Art := preload("res://scripts/inventory_item_art.gd")
const LAYOUT := "chishang_valley"
const TEXT := {
	"guide": ["田埂上的風", "水圳分在田路兩側。走到橋上，可看到窄渠沿著兩片田流過。稻田是農家的工作區，散步走在田埂上。", "向東沿田路走，北側是打穀棚，過橋就能看到田邊灶和共餐長桌。"],
	"thresh": ["稻穀跟著農家回來", "農家把收割的稻穗帶到棚邊。把穀粒從稻桿分開，才準備碾米。", "棚裡的農具等秋末共餐日再搬出來。"],
	"kitchen": ["鍋裡的米香", "共餐時，農家會把米帶到田邊。大鍋旁留一張小桌，讓客人放上一道自己想分享的配料。", "從這裡沿田埂往東北走，就會到共餐長桌。"],
	"table": ["面向稻田的長桌", "等米炊好了，大伙就坐在田邊開飯。想來的人可以先坐一會，看水渠和田裡的風。", "回程接駁在長桌西邊，沿著田路過橋就能回到站牌。"],
}
const ICONS := {"guide":"rice_seed","thresh":"rice","kitchen":"eggplant_rice","table":"star_rice_ball"}

static func open(app, site: String) -> void:
	if not TEXT.has(site):return
	var body: VBoxContainer = app._open_modal(Valley.SITE_LABELS[site],false,true)
	app.modal.set_meta("life_modal_layout",LAYOUT)
	var feature := HBoxContainer.new()
	feature.add_theme_constant_override("separation",14)
	body.add_child(feature)
	var sprite := TextureRect.new()
	sprite.texture = Art.icon(ICONS[site])
	sprite.custom_minimum_size = Vector2(56,56)
	sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	feature.add_child(sprite)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	feature.add_child(words)
	var lines: Array = TEXT[site]
	var title:Label=app.heading_label(lines[0],22)
	title.name="ChishangGuideHeading"
	words.add_child(title)
	for index in [1,2]:
		var line: Label = app.label(lines[index],16)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.add_child(line)
	var map_button: Button = app.button("打開周邊地圖",app._map_menu.bind(Callable(),""))
	map_button.name = "ChishangAreaMap"
	body.add_child(map_button)
	app._layout_preview.call_deferred()

static func layout(app, bounds: Vector2) -> void:
	var panel: Control = app.modal
	var extent := Vector2(minf(580.0,bounds.x-24.0),minf(420.0,bounds.y-24.0))
	panel.size = extent
	panel.position = ((bounds-extent)*0.5).floor()
