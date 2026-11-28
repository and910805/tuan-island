extends RefCounted
## 原創活動「金瓜石・礦燈夜」的權威規則模組（內容原創，金瓜石礦場為場景靈感）。
## 純函式：不做 IO、不用隨機、不讀系統時鐘；now 為遊戲分鐘（與 Weather 一致，1 天 = 1440）。
## 不動背包、不動既有採礦資料（本活動只讀寫自己的 KEY 紀錄）；唯一獎勵是 claim 成功時
##   回傳 reward=true 與 keepsake 標記。解鎖與站位檢查由 World 負責。天氣不構成阻擋。
##
## 玩法（所有加入者共用同一台礦車）：
##   1. hang  "0".."2"         ：把三盞礦燈掛上沿線燈架（每盞只能掛一次）。
##   2. switch "0:left|right" / "1:left|right"：照老照片扳兩道轉轍器——
##        「第一道靠山，第二道朝月台」→ TARGETS = ["left", "right"]。
##   3. send                    ：三盞燈都掛好、兩道轉轍器都正確時才可發車。
##   4. 礦車走 TRAVEL_MINUTES（8）個完整遊戲分鐘（發車時間取 ceil，經過時間取 floor）。
##   5. unload                  ：抵達後卸車；本批次貢獻者（掛燈、扳對轉轍器、發車）與卸車者記入 earned。
##   6. claim                   ：每個身分一生只能領一次桌上礦燈。
##   7. restart                 ：卸車後由任何已加入者重新開始；earned/claimed 保留。
##
## 紀錄（由世界儲存，含身分，只在伺服器）：fresh() 為空字典；非空時恰有 earned、claimed，
##   可選 shared。shared 恰有六鍵：lamps[3 bool]、switches[2 字串]、joined[身分]、batch[身分]、
##   sent（整數分鐘，-1 表示未發車）、unloaded(bool)。JSON 重載會把整數變浮點，讀取一律以整數值判斷。
## 任何失敗都在副本上檢查完畢才寫入；失敗時紀錄原封不動。apply 結果與 view 不含任何身分字串。
## view.progress 為礦車行進比例 0..1（未發車 0、抵達後 1），客戶端據此沿路逐盞點亮礦燈。

const Weather := preload("res://scripts/weather.gd")

const KEY := "mine_lantern_night"
const VIEW_KEY := "own_mine_lantern_night"
const ACTION := "mine_lantern_night"
const KEEPSAKE := "rail_desk_lamp"
const KEEPSAKE_NAME := "桌上礦燈"
const ACTIONS := ["join", "hang", "switch", "send", "unload", "claim", "restart"]

const LAMP_COUNT := 3
const TARGETS := ["left", "right"]
const DIRECTIONS := ["left", "right"]
const TRAVEL_MINUTES := 8
const LAMP_NAMES := ["第一盞沿線礦燈", "第二盞沿線礦燈", "第三盞沿線礦燈"]
const SWITCH_NAMES := ["第一道轉轍器", "第二道轉轍器"]
const DIRECTION_NAMES := {"left": "靠山側", "right": "月台側"}
const STAGES := ["idle", "preparing", "ready", "rolling", "arrived", "unloaded"]

const MAX_WHOLE := 1.0e12
const MAX_ACTOR_LEN := 128
const MAX_PLAYERS := 4096
const MAX_LIFETIME := 65536
const RECORD_REQUIRED := ["earned", "claimed"]
const RECORD_OPTIONAL := ["shared"]
const BOARD_KEYS := ["lamps", "switches", "joined", "batch", "sent", "unloaded"]
const VIEW_KEYS := ["joined", "lamps", "switches", "targets", "stage", "progress", "earned", "claimed"]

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

static func _all_lamps(lamps: Array) -> bool:
	for x in lamps:
		if not bool(x):
			return false
	return true

static func _any_lamp(lamps: Array) -> bool:
	for x in lamps:
		if bool(x):
			return true
	return false

