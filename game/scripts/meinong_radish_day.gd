extends RefCounted
## 美濃白玉蘿蔔日（冬）：純共用房間小遊戲規則（無節點、無檔案、無亂數、無時鐘；時間由 World 傳入，單位為遊戲內分鐘）。
##
## ── 曆法 ───────────────────────────────────────────────────────────────
##   一年 = 56 天，year = 世界日 / 56（0 起算），day-of-year = 世界日 % 56；冬 3 日 = 44。
##   INVITE_DAY=44 邀請（全天）；OPEN_DAY=45 正日：OPEN_MINUTE(540)..CLOSE_MINUTE(1200) 開放，
##   SHOW_MINUTE(1080) 起共食；REPLAY_FIRST..REPLAY_LAST=46..47 補辦（整天，沿用同一份共用紀錄）。
##   calendar(now) -> {"year","phase"}；phase：upcoming / invite / waiting / open / closed / replay。
##   只有 open、replay 能 pull / sort / deliver；claim 只看紀錄，不看時段，也不看共食。
##
## ── 場景常數（供 World / 場景使用，本檔規則不依賴位置）────────────────────
##   REGION "meinong"，GRID 80x60，BOUNDS、STATION、ARRIVAL、SITES / SITE_CELLS、CROP_CELLS、REACH。
##
## ── 玩法 ───────────────────────────────────────────────────────────────
##   六畦蘿蔔：0–2 為甲田、3–5 為乙田。每塊田都剛好有小、中、大各一，排列依年份固定（layout(year)）。
##   pull(0..5)：拔起那一畦，蘿蔔放到自己手上（畦變成 ""）。
##   sort(small|medium|large)：把手上一顆對應大小放上分揀架；每種大小只收一顆。
##   小、中、大各一顆放齊後，不能再拔、再分揀，任何人可 deliver(soup|dry) 送到開放廚房或曬場（只送一次）。
##   claim("")：送出後，實際出力者（成功 pull / sort / deliver 過）各領一次紀念。共食不影響領取。
##   單人：只用一塊田（3 拔 3 分揀 1 送）即可完成。
##
## ── 合作而不鎖死 ───────────────────────────────────────────────────────
##   * 只拔「還需要」的：該大小已分揀就不能再拔。
##   * 同一人手上每種大小最多一顆（最多 3 顆），一個人無法把兩塊田全拔光；
##     兩塊田共有兩顆同尺寸，要鎖死一種大小，需要兩個人都拿著同尺寸離開且不分揀。
##   * 不同人拔到同尺寸時，先分揀的算數，後到的那顆留在手上（無傷、不會被收走）。
##   * 守恆（valid 會檢查）：每種大小 田裡剩下 + 所有人手上 + 已分揀 = 2。
##
## ── 私人紀錄（JSON 安全；{} 為空紀錄，一樣有效）──────────────────────────
##   {"year":int,"plots":Array[String] x6,"carrying":{token:Array[String]},"sorted":{small,medium,large:0|1},
##    "delivered":"" | "soup" | "dry","contributors":Array[String],"claimed":Array[String]}
##   跨年時（在開放時段第一次動作）整份重來。
## ── apply(raw, actor, verb, arg, now) -> {"ok","message","state"} ───────
##   純函式：不改傳入的 raw；失敗時 state 是 raw 的複本（完全不變）；成功時是新紀錄。
## ── view(raw, actor, now)（VIEW_KEY）──────────────────────────────────
##   {year, phase, plots, carry（只有本人）, sorted, delivered, eligible, claimed, meal}，不含任何他人身分。

const WEATHER=preload("res://scripts/weather.gd")

const KEY:="meinong_radish_day"
const ACTION:="meinong_radish_day"
const VIEW_KEY:="own_meinong_radish_day"

