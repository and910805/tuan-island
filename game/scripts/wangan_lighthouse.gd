extends RefCounted
## 原創「望安燈塔守夜」（第 19 章，夏 13 日夜）：純主機規則（無節點、無檔案、無亂數、無時鐘；時間由 World 傳入）。
##
## ── 曆法 ───────────────────────────────────────────────────────────────
##   一年 = 56 天，year = 世界日 / 56（0 起算），day-of-year = 世界日 % 56；夏 13 日 = 26。
##   INVITE_DAY=25 全天，以及 26 日 18:00 前：phase "invite"；OPEN_FIRST..OPEN_LAST=26 的 18:00–23:00：
##   "open"（正場）；26 日 23:00 後：closed；REPLAY_FIRST..REPLAY_LAST=27 的 08:00–17:00：
##   "replay"（白天補辦，個人進度）；其餘 closed；25 日之前 upcoming。時間單位為遊戲內分鐘（1 天 = 1440）。
##   calendar(now) -> {"phase","year","minute"}。
##
## ── 流程 ───────────────────────────────────────────────────────────────
##   三個信號點編號 0–2，inspect 帶編號字串，順序不限。
##   正場：所有人共用同一組已檢查信號；contributors 記不重複的參與者（檢查新點或點燈出航者），可分工。
##     三點都檢查後，在渡口任何人都能 launch（只出航一次），以出航時間戳計 BOAT_MINUTES 分鐘，進度 0..1。
##     船靠岸後，貢獻者在渡口 remember 取得當年個人故事卡（每人每年一張，終身紀錄）；旁觀者只能看整場，沒有動作；
##     不給任何物品。收場前一刻點燈出航的船，同一夜（午夜前）仍可靠岸並 remember。
##   補辦（replay）：每人自己的三點與私人收尾，不需出航；正場只做一半的人仍可補辦全部三點。
##   公共燈光與船只在正場，或「同夜加演」（正場出航、收場後到午夜為止）出現。
##
## ── 紀錄（JSON 安全；{} 為舊紀錄/空紀錄，一樣有效）──────────────────────
##   {"year":int,"checks":[bool x3],"contributors":{actor:true},"launch":float(-1 = 尚未出航),
##    "replay":{actor:{"checks":[bool x3],"done":bool}},"cards":{actor:[year,...]}}
##   跨年時清掉 checks / contributors / launch / replay，保留 cards。
## ── apply(raw, actor, verb, arg, now) -> {"ok","message","state"} ───────
##   純函式：不改傳入的 raw；state 是新紀錄（失敗時為 raw 的複本）。verb：inspect / launch / remember。
## ── shared_view(raw, now) -> 不含任何身分 ───────────────────────────────
##   phase, year, minute, light, checked[3], launched, launch_start, boat_progress, boat_arrived
##   （light 為 false 時其餘公共欄位為空值）。
## ── view(raw, actor, now)（VIEW_KEY）= shared_view 加上本人欄位 ───────────
##   mode("public"/"replay"/"none"), points[3], contributed, remembered, cards[{year,title,text}],
##   can_inspect, can_launch, can_remember, can_watch。

const WEATHER=preload("res://scripts/weather.gd")

const KEY:="wangan_lighthouse"
const ACTION:="wangan_lighthouse"
const VIEW_KEY:="own_wangan_lighthouse"

const YEAR_DAYS:=56
const INVITE_DAY:=25
const OPEN_FIRST:=26
const OPEN_LAST:=26
const REPLAY_FIRST:=27
const REPLAY_LAST:=27
const OPEN_MINUTE:=1080
const CLOSE_MINUTE:=1380
const REPLAY_OPEN:=480
const REPLAY_CLOSE:=1020
const BOAT_MINUTES:=8
const DAY_MINUTES:=1440

