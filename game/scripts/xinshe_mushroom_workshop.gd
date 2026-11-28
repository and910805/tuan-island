extends RefCounted
## 新社香菇工坊：第一次完成香氣籃私人年度繳交之後的永久流程（World 整合由外部負責）。
## 純函式：不讀檔、不看現實時鐘、不碰 World；時間一律由呼叫端傳入 now（遊戲秒，
## 1 秒＝1 遊戲分鐘，一天 WEATHER.DAY_SECONDS＝1440）。
##
## 流程：shed accept → bed harvest（每遊戲日一次，+2 FRESH）→ rack start（-2 FRESH，
## ETA＝now+45 分）→ rack collect（ETA 到了，+1 DRIED，不會重複）→ shed learn
## （第一批收成後；永久學會食譜，不消耗 DRIED）。
##
## 每位玩家的原始紀錄 raw（空字典＝尚未開始）：
##   {"accepted":bool,"learned":bool,"harvest_day":int,"brewing":bool,"eta":float,"collected":int}
## apply() 永遠不改動傳入的 raw / bag；失敗時 state 回傳 raw 的原樣複本、delta 為 {}，
## 只有成功才回傳新的 state。

const KEY:="xinshe_mushroom_workshop"
const ACTION:="xinshe_mushroom_workshop"
const VIEW_KEY:="own_xinshe_mushroom_workshop"
const FRESH:="xinshe_fresh_shiitake"
const DRIED:="xinshe_dried_shiitake"
const DISH:="xinshe_braised_shiitake"

const SITES:={"shed":Vector2i(35,23),"bed":Vector2i(31,20),"rack":Vector2i(38,24)}
const LABELS:={"shed":"香菇寮","bed":"香菇段木床","rack":"曬菇架"}
const VERB_SITE:={"accept":"shed","harvest":"bed","start":"rack","collect":"rack","learn":"shed"}

const HARVEST_YIELD:=2
const START_COST:=2
const DRY_MINUTES:=45.0
const DAY_SECONDS:=1440.0
const MAX_ITEM:=1000000000
const MAX_TIME:=1.0e12
const RECORD_KEYS:=["accepted","brewing","collected","eta","harvest_day","learned"]

const BAD_INPUT:="請重新操作香菇工坊。"
const LOCKED:="先在新社花市送出一份風土籃，菇農就有空帶你去看段木床。"
const BAD_VERB:="香菇工坊沒有這個動作。"
const NOT_ACCEPTED:="先到香菇寮接下香菇工坊。"
const ALREADY_ACCEPTED:="你已經接下香菇工坊了。"
const ACCEPT_OK:="香菇寮的人把段木床和曬菇架交給你照看。"
const HARVESTED_TODAY:="今天的香菇已經採過了，明天再來。"
const HARVEST_FULL:="背包裡的鮮香菇已經放不下了。"
const HARVEST_OK:="從段木上採下 2 朵鮮香菇。"
const BREWING:="曬菇架上已經有一批在烘了。"
const NO_FRESH:="烘一批要鮮香菇 2 朵，你的背包裡有 %d 朵。"
const START_OK:="2 朵鮮香菇排上曬菇架，約 45 分鐘後可以收。"
const NOT_BREWING:="曬菇架上沒有在烘的香菇。"
const NOT_READY:="還要約 %d 分鐘才烘好。"
const DRIED_FULL:="背包裡的乾香菇已經放不下了。"
const COLLECT_OK:="收下 1 份乾香菇。"
const NO_BATCH:="先烘好並收下第一批乾香菇，才能學這道菜。"
const ALREADY_LEARNED:="你已經學會這道菜了。"
const LEARN_OK:="香菇寮的人教你做甘燒乾香菇；乾香菇還留在背包裡。"

# ------------------------------------------------------------------ helpers --

static func fresh() -> Dictionary:
	return {"accepted":false,"learned":false,"harvest_day":0,"brewing":false,"eta":0.0,"collected":0}

static func _number(v:Variant) -> bool:
	return (v is int or v is float) and is_finite(float(v))

static func _whole(v:Variant,lo:float,hi:float) -> bool:
	return _number(v) and floorf(float(v))==float(v) and float(v)>=lo and float(v)<=hi

static func _now_ok(now:Variant) -> bool:
	return _number(now) and float(now)>=0.0 and float(now)<=MAX_TIME

static func _today(now:float) -> int:
	return int(floorf(now/DAY_SECONDS))+1

## Normalised copy of raw, or {} when invalid. now<0 skips the time-dependent checks.
static func _normal(raw:Variant,now:float) -> Dictionary:
	if not raw is Dictionary:return {}
	if raw.is_empty():return fresh()
	if raw.size()!=RECORD_KEYS.size():return {}
	for k:String in RECORD_KEYS:
		if not raw.has(k):return {}
	if not raw.accepted is bool or not raw.learned is bool or not raw.brewing is bool:return {}
	if not _whole(raw.harvest_day,0,MAX_TIME) or not _whole(raw.collected,0,MAX_ITEM):return {}
	if not _number(raw.eta) or float(raw.eta)<0.0 or float(raw.eta)>MAX_TIME+DRY_MINUTES:return {}
	var out:={"accepted":raw.accepted,"learned":raw.learned,"harvest_day":int(raw.harvest_day),
		"brewing":raw.brewing,"eta":float(raw.eta),"collected":int(raw.collected)}
	if not out.accepted:
		if out.learned or out.brewing or out.harvest_day!=0 or out.collected!=0 or out.eta!=0.0:return {}
	if out.learned and out.collected<1:return {}
	if out.brewing:
		if out.eta<DRY_MINUTES:return {}
	elif out.eta!=0.0:return {}
	if now>=0.0:
		if out.harvest_day>_today(now):return {}
		if out.brewing and out.eta>now+DRY_MINUTES:return {}
	return out

