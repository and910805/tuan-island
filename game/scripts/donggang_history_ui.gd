extends RefCounted
## 地方記憶索引的「東港」原頁（規劃書第 40 章）。兩頁：
##   donggang_1973 有出處的紀錄（1973 年王船由竹架紙糊改為木造）
##   donggang_ahai 原創虛構的阿海船塢回憶（不是史料、不標年代）
## 現場導覽與地方記憶共用 donggang_memory.gd 的文字與連結。
## 純顯示：不送動作、不讀玩家座標、不依慶典年份；離開東港也能開（只要本人曾造訪，由索引把關）。
## 版面借用造船工坊視窗的 layout 名稱（main 已把它排成寬 ≤640、依內容高度、超出捲動），不改 main。
## 返回：呼叫端傳入的回呼（索引同檢視、同地點）。Esc 與索引頁相同，關閉整個視窗。

const Index=preload("res://scripts/history_index.gd")
const Ship=preload("res://scripts/donggang_shipwright.gd")
const ShipUI=preload("res://scripts/donggang_shipwright_ui.gd")
const Art=preload("res://scripts/donggang_harbor_art.gd")
const Memory=preload("res://scripts/donggang_memory.gd")
const MemoryStage=preload("res://scripts/donggang_memory_stage.gd")
const Pixel=preload("res://scripts/inventory_pixel_theme.gd")
const META:="donggang_history_page"
const DATE_COLOR:=Color("7a4a00")
const LINK_COLOR:=Color("315840")
const MUTED:=Color("5d4a33")
const ILLUSTRATION_NOTE:="插圖為遊戲示意。"
## 港邊圖上船架（木造骨架）一帶；原創頁用整段港邊。Art.texture() 是 768×512。
const JIG_REGION:=Rect2(412,104,216,104)
const BEAT_CAPTIONS:=[
	"師傅把巴掌大的木船交給阿海。",
	"阿海給船身刷上海藍色。",
	"浪花旗掛好了，小船停在港邊燈旁。",
]

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta(META)

## 展出的木船對所有訪客可讀，較長的地方記憶仍從本人旅遊手帳解鎖。
static func boat_card(app,cell:Vector2i) -> void:
	var snapshot:Dictionary=app.session.snapshot
	var key:="%d,%d"%[cell.x,cell.y]
	var object:Dictionary=snapshot.get("objects",{}).get(key,{})
	if object.get("type","")!=Ship.REWARD:
		if is_open(app):app._close_modal()
		return
	var body:VBoxContainer=app._open_modal(Ship.REWARD_NAME,false,true)
	app.modal.theme=Pixel.make(app.hud.theme)
	app.modal.add_theme_stylebox_override("panel",Pixel.frame_style())
	app.modal.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	app.modal.set_meta("life_modal_layout",ShipUI.LAYOUT)
	body.add_theme_constant_override("separation",12)

	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",16)
	body.add_child(row)
	var boat:=TextureRect.new()
	boat.name="DonggangPlacedBoatArt"
	boat.texture=Art.icon()
	boat.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	boat.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	boat.custom_minimum_size=Vector2(88,88)
	row.add_child(boat)
	var story:=VBoxContainer.new()
	story.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(story)
	_text(app,story,"屏東東港・港邊船匠夜",20).name="DonggangPlacedBoatSource"
	_text(app,story,"工坊替小船上漆、掛旗後，船匠會讓參加的旅人把一艘木造模型帶回家。",16).name="DonggangPlacedBoatWork"
	_text(app,story,"遊戲裡的船匠工坊與模型船是原創情節。",14,MUTED)

	var history:=Index.entry_by_id(Index.DONGGANG_STORY_ID)
	if Index.unlocked(snapshot,history,str(app.session.own_id)):
		var options:=HFlowContainer.new()
		options.add_theme_constant_override("h_separation",8)
		body.add_child(options)
		var back:=boat_card.bind(app,cell)
		var clip:Button=app.button("看船塢回憶",open.bind(app,Index.DONGGANG_STORY_ID,back))
		clip.name="DonggangPlacedBoatStory"
		options.add_child(clip)
		var fact:Button=app.button("看東港地方史料",open.bind(app,Index.DONGGANG_FACT_ID,back))
		fact.name="DonggangPlacedBoatHistory"
		options.add_child(fact)
		clip.grab_focus.call_deferred()
	else:
		_text(app,body,Index.HINT_DONGGANG,14,MUTED).name="DonggangPlacedBoatVisit"
	if is_instance_valid(app.modal_feedback):app.modal_feedback.text="Esc 回到島上"
	app._layout_preview.call_deferred()