const REGION:="meinong"
const GRID_SIZE:=Vector2i(80,60)
const BOUNDS:=Rect2i(12,13,51,29)
const STATION:=Vector2i(15,28)
const ARRIVAL:=Vector2(16.5,28.5)
const REACH:=2.8
const SITES:=["guide","patch_a","patch_b","sort","soup","dry"]
const SITE_CELLS:={
	"guide":Vector2i(20,28),"patch_a":Vector2i(29,25),"patch_b":Vector2i(36,25),
	"sort":Vector2i(43,28),"soup":Vector2i(49,27),"dry":Vector2i(55,28),
}
const CROP_CELLS:=[
	Vector2i(28,24),Vector2i(29,24),Vector2i(30,24),
	Vector2i(35,24),Vector2i(36,24),Vector2i(37,24),
]

const YEAR_DAYS:=56
const DAY_MINUTES:=1440
const INVITE_DAY:=44
const OPEN_DAY:=45
const OPEN_MINUTE:=540
const CLOSE_MINUTE:=1200
const SHOW_MINUTE:=1080
const REPLAY_FIRST:=46
const REPLAY_LAST:=47

const PLOT_COUNT:=6
const SIZES:=["small","medium","large"]
const SIZE_NAMES:={"small":"小","medium":"中","large":"大"}
const DEST:=["soup","dry"]
const DEST_NAMES:={"soup":"開放廚房的蘿蔔湯","dry":"曬場的蘿蔔乾"}
const VERBS:=["pull","sort","sort_shared","deliver","claim"]
const ORDERS:=[
	["small","medium","large"],["medium","large","small"],["large","small","medium"],
	["large","medium","small"],["medium","small","large"],["small","large","medium"],
]
const RECORD_KEYS:=["carrying","claimed","contributors","delivered","plots","sorted","year"]

const MAX_YEAR:=100000
const MAX_ACTOR_LEN:=128
const MAX_PLAYERS:=4096

const BAD_RECORD:="蘿蔔日的紀錄有問題，請重新載入。"
const FUTURE:="蘿蔔日的年度比現在還新，請重新載入。"
const BAD_VERB:="請重新操作蘿蔔日。"
const BAD_ACTOR:="請重新加入世界再參加蘿蔔日。"
const NOT_OPEN:="冬田白玉日於冬 3 日寄出請帖，冬 4 日 9:00–20:00 開辦，冬 5–6 日補辦。"
const BAD_INDEX:="請選田裡的一株蘿蔔。"
const BAD_SIZE:="蘿蔔大小只有小、中、大三種。"
const BAD_DEST:="可以送到開放廚房（soup）或曬場（dry）。"
const BAD_ARG:="這個動作不需要多餘的選項。"
const ALL_SORTED:="小、中、大都分揀好了，不用再拔或分揀，去送出吧。"
const ALREADY_DELIVERED:="今年的蘿蔔已經送出去了。"
const EMPTY_PLOT:="這一畦已經拔過了。"
const SIZE_DONE:="這個大小已經分揀好了，不用再拔。"
const HAVE_SIZE:="你手上已經有這個大小的蘿蔔，先分揀再拔。"
const NOT_CARRYING:="你手上沒有這個大小的蘿蔔。"
const SIZE_SORTED:="這個大小已經有人分揀好了，你手上的留著就好。"
const NEED_SORTED:="小、中、大各一顆都分揀好才能送出。"
const NOT_DELIVERED:="今年的蘿蔔還沒有送出去。"
const NOT_CONTRIBUTOR:="你這次沒有出力，下次一起來幫忙吧。"
const ALREADY_CLAIMED:="你已經領過今年的紀念了。"

# ------------------------------------------------------------------ calendar --

static func _clock(now:Variant) -> Dictionary:
	var t:float=WEATHER.safe_time(now)
	var day:int=int(WEATHER.day_index(t))
	return {"t":t,"year":floori(float(day)/float(YEAR_DAYS)),"day":day%YEAR_DAYS,"minute":int(fmod(t,float(DAY_MINUTES)))}

static func _phase(day:int,minute:int) -> String:
	if day<INVITE_DAY:return "upcoming"
	if day==INVITE_DAY:return "invite"
	if day==OPEN_DAY:
		if minute<OPEN_MINUTE:return "waiting"
		return "open" if minute<CLOSE_MINUTE else "closed"
	if day>=REPLAY_FIRST and day<=REPLAY_LAST:return "replay"
	return "closed"

