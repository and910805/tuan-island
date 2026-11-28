extends RefCounted
## 原創「府城七夕祝福小街」：純主機規則（無節點、無檔案、無亂數、無時鐘；時間由 World 傳入）。
## 規劃書：糰糰島原創小巷（虛構），傍晚 17:30 有一場可看可不看的虛構小演出；
## 訪客不用準備任何東西也能站在旁邊看。只有規則，接駁、地圖與 UI 之後由 World 轉接。
##
## 故事用字：小巷、少年角色與台詞全是原創虛構；不重現、不互動模擬任何真實儀式，
## 也不斷言任何有爭議的由來。EVIDENCE 只是日後手札（journal）背景用的出處，不在遊戲內引述原文。
##
## ---------------------------------------------------------------- 曆法 --
## 一季 14 天、一年 56 天；year 從 1 起算，day 為年內第幾天（0 起算）。夏 1 日 = 第 14 天。
##   INVITE_DAY  = 26（夏 13 日）只寄請帖。
##   MAIN_DAY    = 27（夏 14 日）15:00–21:30 "open"；17:30–18:30 小演出（show）。
##   CATCHUP_DAY = 28（秋 1 日） 10:00–17:00 "catchup"，只補選紙或茶，沒有演出。
## 此日期避開其他活動的正場，
## 望安七夕星夜（第 20 天，補放 21–22）完全不動。只與燈塔補放（第 27 天 08:00–17:00 的個人補辦）
## 在 15:00–17:00 重疊，補放不影響本活動。秋 1 日可照常參加其他地區的活動。
## calendar(now) -> {"year","phase"}；phase：upcoming / invite / open / catchup / closed。
##
## ---------------------------------------------------------------- 流程 --
## 每位玩家（token）每年一張卡，三個動作，每次 apply 只做一個：
##   paper（紙桌）arg = COLORS 之一：拿免費紙、選顏色折一份祝福。
##   tea  （茶席）arg = ""：帶走一杯現場免費的茶。
##          paper 與 tea 二選一（每年一次），open 日只能在 17:30 小演出前選；catchup 全程可選。
##   watch（小舞台）arg = ""：17:30–18:30 看小演出；不需任何準備，也不需先選紙或茶。
## 全部免費，consume 永遠是 ""。紀念品 REWARD 只在「終身第一次」選紙或茶時由 give 回傳；
## kept 記在同一份 record 內，World 要先確認背包有位子再 commit（否則下次還會再給一次）。
## 規則不寫背包，不重複發放。
## 主角每年輪替（odd 年 小棠／想開小茶席，even 年 阿澄／想當折紙老師）；
## 前一年的主角每次回來都會說一段具體近況（follow_up），不論有沒有比賽或選擇。
## episode(year) 是 3 拍短段落（人物像／茶桌／祝福），給日後選配的小場景用；trail 是個人回顧紀錄。
##
## ---------------------------------------------------------------- 紀錄 --
## record = {"cards":{token:card},"history":{token:[card,...]},"kept":{token:year}}；fresh() 回空紀錄。
##   card = {"year","day","pick","color","watched"}；pick "" | "paper" | "tea"；color 只有 paper 才有。
##   history 只收做過事（有選或有看）的舊年卡，新到舊、最多 MAX_HISTORY 筆。
## valid / normalize / within_clock 同其他規則：嚴格結構，整數浮點可接受，純函式不改傳入的 raw。
## apply(...) -> {"ok","message","record","consume":"","give":Dictionary}；失敗時 record 為原紀錄。
## 地點與距離：本模組不檢查區域或座標，World 要先確認區域 == REGION 且玩家在 SITES_BY_VERB 控制點範圍內。

const WEATHER=preload("res://scripts/weather.gd")

