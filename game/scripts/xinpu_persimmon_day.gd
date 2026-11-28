extends RefCounted
## 原創第 19 章「新埔・柿餅曬秋日」：純主機規則（無節點、無檔案、無亂數、無時鐘；時間與雨天由呼叫端傳入）。
##
## 曆法（Weather：一季 14 天、一年 56 天；年份從 1 起算）：
##   秋 10 日（第 37 天）INVITE_DAY 全天 "invite"。
##   秋 11 日（第 38 天）09:00–21:00 "open"（09:00 前仍 "invite"）；18:00（SHOW_MINUTE）起為試吃（watching）。
##   秋 12 日（第 39 天）09:00–17:00 "replay"（補做）。其餘 "closed"；秋 10 日以前 "upcoming"。
##
## 一份「單一共同柿餅板」（每年從空白開始，全服共用）：三盤柿子，每盤狀態
##   0 生柿 → 1 已備（挑揀削皮）→ 2 上曬架（風向正確的架）→ 3 進雨棚。
##   雨棚從「已備」或「在架上」都能進，不會鎖死。晴天的「在架上」算備妥；雨天（rainy）時濕架不算，必須進雨棚。
##   三盤都備妥的那一刻，板子 done，所有「動過手」的參與者（且今年還沒收卡）取得本年資格（earned）。
##   板子完成後，若有尚未得資格的新人動手（prep），板子清空重來（資格與卡片保留）—— 板子可重複使用，
##   單人也能自己完成：雨天或補做日 prep×3 → shelter×3 → claim。
##   已有資格或已收卡的人在完成的板上重複動手會被拒絕（不改狀態）。
## 私人卡片：每位玩家每年一張「柿餅曬秋卡」（claim 後收進 cards，跨年保留）；
##   終身第一次領卡同時得到 REWARD「新埔柿餅籃」（reward=true），之後的年度卡 reward=false。
## 風向：每盤柿子每年有固定的風向（wind(year,tray)，三盤各不同，每年輪轉），公開在 public_view.winds。
##   dry 的 arg 可為 "0".."2"（自動掛到正確的架）或 "0:east"（指定架：east/south/west，錯架會被拒絕且不鎖死）。
##
## 紀錄：{} 有效。{"year","trays":[3],"who":{actor:true},"done":bool,"earned":{actor:year},
##   "cards":{actor:[year…]},"claimed":{actor:true}}（純 JSON 型別，整數值可為 int/float；輸出一律 int）。
##   公開視圖不含任何身分 token（只有數量）。
##
## 公開 API：
##   calendar(now) -> {"year","phase"}
##   valid(raw, now=null) -> bool
##   state_of(raw, now) -> Dictionary（當年乾淨紀錄；無效回 {}）
##   apply(raw, actor, verb, arg, now, rainy=false) -> {"ok","message","state","reward"}（失敗時 state 為原紀錄副本）
##   view(raw, actor, now, rainy=false) / public_view(raw, now, rainy=false)
##   site_of(verb) -> String；in_reach(pos:Vector2, site) -> bool；in_bounds(cell) -> bool（World 做位置檢查用）
##
## 各角色（地點）的關卡（位置由 World 以 SITE_CELLS 中心 ±REACH 檢查）與固定台詞：
##   guide  導覽阿婆：不寫入。各階段台詞見 GUIDE_LINES。
##   prep   削皮桌  verb "prep" arg "0".."2"：open 18:00 前或 replay；該盤為生柿。
##          成功："你把第 N 盤柿子挑好、削皮，整齊放上竹盤。"（N=1..3）
##   racks  曬架    verb "dry" arg "i" 或 "i:dir"：open 18:00 前或 replay，且不下雨；該盤為已備。
##          成功："第 N 盤掛上DIR風的曬架，柿子慢慢收糖。"　錯架："風不是從這邊吹來的，看看公告牌上的風向再掛。"
##          下雨："下雨了，曬架是濕的，把柿子搬進雨棚吧。"
##   shelter 雨棚   verb "shelter" arg "i"：（open 且下雨，至 21:00）或 replay；該盤為已備或在架上。
##          成功："第 N 盤搬進雨棚，柿子不怕淋雨。"　不下雨："今天沒有下雨，雨棚用不到，把柿子掛上曬架吧。"
##   table  曬桌    verb "claim" arg ""：open（任何時間）或 replay；需有本年資格。
##          首次終身："你領到了「柿餅曬秋卡」和「新埔柿餅籃」。" 之後："你把今年的柿餅曬秋卡收進收藏冊。"
##   板子完成附加："三盤柿餅都備妥了，到曬桌領你的柿餅曬秋卡。"
##   18:00 後 open 為試吃：public_view.watching/tasting=true，不需動手也能觀看；prep/dry 被拒（LATE）。

