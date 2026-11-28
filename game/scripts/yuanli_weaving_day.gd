extends RefCounted
## 原創「苗栗苑裡・灣麗編席日」：純主機規則（無節點、無檔案、無亂數、無時鐘；時間由呼叫端傳入）。
##
## 曆法（一季 14 天、一年 56 天；年份從 1 起算）：
##   秋 1 日（第 28 天）INVITE_DAY 全天 "invite"；秋 2 日 09:00 前仍 "invite"。
##   秋 2 日 09:00–20:00 "open"；17:00 起為巷口掛席（show，只觀賞）。
##   秋 3 日 09:00–17:00 "replay"（補做）。其餘 "closed"；秋 1 日以前 "upcoming"。
## 放鬆規則：open / replay 全程都能分草、編席、領卡（含 17:00 之後），沒有任何計時。
##
## 共同的備料架與織架（全服共用，當日有效）：分草（3 束成一疊備料）→ 上經線 → 一列一列編（6 列）→ 一片杯墊。
## 動過手的人（who）在杯墊完成時取得本年資格（earned），到掛席架領「編席日卡」。
## 終身第一次領卡同時得到 REWARD「苑裡藺草杯墊」，之後年度卡不再給獎勵。
##
## 紀錄：{} 有效。{"year","day","sorted","stack_no","prepared","loom":{"active","row","mat"},"finished",
##   "who":{actor:true},"earned":{actor:year},"cards":{actor:[years]},"claimed":{actor:true}}。
## 換年：除 cards/claimed 外全部清空；換日：sorted/stack_no/prepared/loom/finished/who 清空（earned 保留）。
## 公開視圖不含任何身分 token（只有數量）。

const WEATHER=preload("res://scripts/weather.gd")

const REGION:="yuanli"
const KEY:="yuanli_weaving_day"
const ACTION:="yuanli_weaving_day"
const VIEW_KEY:="own_yuanli_weaving_day"
const PUBLIC_KEY:="yuanli_weaving_day_public"
const REWARD:="yuanli_rush_coaster"
const TITLE:="苗栗苑裡・灣麗編席日"
const CARD_NAME:="編席日卡"
const REWARD_NAME:="苑裡藺草杯墊"
const POINT_PREFIX:="yuanli:"
const GRID_SIZE:=Vector2i(80,60)
const BOUNDS:=Rect2i(12,13,48,32)
const STATION:=Vector2i(15,28)
const ARRIVAL:=Vector2(16.5,28.5)
const SITE_CELLS:={"guide":Vector2i(20,28),"sort":Vector2i(29,24),"stack":Vector2i(36,28),"loom":Vector2i(45,27),"rack":Vector2i(54,28)}
const SITE_ORDER:=["guide","sort","stack","loom","rack"]
const SITE_LABELS:={"guide":"藺草導覽牌","sort":"曬草場分草架","stack":"備料架","loom":"編席工坊織架","rack":"巷口掛席架"}
const WORKSHOP:=Rect2i(41,23,10,9)
const FIELD:=Rect2i(24,17,12,10)
const REACH:=2.8
const VERB_SITES:={"sort":"sort","warp":"loom","weave":"loom","claim":"rack"}
const YEAR_DAYS:=56
const INVITE_DAY:=28
const OPEN_FIRST:=29
const OPEN_LAST:=29
const REPLAY_FIRST:=30
const REPLAY_LAST:=30
const OPEN_MINUTE:=540
const CLOSE_MINUTE:=1200
const SHOW_MINUTE:=1020
const REPLAY_OPEN:=540
const REPLAY_CLOSE:=1020
const STACK_BUNDLES:=3
const MAX_PREPARED:=4
const ROWS:=6
const BINS:=["weave","core","field"]
const BIN_NAMES:={"weave":"編織籃（長而勻）","core":"填芯籃（短莖）","field":"回田籃（斷莖、斑點）"}
const MOVES:=["over","under"]
const MOVE_NAMES:={"over":"挑起（壓上）","under":"壓下（穿下）"}

