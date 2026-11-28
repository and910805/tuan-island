extends RefCounted
## 府城七夕祝福小街：小棠與阿澄的確定性走位（純唯讀；無節點、無檔案、無亂數、無時鐘）。
## 位置只由快照的 region_id、time 與本人的七夕 view（Rules.VIEW_KEY）決定，所有 peer 相同；
## 不碰玩家移動、擺放、互動距離、選取或存檔。
##
## 主日（夏 14 日，day 27，open 15:00–21:30）：
##   小棠站紙藝攤、阿澄站茶攤；各自的時間表獨立。17:30 前沿石板巷走到小舞台兩側，
##   演出（17:30–18:30）期間站著看；18:30 之後各自走回攤位。
##   兩條路線分開走（小棠走 y30 排，阿澄走 y29 排），不相交，也不踩地標與擺設。
## 補做日（day 28，catchup）：兩人靜止站在攤位旁。
## 其餘時間、其他區域、沒有本人 view：回傳空字典。
## reduced_motion：不走動，只在路線抵達／出發時間點瞬移到定點（walking 恆為 false）。
##
## cast(snapshot, reduced_motion) -> {"xiaotang":{...},"acheng":{...}}，
## 每筆 {"position":Vector2（世界格單位，格中心）,"direction":Vector2i,"walking":bool,"name":String,"role":String}。

const WEATHER=preload("res://scripts/weather.gd")
const Rules=preload("res://scripts/fucheng_qixi_day.gd")
const Street=preload("res://scripts/fucheng_blessing_street.gd")

const SPEED:=1.0 # 格／遊戲分鐘
const DAY_MINUTES:=1440.0
const ROLE_PROTAGONIST:="protagonist"
const ROLE_FRIEND:="friend"

## 起點為攤位西側，讓出攤位正面的互動格。終點為小舞台兩側。
## out = 出發分鐘（抵達必須早於 SCENE_MINUTE），back = 演出後出發分鐘（回到攤位必須早於 CLOSE_MINUTE）。
const ACTORS:={
	"xiaotang":{"stall_site":"paper","route":[Vector2i(26,27),Vector2i(26,30),Vector2i(43,30),Vector2i(43,31)],
		"out":1025.0,"back":1110.0,"stage_dir":Vector2i(1,0)},
	"acheng":{"stall_site":"tea","route":[Vector2i(35,27),Vector2i(35,29),Vector2i(45,29),Vector2i(45,31)],
		"out":1034.0,"back":1115.0,"stage_dir":Vector2i(-1,0)},
}
const ORDER:=["xiaotang","acheng"]
const STALL_DIR:=Vector2i.DOWN

# ------------------------------------------------------------------ routes --

static func route(id:String) -> Array:
	if not ACTORS.has(id):return []
	return (ACTORS[id]["route"] as Array).duplicate()

## 路線經過的每一格（含起訖），線段必須水平或垂直。
static func route_cells(id:String) -> Array:
	var way:Array=route(id)
	var cells:Array=[]
	for i in way.size():
		var b:Vector2i=way[i]
		if i==0:
			cells.append(b)
			continue
		var a:Vector2i=way[i-1]
		var step:=Vector2i(signi(b.x-a.x),signi(b.y-a.y))
		var c:=a
		while c!=b:
			c+=step
			cells.append(c)
	return cells

static func route_length(id:String) -> float:
	var way:Array=route(id)
	var total:=0.0
	for i in range(1,way.size()):
		var a:Vector2i=way[i-1]
		var b:Vector2i=way[i]
		total+=absf(float(b.x-a.x))+absf(float(b.y-a.y))
	return total

## 路線是否安全：線段軸向、每格鋪面且未被 Street.blocked 擋住、與地標互動格不重疊。
static func route_safe(id:String) -> bool:
	var way:Array=route(id)
	if way.size()<2:return false
	for i in range(1,way.size()):
		var a:Vector2i=way[i-1]
		var b:Vector2i=way[i]
		if a==b or (a.x!=b.x and a.y!=b.y):return false
	for c:Vector2i in route_cells(id):
		if Street.blocked(c) or not Street.paved(c):return false
	return true

