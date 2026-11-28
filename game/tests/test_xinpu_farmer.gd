extends SceneTree
## Standalone rule regression for the public Xinpu farmer resident (res://scripts/xinpu_farmer.gd).
## Run: godot --headless --path game --script res://tests/test_xinpu_farmer.gd
##
## Contract under test (implementation by the farmer worker):
##   Farmer.visit(snapshot)            -> {cell,position,name,year,role,walking,facing,line} or {}
##   Farmer.points(snapshot,position)  -> {Farmer.POINT: <point>} when the player is near, else {}
## The snapshot is the region snapshot: {"region_id","time",...}. Rain is the local Xinpu rain
## (Weather.at(time,"xinpu")), so it is NOT read from the snapshot. The player's own persimmon
## fixture (Day.VIEW_KEY) must never change the public farmer.
const PATH := "res://scripts/xinpu_farmer.gd"
const World := preload("res://scripts/world.gd")
const Day := preload("res://scripts/xinpu_persimmon_day.gd")
const Regions := preload("res://scripts/regions.gd")
const WeatherRules := preload("res://scripts/weather.gd")
const XR := "xinpu"
const D := 1440.0
const YEAR := 56.0 * 1440.0
const KEYS := ["cell", "position", "name", "year", "role", "walking", "facing", "line"]

var checks := 0
var failures := 0
var F: Variant = null
var world: World = null
var walkable := {}

func expect(v: bool, m: String) -> void:
	checks += 1
	if not v:
		failures += 1
		push_error("FAIL " + m)

func stamp(year: int, day: int, hour: int, minute: int = 0) -> float:
	return float(year - 1) * YEAR + float(day) * D + float(hour * 60 + minute)

func snap(t: float, region: String = XR, own: Variant = null) -> Dictionary:
	var s := {"region_id": region, "time": t}
	if own != null:
		s[Day.VIEW_KEY] = own
	return s

func visit(t: float, region: String = XR, own: Variant = null) -> Dictionary:
	return F.visit(snap(t, region, own))

func reach() -> float:
	var c: Dictionary = F.get_script_constant_map()
	return float(c.get("NEAR", 2.6))

func shape_ok(v: Dictionary) -> bool:
	for k in KEYS:
		if not v.has(k):
			return false
	return v.position is Vector2 and v.cell is Vector2i and v.name is String and v.role is String \
		and v.line is String and v.walking is bool and v.facing in ["up","down","left","right"] \
		and not String(v.name).is_empty() and not String(v.role).is_empty() and not String(v.line).is_empty()

func cell_walk(c: Vector2i) -> bool:
	return Day.in_bounds(c) and world.can_stand(Vector2(c) + Vector2(0.5, 0.5)) and Regions.land(c, XR)

## 4-neighbour flood fill from the bus arrival over World.can_stand cells.
func flood() -> void:
	var start := Vector2i(Day.ARRIVAL.floor())
	walkable = {start: true}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		for o: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n := c + o
			if walkable.has(n) or not cell_walk(n):
				continue
			walkable[n] = true
			queue.append(n)

func approach_exists(pos: Vector2) -> bool:
	var r := reach()
	for c in walkable:
		var centre := Vector2(c) + Vector2(0.5, 0.5)
		if centre.distance_to(pos) <= r - 0.3 and centre.distance_to(pos) > 0.45:
			return true
	return false

