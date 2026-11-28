extends RefCounted
## 新社・香菇與花市（第 19 章）：純玩法規則（無節點、無檔案、無亂數、無時鐘；時間由呼叫端傳入）。
##
## ── 年與日 ─────────────────────────────────────────────────────────────
##   一年 = 56 天；year 從 1 起算；day-of-year（0 起算）= 世界日 % 56。
##   INVITE_DAY=28（秋 1）邀請；OPEN_FIRST..OPEN_LAST=29..30（秋 2–3）每天 OPEN_MINUTE(540)..
##   CLOSE_MINUTE(1080) 開市；REPLAY_FIRST..REPLAY_LAST=31..34（秋 4–7）補辦（整天）。
##   calendar(now) -> {"phase","year"}；phase：upcoming / invite / open / replay / closed。
##   只有 open、replay 能 pick / submit。「限定攤位」的位置限制由 World 負責，本檔不處理。
##
## ── 玩法 ───────────────────────────────────────────────────────────────
##   三個攤位 mushrooms / fruit / flowers，每攤各有 2 種樣品，免費挑 1 種代表。
##   送出前可隨時改選（再 pick 同一攤即可）；不消耗背包物品。
##   pick 的 arg = "<category>:<sample_id>"；submit 的 arg 必須是空字串。
##   submit：三攤都選好才能送出；在市集籃桌一次定案，依組合給一句簡短回饋，並留下當年一張
##   私人插畫回憶卡（history）。每年只能送出一次，沒有失敗結局。
##   補辦期間保留尚未送出的籃子；跨年後選擇歸零，舊年度的回憶卡獨立保留在 history。
##
## ── 狀態（每位玩家一份）─────────────────────────────────────────────────
##   {"key":KEY,"actor":String,"era":ERA,"year":int,"choices":{category:id},"submitted":bool,
##    "feedback":String,"history":[{"year","choices","feedback","memory"}]}
##   year=0 且 actor="" 是空白狀態（fresh）。apply 檢查 key / actor / era / 年度是否過期。
## ── apply(raw, actor, verb, arg, now) -> {"ok","message","state","finished"}
##   失敗時 state 為原本內容（不變）。
## ── view(raw, actor, now) -> Dictionary（VIEW_KEY）
##   phase, year, choices, samples, submitted, feedback, history, can_pick, can_submit。

const WEATHER=preload("res://scripts/weather.gd")

const KEY:="xinshe_flower_market"
const ACTION:="xinshe_flower_market"
const VIEW_KEY:="own_xinshe_flower_market"
const ERA:=1
const INVITE_DAY:=28
const OPEN_FIRST:=29
const OPEN_LAST:=30
const REPLAY_FIRST:=31
const REPLAY_LAST:=34
const OPEN_MINUTE:=540
const CLOSE_MINUTE:=1080
const MAX_YEAR:=100000
const VERBS:=["pick","submit"]
const CATEGORIES:=["mushrooms","fruit","flowers"]
const SAMPLES:={
	"mushrooms":[
		{"id":"thick_cap","name":"厚肉香菇","note":"傘厚肉實，燉湯、燜煮都耐得住。"},
		{"id":"crackle_cap","name":"花菇","note":"傘面裂出白色花紋，香氣濃，適合烤著吃。"},
	],
	"fruit":[
		{"id":"grape","name":"葡萄","note":"一串串掛著，酸甜清爽，顏色深亮。"},
		{"id":"persimmon","name":"柿子","note":"橘紅圓潤，咬下去甜而軟。"},
	],
	"flowers":[
		{"id":"oncidium","name":"文心蘭","note":"黃色小花成串，像一群輕輕擺動的舞者。"},
		{"id":"lily","name":"百合","note":"花大瓣白，香味很遠就聞得到。"},
	],
}
## 回饋依三選一組合（蘑菇 / 水果 / 花各 0 或 1 → 8 種）。
const FEEDBACKS:=[
	"厚實的香菇配葡萄與文心蘭，籃子裡又穩又輕快，攤主笑著點點頭。",
	"厚實的香菇配葡萄與百合，清香裡帶點端莊，像一桌待客的好菜。",
	"厚實的香菇、柿子和文心蘭放在一起，橘黃一片，看了就暖和。",
	"厚實的香菇、柿子與百合，樸實又大方，很適合送給長輩。",
	"花菇配葡萄與文心蘭，香氣和花影熱熱鬧鬧，攤位前多了好幾個人停下來看。",
	"花菇配葡萄與百合，濃香、酸甜和花香層層疊疊，籃桌邊的人都說好特別。",
	"花菇、柿子與文心蘭，一籃子的秋天顏色，攤主說這組最有節慶味。",
	"花菇、柿子與百合，沉穩的香氣讓人想早點回家煮一鍋湯。",
]
const MEMORY_PREFIX:="xinshe_flower_market_memory_"
const RECORD_KEYS:=["actor","choices","era","feedback","history","key","submitted","year"]
const CARD_KEYS:=["choices","feedback","memory","year"]

