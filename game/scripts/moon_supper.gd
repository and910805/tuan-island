extends RefCounted
## 計畫第 19 章「中秋・柚香月宴」的純規則模組。場景為擬制的望安渡口長桌，內容原創。
## 純函式：不做 IO、不用隨機、不讀系統時鐘，只依賴 Weather 的曆法（每季 14 天，一年 56 天）。
##
## 曆法（0 起算的年內日 doy）：秋 1 日 = doy 28。
##   upcoming：年初到秋 6 日；invite：秋 7 日（小栗送請帖）；
##   open：秋 8–10 日正場；replay：秋 11 日起到年底，可補辦（個人進度）。
## 流程：join 領現場免費食材（只是旗標，不動背包）→ pick 挑文旦（答錯可重挑）→ plate 擺果盤
##   → gift 送給一位居民（可改送）；view 看月升（不必先赴宴）→ finish 看完或略過。
##   送出果盤且收尾後即「已達成」，可 claim 領文旦果盤，每個身分一生一次；未領的資格跨年保留。
## 長桌人數 table_count：只計正場期間擺盤的不重複玩家，不透露是誰；補辦只影響個人進度。
## 紀錄（由世界儲存，含身分，只在伺服器）：fresh() 為空字典；非空時必有五個鍵
##   year、players、table、earned、claimed，另可選 oven（正場共用烤盤，第一次烤月餅才出現）。
##   每位玩家狀態必有六個鍵，另可選 oven（補辦期的個人烤盤）。舊紀錄沒有 oven 一樣有效。
##   JSON 重載會把整數變浮點，讀取一律以整數值判斷。
## 烤月餅（可選小活動，不影響果盤與紀念品，不扣也不發任何物品；現場材料免費）：
##   bake:sesame / bake:bean 需先赴宴，從權威時間起烤 8 分鐘；爐裡有東西時一律拒絕（先到先烤）。
##   serve_cakes 在烤好後由任何已赴宴的人端上桌（不必是烤的人），桌上月餅 +4、烤爐清空；重複端無害。
##   正場（秋 8–10）全場共用一個烤盤；補辦期（秋 11 起）每人用自己的烤盤，可單人完成，絕不進入共用烤盤。
##   跨年時兩種烤盤都清空。
## 任何失敗都在副本上檢查完畢才寫入；失敗時紀錄原封不動。view 不含任何身分字串。

const Weather := preload("res://scripts/weather.gd")

const KEY := "moon_supper"
const VIEW_KEY := "own_moon_supper"
const ACTION := "moon_supper"
const KEEPSAKE := "pomelo_platter"
const KEEPSAKE_NAME := "文旦果盤"
const GUESTS := {"xiaoli": "小栗", "milu": "米露", "aru": "阿榆"}
const ACTIONS := ["join", "pick", "plate", "gift", "view", "finish", "claim", "bake", "serve_cakes"]

## 月餅烤爐：口味、烘烤分鐘數（遊戲內分鐘，1 天 = 1440）、每盤端上桌的數量。
const FLAVORS := {"sesame": "芝麻", "bean": "豆沙"}
const BAKE_MINUTES := 8
const CAKES_PER_TRAY := 4
const MAX_SERVED := 65536
const OVEN_KEY := "oven"
const OVEN_KEYS := ["flavor", "start", "served"]
const OVEN_STAGES := ["idle", "baking", "ready"]

## 三顆文旦各有可分辨的線索；只有 yellow 是好文旦。
const PICKS := {
	"green": "深綠、摸起來還硬硬的",
	"yellow": "黃綠、拿起來沉甸甸",
	"gold": "金黃發亮、輕輕一按就軟",
}
const PICK_NAMES := {"green": "綠皮文旦", "yellow": "黃綠文旦", "gold": "金黃文旦"}
const CORRECT_PICK := "yellow"

## 與 Weather.DAYS_PER_SEASON(14) × 4 季一致；測試會核對。
const YEAR_DAYS := 56
const INVITE_DAY := 34
const OPEN_FIRST := 35
const OPEN_LAST := 37

const MAX_WHOLE := 1.0e12
const MAX_ACTOR_LEN := 128
const MAX_PLAYERS := 4096
const MAX_LIFETIME := 65536
const RECORD_KEYS := ["year", "players", "table", "earned", "claimed"]
const STATE_KEYS := ["joined", "picked", "plated", "guest", "viewing", "finished"]
const STATE_FLAGS := ["joined", "picked", "plated", "viewing", "finished"]

