extends RefCounted
## 計畫第 19 章「田尾花車散步日」的純規則模組。內容原創。純函式：不做 IO、不用隨機、
## 不讀系統時鐘，只依賴 Weather 的曆法常數與 safe_time / day_index。
##
## 曆法：一年 56 天（四季各 14 天）。第 1–11 天 upcoming（鎖住）、春 12–14 天 open、
## 第 15–56 天 replay。主題每年輪替 color → scent → wind（第 1 年 color）。
## open 日只有當地 17:00（含）到午夜可以發車；replay 日任何時刻都能發車。
## 時間單位與 Weather 相同：一天 1440 遊戲分鐘。花車從發車起走滿 10 遊戲分鐘才抵達。
##
## ── 紀錄（世界存在 state[KEY]，含身分，只在伺服器）
## fresh() 為 {}。第一次 join 成功後恰好九個鍵：
##   year        int ≥1：目前這一車（batch）的屆別年，決定這一車的主題與需求。
##   members     Array[String]：加入過的人（不重複、至少一人；跨屆保留）。
##   slots       Dictionary flowerId -> member：這一車已放上的花，
##               鍵 ⊆ NEEDS[theme(year)]（每種需求恰好一朵，不重複）。
##   launcher    String：按下發車的人；沒發車時為 ""。
##   started_at  float：發車時間；沒發車時為 -1。
##   celebrated  bool：抵達後已有人觀賞（整車慶祝完成）。
##   starters    Dictionary member -> int：每人最後一次領新手花籃的曆年。
##   credits     Array[String]：曾得到紀念小推車資格的人（跨屆保留）。
##   claimed     Array[String]：已領取紀念的人（一生一次，claimed ⊆ credits）。
## 一致性：started_at ≥ 0 ⇔ launcher ∈ members，且此時 slots 已滿；celebrated ⇒ 已發車；
## slots 的值、starters 的鍵、credits 都 ⊆ members。JSON 讀回的整數浮點數（如 2.0）視為整數。
##
## ── 跨年
## 空的、尚未發車的車在跨年後自動換成當年主題（下一次成功寫入時才改 year）。
## 已放了花或已發車的車保留原屆主題，讓大家把它做完；慶祝後 restart 才換成當年主題。
## 因此已放上的花永遠不會因為換年而消失。
##
## ── apply(record, actor, kind, now, arg="")
## 動作：join、starter、add（arg＝flowerId）、start、watch、claim、restart。
## 一律先在副本上執行，成功才整份寫回 record；任何失敗 record 原封不動。
## 結果：{ok, message, reward:bool}，add 成功多 consume {flowerId:1}，starter 成功回傳基本花材 grant，claim 回傳紀念小推車 grant。
## 呼叫端（World）必須在同一個原子操作內扣掉 consume；扣不到就要丟棄這次寫入
## （例如對 record.duplicate(true) 呼叫 apply，扣成功才換上）。
## upcoming 期間 join / starter / add / start / restart 被鎖住；watch / claim 隨時可用。
## 獎勵：抵達後的 watch 讓整車慶祝，資格給放花的人、發車的人和觀賞者。領基本花材仍須實際佈置。
## 全部由新手花籃組成的車不給任何人資格。claim 每人一生一次。
##
## view 不含任何身分字串。

const Weather := preload("res://scripts/weather.gd")

## 世界整合契約。
const KEY := "flower_parade"
const ACTION := "flower_parade"
const VIEW_KEY := "own_flower_parade"
const KEEPSAKE := "flower_cart_mini"
const KEEPSAKE_NAME := "換花小推車"

const FLOWERS := ["bluebell", "orange_blossom", "chime_herb"]
const THEMES := ["color", "scent", "wind"]
const NEEDS := {
	"color": {"bluebell": 1, "orange_blossom": 1},
	"scent": {"orange_blossom": 1, "chime_herb": 1},
	"wind": {"bluebell": 1, "chime_herb": 1},
}
const NAMES := {
	"color": "田尾花車散步日・花色",
	"scent": "田尾花車散步日・花香",
	"wind": "田尾花車散步日・花風",
}
const ACTIONS := ["join", "starter", "add", "start", "watch", "claim", "restart"]
const STAGES := ["idle", "decorating", "ready", "rolling", "arrived", "celebrated"]

