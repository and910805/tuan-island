extends RefCounted
## 東石蚵殼串日：純主機規則（無節點、無檔案、無亂數、無時鐘；時間與天氣由 World 傳入）。
##
## ── 年與日 ─────────────────────────────────────────────────────────────
##   一年 = 56 天，year = 世界日 / 56（0 起算），day-of-year = 世界日 % 56；夏第 9 天 = 22。
##   INVITE_DAY=22 邀請；OPEN_FIRST..OPEN_LAST=23..24 每天 OPEN_MINUTE(540)..CLOSE_MINUTE(1020) 開放；
##   REPLAY_FIRST..REPLAY_LAST=25..27 補辦（整天）。
##   calendar(time) -> {"phase","year"}；phase：upcoming / invite / waiting / open / closed / replay。
##   只有 open、replay 能 prepare / put / undo / finish / 新的 watch；claim 與已開始的回航不受時段限制。
##
## ── 一條共用蚵串（全島共用一份紀錄 state[KEY]）────────────────────────────
##   {"year":int,"batch":int,"stage":"idle"|"threading"|"finished","preparer":String,
##    "slots":[String x4],"owners":[String x4],"slot_versions":[int x4],
##    "earned":{token:true},"claimed":{token:true},"boat_start":float(-1 = 沒有回航)}
##   * 圖樣：3 種固定設計輪替（DESIGNS，收尾繩結永遠在最後），第 n 條用 DESIGNS[n % 3]。
##   * 任何人都能把材料放進同一條串（不需準備者在線、不需報名）。put 放進第一個空格，每種材料只能一份；
##     放的順序不限，之後可取下任何一格修正。放入、取下和完成的請求都帶批次，取下另帶該格版本。
##   * finish 需四格都有且與圖樣完全相同，否則回友善提示、不改任何資料。
##     成功時記功：準備者、目前各格的貢獻者、完成者進入 earned（只增不減，跨年保留）。
##   * 完成後任何人可再 prepare 新的一條，讓晚來的朋友也能參加。claimed 是終身紀錄：每人只領一次。
##   * watch（只在觀景船）：觀看回航不需先完成手作，以島上時間計八分鐘。
##     新的 watch 限開放時段、非下雨；已開始的回航跨過活動結束也會走完。
##   * 材料全部免費，只存在於本活動。
##
## ── apply(record, actor, verb, time, arg="", rain=false) -> Dictionary ────
##   {"ok","message","invalid","focus","need"}；claim 成功另有 "reward":true（物品由 World 發放）。
##   invalid：目前有已放的格子與圖樣不同；focus：下一個要處理的格（先錯格、再空格、齊了則 -1）；
##   need：該格應放的材料 id（沒有則 ""）。失敗時 record 完全不變。
## ── view(record, actor, time, rain) -> Dictionary（VIEW_KEY）───────────────
##   phase, year, pattern(Array[String]x4), slots(Array[String]x4), stage, can_prepare, can_finish,
##   can_claim, can_watch, claimed, rain, boat_progress(-1 無回航；0..1 回航中)。
##   batch 與 slot_versions 用來核對工作桌所見內容。不含任何身分。

const WEATHER=preload("res://scripts/weather.gd")

const KEY:="dongshi_oyster_day"
const ACTION:="dongshi_oyster_day"
const VIEW_KEY:="own_dongshi_oyster_day"
const KEEPSAKE:="dongshi_shell_pendant"
const KEEPSAKE_NAME:="東石蚵殼吊飾"
const SITE_CELLS:={"shed":Vector2i(30,23),"boat":Vector2i(17,24)}
const REACH:=2.6

const INVITE_DAY:=22
const OPEN_FIRST:=23
const OPEN_LAST:=24
const REPLAY_FIRST:=25
const REPLAY_LAST:=27
const OPEN_MINUTE:=540
const CLOSE_MINUTE:=1020
const BOAT_MINUTES:=8.0

