extends RefCounted
## 茂叔的巡場依公開遊戲時間與可通行格決定。世界端提供同一套地圖碰撞。

const Show := preload("res://scripts/wangan_harvest_show.gd")
const PLAZA := Rect2i(38, 27, 11, 7)
const ORIGINS := [Vector2i(47, 29), Vector2i(47, 28), Vector2i(46, 30), Vector2i(44, 28)]
const DIRECTIONS := [Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN]
const STEP_MINUTES := 1.5
const LOOK_MINUTES := 3.0

static func center(cell: Vector2i) -> Vector2:
	return Vector2(cell) + Vector2(0.5, 0.5)

static func pose(snapshot: Dictionary, can_stand: Callable, can_cross: Callable) -> Dictionary:
	var time := float(snapshot.get("time", 0.0))
	if not snapshot.get("picnic", false) or not Show.ceremony_open(time):
		return {}
	var venue := Show.venue_cell(snapshot)
	var route := _route(venue, can_stand, can_cross)
	if route.is_empty():
		return {}
	var minutes := fposmod(time, float(Show.DAY_MINUTES)) - Show.CEREMONY_MINUTE
	var steps := route.size() - 1
	var pause_step := mini(2, steps - 1)
	if pause_step > 0:
		var pause_start := float(pause_step) * STEP_MINUTES
		if minutes >= pause_start and minutes < pause_start + LOOK_MINUTES:
			var stop: Vector2i = route[pause_step]
			return _at(center(stop), venue - stop, false, "looking")
		if minutes >= pause_start + LOOK_MINUTES:
			minutes -= LOOK_MINUTES
	return _follow(route, venue, minutes)

static func _at(position: Vector2, facing: Vector2i, walking: bool, stage: String) -> Dictionary:
	return {"position":position, "facing":facing, "walking":walking, "stage":stage}

static func arrival(venue: Vector2i, minutes: float, can_stand: Callable, can_cross: Callable) -> Dictionary:
	if minutes < 0.0: return {}
	var route := _route(venue, can_stand, can_cross)
	if route.is_empty(): return {}
	return _follow(route, venue, minutes)

static func _follow(route: Array[Vector2i], venue: Vector2i, minutes: float) -> Dictionary:
	var traveled := minutes / STEP_MINUTES
	var steps := route.size() - 1
	if traveled >= steps:
		var end: Vector2i = route[-1]
		return _at(center(end), venue - end, false, "hosting")
	var index := floori(traveled)
	var from: Vector2i = route[index]
	var to: Vector2i = route[index + 1]
	return _at(center(from).lerp(center(to), traveled - index), to - from, true, "walking")

static func _route(venue: Vector2i, can_stand: Callable, can_cross: Callable) -> Array[Vector2i]:
	var goal_cells: Array[Vector2i] = []
	for offset: Vector2i in DIRECTIONS:
		var candidate := venue + offset
		if PLAZA.has_point(candidate) and candidate != Show.CELL and can_stand.call(candidate):
			goal_cells.append(candidate)
	if goal_cells.is_empty():
		return []
	for start: Vector2i in ORIGINS:
		if start == venue or not can_stand.call(start):
			continue
		var previous := _visited(start, goal_cells[0], venue, can_stand, can_cross)
		for goal: Vector2i in goal_cells:
			if not previous.has(goal):
				continue
			var path: Array[Vector2i] = [goal]
			while goal != start:
				goal = previous[goal]
				path.push_front(goal)
			return path
	# 格子被隔開時，沿用安全的展桌鄰格。主持人留在那裡，玩家仍可以交談。
	return [goal_cells[0]]

static func _visited(start: Vector2i, preferred: Vector2i, venue: Vector2i,
		can_stand: Callable, can_cross: Callable) -> Dictionary:
	var previous := {start:start}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size() and not previous.has(preferred):
		var cell := queue[head]
		head += 1
		for offset: Vector2i in DIRECTIONS:
			var next := cell + offset
			if not PLAZA.has_point(next) or next == venue or next == Show.CELL or previous.has(next):
				continue
			if can_stand.call(next) and can_cross.call(cell, next):
				previous[next] = cell
				queue.append(next)
	return previous