static func fresh() -> Dictionary:
	return {}

static func calendar(time: float) -> Dictionary:
	var d: float = Weather.day_index(time)
	var year: int = int(floor(d / float(YEAR_DAYS))) + 1
	var doy: int = int(fposmod(d, float(YEAR_DAYS)))
	var phase: String = "upcoming"
	if doy == INVITE_DAY:
		phase = "invite"
	elif doy >= OPEN_FIRST and doy <= OPEN_LAST:
		phase = "open"
	elif doy > OPEN_LAST:
		phase = "replay"
	return {"year": year, "day": doy, "phase": phase}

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

## 回傳 {身分: true} 集合；格式不對回傳 null。
static func _id_set(v: Variant, cap: int) -> Variant:
	if not (v is Array):
		return null
	var arr: Array = v
	if arr.size() > cap:
		return null
	var seen: Dictionary = {}
	for e in arr:
		if not _actor_ok(e) or seen.has(e):
			return null
		seen[e] = true
	return seen

## 烤盤：{flavor: ""|口味, start: 開烤的整數分鐘, served: 已端上桌的月餅數（4 的倍數）}。
static func _valid_oven(v: Variant) -> bool:
	if not (v is Dictionary):
		return false
	var o: Dictionary = v
	if o.size() != OVEN_KEYS.size():
		return false
	for k in OVEN_KEYS:
		if not o.has(k):
			return false
	if not (o["flavor"] is String):
		return false
	var f: String = o["flavor"]
	if f != "" and not FLAVORS.has(f):
		return false
	if not _whole(o["start"]) or float(o["start"]) < 0.0:
		return false
	if f == "" and float(o["start"]) != 0.0:
		return false
	if not _whole(o["served"]) or float(o["served"]) < 0.0 or float(o["served"]) > float(MAX_SERVED):
		return false
	if int(o["served"]) % CAKES_PER_TRAY != 0:
		return false
	return true

static func _valid_state(v: Variant) -> bool:
	if not (v is Dictionary):
		return false
	var s: Dictionary = v
	if s.has(OVEN_KEY):
		if s.size() != STATE_KEYS.size() + 1 or not _valid_oven(s[OVEN_KEY]):
			return false
		# 個人烤盤只能由已赴宴的人開始。
		if not (s.get("joined") is bool) or not bool(s["joined"]):
			return false
	elif s.size() != STATE_KEYS.size():
		return false
	for k in STATE_KEYS:
		if not s.has(k):
			return false
	for k in STATE_FLAGS:
		if not (s[k] is bool):
			return false
	if not (s["guest"] is String):
		return false
	var g: String = s["guest"]
	if g != "" and not GUESTS.has(g):
		return false
	if bool(s["picked"]) and not bool(s["joined"]):
		return false
	if bool(s["plated"]) and not bool(s["picked"]):
		return false
	if g != "" and not bool(s["plated"]):
		return false
	return true

static func valid(raw: Variant) -> bool:
	if not (raw is Dictionary):
		return false
	var d: Dictionary = raw
	if d.is_empty():
		return true
	if d.has(OVEN_KEY):
		if d.size() != RECORD_KEYS.size() + 1 or not _valid_oven(d[OVEN_KEY]):
			return false
	elif d.size() != RECORD_KEYS.size():
		return false
	for k in RECORD_KEYS:
		if not d.has(k):
			return false
	if not _whole(d["year"]) or int(d["year"]) < 1:
		return false
	if not (d["players"] is Dictionary):
		return false
	var players: Dictionary = d["players"]
	if players.size() > MAX_PLAYERS:
		return false
	var table: Variant = _id_set(d["table"], MAX_PLAYERS)
	var earned: Variant = _id_set(d["earned"], MAX_LIFETIME)
	var claimed: Variant = _id_set(d["claimed"], MAX_LIFETIME)
	if typeof(table) != TYPE_DICTIONARY or typeof(earned) != TYPE_DICTIONARY or typeof(claimed) != TYPE_DICTIONARY:
		return false
	for e in earned:
		if (claimed as Dictionary).has(e):
			return false
	for id in players:
		if not _actor_ok(id) or not _valid_state(players[id]):
			return false
		var st: Dictionary = players[id]
		# 送出且收尾的人一定已記入 earned 或 claimed。
		if String(st["guest"]) != "" and bool(st["finished"]) and not ((earned as Dictionary).has(id) or (claimed as Dictionary).has(id)):
			return false
	for id in table:
		if not players.has(id) or not bool(players[id]["plated"]):
			return false
	return true

