extends RefCounted
## 原創合作活動「東港・港邊船匠夜」（屏東東港）：純主機規則（無節點、無檔案、無亂數、無時鐘；時間由呼叫端傳入）。
## 活動只製作「民用木造模型小船」；沒有任何風險動作。
##
## 曆法（Weather：一季 14 天、一年 56 天；年份從 1 起算）。只在活動年（year%3==1：1、4、7…）舉行，其餘年份 phase="rest"。
##   秋 6 日（第 33 天）INVITE_DAY 全天 "invite"。
##   秋 7 日（第 34 天）09:00–21:00 "open"（09:00 前仍 "invite"）；18:00（SHOW_MINUTE）起為展示（watching），不需動手也能觀看。
##   秋 8 日（第 35 天）09:00–17:00 "replay"（補做）。其餘 "closed"；秋 6 日以前 "upcoming"。
##
## 共同船板（全服共用、每個活動年從空白開始）：一艘進行中的模型小船，有 color（COLORS 預設色）與 flag（FLAGS 預設旗）。
##   paint（上漆）設定/改色；flag（掛旗）設定/改旗；兩者都設好的那一刻 done，只完成一次，
##   所有動過手、且今年還沒收卡的人取得本年資格（earned），並把成品放上共用展示台（models）。
##   單人自己上漆＋掛旗就能完成，沒有其他條件。
##   done 之後：已有資格/已收卡的人再動手被拒絕（不改狀態）；尚未得資格的新人動手，會開新船板（color/flag 清空），
##   既有的 earned 與 cards 都保留，所以未領的資格不會被刪除。
## 私人卡片：每位玩家每活動年一張「船匠夜卡」（claim 後收進 cards）；終身第一次領卡同時得 REWARD
##   "donggang_model_boat"（東港木造小船，reward=true），之後 reward=false，不會重複。
##
## 紀錄：{} 有效。否則恰有這些鍵：
##   {"year":int(活動年),"color":""|COLORS id,"flag":""|FLAGS id,"done":bool,"who":{actor:true},
##    "earned":{actor:year},"cards":{actor:[year…遞增]},"claimed":{actor:true},"models":[{"color","flag"}…≤MAX_MODELS]}
##   純 JSON 型別（整數可為 int/float；輸出一律 int）。任何視圖都不含身分 token（只有數量）。
##
## 公開 API：
##   calendar(now)->{"year","phase"}；is_festival_year(year)；next_festival_year(year)（嚴格大於 year 的下一個活動年）
##   valid(raw, now=null)->bool；state_of(raw, now)
##   apply(raw, actor, verb, arg, now)->{"ok","message","state","reward"}（失敗時 state 為原紀錄副本）
##   view(raw, actor, now) / public_view(raw, now)；site_for(verb)；in_reach(pos, site)；in_bounds(cell)
## 動詞與地點：paint@paint（arg=顏色 id）、flag@flags（arg=旗 id）、claim@pier（arg 必須空白）；guide 只講話不寫入。
##   paint/flag：open 18:00 前或 replay；claim：open 任何時間或 replay；需本年資格。

const WEATHER=preload("res://scripts/weather.gd")

const REGION:="donggang"
const KEY:="donggang_shipwright"
const ACTION:="donggang_shipwright"
const VIEW_KEY:="own_donggang_shipwright"
const PUBLIC_KEY:="donggang_shipwright_public"
const REWARD:="donggang_model_boat"
const REWARD_NAME:="東港木造小船"
const CARD_NAME:="船匠夜卡"
const TITLE:="東港・港邊船匠夜"

const GRID_SIZE:=Vector2i(80,60)
const BOUNDS:=Rect2i(12,13,48,32)
const STATION:=Vector2i(15,28)
const ARRIVAL:=Vector2(16.5,28.5)
const SITE_CELLS:={"guide":Vector2i(20,28),"paint":Vector2i(27,27),"flags":Vector2i(36,27),"pier":Vector2i(49,28)}
const REACH:=2.8
const VERB_SITES:={"paint":"paint","flag":"flags","claim":"pier"}

const YEAR_DAYS:=56
const DAY_MINUTES:=1440
const FESTIVAL_CYCLE:=3
const INVITE_DAY:=33
const OPEN_FIRST:=34
const OPEN_LAST:=34
const REPLAY_FIRST:=35
const REPLAY_LAST:=35
const OPEN_MINUTE:=540
const CLOSE_MINUTE:=1260
const SHOW_MINUTE:=1080
const REPLAY_OPEN:=540
const REPLAY_CLOSE:=1020

