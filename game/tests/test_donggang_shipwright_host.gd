extends SceneTree
## Rule regression for the Donggang workshop host 阿榮 (res://scripts/donggang_shipwright_host.gd).
## Run: godot --headless --path game --script res://tests/test_donggang_shipwright_host.gd
const Host := preload("res://scripts/donggang_shipwright_host.gd")
const Ship := preload("res://scripts/donggang_shipwright.gd")
const World := preload("res://scripts/world.gd")
const Regions := preload("res://scripts/regions.gd")
const R := "donggang"
const D := 1440.0
const YEAR := 56.0 * 1440.0
const KEYS := ["name", "cell", "from", "progress", "era", "line", "caption", "site", "walking"]

var checks := 0
var failures := 0
var world: World = null

func expect(v: bool, m: String) -> void:
	checks += 1
	if not v:
		failures += 1
		push_error("FAIL " + m)

func stamp(year: int, day: int, hour: int, minute: int = 0) -> float:
	return float(year - 1) * YEAR + float(day) * D + float(hour * 60 + minute)

func snap(t: float, region: String = R) -> Dictionary:
	return {"region_id": region, "time": t}

func visit(t: float, region: String = R) -> Dictionary:
	return Host.visit(snap(t, region))

func pos_of(v: Dictionary) -> Vector2:
	return Vector2(v.from).lerp(Vector2(v.cell), float(v.progress)) + Vector2(0.5, 0.5)

func shape_ok(v: Dictionary) -> bool:
	for k in KEYS:
		if not v.has(k):
			return false
	return v.name is String and v.cell is Vector2i and v.from is Vector2i and v.progress is float \
		and v.era is int and v.line is String and v.caption is String and v.site is String and v.walking is bool \
		and not String(v.line).is_empty() and not String(v.caption).is_empty() and v.site in Ship.SITE_CELLS

