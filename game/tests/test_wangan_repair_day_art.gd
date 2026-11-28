extends SceneTree
## 風停後的修繕小日 art + world_view + site-placement checks (Worker B). Headless:
##   Godot --headless --path game --script res://tests/test_wangan_repair_day_art.gd
## Zero checks or a SCRIPT ERROR is a failure.

const Art := preload("res://scripts/wangan_repair_day_art.gd")
const Rules := preload("res://scripts/wangan_repair_day.gd")
const View := preload("res://scripts/world_view.gd")
const World := preload("res://scripts/world.gd")

## Isolated canvas: draws every dynamic helper once so API/draw errors surface without world_view.
class Canvas extends Node2D:
	var drawn := 0
	var reduced := false
	var t := 0.4
	func _draw() -> void:
		var a = load("res://scripts/wangan_repair_day_art.gd")
		a.draw_sign(self, Vector2(60, 90), "coral", a.sign_angle(false, 0.2, reduced))
		a.draw_sign(self, Vector2(120, 90), "faded", a.SIGN_TILT_DEGREES)
		a.draw_pennants(self, Vector2(10, 20), Vector2(200, 24), t, reduced)
		a.draw_gust(self, Rect2(0, 0, 256, 160), t, reduced)
		draw_texture(a.vane_frame_for(t), Vector2(150, 50))
		draw_texture(a.shed_texture(2, true), Vector2(180, 40))
		draw_texture(a.rope_coil_texture(), Vector2(10, 100))
		draw_texture(a.rope_carry_texture(), Vector2(40, 100))
		draw_texture(a.closed_notice_texture(), Vector2(70, 100))
		drawn += 1

var checks := 0
var failures := 0

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)
		print("FAIL: ", description)

func _initialize() -> void:
	run.call_deferred()

func _same(a: Texture2D, b: Texture2D) -> bool:
	return a.get_image().get_data() == b.get_image().get_data()

func _opaque(t: Texture2D) -> int:
	var image := t.get_image()
	var n := 0
	for y in image.get_height():
		for x in image.get_width():
			if image.get_pixel(x, y).a > 0.5:
				n += 1
	return n

func _sites(src: Dictionary, blocked := Callable()) -> Dictionary:
	return Rules.sites(src, blocked)

func _cells_in(value: Variant, out: Array, depth: int) -> void:
	if depth > 4:
		return
	if value is Vector2i:
		out.append(value)
	elif value is Array:
		for v in value:
			_cells_in(v, out, depth + 1)
	elif value is Dictionary:
		for v in value.values():
			_cells_in(v, out, depth + 1)

func _other_points() -> Dictionary:
	var names := ["wangan_drift_post_venue", "wangan_drift_post", "wangan_star_night", "wangan_star_night_venue",
		"wangan_lighthouse", "wangan_lighthouse_venue", "wangan_chime_fair", "wangan_harvest_show", "wangan_harvest_host",
		"wangan_seed_fair", "wangan_seed_fair_closing_stage", "moon_supper", "moon_supper_venue", "community", "port_errand",
		"lost_chicks", "memory_exhibit", "market_stall", "mill_restoration", "huazhai_lantern_festival", "wangan_coast",
		"wangan_arrival_scene", "wangan_opening", "wangan_memory", "companion_cat", "wangan_harvest_resident_exhibits"]
	var out := {}
	for n in names:
		var path := "res://scripts/%s.gd" % n
		if not ResourceLoader.exists(path):
			continue
		var script: Script = load(path)
		if script == null:
			continue
		var cells: Array = []
		_cells_in(script.get_script_constant_map(), cells, 0)
		for c: Vector2i in cells:
			if not out.has(c):
				out[c] = n
	return out

func _reachable(world: Object, start: Vector2i) -> Dictionary:
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var p: Vector2i = queue[head]
		head += 1
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var q := p + d
			if q.x < 0 or q.y < 0 or q.x > 119 or q.y > 119 or seen.has(q):
				continue
			if world.blocked(q):
				continue
			seen[q] = true
			queue.append(q)
	return seen

