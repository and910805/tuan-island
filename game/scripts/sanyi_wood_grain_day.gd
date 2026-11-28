extends RefCounted
## 原創「苗栗三義・木紋工坊日」：純主機規則（無節點、無檔案、無亂數、無時鐘；時間由 World 傳入）。
## 規劃書 s19-festival-next-local：工坊桌備有練習木片，玩家先看木紋走向、選刀路，再蓋上自己的窗牌；
## 傍晚把窗牌掛上公共展示架；隔年換師傅與圖案。這裡只有規則，接駁、地圖與 UI 之後由 World 轉接。
##
## 故事用字：三義以木雕聞名、鎮上有木雕博物館（規劃書所附鄉公所來源）。其餘（師傅、工坊、顏色、居民對話）全是原創虛構。
##
## ---------------------------------------------------------------- 曆法 --
## 一季 14 天、一年 56 天；year 從 1 起算，day 為年內第幾天（0 起算）。秋 1 日 = 第 28 天。
## 日期獨立保留（不與任何既有節慶的正場日重疊，與其他活動各自運作）：
##   INVITE_DAY  = 30（秋 3 日）  只寄請帖，不能動手。
##   MAIN_DAY    = 31（秋 4 日）  10:00–20:00 "open"；17:00 起傍晚展示（show），可掛窗牌。
##   CATCHUP_DAY = 33（秋 6 日）  10:00–17:00 "catchup"，選擇性補做；全程可刻、蓋、掛，沒有計時。
## 秋 4 日沒有其他活動正場（與秋收展邀請日、新社花市補做日同日）。補做日與秋收展補展、
## 東港邀請日同日，屬刻意允許的重疊，只是補做時段。望安修繕日的日期隨風而定，無法排除重疊，本模組不依賴它。
## 其餘時間 "closed"；秋 3 日以前 "upcoming"；秋 4 日 10:00 前仍 "invite"。
## calendar(now) -> {"year","phase"}；phase：upcoming / invite / open / catchup / closed。
##
## ---------------------------------------------------------------- 流程 --
## 每位玩家（token）每年一塊窗牌，三個動作，每次 apply 只做一個：
##   carve（工作桌）arg = DIRS 之一：依木片上看得見的紋路線索選刀路。選錯只回友善提示，record 不變，
##                  可無限重試、沒有計時、沒有次數限制。
##   stamp（蓋章桌）arg = "free" | "wood" | "plank"：免費原木色不扣物品，單人可完成；
##                  "wood"（邊料）或 "plank"（木板）二選一，各 1 份，換不同的顏色（既有物品 id）。
##   hang （展示架）arg = ""：把蓋好章的窗牌掛上去。open 日 17:00 起，或 catchup 時段內任何時刻。
## 師傅與圖案每年輪替（odd 年 樟伯／水波紋，even 年 桐姨／年輪紋），各有一組 BANK_SIZE 條線索。
## 玩家看到哪一條線索由 clue_index(year, made) 決定（made = 終身已掛的窗牌數），所以跨年、跨師傅都看到不同的題。
## 每人每年只能掛一塊；同一天或同一年再做都被拒絕（SAME_DAY / YEAR_DONE）。兩位玩家各掛各的，互不干擾，
## 展示架是各自窗牌的集合（不是共用狀態）。終身第一次掛窗牌才有 REWARD，之後只留紀錄。
##
## ---------------------------------------------------------------- 紀錄 --
## record = {"plaques":{token:plaque},"history":{token:[plaque,...]},"made":{token:int}}；fresh() 回空紀錄。
##   plaque = {"year","day","teacher","clue","carved","stain","hung"}；stain "" 表示還沒蓋章。
##   history 只收「已掛」的舊年窗牌，新到舊、最多 MAX_HISTORY 筆；made 是終身已掛數（不受 history 上限影響）。
## valid(raw) 檢查嚴格結構（JSON 讀回的整數浮點可以）；normalize(raw) 回整數欄位的新 record（先 valid）。
## within_clock(raw, now)：任何窗牌年度都不能比 now 新。純函式永遠不改傳入的 raw。
##
## ---------------------------------------------------------------- 給 World／UI 的轉接 API --
## apply(raw, token, now, verb, arg="") -> {"ok","message","record","consume":String,"give":Dictionary}
##   ok=false：record 為正規化後的原紀錄（沒有任何改變），consume=""、give={}。
##   consume："" 或 "wood"／"plank"（成功的 stamp 才會有）。World 要先扣 1 個，扣不到就不要 commit record。
##   give：第一次 hang 成功時 {"item":REWARD,"count":1}，否則 {}。World 先確認背包有位子再 commit
##        （否則下次 hang 會因已掛而失敗）；REWARD 是新物品 id，整合時才登記。本模組不寫背包。
## 地點與距離：本模組完全不檢查區域、座標或距離。World 要先確認所選區域 == REGION，且玩家在
##   SITES_BY_VERB[verb] 對應控制點的觸及範圍內，才呼叫 apply；規則只看時間與紀錄。
## view(raw, token, now) -> 該 token 自己的畫面資料，另含 VIEW_KEY 一份相同的副本；不含他人身分。
##   clue.grain 是木片上畫出來的紋路方向（UI 依它畫線）；choices 是可選刀路。can_* 旗標已含時段判斷。
## public_view(raw, now) -> 公共展示架（只有數量與匿名樣品，沒有任何 token）。