const WEATHER=preload("res://scripts/weather.gd")

const REGION:="xinpu"
const KEY:="xinpu_persimmon_day"
const ACTION:="xinpu_persimmon_day"
const VIEW_KEY:="own_xinpu_persimmon_day"
const PUBLIC_KEY:="xinpu_persimmon_day_public"
const REWARD:="xinpu_persimmon_basket"
const TITLE:="新埔・柿餅曬秋日"
const CARD_NAME:="柿餅曬秋卡"
const REWARD_NAME:="新埔小柿籃"

const GRID_SIZE:=Vector2i(80,60)
const BOUNDS:=Rect2i(12,13,48,32)
const STATION:=Vector2i(15,28)
const ARRIVAL:=Vector2(16.5,28.5)
const SITE_CELLS:={"guide":Vector2i(20,28),"prep":Vector2i(29,27),"racks":Vector2i(39,27),"shelter":Vector2i(47,27),"table":Vector2i(54,28)}
const REACH:=2.8
const VERB_SITES:={"prep":"prep","dry":"racks","shelter":"shelter","claim":"table"}

const YEAR_DAYS:=56
const DAY_MINUTES:=1440
const INVITE_DAY:=37
const OPEN_FIRST:=38
const OPEN_LAST:=38
const REPLAY_FIRST:=39
const REPLAY_LAST:=39
const OPEN_MINUTE:=540
const CLOSE_MINUTE:=1260
const SHOW_MINUTE:=1080
const REPLAY_OPEN:=540
const REPLAY_CLOSE:=1020

const TRAYS:=3
const RAW:=0
const PREPARED:=1
const RACKED:=2
const SHELTERED:=3
const MAX_YEAR:=100000
const MAX_ACTOR_LEN:=128
const MAX_PLAYERS:=4096
const MAX_CARDS:=256
const RECORD_KEYS:=["cards","claimed","done","earned","trays","who","year"]
const VERBS:=["prep","dry","shelter","claim"]
const RACKS:=["east","south","west"]
const RACK_NAMES:={"east":"東","south":"南","west":"西"}
const TRAY_NAMES:=["圓柿盤","方柿盤","長柿盤"]

const BAD_RECORD:="柿餅曬秋日的紀錄有問題，請重新載入。"
const BAD_ACTOR:="請重新加入世界再參加柿餅曬秋日。"
const BAD_REQUEST:="請重新選擇要做的事。"
const BAD_ARG:="請重新選擇柿子盤或曬架。"
const FUTURE:="柿餅曬秋日的年度比現在還新，請重新載入。"
const NOT_OPEN:="柿餅曬秋日在秋 11 日 09:00–21:00 舉行，秋 12 日 09:00–17:00 可補做。"
const LATE:="18:00 到了，大家正在試吃，今天不再削柿子，來嚐嚐柿餅吧。"
const NO_RAIN:="今天沒有下雨，雨棚用不到，把柿子掛上曬架吧。"
const RAINING:="下雨了，曬架是濕的，把柿子搬進雨棚吧。"
const NOT_PREPPED:="這盤柿子還沒挑好削皮。"
const PREP_DONE:="這盤柿子已經削好了。"
const RACK_DONE:="這盤已經掛上曬架了。"
const SHELTER_DONE:="這盤已經在雨棚裡了。"
const WRONG_RACK:="風不是從這邊吹來的，看看公告牌上的風向再掛。"
const WAIT_CLAIM:="這一輪三盤柿餅已經完成了，到曬桌領你的柿餅曬秋卡。"
const CARD_HAVE:="今年的柿餅曬秋卡你已經收藏了。"
const NO_PART:="你還沒動手，先削柿子、掛曬架或搬進雨棚；也可以安靜欣賞。"
const NOT_DONE:="三盤柿子都備妥後才能領卡。"
const BOARD_DONE_SUFFIX:="三盤柿餅都備妥了，到曬桌領你的柿餅曬秋卡。"
const GOT_FIRST:="你領到了「柿餅曬秋卡」和「新埔小柿籃」。"
const GOT_CARD:="你把今年的柿餅曬秋卡收進收藏冊。"
const GUIDE_LINES:={
	"upcoming":"柿子還青著，秋天再來新埔曬柿餅吧。",
	"invite":"明天秋 11 日 09:00 開曬，記得來削柿子、看風向。",
	"open":"挑好削皮、順著風向掛上曬架；下雨就搬進雨棚。18:00 一起試吃。",
	"tasting":"柿餅曬好了，來試吃吧，動過手的人可以到曬桌領卡。",
	"replay":"今天補做：晴天掛曬架、下雨進雨棚，一個人也能完成。",
	"closed":"曬秋日結束了，柿餅留到明年秋天再曬。"}