const COLORS:={"red":"朱紅","blue":"海藍","green":"碧綠","yellow":"鮮黃","white":"珍珠白"}
const FLAGS:={"fish":"黑鮪旗","wave":"浪花旗","sun":"日出旗","lantern":"燈籠旗"}

const MAX_YEAR:=100000
const MAX_ACTOR_LEN:=128
const MAX_PLAYERS:=4096
const MAX_CARDS:=256
const MAX_MODELS:=64
const RECORD_KEYS:=["cards","claimed","color","done","earned","flag","models","who","year"]
const VERBS:=["paint","flag","claim"]

const BAD_RECORD:="船匠夜的紀錄有問題，請重新載入。"
const BAD_ACTOR:="請重新加入世界再參加船匠夜。"
const BAD_REQUEST:="請重新選擇要做的事。"
const BAD_ARG:="請重新選擇顏色或旗幟。"
const FUTURE:="船匠夜的年度比現在還新，請重新載入。"
const NOT_FESTIVAL:="今年港邊沒有船匠夜，下一次的活動年再來吧。"
const NOT_OPEN:="船匠夜在秋 7 日 09:00–21:00 舉行，秋 8 日 09:00–17:00 可補做。"
const LATE:="18:00 到了，大家正在欣賞模型小船，今天不再動手，來看看展示台吧。"
const SAME_COLOR:="船身已經是這個顏色了。"
const SAME_FLAG:="船上已經掛著這面旗了。"
const WAIT_CLAIM:="這艘小船已經完成了，到碼頭領你的船匠夜卡。"
const CARD_HAVE:="今年的船匠夜卡你已經收藏了。"
const NO_PART:="你還沒動手，先幫小船上漆或掛旗；也可以安靜欣賞。"
const NOT_DONE:="小船上漆、掛旗都完成後才能領卡。"
const BOARD_DONE_SUFFIX:="小船完成了，到碼頭領你的船匠夜卡。"
const GOT_FIRST:="你領到了「船匠夜卡」和「東港木造小船」。"
const GOT_CARD:="你把今年的船匠夜卡收進收藏冊。"
const GUIDE_LINES:={
	"rest":"今年船匠師傅們休息，下一個活動年再來造小船吧。",
	"upcoming":"船塢還在備料，秋天再來東港看造船吧。",
	"invite":"明天秋 7 日 09:00 開工，來幫木造小船上漆、掛旗。",
	"open":"挑一個顏色上漆、選一面旗掛上；一個人也能完成。18:00 一起欣賞。",
	"showing":"小船都靠岸了，來展示台看看大家做的模型，動過手的人可以到碼頭領卡。",
	"replay":"今天補做：上漆、掛旗，一個人也能完成這艘小船。",
	"closed":"船匠夜結束了，小船留在展示台，等下一個活動年。"}
const SHOW_LINES:=["木造小船漆上海藍，浪一來就像會動。","燈籠旗一掛，夜裡的港口特別亮。","老師傅說，船要慢慢刨，才浮得穩。"]

# ------------------------------------------------------------------ calendar --

static func is_festival_year(year:int) -> bool:
	return year>=1 and posmod(year-1,FESTIVAL_CYCLE)==0

static func next_festival_year(year:int) -> int:
	var y:int=maxi(year+1,1)
	while not is_festival_year(y):y+=1
	return y

static func _clock(now:Variant) -> Dictionary:
	var t:float=WEATHER.safe_time(now)
	var day:int=int(WEATHER.day_index(t))
	return {"year":floori(float(day)/float(YEAR_DAYS))+1,"day":day%YEAR_DAYS,"minute":int(fmod(t,float(DAY_MINUTES)))}

static func _phase(year:int,day:int,minute:int) -> String:
	if not is_festival_year(year):return "rest"
	if day<INVITE_DAY:return "upcoming"
	if day==INVITE_DAY:return "invite"
	if day>=OPEN_FIRST and day<=OPEN_LAST:
		if minute<OPEN_MINUTE:return "invite" if day==OPEN_FIRST else "closed"
		return "open" if minute<CLOSE_MINUTE else "closed"
	if day>=REPLAY_FIRST and day<=REPLAY_LAST and minute>=REPLAY_OPEN and minute<REPLAY_CLOSE:return "replay"
	return "closed"

