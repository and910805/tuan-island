extends RefCounted

const Nursery = preload("res://scripts/flower_nursery.gd")
const REGION := Nursery.REGION
const PREFIX := "flower_parade:"
const REACH := 3.2
const CELLS := {"board":Vector2i(16,25),"cart":Vector2i(30,22),"finish":Vector2i(30,21)}
const TITLES := {"board":"花車散步日","cart":"佈置花車","finish":"花車集合處"}
const ROUTE := [
	Vector2(30,22),Vector2(40,22),Vector2(40,27),
	Vector2(28,27),Vector2(28,22),Vector2(30,22),
]
const MEMENTO := "flower_cart_mini"
const CHANGE_ACTION := "flower_cart_switch"
const FLOWERS := Nursery.FLOWERS
const ROUTE_LENGTH := 34.0

static func available(state:Dictionary,actor:String)->bool:
	return Nursery.own_record(state,actor).get("complete",false)==true

static func accepts(kind:String, station:String)->bool:
	match kind:
		"join","starter":return station=="board"
		"add","start":return station=="cart"
		"watch","claim","restart":return station=="finish"
	return false

static func points(snapshot:Dictionary)->Dictionary:
	if snapshot.get("region_id","")!=REGION:return {}
	var activity:Dictionary=snapshot.get("own_flower_parade",{})
	if not activity.get("available",false):return {}
	var result:Dictionary={}
	var stage:=str(activity.get("stage","idle"))
	for site:String in CELLS:
		if site=="board" or (site=="cart" and activity.get("joined",false)) or (site=="finish" and stage in ["rolling","arrived","celebrated"]):
			result[PREFIX+site]=Vector2(CELLS[site])+Vector2(0.5,0.5)
	return result

static func station_at(cell:Vector2i)->String:
	for station:String in CELLS:
		if CELLS[station]==cell:return station
	return ""

static func cart_position(progress:float)->Vector2:
	var distance:=clampf(progress,0.0,1.0)*ROUTE_LENGTH
	for i in range(1,ROUTE.size()):
		var from:Vector2=ROUTE[i-1]
		var to:Vector2=ROUTE[i]
		var length:=from.distance_to(to)
		if distance<=length:return from.lerp(to,distance/length)
		distance-=length
	return ROUTE.back()
