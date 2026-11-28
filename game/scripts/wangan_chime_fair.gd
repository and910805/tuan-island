extends RefCounted
## 原創「望安風鈴交換日」（秋季）的純規則模組，計畫 s19-next-fairs。內容原創。
## 純函式：不做 IO、不用隨機、不讀系統時鐘，只依賴 Weather 的曆法（每季 14 天，一年 56 天）。
## 時間單位與 Weather 相同（遊戲內分鐘，1 天 = 1440）。
##
## 曆法（0 起算的年內日 doy）：秋 1 日 = doy 28，所以 doy 39 = 秋 12 日（28 + 11）。
##   upcoming：年初到前日之前；invite：INVITE_DAY 全天（小栗提醒帶手作），以及節日當天 09:00 前；
##   open：節日 09:00–22:00 攤位開放（18:00 起演出）；closed：節日 22:00 收攤到補玩開始前，
##   以及補玩結束後到年底；replay：節日之後的 REPLAY_DAYS 天（補玩，個人進度）。
## 動作（verb）：
##   exchange，arg 為 "guest:style"：開放或補玩期間，與本年輪值的居民之一換風鈴。
##     三種免費樣式隨時可用、可重複被不同人選；自備樣式（MATERIALS）成功時回傳 consume = 物品 id，
##     由世界檢查並扣除背包。每人每年只能交換一次。
##   show：演出。開放期 18:00 起、或補玩期隨時可看，不必先交換；同一年重看無害。
##   photo，arg 為居民 id：看過演出後才能合照，每人每年一張，居民須是本年輪值之一。
##     演出若在 22:00 收攤前開始，收攤後仍可合照（UI 負責收攤時的呈現）。
## 紀錄（由世界儲存，含身分，只在伺服器）：fresh() 為空字典；非空時必有三個鍵
##   year、players（本年進度，跨年清空）、memories（終身的手帳：首件紀念與合照集錦，跨年保留）。
##   首件紀念是「記在手帳裡的禮物」，不進背包、不回傳物品。
##   JSON 重載會把整數變浮點，讀取一律以整數值判斷。
## 任何失敗都在副本上檢查完畢才寫入；失敗時紀錄原封不動。view 不含任何其他玩家的身分。

const Weather := preload("res://scripts/weather.gd")

const KEY := "wangan_chime_fair"
const ACTION := "wangan_chime_fair"
const VIEW_KEY := "wangan_chime_fair_view"
const CELL := Vector2i(51,30)
const VERBS := ["exchange", "show", "photo"]

const YEAR_DAYS := 56
const OPEN_FIRST := 39
const OPEN_LAST := 39
const INVITE_DAY := OPEN_FIRST - 1
const REPLAY_DAYS := 2
const OPEN_MINUTE := 540
const SHOW_MINUTE := 1080
const CLOSE_MINUTE := 1320
const DAY_MINUTES := 1440

## 每年輪值兩位居民（沿用月宴的居民 id），逐年往後輪。
const GUEST_POOL := ["xiaoli", "milu", "aru"]
const GUEST_NAMES := {"xiaoli": "小栗", "milu": "米露", "aru": "阿榆"}
const GUESTS_PER_YEAR := 2
## 每年的話題（逐年輪替）。
const TOPICS := ["第一艘載著風鈴的小船", "颱風後掛回棧橋的那串貝殼", "海邊孩子們的集體手作"]

## 三種現場免費樣式 + 兩種自備材料樣式（材料 id 為既有物品，世界端檢查）。
const FREE_STYLES := ["shell", "wave", "star"]
const MATERIALS := {"knot": "fiber", "grain": "wood"}
const STYLES := ["shell", "wave", "star", "knot", "grain"]
const STYLE_NAMES := {"shell": "貝殼", "wave": "海浪", "star": "星砂", "knot": "麻繩結", "grain": "木紋"}

const MAX_WHOLE := 1.0e12
const MAX_ACTOR_LEN := 128
const MAX_PLAYERS := 4096
const MAX_LIFETIME := 65536
const MAX_COLLAGE := 256
const RECORD_KEYS := ["year", "players", "memories"]
const STATE_KEYS := ["exchange", "shown", "photo"]
const MEMORY_KEYS := ["memento", "collage"]
const ENTRY_KEYS := ["year", "guest", "style", "topic"]
const PHOTO_KEYS := ["year", "guest"]
const VIEW_KEYS := ["phase", "year", "guests", "styles", "can_exchange", "can_show", "photo", "shown", "exchange", "memento", "collage"]

static func fresh() -> Dictionary:
	return {}

