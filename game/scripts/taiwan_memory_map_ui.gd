extends RefCounted

const Index=preload("res://scripts/history_index.gd")
const IndexUI=preload("res://scripts/history_index_ui.gd")
const Outline=preload("res://scripts/taiwan_outline.gd")
const TaiwanMap=preload("res://scripts/taiwan_map.gd")
const Pixel=preload("res://scripts/inventory_pixel_theme.gd")
const Regions=preload("res://scripts/regions.gd")

const LAYOUT:="taiwan_memory_map"
const SELECTION:="taiwan_memory_place"
const MAP_SHIFT:=Vector2(40,18)
const MAP_SIZE:=Vector2(332,386)
const PIN_SIZE:=Vector2(72,42)
const PIN_OFFSETS:={"wangan":Vector2(-10,-38),"maokong":Vector2(-94,31),"yingge":Vector2(-149,-19),"haikou":Vector2(42,6)}
const INK:=Color("314e40")
const MUTED:=Color("655641")
const PINS:={
	"wangan":["望安",TaiwanMap.WANGAN_LONLAT],
	"yilan":["宜蘭",TaiwanMap.LANYANG_LONLAT],
	"jinguashi":["金瓜石",TaiwanMap.JINGUASHI_LONLAT],
	"maokong":["貓空",TaiwanMap.MAOKONG_LONLAT],
	"yingge":["鶯歌",TaiwanMap.YINGGE_LONLAT],
	"beimen":["北門",TaiwanMap.BEIMEN_LONLAT],
	"donggang":["東港",TaiwanMap.DONGGANG_LONLAT],
	"haikou":["海口港",TaiwanMap.HAIKOU_LONLAT],
}

class Chart extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO,MAP_SIZE),Color("dce6d1"))
		var rim:=PackedVector2Array()
		for point:Vector2 in Outline.POINTS:rim.append(point+TaiwanMap.OFFSET+MAP_SHIFT)
		draw_colored_polygon(rim,Color("a9bd87"))
		draw_polyline(rim,Color("617b57"),2.0)
		var tint:=Color("acbeab")
		for row:int in 5:
			draw_line(Vector2(20+row*3,96+row*47),Vector2(54+row*3,96+row*47),tint)
			draw_line(Vector2(276-row*3,116+row*47),Vector2(314-row*3,116+row*47),tint)
		var north:=Vector2(294,33)
		draw_line(north,north+Vector2(0,26),INK,1.0)
		draw_colored_polygon(PackedVector2Array([north,north+Vector2(-4,9),north+Vector2(4,9)]),INK)
		for place:String in PINS:
			var point:=TaiwanMap.project(PINS[place][1])+MAP_SHIFT
			var label_end:Vector2=point+PIN_OFFSETS.get(place,Vector2.ZERO)
			if label_end!=point:draw_line(label_end,point,INK,1.0)
			draw_circle(point,4.0,INK)
		draw_rect(Rect2(Vector2.ZERO,MAP_SIZE),Color("809c7a"),false,1.0)

static func open(app,return_to:Callable=Callable(),selected:String="",resolve_trip:Callable=Callable()) -> void:
	if not PINS.has(selected):selected="wangan"
	var body:VBoxContainer=app._open_modal("台灣旅圖・地方記憶",false,true)
	app.modal.set_meta("life_modal_layout",LAYOUT)
	if return_to.is_valid():
		app.modal.set_meta("return_to_travel_ticket",return_to)
		if is_instance_valid(app.modal_feedback):app.modal_feedback.text="Esc 返回旅途車票"
	app.modal.theme=Pixel.make(app.hud.theme)
	app.modal.add_theme_stylebox_override("panel",Pixel.frame_style())
	app.modal.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	var layout_row:=HBoxContainer.new()
	layout_row.add_theme_constant_override("separation",18)
	body.add_child(layout_row)
	var chart:=Chart.new()
	chart.custom_minimum_size=MAP_SIZE
	chart.mouse_filter=Control.MOUSE_FILTER_IGNORE
	layout_row.add_child(chart)
	var group:=ButtonGroup.new()
	var pins:Dictionary={}
	for place:String in PINS:
		var pin:Button=app.button(PINS[place][0],_select.bind(app,place,resolve_trip))
		pin.name="TaiwanMemoryPin_"+place
		pin.tooltip_text=Index.place_name(place)
		pin.toggle_mode=true
		pin.button_group=group
		pin.add_theme_font_size_override("font_size",15)
		pin.custom_minimum_size=PIN_SIZE
		pin.size=PIN_SIZE
		var display_offset:Vector2=PIN_OFFSETS.get(place,Vector2.ZERO)
		pin.position=(TaiwanMap.project(PINS[place][1])+MAP_SHIFT+display_offset-Vector2(PIN_SIZE.x/2.0,PIN_SIZE.y)).round()
		chart.add_child(pin)
		pins[place]=pin
	pins[selected].set_pressed_no_signal(true)

	var panel:=PanelContainer.new()
	panel.add_theme_stylebox_override("panel",Pixel.paper_style())
	panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	layout_row.add_child(panel)
	var guide:=VBoxContainer.new()
	guide.add_theme_constant_override("separation",9)
	panel.add_child(guide)
	_add_label(app,guide,"TaiwanMemoryTitle",24,INK)
	_add_label(app,guide,"TaiwanMemoryCount",16,INK)
	guide.add_child(HSeparator.new())
	_add_label(app,guide,"TaiwanMemoryHint",17,MUTED)
	_add_label(app,guide,"TaiwanMemoryCollected",16,INK)
	var space:=Control.new()
	space.size_flags_vertical=Control.SIZE_EXPAND_FILL
	guide.add_child(space)
	if resolve_trip.is_valid():_add_label(app,guide,"TaiwanMemoryTripHint",15,MUTED)
	var actions:=HFlowContainer.new()
	actions.add_theme_constant_override("h_separation",8)
	actions.add_theme_constant_override("v_separation",6)
	guide.add_child(actions)
	var read:Button=app.button("查看這裡的記憶",_open_index.bind(app,return_to,resolve_trip))
	read.name="TaiwanMemoryOpen"
	actions.add_child(read)
	if resolve_trip.is_valid():
		var trip:Button=app.button("查看前往車票",_open_trip.bind(app,resolve_trip))
		trip.name="TaiwanMemoryTrip"
		actions.add_child(trip)
	if return_to.is_valid():
		var back:Button=app.button("返回旅途車票",return_to)
		back.name="TaiwanMemoryBack"
		back.flat=true
		actions.add_child(back)

	_select(app,selected,resolve_trip)
	pins[selected].grab_focus.call_deferred()

