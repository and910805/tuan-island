extends RefCounted
## 第 19 章「元宵・花宅燈路」的選配：籌備期替三個燈站掛上紙燈罩。純規則模組：不做 IO、
## 不用隨機、不讀系統時鐘，不碰 World / UI（只借用燈路模組的曆法與燈站座標、EdgeGrid 的邊鍵）。
##
## 紀錄（由世界存在 state[KEY]，獨立、可省略的存檔根）：
##   {}                                         還沒有人掛過燈罩（舊存檔不存任何東西）
##   {"year": int>=1, "installed": {"1".."3": style}}
## installed 至少一項（apply 只會新增或換款，不會產生空表）；鍵只能是字串 "1"、"2"、"3"，
## 值只能是 STYLES 之一；不允許多餘的鍵。year 接受 int，或 JSON 讀回的整數值 float
## （與燈路模組 _whole 相同的容忍度），其餘一律視為損壞，valid() 為 false，apply 拒絕。
## 去年的燈罩不顯示（view 只回本屆）；今年第一次掛時整份 installed 重置為只有這一站。
##
## 時機：只在燈路曆法的 preparation（春 9 日全天＋春 10 日 18:00 前）。籌備期間可以換款，
## 但同款重掛會被拒絕；正場開放（open）後就固定，不能再改。
## 沒有獎勵、沒有個人歷程，也不寫入任何玩家資料。
##
## 世界整合契約：動作 ACTION，extra "<stop>:<style>"（例："2:harvest"），at＝Festival.STATION_CELLS[stop]，
## 人要在 Festival.REACH 內。apply 只回傳新紀錄，呼叫端在 ok 時才寫回 state[KEY]。
##
## 佔用規則（can_fit）：燈罩是掛在既有燈站燈柱上的紙罩，不另佔地；但為了絕不覆蓋玩家既有的東西，
## 燈站格只要有 objects / crops / roofs / forest 任何一項（多格設施的每一格都有子件，所以逐格檢查即可），
## 或四條邊任何一條有 edges（牆、籬笆、門），就不能掛。
## ground 例外：玩家鋪在燈站上的「戶外步道」（OPEN_GROUND：path、spring_pebble_path）是燈路本來
## 就該有的路面，燈罩懸在上方不影響行走、也不改動地面，所以允許；室內地板（floor、stone_floor）、
## 有訪客權限的地面（owner_visit）或任何不認得的地面一律拒絕，避免把燈罩掛進別人的房間裡。
## 圖層本身型別錯誤（不是 Dictionary）時無法確認，同樣拒絕。

const Festival := preload("res://scripts/huazhai_lantern_festival.gd")
const EdgeGrid := preload("res://scripts/edge_grid.gd")

const ACTION := "huazhai_fit_shade"
const KEY := "huazhai_shades"
const STYLES := ["home", "harvest", "friends"]
const NAMES := {"home": "團圓家屋燈罩", "harvest": "米龜豐收燈罩", "friends": "好友相伴燈罩"}
const STOP_KEYS := ["1", "2", "3"]
const OPEN_GROUND := ["path", "spring_pebble_path"]
const BLOCK_LAYERS := ["objects", "crops", "roofs", "forest"]
const MAX_YEAR := 1.0e12

static func fresh() -> Dictionary:
	return {}

static func _whole_year(v: Variant) -> bool:
	if v is int:
		return int(v) >= 1
	if v is float:
		var f: float = v
		return not is_nan(f) and not is_inf(f) and f == floorf(f) and f >= 1.0 and f <= MAX_YEAR
	return false

static func valid(raw: Variant) -> bool:
	if not (raw is Dictionary):
		return false
	var rec: Dictionary = raw
	if rec.is_empty():
		return true
	if rec.size() != 2 or not rec.has("year") or not rec.has("installed"):
		return false
	if not _whole_year(rec["year"]):
		return false
	var inst_v: Variant = rec["installed"]
	if not (inst_v is Dictionary):
		return false
	var inst: Dictionary = inst_v
	if inst.is_empty():
		return false
	for k: Variant in inst:
		if not (k is String) or not (String(k) in STOP_KEYS):
			return false
		var style: Variant = inst[k]
		if not (style is String) or not (String(style) in STYLES):
			return false
	return true

## 本屆已掛的燈罩：{"1".."3": style}。紀錄損壞、空白或不是本屆時回傳 {}。回傳新字典。
static func view(raw: Variant, now: float) -> Dictionary:
	if not valid(raw):
		return {}
	var rec: Dictionary = raw
	if rec.is_empty():
		return {}
	if int(rec["year"]) != int(Festival.calendar(now)["year"]):
		return {}
	var out: Dictionary = {}
	var inst: Dictionary = rec["installed"]
	for k: String in STOP_KEYS:
		if inst.has(k):
			out[k] = String(inst[k])
	return out