## 本年輪值的居民 id（至少兩位）。
static func guests_for(year: int) -> Array:
	var y: int = maxi(year, 1) - 1
	var out: Array = []
	for i in GUESTS_PER_YEAR:
		out.append(GUEST_POOL[(y + i) % GUEST_POOL.size()])
	return out

static func topic_for(year: int) -> int:
	return (maxi(year, 1) - 1) % TOPICS.size()

static func calendar(time: float) -> Dictionary:
	var d: float = Weather.day_index(time)
	var year: int = int(floor(d / float(YEAR_DAYS))) + 1
	var doy: int = int(fposmod(d, float(YEAR_DAYS)))
	var minute: float = fposmod(Weather.safe_time(time), float(DAY_MINUTES))
	var phase: String = "upcoming"
	if doy < OPEN_FIRST:
		if doy == INVITE_DAY:
			phase = "invite"
	elif doy == OPEN_FIRST and minute < float(OPEN_MINUTE):
		phase = "invite"
	elif doy <= OPEN_LAST:
		phase = "closed" if (doy == OPEN_LAST and minute >= float(CLOSE_MINUTE)) else "open"
	elif doy <= OPEN_LAST + REPLAY_DAYS:
		phase = "replay"
	else:
		phase = "closed"
	return {"phase": phase, "year": year}

static func _minute(time: float) -> float:
	return fposmod(Weather.safe_time(time), float(DAY_MINUTES))

## 演出是否可看：開放期 18:00 起，或補玩期。
static func _show_ready(phase: String, time: float) -> bool:
	if phase == "replay":
		return true
	return phase == "open" and _minute(time) >= float(SHOW_MINUTE) and _minute(time) < float(CLOSE_MINUTE)

static func public_show(time: float) -> bool:
	return calendar(time).phase == "open" and _minute(time) >= SHOW_MINUTE

static func _exchange_ready(phase: String) -> bool:
	return phase == "open" or phase == "replay"

static func _photo_ready(phase: String) -> bool:
	return phase == "open" or phase == "closed" or phase == "replay"

# ---------- 驗證 ----------

static func _whole(v: Variant) -> bool:
	if v is int:
		return absf(float(v)) <= MAX_WHOLE
	if v is float:
		var f: float = v
		return is_finite(f) and f == floorf(f) and absf(f) <= MAX_WHOLE
	return false

static func _actor_ok(v: Variant) -> bool:
	if not (v is String):
		return false
	var s: String = v
	if s == "" or s.length() > MAX_ACTOR_LEN or s != s.strip_edges():
		return false
	for i in s.length():
		var c: int = s.unicode_at(i)
		if c < 32 or c == 127:
			return false
	return true

static func _valid_entry(v: Variant) -> bool:
	if not (v is Dictionary):
		return false
	var e: Dictionary = v
	if e.size() != ENTRY_KEYS.size():
		return false
	for k in ENTRY_KEYS:
		if not e.has(k):
			return false
	if not _whole(e["year"]) or int(e["year"]) < 1:
		return false
	if not (e["guest"] is String) or not (String(e["guest"]) in GUEST_POOL):
		return false
	if not (e["style"] is String) or not (String(e["style"]) in STYLES):
		return false
	if not _whole(e["topic"]) or int(e["topic"]) < 0 or int(e["topic"]) >= TOPICS.size():
		return false
	return true

static func _valid_state(v: Variant, year: int) -> bool:
	if not (v is Dictionary):
		return false
	var s: Dictionary = v
	if s.size() != STATE_KEYS.size():
		return false
	for k in STATE_KEYS:
		if not s.has(k):
			return false
	if not (s["shown"] is bool) or not (s["photo"] is bool):
		return false
	if bool(s["photo"]) and not bool(s["shown"]):
		return false
	var ex: Variant = s["exchange"]
	if not (ex is Dictionary):
		return false
	var d: Dictionary = ex
	if not d.is_empty():
		if not _valid_entry(d) or int(d["year"]) != year:
			return false
	return true

static func _valid_memory(v: Variant) -> bool:
	if not (v is Dictionary):
		return false
	var m: Dictionary = v
	if m.size() != MEMORY_KEYS.size():
		return false
	for k in MEMORY_KEYS:
		if not m.has(k):
			return false
	var mem: Variant = m["memento"]
	if not (mem is Dictionary):
		return false
	if not (mem as Dictionary).is_empty() and not _valid_entry(mem):
		return false
	if not (m["collage"] is Array):
		return false
	var col: Array = m["collage"]
	if col.size() > MAX_COLLAGE:
		return false
	var last: int = 0
	for p in col:
		if not (p is Dictionary):
			return false
		var pd: Dictionary = p
		if pd.size() != PHOTO_KEYS.size():
			return false
		for k in PHOTO_KEYS:
			if not pd.has(k):
				return false
		if not _whole(pd["year"]) or int(pd["year"]) <= last:
			return false
		last = int(pd["year"])
		if not (pd["guest"] is String) or not (String(pd["guest"]) in GUEST_POOL):
			return false
	return true