const FARMERS:=["曬場的阿慧","曬場的阿明"]
const TASTING_LINES:=["圓柿嚐起來軟甜。風吹進庄裡，曬場也就忙起來了。","今年的長柿嚐起來有嚼勁。祖母常說，風大也要記得翻果盤。"]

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

static func farmer(year:int) -> String:
	return FARMERS[posmod(year-1,FARMERS.size())]

static func tasting_line(year:int) -> String:
	return TASTING_LINES[posmod(year-1,TASTING_LINES.size())]

static func _ctx(now:Variant,rainy:bool) -> Dictionary:
	var c:=_clock(now)
	var phase:=_phase(int(c.day),int(c.minute))
	var minute:int=int(c.minute)
	return {"year":int(c.year),"phase":phase,"minute":minute,"rainy":rainy,
		"write":(phase=="open" and minute<SHOW_MINUTE) or phase=="replay",
		"shelter":(phase=="open" and rainy) or phase=="replay",
		"claim":phase=="open" or phase=="replay",
		"watching":phase=="open" and minute>=SHOW_MINUTE}

## 每盤每年的固定風向（三盤各不同，每年輪轉）。
static func wind(year:int,tray:int) -> String:
	return RACKS[posmod(year+tray,RACKS.size())]

static func winds(year:int) -> Array:
	var out:Array=[]
	for i in TRAYS:out.append(wind(year,i))
	return out

static func site_of(verb:String) -> String:
	return String(VERB_SITES.get(verb,""))

static func in_bounds(cell:Vector2i) -> bool:
	return BOUNDS.has_point(cell)

static func in_reach(pos:Vector2,site:String) -> bool:
	if not SITE_CELLS.has(site) or not is_finite(pos.x) or not is_finite(pos.y):return false
	return pos.distance_to(Vector2(SITE_CELLS[site])+Vector2(0.5,0.5))<=REACH

# ------------------------------------------------------------------ record --

static func fresh() -> Dictionary:
	return {}

static func _blank(year:int) -> Dictionary:
	return {"year":year,"trays":[0,0,0],"who":{},"done":false,"earned":{},"cards":{},"claimed":{}}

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
	if not _whole(d["year"],1,MAX_YEAR):return false
	var year:int=int(d["year"])
	if not d["trays"] is Array or (d["trays"] as Array).size()!=TRAYS:return false
	var all_ready:=true
	for t in d["trays"]:
		if not _whole(t,0,SHELTERED):return false
		if int(t)<RACKED:all_ready=false
	if not d["done"] is bool:return false
	if bool(d["done"]) and not all_ready:return false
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

## 輸出乾淨的 int 型別副本（假設 _shape 已通過）。
static func _clean(raw:Dictionary) -> Dictionary:
	if raw.is_empty():return {}
	var out:Dictionary=_blank(int(raw["year"]))
	out["trays"]=[int(raw["trays"][0]),int(raw["trays"][1]),int(raw["trays"][2])]
	out["done"]=bool(raw["done"])
	for id in raw["who"]:out["who"][String(id)]=true
	for id in raw["claimed"]:out["claimed"][String(id)]=true
	for id in raw["earned"]:out["earned"][String(id)]=int(raw["earned"][id])
	for id in raw["cards"]:
		var ys:Array=[]
		for y in raw["cards"][id]:ys.append(int(y))
		out["cards"][String(id)]=ys
	return out

## 換年：共同板子與年度資格清空；卡片與終身領取保留。
static func _roll(rec:Dictionary,year:int) -> Dictionary:
	if rec.is_empty():return _blank(year)
	if int(rec["year"])==year:return rec
	rec["year"]=year
	rec["trays"]=[0,0,0]
	rec["who"]={}
	rec["done"]=false
	rec["earned"]={}
	return rec

static func state_of(raw:Variant,now:Variant) -> Dictionary:
	if not valid(raw,now):return {}
	return _roll(_clean(raw),int(_clock(now).year))