# ---------- 內部 ----------

static func _fail(msg: String, extra: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {"ok": false, "message": msg, "reward": false}
	out.merge(extra, true)
	return out

static func _ok(msg: String, extra: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {"ok": true, "message": msg, "reward": false}
	out.merge(extra, true)
	return out

static func _blank() -> Dictionary:
	return {"joined": false, "picked": false, "plated": false, "guest": "", "viewing": false, "finished": false}

static func _commit(record: Dictionary, work: Dictionary) -> void:
	record.clear()
	record.merge(work, true)

static func _phase_gate(phase: String) -> String:
	if phase == "upcoming":
		return "中秋柚香月宴還沒開始，秋 7 日會收到請帖。"
	if phase == "invite":
		return "請帖收到了！秋 8 日傍晚到望安渡口長桌赴宴吧。"
	return ""

## 取得年度對齊後的工作副本；跨年時清空當年進度與長桌，保留 earned / claimed。
static func _prepare(record: Dictionary, cal: Dictionary) -> Dictionary:
	if record.is_empty():
		return {"work": {"year": int(cal["year"]), "players": {}, "table": [], "earned": [], "claimed": []}}
	if int(record["year"]) > int(cal["year"]):
		return {"error": "月宴紀錄的年份比現在還新，無法使用。"}
	var work: Dictionary = record.duplicate(true)
	if int(work["year"]) < int(cal["year"]):
		work["year"] = int(cal["year"])
		work["players"] = {}
		work["table"] = []
		work.erase(OVEN_KEY)
	return {"work": work}

static func _idle_oven() -> Dictionary:
	return {"flavor": "", "start": 0, "served": 0}

## 對外的烤爐狀態（不含身分）：stage、flavor、minutes（剩餘整數分鐘）、served。
static func _oven_status(raw: Variant, time: float) -> Dictionary:
	var out: Dictionary = {"stage": "idle", "flavor": "", "minutes": 0, "served": 0}
	if not _valid_oven(raw):
		return out
	var o: Dictionary = raw
	out["served"] = int(o["served"])
	var f: String = o["flavor"]
	if f == "":
		return out
	var now: float = floorf(Weather.safe_time(time))
	var left: float = clampf(float(o["start"]) + float(BAKE_MINUTES) - now, 0.0, float(BAKE_MINUTES))
	out["flavor"] = f
	out["minutes"] = int(left)
	out["stage"] = "baking" if left > 0.0 else "ready"
	return out

## 烤月餅：成功時回傳新烤盤；失敗時回傳 {"error": 訊息}。不改動傳入的字典。
static func _bake(oven: Dictionary, flavor: String, time: float) -> Dictionary:
	var stat: Dictionary = _oven_status(oven, time)
	if stat["stage"] == "baking":
		return {"error": "烤爐裡已經有一盤月餅在烤了，還要 %d 分鐘。" % int(stat["minutes"])}
	if stat["stage"] == "ready":
		return {"error": "烤好的月餅還在爐裡，先端上桌吧。"}
	# 開烤時間取整數分鐘並無條件進位，確保至少烤滿 8 分鐘。
	var start: float = ceilf(Weather.safe_time(time))
	if start > MAX_WHOLE - float(BAKE_MINUTES):
		return {"error": "現在沒辦法使用烤爐。"}
	var next: Dictionary = oven.duplicate(true)
	next["flavor"] = flavor
	next["start"] = int(start)
	return {"oven": next}

static func _claim(record: Dictionary, actor: String, arg: String) -> Dictionary:
	if arg != "":
		return _fail("領取不需要參數。")
	if record.is_empty():
		return _fail("還沒有可領的%s。" % KEEPSAKE_NAME)
	if (record["claimed"] as Array).has(actor):
		return _fail("%s已經領過了。" % KEEPSAKE_NAME)
	if not (record["earned"] as Array).has(actor):
		return _fail("把果盤送給居民，並看完或略過月升後，才能領%s。" % KEEPSAKE_NAME)
	var work: Dictionary = record.duplicate(true)
	(work["earned"] as Array).erase(actor)
	(work["claimed"] as Array).append(actor)
	if not valid(work):
		return _fail("月宴紀錄已滿，暫時無法領取。")
	_commit(record, work)
	return {"ok": true, "message": "領到%s！可以擺在家裡。" % KEEPSAKE_NAME, "reward": true, "keepsake": KEEPSAKE}

static func apply(record: Dictionary, actor: String, kind: String, time: float, arg: String = "") -> Dictionary:
	if not valid(record):
		return _fail("月宴紀錄損壞，暫時無法使用。")
	if not _actor_ok(actor):
		return _fail("身分不正確。")
	if not (kind in ACTIONS):
		return _fail("沒有這個動作。")
	if kind == "claim":
		return _claim(record, actor, arg)
	var cal: Dictionary = calendar(time)
	var phase: String = cal["phase"]
	var gate: String = _phase_gate(phase)
	if gate != "":
		return _fail(gate)
	var p: Dictionary = _prepare(record, cal)
	if p.has("error"):
		return _fail(str(p["error"]))
	var work: Dictionary = p["work"]
	var players: Dictionary = work["players"]
	var st: Dictionary = players[actor] if players.has(actor) else _blank()
	var open: bool = phase == "open"
	var res: Dictionary = {}
	match kind:
		"join":
			if arg != "":
				return _fail("赴宴不需要參數。")
			if bool(st["joined"]):
				res = _ok("你已經在長桌旁了，現場食材都在籃子裡。", {"rejoined": true})
			else:
				st["joined"] = true
				if open:
					res = _ok("麻豆柚農遞來一籃文旦。挑一顆放在今晚的長桌上吧。", {"rejoined": false})
				else:
					res = _ok("補辦的長桌為你擺好了，現場食材免費取用。先挑一顆好文旦吧。", {"rejoined": false})
		"pick":
			if not bool(st["joined"]):
				return _fail("先到長桌赴宴，領現場食材。")
			if bool(st["picked"]):
				return _fail("已經挑好文旦了。")
			if not PICKS.has(arg):
				return _fail("請選一顆文旦：綠皮、黃綠或金黃。")
			if arg != CORRECT_PICK:
				return _fail("這顆%s，不太對。柚農提醒：好文旦是%s。再挑一次吧。" % [PICKS[arg], PICKS[CORRECT_PICK]],
					{"correct": false})
			st["picked"] = true
			res = _ok("挑到好文旦了！%s，香氣正好。" % PICKS[CORRECT_PICK], {"correct": true})
		"plate":
			if arg != "":
				return _fail("擺盤不需要參數。")
			if not bool(st["picked"]):
				return _fail("先挑一顆好文旦再擺盤。")
			if bool(st["plated"]):
				return _fail("果盤已經擺好了。")
			st["plated"] = true
			var table: Array = work["table"]
			if open and not table.has(actor):
				table.append(actor)
			if open:
				res = _ok("果盤擺上長桌了，桌上又多了一份心意。", {"table_count": table.size()})
			else:
				res = _ok("果盤擺好了。接著選一位想邀請的居民吧。", {"table_count": 0})
		"gift":
			if not GUESTS.has(arg):
				return _fail("請選一位想邀請的居民。")
			if not bool(st["plated"]):
				return _fail("先擺好果盤再送出。")
			if String(st["guest"]) == arg:
				return _fail("已經送給%s了。" % GUESTS[arg])
			var resend: bool = String(st["guest"]) != ""
			st["guest"] = arg
			if resend:
				res = _ok("改把果盤送給%s，月升時%s會來赴席。" % [GUESTS[arg], GUESTS[arg]], {"guest": arg})
			else:
				res = _ok("把果盤送給%s，月升時%s會來赴席。" % [GUESTS[arg], GUESTS[arg]], {"guest": arg})
		"view":
			if arg != "":
				return _fail("賞月不需要參數。")
			if bool(st["viewing"]):
				res = _ok("月亮正在升起，桌燈一盞盞亮著。")
			else:
				st["viewing"] = true
				if bool(st["finished"]):
					res = _ok("再看一次月升。")
				else:
					res = _ok("主持人點起桌燈，月亮慢慢從海面升起。")
		"bake":
			if not FLAVORS.has(arg):
				return _fail("請選月餅口味：芝麻或豆沙。")
			if not bool(st["joined"]):
				return _fail("先到長桌赴宴，才能借用烤爐。")
			# 正場用共用烤盤；補辦期只用自己的烤盤。
			var holder: Dictionary = work if open else st
			var cur: Dictionary = holder[OVEN_KEY] if holder.has(OVEN_KEY) and holder[OVEN_KEY] is Dictionary else _idle_oven()
			var baked: Dictionary = _bake(cur, arg, time)
			if baked.has("error"):
				return _fail(str(baked["error"]))
			holder[OVEN_KEY] = baked["oven"]
			var where: String = "長桌邊的烤爐" if open else "你的小烤盤"
			res = _ok("把%s月餅放進%s，%d 分鐘後就烤好了。" % [FLAVORS[arg], where, BAKE_MINUTES],
				{"oven": _oven_status(baked["oven"], time)})
		"serve_cakes":
			if arg != "":
				return _fail("端月餅不需要參數。")
			if not bool(st["joined"]):
				return _fail("先到長桌赴宴，才能幫忙端月餅。")
			var holder: Dictionary = work if open else st
			var cur: Dictionary = holder[OVEN_KEY] if holder.has(OVEN_KEY) and holder[OVEN_KEY] is Dictionary else _idle_oven()
			var stat: Dictionary = _oven_status(cur, time)
			if stat["stage"] == "idle":
				if int(stat["served"]) <= 0:
					return _fail("烤爐是空的，先烤一盤月餅吧。")
				# 重複端（例如兩人同時按下）：不改紀錄，只回報桌上現況。
				res = _ok("月餅已經端上桌了。", {"already": true, "oven": stat})
			elif stat["stage"] == "baking":
				return _fail("月餅還要再烤 %d 分鐘。" % int(stat["minutes"]))
			else:
				var next: Dictionary = cur.duplicate(true)
				var flavor: String = next["flavor"]
				next["served"] = mini(int(next["served"]) + CAKES_PER_TRAY, MAX_SERVED)
				next["flavor"] = ""
				next["start"] = 0
				holder[OVEN_KEY] = next
				res = _ok("端出 %d 個%s月餅，擺上長桌。" % [CAKES_PER_TRAY, FLAVORS[flavor]],
					{"already": false, "oven": _oven_status(next, time)})
		_:
			if arg != "":
				return _fail("收尾不需要參數。")
			if bool(st["viewing"]):
				st["viewing"] = false
				st["finished"] = true
				res = _ok("月升看完了，回到渡口。", {"skipped": false})
			elif not bool(st["finished"]):
				st["finished"] = true
				res = _ok("略過月升演出，活動收尾完成。", {"skipped": true})
			else:
				return _fail("已經收尾了。")
	players[actor] = st
	var earned: Array = work["earned"]
	var claimed: Array = work["claimed"]
	var now_earned: bool = false
	if String(st["guest"]) != "" and bool(st["finished"]) and not earned.has(actor) and not claimed.has(actor):
		earned.append(actor)
		now_earned = true
	if not valid(work):
		return _fail("長桌已經坐滿了，請稍後再來。")
	_commit(record, work)
	res["earned_now"] = now_earned
	if now_earned:
		res["message"] = String(res["message"]) + " 可以領%s了。" % KEEPSAKE_NAME
	return res

# ---------- 檢視（不含任何身分字串） ----------

static func view(record: Dictionary, actor: String, time: float) -> Dictionary:
	var cal: Dictionary = calendar(time)
	var out: Dictionary = {"calendar": cal, "joined": false, "picked": false, "plated": false, "guest": "",
		"viewing": false, "finished": false, "earned": false, "claimed": false, "table_count": 0,
		"oven": _oven_status(null, time)}
	if not valid(record) or record.is_empty():
		return out
	var current: bool = int(record["year"]) == int(cal["year"])
	if current and String(cal["phase"]) == "open":
		out["table_count"] = (record["table"] as Array).size()
		# 正場：大家看同一個共用烤盤。
		out["oven"] = _oven_status(record.get(OVEN_KEY, null), time)
	if not _actor_ok(actor):
		return out
	var players: Dictionary = record["players"]
	if current and players.has(actor):
		var st: Dictionary = players[actor]
		for k in STATE_FLAGS:
			out[k] = bool(st[k])
		out["guest"] = String(st["guest"])
		# 補辦期：只看自己的烤盤，共用烤盤與他人烤盤都不顯示。
		if String(cal["phase"]) == "replay":
			out["oven"] = _oven_status(st.get(OVEN_KEY, null), time)
	var claimed: bool = (record["claimed"] as Array).has(actor)
	out["claimed"] = claimed
	out["earned"] = claimed or (record["earned"] as Array).has(actor)
	return out