const KEY:="fucheng_qixi_day"
const ACTION:="fucheng_qixi_day"
const VIEW_KEY:="own_fucheng_qixi_day"
const JOURNAL_KEY:="own_fucheng_qixi_journal"
const PUBLIC_KEY:="fucheng_qixi_day_public"
const REGION:="fucheng"
const TITLE:="府城七夕祝福小街"
const REWARD:="fucheng_qixi_blessing"
const REWARD_NAME:="府城七夕小祝福"
const EVIDENCE:={"source":"臺南市政府文化局出版品：做十六歲","url":"https://publications.culture.tainan.gov.tw/index.php?did=613&id=622&inter=publication","use":"journal_context_only"}

const VERBS:=["paper","tea","watch"]
const SITES_BY_VERB:={"paper":"paper","tea":"tea","watch":"stage"}
const SITE_LABELS:={"guide":"小街引路人","paper":"祝福紙桌","tea":"免費茶席","stage":"巷口小舞台"}

const YEAR_DAYS:=56
const INVITE_DAY:=26
const MAIN_DAY:=27
const CATCHUP_DAY:=28
const OPEN_MINUTE:=900
const CLOSE_MINUTE:=1290
const SCENE_MINUTE:=1050
const SCENE_END:=1110
const CATCHUP_OPEN:=600
const CATCHUP_CLOSE:=1020
const DAY_MINUTES:=1440

const MAX_YEAR:=100000
const MAX_PLAYERS:=4096
const MAX_HISTORY:=8
const MAX_ACTOR_LEN:=128
const RECORD_KEYS:=["cards","history","kept"]
const CARD_KEYS:=["color","day","pick","watched","year"]

const COLORS:=["peach","jade","gold","indigo"]
const COLOR_NAMES:={"peach":"桃粉","jade":"玉綠","gold":"暖金","indigo":"靛藍"}
const PICKS:=["paper","tea"]

const PROTAGONISTS:=[
	{"id":"xiaotang","name":"小棠","aspiration":"想在巷口開一張小茶席"},
	{"id":"acheng","name":"阿澄","aspiration":"想當教大家折紙的老師"}]
## 3 拍短段落：人物像、茶桌、祝福。全是原創虛構。
const EPISODES:={
	"xiaotang":[
		{"beat":"portrait","text":"小棠站在巷口燈籠下，袖口沾著一點茶葉，說今年想把茶席擺得更穩。"},
		{"beat":"tea_table","text":"茶席上五只小杯排成一列，她一杯一杯倒到同樣高。"},
		{"beat":"blessing","text":"鄰居把折好的紙放在杯邊，她笑著說：先喝茶，再慢慢長大。"}],
	"acheng":[
		{"beat":"portrait","text":"阿澄坐在窗邊折紙，指尖還有昨晚練習留下的細痕。"},
		{"beat":"tea_table","text":"她把折好的紙星放在茶桌角落，讓路過的人自己挑顏色。"},
		{"beat":"blessing","text":"她說祝福不用很大，折得整齊、送得出去就好。"}]}
## 前一年主角的具體近況；依年份輪流取，與有沒有比賽或選擇無關。
const FOLLOWUPS:={
	"xiaotang":["小棠把去年的茶單抄成小卡，這個月已經在巷口泡了三壺。","小棠學會看水溫，現在每個週末幫茶席燒第一壺水。"],
	"acheng":["阿澄去年的紙星被貼在巷口布告欄，她正在教小朋友折第一顆。","阿澄把折紙步驟畫成三格小圖，貼在紙桌旁。"]}