const WEATHER=preload("res://scripts/weather.gd")

const KEY:="sanyi_wood_grain_day"
const ACTION:="sanyi_wood_grain_day"
const VIEW_KEY:="own_sanyi_wood_grain_day"
const JOURNAL_KEY:="own_sanyi_wood_grain_journal"
const PUBLIC_KEY:="sanyi_wood_grain_day_public"
const REGION:="sanyi"
const TITLE:="苗栗三義・木紋工坊日"
const REWARD:="sanyi_window_plaque"
const REWARD_NAME:="三義木紋窗牌"

const VERBS:=["carve","stamp","hang"]
const SITES_BY_VERB:={"carve":"bench","stamp":"stamp_table","hang":"gallery"}
const SITE_LABELS:={"bench":"木紋工坊","stamp_table":"工坊蓋章處","gallery":"窗牌展示架"}

const YEAR_DAYS:=56
const INVITE_DAY:=30
const MAIN_DAY:=31
const CATCHUP_DAY:=33
const OPEN_MINUTE:=600
const CLOSE_MINUTE:=1200
const GALLERY_MINUTE:=1020
const CATCHUP_OPEN:=600
const CATCHUP_CLOSE:=1020
const DAY_MINUTES:=1440

const MAX_YEAR:=100000
const MAX_PLAYERS:=4096
const MAX_HISTORY:=8
const MAX_MADE:=100000
const MAX_ACTOR_LEN:=128
const GALLERY_LIMIT:=12
const RECORD_KEYS:=["history","made","plaques"]
const PLAQUE_KEYS:=["carved","clue","day","hung","stain","teacher","year"]

const DIRS:=["horizontal","vertical","rising"]
const DIR_NAMES:={"horizontal":"橫向刀路","vertical":"直向刀路","rising":"斜向右上刀路"}
const STAIN_ARGS:=["free","wood","plank"]
const EXTRAS:=["wood","plank"]
const STAIN_BY_ARG:={"free":"natural","wood":"scrap_brown","plank":"board_ink"}
const STAIN_NAMES:={"natural":"原木本色","scrap_brown":"邊料茶褐","board_ink":"木板深墨"}

const TEACHERS:=[
	{"id":"camphor_uncle","name":"樟伯","pattern":"ripple"},
	{"id":"paulownia_aunt","name":"桐姨","pattern":"ring"}]
