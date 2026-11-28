extends RefCounted
## 原創「屏東車城・海口聽風夜」：純主機規則（無節點、無檔案、無亂數、無時鐘；時間由呼叫端傳入）。
## 背景只取材自交通部觀光署「屏東落山風藝術季」的地區意象；人物、風況、曲名與玩法皆為《糰糰島》原創。
## 常數由協調者先行定稿（contract.md）；規則函式由 Worker A 補齊。B/C 只讀常數，不改本檔。

const WEATHER=preload("res://scripts/weather.gd")

# ── 識別碼 ───────────────────────────────────────────────
const REGION:="haikou"
const KEY:="haikou_wind_night"            # world.state 鍵＝功能鍵＝日曆 id
const ACTION:="haikou_wind_night"         # Session.perform 動作
const VIEW_KEY:="own_haikou_wind_night"   # 每位玩家的快照
const PUBLIC_KEY:="haikou_wind_night_public"
const TITLE:="屏東車城・海口聽風夜"
const REGION_NAME:="屏東・車城海口"
const POINT_PREFIX:="haikou:"
const SOURCE_NAME:="交通部觀光署・屏東落山風藝術季"
const SOURCE_URL:="https://media.taiwan.net.tw/en-us/portal/travel/details/event_a15010000h_081870"
const STORY_SCRIPT:="res://scripts/haikou_wind_story.gd"   # Codex 擁有；open(app, return_to:Callable)，UI 以 load() 防呆

# ── 音樂與音效 ───────────────────────────────────────────
const TRACK_DAILY:="haikou"               # res://assets/music/haikou.ogg（Codex）
const TRACK_FESTIVAL:="haikou_wind_night" # res://assets/music/haikou_wind_night.ogg（Codex）
const SOUND_PHASES:=["haikou_daily","haikou_fest_day","haikou_fest_night","haikou_medley"]
# 音效 id 依 Codex codex-hooks.txt（soft_audio.gd 由 Codex 合成）；未知 id 在 play_cue 會退回 "action"。
const CUE_FLAG:="haikou_flag"
const CUE_SEAT:="haikou_seat"
const MATERIAL_CUES:={"wood":"haikou_wood","shell":"haikou_shell","mixed":"haikou_mixed"}
const PHRASE_CUES:={"wood":"haikou_phrase_wood","shell":"haikou_phrase_shell","mixed":"haikou_phrase_mixed"}
const CUE_EVENTS:=["panel","flag","spot","hint","wood","shell","mixed","hang","station","finale","sit","stand","medley","skip","replay","memory","arrive"]
const EVENT_CUES:={"panel":"action","flag":CUE_FLAG,"spot":CUE_FLAG,"hint":"notice","finale":"reward","sit":CUE_SEAT,"stand":CUE_SEAT,"skip":"action","replay":"journal_page","memory":"journal_page","arrive":CUE_FLAG}
# wood/shell/mixed/hang → MATERIAL_CUES[material]；station/medley → PHRASE_CUES[material]
const AMBIENT_RADIUS:=6.0
const AMBIENT_SECONDS:=7.0
const MEDLEY_PHRASE_SECONDS:=1.8   # Codex 的樂句約 1.5 s

# ── 地圖（80×60 格；西側是海） ───────────────────────────
const GRID_SIZE:=Vector2i(80,60)
const BOUNDS:=Rect2i(10,10,60,40)          # 10..69 × 10..49
const SEA:=Rect2i(10,10,13,40)             # x 10..22 海面，不可走
const SEAWALL:=Rect2i(23,10,2,40)          # x 23..24 海堤，可走
const STATION:=Vector2i(64,30)
const ARRIVAL:=Vector2(63.5,30.5)
const SITES:=["north","mid","south"]       # 三處風旗站，也是合奏順序
const SITE_CELLS:={"guide":Vector2i(47,30),"north":Vector2i(28,15),"mid":Vector2i(34,30),"south":Vector2i(29,44)}
const SITE_LABELS:={"guide":"港邊工坊・回收料桌","north":"北堤風旗站","mid":"漁寮風旗站","south":"礁岩風旗站"}
const WORKSHOP:=Rect2i(43,26,9,8)          # 開放式工坊棚；guide 格在內；西側開口
const SEATS:={"24,26":Vector2i(24,26),"24,27":Vector2i(24,27),"24,33":Vector2i(24,33),"24,34":Vector2i(24,34)}
const REACH:=2.8
const VERB_SITES:={"read":"*","spot":"*","material":"*","hang":"*"}   # * = north/mid/south 任一站