const BAD_VERB:="請重新操作祝福小街。"
const BAD_TOKEN:="請重新加入世界再參加祝福小街。"
const BAD_RECORD:="祝福小街的紀錄有問題，請重新載入。"
const FUTURE:="祝福小街的紀錄比現在還新，請重新載入。"
const BAD_ARG:="這個動作不需要多餘的選項。"
const BAD_COLOR:="請從桃粉、玉綠、暖金、靛藍裡選一色。"
const NOT_OPEN:="祝福小街在夏 14 日 15:00–21:30，17:30 有小演出；秋 1 日 10:00–17:00 可補選紙或茶。"
const PICK_CLOSED:="小演出開始了，選紙或茶的時間過了，留下來看看吧。"
const ALREADY_PICKED:="今年你已經選過紙或茶了，一人一份，明年再來。"
const NO_SCENE:="17:30 小演出才開始，先逛逛小街。"
const NO_SCENE_CATCHUP:="補做日沒有小演出，只能選紙或茶。"
const SCENE_OVER:="今天的小演出已經結束了。"
const ALREADY_WATCHED:="今年的小演出你已經看過了。"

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
	var show:bool=phase=="open" and minute>=SCENE_MINUTE and minute<SCENE_END
	var pick_open:bool=(phase=="open" and minute<SCENE_MINUTE) or phase=="catchup"
	return {"year":int(c.year),"day":int(c.day),"minute":minute,"phase":phase,
		"write":phase=="open" or phase=="catchup","show":show,"pick_open":pick_open}

# ------------------------------------------------------------------ protagonists --

static func protagonist_for_year(year:int) -> Dictionary:
	return (PROTAGONISTS[posmod(year-1,PROTAGONISTS.size())] as Dictionary).duplicate()

static func _protagonist_by_id(id:String) -> Dictionary:
	for p in PROTAGONISTS:
		if String(p["id"])==id:return (p as Dictionary).duplicate()
	return {}

## 3 拍短段落（人物像／茶桌／祝福）。
static func episode(year:int) -> Array:
	var p:=protagonist_for_year(year)
	return (EPISODES[String(p["id"])] as Array).duplicate(true)

## 前一年主角在今年的近況；第 1 年沒有前一年。與玩家有沒有做任何事無關。
static func follow_up(year:int) -> Dictionary:
	if year<=1:return {"has":false}
	var p:=protagonist_for_year(year-1)
	var lines:Array=FOLLOWUPS[String(p["id"])]
	var i:int=posmod(floori(float(year-2)/2.0),lines.size())
	return {"has":true,"from":String(p["id"]),"name":String(p["name"]),"text":String(lines[i])}

static func guide_line(phase:String,year:int) -> String:
	var p:=protagonist_for_year(year)
	match phase:
		"upcoming":return "夏天快到七夕了，小巷要掛紙燈，來看看今年的少年。"
		"invite":return "夏 14 日 15:00 小街開張。來折一份祝福，或替備桌的家人端杯茶。"
		"open":return "%s今年%s。到紙桌折祝福，或替備桌的家人端茶，選一樣就好。"%[p["name"],p["aspiration"]]
		"show":return "17:30 小演出開始了，不用準備，站在旁邊看就好。"
		"catchup":return "今天開放補做。紙桌還能折祝福，茶席也需要人幫忙端茶。"
	return "祝福小街收攤了，明年換另一位少年再來。"

# ------------------------------------------------------------------ record --

static func fresh() -> Dictionary:
	return {"cards":{},"history":{},"kept":{}}

static func _blank_card(year:int,day:int) -> Dictionary:
	return {"year":year,"day":day,"pick":"","color":"","watched":false}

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

static func _card_valid(c:Variant) -> bool:
	if not c is Dictionary:return false
	var d:Dictionary=c
	if d.size()!=CARD_KEYS.size():return false
	for k in CARD_KEYS:
		if not d.has(k):return false
	if not _whole(d["year"],1,MAX_YEAR) or not _whole(d["day"],0,YEAR_DAYS-1):return false
	if not d["pick"] is String or not d["color"] is String or not d["watched"] is bool:return false
	var pick:String=d["pick"]
	var color:String=d["color"]
	if pick!="" and not PICKS.has(pick):return false
	if pick=="paper":return COLOR_NAMES.has(color)
	return color==""