static func _switches_right(switches: Array) -> bool:
	for i in TARGETS.size():
		if String(switches[i]) != String(TARGETS[i]):
			return false
	return true

static func _valid_board(v: Variant) -> bool:
	if not (v is Dictionary):
		return false
	var b: Dictionary = v
	if b.size() != BOARD_KEYS.size():
		return false
	for k in BOARD_KEYS:
		if not b.has(k):
			return false
	if not (b["lamps"] is Array):
		return false
	var lamps: Array = b["lamps"]
	if lamps.size() != LAMP_COUNT:
		return false
	for x in lamps:
		if not (x is bool):
			return false
	if not (b["switches"] is Array):
		return false
	var switches: Array = b["switches"]
	if switches.size() != TARGETS.size():
		return false
	for s in switches:
		if not (s is String) or not (s == "" or s in DIRECTIONS):
			return false
	var joined: Variant = _id_set(b["joined"], MAX_PLAYERS)
	var batch: Variant = _id_set(b["batch"], MAX_PLAYERS)
	if typeof(joined) != TYPE_DICTIONARY or typeof(batch) != TYPE_DICTIONARY:
		return false
	var jd: Dictionary = joined
	var bd: Dictionary = batch
	for id in bd:
		if not jd.has(id):
			return false
	if not _whole(b["sent"]):
		return false
	var sent: float = float(b["sent"])
	if sent < -1.0 or sent > MAX_WHOLE - float(TRAVEL_MINUTES):
		return false
	if not (b["unloaded"] is bool):
		return false
	var is_sent: bool = sent >= 0.0
	# 發車必須在全部準備好之後；卸車必須在發車之後。
	if is_sent and (not _all_lamps(lamps) or not _switches_right(switches)):
		return false
	if bool(b["unloaded"]) and not is_sent:
		return false
	# 掛燈與發車一定會留下貢獻者。
	if (is_sent or _any_lamp(lamps)) and bd.is_empty():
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
	if d.has("shared") and not _valid_board(d["shared"]):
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
	return {"lamps": [false, false, false], "switches": ["", ""], "joined": [], "batch": [], "sent": -1, "unloaded": false}

static func _elapsed(board: Dictionary, now: float) -> float:
	var sent: float = float(board["sent"])
	if sent < 0.0:
		return 0.0
	return clampf(floorf(Weather.safe_time(now)) - sent, 0.0, float(TRAVEL_MINUTES))

static func _progress(board: Dictionary, now: float) -> float:
	if float(board["sent"]) < 0.0:
		return 0.0
	if bool(board["unloaded"]):
		return 1.0
	return clampf((Weather.safe_time(now) - float(board["sent"])) / float(TRAVEL_MINUTES), 0.0, 1.0)

static func _stage(board: Dictionary, now: float) -> String:
	if bool(board["unloaded"]):
		return "unloaded"
	if float(board["sent"]) >= 0.0:
		return "arrived" if _elapsed(board, now) >= float(TRAVEL_MINUTES) else "rolling"
	if _all_lamps(board["lamps"]) and _switches_right(board["switches"]):
		return "ready"
	return "preparing"

## "0".."2" → 燈號；不合格回傳 -1。
static func _parse_lamp(arg: String) -> int:
	for i in LAMP_COUNT:
		if arg == str(i):
			return i
	return -1

## "道號:left|right"（嚴格格式）；失敗回傳空字典。
static func _parse_switch(arg: String) -> Dictionary:
	var parts: PackedStringArray = arg.split(":")
	if parts.size() != 2:
		return {}
	var idx: int = -1
	for i in TARGETS.size():
		if parts[0] == str(i):
			idx = i
	if idx < 0 or not (parts[1] in DIRECTIONS):
		return {}
	return {"index": idx, "dir": parts[1]}

