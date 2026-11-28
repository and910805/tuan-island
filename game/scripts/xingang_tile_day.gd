extends RefCounted
## 原創「新港・陶彩日」：純主機規則（無節點、無檔案、無亂數、無時鐘；時間由呼叫端傳入）。
##
## 曆法：一年 56 天（零基）。春 2 日 = 第 1 天 = INVITE_DAY，全天 "invite"。
##   春 3 日（第 2 天）09:00–20:00 "open"（09:00 前仍為 invite）；17:00 開窯揭曉（SHOW_MINUTE，可觀看）。
##   春 4 日（第 3 天）09:00–20:00 "replay"（個人重玩）；其餘 "closed"。
## 共同拼貼：open 且 17:00 前，每人每年可選 1 款釉色 (0-2) + 1 款圖樣 (0-2)，送出個人磚「恰好一次」。
##   17:00 後，當年有送出的貢獻者可領紀念品（每位玩家終身一次）；其他人只能觀看。
## 重玩：replay 期間可自行選擇並私下送出（每年一次），立即可領，絕不改動共同拼貼。
## 紀錄：{} 有效。{"year","tiles":{actor:[g,p]},"replay":{actor:[g,p]},"claimed":{actor:true}}
##   跨年清 tiles/replay，保留 claimed。純 JSON 型別，數字接受 int/float 整數值。
##
## 公開 API：
##   calendar(now) -> {"phase","year","minute"}
##   valid(raw, now=null) -> bool
##   apply(raw, actor, extra, now) -> {"ok","message","state","reward":bool}
##       extra："tile:<0-2>:<0-2>" 或 "claim"；失敗時 state 為原紀錄副本
##   view(raw, actor, now) / shared_view(raw, now) -> {
##       "phase","year","minute","watching","can_submit","can_claim","claimed",
##       "own_tile":[] 或 [g,p],"gallery":[[g,p]...]（不含身分，揭曉前為空）,
##       "focus":{"glaze","pattern","glaze_name","pattern_name"},"palettes":[3],"patterns":[3]}
##     shared_view 不含任何身分：own_tile=[]、can_submit=false、can_claim=false、claimed=false。

const WEATHER=preload("res://scripts/weather.gd")

const KEY:="xingang_tile_day"
const ACTION:="xingang_tile_day"
const VIEW_KEY:="own_xingang_tile_day"
const PUBLIC_KEY:="xingang_tile_day_public"
const REWARD:="xingang_ceramic_plaque"
const TITLE:="新港・陶彩日"

const YEAR_DAYS:=56
const DAY_MINUTES:=1440
const INVITE_DAY:=1
const OPEN_FIRST:=2
const OPEN_LAST:=2
const REPLAY_FIRST:=3
const REPLAY_LAST:=3
const OPEN_MINUTE:=540
const CLOSE_MINUTE:=1200
const SHOW_MINUTE:=1020

const CHOICES:=3
const MAX_YEAR:=100000
const MAX_ACTOR_LEN:=128
const MAX_PLAYERS:=4096
const MOSAIC_CAP:=24
const RECORD_KEYS:=["claimed","replay","tiles","year"]

const PALETTES:=["松綠釉","朱紅釉","蛋黃釉"]
const PATTERNS:=["回紋","魚鱗","菱花"]

const BAD_RECORD:="陶彩日的紀錄有問題，請重新載入。"
const BAD_ACTOR:="請重新加入世界再參加陶彩日。"
const BAD_EXTRA:="請重新選擇釉色與圖樣。"
const FUTURE:="陶彩日的年度比現在還新，請重新載入。"
const NOT_OPEN:="陶彩日在春 3 日 09:00–20:00 舉行，17:00 開窯；春 4 日可補做。"
const LATE:="已經開窯了，這一年的彩磚不能再送出，來看看大家的作品吧。"
const ALREADY:="這一年的彩磚已經送出了。"
const NO_PART:="你沒有送出彩磚，這一天就安靜欣賞吧。"
const NOT_YET:="開窯後（17:00）才能領取紀念品。"
const GOT:="你領到了「新港彩陶牌」。"
const CLAIMED:="陶瓷紀念牌你已經領過了。"
const SUBMITTED:="彩磚已送進共同拼貼，等 17:00 開窯揭曉。"
const SUBMITTED_REPLAY:="重玩彩磚完成了，可以領取紀念牌。"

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
	if day>=REPLAY_FIRST and day<=REPLAY_LAST and minute>=OPEN_MINUTE and minute<CLOSE_MINUTE:return "replay"
	return "closed"

