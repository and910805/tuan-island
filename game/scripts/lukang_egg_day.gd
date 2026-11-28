extends RefCounted
## 原創「彰化鹿港・午時立蛋」：純主機規則（無節點、無檔案、無亂數、無時鐘；時間由呼叫端傳入）。
## 背景只取材自彰化縣政府公開的鹿港端午／午時立蛋活動資訊（SOURCE_URLS）。老街紅磚巷、曲巷與合院廣場
## 為遊戲縮編的虛構場景，不主張真實場地、時刻、規則或成績。人物、台詞與玩法皆為《糰糰島》原創。
## 「午時立蛋」在此只當作民俗遊戲呈現，不做任何科學或靈驗主張。
## 常數由協調者先行定稿（work/claude-agents/lukang-egg-day/contract.md）；規則函式由 Worker A 補在本檔下方。
## Worker B/C 只讀常數，不改本檔。

const WEATHER=preload("res://scripts/weather.gd")

# ── 識別碼 ───────────────────────────────────────────────
const REGION:="lukang"
const KEY:="lukang_egg_day"              # world.state 鍵＝功能鍵＝日曆 id
const ACTION:="lukang_egg_day"           # Session.perform 動作
const VIEW_KEY:="own_lukang_egg_day"     # 每位玩家的快照
const PUBLIC_KEY:="lukang_egg_day_public"
const TITLE:="彰化鹿港・午時立蛋"
const REGION_NAME:="彰化・鹿港老街"
const POINT_PREFIX:="lukang:"
const SOURCE_NAME:="彰化縣政府（新聞稿與觀光年度活動）"
const SOURCE_URLS:=[
	"https://www.chcg.gov.tw/ch2/print_all.aspx?bull_id=431637",
	"https://tourism.chcg.gov.tw/AnnualContent.aspx?chk=5060C82C-883C-4460-8B39-FF733E2AB7C9&id=5&l=TW",
	"https://tourism.chcg.gov.tw/AttractionsContent.aspx?chk=A85EDA86-370A-434E-B612-B04B3DC848AB&id=152&l=TW",
]
const SOURCE_NOTE:="地方背景取材自彰化縣政府公開資料；遊戲中的老街、時間、桌位與規則皆為縮編虛構。"

# ── 音樂與音效（Codex 擁有 soft_audio.gd 與 assets/music/*.ogg） ──
const TRACK_DAILY:="lukang"               # res://assets/music/lukang.ogg（Codex）
const TRACK_FESTIVAL:="lukang_egg_day"    # res://assets/music/lukang_egg_day.ogg（Codex）
const WOODFISH_CUE:="lukang_woodfish"     # 成功／蓋章時 app.sound.play_cue(WOODFISH_CUE)（Codex 補音）
const CUE_EVENTS:=["panel","arrive","start","nudge","miss","timeout","cancel","balanced","stamp","taste","gong","hint","board","host"]
const EVENT_CUES:={"panel":"action","arrive":"action","start":"action","nudge":"action","miss":"notice","timeout":"notice","cancel":"action","balanced":"lukang_woodfish","stamp":"lukang_woodfish","taste":"lukang_sip","gong":"lukang_noon","hint":"notice","board":"journal_page","host":"action"}

