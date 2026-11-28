extends RefCounted
## 原創「望安・七夕星圖夜」：純主機規則（無節點、無檔案、無亂數、無時鐘；時間與天氣由呼叫端傳入）。
##
## 曆法：一年 56 天；夏 7 日 = 第 20 天。INVITE_DAY=19 全天與 20 日 18:00 前為 "invite"；
##   20 日 18:00–23:00 "open"，19:00 起觀星秀（可找星）；21、22 日 08:00–20:00 "replay"（室內，個人進度）；其餘 closed/upcoming。
## 室外：open 且不下雨 → 共用星圖（board + contributors），收場後到午夜前貢獻者仍可 claim。
## 室內：replay，或 open（含收場後同夜）下雨 → 個人紙星圖（personal）。
## 紀錄：{} 有效。{"year","board":[bool x3],"contributors":{actor:true},"personal":{actor:[bool x3]},"claimed":{actor:true}}
##   跨年清 board/contributors/personal，保留 claimed。
## apply(raw, actor, extra, now, rain) -> {"ok","message","state","reward"}；extra："mark:<星>:<選項>" 或 "claim"。
##   答案：第 i 顆星的正確選項 = posmod(i - year, 3)（選項順序每年輪轉）。
## shared_view 不含任何身分；view 加上本人的 marks / can_claim / claimed。

const WEATHER=preload("res://scripts/weather.gd")

const KEY:="wangan_star_night"
const ACTION:="wangan_star_night"
const VIEW_KEY:="own_wangan_star_night"
const PUBLIC_KEY:="wangan_star_night_public"
const REWARD:="wangan_star_chart"
const TITLE:="望安・七夕星圖夜"

const YEAR_DAYS:=56
const DAY_MINUTES:=1440
const INVITE_DAY:=19
const OPEN_FIRST:=20
const OPEN_LAST:=20
const REPLAY_FIRST:=21
const REPLAY_LAST:=22
const OPEN_MINUTE:=1080
const CLOSE_MINUTE:=1380
const SHOW_MINUTE:=1140
const REPLAY_OPEN:=480
const REPLAY_CLOSE:=1200

const STARS:=3
const MAX_YEAR:=100000
const MAX_ACTOR_LEN:=128
const MAX_PLAYERS:=4096
const RECORD_KEYS:=["board","claimed","contributors","personal","year"]
const NAMES:=["織女星","牛郎星","天津四"]
const CLUES:=[
	"銀河西岸最亮的藍白色星，旁邊有一小片菱形的小星。",
	"銀河東岸，兩顆小星一左一右陪著它，像扁擔挑著兩個孩子。",
	"在銀河正中央，十字形天鵝的尾巴上。",
]

const BAD_RECORD:="星圖夜的紀錄有問題，請重新載入。"
const BAD_ACTOR:="請重新加入世界再參加星圖夜。"
const BAD_EXTRA:="請重新操作星圖。"
const FUTURE:="星圖夜的年度比現在還新，請重新載入。"
const NOT_OPEN:="星圖夜在夏 7 日 19:00 開始觀星，夏 8、9 日白天 8:00–20:00 室內補辦。"
const WRONG:="這顆星好像不是這個名字，再對照線索看看。"
const ALREADY:="這顆星已經標好了。"
const NEED_ALL:="三顆星都標好，才能領取星圖。"
const NO_PART:="你沒有幫忙找星，這一夜就安心看星星吧。"
const GOT:="你領到了「望安・七夕星圖」。"
const CLAIMED:="星圖你已經領過了。"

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

## 回傳 {"phase","mode","mark","claim","watching","indoor"}；mode: outdoor / indoor / none。
static func _ctx(now:Variant,rain:bool) -> Dictionary:
	var c:=_clock(now)
	var day:int=int(c.day)
	var minute:int=int(c.minute)
	var phase:=_phase(day,minute)
	var night:bool=phase=="open" or (phase=="closed" and day==OPEN_LAST and minute>=CLOSE_MINUTE)
	var mode:="none"
	if phase=="replay":mode="indoor"
	elif night:mode="indoor" if rain else "outdoor"
	var show:bool=phase=="open" and minute>=SHOW_MINUTE
	return {"c":c,"phase":phase,"mode":mode,"mark":show or phase=="replay","claim":mode!="none",
		"watching":show and not rain,"indoor":mode=="indoor"}