static func valid(raw:Variant) -> bool:
	if not raw is Dictionary:return false
	var d:Dictionary=raw
	if d.size()!=RECORD_KEYS.size():return false
	for k in RECORD_KEYS:
		if not d.has(k) or not d[k] is Dictionary or (d[k] as Dictionary).size()>MAX_PLAYERS:return false
	var cards:Dictionary=d["cards"]
	var history:Dictionary=d["history"]
	var kept:Dictionary=d["kept"]
	for t in cards:
		if not _actor_ok(t) or not _card_valid(cards[t]):return false
	for t in history:
		if not cards.has(t) or not history[t] is Array:return false
		var old:Array=history[t]
		if old.is_empty() or old.size()>MAX_HISTORY:return false
		var ceiling:int=int(cards[t]["year"])
		for c in old:
			if not _card_valid(c) or int(c["year"])>=ceiling:return false
			if String(c["pick"])=="" and not bool(c["watched"]):return false
			ceiling=int(c["year"])
	for t in kept:
		if not cards.has(t) or not _whole(kept[t],1,MAX_YEAR):return false
		if not _kept_backed(cards[t],history.get(t),int(kept[t])):return false
	return true

## kept 年份不能比目前卡新；若就是目前這一年，卡必須真的選過紙或茶。
## 更早的年份可能已被 MAX_HISTORY 擠出歷史，所以不要求歷史卡仍在。
static func _kept_backed(card:Dictionary,_old:Variant,year:int) -> bool:
	var cy:int=int(card["year"])
	if year>cy:return false
	return year<cy or String(card["pick"])!=""

static func _norm_card(c:Dictionary) -> Dictionary:
	return {"year":int(c["year"]),"day":int(c["day"]),"pick":String(c["pick"]),"color":String(c["color"]),"watched":bool(c["watched"])}

static func normalize(raw:Dictionary) -> Dictionary:
	var out:=fresh()
	for t in raw["cards"]:out["cards"][String(t)]=_norm_card(raw["cards"][t])
	for t in raw["kept"]:out["kept"][String(t)]=int(raw["kept"][t])
	for t in raw["history"]:
		var old:Array=[]
		for c in raw["history"][t]:old.append(_norm_card(c))
		out["history"][String(t)]=old
	return out

static func _within_year(rec:Dictionary,year:int) -> bool:
	for t in rec["cards"]:
		if int(rec["cards"][t]["year"])>year:return false
	return true

static func within_clock(raw:Dictionary,now:Variant) -> bool:
	return _within_year(raw,int(_clock(now).year))

# ------------------------------------------------------------------ action --

static func _fail(message:String,record:Dictionary) -> Dictionary:
	return {"ok":false,"message":message,"record":record,"consume":"","give":{}}

static func _no(message:String) -> Dictionary:
	return {"ok":false,"message":message}

static func _yes(message:String,give:Dictionary={}) -> Dictionary:
	return {"ok":true,"message":message,"give":give}

static func apply(raw:Variant,token:String,now:Variant,verb:String,arg:String="") -> Dictionary:
	if not valid(raw):
		return _fail(BAD_RECORD,(raw as Dictionary).duplicate(true) if raw is Dictionary else fresh())
	var work:=normalize(raw as Dictionary)
	var snapshot:=work.duplicate(true)
	if not VERBS.has(verb):return _fail(BAD_VERB,snapshot)
	if not _actor_ok(token):return _fail(BAD_TOKEN,snapshot)
	var cards:Dictionary=work["cards"]
	if not cards.has(token) and cards.size()>=MAX_PLAYERS:return _fail(BAD_RECORD,snapshot)
	var ctx:=_ctx(now)
	var year:int=int(ctx["year"])
	if not _within_year(work,year):return _fail(FUTURE,snapshot)
	if not bool(ctx["write"]):return _fail(NOT_OPEN,snapshot)
	var existing:Variant=cards.get(token)
	var renewed:bool=true
	var card:Dictionary={}
	if existing is Dictionary and int(existing["year"])==year:
		renewed=false
		card=existing
	else:
		card=_blank_card(year,int(ctx["day"]))
	var res:Dictionary
	if verb=="watch":res=_watch(card,arg,ctx)
	else:res=_pick(work,token,card,verb,arg,ctx)
	if not bool(res["ok"]):return _fail(String(res["message"]),snapshot)
	if renewed and existing is Dictionary and (String(existing["pick"])!="" or bool(existing["watched"])):_archive(work,token,existing)
	cards[token]=card
	if not valid(work):return _fail(BAD_RECORD,snapshot)
	return {"ok":true,"message":String(res["message"]),"record":work,"consume":"","give":res["give"]}

