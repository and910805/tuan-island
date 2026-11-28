extends RefCounted
## 池上稻浪共餐：純主機規則（無節點、無檔案、無亂數、無時鐘；時間由 World 傳入）。
##
## 年與日：一年 = 56 天（weather.gd），year = 世界日 / 56，day-of-year = 世界日 % 56。
##   秋第 13 天 = 2*14+12 = 40。INVITE_DAY=39（秋 12 日邀請）；EVENT_DAY=40 每天 09:00–21:00；
##   MAKEUP_DAY=41（選擇性補辦）09:00–18:00；開蓋秀 17:30（兩天都有）。
##   calendar(time) -> {"phase","year","minute","host","approach"}
##   phase：upcoming / invite / waiting / open / makeup / closed。open、makeup 可打穀、煮飯。
##   開蓋秀：open 或 makeup 且分鐘 >= 17:30 才能 watch；觀眾不必參與。
## 主人與路線：每年輪替兩位池上在地農友（HOSTS）與各自的田邊路線（APPROACHES），year%2。
## 流程（每次 apply 只做一個動作）：thresh（打穀棚）-> cook（田邊灶；arg free|sweet_potato|egg）
##   -> watch（共餐長桌，開蓋秀）-> claim（領一個稻米籃，終身一次，需 watch 且 cook）。
##   cook 的免費白飯不扣物品；地瓜或蛋任選其一（只收一份，由 World 依 result.consume 扣），
##   三種選擇料理名稱各不相同。thresh/watch/claim 不接受 arg。重複請求回友善失敗、record 不變。
## 記錄 record：{"cards":{token:card},"claimed":{token:true}}，沒有玩家識別以外的個資。
##   card = {"year","approach","host","threshed","dish","attended","clips"}；每年換新卡，
##   claimed 為終身。view 只回該 token 自己的卡。JSON 讀回的整數浮點可接受（valid），
##   apply 一律回傳正規化（int）的新 record，不改傳入的 raw。
## apply(raw,token,time,verb,arg="") -> {"ok","message","record","consume":String,"give":Dictionary}
##   consume："" 或 "sweet_potato"/"egg"（成功時 World 扣 1 個；扣不到就別 commit）。
##   give：claim 成功時 {"item":REWARD,"count":1}，否則 {}。World 要先確認背包容量，才 commit record
##   （否則下次 claim 會因已領而失敗）。失敗時 record 等於正規化後的輸入，ok=false。

const WEATHER=preload("res://scripts/weather.gd")
const VALLEY=preload("res://scripts/chishang_valley.gd")

const KEY:="chishang_rice_feast"
const ACTION:="chishang_rice_feast"
const VIEW_KEY:="own_chishang_rice_feast"
const TITLE:="池上稻浪共餐"
const REWARD:="chishang_rice_basket"
const REWARD_NAME:="池上稻米籃"
const REGION:="chishang"
const REACH:=VALLEY.REACH

const VERBS:=["thresh","cook","watch","claim"]
const SITES_BY_VERB:={"thresh":"thresh","cook":"kitchen","watch":"table","claim":"table"}
const COOK_ARGS:=["free","sweet_potato","egg"]
const EXTRAS:=["sweet_potato","egg"]
const DISHES:={"rice":"池上柴燒白飯","sweet_potato_rice":"地瓜稻香飯","egg_rice":"蛋香稻浪飯"}
const DISH_BY_ARG:={"free":"rice","sweet_potato":"sweet_potato_rice","egg":"egg_rice"}

const INVITE_DAY:=39
const EVENT_DAY:=40
const MAKEUP_DAY:=41
const OPEN_MINUTE:=540
const CLOSE_MINUTE:=1260
const MAKEUP_CLOSE_MINUTE:=1080
const SHOW_MINUTE:=1050
const MAX_YEAR:=100000
const MAX_CLIPS:=2
const MAX_PLAYERS:=4096
const MAX_HISTORY:=16

## 兩位在地農友輪流當主人；approach 是各自在池上縱谷內的田邊路線。
const HOSTS:=[
	{"id":"granary_uncle","name":"穀倉伯","approach":"irrigation_path"},
	{"id":"paddy_aunt","name":"田埂嬸","approach":"paddy_ridge"},
]
const APPROACHES:={"irrigation_path":"沿大圳小徑","paddy_ridge":"走田埂稻浪"}

const CARD_KEYS:=["approach","attended","clips","dish","host","threshed","year"]
const RECORD_KEYS:=["cards","claimed"]

