extends RefCounted
## 原創「坪林・冬茶席」：純主機規則（無節點、無檔案、無亂數、無時鐘；時間由呼叫端傳入）。
##
## 曆法：一年 56 天（零基 DOY）。DOY47（冬 6 日）全天 "invite"；DOY48（冬 7 日）09:00–20:00 "open"
##   （09:00 前仍為 invite），17:00 起茶席秀 watching（有沒有客人都開）；DOY49（冬 8 日）09:00–20:00 "replay"。
## open：共用茶席，每人每年一次成功沖泡（寫入共用圖鑑，匿名）。replay：室內個人沖泡，立即可領。
## 沖泡：extra="brew:<溫度0-2>:<時間0-2>:<茶葉來源0-1>"，來源 0=茶屋提供（免費）、1=已採收的霧竹茶（mist_tea）。
##   配方每年輪轉；兩項都對才成功。錯誤嘗試無效但可免費重試（ok=false、state 不變）。
##   結果多帶 "consume"：成功且來源為 1 時為 "mist_tea"，否則 ""。root 應在 apply 後驗證背包，
##   背包不足就丟棄結果，不寫入 state；足夠才扣 1 個。
## 領取：extra="claim"。open 當日 17:00 起（含收場後到午夜前），需本年共用成功；replay 需本年個人成功。
##   claimed 全域終身一次，跨年保留。
## 技巧（選用）：replay 個人沖泡成功，且與本人共用沖泡來源不同（同條件）→ technique 旗標（終身）。
## 紀錄：{} 有效。{"year","shared":{actor:[t,s,src]},"personal":{actor:[t,s,src]},"claimed":{actor:true},"technique":{actor:true}}
##
## 公開 API：calendar(now) / valid(raw,now=null) / view(raw,actor,now) / shared_view(raw,now) /
##   apply(raw,actor,extra,now) -> {"ok","message","state","reward":bool,"consume":String}
##   temp_answer(year) / steep_answer(year) / brew_extra(year,source) 供測試與 fixture 使用
##   view 欄位：phase,mode,year,minute,watching,can_brew,can_claim,claimed,own_brew,gallery,gallery_count,
##     clues(3),snack,technique。shared_view 不含身分，own_brew=[]、can_*=false、claimed=false。

const KEY:="pinglin_winter_tea"
const ACTION:="pinglin_winter_tea"
const VIEW_KEY:="own_pinglin_winter_tea"
const PUBLIC_KEY:="pinglin_winter_tea_public"
const REWARD:="pinglin_tea_mat"
const TITLE:="坪林・冬茶席"
const CONSUME_ITEM:="mist_tea"

const WEATHER=preload("res://scripts/weather.gd")

const YEAR_DAYS:=56
const DAY_MINUTES:=1440
const INVITE_DAY:=47
const OPEN_DAY:=48
const REPLAY_DAY:=49
const OPEN_MINUTE:=540
const CLOSE_MINUTE:=1200
const SHOW_MINUTE:=1020
const MAX_YEAR:=100000
const MAX_ACTOR_LEN:=128
const MAX_PLAYERS:=4096
const GALLERY_SHOW:=12
const RECORD_KEYS:=["claimed","personal","shared","technique","year"]

const TEMPS:=["低溫","中溫","高溫"]
const STEEPS:=["短短一會兒","一盞茶的工夫","慢慢泡久一點"]
const SNACKS:=["桂花糕","地瓜酥","綠豆椪"]
const TEMP_CLUES:=[
	"茶乾裡多是嫩葉，茶師會等水稍涼再沖。",
	"茶乾捲得鬆，茶師會用溫熱的水慢慢沖開。",
	"這款焙過的茶乾香氣較沉，茶師用熱水帶出焙香。",
]
const STEEP_CLUES:=[
	"沙漏只放短短一會兒，茶湯清亮就該倒出來了。",
	"沙漏放到一半，不急不徐，茶湯金黃剛剛好。",
	"沙漏要放到底，茶葉慢慢舒展，滋味才出得來。",
]
const SNACK_CLUES:=[
	"聞香有一點花香，茶席配桂花糕。",
	"聞香帶一點穀物香，茶席配地瓜酥。",
	"聞香有淡淡焙火香，茶席配綠豆椪。",
]