# ── 曆法（一年 56 天；冬 = 42..55） ──────────────────────
const YEAR_DAYS:=56
const DAY_MINUTES:=1440
const INVITE_DAY:=42      # 冬 1 日
const OPEN_FIRST:=43      # 冬 2 日
const OPEN_LAST:=43
const REPLAY_FIRST:=44    # 冬 3 日
const REPLAY_LAST:=44
const OPEN_MINUTE:=540    # 09:00
const CLOSE_MINUTE:=1260  # 21:00
const SHOW_MINUTE:=1050   # 17:30 入夜聽風
const REPLAY_OPEN:=540
const REPLAY_CLOSE:=1020  # 冬 3 日 09:00–17:00

# ── 風況與選擇（奇數年 / 偶數年輪換） ────────────────────
const SPOTS:=["open","lee"]
const SPOT_NAMES:={"open":"迎風處（旗下空曠）","lee":"背風處（石堤後面）"}
const MATERIALS:=["wood","shell","mixed"]
const MATERIAL_NAMES:={"wood":"回收木片（低沉、溫暖）","shell":"貝殼片（清脆、明亮）","mixed":"木貝混搭（一木一貝交錯）"}
const LENGTHS:=["short","mid","long"]
const LENGTH_NAMES:={"short":"短片（高音）","mid":"中片（中音）","long":"長片（低音）"}
const SLOTS:=3
const WIND_ODD:={"north":{"dir":"東北","strength":"strong"},"mid":{"dir":"東北","strength":"gentle"},"south":{"dir":"東北","strength":"strong"}}
const WIND_EVEN:={"north":{"dir":"東","strength":"gentle"},"mid":{"dir":"東","strength":"strong"},"south":{"dir":"東","strength":"gentle"}}
const STRENGTH_NAMES:={"strong":"強陣風","gentle":"和緩海風"}
const SPOT_FOR:={"strong":"lee","gentle":"open"}
const THEMES:={"a":"海口晚潮","b":"落山風謠"}   # 奇數年 a，偶數年 b
const THEME_PHRASES:={
	"a":{"north":["long","mid","short"],"mid":["short","long","mid"],"south":["mid","mid","long"]},
	"b":{"north":["short","short","long"],"mid":["long","mid","mid"],"south":["short","mid","short"]},
}
const DEMO_MATERIAL:="wood"   # 未完成的站在合奏裡用示範木片音色

# ══════════════════════════════════════════════════════════
# 規則函式（Worker A）。紀錄：{} 有效；
# {"year","sites":{site:{"read","spot","material","hung":[...],"done","who":{actor:true}}},
#  "memories":{actor:[years]},"archive":{"<year>":{"theme","sites":{site:{"spot","material"}}}}}
# 換年：sites 清空；memories/archive 永久。冬 2 → 冬 3 不重置。公開視圖不含任何身分 token。
# ══════════════════════════════════════════════════════════

const MAX_YEAR:=100000
const MAX_ACTOR_LEN:=128
const MAX_PLAYERS:=4096
const MAX_MEMORIES:=256
const MAX_ARCHIVE:=256
const RECORD_KEYS:=["archive","memories","sites","year"]
const SITE_KEYS:=["done","hung","material","read","spot","who"]
const VERBS:=["read","spot","material","hang"]

