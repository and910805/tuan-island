extends RefCounted
## 原創「七股・候鳥日」：純主機規則（無節點、無檔案、無亂數、無時鐘；時間與天氣由呼叫端傳入）。
##
## 曆法：一年 56 天（零基 DOY）。秋 12 日 = 第 39 天 = INVITE_DAY，全天 "invite"。
##   第 40、41 天（秋 13、14 日）08:00–20:00 "open"（第 40 天 08:00 前仍為 invite）；17:00 起黃昏鳥群秀（可觀察）；
##   第 42–44 天（初冬）08:00–20:00 "replay"（室內紙本練習，個人進度）；其餘 upcoming / closed。
## 室外：open（含收場後同日午夜前）且不下雨 → 共用觀察板（board + contributors），一人以上完成即可，貢獻者可 claim。
## 室內：replay，或 open（含收場後同日）下雨 → 個人紙本（personal），三項全標才可領。
## 紀錄：{} 有效。{"year","board":[bool x3],"contributors":{actor:true},"personal":{actor:[bool x3]},"claimed":{actor:true}}
##   跨年清 board/contributors/personal，保留 claimed（每位玩家全域只領一次獎勵）。純 JSON 型別，數字接受 int/float 整數值。
##
## 公開 API（root 接線用）：
##   calendar(now) -> {"phase","year","minute"}                      phase: upcoming/invite/open/replay/closed
##   valid(raw, now=null) -> bool                                    now 非 null 時另拒絕「年度比現在新」的紀錄
##   apply(raw, actor, extra, now, rain=false) -> {"ok","message","state","reward":bool}
##       extra："observe:<0-2>:<0-2>"（第幾個場景:選第幾個選項）或 "claim"；失敗時 state 為原紀錄副本
##   view(raw, actor, now, rain=false) / shared_view(raw, now, rain=false) -> {
##       "phase","mode"(outdoor/indoor/none),"year","minute","watching","marks":[bool x3],
##       "can_observe","can_claim","claimed","cues":[3 字串],"choices":[3 組 x 3 字串]}
##     shared_view 不含任何身分，can_claim=false、claimed=false；view 再加本人的 marks / can_claim / claimed。
##   clues() -> 3 段場景線索；choices(year) -> 該年 3 組選項（每年輪轉）；answer(scene, year) -> 正確選項索引
##   常數：KEY/ACTION/VIEW_KEY/PUBLIC_KEY/REWARD/TITLE

const WEATHER=preload("res://scripts/weather.gd")

const KEY:="qigu_bird_day"
const ACTION:="qigu_bird_day"
const VIEW_KEY:="own_qigu_bird_day"
const PUBLIC_KEY:="qigu_bird_day_public"
const REWARD:="qigu_bird_plaque"
const TITLE:="七股・候鳥日"

const YEAR_DAYS:=56
const DAY_MINUTES:=1440
const INVITE_DAY:=39
const OPEN_FIRST:=40
const OPEN_LAST:=41
const REPLAY_FIRST:=42
const REPLAY_LAST:=44
const OPEN_MINUTE:=480
const CLOSE_MINUTE:=1200
const SHOW_MINUTE:=1020
const REPLAY_OPEN:=480
const REPLAY_CLOSE:=1200

