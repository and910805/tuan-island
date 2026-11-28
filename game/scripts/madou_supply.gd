extends RefCounted
## 臺南・麻豆柚園「月夜晚餐」年度共用出貨（純規則）。
##
## 路線為遊戲世界裡從北門出發的原創路線，並非真實班次或時刻表。
## 每年秋季（年內第 32..37 天，0 起算，即秋 5..10 日，整天任何時刻）柚園開放：
## 三排柚樹各有兩顆候選（索引 0..5，第 n 排＝索引 2n、2n+1），每排挑一顆合適的
## （較大、沉手、黃綠色的熟果）→ 三顆都挑對才能裝箱 → 送出 → 送出後 TRAVEL_MINUTES
## 遊戲分鐘抵達（中途離線不影響，抵達只看遊戲時間）。
## 柚園不收蘋果，一律用柚子。
##
## 純函式：不讀檔、不看現實時鐘、不用亂數、不依賴世界行動者。
## 原始狀態 raw（可為 {}）只有：
##   {"year":int,            # 這份狀態屬於第幾年（1 起算）
##    "picked":[int,...],    # 已挑的候選索引（0..5，每排最多一個，依序）
##    "packed":int,          # 裝箱時的遊戲分鐘（選用）
##    "dispatched":int}      # 送出時的遊戲分鐘（選用）
## 不記錄任何人的身分。年份與目前年份不同＝舊年度，視為全新（不是延續）。

const KEY:="madou_supply"
const ACTION:="madou_supply"
const VIEW_KEY:="own_madou_supply"
const OPEN_FIRST:=32
const OPEN_LAST:=37
const TRAVEL_MINUTES:=90
const DAY_MINUTES:=1440
const YEAR_DAYS:=56
const ROWS:=3
const CANDIDATES:=6
const STATE_KEYS:=["year","picked","packed","dispatched"]
const VIEW_KEYS:=["year","phase","ripe","picked","packed","dispatched","arrived","remaining"]
const PHASES:=["upcoming","open","closed"]
const ROW_NAMES:=["第一排","第二排","第三排"]

const MSG_BAD_STATE:="柚園的紀錄對不上，這次不動它。"
const MSG_UPCOMING:="柚子還沒熟，要等到秋天 5 日到 10 日才開園採收。"
const MSG_CLOSED:="今年的採收期已經過了，等明年秋天再來。"
const MSG_BAD_VERB:="柚園裡沒有這個動作。"
const MSG_BAD_ARG:="請從三排柚樹各兩顆候選中挑一顆（編號 0 到 5）。"
const MSG_ALREADY_PICKED:="%s已經挑好了，不用再挑。"
const MSG_WRONG:="%s這顆還不合適：皮色還青，拿起來偏輕。再找果皮黃綠、托起來沉手的一顆。"
const MSG_PICK_OK:="%s挑好了一顆熟柚，已挑 %d／3。"
const MSG_NEED_PICKS:="三排都挑好熟柚才能裝箱，目前只有 %d／3。"
const MSG_ALREADY_PACKED:="今年的柚子已經裝箱了。"
const MSG_PACK_OK:="三顆熟柚裝箱完成，可以送出了。"
const MSG_NEED_PACK:="還沒裝箱，先挑好三顆熟柚並裝箱。"
const MSG_ALREADY_SENT:="今年的柚子已經送出了。"
const MSG_SEND_OK:="柚子箱送出了，約 90 遊戲分鐘後抵達。"


static func _now(now) -> int:
	if typeof(now)!=TYPE_INT and typeof(now)!=TYPE_FLOAT:
		return 0
	var f:float=float(now)
	if not is_finite(f) or f<0.0:
		return 0
	return int(minf(floorf(f),1.0e15))


## 整數（含 JSON 讀回的整數浮點數）→ int；否則回 null。
static func _int(v):
	if typeof(v)==TYPE_INT:
		return v
	if typeof(v)==TYPE_FLOAT:
		var f:float=v
		if is_finite(f) and f==floorf(f) and absf(f)<1.0e12:
			return int(f)
	return null


static func calendar(now) -> Dictionary:
	var m:int=_now(now)
	var year_minutes:int=YEAR_DAYS*DAY_MINUTES
	var day:int=(m%year_minutes)/DAY_MINUTES
	var phase:String="upcoming"
	if day>OPEN_LAST:
		phase="closed"
	elif day>=OPEN_FIRST:
		phase="open"
	return {"year":m/year_minutes+1,"phase":phase}


## 每年每排的熟果候選（0..5），純由年份決定。
static func ripe(year:int) -> Array[int]:
	var out:Array[int]=[]
	for row in range(ROWS):
		var bit:int=(((year-1)>>row)+row)&1
		out.append(row*2+bit)
	return out


static func _in_window(stamp:int,year:int) -> bool:
	var c:Dictionary=calendar(stamp)
	return int(c["year"])==year and String(c["phase"])=="open"


