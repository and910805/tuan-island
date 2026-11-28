extends RefCounted
## 第 19 章「中秋・柚香月宴」：受邀居民傍晚走到共餐長桌入座、深夜走回家（純函式、全島共用）。
## 不寫入任何狀態、不用亂數、不讀系統時鐘；只依權威世界時間（snapshot.time，1 天 = 1440 分）。
##
## 公開 API：
##   const KEY := "moon_supper_evening_guests"   # 伺服器放進公開快照的抽象名單（只有居民 ID）
##   static func roster(record:Variant,time:float) -> Array[String]
##       受邀居民（玩家送果盤的對象）不重複、依 xiaoli、milu、aru 排序；絕不含玩家身分。
##       只在紀錄有效、紀錄年份＝今年、月宴 phase=="open"（正場，不含補辦）且在傍晚時程內才非空。
##   static func pose(snapshot:Dictionary,id:String,default_cell:Vector2i) -> Dictionary
##       沒有覆寫時回傳 {}；否則 {position:Vector2（格為單位、格中心 +0.5）, cell:Vector2i（floor）,
##       facing:Vector2i, walking:bool, at_table:bool}。名單優先讀 snapshot[KEY]，沒有才由
##       snapshot[MoonSupper.KEY]（只在伺服器）推導。
##
## 時程（年內日不變，一天內的分鐘）：18:00 起依居民錯開幾分鐘出門，沿廣場步道走 ≤ 20 分鐘，
##   18:30 前全員入座；22:00 起錯開離席，22:30 前全員到家；22:30 之後與 18:00 之前一律不覆寫。
## 路線：只走廣場與南側步道（38..44 × 28..32 與 (39,33)），以小型 BFS 規劃；
##   不踩長桌、告示板、居民攤位/家、出貨箱候選格、月宴攤與烤爐；物件、作物、樹林、屋頂擋路。
##   座位或路線不通時該居民不覆寫，留在原本位置照常可互動。

const Supper := preload("res://scripts/moon_supper.gd")
const Venue := preload("res://scripts/moon_supper_venue.gd")
const Community := preload("res://scripts/community.gd")
const Shipping := preload("res://scripts/shipping.gd")
const Weather := preload("res://scripts/weather.gd")

const KEY := "moon_supper_evening_guests"
const ORDER := ["xiaoli", "milu", "aru"]
## 與 village.gd 的居民預設格一致。
const HOMES := {"xiaoli": Vector2i(43, 29), "milu": Vector2i(44, 31), "aru": Vector2i(38, 29)}
## 出門／離席的錯開分鐘。
const OFFSETS := {"xiaoli": 0.0, "milu": 3.0, "aru": 6.0}
const START := 1080.0
const LEAVE := 1320.0
const END := 1350.0
const STEP_MINUTES := 1.5
const WALK_MAX := 20.0
const BOARD := Vector2i(40, 29)
const BLOCK_LAYERS := ["objects", "crops", "forest", "roofs"]
## 每個長桌候選格的入座位置：居民 → 首選座位；FALLBACK 為首選被佔時依序替補。
const SEATS := {
	"39,30": {"xiaoli": Vector2i(39, 29), "milu": Vector2i(40, 30), "aru": Vector2i(38, 30)},
	"39,31": {"xiaoli": Vector2i(40, 30), "milu": Vector2i(38, 30), "aru": Vector2i(38, 31)},
	"40,31": {"xiaoli": Vector2i(40, 30), "milu": Vector2i(41, 30), "aru": Vector2i(39, 32)},
}
## 長桌在 (39,31) 時 (39,32) 只能從桌子本身進出，因此不列入。
const FALLBACK := {
	"39,30": [Vector2i(38, 31)],
	"39,31": [],
	"40,31": [],
}

# ---------- 名單 ----------

static func _tod(time: float) -> float:
	return fposmod(Weather.safe_time(time), Weather.DAY_SECONDS)

static func _window(time: float) -> bool:
	var tod := _tod(time)
	return tod >= START and tod < END

static func _canonical(ids: Variant) -> Array[String]:
	var out: Array[String] = []
	if not (ids is Array):
		return out
	for id: String in ORDER:
		if (ids as Array).has(id):
			out.append(id)
	return out

static func roster(record: Variant, time: float) -> Array[String]:
	var none: Array[String] = []
	if not _window(time):
		return none
	var cal: Dictionary = Supper.calendar(time)
	if String(cal["phase"]) != "open" or not Supper.valid(record) or (record as Dictionary).is_empty() or int(record["year"]) != int(cal["year"]):
		return none
	var invited: Array = []
	var players: Dictionary = record["players"]
	for who in players:
		var g: String = String(players[who]["guest"])
		if g != "" and not invited.has(g):
			invited.append(g)
	return _canonical(invited)

## 公開名單優先；沒有時（伺服器）才由紀錄推導。公開鍵格式不對視為空，不回頭讀紀錄。
static func _snapshot_roster(snapshot: Dictionary, time: float) -> Array[String]:
	if snapshot.has(KEY):
		return _canonical(snapshot[KEY])
	if snapshot.has(Supper.KEY):
		return roster(snapshot[Supper.KEY], time)
	var none: Array[String] = []
	return none

# ---------- 座位與路線 ----------

static func _key(c: Vector2i) -> String:
	return "%d,%d" % [c.x, c.y]

