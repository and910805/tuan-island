extends RefCounted
## 計畫第 19 章原創活動「北門・鹽田鏡夜」的純規則模組（內容原創，北門鹽田為場景靈感）。
## 純函式：不做 IO、不用隨機、不讀系統時鐘；time 為遊戲分鐘（與 Weather 一致，1 天 = 1440）。
## 不動背包、不動既有曬鹽產線；唯一的獎勵是 claim 成功時回傳 reward=true 與 keepsake 標記。
##
## 玩法：三座鏡池（水位 0..4）從 START_LEVELS 開始，調到 TARGETS 全部一致即「全平衡」，
##   全平衡後須靜置 SETTLE_MINUTES 分鐘（以最後一次調整的權威時間起算；中途再調整就重新等待），
##   才能 watch 看鹽田映出的夜空。第一次成功 watch 時，記入觀看者以及本批次調整過水位的人。
##   watch 之後可 rewatch（不再記功）；任何已加入者可 restart 讓新一批人參與（earned/claimed 保留）。
## 天氣：晴天（model=false）用戶外公用鹽池，所有加入者共同操作同一組三座池；
##   雨天（model=true）在室內各自操作私人模型，互不影響。兩種紀錄並存，天氣切換不會遺失進度。
## 紀念品：每個身分一生只能領一次鏡面鹽盤；earned 後可之後再從工寮 claim（不受天氣、時間限制）。
##
## 紀錄（由世界儲存，含身分，只在伺服器）：fresh() 為空字典；非空時必有 earned、claimed，
##   可選 shared（公用鹽池）與 models（{身分: 私人模型}）。舊存檔沒有 models 或 shared 一樣有效。
##   每座盤面 board 恰有五鍵：levels[3]、joined[身分]、batch[身分]、since（整數分鐘）、watched(bool)。
##   JSON 重載會把整數變浮點，讀取一律以整數值判斷。
## 任何失敗都在副本上檢查完畢才寫入；失敗時紀錄原封不動。apply 結果與 view 不含任何身分字串。

const Weather := preload("res://scripts/weather.gd")

const KEY := "salt_mirror_night"
const VIEW_KEY := "own_salt_mirror_night"
const ACTION := "salt_mirror_night"
const KEEPSAKE := "salt_mirror_tray"
const KEEPSAKE_NAME := "鏡面鹽盤"
const ACTIONS := ["join", "adjust", "watch", "claim", "restart"]

const START_LEVELS := [0, 3, 1]
const TARGETS := [2, 1, 3]
const SETTLE_MINUTES := 5
const MIN_LEVEL := 0
const MAX_LEVEL := 4
const POOL_NAMES := ["西鏡池", "中鏡池", "東鏡池"]
const STAGES := ["idle", "tuning", "settling", "ready", "watched"]

const MAX_WHOLE := 1.0e12
const MAX_ACTOR_LEN := 128
const MAX_PLAYERS := 4096
const MAX_LIFETIME := 65536
const RECORD_REQUIRED := ["earned", "claimed"]
const RECORD_OPTIONAL := ["shared", "models"]
const BOARD_KEYS := ["levels", "joined", "batch", "since", "watched"]
const VIEW_KEYS := ["model", "joined", "earned", "claimed", "levels", "targets", "stage", "minutes"]

static func fresh() -> Dictionary:
	return {}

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

static func _int_levels(v: Array) -> Array:
	var out: Array = []
	for x in v:
		out.append(int(x))
	return out

static func _balanced(levels: Array) -> bool:
	for i in TARGETS.size():
		if int(levels[i]) != int(TARGETS[i]):
			return false
	return true

static func _at_start(levels: Array) -> bool:
	for i in START_LEVELS.size():
		if int(levels[i]) != int(START_LEVELS[i]):
			return false
	return true

## owner 非空時代表私人模型：加入者只能是 owner 本人。
static func _valid_board(v: Variant, owner: String) -> bool:
	if not (v is Dictionary):
		return false
	var b: Dictionary = v
	if b.size() != BOARD_KEYS.size():
		return false
	for k in BOARD_KEYS:
		if not b.has(k):
			return false
	if not (b["levels"] is Array):
		return false
	var levels: Array = b["levels"]
	if levels.size() != TARGETS.size():
		return false
	for x in levels:
		if not _whole(x) or float(x) < float(MIN_LEVEL) or float(x) > float(MAX_LEVEL):
			return false
	var joined: Variant = _id_set(b["joined"], MAX_PLAYERS)
	var batch: Variant = _id_set(b["batch"], MAX_PLAYERS)
	if typeof(joined) != TYPE_DICTIONARY or typeof(batch) != TYPE_DICTIONARY:
		return false
	var jd: Dictionary = joined
	var bd: Dictionary = batch
	if owner != "" and (jd.size() != 1 or not jd.has(owner)):
		return false
	for id in bd:
		if not jd.has(id):
			return false
	if not _whole(b["since"]) or float(b["since"]) < 0.0:
		return false
	if not (b["watched"] is bool):
		return false
	if bool(b["watched"]) and not _balanced(levels):
		return false
	# 水位只會因調整而改變；離開初始水位卻沒有調整者的批次不可能出現。
	if not _at_start(levels) and bd.is_empty():
		return false
	return true

