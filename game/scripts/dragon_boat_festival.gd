extends RefCounted
## 計畫第 19 章「宜蘭端午・划槳聽鼓」的純規則模組。場景為擬制（虛構）的宜蘭水道，
## 內容原創，不是任何遊戲或真實地圖的複製。純函式：不做 IO、不用隨機、
## 不讀系統時鐘，僅依賴 Weather 的曆法。
##
## 曆法：一年 56 天，夏 4 日至夏 6 日開放（可開始比賽），夏 7 日起為補辦日（可重玩）。
## 比賽：鼓手定拍，槳手依提示左右換邊；多人同船，每拍每人只能提交一次。
## 紀錄（由世界儲存，含身分，只在伺服器）：fresh() 為空字典；非空時恰有六個鍵
## year、race、races、qualified、claimed、tours。JSON 重載會把整數變成浮點，
## 所有讀取都以「整數值」判斷並用 int() 轉換。
## 任何失敗都先檢查完畢才寫入，失敗時紀錄原封不動。view 不含任何身分字串。

const Weather := preload("res://scripts/weather.gd")

const ACTION := "dragon_boat_festival"
const KEY := "dragon_boat_festival"
const VIEW_KEY := "own_dragon_boat_festival"
## 首次領取時世界發一艘木製船模（背包物品與擺設同 id，不擋路、拆除退回、不交易）。
const KEEPSAKE := "dragon_boat_model"
const KEEPSAKE_NAME := "端午木船模型"
## 世界整合：宜蘭（蘭陽）河岸公告牌，站在 REACH 內才能操作（比賽、遊覽、補辦、領取都在這裡）。
const REGION := "lanyang"
const DOCK := Vector2i(32, 23)
const REACH := 3.2

const YEAR_DAYS := 56
const OPEN_FIRST := 17
const OPEN_LAST := 19
## 每個鼓點的世界時間單位；整合時可調整。
const BEAT := 1.0
const LEAD_BEATS := 3
const STRONG_WINDOW := 0.15
const MAX_CREW := 8
const MIN_HITS := 3
const POWER_STRONG := 2
const POWER_WEAK := 1
const DRUM_BONUS := 1
const MAX_WHOLE := 1.0e12
const ROLES := ["paddle", "drum"]
const SIDES := ["left", "right"]
const ACTIONS := ["join", "stroke", "drum", "tour_start", "tour_stroke", "tour_end", "claim"]

const COURSE := [
	{"id": "willow_reach", "name": "柳岸直道", "heading": "向北", "turn": "", "side": "left", "beats": 4},
	{"id": "bamboo_bend", "name": "竹橋彎", "heading": "向東", "turn": "右轉", "side": "right", "beats": 4},
	{"id": "duck_bay", "name": "鴨寮灣", "heading": "向北", "turn": "左轉", "side": "left", "beats": 4},
	{"id": "drum_tower", "name": "鼓樓終點", "heading": "向東", "turn": "右轉", "side": "right", "beats": 4},
]
const TOTAL_BEATS := 16
const GRADE_LABELS := {"steady": "慢慢划", "flow": "順流", "soar": "龍騰"}

static func fresh() -> Dictionary:
	return {}

static func calendar(time: float) -> Dictionary:
	var d: float = Weather.day_index(time)
	var year: int = int(floor(d / float(YEAR_DAYS))) + 1
	var doy: int = int(fposmod(d, float(YEAR_DAYS)))
	var phase: String = "upcoming"
	if doy >= OPEN_FIRST and doy <= OPEN_LAST:
		phase = "open"
	elif doy > OPEN_LAST:
		phase = "replay"
	return {"year": year, "day": doy, "phase": phase, "can_start": phase != "upcoming", "board": phase == "replay"}

static func grade_id(power: int) -> String:
	if power < 8:
		return "steady"
	if power < 20:
		return "flow"
	return "soar"

static func cue(beat: int) -> Dictionary:
	if beat < 0 or beat >= TOTAL_BEATS:
		return {}
	var s: int = 0
	var start: int = 0
	for i in COURSE.size():
		var n: int = int(COURSE[i]["beats"])
		if beat < start + n:
			s = i
			break
		start += n
	var seg: Dictionary = COURSE[s]
	var kind: String = "switch" if (beat == start and s > 0) else "stroke"
	return {"beat": beat, "kind": kind, "side": seg["side"], "segment": s,
		"name": seg["name"], "heading": seg["heading"], "turn": seg["turn"]}