const DAY_MINUTES:=1440
const MAX_YEAR:=100000
const MAX_MAT:=1000000
const MAX_ACTOR_LEN:=128
const MAX_PLAYERS:=4096
const MAX_CARDS:=256
const RECORD_KEYS:=["cards","claimed","day","earned","finished","loom","prepared","sorted","stack_no","who","year"]
const VERBS:=["sort","warp","weave","claim"]
const KINDS:=["long","short","broken"]
const KIND_BIN:={"long":"weave","short":"core","broken":"field"}
const KIND_HINTS:={
	"long":"這束又長又勻，放進編織籃更合用，再試一次。",
	"short":"這束有點短，放進填芯籃更合用，再試一次。",
	"broken":"這束有斷莖和斑點，回田籃比較適合，再試一次。"}
const KIND_TEXTS:={
	"long":["草莖修長、青綠勻稱，摸起來又挺又滑。","草莖又長又直，顏色清亮，捏起來有彈性。","整束一般長，青裡帶一點金，摸起來很順手。"],
	"short":["草莖偏短，顏色青黃，摸起來軟軟的。","這束短短的，粗細還算平均，手感偏軟。","草莖不到一掌長，顏色淺綠，適合包在席子裡面。"],
	"broken":["草莖斷了好幾截，還有褐色斑點，摸起來乾脆易碎。","這束帶著黑斑，莖也折過，手感粗粗脆脆。","草尖發黃枯斷，混著斑點，聞起來有點霉味。"]}
const MASTERS_ODD:=["阿蘭師"]
const MASTERS_EVEN:=["秀枝姨","阿蘭師"]
const PATTERNS:={
	"plain":{"id":"plain","name":"平紋","master":"阿蘭師","rows":["over","under","over","under","over","under"]},
	"herringbone":{"id":"herringbone","name":"人字紋","master":"秀枝姨","rows":["over","over","under","under","over","over"]},
	"return":{"id":"return","name":"回字紋","master":"阿蘭師","rows":["over","under","under","over","under","over"]}}

const BAD_RECORD:="編席日的紀錄有問題，請重新載入。"
const BAD_ACTOR:="請重新加入世界再參加編席日。"
const BAD_REQUEST:="請重新選擇要做的事。"
const BAD_ARG:="請重新選擇草束或編法。"
const FUTURE:="編席日的年度比現在還新，請重新載入。"
const NOT_OPEN:="灣麗編席日在秋 2 日 09:00–20:00 舉行，秋 3 日 09:00–17:00 可補做。"
const SORT_DUP:="這束已經有人分好了，看看下一束。"
const PREP_FULL:="備料架已經放滿了，先去織架編一片吧。"
const NO_STOCK:="先到曬草場分好一捆藺草，備料架上才有草可編。"
const LOOM_BUSY:="織架上已經有一片正在編，接著編下去吧。"
const LOOM_IDLE:="織架上還沒有經線，先從備料架取一捆草上線。"
const ROW_DONE:="這一列已經編好了。"
const ROW_AHEAD:="請照順序，從目前這一列編起。"
const CARD_HAVE:="今年的編席日卡你已經收藏了。"
const NO_PART:="你還沒動手，先分草或上織架編一列；也可以空手來看掛席。"
const NOT_DONE:="織好一片杯墊後才能領卡。"
const MAT_DONE_SUFFIX:="一片杯墊編好了，到巷口掛席架領你的編席日卡。"
const GOT_FIRST:="你領到了「編席日卡」和「苑裡藺草杯墊」。"
const GOT_CARD:="你把今年的編席日卡收進收藏冊。"
const WEAVE_HINTS:={
	"under":"這一列要先壓下，讓草從經線下穿過。",
	"over":"這一列要先挑起，讓草從經線上方越過。"}