static func _layer_blocked(snapshot: Dictionary, c: Vector2i) -> bool:
	var k := _key(c)
	for layer: String in BLOCK_LAYERS:
		var d: Variant = snapshot.get(layer, {})
		if d is Dictionary and (d as Dictionary).has(k):
			return true
	return false

## 永遠不站、不穿越的固定設施格（不論長桌在哪）。
static func _fixed(c: Vector2i) -> bool:
	if c == BOARD or c in HOMES.values() or c in Shipping.CANDIDATES or c in Venue.SITES.values():
		return true
	return false

static func _plaza(c: Vector2i) -> bool:
	return (c.x >= 38 and c.x <= 44 and c.y >= 28 and c.y <= 32) or c == Vector2i(39, 33)

static func _seat_ok(snapshot: Dictionary, c: Vector2i) -> bool:
	return _plaza(c) and not _fixed(c) and not (c in Community.CANDIDATES) and not _layer_blocked(snapshot, c)

## 三位居民的座位（與名單無關，誰先到誰後到都不變）。沒有座位的居民不在結果中。
static func seats(snapshot: Dictionary, table: Vector2i) -> Dictionary:
	var out: Dictionary = {}
	var tk := _key(table)
	if not SEATS.has(tk):
		return out
	var taken: Dictionary = {}
	for id: String in ORDER:
		var pick: Variant = null
		var first: Vector2i = SEATS[tk][id]
		if _seat_ok(snapshot, first) and not taken.has(first):
			pick = first
		else:
			# 替補只用其他居民首選以外的格子，避免搶走別人原本可坐的位子。
			for c: Vector2i in FALLBACK[tk]:
				if _seat_ok(snapshot, c) and not taken.has(c):
					pick = c
					break
		if pick != null:
			taken[pick] = true
			out[id] = pick
	return out

static func _walkable(snapshot: Dictionary, c: Vector2i, table: Vector2i) -> bool:
	return _plaza(c) and c != table and not _fixed(c) and not _layer_blocked(snapshot, c)

## 廣場內的小型 BFS；回傳 [起點, ..., 座位]，不通回傳 []。
static func _path(snapshot: Dictionary, from: Vector2i, to: Vector2i, table: Vector2i) -> Array:
	var came: Dictionary = {from: from}
	var queue: Array = [from]
	var dirs := [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]
	var head := 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		if cur == to:
			var path: Array = [cur]
			while cur != from:
				cur = came[cur]
				path.push_front(cur)
			return path
		for d: Vector2i in dirs:
			var n: Vector2i = cur + d
			if came.has(n) or not _walkable(snapshot, n, table):
				continue
			came[n] = cur
			queue.append(n)
	return []

# ---------- 姿勢 ----------

static func _center(c: Vector2i) -> Vector2:
	return Vector2(c) + Vector2(0.5, 0.5)

static func _toward(from: Vector2i, to: Vector2i) -> Vector2i:
	var d := to - from
	if d.x != 0:
		return Vector2i(signi(d.x), 0)
	return Vector2i(0, signi(d.y))

static func _out(pos: Vector2, facing: Vector2i, walking: bool, at_table: bool) -> Dictionary:
	return {"position": pos, "cell": Vector2i(floori(pos.x), floori(pos.y)), "facing": facing,
		"walking": walking, "at_table": at_table}

static func _along(path: Array, progress: float) -> Dictionary:
	var n := path.size() - 1
	var s := clampf(progress, 0.0, 1.0) * float(n)
	var i := mini(int(floor(s)), n - 1)
	var a: Vector2i = path[i]
	var b: Vector2i = path[i + 1]
	return _out(_center(a).lerp(_center(b), s - float(i)), b - a, true, false)

static func pose(snapshot: Dictionary, id: String, default_cell: Vector2i) -> Dictionary:
	if not HOMES.has(id) or not _plaza(default_cell):
		return {}
	var picnic:Variant=snapshot.get("picnic",false)
	if str(snapshot.get("region_id", "home")) != "home" or not picnic is bool or not picnic:
		return {}
	var time: float = Weather.safe_time(snapshot.get("time", null))
	if not snapshot.has("time") or not _window(time) or String(Supper.calendar(time)["phase"]) != "open":
		return {}
	if not _snapshot_roster(snapshot, time).has(id):
		return {}
	var table := Community.table_cell(snapshot)
	if table == Community.NO_CELL:
		return {}
	var assigned := seats(snapshot, table)
	if not assigned.has(id):
		return {}
	var seat: Vector2i = assigned[id]
	var path := _path(snapshot, default_cell, seat, table)
	if path.size() < 2:
		return {}
	var dur := minf(float(path.size() - 1) * STEP_MINUTES, WALK_MAX)
	var depart: float = START + float(OFFSETS[id])
	var leave: float = LEAVE + float(OFFSETS[id])
	var tod := _tod(time)
	if tod < depart:
		return _out(_center(default_cell), path[1] - path[0], false, false)
	if tod < depart + dur:
		return _along(path, (tod - depart) / dur)
	if tod < leave:
		return _out(_center(seat), _toward(seat, table), false, true)
	if tod < leave + dur:
		var back := path.duplicate()
		back.reverse()
		return _along(back, (tod - leave) / dur)
	return _out(_center(default_cell), Vector2i.DOWN, false, false)