static func _collage_has(m: Dictionary, year: int) -> bool:
	for p in (m["collage"] as Array):
		if int((p as Dictionary)["year"]) == year:
			return true
	return false

static func valid(raw: Variant) -> bool:
	if not (raw is Dictionary):
		return false
	var d: Dictionary = raw
	if d.is_empty():
		return true
	if d.size() != RECORD_KEYS.size():
		return false
	for k in RECORD_KEYS:
		if not d.has(k):
			return false
	if not _whole(d["year"]) or int(d["year"]) < 1:
		return false
	var year: int = int(d["year"])
	if not (d["players"] is Dictionary) or not (d["memories"] is Dictionary):
		return false
	var players: Dictionary = d["players"]
	var memories: Dictionary = d["memories"]
	if players.size() > MAX_PLAYERS or memories.size() > MAX_LIFETIME:
		return false
	for id in memories:
		if not _actor_ok(id) or not _valid_memory(memories[id]):
			return false
	for id in players:
		if not _actor_ok(id) or not _valid_state(players[id], year):
			return false
		var st: Dictionary = players[id]
		var mem: Dictionary = memories[id] if memories.has(id) else {}
		# 本年交換過的人，手帳一定有首件紀念；合照過的人，集錦一定有本年那張。
		if not (st["exchange"] as Dictionary).is_empty() and (not mem.has("memento") or (mem["memento"] as Dictionary).is_empty()):
			return false
		if bool(st["photo"]) and (mem.is_empty() or not _collage_has(mem, year)):
			return false
	return true

# ---------- 內部 ----------

static func _fail(msg: String) -> Dictionary:
	return {"ok": false, "message": msg}

