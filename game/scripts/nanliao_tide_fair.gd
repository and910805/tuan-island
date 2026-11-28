extends RefCounted
## 南寮暮潮釣會。活動按島上時鐘開放，報名、魚拓與魚燈由主機記錄。

const Weather := preload("res://scripts/weather.gd")
const KEY := "nanliao_tide_fair"
const VIEW_KEY := "own_nanliao_tide_fair"
const ACTION := KEY
const TITLE := "南寮・暮潮釣會"
const REGION := "nanliao"
const BOARD := Vector2i(23,27)
const WATCH := Vector2i(22,31)
const WATCH_SEATS := {"22,29":Vector2i(22,29), "22,30":Vector2i(22,30), "22,31":WATCH, "22,32":Vector2i(22,32)}
const WATCH_POINT := "nanliao_tide:seat:"
const LANTERNS := [Vector2i(20,29), Vector2i(21,32), Vector2i(21,34)]
const SHORE := Rect2i(17,22,2,3)
const PIER := Rect2i(17,30,2,3)
const POINT := "nanliao_tide:board"
const INVITE_DAY := Weather.DAYS_PER_SEASON * 2 - 1
const OPEN_DAY := INVITE_DAY + 1
const OPEN_MINUTE := 540
const CAST_MINUTE := 960
const LIGHT_MINUTE := 1110
const CLOSE_MINUTE := 1260
const REWARD := "nanliao_fish_lantern"
const REWARD_NAME := "南寮暮潮魚燈"
const LAMP_PATH := "res://assets/life-art/festival-scenes/nanliao-fish-lantern.png"
const MAX_HISTORY := 200
const MAX_SCORE := 1000
const RETURN_LATER := "傍晚 16:00 開釣，21:00 收竿。"

static func calendar(now:float) -> Dictionary:
	var year_length := Weather.DAYS_PER_SEASON * 4
	var day := int(Weather.day_index(now))
	var doy := day % year_length
	var minute := int(fposmod(now, Weather.DAY_SECONDS))
	var year := floori(float(day) / float(year_length)) + 1
	var phase := "closed"
	if doy < INVITE_DAY:
		phase = "upcoming"
	elif doy == INVITE_DAY or (doy == OPEN_DAY and minute < OPEN_MINUTE):
		phase = "invite"
	elif doy == OPEN_DAY and minute < CLOSE_MINUTE:
		phase = "open"
	return {"year":year, "phase":phase, "casting":phase=="open" and minute>=CAST_MINUTE,
		"lights":phase=="open" and minute>=LIGHT_MINUTE}

static func target(year:int) -> Dictionary:
	if year%2==1:
		return {"fish":"sardine", "zone":"棧橋", "tide":"漲潮", "water":PIER, "pin":Vector2i(20,31)}
	return {"fish":"flounder", "zone":"海堤", "tide":"退潮", "water":SHORE, "pin":Vector2i(21,23)}

static func points(snapshot:Dictionary,position:Vector2,reach:float) -> Dictionary:
	var view:Dictionary=snapshot.get(VIEW_KEY,{})
	var found:Dictionary={}
	if view.is_empty():return found
	var center:=Vector2(BOARD)+Vector2(0.5,0.5)
	if position.distance_squared_to(center)<=reach*reach:found[POINT]=center
	if view.get("phase")=="open":
		for id:String in WATCH_SEATS:
			center=Vector2(WATCH_SEATS[id])+Vector2(0.5,0.5)
			if position.distance_squared_to(center)<=reach*reach:found[WATCH_POINT+id]=center
	return found

static func lantern_lit(now:float,cell:Vector2i,still:bool) -> bool:
	var index:=LANTERNS.find(cell)
	if index<0:return false
	var elapsed:=fposmod(now,Weather.DAY_SECONDS)-float(LIGHT_MINUTE)
	return elapsed>=(0.0 if still else 2.0*float(index)) and elapsed<CLOSE_MINUTE-LIGHT_MINUTE

static func valid(record:Variant,now:float) -> bool:
	if not record is Dictionary or record.size()!=3:return false
	var year:int=calendar(now).year
	var joined:Variant=record.get("joined_year")
	var scores:Variant=record.get("prints")
	if not _whole(joined,1,year) or not record.get("claimed") is bool:return false
	if not scores is Array or scores.size()>MAX_HISTORY:return false
	var last:=0
	for row:Variant in scores:
		if not row is Dictionary or row.size()!=2 or not _whole(row.get("year"),last+1,int(joined)) or not _whole(row.get("score"),1,MAX_SCORE):return false
		last=int(row.year)
	return not record.claimed or not scores.is_empty()

static func _whole(value:Variant,lo:int,hi:int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and floorf(float(value))==float(value) and float(value)>=lo and float(value)<=hi

static func _score(record:Dictionary,year:int) -> int:
	var rows:Array=record.get("prints",[])
	if rows.is_empty() or int(rows.back().year)!=year:return 0
	return int(rows.back().score)

static func enrolled(record:Dictionary,year:int) -> bool:
	return int(record.get("joined_year",0))==year

static func cast_target(person:Dictionary,now:float,p:Vector2i) -> String:
	var c:=calendar(now)
	if not c.casting or not enrolled(person.get(KEY,{}),c.year):return ""
	var annual:=target(c.year)
	return str(annual.fish) if annual.water.has_point(p) else ""

static func add_catch(person:Dictionary,year:int) -> int:
	var record:Dictionary=person[KEY]
	var rows:Array=record.prints
	var score:=_score(record,year)
	if score==0:
		if rows.size()>=MAX_HISTORY:rows.pop_front()
		rows.append({"year":year,"score":1})
	else:
		rows.back().score=mini(MAX_SCORE, score+1)
	return int(rows.back().score)

static func view(person:Dictionary,now:float) -> Dictionary:
	var c:=calendar(now)
	var record:Dictionary=person.get(KEY,{})
	var annual:=target(c.year)
	return {"phase":c.phase, "year":c.year, "casting":c.casting, "lights":c.lights,
		"target":annual.fish, "zone":annual.zone, "tide":annual.tide,
		"joined":enrolled(record,c.year), "score":_score(record,c.year),
		"prints":record.get("prints",[]).duplicate(true), "claimed":record.get("claimed",false)}

static func standings(people:Array[Dictionary],year:int) -> Array[Dictionary]:
	var rows:Array[Dictionary]=[]
	for person:Dictionary in people:
		var score:=_score(person.get(KEY,{}),year)
		if score>0:rows.append({"name":person.get("name","島民"),"score":score})
	rows.sort_custom(func(a:Dictionary,b:Dictionary):
		return a.name<b.name if a.score==b.score else a.score>b.score)
	return rows.slice(0,3)