const PATTERN_NAMES:={"ripple":"水波紋","ring":"年輪紋"}
const BANK_SIZE:=3
## 每位師傅一組線索；組內三條各指向不同刀路，兩位師傅同一格的答案也不同。
const BANKS:={
	"camphor_uncle":[
		{"dir":"horizontal","text":"木片上的紋路像平靜的水面，一條一條橫著躺。"},
		{"dir":"rising","text":"木片上的紋路從左下慢慢爬向右上，像一道小斜坡。"},
		{"dir":"vertical","text":"木片上的紋路由上往下，一條條直直立著。"}],
	"paulownia_aunt":[
		{"dir":"vertical","text":"木片的紋路像一圈圈往外長的環，這一面剛好是直直的條紋。"},
		{"dir":"horizontal","text":"這面紋路淺淺的，像年輪被切開後橫過的線。"},
		{"dir":"rising","text":"紋路從左下斜著往右上走，像年輪邊緣的弧線。"}]}
const RESIDENT_LINES:={
	"ripple":["這塊像池面的水波，我認得。","一圈接一圈，是樟伯教的水波紋。"],
	"ring":["年輪紋，一圈圈都是時間。","桐姨今年教的圖樣，我認得。"]}

const BAD_VERB:="請重新操作木紋工坊。"
const BAD_TOKEN:="請重新加入世界再參加木紋工坊日。"
const BAD_RECORD:="木紋工坊日的紀錄有問題，請重新載入。"
const FUTURE:="木紋工坊日的紀錄比現在還新，請重新載入。"
const BAD_ARG:="這個動作不需要多餘的選項。"
const BAD_DIR:="請從三種刀路裡選一個。"
const BAD_STAIN:="請選免費原木色，或加一份邊料、一塊木板。"
const NOT_OPEN:="木紋工坊日在秋 4 日 10:00–20:00，17:00 起傍晚展示；秋 6 日 10:00–17:00 可補做。"
const NO_GALLERY:="傍晚 17:00 起才能掛上展示架，先慢慢蓋章或等一等。"
const NEED_CARVE:="先到工作桌看木紋，選好刀路。"
const NEED_STAMP:="先到蓋章桌替窗牌上色蓋章。"
const ALREADY_CARVED:="刀路已經刻好了，去蓋章桌蓋上你的印記。"
const ALREADY_STAMPED:="窗牌已經蓋好章了，傍晚掛上展示架。"
const SAME_DAY:="今天的窗牌你已經掛好了，到展示架慢慢逛吧。"
const YEAR_DONE:="今年的窗牌你已經掛好了，明年換新師傅再來。"

# ------------------------------------------------------------------ calendar --

static func _clock(now:Variant) -> Dictionary:
	var t:float=WEATHER.safe_time(now)
	var day:int=int(WEATHER.day_index(t))
	return {"year":floori(float(day)/float(YEAR_DAYS))+1,"day":day%YEAR_DAYS,"minute":int(fmod(t,float(DAY_MINUTES)))}

static func _phase(day:int,minute:int) -> String:
	if day<INVITE_DAY:return "upcoming"
	if day==INVITE_DAY:return "invite"
	if day==MAIN_DAY:
		if minute<OPEN_MINUTE:return "invite"
		return "open" if minute<CLOSE_MINUTE else "closed"
	if day==CATCHUP_DAY and minute>=CATCHUP_OPEN and minute<CATCHUP_CLOSE:return "catchup"
	return "closed"

static func calendar(now:Variant) -> Dictionary:
	var c:=_clock(now)
	return {"year":int(c.year),"phase":_phase(int(c.day),int(c.minute))}

static func _ctx(now:Variant) -> Dictionary:
	var c:=_clock(now)
	var minute:int=int(c.minute)
	var phase:=_phase(int(c.day),minute)
	var show:bool=phase=="open" and minute>=GALLERY_MINUTE
	return {"year":int(c.year),"day":int(c.day),"minute":minute,"phase":phase,
		"write":phase=="open" or phase=="catchup","show":show,"gallery":show or phase=="catchup"}

# ------------------------------------------------------------------ teachers / clues --