const GUIDE_LINES_ODD:={
	"upcoming":"藺草還在田裡長，秋天再來苑裡看阿蘭師編席。",
	"invite":"明天秋 2 日 09:00 開始編席，先分草、再上織架，一列一列慢慢來。",
	"open":"阿蘭師教平紋：挑起、壓下，一上一下。17:00 巷口會掛出編好的大席。",
	"show":"席子掛出來了，慢慢看；動過手的人到掛席架領卡。",
	"replay":"今天補做：一個人也能分草、上線、編完一片杯墊。",
	"closed":"編席日結束了，藺草留到明年秋天再編。"}
const GUIDE_LINES_EVEN:={
	"upcoming":"藺草還在田裡長，秋天再來苑裡看兩位師傅編席。",
	"invite":"明天秋 2 日 09:00 開始編席，今年有兩位師傅，花紋也不一樣。",
	"open":"秀枝姨編人字紋，阿蘭師編回字紋，看織架上的格子再動手。17:00 巷口掛席。",
	"show":"兩種花紋的席子都掛出來了，慢慢比一比；動過手的人到掛席架領卡。",
	"replay":"今天補做：看清今年的花紋，一個人也能編完一片杯墊。",
	"closed":"編席日結束了，藺草留到明年秋天再編。"}
const SHOW_LINES:=["席面一上一下，像海風吹過草原。藺草要曬得夠乾，編出來才會香。","兩種花紋並排，一個像人字、一個像回字。同一把草，換個編法就換了模樣。"]

# ------------------------------------------------------------------ calendar --

static func _clock(now:Variant) -> Dictionary:
	var t:float=WEATHER.safe_time(now)
	var day:int=int(WEATHER.day_index(t))
	return {"year":floori(float(day)/float(YEAR_DAYS))+1,"day":day%YEAR_DAYS,"minute":int(fmod(t,float(DAY_MINUTES)))}

static func _phase(day:int,minute:int) -> String:
	if day<INVITE_DAY:return "upcoming"
	if day==INVITE_DAY:return "invite"
	if day>=OPEN_FIRST and day<=OPEN_LAST:
		if minute<OPEN_MINUTE:return "invite" if day==OPEN_FIRST else "closed"
		return "open" if minute<CLOSE_MINUTE else "closed"
	if day>=REPLAY_FIRST and day<=REPLAY_LAST and minute>=REPLAY_OPEN and minute<REPLAY_CLOSE:return "replay"
	return "closed"

static func calendar(now:Variant) -> Dictionary:
	var c:=_clock(now)
	return {"year":int(c.year),"phase":_phase(int(c.day),int(c.minute))}

static func _ctx(now:Variant) -> Dictionary:
	var c:=_clock(now)
	var phase:=_phase(int(c.day),int(c.minute))
	var minute:int=int(c.minute)
	return {"year":int(c.year),"day":int(c.day),"minute":minute,"phase":phase,
		"write":phase=="open" or phase=="replay","show":phase=="open" and minute>=SHOW_MINUTE}

static func site_of(verb:String) -> String:
	return String(VERB_SITES.get(verb,""))

static func in_bounds(cell:Vector2i) -> bool:
	return BOUNDS.has_point(cell)

static func in_reach(pos:Vector2,site:String) -> bool:
	if not SITE_CELLS.has(site) or not is_finite(pos.x) or not is_finite(pos.y):return false
	return pos.distance_to(Vector2(SITE_CELLS[site])+Vector2(0.5,0.5))<=REACH

# ------------------------------------------------------------------ copy / patterns --

static func masters(year:int) -> Array:
	return (MASTERS_ODD if posmod(year,2)==1 else MASTERS_EVEN).duplicate()

static func pattern(year:int,mat:int) -> Dictionary:
	var p:Dictionary
	if posmod(year,2)==1:p=PATTERNS["plain"]
	elif posmod(mat,2)==0:p=PATTERNS["herringbone"]
	else:p=PATTERNS["return"]
	return {"id":String(p["id"]),"name":String(p["name"]),"master":String(p["master"]),"rows":(p["rows"] as Array).duplicate()}

