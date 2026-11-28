extends SceneTree
## Pure geometry checks for scripts/xinshe_market.gd (no World, no scene). Includes an independent BFS cross-check.
## Run: Godot --headless --path game --script res://tests/test_xinshe_market.gd
const Market = preload("res://scripts/xinshe_market.gd")

var checks := 0
var failures := 0

func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL " + message)

## BFS over the whole map using blocked().
func reach_blocked(start: Vector2i) -> Dictionary:
	return _bfs(start, func(c: Vector2i) -> bool: return Market.blocked(c))

## Independent BFS from raw rectangles (does not call land/blocked/terrain).
func reach_raw(start: Vector2i) -> Dictionary:
	return _bfs(start, func(c: Vector2i) -> bool:
		if not Market.BOUNDS.has_point(c) or c == Market.STATION or c in Market.TREES:
			return true
		for r: Rect2i in Market.CLIFFS + Market.PROPS:
			if r.has_point(c):
				return true
		return false)

func _bfs(start: Vector2i, wall: Callable) -> Dictionary:
	var seen := {}
	if wall.call(start):
		return seen
	var queue: Array[Vector2i] = [start]
	seen[start] = true
	var head := 0
	while head < queue.size():
		var c: Vector2i = queue[head]
		head += 1
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + d
			if n.x < 0 or n.y < 0 or n.x >= Market.SIZE.x or n.y >= Market.SIZE.y:
				continue
			if seen.has(n) or wall.call(n):
				continue
			seen[n] = true
			queue.append(n)
	return seen

