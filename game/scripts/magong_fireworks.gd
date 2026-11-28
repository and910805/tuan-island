extends RefCounted
## 原創「澎湖・港灣花火夜」：純主機規則（無節點、無檔案、無亂數、無時鐘；時間由呼叫端傳入）。
## 背景只取材自交通部觀光署「澎湖國際海上花火節」的地區意象；港灣地景為遊戲縮編的原創場景，
## 不主張真實碼頭、航線、班次、施放地點或節目內容。人物、台詞、燈色與玩法皆為《糰糰島》原創。
## 常數由協調者先行定稿（work/claude-agents/magong-fireworks/contract.md）；規則函式由 Worker 1 補齊。
## Worker 2/3 只讀常數，不改本檔。

const WEATHER=preload("res://scripts/weather.gd")

# ── 識別碼 ───────────────────────────────────────────────
const REGION:="magong"
const KEY:="magong_fireworks"            # world.state 鍵＝功能鍵＝日曆 id
const ACTION:="magong_fireworks"         # Session.perform 動作
const VIEW_KEY:="own_magong_fireworks"   # 每位玩家的快照
const PUBLIC_KEY:="magong_fireworks_public"
const TITLE:="澎湖・港灣花火夜"
const REGION_NAME:="澎湖・馬公港邊"
const POINT_PREFIX:="magong:"
const SOURCE_NAME:="交通部觀光署・澎湖國際海上花火節"
const SOURCE_URL:="https://www.taiwan.net.tw/m1.aspx?lid=081720&sNo=0001019"   # 取自規劃書 s19 連結

# ── 紀念品（終身第一次在岸邊看完花火時給一次；之後每年只記手帳） ──
const REWARD:="magong_harbor_lamp"
const REWARD_NAME:="港灣小燈"

# ── 音樂與音效（Codex 擁有 soft_audio.gd 與 assets/music/*.ogg） ──
const TRACK_DAILY:="magong"               # res://assets/music/magong.ogg
const TRACK_FESTIVAL:="magong_fireworks"  # res://assets/music/magong_fireworks.ogg
# 先用既有 cue；Codex 之後可在 soft_audio.gd 補上 magong_* 專屬音效（未知 id 會退回 "action"）。
const CUE_EVENTS:=["panel","arrive","light","change","hint","watch","keepsake","burst","skip","replay","memory","board","host"]
const EVENT_CUES:={"panel":"action","arrive":"action","light":"action","change":"action","hint":"notice","watch":"reward","keepsake":"reward","burst":"action","skip":"action","replay":"journal_page","memory":"journal_page","board":"journal_page","host":"action"}
const FUTURE_CUES:={"light":"magong_lantern","burst":"magong_burst","watch":"magong_watch"}   # Codex 可選擇實作；UI 先查 app.sound.sounds.has(id)

# ── 地圖（80×60 格；北側是陸地街區，南側是港灣海面） ─────
const GRID_SIZE:=Vector2i(80,60)
const BOUNDS:=Rect2i(10,10,60,40)          # 10..69 × 10..49
const BAY:=Rect2i(10,38,60,12)             # y 38..49 港灣海面，不可走（碼頭除外）
const PROMENADE:=Rect2i(12,35,56,3)        # x 12..67, y 35..37 海堤步道，可走
const FERRY_PIER:=Rect2i(18,38,3,6)        # x 18..20, y 38..43 交通船碼頭（乾碼頭），可走
const VIEW_PIER:=Rect2i(44,38,4,5)         # x 44..47, y 38..42 觀景突堤，可走
const PIERS:=[FERRY_PIER,VIEW_PIER]
const BOAT:=Rect2i(21,40,3,2)              # 停在碼頭東側水面的回程交通船（只畫，不可走）
const BUILDINGS:=[Rect2i(14,12,10,6),Rect2i(28,12,12,6),Rect2i(46,12,10,6),Rect2i(60,14,7,7)]   # 北側街屋，實心
const STATION:=Vector2i(19,43)             # 碼頭尾端的渡船站牌
const ARRIVAL:=Vector2(19.5,42.5)
const SITES:=["west","center","east"]      # 三串海堤燈，也是燈色順序（西→東）
const SITE_CELLS:={"board":Vector2i(30,31),"west":Vector2i(16,35),"center":Vector2i(36,35),"east":Vector2i(60,35)}
const SITE_LABELS:={"board":"港邊地圖看板","west":"西堤燈架","center":"中堤燈架","east":"東堤燈架"}
const HOST_CELL:=Vector2i(31,31)           # 主持人站在看板東側一格
const HOST_NAMES:={"captain":"老船長","xiaoli":"小栗"}
const WATCH_SPOTS:={"pier":Vector2i(45,41),"west":Vector2i(24,37),"east":Vector2i(54,37)}
const STALLS:=[Vector2i(22,32),Vector2i(40,32),Vector2i(50,32)]   # 黃昏小攤（裝飾，可穿越的布棚，不是實心）
const REACH:=2.6
const WATCH_REACH:=3.0