const BAD_RECORD:="冬茶席的紀錄有問題，請重新載入。"
const BAD_ACTOR:="請重新加入世界再參加冬茶席。"
const BAD_EXTRA:="請重新操作沖茶。"
const FUTURE:="冬茶席的年度比現在還新，請重新載入。"
const NOT_OPEN:="冬茶席在冬 7 日 09:00–20:00 舉行，17:00 起有茶席秀；冬 8 日白天可室內補辦。"
const WRONG:="這壺茶味道不對，再看看茶師的提示，可以免費重泡。"
const ALREADY:="這一輪的茶你已經泡成了。"
const NEED_BREW:="先泡成一壺好茶，才能領取茶席墊。"
const TOO_EARLY:="茶席墊要等 17:00 茶席秀開始才能領。"
const GOT:="你領到了「坪林・冬茶席墊」。"
const CLAIMED:="茶席墊你已經領過了。"
const BREW_OK:="這壺茶泡成了，茶香滿屋。"
const TECHNIQUE:="你換了茶葉來源，泡出同樣的好滋味，領悟了新的沖茶技巧。"

# ------------------------------------------------------------------ calendar --

static func _clock(now:Variant) -> Dictionary:
	var t:float=WEATHER.safe_time(now)
	var day:int=int(WEATHER.day_index(t))
	return {"t":t,"year":floori(float(day)/float(YEAR_DAYS)),"day":day%YEAR_DAYS,"minute":int(fmod(t,float(DAY_MINUTES)))}

static func _phase(day:int,minute:int) -> String:
	if day<INVITE_DAY:return "upcoming"
	if day==INVITE_DAY:return "invite"
	if day==OPEN_DAY:
		if minute<OPEN_MINUTE:return "invite"
		return "open" if minute<CLOSE_MINUTE else "closed"
	if day==REPLAY_DAY and minute>=OPEN_MINUTE and minute<CLOSE_MINUTE:return "replay"
	return "closed"

static func calendar(now:Variant) -> Dictionary:
	var c:=_clock(now)
	return {"phase":_phase(int(c.day),int(c.minute)),"year":int(c.year),"minute":int(c.minute)}

static func _ctx(now:Variant) -> Dictionary:
	var c:=_clock(now)
	var day:int=int(c.day)
	var minute:int=int(c.minute)
	var phase:=_phase(day,minute)
	var open_day:bool=day==OPEN_DAY and minute>=OPEN_MINUTE
	var mode:="none"
	if phase=="open":mode="shared"
	elif phase=="replay":mode="personal"
	var shared_claim:bool=open_day and minute>=SHOW_MINUTE
	return {"c":c,"phase":phase,"mode":mode,"brew":mode!="none",
		"claim":shared_claim or mode=="personal","show_ok":shared_claim,
		"watching":phase=="open" and minute>=SHOW_MINUTE}

# ------------------------------------------------------------------ recipe --

static func temp_answer(year:int) -> int:
	return posmod(year,3)

static func steep_answer(year:int) -> int:
	return posmod(year*2+1,3)

static func brew_extra(year:int,source:int=0) -> String:
	return "brew:%d:%d:%d"%[temp_answer(year),steep_answer(year),source]

static func snack(year:int) -> String:
	return SNACKS[posmod(year,3)]

static func clues(year:int=0) -> Array:
	return [TEMP_CLUES[temp_answer(year)],STEEP_CLUES[steep_answer(year)],SNACK_CLUES[posmod(year,3)]]

# ------------------------------------------------------------------ record --

static func fresh() -> Dictionary:
	return {}

static func _blank_record(year:int) -> Dictionary:
	return {"year":year,"shared":{},"personal":{},"claimed":{},"technique":{}}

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