const SLOT_COUNT:=4
const MAX_YEAR:=100000
const MAX_BATCH:=1000000000
const VERBS:=["prepare","put","undo","finish","claim","watch"]
const SHED_VERBS:=["prepare","put","undo","finish","claim"]
const STAGES:=["idle","threading","finished"]
const MATERIALS:={"fan":"扇形蚵殼","long":"細長蚵殼","round":"圓形蚵殼","knot":"收尾繩結"}
const DESIGNS:=[
	["fan","long","round","knot"],
	["round","fan","long","knot"],
	["long","round","fan","knot"],
]
const RECORD_KEYS:=["batch","boat_start","claimed","earned","owners","preparer","slots","slot_versions","stage","year"]

const BAD_VERB:="請重新操作蚵殼串。"
const BAD_ACTOR:="請重新加入世界再參加蚵殼串日。"
const BAD_RECORD:="蚵殼串日的紀錄有問題，請重新載入。"
const FUTURE:="蚵殼串日的年度比現在還新，請重新載入。"
const NOT_OPEN:="蚵殼串日在夏 9 日邀請，夏 10–11 日 9:00–17:00 開串，夏 12–14 日補辦。"
const BAD_ARG:="這個動作不需要多餘的選項。"
const BAD_MATERIAL:="請從四種材料裡選一種。"
const BAD_INDEX:="請選第 1 到第 4 格其中一格。"
const STALE:="工作桌上的蚵串變了，看看目前的材料再試一次。"
const NEED_PREPARE:="還沒有準備蚵串，先請人把線穿好。"
const ALREADY_PREPARED:="已經有一條蚵串在穿了，大家一起接著完成它。"
const ALREADY_FINISHED:="這條蚵串已經完成了。想再穿的話，可以準備下一條。"
const HAVE_MATERIAL:="這條蚵串已經有%s了，每種材料只用一份。"
const EMPTY_SLOT:="這一格是空的，沒有東西可以取下。"
const NOT_FULL:="還有 %d 格是空的，四格都放好再收線。"
const BOAT_BUSY:="船正在回航，等牠靠岸再看一次。"
const RAINY:="下雨天船不出航，晴天再來看。"
const NOT_EARNED:="你還沒有幫忙完成一條蚵串。"
const ALREADY_CLAIMED:="你已經領過蚵殼吊飾了。"

# ------------------------------------------------------------------ calendar --

static func _clock(time:Variant) -> Dictionary:
	var t:=WEATHER.safe_time(time)
	var day:=int(WEATHER.day_index(t))
	var year_days:=WEATHER.DAYS_PER_SEASON*WEATHER.SEASONS.size()
	return {"year":floori(float(day)/float(year_days)),"day":day%year_days,"minute":int(fmod(t,WEATHER.DAY_SECONDS))}

static func _phase(day:int,minute:int) -> String:
	if day<INVITE_DAY:return "upcoming"
	if day==INVITE_DAY:return "invite"
	if day>=OPEN_FIRST and day<=OPEN_LAST:
		if minute<OPEN_MINUTE:return "waiting"
		return "open" if minute<CLOSE_MINUTE else "closed"
	if day>=REPLAY_FIRST and day<=REPLAY_LAST:return "replay"
	return "closed"

static func calendar(time:Variant) -> Dictionary:
	var c:=_clock(time)
	return {"phase":_phase(int(c.day),int(c.minute)),"year":int(c.year)}

static func _active(phase:String) -> bool:
	return phase=="open" or phase=="replay"

# ------------------------------------------------------------------ record --

static func _blank() -> Array:
	return ["","","",""]

static func fresh() -> Dictionary:
	return {"year":-1,"batch":0,"stage":"idle","preparer":"","slots":_blank(),"owners":_blank(),
		"slot_versions":[0,0,0,0],"earned":{},"claimed":{},"boat_start":-1.0}

static func _whole(v:Variant,lo:float,hi:float) -> bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v)>=lo and float(v)<=hi and floorf(float(v))==float(v)

static func _tokens(raw:Variant) -> bool:
	if not raw is Dictionary:return false
	for k in raw:
		if not k is String or (k as String).is_empty() or raw[k]!=true:return false
	return true

## 圖樣：進行中的串用自己的設計；idle 時顯示下一條要用的設計。
static func pattern_for(batch:int,stage:String) -> Array:
	var index:=batch-1 if stage!="idle" else batch
	return (DESIGNS[posmod(index,DESIGNS.size())] as Array).duplicate()