const BAD_RECORD:="海口聽風夜的紀錄有問題，請重新載入。"
const BAD_ACTOR:="請重新加入世界再參加聽風夜。"
const BAD_REQUEST:="請重新選擇要做的事。"
const BAD_SITE:="請走到三處風旗站其中一處。"
const BAD_ARG:="請重新選擇位置、材料或風鈴片。"
const FUTURE:="聽風夜的年度比現在還新，請重新載入。"
const NOT_OPEN:="海口聽風夜在冬 2 日 09:00–21:00 舉行，冬 3 日 09:00–17:00 可補掛。"
const NEED_READ:="先看看這面風旗往哪裡吹。"
const SPOT_DUP:="這一站的位置已經選好了。"
const NEED_SPOT:="先決定風鈴要掛在哪裡。"
const NEED_MATERIAL:="先挑一種材料，再掛風鈴片。"
const MATERIAL_LOCKED:="已經開始掛片了，這一站就用這種材料。"
const HANG_DUP:="這一片已經有人掛好了。"
const HANG_AHEAD:="請照順序，先掛前面的那一片。"
const STATION_DONE:="這一站的風鈴已經掛好了。"
const FINALE_SUFFIX:="三處風鈴都掛好了，入夜到海堤聽合奏。"
const SPOT_HINTS:={
	"strong_open":"風太強，迎風會把風鈴吹得亂撞，換到石堤後面的背風處試試。",
	"gentle_lee":"這裡風很輕，躲在背風處就聽不到了，換到旗下空曠處試試。"}

# ── 曆法 ─────────────────────────────────────────────────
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

static func _ctx(now:Variant) -> Dictionary:
	var c:=_clock(now)
	var phase:=_phase(int(c.day),int(c.minute))
	var minute:int=int(c.minute)
	var festival:bool=phase=="open" or phase=="replay"
	return {"year":int(c.year),"day":int(c.day),"minute":minute,"phase":phase,"festival":festival,
		"show":(phase=="open" and minute>=SHOW_MINUTE) or phase=="replay"}

static func is_festival(phase:String) -> bool:
	return phase=="open" or phase=="replay"

# ── 風況 / 主題 ──────────────────────────────────────────
static func wind(year:int,site:String) -> Dictionary:
	var t:Dictionary=WIND_ODD if posmod(year,2)==1 else WIND_EVEN
	if not t.has(site):return {}
	return (t[site] as Dictionary).duplicate()

static func theme(year:int) -> String:
	return "a" if posmod(year,2)==1 else "b"

static func theme_name(year:int) -> String:
	return String(THEMES[theme(year)])

static func phrase(year:int,site:String) -> Array:
	var t:Dictionary=THEME_PHRASES[theme(year)]
	if not t.has(site):return []
	return (t[site] as Array).duplicate()

static func correct_spot(year:int,site:String) -> String:
	var w:=wind(year,site)
	if w.is_empty():return ""
	return String(SPOT_FOR[String(w["strength"])])

static func wind_text(year:int,site:String) -> String:
	var w:=wind(year,site)
	if w.is_empty():return ""
	return "旗子往%s方向飄，今天是%s。"%[String(w["dir"]),String(STRENGTH_NAMES[String(w["strength"])])]

# ── 位置 / 座位 ──────────────────────────────────────────
static func in_bounds(cell:Vector2i) -> bool:
	return BOUNDS.has_point(cell)

static func in_reach(pos:Vector2,site:String) -> bool:
	if not SITE_CELLS.has(site) or not is_finite(pos.x) or not is_finite(pos.y):return false
	return pos.distance_to(Vector2(SITE_CELLS[site])+Vector2(0.5,0.5))<=REACH

static func is_seat(cell_key:String) -> bool:
	return SEATS.has(cell_key)

static func seat_open(now:Variant) -> bool:
	return bool(_ctx(now)["festival"])