# ── 曆法（一年 56 天；夏 = 14..27） ──────────────────────
const YEAR_DAYS:=56
const DAY_MINUTES:=1440
const INVITE_DAY:=15      # 夏 2 日
const OPEN_FIRST:=16      # 夏 3 日
const OPEN_LAST:=17       # 夏 4 日（相鄰兩晚，各自獨立）
const OPEN_MINUTE:=960    # 16:00 黃昏小攤、掛燈開始
const SHOW_MINUTE:=1140   # 19:00 花火開演；燈色鎖定
const CLOSE_MINUTE:=1320  # 22:00 散場；交通船照常開

# ── 燈色 ─────────────────────────────────────────────────
const COLORS:=["warm","coral","ocean"]
const COLOR_NAMES:={"warm":"暖金","coral":"珊瑚紅","ocean":"海藍"}
const COLOR_RGB:={"warm":Color(1.0,0.78,0.36),"coral":Color(1.0,0.48,0.42),"ocean":Color(0.36,0.70,1.0)}
const DEFAULT_COLOR:="warm"   # 沒人掛的燈架在花火裡以暖金示範；公開視圖另標 lit=false
const SHOW_SECONDS:=8.0       # 本機像素花火短片長度（6–10 秒）

# ── 主持人輪替（奇數年老船長／偶數年小栗） ───────────────
static func host_for(year:int) -> String:
	return "captain" if posmod(year-1,2)==0 else "xiaoli"

# ══════════════════════════════════════════════════════════
# 規則函式（Worker 1）。見 contract.md「Rules」段。
# ══════════════════════════════════════════════════════════

const MAX_YEAR:=100000
const MAX_ACTOR_LEN:=128
const MAX_PLAYERS:=4096
const MAX_ARCHIVE:=256
const MAX_LOG_YEARS:=256
const NIGHTS:=["16","17"]
const RECORD_KEYS:=["archive","keepsake","log","nights","year"]
const VERBS:=["light","watch"]

const BAD_RECORD:="港灣花火夜的紀錄有問題，請重新載入。"
const BAD_ACTOR:="請重新加入世界再參加花火夜。"
const BAD_REQUEST:="請重新選擇要做的事。"
const BAD_ARG:="請重新選擇燈架與燈色，或岸邊觀景處。"
const FUTURE:="花火夜的年度比現在還新，請重新載入。"
const NOT_OPEN:="港灣花火夜在夏 3、4 日 16:00 起掛燈，19:00–22:00 看花火。"
const LOCKED:="花火已經開演，燈色就照現在的樣子。"
const OVER:="今晚的花火已經散場，燈架收起來了。"
const SAME_COLOR:="這串燈已經是這個顏色了。"
const WATCH_NOT_OPEN:="花火在夏 3、4 日 19:00–22:00 開演，先到港邊逛逛吧。"
const WATCH_DUP:="今年的岸邊觀景已經記在手帳裡了。"

# ── 曆法 ─────────────────────────────────────────────────
static func _clock(now:Variant) -> Dictionary:
	var t:float=WEATHER.safe_time(now)
	var day:int=int(WEATHER.day_index(t))
	return {"year":floori(float(day)/float(YEAR_DAYS))+1,"day":day%YEAR_DAYS,"minute":int(fmod(t,float(DAY_MINUTES)))}