static func _has_card(rec:Dictionary,actor:String,year:int) -> bool:
	return rec["cards"].has(actor) and (rec["cards"][actor] as Array).has(year)

static func _ready(t:int,rainy:bool) -> bool:
	return t==SHELTERED or (t==RACKED and not rainy)

# ------------------------------------------------------------------ action --

static func _fail(message:String,state:Dictionary) -> Dictionary:
	return {"ok":false,"message":message,"state":state,"reward":false}

static func _step(ok:bool,message:String,reward:bool=false) -> Dictionary:
	return {"ok":ok,"message":message,"reward":reward}

static func _digit(s:String) -> int:
	if s.length()!=1:return -1
	var c:int=s.unicode_at(0)
	return c-48 if c>=48 and c<48+TRAYS else -1

## -> {"ok","tray","rack"}；claim 需 arg==""；dry 可為 "i" 或 "i:dir"。
static func _parse(verb:String,arg:String) -> Dictionary:
	var bad:={"ok":false,"tray":-1,"rack":""}
	if verb=="claim":
		return {"ok":arg.is_empty(),"tray":-1,"rack":""}
	var parts:PackedStringArray=arg.split(":")
	if parts.size()==1:
		var i:=_digit(arg)
		return {"ok":i>=0,"tray":i,"rack":""} if i>=0 else bad
	if verb=="dry" and parts.size()==2:
		var j:=_digit(parts[0])
		if j>=0 and RACKS.has(parts[1]):return {"ok":true,"tray":j,"rack":parts[1]}
	return bad

static func apply(raw:Variant,actor:String,verb:String,arg:String,now:Variant,rainy:bool=false) -> Dictionary:
	var before:Dictionary={}
	if raw is Dictionary:before=(raw as Dictionary).duplicate(true)
	if not _shape(raw):return _fail(BAD_RECORD,before)
	if not _actor_ok(actor):return _fail(BAD_ACTOR,before)
	if not VERBS.has(verb):return _fail(BAD_REQUEST,before)
	var p:=_parse(verb,arg)
	if not bool(p["ok"]):return _fail(BAD_ARG,before)
	var ctx:=_ctx(now,rainy)
	var year:int=int(ctx["year"])
	if year>MAX_YEAR:return _fail(FUTURE,before)
	var work:=_clean(before)
	if not work.is_empty() and int(work["year"])>year:return _fail(FUTURE,before)
	work=_roll(work,year)
	var res:Dictionary
	if verb=="claim":res=_claim(work,actor,ctx)
	else:res=_write(work,actor,ctx,verb,int(p["tray"]),String(p["rack"]))
	if not bool(res["ok"]):return _fail(String(res["message"]),before)
	if not _shape(work):return _fail(BAD_RECORD,before)
	return {"ok":true,"message":String(res["message"]),"state":work,"reward":bool(res["reward"])}

static func _write(work:Dictionary,actor:String,ctx:Dictionary,verb:String,tray:int,rack:String) -> Dictionary:
	var phase:String=ctx["phase"]
	var rainy:bool=ctx["rainy"]
	if verb=="shelter":
		if not bool(ctx["shelter"]):
			return _step(false,NO_RAIN if phase=="open" else NOT_OPEN)
	else:
		if not bool(ctx["write"]):
			return _step(false,LATE if phase=="open" else NOT_OPEN)
		if verb=="dry" and rainy:return _step(false,RAINING)
	var year:int=int(work["year"])
	if bool(work["done"]):
		if work["earned"].has(actor):return _step(false,WAIT_CLAIM)
		if _has_card(work,actor,year):return _step(false,CARD_HAVE)
		work["trays"]=[0,0,0]
		work["who"]={}
		work["done"]=false
	var trays:Array=work["trays"]
	var t:int=int(trays[tray])
	var msg:=""
	match verb:
		"prep":
			if t!=RAW:return _step(false,PREP_DONE)
			trays[tray]=PREPARED
			msg="你把第 %d 盤柿子挑好、削皮，整齊放上竹盤。"%(tray+1)
		"dry":
			if t==RAW:return _step(false,NOT_PREPPED)
			if t==RACKED:return _step(false,RACK_DONE)
			if t==SHELTERED:return _step(false,SHELTER_DONE)
			var right:=wind(year,tray)
			if rack!="" and rack!=right:return _step(false,WRONG_RACK)
			trays[tray]=RACKED
			msg="第 %d 盤掛上%s風的曬架，柿子慢慢收糖。"%[tray+1,RACK_NAMES[right]]
		"shelter":
			if t==RAW:return _step(false,NOT_PREPPED)
			if t==SHELTERED:return _step(false,SHELTER_DONE)
			trays[tray]=SHELTERED
			msg="第 %d 盤搬進雨棚，柿子不怕淋雨。"%(tray+1)
	if not work["who"].has(actor):
		if work["who"].size()>=MAX_PLAYERS:return _step(false,BAD_RECORD)
		work["who"][actor]=true
	var all:=true
	for x in trays:
		if not _ready(int(x),rainy):all=false
	if all:
		work["done"]=true
		for id in work["who"]:
			if not _has_card(work,String(id),year):work["earned"][String(id)]=year
		msg+=BOARD_DONE_SUFFIX
	return _step(true,msg)