static func _todo_text(board: Dictionary) -> String:
	var lamps_left: int = 0
	for x in board["lamps"]:
		if not bool(x):
			lamps_left += 1
	var wrong: int = 0
	for i in TARGETS.size():
		if String(board["switches"][i]) != String(TARGETS[i]):
			wrong += 1
	if lamps_left == 0 and wrong == 0:
		return "礦燈掛好了，道岔也對了，可以發車！"
	return "還差 %d 盞礦燈、%d 道轉轍器。" % [lamps_left, wrong]

static func _claim(record: Dictionary, actor: String, arg: String) -> Dictionary:
	if arg != "":
		return _fail("領取不需要參數。")
	if record.is_empty():
		return _fail("還沒有可領的%s。" % KEEPSAKE_NAME)
	if (record["claimed"] as Array).has(actor):
		return _fail("%s已經領過了。" % KEEPSAKE_NAME)
	if not (record["earned"] as Array).has(actor):
		return _fail("一起把礦燈車送到月台並卸車後，才能領%s。" % KEEPSAKE_NAME)
	var work: Dictionary = record.duplicate(true)
	(work["earned"] as Array).erase(actor)
	(work["claimed"] as Array).append(actor)
	if not valid(work):
		return _fail("礦燈夜紀錄已滿，暫時無法領取。")
	_commit(record, work)
	return {"ok": true, "message": "領到%s！可以擺進家裡的工坊。" % KEEPSAKE_NAME, "reward": true, "keepsake": KEEPSAKE}