const SCENES:=3
const MAX_YEAR:=100000
const MAX_ACTOR_LEN:=128
const MAX_PLAYERS:=4096
const RECORD_KEYS:=["board","claimed","contributors","personal","year"]
const CUES:=[
	"淺水裡一群黑色長喙的鳥，喙貼著水面一左一右慢慢掃動，腳步緩緩向前。",
	"潮水漸漸漲高，泥灘越縮越小，水鳥一群群往較高的沙洲靠攏，頭縮進羽毛裡。",
	"黃昏了，鳥群收攏在堤防外，有遊客拿著相機沿著步道走過來。",
]
## 每個場景的基礎選項；第 i 個場景的正確答案在基礎索引 i。
const OPTIONS:=[
	["把喙伸進淺水左右掃動，正在覓食", "單腳站著縮頸，正在休息", "展開翅膀，正準備飛走"],
	["繼續在泥灘上追著小蟹跑", "聚到高處沙洲休息，等退潮", "全都飛向外海過夜"],
	["走近一點拍特寫", "吹口哨讓牠們飛起來", "壓低聲音慢慢退開，讓牠們安心休息"],
]
const ALTERNATE_CUES:=[
	"水位降下來了，小魚留在淺淺的水道裡。黑面琵鷺把扁喙貼近水面，沿水道往前走。",
	"幾隻鳥站在沙洲背風的一側，收起一隻腳，嘴藏在背上的羽毛裡。",
	"棧道盡頭出現一群安靜休息的鳥，身旁的朋友把手伸向手機。",
]
const ALTERNATE_OPTIONS:=[
	["順著淺水通道用扁喙找食物","沿水道築巢","在深水裡游泳"],
	["在找地方築巢","避風並縮頸休息","從沙洲起飛追魚"],
	["開閃光燈照清楚","放大手機音量逗鳥","把手機調靜音，在棧道慢慢看"],
]

const BAD_RECORD:="候鳥日的紀錄有問題，請重新載入。"
const BAD_ACTOR:="請重新加入世界再參加候鳥日。"
const BAD_EXTRA:="請重新操作觀察。"
const FUTURE:="候鳥日的年度比現在還新，請重新載入。"
const NOT_OPEN:="候鳥日在秋 13、14 日 08:00–20:00 舉行，17:00 起黃昏鳥群秀；初冬 3 天白天可室內補辦。"
const WRONG:="再看看線索，鳥兒好像不是這樣做的。"
const ALREADY:="這項觀察已經記錄了。"
const NEED_ALL:="三項觀察都記錄好，才能領取候鳥木牌。"
const NO_PART:="你沒有參與觀察，這一天就安靜看鳥吧。"
const GOT:="你領到了「七股・候鳥木牌」。"
const CLAIMED:="候鳥木牌你已經領過了。"

# ------------------------------------------------------------------ calendar --

static func _clock(now:Variant) -> Dictionary:
	var t:float=WEATHER.safe_time(now)
	var day:int=int(WEATHER.day_index(t))
	return {"t":t,"year":floori(float(day)/float(YEAR_DAYS)),"day":day%YEAR_DAYS,"minute":int(fmod(t,float(DAY_MINUTES)))}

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
	return {"phase":_phase(int(c.day),int(c.minute)),"year":int(c.year),"minute":int(c.minute)}

static func _ctx(now:Variant,rain:bool) -> Dictionary:
	var c:=_clock(now)
	var day:int=int(c.day)
	var minute:int=int(c.minute)
	var phase:=_phase(day,minute)
	var after:bool=phase=="closed" and day>=OPEN_FIRST and day<=OPEN_LAST and minute>=CLOSE_MINUTE
	var mode:="none"
	if phase=="replay":mode="indoor"
	elif phase=="open" or after:mode="indoor" if rain else "outdoor"
	var show:bool=phase=="open" and minute>=SHOW_MINUTE
	return {"c":c,"phase":phase,"mode":mode,"observe":phase in ["open","replay"],"claim":mode!="none",
		"watching":show and not rain,"indoor":mode=="indoor"}

# ------------------------------------------------------------------ clues --

static func answer(scene:int,year:int) -> int:
	return posmod(scene-year,SCENES)

static func clues(year:int=0) -> Array:
	return (ALTERNATE_CUES if posmod(year,2)==1 else CUES).duplicate()

static func choices(year:int) -> Array:
	var program:=ALTERNATE_OPTIONS if posmod(year,2)==1 else OPTIONS
	var out:Array=[]
	for i in SCENES:
		var row:Array=[]
		for j in SCENES:row.append(program[i][posmod(j+year,SCENES)])
		out.append(row)
	return out

# ------------------------------------------------------------------ record --

static func fresh() -> Dictionary:
	return {}

static func _blank() -> Array:
	return [false,false,false]