func _init() -> void:
	F = load(PATH)
	expect(F != null, "xinpu_farmer.gd exists and parses")
	if F == null:
		finish()
		return
	world = World.new()
	world.switch_region(XR)
	flood()
	expect(walkable.size() > 200, "arrival can reach a large walkable yard (%d cells)" % walkable.size())
	for site in Day.SITE_CELLS:
		expect(walkable.has(Day.SITE_CELLS[site]), "bus arrival reaches site " + str(site))
	var consts: Dictionary = F.get_script_constant_map()
	expect(consts.has("POINT") and consts["POINT"] is String and not String(consts["POINT"]).is_empty(), "POINT key constant")

	# --- No residents outside Xinpu, and malformed snapshots are safe.
	var open2 := stamp(2, 38, 10)
	for region in Regions.ALL:
		if region != XR:
			expect(visit(open2, region).is_empty(), "no farmer in region " + str(region))
			expect(F.points(snap(open2, region), Vector2(30.5, 28.5)).is_empty(), "no point in region " + str(region))
	expect(F.visit({}).is_empty() and F.visit({"time": open2}).is_empty(), "missing region or time has no farmer")
	expect(visit(NAN).is_empty() and visit(-5.0).is_empty() and F.visit({"region_id": XR, "time": "x"}).is_empty(), "bad time has no farmer")

	# --- Phase boundaries.
	var invite := stamp(1, 37, 10)
	var sunny := stamp(2, 38, 10)
	var before_rain := stamp(2, 38, 13, 59)
	var at_rain := stamp(2, 38, 14)
	var evening := stamp(2, 38, 18, 30)
	var replay := stamp(1, 39, 10)
	var replay2 := stamp(2, 39, 10)
	expect(Day.calendar(invite).phase == "invite" and Day.calendar(sunny).phase == "open" and Day.calendar(evening).phase == "open" and Day.calendar(replay).phase == "replay", "calendar fixtures")
	expect(not WeatherRules.at(sunny, XR).raining and not WeatherRules.at(before_rain, XR).raining and WeatherRules.at(at_rain, XR).raining, "year 2 open day: sunny until 13:59, local rain at 14:00")
	expect(not WeatherRules.at(stamp(1, 38, 12), XR).raining and not WeatherRules.at(stamp(1, 38, 14), XR).raining, "The first year stays dry on the open day")
	var v_invite := visit(invite)
	var v_sunny := visit(sunny)
	var v_before := visit(before_rain)
	var v_rain := visit(at_rain)
	var v_eve := visit(evening)
	var v_replay := visit(replay)
	var v_replay2 := visit(replay2)
	for pair in [["invite", v_invite], ["sunny", v_sunny], ["before rain", v_before], ["rain", v_rain], ["evening", v_eve], ["replay y1", v_replay], ["replay y2", v_replay2]]:
		var v: Dictionary = pair[1]
		expect(not v.is_empty() and shape_ok(v), "farmer present with full shape: " + pair[0])
	if not (shape_ok(v_invite) and shape_ok(v_sunny) and shape_ok(v_rain) and shape_ok(v_eve) and shape_ok(v_replay)):
		finish()
		return
	expect(v_invite.year == 1 and v_sunny.year == 2 and v_rain.year == 2 and v_eve.year == 2 and v_replay.year == 1 and v_replay2.year == 2, "year follows the calendar")
	expect(v_invite.name == Day.farmer(1) and v_sunny.name == Day.farmer(2) and v_replay.name == Day.farmer(1) and v_replay2.name == Day.farmer(2), "farmer name follows the year")
	expect(visit(stamp(3, 38, 10)).get("name", "") == Day.farmer(3) and Day.farmer(3) == Day.farmer(1), "year 3 rotates back")
	expect(v_invite.name != v_sunny.name and Day.FARMERS.has(v_invite.name) and Day.FARMERS.has(v_sunny.name), "both farmers appear, and differ between years")
	# Rain changes the visit at 14:00 (local shower), not before.
	expect(v_before.line != v_rain.line, "rain change at 14:00 changes the line (year 2)")
	expect(visit(stamp(2, 38, 13, 58)).line == v_before.line, "no change inside the sunny minute window")
	expect(visit(stamp(2, 38, 14, 1)).line == v_rain.line, "line stays rainy after 14:00")
	expect(visit(stamp(1, 38, 13, 59)).line == visit(stamp(1, 38, 14)).line, "The first year has no 14:00 change")
	# Phase lines differ.
	var lines := {}
	for l in [v_invite.line, v_sunny.line, v_rain.line, v_eve.line, v_replay.line]:
		lines[l] = true
	expect(lines.size() == 5, "invite, sunny, rain, evening and replay lines are all distinct")
	expect(String(v_eve.line).contains(Day.tasting_line(2)), "evening line carries the year's tasting dialog")
	expect(visit(stamp(1, 38, 18, 30)).line != v_eve.line, "two farmers have distinct evening dialogs")
	expect(visit(stamp(1, 38, 10)).line != v_sunny.line, "two farmers have distinct open-day dialogs")
	expect(visit(stamp(1, 38, 18, 30)).name != v_eve.name, "evening names differ by year")
	# Boundaries: invite/open/evening/replay end.
	expect(not visit(stamp(1, 38, 9)).is_empty() and not visit(stamp(1, 38, 20, 59)).is_empty(), "present through the open window")
	expect(visit(stamp(1, 38, 21)).is_empty() and visit(stamp(2, 38, 21)).is_empty(), "closed from 21:00")
	expect(not visit(stamp(1, 39, 9)).is_empty() and not visit(stamp(1, 39, 16, 59)).is_empty(), "present through the replay window")
	expect(visit(stamp(1, 39, 8, 59)).is_empty() and visit(stamp(1, 39, 17)).is_empty(), "closed outside the replay window")
	expect(visit(stamp(1, 40, 10)).is_empty() and visit(stamp(1, 20, 10)).is_empty() and visit(stamp(1, 55, 12)).is_empty(), "closed days and upcoming have no farmer")

	# --- One deterministic public position regardless of the viewer's own fixture.
	var fixtures: Array = [
		null, {}, {"joined": true}, {"earned": true, "card": true, "cards": 3, "claimed": true},
		Day.view({}, "guest-a", sunny), Day.view({"year": 2, "trays": [3, 3, 3], "who": {"guest-a": true}, "done": true, "earned": {"guest-a": 2}, "cards": {}, "claimed": {}}, "guest-a", sunny),
		{"garbage": [1, 2, 3]}, "not a dictionary"]
	for t: float in [invite, sunny, before_rain, at_rain, evening, replay, replay2, stamp(1, 38, 12, 7)]:
		var base := visit(t)
		expect(base == visit(t), "repeat call is deterministic at %s" % t)
		for fx in fixtures:
			expect(visit(t, XR, fx) == base, "own fixture does not move the public farmer at %s" % t)
		var s2 := snap(t)
		s2["players"] = {"someone": {"x": 20.5, "y": 20.5, "region": XR}}
		s2[Day.PUBLIC_KEY] = Day.public_view({}, t, WeatherRules.at(t, XR).raining)
		expect(F.visit(s2) == base, "other public fields do not move the farmer at %s" % t)

	# --- Walkable, in bounds, continuous, approachable across both open days.
	var bad_pos := 0
	var bad_cell := 0
	var jumps := 0
	var unreachable := 0
	var walkers := 0
	var count := 0
	var seen_names := {}
	for year in [1, 2]:
		for day in [37, 38, 39]:
			var prev := {}
			for m in range(8 * 60, 22 * 60):
				var v := visit(stamp(year, day, 0, m))
				if v.is_empty():
					prev = {}
					continue
				count += 1
				seen_names[v.name] = true
				if not shape_ok(v):
					bad_pos += 1
					continue
				var pos: Vector2 = v.position
				if not pos.is_finite() or not Day.in_bounds(Vector2i(pos.floor())) or not world.can_stand(pos):
					bad_pos += 1
				if not cell_walk(v.cell) or v.cell != Vector2i(pos.floor()) and not v.walking:
					bad_cell += 1
				if v.walking:
					walkers += 1
				if not prev.is_empty() and pos.distance_to(prev.position) > 2.0:
					jumps += 1
				if m % 11 == 0 and not approach_exists(pos):
					unreachable += 1
				prev = v
	expect(count > 1000, "sampled many farmer minutes (%d)" % count)
	expect(bad_pos == 0, "farmer always stands on a World-walkable in-bounds position (%d bad)" % bad_pos)
	expect(bad_cell == 0, "farmer cell is walkable and matches the position when standing (%d bad)" % bad_cell)
	expect(jumps == 0, "farmer never teleports between minutes (%d jumps)" % jumps)
	expect(unreachable == 0, "a player can always reach a standing point within reach of the farmer (%d bad)" % unreachable)
	expect(seen_names.size() == 2, "both farmers were seen over years 1 and 2")
	print("XINPU_FARMER walking_minutes=%d of %d" % [walkers, count])

	# --- Interaction point.
	for t: float in [sunny, at_rain, evening, replay]:
		var v := visit(t)
		var near:Dictionary = F.points(snap(t), v.position + Vector2(0.4, 0.0))
		expect(near.size() == 1 and near.has(consts["POINT"]), "point offered next to the farmer at %s" % t)
		var spot: Variant = near.get(consts["POINT"])
		expect(spot is Vector2 or spot is Vector2i, "point value is a position")
		if spot is Vector2:
			expect(spot.distance_to(v.position) < 0.5 or Vector2i((spot as Vector2).floor()) == v.cell, "point sits on the farmer")
		expect(F.points(snap(t), v.position + Vector2(reach() + 3.0, 0.0)).is_empty(), "no point when far away at %s" % t)
		expect(F.points(snap(t), Vector2(NAN, 1.0)).is_empty() and F.points(snap(t), Vector2.INF).is_empty(), "non-finite position gets no point")
		for fx in fixtures:
			expect(F.points(snap(t, XR, fx), v.position) == F.points(snap(t), v.position), "own fixture does not change the point")
	expect(F.points(snap(stamp(1, 40, 10)), Vector2(30.5, 28.5)).is_empty(), "no point on closed days")
	expect(F.points(snap(stamp(1, 38, 21)), visit(stamp(1, 38, 20, 59)).position).is_empty(), "no point after closing")

	# --- Distinct appearance assets (only if the implementation ships them).
	for name in ["TEXTURE_A", "TEXTURE_B", "TEXTURES"]:
		if consts.has(name):
			var val: Variant = consts[name]
			var paths: Array = val if val is Array else ([val] if val is String else (val.values() if val is Dictionary else []))
			for p in paths:
				expect(p is String and ResourceLoader.exists(p), "texture asset exists: %s" % str(p))
	if consts.has("TEXTURE_A") and consts.has("TEXTURE_B"):
		expect(consts["TEXTURE_A"] != consts["TEXTURE_B"], "the two farmers use different textures")
	finish()

func finish() -> void:
	print("XINPU_FARMER_TESTS checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0 or checks == 0))
