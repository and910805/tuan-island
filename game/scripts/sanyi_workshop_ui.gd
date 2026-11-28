extends RefCounted
## 苗栗・三義木雕街三個地標的日常小卡：只有原創的短問候與地圖導引，不送任何伺服器動作。
## 三義木紋工坊日的規則模組（sanyi_workshop 之外的另一檔）接上後，可由 main.gd 依活動狀態改開活動面板。

const Street := preload("res://scripts/sanyi_workshop.gd")
const Art := preload("res://scripts/inventory_item_art.gd")
const WoodUI := preload("res://scripts/sanyi_wood_grain_ui.gd")
const STREET_ILLUSTRATION := preload("res://assets/sanyi/shuimei-workshop-street.png")
const LAYOUT := "sanyi_workshop"
const TEXT := {
	"guide": ["水美街，山腳下的木雕店", "往東先到木紋工坊，再到窗牌展示架。", "回程站牌在街的西端。"],
	"workshop": ["木頭會說話", "工坊的師傅說：先摸木紋的方向，再決定刀往哪裡走。桌上的樟木板剛刨好，聞得到淡淡的香氣。", "工坊裡的工作台今天沒有開放體驗；想看成品，沿主街往東到窗牌展示架。"],
	"rack": ["掛在風裡的窗牌", "架上的小窗牌各刻了不同的格紋：直欞、錯格和回字。風一吹，木片輕輕碰在一起。", "看完可以沿原路往西，經過木紋工坊和導覽牌，回到西端的站牌搭車回南寮。"],
}
const ICONS := {"guide":"wood","workshop":"woodwork_parts","rack":"plank"}

static func open(app, site: String) -> void:
	if not TEXT.has(site):return
	# 木紋工坊日開桌或補做時，工坊與展示架改開活動面板；其餘時間照舊顯示每日導覽卡。
	if site != "guide" and WoodUI.live(app):
		WoodUI.open(app,site)
		return
	var body: VBoxContainer = app._open_modal(Street.SITE_LABELS[site],false,true)
	app.modal.set_meta("life_modal_layout",LAYOUT)
	app.modal.set_meta("sanyi_site",site)
	if site == "guide":
		var illustration := TextureRect.new()
		illustration.name = "SanyiStreetIllustration"
		illustration.texture = STREET_ILLUSTRATION
		illustration.custom_minimum_size.y = 160.0
		illustration.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		illustration.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		illustration.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		body.add_child(illustration)
	var feature := HBoxContainer.new()
	feature.add_theme_constant_override("separation",14)
	body.add_child(feature)
	var sprite := TextureRect.new()
	sprite.name = "SanyiGuideIcon"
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
	title.name = "SanyiGuideHeading"
	words.add_child(title)
	for index in [1,2]:
		var line: Label = app.label(lines[index],16)
		line.name = "SanyiGuideLine%d"%index
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.add_child(line)
	var map_button: Button = app.button("打開周邊地圖",app._map_menu.bind(Callable(),""))
	map_button.name = "SanyiAreaMap"
	if is_instance_valid(app.modal_feedback):
		var footer := HBoxContainer.new()
		footer.add_theme_constant_override("separation",10)
		app.modal_feedback.get_parent().add_child(footer)
		app.modal_feedback.reparent(footer,false)
		app.modal_feedback.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if site != "guide" and WoodUI.has_journal(app):
			var journal_button: Button = app.button("木紋日誌",WoodUI.open.bind(app,site,"journal"))
			journal_button.name = "SanyiWoodJournalLink"
			footer.add_child(journal_button)
		footer.add_child(map_button)
		if app.controller_navigation:
			map_button.grab_focus.call_deferred()
	else:
		body.add_child(map_button)
	app._layout_preview.call_deferred()

static func layout(app, bounds: Vector2) -> void:
	var panel: Control = app.modal
	var max_height := 480.0 if panel.get_meta("sanyi_site", "") == "guide" else 340.0
	var extent := Vector2(minf(580.0,bounds.x-24.0),minf(max_height,bounds.y-24.0))
	panel.size = extent
	panel.position = ((bounds-extent)*0.5).floor()