const BAD_VERB:="請重新操作池上稻浪共餐。"
const BAD_TOKEN:="請重新加入世界再參加池上稻浪共餐。"
const BAD_RECORD:="池上稻浪共餐的紀錄有問題，請重新載入。"
const FUTURE:="池上稻浪共餐的紀錄比現在還新，請重新載入。"
const BAD_ARG:="這個動作不需要多餘的選項。"
const BAD_COOK_ARG:="請選免費白飯，或加一份地瓜、一顆蛋。"
const NOT_OPEN:="池上稻浪共餐在秋 12 日邀請，秋 13 日 9:00–21:00 共餐，秋 14 日 9:00–18:00 可補辦。"
const NO_SHOW:="17:30 開蓋秀才開始，到時再來長桌邊。"
const NEED_THRESH:="先到打穀棚把稻穀打好，再到田邊灶煮飯。"
const ALREADY_THRESHED:="今年的稻穀已經打好了，去田邊灶煮飯吧。"
const ALREADY_COOKED:="今年的共餐飯已經煮好了。"
const ALREADY_WATCHED:="今年的開蓋秀你已經看過了。"
const NOT_QUALIFIED:="要親手煮飯並看完開蓋秀，才能領稻米籃。"
const ALREADY_CLAIMED:="你已經領過稻米籃了。"

# ------------------------------------------------------------------ calendar --

static func _clock(time:Variant) -> Dictionary:
	var t:=WEATHER.safe_time(time)
	var day:=int(WEATHER.day_index(t))
	var year_days:=WEATHER.DAYS_PER_SEASON*WEATHER.SEASONS.size()
	return {"year":floori(float(day)/float(year_days)),"day":day%year_days,"minute":int(fmod(t,WEATHER.DAY_SECONDS))}

static func _phase(day:int,minute:int) -> String:
	if day<INVITE_DAY:return "upcoming"
	if day==INVITE_DAY:return "invite"
	if day==EVENT_DAY:
		if minute<OPEN_MINUTE:return "waiting"
		return "open" if minute<CLOSE_MINUTE else "closed"
	if day==MAKEUP_DAY and minute>=OPEN_MINUTE and minute<MAKEUP_CLOSE_MINUTE:return "makeup"
	return "closed"

static func host_for_year(year:int) -> Dictionary:
	return (HOSTS[posmod(year,HOSTS.size())] as Dictionary).duplicate()

static func calendar(time:Variant) -> Dictionary:
	var c:=_clock(time)
	var host:=host_for_year(int(c.year))
	return {"phase":_phase(int(c.day),int(c.minute)),"year":int(c.year),"minute":int(c.minute),
		"host":host["id"],"approach":host["approach"]}

static func _active(phase:String) -> bool:
	return phase=="open" or phase=="makeup"

## 主人走位（純時間函式，所有玩家同一結果）。站點：打穀棚 (36,25)、田邊灶 (46,31)、長桌 (52,30)。
## 開放即在打穀棚；14:00 抵達田邊灶、17:30 抵達長桌（抵達時刻固定，出發 = 抵達 - 步數*STEP_MINUTES）。
## 每格 1.5 分鐘、只走上下左右；兩位主人各走不同的安全路線
##   穀倉伯：大圳北橋＋東岸小徑，再沿北側大路到長桌；田埂嬸：中橋＋灶南田埂，再沿北邊稻田田埂從東側繞到長桌。
##   出發：穀倉伯 13:33（18 格）、17:13.5（11 格）；田埂嬸 13:30（20 格）、16:58.5（21 格）。
## host_pose(time,reduced) -> {} 未開放；否則 {"position":Vector2 格中心小數座標,"facing":Vector2i,"walking":bool}。
##   reduced=true：走路途中仍停在上一站（walking=false），抵達時刻起與一般模式完全相同。
const STEP_MINUTES:=1.5
const KITCHEN_ARRIVAL:=840
const LEG_ARRIVALS:=[KITCHEN_ARRIVAL,SHOW_MINUTE]
const HOST_IDLE_FACING:=Vector2i.RIGHT
## 每位主人兩段路（打穀棚→田邊灶、田邊灶→長桌），以轉角格列出，相鄰轉角同列或同行。
const HOST_ROUTES:={
	"granary_uncle":[
		[Vector2i(36,25),Vector2i(39,25),Vector2i(39,24),Vector2i(42,24),Vector2i(42,31),Vector2i(46,31)],
		[Vector2i(46,31),Vector2i(46,28),Vector2i(52,28),Vector2i(52,30)],
	],
	"paddy_aunt":[
		[Vector2i(36,25),Vector2i(36,29),Vector2i(43,29),Vector2i(43,33),Vector2i(46,33),Vector2i(46,31)],
		[Vector2i(46,31),Vector2i(47,31),Vector2i(47,25),Vector2i(54,25),Vector2i(54,30),Vector2i(52,30)],
	],
}
## 畫面上沒有碰撞但不能穿過的佈景（草垛、米袋、水車、灶旁小屋圖），測試用來確認路線避開。
const HOST_ROUTE_DECOR:=[Rect2i(33,26,1,1),Rect2i(39,26,1,1),Rect2i(39,16,1,1),Rect2i(39,40,1,1),Rect2i(47,32,5,4)]
static var _host_schedules:Dictionary={}

