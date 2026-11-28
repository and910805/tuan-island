extends RefCounted

const Weather=preload("res://scripts/weather.gd")
const Post=preload("res://scripts/wangan_drift_post.gd")
const Huazhai=preload("res://scripts/huazhai_lantern_festival.gd")
const Regions=preload("res://scripts/regions.gd")
const POINT:="drift_post_desk"
const REACH:=2.8
const OPEN_AIR:=[Vector2i(49,31),Vector2i(49,33),Vector2i(47,33)]
const SHELTER:=[Vector2i(43,31),Vector2i(42,31),Vector2i(42,32)]
const NONE:=Vector2i(-1,-1)

static func covered(now:float) -> bool:
	var calendar:=Post.calendar(now)
	var day:=int(Weather.day_index(now))%Post.YEAR_DAYS
	var harbor_shower:=day==Post.OPEN_FIRST and int(calendar.year)%2==0
	return harbor_shower or Weather.at(now,Post.REGION).raining

static func cell_for(snapshot:Dictionary) -> Vector2i:
	var candidates:Array=SHELTER if covered(float(snapshot.get("time",0.0))) else OPEN_AIR
	for cell:Vector2i in candidates:
		var occupied:=false
		var tile:="%d,%d"%[cell.x,cell.y]
		for layer:String in ["objects","crops","forest","roofs"]:
			if snapshot.get(layer,{}).has(tile):
				occupied=true
				break
		if not occupied and Regions.land(cell,Post.REGION) and Regions.resource(cell,Post.REGION).is_empty():return cell
	return Huazhai.BOARD

static func decode(raw:Variant) -> Vector2i:
	if raw is Array and raw.size()==2:return Vector2i(int(raw[0]),int(raw[1]))
	return NONE

static func points(snapshot:Dictionary) -> Dictionary:
	if snapshot.get("region_id","")!=Post.REGION:return {}
	var page:Dictionary=snapshot.get(Post.VIEW_KEY,{})
	var cell:=decode(page.get("desk"))
	return {POINT:Vector2(cell)+Vector2(0.5,0.5)} if cell!=NONE else {}

static func near(position:Vector2,cell:Vector2i) -> bool:
	return position.is_finite() and position.distance_to(Vector2(cell)+Vector2(0.5,0.5))<=REACH