const POINTS:=3
const VERBS:=["inspect","launch","remember"]
const POINT_NAMES:=["沙灣舊燈","棧道潮燈","岬角引航燈"]
const STORIES:=[
	{"title":"第一盞燈","text":"守夜人把三處信號一一擦亮，小船沿著光緩緩靠岸，島上的人都在渡口等著。"},
	{"title":"風裡的燈語","text":"海風把燈光吹成長長短短的訊號，船上的人看懂了，便放慢槳向渡口靠近。"},
	{"title":"夜裡回家的路","text":"燈塔亮到最後一刻，晚歸的小船終於靠岸，守夜人在簿子上記下這一夜。"},
]

const MAX_YEAR:=100000
const MAX_TIME:=1.0e12
const MAX_ACTOR_LEN:=128
const MAX_PLAYERS:=4096
const MAX_CARDS:=4096
const RECORD_KEYS:=["cards","checks","contributors","launch","replay","year"]
const REPLAY_KEYS:=["checks","done"]

const BAD_VERB:="請重新操作燈塔守夜。"
const BAD_ACTOR:="請重新加入世界再參加燈塔守夜。"
const BAD_RECORD:="燈塔守夜的紀錄有問題，請重新載入。"
const FUTURE:="燈塔守夜的年度比現在還新，請重新載入。"
const NOT_OPEN:="燈塔守夜在夏 13 日 18:00–23:00 點燈，夏 14 日白天 8:00–17:00 補辦。"
const BAD_ARG:="這個動作不需要多餘的選項。"
const BAD_POINT:="請選 0 到 2 其中一個信號點。"
const NEED_CHECKS:="三盞燈都檢查過，才能發出返航信號。"
const ALREADY_LAUNCHED:="返航信號已經發出。到棧橋等船靠岸吧。"
const NOT_LAUNCHED:="小船還沒出航。"
const BOAT_BUSY:="小船還在海上，等牠靠岸再記下這一夜。"
const WATCH_ONLY:="你沒有幫忙點燈，這一夜就安心看燈塔吧。"
const NEED_OWN:="你自己的三個信號點還沒檢查完。"
const ALREADY_REMEMBERED:="今年的守夜故事已經記下了。"
const REPLAY_NO_LAUNCH:="白天補辦不需要出航，檢查完三個信號點就能收尾。"

# ------------------------------------------------------------------ calendar --

static func _clock(now:Variant) -> Dictionary:
	var t:float=WEATHER.safe_time(now)
	var day:int=int(WEATHER.day_index(t))
	return {"t":t,"year":floori(float(day)/float(YEAR_DAYS)),"day":day%YEAR_DAYS,"minute":int(fmod(t,float(DAY_MINUTES)))}

static func _phase(day:int,minute:int) -> String:
	if day<INVITE_DAY:return "upcoming"
	if day==INVITE_DAY:return "invite"
	if day>=OPEN_FIRST and day<=OPEN_LAST:
		if minute<OPEN_MINUTE:return "invite"
		return "open" if minute<CLOSE_MINUTE else "closed"
	if day>=REPLAY_FIRST and day<=REPLAY_LAST and minute>=REPLAY_OPEN and minute<REPLAY_CLOSE:return "replay"
	return "closed"

static func calendar(now:Variant) -> Dictionary:
	var c:=_clock(now)
	return {"phase":_phase(int(c.day),int(c.minute)),"year":int(c.year),"minute":int(c.minute)}

# ------------------------------------------------------------------ record --

static func fresh() -> Dictionary:
	return {}

static func _blank_checks() -> Array:
	return [false,false,false]

static func _blank_record(year:int) -> Dictionary:
	return {"year":year,"checks":_blank_checks(),"contributors":{},"launch":-1.0,"replay":{},"cards":{}}

static func _whole(v:Variant,lo:float,hi:float) -> bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v)>=lo and float(v)<=hi and floorf(float(v))==float(v)

static func _actor_ok(v:Variant) -> bool:
	if not v is String:return false
	var s:String=v
	if s.is_empty() or s.length()>MAX_ACTOR_LEN or s!=s.strip_edges():return false
	for i in s.length():
		var ch:int=s.unicode_at(i)
		if ch<32 or ch==127:return false
	return true