static func routes_safe() -> bool:
	for id:String in ORDER:
		if not route_safe(id):return false
	return true

# ------------------------------------------------------------------ cast --

static func _center(cell:Vector2i) -> Vector2:
	return Vector2(cell)+Vector2(0.5,0.5)

## d 為沿路徑已走距離；回傳 {"position","direction"}。
static func _along(way:Array,d:float) -> Dictionary:
	var left:=maxf(d,0.0)
	var dir:=Vector2i.ZERO
	for i in range(1,way.size()):
		var a:Vector2i=way[i-1]
		var b:Vector2i=way[i]
		dir=Vector2i(signi(b.x-a.x),signi(b.y-a.y))
		var seg:=absf(float(b.x-a.x))+absf(float(b.y-a.y))
		if left<seg:return {"position":_center(a)+Vector2(dir)*left,"direction":dir}
		left-=seg
	return {"position":_center(way[way.size()-1]),"direction":dir}

static func _reversed(way:Array) -> Array:
	var out:=way.duplicate()
	out.reverse()
	return out

static func _entry(id:String,pos:Vector2,dir:Vector2i,walking:bool,year:int) -> Dictionary:
	var hero:Dictionary=Rules.protagonist_for_year(year)
	var who:String=""
	for p:Dictionary in Rules.PROTAGONISTS:
		if String(p["id"])==id:who=String(p["name"])
	return {"position":pos,"direction":dir,"walking":walking,"name":who,
		"role":ROLE_PROTAGONIST if String(hero["id"])==id else ROLE_FRIEND}

static func _actor(id:String,minute:float,reduced:bool,catchup:bool,safe:bool,year:int) -> Dictionary:
	var spec:Dictionary=ACTORS[id]
	var way:Array=spec["route"]
	var stall:Vector2=_center(way[0])
	var stage:Vector2=_center(way[way.size()-1])
	if catchup or not safe:return _entry(id,stall,STALL_DIR,false,year)
	var length:=route_length(id)/SPEED
	var out_at:float=spec["out"]
	var back_at:float=spec["back"]
	var out_end:=out_at+length
	var back_end:=back_at+length
	var stage_dir:Vector2i=spec["stage_dir"]
	if reduced:
		if minute>=out_end and minute<back_at:return _entry(id,stage,stage_dir,false,year)
		return _entry(id,stall,STALL_DIR,false,year)
	if minute<out_at:return _entry(id,stall,STALL_DIR,false,year)
	if minute<out_end:
		var f:=_along(way,(minute-out_at)*SPEED)
		return _entry(id,f["position"],f["direction"],true,year)
	if minute<back_at:return _entry(id,stage,stage_dir,false,year)
	if minute<back_end:
		var r:=_along(_reversed(way),(minute-back_at)*SPEED)
		return _entry(id,r["position"],r["direction"],true,year)
	return _entry(id,stall,STALL_DIR,false,year)

static func cast(snapshot:Dictionary,reduced_motion:bool=false) -> Dictionary:
	if str(snapshot.get("region_id",""))!=Rules.REGION:return {}
	var own:Variant=snapshot.get(Rules.VIEW_KEY)
	if not own is Dictionary or (own as Dictionary).is_empty():return {}
	var t:float=WEATHER.safe_time(snapshot.get("time"))
	var day:int=int(WEATHER.day_index(t))%Rules.YEAR_DAYS
	var minute:float=fmod(t,DAY_MINUTES)
	var cal:Dictionary=Rules.calendar(t)
	var phase:String=String(cal["phase"])
	var year:int=int(cal["year"])
	var catchup:=false
	if day==Rules.MAIN_DAY and phase=="open":catchup=false
	elif day==Rules.CATCHUP_DAY and phase=="catchup":catchup=true
	else:return {}
	var safe:=routes_safe()
	var out:={}
	for id:String in ORDER:out[id]=_actor(id,minute,reduced_motion,catchup,safe,year)
	return out