# ── 地圖（80×60 格；紅磚主街東西向、西側曲巷、合院廣場在北） ──
const GRID_SIZE:=Vector2i(80,60)
const BOUNDS:=Rect2i(10,10,60,40)          # 10..69 × 10..49
const MAIN_LANE:=Rect2i(12,34,58,10)       # x 12..69, y 34..43 紅磚主街（可走）
const CURVED_LANE:=Rect2i(28,12,6,22)      # x 28..33, y 12..33 曲巷（可走，有兩處轉折）
const COURTYARD:=Rect2i(36,18,24,16)       # x 36..59, y 18..33 合院廣場（可走；公共廣場，不可耕種、建造）
const BUILDINGS:=[
	Rect2i(12,12,16,8),    # 西北街屋 x12..27 y12..19
	Rect2i(12,24,16,10),   # 西側街屋 x12..27 y24..33（y20..23 為西側小巷）
	Rect2i(34,12,26,6),    # 合院北側正身 x34..59 y12..17
	Rect2i(62,12,8,22),    # 東側街屋 x62..69 y12..33
	Rect2i(12,44,58,6),    # 南側街屋 x12..69 y44..49
	Rect2i(34,18,2,10),    # 合院西牆（北段）x34..35 y18..27
	Rect2i(34,30,2,4),     # 合院西牆（南段）y30..33；y28..29 為側門
	Rect2i(60,18,2,16),    # 合院東牆 x60..61 y18..33
	Rect2i(28,22,3,4),     # 曲巷轉折 1 x28..30 y22..25
	Rect2i(31,29,3,3),     # 曲巷轉折 2 x31..33 y29..31
]
const STATION:=Vector2i(14,40)             # 主街西端「花鄉接駁站牌」（往返田尾，虛構站名）
const ARRIVAL:=Vector2(15.5,40.5)
const TABLES:=["west","east"]              # 兩張立蛋桌，各自獨立
const SITE_CELLS:={"board":Vector2i(38,20),"west":Vector2i(42,25),"east":Vector2i(54,25),"taste":Vector2i(48,31),"gong":Vector2i(48,19)}
const SITE_LABELS:={"board":"老街公告板","west":"西立蛋桌","east":"東立蛋桌","taste":"麵茶試飲攤","gong":"午時銅鑼"}
const PROPS:=[Vector2i(42,25),Vector2i(54,25),Vector2i(47,31),Vector2i(48,31),Vector2i(49,31),Vector2i(48,19),Vector2i(38,20)]   # 實心擺設（桌、攤、鑼、看板）
const HOST_CELL:=Vector2i(50,30)           # 主持人站在試飲攤東北側
const HOST_NAMES:={"xiuzhi":"秀枝姨","azhe":"阿哲"}
const REACH:=2.6

# ── 曆法（一年 56 天；夏 = 14..27） ──────────────────────
const YEAR_DAYS:=56
const DAY_MINUTES:=1440
const INVITE_DAY:=17      # 夏 4 日：邀請
const MAIN_DAY:=18        # 夏 5 日：老街立蛋桌與試飲 10:00–16:00，12:00 午時鑼
const MAKEUP_DAY:=19      # 夏 6 日：練習／補蓋章 10:00–16:00
const OPEN_MINUTE:=600    # 10:00
const NOON_MINUTE:=720    # 12:00 午時鑼
const NOON_END:=750       # 12:30 鑼聲畫面結束
const CLOSE_MINUTE:=960   # 16:00
const GRACE_MINUTES:=30   # 16:00 前開始的回合，可在 16:30 前完成 settle

# ── 立蛋小遊戲（整數傾斜；主機權威） ─────────────────────
const MODES:=["standard","assisted"]       # standard：計時、容差 0；assisted：不計時、容差 1、顯示方向提示
const MODE_NAMES:={"standard":"標準挑戰","assisted":"慢慢來（不計時）"}
const TILT_MIN:=-12
const TILT_MAX:=12
const TARGET_RANGE:=3                      # 中心導引 target ∈ [-3,3]
const OFFSET_MIN:=5                        # 起始傾斜距離 target 5..10
const OFFSET_SPAN:=6
const NUDGES:=[-2,-1,1,2]                  # 允許的輕推
const TOLERANCE:={"standard":0,"assisted":1}
const STANDARD_LIMIT_MS:=90000             # 標準挑戰 90 秒（主機單調時鐘）
const ATTEMPT_TTL_MS:=600000               # 閒置回合 10 分鐘後丟棄
const MAX_ATTEMPTS:=64                     # 執行期回合上限（不存檔）
const MAX_NUDGES:=60                       # 單回合輕推上限；超過請重來
const MAX_TRIES:=1000                      # 每人每年回合序號取模（不無限成長）
const STEP_DEGREES:=6.0                    # UI：每 1 格傾斜旋轉角度