static func beat_info(start: float, time: float) -> Dictionary:
	var f: float = start + float(LEAD_BEATS) * BEAT
	var k: int = int(floor((time - f) / BEAT + 0.5))
	if k < 0:
		return {"phase": "ready", "beat": -1, "countdown": maxi(1, int(ceil((f - time) / BEAT))),
			"side": "left", "segment": 0, "offset": 0.0}
	if k >= TOTAL_BEATS:
		return {"phase": "done", "beat": TOTAL_BEATS, "countdown": 0, "side": "", "segment": 3, "offset": 0.0}
	var c: Dictionary = cue(k)
	return {"phase": c["kind"], "beat": k, "countdown": 0, "side": c["side"], "segment": c["segment"],
		"offset": time - (f + float(k) * BEAT)}

static func feedback_text(last: Dictionary) -> String:
	if last.is_empty():
		return ""
	var grade: String = str(last.get("grade", ""))
	var timing: String = str(last.get("timing", ""))
	if grade == "strong":
		return "好槳！正中鼓點"
	if grade == "wrong_side":
		return "換邊！這拍要划另一側"
	if timing == "early":
		return "稍早了一點"
	return "稍晚了一點"

# ---------- 驗證 ----------

static func _whole(v: Variant) -> bool:
	if v is int:
		return absf(float(v)) <= MAX_WHOLE
	if v is float:
		var f: float = v
		return is_finite(f) and f == floorf(f) and absf(f) <= MAX_WHOLE
	return false

static func _whole_in(v: Variant, lo: int, hi: int) -> bool:
	return _whole(v) and int(v) >= lo and int(v) <= hi

static func _valid_id_list(v: Variant) -> bool:
	if not (v is Array):
		return false
	var seen: Dictionary = {}
	for e in v:
		if not (e is String) or String(e) == "" or seen.has(e):
			return false
		seen[e] = true
	return true

static func _valid_member(m: Variant) -> bool:
	if not (m is Dictionary):
		return false
	var d: Dictionary = m
	if d.size() != 4 or not (d.has("role") and d.has("beats") and d.has("hits") and d.has("last")):
		return false
	if not (d["role"] is String) or not (String(d["role"]) in ROLES):
		return false
	if not (d["beats"] is Array):
		return false
	var beats: Array = d["beats"]
	var prev: int = -1
	for b in beats:
		if not _whole_in(b, 0, TOTAL_BEATS - 1) or int(b) <= prev:
			return false
		prev = int(b)
	if not _whole_in(d["hits"], 0, beats.size()):
		return false
	if not (d["last"] is Dictionary):
		return false
	var last: Dictionary = d["last"]
	if last.is_empty():
		return beats.is_empty()
	if beats.is_empty() or last.size() != 3 or not (last.has("beat") and last.has("grade") and last.has("timing")):
		return false
	if not _whole(last["beat"]) or not (int(last["beat"]) in beats.map(func(x): return int(x))):
		return false
	if not (last["grade"] is String) or not (String(last["grade"]) in ["strong", "weak", "wrong_side"]):
		return false
	return last["timing"] is String and String(last["timing"]) in ["on_beat", "early", "late"]

static func _valid_race(r: Variant) -> bool:
	if not (r is Dictionary):
		return false
	var d: Dictionary = r
	if d.is_empty():
		return true
	if d.size() != 4 or not (d.has("start") and d.has("drummer") and d.has("power") and d.has("crew")):
		return false
	if not (d["start"] is int or d["start"] is float) or not is_finite(float(d["start"])):
		return false
	if not (d["drummer"] is String) or not _whole_in(d["power"], 0, int(MAX_WHOLE)):
		return false
	if not (d["crew"] is Dictionary):
		return false
	var crew: Dictionary = d["crew"]
	if crew.is_empty() or crew.size() > MAX_CREW:
		return false
	var drummers: Array = []
	for id in crew:
		if not (id is String) or String(id) == "" or not _valid_member(crew[id]):
			return false
		if crew[id]["role"] == "drum":
			drummers.append(id)
	if drummers.size() > 1:
		return false
	return String(d["drummer"]) == (String(drummers[0]) if drummers.size() == 1 else "")