static func teacher_for_year(year:int) -> Dictionary:
	return (TEACHERS[posmod(year-1,TEACHERS.size())] as Dictionary).duplicate()

static func _teacher_by_id(id:String) -> Dictionary:
	for t in TEACHERS:
		if String(t["id"])==id:return (t as Dictionary).duplicate()
	return {}

## made = 這位玩家終身已掛的窗牌數。
static func clue_index(year:int,made:int) -> int:
	return posmod(year+made,BANK_SIZE)

static func clue(year:int,index:int) -> Dictionary:
	var t:=teacher_for_year(year)
	var bank:Array=BANKS[String(t["id"])]
	var i:int=posmod(index,bank.size())
	var e:Dictionary=bank[i]
	return {"index":i,"grain":String(e["dir"]),"text":String(e["text"])}

static func resident_line(pattern:String,index:int) -> String:
	var lines:Array=RESIDENT_LINES.get(pattern,RESIDENT_LINES["ripple"])
	return String(lines[posmod(index,lines.size())])

static func guide_line(phase:String,year:int) -> String:
	var t:=teacher_for_year(year)
	match phase:
		"upcoming":return "三義以木雕聞名，秋天來木紋工坊看今年的師傅教什麼圖樣。"
		"invite":return "秋 4 日 10:00 工坊開桌：先看木紋、再選刀路，做一塊自己的窗牌。"
		"open":return "%s今年教%s：先看木片上的紋路，再選刀路，選錯了可以再試。"%[t["name"],PATTERN_NAMES[t["pattern"]]]
		"show":return "窗牌都掛上展示架了，慢慢看，居民會說出認得的圖樣。"
		"catchup":return "今天補做：一個人也能刻紋、蓋章、掛上一塊窗牌。"
	return "木紋工坊日結束了，明年換師傅和新圖樣再來。"

# ------------------------------------------------------------------ record --

static func fresh() -> Dictionary:
	return {"plaques":{},"history":{},"made":{}}

static func _blank_plaque(year:int,day:int,made:int) -> Dictionary:
	return {"year":year,"day":day,"teacher":String(teacher_for_year(year)["id"]),"clue":clue_index(year,made),
		"carved":false,"stain":"","hung":false}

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

static func _plaque_valid(p:Variant) -> bool:
	if not p is Dictionary:return false
	var d:Dictionary=p
	if d.size()!=PLAQUE_KEYS.size():return false
	for k in PLAQUE_KEYS:
		if not d.has(k):return false
	if not _whole(d["year"],1,MAX_YEAR) or not _whole(d["day"],0,YEAR_DAYS-1) or not _whole(d["clue"],0,BANK_SIZE-1):return false
	if not d["carved"] is bool or not d["hung"] is bool or not d["stain"] is String or not d["teacher"] is String:return false
	if String(d["teacher"])!=String(teacher_for_year(int(d["year"]))["id"]):return false
	var stain:String=d["stain"]
	if stain!="" and (not STAIN_NAMES.has(stain) or not bool(d["carved"])):return false
	return not bool(d["hung"]) or stain!=""

## 嚴格結構檢查；JSON 讀回的整數浮點可接受。
static func valid(raw:Variant) -> bool:
	if not raw is Dictionary:return false
	var d:Dictionary=raw
	if d.size()!=RECORD_KEYS.size():return false
	for k in RECORD_KEYS:
		if not d.has(k) or not d[k] is Dictionary or (d[k] as Dictionary).size()>MAX_PLAYERS:return false
	var plaques:Dictionary=d["plaques"]
	var history:Dictionary=d["history"]
	var made:Dictionary=d["made"]
	for t in plaques:
		if not _actor_ok(t) or not _plaque_valid(plaques[t]):return false
	for t in made:
		if not plaques.has(t) or not _whole(made[t],1,MAX_MADE):return false
	for t in history:
		if not plaques.has(t) or not history[t] is Array:return false
		var cards:Array=history[t]
		if cards.is_empty() or cards.size()>MAX_HISTORY:return false
		var ceiling:int=int(plaques[t]["year"])
		for card in cards:
			if not _plaque_valid(card) or not bool(card["hung"]) or int(card["year"])>=ceiling:return false
			ceiling=int(card["year"])
	for t in plaques:
		var owed:int=int(bool(plaques[t]["hung"]))
		if history.has(t):owed+=(history[t] as Array).size()
		if owed>0 and int(made.get(t,0))<owed:return false
	return true