const YEAR_DAYS := Weather.DAYS_PER_SEASON * 4
## 以 0 起算的年內日：春 12 日＝11、春 14 日＝13。
const OPEN_FIRST := 11
const OPEN_LAST := 13
const START_MINUTE := 1020.0
const ROLL_MINUTES := 10.0
const MAX_YEAR := 1.0e15
const MAX_TIME := 1.0e15
const MAX_ID := 256
const RECORD_KEYS := ["year", "members", "slots", "launcher", "started_at", "celebrated", "starters", "credits", "claimed"]

const BAD_RECORD := "花車紀錄有誤，請稍後再試。"
const NO_ACTOR := "需要有效的身分才能參加。"
const BAD_ACTION := "不認得這個動作。"
const BAD_ARG := "這個動作不需要其他選項。"
const BAD_FLOWER := "請選一種花：風鈴草、橙花或鈴音草。"
const BAD_TIME := "時間有誤，請稍後再試。"
const LOCKED := "田尾花車散步日還沒到，春天第 12 天再來吧。"
const NOT_JOINED := "先加入花車散步日才能這麼做。"
const ALREADY_JOINED := "你已經加入花車散步日了。"
const STARTER_TAKEN := "今年的新手花籃你已經領過了。"
const BUSY := "花車已經出發了，等它慶祝完再重新裝飾。"
const FULL := "花車已經裝飾好了，不需要更多花。"
const NOT_NEEDED := "這一車的主題用不到這種花。"
const DUPLICATE := "這種花已經放上花車了。"
const NOT_READY := "花車還沒裝飾完成。"
const ROLLING := "花車已經在路上了。"
const NOT_TIME := "傍晚 17:00 之後才能發車。"
const NOT_STARTED := "花車還沒出發。"
const STILL_ROLLING := "花車還在路上，再等一下。"
const NOT_EARNED := "還沒有可以領的紀念。"
const ALREADY_CLAIMED := "「換花小推車」已經領過了。"
const NOT_CELEBRATED := "這一車還沒慶祝完，不能重新開始。"

# ---------------------------------------------------------------- calendar --

static func theme_for(year: int) -> String:
	return String(THEMES[posmod(year - 1, THEMES.size())])

static func needs_for(year: int) -> Dictionary:
	return (NEEDS[theme_for(year)] as Dictionary).duplicate()

## {year:int, phase:"upcoming"/"open"/"replay", theme, name}。
static func calendar(now: float) -> Dictionary:
	var d: float = Weather.day_index(now)
	var year: int = int(floorf(d / float(YEAR_DAYS))) + 1
	var doy: int = int(fposmod(d, float(YEAR_DAYS)))
	var phase: String = "upcoming"
	if doy >= OPEN_FIRST and doy <= OPEN_LAST:
		phase = "open"
	elif doy > OPEN_LAST:
		phase = "replay"
	var theme: String = theme_for(year)
	return {"year": year, "phase": phase, "theme": theme, "name": String(NAMES[theme])}

## 現在是否在發車時段（不看花車狀態）。
static func start_window(now: float) -> bool:
	var cal: Dictionary = calendar(now)
	if cal["phase"] == "replay":
		return true
	if cal["phase"] != "open":
		return false
	var t: float = Weather.safe_time(now)
	var minute: float = t - Weather.day_index(now) * Weather.DAY_SECONDS
	return minute >= START_MINUTE

# ------------------------------------------------------------------ schema --

static func fresh() -> Dictionary:
	return {}

static func _whole(v: Variant, lo: float, hi: float) -> bool:
	if v is int:
		return float(v) >= lo and float(v) <= hi
	if v is float:
		var f: float = v
		return is_finite(f) and f == floorf(f) and f >= lo and f <= hi
	return false