# ------------------------------------------------------------------ clues --

static func answer(star:int,year:int) -> int:
	return posmod(star-year,STARS)

static func clues() -> Array:
	return CLUES.duplicate()

static func choices(year:int) -> Array:
	var out:Array=[]
	for j in STARS:out.append(NAMES[posmod(j+year,STARS)])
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
	if not v is Array or (v as Array).size()!=STARS:return false
	for b in v:
		if not b is bool:return false
	return true

static func _all(a:Array) -> bool:
	for b in a:
		if not bool(b):return false
	return true

static func valid(raw:Variant) -> bool:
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
	return i if i>=0 and i<STARS and str(i)==s else -1

static func apply(raw:Variant,actor:String,extra:String,now:Variant,rain:bool=false) -> Dictionary:
	var before:Dictionary={}
	if raw is Dictionary:before=(raw as Dictionary).duplicate(true)
	if not valid(raw):return _fail(BAD_RECORD,before)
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
	elif parts.size()==3 and parts[0]=="mark":
		var star:=_int_text(parts[1])
		var pick:=_int_text(parts[2])
		if star<0 or pick<0:return _fail(BAD_EXTRA,before)
		res=_mark(work,actor,ctx,star,pick,year)
	else:return _fail(BAD_EXTRA,before)
	if not bool(res["ok"]):return _fail(String(res["message"]),before)
	if not valid(work):return _fail(BAD_RECORD,before)
	return {"ok":true,"message":String(res["message"]),"state":work,"reward":bool(res.get("reward",false))}

static func _step(ok:bool,message:String,reward:bool=false) -> Dictionary:
	return {"ok":ok,"message":message,"reward":reward}

static func _own_marks(work:Dictionary,actor:String) -> Array:
	var p:Dictionary=work["personal"]
	return p[actor] if p.has(actor) else _blank()

static func _mark(work:Dictionary,actor:String,ctx:Dictionary,star:int,pick:int,year:int) -> Dictionary:
	if not bool(ctx["mark"]) or String(ctx["mode"])=="none":return _step(false,NOT_OPEN)
	var indoor:bool=bool(ctx["indoor"])
	var marks:Array=_own_marks(work,actor) if indoor else work["board"]
	if bool(marks[star]):return _step(false,ALREADY)
	if pick!=answer(star,year):return _step(false,WRONG)
	marks[star]=true
	if indoor:(work["personal"] as Dictionary)[actor]=marks
	else:(work["contributors"] as Dictionary)[actor]=true
	var name:String=NAMES[star]
	if _all(marks):return _step(true,"你標出了%s。星圖完成了，可以領取。"%name)
	return _step(true,"你標出了%s。"%name)

static func _claim(work:Dictionary,actor:String,ctx:Dictionary) -> Dictionary:
	if not bool(ctx["claim"]):return _step(false,NOT_OPEN)
	var claimed:Dictionary=work["claimed"]
	if claimed.has(actor):return _step(false,CLAIMED)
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
	var work:Dictionary=raw if valid(raw) and raw is Dictionary else {}
	var marks:Array=_blank()
	if String(ctx.mode)=="outdoor" and not work.is_empty() and int(work["year"])==year:
		marks=[]
		for b in (work["board"] as Array):marks.append(bool(b))
	return {"phase":String(ctx.phase),"year":year,"minute":int(c.minute),"watching":bool(ctx.watching),
		"indoor":bool(ctx.indoor),"clues":clues(),"choices":choices(year),"marks":marks,
		"can_mark":bool(ctx.mark) and not _all(marks),"can_claim":false,"claimed":false}

static func view(raw:Variant,actor:String,now:Variant,rain:bool=false) -> Dictionary:
	var out:Dictionary=shared_view(raw,now,rain)
	var ctx:=_ctx(now,rain)
	var year:int=int(out["year"])
	var work:Dictionary=raw if valid(raw) and raw is Dictionary else {}
	if not _actor_ok(actor) or work.is_empty():
		out["can_mark"]=bool(out["can_mark"]) and _actor_ok(actor)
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
	out["can_mark"]=bool(ctx.mark) and not _all(marks)
	var done:bool=_all(marks)
	var part:bool=bool(ctx.indoor) or (aligned and (work["contributors"] as Dictionary).has(actor))
	out["can_claim"]=bool(ctx.claim) and aligned and done and part and not bool(out["claimed"])
	return out