static func _norm_plaque(p:Dictionary) -> Dictionary:
	return {"year":int(p["year"]),"day":int(p["day"]),"teacher":String(p["teacher"]),"clue":int(p["clue"]),
		"carved":bool(p["carved"]),"stain":String(p["stain"]),"hung":bool(p["hung"])}

## 轉成整數欄位的新 record（valid 之後呼叫）；不改傳入的 raw。
static func normalize(raw:Dictionary) -> Dictionary:
	var out:=fresh()
	for t in raw["plaques"]:out["plaques"][String(t)]=_norm_plaque(raw["plaques"][t])
	for t in raw["made"]:out["made"][String(t)]=int(raw["made"][t])
	for t in raw["history"]:
		var cards:Array=[]
		for card in raw["history"][t]:cards.append(_norm_plaque(card))
		out["history"][String(t)]=cards
	return out

static func _within_year(rec:Dictionary,year:int) -> bool:
	for t in rec["plaques"]:
		if int(rec["plaques"][t]["year"])>year:return false
	return true

## 存檔時鐘檢查：任何窗牌的年度都不能比 now 新。
static func within_clock(raw:Dictionary,now:Variant) -> bool:
	return _within_year(raw,int(_clock(now).year))

# ------------------------------------------------------------------ action --

static func _fail(message:String,record:Dictionary) -> Dictionary:
	return {"ok":false,"message":message,"record":record,"consume":"","give":{}}

static func _no(message:String) -> Dictionary:
	return {"ok":false,"message":message}

static func _yes(message:String,consume:String="",give:Dictionary={}) -> Dictionary:
	return {"ok":true,"message":message,"consume":consume,"give":give}

static func apply(raw:Variant,token:String,now:Variant,verb:String,arg:String="") -> Dictionary:
	if not valid(raw):
		return _fail(BAD_RECORD,(raw as Dictionary).duplicate(true) if raw is Dictionary else fresh())
	var work:=normalize(raw as Dictionary)
	var snapshot:=work.duplicate(true)
	if not VERBS.has(verb):return _fail(BAD_VERB,snapshot)
	if not _actor_ok(token):return _fail(BAD_TOKEN,snapshot)
	var plaques:Dictionary=work["plaques"]
	if not plaques.has(token) and plaques.size()>=MAX_PLAYERS:return _fail(BAD_RECORD,snapshot)
	var ctx:=_ctx(now)
	var year:int=int(ctx["year"])
	if not _within_year(work,year):return _fail(FUTURE,snapshot)
	if not bool(ctx["write"]):return _fail(NOT_OPEN,snapshot)
	var made:int=int((work["made"] as Dictionary).get(token,0))
	var existing:Variant=plaques.get(token)
	var renewed:bool=true
	var plaque:Dictionary={}
	if existing is Dictionary and int(existing["year"])==year:
		renewed=false
		plaque=existing
	else:
		plaque=_blank_plaque(year,int(ctx["day"]),made)
	var res:Dictionary
	match verb:
		"carve":res=_carve(plaque,arg,ctx)
		"stamp":res=_stamp(plaque,arg,ctx)
		_:res=_hang(work,token,plaque,arg,ctx)
	if not bool(res["ok"]):return _fail(String(res["message"]),snapshot)
	if renewed and existing is Dictionary and bool(existing["hung"]):_archive(work,token,existing)
	plaques[token]=plaque
	if not valid(work):return _fail(BAD_RECORD,snapshot)
	return {"ok":true,"message":String(res["message"]),"record":work,"consume":String(res["consume"]),"give":res["give"]}