static func valid(raw: Variant) -> bool:
	if not (raw is Dictionary):
		return false
	var d: Dictionary = raw
	if d.is_empty():
		return true
	if d.size() != 6:
		return false
	for k in ["year", "race", "races", "qualified", "claimed", "tours"]:
		if not d.has(k):
			return false
	if not _whole_in(d["year"], 1, int(MAX_WHOLE)) or not _whole_in(d["races"], 0, int(MAX_WHOLE)):
		return false
	if not _valid_race(d["race"]) or not _valid_id_list(d["qualified"]) or not _valid_id_list(d["claimed"]):
		return false
	for q in d["qualified"]:
		if d["claimed"].has(q):
			return false
	if not (d["tours"] is Dictionary):
		return false
	for id in d["tours"]:
		if not (id is String) or String(id) == "":
			return false
		var t: Variant = d["tours"][id]
		if not (t is Dictionary) or t.size() != 1 or not t.has("step") or not _whole_in(t["step"], 0, TOTAL_BEATS - 1):
			return false
		if (d["race"] as Dictionary).has("crew") and (d["race"]["crew"] as Dictionary).has(id):
			return false
	return true

# ---------- 內部 ----------

static func _fail(msg: String) -> Dictionary:
	return {"ok": false, "message": msg}

static func _ident_ok(identity: String) -> bool:
	return identity != "" and identity == identity.strip_edges()

static func _race_done(race: Dictionary, time: float) -> bool:
	return not race.is_empty() and str(beat_info(float(race["start"]), time)["phase"]) == "done"

## 在（已驗證的）紀錄副本上結算已結束的比賽。
static func _settle(rec: Dictionary, time: float) -> void:
	var race: Dictionary = rec["race"]
	if not _race_done(race, time):
		return
	var ids: Array = (race["crew"] as Dictionary).keys()
	ids.sort()
	for id in ids:
		if int(race["crew"][id]["hits"]) >= MIN_HITS and not rec["claimed"].has(id) and not rec["qualified"].has(id):
			rec["qualified"].append(id)
	rec["races"] = int(rec["races"]) + 1
	rec["race"] = {}

static func _commit(record: Dictionary, work: Dictionary) -> void:
	record.clear()
	record.merge(work, true)

static func _judge(offset: float, side: String, cue_side: String, paddle: bool) -> Dictionary:
	var strong: bool = absf(offset) <= STRONG_WINDOW * BEAT
	var timing: String = "on_beat" if strong else ("early" if offset < 0.0 else "late")
	var grade: String = "strong" if strong else "weak"
	var power: int = POWER_STRONG if strong else POWER_WEAK
	if paddle and side != cue_side:
		grade = "wrong_side"
		power = 0
	if not paddle:
		power = DRUM_BONUS if strong else 0
	return {"grade": grade, "timing": timing, "power": power}

## 一般流程：加入或開始遊覽前，取得年度對齊並結算後的工作副本。回傳 {} 表示被拒（含 message）。
static func _prepare(record: Dictionary, time: float) -> Dictionary:
	var cal: Dictionary = calendar(time)
	if not bool(cal["can_start"]):
		return {"error": "端午活動尚未開始，夏 4 日再來吧。"}
	var work: Dictionary = record.duplicate(true)
	if work.is_empty():
		work = {"year": int(cal["year"]), "race": {}, "races": 0, "qualified": [], "claimed": [], "tours": {}}
	elif int(work["year"]) > int(cal["year"]):
		return {"error": "紀錄的年份比現在還新，無法使用。"}
	elif int(work["year"]) < int(cal["year"]):
		_settle(work, time)
		work["year"] = int(cal["year"])
		work["race"] = {}
		work["tours"] = {}
	_settle(work, time)
	return {"work": work}

static func _beat_gate(race: Dictionary, time: float) -> Dictionary:
	var bi: Dictionary = beat_info(float(race["start"]), time)
	if bi["phase"] == "ready":
		return _fail("還在預備，等鼓聲起再划。")
	if bi["phase"] == "done":
		return _fail("比賽已結束。")
	return bi

