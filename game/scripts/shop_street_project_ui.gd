extends RefCounted

const Street=preload("res://scripts/shop_street_project.gd")
const Thumbnail=preload("res://scripts/pixel_build_thumbnail.gd")
const Village=preload("res://scripts/village.gd")
const LAYOUT:="shop_street_project"
const TITLE:="望安商店街"
const MATERIAL_NAMES:={"produce":"窗邊花箱","dish":"小木桌","flower":"渡口木花箱"}
const STOCK_NAMES:={"produce":"農漁產","dish":"料理","flower":"花"}
const ACCENTS:={"produce":Color("5a6743"),"dish":Color("8c503d"),"flower":Color("755474")}

static func add_board_link(app,parent:VBoxContainer)->void:
	if not app.session.snapshot.get("picnic",false):return
	var link:Button=app.button(TITLE,open.bind(app))
	link.name="ShopStreetLink"
	parent.add_child(link)

static func is_open(app)->bool:
	return is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout","")==LAYOUT

static func open(app)->void:
	var body:VBoxContainer=app._open_modal(TITLE,false,true)
	app.modal.set_meta("life_modal_layout",LAYOUT)
	body.add_theme_constant_override("separation",9)
	_label(app,body,"ShopStreetStage",20)
	_label(app,body,"ShopStreetPaving",15)
	var stalls:=HFlowContainer.new()
	stalls.name="ShopStreetStalls"
	stalls.add_theme_constant_override("h_separation",8)
	stalls.add_theme_constant_override("v_separation",6)
	body.add_child(stalls)
	for id:String in Street.STOPS:
		var stop:Dictionary=Street.STOPS[id]
		var panel:=PanelContainer.new()
		panel.name="ShopStreetStop_"+id
		panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		stalls.add_child(panel)
		var margin:=MarginContainer.new()
		for side:String in ["left","top","right","bottom"]:
			margin.add_theme_constant_override("margin_"+side,7)
		panel.add_child(margin)
		var card:=VBoxContainer.new()
		margin.add_child(card)
		var name:=_label(app,card,"Name",16,stop.name)
		name.add_theme_color_override("font_color",ACCENTS[id])
		var frame:=Control.new()
		frame.custom_minimum_size=Vector2(32,48)
		frame.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
		card.add_child(frame)
		var picture:=Thumbnail.new()
		picture.kind=stop.kind
		frame.add_child(picture)
		_label(app,card,"Material",14,MATERIAL_NAMES[id])
		_label(app,card,"Stamp",14)
	_label(app,body,"ShopStreetStock",15)
	var route:Button=app.button("查看街區位置",_route.bind(app))
	route.name="ShopStreetMap"
	body.add_child(route)
	refresh_open(app)
	app._layout_preview.call_deferred()
	if route.visible:route.grab_focus.call_deferred()

static func _label(app,parent:Control,id:String,point:int,words:="")->Label:
	var caption:Label=app.label(words,point)
	caption.name=id
	caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(caption)
	return caption

static func layout(app,bounds:Vector2)->void:
	var dialog:Control=app.modal
	var width:=minf(580.0,bounds.x-24.0)
	dialog.size.x=width
	var scroll:=dialog.find_child("ModalScroll",true,false) as Control
	var content:=dialog.find_child("ModalContent",true,false) as Control
	var height:=content.get_combined_minimum_size().y+dialog.get_combined_minimum_size().y-scroll.get_combined_minimum_size().y+4.0
	dialog.size=Vector2(width,minf(height,bounds.y-20.0))
	dialog.position=((bounds-dialog.size)/2.0).floor()

static func _route(app)->void:
	var view:Dictionary=app.session.snapshot.get(Street.VIEW_KEY,{})
	if not view.get("ready",false):return
	var key:=Street.VIEW_KEY
	for id:String in Street.STOPS:
		if id not in view.built:
			key+=":"+id
			break
	if key==Street.VIEW_KEY and not view.complete:key+=":lane"
	app._map_menu(open.bind(app),"返回望安商店街")
	if is_instance_valid(app.map_view):app.map_view.select_home_route(key)

static func refresh_open(app)->void:
	if not is_open(app):return
	var view:Dictionary=app.session.snapshot.get(Street.VIEW_KEY,{})
	var ready:bool=view.get("ready",false)
	var stage:Label=app.modal.find_child("ShopStreetStage",true,false)
	var paving:Label=app.modal.find_child("ShopStreetPaving",true,false)
	var stalls:Control=app.modal.find_child("ShopStreetStalls",true,false)
	var stock:Label=app.modal.find_child("ShopStreetStock",true,false)
	var map:Button=app.modal.find_child("ShopStreetMap",true,false)
	paving.visible=ready
	stalls.visible=ready
	stock.visible=ready
	map.visible=ready
	if not ready:
		stage.text="完成渡口野餐並修好河灣橋，就能規劃這條街。"
		return
	stage.text="商店街今天開張了" if view.open else ("三個攤面就緒，等今天的商品" if view.complete else "沿著廣場南側佈置三個攤面")
	paving.text="石板路或泉邊卵石路　%d／%d 格"%[view.paved,view.paving_total]
	if view.paved==view.paving_total and not view.connected:paving.text+="　路段被隔開了"
	var person:Dictionary=app.session.snapshot.get("players",{}).get(app.session.own_id,{})
	for id:String in Street.STOPS:
		var card:Control=stalls.find_child("ShopStreetStop_"+id,true,false)
		var stamp:Label=card.find_child("Stamp",true,false)
		stamp.text="已佈置" if id in view.built else ("找米露學圖樣" if not Village.unlocked(person,Street.STOPS[id].kind) else "待佈置")
	var missing:=PackedStringArray()
	for id:String in Street.STOPS:
		if id not in view.stocked:missing.append(STOCK_NAMES[id])
	if view.open:stock.text="彩旗掛上了。到街上看看今天來了哪些客人。"
	elif view.complete:stock.text="到市集攤位上架並開張。還缺 "+ "、".join(missing)+"。"
	else:stock.text="用建造工具在地圖標記的位置施工。不同玩家可以分工。"
