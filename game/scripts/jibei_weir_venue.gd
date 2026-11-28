extends RefCounted

const Shore = preload("res://scripts/jibei_shore.gd")
const Tide = preload("res://scripts/wangan_coast.gd")
const Weather = preload("res://scripts/weather.gd")
const REGION := Shore.REGION
const PREFIX := "jibei_weir:"
const REACH := 3.2
const CELLS := {
	"board":Shore.BOARD, "model":Shore.MODEL,
	"field0":Shore.STOPS[0], "field1":Shore.STOPS[1], "field2":Shore.STOPS[2],
}
const TITLES := {
	"board":"吉貝巡滬集合處", "model":"岸邊石滬模型",
	"field0":"第一站・滬牆", "field1":"第二站・滬口", "field2":"第三站・滬內水窪",
}

static func condition(now:float)->Dictionary:
	var high:=Tide.high_tide(now)
	var raining:bool=Weather.at(now,REGION).raining
	return {"high_tide":high,"raining":raining,"model":raining or high,"tide_text":Tide.next_tide_text(now)}

static func points(snapshot:Dictionary)->Dictionary:
	if snapshot.get("region_id","")!=REGION:return {}
	var activity:Dictionary=snapshot.get("own_jibei_weir_day",{})
	var result:Dictionary={PREFIX+"board":Vector2(CELLS.board)+Vector2(0.5,0.5)}
	if not activity.get("joined",false) or activity.get("stage","")=="watched":return result
	result[PREFIX+"model"]=Vector2(CELLS.model)+Vector2(0.5,0.5)
	if not activity.get("model",false):
		for i in Shore.STOPS.size():
			result[PREFIX+"field"+str(i)]=Vector2(Shore.STOPS[i])+Vector2(0.5,0.5)
	return result

static func action_station(kind:String,arg:String,model:bool)->String:
	match kind:
		"join","watch","claim","restart":return "board" if arg.is_empty() else ""
		"inspect":
			if arg in ["0","1","2"]:return "model" if model else "field"+arg
	return ""


static func station_at_cell(cell:Vector2i)->String:
	for key:String in CELLS:
		if CELLS[key]==cell:return key
	return ""
