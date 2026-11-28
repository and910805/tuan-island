extends SceneTree
## Pure geometry checks for scripts/madou_orchard.gd (no World, no scene). Includes independent BFS cross-checks.
## Run: Godot --headless --path game --script res://tests/test_madou_orchard.gd
const Orchard = preload("res://scripts/madou_orchard.gd")

var checks := 0
var failures := 0

func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL " + message)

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
			if n.x < 0 or n.y < 0 or n.x >= Orchard.SIZE.x or n.y >= Orchard.SIZE.y:
				continue
			if seen.has(n) or wall.call(n):
				continue
			seen[n] = true
			queue.append(n)
	return seen

func reach_blocked(start: Vector2i) -> Dictionary:
	return _bfs(start, func(c: Vector2i) -> bool: return Orchard.blocked(c))

## Independent BFS from raw rectangles (does not call land/blocked/terrain).
func reach_raw(start: Vector2i) -> Dictionary:
	return _bfs(start, func(c: Vector2i) -> bool:
		if not Orchard.BOUNDS.has_point(c) or c == Orchard.STATION or c in Orchard.ORCHARD_TREES or c in Orchard.WINDBREAK:
			return true
		for r: Rect2i in Orchard.PROPS:
			if r.has_point(c):
				return true
		if not Orchard.BRIDGE.has_point(c):
			for r: Rect2i in Orchard.WATERS:
				if r.has_point(c):
					return true
		return false)

## BFS that may only step on path/yard/orchard terrain (no grass bank or water underfoot).
func reach_lane(start: Vector2i) -> Dictionary:
	return _bfs(start, func(c: Vector2i) -> bool:
		if Orchard.blocked(c):
			return true
		var t: String = Orchard.terrain(c)
		return t != "path" and t != "yard" and t != "orchard")