static func pattern_move(year:int,mat:int,row:int) -> String:
	var rows:Array=pattern(year,mat)["rows"]
	if row<0 or row>=rows.size():return ""
	return String(rows[row])

static func guide_line(phase:String,year:int) -> String:
	var t:Dictionary=GUIDE_LINES_ODD if posmod(year,2)==1 else GUIDE_LINES_EVEN
	return String(t.get(phase,t["closed"]))

static func show_line(year:int) -> String:
	return SHOW_LINES[posmod(year-1,SHOW_LINES.size())]

## 每疊（stack_no）第 index 束的種類；每疊至少有一束不是 "long"。
static func bundle_kind(year:int,stack_no:int,index:int) -> String:
	var special:int=posmod(year+stack_no,STACK_BUNDLES)
	var alt:String="short" if posmod(year+stack_no,2)==0 else "broken"
	if index==special:return alt
	var i:int=posmod(index,STACK_BUNDLES)
	if posmod(year*3+stack_no*2+i,3)==0:return "broken" if alt=="short" else "short"
	return "long"

static func bundle_text(kind:String,variant:int) -> String:
	var texts:Array=KIND_TEXTS.get(kind,KIND_TEXTS["long"])
	return String(texts[posmod(variant,texts.size())])

static func bin_for(kind:String) -> String:
	return String(KIND_BIN.get(kind,""))

static func _bundle_view(year:int,rec:Dictionary) -> Dictionary:
	var idx:int=int(rec["sorted"])
	var kind:=bundle_kind(year,int(rec["stack_no"]),idx)
	return {"index":idx,"kind":kind,"kind_text":bundle_text(kind,year+int(rec["stack_no"])*3+idx),"choices":BINS.duplicate()}

# ------------------------------------------------------------------ record --

static func fresh() -> Dictionary:
	return {}

static func _loom_blank() -> Dictionary:
	return {"active":false,"row":0,"mat":0}

static func _blank(year:int,day:int) -> Dictionary:
	return {"year":year,"day":day,"sorted":0,"stack_no":0,"prepared":0,"loom":_loom_blank(),"finished":0,
		"who":{},"earned":{},"cards":{},"claimed":{}}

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

static func _shape(raw:Variant) -> bool:
	if not raw is Dictionary:return false
	var d:Dictionary=raw
	if d.is_empty():return true
	if d.size()!=RECORD_KEYS.size():return false
	for k in RECORD_KEYS:
		if not d.has(k):return false
	if not _whole(d["year"],1,MAX_YEAR) or not _whole(d["day"],0,YEAR_DAYS-1):return false
	var year:int=int(d["year"])
	if not _whole(d["sorted"],0,STACK_BUNDLES-1) or not _whole(d["stack_no"],0,MAX_MAT):return false
	if not _whole(d["prepared"],0,MAX_PREPARED) or not _whole(d["finished"],0,MAX_MAT):return false
	if not d["loom"] is Dictionary:return false
	var loom:Dictionary=d["loom"]
	if loom.size()!=3 or not loom.has("active") or not loom.has("row") or not loom.has("mat"):return false
	if not loom["active"] is bool or not _whole(loom["row"],0,ROWS-1) or not _whole(loom["mat"],0,MAX_MAT):return false
	if not bool(loom["active"]) and int(loom["row"])!=0:return false
	for k in ["who","earned","cards","claimed"]:
		if not d[k] is Dictionary or (d[k] as Dictionary).size()>MAX_PLAYERS:return false
	for id in d["who"]:
		if not _actor_ok(id) or d["who"][id]!=true:return false
	for id in d["claimed"]:
		if not _actor_ok(id) or d["claimed"][id]!=true:return false
	for id in d["cards"]:
		if not _actor_ok(id) or not d["claimed"].has(id):return false
		var years:Variant=d["cards"][id]
		if not years is Array or (years as Array).is_empty() or (years as Array).size()>MAX_CARDS:return false
		var last:=0
		for y in years:
			if not _whole(y,1,MAX_YEAR) or int(y)<=last:return false
			last=int(y)
	if (d["cards"] as Dictionary).size()!=(d["claimed"] as Dictionary).size():return false
	for id in d["earned"]:
		if not _actor_ok(id) or not _whole(d["earned"][id],1,MAX_YEAR) or int(d["earned"][id])!=year:return false
		if d["cards"].has(id) and (d["cards"][id] as Array).has(year):return false
	return true