static func _id_ok(v: Variant) -> bool:
	if not (v is String):
		return false
	var s: String = v
	return s != "" and s == s.strip_edges() and s.length() <= MAX_ID

static func _ids_ok(v: Variant, need_one: bool) -> bool:
	if not (v is Array):
		return false
	var arr: Array = v
	if need_one and arr.is_empty():
		return false
	var seen: Dictionary = {}
	for e: Variant in arr:
		if not _id_ok(e) or seen.has(e):
			return false
		seen[e] = true
	return true

static func _subset(a: Array, b: Array) -> bool:
	for e: Variant in a:
		if not (e in b):
			return false
	return true

static func valid(raw: Variant) -> bool:
	if not (raw is Dictionary):
		return false
	var rec: Dictionary = raw
	if rec.is_empty():
		return true
	if rec.size() != RECORD_KEYS.size():
		return false
	for k: String in RECORD_KEYS:
		if not rec.has(k):
			return false
	if not _whole(rec["year"], 1.0, MAX_YEAR):
		return false
	if not (_ids_ok(rec["members"], true) and _ids_ok(rec["credits"], false) and _ids_ok(rec["claimed"], false)):
		return false
	var members: Array = rec["members"]
	if not (_subset(rec["credits"], members) and _subset(rec["claimed"], rec["credits"])):
		return false
	var needs: Dictionary = needs_for(int(rec["year"]))
	if not (rec["slots"] is Dictionary):
		return false
	var slots: Dictionary = rec["slots"]
	for f: Variant in slots:
		if not (f is String) or not needs.has(f):
			return false
		var owner:Variant=slots[f]
		if not _id_ok(owner) or owner not in members:
			return false
	var sa: Variant = rec["started_at"]
	if not (sa is int or sa is float):
		return false
	var started_at: float = float(sa)
	if not (rec["launcher"] is String) or not (rec["celebrated"] is bool):
		return false
	if started_at == -1.0:
		if rec["launcher"] != "" or rec["celebrated"] == true:
			return false
	else:
		if not is_finite(started_at) or started_at < 0.0 or started_at > MAX_TIME:
			return false
		if not (rec["launcher"] in members) or slots.size() != needs.size():
			return false
	if not (rec["starters"] is Dictionary):
		return false
	var starters: Dictionary = rec["starters"]
	for who: Variant in starters:
		if not _id_ok(who) or not (who in members) or not _whole(starters[who], 1.0, MAX_YEAR):
			return false
	return true

# ------------------------------------------------------------------- state --

static func _started(rec: Dictionary) -> bool:
	return not rec.is_empty() and float(rec["started_at"]) >= 0.0

static func _progress(rec: Dictionary, now: float) -> float:
	if not _started(rec):
		return 0.0
	if rec["celebrated"] == true:
		return 1.0
	return clampf((Weather.safe_time(now) - float(rec["started_at"])) / ROLL_MINUTES, 0.0, 1.0)

static func _stage(rec: Dictionary, now: float) -> String:
	if rec.is_empty():
		return "idle"
	if _started(rec):
		if rec["celebrated"] == true:
			return "celebrated"
		return "arrived" if _progress(rec, now) >= 1.0 else "rolling"
	var filled: int = (rec["slots"] as Dictionary).size()
	if filled == 0:
		return "idle"
	return "ready" if filled == needs_for(int(rec["year"])).size() else "decorating"

## 這一車實際的屆別年：空的、未發車的車跟著當年走。
static func _batch_year(rec: Dictionary, cal_year: int) -> int:
	if rec.is_empty() or (not _started(rec) and (rec["slots"] as Dictionary).is_empty()):
		return cal_year
	return int(rec["year"])

static func _member(rec: Dictionary, actor: String) -> bool:
	return not rec.is_empty() and actor in (rec["members"] as Array)

# -------------------------------------------------------------------- view --