static func calendar(now:Variant) -> Dictionary:
	var c:=_clock(now)
	return {"year":int(c.year),"phase":_phase(int(c.year),int(c.day),int(c.minute))}

static func _ctx(now:Variant) -> Dictionary:
	var c:=_clock(now)
	var phase:=_phase(int(c.year),int(c.day),int(c.minute))
	var minute:int=int(c.minute)
	return {"year":int(c.year),"phase":phase,"minute":minute,
		"write":(phase=="open" and minute<SHOW_MINUTE) or phase=="replay",
		"claim":phase=="open" or phase=="replay",
		"watching":phase=="open" and minute>=SHOW_MINUTE}

static func site_for(verb:String) -> String:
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
	return {"year":year,"color":"","flag":"","done":false,"who":{},"earned":{},"cards":{},"claimed":{},"models":[]}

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
	if not _whole(d["year"],1,MAX_YEAR) or not is_festival_year(int(d["year"])):return false
	var year:int=int(d["year"])
	if not d["color"] is String or not (d["color"]=="" or COLORS.has(d["color"])):return false
	if not d["flag"] is String or not (d["flag"]=="" or FLAGS.has(d["flag"])):return false
	if not d["done"] is bool:return false
	if not d["models"] is Array or (d["models"] as Array).size()>MAX_MODELS:return false
	for m in d["models"]:
		if not m is Dictionary or (m as Dictionary).size()!=2:return false
		if not m.has("color") or not m.has("flag") or not m["color"] is String or not m["flag"] is String:return false
		if not COLORS.has(m["color"]) or not FLAGS.has(m["flag"]):return false
	if bool(d["done"]):
		if d["color"]=="" or d["flag"]=="" or (d["models"] as Array).is_empty():return false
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
			if not _whole(y,1,MAX_YEAR) or int(y)<=last or not is_festival_year(int(y)):return false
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
	var out:Dictionary=_blank(int(raw["year"]))
	out["color"]=String(raw["color"])
	out["flag"]=String(raw["flag"])
	out["done"]=bool(raw["done"])
	for id in raw["who"]:out["who"][String(id)]=true
	for id in raw["claimed"]:out["claimed"][String(id)]=true
	for id in raw["earned"]:out["earned"][String(id)]=int(raw["earned"][id])
	for id in raw["cards"]:
		var ys:Array=[]
		for y in raw["cards"][id]:ys.append(int(y))
		out["cards"][String(id)]=ys
	for m in raw["models"]:out["models"].append({"color":String(m["color"]),"flag":String(m["flag"])})
	return out

## 換年：船板、資格與展示台清空；卡片與終身領取保留。
static func _roll(rec:Dictionary,year:int) -> Dictionary:
	if rec.is_empty():return _blank(year)
	if int(rec["year"])==year:return rec
	rec["year"]=year
	rec["color"]=""
	rec["flag"]=""
	rec["done"]=false
	rec["who"]={}
	rec["earned"]={}
	rec["models"]=[]
	return rec

static func state_of(raw:Variant,now:Variant) -> Dictionary:
	if not valid(raw,now):return {}
	return _roll(_clean(raw),int(_clock(now).year))

static func _has_card(rec:Dictionary,actor:String,year:int) -> bool:
	return rec["cards"].has(actor) and (rec["cards"][actor] as Array).has(year)

# ------------------------------------------------------------------ action --

static func _fail(message:String,state:Dictionary) -> Dictionary:
	return {"ok":false,"message":message,"state":state,"reward":false}

static func _step(ok:bool,message:String,reward:bool=false) -> Dictionary:
	return {"ok":ok,"message":message,"reward":reward}

static func apply(raw:Variant,actor:String,verb:String,arg:String,now:Variant) -> Dictionary:
	var before:Dictionary={}
	if raw is Dictionary:before=(raw as Dictionary).duplicate(true)
	if not _shape(raw):return _fail(BAD_RECORD,before)
	if not _actor_ok(actor):return _fail(BAD_ACTOR,before)
	if not VERBS.has(verb):return _fail(BAD_REQUEST,before)
	if verb=="claim" and not arg.is_empty():return _fail(BAD_ARG,before)
	if verb=="paint" and not COLORS.has(arg):return _fail(BAD_ARG,before)
	if verb=="flag" and not FLAGS.has(arg):return _fail(BAD_ARG,before)
	var ctx:=_ctx(now)
	var year:int=int(ctx["year"])
	if year>MAX_YEAR:return _fail(FUTURE,before)
	var work:=_clean(before)
	if not work.is_empty() and int(work["year"])>year:return _fail(FUTURE,before)
	if not is_festival_year(year):return _fail(NOT_FESTIVAL,before)
	work=_roll(work,year)
	var res:Dictionary
	if verb=="claim":res=_claim(work,actor,ctx)
	else:res=_write(work,actor,ctx,verb,arg)
	if not bool(res["ok"]):return _fail(String(res["message"]),before)
	if not _shape(work):return _fail(BAD_RECORD,before)
	return {"ok":true,"message":String(res["message"]),"state":work,"reward":bool(res["reward"])}