func _public(phase: String, overrides: Dictionary = {}) -> Dictionary:
	var sites := {}
	for site: String in Rules.SITE_IDS:
		var c: Vector2i = Rules.SITE_CANDIDATES[site][0]
		sites[site] = [c.x, c.y]
	var pub := {
		"year": 1, "phase": phase, "minute": 600, "gust": phase == "gust", "announced": true,
		"open_label": "夏 11 日", "wind_doy": 21, "open_doy": 24, "wind_day": 21, "open_day": 24,
		"open_minute": 540, "close_minute": 1080, "snack_minute": 840, "snack_close_minute": 1110,
		"sites": sites, "sign": {"done": false, "tilted": phase in ["gust", "waiting", "open"], "color": "faded"},
		"ropes": ["ground", "ground", "ground"], "vane": {"done": false, "spins": 0}, "complete": false,
		"snack": false, "snack_count": 0, "helpers": 0, "pennants": phase in ["open", "closing"], "history": [],
	}
	pub.merge(overrides, true)
	return pub

func run() -> void:
	# ---- textures: sizes, cache, determinism
	var sign := Art.sign_texture("sea_blue")
	check(sign.get_size() == Vector2(32, 48), "sign 32x48")
	check(Art.sign_texture("sea_blue") == sign, "sign texture cached")
	var sizes := {
		"vane": [Art.vane_frame(0), Vector2(32, 48)], "coil": [Art.rope_coil_texture(), Vector2(20, 14)],
		"carry": [Art.rope_carry_texture(), Vector2(16, 12)], "shed": [Art.shed_texture(0, false), Vector2(64, 48)],
		"notice": [Art.closed_notice_texture(), Vector2(32, 32)], "journal": [Art.journal_icon(), Vector2(32, 32)],
	}
	for k: String in sizes:
		var pair: Array = sizes[k]
		check((pair[0] as Texture2D).get_size() == pair[1], "%s size" % k)
		check(_opaque(pair[0]) > 20, "%s has art" % k)
	var first_hash := sign.get_image().get_data().hex_encode().sha256_text()
	Art.clear_cache()
	check(Art.sign_texture("sea_blue") != sign, "clear_cache rebuilds")
	check(Art.sign_texture("sea_blue").get_image().get_data().hex_encode().sha256_text() == first_hash, "sign deterministic")
	check(Art.story_frame(2).get_image().get_data() == Art.story_frame(2).get_image().get_data(), "story deterministic")
	# ---- colours
	var colors: Array[String] = [Rules.COLOR_FADED]
	colors.append_array(Rules.YEAR_COLORS)
	for i in colors.size():
		for j in range(i + 1, colors.size()):
			check(not _same(Art.sign_texture(colors[i]), Art.sign_texture(colors[j])), "sign colours differ %s/%s" % [colors[i], colors[j]])
	var pixel := Art.sign_texture("coral").get_image().get_pixel(8, 15)
	check(pixel.is_equal_approx(Rules.COLOR_VALUES["coral"]) or pixel.r > 0.5, "coral board tinted")
	# ---- easing
	check(Art.SIGN_TILT_DEGREES == -24.0 and Art.SIGN_SETTLE_SECONDS == 0.6, "sign constants")
	check(is_equal_approx(Art.sign_angle(true, 99.0, false), -24.0), "tilted keeps tilt")
	check(is_equal_approx(Art.sign_angle(false, 0.0, false), -24.0), "settle starts at tilt")
	check(is_equal_approx(Art.sign_angle(false, 0.6, false), 0.0) and Art.sign_angle(false, 5.0, false) == 0.0, "settle ends upright")
	var prev := -25.0
	var monotonic := true
	for s in range(0, 61, 5):
		var a := Art.sign_angle(false, float(s) / 100.0, false)
		if a < prev - 0.0001 or a > 0.0001:
			monotonic = false
		prev = a
	check(monotonic, "settle angle rises monotonically to 0")
	check(Art.sign_angle(false, 0.3, false) > Art.SIGN_TILT_DEGREES * 0.5, "ease-out is faster than linear")
	check(Art.sign_angle(false, 0.0, true) == 0.0 and Art.sign_angle(false, 0.2, true) == 0.0, "reduced motion instant")
	check(Art.sign_angle(false, -1.0, false) == 0.0, "no running animation = upright")
	# ---- vane
	check(Art.VANE_FPS > 0.0, "vane fps")
	for i in 4:
		for j in range(i + 1, 4):
			check(not _same(Art.vane_frame(i), Art.vane_frame(j)), "vane frames %d/%d differ" % [i, j])
	check(Art.vane_frame_for(0.0) == Art.vane_frame(0), "vane_frame_for(0)")
	check(Art.vane_frame_for(1.0 / Art.VANE_FPS + 0.001) == Art.vane_frame(1), "vane_frame_for steps")
	check(Art.vane_frame_for(4.0 / Art.VANE_FPS + 0.001) == Art.vane_frame(0), "vane loops")
	# ---- shed
	var seen_sheds: Array = []
	for n in 4:
		for snack in [false, true]:
			var t := Art.shed_texture(n, snack)
			for other: Texture2D in seen_sheds:
				check(not _same(t, other), "shed variant distinct %d/%s" % [n, snack])
			seen_sheds.append(t)
	check(Art.shed_texture(9, false) == Art.shed_texture(3, false), "shed stowed clamps to 3")
	# ---- story
	check(Art.STORY_FRAMES == 4 and is_equal_approx(Art.STORY_FRAME_SECONDS, 1.6), "story constants")
	for i in Art.STORY_FRAMES:
		check(Art.story_frame(i).get_size() == Vector2(192, 108), "story %d size" % i)
		for j in range(i + 1, Art.STORY_FRAMES):
			check(not _same(Art.story_frame(i), Art.story_frame(j)), "story frames %d/%d distinct" % [i, j])
	check(Art.story_frame_at(0.0) == Art.story_frame(0) and Art.story_frame_at(1.7) == Art.story_frame(1), "story_frame_at steps")
	check(Art.story_frame_at(99.0) == Art.story_frame(3), "story_frame_at holds last frame")
	check(Rules.STORY_CAPTIONS.size() == Art.STORY_FRAMES, "one caption per story frame")
	# ---- sites on a fresh World (picnic=true)
	var world := World.new()
	world.add_player("tester", "修繕測試")
	world.state.picnic = true
	var sites := _sites(world.state, Callable(world, "blocked"))
	var other := _other_points()
	var used := {}
	var reach := _reachable(world, Vector2i(46, 30))
	check(not other.is_empty(), "other festival points enumerated (%d)" % other.size())
	for site: String in Rules.SITE_IDS:
		var cell: Vector2i = sites.get(site, Rules.NONE)
		check(cell == Rules.SITE_CANDIDATES[site][0], "%s resolves to primary candidate (got %s)" % [site, cell])
		check(not world.blocked(cell), "%s not blocked" % site)
		check(not world.protected(cell), "%s not protected" % site)
		check(not world.state.objects.has(World.key(cell)), "%s not on an object" % site)
		check(not used.has(cell), "%s cell unique" % site)
		used[cell] = site
		check(not other.has(cell), "%s collides with another point (%s)" % [site, other.get(cell, "")])
		var near := false
		for dx in range(-3, 4):
			for dy in range(-3, 4):
				var c := cell + Vector2i(dx, dy)
				if reach.has(c) and (Vector2(c) + Vector2(0.5, 0.5)).distance_to(Vector2(cell) + Vector2(0.5, 0.5)) <= Rules.REACH:
					near = true
		check(near, "%s reachable by walking from spawn (46,30)" % site)
	# occupied -> next candidate -> fallback
	var src := {"objects": {}, "crops": {}, "forest": {}, "roofs": {}, "ground": {}}
	src.objects[World.key(Rules.SITE_CANDIDATES["sign"][0])] = {"type": "bench"}
	src.crops[World.key(Rules.SITE_CANDIDATES["vane"][0])] = {}
	src.forest[World.key(Rules.SITE_CANDIDATES["shed"][0])] = {}
	src.roofs[World.key(Rules.SITE_CANDIDATES["rope0"][0])] = {}
	src.ground[World.key(Rules.SITE_CANDIDATES["rope1"][0])] = {}
	var moved := _sites(src)
	for site: String in ["sign", "vane", "shed", "rope0", "rope1"]:
		check(moved[site] == Rules.SITE_CANDIDATES[site][1], "%s moves to next candidate" % site)
	check(moved["rope2"] == Rules.SITE_CANDIDATES["rope2"][0], "untouched site stays primary")
	var full := {"objects": {}, "crops": {}, "forest": {}, "roofs": {}, "ground": {}}
	for site: String in Rules.SITE_IDS:
		for cand: Vector2i in Rules.SITE_CANDIDATES[site]:
			full.objects[World.key(cand)] = {"type": "bench"}
	var fb := _sites(full)
	for site: String in Rules.SITE_IDS:
		check(fb[site] == Rules.SITE_FALLBACK[site], "%s falls back when all candidates occupied" % site)
	var blocking := _sites({"objects": {}}, func(c: Vector2i) -> bool: return c == Rules.SITE_CANDIDATES["sign"][0])
	check(blocking["sign"] == Rules.SITE_CANDIDATES["sign"][1], "blocked candidate skipped")

	# ---- isolated canvas draw smoke
	var canvas := Canvas.new()
	root.add_child(canvas)
	await process_frame
	canvas.queue_redraw()
	await process_frame
	check(canvas.drawn >= 1, "isolated canvas drew (normal motion)")
	canvas.reduced = true
	canvas.t = 0.0
	canvas.queue_redraw()
	await process_frame
	check(canvas.drawn >= 2, "isolated canvas drew (reduced motion)")
	canvas.queue_free()

	# ---- world_view smoke with hand-built public snapshots
	var view := View.new()
	view.village_art_preview = true
	root.add_child(view)
	root.size = Vector2i(1280, 800)
	world.add_player("remote", "路人")
	var me: Dictionary = world.state.players.tester
	me.x = 39.5
	me.y = 44.5
	var other_p: Dictionary = world.state.players.remote
	other_p.x = 37.5
	other_p.y = 44.5
	var fixtures := {
		"gust": _public("gust"),
		"waiting": _public("waiting"),
		"open": _public("open", {"ropes": ["stowed", "carried", "ground"], "carriers": {"1": "remote"}, "sign": {"done": true, "tilted": false, "color": "sea_blue"}}),
		"complete": _public("closing", {"ropes": ["stowed", "stowed", "stowed"], "complete": true, "snack": true, "sign": {"done": true, "tilted": false, "color": "coral"}, "vane": {"done": true, "spins": 3}}),
		"closed": _public("closed", {"ropes": ["none", "none", "none"], "pennants": false, "sign": {"done": true, "tilted": false, "color": "kelp"}}),
	}
	for name: String in ["gust", "waiting", "open", "complete", "closed"]:
		var snap: Dictionary = world.region_snapshot("home")
		snap[Rules.PUBLIC_KEY] = fixtures[name]
		snap[Rules.VIEW_KEY] = {"carrying": 1 if name == "open" else -1}
		view.update_snapshot(snap, "tester")
		await process_frame
		view.queue_redraw()
		await process_frame
		var ids: Array = []
		for label: Dictionary in view.world_labels:
			ids.append(str(label.get("id", "")))
		for site: String in ["sign", "vane", "shed"]:
			check(ids.has(Rules.POINT_PREFIX + site), "%s snapshot labels %s" % [name, site])
		check(ids.has(Rules.POINT_PREFIX + "rope0") == (name in ["gust", "waiting"]), "%s rope0 label only while on the ground" % name)
		check(ids.has(Rules.POINT_PREFIX + "rope2") == (name in ["gust", "waiting", "open"]), "%s rope2 label only while on the ground" % name)
		if name == "gust":
			check(view.repair_gust_seen == 21 and view.repair_gust_at != -INF, "gust overlay armed once for the gust day")
		if name == "open":
			check(view.repair_vane_at == -INF, "vane crank not triggered before spins change")
		if name == "waiting":
			var at_wait: float = view.repair_gust_at
			view.update_snapshot(snap, "tester")
			check(view.repair_gust_at == at_wait, "gust overlay not re-armed")
	check(view.repair_sign_at != -INF, "sign settle animation triggered by done flip")
	check(view.repair_vane_at != -INF, "vane crank triggered by spins 0 -> 3 between fixtures")
	var spin_snap: Dictionary = world.region_snapshot("home")
	spin_snap[Rules.PUBLIC_KEY] = _public("closing", {"vane": {"done": true, "spins": 4}, "sign": {"done": true, "tilted": false, "color": "coral"}})
	view.update_snapshot(spin_snap, "tester")
	await process_frame
	check(view.repair_vane_at != -INF, "vane crank triggered by spins increase")
	# outside home or without picnic nothing repair-related is drawn
	var no_picnic: Dictionary = world.region_snapshot("home")
	no_picnic.picnic = false
	no_picnic[Rules.PUBLIC_KEY] = fixtures["open"]
	view.update_snapshot(no_picnic, "tester")
	await process_frame
	view.queue_redraw()
	await process_frame
	var leaked := false
	for label: Dictionary in view.world_labels:
		if str(label.get("id", "")).begins_with(Rules.POINT_PREFIX):
			leaked = true
	check(not leaked, "no repair labels without picnic")
	view.reduced_motion = true
	var calm: Dictionary = world.region_snapshot("home")
	calm[Rules.PUBLIC_KEY] = fixtures["open"]
	view.update_snapshot(calm, "tester")
	await process_frame
	view.queue_redraw()
	await process_frame
	check(view.world_labels.size() > 0, "reduced motion draws")
	view.queue_free()
	await process_frame
	print("WANGAN_REPAIR_DAY_ART_TEST checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 or checks == 0 else 0)