static func _archive(work:Dictionary,token:String,card:Dictionary) -> void:
	var cards:Array=[]
	var old:Variant=(work["history"] as Dictionary).get(token)
	if old is Array:cards=(old as Array).duplicate(true)
	cards.push_front(card.duplicate(true))
	work["history"][token]=cards.slice(0,MAX_HISTORY)

## 已掛的窗牌：同一天回 SAME_DAY，不同天回 YEAR_DONE；還沒掛回 ""。
static func _done_message(plaque:Dictionary,ctx:Dictionary) -> String:
	if not bool(plaque["hung"]):return ""
	return SAME_DAY if int(plaque["day"])==int(ctx["day"]) else YEAR_DONE

static func _carve(plaque:Dictionary,arg:String,ctx:Dictionary) -> Dictionary:
	if not DIRS.has(arg):return _no(BAD_DIR)
	var done:=_done_message(plaque,ctx)
	if done!="":return _no(done)
	if bool(plaque["carved"]):return _no(ALREADY_CARVED)
	var c:=clue(int(plaque["year"]),int(plaque["clue"]))
	if arg!=String(c["grain"]):
		return _no("刀路和木紋不同向，刀會卡住。再看一次木片：%s"%String(c["text"]))
	plaque["carved"]=true
	plaque["day"]=int(ctx["day"])
	var t:=_teacher_by_id(String(plaque["teacher"]))
	return _yes("%s點點頭：刀順著紋路走，木屑捲得很漂亮。"%String(t["name"]))

static func _stamp(plaque:Dictionary,arg:String,ctx:Dictionary) -> Dictionary:
	if not STAIN_ARGS.has(arg):return _no(BAD_STAIN)
	var done:=_done_message(plaque,ctx)
	if done!="":return _no(done)
	if not bool(plaque["carved"]):return _no(NEED_CARVE)
	if String(plaque["stain"])!="":return _no(ALREADY_STAMPED)
	var stain:String=STAIN_BY_ARG[arg]
	plaque["stain"]=stain
	plaque["day"]=int(ctx["day"])
	return _yes("你用%s蓋上了自己的印記。"%String(STAIN_NAMES[stain]),"" if arg=="free" else arg)

static func _hang(work:Dictionary,token:String,plaque:Dictionary,arg:String,ctx:Dictionary) -> Dictionary:
	if not arg.is_empty():return _no(BAD_ARG)
	var done:=_done_message(plaque,ctx)
	if done!="":return _no(done)
	if not bool(plaque["carved"]):return _no(NEED_CARVE)
	if String(plaque["stain"])=="":return _no(NEED_STAMP)
	if not bool(ctx["gallery"]):return _no(NO_GALLERY)
	var made:Dictionary=work["made"]
	var n:int=int(made.get(token,0))
	if n>=MAX_MADE:return _no(BAD_RECORD)
	plaque["hung"]=true
	plaque["day"]=int(ctx["day"])
	made[token]=n+1
	if n==0:
		return _yes("你把窗牌掛上展示架，領到「%s」。"%REWARD_NAME,"",{"item":REWARD,"count":1})
	return _yes("你把今年的窗牌掛上展示架。")

# ------------------------------------------------------------------ views --

static func _board(raw:Variant,ctx:Dictionary) -> Dictionary:
	if not valid(raw):return fresh()
	var rec:Dictionary=raw
	return rec if _within_year(rec,int(ctx["year"])) else fresh()

static func _card_view(p:Dictionary) -> Dictionary:
	var t:=_teacher_by_id(String(p["teacher"]))
	var pattern:String=String(t.get("pattern","ripple"))
	return {"year":int(p["year"]),"teacher":String(p["teacher"]),"teacher_name":String(t.get("name","")),
		"pattern":pattern,"pattern_name":String(PATTERN_NAMES[pattern]),
		"stain":String(p["stain"]),"stain_name":String(STAIN_NAMES.get(p["stain"],"")),"clue":int(p["clue"])}

