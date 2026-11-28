extends SceneTree
## Pure checks for scripts/xinshe_mushroom_workshop.gd (no World, no scene).
## Run: Godot --headless --path game --script res://tests/test_xinshe_mushroom_workshop.gd
const W = preload("res://scripts/xinshe_mushroom_workshop.gd")

var checks := 0
var failures := 0

func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL " + message)

func _do(raw: Dictionary, bag: Dictionary, verb: String, now: float, unlocked := true) -> Dictionary:
	return W.apply(raw, unlocked, bag, verb, now)

## Applies a successful step to raw/bag copies, returning [state, bag].
func _step(raw: Dictionary, bag: Dictionary, verb: String, now: float) -> Array:
	var r := _do(raw, bag, verb, now)
	expect(r.ok, "step %s ok: %s" % [verb, r.message])
	var nb := bag.duplicate(true)
	for id in r.delta:
		nb[id] = int(nb.get(id, 0)) + int(r.delta[id])
	return [r.state, nb]

func _init() -> void:
	# Constants.
	expect(W.KEY == "xinshe_mushroom_workshop" and W.ACTION == W.KEY, "key/action")
	expect(W.VIEW_KEY == "own_xinshe_mushroom_workshop", "view key")
	expect(W.FRESH == "xinshe_fresh_shiitake" and W.DRIED == "xinshe_dried_shiitake" and W.DISH == "xinshe_braised_shiitake", "items")
	expect(W.SITES == {"shed": Vector2i(35, 23), "bed": Vector2i(31, 20), "rack": Vector2i(38, 24)}, "sites")
	expect(W.LABELS.keys().size() == 3, "labels")
	for site in W.SITES:
		expect(W.LABELS.has(site) and not str(W.LABELS[site]).is_empty(), "label " + site)
	expect(W.VERB_SITE == {"accept": "shed", "harvest": "bed", "start": "rack", "collect": "rack", "learn": "shed"}, "verb sites")
	for verb in W.VERB_SITE:
		expect(W.SITES.has(W.VERB_SITE[verb]), "verb site exists " + verb)

	# Fresh state is valid; locked blocks everything.
	expect(W.valid({}, 0.0), "empty valid")
	expect(not W.learned({}), "not learned")
	for verb in W.VERB_SITE:
		var locked := _do({}, {}, verb, 0.0, false)
		expect(not locked.ok and locked.delta.is_empty(), "locked " + verb)
	expect(not _do({}, {}, "dance", 0.0).ok, "unknown verb")

	# Order gates before accept.
	for verb in ["harvest", "start", "collect", "learn"]:
		expect(not _do({}, {W.FRESH: 5}, verb, 0.0).ok, "needs accept " + verb)
	var v0 := W.view({}, true, {}, 0.0)
	expect(v0.unlocked and not v0.accepted and not v0.can_harvest and not v0.can_start and not v0.can_collect and not v0.can_learn, "view fresh")
	expect(v0.minutes_remaining == 0 and v0.fresh_count == 0 and v0.dried_count == 0, "view fresh counts")
	expect(not W.view({}, false, {}, 0.0).unlocked, "view locked")

	# Full journey. Day 3 = time 2*1440.
	var t0 := 2.0 * 1440.0 + 100.0
	var bag := {"wood": 3}
	var st := _step({}, bag, "accept", t0)
	var raw: Dictionary = st[0]
	bag = st[1]
	expect(W.valid(raw, t0), "accepted valid")
	expect(not _do(raw, bag, "accept", t0).ok, "accept twice")
	expect(W.view(raw, true, bag, t0).can_harvest and W.view(raw, true, bag, t0).accepted, "view can harvest")

	var h := _do(raw, bag, "harvest", t0)
	expect(h.ok and h.delta == {W.FRESH: 2}, "harvest delta")
	expect(h.state.harvest_day == 3 and raw.harvest_day == 0, "apply did not mutate raw")
	st = _step(raw, bag, "harvest", t0)
	raw = st[0]
	bag = st[1]
	expect(bag[W.FRESH] == 2 and bag["wood"] == 3, "bag fresh 2")
	var again := _do(raw, bag, "harvest", t0 + 500.0)
	expect(not again.ok and again.state == raw and again.delta.is_empty(), "harvest once per day; failure keeps state")
	expect(not W.view(raw, true, bag, t0).can_harvest, "view no second harvest")
	expect(not _do(raw, bag, "harvest", 3.0 * 1440.0 - 1.0).ok, "still same day just before midnight")
	expect(_do(raw, bag, "harvest", 3.0 * 1440.0).ok, "new day harvest")

	expect(not _do(raw, bag, "collect", t0).ok, "collect before start")
	expect(not _do(raw, bag, "learn", t0).ok, "learn before batch")
	expect(not _do(raw, {W.FRESH: 1}, "start", t0).ok, "start needs 2 fresh")
	var s := _do(raw, bag, "start", t0)
	expect(s.ok and s.delta == {W.FRESH: -2} and is_equal_approx(s.state.eta, t0 + 45.0), "start delta eta")
	st = _step(raw, bag, "start", t0)
	raw = st[0]
	bag = st[1]
	expect(bag[W.FRESH] == 0, "fresh consumed")
	expect(not _do(raw, {W.FRESH: 9}, "start", t0 + 1.0).ok, "no second batch while brewing")
	expect(not _do(raw, bag, "collect", t0 + 44.0).ok, "collect too early")
	var vv := W.view(raw, true, bag, t0 + 15.0)
	expect(vv.minutes_remaining == 30 and not vv.can_collect and not vv.can_start, "view mid brew")
	expect(W.view(raw, true, bag, t0 + 45.0).can_collect and W.view(raw, true, bag, t0 + 45.0).minutes_remaining == 0, "view ready")

	# Relog / across days: same raw dict, much later.
	var later := t0 + 5.0 * 1440.0
	expect(W.valid(raw, t0 + 45.0) and W.valid(raw, later), "brewing record valid across time")
	var json_raw: Dictionary = JSON.parse_string(JSON.stringify(raw))
	expect(W.valid(json_raw, later) and _do(json_raw, bag, "collect", later).ok, "json round trip collect")
	var c := _do(raw, bag, "collect", later)
	expect(c.ok and c.delta == {W.DRIED: 1}, "collect delta")
	st = _step(raw, bag, "collect", later)
	raw = st[0]
	bag = st[1]
	expect(bag[W.DRIED] == 1 and not raw.brewing, "dried in bag")
	expect(not _do(raw, bag, "collect", later + 1.0).ok, "no duplicate collect")

	# Learn keeps dried.
	var vl := W.view(raw, true, bag, later)
	expect(vl.can_learn and not vl.learned and vl.dried_count == 1, "view can learn")
	expect(not W.learned(raw), "not learned yet")
	var l := _do(raw, bag, "learn", later)
	expect(l.ok and l.delta.is_empty(), "learn consumes nothing")
	st = _step(raw, bag, "learn", later)
	raw = st[0]
	bag = st[1]
	expect(bag[W.DRIED] == 1, "dried kept")
	expect(W.learned(raw) and W.view(raw, true, bag, later).learned and not W.view(raw, true, bag, later).can_learn, "learned permanent")
	expect(not _do(raw, bag, "learn", later).ok, "learn twice")
	expect(W.learned(JSON.parse_string(JSON.stringify(raw))), "learned via json")
	# Workflow stays available after learning.
	expect(_do(raw, bag, "harvest", later).ok, "harvest after learn")

	# Bag bounds.
	var maxed := {W.FRESH: W.MAX_ITEM - 1}
	expect(not _do(raw, maxed, "harvest", later + 9999.0).ok, "harvest overflow")
	expect(_do(raw, {W.FRESH: W.MAX_ITEM - 2}, "harvest", later + 9999.0).ok, "harvest exactly at cap")
	var brew: Dictionary = _step(_step({}, {}, "accept", 0.0)[0], {W.FRESH: 2}, "start", 0.0)[0]
	expect(not _do(brew, {W.DRIED: W.MAX_ITEM}, "collect", 45.0).ok, "dried overflow")
	for bad in [{W.FRESH: -1}, {W.FRESH: 1.5}, {W.FRESH: "2"}, {W.FRESH: W.MAX_ITEM + 1}, {W.FRESH: INF}, {W.FRESH: NAN}, {5: 1}, {W.DRIED: null}]:
		expect(not _do({}, bad, "accept", 0.0).ok, "bad bag " + str(bad))
		var vb := W.view({}, true, bad, 0.0)
		expect(not vb.can_harvest and vb.fresh_count == 0, "view bad bag " + str(bad))
	expect(_do({}, {W.FRESH: 2.0}, "accept", 0.0).ok, "whole float count ok")

	# Action times.
	for badt in [-1.0, INF, -INF, NAN, W.MAX_TIME * 2.0]:
		expect(not _do({}, {}, "accept", badt).ok, "bad time " + str(badt))
		expect(not W.valid({}, badt), "valid bad time " + str(badt))
	expect(not W.view({}, true, {}, NAN).can_harvest, "view bad time")
	# Clock cannot run before recorded actions.
	var acc: Dictionary = _step({}, {}, "accept", 3000.0)[0]
	var hv: Dictionary = _step(acc, {}, "harvest", 3000.0)[0]
	expect(not W.valid(hv, 100.0), "harvest day in future invalid")
	expect(not _do(hv, {}, "harvest", 100.0).ok, "apply with earlier clock fails")
	expect(W.valid(brew, 0.0), "brew at start valid")
	var far := brew.duplicate()
	far.eta = 500.0
	expect(not W.valid(far, 0.0) and W.valid(far, 460.0), "eta cannot be far in future")

	# Invalid state shapes.
	var base: Dictionary = acc.duplicate()
	expect(W.valid(base, 3000.0), "base valid")
	var bads := []
	bads.append(null)
	bads.append("x")
	bads.append([])
	var extra := base.duplicate(); extra["x"] = 1; bads.append(extra)
	var missing := base.duplicate(); missing.erase("eta"); bads.append(missing)
	for key in ["accepted", "learned", "brewing"]:
		var b := base.duplicate(); b[key] = 1; bads.append(b)
	for key in ["harvest_day", "collected"]:
		for val in [-1, 1.5, "1", null, INF, NAN, W.MAX_ITEM * 100.0 + 1.0]:
			var b2 := base.duplicate(); b2[key] = val; bads.append(b2)
	for val in [-1.0, INF, NAN, "1", null]:
		var b3 := base.duplicate(); b3.eta = val; bads.append(b3)
	var learned_early := base.duplicate(); learned_early.learned = true; bads.append(learned_early)
	var brew_noeta := base.duplicate(); brew_noeta.brewing = true; bads.append(brew_noeta)
	var eta_idle := base.duplicate(); eta_idle.eta = 50.0; bads.append(eta_idle)
	var ghost := fresh_dict(); ghost.collected = 1; bads.append(ghost)
	var ghost2 := fresh_dict(); ghost2.harvest_day = 1; bads.append(ghost2)
	var ghost3 := fresh_dict(); ghost3.learned = true; bads.append(ghost3)
	for b in bads:
		expect(not W.valid(b, 3000.0), "invalid state " + str(b))
		expect(not W.learned(b), "invalid not learned " + str(b))
		if b is Dictionary:
			for verb in W.VERB_SITE:
				var r := _do(b, {W.FRESH: 4}, verb, 3000.0)
				expect(not r.ok and r.delta.is_empty() and r.state.size() == b.size(), "invalid state refused " + verb + " " + str(b))
			var vi := W.view(b, true, {W.FRESH: 4}, 3000.0)
			expect(not vi.can_harvest and not vi.can_start and not vi.can_collect and not vi.can_learn and not vi.accepted, "view invalid state")
	expect(not W.valid(base, NAN), "valid with bad now")

	# Float JSON-style numbers are accepted and normalised on apply.
	var jf := {"accepted": true, "learned": false, "harvest_day": 0.0, "brewing": false, "eta": 0.0, "collected": 0.0}
	expect(W.valid(jf, 0.0), "float ints valid")
	var jr := _do(jf, {}, "harvest", 0.0)
	expect(jr.ok and jr.state.harvest_day == 1 and jr.state.collected is int, "normalised ints")

	# Failure never changes state, success returns a new dict.
	var snap := base.duplicate(true)
	_do(base, {}, "collect", 3000.0)
	expect(base == snap, "failed apply leaves input")
	var ok := _do(base, {}, "harvest", 3000.0)
	expect(ok.state != base and base == snap, "success returns new state only")

	print("xinshe_mushroom_workshop checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)

func fresh_dict() -> Dictionary:
	return W.fresh()