# ── 主持人輪替（奇數年秀枝姨／偶數年阿哲） ───────────────
static func host_for(year:int) -> String:
	return "xiuzhi" if posmod(year-1,2)==0 else "azhe"

# ══════════════════════════════════════════════════════════
# 規則函式（Worker A）。見 contract.md「Rules」段。
# ══════════════════════════════════════════════════════════

const MAX_YEAR:=100000
const MAX_ACTOR_LEN:=128
const MAX_PLAYERS:=4096
const MAX_ARCHIVE:=256
const MAX_LOG_YEARS:=256
const MAX_COUNT:=1000000
const MAX_ELAPSED_MS:=3600000
const RECORD_KEYS:=["archive","log","tasted","tables","year"]
const VERBS:=["start","nudge","settle","cancel","taste"]
const NUDGE_ARGS:=["-2","-1","1","2","+1","+2"]
const TRIES_KEY:="#tries"                  # 執行期回合序號（只在 attempts 內，不存檔、不公開）
const MAX_TRIES_KEPT:=4096

const BAD_RECORD:="老街手帳的紀錄有問題，請重新載入。"
const BAD_ACTOR:="請重新加入世界再參加午時立蛋。"
const BAD_REQUEST:="請重新選擇要做的事。"
const BAD_ARG:="請重新選擇立蛋桌與玩法。"
const FUTURE:="午時立蛋的年度比現在還新，請重新載入。"
const FULL:="老街手帳已經滿了，暫時不能再記新朋友。"
const NOT_OPEN:="立蛋桌在夏 5 日 10:00–16:00 擺出來，夏 6 日同時段可以練習補章。"
const TASTE_NOT_OPEN:="麵茶試飲攤在夏 5 日、夏 6 日 10:00–16:00 才有人招呼。"
const NO_ATTEMPT:="先在桌邊選一種玩法放上蛋。"
const TIMEOUT:="時間到了，蛋先收回籃子；可以再試一次，也可以改用慢慢來。"
const TOO_MANY:="蛋被推太多次了，按「重來」換一顆。"
const CLOSED_TABLE:="立蛋桌已經收起來了，蛋先放回籃子。"
const TASTE_DUP:="今年已經喝過一口麵茶了，再坐一下也好。"

# ── 曆法 ─────────────────────────────────────────────────
static func stamp(year:int,day:int,minute:int) -> float:
	return float(((year-1)*YEAR_DAYS+day)*DAY_MINUTES+minute)

static func _clock(now:Variant) -> Dictionary:
	var t:float=WEATHER.safe_time(now)
	var day:int=int(WEATHER.day_index(t))
	return {"year":floori(float(day)/float(YEAR_DAYS))+1,"day":day%YEAR_DAYS,"minute":int(fmod(t,float(DAY_MINUTES)))}

static func _phase(day:int,minute:int) -> String:
	if day<INVITE_DAY:return "upcoming"
	if day==INVITE_DAY:return "invite"
	if day==MAIN_DAY:
		if minute<OPEN_MINUTE:return "invite"
		if minute<CLOSE_MINUTE:return "open"
		return "interval"
	if day==MAKEUP_DAY:
		if minute<OPEN_MINUTE:return "interval"
		if minute<CLOSE_MINUTE:return "makeup"
	return "closed"

static func calendar(now:Variant) -> Dictionary:
	var c:=_clock(now)
	var day:int=int(c.day)
	var minute:int=int(c.minute)
	return {"year":int(c.year),"day":day,"minute":minute,"phase":_phase(day,minute),"gong":day==MAIN_DAY and minute>=NOON_MINUTE and minute<NOON_END}

static func is_festival(phase:String) -> bool:
	return phase=="open" or phase=="makeup"

# ── 位置 ─────────────────────────────────────────────────
static func in_bounds(cell:Vector2i) -> bool:
	return BOUNDS.has_point(cell)