static func _claim(work:Dictionary,actor:String,ctx:Dictionary) -> Dictionary:
	if not bool(ctx["claim"]):return _step(false,NOT_OPEN)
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
	if not _shape(raw) or not raw is Dictionary:return _blank(int(ctx["year"]))
	var rec:=_clean(raw)
	if not rec.is_empty() and int(rec["year"])>int(ctx["year"]):return _blank(int(ctx["year"]))
	return _roll(rec,int(ctx["year"]))

static func _line(ctx:Dictionary) -> String:
	if bool(ctx["watching"]):return GUIDE_LINES["tasting"]
	return GUIDE_LINES[String(ctx["phase"])]

static func public_view(raw:Variant,now:Variant,rainy:bool=false) -> Dictionary:
	var ctx:=_ctx(now,rainy)
	var rec:=_board(raw,ctx)
	var year:int=int(ctx["year"])
	var finished:=0
	var ids:={}
	for id in rec["earned"]:ids[id]=true
	for id in rec["cards"]:
		if (rec["cards"][id] as Array).has(year):ids[id]=true
	finished=ids.size()
	var ready:Array=[]
	for t in rec["trays"]:ready.append(_ready(int(t),rainy))
	return {"title":TITLE,"phase":String(ctx["phase"]),"year":year,"minute":int(ctx["minute"]),"host":farmer(year),
		"rainy":rainy,"watching":bool(ctx["watching"]),"tasting":bool(ctx["watching"]),
		"can_write":bool(ctx["write"]),"shelter_open":bool(ctx["shelter"]),"claim_open":bool(ctx["claim"]),
		"trays":(rec["trays"] as Array).duplicate(),"ready":ready,"tray_names":TRAY_NAMES.duplicate(),
		"winds":winds(year),"racks":RACKS.duplicate(),"done":bool(rec["done"]),
		"participants":(rec["who"] as Dictionary).size(),"finished":finished,"line":_line(ctx)}

static func view(raw:Variant,actor:String,now:Variant,rainy:bool=false) -> Dictionary:
	var out:=public_view(raw,now,rainy)
	var ctx:=_ctx(now,rainy)
	var rec:=_board(raw,ctx)
	var year:int=int(ctx["year"])
	var own:={"joined":false,"earned":false,"card":false,"cards":0,"claimed":false,"fresh_board":false,
		"own_trays":(rec["trays"] as Array).duplicate(),"actions":[[],[],[]],"can_claim":false}
	if _actor_ok(actor):
		var earned:bool=rec["earned"].has(actor)
		var card:bool=_has_card(rec,actor,year)
		own["joined"]=rec["who"].has(actor)
		own["earned"]=earned
		own["card"]=card
		own["cards"]=(rec["cards"][actor] as Array).size() if rec["cards"].has(actor) else 0
		own["card_years"]=(rec["cards"].get(actor,[]) as Array).duplicate()
		own["claimed"]=rec["claimed"].has(actor)
		own["can_claim"]=bool(ctx["claim"]) and earned
		var locked:bool=bool(rec["done"]) and (earned or card)
		if bool(rec["done"]) and not locked:
			own["fresh_board"]=true
			own["own_trays"]=[0,0,0]
		var actions:Array=[]
		for i in TRAYS:
			var a:Array=[]
			var t:int=int((own["own_trays"] as Array)[i])
			if not locked:
				if bool(ctx["write"]) and t==RAW:a.append("prep")
				if bool(ctx["write"]) and not rainy and t==PREPARED:a.append("dry")
				if bool(ctx["shelter"]) and (t==PREPARED or t==RACKED):a.append("shelter")
			actions.append(a)
		own["actions"]=actions
	out[VIEW_KEY]=own
	for k in own:out[k]=own[k]
	return out
