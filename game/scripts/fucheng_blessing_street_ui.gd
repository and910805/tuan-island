extends RefCounted
## 臺南・五條港小街四個地標的日常小卡：只有原創的短問候與地圖導引，不送任何伺服器動作。
## 府城七夕祝福小街（fucheng_qixi_day.gd）的活動面板在 fucheng_qixi_ui.gd；open() 依快照決定改開哪一個。
## 導覽插畫在執行時以 ResourceLoader.exists 檢查，缺圖時只省略插畫，卡片照常開啟。

const Street := preload("res://scripts/fucheng_blessing_street.gd")
const Art := preload("res://scripts/inventory_item_art.gd")
const Qixi := preload("res://scripts/fucheng_qixi_ui.gd")
const ALLEY_ILLUSTRATION_PATH := "res://assets/fucheng/wutiao-alley.png"
const LAYOUT := "fucheng_blessing_street"
const TEXT := {
	"guide": ["五條港的紅磚小街", "往東經過紙藝攤和茶攤，就到小舞台。", "回麻豆的站牌在小街西端。"],
	"paper": ["摺紙先選色", "桃粉、玉綠、暖金、靛藍，每一色都能摺成小方勝。", "往東走就是街角茶攤。"],
	"tea": ["還留著一壺茶", "白瓷壺旁有幾張矮凳。坐一會，等茶泡好。", "往東南走可以到小舞台。"],
	"stage": ["做十六歲", "農曆七夕，臺南親友會為滿十六歲的孩子祝福。", "沿石板巷往西可以回站牌。"],
}
const ICONS := {"guide":"fired_brick","paper":"fiber","tea":"tea_leaf","stage":"wood"}

static func illustration() -> Texture2D:
	if not ResourceLoader.exists(ALLEY_ILLUSTRATION_PATH):return null
	return load(ALLEY_ILLUSTRATION_PATH) as Texture2D

## 七夕請帖、開街和補做期間使用活動面板，平日開街區小卡。
static func open(app, site: String) -> void:
	if not TEXT.has(site):return
	if Qixi.routes(app):
		Qixi.open(app,site)
		return
	var body: VBoxContainer = app._open_modal(Street.SITE_LABELS[site],false,true)
	app.modal.set_meta("life_modal_layout",LAYOUT)
	app.modal.set_meta("fucheng_site",site)
	if site == "guide":
		var picture := illustration()
		if picture != null:
			var frame := TextureRect.new()
			frame.name = "FuchengStreetIllustration"
			frame.texture = picture
			frame.custom_minimum_size.y = 160.0
			frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			frame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			frame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			body.add_child(frame)
	var feature := HBoxContainer.new()
	feature.add_theme_constant_override("separation",14)
	body.add_child(feature)
	var sprite := TextureRect.new()
	sprite.name = "FuchengGuideIcon"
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
	var title: Label = app.heading_label(lines[0],22)
	title.name = "FuchengGuideHeading"
	words.add_child(title)
	for index in [1,2]:
		var line: Label = app.label(lines[index],16)
		line.name = "FuchengGuideLine%d"%index
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.add_child(line)
	var map_button: Button = app.button("打開周邊地圖",app._map_menu.bind(Callable(),""))
	map_button.name = "FuchengAreaMap"
	if is_instance_valid(app.modal_feedback):
		var footer := HBoxContainer.new()
		footer.add_theme_constant_override("separation",10)
		app.modal_feedback.get_parent().add_child(footer)
		app.modal_feedback.reparent(footer,false)
		app.modal_feedback.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		footer.add_child(map_button)
		if app.controller_navigation:
			map_button.grab_focus.call_deferred()
	else:
		body.add_child(map_button)
	app._layout_preview.call_deferred()

static func layout(app, bounds: Vector2) -> void:
	var panel: Control = app.modal
	if panel.has_meta(Qixi.SITE_META):
		Qixi.layout(app,bounds)
		return
	var max_height := 480.0 if panel.get_meta("fucheng_site", "") == "guide" else 340.0
	var extent := Vector2(minf(580.0,bounds.x-24.0),minf(max_height,bounds.y-24.0))
	panel.size = extent
	panel.position = ((bounds-extent)*0.5).floor()