static func walkable(cell:Vector2i) -> bool:
	if not BOUNDS.has_point(cell):return false
	if cell==STATION:return true
	for b in BUILDINGS:
		if (b as Rect2i).has_point(cell):return false
	return not PROPS.has(cell)

static func site_at(cell:Vector2i) -> String:
	for k in SITE_CELLS:
		if SITE_CELLS[k]==cell:return String(k)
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
	return {"year":year,"tables":{"west":{"balanced":0},"east":{"balanced":0}},"tasted":0,"archive":{},"log":{}}

static func _whole(v:Variant,lo:float,hi:float) -> bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v)>=lo and float(v)<=hi and floorf(float(v))==float(v)

static func _actor_ok(v:Variant) -> bool:
	if not v is String:return false
	var s:String=v
	if s.is_empty() or s.length()>MAX_ACTOR_LEN or s!=s.strip_edges() or s.begins_with("#"):return false
	for i in s.length():
		var ch:int=s.unicode_at(i)
		if ch<32 or ch==127:return false
	return true

static func _year_key(k:Variant) -> bool:
	if not k is String or not String(k).is_valid_int():return false
	var y:int=int(String(k))
	return y>=1 and y<=MAX_YEAR and str(y)==String(k)

static func _entry_ok(e:Variant) -> bool:
	if not e is Dictionary or (e as Dictionary).size()!=5:return false
	for k in ["balanced","tasted","mode","elapsed_ms","table"]:
		if not (e as Dictionary).has(k):return false
	if not e["balanced"] is bool or not e["tasted"] is bool:return false
	if not e["mode"] is String or not (String(e["mode"])=="" or MODES.has(String(e["mode"]))):return false
	if not e["table"] is String or not (String(e["table"])=="" or TABLES.has(String(e["table"]))):return false
	return _whole(e["elapsed_ms"],-1,MAX_ELAPSED_MS)

static func _shape(raw:Variant) -> bool:
	if not raw is Dictionary:return false
	var d:Dictionary=raw
	if d.is_empty():return true
	if d.size()!=RECORD_KEYS.size():return false
	for k in RECORD_KEYS:
		if not d.has(k):return false
	if not _whole(d["year"],1,MAX_YEAR) or not _whole(d["tasted"],0,MAX_COUNT):return false
	if not d["tables"] is Dictionary or (d["tables"] as Dictionary).size()>TABLES.size():return false
	for t in d["tables"]:
		if not t is String or not TABLES.has(String(t)):return false
		var e:Variant=d["tables"][t]
		if not e is Dictionary or (e as Dictionary).size()!=1 or not e.has("balanced") or not _whole(e["balanced"],0,MAX_COUNT):return false
	if not d["archive"] is Dictionary or (d["archive"] as Dictionary).size()>MAX_ARCHIVE:return false
	for y in d["archive"]:
		if not _year_key(y):return false
		var a:Variant=d["archive"][y]
		if not a is Dictionary or (a as Dictionary).size()!=2 or not a.has("balanced") or not a.has("tasted"):return false
		if not _whole(a["balanced"],0,MAX_COUNT*TABLES.size()) or not _whole(a["tasted"],0,MAX_COUNT):return false
	if not d["log"] is Dictionary or (d["log"] as Dictionary).size()>MAX_PLAYERS:return false
	for id in d["log"]:
		if not _actor_ok(id):return false
		var ys:Variant=d["log"][id]
		if not ys is Dictionary or (ys as Dictionary).is_empty() or (ys as Dictionary).size()>MAX_LOG_YEARS:return false
		for y in ys:
			if not _year_key(y) or not _entry_ok(ys[y]):return false
	return true

## now 為 null 只驗結構；給 now 時，年度比現在新的紀錄無效。
static func valid(raw:Variant,now:Variant=null) -> bool:
	if not _shape(raw):return false
	if now==null:return true
	var d:Dictionary=raw
	return d.is_empty() or int(d["year"])<=int(_clock(now).year)