static func _phase(day:int,minute:int) -> String:
	if day<INVITE_DAY:return "upcoming"
	if day==INVITE_DAY:return "invite"
	if day==OPEN_FIRST or day==OPEN_LAST:
		if minute<OPEN_MINUTE:return "invite" if day==OPEN_FIRST else "interval"
		if minute<SHOW_MINUTE:return "prep"
		if minute<CLOSE_MINUTE:return "show"
		return "interval" if day==OPEN_FIRST else "closed"
	return "closed"

static func _night_of(day:int) -> String:
	return str(day) if day==OPEN_FIRST or day==OPEN_LAST else ""

static func calendar(now:Variant) -> Dictionary:
	var c:=_clock(now)
	return {"year":int(c.year),"day":int(c.day),"minute":int(c.minute),"phase":_phase(int(c.day),int(c.minute)),"night":_night_of(int(c.day))}

static func is_festival(phase:String) -> bool:
	return phase=="prep" or phase=="show"

static func _ctx(now:Variant) -> Dictionary:
	var c:=calendar(now)
	c["festival"]=is_festival(String(c["phase"]))
	c["show"]=String(c["phase"])=="show"
	return c

# ── 位置 ─────────────────────────────────────────────────
static func in_bounds(cell:Vector2i) -> bool:
	return BOUNDS.has_point(cell)

static func walkable(cell:Vector2i) -> bool:
	if not BOUNDS.has_point(cell) or BOAT.has_point(cell):return false
	for b in BUILDINGS:
		if (b as Rect2i).has_point(cell):return false
	if BAY.has_point(cell):
		for p in PIERS:
			if (p as Rect2i).has_point(cell):return true
		return false
	return true

static func site_at(cell:Vector2i) -> String:
	for k in SITE_CELLS:
		if SITE_CELLS[k]==cell:return String(k)
	return ""

static func spot_at(cell:Vector2i) -> String:
	for k in WATCH_SPOTS:
		if WATCH_SPOTS[k]==cell:return String(k)
	return ""

static func in_reach(pos:Vector2,cell:Vector2i,r:float) -> bool:
	if not is_finite(pos.x) or not is_finite(pos.y):return false
	return pos.distance_to(Vector2(cell)+Vector2(0.5,0.5))<=r

static func cue(event:String) -> String:
	return String(EVENT_CUES.get(event,"action"))

static func track_for(phase:String) -> String:
	return TRACK_FESTIVAL if is_festival(phase) else TRACK_DAILY

# ── 紀錄 ─────────────────────────────────────────────────
static func fresh() -> Dictionary:
	return {}

static func _blank(year:int) -> Dictionary:
	return {"year":year,"nights":{},"archive":{},"log":{},"keepsake":{}}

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

static func _color_ok(v:Variant) -> bool:
	return v is String and COLORS.has(String(v))

static func _palette_ok(v:Variant) -> bool:
	if not v is Array or (v as Array).size()!=SITES.size():return false
	for c in v:
		if not _color_ok(c):return false
	return true

static func _actors_ok(v:Variant) -> bool:
	if not v is Dictionary or (v as Dictionary).size()>MAX_PLAYERS:return false
	for id in v:
		if not _actor_ok(id) or not v[id] is bool or not bool(v[id]):return false
	return true

static func _night_shape(v:Variant) -> bool:
	if not v is Dictionary or (v as Dictionary).size()!=2 or not v.has("lanterns") or not v.has("watchers"):return false
	var ls:Variant=v["lanterns"]
	if not ls is Dictionary or (ls as Dictionary).size()>SITES.size():return false
	for s in ls:
		if not s is String or not SITES.has(String(s)):return false
		var e:Variant=ls[s]
		if not e is Dictionary or (e as Dictionary).size()!=2 or not e.has("color") or not _color_ok(e["color"]) or not e.has("who") or not _actors_ok(e["who"]):return false
	return _actors_ok(v["watchers"])