## 該 token 已掛的窗牌，新到舊（含今年已掛的那塊）。
static func _history(rec:Dictionary,token:String) -> Array:
	var out:Array=[]
	var latest:Variant=(rec["plaques"] as Dictionary).get(token)
	if latest is Dictionary and bool(latest["hung"]):out.append(_card_view(latest))
	var old:Variant=(rec["history"] as Dictionary).get(token)
	if old is Array:
		for card in old:out.append(_card_view(card))
	return out

## The host has already validated its saved record. Read only the holder's plaques.
static func journal(record:Dictionary,actor:String) -> Dictionary:
	var made:=int(record.get("made",{}).get(actor,0))
	if made<=0:return {}
	return {"made":made,"history":_history(record,actor)}

static func public_view(raw:Variant,now:Variant) -> Dictionary:
	var ctx:=_ctx(now)
	return _gallery_view(_board(raw,ctx),ctx)

static func _gallery_view(rec:Dictionary,ctx:Dictionary) -> Dictionary:
	var year:int=int(ctx["year"])
	var t:=teacher_for_year(year)
	var shelf:Array=[]
	var hung:int=0
	for token in rec["plaques"]:
		var p:Dictionary=rec["plaques"][token]
		if int(p["year"])!=year or not bool(p["hung"]):continue
		hung+=1
		if shelf.size()<GALLERY_LIMIT:
			var card:=_card_view(p)
			card["line"]=resident_line(String(card["pattern"]),shelf.size())
			shelf.append({"teacher_name":card["teacher_name"],"pattern":card["pattern"],"pattern_name":card["pattern_name"],
				"stain":card["stain"],"stain_name":card["stain_name"],"line":card["line"]})
	var line:=guide_line("show" if bool(ctx["show"]) else String(ctx["phase"]),year)
	return {"title":TITLE,"phase":String(ctx["phase"]),"year":year,"minute":int(ctx["minute"]),
		"can_write":bool(ctx["write"]),"show":bool(ctx["show"]),"gallery_open":bool(ctx["gallery"]),
		"teacher":String(t["id"]),"teacher_name":String(t["name"]),"pattern":String(t["pattern"]),
		"pattern_name":String(PATTERN_NAMES[t["pattern"]]),"line":line,
		"gallery":shelf,"hung_count":hung}

static func view(raw:Variant,token:String,now:Variant) -> Dictionary:
	var ctx:=_ctx(now)
	var rec:=_board(raw,ctx)
	var out:=_gallery_view(rec,ctx)
	var year:int=int(ctx["year"])
	var valid_token:bool=_actor_ok(token)
	var made:int=int((rec["made"] as Dictionary).get(token,0)) if valid_token else 0
	var plaque:Dictionary=_blank_plaque(year,int(ctx["day"]),made)
	var stored:Variant=(rec["plaques"] as Dictionary).get(token) if valid_token else null
	if stored is Dictionary and int(stored["year"])==year:plaque=stored
	var live:bool=bool(ctx["write"]) and valid_token
	var hung:bool=bool(plaque["hung"])
	var carved:bool=bool(plaque["carved"])
	var stained:bool=String(plaque["stain"])!=""
	var own:={"carved":carved,"stain":String(plaque["stain"]),"stain_name":String(STAIN_NAMES.get(plaque["stain"],"")),
		"hung":hung,"hung_today":hung and int(plaque["day"])==int(ctx["day"]),"made":made,"reward_claimed":made>0,
		"clue":clue(year,int(plaque["clue"])),"choices":DIRS.duplicate(),"choice_names":DIR_NAMES.duplicate(),
		"stain_args":STAIN_ARGS.duplicate(),"extras":EXTRAS.duplicate(),
		"can_carve":live and not hung and not carved,
		"can_stamp":live and carved and not stained and not hung,
		"can_hang":live and stained and not hung and bool(ctx["gallery"]),
		"history":_history(rec,token) if valid_token else []}
	out[VIEW_KEY]=own
	for k in own:out[k]=own[k]
	return out