static func apply(record: Dictionary, identity: String, action: String, time: float, arg: String = "") -> Dictionary:
	if not valid(record):
		return _fail("端午紀錄無法使用。")
	if not _ident_ok(identity):
		return _fail("身分不正確。")
	if not (action in ACTIONS):
		return _fail("沒有這個動作。")
	var race: Dictionary = {}
	if not record.is_empty():
		race = record["race"]
	var crew: Dictionary = race.get("crew", {})
	match action:
		"join":
			var role: String = "paddle" if arg == "" else arg
			if not (role in ROLES):
				return _fail("角色只能是槳手或鼓手。")
			var p: Dictionary = _prepare(record, time)
			if p.has("error"):
				return _fail(str(p["error"]))
			var work: Dictionary = p["work"]
			if work["tours"].has(identity):
				return _fail("你正在遊覽水道，先結束遊覽再報名比賽。")
			var wr: Dictionary = work["race"]
			if wr.has("crew") and wr["crew"].has(identity):
				var last_text: String = feedback_text(wr["crew"][identity]["last"])
				return {"ok": true, "message": "你已在船上，回到座位。" + last_text, "rejoined": true, "started": false,
					"last_message": last_text}
			var started: bool = wr.is_empty()
			if started:
				wr = {"start": time, "drummer": "", "power": 0, "crew": {}}
			elif wr["crew"].size() >= MAX_CREW:
				return _fail("船上坐滿了。")
			elif role == "drum" and wr["drummer"] != "":
				return _fail("鼓手位已經有人了。")
			wr["crew"][identity] = {"role": role, "beats": [], "hits": 0, "last": {}}
			if role == "drum":
				wr["drummer"] = identity
			work["race"] = wr
			_commit(record, work)
			return {"ok": true, "message": "上船了，等鼓聲起。" if not started else "開船！三拍預備後開始。",
				"rejoined": false, "started": started}
		"stroke", "drum":
			var is_drum: bool = action == "drum"
			if is_drum:
				if arg != "":
					return _fail("擊鼓不需要參數。")
			elif not (arg in SIDES):
				return _fail("請選左槳或右槳。")
			if not crew.has(identity):
				return _fail("你不在這艘船上。")
			var m: Dictionary = crew[identity]
			if is_drum != (m["role"] == "drum"):
				return _fail("鼓手只能擊鼓，槳手只能划槳。")
			var bi: Dictionary = _beat_gate(race, time)
			if not bi.has("phase"):
				return bi
			var k: int = int(bi["beat"])
			var beats: Array = m["beats"]
			if not beats.is_empty() and k <= int(beats.back()):
				return _fail("這一拍已經出過力了。")
			var j: Dictionary = _judge(float(bi["offset"]), arg, str(bi["side"]), not is_drum)
			beats.append(k)
			m["beats"] = beats
			m["last"] = {"beat": k, "grade": j["grade"], "timing": j["timing"]}
			if j["grade"] != "wrong_side":
				m["hits"] = int(m["hits"]) + 1
			race["power"] = int(race["power"]) + int(j["power"])
			return {"ok": true, "message": feedback_text(m["last"]), "beat": k, "grade": j["grade"],
				"timing": j["timing"], "power_added": int(j["power"]), "cue_side": str(bi["side"])}
		"tour_start":
			if arg != "":
				return _fail("遊覽不需要參數。")
			var p2: Dictionary = _prepare(record, time)
			if p2.has("error"):
				return _fail(str(p2["error"]))
			var w2: Dictionary = p2["work"]
			if w2["race"].has("crew") and w2["race"]["crew"].has(identity):
				return _fail("你在比賽的船上，不能同時遊覽。")
			if w2["tours"].has(identity):
				return _fail("你已經在遊覽了。")
			w2["tours"][identity] = {"step": 0}
			_commit(record, w2)
			return {"ok": true, "message": "遊覽開始，從左槳起，左右輪流划。"}
		"tour_stroke":
			if not (arg in SIDES):
				return _fail("請選左槳或右槳。")
			if record.is_empty() or not record["tours"].has(identity):
				return _fail("你還沒開始遊覽。")
			var step: int = int(record["tours"][identity]["step"])
			var expected: String = "left" if step % 2 == 0 else "right"
			if arg != expected:
				return _fail("換邊！這下要划%s槳。" % ("左" if expected == "left" else "右"))
			step += 1
			var seg: int = int(cue(step - 1)["segment"])
			var finished: bool = step >= TOTAL_BEATS
			if finished:
				record["tours"].erase(identity)
			else:
				record["tours"][identity] = {"step": step}
			return {"ok": true, "message": "遊覽完成，水道走完了。" if finished else "好節奏，繼續。",
				"finished": finished, "step": step, "segment": seg}
		"tour_end":
			if arg != "":
				return _fail("結束遊覽不需要參數。")
			if record.is_empty() or not record["tours"].has(identity):
				return _fail("你還沒開始遊覽。")
			record["tours"].erase(identity)
			return {"ok": true, "message": "遊覽結束。"}
		_:
			if arg != "":
				return _fail("領取不需要參數。")
			if record.is_empty():
				return _fail("還沒有可領的紀錄。")
			var w3: Dictionary = record.duplicate(true)
			_settle(w3, time)
			if w3["claimed"].has(identity):
				return _fail("已領過了。")
			if not w3["qualified"].has(identity):
				return _fail("還沒有達到領取資格，比賽至少要划中 3 拍。")
			w3["qualified"].erase(identity)
			w3["claimed"].append(identity)
			_commit(record, w3)
			return {"ok": true, "message": "領到端午紀念品。", "reward": true, "keepsake": KEEPSAKE}
	return _fail("沒有這個動作。")

