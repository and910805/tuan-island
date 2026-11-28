extends RefCounted
## 宜蘭・春圳開水日：純伺服器活動規則（無節點、無檔案、無亂數、無時鐘；時間由 World 傳入，單位為遊戲內分鐘）。
##
## 曆法（一年 56 天，春 5 日 = 4）：
##   INVITE_DAY=4 全天、OPEN_FIRST..OPEN_LAST=5 的 09:00 前仍是 invite；
##   正日 5：09:00–23:00 open（共用閘門，三道依序開）；SHOW_MINUTE(19:00) 起可晚間觀賞（有無完成皆可）；
##   REPLAY_FIRST..REPLAY_LAST=6..7：09:00–19:00 replay（個人補辦，各自從第一道開始）。
## 位置與歷史前置條件由 World 嚴格檢查；本模組只管時段、順序、紀錄與一生一次的獎勵。
##
## 紀錄（JSON 安全；null 或 {} 為空紀錄）：
##   {"year":int,"gates":[分鐘×3，-1 未開],"contributors":[id],"personal":{id:[分鐘×3]},"awarded":[id]}
##   跨年時 gates / contributors / personal 重來，awarded（終身領取）保留。
## 公開視圖不含任何身分；marks 為三道閘門開啟時刻（當日分鐘）或 -1。

const WEATHER=preload("res://scripts/weather.gd")

const ACTION:="lanyang_canal_day"
const KEY:="lanyang_canal_day"
const PUBLIC_KEY:="lanyang_canal_day_public"
const VIEW_KEY:="own_lanyang_canal_day"
const REWARD:="lanyang_sluice_model"
const REWARD_NAME:="木製水閘模型"
const TITLE:="宜蘭・春圳開水日"

const YEAR_DAYS:=56
const DAY_MINUTES:=1440
const INVITE_DAY:=4
const OPEN_FIRST:=5
const OPEN_LAST:=5
const REPLAY_FIRST:=6
const REPLAY_LAST:=7
const OPEN_MINUTE:=540
const CLOSE_MINUTE:=1380
const REPLAY_OPEN:=540
const REPLAY_CLOSE:=1140
const SHOW_MINUTE:=1140

const GATES:=3
const RECORD_KEYS:=["awarded","contributors","gates","personal","year"]
const MAX_YEAR:=100000
const MAX_IDS:=1024
const MAX_ACTOR_LEN:=128

const BAD_RECORD:="春圳開水日的紀錄有問題，請重新載入。"
const FUTURE:="春圳開水日的年度比現在還新，請重新載入。"
const NO_ACTOR:="請重新加入世界再參加春圳開水日。"
const BAD_EXTRA:="請選第 1、2、3 道閘門，或領取紀念。"
const NOT_YET:="春 5 日收請帖，春 6 日 09:00 開閘，春 7–8 日 09:00–19:00 補辦。"
const CLOSED:="今天的開水時間已經結束了。"
const ALREADY_OPEN:="這道閘門已經開啟了。"
const FULL:="今年的開閘紀錄已滿。"
const NOT_ELIGIBLE:="要先參與開閘，或自己補辦完三道閘門，才能領取紀念。"
const ALREADY_CLAIMED:="你已經領過蘭陽水閘模型了。"
const NO_ROOM:="紀念名單已滿，暫時無法領取。"

static func _clock(time:Variant) -> Dictionary:
	var t:float=WEATHER.safe_time(time)
	var day:int=int(WEATHER.day_index(t))
	return {"year":floori(float(day)/float(YEAR_DAYS)),"day":day%YEAR_DAYS,"minute":int(fmod(t,float(DAY_MINUTES)))}

static func _phase(day:int,minute:int) -> String:
	if day<INVITE_DAY:return "upcoming"
	if day==INVITE_DAY:return "invite"
	if day>=OPEN_FIRST and day<=OPEN_LAST:
		if minute<OPEN_MINUTE:return "invite"
		return "open" if minute<CLOSE_MINUTE else "closed"
	if day>=REPLAY_FIRST and day<=REPLAY_LAST:
		return "replay" if minute>=REPLAY_OPEN and minute<REPLAY_CLOSE else "closed"
	return "closed"

static func calendar(time:Variant) -> Dictionary:
	var c:=_clock(time)
	return {"year":int(c.year),"phase":_phase(int(c.day),int(c.minute))}

