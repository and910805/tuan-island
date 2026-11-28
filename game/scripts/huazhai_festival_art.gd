extends RefCounted

const Festival = preload("res://scripts/huazhai_lantern_festival.gd")
const Shades = preload("res://scripts/huazhai_paper_shades.gd")
const Lamps = preload("res://scripts/warm_lantern_night_art.gd")
const Furniture = preload("res://scripts/furniture_sprite_art.gd")
const RICE_TURTLE = preload("res://assets/life-art/festival-scenes/huazhai-rice-turtle.png")
const STALL = preload("res://assets/life-art/festival-scenes/huazhai-lantern-booth.png")
const PREFIX := "huazhai_lamp:"
const PREP_PREFIX := "huazhai_shade:"
const COLOR_KEYS := ["home", "harvest", "friends"]
const STALL_POINT := "huazhai_paper_stall"
const DISPLAY_CELL := Vector2i(38, 30)
const SHOW_CAPTION := "〔風鈴聲〕廣場的米龜點亮了。"

static func sees_live_show(previous: Dictionary, current: Dictionary, viewer: String) -> bool:
	if previous.get("region_id", "home") != "home" or current.get("region_id", "home") != "home":return false
	if previous.get("huazhai_public_show") != false or current.get("huazhai_public_show") != true:return false
	var guest: Dictionary = current.get("players", {}).get(viewer, {})
	if guest.is_empty():return false
	var center := Vector2(DISPLAY_CELL) + Vector2(0.5, 0.5)
	return Vector2(float(guest.x), float(guest.y)).distance_to(center) <= 8.0

static func fit_stops(snapshot:Dictionary)->Array:
	if Festival.venue_phase(snapshot)!="preparation":return []
	var shared:Variant=snapshot.get("huazhai_fit_stops")
	if shared is Array:return shared
	var stops:Array=[]
	for stop:int in Festival.STATION_CELLS:
		if Shades.can_fit(snapshot,stop):stops.append(stop)
	return stops

static func next_preparation_stop(snapshot:Dictionary)->int:
	var installed:Dictionary=snapshot.get("huazhai_shades",{})
	for stop:int in fit_stops(snapshot):
		if not installed.has(str(stop)):return stop
	return 0

static func cells(snapshot: Dictionary) -> Dictionary:
	var phase:=Festival.venue_phase(snapshot)
	if phase.is_empty():return {}
	var map:Dictionary={}
	var stops:=fit_stops(snapshot) if phase=="preparation" else Festival.STATION_CELLS.keys()
	for stop:int in stops:map[Festival.STATION_CELLS[stop]]=stop
	return map

static func points(snapshot: Dictionary) -> Dictionary:
	var result := {}
	var state: Dictionary = snapshot.get(Festival.VIEW_KEY, {})
	var phase:=Festival.venue_phase(snapshot)
	if phase=="preparation":
		for stop:int in fit_stops(snapshot):
			result[PREP_PREFIX+str(stop)]=Vector2(Festival.STATION_CELLS[stop])+Vector2(0.5,0.5)
		return result
	if phase!="open":return result
	result[STALL_POINT] = Vector2(Festival.STALL_CELL) + Vector2(0.5, 0.5)
	if state.get("current_edition", false) and state.get("joined", false):
		for stop: int in Festival.STATION_CELLS:
			result[PREFIX + str(stop)] = Vector2(Festival.STATION_CELLS[stop]) + Vector2(0.5, 0.5)
	return result

static func add_points(snapshot: Dictionary, target: Dictionary) -> void:
	var active := points(snapshot)
	if active.is_empty():
		return
	for warm_id: String in Lamps.points(snapshot):
		if target.has(warm_id) and active.values().has(target[warm_id]):
			target.erase(warm_id)
	target.merge(active)

static func draw_station(view,at:Vector2,stop:int,festival:Dictionary,paper:String,preparation:bool)->void:
	var fitted:=paper in COLOR_KEYS
	var still:bool=view.reduced_motion or view.photograph_mode
	var lit:bool=festival.get("current_edition",false) and stop in festival.get("lit",[])
	var shade:String=paper if fitted else COLOR_KEYS[stop-1]
	if lit:
		var center:=at+Vector2(16,24)
		view.draw_texture_rect(Lamps.pool(shade),Rect2(center-Vector2(34,20),Vector2(68,40)),false,Color(1,1,1,0.58))
		Lamps.draw_station(view,at,shade,view.elapsed,still,stop)
	elif fitted:
		draw_unlit_paper(view,at,paper)
	else:
		Lamps.draw_station(view,at,"",view.elapsed,still,stop)
	var point:=(PREP_PREFIX if preparation else PREFIX)+str(stop)
	if view.focused_label!=point:return
	var label:="換燈罩" if fitted else "幫忙裝燈罩"
	view.world_label(at+Lamps.LABEL_ANCHOR,label if preparation else Festival.STOPS[stop].title,point,true)

static func draw_unlit_paper(view,at:Vector2,style:String)->void:
	var colors:=Lamps.palette(style)
	var top:=at.round()+Lamps.LAMP_AT
	view.draw_rect(Rect2(at+Vector2(7,27),Vector2(18,4)),Lamps.SHADOW)
	view.draw_texture(Lamps.LAMP,top,Color(colors.paper).darkened(0.12))
	var glyph:Array=Lamps.GLYPHS[style]
	for row in glyph.size():
		var line:String=glyph[row]
		for column in line.length():
			if line[column]=="#":
				view.draw_rect(Rect2(top+Vector2(10+column,10+row),Vector2.ONE),colors.shadow)

static func draw_display(view,at:Vector2,glowing:bool)->void:
	var feet:=at+Vector2(16,32)
	var still:bool=view.reduced_motion or view.photograph_mode
	if glowing:
		var flicker:=Lamps.flicker(view.elapsed,still,3)
		view.draw_texture_rect(Lamps.pool("harvest"),Rect2(feet-Vector2(66,30),Vector2(132,50)),
			false,Color(1.0,0.88,0.62,0.6*flicker))
	view.draw_texture_rect(RICE_TURTLE,Rect2(feet-Vector2(48,68),Vector2(96,72)),false,
		Color.WHITE if glowing else Color("c3ab94"))
	if not glowing or still:return
	for i in 5:
		var lift:=fposmod(view.elapsed*9.0+i*9.0,45.0)
		var spot:=feet+Vector2(-32+float(i)*16+roundf(sin(lift*0.19+i)*2.0),-19-roundf(lift))
		view.draw_rect(Rect2(spot,Vector2(2,2)),Color(1.0,0.84,0.45,sin(lift/45.0*PI)*0.65))

static func draw_booth(view, at: Vector2, time: float) -> void:
	view.draw_texture(STALL, at + Vector2(-16, -24))
	var seasonal := Festival.stall_lantern(int(Festival.calendar(time).year))
	view.draw_texture_rect(Furniture.HUAZHAI_LANTERNS[seasonal], Rect2(at + Vector2(29, -6), Vector2(16, 16)), false)
	view.world_label(at + Vector2(16, -29), "手作燈攤", STALL_POINT)