static func _flags(v:Variant) -> bool:
	if not v is Array or (v as Array).size()!=POINTS:return false
	for b in v:
		if not b is bool:return false
	return true

static func _all(checks:Array) -> bool:
	for b in checks:
		if not bool(b):return false
	return true

static func _card_years(v:Variant,year:int) -> bool:
	if not v is Array or (v as Array).is_empty() or (v as Array).size()>MAX_CARDS:return false
	var last:int=-1
	for y in v:
		if not _whole(y,0,float(year)) or int(y)<=last:return false
		last=int(y)
	return true

static func _has_card(work:Dictionary,actor:String,year:int) -> bool:
	var cards:Dictionary=work["cards"]
	if not cards.has(actor):return false
	for y in (cards[actor] as Array):
		if int(y)==year:return true
	return false

static func valid(raw:Variant) -> bool:
	if not raw is Dictionary:return false
	var d:Dictionary=raw
	if d.is_empty():return true
	if d.size()!=RECORD_KEYS.size():return false
	for k in RECORD_KEYS:
		if not d.has(k):return false
	if not _whole(d["year"],0,MAX_YEAR):return false
	var year:int=int(d["year"])
	if not _flags(d["checks"]):return false
	if not (d["contributors"] is Dictionary) or not (d["replay"] is Dictionary) or not (d["cards"] is Dictionary):return false
	var contributors:Dictionary=d["contributors"]
	var replay:Dictionary=d["replay"]
	var cards:Dictionary=d["cards"]
	if contributors.size()>MAX_PLAYERS or replay.size()>MAX_PLAYERS or cards.size()>MAX_PLAYERS:return false
	var launch:Variant=d["launch"]
	if not (launch is int or launch is float) or not is_finite(float(launch)):return false
	var lt:float=float(launch)
	if lt!=-1.0:
		if lt<0.0 or lt>MAX_TIME or not _all(d["checks"]):return false
		if floori(floorf(lt/float(DAY_MINUTES))/float(YEAR_DAYS))!=year:return false
	for id in contributors:
		if not _actor_ok(id) or contributors[id]!=true:return false
	for id in cards:
		if not _actor_ok(id) or not _card_years(cards[id],year):return false
	for id in replay:
		if not _actor_ok(id) or not replay[id] is Dictionary:return false
		var r:Dictionary=replay[id]
		if r.size()!=REPLAY_KEYS.size():return false
		for k in REPLAY_KEYS:
			if not r.has(k):return false
		if not _flags(r["checks"]) or not r["done"] is bool:return false
		if bool(r["done"]):
			if not _all(r["checks"]) or not cards.has(id):return false
			var found:=false
			for y in (cards[id] as Array):
				if int(y)==year:found=true
			if not found:return false
	return true

## 跨年：清掉本年進度，保留終身故事卡。
static func _roll(work:Dictionary,year:int) -> void:
	work["year"]=year
	work["checks"]=_blank_checks()
	work["contributors"]={}
	work["launch"]=-1.0
	work["replay"]={}

# ------------------------------------------------------------------ state --

static func _launched(work:Dictionary) -> bool:
	return float(work["launch"])>=0.0

static func _arrived(work:Dictionary,t:float) -> bool:
	return _launched(work) and t>=float(work["launch"])+float(BOAT_MINUTES)

## 同夜加演：正場出航，收場後到午夜前仍有燈與船。
static func _encore(work:Dictionary,c:Dictionary,phase:String) -> bool:
	if phase!="closed" or int(c.day)!=OPEN_LAST or not _launched(work):return false
	var lt:float=float(work["launch"])
	return float(c.t)>=lt and int(WEATHER.day_index(lt))==int(WEATHER.day_index(float(c.t)))

static func _public_on(work:Dictionary,c:Dictionary,phase:String) -> bool:
	if work.is_empty() or int(work["year"])!=int(c.year):return false
	return phase=="open" or _encore(work,c,phase)

