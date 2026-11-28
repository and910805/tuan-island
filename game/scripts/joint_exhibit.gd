extends RefCounted
## One optional, island-wide exhibition. The original keepsakes remain with their owners.

const Memory=preload("res://scripts/memory_exhibit.gd")
const Collections=preload("res://scripts/collections.gd")
const Weather=preload("res://scripts/weather.gd")
const KEY:="joint_exhibit"
const TITLE:="跨地區聯展・水路上的島"
const START:="joint_exhibit_start"
const REGISTER:="joint_exhibit_register"
const OPEN:="joint_exhibit_open"
const ACTIONS:=[START,REGISTER,OPEN]
const REQUIRED:=3
const ITEMS:=["lanyang_sluice_model","salt_mirror_tray","weir_scene_tray","donggang_model_boat"]
const NOTES:={
	"lanyang_sluice_model":"一座小小的木閘，讓來看展的人想像水怎麼沿著圳路走到田邊。",
	"salt_mirror_tray":"把北門的鹽田縮成掌心大，一眼就能看見薄水映天的樣子。",
	"weir_scene_tray":"退潮後才露出的石滬，被帶回來做成可以仔細看的小景。",
	"donggang_model_boat":"船匠夜的模型留著船身、旗子與漁港傍晚的記憶。",
}
const EVENTS:={"lanyang_sluice_model":"lanyang_canal_day","salt_mirror_tray":"salt_mirror","weir_scene_tray":"jibei","donggang_model_boat":"donggang_shipwright"}

static func view(state:Dictionary,actor:String="")->Dictionary:
	var record:Dictionary=state.get(KEY,{})
	var entries:Dictionary=record.get("entries",{})
	var person:Dictionary=state.get("players",{}).get(actor,{})
	var registered:Array[String]=[]
	var mine:Array[String]=[]
	var eligible:Array[String]=[]
	for item:String in ITEMS:
		if entries.has(item):
			registered.append(item)
			if entries[item]==actor:mine.append(item)
		elif Collections.kept_story_item(item,person):
			eligible.append(item)
	return {"started":not record.is_empty(),"opened_day":int(record.get("opened_day",0)),
		"registered":registered,"mine":mine,"eligible":eligible}

static func nearby(state:Dictionary,person:Dictionary,region:String)->bool:
	var stand:=Memory.stand_cell(state)
	if region!=Memory.HOME or stand==Memory.NO_CELL or person.is_empty():return false
	return Vector2(person.x,person.y).distance_to(Vector2(stand)+Vector2(0.5,0.5))<=Memory.REACH

static func apply(state:Dictionary,actor:String,action:String,at:Vector2i,extra:String,region:String)->Dictionary:
	var person:Dictionary=state.players[actor]
	if not Memory.unlocked(state):return _result(false,"風鈴節開幕後才可以籌辦聯展。")
	if at!=Memory.stand_cell(state) or not nearby(state,person,region):
		return _result(false,"請到望安廣場的展台前。")
	var record:Dictionary=state.get(KEY,{})
	if action==START and extra.is_empty():
		if not record.is_empty():return _result(false,"島上已在籌辦這場聯展。")
		state[KEY]={"entries":{},"opened_day":0}
		return _result(true,"準備聯展了。湊齊三地的展品，就能開幕。")
	if record.is_empty():return _result(false,"先在展台開始籌備聯展。")
	if action==REGISTER and extra in ITEMS:
		if record.entries.has(extra):return _result(false,"這件展品已登錄。")
		if not Collections.kept_story_item(extra,person):return _result(false,"請先取得自己的紀念品。")
		record.entries[extra]=actor
		return _result(true,"已登錄這件展品，原件仍由你保留。")
	if action==OPEN and extra.is_empty():
		if int(record.opened_day)>0:return _result(false,"聯展已經開幕。")
		if record.entries.size()<REQUIRED:return _result(false,"至少要三地的展品才能開幕。")
		record.opened_day=int(Weather.day_index(state.time))+1
		return _result(true,"「水路上的島」開幕了，朋友可以到展台參觀。")
	return _result(false,"請重新打開聯展。")

static func valid(state:Dictionary)->bool:
	if not state.has(KEY):return true
	var record:Variant=state[KEY]
	if not Memory.unlocked(state) or not record is Dictionary or record.size()!=2 or not record.get("entries") is Dictionary:return false
	var day:Variant=record.get("opened_day")
	if not (day is int or day is float) or not is_finite(float(day)) or day<0 or day>Weather.day_index(state.time)+1 or day!=int(day):return false
	if day>0 and record.entries.size()<REQUIRED:return false
	for item in record.entries:
		var contributor:Variant=record.entries[item]
		if item not in ITEMS or not contributor is String or not state.players.has(contributor):return false
		if not Collections.kept_story_item(item,state.players[contributor]):return false
	return true

static func _result(ok:bool,message:String)->Dictionary:
	return {"ok":ok,"message":message}