static func _add_label(app,parent:Control,id:String,extent:int,color:Color) -> void:
	var label:Label=app.label("",extent)
	label.name=id
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color",color)
	parent.add_child(label)

static func _select(app,place:String,resolve_trip:Callable) -> void:
	app.modal.set_meta(SELECTION,place)
	var result:=Index.view(app.session.snapshot,Index.VIEW_PLACE,place,str(app.session.own_id))
	var title:Label=app.modal.find_child("TaiwanMemoryTitle",true,false)
	var count:Label=app.modal.find_child("TaiwanMemoryCount",true,false)
	var hint:Label=app.modal.find_child("TaiwanMemoryHint",true,false)
	var collected:Label=app.modal.find_child("TaiwanMemoryCollected",true,false)
	title.text=Index.place_name(place)
	count.text="已收錄 %d／%d 段"%[result.opened,result.total]
	var next:=""
	var names:=PackedStringArray()
	for row:Dictionary in result.sections[0].rows:
		if row.locked:
			if next.is_empty():next=str(row.hint)
			continue
		var caption:=str(row.title)
		if not str(row.year_text).is_empty():
			caption="%s・%s"%[str(row.year_text),"地方史料" if caption.is_empty() else caption]
		if not caption.is_empty():names.append(caption)
	hint.text=next
	hint.visible=not next.is_empty()
	collected.text="\n".join(names)
	collected.visible=not names.is_empty()
	if resolve_trip.is_valid():
		var destination:String=Index.PLACES[place].region
		var route:Dictionary=resolve_trip.call(destination)
		var trip:=app.modal.find_child("TaiwanMemoryTrip",true,false) as Button
		var trip_hint:=app.modal.find_child("TaiwanMemoryTripHint",true,false) as Label
		trip.disabled=route.is_empty()
		if destination==app.session.snapshot.get("region_id","home"):
			trip_hint.text="你就在這裡。"
		elif route.is_empty():
			trip_hint.text="目前沒有可用的車票。"
		elif route.selection!=destination:
			trip_hint.text="先到%s，再轉乘。"%Regions.label(route.selection)
		else:
			trip_hint.text=""
		trip_hint.visible=not trip_hint.text.is_empty()
	app._layout_preview.call_deferred()

static func _open_index(app,return_to:Callable,resolve_trip:Callable) -> void:
	var place:=str(app.modal.get_meta(SELECTION,"wangan"))
	IndexUI.open(app,place,Index.VIEW_PLACE,open.bind(app,return_to,place,resolve_trip))

static func _open_trip(app,resolve_trip:Callable) -> void:
	var place:=str(app.modal.get_meta(SELECTION,"wangan"))
	var route:Dictionary=resolve_trip.call(Index.PLACES[place].region)
	if not route.is_empty():app._travel_menu(route.station,route.selection,place)

static func layout(app,bounds:Vector2) -> void:
	var width:=minf(814.0,bounds.x-28.0)
	var height:=minf(554.0,bounds.y-24.0)
	app.modal.size=Vector2(width,height)
	app.modal.position=((bounds-app.modal.size)*0.5).floor()
