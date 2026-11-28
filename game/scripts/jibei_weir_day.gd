extends RefCounted
## 蚵寮小石滬校外教學日（共享紀錄）。純規則：不讀檔、不看時鐘、不用亂數。
##
## 一份共享紀錄（全島共用）：
##   {"watched":bool, "stations":["","",""], "members":[id], "contributors":[id],
##    "earned":[id], "claimed":[id]}（六鍵固定）
## stations 三格各為 ""（未記錄）／"field"（現場觀察：伺服器指派退潮・晴天，三處分開的石滬）／
## "model"（模型：雨天・高潮，在岸邊）。兩種模式共用同三格，切換不會丟失進度；
## 同一格不可重複記錄。三格都記錄後可在岸邊「觀看」：所有貢獻者與觀看者獲得紀念品資格。
## 紀念品每人終身只領一次；觀看後可重新開始，已得資格與領取紀錄保留，讓晚到的人也能參加。
## 位置與時機由 World 權威檢查；本模組不接觸身分以外的任何資料，view 不含任何身分。

const KEY:="jibei_weir_day"
const ACTION:="jibei_weir_day"
const VIEW_KEY:="own_jibei_weir_day"
const KEEPSAKE:="weir_scene_tray"
const KEEPSAKE_NAME:="小石滬景盤"
const ACTIONS:=["join","inspect","watch","claim","restart"]
const STATION_COUNT:=3
const MODES:=["","field","model"]
const RECORD_KEYS:=["claimed","contributors","earned","members","stations","watched"]
const MAX_IDS:=1024
## 伺服器指派的觀察條件（玩家不能選）。
const FIELD_CONDITION:={"tide":"low","weather":"dry"}
const MODEL_CONDITION:={"tide":"high","weather":"rainy"}

const BAD_RECORD:="小石滬日的紀錄無法讀取，請重新操作。"
const NO_ACTOR:="請重新加入世界再參加小石滬日。"
const BAD_KIND:="請重新操作小石滬日。"
const NOT_JOINED:="先報名小石滬校外教學。"
const ALREADY_JOINED:="你已經報名了。"
const BAD_STATION:="找不到這個觀察點。"
const DONE_STATION:="這個觀察點已經有人記錄了。"
const NOT_READY:="三個觀察點都記錄完，才能到岸邊一起觀看。"
const NOT_WATCHED:="要等大家一起觀看過，才能重新開始。"
const NOT_EARNED:="參加過一次完整的觀看，才能領取紀念品。"
const ALREADY_CLAIMED:="你已經領過小石滬景盤了。"

static func fresh() -> Dictionary:
	return {"watched":false,"stations":["","",""],"members":[],"contributors":[],"earned":[],"claimed":[]}

static func _ids(raw:Variant) -> bool:
	if not raw is Array:return false
	var list:Array=raw
	if list.size()>MAX_IDS:return false
	var seen:={}
	for id in list:
		if not id is String or String(id).is_empty() or seen.has(id):return false
		seen[id]=true
	return true

static func _subset(part:Array,whole:Array) -> bool:
	for id in part:
		if not whole.has(id):return false
	return true

static func _filled(stations:Array) -> int:
	var count:=0
	for s in stations:
		if s!="":count+=1
	return count

## JSON 讀回後仍須有效；null 視為尚未建立（有效）。
static func valid(raw:Variant) -> bool:
	if raw==null:return true
	if not raw is Dictionary:return false
	var d:Dictionary=raw
	if d.size()!=RECORD_KEYS.size():return false
	for k in RECORD_KEYS:
		if not d.has(k):return false
	if not d.watched is bool:return false
	if not d.stations is Array:return false
	var stations:Array=d.stations
	if stations.size()!=STATION_COUNT:return false
	for s in stations:
		if not s is String or not MODES.has(s):return false
	for k in ["members","contributors","earned","claimed"]:
		if not _ids(d[k]):return false
	var members:Array=d.members
	var contributors:Array=d.contributors
	var earned:Array=d.earned
	var claimed:Array=d.claimed
	if not _subset(contributors,members) or not _subset(earned,members) or not _subset(claimed,earned):return false
	var filled:=_filled(stations)
	if d.watched==true and filled!=STATION_COUNT:return false
	if (filled==0)!=contributors.is_empty():return false
	return true

static func _stage(rec:Dictionary) -> String:
	if rec.watched==true:return "watched"
	var filled:=_filled(rec.stations)
	if rec.members.is_empty():return "idle"
	if filled==STATION_COUNT:return "ready"
	return "survey"

## 本人用摘要；不含任何身分。
static func view(record:Variant,actor:String,model:bool) -> Dictionary:
	var rec:Dictionary=fresh()
	if record is Dictionary and valid(record):rec=record
	return {"joined":rec.members.has(actor),"model":model,"stage":_stage(rec),
		"stations":rec.stations.duplicate(),"earned":rec.earned.has(actor),"claimed":rec.claimed.has(actor)}

static func apply(record:Dictionary,actor:String,kind:String,model:bool,arg:String="") -> Dictionary:
	if record.is_empty() or not valid(record):return _fail(BAD_RECORD)
	if actor.is_empty():return _fail(NO_ACTOR)
	if not ACTIONS.has(kind):return _fail(BAD_KIND)
	var rec:Dictionary=record.duplicate(true)
	var members:Array=rec.members
	var message:=""
	var reward:={}
	if kind=="join":
		if members.has(actor):return _fail(ALREADY_JOINED)
		members.append(actor)
		message="報名了小石滬校外教學！"
	else:
		if not members.has(actor):return _fail(NOT_JOINED)
		var stations:Array=rec.stations
		match kind:
			"inspect":
				if arg not in ["0","1","2"]:return _fail(BAD_STATION)
				var index:=int(arg)
				if stations[index]!="":return _fail(DONE_STATION)
				stations[index]="model" if model else "field"
				if not rec.contributors.has(actor):rec.contributors.append(actor)
				var left:=STATION_COUNT-_filled(stations)
				var how:="在岸邊用雨天高潮的模型" if model else "在退潮晴天的石滬現場"
				message="%s記錄了一處觀察。"%how
				message+="還差 %d 處。"%left if left>0 else "三處都記錄好了，到岸邊一起觀看吧。"
			"watch":
				if rec.watched==true or _filled(stations)!=STATION_COUNT:return _fail(NOT_READY)
				rec.watched=true
				var who:Array=rec.contributors.duplicate()
				if not who.has(actor):who.append(actor)
				for id in who:
					if not rec.earned.has(id):rec.earned.append(id)
				message="大家一起在岸邊看完了小石滬的潮汐與水流，可以領取紀念品了。"
			"claim":
				if not rec.earned.has(actor):return _fail(NOT_EARNED)
				if rec.claimed.has(actor):return _fail(ALREADY_CLAIMED)
				rec.claimed.append(actor)
				reward={"item":KEEPSAKE,"name":KEEPSAKE_NAME,"count":1}
				message="領到了%s。"%KEEPSAKE_NAME
			"restart":
				if rec.watched!=true:return _fail(NOT_WATCHED)
				rec.watched=false
				rec.stations=["","",""]
				rec.contributors=[]
				message="小石滬校外教學重新開始，晚到的人也能參加。"
	if not valid(rec):return _fail(BAD_RECORD)
	record.clear()
	record.merge(rec)
	return {"ok":true,"message":message,"reward":reward}

static func _fail(message:String) -> Dictionary:
	return {"ok":false,"message":message,"reward":{}}