static func _clean(raw:Dictionary) -> Dictionary:
	if raw.is_empty():return {}
	var out:Dictionary=_blank(int(raw["year"]))
	out["tasted"]=int(raw["tasted"])
	for t in raw["tables"]:out["tables"][String(t)]={"balanced":int(raw["tables"][t]["balanced"])}
	for y in raw["archive"]:out["archive"][String(y)]={"balanced":int(raw["archive"][y]["balanced"]),"tasted":int(raw["archive"][y]["tasted"])}
	for id in raw["log"]:
		var ys:={}
		for y in raw["log"][id]:ys[String(y)]=_clean_entry(raw["log"][id][y])
		out["log"][String(id)]=ys
	return out

static func _clean_entry(e:Dictionary) -> Dictionary:
	return {"balanced":bool(e["balanced"]),"tasted":bool(e["tasted"]),"mode":String(e["mode"]),"elapsed_ms":int(e["elapsed_ms"]),"table":String(e["table"])}

static func _blank_entry() -> Dictionary:
	return {"balanced":false,"tasted":false,"mode":"","elapsed_ms":-1,"table":""}

static func _balanced_total(rec:Dictionary) -> int:
	var n:=0
	for t in rec["tables"]:n+=int(rec["tables"][t]["balanced"])
	return n

## 懶式換年：只在 apply / 視圖內對複本執行；舊年計數存入 archive，桌面與試飲計數歸零。
static func _roll(rec:Dictionary,year:int) -> Dictionary:
	if rec.is_empty():return _blank(year)
	var old:int=int(rec["year"])
	if old!=year:
		var b:=_balanced_total(rec)
		if b>0 or int(rec["tasted"])>0:rec["archive"][str(old)]={"balanced":b,"tasted":int(rec["tasted"])}
		var keys:Array=rec["archive"].keys()
		keys.sort_custom(func(a,c):return int(a)<int(c))
		while keys.size()>MAX_ARCHIVE:
			rec["archive"].erase(keys[0])
			keys.remove_at(0)
		rec["year"]=year
		rec["tables"]={"west":{"balanced":0},"east":{"balanced":0}}
		rec["tasted"]=0
	return rec

static func state_of(raw:Variant,now:Variant=null) -> Dictionary:
	if not _shape(raw):return {}
	var rec:=_clean(raw)
	if now==null:return rec
	if not valid(raw,now):return {}
	return _roll(rec,int(_clock(now).year))

# ── 謎題（純整數、確定性） ───────────────────────────────
static func puzzle(year:int,actor:String,table:String,n:int) -> Dictionary:
	var base:="%d|%s|%s|%d"%[year,actor,table,n]
	var target:int=posmod(base.hash(),TARGET_RANGE*2+1)-TARGET_RANGE
	var offset:int=OFFSET_MIN+posmod((base+"|k").hash(),OFFSET_SPAN)
	var dirn:int=1 if posmod((base+"|s").hash(),2)==0 else -1
	var tilt:int=clampi(target+dirn*offset,TILT_MIN,TILT_MAX)
	if absi(tilt-target)<=1:tilt=clampi(target-dirn*offset,TILT_MIN,TILT_MAX)
	return {"target":target,"tilt":tilt}

# ── 執行期回合（不存檔） ─────────────────────────────────
static func _attempt_ok(a:Variant) -> bool:
	if not a is Dictionary:return false
	for k in ["target","tilt","nudges","start_ms","touch_ms","year","day","try"]:
		if not (a as Dictionary).has(k) or not (a[k] is int or a[k] is float):return false
	return (a as Dictionary).get("table","") is String and TABLES.has(String(a["table"])) and (a as Dictionary).get("mode","") is String and MODES.has(String(a["mode"]))

## 丟棄閒置超過 ATTEMPT_TTL_MS 的回合；回傳複本。
static func expire(attempts:Variant,ms:int) -> Dictionary:
	var out:={}
	if not attempts is Dictionary:return out
	for k in attempts:
		if String(k)==TRIES_KEY:
			if attempts[k] is Dictionary:out[TRIES_KEY]=(attempts[k] as Dictionary).duplicate()
			continue
		if not _attempt_ok(attempts[k]):continue
		if ms-int(attempts[k]["touch_ms"])>ATTEMPT_TTL_MS:continue
		out[String(k)]=(attempts[k] as Dictionary).duplicate()
	return out

