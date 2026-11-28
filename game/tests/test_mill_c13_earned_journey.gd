extends "res://tests/test_public_kitchen_journey.gd"

# UNCOMPILED / UNEXECUTED CANDIDATE. Install as game/tests/test_mill_c13_earned_journey.gd (see queued-commands.md).
#
# Earned C13 mill (3x3 麵粉磨坊) on top of the honest public-kitchen journey:
#   chapter one -> picnic -> Aru story -> own stove + 2 long benches -> kitchen_register
#   -> [probe: mill build refused with World.MILL_LOCKED_MSG while the kitchen is still collecting]
#   -> grow/cook/kitchen_contribute (kitchen opened)
#   -> gather wood/stone, plant a sapling, bench, sawmill_kit, sawmill, planks,
#      bought wheat seed, labelled World.step wait, harvest, axe the matured tree (hardwood),
#      craft woodwork_parts x2 -> build "mill:0" -> queue flour / claim -> save + reload.
#
# Mutation rules: only World.act, World.move_player (via the inherited walk_to), World.step
# (labelled, simulated seconds) and World.save / World.load_world on a scratch World.
# Scratch World copies are read-only planners. No inventory, flag, object, crop, forest, time or
# position writes; no grants, no teleports, no injected meals/materials, no mill_kit.
# Probes are requests that MUST be refused with the state unchanged.
#
# Output: MILLJ ... lines, MILLJ_JOURNEY summary, MILLJ_JOURNEY_TESTS (cumulative with chapter +
# kitchen parts; chapter prints its own CHAPTER_JOURNEY lines and quits with int(failed)).

const MC_NONE := Vector2i(-1,-1)
const MC_FACING := 0
const MC_RING := 16
const MC_MAX_TRIES := 60
const MC_MAX_SOURCES := 90
const MC_MAX_CRAFTS := 6
const MC_MAX_BUYS := 12
const MC_MAX_HITS := 8
const MC_STEP_CHUNK := 240.0
const MC_LEFT := Vector2i(-1,0)
const MC_RIGHT := Vector2i(1,0)
const MC_DOWN := Vector2i(0,1)
const MC_MILL := "mill"

var mc_anchor := MC_NONE
var mc_west := MC_NONE          # builder stand cell, outside the footprint (west of the NW corner)
var mc_front := MC_NONE
var mc_bench := MC_NONE
var mc_sawmill := MC_NONE
var mc_stand := MC_NONE         # stand cell below the bench
var mc_sapling := MC_NONE
var mc_reserved := {}
var mc_planned := false
var mc_probes := 0
var mc_steps := 0
var mc_seconds := 0.0
var mc_gather_sources := 0
var mc_gather_hits := 0
var mc_bought := {}
var mc_made := {}
var mc_plank_done := 0.0
var mc_plank_jobs := 0
var mc_wheat_plots: Array = []
var mc_action_start := 0
var mc_walk_start := 0

# --- small helpers ------------------------------------------------------------

func mc_here() -> Vector2i:
	return Vector2i(floori(person().x), floori(person().y))

func mc_obj(c: Vector2i) -> Dictionary:
	return world.state.objects.get(World.key(c), {})

