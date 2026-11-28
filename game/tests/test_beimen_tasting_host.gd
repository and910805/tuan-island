extends SceneTree
## Pure tests for res://scripts/beimen_tasting_host.gd (suite marker BEIMEN_TASTING_HOST).
const H = preload("res://scripts/beimen_tasting_host.gd")
const Salt = preload("res://scripts/salt_pan.gd")
const Venue = preload("res://scripts/beimen_tasting_venue.gd")
const DAY := 1440.0
const YEAR := 56.0 * 1440.0
var checks := 0
var failures := 0

func ok(cond: bool, label: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		push_error("FAIL " + label)

func at(day: int, minute: float, year: int = 1) -> float:
	return float(year - 1) * YEAR + float(day) * DAY + minute

func _init() -> void:
	cells()
	window()
	walking()
	years()
	rain()
	worker()
	print("BEIMEN_TASTING_HOST checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)

func cells() -> void:
	for c: Vector2i in [H.SPAWN_ODD, H.SPAWN_EVEN, H.STAND_OPEN, H.STAND_SHELTER]:
		ok(Salt.land(c) and not Salt.blocked(c), "legal cell %s" % c)
		ok(not Salt.blocked(c) and c not in Venue.OPEN_SITES.values() and c not in Venue.SHELTER_SITES.values(), "not a table %s" % c)
	for spawn: Vector2i in [H.SPAWN_ODD, H.SPAWN_EVEN]:
		for stand: Vector2i in [H.STAND_OPEN, H.STAND_SHELTER]:
			var path := H.route(spawn, stand)
			ok(path.size() >= 2 and path[0] == spawn and path[-1] == stand, "reachable %s->%s" % [spawn, stand])
			for i in path.size():
				ok(H.walkable(path[i]) and not Salt.blocked(path[i]), "route cell legal %s" % path[i])
				if i > 0:
					ok(absi(path[i].x - path[i - 1].x) + absi(path[i].y - path[i - 1].y) == 1, "route steps adjacent")
	ok(H.SPAWN_ODD != H.SPAWN_EVEN, "different spawns")
	ok(Vector2(H.STAND_OPEN).distance_to(Vector2(Venue.OPEN_SITES.exchange)) < Venue.REACH, "open stand near table")
	ok(Vector2(H.STAND_SHELTER).distance_to(Vector2(Venue.SHELTER_SITES.exchange)) < Venue.REACH, "shelter stand near table")
	ok(H.route(Salt.SALT_WORKER, H.STAND_OPEN).is_empty(), "blocked spawn gives no route")

func window() -> void:
	ok(H.pose(at(21, 599)).is_empty(), "none before 10:00")
	ok(not H.pose(at(21, 600)).is_empty(), "present at 10:00")
	ok(not H.pose(at(21, 1139)).is_empty(), "present at 18:59")
	ok(H.pose(at(21, 1140)).is_empty(), "none at 19:00")
	ok(H.pose(at(20, 700)).is_empty() and H.pose(at(22, 700)).is_empty(), "none on invite and replay days")
	var replay_a := H.pose(at(22, 700))
	var replay_b := H.pose(at(22, 700) + 5.0)
	ok(replay_a == replay_b and replay_a.is_empty(), "replay does not move a public actor")

func walking() -> void:
	var start := H.pose(at(21, 600))
	ok(start.id == "beimen_tasting_host" and start.pose == "walk", "starts walking")
	ok(start.position == Vector2(H.SPAWN_ODD) + Vector2(0.5, 0.5), "starts at spawn")
	var walk := H.walk_minutes(1)
	ok(walk >= 18 and walk <= 35, "walk duration in range")
	var mid := H.pose(at(21, 600.0 + float(walk) / 2.0))
	ok(mid.pose == "walk" and mid.position != start.position, "moves midway")
	var done := H.pose(at(21, 600.0 + float(walk)))
	ok(done.pose == "stand" and done.position == Vector2(H.STAND_OPEN) + Vector2(0.5, 0.5), "stands at table")
	ok(H.pose(at(21, 1000)).position == done.position, "stays still afterwards")
	ok(H.pose(at(21, 700.0)) == H.pose(at(21, 700.0)), "deterministic same time same result")
	var prev := start.position as Vector2
	for m in range(1, walk + 1):
		var p: Vector2 = H.pose(at(21, 600.0 + float(m))).position
		ok(p.distance_to(prev) <= float(H.route(H.SPAWN_ODD, H.STAND_OPEN).size() - 1) / float(walk) + 0.001,"no teleport at minute %d" % m)
		prev = p
	var snap := {"region_id": "beimen", "time": at(21, 800), "beimen_tasting_view": {"available": true}, H.ID: H.pose(at(21, 800))}
	ok(Venue.points(snap).get(Venue.HOST_POINT) == snap[H.ID].position, "interaction follows the public pose")
	snap.region_id = "home"
	ok(Venue.points(snap).is_empty(), "other region has none")
	snap.region_id = "beimen"
	snap.beimen_tasting_view = {"available": false}
	ok(Venue.points(snap).is_empty(), "unavailable view has no interaction")

func years() -> void:
	var odd := H.pose(at(21, 600, 1))
	var even := H.pose(at(21, 600, 2))
	ok(odd.name == "阿曬" and even.name == "海蘭", "host by year parity")
	ok(even.position == Vector2(H.SPAWN_EVEN) + Vector2(0.5, 0.5) and odd.position != even.position, "even year other spawn")
	for y in range(1, 40):
		var w := H.walk_minutes(y)
		ok(w >= 18 and w <= 35, "walk range year %d" % y)
		ok(H.pose(at(21, 600.0 + float(w), y)).pose == "stand", "stands after walk year %d" % y)

func rain() -> void:
	var t := at(21, 1000)
	ok(not Salt.raining(t), "festival day is dry in the real cycle")
	var dry := H.pose_at(t, false)
	var wet := H.pose_at(t, true)
	ok(dry.target == H.STAND_OPEN and wet.target == H.STAND_SHELTER, "rain targets shelter")
	ok(wet.position == Vector2(H.STAND_SHELTER) + Vector2(0.5, 0.5) and wet.pose == "stand", "stands at shelter")
	ok(wet.id == Venue.HOST_KEY, "rain keeps the same host id")
	ok(H.pose_at(at(21, 600), true).pose == "walk", "rain walk starts")

func worker() -> void:
	ok(Venue.worker_away({H.ID: H.pose(at(21, 700, 1))}), "odd year worker away during festival")
	ok(not Venue.worker_away({H.ID: H.pose(at(21, 599, 1))}) and not Venue.worker_away({H.ID: H.pose(at(21, 1140, 1))}), "odd year worker back outside the window")
	ok(not Venue.worker_away({H.ID: H.pose(at(21, 700, 2))}), "even year worker stays")
	ok(not Venue.worker_away({H.ID: H.pose(at(22, 700, 1))}), "replay worker available")
	ok(Venue.sites(at(21, 700)).exchange == Venue.OPEN_SITES.exchange, "table interaction stays in season")
	ok(Venue.sites(at(22, 700)).exchange == Venue.SHELTER_SITES.exchange, "replay interaction follows venue")
	ok(Venue.sites(at(30, 0)).is_empty(), "no interaction outside event")