## Exact-shape check（JSON 讀回的整數浮點可接受；成功後請用 normalize 轉成 int）。
static func valid(raw:Variant) -> bool:
	if not raw is Dictionary or raw.size()!=RECORD_KEYS.size():return false
	for k:String in RECORD_KEYS:
		if not raw.has(k):return false
	if not _whole(raw["year"],-1,MAX_YEAR) or not _whole(raw["batch"],0,MAX_BATCH):return false
	var start:Variant=raw["boat_start"]
	if not (start is int or start is float) or not is_finite(float(start)):return false
	if float(start)!=-1.0 and float(start)<0.0:return false
	if not raw["stage"] is String or raw["stage"] not in STAGES:return false
	if not raw["preparer"] is String:return false
	if not _tokens(raw["earned"]) or not _tokens(raw["claimed"]):return false
	for t in raw["claimed"]:
		if not raw["earned"].has(t):return false
	if not raw["slots"] is Array or not raw["owners"] is Array:return false
	var slots:Array=raw["slots"]
	var owners:Array=raw["owners"]
	if slots.size()!=SLOT_COUNT or owners.size()!=SLOT_COUNT:return false
	var versions:Variant=raw["slot_versions"]
	if not versions is Array or versions.size()!=SLOT_COUNT:return false
	var seen:={}
	for i in SLOT_COUNT:
		if not _whole(versions[i],0,MAX_BATCH):return false
		var material:Variant=slots[i]
		var owner:Variant=owners[i]
		if not material is String or not owner is String:return false
		if (material=="")!=(owner==""):return false
		if material=="":continue
		if not MATERIALS.has(material) or seen.has(material):return false
		seen[material]=true
	var stage:String=raw["stage"]
	if stage=="idle":return raw["preparer"]=="" and seen.is_empty()
	if raw["preparer"]=="" or int(raw["year"])<0 or int(raw["batch"])<1:return false
	if stage=="finished":
		if slots!=pattern_for(int(raw["batch"]),stage):return false
		if not raw["earned"].has(raw["preparer"]):return false
		for owner:String in owners:
			if not raw["earned"].has(owner):return false
	return true

## JSON 讀回後把整數欄位轉成 int、boat_start 轉成 float（valid 之後呼叫）。
static func normalize(record:Dictionary) -> void:
	record["year"]=int(record["year"])
	record["batch"]=int(record["batch"])
	record["boat_start"]=float(record["boat_start"])

## 存檔時鐘檢查：年度與回航開始時間都不能比存檔時間新。
static func within_clock(record:Dictionary,time:Variant) -> bool:
	var t:=WEATHER.safe_time(time)
	return int(record["year"])<=int(_clock(t).year) and float(record["boat_start"])<=t

# ------------------------------------------------------------------ helpers --

static func _fail(message:String) -> Dictionary:
	return {"ok":false,"message":message}

static func _name(material:String) -> String:
	return str(MATERIALS.get(material,material))

static func _commit(record:Dictionary,work:Dictionary) -> void:
	record.clear()
	record.merge(work,true)

static func _reset_thread(work:Dictionary,year:int) -> void:
	work["year"]=year
	work["stage"]="idle"
	work["preparer"]=""
	work["slots"]=_blank()
	work["owners"]=_blank()
	work["slot_versions"]=[0,0,0,0]

static func _empty_count(work:Dictionary) -> int:
	var count:=0
	for material in work["slots"]:
		if material=="":count+=1
	return count

## invalid / focus / need（見檔頭）；只讀 work。
static func _feedback(work:Dictionary) -> Dictionary:
	var out:={"invalid":false,"focus":-1,"need":""}
	if work["stage"]!="threading":return out
	var pattern:=pattern_for(int(work["batch"]),str(work["stage"]))
	var slots:Array=work["slots"]
	var first_wrong:=-1
	var first_empty:=-1
	for i in SLOT_COUNT:
		if slots[i]=="":
			if first_empty<0:first_empty=i
		elif slots[i]!=pattern[i] and first_wrong<0:first_wrong=i
	out["invalid"]=first_wrong>=0
	var focus:=first_wrong if first_wrong>=0 else first_empty
	out["focus"]=focus
	if focus>=0:out["need"]=pattern[focus]
	return out