static func _ok(msg: String, extra: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {"ok": true, "message": msg}
	out.merge(extra, true)
	return out

static func _blank() -> Dictionary:
	return {"exchange": {}, "shown": false, "photo": false}

static func _blank_memory() -> Dictionary:
	return {"memento": {}, "collage": []}

static func _commit(record: Dictionary, work: Dictionary) -> void:
	record.clear()
	record.merge(work, true)

static func _gate(phase: String) -> String:
	if phase == "upcoming":
		return "望安風鈴交換日還沒到，秋 11 日傍晚小栗會來提醒。"
	if phase == "invite":
		return "小栗說：明天（秋 12 日）早上九點，帶件手作到渡口交換桌。"
	if phase == "closed":
		return "攤位已經收了，補玩日再來吧。"
	return ""

## 取得年度對齊後的工作副本；跨年時清空當年進度，保留終身手帳。
static func _prepare(record: Dictionary, year: int) -> Dictionary:
	if record.is_empty():
		return {"work": {"year": year, "players": {}, "memories": {}}}
	if int(record["year"]) > year:
		return {"error": "風鈴紀錄的年份比現在還新，無法使用。"}
	var work: Dictionary = record.duplicate(true)
	if int(work["year"]) < year:
		work["year"] = year
		work["players"] = {}
	return {"work": work}

static func _exchange(work: Dictionary, actor: String, st: Dictionary, year: int, arg: String) -> Dictionary:
	var parts: PackedStringArray = arg.split(":")
	if parts.size() != 2 or parts[0] == "" or parts[1] == "":
		return _fail("請選一位居民和一種風鈴樣式，例如 xiaoli:shell。")
	var guest: String = parts[0]
	var style: String = parts[1]
	if not (guest in guests_for(year)):
		return _fail("今年交換桌邊沒有這位居民。")
	if not (style in STYLES):
		return _fail("沒有這種風鈴樣式。")
	if not (st["exchange"] as Dictionary).is_empty():
		return _fail("今年已經換過風鈴了，明年再來。")
	var entry: Dictionary = {"year": year, "guest": guest, "style": style, "topic": topic_for(year)}
	st["exchange"] = entry
	var memories: Dictionary = work["memories"]
	var mem: Dictionary = memories[actor] if memories.has(actor) else _blank_memory()
	var first: bool = (mem["memento"] as Dictionary).is_empty()
	if first:
		mem["memento"] = entry.duplicate(true)
	memories[actor] = mem
	var msg: String = "你和%s換了一只%s風鈴，聽到一段「%s」的往事。" % [GUEST_NAMES[guest], STYLE_NAMES[style], TOPICS[topic_for(year)]]
	if first:
		msg += " 這件風鈴記進手帳裡了。"
	var extra: Dictionary = {"first_memento": first}
	if MATERIALS.has(style):
		extra["consume"] = String(MATERIALS[style])
	return _ok(msg, extra)

static func _photo(work: Dictionary, actor: String, st: Dictionary, year: int, arg: String) -> Dictionary:
	if not (arg in guests_for(year)):
		return _fail("請選一位今年來交換的居民合照。")
	if not bool(st["shown"]):
		return _fail("看過棧橋上的風鈴演出，才能合照。")
	if bool(st["photo"]):
		return _fail("今年的合照已經收進手帳了。")
	var memories: Dictionary = work["memories"]
	var mem: Dictionary = memories[actor] if memories.has(actor) else _blank_memory()
	var col: Array = mem["collage"]
	if col.size() >= MAX_COLLAGE:
		return _fail("手帳的合照放滿了。")
	col.append({"year": year, "guest": arg})
	memories[actor] = mem
	st["photo"] = true
	return _ok("和%s在棧橋前合照，收進手帳了。" % GUEST_NAMES[arg])

static func apply(record: Dictionary, actor: String, verb: String, time: float, arg: String = "") -> Dictionary:
	if not valid(record):
		return _fail("風鈴紀錄損壞，暫時無法使用。")
	if not _actor_ok(actor):
		return _fail("身分不正確。")
	if not (verb in VERBS):
		return _fail("沒有這個動作。")
	var cal: Dictionary = calendar(time)
	var phase: String = cal["phase"]
	var year: int = int(cal["year"])
	var p: Dictionary = _prepare(record, year)
	if p.has("error"):
		return _fail(str(p["error"]))
	var work: Dictionary = p["work"]
	var players: Dictionary = work["players"]
	var st: Dictionary = players[actor] if players.has(actor) else _blank()
	var res: Dictionary = {}
	match verb:
		"exchange":
			if not _exchange_ready(phase):
				return _fail(_gate(phase))
			res = _exchange(work, actor, st, year, arg)
		"show":
			if arg != "":
				return _fail("看演出不需要參數。")
			if not _show_ready(phase, time):
				if phase == "open":
					return _fail("傍晚六點居民才會把風鈴掛上棧橋。" if _minute(time) < float(SHOW_MINUTE) else "攤位收了，演出結束了。")
				return _fail(_gate(phase))
			if bool(st["shown"]):
				res = _ok("風鈴在棧橋上再響一次。")
			else:
				st["shown"] = true
				res = _ok("居民把風鈴掛上棧橋，風一來，叮叮咚咚一起響。")
		_:
			if not _photo_ready(phase):
				return _fail(_gate(phase))
			res = _photo(work, actor, st, year, arg)
	if not bool(res["ok"]):
		return res
	players[actor] = st
	if not valid(work):
		return _fail("交換桌已經滿了，請稍後再來。")
	_commit(record, work)
	return res

# ---------- 檢視（只含本人資料） ----------

static func view(record: Dictionary, actor: String, time: float) -> Dictionary:
	var cal: Dictionary = calendar(time)
	var phase: String = cal["phase"]
	var year: int = int(cal["year"])
	var out: Dictionary = {"phase": phase, "year": year, "guests": guests_for(year), "styles": STYLES.duplicate(),
		"can_exchange": _exchange_ready(phase), "can_show": _show_ready(phase, time), "photo": false,
		"shown": false, "exchange": {}, "memento": {}, "collage": []}
	if not valid(record) or record.is_empty() or not _actor_ok(actor):
		return out
	var players: Dictionary = record["players"]
	if int(record["year"]) == year and players.has(actor):
		var st: Dictionary = players[actor]
		out["shown"] = bool(st["shown"])
		out["exchange"] = _norm_entry(st["exchange"])
		out["can_exchange"] = bool(out["can_exchange"]) and (st["exchange"] as Dictionary).is_empty()
		out["photo"] = _photo_ready(phase) and bool(st["shown"]) and not bool(st["photo"])
	var memories: Dictionary = record["memories"]
	if memories.has(actor):
		var m: Dictionary = memories[actor]
		out["memento"] = _norm_entry(m["memento"])
		var col: Array = []
		for pd in (m["collage"] as Array):
			col.append({"year": int((pd as Dictionary)["year"]), "guest": String((pd as Dictionary)["guest"])})
		out["collage"] = col
	return out

## 紀錄重載後數字可能是浮點；對外一律整數。
static func _norm_entry(e: Dictionary) -> Dictionary:
	if e.is_empty():
		return {}
	return {"year": int(e["year"]), "guest": String(e["guest"]), "style": String(e["style"]), "topic": int(e["topic"])}