static func _year_key(k:Variant) -> bool:
	if not k is String or not String(k).is_valid_int():return false
	var y:int=int(String(k))
	return y>=1 and y<=MAX_YEAR and str(y)==String(k)

static func _shape(raw:Variant) -> bool:
	if not raw is Dictionary:return false
	var d:Dictionary=raw
	if d.is_empty():return true
	if d.size()!=RECORD_KEYS.size():return false
	for k in RECORD_KEYS:
		if not d.has(k):return false
	if not _whole(d["year"],1,MAX_YEAR):return false
	if not d["nights"] is Dictionary or (d["nights"] as Dictionary).size()>NIGHTS.size():return false
	for n in d["nights"]:
		if not n is String or not NIGHTS.has(String(n)) or not _night_shape(d["nights"][n]):return false
	if not d["archive"] is Dictionary or (d["archive"] as Dictionary).size()>MAX_ARCHIVE:return false
	for y in d["archive"]:
		if not _year_key(y):return false
		var e:Variant=d["archive"][y]
		if not e is Dictionary or (e as Dictionary).is_empty() or (e as Dictionary).size()>NIGHTS.size():return false
		for n in e:
			if not n is String or not NIGHTS.has(String(n)) or not _palette_ok(e[n]):return false
	if not d["log"] is Dictionary or (d["log"] as Dictionary).size()>MAX_PLAYERS:return false
	for id in d["log"]:
		if not _actor_ok(id):return false
		var ys:Variant=d["log"][id]
		if not ys is Dictionary or (ys as Dictionary).is_empty() or (ys as Dictionary).size()>MAX_LOG_YEARS:return false
		for y in ys:
			if not _year_key(y):return false
			var e:Variant=ys[y]
			if not e is Dictionary or (e as Dictionary).size()!=2 or not e.has("night") or not e["night"] is String or not NIGHTS.has(String(e["night"])) or not e.has("palette") or not _palette_ok(e["palette"]):return false
	return _actors_ok(d["keepsake"])

## now 為 null 只驗結構；給 now 時，年度比現在新的紀錄無效。
static func valid(raw:Variant,now:Variant=null) -> bool:
	if not _shape(raw):return false
	if now==null:return true
	var d:Dictionary=raw
	return d.is_empty() or int(d["year"])<=int(_clock(now).year)

static func _clean_actors(src:Dictionary) -> Dictionary:
	var out:={}
	for id in src:out[String(id)]=true
	return out

static func _clean_palette(src:Array) -> Array:
	var out:=[]
	for c in src:out.append(String(c))
	return out

static func _clean(raw:Dictionary) -> Dictionary:
	if raw.is_empty():return {}
	var out:Dictionary=_blank(int(raw["year"]))
	for n in raw["nights"]:
		var src:Dictionary=raw["nights"][n]
		var ls:={}
		for s in src["lanterns"]:ls[String(s)]={"color":String(src["lanterns"][s]["color"]),"who":_clean_actors(src["lanterns"][s]["who"])}
		out["nights"][String(n)]={"lanterns":ls,"watchers":_clean_actors(src["watchers"])}
	for y in raw["archive"]:
		var e:={}
		for n in raw["archive"][y]:e[String(n)]=_clean_palette(raw["archive"][y][n])
		out["archive"][String(y)]=e
	for id in raw["log"]:
		var ys:={}
		for y in raw["log"][id]:
			var e:Dictionary=raw["log"][id][y]
			ys[String(y)]={"night":String(e["night"]),"palette":_clean_palette(e["palette"])}
		out["log"][String(id)]=ys
	out["keepsake"]=_clean_actors(raw["keepsake"])
	return out

static func palette(night_rec:Variant) -> Array:
	var out:=[]
	for s in SITES:
		var c:=DEFAULT_COLOR
		if night_rec is Dictionary and (night_rec as Dictionary).get("lanterns",{}).has(s):c=String(night_rec["lanterns"][s]["color"])
		out.append(c)
	return out

static func _has_activity(n:Dictionary) -> bool:
	return not (n["lanterns"] as Dictionary).is_empty() or not (n["watchers"] as Dictionary).is_empty()