static func view(record: Dictionary, actor: String, now: float) -> Dictionary:
	var cal: Dictionary = calendar(now)
	var rec: Dictionary = record if valid(record) else {}
	var by: int = _batch_year(rec, int(cal["year"]))
	var needs: Dictionary = needs_for(by)
	var flowers: Dictionary = {}
	for f: String in needs:
		flowers[f] = 1 if (not rec.is_empty() and (rec["slots"] as Dictionary).has(f)) else 0
	var who: bool = _id_ok(actor) and _member(rec, actor)
	var starter: bool = who and _whole((rec["starters"] as Dictionary).get(actor, null), 1.0, MAX_YEAR) and int((rec["starters"] as Dictionary)[actor]) == int(cal["year"])
	return {
		"joined": who,
		"calendar": cal,
		"batch_year": by,
		"batch_theme": theme_for(by),
		"needs": needs,
		"flowers": flowers,
		"starter": starter,
		"stage": _stage(rec, now),
		"progress": _progress(rec, now),
		"can_start": start_window(now),
		"earned": who and actor in (rec["credits"] as Array),
		"claimed": who and actor in (rec["claimed"] as Array),
	}

# ------------------------------------------------------------------- apply --

static func _fail(message: String) -> Dictionary:
	return {"ok": false, "message": message, "reward": false}

static func _ok(message: String) -> Dictionary:
	return {"ok": true, "message": message, "reward": false}

static func _new_record(actor: String, year: int) -> Dictionary:
	return {"year": year, "members": [actor], "slots": {}, "launcher": "", "started_at": -1.0,
		"celebrated": false, "starters": {}, "credits": [], "claimed": []}

## JSON 讀回的整數浮點數改回 int（只在成功寫入時生效）。
static func _normalize(w: Dictionary) -> void:
	if w.is_empty():
		return
	w["year"] = int(w["year"])
	w["started_at"] = float(w["started_at"])
	var starters: Dictionary = w["starters"]
	for who: Variant in starters.keys():
		starters[who] = int(starters[who])

## 空的、未發車的舊車換成當年主題。
static func _migrate(w: Dictionary, cal_year: int) -> void:
	w["year"] = _batch_year(w, cal_year)

static func apply(record: Dictionary, actor: String, kind: String, now: float, arg: String = "") -> Dictionary:
	if not valid(record):
		return _fail(BAD_RECORD)
	if not _id_ok(actor):
		return _fail(NO_ACTOR)
	if not (kind in ACTIONS):
		return _fail(BAD_ACTION)
	if kind == "add":
		if not (arg in FLOWERS):
			return _fail(BAD_FLOWER)
	elif arg != "":
		return _fail(BAD_ARG)
	if is_nan(now) or is_inf(now) or now < 0.0 or now > MAX_TIME:
		return _fail(BAD_TIME)
	var cal: Dictionary = calendar(now)
	var w: Dictionary = record.duplicate(true)
	_normalize(w)
	var r: Dictionary
	match kind:
		"join":
			r = _join(w, actor, cal)
		"starter":
			r = _starter(w, actor, cal)
		"add":
			r = _add(w, actor, cal, arg)
		"start":
			r = _start(w, actor, cal, now)
		"watch":
			r = _watch(w, actor, now)
		"claim":
			r = _claim(w, actor)
		_:
			r = _restart(w, actor, cal)
	if bool(r["ok"]):
		if not valid(w):return _fail(BAD_RECORD)
		record.clear()
		record.merge(w)
	return r

static func _join(w: Dictionary, actor: String, cal: Dictionary) -> Dictionary:
	if cal["phase"] == "upcoming":
		return _fail(LOCKED)
	if w.is_empty():
		w.merge(_new_record(actor, int(cal["year"])))
		return _ok("你加入了田尾花車散步日，一起把花車裝飾起來吧。")
	if _member(w, actor):
		return _fail(ALREADY_JOINED)
	(w["members"] as Array).append(actor)
	return _ok("你加入了田尾花車散步日。")