# ── 音效 / 音樂 ──────────────────────────────────────────
static func cue(event:String,material:String="") -> String:
	if event=="hang" or event=="wood" or event=="shell" or event=="mixed":
		var m:String=event if MATERIAL_CUES.has(event) else (material if MATERIAL_CUES.has(material) else DEMO_MATERIAL)
		return String(MATERIAL_CUES[m])
	if event=="station" or event=="medley":return phrase_cue(material)
	return String(EVENT_CUES.get(event,"action"))

static func phrase_cue(material:String="") -> String:
	return String(PHRASE_CUES[material if PHRASE_CUES.has(material) else DEMO_MATERIAL])

static func sound_phase(phase:String,minute:int,medley_open:bool) -> String:
	if medley_open:return "haikou_medley"
	if is_festival(phase):
		var night:bool=(phase=="open" and minute>=SHOW_MINUTE) or phase=="replay"
		return "haikou_fest_night" if night else "haikou_fest_day"
	return "haikou_daily"

static func track_for(phase:String) -> String:
	return TRACK_FESTIVAL if is_festival(phase) else TRACK_DAILY

# ── 紀錄 ─────────────────────────────────────────────────
static func fresh() -> Dictionary:
	return {}

static func _site_blank() -> Dictionary:
	return {"read":false,"spot":"","material":"","hung":[],"done":false,"who":{}}

static func _blank(year:int) -> Dictionary:
	var sites:={}
	for s in SITES:sites[s]=_site_blank()
	return {"year":year,"sites":sites,"memories":{},"archive":{}}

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

static func _site_shape(raw:Variant) -> bool:
	if not raw is Dictionary:return false
	var d:Dictionary=raw
	if d.size()!=SITE_KEYS.size():return false
	for k in SITE_KEYS:
		if not d.has(k):return false
	if not d["read"] is bool or not d["done"] is bool:return false
	if not d["spot"] is String or not (String(d["spot"]).is_empty() or SPOTS.has(String(d["spot"]))):return false
	if not d["material"] is String or not (String(d["material"]).is_empty() or MATERIALS.has(String(d["material"]))):return false
	if not d["hung"] is Array or (d["hung"] as Array).size()>SLOTS:return false
	for l in d["hung"]:
		if not l is String or not LENGTHS.has(String(l)):return false
	if not d["who"] is Dictionary or (d["who"] as Dictionary).size()>MAX_PLAYERS:return false
	for id in d["who"]:
		if not _actor_ok(id) or d["who"][id]!=true:return false
	if not bool(d["read"]) and not String(d["spot"]).is_empty():return false
	if String(d["spot"]).is_empty() and not String(d["material"]).is_empty():return false
	if String(d["material"]).is_empty() and not (d["hung"] as Array).is_empty():return false
	if bool(d["done"])!=((d["hung"] as Array).size()==SLOTS):return false
	return true

static func _archive_shape(raw:Variant) -> bool:
	if not raw is Dictionary or (raw as Dictionary).size()>MAX_ARCHIVE:return false
	for k in raw:
		if not k is String or not String(k).is_valid_int():return false
		var y:int=int(String(k))
		if y<1 or y>MAX_YEAR or str(y)!=String(k):return false
		var e:Variant=raw[k]
		if not e is Dictionary or (e as Dictionary).size()!=2 or not e.has("theme") or not e.has("sites"):return false
		if not e["theme"] is String or not THEMES.has(e["theme"]) or not e["sites"] is Dictionary or (e["sites"] as Dictionary).size()!=SITES.size():return false
		for s in SITES:
			var se:Variant=e["sites"].get(s)
			if not se is Dictionary or (se as Dictionary).size()!=2 or not se.get("spot") is String or not SPOTS.has(se.get("spot")) or not se.get("material") is String or not MATERIALS.has(se.get("material")):return false
	return true