static func _write(work:Dictionary,actor:String,ctx:Dictionary,verb:String,arg:String) -> Dictionary:
	if not bool(ctx["write"]):
		return _step(false,LATE if bool(ctx["watching"]) else NOT_OPEN)
	var year:int=int(work["year"])
	if bool(work["done"]):
		if work["earned"].has(actor):return _step(false,WAIT_CLAIM)
		if _has_card(work,actor,year):return _step(false,CARD_HAVE)
		work["color"]=""
		work["flag"]=""
		work["who"]={}
		work["done"]=false
	var msg:=""
	if verb=="paint":
		if work["color"]==arg:return _step(false,SAME_COLOR)
		work["color"]=arg
		msg="你把小船漆成%s。"%COLORS[arg]
	else:
		if work["flag"]==arg:return _step(false,SAME_FLAG)
		work["flag"]=arg
		msg="你在船上掛了%s。"%FLAGS[arg]
	if not work["who"].has(actor):
		if work["who"].size()>=MAX_PLAYERS:return _step(false,BAD_RECORD)
		work["who"][actor]=true
	if work["color"]!="" and work["flag"]!="":
		work["done"]=true
		var models:Array=work["models"]
		models.append({"color":work["color"],"flag":work["flag"]})
		while models.size()>MAX_MODELS:models.pop_front()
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
	var year:int=int(ctx["year"])
	if not _shape(raw) or not raw is Dictionary:return _blank(year)
	var rec:=_clean(raw)
	if not rec.is_empty() and int(rec["year"])>year:return _blank(year)
	return _roll(rec,year)

static func _line(ctx:Dictionary) -> String:
	if bool(ctx["watching"]):return GUIDE_LINES["showing"]
	return GUIDE_LINES[String(ctx["phase"])]

static func public_view(raw:Variant,now:Variant) -> Dictionary:
	var ctx:=_ctx(now)
	var rec:=_board(raw,ctx)
	var year:int=int(ctx["year"])
	var ids:={}
	for id in rec["earned"]:ids[id]=true
	for id in rec["cards"]:
		if (rec["cards"][id] as Array).has(year):ids[id]=true
	var models:Array=[]
	for m in rec["models"]:models.append((m as Dictionary).duplicate())
	return {"title":TITLE,"phase":String(ctx["phase"]),"year":year,"minute":int(ctx["minute"]),
		"festival":is_festival_year(year),"next_year":next_festival_year(year),
		"color":String(rec["color"]),"flag":String(rec["flag"]),"done":bool(rec["done"]),
		"watching":bool(ctx["watching"]),"can_write":bool(ctx["write"]),"claim_open":bool(ctx["claim"]),
		"models":models,"model_count":models.size(),
		"participants":(rec["who"] as Dictionary).size(),"finished":ids.size(),
		"colors":COLORS.duplicate(),"flags":FLAGS.duplicate(),"line":_line(ctx),
		"show_line":SHOW_LINES[posmod(year-1,SHOW_LINES.size())]}

static func view(raw:Variant,actor:String,now:Variant) -> Dictionary:
	var out:=public_view(raw,now)
	var ctx:=_ctx(now)
	var rec:=_board(raw,ctx)
	var year:int=int(ctx["year"])
	var own:={"joined":false,"earned":false,"card":false,"cards":0,"card_years":[],"claimed":false,
		"fresh_board":false,"can_paint":false,"can_flag":false,"can_claim":false}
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
			out["color"]=""
			out["flag"]=""
			out["done"]=false
		var can:bool=bool(ctx["write"]) and not locked
		own["can_paint"]=can
		own["can_flag"]=can
	out[VIEW_KEY]=own
	for k in own:out[k]=own[k]
	return out
