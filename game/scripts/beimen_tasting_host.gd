extends RefCounted
## 北門鹹甜交換桌：公開步行與站姿（純投影；無節點、無 IO、無亂數、無系統時鐘）。
##
## 位置只由「地區世界時鐘 time」決定，所以同一個 time 的所有客戶端算出完全相同的 Vector2。
##
## 契約
##   pose(now) -> Dictionary
##     非活動時間（正場以外：10:00 前、19:00 後、補玩日、其他日期）回傳 {}（沒有公開姿勢）。
##     活動時間回傳：
##       id        "beimen_tasting_host"
##       name      該年攤主（奇數年 阿曬，偶數年 海蘭；取自 beimen_tasting.story）
##       position  Vector2，格子中心座標（cell + 0.5）
##       pose      "walk" | "stand"
##       facing    Vector2i 單位方向（上一段路徑的方向；起點時朝向第一步）
##       year, target（站定格）, raining
##   pose_at(now, raining) 與 pose 相同，但天氣由呼叫端給（測試用；北門第 21 日在天氣循環裡
##     永遠是晴天，雨天路線只能經由這個入口驗證）。
##   walk_minutes(year) -> 18..35（遊戲分鐘，每年固定）。
##   route(spawn, stand) -> Array[Vector2i]：BFS 路徑（含起訖）；任何格都通過 Salt.blocked 與
##     桌格檢查，找不到時為空。
## 本檔不改碰撞與 SaltPan 規則，也不碰一般 SALT_WORKER 的日常流程。

const Event := preload("res://scripts/beimen_tasting.gd")
const Venue := preload("res://scripts/beimen_tasting_venue.gd")
const Salt := preload("res://scripts/salt_pan.gd")

const ID := Venue.HOST_KEY
const MIN_WALK := 18
const MAX_WALK := 35
## 奇數年阿曬從工寮南側一格出發；偶數年海蘭從東南空地出發（不同出生點）。
const SPAWN_ODD := Vector2i(44, 18)
const SPAWN_EVEN := Vector2i(47, 28)
## 站在桌子旁一格（桌格本身是互動點，人不站在桌上）。
const STAND_OPEN := Vector2i(40, 35)
const STAND_SHELTER := Vector2i(42, 18)

static var _routes := {}

static func walk_minutes(year: int) -> int:
	return MIN_WALK + posmod(maxi(year, 1) * 7, MAX_WALK - MIN_WALK + 1)

static func spawn_cell(year: int) -> Vector2i:
	return SPAWN_ODD if posmod(year, 2) == 1 else SPAWN_EVEN

static func stand_cell(raining: bool) -> Vector2i:
	return STAND_SHELTER if raining else STAND_OPEN

static func _table_cells() -> Array:
	var out: Array = []
	for d: Dictionary in [Venue.OPEN_SITES, Venue.SHELTER_SITES]:
		for k: String in d:
			if d[k] not in out:
				out.append(d[k])
	return out

static func walkable(p: Vector2i) -> bool:
	return Salt.land(p) and not Salt.blocked(p) and p not in _table_cells()

static func route(spawn: Vector2i, stand: Vector2i) -> Array[Vector2i]:
	var key := [spawn, stand]
	if _routes.has(key):
		return _routes[key]
	var result: Array[Vector2i] = []
	if walkable(spawn) and walkable(stand):
		var prev := {spawn: spawn}
		var queue: Array[Vector2i] = [spawn]
		var head := 0
		while head < queue.size() and not prev.has(stand):
			var cur := queue[head]
			head += 1
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n := cur + d
				if not prev.has(n) and walkable(n):
					prev[n] = cur
					queue.append(n)
		if prev.has(stand):
			var c := stand
			while c != spawn:
				result.push_front(c)
				c = prev[c]
			result.push_front(spawn)
	_routes[key] = result
	return result

static func _along(path: Array[Vector2i], fraction: float) -> Dictionary:
	var steps := path.size() - 1
	if steps <= 0:
		return {"position": Vector2(path[0]) + Vector2(0.5, 0.5), "facing": Vector2i(0, 1), "moving": false}
	var f := clampf(fraction, 0.0, 1.0) * float(steps)
	var i := mini(int(floorf(f)), steps - 1)
	var a := path[i]
	var b := path[i + 1]
	var pos := (Vector2(a) + Vector2(0.5, 0.5)).lerp(Vector2(b) + Vector2(0.5, 0.5), f - float(i))
	return {"position": pos, "facing": b - a, "moving": fraction < 1.0}

static func pose_at(now: float, raining: bool) -> Dictionary:
	var cal := Event.calendar(now)
	if cal.phase != "open":
		return {}
	var year := int(cal.year)
	var path := route(spawn_cell(year), stand_cell(raining))
	if path.is_empty():
		return {}
	var elapsed := float(int(cal.minute) - Event.OPEN_MINUTE) + (fposmod(now, 1.0) if is_finite(now) else 0.0)
	var fraction := elapsed / float(walk_minutes(year))
	var step := _along(path, fraction)
	var facing: Vector2i = step.facing
	if not step.moving and path.size() > 1:
		facing = path[-1] - path[-2]
	return {
		"id": ID, "name": str(Event.story(year).host), "position": step.position,
		"pose": "walk" if step.moving else "stand", "facing": facing, "year": year,
		"target": stand_cell(raining), "raining": raining,
	}

static func pose(now: float) -> Dictionary:
	return pose_at(now, Salt.raining(now))