static func _watching(day:int,minute:int) -> bool:
	return day>=OPEN_FIRST and day<=OPEN_LAST and minute>=SHOW_MINUTE and minute<CLOSE_MINUTE

# ------------------------------------------------------------------ record --

static func _blank(year:int,awarded:Array=[]) -> Dictionary:
	return {"year":year,"gates":[-1,-1,-1],"contributors":[],"personal":{},"awarded":awarded.duplicate()}

static func _num(v:Variant,lo:int,hi:int) -> int:
	if typeof(v)!=TYPE_INT and typeof(v)!=TYPE_FLOAT:return lo-1
	if v<lo or v>hi:return lo-1
	if floorf(float(v))!=float(v):return lo-1
	return int(v)

static func _marks(raw:Variant) -> Variant:
	if not raw is Array:return null
	var list:Array=raw
	if list.size()!=GATES:return null
	var out:Array=[]
	for v in list:
		var n:=_num(v,-1,DAY_MINUTES-1)
		if n<-1 or (typeof(v)!=TYPE_INT and typeof(v)!=TYPE_FLOAT):return null
		if v<-1:return null
		out.append(n)
	for i in range(1,GATES):
		if out[i]>=0 and out[i-1]<0:return null
	return out

static func _ids(raw:Variant) -> Variant:
	if not raw is Array:return null
	var list:Array=raw
	if list.size()>MAX_IDS:return null
	var seen:={}
	for id in list:
		if not id is String or String(id).is_empty() or String(id).length()>MAX_ACTOR_LEN or seen.has(id):return null
		seen[id]=true
	return list.duplicate()

## -> {"ok":bool,"rec":Dictionary}（rec 已正規化為整數）。
static func _load(raw:Variant) -> Dictionary:
	if raw==null:return {"ok":true,"rec":_blank(-1)}
	if not raw is Dictionary:return {"ok":false,"rec":_blank(-1)}
	var d:Dictionary=raw
	if d.is_empty():return {"ok":true,"rec":_blank(-1)}
	if d.size()!=RECORD_KEYS.size():return {"ok":false,"rec":_blank(-1)}
	for k in RECORD_KEYS:
		if not d.has(k):return {"ok":false,"rec":_blank(-1)}
	var bad:={"ok":false,"rec":_blank(-1)}
	var year:=_num(d.year,-1,MAX_YEAR)
	if year<-1 or typeof(d.year)==TYPE_BOOL:return bad
	var gates:Variant=_marks(d.gates)
	var who:Variant=_ids(d.contributors)
	var awarded:Variant=_ids(d.awarded)
	if gates==null or who==null or awarded==null or not d.personal is Dictionary:return bad
	var personal:Dictionary={}
	var src:Dictionary=d.personal
	if src.size()>MAX_IDS:return bad
	for id in src.keys():
		if not id is String or String(id).is_empty() or String(id).length()>MAX_ACTOR_LEN:return bad
		var m:Variant=_marks(src[id])
		if m==null:return bad
		personal[id]=m
	if (Array(who).is_empty())!=(int(Array(gates)[0])<0):return bad
	if year<0 and (not Array(who).is_empty() or not personal.is_empty()):return bad
	return {"ok":true,"rec":{"year":year,"gates":gates,"contributors":who,"personal":personal,"awarded":awarded}}

static func valid(raw:Variant) -> bool:
	return bool(_load(raw).ok)

static func _roll(rec:Dictionary,year:int) -> Dictionary:
	if int(rec.year)==year:return rec
	return _blank(year,rec.awarded)

static func _count(marks:Array) -> int:
	var n:=0
	for m in marks:
		if int(m)>=0:n+=1
	return n

static func _own_marks(rec:Dictionary,actor:String,phase:String) -> Array:
	if phase=="replay":
		return Array(rec.personal.get(actor,[-1,-1,-1])).duplicate()
	return Array(rec.gates).duplicate()

static func _eligible(rec:Dictionary,actor:String,year:int) -> bool:
	if int(rec.year)!=year:return false
	if int(rec.gates[2])>=0 and rec.contributors.has(actor):return true
	return rec.personal.has(actor) and int(rec.personal[actor][2])>=0