static func _brew_ok(v:Variant) -> bool:
	if not v is Array or (v as Array).size()!=3:return false
	var a:Array=v
	return _whole(a[0],0,2) and _whole(a[1],0,2) and _whole(a[2],0,1)

static func _shape(raw:Variant) -> bool:
	if not raw is Dictionary:return false
	var d:Dictionary=raw
	if d.is_empty():return true
	if d.size()!=RECORD_KEYS.size():return false
	for k in RECORD_KEYS:
		if not d.has(k):return false
	if not _whole(d["year"],0,MAX_YEAR):return false
	for k in ["shared","personal","claimed","technique"]:
		if not d[k] is Dictionary or (d[k] as Dictionary).size()>MAX_PLAYERS:return false
	for k in ["shared","personal"]:
		for id in d[k]:
			if not _actor_ok(id) or not _brew_ok(d[k][id]):return false
	for k in ["claimed","technique"]:
		for id in d[k]:
			if not _actor_ok(id) or d[k][id]!=true:return false
	return true

## now 為 null 只驗結構；給 now 時，年度比現在新的紀錄無效。
static func valid(raw:Variant,now:Variant=null) -> bool:
	if not _shape(raw):return false
	if now==null:return true
	var d:Dictionary=raw
	return d.is_empty() or int(d["year"])<=int(_clock(now).year)

static func _roll(work:Dictionary,year:int) -> void:
	work["year"]=year
	work["shared"]={}
	work["personal"]={}

static func _norm(a:Array) -> Array:
	return [int(a[0]),int(a[1]),int(a[2])]

# ------------------------------------------------------------------ action --

static func _fail(message:String,state:Dictionary) -> Dictionary:
	return {"ok":false,"message":message,"state":state,"reward":false,"consume":""}

static func _step(ok:bool,message:String,reward:bool=false,consume:String="") -> Dictionary:
	return {"ok":ok,"message":message,"reward":reward,"consume":consume}

static func _digit(s:String,hi:int) -> int:
	if not s.is_valid_int():return -1
	var i:int=s.to_int()
	return i if i>=0 and i<=hi and str(i)==s else -1

## 解析 "brew:t:s:src"；不合法回 []。root 可用來預先得知來源。
static func parse_brew(extra:String) -> Array:
	var p:PackedStringArray=extra.split(":")
	if p.size()!=4 or p[0]!="brew":return []
	var t:=_digit(p[1],2)
	var s:=_digit(p[2],2)
	var src:=_digit(p[3],1)
	if t<0 or s<0 or src<0:return []
	return [t,s,src]

static func apply(raw:Variant,actor:String,extra:String,now:Variant) -> Dictionary:
	var before:Dictionary={}
	if raw is Dictionary:before=(raw as Dictionary).duplicate(true)
	if not _shape(raw):return _fail(BAD_RECORD,before)
	if not _actor_ok(actor):return _fail(BAD_ACTOR,before)
	var ctx:=_ctx(now)
	var year:int=int((ctx.c as Dictionary).year)
	var work:Dictionary=before.duplicate(true)
	if work.is_empty():work=_blank_record(year)
	elif int(work["year"])>year:return _fail(FUTURE,before)
	elif int(work["year"])<year:_roll(work,year)
	var res:Dictionary
	if extra=="claim":res=_claim(work,actor,ctx)
	else:
		var b:=parse_brew(extra)
		if b.is_empty():return _fail(BAD_EXTRA,before)
		res=_brew(work,actor,ctx,b,year)
	if not bool(res["ok"]):return _fail(String(res["message"]),before)
	if not _shape(work):return _fail(BAD_RECORD,before)
	return {"ok":true,"message":String(res["message"]),"state":work,"reward":bool(res["reward"]),"consume":String(res["consume"])}