static func _blank_record(year:int) -> Dictionary:
	return {"year":year,"board":_blank(),"contributors":{},"personal":{},"claimed":{}}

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
	if not v is Array or (v as Array).size()!=SCENES:return false
	for b in v:
		if not b is bool:return false
	return true

static func _all(a:Array) -> bool:
	for b in a:
		if not bool(b):return false
	return true

static func _shape(raw:Variant) -> bool:
	if not raw is Dictionary:return false
	var d:Dictionary=raw
	if d.is_empty():return true
	if d.size()!=RECORD_KEYS.size():return false
	for k in RECORD_KEYS:
		if not d.has(k):return false
	if not _whole(d["year"],0,MAX_YEAR):return false
	if not _flags(d["board"]):return false
	for k in ["contributors","personal","claimed"]:
		if not d[k] is Dictionary or (d[k] as Dictionary).size()>MAX_PLAYERS:return false
	for id in d["contributors"]:
		if not _actor_ok(id) or d["contributors"][id]!=true:return false
	for id in d["claimed"]:
		if not _actor_ok(id) or d["claimed"][id]!=true:return false
	for id in d["personal"]:
		if not _actor_ok(id) or not _flags(d["personal"][id]):return false
	return true

## now 為 null（預設）只驗結構；給 now 時，年度比現在新的紀錄視為無效。
static func valid(raw:Variant,now:Variant=null) -> bool:
	if not _shape(raw):return false
	if now==null:return true
	var d:Dictionary=raw
	return d.is_empty() or int(d["year"])<=int(_clock(now).year)

static func _roll(work:Dictionary,year:int) -> void:
	work["year"]=year
	work["board"]=_blank()
	work["contributors"]={}
	work["personal"]={}

# ------------------------------------------------------------------ action --

static func _fail(message:String,state:Dictionary) -> Dictionary:
	return {"ok":false,"message":message,"state":state,"reward":false}

static func _int_text(s:String) -> int:
	if not s.is_valid_int():return -1
	var i:int=s.to_int()
	return i if i>=0 and i<SCENES and str(i)==s else -1

static func apply(raw:Variant,actor:String,extra:String,now:Variant,rain:bool=false) -> Dictionary:
	var before:Dictionary={}
	if raw is Dictionary:before=(raw as Dictionary).duplicate(true)
	if not _shape(raw):return _fail(BAD_RECORD,before)
	if not _actor_ok(actor):return _fail(BAD_ACTOR,before)
	var ctx:=_ctx(now,rain)
	var year:int=int((ctx.c as Dictionary).year)
	var work:Dictionary=before.duplicate(true)
	if work.is_empty():work=_blank_record(year)
	elif int(work["year"])>year:return _fail(FUTURE,before)
	elif int(work["year"])<year:_roll(work,year)
	var parts:PackedStringArray=extra.split(":")
	var res:Dictionary
	if extra=="claim":res=_claim(work,actor,ctx)
	elif parts.size()==3 and parts[0]=="observe":
		var scene:=_int_text(parts[1])
		var pick:=_int_text(parts[2])
		if scene<0 or pick<0:return _fail(BAD_EXTRA,before)
		res=_observe(work,actor,ctx,scene,pick,year)
	else:return _fail(BAD_EXTRA,before)
	if not bool(res["ok"]):return _fail(String(res["message"]),before)
	if not _shape(work):return _fail(BAD_RECORD,before)
	return {"ok":true,"message":String(res["message"]),"state":work,"reward":bool(res.get("reward",false))}

static func _step(ok:bool,message:String,reward:bool=false) -> Dictionary:
	return {"ok":ok,"message":message,"reward":reward}

static func _own_marks(work:Dictionary,actor:String) -> Array:
	var p:Dictionary=work["personal"]
	return p[actor] if p.has(actor) else _blank()