static func _shape(raw:Variant) -> bool:
	if not raw is Dictionary:return false
	var d:Dictionary=raw
	if d.is_empty():return true
	if d.size()!=RECORD_KEYS.size():return false
	for k in RECORD_KEYS:
		if not d.has(k):return false
	if not _whole(d["year"],1,MAX_YEAR):return false
	if not d["sites"] is Dictionary or (d["sites"] as Dictionary).size()!=SITES.size():return false
	for s in SITES:
		if not d["sites"].has(s) or not _site_shape(d["sites"][s]):return false
	if not d["memories"] is Dictionary or (d["memories"] as Dictionary).size()>MAX_PLAYERS:return false
	for id in d["memories"]:
		if not _actor_ok(id):return false
		var ys:Variant=d["memories"][id]
		if not ys is Array or (ys as Array).is_empty() or (ys as Array).size()>MAX_MEMORIES:return false
		var last:=0
		for y in ys:
			if not _whole(y,1,MAX_YEAR) or int(y)<=last:return false
			last=int(y)
	return _archive_shape(d["archive"])

## now 為 null 只驗結構；給 now 時，年度比現在新的紀錄無效。
static func valid(raw:Variant,now:Variant=null) -> bool:
	if not _shape(raw):return false
	if now==null:return true
	var d:Dictionary=raw
	return d.is_empty() or int(d["year"])<=int(_clock(now).year)

static func _clean(raw:Dictionary) -> Dictionary:
	if raw.is_empty():return {}
	var out:Dictionary=_blank(int(raw["year"]))
	for s in SITES:
		var src:Dictionary=raw["sites"][s]
		var hung:Array=[]
		for l in src["hung"]:hung.append(String(l))
		var who:={}
		for id in src["who"]:who[String(id)]=true
		out["sites"][s]={"read":bool(src["read"]),"spot":String(src["spot"]),"material":String(src["material"]),"hung":hung,"done":bool(src["done"]),"who":who}
	for id in raw["memories"]:
		var ys:Array=[]
		for y in raw["memories"][id]:ys.append(int(y))
		out["memories"][String(id)]=ys
	for k in raw["archive"]:
		var e:Dictionary=raw["archive"][k]
		var sites:={}
		for s in SITES:sites[s]={"spot":String(e["sites"][s]["spot"]),"material":String(e["sites"][s]["material"])}
		out["archive"][String(k)]={"theme":String(e["theme"]),"sites":sites}
	return out

static func _roll(rec:Dictionary,year:int) -> Dictionary:
	if rec.is_empty():return _blank(year)
	if int(rec["year"])!=year:
		var fresh_sites:Dictionary=_blank(year)["sites"]
		rec["year"]=year
		rec["sites"]=fresh_sites
	return rec

static func state_of(raw:Variant,now:Variant) -> Dictionary:
	if not valid(raw,now):return {}
	return _roll(_clean(raw),int(_clock(now).year))

# ── 動作 ─────────────────────────────────────────────────
static func _fail(message:String,state:Dictionary,event:String="") -> Dictionary:
	return {"ok":false,"message":message,"state":state,"event":event,"completed":false}

static func _digit(s:String,limit:int) -> int:
	if s.length()!=1:return -1
	var c:int=s.unicode_at(0)
	return c-48 if c>=48 and c<48+limit else -1

static func _join(rec:Dictionary,actor:String) -> bool:
	var who:Dictionary=rec["who"]
	if who.has(actor):return true
	if who.size()>=MAX_PLAYERS:return false
	who[actor]=true
	return true

static func _pitch_hint(needed:String,given:String) -> String:
	var low:bool=LENGTHS.find(given)>LENGTHS.find(needed)   # 越長越低
	var want:String="換短一點的試試。" if needed=="short" else ("換長一點的試試。" if needed=="long" else "換中間長度的試試。")
	return ("這片聲音太低了，" if low else "這片聲音太高了，")+want

