extends RefCounted

const Revisit = preload("res://scripts/tea_revisit.gd")
const PREFIX := "tea_exhibit:"
const REACH := 3.2
const REGIONS := {"start":"maokong","leaf":"maokong","table":"maokong","kiln":"yingge","rack":"yingge"}
const CELLS := {
	"start":Vector2i(18,23), "leaf":Vector2i(24,22), "table":Vector2i(22,24),
	"kiln":Vector2i(25,21), "rack":Vector2i(25,23),
}
const TITLES := {
	"start":"茶器旅行展", "leaf":"展席備茶桌", "table":"貓空展席",
	"kiln":"展杯試窯", "rack":"杯箱取貨架",
}

static func available(state:Dictionary,actor:String)->bool:
	return Revisit.player_ready(state,actor)

static func points(snapshot:Dictionary)->Dictionary:
	var region:=str(snapshot.get("region_id",""))
	var activity:Dictionary=snapshot.get("own_tea_travel_exhibit",{})
	if not activity.get("available",false):return {}
	var result:Dictionary={}
	for id:String in CELLS:
		if REGIONS[id]==region and (id in ["start","kiln"] or activity.get("joined",false)):
			result[PREFIX+id]=Vector2(CELLS[id])+Vector2(0.5,0.5)
	return result

static func accepts(kind:String,station:String)->bool:
	match kind:
		"join":return station in ["start","kiln"]
		"restart":return station=="start"
		"tea":return station=="leaf"
		"fire":return station=="kiln"
		"pack":return station=="rack"
		"deliver","serve","claim":return station=="table"
	return false

static func station_at(region:String,cell:Vector2i)->String:
	for station:String in CELLS:
		if CELLS[station]==cell and REGIONS[station]==region:return station
	return ""