static func calendar(now:Variant) -> Dictionary:
	var c:=_clock(now)
	return {"year":int(c.year),"phase":_phase(int(c.day),int(c.minute))}

static func _active(phase:String) -> bool:
	return phase=="open" or phase=="replay"

# ------------------------------------------------------------------ layout --

## 該年六畦的固定大小：甲田、乙田各有小中大一顆。
static func layout(year:int) -> Array[String]:
	var both:Array=[]
	both.append_array(ORDERS[posmod(year,ORDERS.size())])
	both.append_array(ORDERS[posmod(year+3,ORDERS.size())])
	var out:Array[String]=[]
	out.assign(both)
	return out

# ------------------------------------------------------------------ record --

static func fresh() -> Dictionary:
	return {}

static func _blank(year:int) -> Dictionary:
	var plots:Array[String]=layout(year)
	var carrying:Dictionary={}
	var contributors:Array[String]=[]
	var claimed:Array[String]=[]
	return {"year":year,"plots":plots,"carrying":carrying,"sorted":{"small":0,"medium":0,"large":0},
		"delivered":"","contributors":contributors,"claimed":claimed}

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

## 檢查名單：不重複、合法身分；回傳乾淨複本，不合格回 null。
static func _names(v:Variant) -> Variant:
	if not v is Array or (v as Array).size()>MAX_PLAYERS:return null
	var out:Array[String]=[]
	var seen:={}
	for x in v:
		if not _actor_ok(x) or seen.has(x):return null
		seen[x]=true
		out.append(String(x))
	return out

## 嚴格檢查並正規化（JSON 讀回的整數浮點會轉成 int）。{} -> {}；不合格 -> null。與時鐘無關。
static func _clean(raw:Variant) -> Variant:
	if not raw is Dictionary:return null
	var d:Dictionary=raw
	if d.is_empty():return {}
	if d.size()!=RECORD_KEYS.size():return null
	for k in RECORD_KEYS:
		if not d.has(k):return null
	if not _whole(d["year"],0,MAX_YEAR):return null
	var year:int=int(d["year"])
	var expect_plots:=layout(year)
	var plots:Array[String]=[]
	if not d["plots"] is Array or (d["plots"] as Array).size()!=PLOT_COUNT:return null
	for i in PLOT_COUNT:
		var p:Variant=d["plots"][i]
		if not p is String or (p!="" and p!=expect_plots[i]):return null
		plots.append(String(p))
	if not d["sorted"] is Dictionary or (d["sorted"] as Dictionary).size()!=SIZES.size():return null
	var sorted:Dictionary={}
	for s in SIZES:
		if not (d["sorted"] as Dictionary).has(s) or not _whole(d["sorted"][s],0,1):return null
		sorted[s]=int(d["sorted"][s])
	if not d["delivered"] is String or (d["delivered"]!="" and d["delivered"] not in DEST):return null
	var contributors:Variant=_names(d["contributors"])
	var claimed:Variant=_names(d["claimed"])
	if contributors==null or claimed==null:return null
	for t in claimed:
		if t not in contributors:return null
	if not d["carrying"] is Dictionary or (d["carrying"] as Dictionary).size()>MAX_PLAYERS:return null
	var carrying:Dictionary={}
	var carried_count:={"small":0,"medium":0,"large":0}
	for token in d["carrying"]:
		if not _actor_ok(token) or token not in contributors:return null
		var list:Variant=d["carrying"][token]
		if not list is Array or (list as Array).is_empty() or (list as Array).size()>SIZES.size():return null
		var mine:Array[String]=[]
		for s in list:
			if not s is String or s not in SIZES or s in mine:return null
			mine.append(String(s))
			carried_count[s]+=1
		carrying[String(token)]=mine
	# 守恆：每種大小共兩顆（甲、乙田各一）。
	var left:={"small":0,"medium":0,"large":0}
	for p in plots:
		if p!="":left[p]+=1
	var consumed:=0
	for p in plots:
		if p=="":consumed+=1
	for s in SIZES:
		if int(left[s])+int(carried_count[s])+int(sorted[s])!=2:return null
		consumed+=int(sorted[s])
	if consumed>0 and (contributors as Array).is_empty():return null
	var all_sorted:=int(sorted["small"])+int(sorted["medium"])+int(sorted["large"])==SIZES.size()
	if d["delivered"]!="" and not all_sorted:return null
	if not (claimed as Array).is_empty() and d["delivered"]=="":return null
	return {"year":year,"plots":plots,"carrying":carrying,"sorted":sorted,"delivered":String(d["delivered"]),
		"contributors":contributors,"claimed":claimed}