static func _brew(work:Dictionary,actor:String,ctx:Dictionary,b:Array,year:int) -> Dictionary:
	if not bool(ctx["brew"]):return _step(false,NOT_OPEN)
	var personal:bool=String(ctx["mode"])=="personal"
	var book:Dictionary=work["personal"] if personal else work["shared"]
	if book.has(actor):return _step(false,ALREADY)
	if int(b[0])!=temp_answer(year) or int(b[1])!=steep_answer(year):return _step(false,WRONG)
	if book.size()>=MAX_PLAYERS:return _step(false,BAD_RECORD)
	book[actor]=_norm(b)
	var msg:=BREW_OK
	if personal and (work["shared"] as Dictionary).has(actor):
		var other:Array=work["shared"][actor]
		if int(other[2])!=int(b[2]):
			var tech:Dictionary=work["technique"]
			if not tech.has(actor):
				if tech.size()>=MAX_PLAYERS:return _step(false,BAD_RECORD)
				tech[actor]=true
				msg=TECHNIQUE
	return _step(true,msg,false,CONSUME_ITEM if int(b[2])==1 else "")

static func _claim(work:Dictionary,actor:String,ctx:Dictionary) -> Dictionary:
	if not bool(ctx["claim"]):return _step(false,TOO_EARLY if String(ctx["phase"])=="open" else NOT_OPEN)
	var claimed:Dictionary=work["claimed"]
	if claimed.has(actor):return _step(false,CLAIMED)
	var personal:bool=String(ctx["mode"])=="personal"
	var book:Dictionary=work["personal"] if personal else work["shared"]
	if not book.has(actor):return _step(false,NEED_BREW)
	if claimed.size()>=MAX_PLAYERS:return _step(false,BAD_RECORD)
	claimed[actor]=true
	return _step(true,GOT,true)

# ------------------------------------------------------------------ views --

static func _gallery(work:Dictionary,year:int,ctx:Dictionary) -> Array:
	var out:Array=[]
	if String(ctx.phase)=="upcoming" or String(ctx.phase)=="invite" or work.is_empty() or int(work["year"])!=year:return out
	var brews:Array=work.shared.values()
	for index in range(maxi(0,brews.size()-GALLERY_SHOW),brews.size()):
		out.append({"party":index+1,"source":int(brews[index][2])})
	return out

static func shared_view(raw:Variant,now:Variant) -> Dictionary:
	var ctx:=_ctx(now)
	var c:Dictionary=ctx.c
	var year:int=int(c.year)
	var work:Dictionary=raw if _shape(raw) and raw is Dictionary else {}
	var count:=0
	if not work.is_empty() and int(work["year"])==year:count=(work["shared"] as Dictionary).size()
	return {"phase":String(ctx.phase),"mode":String(ctx.mode),"year":year,"minute":int(c.minute),
		"watching":bool(ctx.watching),"can_brew":false,"can_claim":false,"claimed":false,
		"own_brew":[],"gallery":_gallery(work,year,ctx),"gallery_count":count,
		"clues":clues(year),"snack":snack(year),"technique":false}

static func view(raw:Variant,actor:String,now:Variant) -> Dictionary:
	var out:Dictionary=shared_view(raw,now)
	var ctx:=_ctx(now)
	var year:int=int(out["year"])
	var work:Dictionary=raw if _shape(raw) and raw is Dictionary else {}
	if not _actor_ok(actor):return out
	var aligned:bool=not work.is_empty() and int(work["year"])==year
	var personal:bool=String(ctx.mode)=="personal"
	var own:Array=[]
	if aligned:
		var book:Dictionary=work["personal"] if personal else work["shared"]
		if book.has(actor):own=_norm(book[actor])
	var claimed:bool=not work.is_empty() and (work["claimed"] as Dictionary).has(actor)
	out["own_brew"]=own
	out["claimed"]=claimed
	out["technique"]=not work.is_empty() and (work["technique"] as Dictionary).has(actor)
	out["can_brew"]=bool(ctx.brew) and own.is_empty()
	out["can_claim"]=bool(ctx.claim) and not own.is_empty() and not claimed
	return out
