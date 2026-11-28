extends RefCounted
## 計畫第 19 章「冬至・暖灶湯圓」的純規則模組。場景為擬制的渡口暖灶，內容原創。
## 純函式：不做 IO、不用隨機、不讀系統時鐘，只依賴 Weather 的曆法（每季 14 天，一年 56 天）。
##
## 曆法（0 起算的年內日 doy）：冬 1 日 = doy 42。
##   upcoming：年初到冬 6 日；invite：冬 7 日（doy 48，收到邀請）；
##   open：冬 8–10 日（doy 49–51）正場；replay：冬 11–14 日（doy 52–55）補辦，到年底為止。
## 流程（一鍋湯圓）：
##   join 到灶台領現場免費食材（只是旗標，不動背包；已加入再按無害）。
##   roll:red / roll:white 搓一顆紅或白湯圓，各兩顆湊成一鍋；超過一律拒絕。
##   boil 紅白各兩顆後下鍋，從權威時間（無條件進位到整數分鐘）起煮滿 6 分鐘。
##   scoop 湯圓浮起後才能撈，撈起得 3 碗。
##   gift:xiaoli / gift:milu / gift:aru 每位居民一碗、各送一次，每次用掉一碗。
##   claim 領花紋湯碗（一生一次，任何日期都能領，未領的資格跨年保留）。
## 正場的走動送碗（只在 open 期、共用鍋 serving 時）：
##   take:<居民> 從灶台端起一碗、預訂這位居民（不扣碗、不算送出、不算動手、不給獎）。
##     每人最多端一碗；同一位居民只能被一人預訂；已送過的居民不能預訂；
##     剩下的碗數必須多於已被端著的碗數。
##   put_back 把自己端著的那碗放回灶台，只解除預訂，不扣碗。
##   deliver:<居民> 必須正好是自己預訂的居民；扣一碗、記入 served、清除預訂，
##     並和 gift 一樣把該鍋所有動手的人（含送碗的人）記入 earned。
##   直接 gift 不能送給已被預訂的居民，也不能動用被端著的碗。
##   預訂存在共用鍋的可選欄位 batch.carriers = {玩家: 居民}（只在伺服器；空時省略此鍵，
##     所以舊存檔與新存檔的鍋形狀相同）；bowls 仍是「還沒送出」的碗數（含被端著的）。
##   補辦期與跨年：不顯示任何預訂，也不能 take / put_back / deliver；隔年共用鍋重置為空。
## 正場：全場共用一鍋（record.batch），不同的已加入玩家都能搓、煮、撈、送。
## 補辦：每人自己的一鍋（players[id].batch），可單人完成，絕不寫入共用鍋。
## 紀念品資格：每次送出一碗時，該鍋所有「實際動手的人」（搓、煮、撈、送任一項，記在 cooks）
##   若還沒得過就記入 earned；只加入不動手的旁觀者不算。之後送下一碗時，新加入動手的人也會得到。
## 紀錄（由世界儲存，含身分，只在伺服器）：fresh() 為空字典；非空時恰有五個鍵
##   year、players、batch、earned、claimed。數值一律以浮點數儲存，JSON 重載前後一致。
##   玩家狀態恰有 joined，另可選 batch（補辦期個人鍋，不會有 carriers）。
## 跨年：清空 players 與共用鍋，保留 earned / claimed。
## 任何失敗都在副本上檢查完畢才寫入；失敗時紀錄原封不動。view 與 apply 結果不含任何玩家身分。

const Weather := preload("res://scripts/weather.gd")

const KEY := "winter_solstice"
const VIEW_KEY := "own_winter_solstice"
const ACTION := "winter_solstice"
const KEEPSAKE := "solstice_pattern_bowl"
const KEEPSAKE_NAME := "花紋湯碗"
const RESIDENTS := {"xiaoli": "小栗", "milu": "米露", "aru": "阿榆"}
const ACTIONS := ["join", "roll", "boil", "scoop", "gift", "claim", "restart", "take", "put_back", "deliver"]
const CARRY_ACTIONS := ["take", "put_back", "deliver"]

const COLORS := {"red": "紅", "white": "白"}
const PER_COLOR := 2
const BOIL_MINUTES := 6
const BOWLS := 3
const STAGES := ["idle", "dough", "boiling", "floating", "serving"]

