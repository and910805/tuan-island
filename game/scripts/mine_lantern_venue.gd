extends RefCounted

const Route = preload("res://scripts/ore_route.gd")
const PREFIX := "mine_lantern:"
const REACH := 3.2
const CELLS := {
	"board":Vector2i(33,20), "lamp0":Vector2i(29,22), "switch0":Vector2i(26,24),
	"lamp1":Vector2i(23,24), "switch1":Vector2i(20,24), "lamp2":Vector2i(17,24),
	"platform":Vector2i(14,22),
}
const TITLES := {
	"board":"山城礦燈夜", "lamp0":"第一盞礦燈", "lamp1":"第二盞礦燈", "lamp2":"第三盞礦燈",
	"switch0":"靠山道岔", "switch1":"月台道岔", "platform":"展品月台",
}
const LAMP_TRACK := [3,11,17]

static func available(state:Dictionary,token:String)->bool:
	return Route.total(state,token)>0

static func points(snapshot:Dictionary)->Dictionary:
	if snapshot.get("region_id","")!=Route.REGION:return {}
	var activity:Dictionary=snapshot.get("own_mine_lantern_night",{})
	var result:Dictionary={}
	var joined:bool=activity.get("joined",false) and activity.get("available",false)
	var spectating:=float(activity.get("progress",0.0))>0.0
	for id:String in CELLS:
		if joined or (id=="board" and activity.get("available",false)) or (id=="platform" and spectating):
			result[PREFIX+id]=Vector2(CELLS[id])+Vector2(0.5,0.5)
	return result

static func station(kind:String,arg:String)->String:
	match kind:
		"join","send","restart":return "board" if arg.is_empty() else ""
		"unload","claim":return "platform" if arg.is_empty() else ""
		"hang":return "lamp"+arg if arg in ["0","1","2"] else ""
		"switch":
			var parts:=arg.split(":")
			if parts.size()==2 and parts[0] in ["0","1"] and parts[1] in ["left","right"]:
				return "switch"+parts[0]
	return ""

static func cart_position(progress:float)->Vector2:
	var last:=Route.TRACK.size()-1
	var cursor:=clampf(progress,0.0,1.0)*last
	var index:=floori(cursor)
	var from:=Vector2(Route.TRACK[index])
	var to:=Vector2(Route.TRACK[mini(last,index+1)])
	return from.lerp(to,cursor-index)