static func host_stations() -> Array[Vector2i]:
	return [VALLEY.SITES.thresh+Vector2i(-1,1),VALLEY.SITES.kitchen+Vector2i(1,-1),VALLEY.SITES.table+Vector2i(-1,1)]

static func _expand(corners:Array) -> Array[Vector2i]:
	var cells:Array[Vector2i]=[corners[0]]
	for i in range(1,corners.size()):
		var target:Vector2i=corners[i]
		while cells[-1]!=target:
			cells.append(cells[-1]+Vector2i(signi(target.x-cells[-1].x),signi(target.y-cells[-1].y)))
	return cells

## [{"cells":Array[Vector2i],"depart":float,"arrive":int}]，分鐘皆為當日分鐘。
static func host_schedule(year:int) -> Array:
	return _host_schedule(year).duplicate(true)

static func _host_schedule(year:int) -> Array:
	var host_id:String=HOSTS[posmod(year,HOSTS.size())].id
	if _host_schedules.has(host_id):return _host_schedules[host_id]
	var out:=[]
	var legs:Array=HOST_ROUTES[host_id]
	for i in legs.size():
		var cells:=_expand(legs[i])
		var arrive:int=LEG_ARRIVALS[i]
		out.append({"cells":cells,"depart":float(arrive)-float(cells.size()-1)*STEP_MINUTES,"arrive":arrive})
	_host_schedules[host_id]=out
	return out

static func _pose(position:Vector2,facing:Vector2i,walking:bool) -> Dictionary:
	return {"position":position,"facing":facing,"walking":walking}

static func host_pose(time:Variant,reduced_motion:=false) -> Dictionary:
	var t:=WEATHER.safe_time(time)
	var event:=calendar(t)
	if not _active(event.phase):return {}
	var minute:=fmod(t,WEATHER.DAY_SECONDS)
	var at:Vector2i=host_stations()[0]
	var facing:=HOST_IDLE_FACING
	for leg:Dictionary in _host_schedule(int(event.year)):
		var cells:Array[Vector2i]=leg.cells
		if minute>=float(leg.arrive):
			at=cells[-1]
			facing=cells[-1]-cells[-2]
			continue
		if reduced_motion or minute<=float(leg.depart):break
		var traveled:=(minute-float(leg.depart))/STEP_MINUTES
		var index:=mini(floori(traveled),cells.size()-2)
		var from:=cells[index]
		var to:=cells[index+1]
		return _pose((Vector2(from)+Vector2(0.5,0.5)).lerp(Vector2(to)+Vector2(0.5,0.5),traveled-float(index)),to-from,true)
	return _pose(Vector2(at)+Vector2(0.5,0.5),facing,false)

static func host_cell(time:Variant) -> Vector2i:
	var pose:=host_pose(time)
	if pose.is_empty():return Vector2i(-1,-1)
	return Vector2i((pose.position as Vector2).floor())

# ------------------------------------------------------------------ record --

static func fresh() -> Dictionary:
	return {"cards":{},"claimed":{},"history":{}}

static func _blank_card(year:int) -> Dictionary:
	var host:=host_for_year(year)
	return {"year":year,"approach":host["approach"],"host":host["id"],"threshed":false,"dish":"","attended":false,"clips":0}

static func _whole(v:Variant,lo:float,hi:float) -> bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v)>=lo and float(v)<=hi and floorf(float(v))==float(v)

static func _card_valid(card:Variant) -> bool:
	if not card is Dictionary or card.size()!=CARD_KEYS.size():return false
	for k:String in CARD_KEYS:
		if not card.has(k):return false
	if not _whole(card["year"],0,MAX_YEAR) or not _whole(card["clips"],0,MAX_CLIPS):return false
	var host:=host_for_year(int(card["year"]))
	if card["host"]!=host["id"] or card["approach"]!=host["approach"]:return false
	if not card["threshed"] is bool or not card["attended"] is bool or not card["dish"] is String:return false
	if card["dish"]!="" and (not DISHES.has(card["dish"]) or not card["threshed"]):return false
	return int(card["clips"])==_clips_for(card)