## now 為 null（預設）只驗結構；給 now 時，年度比現在新的紀錄視為無效。
static func valid(raw:Variant,now:Variant=null) -> bool:
	if not _shape(raw):return false
	if now==null:return true
	var d:Dictionary=raw
	return d.is_empty() or int(d["year"])<=int(_clock(now).year)

static func _clean(raw:Dictionary) -> Dictionary:
	if raw.is_empty():return {}
	var out:Dictionary=_blank(int(raw["year"]),int(raw["day"]))
	out["sorted"]=int(raw["sorted"])
	out["stack_no"]=int(raw["stack_no"])
	out["prepared"]=int(raw["prepared"])
	out["finished"]=int(raw["finished"])
	var lm:Dictionary=raw["loom"]
	out["loom"]={"active":bool(lm["active"]),"row":int(lm["row"]),"mat":int(lm["mat"])}
	for id in raw["who"]:out["who"][String(id)]=true
	for id in raw["claimed"]:out["claimed"][String(id)]=true
	for id in raw["earned"]:out["earned"][String(id)]=int(raw["earned"][id])
	for id in raw["cards"]:
		var ys:Array=[]
		for y in raw["cards"][id]:ys.append(int(y))
		out["cards"][String(id)]=ys
	return out

static func _reset_day(rec:Dictionary,day:int) -> void:
	rec["day"]=day
	rec["sorted"]=0
	rec["stack_no"]=0
	rec["prepared"]=0
	rec["loom"]=_loom_blank()
	rec["finished"]=0
	rec["who"]={}

## 換年：除卡片與終身領取外全清；同年換日：當日共用狀態清空（資格保留）。
static func _roll(rec:Dictionary,year:int,day:int) -> Dictionary:
	if rec.is_empty():return _blank(year,day)
	if int(rec["year"])!=year:
		rec["year"]=year
		rec["earned"]={}
		_reset_day(rec,day)
	elif int(rec["day"])!=day:
		_reset_day(rec,day)
	return rec

static func state_of(raw:Variant,now:Variant) -> Dictionary:
	if not valid(raw,now):return {}
	var c:=_clock(now)
	return _roll(_clean(raw),int(c.year),int(c.day))

static func _has_card(rec:Dictionary,actor:String,year:int) -> bool:
	return rec["cards"].has(actor) and (rec["cards"][actor] as Array).has(year)

# ------------------------------------------------------------------ action --

static func _fail(message:String,state:Dictionary) -> Dictionary:
	return {"ok":false,"message":message,"state":state,"reward":false}

static func _step(ok:bool,message:String,reward:bool=false) -> Dictionary:
	return {"ok":ok,"message":message,"reward":reward}

static func _digit(s:String,limit:int) -> int:
	if s.length()!=1:return -1
	var c:int=s.unicode_at(0)
	return c-48 if c>=48 and c<48+limit else -1

## -> {"ok","index","word"}；warp/claim 需 arg==""；sort "i:bin"；weave "r:move"。
static func _parse(verb:String,arg:String) -> Dictionary:
	var bad:={"ok":false,"index":-1,"word":""}
	if verb=="warp" or verb=="claim":
		return {"ok":arg.is_empty(),"index":-1,"word":""}
	var parts:PackedStringArray=arg.split(":")
	if parts.size()!=2:return bad
	if verb=="sort":
		var i:=_digit(parts[0],STACK_BUNDLES)
		if i>=0 and BINS.has(parts[1]):return {"ok":true,"index":i,"word":parts[1]}
	elif verb=="weave":
		var r:=_digit(parts[0],ROWS)
		if r>=0 and MOVES.has(parts[1]):return {"ok":true,"index":r,"word":parts[1]}
	return bad