static func apply(record: Dictionary, actor: String, kind: String, now: float, arg: String = "") -> Dictionary:
	if not valid(record):
		return _fail("礦燈夜紀錄損壞，暫時無法使用。")
	if not _actor_ok(actor):
		return _fail("身分不正確。")
	if not (kind in ACTIONS):
		return _fail("沒有這個動作。")
	if kind == "claim":
		return _claim(record, actor, arg)
	var work: Dictionary = {"earned": [], "claimed": []} if record.is_empty() else record.duplicate(true)
	var has_board: bool = work.has("shared")
	var board: Dictionary = work["shared"] if has_board else {}
	var joined: bool = has_board and (board["joined"] as Array).has(actor)
	var res: Dictionary = {}
	match kind:
		"join":
			if arg != "":
				return _fail("加入不需要參數。")
			if joined:
				return _ok("你已經在礦燈車旁了。", {"rejoined": true})
			if not has_board:
				board = _blank_board()
			(board["joined"] as Array).append(actor)
			res = _ok("走到礦車旁。三盞礦燈、兩道轉轍器，大家一起照老照片準備。", {"rejoined": false})
		"hang":
			if not joined:
				return _fail("先加入礦燈夜，再掛礦燈。")
			var lamp: int = _parse_lamp(arg)
			if lamp < 0:
				return _fail("請選一盞礦燈（0 到 2）。")
			if float(board["sent"]) >= 0.0:
				return _fail("礦車已經出發了；想再掛一次請等卸車後重新開始。")
			if bool(board["lamps"][lamp]):
				return _fail("%s已經掛好了。" % LAMP_NAMES[lamp])
			board["lamps"][lamp] = true
			if not (board["batch"] as Array).has(actor):
				(board["batch"] as Array).append(actor)
			res = _ok("掛上%s。%s" % [LAMP_NAMES[lamp], _todo_text(board)], {"stage": _stage(board, now)})
		"switch":
			if not joined:
				return _fail("先加入礦燈夜，再扳轉轍器。")
			var step: Dictionary = _parse_switch(arg)
			if step.is_empty():
				return _fail("請選一道轉轍器（0 或 1）並選擇 left 或 right。")
			if float(board["sent"]) >= 0.0:
				return _fail("礦車已經出發了，轉轍器不能再動。")
			var idx: int = step["index"]
			var dir: String = step["dir"]
			if String(board["switches"][idx]) == dir:
				return _fail("%s已經朝%s了。" % [SWITCH_NAMES[idx], DIRECTION_NAMES[dir]])
			board["switches"][idx] = dir
			var correct: bool = dir == String(TARGETS[idx])
			if correct and not (board["batch"] as Array).has(actor):
				(board["batch"] as Array).append(actor)
			var hint: String = "" if correct else "（好像和照片上的不一樣……）"
			res = _ok("把%s扳向%s%s。%s" % [SWITCH_NAMES[idx], DIRECTION_NAMES[dir], hint, _todo_text(board)],
				{"stage": _stage(board, now)})
		"send":
			if arg != "":
				return _fail("發車不需要參數。")
			if not joined:
				return _fail("先加入礦燈夜，再發車。")
			var st: String = _stage(board, now)
			if st in ["rolling", "arrived", "unloaded"]:
				return _fail("礦車已經出發過了。")
			if st != "ready":
				return _fail("還不能發車：%s" % _todo_text(board))
			var start: float = ceilf(Weather.safe_time(now))
			if start > MAX_WHOLE - float(TRAVEL_MINUTES):
				return _fail("現在沒辦法發車。")
			board["sent"] = int(start)
			if not (board["batch"] as Array).has(actor):
				(board["batch"] as Array).append(actor)
			res = _ok("鈴聲一響，礦車沿軌道駛向月台，沿路點亮礦燈，約 %d 分鐘後抵達。" % TRAVEL_MINUTES,
				{"stage": _stage(board, now)})
		"unload":
			if arg != "":
				return _fail("卸車不需要參數。")
			if not joined:
				return _fail("先加入礦燈夜，再卸車。")
			var st: String = _stage(board, now)
			if st == "unloaded":
				return _fail("這一車已經卸完了。")
			if st == "rolling":
				var left: int = int(float(TRAVEL_MINUTES) - _elapsed(board, now))
				return _fail("礦車還在路上，再等 %d 分鐘。" % left)
			if st != "arrived":
				return _fail("礦車還沒發車。")
			board["unloaded"] = true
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
			var msg: String = "礦車停在月台，大家把展品卸下，三盞礦燈在夜裡亮成一排。"
			if now_earned:
				msg += " 可以領%s了。" % KEEPSAKE_NAME
			res = _ok(msg, {"credited": credited, "earned_now": now_earned})
		_:
			if arg != "":
				return _fail("重新開始不需要參數。")
			if not joined:
				return _fail("先加入礦燈夜。")
			if not bool(board["unloaded"]):
				return _fail("這一車還沒卸完，不需要重新開始。")
			board["lamps"] = [false, false, false]
			board["switches"] = ["", ""]
			board["batch"] = []
			board["sent"] = -1
			board["unloaded"] = false
			res = _ok("把礦燈取下、轉轍器扳回原位，換下一批人來準備吧。")
	work["shared"] = board
	if not valid(work):
		return _fail("礦車旁已經擠滿了，請稍後再來。")
	_commit(record, work)
	return res

# ---------- 檢視（不含任何身分字串） ----------

static func view(record: Dictionary, actor: String, now: float) -> Dictionary:
	var out: Dictionary = {"joined": false, "lamps": [false, false, false], "switches": ["", ""],
		"targets": TARGETS.duplicate(), "stage": "idle", "progress": 0.0, "earned": false, "claimed": false}
	if not valid(record) or record.is_empty():
		return out
	var ok_actor: bool = _actor_ok(actor)
	if ok_actor:
		var claimed: bool = (record["claimed"] as Array).has(actor)
		out["claimed"] = claimed
		out["earned"] = claimed or (record["earned"] as Array).has(actor)
	if not record.has("shared"):
		return out
	var b: Dictionary = record["shared"]
	var lamps: Array = []
	for x in b["lamps"]:
		lamps.append(bool(x))
	var switches: Array = []
	for s in b["switches"]:
		switches.append(String(s))
	out["lamps"] = lamps
	out["switches"] = switches
	out["progress"] = _progress(b, now)
	if ok_actor and (b["joined"] as Array).has(actor):
		out["joined"] = true
		out["stage"] = _stage(b, now)
	return out
