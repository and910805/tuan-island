extends RefCounted

const Venue = preload("res://scripts/mine_lantern_venue.gd")
const Cart = preload("res://scripts/ore_route_art.gd")
const Bobo = preload("res://scripts/bobo_art.gd")
const Furniture = preload("res://scripts/furniture_sprite_art.gd")
const Track = preload("res://scripts/ore_route.gd")
const GLOW := Color("ffd277")

static func visible_stations(snapshot:Dictionary)->Dictionary:
	var out:Dictionary={}
	for key:String in Venue.points(snapshot):
		var station:=key.trim_prefix(Venue.PREFIX)
		out[Venue.CELLS[station]]=station
	if float(snapshot.get("own_mine_lantern_night",{}).get("progress",0.0))>0.0:
		for id:String in ["lamp0","lamp1","lamp2"]:
			out[Venue.CELLS[id]]=id
	return out

static func draw_station(canvas:CanvasItem,at:Vector2,station:String,activity:Dictionary,elapsed:float,reduce:bool)->void:
	if station.begins_with("lamp"):
		var index:=int(station.right(1))
		var lamps:Array=activity.get("lamps",[])
		var attached:bool=index<lamps.size() and bool(lamps[index])
		var passed:bool=float(activity.get("progress",0.0))*(Track.TRACK.size()-1)>=Venue.LAMP_TRACK[index]
		var flame:=at+Vector2(15,5)
		if passed and attached:
			var flicker:=1.0 if reduce else (0.95+0.05*sin(elapsed*2.0+index))
			canvas.draw_circle(flame,20.0*flicker,Color(GLOW,0.12))
			canvas.draw_circle(flame,11.0*flicker,Color(GLOW,0.25))
		if attached:
			Bobo.draw(canvas,at+Vector2(-8,-16),"lantern")
		else:
			canvas.draw_rect(Rect2(at+Vector2(12,3),Vector2(5,19)),Color("79593e"))
			canvas.draw_rect(Rect2(at+Vector2(12,3),Vector2(2,19)),Color("b99869"))
			canvas.draw_rect(Rect2(at+Vector2(12,3),Vector2(10,3)),Color("5b4431"))
		return
	if station.begins_with("switch"):
		var selected:Array=activity.get("switches",[])
		var index:=int(station.right(1))
		var picked:Variant=selected[index] if index<selected.size() else ""
		var base:=at+Vector2(16,18)
		canvas.draw_rect(Rect2(base-Vector2(9,1),Vector2(18,6)),Color("6e5138"))
		canvas.draw_rect(Rect2(base-Vector2(7,0),Vector2(14,3)),Color("9c7950"))
		var tilt:=-5.0 if picked=="left" else (5.0 if picked=="right" else 0.0)
		var end:=base+Vector2(tilt,-10)
		canvas.draw_line(base,end,Color("555458"),3.0)
		canvas.draw_rect(Rect2(end-Vector2(2,2),Vector2(5,4)),Color("e4aa62"))
		return
	Furniture.draw_sprite(canvas,at, "sign" if station=="board" else "bench")