## 懶式換年：只在 apply / 視圖內對複本執行；舊年夜晚存入 archive，nights 清空。
static func _roll(rec:Dictionary,year:int) -> Dictionary:
	if rec.is_empty():return _blank(year)
	var old:int=int(rec["year"])
	if old!=year:
		var e:={}
		for n in NIGHTS:
			if rec["nights"].has(n) and _has_activity(rec["nights"][n]):e[n]=palette(rec["nights"][n])
		if not e.is_empty():rec["archive"][str(old)]=e
		var keys:Array=rec["archive"].keys()
		keys.sort_custom(func(a,b):return int(a)<int(b))
		while keys.size()>MAX_ARCHIVE:
			rec["archive"].erase(keys[0])
			keys.remove_at(0)
		rec["year"]=year
		rec["nights"]={}
	return rec

static func state_of(raw:Variant,now:Variant=null) -> Dictionary:
	if not _shape(raw):return {}
	var rec:=_clean(raw)
	if now==null:return rec
	if not valid(raw,now):return {}
	return _roll(rec,int(_clock(now).year))

# ── 動作 ─────────────────────────────────────────────────
static func _fail(message:String,state:Dictionary,event:String="") -> Dictionary:
	return {"ok":false,"message":message,"state":state,"event":event,"reward":false}

static func _night_rec(work:Dictionary,night:String) -> Dictionary:
	if not work["nights"].has(night):work["nights"][night]={"lanterns":{},"watchers":{}}
	return work["nights"][night]

static func apply(raw:Variant,actor:String,verb:String,arg:String,now:Variant) -> Dictionary:
	var before:Dictionary={}
	if raw is Dictionary:before=(raw as Dictionary).duplicate(true)
	if not _shape(raw):return _fail(BAD_RECORD,before)
	if not _actor_ok(actor):return _fail(BAD_ACTOR,before)
	if not VERBS.has(verb):return _fail(BAD_REQUEST,before)
	var ctx:=_ctx(now)
	var year:int=int(ctx["year"])
	if year>MAX_YEAR:return _fail(FUTURE,before)
	var work:=_clean(before)
	if not work.is_empty() and int(work["year"])>year:return _fail(FUTURE,before)
	var site:=""
	var color:=""
	if verb=="light":
		var parts:PackedStringArray=arg.split(":")
		if parts.size()!=2 or not SITES.has(parts[0]) or not COLORS.has(parts[1]):return _fail(BAD_ARG,before)
		site=parts[0]
		color=parts[1]
	elif not WATCH_SPOTS.has(arg):
		return _fail(BAD_ARG,before)
	var phase:String=String(ctx["phase"])
	if verb=="light":
		if phase=="show":return _fail(LOCKED,before,"hint")
		if phase=="interval" or phase=="closed":return _fail(OVER,before)
		if phase!="prep":return _fail(NOT_OPEN,before)
	else:
		if phase=="prep":return _fail(WATCH_NOT_OPEN,before,"hint")
		if phase!="show":return _fail(WATCH_NOT_OPEN,before)
	work=_roll(work,year)
	var night:String=String(ctx["night"])
	var nrec:=_night_rec(work,night)
	var event:=""
	var msg:=""
	var reward:=false
	if verb=="light":
		var ls:Dictionary=nrec["lanterns"]
		var label:String=String(SITE_LABELS[site])
		if ls.has(site):
			if String(ls[site]["color"])==color:return _fail(SAME_COLOR,before,"hint")
			ls[site]["color"]=color
			ls[site]["who"][actor]=true
			event="change"
			msg="%s的燈換成了%s。"%[label,String(COLOR_NAMES[color])]
		else:
			ls[site]={"color":color,"who":{actor:true}}
			event="light"
			msg="%s掛上了%s的燈。"%[label,String(COLOR_NAMES[color])]
	else:
		if (work["log"].get(actor,{}) as Dictionary).has(str(year)):return _fail(WATCH_DUP,before,"hint")
		nrec["watchers"][actor]=true
		var ys:Dictionary=work["log"].get(actor,{})
		ys[str(year)]={"night":night,"palette":palette(nrec)}
		work["log"][actor]=ys
		event="watch"
		msg="你在岸邊看完了花火，手帳記下了今晚的燈色。"
		if not work["keepsake"].has(actor):
			work["keepsake"][actor]=true
			reward=true
			event="keepsake"
			msg+="%s送你一盞%s。"%[String(HOST_NAMES[host_for(year)]),REWARD_NAME]
	if not _shape(work):return _fail(BAD_RECORD,before)
	return {"ok":true,"message":msg,"state":work,"event":event,"reward":reward}