const BAD_VERB:="請重新操作花市籃桌。"
const BAD_ACTOR:="請重新加入世界再逛新社花市。"
const BAD_STATE:="花市的紀錄有問題，請重新載入。"
const STALE:="花市的紀錄比現在還新或版本不符，請重新載入。"
const NOT_OPEN:="新社花市在秋 1 日邀請，秋 2–3 日 9:00–18:00 開市，秋 4–7 日補辦。"
const BAD_ARG:="這個動作不需要多餘的選項。"
const BAD_PICK:="請用「攤位:樣品」的格式挑選。"
const BAD_CATEGORY:="這裡只有香菇、水果和花三個攤位。"
const BAD_SAMPLE:="這個攤位沒有這種樣品。"
const ALREADY:="今年的花市籃子已經送出了，明年再來挑新的。"
const NOT_COMPLETE:="三個攤位都挑好代表，才能到籃桌送出。還差 %d 個。"

# ------------------------------------------------------------------ calendar --

static func _clock(now:Variant) -> Dictionary:
	var t:=WEATHER.safe_time(now)
	var day:=int(WEATHER.day_index(t))
	var year_days:=WEATHER.DAYS_PER_SEASON*WEATHER.SEASONS.size()
	return {"year":floori(float(day)/float(year_days))+1,"day":day%year_days,"minute":int(fmod(t,WEATHER.DAY_SECONDS))}

static func _phase(day:int,minute:int) -> String:
	if day<INVITE_DAY:return "upcoming"
	if day==INVITE_DAY:return "invite"
	if day>=OPEN_FIRST and day<=OPEN_LAST:
		return "open" if minute>=OPEN_MINUTE and minute<CLOSE_MINUTE else "closed"
	if day>=REPLAY_FIRST and day<=REPLAY_LAST:return "replay"
	return "closed"

static func calendar(now:Variant) -> Dictionary:
	var c:=_clock(now)
	return {"phase":_phase(int(c.day),int(c.minute)),"year":int(c.year)}

static func _active(phase:String) -> bool:
	return phase=="open" or phase=="replay"

# ------------------------------------------------------------------ samples --

static func samples() -> Dictionary:
	return SAMPLES.duplicate(true)

static func _has_sample(category:String,id:String) -> bool:
	if not SAMPLES.has(category):return false
	for s:Dictionary in SAMPLES[category]:
		if s["id"]==id:return true
	return false

static func _sample_index(category:String,id:String) -> int:
	var list:Array=SAMPLES[category]
	for i in list.size():
		if list[i]["id"]==id:return i
	return 0

## 三選一組合的回饋；選擇不完整時回傳 ""。
static func feedback_for(choices:Dictionary) -> String:
	var bits:=0
	for c:String in CATEGORIES:
		var id:Variant=choices.get(c)
		if not id is String or not _has_sample(c,id):return ""
		bits=bits*2+_sample_index(c,id)
	return FEEDBACKS[bits]

# ------------------------------------------------------------------ state --

static func fresh(actor:String="") -> Dictionary:
	return {"key":KEY,"actor":actor,"era":ERA,"year":0,"choices":{},"submitted":false,"feedback":"","history":[]}

static func _whole(v:Variant,lo:float,hi:float) -> bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v)>=lo and float(v)<=hi and floorf(float(v))==float(v)

static func _choices_ok(raw:Variant,full:bool) -> bool:
	if not raw is Dictionary:return false
	if full and raw.size()!=CATEGORIES.size():return false
	for c in raw:
		if not c is String or not raw[c] is String or not _has_sample(c,raw[c]):return false
	return true

static func memory_id(year:int) -> String:
	return MEMORY_PREFIX+str(year)

## Exact-shape check（JSON 讀回的整數浮點可接受）。
static func valid(raw:Variant) -> bool:
	if not raw is Dictionary or raw.size()!=RECORD_KEYS.size():return false
	for k:String in RECORD_KEYS:
		if not raw.has(k):return false
	if raw["key"]!=KEY or not _whole(raw["era"],ERA,ERA):return false
	if not raw["actor"] is String or not _whole(raw["year"],0,MAX_YEAR):return false
	var year:=int(raw["year"])
	if not raw["submitted"] is bool or not raw["feedback"] is String:return false
	if not _choices_ok(raw["choices"],false):return false
	if not raw["history"] is Array:return false
	if year==0:
		return raw["actor"]=="" and raw["choices"].is_empty() and not raw["submitted"] \
			and raw["feedback"]=="" and raw["history"].is_empty()
	if raw["actor"]=="":return false
	var last:=0
	for card:Variant in raw["history"]:
		if not card is Dictionary or card.size()!=CARD_KEYS.size():return false
		for k:String in CARD_KEYS:
			if not card.has(k):return false
		if not _whole(card["year"],1,year):return false
		var y:=int(card["year"])
		if y<=last:return false
		last=y
		if not _choices_ok(card["choices"],true):return false
		if card["feedback"]!=feedback_for(card["choices"]) or card["memory"]!=memory_id(y):return false
	if raw["submitted"]:
		if last!=year or raw["choices"]!=(raw["history"][raw["history"].size()-1] as Dictionary)["choices"]:return false
		return raw["feedback"]==feedback_for(raw["choices"])
	return raw["feedback"]=="" and last<year