# ---------- 檢視（不含任何身分字串） ----------

static func view(record: Dictionary, identity: String, time: float) -> Dictionary:
	var cal: Dictionary = calendar(time)
	var is_valid: bool = valid(record)
	var out: Dictionary = {"calendar": cal, "valid": is_valid, "course": COURSE.duplicate(true),
		"total_beats": TOTAL_BEATS,
		"race": {"active": false, "phase": "none", "beat": -1, "countdown": 0, "side": "", "segment": 0,
			"crew_count": 0, "seats_left": MAX_CREW, "has_drummer": false, "power": 0,
			"grade": "steady", "grade_label": GRADE_LABELS["steady"]},
		"me": {"in_race": false, "role": "", "hits": 0, "submitted_this_beat": false, "last": {}, "message": "",
			"touring": false, "tour_step": 0, "tour_side": "", "qualified": false, "claimed": false,
			"can_join": false, "can_tour": false, "can_claim": false}}
	if not is_valid:
		return out
	var rec: Dictionary = record
	var race: Dictionary = rec.get("race", {})
	var done: bool = false
	var active: bool = false
	var crew: Dictionary = {}
	var bi: Dictionary = {}
	if not race.is_empty():
		crew = race["crew"]
		bi = beat_info(float(race["start"]), time)
		done = bi["phase"] == "done"
		active = not done
		var power: int = int(race["power"])
		var g: String = grade_id(power)
		var r: Dictionary = out["race"]
		r["active"] = active
		r["phase"] = "done" if done else bi["phase"]
		r["beat"] = int(bi["beat"])
		r["countdown"] = int(bi["countdown"])
		r["side"] = bi["side"]
		r["segment"] = int(bi["segment"])
		r["crew_count"] = crew.size()
		r["seats_left"] = MAX_CREW - crew.size() if active else MAX_CREW
		r["has_drummer"] = race["drummer"] != ""
		r["power"] = power
		r["grade"] = g
		r["grade_label"] = GRADE_LABELS[g]
	var me: Dictionary = out["me"]
	if not _ident_ok(identity):
		return out
	if rec.is_empty():
		var open: bool = bool(cal["can_start"])
		me["can_join"] = open
		me["can_tour"] = open
		return out
	var claimed: bool = rec["claimed"].has(identity)
	var in_race: bool = active and crew.has(identity)
	var rolled: bool = int(rec["year"]) < int(cal["year"])
	var touring: bool = not rolled and rec["tours"].has(identity)
	var qualified: bool = rec["qualified"].has(identity)
	if done and crew.has(identity) and int(crew[identity]["hits"]) >= MIN_HITS:
		qualified = true
	qualified = qualified and not claimed
	me["in_race"] = in_race
	me["claimed"] = claimed
	me["qualified"] = qualified
	me["touring"] = touring
	if touring:
		var step: int = int(rec["tours"][identity]["step"])
		me["tour_step"] = step
		me["tour_side"] = "left" if step % 2 == 0 else "right"
	# 進行中或已結束但尚未結算的那場：都回報本人結果（斷線重連可復原訊息）。
	if crew.has(identity):
		var mem: Dictionary = crew[identity]
		me["role"] = mem["role"]
		me["hits"] = int(mem["hits"])
		me["last"] = (mem["last"] as Dictionary).duplicate(true)
		me["message"] = feedback_text(me["last"])
		var live: bool = bi["phase"] == "stroke" or bi["phase"] == "switch"
		me["submitted_this_beat"] = live and (mem["beats"] as Array).any(func(b): return int(b) == int(bi["beat"]))
	var can_start: bool = bool(cal["can_start"]) and int(rec["year"]) <= int(cal["year"])
	me["can_join"] = can_start and not touring and not in_race and (not active or crew.size() < MAX_CREW)
	me["can_tour"] = can_start and not touring and not in_race
	me["can_claim"] = qualified and not claimed
	return out