static func _clips_for(card:Dictionary) -> int:
	if not card["attended"]:return 0
	return 2 if card["dish"]!="" else 1

## Exact-shape check（JSON 讀回的整數浮點可接受）。
static func valid(raw:Variant) -> bool:
	if not raw is Dictionary or raw.size()!=RECORD_KEYS.size()+int(raw.has("history")):return false
	for k:String in RECORD_KEYS:
		if not raw.has(k):return false
	var cards:Variant=raw["cards"]
	var claimed:Variant=raw["claimed"]
	if not cards is Dictionary or not claimed is Dictionary:return false
	if cards.size()>MAX_PLAYERS or claimed.size()>MAX_PLAYERS:return false
	for t in cards:
		if not t is String or (t as String).is_empty() or not _card_valid(cards[t]):return false
	for t in claimed:
		if not t is String or (t as String).is_empty() or claimed[t]!=true:return false
	var history:Variant=raw.get("history",{})
	if not history is Dictionary or history.size()>MAX_PLAYERS:return false
	for token in history:
		if not cards.has(token) or not history[token] is Array or history[token].size()>MAX_HISTORY:return false
		var ceiling:=int(cards[token].year)
		for card in history[token]:
			if not _card_valid(card) or not card.attended or int(card.year)>=ceiling:return false
			ceiling=int(card.year)
	return true

## 轉成 int 欄位的新 record（valid 之後呼叫）。
static func normalize(raw:Dictionary) -> Dictionary:
	var out:=fresh()
	for t:String in raw["cards"]:
		var c:Dictionary=(raw["cards"][t] as Dictionary).duplicate(true)
		c["year"]=int(c["year"])
		c["clips"]=int(c["clips"])
		out["cards"][t]=c
	for t:String in raw["claimed"]:out["claimed"][t]=true
	out.history=raw.get("history",{}).duplicate(true)
	return out

## 存檔時鐘檢查：任何卡的年度都不能比存檔時間新。
static func within_clock(raw:Dictionary,time:Variant) -> bool:
	var cy:=int(_clock(time).year)
	for t in raw["cards"]:
		if int(raw["cards"][t]["year"])>cy:return false
	return true

# ------------------------------------------------------------------ action --

static func _fail(message:String,record:Dictionary) -> Dictionary:
	return {"ok":false,"message":message,"record":record,"consume":"","give":{}}

static func _card_now(work:Dictionary,token:String,year:int) -> Dictionary:
	var card:Variant=work["cards"].get(token)
	if card is Dictionary and int(card["year"])==year:return card
	return _blank_card(year)

static func apply(raw:Variant,token:String,time:Variant,verb:String,arg:String="") -> Dictionary:
	if not valid(raw):return _fail(BAD_RECORD,fresh() if not raw is Dictionary else (raw as Dictionary).duplicate(true))
	var work:=normalize(raw)
	var snapshot:=work.duplicate(true)
	if verb not in VERBS:return _fail(BAD_VERB,snapshot)
	if token.is_empty():return _fail(BAD_TOKEN,snapshot)
	if not work.cards.has(token) and work.cards.size()>=MAX_PLAYERS:return _fail(BAD_RECORD,snapshot)
	var c:=_clock(time)
	var cy:=int(c.year)
	if not within_clock(work,time):return _fail(FUTURE,snapshot)
	if verb=="claim":
		var claim_res:=_claim(work,token,arg)
		return _done(claim_res,work,snapshot)
	var phase:=_phase(int(c.day),int(c.minute))
	if not _active(phase):return _fail(NOT_OPEN,snapshot)
	var card:=_card_now(work,token,cy)
	var res:Dictionary
	match verb:
		"thresh":res=_thresh(card,arg)
		"cook":res=_cook(card,arg)
		_:res=_watch(card,arg,int(c.minute))
	if res.get("ok",false):
		card["clips"]=_clips_for(card)
		var previous:Dictionary=work.cards.get(token,{})
		if previous.get("attended",false) and int(previous.year)<cy:
			var history:Array=work.history.get(token,[])
			history.push_front(previous)
			work.history[token]=history.slice(0,MAX_HISTORY)
		work["cards"][token]=card
	return _done(res,work,snapshot)