static func valid(raw: Variant) -> bool:
	if not (raw is Dictionary):
		return false
	var d: Dictionary = raw
	if d.is_empty():
		return true
	for k in d:
		if not (k is String) or not (k in RECORD_REQUIRED or k in RECORD_OPTIONAL):
			return false
	for k in RECORD_REQUIRED:
		if not d.has(k):
			return false
	var earned: Variant = _id_set(d["earned"], MAX_LIFETIME)
	var claimed: Variant = _id_set(d["claimed"], MAX_LIFETIME)
	if typeof(earned) != TYPE_DICTIONARY or typeof(claimed) != TYPE_DICTIONARY:
		return false
	for e in earned:
		if (claimed as Dictionary).has(e):
			return false
	if d.has("shared") and not _valid_board(d["shared"], ""):
		return false
	if d.has("models"):
		if not (d["models"] is Dictionary):
			return false
		var models: Dictionary = d["models"]
		if models.size() > MAX_PLAYERS:
			return false
		for id in models:
			if not _actor_ok(id) or not _valid_board(models[id], id):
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

static func _commit(record: Dictionary, work: Dictionary) -> void:
	record.clear()
	record.merge(work, true)

static func _blank_board() -> Dictionary:
	return {"levels": START_LEVELS.duplicate(), "joined": [], "batch": [], "since": 0, "watched": false}

static func _now(time: float) -> float:
	return floorf(Weather.safe_time(time))

## 盤面對加入者的階段與剩餘靜置分鐘。
static func _status(board: Dictionary, time: float) -> Dictionary:
	if bool(board["watched"]):
		return {"stage": "watched", "minutes": 0}
	if not _balanced(board["levels"]):
		return {"stage": "tuning", "minutes": 0}
	var left: float = clampf(float(board["since"]) + float(SETTLE_MINUTES) - _now(time), 0.0, float(SETTLE_MINUTES))
	if left > 0.0:
		return {"stage": "settling", "minutes": int(left)}
	return {"stage": "ready", "minutes": 0}

## 解析 "池號:up|down"（池號 0..2，嚴格格式）；失敗回傳空字典。
static func _parse_adjust(arg: String) -> Dictionary:
	var parts: PackedStringArray = arg.split(":")
	if parts.size() != 2:
		return {}
	var pool: int = -1
	for i in TARGETS.size():
		if parts[0] == str(i):
			pool = i
	if pool < 0:
		return {}
	if parts[1] == "up":
		return {"pool": pool, "delta": 1}
	if parts[1] == "down":
		return {"pool": pool, "delta": -1}
	return {}

static func _progress_text(levels: Array) -> String:
	var off: int = 0
	for i in TARGETS.size():
		if int(levels[i]) != int(TARGETS[i]):
			off += 1
	if off == 0:
		return "三座鏡池全平衡了！靜置 %d 分鐘，等水面完全靜下來。" % SETTLE_MINUTES
	return "還有 %d 座鏡池的水位不對。" % off

static func _claim(record: Dictionary, actor: String, arg: String) -> Dictionary:
	if arg != "":
		return _fail("領取不需要參數。")
	if record.is_empty():
		return _fail("還沒有可領的%s。" % KEEPSAKE_NAME)
	if (record["claimed"] as Array).has(actor):
		return _fail("%s已經領過了。" % KEEPSAKE_NAME)
	if not (record["earned"] as Array).has(actor):
		return _fail("調好鏡池並看過鹽田鏡夜後，才能領%s。" % KEEPSAKE_NAME)
	var work: Dictionary = record.duplicate(true)
	(work["earned"] as Array).erase(actor)
	(work["claimed"] as Array).append(actor)
	if not valid(work):
		return _fail("鏡夜紀錄已滿，暫時無法領取。")
	_commit(record, work)
	return {"ok": true, "message": "領到%s！可以擺在家裡。" % KEEPSAKE_NAME, "reward": true, "keepsake": KEEPSAKE}