static func calendar(now:Variant) -> Dictionary:
	var c:=_clock(now)
	return {"phase":_phase(int(c.day),int(c.minute)),"year":int(c.year),"minute":int(c.minute)}

static func _ctx(now:Variant) -> Dictionary:
	var c:=_clock(now)
	var day:int=int(c.day)
	var minute:int=int(c.minute)
	var phase:=_phase(day,minute)
	var open_day:bool=day>=OPEN_FIRST and day<=OPEN_LAST
	var shown:bool=(open_day and minute>=SHOW_MINUTE) or day>OPEN_LAST
	return {"c":c,"phase":phase,"day":day,"minute":minute,
		"submit_shared":phase=="open" and minute<SHOW_MINUTE,
		"submit_replay":phase=="replay",
		"watching":phase=="open" and minute>=SHOW_MINUTE,
		"shown":shown,
		"claim_shared":open_day and minute>=SHOW_MINUTE,
		"claim_replay":phase=="replay"}

## 每年的焦點（當地主題）：輪轉釉色與圖樣。
static func focus(year:int) -> Dictionary:
	var g:int=posmod(year,CHOICES)
	var p:int=posmod(year*2+1,CHOICES)
	return {"glaze":g,"pattern":p,"glaze_name":PALETTES[g],"pattern_name":PATTERNS[p]}

# ------------------------------------------------------------------ record --

static func fresh() -> Dictionary:
	return {}

static func _blank_record(year:int) -> Dictionary:
	return {"year":year,"tiles":{},"replay":{},"claimed":{}}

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

static func _tile_ok(v:Variant) -> bool:
	if not v is Array or (v as Array).size()!=2:return false
	for x in v:
		if not _whole(x,0,CHOICES-1):return false
	return true

static func _pair(v:Array) -> Array:
	return [int(v[0]),int(v[1])]

static func _shape(raw:Variant) -> bool:
	if not raw is Dictionary:return false
	var d:Dictionary=raw
	if d.is_empty():return true
	if d.size()!=RECORD_KEYS.size():return false
	for k in RECORD_KEYS:
		if not d.has(k):return false
	if not _whole(d["year"],0,MAX_YEAR):return false
	for k in ["tiles","replay","claimed"]:
		if not d[k] is Dictionary or (d[k] as Dictionary).size()>MAX_PLAYERS:return false
	for k in ["tiles","replay"]:
		for id in d[k]:
			if not _actor_ok(id) or not _tile_ok(d[k][id]):return false
	for id in d["claimed"]:
		if not _actor_ok(id) or d["claimed"][id]!=true:return false
	return true

## now 為 null（預設）只驗結構；給 now 時，年度比現在新的紀錄視為無效。
static func valid(raw:Variant,now:Variant=null) -> bool:
	if not _shape(raw):return false
	if now==null:return true
	var d:Dictionary=raw
	return d.is_empty() or int(d["year"])<=int(_clock(now).year)

# ------------------------------------------------------------------ action --

static func _fail(message:String,state:Dictionary) -> Dictionary:
	return {"ok":false,"message":message,"state":state,"reward":false}

static func _int_text(s:String) -> int:
	if not s.is_valid_int():return -1
	var i:int=s.to_int()
	return i if i>=0 and i<CHOICES and str(i)==s else -1

static func _step(ok:bool,message:String,reward:bool=false) -> Dictionary:
	return {"ok":ok,"message":message,"reward":reward}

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
	elif int(work["year"])<year:
		work["year"]=year
		work["tiles"]={}
		work["replay"]={}
	var parts:PackedStringArray=extra.split(":")
	var res:Dictionary
	if extra=="claim":res=_claim(work,actor,ctx)
	elif parts.size()==3 and parts[0]=="tile":
		var g:=_int_text(parts[1])
		var p:=_int_text(parts[2])
		if g<0 or p<0:return _fail(BAD_EXTRA,before)
		res=_submit(work,actor,ctx,g,p)
	else:return _fail(BAD_EXTRA,before)
	if not bool(res["ok"]):return _fail(String(res["message"]),before)
	if not _shape(work):return _fail(BAD_RECORD,before)
	return {"ok":true,"message":String(res["message"]),"state":work,"reward":bool(res.get("reward",false))}