## 與 Weather.DAYS_PER_SEASON(14) × 4 季一致；測試會核對。
const YEAR_DAYS := 56
const INVITE_DAY := 48
const OPEN_FIRST := 49
const OPEN_LAST := 51

const MAX_WHOLE := 1.0e12
const MAX_ACTOR_LEN := 128
const MAX_PLAYERS := 4096
const MAX_LIFETIME := 65536
const RECORD_KEYS := ["year", "players", "batch", "earned", "claimed"]
const BATCH_KEYS := ["red", "white", "start", "scooped", "bowls", "served", "cooks"]
const CARRIERS := "carriers"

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

static func _in_range(v: Variant, lo: float, hi: float) -> bool:
	return _whole(v) and float(v) >= lo and float(v) <= hi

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

## 一鍋湯圓：{red, white, start(-1 = 未下鍋), scooped, bowls(剩幾碗), served(已送的居民), cooks(動手的人)}，
## 另可選 carriers（{玩家: 預訂的居民}）。
static func _valid_batch(v: Variant) -> bool:
	if not (v is Dictionary):
		return false
	var b: Dictionary = v
	var extra: int = 1 if b.has(CARRIERS) else 0
	if b.size() != BATCH_KEYS.size() + extra:
		return false
	for k in BATCH_KEYS:
		if not b.has(k):
			return false
	if not _in_range(b["red"], 0.0, PER_COLOR) or not _in_range(b["white"], 0.0, PER_COLOR):
		return false
	if not _in_range(b["start"], -1.0, MAX_WHOLE):
		return false
	if not (b["scooped"] is bool):
		return false
	if not _in_range(b["bowls"], 0.0, BOWLS):
		return false
	if not (b["served"] is Array):
		return false
	var served: Array = b["served"]
	if served.size() > BOWLS:
		return false
	var seen: Dictionary = {}
	for r in served:
		if not (r is String) or not RESIDENTS.has(r) or seen.has(r):
			return false
		seen[r] = true
	var cooks: Variant = _id_set(b["cooks"], MAX_PLAYERS)
	if typeof(cooks) != TYPE_DICTIONARY:
		return false
	var rolled: int = int(b["red"]) + int(b["white"])
	var boiling: bool = float(b["start"]) >= 0.0
	if boiling and (int(b["red"]) != PER_COLOR or int(b["white"]) != PER_COLOR):
		return false
	if bool(b["scooped"]):
		if not boiling or int(b["bowls"]) + served.size() != BOWLS:
			return false
	elif int(b["bowls"]) != 0 or not served.is_empty():
		return false
	if rolled == 0 and not (cooks as Dictionary).is_empty():
		return false
	if rolled > 0 and (cooks as Dictionary).is_empty():
		return false
	if extra == 1 and not _valid_carriers(b):
		return false
	return true

## carriers：字典；鍵是合法身分，值是不重複、尚未送出的居民；只在已撈起時存在，數量不超過剩餘碗數。
static func _valid_carriers(b: Dictionary) -> bool:
	if not (b[CARRIERS] is Dictionary):
		return false
	var cs: Dictionary = b[CARRIERS]
	if cs.is_empty():
		return true
	if not bool(b["scooped"]) or cs.size() > int(b["bowls"]):
		return false
	var served: Array = b["served"]
	var seen: Dictionary = {}
	for id in cs:
		if not _actor_ok(id):
			return false
		var r: Variant = cs[id]
		if not (r is String) or not RESIDENTS.has(r) or seen.has(r) or served.has(r):
			return false
		seen[r] = true
	return true

## 已送出過的鍋：所有動手的人都必須已記入 earned 或 claimed。
static func _batch_consistent(b: Dictionary, earned: Dictionary, claimed: Dictionary) -> bool:
	if (b["served"] as Array).is_empty():
		return true
	for id in b["cooks"]:
		if not (earned.has(id) or claimed.has(id)):
			return false
	return true