static func apply(raw:Variant,actor:String,verb:String,arg:String,now:Variant) -> Dictionary:
	var before:Dictionary={}
	if raw is Dictionary:before=(raw as Dictionary).duplicate(true)
	if not _shape(raw):return _fail(BAD_RECORD,before)
	if not _actor_ok(actor):return _fail(BAD_ACTOR,before)
	if not VERBS.has(verb):return _fail(BAD_REQUEST,before)
	var p:=_parse(verb,arg)
	if not bool(p["ok"]):return _fail(BAD_ARG,before)
	var ctx:=_ctx(now)
	var year:int=int(ctx["year"])
	if year>MAX_YEAR:return _fail(FUTURE,before)
	var work:=_clean(before)
	if not work.is_empty() and int(work["year"])>year:return _fail(FUTURE,before)
	work=_roll(work,year,int(ctx["day"]))
	if not bool(ctx["write"]):return _fail(NOT_OPEN,before)
	var res:Dictionary
	match verb:
		"claim":res=_claim(work,actor)
		"sort":res=_sort(work,actor,int(p["index"]),String(p["word"]))
		"warp":res=_warp(work,actor)
		_:res=_weave(work,actor,int(p["index"]),String(p["word"]))
	if not bool(res["ok"]):return _fail(String(res["message"]),before)
	if not _shape(work):return _fail(BAD_RECORD,before)
	return {"ok":true,"message":String(res["message"]),"state":work,"reward":bool(res["reward"])}

static func _join(work:Dictionary,actor:String) -> bool:
	if work["who"].has(actor):return true
	if work["who"].size()>=MAX_PLAYERS:return false
	work["who"][actor]=true
	return true

static func _sort(work:Dictionary,actor:String,index:int,bin:String) -> Dictionary:
	if int(work["prepared"])>=MAX_PREPARED:return _step(false,PREP_FULL)
	if index!=int(work["sorted"]):return _step(false,SORT_DUP)
	var year:int=int(work["year"])
	var kind:=bundle_kind(year,int(work["stack_no"]),index)
	if bin!=bin_for(kind):return _step(false,String(KIND_HINTS[kind]))
	if not _join(work,actor):return _step(false,BAD_RECORD)
	work["sorted"]=index+1
	var msg:="你把這束藺草放進%s。"%String(BIN_NAMES[bin])
	if int(work["sorted"])>=STACK_BUNDLES:
		work["sorted"]=0
		work["stack_no"]=int(work["stack_no"])+1
		work["prepared"]=int(work["prepared"])+1
		msg+="一捆備料分好了，送到備料架。"
	return _step(true,msg)

static func _warp(work:Dictionary,actor:String) -> Dictionary:
	var loom:Dictionary=work["loom"]
	if bool(loom["active"]):return _step(false,LOOM_BUSY)
	if int(work["prepared"])<1:return _step(false,NO_STOCK)
	if not _join(work,actor):return _step(false,BAD_RECORD)
	work["prepared"]=int(work["prepared"])-1
	work["loom"]={"active":true,"row":0,"mat":int(work["finished"])}
	return _step(true,"你把一捆草上了經線，織架準備好了。")

static func _weave(work:Dictionary,actor:String,row:int,move:String) -> Dictionary:
	var loom:Dictionary=work["loom"]
	if not bool(loom["active"]):return _step(false,LOOM_IDLE)
	var cur:int=int(loom["row"])
	if row<cur:return _step(false,ROW_DONE)
	if row>cur:return _step(false,ROW_AHEAD)
	var year:int=int(work["year"])
	if move!=pattern_move(year,int(loom["mat"]),row):return _step(false,String(WEAVE_HINTS[pattern_move(year,int(loom["mat"]),row)]))
	if not _join(work,actor):return _step(false,BAD_RECORD)
	loom["row"]=cur+1
	var msg:="第 %d 列編好了。"%(cur+1)
	if int(loom["row"])>=ROWS:
		work["loom"]=_loom_blank()
		work["finished"]=int(work["finished"])+1
		for id in work["who"]:
			if not _has_card(work,String(id),year):work["earned"][String(id)]=year
		msg+=MAT_DONE_SUFFIX
	return _step(true,msg)