## JSON 讀回的整數浮點轉成 int 的乾淨副本（valid 之後呼叫）。
static func _clean(raw:Dictionary) -> Dictionary:
	var work:=raw.duplicate(true)
	work["era"]=int(work["era"])
	work["year"]=int(work["year"])
	for card:Dictionary in work["history"]:card["year"]=int(card["year"])
	return work

## 存檔時鐘檢查：紀錄的年度不能比存檔時間新。
static func within_clock(raw:Dictionary,now:Variant) -> bool:
	return int(raw.get("year",0))<=int(_clock(now).year)

# ------------------------------------------------------------------ action --

static func _fail(message:String,state:Dictionary) -> Dictionary:
	return {"ok":false,"message":message,"state":state,"finished":false}

static func apply(raw:Dictionary,actor:String,verb:String,arg:String,now:Variant) -> Dictionary:
	var kept:Dictionary=raw.duplicate(true)
	if verb not in VERBS:return _fail(BAD_VERB,kept)
	if actor.is_empty():return _fail(BAD_ACTOR,kept)
	var work:Dictionary
	if raw.is_empty():
		work=fresh(actor)
		kept=fresh(actor)
	else:
		if not valid(raw):return _fail(BAD_STATE,kept)
		work=_clean(raw)
		if work["year"]>0 and work["actor"]!=actor:return _fail(BAD_ACTOR,kept)
	var c:=_clock(now)
	var cy:=int(c.year)
	if int(work["year"])>cy:return _fail(STALE,kept)
	if not _active(_phase(int(c.day),int(c.minute))):return _fail(NOT_OPEN,kept)
	if int(work["year"])<cy:
		work["actor"]=actor
		work["year"]=cy
		work["choices"]={}
		work["submitted"]=false
		work["feedback"]=""
	var result:Dictionary=_pick(work,arg) if verb=="pick" else _submit(work,arg)
	if not result.get("ok",false):return _fail(str(result.message),kept)
	result["state"]=work
	return result

static func _pick(work:Dictionary,arg:String) -> Dictionary:
	var parts:=arg.split(":")
	if parts.size()!=2:return {"ok":false,"message":BAD_PICK}
	var category:=parts[0]
	var id:=parts[1]
	if not SAMPLES.has(category):return {"ok":false,"message":BAD_CATEGORY}
	if not _has_sample(category,id):return {"ok":false,"message":BAD_SAMPLE}
	if work["submitted"]:return {"ok":false,"message":ALREADY}
	work["choices"][category]=id
	var label:=str(SAMPLES[category][_sample_index(category,id)]["name"])
	return {"ok":true,"message":"挑了%s當代表，送出前還可以改。"%label,"finished":false}

static func _submit(work:Dictionary,arg:String) -> Dictionary:
	if not arg.is_empty():return {"ok":false,"message":BAD_ARG}
	if work["submitted"]:return {"ok":false,"message":ALREADY}
	var missing:=0
	for c:String in CATEGORIES:
		if not work["choices"].has(c):missing+=1
	if missing>0:return {"ok":false,"message":NOT_COMPLETE%missing}
	var text:=feedback_for(work["choices"])
	work["submitted"]=true
	work["feedback"]=text
	work["history"].append({"year":int(work["year"]),"choices":(work["choices"] as Dictionary).duplicate(),
		"feedback":text,"memory":memory_id(int(work["year"]))})
	return {"ok":true,"message":text+"（留下一張花市回憶卡）","finished":true}

# ------------------------------------------------------------------ view --

static func view(raw:Variant,actor:String,now:Variant) -> Dictionary:
	var c:=_clock(now)
	var cy:=int(c.year)
	var phase:=_phase(int(c.day),int(c.minute))
	var work:Dictionary=fresh(actor)
	if raw is Dictionary and valid(raw):
		var cleaned:=_clean(raw)
		if (cleaned["year"]==0 or cleaned["actor"]==actor) and int(cleaned["year"])<=cy:work=cleaned
	var current:=int(work["year"])==cy
	var submitted:=current and bool(work["submitted"])
	var can_act:=_active(phase) and not actor.is_empty() and not submitted
	var choices:Dictionary=(work["choices"] as Dictionary).duplicate() if current else {}
	return {
		"phase":phase,"year":cy,"choices":choices,"samples":samples(),
		"submitted":submitted,"feedback":str(work["feedback"]) if current else "",
		"history":(work["history"] as Array).duplicate(true),
		"can_pick":can_act,"can_submit":can_act and choices.size()==CATEGORIES.size(),
	}