static func valid(raw:Variant,now:Variant) -> bool:
	var work:Variant=_clean(raw)
	if typeof(work)!=TYPE_DICTIONARY:return false
	if (work as Dictionary).is_empty():return true
	return int(work["year"])<=int(_clock(now).year)

static func _all_sorted(work:Dictionary) -> bool:
	for s in SIZES:
		if int(work["sorted"][s])<1:return false
	return true

static func _add_contributor(work:Dictionary,actor:String) -> void:
	var list:Array=work["contributors"]
	if actor not in list:list.append(actor)

# ------------------------------------------------------------------ action --

static func _fail(message:String,state:Dictionary) -> Dictionary:
	return {"ok":false,"message":message,"state":state}

static func _step(ok:bool,message:String) -> Dictionary:
	return {"ok":ok,"message":message}

static func apply(raw:Variant,actor:String,verb:String,arg:String,now:Variant) -> Dictionary:
	var before:Dictionary={}
	if raw is Dictionary:before=(raw as Dictionary).duplicate(true)
	var clean:Variant=_clean(raw)
	if typeof(clean)!=TYPE_DICTIONARY:return _fail(BAD_RECORD,before)
	var base:Dictionary=clean
	var c:=_clock(now)
	var cy:int=int(c.year)
	if not base.is_empty() and int(base["year"])>cy:return _fail(FUTURE,before)
	if verb not in VERBS:return _fail(BAD_VERB,before)
	if not _actor_ok(actor):return _fail(BAD_ACTOR,before)
	var aligned:bool=not base.is_empty() and int(base["year"])==cy
	var res:Dictionary
	var work:Dictionary
	if verb=="claim":
		if not aligned:return _fail(NOT_DELIVERED if arg=="" else BAD_ARG,before)
		work=base
		res=_claim(work,actor,arg)
	else:
		var phase:=_phase(int(c.day),int(c.minute))
		var parsed:=_parse_arg(verb,arg)
		if not parsed.ok:return _fail(String(parsed.message),before)
		if not _active(phase):return _fail(NOT_OPEN,before)
		work=base if aligned else _blank(cy)
		match verb:
			"pull":res=_pull(work,actor,int(parsed.value))
			"sort":res=_sort(work,actor,String(parsed.value),false)
			"sort_shared":res=_sort(work,actor,String(parsed.value),true)
			_:res=_deliver(work,actor,String(parsed.value))
	if not bool(res["ok"]):return _fail(String(res["message"]),before)
	if typeof(_clean(work))!=TYPE_DICTIONARY or (_clean(work) as Dictionary).is_empty():return _fail(BAD_RECORD,before)
	return {"ok":true,"message":String(res["message"]),"state":work}

## 參數的形狀檢查（與狀態、時段無關）。
static func _parse_arg(verb:String,arg:String) -> Dictionary:
	match verb:
		"pull":
			if not arg.is_valid_int():return {"ok":false,"message":BAD_INDEX}
			var i:int=arg.to_int()
			if i<0 or i>=PLOT_COUNT or str(i)!=arg:return {"ok":false,"message":BAD_INDEX}
			return {"ok":true,"value":i}
		"sort","sort_shared":
			if arg not in SIZES:return {"ok":false,"message":BAD_SIZE}
		_:
			if arg not in DEST:return {"ok":false,"message":BAD_DEST}
	return {"ok":true,"value":arg}