static func _submit(work:Dictionary,actor:String,ctx:Dictionary,g:int,p:int) -> Dictionary:
	var key:String
	if bool(ctx["submit_shared"]):key="tiles"
	elif bool(ctx["submit_replay"]):key="replay"
	elif String(ctx["phase"])=="open":return _step(false,LATE)
	else:return _step(false,NOT_OPEN)
	var store:Dictionary=work[key]
	if store.has(actor):return _step(false,ALREADY)
	if key=="tiles" and store.size()>=MOSAIC_CAP:
		return _step(false,"今天的陶片牆已排滿，明天還能在拼陶桌補做。")
	if store.size()>=MAX_PLAYERS:return _step(false,BAD_RECORD)
	store[actor]=[g,p]
	if key=="tiles":return _step(true,SUBMITTED)
	return _step(true,"陶片已補做完成。你已經收藏過彩陶牌。" if work.claimed.has(actor) else SUBMITTED_REPLAY)

static func _claim(work:Dictionary,actor:String,ctx:Dictionary) -> Dictionary:
	var claimed:Dictionary=work["claimed"]
	var shared_ok:bool=bool(ctx["claim_shared"]) or bool(ctx["claim_replay"])
	if not shared_ok:
		return _step(false,NOT_YET if String(ctx["phase"])=="open" else NOT_OPEN)
	if claimed.has(actor):return _step(false,CLAIMED)
	var eligible:bool=(work["tiles"] as Dictionary).has(actor)
	if bool(ctx["claim_replay"]) and (work["replay"] as Dictionary).has(actor):eligible=true
	if not eligible:return _step(false,NO_PART)
	if claimed.size()>=MAX_PLAYERS:return _step(false,BAD_RECORD)
	claimed[actor]=true
	return _step(true,GOT,true)

# ------------------------------------------------------------------ views --

static func _gallery(work:Dictionary,year:int,ctx:Dictionary) -> Array:
	var out:Array=[]
	if work.is_empty() or int(work["year"])!=year or not bool(ctx["shown"]):return out
	for id in work["tiles"]:out.append(_pair(work["tiles"][id]))
	## 以內容排序，避免順序洩漏身分
	out.sort_custom(func(a,b): return int(a[0])*CHOICES+int(a[1])<int(b[0])*CHOICES+int(b[1]))
	return out

static func shared_view(raw:Variant,now:Variant) -> Dictionary:
	var ctx:=_ctx(now)
	var year:int=int((ctx.c as Dictionary).year)
	var work:Dictionary=raw if _shape(raw) and raw is Dictionary else {}
	return {"phase":String(ctx.phase),"year":year,"minute":int(ctx.minute),
		"watching":bool(ctx.watching),"can_submit":false,"can_claim":false,"claimed":false,
		"own_tile":[],"gallery":_gallery(work,year,ctx),
		"focus":focus(year),"palettes":PALETTES.duplicate(),"patterns":PATTERNS.duplicate()}

static func view(raw:Variant,actor:String,now:Variant) -> Dictionary:
	var out:Dictionary=shared_view(raw,now)
	var ctx:=_ctx(now)
	var year:int=int(out["year"])
	var work:Dictionary=raw if _shape(raw) and raw is Dictionary else {}
	if not _actor_ok(actor):return out
	var aligned:bool=not work.is_empty() and int(work["year"])==year
	var tiles:Dictionary=work["tiles"] if aligned else {}
	var replay:Dictionary=work["replay"] if aligned else {}
	var claimed:bool=not work.is_empty() and (work["claimed"] as Dictionary).has(actor)
	out["claimed"]=claimed
	if bool(ctx.submit_replay) and replay.has(actor):out["own_tile"]=_pair(replay[actor])
	elif tiles.has(actor):out["own_tile"]=_pair(tiles[actor])
	if bool(ctx.submit_shared):out["can_submit"]=not tiles.has(actor)
	elif bool(ctx.submit_replay):out["can_submit"]=not replay.has(actor)
	var eligible:bool=tiles.has(actor) or (bool(ctx.claim_replay) and replay.has(actor))
	out["can_claim"]=(bool(ctx.claim_shared) or bool(ctx.claim_replay)) and eligible and not claimed
	return out