# ── 視圖 ─────────────────────────────────────────────────
static func _board(raw:Variant,year:int) -> Dictionary:
	if not _shape(raw) or not raw is Dictionary:return _blank(year)
	var rec:=_clean(raw)
	if not rec.is_empty() and int(rec["year"])>year:return _blank(year)
	return _roll(rec,year)

static func _finished(night:String,day:int,minute:int) -> bool:
	var n:int=int(night)
	return day>n or (day==n and minute>=CLOSE_MINUTE)

static func _display_night(ctx:Dictionary) -> String:
	var n:String=String(ctx["night"])
	if n!="":return n
	return NIGHTS[NIGHTS.size()-1] if int(ctx["day"])>OPEN_LAST else ""

static func public_view(raw:Variant,now:Variant) -> Dictionary:
	var ctx:=_ctx(now)
	var year:int=int(ctx["year"])
	var day:int=int(ctx["day"])
	var minute:int=int(ctx["minute"])
	var phase:String=String(ctx["phase"])
	var rec:=_board(raw,year)
	var shown:=_display_night(ctx)
	var nrec:Dictionary={}
	if shown!="" and rec["nights"].has(shown):nrec=rec["nights"][shown]
	var lanterns:={}
	for s in SITES:
		var l:Dictionary=(nrec.get("lanterns",{}) as Dictionary).get(s,{})
		lanterns[s]={"color":String(l.get("color","")),"lit":not l.is_empty(),"helpers":(l.get("who",{}) as Dictionary).size()}
	var nights:={}
	for n in NIGHTS:
		var r:Dictionary=rec["nights"].get(n,{})
		nights[n]={"palette":palette(r),"lit":(r.get("lanterns",{}) as Dictionary).size(),"watchers":(r.get("watchers",{}) as Dictionary).size(),"finished":_finished(n,day,minute)}
	var archive:={}
	for k in rec["archive"]:archive[String(k)]=(rec["archive"][k] as Dictionary).duplicate(true)
	var host:String=host_for(year)
	return {"title":TITLE,"year":year,"day":day,"minute":minute,"phase":phase,"festival":bool(ctx["festival"]),"show":bool(ctx["show"]),
		"locked":phase!="prep","night":String(ctx["night"]),"host":{"id":host,"name":String(HOST_NAMES[host])},
		"lanterns":lanterns,"palette":palette(nrec),"watchers":(nrec.get("watchers",{}) as Dictionary).size(),
		"nights":nights,"archive":archive}

static func view(raw:Variant,actor:String,now:Variant) -> Dictionary:
	var ctx:=_ctx(now)
	var year:int=int(ctx["year"])
	var rec:=_board(raw,year)
	var out:={"phase":String(ctx["phase"]),"watched_this_year":false,"lit_tonight":[],"years":[],"log":{},"keepsake":false}
	if not _actor_ok(actor):return out
	var shown:=_display_night(ctx)
	var ls:Dictionary=(rec["nights"].get(shown,{}) as Dictionary).get("lanterns",{})
	for s in SITES:
		if ls.has(s) and (ls[s]["who"] as Dictionary).has(actor):out["lit_tonight"].append(s)
	var log:Dictionary=(rec["log"].get(actor,{}) as Dictionary).duplicate(true)
	out["log"]=log
	out["watched_this_year"]=log.has(str(year))
	var ys:Array=[]
	for k in log:ys.append(int(String(k)))
	ys.sort()
	out["years"]=ys
	out["keepsake"]=rec["keepsake"].has(actor)
	return out

