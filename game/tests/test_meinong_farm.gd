extends SceneTree
## Pure geometry checks for scripts/meinong_farm.gd (no World, no scene). Includes independent BFS cross-checks.
## Run: Godot --headless --path game --script res://tests/test_meinong_farm.gd
const Farm = preload("res://scripts/meinong_farm.gd")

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
			if n.x < 0 or n.y < 0 or n.x >= Farm.SIZE.x or n.y >= Farm.SIZE.y:
				continue
			if seen.has(n) or wall.call(n):
				continue
			seen[n] = true
			queue.append(n)
	return seen

## BFS using the module's own blocked().
func reach_blocked(start: Vector2i) -> Dictionary:
	return _bfs(start, func(c: Vector2i) -> bool: return Farm.blocked(c))

## Independent BFS from raw rectangles (does not call land/blocked/terrain).
func reach_raw(start: Vector2i) -> Dictionary:
	return _bfs(start, func(c: Vector2i) -> bool:
		if not Farm.BOUNDS.has_point(c) or c == Farm.STATION or c in Farm.TREES or Farm.MEAL_TABLE.has_point(c):
			return true
		for r: Rect2i in Farm.PROPS:
			if r.has_point(c):
				return true
		if not Farm.BRIDGE.has_point(c):
			for r: Rect2i in Farm.WATERS:
				if r.has_point(c):
					return true
		return false)

## BFS that may only step on path/yard terrain (the "safe" route: no grass, field or water underfoot).
func reach_safe(start: Vector2i) -> Dictionary:
	return _bfs(start, func(c: Vector2i) -> bool:
		if Farm.blocked(c):
			return true
		var t: String = Farm.terrain(c)
		return t != "path" and t != "yard")