## 開頁。id 必須是 Index.DONGGANG_IDS，且本機玩家曾造訪東港；否則什麼都不開。
static func open(app,id:String,return_to:Callable=Callable()) -> void:
	if id not in Index.DONGGANG_IDS:return
	var entry:=Index.entry_by_id(id)
	if entry.is_empty() or not Index.unlocked(app.session.snapshot,entry,str(app.session.own_id)):return
	var body:VBoxContainer=app._open_modal("地方記憶・東港",false,true)
	app.modal.theme=Pixel.make(app.hud.theme)
	app.modal.add_theme_stylebox_override("panel",Pixel.frame_style())
	app.modal.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	app.modal.set_meta("life_modal_layout",ShipUI.LAYOUT)
	app.modal.set_meta(META,id)
	body.add_theme_constant_override("separation",8)
	var top:=HFlowContainer.new()
	top.name="DonggangHistoryTop"
	top.add_theme_constant_override("h_separation",8)
	body.add_child(top)
	var back_button:Button
	if return_to.is_valid():
		back_button=app.button("返回上一頁",return_to)
		back_button.name="DonggangHistoryBack"
		top.add_child(back_button)
	if id==Index.DONGGANG_STORY_ID:
		_story_scene(app,body)
		_text(app,body,str(entry.title),20).name="DonggangHistoryHeading"
		_text(app,body,str(entry.text),17).name="DonggangHistoryText"
		_text(app,body,str(entry.label),14,MUTED).name="DonggangHistoryLabel"
	else:
		_fact_scene(app,body,entry)
	if is_instance_valid(app.modal_feedback):app.modal_feedback.text="Esc 回到島上・記憶可隨時再看"
	app._layout_preview.call_deferred()
	if back_button!=null:back_button.grab_focus.call_deferred()

static func _text(app,parent:Node,line:String,extent:int,color:=Color(0,0,0,0)) -> Label:
	var label:Label=app.label(line,extent)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if color.a>0:label.add_theme_color_override("font_color",color)
	parent.add_child(label)
	return label

static func _workshop_image() -> TextureRect:
	var scene:=TextureRect.new()
	scene.name="DonggangHistoryScene"
	scene.custom_minimum_size=Vector2(184,112)
	var crop:=AtlasTexture.new()
	crop.atlas=Art.texture()
	crop.region=JIG_REGION
	crop.filter_clip=true
	scene.texture=crop
	scene.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	scene.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	scene.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	scene.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	scene.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return scene

static func _story_scene(app,body:VBoxContainer) -> void:
	var stage:=MemoryStage.new()
	stage.name="DonggangHistoryStage"
	stage.reduced_motion=bool(app.sound.reduced_motion)
	body.add_child(stage)
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",10)
	body.add_child(row)
	var portrait:=TextureRect.new()
	portrait.name="DonggangHistoryPortrait"
	portrait.texture=Art.portrait()
	portrait.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	portrait.custom_minimum_size=Vector2(48,48)
	portrait.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(portrait)
	var captions:=_text(app,row,BEAT_CAPTIONS[0],16,MUTED)
	captions.name="DonggangHistorySceneCaption"
	captions.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var actions:=HFlowContainer.new()
	actions.add_theme_constant_override("h_separation",8)
	body.add_child(actions)
	var play:Button=app.button("看靜態結尾" if stage.reduced_motion else "播放船塢片段",stage.start)
	play.name="DonggangHistoryPlay"
	actions.add_child(play)
	var skip:Button=app.button("略過動畫",stage.skip)
	skip.name="DonggangHistorySkip"
	skip.hide()
	actions.add_child(skip)
	stage.beat_changed.connect(func(beat:int):
		captions.text=BEAT_CAPTIONS[beat]
		play.disabled=stage.is_playing()
		skip.visible=stage.is_playing()
		if stage.is_playing() and app.controller_navigation:skip.grab_focus()
		app._layout_preview.call_deferred()
	)
	stage.finished.connect(func():
		play.disabled=false
		play.text="重看靜態結尾" if stage.reduced_motion else "重播片段"
		skip.hide()
		if app.controller_navigation:play.grab_focus()
		app._layout_preview.call_deferred()
	)

static func _fact_scene(app,body:VBoxContainer,entry:Dictionary) -> void:
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",16)
	body.add_child(row)
	var article:=VBoxContainer.new()
	article.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	article.add_theme_constant_override("separation",4)
	row.add_child(article)
	var year:Label=app.label("%d 年"%int(entry.year),28)
	year.name="DonggangHistoryYear"
	year.add_theme_color_override("font_color",DATE_COLOR)
	article.add_child(year)
	_text(app,article,Memory.HEADING,17).name="DonggangHistoryHeading"
	var description:=str(entry.text).trim_prefix("%d 年，"%int(entry.year))
	_text(app,article,description,17).name="DonggangHistoryText"
	_text(app,article,ILLUSTRATION_NOTE,13,MUTED).name="DonggangHistoryArtNote"
	row.add_child(_workshop_image())

	var links:=HFlowContainer.new()
	links.name="DonggangHistorySources"
	links.add_theme_constant_override("h_separation",14)
	body.add_child(links)
	for i in Memory.SOURCES.size():
		var link:=LinkButton.new()
		link.name="DonggangHistorySource%d"%(i+1)
		link.text=str(Memory.SOURCES[i][0])
		link.uri=str(Memory.SOURCES[i][1])
		link.tooltip_text=link.uri
		link.add_theme_font_size_override("font_size",14)
		link.add_theme_color_override("font_color",LINK_COLOR)
		links.add_child(link)