# ══════════════════════════════════════════════════════════
# 黃昏小攤（work/claude-agents/magong-stalls/contract.md）。
# 三座布棚依 STALLS 順序對應 rice / tea / craft；花火夜 prep、show（16:00–22:00）營業。
# 交談、打開面板免費；購買走 ACTION 的 extra "buy:<id>"，由 world.gd 驗證後一次扣款＋給物。
# 攤主、台詞為《糰糰島》原創虛構，不代表真實店家。不寫入 world.state[KEY]。
# ══════════════════════════════════════════════════════════
const STALL_IDS:=["rice","tea","craft"]
const STALL_REACH:=REACH
const BUY_PREFIX:="buy:"
const STALL_HOURS:="夏 3、4 日 16:00–22:00"
const STALL_CLOSED:="港邊小攤只在花火夜夏 3、4 日 16:00–22:00 營業。"
const STALL_UNKNOWN:="港邊沒有這座小攤，請重新選擇。"
const STALL_FAR:="走近小攤再買。"
## 價格固定，皆高於任何回收價（三樣都不能在市集賣回鈴幣），避免買進賣出套利。
const STALL_OFFERS:={
	"rice":{"name":"潮味飯糰攤","vendor":"阿汐","item":"star_rice_ball","price":40,"dialogue":[
		["退潮時撿的海苔拌進飯糰裡，帶一顆去等花火吧。","第一次擺攤，飯糰捏得有點歪，味道我保證。"],
		["去年捏歪的那幾顆，有客人說歪的比較好拿。今年我就故意捏得有點歪。","花火開演前最忙，我先多捏幾顆放著，你不用排隊。"]]},
	"tea":{"name":"暖薑茶攤","vendor":"老潘","item":"ginger_tea","price":45,"dialogue":[
		["入夜海風涼，捧杯暖薑茶再去等花火吧。","薑是暖泉高地收的，糖少放一點，才喝得到辣。"],
		["我在港邊煮茶好多年了，每年看花火的人都比前一年多一點。","喝完把杯子還我就好，船上的人等一下也要喝。"]]},
	"craft":{"name":"浮球串飾攤","vendor":"珊珊","item":"float_garland_kit","price":120,"dialogue":[
		["我把漁網的舊浮球洗乾淨，再串起來掛門口。","顏色照海堤的燈配，有暖金、珊瑚紅和海藍。"],
		["去年買串飾的客人寫信來，說掛在院子裡，夏天的晚上會想起港邊。","今年的麻繩換成比較粗的，掛得住海風。"]]},
}

static func stall_cell(id:String) -> Vector2i:
	var i:=STALL_IDS.find(id)
	return STALLS[i] if i>=0 and i<STALLS.size() else Vector2i(-1,-1)

static func stall_at(cell:Vector2i) -> String:
	for i in mini(STALL_IDS.size(),STALLS.size()):
		if STALLS[i]==cell:return String(STALL_IDS[i])
	return ""

## 營業＝實際花火夜階段 prep 或 show（夏 3、4 日 16:00 起，22:00 整打烊）。
static func stalls_open(now:Variant) -> bool:
	return is_festival(String(calendar(now)["phase"]))

## 不存在的 id 回空字典。dialogue 依年份奇偶輪替兩組（品項、價格固定）。
static func stall_offer(id:String,year:int) -> Dictionary:
	if not STALL_OFFERS.has(id):return {}
	var o:Dictionary=STALL_OFFERS[id]
	var sets:Array=o["dialogue"]
	var lines:Array[String]=[]
	for line in sets[posmod(year-1,sets.size())]:lines.append(String(line))
	return {"id":id,"name":String(o["name"]),"vendor":String(o["vendor"]),"item":String(o["item"]),"price":int(o["price"]),"dialogue":lines,"cell":stall_cell(id),"hours":STALL_HOURS}

static func buy_extra(id:String) -> String:
	return BUY_PREFIX+id

## 解析 "buy:<id>"；格式不對回 ""。
static func buy_id(extra:String) -> String:
	if not extra.begins_with(BUY_PREFIX):return ""
	var id:=extra.substr(BUY_PREFIX.length())
	return id if STALL_IDS.has(id) else ""