static func apply(record: Dictionary, actor: String, kind: String, time: float, model: bool, arg: String = "") -> Dictionary:
	if not valid(record):
		return _fail("鏡夜紀錄損壞，暫時無法使用。")
	if not _actor_ok(actor):
		return _fail("身分不正確。")
	if not (kind in ACTIONS):
		return _fail("沒有這個動作。")
	if kind == "claim":
		return _claim(record, actor, arg)
	var work: Dictionary = {"earned": [], "claimed": []} if record.is_empty() else record.duplicate(true)
	var board: Dictionary = {}
	var has_board: bool = false
	if model:
		if work.has("models") and (work["models"] as Dictionary).has(actor):
			board = work["models"][actor]
			has_board = true
	elif work.has("shared"):
		board = work["shared"]
		has_board = true
	var where: String = "室內鹽田模型" if model else "戶外鏡池"
	var joined: bool = has_board and (board["joined"] as Array).has(actor)
	var res: Dictionary = {}
	match kind:
		"join":
			if arg != "":
				return _fail("加入不需要參數。")
			if joined:
				return _ok("你已經在%s旁了。" % where, {"rejoined": true})
			if not has_board:
				board = _blank_board()
			(board["joined"] as Array).append(actor)
			if model:
				res = _ok("下雨了，到工寮裡的%s前。三座小池的水位由你自己調。" % where, {"rejoined": false})
			else:
				res = _ok("走到%s邊。三座鹽池由大家一起調，水位對了，夜空就會映在鹽田上。" % where, {"rejoined": false})
		"adjust":
			if not joined:
				return _fail("先加入%s，再調整水位。" % where)
			var step: Dictionary = _parse_adjust(arg)
			if step.is_empty():
				return _fail("請選一座鏡池（0 到 2）並選擇升高或降低。")
			if bool(board["watched"]):
				return _fail("這一批已經看過鏡夜了；想再調一次請先重新開始。")
			var levels: Array = _int_levels(board["levels"])
			var pool: int = step["pool"]
			var next: int = int(levels[pool]) + int(step["delta"])
			if next < MIN_LEVEL or next > MAX_LEVEL:
				return _fail("%s的水位已經到%s了。" % [POOL_NAMES[pool], "最高" if next > MAX_LEVEL else "最低"])
			var since: float = ceilf(Weather.safe_time(time))
			if since > MAX_WHOLE - float(SETTLE_MINUTES):
				return _fail("現在沒辦法調整水閘。")
			levels[pool] = next
			board["levels"] = levels
			board["since"] = int(since)
			if not (board["batch"] as Array).has(actor):
				(board["batch"] as Array).append(actor)
			var st: Dictionary = _status(board, time)
			res = _ok("%s水位調到 %d。%s" % [POOL_NAMES[pool], next, _progress_text(levels)],
				{"stage": st["stage"], "minutes": st["minutes"]})
		"watch":
			if arg != "":
				return _fail("觀看不需要參數。")
			if not joined:
				return _fail("先加入%s，再一起看鏡夜。" % where)
			var st: Dictionary = _status(board, time)
			if st["stage"] == "watched":
				return _ok("再看一次：星星落在鹽田的鏡面上。", {"rewatch": true, "credited": 0, "earned_now": false})
			if st["stage"] == "tuning":
				return _fail("鏡池水位還沒全平衡，水面映不出夜空。")
			if st["stage"] == "settling":
				return _fail("水面還在晃，再等 %d 分鐘。" % int(st["minutes"]))
			board["watched"] = true
			var earned: Array = work["earned"]
			var claimed: Array = work["claimed"]
			var who: Array = (board["batch"] as Array).duplicate()
			if not who.has(actor):
				who.append(actor)
			var credited: int = 0
			var now_earned: bool = false
			for id in who:
				if not earned.has(id) and not claimed.has(id):
					earned.append(id)
					credited += 1
					if id == actor:
						now_earned = true
			var msg: String = "水面靜了下來，整片鹽田映出夜空與星光。"
			if now_earned:
				msg += " 可以到工寮領%s了。" % KEEPSAKE_NAME
			res = _ok(msg, {"rewatch": false, "credited": credited, "earned_now": now_earned})
		_:
			if arg != "":
				return _fail("重新開始不需要參數。")
			if not joined:
				return _fail("先加入%s。" % where)
			if not bool(board["watched"]):
				return _fail("這一批還沒看過鏡夜，不需要重新開始。")
			board["levels"] = START_LEVELS.duplicate()
			board["batch"] = []
			board["since"] = 0
			board["watched"] = false
			res = _ok("打開水閘，三座鏡池回到原本的水位，換下一批人來調吧。")
	if model:
		if not work.has("models"):
			work["models"] = {}
		work["models"][actor] = board
	else:
		work["shared"] = board
	if not valid(work):
		return _fail("鏡池旁已經擠滿了，請稍後再來。")
	_commit(record, work)
	return res

# ---------- 檢視（不含任何身分字串） ----------

static func view(record: Dictionary, actor: String, time: float, model: bool) -> Dictionary:
	var out: Dictionary = {"model": model, "joined": false, "earned": false, "claimed": false,
		"levels": START_LEVELS.duplicate(), "targets": TARGETS.duplicate(), "stage": "idle", "minutes": 0}
	if not valid(record) or record.is_empty():
		return out
	var ok_actor: bool = _actor_ok(actor)
	if ok_actor:
		var claimed: bool = (record["claimed"] as Array).has(actor)
		out["claimed"] = claimed
		out["earned"] = claimed or (record["earned"] as Array).has(actor)
	var board: Variant = null
	if model:
		if ok_actor and record.has("models") and (record["models"] as Dictionary).has(actor):
			board = record["models"][actor]
	elif record.has("shared"):
		board = record["shared"]
	if typeof(board) != TYPE_DICTIONARY:
		return out
	var b: Dictionary = board
	out["levels"] = _int_levels(b["levels"])
	if ok_actor and (b["joined"] as Array).has(actor):
		out["joined"] = true
		var st: Dictionary = _status(b, time)
		out["stage"] = st["stage"]
		out["minutes"] = st["minutes"]
	return out