static func _done(res:Dictionary,work:Dictionary,snapshot:Dictionary) -> Dictionary:
	if not res.get("ok",false):return _fail(str(res["message"]),snapshot)
	return {"ok":true,"message":res["message"],"record":work,"consume":str(res.get("consume","")),"give":res.get("give",{})}

static func _ok(message:String,consume:String="",give:Dictionary={}) -> Dictionary:
	return {"ok":true,"message":message,"consume":consume,"give":give}

static func _thresh(card:Dictionary,arg:String) -> Dictionary:
	if not arg.is_empty():return {"ok":false,"message":BAD_ARG}
	if card["threshed"]:return {"ok":false,"message":ALREADY_THRESHED}
	card["threshed"]=true
	return _ok("在打穀棚把新稻打好了，接著去田邊灶煮一鍋飯。")

static func _cook(card:Dictionary,arg:String) -> Dictionary:
	if arg not in COOK_ARGS:return {"ok":false,"message":BAD_COOK_ARG}
	if not card["threshed"]:return {"ok":false,"message":NEED_THRESH}
	if card["dish"]!="":return {"ok":false,"message":ALREADY_COOKED}
	var dish:String=DISH_BY_ARG[arg]
	card["dish"]=dish
	return _ok("煮好了%s，等開蓋秀一起看。"%DISHES[dish],"" if arg=="free" else arg)

static func _watch(card:Dictionary,arg:String,minute:int) -> Dictionary:
	if not arg.is_empty():return {"ok":false,"message":BAD_ARG}
	if minute<SHOW_MINUTE:return {"ok":false,"message":NO_SHOW}
	if card["attended"]:return {"ok":false,"message":ALREADY_WATCHED}
	card["attended"]=true
	return _ok("看了開蓋秀，白煙一散，飯香跟著稻浪飄出來。")

static func _claim(work:Dictionary,token:String,arg:String) -> Dictionary:
	if not arg.is_empty():return {"ok":false,"message":BAD_ARG}
	if work["claimed"].has(token):return {"ok":false,"message":ALREADY_CLAIMED}
	if not _qualified(work,token):return {"ok":false,"message":NOT_QUALIFIED}
	work["claimed"][token]=true
	return _ok("領到了%s。"%REWARD_NAME,"",{"item":REWARD,"count":1})

static func _qualified(record:Dictionary,token:String)->bool:
	for card:Dictionary in _history(record,token):
		if not str(card.get("dish","")).is_empty():return true
	return false

static func _history(record:Dictionary,token:String)->Array:
	var history:Array=record.get("history",{}).get(token,[]).duplicate(true)
	var latest:Dictionary=record.get("cards",{}).get(token,{})
	if latest.get("attended",false):history.push_front(latest.duplicate(true))
	return history

# ------------------------------------------------------------------ view --

## 只回該 token 自己的資料，不含任何其他玩家身分。
static func view(raw:Variant,token:String,time:Variant) -> Dictionary:
	var c:=_clock(time)
	var cy:=int(c.year)
	var phase:=_phase(int(c.day),int(c.minute))
	var work:=fresh()
	if raw is Dictionary and raw.get("cards") is Dictionary and raw.get("claimed") is Dictionary:
		if raw.cards.has(token):work.cards[token]=raw.cards[token]
		if raw.claimed.has(token):work.claimed[token]=raw.claimed[token]
		var history:Variant=raw.get("history",{})
		if history is Dictionary and history.has(token):work.history[token]=history[token]
		if not valid(work) or not within_clock(work,time):work=fresh()
	var live:=_active(phase) and not token.is_empty()
	var card:Dictionary=_card_now(work,token,cy)
	var host:=host_for_year(cy)
	var qualified:=_qualified(work,token)
	var claimed:bool=not token.is_empty() and work["claimed"].has(token)
	return {
		"phase":phase,"year":cy,"minute":int(c.minute),
		"host":host["id"],"host_name":host["name"],"approach":host["approach"],"approach_name":APPROACHES[host["approach"]],
		"threshed":card["threshed"],"dish":card["dish"],"dish_name":DISHES.get(card["dish"],""),
		"attended":card["attended"],"clips":card["clips"],
		"history":_history(work,token),
		"show_minute":SHOW_MINUTE,"show_open":live and int(c.minute)>=SHOW_MINUTE,
		"can_thresh":live and not card["threshed"],
		"can_cook":live and card["threshed"] and card["dish"]=="",
		"can_watch":live and int(c.minute)>=SHOW_MINUTE and not card["attended"],
		"can_claim":qualified and not claimed,
		"claimed":claimed,
	}