static func _claim(work:Dictionary,actor:String) -> Dictionary:
	var year:int=int(work["year"])
	if not work["earned"].has(actor):
		if _has_card(work,actor,year):return _step(false,CARD_HAVE)
		if work["who"].has(actor):return _step(false,NOT_DONE)
		return _step(false,NO_PART)
	if not work["cards"].has(actor):work["cards"][actor]=[]
	var years:Array=work["cards"][actor]
	if years.size()>=MAX_CARDS:return _step(false,BAD_RECORD)
	years.append(year)
	work["earned"].erase(actor)
	var first:bool=not work["claimed"].has(actor)
	work["claimed"][actor]=true
	return _step(true,GOT_FIRST if first else GOT_CARD,first)

# ------------------------------------------------------------------ views --

static func _board(raw:Variant,ctx:Dictionary) -> Dictionary:
	if not _shape(raw) or not raw is Dictionary:return _blank(int(ctx["year"]),int(ctx["day"]))
	var rec:=_clean(raw)
	if not rec.is_empty() and int(rec["year"])>int(ctx["year"]):return _blank(int(ctx["year"]),int(ctx["day"]))
	return _roll(rec,int(ctx["year"]),int(ctx["day"]))

static func _line(ctx:Dictionary) -> String:
	if bool(ctx["show"]):return guide_line("show",int(ctx["year"]))
	return guide_line(String(ctx["phase"]),int(ctx["year"]))

static func public_view(raw:Variant,now:Variant) -> Dictionary:
	var ctx:=_ctx(now)
	var rec:=_board(raw,ctx)
	var year:int=int(ctx["year"])
	var loom:Dictionary=rec["loom"]
	var mat:int=int(loom["mat"]) if bool(loom["active"]) else int(rec["finished"])
	var bundle:={}
	if bool(ctx["write"]) and int(rec["prepared"])<MAX_PREPARED:bundle=_bundle_view(year,rec)
	return {"title":TITLE,"phase":String(ctx["phase"]),"year":year,"minute":int(ctx["minute"]),"show":bool(ctx["show"]),
		"can_write":bool(ctx["write"]),"masters":masters(year),"pattern":pattern(year,mat),
		"line":_line(ctx),"show_line":show_line(year),"bundle":bundle,
		"prepared":int(rec["prepared"]),"stack_no":int(rec["stack_no"]),"sorted":int(rec["sorted"]),
		"loom":{"active":bool(loom["active"]),"row":int(loom["row"]),"mat":int(loom["mat"])},
		"finished":int(rec["finished"]),"participants":(rec["who"] as Dictionary).size()}

static func view(raw:Variant,actor:String,now:Variant) -> Dictionary:
	var out:=public_view(raw,now)
	var ctx:=_ctx(now)
	var rec:=_board(raw,ctx)
	var year:int=int(ctx["year"])
	var own:={"phase":String(ctx["phase"]),"participated":false,"earned":false,"card_this_year":false,"cards":[],
		"reward_claimed":false,"can_claim":false}
	if _actor_ok(actor):
		var earned:bool=rec["earned"].has(actor)
		own["participated"]=rec["who"].has(actor) or earned or _has_card(rec,actor,year)
		own["earned"]=earned
		own["card_this_year"]=_has_card(rec,actor,year)
		own["cards"]=(rec["cards"].get(actor,[]) as Array).duplicate()
		own["reward_claimed"]=rec["claimed"].has(actor)
		own["can_claim"]=bool(ctx["write"]) and earned
	out[VIEW_KEY]=own
	for k in own:out[k]=own[k]
	return out