func _init() -> void:
	# Constants.
	expect(Market.REGION == "xinshe", "region id")
	expect(Market.NAME == "臺中・新社山城", "name")
	expect(Market.SIZE == Vector2i(80, 60), "size")
	expect(Market.POINT_PREFIX == "xinshe:", "prefix")
	expect(Market.STATION == Vector2i(20, 26), "station")
	expect(Market.ARRIVAL == Vector2(21.5, 26.5), "arrival")
	expect(absf(Market.LONLAT.x - 120.81) < 0.2 and absf(Market.LONLAT.y - 24.23) < 0.2, "lonlat near Xinshe")
	expect(Rect2i(Vector2i.ZERO, Market.SIZE).encloses(Market.BOUNDS), "bounds inside map")
	expect(Market.BOUNDS.position.x >= 17 and Market.BOUNDS.end.x - 1 <= 54, "bounds x17..54")
	expect(Market.BOUNDS.position.y >= 14 and Market.BOUNDS.end.y - 1 <= 40, "bounds y14..40")

	# Land / blocked basics.
	expect(not Market.land(Vector2i(-1, 0)) and not Market.land(Vector2i(79, 59)), "outside map is not land")
	expect(Market.blocked(Vector2i(0, 0)) and Market.blocked(Vector2i(80, 60)), "outside map blocked")
	expect(Market.land(Market.ARRIVAL) and not Market.blocked(Market.ARRIVAL), "arrival standable")
	expect(Market.blocked(Market.STATION), "station cell is solid")
	expect(Market.cell(Vector2(21.9, 26.1)) == Vector2i(21, 26), "cell floors Vector2")
	expect(Market.land(Vector2(21.5, 26.5)) == Market.land(Vector2i(21, 26)), "Vector2 and cell agree")
	for rect: Rect2i in Market.CLIFFS:
		expect(not Market.land(rect.position) and Market.blocked(rect.position), "cliff corner blocked %s" % rect)
	for rect: Rect2i in Market.PROPS:
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				expect(Market.land(Vector2i(x, y)) and Market.blocked(Vector2i(x, y)), "prop cell blocked %d,%d" % [x, y])
	expect(Market.protected(Vector2i(30, 25)), "region is protected")

	# Footprints: inside bounds, off cliffs, not overlapping each other, not on lanes.
	for rect: Rect2i in Market.PROPS:
		expect(Market.BOUNDS.encloses(rect), "prop inside bounds %s" % rect)
		for cliff: Rect2i in Market.CLIFFS:
			expect(not rect.intersects(cliff), "prop off cliff %s" % rect)
		for lane: Rect2i in Market.LANES:
			expect(not rect.intersects(lane), "prop off lane %s" % rect)
	expect(not Market.SHED.intersects(Market.FRUIT_STALL) and not Market.SHED.intersects(Market.FLOWER_STALL)
		and not Market.FRUIT_STALL.intersects(Market.FLOWER_STALL), "props disjoint")
	for lane: Rect2i in Market.LANES:
		expect(Market.BOUNDS.encloses(lane), "lane inside bounds %s" % lane)
		for cliff: Rect2i in Market.CLIFFS:
			expect(not lane.intersects(cliff), "lane off cliff %s" % lane)

	# Sites.
	expect(Market.SITES.has("mushrooms") and Market.SITES.has("fruit") and Market.SITES.has("flowers"), "three sites")
	expect(Market.SITES.size() == 3 and Market.ORDER.size() == 3, "only three sites")
	var from_arrival := reach_blocked(Market.cell(Market.ARRIVAL))
	var raw := reach_raw(Market.cell(Market.ARRIVAL))
	for key: String in Market.SITES:
		var c: Vector2i = Market.SITES[key]
		expect(not Market.blocked(c), "site standable " + key)
		expect(from_arrival.has(c), "site reachable from arrival " + key)
		expect(raw.has(c), "site reachable (raw BFS) " + key)
		expect(Market.ORDER.has(key) and Market.LABELS.has(key) and Market.CASE.has(key), "site content " + key)
		for rect: Rect2i in Market.PROPS:
			expect(not rect.has_point(c), "site not inside prop " + key)
	expect(Market.SHED.grow(1).has_point(Market.SITES["mushrooms"]), "mushroom site beside shed")
	expect(Market.FRUIT_STALL.grow(1).has_point(Market.SITES["fruit"]), "fruit site beside stall")
	expect(Market.FLOWER_STALL.grow(1).has_point(Market.SITES["flowers"]), "flower site beside stall")

	# BFS cross-check: both searches agree and cover every walkable cell (connected region, no pockets).
	var walkable := 0
	for y in Market.SIZE.y:
		for x in Market.SIZE.x:
			var c := Vector2i(x, y)
			var open := not Market.blocked(c)
			if open:
				walkable += 1
			expect(open == from_arrival.has(c), "blocked-BFS covers walkable %s" % c)
			expect(from_arrival.has(c) == raw.has(c), "BFS cross-check %s" % c)
			if Market.terrain(c) == "cliff":
				expect(not open, "cliff terrain is blocked %s" % c)
	expect(walkable == from_arrival.size() and walkable > 300, "walkable region is one connected component")
	# Station reachable from beside (neighbour of station walkable), and lanes touch each other.
	expect(from_arrival.has(Vector2i(19, 26)) and from_arrival.has(Vector2i(20, 25)), "station can be walked around")

	# Terrain.
	var allowed := ["hill", "grass", "path", "flowers", "yard", "cliff"]
	var seen_terrain := {}
	for y in Market.SIZE.y:
		for x in Market.SIZE.x:
			var t: String = Market.terrain(Vector2i(x, y))
			seen_terrain[t] = true
			expect(allowed.has(t), "terrain value %s" % t)
			expect((t == "cliff") == not Market.land(Vector2i(x, y)), "cliff iff not land %d,%d" % [x, y])
	for t: String in allowed:
		expect(seen_terrain.has(t), "terrain used " + t)
	expect(Market.terrain(Vector2i(30, 25)) == "path", "lane is path")
	expect(Market.terrain(Market.SHED.position) == "yard", "shed footprint is yard")
	expect(Market.terrain(Market.FLOWER_BEDS[0].position) == "flowers", "flower bed")
	expect(Market.terrain(Market.TERRACES[1].position) == "hill", "terrace patch")
	expect(Market.terrain(Vector2i(0, 0)) == "cliff", "outside is cliff")
	expect(Market.terrain(Vector2(30.5, 25.5)) == "path", "terrain accepts Vector2")
	for lane: Rect2i in Market.LANES:
		for y in range(lane.position.y, lane.end.y):
			for x in range(lane.position.x, lane.end.x):
				expect(not Market.blocked(Vector2i(x, y)) or Vector2i(x, y) == Market.STATION, "lane walkable %d,%d" % [x, y])

	# points().
	var all := Market.points()
	expect(all.size() == 3, "points() default returns all")
	for key: String in Market.SITES:
		var id: String = Market.POINT_PREFIX + key
		expect(all.has(id), "point id " + id)
		expect(all[id] == Vector2(Market.SITES[key]) + Vector2(0.5, 0.5), "point at cell centre " + id)
		var near := Market.points(all[id])
		expect(near.has(id), "point near itself " + id)
	expect(Market.points(Vector2(1000, 1000)).is_empty(), "far away has no points")
	expect(Market.points(Market.ARRIVAL).is_empty(), "arrival has no point in reach")
	expect(Market.points(Vector2(35.5, 24.5)).size() == 1, "one point near shed")

	# Text.
	for key: String in Market.SITES:
		var c: Dictionary = Market.copy(key)
		for field in ["title", "text", "next"]:
			expect(c.has(field) and c[field] is String and not (c[field] as String).is_empty(), "case %s.%s" % [key, field])
		expect(Market.LABELS[key] is String and not (Market.LABELS[key] as String).is_empty(), "label " + key)
	expect(Market.copy("nope").is_empty(), "unknown site empty copy")
	var dup := Market.copy("fruit")
	dup["title"] = "x"
	expect(Market.CASE["fruit"]["title"] != "x", "copy is deep")
	var tr := Market.transfer()
	expect(tr.region == "xinshe" and tr.cell == Market.STATION and tr.arrival == Market.ARRIVAL and tr.size == Market.SIZE, "transfer data")

	print("xinshe_market: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