static func _next_try(live:Dictionary,year:int,actor:String) -> int:
	var tries:Dictionary=live.get(TRIES_KEY,{})
	if tries.size()>MAX_TRIES_KEPT:tries={}
	var key:="%d|%s"%[year,actor]
	var n:int=posmod(int(tries.get(key,0)),MAX_TRIES)
	tries[key]=posmod(n+1,MAX_TRIES)
	live[TRIES_KEY]=tries
	return n

static func _count(live:Dictionary) -> int:
	return live.size()-(1 if live.has(TRIES_KEY) else 0)

static func _evict(live:Dictionary,keep:String) -> void:
	while _count(live)>MAX_ATTEMPTS:
		var oldest:=""
		var at:=0
		for k in live:
			if String(k)==TRIES_KEY or String(k)==keep:continue
			var t:int=int(live[k]["touch_ms"])
			if oldest=="" or t<at:
				oldest=String(k)
				at=t
		if oldest=="":return
		live.erase(oldest)

static func _fail(message:String,state:Dictionary,live:Dictionary,actor:String,event:String="") -> Dictionary:
	return {"ok":false,"message":message,"state":state,"attempts":live,"event":event,"stamp":false,"attempt":(live.get(actor,{}) as Dictionary).duplicate()}

static func _done(message:String,state:Dictionary,live:Dictionary,actor:String,event:String,stamped:bool=false) -> Dictionary:
	return {"ok":true,"message":message,"state":state,"attempts":live,"event":event,"stamp":stamped,"attempt":(live.get(actor,{}) as Dictionary).duplicate()}

static func _entry_for(work:Dictionary,actor:String,year:int) -> Dictionary:
	var ys:Dictionary=work["log"].get(actor,{})
	return (ys.get(str(year),_blank_entry()) as Dictionary).duplicate()

static func _store(work:Dictionary,actor:String,year:int,e:Dictionary) -> bool:
	if not work["log"].has(actor) and (work["log"] as Dictionary).size()>=MAX_PLAYERS:return false
	var ys:Dictionary=work["log"].get(actor,{})
	ys[str(year)]=e
	if ys.size()>MAX_LOG_YEARS:
		var keys:Array=ys.keys()
		keys.sort_custom(func(a,c):return int(a)<int(c))
		ys.erase(keys[0])
	work["log"][actor]=ys
	return true

static func _seconds(ms:int) -> String:
	return "%.1f"%(float(ms)/1000.0)