static func _archive(work:Dictionary,token:String,card:Dictionary) -> void:
	var old:Array=[]
	var prev:Variant=(work["history"] as Dictionary).get(token)
	if prev is Array:old=(prev as Array).duplicate(true)
	old.push_front(card.duplicate(true))
	work["history"][token]=old.slice(0,MAX_HISTORY)

static func _pick(work:Dictionary,token:String,card:Dictionary,verb:String,arg:String,ctx:Dictionary) -> Dictionary:
	if verb=="paper":
		if not COLOR_NAMES.has(arg):return _no(BAD_COLOR)
	elif not arg.is_empty():return _no(BAD_ARG)
	if String(card["pick"])!="":return _no(ALREADY_PICKED)
	if not bool(ctx["pick_open"]):return _no(PICK_CLOSED)
	card["pick"]=verb
	card["color"]=arg if verb=="paper" else ""
	card["day"]=int(ctx["day"])
	var p:=protagonist_for_year(int(card["year"]))
	var text:String
	if verb=="paper":text="你用免費的紙和%s色折好一份祝福，%s笑著收下。"%[String(COLOR_NAMES[arg]),String(p["name"])]
	else:text="你把一杯茶端給正在擺桌的家人。%s笑著替你也倒了一杯。"%String(p["name"])
	var kept:Dictionary=work["kept"]
	if kept.has(token):return _yes(text)
	kept[token]=int(card["year"])
	return _yes(text+"領到「%s」。"%REWARD_NAME,{"item":REWARD,"count":1})

static func _watch(card:Dictionary,arg:String,ctx:Dictionary) -> Dictionary:
	if not arg.is_empty():return _no(BAD_ARG)
	if String(ctx["phase"])=="catchup":return _no(NO_SCENE_CATCHUP)
	var minute:int=int(ctx["minute"])
	if minute<SCENE_MINUTE:return _no(NO_SCENE)
	if minute>=SCENE_END:return _no(SCENE_OVER)
	if bool(card["watched"]):return _no(ALREADY_WATCHED)
	card["watched"]=true
	card["day"]=int(ctx["day"])
	return _yes("你站在小舞台旁，看完了今年的小演出。")

# ------------------------------------------------------------------ views --

static func _board(raw:Variant,ctx:Dictionary) -> Dictionary:
	if not valid(raw):return fresh()
	var rec:Dictionary=raw
	return rec if _within_year(rec,int(ctx["year"])) else fresh()

static func trail_line(card:Dictionary) -> String:
	var p:=protagonist_for_year(int(card["year"]))
	var did:String
	match String(card["pick"]):
		"paper":did="折了%s色祝福"%String(COLOR_NAMES.get(card["color"],""))
		"tea":did="端茶給備桌的家人"
		_:did="站著看完小演出"
	if String(card["pick"])!="" and bool(card["watched"]):did+="，也看了小演出"
	return "第 %d 年・%s（%s）：你%s。"%[int(card["year"]),String(p["name"]),String(p["aspiration"]),did]