## 1..3 的 int 或 "1".."3" 的字串轉成燈站號，其他回 -1（bool 不算）。
static func _stop_id(stop: Variant) -> int:
	if stop is int:
		var n: int = stop
		return n if Festival.STATION_CELLS.has(n) else -1
	if stop is String and String(stop) in STOP_KEYS:
		return int(String(stop))
	return -1

static func _time(snapshot: Dictionary) -> Variant:
	var t: Variant = snapshot.get("time", null)
	if (t is int) or (t is float and is_finite(float(t))):
		return float(t)
	return null

## 空字串表示可以掛；否則是給玩家看的原因。
static func fit_problem(snapshot: Dictionary, stop: Variant) -> String:
	if snapshot.get("picnic", false) != true:
		return "完成渡口野餐後，才能替花宅燈站掛燈罩。"
	# 伺服器的 state 沒有 region_id；有的話必須是家園。
	if snapshot.has("region_id") and str(snapshot["region_id"]) != "home":
		return "花宅燈站在家園，請回到家園再掛燈罩。"
	var id: int = _stop_id(stop)
	if id == -1:
		return "沒有這個燈站。"
	var t: Variant = _time(snapshot)
	if t == null:
		return "現在的時間不明，請稍後再試。"
	if str(Festival.calendar(float(t))["phase"]) != "preparation":
		return "燈罩只能在元宵前的籌備期掛上，正場開始後就不能再換。"
	var cell: Vector2i = Festival.STATION_CELLS[id]
	var tile: String = "%d,%d" % [cell.x, cell.y]
	for layer: String in BLOCK_LAYERS:
		var v: Variant = snapshot.get(layer, {})
		if not (v is Dictionary) or (v as Dictionary).has(tile):
			return "燈站旁已經有東西了，先整理一下再掛燈罩。"
	var edges_v: Variant = snapshot.get("edges", {})
	if not (edges_v is Dictionary):
		return "燈站旁已經有東西了，先整理一下再掛燈罩。"
	var edges: Dictionary = edges_v
	for edge: String in EdgeGrid.edges_of_cell(cell):
		if edges.has(edge):
			return "燈站邊上有牆或籬笆，掛不上燈罩。"
	var ground_v: Variant = snapshot.get("ground", {})
	if not (ground_v is Dictionary):
		return "燈站旁已經有東西了，先整理一下再掛燈罩。"
	var ground: Dictionary = ground_v
	if ground.has(tile):
		var piece_v: Variant = ground[tile]
		if not (piece_v is Dictionary):
			return "燈站的地面看不清楚，先整理一下再掛燈罩。"
		var piece: Dictionary = piece_v
		if not (str(piece.get("type", "")) in OPEN_GROUND) or piece.get("owner_visit", false) == true:
			return "燈站鋪成了室內地板，掛不上燈罩。"
	return ""

static func can_fit(snapshot: Dictionary, stop: Variant) -> bool:
	return fit_problem(snapshot, stop) == ""

static func _fail(message: String) -> Dictionary:
	return {"ok": false, "message": message, "record": {}}

## 不修改 raw；成功時 record 是要寫回 state[KEY] 的新紀錄。
static func apply(raw: Variant, snapshot: Dictionary, at: Vector2i, position: Vector2, extra: String) -> Dictionary:
	if not valid(raw):
		return _fail("燈罩紀錄有誤，請稍後再試。")
	var parts: PackedStringArray = extra.split(":", true)
	if parts.size() != 2 or not (parts[0] in STOP_KEYS) or not (parts[1] in STYLES):
		return _fail("請重新選擇燈站與燈罩。")
	var stop_key: String = parts[0]
	var style: String = parts[1]
	var stop: int = int(stop_key)
	var cell: Vector2i = Festival.STATION_CELLS[stop]
	if at != cell:
		return _fail("請走到第 %d 盞燈（%s）旁掛燈罩。" % [stop, str(Festival.STOPS[stop]["title"])])
	if not position.is_finite() or position.distance_to(Vector2(cell) + Vector2(0.5, 0.5)) > Festival.REACH:
		return _fail("再靠近一點。")
	var problem: String = fit_problem(snapshot, stop)
	if problem != "":
		return _fail(problem)
	var year: int = int(Festival.calendar(float(_time(snapshot)))["year"])
	var rec: Dictionary = raw
	var installed: Dictionary = {}
	if not rec.is_empty():
		var old_year: int = int(rec["year"])
		if old_year > year:
			return _fail("這份燈罩紀錄來自更晚的年份。")
		if old_year == year:
			installed = (rec["installed"] as Dictionary).duplicate(true)
	if str(installed.get(stop_key, "")) == style:
		return _fail("這盞燈已經掛著%s了。" % str(NAMES[style]))
	var changed: bool = installed.has(stop_key)
	installed[stop_key] = style
	var record: Dictionary = {"year": year, "installed": installed}
	var message: String = "第 %d 盞燈換上了%s。" if changed else "第 %d 盞燈掛上了%s。"
	return {"ok": true, "message": message % [stop, str(NAMES[style])], "record": record}