static func apply(raw:Variant,actor:String,verb:String,site:String,arg:String,now:Variant) -> Dictionary:
	var before:Dictionary={}
	if raw is Dictionary:before=(raw as Dictionary).duplicate(true)
	if not _shape(raw):return _fail(BAD_RECORD,before)
	if not _actor_ok(actor):return _fail(BAD_ACTOR,before)
	if not VERBS.has(verb):return _fail(BAD_REQUEST,before)
	if not SITES.has(site):return _fail(BAD_SITE,before)
	var ctx:=_ctx(now)
	var year:int=int(ctx["year"])
	if year>MAX_YEAR:return _fail(FUTURE,before)
	var work:=_clean(before)
	if not work.is_empty() and int(work["year"])>year:return _fail(FUTURE,before)
	if verb=="read" and not arg.is_empty():return _fail(BAD_ARG,before)
	if verb=="spot" and not SPOTS.has(arg):return _fail(BAD_ARG,before)
	if verb=="material" and not MATERIALS.has(arg):return _fail(BAD_ARG,before)
	var slot:=-1
	var length:=""
	if verb=="hang":
		var parts:PackedStringArray=arg.split(":")
		if parts.size()!=2:return _fail(BAD_ARG,before)
		slot=_digit(parts[0],SLOTS)
		length=parts[1]
		if slot<0 or not LENGTHS.has(length):return _fail(BAD_ARG,before)
	if verb=="read" and not bool(ctx["festival"]):
		return {"ok":true,"message":wind_text(year,site),"state":before,"event":"flag","completed":false}
	if not bool(ctx["festival"]):return _fail(NOT_OPEN,before)
	work=_roll(work,year)
	var rec:Dictionary=work["sites"][site]
	var res:Dictionary
	match verb:
		"read":res=_read(rec,actor,year,site)
		"spot":res=_spot(rec,year,site,arg)
		"material":res=_material(rec,arg)
		_:res=_hang(rec,actor,year,site,slot,length)
	if not bool(res["ok"]):return _fail(String(res["message"]),before,String(res.get("event","")))
	var completed:=false
	var event:String=String(res["event"])
	var msg:String=String(res["message"])
	if event=="station":
		var all_done:=true
		for s in SITES:
			if not bool(work["sites"][s]["done"]):all_done=false
		if all_done:
			event="finale"
			completed=true
			msg+=FINALE_SUFFIX
			_finish(work,year)
	if not _shape(work):return _fail(BAD_RECORD,before)
	return {"ok":true,"message":msg,"state":work,"event":event,"completed":completed}

static func _read(rec:Dictionary,actor:String,year:int,site:String) -> Dictionary:
	if not _join(rec,actor):return {"ok":false,"message":BAD_RECORD}
	rec["read"]=true
	return {"ok":true,"message":wind_text(year,site),"event":"flag"}

static func _spot(rec:Dictionary,year:int,site:String,spot:String) -> Dictionary:
	if not bool(rec["read"]):return {"ok":false,"message":NEED_READ}
	if not String(rec["spot"]).is_empty():return {"ok":false,"message":SPOT_DUP}
	if spot!=correct_spot(year,site):
		var strong:bool=String(wind(year,site)["strength"])=="strong"
		return {"ok":false,"message":String(SPOT_HINTS["strong_open" if strong else "gentle_lee"]),"event":"hint"}
	rec["spot"]=spot
	return {"ok":true,"message":"這一站就掛在%s。"%String(SPOT_NAMES[spot]),"event":"spot"}

static func _material(rec:Dictionary,material:String) -> Dictionary:
	if String(rec["spot"]).is_empty():return {"ok":false,"message":NEED_SPOT}
	if not (rec["hung"] as Array).is_empty():return {"ok":false,"message":MATERIAL_LOCKED}
	rec["material"]=material
	return {"ok":true,"message":"這一站改用%s。"%String(MATERIAL_NAMES[material]),"event":material}