static func _boat_progress(work:Dictionary,time:float) -> float:
	var start:=float(work["boat_start"])
	if start<0.0 or time<start or time>=start+BOAT_MINUTES:return -1.0
	return clampf((time-start)/BOAT_MINUTES,0.0,1.0)

# ------------------------------------------------------------------ action --

static func apply(record:Dictionary,actor:String,verb:String,time:float,arg:String="",rain:bool=false) -> Dictionary:
	if verb not in VERBS:return _fail(BAD_VERB)
	if actor.is_empty():return _fail(BAD_ACTOR)
	var work:=record.duplicate(true)
	if not valid(work):return _fail(BAD_RECORD)
	normalize(work)
	var c:=_clock(time)
	var cy:=int(c.year)
	if int(work["year"])>cy:return _fail(FUTURE)
	var result:Dictionary
	if verb=="claim":
		result=_claim(work,actor,arg)
	else:
		var phase:=_phase(int(c.day),int(c.minute))
		if not _active(phase):return _fail(NOT_OPEN)
		if int(work["year"])<cy:_reset_thread(work,cy)
		match verb:
			"prepare":result=_prepare(work,actor,arg,cy)
			"put":result=_put(work,actor,arg)
			"undo":result=_undo(work,arg)
			"finish":result=_finish(work,actor,arg)
			_:result=_watch(work,arg,time,rain)
	if result.get("ok",false):_commit(record,work)
	result.merge(_feedback(work),true)
	return result

static func _prepare(work:Dictionary,actor:String,arg:String,year:int) -> Dictionary:
	if not arg.is_empty():return _fail(BAD_ARG)
	if work["stage"]=="threading":return _fail(ALREADY_PREPARED)
	if int(work["batch"])>=MAX_BATCH:return _fail(BAD_RECORD)
	work["batch"]=int(work["batch"])+1
	work["year"]=year
	work["stage"]="threading"
	work["preparer"]=actor
	work["slots"]=_blank()
	work["owners"]=_blank()
	work["slot_versions"]=[0,0,0,0]
	return {"ok":true,"message":"蚵殼串準備好了，大家一起把殼和繩結穿上去。"}

static func _threading_problem(work:Dictionary) -> String:
	if work["stage"]=="idle":return NEED_PREPARE
	if work["stage"]=="finished":return ALREADY_FINISHED
	return ""

static func _put(work:Dictionary,actor:String,arg:String) -> Dictionary:
	var block:=_threading_problem(work)
	if not block.is_empty():return _fail(block)
	var parts:=arg.split(":")
	if parts.size()!=2 or parts[1]!=str(int(work["batch"])):return _fail(STALE)
	var material:=parts[0]
	if not MATERIALS.has(material):return _fail(BAD_MATERIAL)
	var slots:Array=work["slots"]
	if material in slots:return _fail(HAVE_MATERIAL%_name(material))
	var index:=slots.find("")
	if index<0:return _fail(NOT_FULL%0)
	var version:=int(work["slot_versions"][index])
	if version>=MAX_BATCH:return _fail(BAD_RECORD)
	slots[index]=material
	work["owners"][index]=actor
	work["slot_versions"][index]=version+1
	var pattern:=pattern_for(int(work["batch"]),str(work["stage"]))
	var text:="穿上了%s。"%_name(material)
	if pattern[index]!=material:text+="這一格和圖樣不一樣，可以取下來換。"
	return {"ok":true,"message":text}

static func _undo(work:Dictionary,arg:String) -> Dictionary:
	var block:=_threading_problem(work)
	if not block.is_empty():return _fail(block)
	var parts:=arg.split(":")
	if parts.size()!=3 or parts[0] not in ["0","1","2","3"]:return _fail(BAD_INDEX)
	var index:=int(parts[0])
	var version:=int(work["slot_versions"][index])
	if parts[1]!=str(int(work["batch"])) or parts[2]!=str(version):return _fail(STALE)
	if version>=MAX_BATCH:return _fail(BAD_RECORD)
	var slots:Array=work["slots"]
	if slots[index]=="":return _fail(EMPTY_SLOT)
	var material:String=slots[index]
	slots[index]=""
	work["owners"][index]=""
	work["slot_versions"][index]=version+1
	return {"ok":true,"message":"取下了%s，其他格子照舊。"%_name(material)}