static func _bag_ok(bag:Variant) -> bool:
	if not bag is Dictionary:return false
	for id:Variant in bag:
		if not id is String or not _whole(bag[id],0,MAX_ITEM):return false
	return true

static func _have(bag:Dictionary,id:String) -> int:
	return int(bag.get(id,0))

## Save-schema check for one player's record.
static func valid(raw:Variant,now:float) -> bool:
	return _now_ok(now) and not _normal(raw,now).is_empty()

static func learned(raw:Variant) -> bool:
	var s:=_normal(raw,-1.0)
	return not s.is_empty() and s.learned

static func _fail(raw:Variant,message:String) -> Dictionary:
	return {"ok":false,"message":message,"state":raw.duplicate(true) if raw is Dictionary else {},"delta":{}}

static func _remaining(s:Dictionary,now:float) -> int:
	if not s.brewing:return 0
	return maxi(0,int(ceilf(float(s.eta)-now)))

# ------------------------------------------------------------------ rules --

## Single source of truth for view() and apply(); changes nothing.
static func _check(raw:Variant,unlocked:Variant,bag:Variant,verb:Variant,now:Variant) -> Dictionary:
	if not _now_ok(now) or not _bag_ok(bag):return _fail(raw,BAD_INPUT)
	var t:=float(now)
	var s:=_normal(raw,t)
	if s.is_empty():return _fail(raw,BAD_INPUT)
	if not verb is String or not VERB_SITE.has(verb):return _fail(raw,BAD_VERB)
	if unlocked!=true:return _fail(raw,LOCKED)
	var next:=s.duplicate(true)
	var delta:={}
	var message:=""
	match verb:
		"accept":
			if s.accepted:return _fail(raw,ALREADY_ACCEPTED)
			next.accepted=true
			message=ACCEPT_OK
		"harvest":
			if not s.accepted:return _fail(raw,NOT_ACCEPTED)
			if s.harvest_day==_today(t):return _fail(raw,HARVESTED_TODAY)
			if _have(bag,FRESH)+HARVEST_YIELD>MAX_ITEM:return _fail(raw,HARVEST_FULL)
			next.harvest_day=_today(t)
			delta[FRESH]=HARVEST_YIELD
			message=HARVEST_OK
		"start":
			if not s.accepted:return _fail(raw,NOT_ACCEPTED)
			if s.brewing:return _fail(raw,BREWING)
			if _have(bag,FRESH)<START_COST:return _fail(raw,NO_FRESH%_have(bag,FRESH))
			next.brewing=true
			next.eta=t+DRY_MINUTES
			delta[FRESH]=-START_COST
			message=START_OK
		"collect":
			if not s.accepted:return _fail(raw,NOT_ACCEPTED)
			if not s.brewing:return _fail(raw,NOT_BREWING)
			if t<float(s.eta):return _fail(raw,NOT_READY%_remaining(s,t))
			if _have(bag,DRIED)+1>MAX_ITEM or s.collected>=MAX_ITEM:return _fail(raw,DRIED_FULL)
			next.brewing=false
			next.eta=0.0
			next.collected=int(s.collected)+1
			delta[DRIED]=1
			message=COLLECT_OK
		"learn":
			if not s.accepted:return _fail(raw,NOT_ACCEPTED)
			if s.learned:return _fail(raw,ALREADY_LEARNED)
			if s.collected<1:return _fail(raw,NO_BATCH)
			next.learned=true
			message=LEARN_OK
	return {"ok":true,"message":message,"state":next,"delta":delta}

static func apply(raw:Dictionary,unlocked:bool,bag:Dictionary,verb:String,now:float) -> Dictionary:
	return _check(raw,unlocked,bag,verb,now)

static func view(raw:Dictionary,unlocked:bool,bag:Dictionary,now:float) -> Dictionary:
	var out:={"accepted":false,"unlocked":unlocked,"learned":false,"can_harvest":false,"can_start":false,
		"can_collect":false,"can_learn":false,"minutes_remaining":0,"fresh_count":0,"dried_count":0}
	if not _now_ok(now) or not _bag_ok(bag):return out
	var s:=_normal(raw,now)
	if s.is_empty():return out
	out.accepted=s.accepted
	out.learned=s.learned
	out.minutes_remaining=_remaining(s,now)
	out.fresh_count=_have(bag,FRESH)
	out.dried_count=_have(bag,DRIED)
	out.can_harvest=bool(_check(raw,unlocked,bag,"harvest",now).ok)
	out.can_start=bool(_check(raw,unlocked,bag,"start",now).ok)
	out.can_collect=bool(_check(raw,unlocked,bag,"collect",now).ok)
	out.can_learn=bool(_check(raw,unlocked,bag,"learn",now).ok)
	return out