static func _pull(work:Dictionary,actor:String,index:int) -> Dictionary:
	if work["delivered"]!="":return _step(false,ALREADY_DELIVERED)
	if _all_sorted(work):return _step(false,ALL_SORTED)
	var size:String=work["plots"][index]
	if size=="":return _step(false,EMPTY_PLOT)
	if int(work["sorted"][size])>0:return _step(false,SIZE_DONE)
	var carrying:Dictionary=work["carrying"]
	var mine:Array[String]=[]
	if carrying.has(actor):mine=carrying[actor]
	if size in mine:return _step(false,HAVE_SIZE)
	mine.append(size)
	carrying[actor]=mine
	work["plots"][index]=""
	_add_contributor(work,actor)
	return _step(true,"拔起一顆%s蘿蔔，白白胖胖的。"%SIZE_NAMES[size])

static func _sort(work:Dictionary,actor:String,size:String,shared:bool) -> Dictionary:
	if work["delivered"]!="":return _step(false,ALREADY_DELIVERED)
	if _all_sorted(work):return _step(false,ALL_SORTED)
	var carrying:Dictionary=work["carrying"]
	if int(work["sorted"][size])>0:return _step(false,SIZE_SORTED)
	var holder := actor
	if shared and size not in carrying.get(holder,[]):
		var owners := carrying.keys()
		owners.sort()
		for candidate: String in owners:
			if size in carrying[candidate]:
				holder=candidate
				break
	if size not in carrying.get(holder,[]):return _step(false,NOT_CARRYING)
	var roots:Array=carrying[holder]
	roots.erase(size)
	if roots.is_empty():carrying.erase(holder)
	work["sorted"][size]=1
	_add_contributor(work,actor)
	return _step(true,"把%s蘿蔔放上分揀架。"%SIZE_NAMES[size])

static func _deliver(work:Dictionary,actor:String,dest:String) -> Dictionary:
	if work["delivered"]!="":return _step(false,ALREADY_DELIVERED)
	if not _all_sorted(work):return _step(false,NEED_SORTED)
	work["delivered"]=dest
	_add_contributor(work,actor)
	return _step(true,"小、中、大蘿蔔送到%s，大家一起準備共食。"%DEST_NAMES[dest])

static func _claim(work:Dictionary,actor:String,arg:String) -> Dictionary:
	if arg!="":return _step(false,BAD_ARG)
	if work["delivered"]=="":return _step(false,NOT_DELIVERED)
	if actor not in (work["contributors"] as Array):return _step(false,NOT_CONTRIBUTOR)
	if actor in (work["claimed"] as Array):return _step(false,ALREADY_CLAIMED)
	var list:Array=work["claimed"]
	list.append(actor)
	return _step(true,"完成了今年的冬田白玉日。桂姨記下了你的幫忙。")

# ------------------------------------------------------------------ view --

static func view(raw:Variant,actor:String,now:Variant) -> Dictionary:
	var c:=_clock(now)
	var cy:int=int(c.year)
	var phase:=_phase(int(c.day),int(c.minute))
	var clean:Variant=_clean(raw)
	var work:Dictionary=_blank(cy)
	if typeof(clean)==TYPE_DICTIONARY and not (clean as Dictionary).is_empty() and int(clean["year"])==cy:
		work=clean
	var carry:Array[String]=[]
	var eligible:=false
	var claimed:=false
	if _actor_ok(actor):
		var mine:Array=[]
		if (work["carrying"] as Dictionary).has(actor):mine=work["carrying"][actor]
		for s in SIZES:
			if s in mine:carry.append(s)
		var delivered:bool=work["delivered"]!=""
		claimed=actor in (work["claimed"] as Array)
		eligible=delivered and not claimed and actor in (work["contributors"] as Array)
	var shared:Array[String]=[]
	for roots: Array in (work["carrying"] as Dictionary).values():
		for size: String in roots:
			if size not in shared:shared.append(size)
	var sorted:Dictionary={}
	for s in SIZES:sorted[s]=int(work["sorted"][s])
	var plots:Array[String]=[]
	plots.assign(work["plots"])
	var meal:bool=work["delivered"]!="" and ((phase=="open" and int(c.minute)>=SHOW_MINUTE) or phase=="replay")
	return {"year":cy,"phase":phase,"plots":plots,"carry":carry,"shared":shared,"sorted":sorted,
		"delivered":String(work["delivered"]),"eligible":eligible,"claimed":claimed,"meal":meal}