static func _finish(work:Dictionary,actor:String,arg:String) -> Dictionary:
	if arg!=str(int(work["batch"])):return _fail(STALE)
	var block:=_threading_problem(work)
	if not block.is_empty():return _fail(block)
	var empty:=_empty_count(work)
	if empty>0:return _fail(NOT_FULL%empty)
	var pattern:=pattern_for(int(work["batch"]),str(work["stage"]))
	var slots:Array=work["slots"]
	for i in SLOT_COUNT:
		if slots[i]!=pattern[i]:
			return _fail("第 %d 格應該是%s，現在是%s。取下再換一次吧。"%[i+1,_name(pattern[i]),_name(slots[i])])
	work["stage"]="finished"
	var earned:Dictionary=work["earned"]
	earned[work["preparer"]]=true
	earned[actor]=true
	for owner:String in work["owners"]:earned[owner]=true
	return {"ok":true,"message":"蚵殼串完成了！幫過忙的人都可以到工作棚領一個蚵殼吊飾。"}

static func _claim(work:Dictionary,actor:String,arg:String) -> Dictionary:
	if not arg.is_empty():return _fail(BAD_ARG)
	if not work["earned"].has(actor):return _fail(NOT_EARNED)
	if work["claimed"].has(actor):return _fail(ALREADY_CLAIMED)
	work["claimed"][actor]=true
	return {"ok":true,"message":"領到了%s。"%KEEPSAKE_NAME,"reward":true}

static func _watch(work:Dictionary,arg:String,time:float,rain:bool) -> Dictionary:
	if not arg.is_empty():return _fail(BAD_ARG)
	if rain:return _fail(RAINY)
	if _boat_progress(work,time)>=0.0:return _fail(BOAT_BUSY)
	work["boat_start"]=maxf(0.0,time)
	return {"ok":true,"message":"船載著蚵串慢慢回航了，在岸邊看一會兒吧。"}

# ------------------------------------------------------------------ view --

## Carry the workbench the visitor actually clicked, so delayed requests cannot
## edit a new string or remove a replacement another visitor has just placed.
static func request(extra:String,summary:Dictionary)->String:
	var batch:=int(summary.get("batch",0))
	if extra=="finish" or extra.begins_with("put:"):return "%s:%d"%[extra,batch]
	if extra.begins_with("undo:"):
		var index:=int(extra.get_slice(":",1))
		var versions:Array=summary.get("slot_versions",[])
		if index>=0 and index<versions.size():return "%s:%d:%d"%[extra,batch,int(versions[index])]
	return extra

static func view(record:Dictionary,actor:String,time:float,rain:bool=false) -> Dictionary:
	var c:=_clock(time)
	var cy:=int(c.year)
	var phase:=_phase(int(c.day),int(c.minute))
	var work:=record.duplicate(true)
	if not valid(work):work=fresh()
	normalize(work)
	if int(work["year"])>cy:work=fresh()
	if int(work["year"])<cy and work["stage"]!="idle":_reset_thread(work,cy)
	var active:=_active(phase) and not actor.is_empty()
	var stage:String=work["stage"]
	var progress:=_boat_progress(work,WEATHER.safe_time(time))
	var pattern:Array[String]=[]
	pattern.assign(pattern_for(int(work["batch"]),stage))
	var slots:Array[String]=[]
	slots.assign(work["slots"])
	return {
		"phase":phase,"year":cy,"pattern":pattern,"slots":slots,"stage":stage,
		"batch":int(work["batch"]),"slot_versions":work["slot_versions"].duplicate(),
		"can_prepare":active and stage!="threading",
		"can_finish":active and stage=="threading" and _empty_count(work)==0,
		"can_claim":work["earned"].has(actor) and not work["claimed"].has(actor),
		"can_watch":active and not rain and progress<0.0,
		"claimed":work["claimed"].has(actor),
		"rain":rain,"boat_progress":progress,
	}