## 檢查並整理 raw；壞的回 null，好的回乾淨的 {} 或完整 Dictionary（year 為 int）。
static func _clean(raw,now:int):
	if typeof(raw)!=TYPE_DICTIONARY:
		return null
	var d:Dictionary=raw
	if d.is_empty():
		return {}
	for k in d.keys():
		if typeof(k)!=TYPE_STRING or not (String(k) in STATE_KEYS):
			return null
	var y=_int(d.get("year"))
	if y==null or int(y)<1 or int(y)>int(calendar(now)["year"]):
		return null
	var year:int=int(y)
	var good:Array[int]=ripe(year)
	var picked:Array[int]=[]
	var seen:Dictionary={}
	var pk=d.get("picked",[])
	if typeof(pk)!=TYPE_ARRAY or (pk as Array).size()>ROWS:
		return null
	for item in (pk as Array):
		var idx=_int(item)
		if idx==null or int(idx)<0 or int(idx)>=CANDIDATES:
			return null
		var slot:int=int(idx)/2
		if seen.has(slot) or good[slot]!=int(idx):
			return null
		seen[slot]=true
		picked.append(int(idx))
	var out:Dictionary={"year":year,"picked":picked}
	var packed_at:int=-1
	if d.has("packed"):
		var p=_int(d["packed"])
		if p==null or picked.size()!=ROWS or int(p)<0 or int(p)>now or not _in_window(int(p),year):
			return null
		packed_at=int(p)
		out["packed"]=packed_at
	if d.has("dispatched"):
		var s=_int(d["dispatched"])
		if s==null or packed_at<0 or int(s)<packed_at or int(s)>now or not _in_window(int(s),year):
			return null
		out["dispatched"]=int(s)
	return out


static func valid(raw,now) -> bool:
	return _clean(raw,_now(now))!=null


## 目前年度的整理後狀態；壞的或舊年度 → 全新。
static func _current(raw,now:int) -> Dictionary:
	var year:int=int(calendar(now)["year"])
	var c=_clean(raw,now)
	if c==null or (c as Dictionary).is_empty() or int((c as Dictionary)["year"])!=year:
		return {"year":year,"picked":[] as Array[int]}
	return c


static func view(raw,now) -> Dictionary:
	var m:int=_now(now)
	var cal:Dictionary=calendar(m)
	var s:Dictionary=_current(raw,m)
	var picked:Array[int]=[]
	for i in (s["picked"] as Array):
		picked.append(int(i))
	var sent:bool=s.has("dispatched")
	var arrive:int=-1
	if sent:
		arrive=int(s["dispatched"])+TRAVEL_MINUTES
	var arrived:bool=sent and m>=arrive
	var remaining:int=0
	if sent and not arrived:
		remaining=arrive-m
	return {
		"year":int(cal["year"]),
		"phase":String(cal["phase"]),
		"ripe":ripe(int(cal["year"])),
		"picked":picked,
		"packed":s.has("packed"),
		"dispatched":sent,
		"arrived":arrived,
		"remaining":remaining,
	}


static func _result(ok:bool,message:String,state:Dictionary) -> Dictionary:
	return {"ok":ok,"message":message,"state":state}


static func apply(raw,verb:String,arg:String,now) -> Dictionary:
	var m:int=_now(now)
	var keep:Dictionary={}
	if typeof(raw)==TYPE_DICTIONARY:
		keep=(raw as Dictionary).duplicate(true)
	if _clean(raw,m)==null:
		return _result(false,MSG_BAD_STATE,keep)
	var phase:String=String(calendar(m)["phase"])
	if phase=="upcoming":
		return _result(false,MSG_UPCOMING,keep)
	if phase=="closed":
		return _result(false,MSG_CLOSED,keep)
	var s:Dictionary=_current(raw,m)
	var picked:Array=s["picked"]
	match verb:
		"pick":
			if arg.length()!=1 or not (arg in ["0","1","2","3","4","5"]):
				return _result(false,MSG_BAD_ARG,keep)
			var idx:int=int(arg)
			var slot:int=idx/2
			for p in picked:
				if int(p)/2==slot:
					return _result(false,MSG_ALREADY_PICKED%ROW_NAMES[slot],keep)
			if ripe(int(s["year"]))[slot]!=idx:
				return _result(false,MSG_WRONG%ROW_NAMES[slot],keep)
			picked.append(idx)
			return _result(true,MSG_PICK_OK%[ROW_NAMES[slot],picked.size()],s)
		"pack":
			if not arg.is_empty():return _result(false,"到裝箱棚確認裝箱即可。",keep)
			if s.has("packed"):
				return _result(false,MSG_ALREADY_PACKED,keep)
			if picked.size()<ROWS:
				return _result(false,MSG_NEED_PICKS%picked.size(),keep)
			s["packed"]=m
			return _result(true,MSG_PACK_OK,s)
		"dispatch":
			if not arg.is_empty():return _result(false,"到轉運台確認寄出即可。",keep)
			if s.has("dispatched"):
				return _result(false,MSG_ALREADY_SENT,keep)
			if not s.has("packed"):
				return _result(false,MSG_NEED_PACK,keep)
			s["dispatched"]=m
			return _result(true,MSG_SEND_OK,s)
	return _result(false,MSG_BAD_VERB,keep)