func _init() -> void:
	# Constants.
	expect(Farm.REGION == "meinong", "region id")
	expect(Farm.NAME == "高雄・美濃農庄", "name")
	expect(Farm.SIZE == Vector2i(80, 60), "size")
	expect(Farm.BOUNDS == Rect2i(12, 13, 51, 29), "bounds")
	expect(Farm.STATION == Vector2i(15, 28), "station")
	expect(Farm.ARRIVAL == Vector2(16.5, 28.5), "arrival")
	expect(Farm.POINT_PREFIX == "meinong:", "prefix")
	expect(is_equal_approx(Farm.REACH, 2.8), "reach")
	expect(Farm.LONLAT == Vector2(120.542, 22.897), "lonlat")
	expect(Rect2i(Vector2i.ZERO, Farm.SIZE).encloses(Farm.BOUNDS), "bounds inside map")
	expect(Farm.INVITE_DAY == 44 and Farm.MAIN_DAY == 45 and Farm.REPLAY_DAYS == [46, 47], "festival days")
	expect(Farm.OPEN_HOUR == 9 and Farm.CLOSE_HOUR == 20 and Farm.MEAL_HOUR == 18, "festival hours")

	# Land / blocked basics.
	expect(Farm.terrain(Vector2i(0, 0)) == "outside" and Farm.terrain(Vector2i(11, 28)) == "outside", "outside terrain")
	expect(not Farm.land(Vector2i(-1, 0)) and not Farm.land(Vector2i(79, 59)), "outside is not land")
	expect(Farm.blocked(Vector2i(0, 0)) and Farm.blocked(Vector2i(80, 60)), "outside blocked")
	expect(Farm.land(Farm.ARRIVAL) and not Farm.blocked(Farm.ARRIVAL), "arrival standable")
	expect(Farm.blocked(Farm.STATION) and Farm.land(Farm.STATION), "station cell is solid")
	expect(Farm.blocked(Farm.MEAL_TABLE.position) and not Farm.blocked(Farm.MEAL_TABLE.position+Vector2i.UP),"The shared meal table keeps the lane open")
	expect(Farm.cell(Vector2(16.9, 28.1)) == Vector2i(16, 28), "cell floors Vector2")
	expect(Farm.cell(Vector2(-0.5, -0.5)) == Vector2i(-1, -1), "cell floors negatives")
	expect(Farm.terrain(Vector2(30.5, 28.5)) == Farm.terrain(Vector2i(30, 28)), "Vector2 and cell agree")
	expect(Farm.protected(Vector2i(30, 25)) and Farm.protected(Vector2i(0, 0)), "region is protected")
	expect(not Farm.resource_allowed(Vector2i(60, 20)) and not Farm.resource_allowed(Vector2i(0, 0)), "no resource spawning")

	# Water, canal, bridge and banks.
	for r: Rect2i in Farm.WATERS:
		expect(Farm.BOUNDS.encloses(r), "water inside bounds %s" % r)
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var c := Vector2i(x, y)
				if Farm.BRIDGE.has_point(c):
					continue
				expect(Farm.water(c) and Farm.blocked(c) and not Farm.land(c), "water cell blocked %s" % c)
	expect(Farm.BOUNDS.encloses(Farm.BRIDGE) and Farm.CANAL.encloses(Rect2i(Farm.BRIDGE.position, Vector2i(2, 1))), "bridge crosses canal")
	for y in range(Farm.BRIDGE.position.y, Farm.BRIDGE.end.y):
		for x in range(Farm.BRIDGE.position.x, Farm.BRIDGE.end.x):
			expect(Farm.terrain(Vector2i(x, y)) == "path" and not Farm.blocked(Vector2i(x, y)), "bridge walkable %d,%d" % [x, y])
	# The canal separates west from east everywhere except the bridge.
	for y in range(Farm.CANAL.position.y, Farm.CANAL.end.y):
		var crossing := Farm.BRIDGE.position.y <= y and y < Farm.BRIDGE.end.y
		for x in range(Farm.CANAL.position.x, Farm.CANAL.end.x):
			expect(Farm.blocked(Vector2i(x, y)) != crossing, "canal wall except bridge %d,%d" % [x, y])
	expect(Farm.water(Vector2(23.5, 20.5)) and not Farm.water(Vector2(22.5, 20.5)), "canal edge")
	expect(Farm.water(Vector2(30.5, 19.5)) and Farm.water(Vector2(30.5, 32.5)), "feeder and drain are water")
	var bank_count := 0
	for y in Farm.SIZE.y:
		for x in Farm.SIZE.x:
			var c := Vector2i(x, y)
			if Farm.bank(c):
				bank_count += 1
				expect(Farm.land(c) and not Farm.water(c), "bank is dry land %s" % c)
	expect(bank_count > 60, "banks exist along canal and ditches")
	expect(Farm.bank(Vector2i(22, 20)) and Farm.bank(Vector2i(25, 22)), "canal banks both sides")
	expect(Farm.bank(Vector2i(30, 18)) and Farm.bank(Vector2i(30, 20)), "feeder banks")
	expect(Farm.bank(Vector2i(30, 31)) and Farm.bank(Vector2i(30, 33)), "drain banks")
	expect(not Farm.bank(Vector2i(24, 28)) and not Farm.bank(Vector2i(0, 0)) and not Farm.bank(Vector2i(24, 20)), "bridge, outside and water are not banks")
	# Irrigation links: ditches touch the canal, and the feeder runs along the field heads.
	expect(Farm.FEEDER.position.x == Farm.CANAL.end.x and Farm.DRAIN.position.x == Farm.CANAL.end.x, "ditches start at canal")
	for f: Rect2i in Farm.FIELDS:
		expect(f.position.x >= Farm.FEEDER.position.x and f.end.x <= Farm.FEEDER.end.x, "feeder spans field %s" % f)
		expect(Farm.BOUNDS.encloses(f), "field inside bounds %s" % f)
		for w: Rect2i in Farm.WATERS:
			expect(not f.intersects(w), "field off water %s" % f)
		for y in range(f.position.y, f.end.y):
			for x in range(f.position.x, f.end.x):
				expect(Farm.terrain(Vector2i(x, y)) == "field" or Farm.terrain(Vector2i(x, y)) == "path",
					"field terrain %d,%d" % [x, y])

	# Footprints: inside bounds, off water, off lanes, disjoint.
	for rect: Rect2i in Farm.PROPS:
		expect(Farm.BOUNDS.encloses(rect), "prop inside bounds %s" % rect)
		for w: Rect2i in Farm.WATERS:
			expect(not rect.intersects(w), "prop off water %s" % rect)
		for lane: Rect2i in Farm.LANES:
			expect(not rect.intersects(lane), "prop off lane %s" % rect)
		for f: Rect2i in Farm.FIELDS:
			expect(not rect.intersects(f), "prop off field %s" % rect)
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				expect(Farm.land(Vector2i(x, y)) and Farm.blocked(Vector2i(x, y)), "prop cell blocked %d,%d" % [x, y])
				expect(Farm.terrain(Vector2i(x, y)) == "yard", "prop cell is yard %d,%d" % [x, y])
	for i in Farm.PROPS.size():
		for j in range(i + 1, Farm.PROPS.size()):
			expect(not Farm.PROPS[i].intersects(Farm.PROPS[j]), "props disjoint %d %d" % [i, j])
	for lane: Rect2i in Farm.LANES:
		expect(Farm.BOUNDS.encloses(lane), "lane inside bounds %s" % lane)
		for y in range(lane.position.y, lane.end.y):
			for x in range(lane.position.x, lane.end.x):
				var c := Vector2i(x, y)
				expect(Farm.terrain(c) == "path" and not Farm.blocked(c), "lane walkable path %s" % c)
	for yard: Rect2i in Farm.YARDS:
		expect(Farm.BOUNDS.encloses(yard), "yard inside bounds %s" % yard)
		for w: Rect2i in Farm.WATERS:
			expect(not yard.intersects(w), "yard off water %s" % yard)
		for p: Rect2i in Farm.PROPS:
			expect(not yard.intersects(p), "yard off prop %s" % yard)
	for t: Vector2i in Farm.TREES:
		expect(Farm.terrain(t) == "grass" and Farm.blocked(t), "tree on grass and solid %s" % t)
		expect(t.distance_squared_to(Farm.STATION) > 4, "tree away from station %s" % t)

	# Sites.
	expect(Farm.ORDER == ["guide", "patch_a", "patch_b", "sort", "soup", "dry"], "order")
	expect(Farm.SITES.keys() == Farm.ORDER, "SITES keys in reading order")
	expect(Farm.SITES.size() == 6 and Farm.LABELS.size() == 6 and Farm.CASE.size() == 6, "six sites")
	var expected := {
		"guide": Vector2i(20, 28), "patch_a": Vector2i(29, 25), "patch_b": Vector2i(36, 25),
		"sort": Vector2i(43, 28), "soup": Vector2i(49, 27), "dry": Vector2i(55, 28),
	}
	var from_arrival := reach_blocked(Farm.cell(Farm.ARRIVAL))
	var raw := reach_raw(Farm.cell(Farm.ARRIVAL))
	var safe := reach_safe(Farm.cell(Farm.ARRIVAL))
	var last_x := -1
	for key: String in Farm.ORDER:
		var c: Vector2i = Farm.SITES[key]
		expect(c == expected[key], "site position " + key)
		expect(Farm.BOUNDS.has_point(c) and not Farm.blocked(c), "site standable " + key)
		expect(not Farm.bank(c), "site not on a bank " + key)
		expect(from_arrival.has(c), "site reachable from arrival " + key)
		expect(raw.has(c), "site reachable (raw BFS) " + key)
		expect(safe.has(c), "site reachable on path/yard only " + key)
		expect(Farm.LABELS.has(key) and Farm.LABELS[key] is String and not (Farm.LABELS[key] as String).is_empty(), "label " + key)
		expect(c.x > last_x, "sites run west to east " + key)
		last_x = c.x
	expect(Farm.SITES["sort"].x - Farm.STATION.x > 20 and Farm.SITES["guide"].x < Farm.CANAL.position.x, "guide west of canal, sort far east")
	expect(Farm.SITES["patch_a"].x > Farm.CANAL.end.x and Farm.SITES["dry"].x > Farm.SITES["soup"].x, "farm centre, kitchen and drying east")
	expect(Farm.GUIDE_BOARD.grow(1).has_point(Farm.SITES["guide"]), "guide beside board")
	expect(Farm.SORT_SHED.grow(1).has_point(Farm.SITES["sort"]), "sort beside shed")
	expect(Farm.SOUP_KITCHEN.grow(1).has_point(Farm.SITES["soup"]), "soup beside kitchen")
	expect(Farm.DRY_RACKS.grow(1).has_point(Farm.SITES["dry"]), "dry beside racks")

	# Radishes: six distinct field cells, three per field, each within reach of its patch site.
	expect(Farm.RADISHES.size() == 6, "six radishes")
	expect(Farm.RADISHES == [Vector2i(28, 24), Vector2i(29, 24), Vector2i(30, 24), Vector2i(35, 24), Vector2i(36, 24), Vector2i(37, 24)],
		"radish positions")
	var distinct := {}
	for i in Farm.RADISHES.size():
		var r: Vector2i = Farm.RADISHES[i]
		distinct[r] = true
		var field: Rect2i = Farm.FIELD_A if i < 3 else Farm.FIELD_B
		var patch: String = "patch_a" if i < 3 else "patch_b"
		expect(field.has_point(r) and Farm.terrain(r) == "field", "radish in its field %s" % r)
		expect(not Farm.blocked(r) and not Farm.bank(r) and not Farm.water(r), "radish cell safe %s" % r)
		expect(Farm.points(Vector2(r) + Vector2(0.5, 0.5)).has(Farm.POINT_PREFIX + patch), "radish within reach of " + patch)
	expect(distinct.size() == 6, "radishes distinct")

	# BFS cross-check: all walkable cells form one component, no pockets.
	var walkable := 0
	for y in Farm.SIZE.y:
		for x in Farm.SIZE.x:
			var c := Vector2i(x, y)
			var open := not Farm.blocked(c)
			if open:
				walkable += 1
			expect(open == from_arrival.has(c), "blocked-BFS covers walkable %s" % c)
			expect(from_arrival.has(c) == raw.has(c), "BFS cross-check %s" % c)
			if Farm.terrain(c) == "water" or Farm.terrain(c) == "outside":
				expect(not open, "water/outside blocked %s" % c)
	expect(walkable == from_arrival.size() and walkable > 800, "walkable region is one connected component")
	expect(from_arrival.has(Vector2i(15, 27)) and from_arrival.has(Vector2i(15, 29)), "station can be walked around")
	expect(from_arrival.has(Vector2i(16, 28)), "arrival cell connected")
	# Main lane runs unbroken from arrival to the drying racks.
	for x in range(16, 59):
		expect(not Farm.blocked(Vector2i(x, 28)) and Farm.terrain(Vector2i(x, 28)) == "path", "main lane %d" % x)

	# Terrain values.
	var allowed := ["outside", "grass", "path", "field", "yard", "water"]
	var seen_terrain := {}
	for y in Farm.SIZE.y:
		for x in Farm.SIZE.x:
			var t: String = Farm.terrain(Vector2i(x, y))
			seen_terrain[t] = true
			expect(allowed.has(t), "terrain value %s" % t)
			expect((t == "outside") == not Farm.BOUNDS.has_point(Vector2i(x, y)), "outside iff off bounds %d,%d" % [x, y])
			expect(Farm.land(Vector2i(x, y)) == (t != "outside" and t != "water"), "land matches terrain %d,%d" % [x, y])
	for t: String in allowed:
		expect(seen_terrain.has(t), "terrain used " + t)
	expect(Farm.terrain(Vector2i(30, 28)) == "path" and Farm.terrain(Vector2i(28, 22)) == "field", "path and field samples")
	expect(Farm.terrain(Vector2i(24, 20)) == "water" and Farm.terrain(Vector2i(45, 29)) == "yard", "water and yard samples")

	# points().
	var all := {}
	for key: String in Farm.ORDER:
		var id: String = Farm.POINT_PREFIX + key
		var center := Vector2(Farm.SITES[key]) + Vector2(0.5, 0.5)
		var near := Farm.points(center)
		expect(near.has(id) and near[id] == center, "point at cell centre " + id)
		all[id] = center
	expect(Farm.points(Vector2(1000, 1000)).is_empty(), "far away has no points")
	expect(Farm.points(Farm.ARRIVAL).is_empty(), "arrival has no point in reach (station not handled here)")
	expect(not Farm.points(Vector2(0, 0)).has(Farm.POINT_PREFIX + "station"), "no station point")
	for id: String in Farm.points(Vector2(32.5, 25.5)):
		expect(id.begins_with(Farm.POINT_PREFIX), "prefix on " + id)
	expect(Farm.points(Vector2(32.5, 25.5)).is_empty(), "midway between patches reaches neither")
	expect(Farm.points(Vector2(29.5, 25.5)).size() == 1, "only patch_a near its site")
	expect(Farm.points(Vector2(20.5 + Farm.REACH + 0.2, 28.5)).is_empty(), "just outside reach")
	expect(Farm.points(Vector2(20.5 + Farm.REACH - 0.1, 28.5)).has("meinong:guide"), "just inside reach")
	expect(all.size() == 6, "six point ids")

	# Text: CASE is an array aligned with ORDER; next chains through ORDER and ends with "".
	for i in Farm.ORDER.size():
		var entry: Dictionary = Farm.CASE[i]
		for field in ["title", "text", "next"]:
			expect(entry.has(field) and entry[field] is String, "case %d.%s" % [i, field])
		expect(not (entry.title as String).is_empty() and not (entry.text as String).is_empty(), "case %d non-empty" % i)
		var want_next: String = Farm.ORDER[i + 1] if i + 1 < Farm.ORDER.size() else ""
		expect(entry.next == want_next, "case %d next" % i)
		for field in ["title", "text"]:
			expect(_has_cjk(entry[field]), "case %d.%s is Chinese" % [i, field])
		expect(_has_cjk(Farm.LABELS[Farm.ORDER[i]]), "label %d is Chinese" % i)
	expect(_has_cjk(Farm.NAME), "name is Chinese")

	print("meinong_farm: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _has_cjk(s: String) -> bool:
	for i in s.length():
		var code := s.unicode_at(i)
		if code >= 0x4E00 and code <= 0x9FFF:
			return true
	return false