func mc_mill_cells(at: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for offset in World.INDUSTRY.mill_cells():out.append(at + offset)
	return out

func mc_near(target: Vector2i, limit: float = 3.0) -> bool:
	return Vector2(person().x, person().y).distance_to(Vector2(target)+Vector2(0.5,0.5)) <= limit

func mc_near_mill(limit: float = 3.0) -> bool:
	for c in mc_mill_cells(mc_anchor):
		if mc_near(c, limit):return true
	return false

func mc_count(store: Dictionary, item: String, amount: int) -> void:
	store[item] = int(store.get(item,0)) + amount

func mc_sum(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := a.duplicate()
	for item in b:out[item] = int(out.get(item,0)) + int(b[item])
	return out

func mc_queue_ids(c: Vector2i) -> Array:
	var out := []
	var q = mc_obj(c).get("processing")
	if not q is Dictionary:return out
	if not (q.active as Dictionary).is_empty():out.append(str(q.active.id))
	for list in [q.waiting, q.ready]:
		for entry in list:out.append(str(entry.id))
	return out

func mc_step(seconds: float, label: String) -> void:
	if failed or seconds <= 0.0:return
	var left := seconds
	var t0 := float(world.state.time)
	mc_steps += 1
	mc_seconds += seconds
	print("MILLJ step %d '%s' simulated_world_seconds=%.1f world_time=%.1f->%.1f (World.step, not wall clock)" % [mc_steps, label, seconds, t0, t0 + seconds])
	while left > 0.0 and not failed:
		var chunk := minf(left, MC_STEP_CHUNK)
		expect(world.step(chunk, true), "World.step %.1f s for %s" % [chunk, label])
		left -= chunk

# One real World.act; walks the inherited BFS route only when out of reach.
func mc_run(action: String, target: Vector2i, extra: String = "") -> Dictionary:
	if failed:return {}
	var near := mc_near_mill() if (mc_anchor != MC_NONE and mc_obj(mc_anchor).get("type","") == MC_MILL and target in mc_mill_cells(mc_anchor)) else mc_near(target)
	if not near:walk_to(target)
	if failed:return {}
	actions += 1
	var result: Dictionary = world.act(TOKEN, "journey-%d" % actions, action, target, extra)
	print("MILLJ %d %s %s %s | ok=%s %s | wood=%d stone=%d plank=%d hardwood=%d parts=%d wheat=%d flour=%d coins=%d" % [actions, action, target, extra, result.get("ok"), result.get("message",""), held("wood"), held("stone"), held("plank"), held("hardwood"), held("woodwork_parts"), held("wheat"), held("flour"), int(person().coins)])
	expect(bool(result.get("ok",false)), "MILLJ action failed: %s %s %s (%s)" % [action, target, extra, result.get("message","")])
	return result

# A request that MUST be refused by the real rules with no state change. `exact` (if given) must equal the message.
func mc_probe(action: String, target: Vector2i, extra: String, label: String, needle: String = "", exact: String = "") -> Dictionary:
	if failed:return {}
	var before := JSON.stringify(world.state)
	mc_probes += 1
	var result: Dictionary = world.act(TOKEN, "millj-probe-%d" % mc_probes, action, target, extra)
	print("MILLJ probe %d [%s] %s %s %s | ok=%s %s" % [mc_probes, label, action, target, extra, result.get("ok"), result.get("message","")])
	expect(not bool(result.get("ok",true)) and JSON.stringify(world.state) == before, "PROBE " + label + " is refused without any state change")
	if not needle.is_empty():
		expect(str(result.get("message","")).contains(needle), "PROBE %s names the real reason (%s)" % [label, needle])
	if not exact.is_empty():
		expect(str(result.get("message","")) == exact, "PROBE %s message is exactly the contract text (got '%s')" % [label, str(result.get("message",""))])
	return result

# Walk onto `tile` (inherited route to a neighbour, then one real step), so we never stand in a footprint.
func mc_stand_at(tile: Vector2i) -> void:
	if failed or mc_here() == tile:return
	walk_to(tile, 1.0)
	if failed:return
	var d := Vector2(tile - mc_here())
	if not is_equal_approx(d.length(), 1.0):
		expect(false, "BLOCKER: no cardinal approach onto stand cell %s" % tile)
		return
	for i in 4:world.move_player(TOKEN, d, 0.25/3.6)
	walking += 1
	expect(mc_here() == tile, "Walked onto stand cell %s" % tile)

# --- site planning (read-only, scratch copies only) ----------------------------

func mc_taken() -> Dictionary:
	var out := {stove:true, seats[0]:true, seats[1]:true, bed:true}
	for c in mc_reserved:out[c] = true
	return out

func mc_free(c: Vector2i) -> bool:
	return free_cell(c) and not mc_taken().has(c)

func mc_layout_ok(base: Dictionary, objs: Dictionary, forest: Array, must_open: Array) -> bool:
	var scratch := World.new()
	scratch.state = world.state.duplicate(true)
	for c in objs:scratch.state.objects[World.key(c)] = objs[c]
	for c in forest:scratch.state.forest[World.key(c)] = {"growth":0.0, "mature":false, "owner":TOKEN}
	var after := passable_component(scratch)
	for c in base:
		if not objs.has(c) and c not in forest and not after.has(c):return false
	for c in must_open:
		if not after.has(c):return false
	var kitchen: Array[Vector2i] = [stove, seats[0], seats[1]]
	return PK.reachable(scratch, World.COMMUNITY.table_cell(scratch.state), kitchen)

# The real build-path site predicates, evaluated read-only on a scratch World built from a copy of the live state
# (world.gd:7114 _footprint_space with check_occupants=false for a new mill, 7117 _mill_site_problem, 7093 _mill_front_claim_problem).
# These run BEFORE the KITCHEN_GATED refusal (world.gd:7146), so the pre-open probe only reaches the gate on a valid site.
func mc_source_site_ok(a: Vector2i, extra_objects: Dictionary = {}) -> bool:
	var scratch := World.new()
	scratch.state = world.state.duplicate(true)
	for c in extra_objects:scratch.state.objects[World.key(c)] = extra_objects[c]
	var space: Dictionary = scratch._footprint_space(TOKEN, a, World.INDUSTRY.mill_cells(), Vector2i(-1000,-1000), false)
	if not bool(space.get("ok", false)):return false
	if scratch._mill_site_problem(a, MC_FACING) != "":return false
	return scratch._mill_front_claim_problem(MC_MILL, a, true, false, Vector2i(-1000,-1000), World.INDUSTRY.mill_entrance_offset(MC_FACING)) == ""

func mc_ring(origin: Vector2i, radius: int) -> Array:
	var cells := []
	for y in range(origin.y-radius, origin.y+radius+1):
		for x in range(origin.x-radius, origin.x+radius+1):cells.append(Vector2i(x,y))
	return by_distance(cells, origin)

func mc_mill_objects(at: Vector2i) -> Dictionary:
	var out := {}
	var cells: Array = World.INDUSTRY.mill_cells()
	for i in cells.size():
		out[at + cells[i]] = {"type":MC_MILL, "owner":TOKEN, "items":{}, "mill_part":i, "mill_facing":MC_FACING}
	return out

func mc_plan() -> void:
	if mc_planned or failed:return
	mc_planned = true
	var base := passable_component(world)
	var tries := 0
	var mill_fronts: Array = World.INDUSTRY.MILL_FRONT_OFFSETS
	var front_offset: Vector2i = World.INDUSTRY.mill_front_offset(MC_FACING)
	# 1. mill block (3x3) + front cell + west stand cell, nearest to the donated stove.
	for a in mc_ring(stove, MC_RING):
		tries += 1
		if tries > MC_MAX_TRIES * 40:break
		var cells := mc_mill_cells(a)
		var ok := true
		for c in cells:
			if not mc_free(c):
				ok = false
				break
		if not ok:continue
		var front: Vector2i = a + front_offset
		var west: Vector2i = a + MC_LEFT
		if not mc_free(front) or not mc_free(west) or not base.has(front) or not base.has(west):continue
		if not mc_source_site_ok(a):continue
		if not mc_layout_ok(base, mc_mill_objects(a), [], [front, west]):continue
		mc_anchor = a
		mc_front = front
		mc_west = west
		break
	if mc_anchor == MC_NONE:
		expect(false, "BLOCKER: no free 3x3 mill block with a free front cell within %d of the stove that keeps every path open" % MC_RING)
		return
	for c in mc_mill_cells(mc_anchor):mc_reserved[c] = true
	mc_reserved[mc_front] = true
	mc_reserved[mc_west] = true
	# 2. bench (2 cells) + sawmill (west of the bench) + stand cell below the bench.
	var placed := mc_mill_objects(mc_anchor)
	tries = 0
	for b in mc_ring(mc_anchor, MC_RING):
		tries += 1
		if tries > MC_MAX_TRIES * 40:break
		var row := [b + MC_LEFT, b, b + MC_RIGHT]
		var ok2 := true
		for c in row:
			if not mc_free(c):
				ok2 = false
				break
		var stand: Vector2i = b + MC_DOWN
		if not ok2 or not mc_free(stand) or not base.has(stand):continue
		var trial := placed.duplicate()
		trial[b + MC_LEFT] = {"type":"sawmill", "owner":TOKEN, "items":{}}
		trial[b] = {"type":"bench", "owner":TOKEN, "items":{}}
		trial[b + MC_RIGHT] = {"type":"bench", "owner":TOKEN, "items":{}}
		if not mc_layout_ok(base, trial, [], [stand, mc_front, mc_west]):continue
		mc_bench = b
		mc_sawmill = b + MC_LEFT
		mc_stand = stand
		placed = trial
		break
	if mc_bench == MC_NONE:
		expect(false, "BLOCKER: no free bench/sawmill row with a stand cell within %d that keeps every path open" % MC_RING)
		return
	for c in [mc_bench, mc_bench + MC_RIGHT, mc_sawmill, mc_stand]:mc_reserved[c] = true
	# 3. sapling cell (a solid tree while it grows): near the bench stand, never on the mill front.
	tries = 0
	for s in mc_ring(mc_stand, 8):
		tries += 1
		if tries > MC_MAX_TRIES * 6:break
		if not mc_free(s) or s == mc_front or s == mc_west:continue
		if mc_layout_ok(base, placed, [s], [mc_stand, mc_front, mc_west]):
			mc_sapling = s
			break
	if mc_sapling == MC_NONE:
		expect(false, "BLOCKER: no free sapling cell near the bench that keeps every path open")
		return
	mc_reserved[mc_sapling] = true
	print("MILLJ site anchor=%s facing=%d entrance_part=%d front=%s west_stand=%s bench=%s sawmill=%s bench_stand=%s sapling=%s mill_fronts=%s" % [mc_anchor, MC_FACING, int(World.INDUSTRY.MILL_ENTRANCE_PARTS[MC_FACING]), mc_front, mc_west, mc_bench, mc_sawmill, mc_stand, mc_sapling, JSON.stringify(mill_fronts)])

# Keep the planned workshop/mill/sapling cells out of the farm planner of the inherited journey.
func hoe_cell(reserved: Dictionary) -> Vector2i:
	for c in mc_reserved:reserved[c] = true
	return super.hoe_cell(reserved)

# --- inherited hook: kitchen is registered (stage "collect"), not yet open ----------

func grow_food() -> void:
	if failed:return
	mc_plan()
	if failed:return
	expect(PK.stage(world.state) == "collect" and not world.kitchen_opened(), "Kitchen registered but not opened before the mill refusal probe")
	mc_stand_at(mc_west)
	if failed:return
	# Order in _build_piece: allows_public_build 7047, footprint 7114, mill site 7117, KITCHEN_GATED 7146, then
	# Village.unlocked 7159 and the material check 7203-7209. So the gate precedes the material check, but the
	# site checks precede the gate: the planned site must be valid (re-verified here with the source predicates).
	expect(held("mill_kit") == 0, "No mill_kit: plain 'mill' means the new 3x3 facing 0 (world.gd:6680)")
	expect(mc_source_site_ok(mc_anchor), "Planned mill site passes the real footprint/site predicates before the gate is probed")
	if failed:return
	mc_probe("build", mc_anchor, "mill:%d" % MC_FACING, "mill build before the public kitchen opened", "公共廚房", World.MILL_LOCKED_MSG)
	mc_probe("build", mc_anchor, "mill", "plain mill build before the public kitchen opened", "公共廚房", World.MILL_LOCKED_MSG)
	expect(not mc_obj(mc_anchor).has("type"), "No mill object exists after the refused probes")
	super.grow_food()

# --- journey --------------------------------------------------------------------

func after_chapter() -> void:
	super.after_chapter()
	if failed:
		print("MILLJ_JOURNEY skipped=parent_failed passed=false")
		print("MILLJ_JOURNEY_TESTS checks=%d failures=%d (cumulative with chapter and kitchen parts)" % [checks, failures])
		return
	mc_action_start = actions
	mc_walk_start = walking
	for stage in ["mc_premise", "mc_gather", "mc_plant", "mc_workshop", "mc_wheat", "mc_wait", "mc_hardwood", "mc_parts", "mc_build", "mc_use", "mc_persist"]:
		if failed:
			print("MILLJ stopped_before=%s (earlier failure)" % stage)
			break
		call(stage)
	print("MILLJ_JOURNEY label=scripted-world-api-not-human-play actions=%d(total %d) walk_tiles=%d(total %d) gather_sources=%d gather_hits=%d bought=%s made=%s probes=%d world_steps=%d simulated_world_seconds=%.1f(World.step,not_wall_clock) total_world_time=%.1f anchor=%s facing=%d bench=%s sawmill=%s sapling=%s inventory=%s passed=%s" % [actions - mc_action_start, actions, walking - mc_walk_start, walking, mc_gather_sources, mc_gather_hits, JSON.stringify(mc_bought), JSON.stringify(mc_made), mc_probes, mc_steps, mc_seconds, float(world.state.time), mc_anchor, MC_FACING, mc_bench, mc_sawmill, mc_sapling, JSON.stringify(bag()), not failed])
	print("MILLJ_JOURNEY_TESTS checks=%d failures=%d (cumulative with chapter and kitchen parts)" % [checks, failures])

# Derived quantities, all from data tables.
func mc_need_parts() -> int:
	return int(World.BUILD[MC_MILL].woodwork_parts)

func mc_crafts() -> int:
	return ceili(float(mc_need_parts()) / float(World.CRAFT.woodwork_parts["yield"]))

func mc_planks_needed() -> int:
	return mc_crafts() * int(World.CRAFT.woodwork_parts.ingredients.plank)

func mc_hardwood_needed() -> int:
	return mc_crafts() * int(World.CRAFT.woodwork_parts.ingredients.hardwood)

func mc_premise() -> void:
	print("MILLJ start inventory=%s coins=%d world_time=%.1f" % [JSON.stringify(bag()), int(person().coins), float(world.state.time)])
	expect(world.kitchen_opened() and bool(world.state.public_kitchen.opened), "Parent journey really opened the public kitchen (mill unlock)")
	expect("mill" in World.KITCHEN_GATED, "mill is kitchen-gated in data")
	expect(same_inventory(cost_of(World.BUILD[MC_MILL]), {"wood":25, "stone":15, "woodwork_parts":4}), "Contract: mill costs wood 25 + stone 15 + woodwork_parts 4")
	expect(same_inventory(World.CRAFT.woodwork_parts.ingredients, {"plank":2, "hardwood":1}) and int(World.CRAFT.woodwork_parts["yield"]) == 2, "Contract: woodwork_parts = plank 2 + hardwood 1, yield 2")
	var plank: Dictionary = World.INDUSTRY.PROCESS.plank
	expect(plank.station == "sawmill" and same_inventory(plank.ingredients, {"wood":4}) and int(plank["yield"]) == 2 and is_equal_approx(float(plank.time), 12.0), "Contract: plank at sawmill = wood 4, 12 s, yield 2")
	var flour: Dictionary = World.INDUSTRY.PROCESS.flour
	expect(flour.station == "mill" and same_inventory(flour.ingredients, {"wheat":2}) and is_equal_approx(float(flour.time), 60.0) and int(flour["yield"]) == 1, "Contract: flour at mill = wheat 2, 60 s, yield 1")
	expect(int(World.INDUSTRY.MILL_ENTRANCE_PARTS[MC_FACING]) == 7 and World.INDUSTRY.mill_front_offset(MC_FACING) == Vector2i(1,3) and World.HARDWOOD_YIELD == 2 and is_equal_approx(World.TREE_TIME, 180.0), "Contract: facing 0 enters at part 7, front (1,3); one mature tree = 2 hardwood after 180 s")
	for item in ["woodwork_parts", "hardwood", "flour", "mill_kit", "plank"]:
		expect(held(item) == 0, "No %s in the bag before the mill slice" % item)
	var mills := 0
	for k in world.state.objects:
		if world.state.objects[k].get("type","") == MC_MILL:mills += 1
	expect(mills == 0 and not World.CRAFT.has("mill_kit"), "No mill exists and mill_kit is not craftable")
	for c in mc_mill_cells(mc_anchor):
		expect(free_cell(c) and not world.blocked(c), "Planned mill cell %s is still free" % c)
	expect(world.is_land(mc_front) and not world.blocked(mc_front), "Front cell %s is open land" % mc_front)

func mc_gather_item(item: String, minimum: int, kinds: Array) -> void:
	var rounds := 0
	while held(item) < minimum and not failed:
		rounds += 1
		if rounds > MC_MAX_SOURCES:
			expect(false, "BLOCKER: gathering %s exceeded %d sources" % [item, MC_MAX_SOURCES])
			return
		var target := MC_NONE
		var kind := ""
		for candidate in kinds:
			target = find_resource(candidate)
			if target != MC_NONE and not mc_reserved.has(target):
				kind = candidate
				break
			target = MC_NONE
		if target == MC_NONE:
			expect(false, "BLOCKER: no reachable natural source for %s (need %d, hold %d)" % [item, minimum, held(item)])
			return
		var tool := "pick" if kind == "rock" else "axe"
		var hits := 0
		while world.resource(target) == kind and hits < MAX_HITS and not failed:
			mc_run(tool, target)
			hits += 1
		expect(world.resource(target) == "", "Natural %s at %s fully gathered in %d hits" % [kind, target, hits])
		if not failed:collect_gathered(target)
		mc_gather_hits += hits
		mc_gather_sources += 1

func mc_gather_plan() -> Dictionary:
	var jobs := ceili(float(mc_planks_needed()) / float(World.INDUSTRY.PROCESS.plank["yield"]))
	var need := {"wood":0, "stone":0}
	for part in [cost_of(World.BUILD.bench), World.CRAFT.sawmill_kit.ingredients, cost_of(World.BUILD[MC_MILL])]:
		for item in part:
			if item in need:need[item] = int(need[item]) + int(part[item])
	need.wood = int(need.wood) + jobs * int(World.INDUSTRY.PROCESS.plank.ingredients.wood)
	return need

func mc_gather() -> void:
	var need := mc_gather_plan()
	var before := bag().duplicate(true)
	print("MILLJ material_plan=%s holding=%s plank_jobs=%d hardwood_needed=%d" % [JSON.stringify(need), JSON.stringify(bag()), ceili(float(mc_planks_needed()) / float(World.INDUSTRY.PROCESS.plank["yield"])), mc_hardwood_needed()])
	var sources := {"wood":["tree"], "stone":["rock"]}
	for item in ["stone", "wood"]:
		mc_gather_item(item, int(need[item]), sources[item])
		if failed:return
	# The planted sapling needs one sapling from a felled natural tree.
	var saplings_needed := ceili(float(mc_hardwood_needed()) / float(World.HARDWOOD_YIELD))
	expect(held("sapling") >= saplings_needed, "Felled trees dropped the %d sapling(s) needed for hardwood (hold %d)" % [saplings_needed, held("sapling")])
	print("MILLJ gathered wood=%+d stone=%+d sapling=%d sources=%d hits=%d" % [held("wood") - int(before.get("wood",0)), held("stone") - int(before.get("stone",0)), held("sapling"), mc_gather_sources, mc_gather_hits])

func mc_plant() -> void:
	var count := ceili(float(mc_hardwood_needed()) / float(World.HARDWOOD_YIELD))
	expect(count == 1, "One mature tree gives all the hardwood the 2 crafts need (count %d)" % count)
	var before := bag().duplicate(true)
	mc_run("plant_tree", mc_sapling)
	if failed:return
	expect_delta(before, {"sapling":-1}, "Planting the sapling")
	expect(world.resource(mc_sapling) == "sapling" and world.state.forest.has(World.key(mc_sapling)) and not world.state.forest[World.key(mc_sapling)].mature, "Sapling planted at %s and not yet mature" % mc_sapling)
	mc_probe("axe", mc_sapling, "", "Chopping the sapling before it matures", "小樹還在長大")

func mc_build_piece(cell: Vector2i, kind: String) -> void:
	mc_stand_at(mc_stand)
	var snap := bag().duplicate(true)
	mc_run("build", cell, kind)
	if failed:return
	expect_delta(snap, negate(cost_of(World.BUILD[kind])), "Build %s at %s" % [kind, cell])
	expect(mc_obj(cell).get("type","") == kind and mc_obj(cell).get("owner","") == TOKEN and world.blocked(cell), "%s at %s is owned by the builder and solid" % [kind, cell])

func mc_craft(recipe_id: String, target_count: int) -> void:
	var recipe: Dictionary = World.CRAFT[recipe_id]
	var n := 0
	while held(recipe_id) < target_count and not failed:
		n += 1
		if n > MC_MAX_CRAFTS:
			expect(false, "BLOCKER: crafting %s exceeded %d crafts" % [recipe_id, MC_MAX_CRAFTS])
			return
		var snap := bag().duplicate(true)
		mc_run("craft", mc_bench, recipe_id)
		if failed:return
		expect_delta(snap, mc_sum(negate(recipe.ingredients), {recipe_id:int(recipe["yield"])}), "Crafting " + recipe_id)
		mc_count(mc_made, recipe_id, int(recipe["yield"]))

func mc_workshop() -> void:
	mc_build_piece(mc_bench, "bench")
	if failed:return
	mc_probe("craft", mc_bench, "woodwork_parts", "Crafting woodwork_parts without planks/hardwood", "材料不足")
	mc_craft("sawmill_kit", 1)
	mc_build_piece(mc_sawmill, "sawmill")
	if failed:return
	var plank: Dictionary = World.INDUSTRY.PROCESS.plank
	mc_plank_jobs = ceili(float(mc_planks_needed()) / float(plank["yield"]))
	var first := float(world.state.time)
	for j in mc_plank_jobs:
		var snap := bag().duplicate(true)
		mc_run("queue_processing", mc_sawmill, "plank")
		if failed:return
		expect_delta(snap, negate(plank.ingredients), "Queuing plank job %d" % (j+1))
	mc_plank_done = first + float(mc_plank_jobs) * float(plank.time)
	expect(mc_queue_ids(mc_sawmill).size() == mc_plank_jobs, "Sawmill manual queue holds %d plank jobs" % mc_plank_jobs)

func mc_buy_wheat_seed(want: int) -> void:
	var price := int(World.CROPS.wheat.seed_price)
	var tries := 0
	while held("wheat_seed") < want and not failed:
		tries += 1
		if tries > MC_MAX_BUYS:
			expect(false, "BLOCKER: buying wheat_seed exceeded %d purchases" % MC_MAX_BUYS)
			return
		if int(person().coins) < price:
			expect(false, "BLOCKER: %d coins cannot buy wheat_seed (%d); no seed source remains" % [int(person().coins), price])
			return
		var snap := bag().duplicate(true)
		var coins := int(person().coins)
		mc_run("buy", World.Village.NPCS.xiaoli.cell, "wheat")
		if failed:return
		expect_delta(snap, {"wheat_seed":1}, "Buying wheat_seed")
		expect(coins - int(person().coins) == price, "wheat_seed cost its seed_price %d" % price)
		mc_count(mc_bought, "wheat_seed", 1)

func mc_wheat_need() -> int:
	return int(World.INDUSTRY.PROCESS.flour.ingredients.wheat)

func mc_wheat() -> void:
	var plots := ceili(float(maxi(0, mc_wheat_need() - held("wheat"))) / float(World.CROPS.wheat["yield"]))
	print("MILLJ wheat_plan need=%d held=%d plots=%d seeds_held=%d coins=%d" % [mc_wheat_need(), held("wheat"), plots, held("wheat_seed"), int(person().coins)])
	mc_wheat_plots = []
	if plots <= 0:return
	mc_buy_wheat_seed(plots)
	if failed:return
	var reserved := {stove:true, seats[0]:true, seats[1]:true, bed:true}
	for n in plots:
		var plot := MC_NONE
		for k in own_crop_keys():
			if world.state.crops[k].kind == "":
				plot = World.cell(k)
				break
		if plot == MC_NONE:
			plot = hoe_cell(reserved)
			if plot == MC_NONE:
				expect(false, "BLOCKER: no free reachable farm cell for wheat")
				return
			mc_run("hoe", plot)
		var snap := bag().duplicate(true)
		mc_run("seed", plot, "wheat")
		if failed:return
		expect_delta(snap, {"wheat_seed":-1}, "Sowing wheat")
		mc_wheat_plots.append(World.key(plot))

# One labelled wait covering the wheat, the matured tree and the sawmill queue.
func mc_wait() -> void:
	var wheat_time := float(World.CROPS.wheat.time) if not mc_wheat_plots.is_empty() else 0.0
	var duration := maxf(maxf(wheat_time, World.TREE_TIME + 1.0), mc_plank_done - float(world.state.time))
	if not mc_wheat_plots.is_empty():wait_for_crop_window("wheat", duration)
	if failed:return
	for k in mc_wheat_plots:
		if not world.state.crops[k].wet:mc_run("water", World.cell(k))
	mc_plank_done = maxf(mc_plank_done, float(world.state.time))
	var left_tree := World.TREE_TIME - float(world.state.forest[World.key(mc_sapling)].growth)
	duration = maxf(maxf(wheat_time, left_tree + 1.0), mc_plank_done - float(world.state.time))
	mc_step(duration, "wheat growth + sapling maturity + sawmill planks")
	if failed:return
	expect(bool(world.state.forest[World.key(mc_sapling)].mature) and world.resource(mc_sapling) == "tree", "Planted sapling matured into a tree at %s" % mc_sapling)
	var plank: Dictionary = World.INDUSTRY.PROCESS.plank
	for j in mc_plank_jobs:
		var snap := bag().duplicate(true)
		mc_run("claim_processing", mc_sawmill)
		if failed:return
		expect_delta(snap, {"plank":int(plank["yield"])}, "Claiming plank job %d" % (j+1))
		mc_count(mc_made, "plank", int(plank["yield"]))
	expect(held("plank") >= mc_planks_needed() and mc_queue_ids(mc_sawmill).is_empty(), "Sawmill queue drained; %d planks held" % held("plank"))
	for k in mc_wheat_plots:
		var plot: Dictionary = world.state.crops[k]
		expect(plot.kind == "wheat" and float(plot.growth) >= float(World.CROPS.wheat.time), "Wheat at %s fully grown" % k)
		var snap := bag().duplicate(true)
		var delta := {"wheat":int(World.CROPS.wheat["yield"])}
		var quality := World.quality_crop(plot, World.has_crop_guarantee(person()))
		if not quality.is_empty():delta[quality] = 1
		mc_run("harvest", World.cell(k))
		if failed:return
		expect_delta(snap, delta, "Harvesting wheat")
	expect(held("wheat") >= mc_wheat_need(), "Wheat %d held for the flour job (need %d)" % [held("wheat"), mc_wheat_need()])

func mc_hardwood() -> void:
	var hits := 0
	var before := bag().duplicate(true)
	while world.resource(mc_sapling) == "tree" and hits < MC_MAX_HITS and not failed:
		mc_run("axe", mc_sapling)
		hits += 1
	expect(world.resource(mc_sapling) == "", "Matured tree at %s fully felled in %d hits" % [mc_sapling, hits])
	if failed:return
	collect_gathered(mc_sapling)
	var gained := held("hardwood") - int(before.get("hardwood",0))
	expect(gained >= World.HARDWOOD_YIELD, "Felling the matured tree dropped hardwood (+%d, base %d)" % [gained, World.HARDWOOD_YIELD])
	expect(held("hardwood") >= mc_hardwood_needed(), "Hardwood %d held for %d crafts (need %d)" % [held("hardwood"), mc_crafts(), mc_hardwood_needed()])
	mc_gather_hits += hits

func mc_parts() -> void:
	mc_craft("woodwork_parts", mc_need_parts())
	expect(held("woodwork_parts") >= mc_need_parts(), "Earned %d woodwork_parts (need %d)" % [held("woodwork_parts"), mc_need_parts()])
	var cost := cost_of(World.BUILD[MC_MILL])
	for item in cost:
		expect(held(item) >= int(cost[item]), "Holding %d %s of %d needed for the mill" % [held(item), item, int(cost[item])])

func mc_build() -> void:
	var cost := cost_of(World.BUILD[MC_MILL])
	var cells: Array = World.INDUSTRY.mill_cells()
	var entrance_part := int(World.INDUSTRY.MILL_ENTRANCE_PARTS[MC_FACING])
	expect(PK.stage(world.state) == "open" and world.kitchen_opened(), "Kitchen is open before the accepted mill build")
	mc_stand_at(mc_west)
	if failed:return
	var snap := bag().duplicate(true)
	var builds_before := int(person().get("builds", 0))
	mc_run("build", mc_anchor, "mill:%d" % MC_FACING)
	if failed:return
	expect_delta(snap, negate(cost), "Mill build cost exactly wood 25 + stone 15 + woodwork_parts 4")
	expect(int(person().get("builds", 0)) == builds_before + 1, "One build counted")
	var mills := 0
	for k in world.state.objects:
		if world.state.objects[k].get("type","") == MC_MILL:mills += 1
	expect(mills == cells.size(), "Exactly %d mill records exist (got %d)" % [cells.size(), mills])
	for i in cells.size():
		var c: Vector2i = mc_anchor + cells[i]
		var obj := mc_obj(c)
		expect(obj.get("type","") == MC_MILL and obj.get("owner","") == TOKEN and int(obj.get("mill_part",-1)) == i and int(obj.get("mill_facing",-1)) == MC_FACING, "Mill record at %s: type mill, owner builder, part %d, facing %d (%s)" % [c, i, MC_FACING, JSON.stringify(obj)])
		var solid := i != entrance_part
		expect(world.blocked(c) == solid and world.can_stand(Vector2(c) + Vector2(0.5,0.5)) == (not solid), "Cell %s (part %d) %s" % [c, i, "blocks" if solid else "is the walkable entrance"])
		if i == 0:
			expect(int(obj.get("input_wheat",-1)) == 0 and obj.get("auto_enabled", true) == false and not obj.has("job") and not obj.has("processing") and not obj.has("mill_kit") and not obj.has("input_wood"), "Anchor is an idle mill with an empty wheat buffer and automation off")
		else:
			expect(not obj.has("input_wheat") and not obj.has("processing") and not obj.has("auto_enabled"), "Extension part %d holds no buffer or queue" % i)
	expect(not world.blocked(mc_front) and world.can_stand(Vector2(mc_front) + Vector2(0.5,0.5)), "The cell in front of the entrance %s stays open" % mc_front)
	expect(held("mill_kit") == 0, "No mill_kit involved")
	var recipes := World.processing_recipes(MC_MILL)
	expect(recipes.has("flour") and not recipes.has("plank") and not recipes.has("charcoal"), "Mill processes flour only")
	mc_probe("build", mc_anchor, "mill:%d" % MC_FACING, "A second mill on the same cells")

func mc_use() -> void:
	var flour: Dictionary = World.INDUSTRY.PROCESS.flour
	var far: Vector2i = mc_anchor + Vector2i(2,2)
	var snap := bag().duplicate(true)
	var r := mc_run("queue_processing", mc_anchor, "flour")
	if failed:return
	expect_delta(snap, negate(flour.ingredients), "Queuing flour consumed wheat 2")
	expect(bool(r.get("started", false)) and mc_queue_ids(mc_anchor).size() == 1, "Flour job started at once in the mill's manual queue (anchor)")
	for c in mc_mill_cells(mc_anchor):
		if c != mc_anchor:expect(not mc_obj(c).has("processing") and not mc_obj(c).has("job"), "Extension cell %s holds no queue" % c)
	mc_probe("claim_processing", far, "", "Claiming flour before 60 s", "還要")
	mc_step(float(flour.time), "mill grinds flour")
	snap = bag().duplicate(true)
	mc_run("claim_processing", far)
	if failed:return
	expect_delta(snap, {"flour":int(flour["yield"])}, "Claiming flour through the far corner cell")
	mc_count(mc_made, "flour", int(flour["yield"]))
	expect(mc_queue_ids(mc_anchor).is_empty() and held("flour") >= int(flour["yield"]), "Mill queue empty and flour in the bag")
	mc_probe("claim_processing", mc_anchor, "", "Claiming the same flour twice", "")

# Sorted-key, numeric-normalised text so live (int) and JSON-reloaded (float) values compare equal.
func mc_canon(value) -> String:
	if value is Dictionary:
		var by_text := {}
		for k in value:by_text[str(k)] = value[k]
		var names := by_text.keys()
		names.sort()
		var parts: PackedStringArray = []
		for nm in names:parts.append("%s=%s" % [nm, mc_canon(by_text[nm])])
		return "{" + ",".join(parts) + "}"
	if value is Array:
		var items: PackedStringArray = []
		for entry in value:items.append(mc_canon(entry))
		return "[" + ",".join(items) + "]"
	if value is int or value is float:return "n" + String.num(float(value))
	if value is bool:return "b" + str(value)
	if value == null:return "null"
	return "s" + str(value)

func mc_persist() -> void:
	checkpoint("mill-final")
	if failed:return
	expect(world.save(), "World.save writes the primary save")
	var path := world.save_path
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	expect(parsed is Dictionary and int(parsed.get("version",0)) == World.SAVE_SCHEMA.VERSION, "Primary save on disk holds the current schema version")
	var reload := World.new()
	expect(reload.load_world(path) and not reload.recovered_from_backup, "Mill world reloads from the primary save")
	if failed:return
	var cells: Array = World.INDUSTRY.mill_cells()
	var entrance_part := int(World.INDUSTRY.MILL_ENTRANCE_PARTS[MC_FACING])
	for i in cells.size():
		var c: Vector2i = mc_anchor + cells[i]
		var live := mc_canon(JSON.parse_string(JSON.stringify(mc_obj(c))))
		var back: Dictionary = reload.state.objects.get(World.key(c), {})
		var disk: Dictionary = parsed.get("objects", {}).get(World.key(c), {}) if parsed is Dictionary else {}
		expect(mc_canon(back) == live, "Mill part %d at %s reloads canonically equal (live %s vs reload %s)" % [i, c, live, mc_canon(back)])
		expect(mc_canon(disk) == live, "Mill part %d at %s on disk is canonically equal to live" % [i, c])
		var solid := i != entrance_part
		expect(reload.blocked(c) == solid and reload.can_stand(Vector2(c) + Vector2(0.5,0.5)) == (not solid), "Reloaded cell %s (part %d) keeps its collision" % [c, i])
	expect(not reload.blocked(mc_front), "Reloaded front cell stays open")
	var saved: Dictionary = reload.state.players[TOKEN]
	expect(same_inventory(saved.inventory, bag()) and int(saved.coins) == int(person().coins) and int(saved.inventory.get("flour",0)) >= 1, "Reloaded inventory (with flour) and coins equal the live ones")
	expect(reload.kitchen_opened() and PK.is_site_cell(reload.state, stove), "Opened kitchen and donated stove persisted")
	for piece in [[mc_bench, "bench"], [mc_sawmill, "sawmill"]]:
		var o: Dictionary = reload.state.objects.get(World.key(piece[0]), {})
		expect(o.get("type","") == piece[1] and o.get("owner","") == TOKEN, "%s at %s persisted with its owner" % [piece[1], piece[0]])
	print("MILLJ reload mill_parts=%d flour=%d wheat=%d hardwood=%d woodwork_parts=%d" % [cells.size(), int(saved.inventory.get("flour",0)), int(saved.inventory.get("wheat",0)), int(saved.inventory.get("hardwood",0)), int(saved.inventory.get("woodwork_parts",0))])
