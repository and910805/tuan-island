extends RefCounted

const Index=preload("res://scripts/history_index.gd")
const Catalog=preload("res://scripts/taiwan_memory_route_catalog.gd")
const History=preload("res://scripts/tea_place_history.gd")
const TeaArt=preload("res://scripts/tea_ceramics_art.gd")
const Landscape=preload("res://assets/tea-ceramics/tea-to-pottery-journal.png")
const Residents=preload("res://scripts/tea_resident_art.gd")
const Pixel=preload("res://scripts/inventory_pixel_theme.gd")
const Shell=preload("res://scripts/life_ui_shell.gd")
const LAYOUT:="tea_memory"
const INK:=Color("385740")
const ICONS:={
	"maokong_roast_wait":["tea_bush","tea_leaf","tea_deep"],
	"yingge_first_mend":["tea_spent_jar","clay","tea_jar"],
}

static func _page(app,title:String,return_to:Callable) -> VBoxContainer:
	var body:VBoxContainer=app._open_modal(title,false,true)
	app.modal.set_meta("life_modal_layout",LAYOUT)
	app.modal.theme=Pixel.make(app.hud.theme)
	app.modal.add_theme_stylebox_override("panel",Pixel.frame_style())
	app.modal.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	if return_to.is_valid():app.modal.set_meta("return_to_travel_ticket",return_to)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text="Esc 返回上一頁" if return_to.is_valid() else "Esc 回到島上"
	return body

static func open(app,id:String,return_to:Callable=Callable(),initial_step:int=0) -> void:
	if History.CARDS.has(id):
		var entry:=Index.entry_by_id(id)
		if Index.unlocked(app.session.snapshot,entry,str(app.session.own_id)):
			_history_page(app,History.CARDS[id],return_to)
		return
	if not ICONS.has(id) or not Index.gate_open(app.session.snapshot,id,str(app.session.own_id)):return
	var story:=Catalog.visit(id)
	var body:=_page(app,str(story.title),return_to)
	initial_step=clampi(initial_step,0,story.steps.size()-1)

	var card:=PanelContainer.new()
	card.add_theme_stylebox_override("panel",Pixel.paper_style())
	body.add_child(card)
	var spread:=HBoxContainer.new()
	spread.add_theme_constant_override("separation",16)
	card.add_child(spread)
	var images:=VBoxContainer.new()
	images.add_theme_constant_override("separation",8)
	spread.add_child(images)
	images.add_child(Shell.picture(Residents.portrait("host" if story.region=="maokong" else "potter"),80))
	var icon:=Shell.picture(null,64)
	icon.name="TeaMemoryIllustration"
	images.add_child(icon)

	var right:=VBoxContainer.new()
	right.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation",8)
	spread.add_child(right)
	var category:=_label(app,right,"原創故事",14)
	category.add_theme_color_override("font_color",INK)
	var heading:=_label(app,right,"",22)
	heading.name="TeaMemoryStepTitle"
	var narration:=_label(app,right,"",18)
	narration.name="TeaMemoryNarration"

	var buttons:=HFlowContainer.new()
	buttons.add_theme_constant_override("h_separation",8)
	body.add_child(buttons)
	var pages:=ButtonGroup.new()
	for i in story.steps.size():
		var pick:Button=app.button(str(story.steps[i].site_title),_show_step.bind(app,story,id,i,heading,narration,icon))
		pick.name="TeaMemoryStep%d"%i
		pick.toggle_mode=true
		pick.button_group=pages
		pick.button_pressed=i==initial_step
		buttons.add_child(pick)
	var history_id:String=History.IDS[story.region]
	var record:Button=app.button("看地方史料",func():
		var page_index:=int(app.modal.get_meta("tea_memory_step",0))
		open(app,history_id,open.bind(app,id,return_to,page_index))
	)
	record.name="TeaMemoryReadHistory"
	buttons.add_child(record)
	if return_to.is_valid():
		var back:Button=app.button("返回上一頁",return_to)
		back.name="TeaMemoryBack"
		back.flat=true
		buttons.add_child(back)
	_show_step(app,story,id,initial_step,heading,narration,icon)

static func _history_page(app,record:Dictionary,return_to:Callable) -> void:
	var body:=_page(app,"地方記憶・"+Index.place_name(record.place),return_to)
	var paper:=PanelContainer.new()
	paper.add_theme_stylebox_override("panel",Pixel.paper_style())
	body.add_child(paper)
	var spread:=HBoxContainer.new()
	spread.add_theme_constant_override("separation",16)
	paper.add_child(spread)
	var article:=VBoxContainer.new()
	article.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	article.add_theme_constant_override("separation",6)
	spread.add_child(article)
	var year:=_label(app,article,"%d 年"%int(record.year),28)
	year.name="TeaHistoryYear"
	year.add_theme_color_override("font_color",Color("7a4a00"))
	var title:=_label(app,article,str(record.title),20)
	title.add_theme_color_override("font_color",INK)
	_label(app,article,str(record.text),17).name="TeaHistoryText"
	var landscape:=AtlasTexture.new()
	landscape.atlas=Landscape
	landscape.region=Rect2(int(record.image)*288,0,288,192)
	landscape.filter_clip=true
	var illustration:=TextureRect.new()
	illustration.name="TeaHistoryIllustration"
	illustration.texture=landscape
	illustration.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	illustration.custom_minimum_size=Vector2(208,138)
	illustration.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	illustration.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	spread.add_child(illustration)
	_label(app,body,"插圖取自遊戲場景。",14)

	var sources:=HFlowContainer.new()
	sources.add_theme_constant_override("h_separation",14)
	body.add_child(sources)
	for index in record.sources.size():
		var link:=LinkButton.new()
		link.name="TeaHistorySource%d"%index
		link.text=str(record.sources[index][0])
		link.uri=str(record.sources[index][1])
		link.tooltip_text=link.uri
		link.add_theme_color_override("font_color",INK)
		link.add_theme_font_size_override("font_size",15)
		sources.add_child(link)
	if return_to.is_valid():
		var back:Button=app.button("返回上一頁",return_to)
		back.name="TeaHistoryBack"
		back.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
		body.add_child(back)
	app._layout_preview.call_deferred()

static func _label(app,parent:Control,value:String,extent:int) -> Label:
	var label:Label=app.label(value,extent)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

static func _show_step(app,story:Dictionary,id:String,step:int,heading:Label,narration:Label,icon:TextureRect) -> void:
	app.modal.set_meta("tea_memory_step",step)
	heading.text=str(story.steps[step].site_title)
	narration.text=str(story.steps[step].text)
	icon.texture=TeaArt.icon(ICONS[id][step])
	app._layout_preview.call_deferred()

static func layout(app,bounds:Vector2) -> void:
	var modal:Control=app.modal
	var width:=minf(730.0,bounds.x-24.0)
	modal.size.x=width
	var content:=modal.find_child("ModalContent",true,false) as Control
	var scroll:=modal.find_child("ModalScroll",true,false) as Control
	var height:=350.0
	if content!=null and scroll!=null:
		height=modal.get_combined_minimum_size().y-scroll.get_combined_minimum_size().y+content.get_combined_minimum_size().y+4.0
	modal.size=Vector2(width,minf(height,bounds.y-18.0))
	modal.position=((bounds-modal.size)*0.5).floor()