func _init() -> void:
	# Constants.
	expect(Orchard.REGION == "madou", "region id")
	expect(Orchard.NAME == "臺南・麻豆柚園", "name")
	expect(Orchard.SIZE == Vector2i(80, 60), "size")
	expect(Orchard.BOUNDS == Rect2i(12, 13, 47, 28), "bounds")
	expect(Orchard.STATION == Vector2i(15, 27), "station")
	expect(Orchard.ARRIVAL == Vector2(16.5, 27.5), "arrival")
	expect(Orchard.POINT_PREFIX == "madou:", "prefix")
	expect(is_equal_approx(Orchard.REACH, 2.8), "reach")
	expect(Orchard.LONLAT == Vector2(120.25, 23.183), "lonlat")
	expect(Rect2i(Vector2i.ZERO, Orchard.SIZE).encloses(Orchard.BOUNDS), "bounds inside map")

	# Land / blocked basics.
	expect(Orchard.terrain(Vector2i(0, 0)) == "outside" and Orchard.terrain(Vector2i(11, 27)) == "outside", "outside terrain")
	expect(not Orchard.land(Vector2i(-1, 0)) and not Orchard.land(Vector2i(79, 59)), "outside is not land")
	expect(Orchard.blocked(Vector2i(0, 0)) and Orchard.blocked(Vector2i(80, 60)), "outside blocked")
	expect(Orchard.land(Orchard.ARRIVAL) and not Orchard.blocked(Orchard.ARRIVAL), "arrival standable")
	expect(Orchard.blocked(Orchard.STATION) and Orchard.land(Orchard.STATION), "station cell is solid")
	expect(Orchard.cell(Vector2(16.9, 27.1)) == Vector2i(16, 27), "cell floors Vector2")
	expect(Orchard.cell(Vector2(-0.5, -0.5)) == Vector2i(-1, -1), "cell floors negatives")
	expect(Orchard.terrain(Vector2(30.5, 27.5)) == Orchard.terrain(Vector2i(30, 27)), "Vector2 and cell agree")

	# Protection: every cell, inside or outside, including every site and tree.
	expect(Orchard.protected(Vector2i(30, 23)) and Orchard.protected(Vector2i(0, 0)) and Orchard.protected(Vector2(1000, -5)), "region is protected")
	for y in Orchard.SIZE.y:
		for x in Orchard.SIZE.x:
			if not Orchard.protected(Vector2i(x, y)):
				expect(false, "protected everywhere %d,%d" % [x, y])
	for key: String in Orchard.ORDER:
		expect(Orchard.protected(Orchard.SITES[key]), "site protected " + key)

	# Water, ditch, bridge and banks.
	for r: Rect2i in Orchard.WATERS:
		expect(Orchard.BOUNDS.encloses(r), "water inside bounds %s" % r)
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var c := Vector2i(x, y)
				if Orchard.BRIDGE.has_point(c):
					continue
				expect(Orchard.water(c) and Orchard.blocked(c) and not Orchard.land(c), "water cell blocked %s" % c)
	expect(Orchard.BOUNDS.encloses(Orchard.BRIDGE) and Orchard.DITCH.encloses(Orchard.BRIDGE), "bridge crosses ditch")
	for y in range(Orchard.BRIDGE.position.y, Orchard.BRIDGE.end.y):
		for x in range(Orchard.BRIDGE.position.x, Orchard.BRIDGE.end.x):
			expect(Orchard.terrain(Vector2i(x, y)) == "path" and not Orchard.blocked(Vector2i(x, y)), "bridge walkable %d,%d" % [x, y])
	# The ditch separates west from east everywhere except the bridge.
	for y in range(Orchard.DITCH.position.y, Orchard.DITCH.end.y):
		var crossing := Orchard.BRIDGE.position.y <= y and y < Orchard.BRIDGE.end.y
		expect(Orchard.blocked(Vector2i(Orchard.DITCH.position.x, y)) != crossing, "ditch wall except bridge y=%d" % y)
	expect(Orchard.water(Vector2(23.5, 20.5)) and not Orchard.water(Vector2(22.5, 20.5)), "ditch edge")
	expect(Orchard.water(Vector2(30.5, 19.5)) and Orchard.water(Vector2(30.5, 33.5)) and Orchard.water(Vector2(56.5, 30.5)), "feeder, drain, river")
	# Feeder runs along every row head; ditches are one cell off the main ditch (a dry culvert cell, walkable).
	for f: Rect2i in Orchard.ORCHARDS:
		expect(f.position.x >= Orchard.FEEDER.position.x - 1 and f.end.x <= Orchard.FEEDER.end.x, "feeder spans row %s" % f)
		expect(Orchard.BOUNDS.encloses(f), "row inside bounds %s" % f)
		for w: Rect2i in Orchard.WATERS:
			expect(not f.intersects(w), "row off water %s" % f)
	expect(Orchard.FEEDER.position.x == Orchard.DITCH.end.x + 1 and Orchard.DRAIN.position.x == Orchard.DITCH.end.x + 1, "ditches branch near main ditch")
	expect(not Orchard.blocked(Vector2i(24, 19)) and not Orchard.blocked(Vector2i(24, 33)), "culvert cells walkable")
	expect(Orchard.FEEDER.end.x == Orchard.RIVER.position.x and Orchard.DRAIN.end.x == Orchard.RIVER.position.x, "ditches drain to river")
	var bank_count := 0
	for y in Orchard.SIZE.y:
		for x in Orchard.SIZE.x:
			var c := Vector2i(x, y)
			if Orchard.bank(c):
				bank_count += 1
				expect(Orchard.land(c) and not Orchard.water(c), "bank is dry land %s" % c)
	expect(bank_count > 80, "banks exist")
	expect(not Orchard.bank(Vector2i(23, 27)) and not Orchard.bank(Vector2i(0, 0)) and not Orchard.bank(Vector2i(23, 20)), "bridge, outside and water are not banks")

	# Footprints: inside bounds, off water, off lanes, disjoint.
	for rect: Rect2i in Orchard.PROPS:
		expect(Orchard.BOUNDS.encloses(rect), "prop inside bounds %s" % rect)
		for w: Rect2i in Orchard.WATERS:
			expect(not rect.intersects(w), "prop off water %s" % rect)
		for lane: Rect2i in Orchard.LANES:
			expect(not rect.intersects(lane), "prop off lane %s" % rect)
		for f: Rect2i in Orchard.ORCHARDS:
			expect(not rect.intersects(f), "prop off orchard %s" % rect)
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				expect(Orchard.land(Vector2i(x, y)) and Orchard.blocked(Vector2i(x, y)), "prop cell blocked %d,%d" % [x, y])
				expect(Orchard.terrain(Vector2i(x, y)) == "yard", "prop cell is yard %d,%d" % [x, y])
	expect(not Orchard.PROPS[0].intersects(Orchard.PROPS[1]), "props disjoint")
	for lane: Rect2i in Orchard.LANES:
		expect(Orchard.BOUNDS.encloses(lane), "lane inside bounds %s" % lane)
		for y in range(lane.position.y, lane.end.y):
			for x in range(lane.position.x, lane.end.x):
				var c := Vector2i(x, y)
				expect(Orchard.terrain(c) == "path" and not Orchard.blocked(c), "lane walkable path %s" % c)
	for yard: Rect2i in Orchard.YARDS:
		expect(Orchard.BOUNDS.encloses(yard), "yard inside bounds %s" % yard)
		for w: Rect2i in Orchard.WATERS:
			expect(not yard.intersects(w), "yard off water %s" % yard)
		for p: Rect2i in Orchard.PROPS:
			expect(not yard.intersects(p), "yard off prop %s" % yard)
	# Trees: orchard trees on orchard terrain, windbreak on grass; none on a site, lane or near the station.
	var tree_seen := {}
	for t: Vector2i in Orchard.ORCHARD_TREES:
		expect(Orchard.terrain(t) == "orchard" and Orchard.blocked(t), "orchard tree on orchard and solid %s" % t)
		expect(not tree_seen.has(t), "tree unique %s" % t)
		tree_seen[t] = true
	for t: Vector2i in Orchard.WINDBREAK:
		expect(Orchard.terrain(t) == "grass" and Orchard.blocked(t), "windbreak on grass and solid %s" % t)
		expect(t.distance_squared_to(Orchard.STATION) > 4, "windbreak away from station %s" % t)
		expect(not tree_seen.has(t), "tree unique %s" % t)
		tree_seen[t] = true
	for t: Vector2i in tree_seen:
		for key: String in Orchard.ORDER:
			expect(t != Orchard.SITES[key], "tree not on site %s" % key)
	expect(Orchard.ORCHARD_TREES.size() == 15 and Orchard.WINDBREAK.size() >= 20, "orchard and windbreak present")
	for row in Orchard.ORCHARDS.size():
		var n := 0
		for t: Vector2i in Orchard.ORCHARD_TREES:
			if Orchard.ORCHARDS[row].has_point(t):
				n += 1
		expect(n == 5, "five pomelo trees in row %d" % row)

	# Sites.
	expect(Orchard.ORDER == ["guide", "tree_a", "tree_b", "tree_c", "pack", "dock"], "order")
	expect(Orchard.SITES.keys() == Orchard.ORDER, "SITES keys in reading order")
	expect(Orchard.MAP.keys() == Orchard.ORDER, "MAP keys in reading order")
	expect(Orchard.SITES.size() == 6 and Orchard.LABELS.size() == 6 and Orchard.CASE.size() == 6 and Orchard.MAP.size() == 6, "six sites")
	var expected := {
		"guide": Vector2i(20, 27), "tree_a": Vector2i(27, 23), "tree_b": Vector2i(34, 23),
		"tree_c": Vector2i(41, 23), "pack": Vector2i(46, 27), "dock": Vector2i(53, 27),
	}
	var from_arrival := reach_blocked(Orchard.cell(Orchard.ARRIVAL))
	var raw := reach_raw(Orchard.cell(Orchard.ARRIVAL))
	var lane_only := reach_lane(Orchard.cell(Orchard.ARRIVAL))
	var last_x := -1
	for key: String in Orchard.ORDER:
		var c: Vector2i = Orchard.SITES[key]
		expect(c == expected[key], "site position " + key)
		expect(Orchard.MAP[key] == Orchard.POINT_PREFIX + key, "MAP id " + key)
		expect(Orchard.BOUNDS.has_point(c) and not Orchard.blocked(c), "site standable " + key)
		expect(not Orchard.bank(c), "site not on a bank " + key)
		expect(from_arrival.has(c), "site reachable from arrival " + key)
		expect(raw.has(c), "site reachable (raw BFS) " + key)
		expect(lane_only.has(c), "site reachable without grass or water " + key)
		expect(Orchard.LABELS.has(key) and Orchard.LABELS[key] is String and not (Orchard.LABELS[key] as String).is_empty(), "label " + key)
		expect(c.x > last_x, "sites run west to east " + key)
		last_x = c.x
	for key in ["tree_a", "tree_b", "tree_c"]:
		var c: Vector2i = Orchard.SITES[key]
		expect(Orchard.terrain(c) == "orchard", "tree site in orchard " + key)
		var row_rect: Rect2i = Orchard.ORCHARDS["abc".find(key.substr(5, 1))]
		expect(row_rect.has_point(c), "tree site in its row " + key)
		expect(c.y == 23, "tree sites share one row " + key)
	expect(Orchard.SITES["guide"].x < Orchard.DITCH.position.x and Orchard.SITES["tree_a"].x > Orchard.DITCH.end.x, "guide west of ditch, rows east")
	expect(Orchard.RIVER.position.x - Orchard.SITES["dock"].x <= 3, "dock beside the river")
	expect(Orchard.GUIDE_BOARD.grow(1).has_point(Orchard.SITES["guide"]), "guide beside board")
	expect(Orchard.PACK_BARN.grow(1).has_point(Orchard.SITES["pack"]), "pack beside barn")
	# Walking lane to every site: the lane to a row is a straight column down to the main lane.
	for key in ["tree_a", "tree_b", "tree_c"]:
		var c: Vector2i = Orchard.SITES[key]
		for y in range(c.y + 1, 28):
			expect(Orchard.terrain(Vector2i(c.x, y)) == "path" and not Orchard.blocked(Vector2i(c.x, y)), "lane to %s at y=%d" % [key, y])
	for x in range(16, 55):
		expect(not Orchard.blocked(Vector2i(x, 27)) and Orchard.terrain(Vector2i(x, 27)) == "path", "main lane %d" % x)

	# BFS cross-check: all walkable cells form one component, no pockets.
	var walkable := 0
	for y in Orchard.SIZE.y:
		for x in Orchard.SIZE.x:
			var c := Vector2i(x, y)
			var open := not Orchard.blocked(c)
			if open:
				walkable += 1
			expect(open == from_arrival.has(c), "blocked-BFS covers walkable %s" % c)
			expect(from_arrival.has(c) == raw.has(c), "BFS cross-check %s" % c)
			if Orchard.terrain(c) == "water" or Orchard.terrain(c) == "outside":
				expect(not open, "water/outside blocked %s" % c)
	expect(walkable == from_arrival.size() and walkable > 800, "walkable region is one connected component")
	expect(from_arrival.has(Vector2i(15, 26)) and from_arrival.has(Vector2i(15, 28)), "station can be walked around")

	# Terrain values.
	var allowed := ["outside", "grass", "path", "orchard", "yard", "water"]
	var seen_terrain := {}
	for y in Orchard.SIZE.y:
		for x in Orchard.SIZE.x:
			var t: String = Orchard.terrain(Vector2i(x, y))
			seen_terrain[t] = true
			expect(allowed.has(t), "terrain value %s" % t)
			expect((t == "outside") == not Orchard.BOUNDS.has_point(Vector2i(x, y)), "outside iff off bounds %d,%d" % [x, y])
			expect(Orchard.land(Vector2i(x, y)) == (t != "outside" and t != "water"), "land matches terrain %d,%d" % [x, y])
	for t: String in allowed:
		expect(seen_terrain.has(t), "terrain used " + t)
	expect(Orchard.terrain(Vector2i(30, 27)) == "path" and Orchard.terrain(Vector2i(28, 22)) == "orchard", "path and orchard samples")
	expect(Orchard.terrain(Vector2i(30, 19)) == "water" and Orchard.terrain(Vector2i(46, 29)) == "yard", "water and yard samples")
	expect(Orchard.terrain(Vector2i(46, 25)) == "yard" and Orchard.blocked(Vector2i(46, 25)), "barn is a solid yard")

	# points().
	var all := {}
	for key: String in Orchard.ORDER:
		var id: String = Orchard.POINT_PREFIX + key
		var center := Vector2(Orchard.SITES[key]) + Vector2(0.5, 0.5)
		var near := Orchard.points(center)
		expect(near.has(id) and near[id] == center, "point at cell centre " + id)
		all[id] = center
	expect(Orchard.points(Vector2(1000, 1000)).is_empty(), "far away has no points")
	expect(Orchard.points(Orchard.ARRIVAL).is_empty(), "arrival has no point in reach (station not handled here)")
	expect(not Orchard.points(Orchard.ARRIVAL).has(Orchard.POINT_PREFIX + "station"), "no station point")
	for id: String in Orchard.points(Vector2(30.5, 25.5)):
		expect(id.begins_with(Orchard.POINT_PREFIX), "prefix on " + id)
	expect(Orchard.points(Vector2(30.5, 27.5)).is_empty() and Orchard.points(Vector2(27.5, 23.5)).size() == 1, "only tree_a near its site")
	expect(Orchard.points(Vector2(20.5 + Orchard.REACH + 0.2, 27.5)).is_empty(), "just outside reach")
	expect(Orchard.points(Vector2(20.5 + Orchard.REACH - 0.1, 27.5)).has("madou:guide"), "just inside reach")
	expect(all.size() == 6, "six point ids")

	# Text: CASE is an array aligned with ORDER, Traditional Chinese.
	for i in Orchard.ORDER.size():
		var entry: Dictionary = Orchard.CASE[i]
		for field in ["title", "text"]:
			expect(entry.has(field) and entry[field] is String, "case %d.%s" % [i, field])
			expect(not (entry[field] as String).is_empty() and _has_cjk(entry[field]), "case %d.%s is Chinese" % [i, field])
		expect(_has_cjk(Orchard.LABELS[Orchard.ORDER[i]]), "label %d is Chinese" % i)
	expect(_has_cjk(Orchard.NAME), "name is Chinese")

	print("madou_orchard: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _has_cjk(s: String) -> bool:
	for i in s.length():
		var code := s.unicode_at(i)
		if code >= 0x4E00 and code <= 0x9FFF:
			return true
	return false