static func apply(raw:Variant,attempts:Variant,actor:String,verb:String,arg:String,now:Variant,ms:int) -> Dictionary:
	var before:={}
	if raw is Dictionary:before=(raw as Dictionary).duplicate(true)
	var live:=expire(attempts,ms)
	if not _shape(raw):return _fail(BAD_RECORD,before,live,actor)
	if not _actor_ok(actor):return _fail(BAD_ACTOR,before,live,actor)
	if not VERBS.has(verb):return _fail(BAD_REQUEST,before,live,actor)
	var ctx:=calendar(now)
	var year:int=int(ctx["year"])
	if year>MAX_YEAR:return _fail(FUTURE,before,live,actor)
	var work:=_clean(before)
	if not work.is_empty() and int(work["year"])>year:return _fail(FUTURE,before,live,actor)
	var phase:String=String(ctx["phase"])
	var festival:=is_festival(phase)
	var table:=""
	var mode:=""
	var step:=0
	if verb=="start":
		var parts:PackedStringArray=arg.split(":")
		if parts.size()!=2 or not TABLES.has(parts[0]) or not MODES.has(parts[1]):return _fail(BAD_ARG,before,live,actor)
		table=parts[0]
		mode=parts[1]
		if not festival:return _fail(NOT_OPEN,before,live,actor,"hint")
	elif verb=="nudge":
		if not NUDGE_ARGS.has(arg):return _fail(BAD_ARG,before,live,actor)
		step=int(arg)
	elif verb=="taste":
		if arg!="taste":return _fail(BAD_ARG,before,live,actor)
		if not festival:return _fail(TASTE_NOT_OPEN,before,live,actor,"hint")
	if verb=="cancel":
		live.erase(actor)
		return _done("蛋收回籃子了。",before,live,actor,"cancel")
	if verb=="start":
		var n:=_next_try(live,year,actor)
		var p:=puzzle(year,actor,table,n)
		live[actor]={"table":table,"mode":mode,"target":int(p["target"]),"tilt":int(p["tilt"]),"nudges":0,"start_ms":ms,"touch_ms":ms,"year":year,"day":int(ctx["day"]),"try":n}
		_evict(live,actor)
		return _done("在%s用「%s」放上了一顆蛋。"%[String(SITE_LABELS[table]),String(MODE_NAMES[mode])],before,live,actor,"start")
	if verb=="taste":
		work=_roll(work,year)
		var e:=_entry_for(work,actor,year)
		if bool(e["tasted"]):return _done(TASTE_DUP,before,live,actor,"taste")
		var first:=not bool(e["balanced"])
		e["tasted"]=true
		work["tasted"]=mini(int(work["tasted"])+1,MAX_COUNT)
		if not _store(work,actor,year,e):return _fail(FULL,before,live,actor)
		if not _shape(work):return _fail(BAD_RECORD,before,live,actor)
		if first:return _done("你喝了一口麵茶，老街手章蓋在手帳上了。",work,live,actor,"stamp",true)
		return _done("你喝了一口麵茶，手帳記下了今年的一口。",work,live,actor,"taste")
	# nudge / settle：需要自己的回合
	if not live.has(actor):return _fail(NO_ATTEMPT,before,live,actor,"hint")
	var a:Dictionary=live[actor]
	var elapsed:int=maxi(0,ms-int(a["start_ms"]))
	var grace:=int(a["year"])==year and int(a["day"])==int(ctx["day"]) and int(ctx["minute"])<CLOSE_MINUTE+GRACE_MINUTES
	if not festival and not grace:
		live.erase(actor)
		return _fail(CLOSED_TABLE,before,live,actor)
	if String(a["mode"])=="standard" and elapsed>STANDARD_LIMIT_MS:
		live.erase(actor)
		return _fail(TIMEOUT,before,live,actor,"timeout")
	var t:String=String(a["table"])
	if verb=="nudge":
		if int(a["nudges"])>=MAX_NUDGES:return _fail(TOO_MANY,before,live,actor,"hint")
		a["tilt"]=clampi(int(a["tilt"])+step,TILT_MIN,TILT_MAX)
		a["nudges"]=int(a["nudges"])+1
		a["touch_ms"]=ms
		live[actor]=a
		return _done("蛋輕輕晃了一下。",before,live,actor,"nudge")
	# settle
	var m:String=String(a["mode"])
	var gap:int=int(a["tilt"])-int(a["target"])
	if absi(gap)>int(TOLERANCE[m]):
		a["touch_ms"]=ms
		live[actor]=a
		return _fail("還沒站穩，%s。"%("往右一點" if gap<0 else "往左一點"),before,live,actor,"miss")
	work=_roll(work,year)
	var e2:=_entry_for(work,actor,year)
	var first_stamp:=not bool(e2["balanced"]) and not bool(e2["tasted"])
	var was_balanced:=bool(e2["balanced"])
	work["tables"][t]={"balanced":mini(int((work["tables"].get(t,{"balanced":0}) as Dictionary)["balanced"])+1,MAX_COUNT)}
	e2["balanced"]=true
	if m=="standard":
		if String(e2["mode"])!="standard" or int(e2["elapsed_ms"])<0 or elapsed<int(e2["elapsed_ms"]):
			e2["elapsed_ms"]=mini(elapsed,MAX_ELAPSED_MS)
			e2["table"]=t
		e2["mode"]="standard"
	elif String(e2["mode"])=="":
		e2["mode"]="assisted"
	if not was_balanced and String(e2["table"])=="":e2["table"]=t
	if not _store(work,actor,year,e2):return _fail(FULL,before,live,actor)
	if not _shape(work):return _fail(BAD_RECORD,before,live,actor)
	live.erase(actor)
	var how:String=String(MODE_NAMES[m])
	if m=="standard":how+="，%s 秒"%_seconds(elapsed)
	var msg:="蛋在%s立穩了（%s）。"%[String(SITE_LABELS[t]),how]
	if first_stamp:return _done(msg+"老街手章蓋在手帳上了。",work,live,actor,"stamp",true)
	return _done(msg,work,live,actor,"balanced")