static func _valid_state(id: String, v: Variant) -> bool:
	if not (v is Dictionary):
		return false
	var s: Dictionary = v
	if not s.has("joined") or not (s["joined"] is bool):
		return false
	if s.has("batch"):
		if s.size() != 2 or not bool(s["joined"]) or not _valid_batch(s["batch"]):
			return false
		# 走動送碗只屬於正場共用鍋。
		if (s["batch"] as Dictionary).has(CARRIERS):
			return false
		# 個人鍋只會有自己動手。
		for c in s["batch"]["cooks"]:
			if c != id:
				return false
	elif s.size() != 1:
		return false
	return true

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
	if not _in_range(d["year"], 1.0, MAX_WHOLE):
		return false
	if not (d["players"] is Dictionary):
		return false
	var players: Dictionary = d["players"]
	if players.size() > MAX_PLAYERS:
		return false
	var earned: Variant = _id_set(d["earned"], MAX_LIFETIME)
	var claimed: Variant = _id_set(d["claimed"], MAX_LIFETIME)
	if typeof(earned) != TYPE_DICTIONARY or typeof(claimed) != TYPE_DICTIONARY:
		return false
	for e in earned:
		if (claimed as Dictionary).has(e):
			return false
	for id in players:
		if not _actor_ok(id) or not _valid_state(id, players[id]):
			return false
		var st: Dictionary = players[id]
		if st.has("batch") and not _batch_consistent(st["batch"], earned, claimed):
			return false
	if not _valid_batch(d["batch"]):
		return false
	var shared: Dictionary = d["batch"]
	for c in shared["cooks"]:
		if not players.has(c) or not bool(players[c]["joined"]):
			return false
	# 端碗的人必須是已加入的玩家；端著還不算動手，不要求在 cooks / earned 裡。
	for c in _carriers(shared):
		if not players.has(c) or not bool(players[c]["joined"]):
			return false
	return _batch_consistent(shared, earned, claimed)

# ---------- 內部 ----------