static func _starter(w: Dictionary, actor: String, cal: Dictionary) -> Dictionary:
	if cal["phase"] == "upcoming":
		return _fail(LOCKED)
	if not _member(w, actor):
		return _fail(NOT_JOINED)
	var starters: Dictionary = w["starters"]
	if int(starters.get(actor, 0)) == int(cal["year"]):
		return _fail(STARTER_TAKEN)
	if _started(w):
		return _fail(BUSY)
	_migrate(w, int(cal["year"]))
	var slots: Dictionary = w["slots"]
	var bundle:Dictionary={}
	for flower:String in needs_for(int(w["year"])):
		if not slots.has(flower):
			bundle[flower]=1
	if bundle.is_empty():
		return _fail(FULL)
	starters[actor]=int(cal["year"])
	var reply:=_ok("基本花材放進背包了。帶到花車旁一起佈置吧。")
	reply["grant"]=bundle
	return reply

static func _add(w: Dictionary, actor: String, cal: Dictionary, flower: String) -> Dictionary:
	if cal["phase"] == "upcoming":
		return _fail(LOCKED)
	if not _member(w, actor):
		return _fail(NOT_JOINED)
	if _started(w):
		return _fail(BUSY)
	_migrate(w, int(cal["year"]))
	if not needs_for(int(w["year"])).has(flower):
		return _fail(NOT_NEEDED)
	var slots: Dictionary = w["slots"]
	if slots.has(flower):
		return _fail(DUPLICATE)
	slots[flower] = actor
	var r: Dictionary = _ok("花放上花車了。" if slots.size() < needs_for(int(w["year"])).size() else "花車裝飾好了，可以準備發車！")
	r["consume"] = {flower: 1}
	return r

static func _start(w: Dictionary, actor: String, cal: Dictionary, now: float) -> Dictionary:
	if cal["phase"] == "upcoming":
		return _fail(LOCKED)
	if not _member(w, actor):
		return _fail(NOT_JOINED)
	var stage: String = _stage(w, now)
	if stage == "rolling" or stage == "arrived" or stage == "celebrated":
		return _fail(ROLLING)
	if stage != "ready":
		return _fail(NOT_READY)
	if not start_window(now):
		return _fail(NOT_TIME)
	w["started_at"] = float(now)
	w["launcher"] = actor
	return _ok("花車出發了！大約十分鐘後抵達。")

static func _watch(w: Dictionary, actor: String, now: float) -> Dictionary:
	if not _member(w, actor):
		return _fail(NOT_JOINED)
	if not _started(w):
		return _fail(NOT_STARTED)
	if _progress(w, now) < 1.0:
		return _fail(STILL_ROLLING)
	var first: bool = w["celebrated"] != true
	w["celebrated"] = true
	var earners:Array=(w["slots"] as Dictionary).values()
	earners.append(w["launcher"])
	earners.append(actor)
	var credits: Array = w["credits"]
	for who: Variant in earners:
		if not (who in credits):
			credits.append(who)
	var msg: String = "花車抵達了，大家一起慶祝！" if first else "你也來看抵達的花車了。"
	if actor in credits and not (actor in (w["claimed"] as Array)):
		msg += "可以去領「換花小推車」。"
	return _ok(msg)

static func _claim(w: Dictionary, actor: String) -> Dictionary:
	if not _member(w, actor):
		return _fail(NOT_JOINED)
	if actor in (w["claimed"] as Array):
		return _fail(ALREADY_CLAIMED)
	if not (actor in (w["credits"] as Array)):
		return _fail(NOT_EARNED)
	(w["claimed"] as Array).append(actor)
	var r: Dictionary = _ok("你領到了「換花小推車」。")
	r["reward"] = true
	r["grant"] = {KEEPSAKE: 1}
	return r

static func _restart(w: Dictionary, actor: String, cal: Dictionary) -> Dictionary:
	if cal["phase"] == "upcoming":
		return _fail(LOCKED)
	if not _member(w, actor):
		return _fail(NOT_JOINED)
	if not _started(w) or w["celebrated"] != true:
		return _fail(NOT_CELEBRATED)
	w["year"] = int(cal["year"])
	w["slots"] = {}
	w["launcher"] = ""
	w["started_at"] = -1.0
	w["celebrated"] = false
	return _ok("新的一車開始裝飾了，主題是%s。" % String(NAMES[theme_for(int(cal["year"]))]))