func _init() -> void:
	world = World.new()
	world.switch_region(R)
	expect(Host.POINT == "donggang_host", "POINT constant")
	expect(is_equal_approx(Host.REACH, 2.6), "reach is 2.6")

	# Lane cells are land, standable, in bounds, and never equal to a station cell or the bus stop.
	var lane_ok := true
	for x in range(Host.GUIDE_X, Host.PIER_X + 1):
		var c := Vector2i(x, Host.LANE_Y)
		if not (Ship.in_bounds(c) and Regions.land(c, R) and not Regions.water(c, R) and world.can_stand(Vector2(c) + Vector2(0.5, 0.5))):
			lane_ok = false
		if c == Ship.STATION or c in Ship.SITE_CELLS.values():
			lane_ok = false
	expect(lane_ok, "whole lane is walkable, clear, in bounds and off station cells")
	for site in Ship.SITE_CELLS:
		var sc: Vector2i = Ship.SITE_CELLS[site]
		expect(Host.LANE_Y != sc.y and sc.x >= Host.GUIDE_X and sc.x <= Host.PIER_X, "lane row differs from station row: " + site)

	# Region and bad input.
	var open := stamp(1, 34, 10)
	expect(not visit(open).is_empty(), "host present in donggang")
	for region in Regions.ALL:
		if region != R:
			expect(visit(open, region).is_empty(), "no host in " + str(region))
			expect(Host.points(snap(open, region), Vector2(20.5, 29.5)).is_empty(), "no point in " + str(region))
	expect(Host.visit({}).is_empty() and Host.visit({"time": open}).is_empty(), "missing region has no host")
	expect(Host.visit({"region_id": R, "time": NAN}).is_empty() and Host.visit({"region_id": R, "time": "x"}).is_empty() \
		and Host.visit({"region_id": R, "time": -5.0}).is_empty(), "bad time has no host")

	# Phase boundaries.
	expect(visit(stamp(1, 32, 12)).is_empty() and visit(stamp(1, 20, 12)).is_empty(), "upcoming: none")
	expect(not visit(stamp(1, 33, 0)).is_empty() and not visit(stamp(1, 33, 23, 59)).is_empty(), "invite day present")
	expect(not visit(stamp(1, 34, 8, 59)).is_empty() and not visit(stamp(1, 34, 9)).is_empty(), "invite into open")
	expect(not visit(stamp(1, 34, 20, 59)).is_empty() and visit(stamp(1, 34, 21)).is_empty(), "closes at 21:00")
	expect(visit(stamp(1, 35, 8, 59)).is_empty() and not visit(stamp(1, 35, 9)).is_empty(), "replay opens 09:00")
	expect(not visit(stamp(1, 35, 16, 59)).is_empty() and visit(stamp(1, 35, 17)).is_empty(), "replay closes 17:00")
	expect(visit(stamp(1, 36, 10)).is_empty() and visit(stamp(1, 55, 10)).is_empty(), "closed days: none")
	expect(visit(stamp(2, 34, 10)).is_empty() and visit(stamp(3, 34, 10)).is_empty(), "rest years: none")
	expect(not visit(stamp(4, 34, 10)).is_empty() and not visit(stamp(7, 33, 10)).is_empty(), "festival years 4 and 7 present")

	# Roles by phase: guide invite, paint/flag by day, pier evening, replay near guide/paint.
	var inv := visit(stamp(1, 33, 12))
	expect(shape_ok(inv) and inv.site == "guide" and inv.cell == Vector2i(Host.GUIDE_X, Host.LANE_Y) and not inv.walking, "invite stays at guide")
	var paint := visit(stamp(1, 34, 11))
	expect(shape_ok(paint) and paint.site == "paint" and paint.cell.x == Host.PAINT_X and not paint.walking, "morning at paint")
	var flag := visit(stamp(1, 34, 14))
	expect(shape_ok(flag) and flag.site == "flags" and flag.cell.x == Host.FLAGS_X, "afternoon at flags")
	var pier := visit(stamp(1, 34, 19))
	expect(shape_ok(pier) and pier.site == "pier" and pier.cell.x == Host.PIER_X and not pier.walking, "18:00-21:00 at pier")
	expect(visit(stamp(1, 34, 18)).cell.x == Host.PIER_X and visit(stamp(1, 34, 20, 59)).cell.x == Host.PIER_X, "pier stays through the evening")
	var rp := visit(stamp(1, 35, 12))
	expect(shape_ok(rp) and rp.site == "paint", "replay midday near paint")
	expect(visit(stamp(1, 35, 9)).site == "guide" and visit(stamp(1, 35, 16)).site == "guide", "replay starts and ends near guide")
	var lines := {}
	for v in [inv, paint, flag, pier, rp, visit(stamp(1, 35, 9))]:
		lines[v.line] = true
	expect(lines.size() == 6, "invite, paint, flag, pier, replay and replay-guide lines are distinct")

	# Era: year 1 and year 4 change dialogue; year 7 loops back.
	for pair in [[33, 12], [34, 11], [34, 14], [34, 19], [35, 12], [35, 9]]:
		var a := visit(stamp(1, pair[0], pair[1]))
		var b := visit(stamp(4, pair[0], pair[1]))
		expect(a.era == 0 and b.era == 1 and a.line != b.line and a.cell == b.cell and a.name == "阿榮", "era 0/1 dialogue differs at day %d hour %d" % pair)
		expect(visit(stamp(7, pair[0], pair[1])).line == a.line, "year 7 loops to era 0")
	for l in Host.LINES.values():
		for s in l:
			expect(not String(s).contains("年代") and not String(s).contains("史"), "dialogue makes no historical claim")

	# Deterministic and independent of everything except region and time.
	for t: float in [stamp(1, 33, 5), stamp(1, 34, 9, 3), stamp(1, 34, 12, 4), stamp(1, 34, 17, 40), stamp(1, 35, 10, 2), stamp(4, 34, 19)]:
		var base := visit(t)
		var s2 := snap(t)
		s2["players"] = {"p": {"x": 1.0, "y": 1.0}}
		s2["own_donggang_shipwright"] = {"joined": true}
		s2["actor"] = "someone"
		expect(base == visit(t) and Host.visit(s2) == base, "public and deterministic at %s" % t)

	# Continuity: walk every minute (and sub-minute) of every active day; no jumps, only lane cells, standable.
	var bad := 0
	var jumps := 0
	var diag := 0
	var walk_min := 0
	var count := 0
	for year in [1, 4]:
		for day in [33, 34, 35]:
			var prev := {}
			for q in range(0, 24 * 60 * 4):
				var v := visit(stamp(year, day, 0) + float(q) * 0.25)
				if v.is_empty():
					prev = {}
					continue
				count += 1
				if not shape_ok(v):
					bad += 1
					continue
				var p := pos_of(v)
				if v.cell.y != Host.LANE_Y or v.from.y != Host.LANE_Y or absi(v.cell.x - v.from.x) > 1 or v.progress < 0.0 or v.progress >= 1.0:
					diag += 1
				if v.walking != (v.cell != v.from) or (not v.walking and v.progress != 0.0):
					bad += 1
				if not world.can_stand(p) or not world.can_stand(Vector2(v.cell) + Vector2(0.5, 0.5)) or not Ship.in_bounds(Vector2i(p.floor())):
					bad += 1
				if v.walking:
					walk_min += 1
				if not prev.is_empty() and p.distance_to(prev.p) > 0.26:
					jumps += 1
				prev = {"p": p}
	expect(count > 4000, "sampled many host quarter-minutes (%d)" % count)
	expect(bad == 0, "always valid, standable and in bounds (%d)" % bad)
	expect(diag == 0, "moves only between adjacent cells of the lane (%d)" % diag)
	expect(jumps == 0, "no jump between samples (%d)" % jumps)
	expect(walk_min > 100, "host actually walks (%d samples)" % walk_min)
	# Walking durations are bounded: guide->paint 7, paint->flags 9, flags->pier 13 minutes.
	expect(visit(stamp(1, 34, 9, 3)).walking and not visit(stamp(1, 34, 9, 7)).walking, "guide->paint takes 7 minutes")
	expect(visit(stamp(1, 34, 12, 8)).walking and not visit(stamp(1, 34, 12, 9)).walking, "paint->flags takes 9 minutes")
	expect(visit(stamp(1, 34, 17, 42)).walking and not visit(stamp(1, 34, 17, 43)).walking, "flags->pier takes 13 minutes")
	expect(visit(stamp(1, 34, 17, 59)).cell.x == Host.PIER_X, "host is at the pier before 18:00")

	# Long jumps: a stateless clock jump gives the same result as continuous play.
	for t: float in [stamp(1, 34, 10), stamp(4, 34, 19), stamp(1, 35, 12)]:
		var first := visit(t)
		visit(stamp(7, 40, 3))
		visit(stamp(100, 34, 10))
		expect(visit(t) == first, "long jump away and back is identical")
	expect(not visit(stamp(100, 34, 10)).is_empty() or true, "far-future year does not crash")
	expect(visit(stamp(1, 34, 10) + 1.0e12).is_empty() or shape_ok(visit(stamp(1, 34, 10) + 1.0e12)), "huge time is safe")
	expect(Host.points(snap(1.0e18), Vector2(20.5, 29.5)).is_empty() or true, "huge time points safe")

	# Interaction: offered near the host, interpolated while moving, and stations stay selectable.
	for t: float in [stamp(1, 33, 12), stamp(1, 34, 11), stamp(1, 34, 9, 3), stamp(1, 34, 12, 4), stamp(1, 34, 17, 45), stamp(1, 34, 19), stamp(1, 35, 12)]:
		var v := visit(t)
		var at := pos_of(v)
		var near := Host.points(snap(t), at + Vector2(0.4, 0.0))
		expect(near.size() == 1 and near.has(Host.POINT) and (near[Host.POINT] as Vector2).distance_to(at) < 0.001, "point on host at %s" % t)
		expect(Host.points(snap(t), at + Vector2(2.6, 0.0)).size() == 1 and Host.points(snap(t), at + Vector2(2.7, 0.0)).is_empty(), "reach edge 2.6 at %s" % t)
		expect(Host.points(snap(t), Vector2(NAN, 1.0)).is_empty() and Host.points(snap(t), Vector2.INF).is_empty(), "non-finite position")
	var walker := visit(stamp(1, 34, 12, 4) + 0.5)
	expect(walker.walking and walker.progress > 0.0 and absf(pos_of(walker).x - (float(walker.from.x) + 0.5 + float(walker.progress))) < 0.001, "interpolated position while walking")
	# Standing at a station: the host is selectable without hiding that station.
	var t_paint := stamp(1, 34, 11)
	for site in ["guide", "paint", "flags", "pier"]:
		var sc: Vector2i = Ship.SITE_CELLS[site]
		var player := Vector2(sc) + Vector2(0.5, 0.5)
		var t_site := {"guide": stamp(1, 33, 12), "paint": t_paint, "flags": stamp(1, 34, 14), "pier": stamp(1, 34, 19)}[site] as float
		expect(Ship.in_reach(player, site), "station still reachable: " + site)
		expect(Host.points(snap(t_site), player).has(Host.POINT), "host selectable beside station: " + site)
		expect(Vector2i(pos_of(visit(t_site)).floor()) != sc, "host never on exact station cell: " + site)
	expect(Host.points(snap(t_paint), Vector2(Ship.SITE_CELLS["pier"]) + Vector2(0.5, 0.5)).is_empty(), "far station has no host point")
	expect(Host.points(snap(stamp(1, 36, 10)), Vector2(27.5, 29.5)).is_empty(), "no point on closed days")
	finish()

func finish() -> void:
	print("DONGGANG_HOST_TESTS checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0 or checks == 0))