static func _observe(work:Dictionary,actor:String,ctx:Dictionary,scene:int,pick:int,year:int) -> Dictionary:
	if not bool(ctx["observe"]) or String(ctx["mode"])=="none":return _step(false,NOT_OPEN)
	var indoor:bool=bool(ctx["indoor"])
	var marks:Array=_own_marks(work,actor) if indoor else work["board"]
	if bool(marks[scene]):return _step(false,ALREADY)
	if pick!=answer(scene,year):return _step(false,WRONG)
	marks[scene]=true
	if indoor:
		if (work["personal"] as Dictionary).size()>=MAX_PLAYERS and not (work["personal"] as Dictionary).has(actor):
			return _step(false,BAD_RECORD)
		(work["personal"] as Dictionary)[actor]=marks
	else:
		if (work["contributors"] as Dictionary).size()>=MAX_PLAYERS and not (work["contributors"] as Dictionary).has(actor):
			return _step(false,BAD_RECORD)
		(work["contributors"] as Dictionary)[actor]=true
	if _all(marks):
		var ending:="三項都完成，木牌已經收藏過了。" if work.claimed.has(actor) else "三項都完成，可以領取木牌。"
		return _step(true,"第 %d 項觀察記錄好了。%s"%[scene+1,ending])
	return _step(true,"第 %d 項觀察記錄好了。"%(scene+1))

static func _claim(work:Dictionary,actor:String,ctx:Dictionary) -> Dictionary:
	if not bool(ctx["claim"]):return _step(false,NOT_OPEN)
	var claimed:Dictionary=work["claimed"]
	if claimed.has(actor):return _step(false,CLAIMED)
	if claimed.size()>=MAX_PLAYERS:return _step(false,BAD_RECORD)
	if bool(ctx["indoor"]):
		if not _all(_own_marks(work,actor)):return _step(false,NEED_ALL)
	else:
		if not (work["contributors"] as Dictionary).has(actor):return _step(false,NO_PART)
		if not _all(work["board"]):return _step(false,NEED_ALL)
	claimed[actor]=true
	return _step(true,GOT,true)

# ------------------------------------------------------------------ views --

static func shared_view(raw:Variant,now:Variant,rain:bool=false) -> Dictionary:
	var ctx:=_ctx(now,rain)
	var c:Dictionary=ctx.c
	var year:int=int(c.year)
	var work:Dictionary=raw if _shape(raw) and raw is Dictionary else {}
	var marks:Array=_blank()
	if String(ctx.mode)=="outdoor" and not work.is_empty() and int(work["year"])==year:
		marks=[]
		for b in (work["board"] as Array):marks.append(bool(b))
	return {"phase":String(ctx.phase),"mode":String(ctx.mode),"year":year,"minute":int(c.minute),
		"watching":bool(ctx.watching),"cues":clues(year),"choices":choices(year),"marks":marks,
		"can_observe":bool(ctx.observe) and not _all(marks),"can_claim":false,"claimed":false}

static func view(raw:Variant,actor:String,now:Variant,rain:bool=false) -> Dictionary:
	var out:Dictionary=shared_view(raw,now,rain)
	var ctx:=_ctx(now,rain)
	var year:int=int(out["year"])
	var work:Dictionary=raw if _shape(raw) and raw is Dictionary else {}
	var ok:bool=_actor_ok(actor)
	if not ok or work.is_empty():
		if bool(ctx.indoor):out["marks"]=_blank()
		out["can_observe"]=bool(ctx.observe) and ok and not _all(out["marks"])
		return out
	var aligned:bool=int(work["year"])==year
	out["claimed"]=(work["claimed"] as Dictionary).has(actor)
	var marks:Array=out["marks"]
	if bool(ctx.indoor):
		marks=[]
		if aligned:
			for b in _own_marks(work,actor):marks.append(bool(b))
		else:marks=_blank()
		out["marks"]=marks
	out["can_observe"]=bool(ctx.observe) and not _all(marks)
	var done:bool=_all(marks)
	var part:bool=bool(ctx.indoor) or (aligned and (work["contributors"] as Dictionary).has(actor))
	out["can_claim"]=bool(ctx.claim) and aligned and done and part and not bool(out["claimed"])
	return out