static func _fail(message:String,state:Dictionary) -> Dictionary:
	return {"ok":false,"message":message,"state":state}

static func _index(arg:String) -> int:
	if not arg.is_valid_int():return -1
	var i:int=arg.to_int()
	return i if i>=0 and i<POINTS and str(i)==arg else -1

static func _remember_card(work:Dictionary,actor:String,year:int) -> void:
	var cards:Dictionary=work["cards"]
	var list:Array=cards[actor] if cards.has(actor) else []
	list.append(year)
	cards[actor]=list

# ------------------------------------------------------------------ action --

static func apply(raw:Variant,actor:String,verb:String,arg:String,now:Variant) -> Dictionary:
	var before:Dictionary={}
	if raw is Dictionary:before=(raw as Dictionary).duplicate(true)
	if not valid(raw):return _fail(BAD_RECORD,before)
	if verb not in VERBS:return _fail(BAD_VERB,before)
	if not _actor_ok(actor):return _fail(BAD_ACTOR,before)
	var c:=_clock(now)
	var cy:int=int(c.year)
	var phase:=_phase(int(c.day),int(c.minute))
	var work:Dictionary=before.duplicate(true)
	if work.is_empty():
		work=_blank_record(cy)
	elif int(work["year"])>cy:
		return _fail(FUTURE,before)
	elif int(work["year"])<cy:
		_roll(work,cy)
	var res:Dictionary
	match verb:
		"inspect":res=_inspect(work,actor,arg,phase)
		"launch":res=_launch(work,actor,arg,phase,float(c.t))
		_:res=_remember(work,actor,arg,phase,c)
	if not bool(res["ok"]):return _fail(String(res["message"]),before)
	if not valid(work):return _fail(BAD_RECORD,before)
	return {"ok":true,"message":String(res["message"]),"state":work}

static func _step(ok:bool,message:String) -> Dictionary:
	return {"ok":ok,"message":message}

static func _inspect(work:Dictionary,actor:String,arg:String,phase:String) -> Dictionary:
	var idx:=_index(arg)
	if idx<0:return _step(false,BAD_POINT)
	var name:String=POINT_NAMES[idx]
	if phase=="open":
		var checks:Array=work["checks"]
		if bool(checks[idx]):return _step(true,"%s已經有人檢查過了，信號是亮的。"%name)
		checks[idx]=true
		(work["contributors"] as Dictionary)[actor]=true
		return _step(true,"你檢查了%s，信號亮了，大家都看得到。"%name)
	if phase=="replay":
		var replay:Dictionary=work["replay"]
		var r:Dictionary=replay[actor] if replay.has(actor) else {"checks":_blank_checks(),"done":false}
		var own:Array=r["checks"]
		var fresh_check:=not bool(own[idx])
		own[idx]=true
		replay[actor]=r
		return _step(true,("你檢查了%s，白天看得更清楚。"%name) if fresh_check else "%s你已經檢查過了。"%name)
	return _step(false,NOT_OPEN)

static func _launch(work:Dictionary,actor:String,arg:String,phase:String,t:float) -> Dictionary:
	if arg!="":return _step(false,BAD_ARG)
	if phase=="replay":return _step(false,REPLAY_NO_LAUNCH)
	if phase!="open":return _step(false,NOT_OPEN)
	if _launched(work):return _step(false,ALREADY_LAUNCHED)
	if not _all(work["checks"]):return _step(false,NEED_CHECKS)
	work["launch"]=t
	(work["contributors"] as Dictionary)[actor]=true
	return _step(true,"棧橋的燈亮了。海上的漁船正循著燈號回來。")

static func _story_message(year:int) -> String:
	var s:Dictionary=STORIES[year%STORIES.size()]
	return "你把今年的守夜記下了：「%s」。"%String(s["title"])