static func _hang(rec:Dictionary,actor:String,year:int,site:String,slot:int,length:String) -> Dictionary:
	if String(rec["material"]).is_empty():return {"ok":false,"message":NEED_MATERIAL}
	var hung:Array=rec["hung"]
	if slot<hung.size():return {"ok":false,"message":HANG_DUP if not bool(rec["done"]) else STATION_DONE}
	if slot>hung.size():return {"ok":false,"message":HANG_AHEAD}
	var needed:String=String(phrase(year,site)[slot])
	if length!=needed:return {"ok":false,"message":_pitch_hint(needed,length),"event":"hint"}
	if not _join(rec,actor):return {"ok":false,"message":BAD_RECORD}
	hung.append(length)
	if hung.size()>=SLOTS:
		rec["done"]=true
		return {"ok":true,"message":"第 %d 片掛好了，這一站的風鈴完成了。"%(slot+1),"event":"station"}
	return {"ok":true,"message":"第 %d 片掛好了。"%(slot+1),"event":"hang"}

static func _finish(work:Dictionary,year:int) -> void:
	var union:={}
	var sites:={}
	for s in SITES:
		var r:Dictionary=work["sites"][s]
		for id in r["who"]:union[String(id)]=true
		sites[s]={"spot":String(r["spot"]),"material":String(r["material"])}
	for id in union:
		var ys:Array=work["memories"].get(id,[])
		if not ys.has(year):ys.append(year)
		ys.sort()
		while ys.size()>MAX_MEMORIES:ys.remove_at(0)
		work["memories"][id]=ys
	work["archive"][str(year)]={"theme":theme(year),"sites":sites}
	var keys:Array=work["archive"].keys()
	keys.sort_custom(func(a,b):return int(a)<int(b))
	while keys.size()>MAX_ARCHIVE:
		work["archive"].erase(keys[0])
		keys.remove_at(0)

# ── 視圖 ─────────────────────────────────────────────────
static func _board(raw:Variant,year:int) -> Dictionary:
	if not _shape(raw) or not raw is Dictionary:return _blank(year)
	var rec:=_clean(raw)
	if not rec.is_empty() and int(rec["year"])>year:return _blank(year)
	return _roll(rec,year)

static func public_view(raw:Variant,now:Variant) -> Dictionary:
	var ctx:=_ctx(now)
	var year:int=int(ctx["year"])
	var rec:=_board(raw,year)
	var winds:={}
	var sites:={}
	var phrases:={}
	var done_count:=0
	for s in SITES:
		var w:=wind(year,s)
		winds[s]={"dir":String(w["dir"]),"strength":String(w["strength"]),"strength_name":String(STRENGTH_NAMES[String(w["strength"])])}
		var r:Dictionary=rec["sites"][s]
		sites[s]={"read":bool(r["read"]),"spot":String(r["spot"]),"material":String(r["material"]),
			"hung":(r["hung"] as Array).duplicate(),"done":bool(r["done"]),"helpers":(r["who"] as Dictionary).size()}
		if bool(r["done"]):
			done_count+=1
			phrases[s]=phrase(year,s)
	var archive:={}
	for k in rec["archive"]:archive[String(k)]=(rec["archive"][k] as Dictionary).duplicate(true)
	return {"title":TITLE,"year":year,"phase":String(ctx["phase"]),"minute":int(ctx["minute"]),"festival":bool(ctx["festival"]),
		"show":bool(ctx["show"]),"theme":theme(year),"theme_name":theme_name(year),
		"sound_phase":sound_phase(String(ctx["phase"]),int(ctx["minute"]),false),
		"wind":winds,"sites":sites,"done_count":done_count,"complete":done_count>=SITES.size(),
		"phrases":phrases,"archive":archive}

static func view(raw:Variant,actor:String,now:Variant) -> Dictionary:
	var ctx:=_ctx(now)
	var year:int=int(ctx["year"])
	var rec:=_board(raw,year)
	var own:={"phase":String(ctx["phase"]),"contributed":false,"memories":[],"this_year":false}
	if _actor_ok(actor):
		var ys:Array=(rec["memories"].get(actor,[]) as Array).duplicate()
		own["memories"]=ys
		own["this_year"]=ys.has(year)
		for s in SITES:
			if rec["sites"][s]["who"].has(actor):own["contributed"]=true
	var out:=public_view(raw,now)
	out[VIEW_KEY]=own
	for k in own:out[k]=own[k]
	return out