static func _trail_entry(card:Dictionary) -> Dictionary:
	var p:=protagonist_for_year(int(card["year"]))
	return {"year":int(card["year"]),"protagonist":String(p["id"]),"protagonist_name":String(p["name"]),
		"pick":String(card["pick"]),"color":String(card["color"]),"color_name":String(COLOR_NAMES.get(card["color"],"")),
		"watched":bool(card["watched"]),"line":trail_line(card)}

## 該 token 做過事的卡，新到舊（含今年），最多 MAX_HISTORY+1 筆。
static func _trail(rec:Dictionary,token:String) -> Array:
	var out:Array=[]
	var cur:Variant=(rec["cards"] as Dictionary).get(token)
	if cur is Dictionary and (String(cur["pick"])!="" or bool(cur["watched"])):out.append(_trail_entry(cur))
	var old:Variant=(rec["history"] as Dictionary).get(token)
	if old is Array:
		for c in old:out.append(_trail_entry(c))
	return out

## Host has validated its saved record. Reads only the holder's cards.
static func journal(record:Dictionary,actor:String) -> Dictionary:
	var trail:=_trail(record,actor)
	if trail.is_empty():return {}
	return {"trail":trail,"kept":(record.get("kept",{}) as Dictionary).has(actor),"evidence":EVIDENCE.duplicate()}

static func public_view(raw:Variant,now:Variant) -> Dictionary:
	var ctx:=_ctx(now)
	return _public(_board(raw,ctx),ctx)

static func _public(rec:Dictionary,ctx:Dictionary) -> Dictionary:
	var year:int=int(ctx["year"])
	var p:=protagonist_for_year(year)
	var papers:=0
	var teas:=0
	var watchers:=0
	for t in rec["cards"]:
		var c:Dictionary=rec["cards"][t]
		if int(c["year"])!=year:continue
		if String(c["pick"])=="paper":papers+=1
		elif String(c["pick"])=="tea":teas+=1
		if bool(c["watched"]):watchers+=1
	var phase:String="show" if bool(ctx["show"]) else String(ctx["phase"])
	return {"title":TITLE,"phase":String(ctx["phase"]),"year":year,"minute":int(ctx["minute"]),
		"can_write":bool(ctx["write"]),"show":bool(ctx["show"]),"pick_open":bool(ctx["pick_open"]),
		"protagonist":String(p["id"]),"protagonist_name":String(p["name"]),"aspiration":String(p["aspiration"]),
		"follow_up":follow_up(year),"line":guide_line(phase,year),
		"papers":papers,"teas":teas,"watchers":watchers}

static func view(raw:Variant,token:String,now:Variant) -> Dictionary:
	var ctx:=_ctx(now)
	var rec:=_board(raw,ctx)
	var out:=_public(rec,ctx)
	var year:int=int(ctx["year"])
	var ok_token:bool=_actor_ok(token)
	var card:Dictionary=_blank_card(year,int(ctx["day"]))
	var stored:Variant=(rec["cards"] as Dictionary).get(token) if ok_token else null
	if stored is Dictionary and int(stored["year"])==year:card=stored
	var live:bool=bool(ctx["write"]) and ok_token
	var picked:bool=String(card["pick"])!=""
	var watched:bool=bool(card["watched"])
	var own:={"pick":String(card["pick"]),"color":String(card["color"]),"color_name":String(COLOR_NAMES.get(card["color"],"")),
		"watched":watched,"reward_claimed":ok_token and (rec["kept"] as Dictionary).has(token),
		"colors":COLORS.duplicate(),"color_names":COLOR_NAMES.duplicate(),
		"can_paper":live and not picked and bool(ctx["pick_open"]),
		"can_tea":live and not picked and bool(ctx["pick_open"]),
		"can_watch":live and not watched and bool(ctx["show"]),
		"episode":episode(year) if bool(ctx["show"]) or watched else [],
		"trail":_trail(rec,token) if ok_token else []}
	out[VIEW_KEY]=own
	for k in own:out[k]=own[k]
	return out