static func _remember(work:Dictionary,actor:String,arg:String,phase:String,c:Dictionary) -> Dictionary:
	if arg!="":return _step(false,BAD_ARG)
	var year:int=int(c.year)
	if _public_on(work,c,phase):
		if not _launched(work):return _step(false,NOT_LAUNCHED)
		if not _arrived(work,float(c.t)):return _step(false,BOAT_BUSY)
		if not (work["contributors"] as Dictionary).has(actor):return _step(false,WATCH_ONLY)
		if _has_card(work,actor,year):return _step(false,ALREADY_REMEMBERED)
		_remember_card(work,actor,year)
		return _step(true,_story_message(year))
	if phase=="replay":
		var replay:Dictionary=work["replay"]
		var r:Dictionary=replay[actor] if replay.has(actor) else {"checks":_blank_checks(),"done":false}
		if not _all(r["checks"]):return _step(false,NEED_OWN)
		if _has_card(work,actor,year):return _step(false,ALREADY_REMEMBERED)
		_remember_card(work,actor,year)
		r["done"]=true
		replay[actor]=r
		return _step(true,_story_message(year))
	return _step(false,NOT_OPEN)

# ------------------------------------------------------------------ views --

static func shared_view(raw:Variant,now:Variant) -> Dictionary:
	var c:=_clock(now)
	var phase:=_phase(int(c.day),int(c.minute))
	var work:Dictionary=raw if valid(raw) and raw is Dictionary else {}
	var out:Dictionary={"phase":phase,"year":int(c.year),"minute":int(c.minute),"light":false,
		"checked":_blank_checks(),"launched":false,"launch_start":-1.0,"boat_progress":0.0,"boat_arrived":false}
	out.light = phase == "open"
	if not _public_on(work,c,phase):return out
	out["light"]=true
	var checks:Array=[]
	for b in (work["checks"] as Array):checks.append(bool(b))
	out["checked"]=checks
	if _launched(work):
		var lt:float=float(work["launch"])
		out["launched"]=true
		out["launch_start"]=lt
		out["boat_progress"]=clampf((float(c.t)-lt)/float(BOAT_MINUTES),0.0,1.0)
		out["boat_arrived"]=_arrived(work,float(c.t))
	return out

static func view(raw:Variant,actor:String,now:Variant) -> Dictionary:
	var out:Dictionary=shared_view(raw,now)
	var c:=_clock(now)
	var phase:String=String(out["phase"])
	var work:Dictionary=raw if valid(raw) and raw is Dictionary else {}
	var aligned:bool=not work.is_empty() and int(work["year"])==int(c.year)
	out["mode"]="public" if bool(out["light"]) else ("replay" if phase=="replay" else "none")
	out["points"]=(out["checked"] as Array).duplicate()
	out["contributed"]=false
	out["remembered"]=false
	out["cards"]=[]
	out["can_inspect"]=phase=="open" or phase=="replay"
	out["can_launch"]=phase=="open" and _all(out["checked"]) and not bool(out["launched"])
	out["can_remember"]=false
	out["can_watch"]=bool(out["light"])
	if not _actor_ok(actor) or work.is_empty():return out
	var year:int=int(c.year)
	if aligned:
		out["contributed"]=bool(out["light"]) and (work["contributors"] as Dictionary).has(actor)
		out["remembered"]=_has_card(work,actor,year)
		if phase=="replay":
			var replay:Dictionary=work["replay"]
			if replay.has(actor):
				var own:Array=[]
				for b in (replay[actor]["checks"] as Array):own.append(bool(b))
				out["points"]=own
	if phase=="replay":
		out["can_remember"]=aligned and not bool(out["remembered"]) and _all(out["points"])
	elif bool(out["light"]):
		out["can_remember"]=bool(out["boat_arrived"]) and bool(out["contributed"]) and not bool(out["remembered"])
	var cards:Dictionary=work["cards"]
	if cards.has(actor):
		var list:Array=[]
		for y in (cards[actor] as Array):
			var s:Dictionary=STORIES[int(y)%STORIES.size()]
			list.append({"year":int(y),"title":String(s["title"]),"text":String(s["text"])})
		out["cards"]=list
	return out