static func _fail(msg: String, extra: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {"ok": false, "message": msg, "reward": false}
	out.merge(extra, true)
	return out

static func _ok(msg: String, extra: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {"ok": true, "message": msg, "reward": false}
	out.merge(extra, true)
	return out

static func _idle_batch() -> Dictionary:
	return {"red": 0.0, "white": 0.0, "start": -1.0, "scooped": false, "bowls": 0.0, "served": [], "cooks": []}

static func _commit(record: Dictionary, work: Dictionary) -> void:
	record.clear()
	record.merge(work, true)

static func _phase_gate(phase: String) -> String:
	if phase == "upcoming":
		return "冬至暖灶還沒開始，冬 7 日會收到邀請。"
	if phase == "invite":
		return "邀請收到了！冬 8 日到渡口暖灶一起搓湯圓吧。"
	return ""

## 取得年度對齊後的工作副本；跨年時清空玩家進度與共用鍋，保留 earned / claimed。
static func _prepare(record: Dictionary, cal: Dictionary) -> Dictionary:
	if record.is_empty():
		return {"work": {"year": float(cal["year"]), "players": {}, "batch": _idle_batch(), "earned": [], "claimed": []}}
	if int(record["year"]) > int(cal["year"]):
		return {"error": "冬至紀錄的年份比現在還新，無法使用。"}
	var work: Dictionary = record.duplicate(true)
	if int(work["year"]) < int(cal["year"]):
		work["year"] = float(cal["year"])
		work["players"] = {}
		work["batch"] = _idle_batch()
	return {"work": work}

## 對外的鍋子狀態（不含身分）。
static func _status(raw: Variant, time: float) -> Dictionary:
	var out: Dictionary = {"stage": "idle", "red": 0, "white": 0, "minutes": 0, "served": [], "bowls": 0}
	if not _valid_batch(raw):
		return out
	var b: Dictionary = raw
	out["red"] = int(b["red"])
	out["white"] = int(b["white"])
	out["bowls"] = int(b["bowls"])
	var served: Array = []
	for r in b["served"]:
		served.append(String(r))
	out["served"] = served
	if bool(b["scooped"]):
		out["stage"] = "serving"
	elif float(b["start"]) >= 0.0:
		var left: float = float(b["start"]) + float(BOIL_MINUTES) - Weather.safe_time(time)
		if left > 0.0:
			out["stage"] = "boiling"
			out["minutes"] = int(ceilf(minf(left, float(BOIL_MINUTES))))
		else:
			out["stage"] = "floating"
	elif int(b["red"]) + int(b["white"]) > 0:
		out["stage"] = "dough"
	return out

static func _add_cook(b: Dictionary, actor: String) -> void:
	var cooks: Array = b["cooks"]
	if not cooks.has(actor):
		cooks.append(actor)

## 已驗證鍋的預訂（沒有時回傳空字典，不掛回鍋上）。
static func _carriers(b: Dictionary) -> Dictionary:
	if b.has(CARRIERS) and b[CARRIERS] is Dictionary:
		return b[CARRIERS]
	return {}

static func _reserved(cs: Dictionary, resident: String) -> bool:
	for id in cs:
		if String(cs[id]) == resident:
			return true
	return false

## 設定或清除（dest == ""）某人的預訂；清空後移除 carriers 鍵，保持舊存檔形狀。
static func _set_carry(b: Dictionary, actor: String, dest: String) -> void:
	var cs: Dictionary = _carriers(b).duplicate()
	if dest == "":
		cs.erase(actor)
	else:
		cs[actor] = dest
	if cs.is_empty():
		b.erase(CARRIERS)
	else:
		b[CARRIERS] = cs

## 對外的走動送碗狀態（不含身分）：自己端著哪位居民的碗、全場被預訂的居民（固定順序）。
static func _carry_fields(b: Variant, actor: String) -> Dictionary:
	var out: Dictionary = {"carrying": "", "carried_destinations": []}
	if not (b is Dictionary):
		return out
	var cs: Dictionary = _carriers(b)
	if actor != "" and cs.has(actor):
		out["carrying"] = String(cs[actor])
	var dests: Array = []
	for r in RESIDENTS:
		if _reserved(cs, r):
			dests.append(String(r))
	out["carried_destinations"] = dests
	return out

## 送出一碗（gift / deliver 共用）：扣碗、記 served、記動手，並給該鍋所有動手的人資格。
## 回傳 actor 是否因此第一次取得資格。
static func _serve(work: Dictionary, b: Dictionary, actor: String, resident: String) -> bool:
	var now_earned: bool = false
	b["bowls"] = float(int(b["bowls"]) - 1)
	(b["served"] as Array).append(resident)
	_add_cook(b, actor)
	var earned: Array = work["earned"]
	var claimed: Array = work["claimed"]
	for c in b["cooks"]:
		if not earned.has(c) and not claimed.has(c):
			earned.append(c)
			if c == actor:
				now_earned = true
	return now_earned

static func _claim(record: Dictionary, actor: String, arg: String) -> Dictionary:
	if arg != "":
		return _fail("領取不需要參數。")
	if record.is_empty():
		return _fail("還沒有可領的%s。" % KEEPSAKE_NAME)
	if (record["claimed"] as Array).has(actor):
		return _fail("%s已經領過了。" % KEEPSAKE_NAME)
	if not (record["earned"] as Array).has(actor):
		return _fail("一起煮湯圓並送出一碗後，才能領%s。" % KEEPSAKE_NAME)
	var work: Dictionary = record.duplicate(true)
	(work["earned"] as Array).erase(actor)
	(work["claimed"] as Array).append(actor)
	if not valid(work):
		return _fail("冬至紀錄已滿，暫時無法領取。")
	_commit(record, work)
	return {"ok": true, "message": "領到%s！可以擺在家裡。" % KEEPSAKE_NAME, "reward": true, "keepsake": KEEPSAKE}

static func apply(record: Dictionary, actor: String, kind: String, time: float, arg: String = "") -> Dictionary:
	if not valid(record):
		return _fail("冬至紀錄損壞，暫時無法使用。")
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
	var open: bool = phase == "open"
	var st: Dictionary = players[actor] if players.has(actor) else {"joined": false}
	var now_earned: bool = false
	var res: Dictionary = {}
	if kind == "join":
		if arg != "":
			return _fail("加入不需要參數。")
		if bool(st["joined"]):
			res = _ok("你已經在灶台旁了，糯米糰和紅白色粉都在籃子裡。", {"rejoined": true})
		else:
			st["joined"] = true
			if open:
				res = _ok("灶台阿姨遞來一籃糯米糰。紅白各搓兩顆，就能湊成一鍋。", {"rejoined": false})
			else:
				res = _ok("補辦的小灶為你生好火了，現場食材免費取用。", {"rejoined": false})
		players[actor] = st
	else:
		if not bool(st["joined"]):
			return _fail("先到灶台加入，領現場食材。")
		if kind in CARRY_ACTIONS and not open:
			return _fail("補辦是自己的小灶，不用端著走，直接把湯圓送給居民就好。")
		# 正場用共用鍋；補辦期只用自己的鍋。
		var b: Dictionary
		if open:
			b = work["batch"]
		elif st.has("batch"):
			b = st["batch"]
		else:
			b = _idle_batch()
		var stat: Dictionary = _status(b, time)
		var stage: String = stat["stage"]
		match kind:
			"roll":
				if not COLORS.has(arg):
					return _fail("請選要搓紅湯圓還是白湯圓。")
				if stage != "idle" and stage != "dough":
					return _fail("這鍋已經下鍋了，不能再加湯圓。")
				if int(b[arg]) >= PER_COLOR:
					return _fail("%s湯圓已經有 %d 顆了，一鍋只要 %d 顆。" % [COLORS[arg], PER_COLOR, PER_COLOR])
				b[arg] = float(int(b[arg]) + 1)
				_add_cook(b, actor)
				res = _ok("搓好一顆%s湯圓（紅 %d／%d、白 %d／%d）。" % [COLORS[arg], int(b["red"]), PER_COLOR, int(b["white"]), PER_COLOR])
			"boil":
				if arg != "":
					return _fail("下鍋不需要參數。")
				if stage == "boiling":
					return _fail("湯圓已經在鍋裡煮了，還要 %d 分鐘。" % int(stat["minutes"]))
				if stage == "floating" or stage == "serving":
					return _fail("這鍋湯圓已經煮好了。")
				if int(b["red"]) < PER_COLOR or int(b["white"]) < PER_COLOR:
					return _fail("紅白湯圓各要 %d 顆才能下鍋（現在紅 %d、白 %d）。" % [PER_COLOR, int(b["red"]), int(b["white"])])
				# 下鍋時間取整數分鐘並無條件進位，確保至少煮滿 6 分鐘。
				var start: float = ceilf(Weather.safe_time(time))
				if start > MAX_WHOLE - float(BOIL_MINUTES):
					return _fail("現在沒辦法使用灶台。")
				b["start"] = start
				_add_cook(b, actor)
				res = _ok("湯圓下鍋了，%d 分鐘後就會浮起來。" % BOIL_MINUTES)
			"scoop":
				if arg != "":
					return _fail("撈湯圓不需要參數。")
				if stage == "idle" or stage == "dough":
					return _fail("鍋裡還沒有湯圓，先搓好下鍋吧。")
				if stage == "boiling":
					return _fail("湯圓還沒浮起來，再等 %d 分鐘。" % int(stat["minutes"]))
				if stage == "serving":
					return _fail("這鍋湯圓已經撈起來了。")
				b["scooped"] = true
				b["bowls"] = float(BOWLS)
				_add_cook(b, actor)
				res = _ok("湯圓浮起來了！撈成 %d 碗，熱騰騰的。" % BOWLS)
			"restart":
				if arg != "" or stage != "serving" or int(b["bowls"]) > 0 or not _carriers(b).is_empty():
					return _fail("這鍋湯圓送完後，就可以再煮一鍋。")
				b = _idle_batch()
				res = _ok("洗好鍋了。想幫忙的島民可以接著搓紅白湯圓。")
			"take":
				if not RESIDENTS.has(arg):
					return _fail("請選要把這碗湯圓端給哪位居民。")
				if stage != "serving":
					return _fail("先把湯圓撈起來盛碗，才能端去送。")
				var cs: Dictionary = _carriers(b)
				if cs.has(actor):
					return _fail("你手上已經端著要給%s的那碗了。" % RESIDENTS[String(cs[actor])])
				if (b["served"] as Array).has(arg):
					return _fail("已經送給%s一碗了。" % RESIDENTS[arg])
				if _reserved(cs, arg):
					return _fail("已經有人端著要給%s的那碗了。" % RESIDENTS[arg])
				if int(b["bowls"]) <= cs.size():
					return _fail("灶台上沒有空著的湯圓了。")
				_set_carry(b, actor, arg)
				res = _ok("小心端起一碗熱湯圓，走去送給%s吧。" % RESIDENTS[arg])
			"put_back":
				if arg != "":
					return _fail("放回不需要參數。")
				var cs: Dictionary = _carriers(b)
				if not cs.has(actor):
					return _fail("你手上沒有端著湯圓。")
				var dest: String = String(cs[actor])
				_set_carry(b, actor, "")
				res = _ok("把要給%s的那碗湯圓放回灶台。" % RESIDENTS.get(dest, "居民"))
			"deliver":
				if not RESIDENTS.has(arg):
					return _fail("請選要把湯圓交給哪位居民。")
				var cs: Dictionary = _carriers(b)
				if not cs.has(actor):
					return _fail("先從灶台端起一碗湯圓。")
				if String(cs[actor]) != arg:
					return _fail("你端的是要給%s的那碗，不是給%s的。" % [RESIDENTS[String(cs[actor])], RESIDENTS[arg]])
				if stage != "serving" or (b["served"] as Array).has(arg) or int(b["bowls"]) <= 0:
					return _fail("這碗湯圓已經送不出去了。")
				_set_carry(b, actor, "")
				now_earned = _serve(work, b, actor, arg)
				res = _ok("把熱湯圓交給%s，%s捧著碗笑了。" % [RESIDENTS[arg], RESIDENTS[arg]])
			"gift":
				if not RESIDENTS.has(arg):
					return _fail("請選一位想送湯圓的居民。")
				if stage != "serving":
					return _fail("先把湯圓撈起來盛碗，才能送出。")
				if (b["served"] as Array).has(arg):
					return _fail("已經送給%s一碗了。" % RESIDENTS[arg])
				var cs: Dictionary = _carriers(b)
				if _reserved(cs, arg):
					return _fail("有人正端著要給%s的湯圓。" % RESIDENTS[arg])
				if int(b["bowls"]) <= 0:
					return _fail("湯圓已經送完了。")
				if int(b["bowls"]) <= cs.size():
					return _fail("剩下的湯圓都有人端著了。")
				now_earned = _serve(work, b, actor, arg)
				res = _ok("把一碗湯圓送給%s，%s捧著碗笑了。" % [RESIDENTS[arg], RESIDENTS[arg]])
			_:
				return _fail("沒有這個動作。")
		if open:
			work["batch"] = b
		else:
			st["batch"] = b
		players[actor] = st
		res["batch"] = _status(b, time)
		# 補辦期的結果一律不顯示走動送碗（共用鍋的預訂不外洩）。
		var carry_src: Variant = null
		if open:
			carry_src = b
		res.merge(_carry_fields(carry_src, actor), true)
	if not valid(work):
		return _fail("灶台已經擠滿了，請稍後再來。")
	_commit(record, work)
	res["earned_now"] = now_earned
	if now_earned:
		res["message"] = String(res["message"]) + " 可以領%s了。" % KEEPSAKE_NAME
	return res

# ---------- 檢視（不含任何玩家身分） ----------

static func view(record: Dictionary, actor: String, time: float) -> Dictionary:
	var cal: Dictionary = calendar(time)
	var out: Dictionary = {"calendar": cal, "joined": false, "contributed": false, "earned": false,
		"claimed": false, "batch": _status(null, time), "carrying": "", "carried_destinations": []}
	if not valid(record) or record.is_empty():
		return out
	var current: bool = int(record["year"]) == int(cal["year"])
	var phase: String = cal["phase"]
	var aok: bool = _actor_ok(actor)
	var b: Variant = null
	if current and phase == "open":
		b = record["batch"]
		# 走動送碗只在正場顯示；補辦期與跨年後一律隱藏。
		out.merge(_carry_fields(b, actor if aok else ""), true)
	var players: Dictionary = record["players"]
	if current and aok and players.has(actor):
		var st: Dictionary = players[actor]
		out["joined"] = bool(st["joined"])
		# 補辦期：只看自己的鍋，共用鍋與他人的鍋都不顯示。
		if phase == "replay" and st.has("batch"):
			b = st["batch"]
	if b != null:
		out["batch"] = _status(b, time)
		out["contributed"] = aok and ((b as Dictionary)["cooks"] as Array).has(actor)
	if aok:
		var claimed: bool = (record["claimed"] as Array).has(actor)
		out["claimed"] = claimed
		out["earned"] = claimed or (record["earned"] as Array).has(actor)
	return out