static func _base(rec:Dictionary,c:Dictionary,phase:String,marks:Array) -> Dictionary:
	var n:=_count(marks)
	return {"phase":phase,"year":int(c.year),"minute":int(c.minute),"watching":_watching(int(c.day),int(c.minute)),
		"next_gate":n,"count":n,"marks":marks}

static func _fresh_view(raw:Variant,c:Dictionary) -> Dictionary:
	var l:=_load(raw)
	var rec:Dictionary=l.rec if l.ok else _blank(-1)
	return _roll(rec,int(c.year))

## 公開視圖：全島共用的三道閘門，不含任何身分。
static func shared_view(raw:Variant,time:Variant) -> Dictionary:
	var c:=_clock(time)
	var rec:=_fresh_view(raw,c)
	var out:=_base(rec,c,_phase(int(c.day),int(c.minute)),Array(rec.gates).duplicate())
	out["complete"]=int(out.count)==GATES
	return out

## 本人視圖：補辦日看自己的閘門，其餘看共用閘門。
static func view(raw:Variant,actor:String,time:Variant) -> Dictionary:
	var c:=_clock(time)
	var rec:=_fresh_view(raw,c)
	var phase:=_phase(int(c.day),int(c.minute))
	var out:=_base(rec,c,phase,_own_marks(rec,actor,phase))
	var eligible:=not actor.is_empty() and _eligible(rec,actor,int(c.year))
	var claimed: bool = rec.awarded.has(actor)
	out["claimed"]=claimed
	out["can_claim"]=eligible and not claimed
	return out

static func apply(raw:Variant,actor:String,extra:String,time:Variant) -> Dictionary:
	var l:=_load(raw)
	if not l.ok:return _fail(raw,BAD_RECORD)
	if actor.is_empty() or actor.length()>MAX_ACTOR_LEN:return _fail(raw,NO_ACTOR)
	var c:=_clock(time)
	var year:=int(c.year)
	var rec:Dictionary=l.rec
	if int(rec.year)>year:return _fail(raw,FUTURE)
	var phase:=_phase(int(c.day),int(c.minute))
	var message:=""
	var reward:={}
	if extra=="claim":
		if not _eligible(rec,actor,year):return _fail(raw,NOT_ELIGIBLE)
		if rec.awarded.has(actor):return _fail(raw,ALREADY_CLAIMED)
		if rec.awarded.size()>=MAX_IDS:return _fail(raw,NO_ROOM)
		rec.awarded.append(actor)
		reward={"item":REWARD,"name":REWARD_NAME,"count":1}
		message="領到了%s。"%REWARD_NAME
	elif extra in ["gate:0","gate:1","gate:2"]:
		if phase!="open" and phase!="replay":
			return _fail(raw,CLOSED if phase=="closed" and int(c.day)>INVITE_DAY else NOT_YET)
		var i:=int(extra.right(1))
		rec=_roll(rec,year)
		var marks:Array=_own_marks(rec,actor,phase)
		if marks[i]>=0:return _fail(raw,ALREADY_OPEN)
		if i>0 and marks[i-1]<0:
			return _fail(raw,"要依序開閘：請先開第 %d 道閘門，才能開第 %d 道。"%[i,i+1])
		if phase=="open":
			if not rec.contributors.has(actor) and rec.contributors.size()>=MAX_IDS:return _fail(raw,FULL)
			rec.gates[i]=int(c.minute)
			if not rec.contributors.has(actor):rec.contributors.append(actor)
			marks=rec.gates
			message="第 %d 道閘門開了，春水往下一段流去。"%(i+1)
			if i==GATES-1:message="三道閘門都開了，春水流進田裡，參與的人可以領取紀念。"
		else:
			if not rec.personal.has(actor) and rec.personal.size()>=MAX_IDS:return _fail(raw,FULL)
			marks[i]=int(c.minute)
			rec.personal[actor]=marks
			message="補辦：第 %d 道閘門開了。"%(i+1)
			if i==GATES-1:message="補辦完成，三道閘門都開了，可以領取紀念。"
	else:
		return _fail(raw,BAD_EXTRA)
	if not valid(rec):return _fail(raw,BAD_RECORD)
	return {"ok":true,"state":rec,"message":message,"reward":reward}

static func _fail(raw:Variant,message:String) -> Dictionary:
	var state:Variant={}
	if raw is Dictionary:state=raw.duplicate(true)
	return {"ok":false,"state":state,"message":message,"reward":{}}