# ── 視圖 ─────────────────────────────────────────────────
static func _board(raw:Variant,year:int) -> Dictionary:
	if not _shape(raw) or not raw is Dictionary:return _blank(year)
	var rec:=_clean(raw)
	if not rec.is_empty() and int(rec["year"])>year:return _blank(year)
	return _roll(rec,year)

static func public_view(raw:Variant,attempts:Variant,now:Variant) -> Dictionary:
	var ctx:=calendar(now)
	var year:int=int(ctx["year"])
	var rec:=_board(raw,year)
	var tables:={}
	for t in TABLES:
		var playing:=0
		if attempts is Dictionary:
			for k in attempts:
				if String(k)!=TRIES_KEY and attempts[k] is Dictionary and String((attempts[k] as Dictionary).get("table",""))==t:playing+=1
		tables[t]={"balanced":int((rec["tables"].get(t,{"balanced":0}) as Dictionary)["balanced"]),"playing":playing}
	var archive:={}
	for y in rec["archive"]:archive[String(y)]=(rec["archive"][y] as Dictionary).duplicate(true)
	var host:String=host_for(year)
	return {"title":TITLE,"year":year,"day":int(ctx["day"]),"minute":int(ctx["minute"]),"phase":String(ctx["phase"]),"festival":is_festival(String(ctx["phase"])),"gong":bool(ctx["gong"]),
		"host":{"id":host,"name":String(HOST_NAMES[host])},"tables":tables,"tasted":int(rec["tasted"]),"archive":archive}

static func view(raw:Variant,attempts:Variant,actor:String,now:Variant,ms:int) -> Dictionary:
	var ctx:=calendar(now)
	var year:int=int(ctx["year"])
	var out:={"phase":String(ctx["phase"]),"stamp_this_year":false,"balanced_this_year":false,"tasted_this_year":false,"years":[],"log":{},"attempt":{}}
	if not _actor_ok(actor):return out
	var rec:=_board(raw,year)
	var log:Dictionary=(rec["log"].get(actor,{}) as Dictionary).duplicate(true)
	out["log"]=log
	var cur:Dictionary=log.get(str(year),{})
	out["balanced_this_year"]=bool(cur.get("balanced",false))
	out["tasted_this_year"]=bool(cur.get("tasted",false))
	out["stamp_this_year"]=bool(out["balanced_this_year"]) or bool(out["tasted_this_year"])
	var ys:Array=[]
	for k in log:ys.append(int(String(k)))
	ys.sort()
	out["years"]=ys
	var live:=expire(attempts,ms)
	if live.has(actor):
		var a:Dictionary=live[actor]
		var m:String=String(a["mode"])
		var std:=m=="standard"
		var el:int=maxi(0,ms-int(a["start_ms"]))
		out["attempt"]={"table":String(a["table"]),"mode":m,"target":int(a["target"]),"tilt":int(a["tilt"]),"nudges":int(a["nudges"]),"tolerance":int(TOLERANCE[m]),
			"elapsed_ms":el,"limit_ms":STANDARD_LIMIT_MS if std else 0,"remaining_ms":maxi(0,STANDARD_LIMIT_MS-el) if std else -1}
	return out
