extends SceneTree
## Ore freight tick journal through the real World actions and clock (T015).
##
## Contract: freight transitions that happen inside World.step (B4/B5 auto load,
## arrival into the exact destination private chest, hold at the board) and
## across rest_until_dawn are journaled as committed ledger rows in the SAME
## save as the transition. Rows are private, carry no raw token and no
## freight_id, and never contain wallet/inventory deltas. A failed save rolls the
## whole tick back; persist=false ticks log nothing.
##
## PRESET (written straight into world state, not earned):
##   state.mine_depths.unlocked/pumped (chapter 4 unlocked), player region/x/y,
##   the private source chest (mine_4 "27,24") and destination chest (home
##   "41,36") and their stock, player inventory copper_ore (manual cases),
##   moving / replacing / filling the destination chest to force a hold,
##   state.salt_pan.pans[0].s = "mud" (fault injection for STEP_FAIL_SALT),
##   state.committed floor and 250 synthetic filler freight rows appended via
##   TransactionLedger.append_freight (bounds case), world.save_path (sandbox /
##   missing directory), and direct state.time bumps for the pure event API case.
## Routes and manual jobs are configured through World.act; transitions run in
## World.step / World.rest_until_dawn.

const World = preload("res://scripts/world.gd")
const Auto = preload("res://scripts/mine_auto_freight.gd")
const Freight = preload("res://scripts/mine_freight.gd")
const Schema = preload("res://scripts/save_schema.gd")
const Ledger = preload("res://scripts/transaction_ledger.gd")
const A := "ftj-owner-alpha-token"
const B := "ftj-bystander-beta-token"
const SRC := "27,24"
const DST := "41,36"
var checks := 0
var failures := 0
var serial := 0
var sandbox := ""

func _initialize() -> void:
	call_deferred("run")

func expect(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error("FAIL " + message)

# ------------------------------------------------------------------ helpers --

func pid(token: String) -> String:
	return Ledger.pid(token)

func canon_value(value):
	if value is Dictionary:
		var keys: Array = []
		for k in value:keys.append(str(k))
		keys.sort()
		var out := {}
		for k in keys:
			out[k] = canon_value(value[k] if value.has(k) else value[StringName(k)])
		return out
	if value is Array:
		var list: Array = []
		for item in value:list.append(canon_value(item))
		return list
	if value is float and is_finite(value) and floorf(value) == value:return int(value)
	return value

func canon(value) -> String:
	return JSON.stringify(canon_value(value), "", true)

func json_copy(data) -> Dictionary:
	var parsed = JSON.parse_string(JSON.stringify(data))
	return parsed if parsed is Dictionary else {}

func dig(data, path: Array, fallback = null):
	var cur = data
	for key in path:
		if cur is Dictionary and cur.has(key):cur = cur[key]
		elif cur is Array and key is int and key >= 0 and key < cur.size():cur = cur[key]
		else:return fallback
	return cur

func chest(owner: String, items: Dictionary) -> Dictionary:
	return {"type":"private_chest", "owner":owner, "items":items}

func act(w, token: String, action: String, cell: Vector2i, extra: String = "") -> Dictionary:
	serial += 1
	var raw = w.act(token, "ftj-req-%d" % serial, action, cell, extra)
	return raw if raw is Dictionary else {"ok": false, "message": ""}

func go(w, dt: float, persist: bool = true) -> bool:
	return w.step(dt, true, persist)

func until(w, target: float, persist: bool = true) -> bool:
	var dt := target - float(w.state.time)
	if dt <= 0.0:return true
	return w.step(dt, true, persist)

func src(w) -> Dictionary:
	var o = dig(w.state, ["regions", "mine_4", "objects", SRC], {})
	return o if o is Dictionary else {}

func dst(w) -> Dictionary:
	var o = dig(w.state, ["objects", DST], {})
	return o if o is Dictionary else {}

func ore(box: Dictionary) -> int:
	return int(dig(box, ["items", "copper_ore"], 0))

func job_of(w, token: String = A) -> Dictionary:
	var j = dig(w.state, ["mine_freight", "jobs", token], {})
	return j if j is Dictionary else {}

func ledger(w) -> Dictionary:
	var root = w.state.get("ledger")
	return root if root is Dictionary else {}

func entries_of(state: Dictionary) -> Array:
	var root = state.get("ledger")
	var list = root.get("entries", []) if root is Dictionary else []
	return list if list is Array else []

func freight_rows(w) -> Array:
	var out: Array = []
	for e in entries_of(w.state):
		if e is Dictionary and e.get("act") in Ledger.FREIGHT_ACTS:out.append(e)
	return out

func acts_of(list: Array) -> Array:
	var out: Array = []
	for e in list:out.append(str(e.get("act")))
	return out

func count_act(list: Array, action: String) -> int:
	var n := 0
	for e in list:
		if e.get("act") == action:n += 1
	return n

func market_rows(w) -> int:
	var n := 0
	for e in entries_of(w.state):
		if e is Dictionary and e.get("act") == Ledger.MARKET_SETTLEMENT_ACT:n += 1
	return n

func freight_part(e: Dictionary, who: String) -> Dictionary:
	var f = dig(e, ["d", who, "freight"], {})
	return f if f is Dictionary else {}

func box_of(e: Dictionary) -> Dictionary:
	var b = dig(e, ["box", 0], {})
	return b if b is Dictionary else {}

func shape_ok(e: Dictionary) -> bool:
	var keys: Array = []
	for k in e:keys.append(str(k))
	keys.sort()
	var want: Array = Ledger.COMMITTED_KEYS.duplicate()
	want.sort()
	return keys == want

func no_secrets(data, secrets: Array) -> bool:
	var text := JSON.stringify(data)
	for secret in secrets:
		if text.contains(str(secret)):return false
	return true

func schema_ok(candidate: Dictionary) -> bool:
	return Schema.validate(candidate, World.CROPS, World.BUILD, World.RECIPES, World.SIZE, World.TREE_TIME)

func remove_save(path: String) -> void:
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):DirAccess.remove_absolute(path + suffix)

func missing_path(name: String) -> String:
	return sandbox.path_join("missing-dir-" + name).path_join("world.json")

## Freight-ready world: chapter 4 unlocked, private source chest in mine_4 and
## destination chest at home, route configured and enabled through World.act.
## The owner is parked at home so the tick/rest see no mine presence.
func freight_world(path: String, source_ore: int, extra: Array = []):
	var w := World.new()
	w.save_path = path
	w.add_player(A, "ftj-a")
	for token in extra:w.add_player(str(token), "ftj-b")
	w.state.mine_depths.unlocked = 5  # PRESET
	w.state.mine_depths.pumped = 24  # PRESET
	var person: Dictionary = w.state.players[A]
	person.region = "mine_4"  # PRESET
	person.x = 34.5  # PRESET
	person.y = 21.5  # PRESET
	w.state.regions.mine_4.objects[SRC] = chest(A, {"copper_ore": source_ore})  # PRESET
	w.state.objects[DST] = chest(A, {})  # PRESET
	var config := {"source":SRC, "target":DST, "item":"copper_ore", "reserve":1, "batch":4}
	var cell: Vector2i = World.MINES.SERVICE
	expect(bool(act(w, A, "mine_auto_config", cell, JSON.stringify(config)).get("ok", false)), "Route configured through World.act")
	expect(bool(act(w, A, "mine_auto_toggle", cell).get("ok", false)), "Route enabled through World.act")
	person = w.state.players[A]
	person.region = "home"  # PRESET
	person.x = 40.5  # PRESET
	person.y = 30.5  # PRESET
	w.switch_region(World.REGIONS.HOME)
	return w

## Source 9: load at tick 1, arrive + second load one transit later, then the
## destination is replaced so the second batch is held. Rows: load, arrive, load, hold.
func journey_world(path: String, extra: Array = []):
	var w = freight_world(path, 9, extra)
	go(w, 1.0)
	var first: Array = freight_rows(w)
	if first.is_empty():return w
	until(w, float(first[0].get("t", 0.0)) + Freight.TRANSIT)
	w.state.objects[DST] = chest(A, {})  # PRESET (same-cell replacement, no freight_id)
	var second: Array = freight_rows(w)
	if second.size() < 3:return w
	until(w, float(second[2].get("t", 0.0)) + Freight.TRANSIT)
	return w

## Manual consignment through World.act: load 6 ore, target DST, dispatch. Owner then at home.
func manual_world(path: String):
	var w := World.new()
	w.save_path = path
	w.add_player(A, "ftj-a")
	w.state.mine_depths.unlocked = 5  # PRESET
	w.state.mine_depths.pumped = 24  # PRESET
	var person: Dictionary = w.state.players[A]
	person.region = "mine_4"  # PRESET
	person.x = float(Freight.LOAD_CELL.x) + 0.5  # PRESET
	person.y = float(Freight.LOAD_CELL.y) + 0.5  # PRESET
	person.inventory.copper_ore = 10  # PRESET
	w.state.objects[DST] = chest(A, {})  # PRESET
	var cell: Vector2i = Freight.LOAD_CELL
	expect(bool(act(w, A, "freight_load", cell, "copper_ore:6").get("ok", false)), "Manual load")
	expect(bool(act(w, A, "freight_target", cell, DST).get("ok", false)), "Manual target")
	expect(bool(act(w, A, "freight_dispatch", cell).get("ok", false)), "Manual dispatch")
	person = w.state.players[A]
	person.region = "home"  # PRESET
	person.x = 40.5  # PRESET
	person.y = 30.5  # PRESET
	w.switch_region(World.REGIONS.HOME)
	return w

func inflight(w) -> int:
	var j := job_of(w)
	return Freight.total(j.get("items", {})) if j.get("status") == "transit" else 0

## Sum of freight transit/held counters: loads are positive, arrives/holds negative.
func tally(list: Array) -> Dictionary:
	var out := {"load":0, "arrive":0, "hold":0, "held":0, "src_box":0, "dst_box":0}
	for e in list:
		var f := freight_part(e, str(e.get("by")))
		var transit := int(dig(f, ["transit", "copper_ore"], 0))
		var b := box_of(e)
		match e.get("act"):
			Ledger.FREIGHT_LOAD_ACT:
				out.load += transit
				out.src_box += int(dig(b, ["items", "copper_ore"], 0))
			Ledger.FREIGHT_ARRIVE_ACT:
				out.arrive += -transit
				out.dst_box += int(dig(b, ["items", "copper_ore"], 0))
			Ledger.FREIGHT_HOLD_ACT:
				out.hold += -transit
				out.held += int(dig(f, ["held", "copper_ore"], 0))
	return out

# -------------------------------------------------------------------- cases --

func run() -> void:
	sandbox = OS.get_temp_dir().path_join("ftj-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(sandbox)
	case_pure_helpers()
	case_event_api()
	case_auto_load_and_arrival()
	case_same_tick_arrival_and_load()
	case_held_destination()
	case_manual_dispatch()
	case_failed_save_retry_reload()
	case_unlogged_without_persist()
	case_salt_rollback()
	case_rest_night()
	case_bounds()
	case_validation()
	case_privacy()
	case_determinism()
	case_manual_movements()
	case_manual_replay()
	case_manual_rejects_and_failed_save()
	case_manual_reload_and_legacy()
	case_manual_tamper()
	case_manual_privacy()
	print("FREIGHT_TICK_JOURNAL checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0 or checks == 0))

## 1. Pure helpers: rid, freight_entries, append_freight, accumulate_freight.
func case_pure_helpers() -> void:
	expect(Ledger.FREIGHT_LOAD_ACT == "freight_auto_load" and Ledger.FREIGHT_ARRIVE_ACT == "freight_arrive" and Ledger.FREIGHT_HOLD_ACT == "freight_hold", "Freight act names")
	expect(Ledger.FREIGHT_ACTS.size() == 3 and "freight_hold" in Ledger.FREIGHT_ACTS, "FREIGHT_ACTS lists all three")
	expect(Ledger.freight_rid(A, "load", 61.0) == Ledger.rid("freight:%s:%s:%.3f" % [pid(A), "load", 61.0]), "freight_rid formula")
	expect(Ledger.freight_rid(A, "load", 61.0) != Ledger.freight_rid(A, "arrive", 61.0) and Ledger.freight_rid(A, "load", 61.0) != Ledger.freight_rid(A, "load", 121.0), "freight_rid separates event and ready")
	var events: Array = [
		{"ev":"load", "actor":A, "items":{"copper_ore":4}, "region":"mine_4", "cell":SRC, "ready":5.0, "t":2.0},
		{"ev":"arrive", "actor":B, "items":{"stone":2}, "cell":DST, "ready":3.0, "t":2.0},
		{"ev":"arrive", "actor":A, "items":{"copper_ore":4}, "cell":DST, "ready":3.0, "t":2.0},
		{"ev":"hold", "actor":A, "items":{"gold_ore":1}, "cell":DST, "ready":2.0, "t":2.0},
		{"ev":"arrive", "actor":A, "items":{}, "cell":DST, "ready":9.0, "t":2.0},
		{"ev":"bogus", "actor":A, "items":{"stone":1}, "ready":9.0, "t":2.0},
		"not-a-dict",
	]
	var rows := Ledger.freight_entries(events)
	expect(rows.size() == 4, "Empty-item, unknown and non-dict events produce no rows")
	if rows.size() == 4:
		expect(rows[3].get("act") == Ledger.FREIGHT_LOAD_ACT and count_act(rows, Ledger.FREIGHT_LOAD_ACT) == 1, "Arrivals and holds sort before loads")
		var ordered := true
		for i in range(1, 3):
			var p: Dictionary = rows[i - 1]
			var q: Dictionary = rows[i]
			if str(p.by) > str(q.by) or (p.by == q.by and str(p.rid) > str(q.rid)):ordered = false
		expect(ordered, "Non-load rows ordered by by then rid")
		for r in rows:
			expect(r.has("t") and is_equal_approx(float(r.t), 2.0), "Pure rows carry transient t")
			expect(str(r.rid).length() == Ledger.RID_LENGTH and str(r.by).length() == Ledger.PID_LENGTH, "Row rid/by lengths")
	var s := {"committed":3}
	expect(Ledger.append_freight(s, rows) == 4, "append_freight adds each row")
	expect(Ledger.append_freight(s, rows) == 0 and entries_of(s).size() == 4, "append_freight dedupes by rid")
	var all_shaped := true
	for e in entries_of(s):
		if not shape_ok(e) or int(e.get("c", 0)) != 3 or not is_equal_approx(float(e.get("t", -1)), 2.0):all_shaped = false
	expect(all_shaped, "Appended rows have exactly the committed keys, c, and the event t")
	expect(Ledger.valid(json_copy(s), World.REGIONS.ALL), "Synthetic freight rows validate after JSON round trip")
	var root: Dictionary = s.get("ledger", {})
	expect(int(root.get("seq", 0)) == 4 and int(root.get("dropped", -1)) == 0, "seq counts rows, nothing dropped yet")
	# Bounds of the pure accumulator and append.
	var many: Array = []
	for i in 300:many.append({"ev":"arrive", "actor":A, "items":{"copper_ore":1}, "cell":DST, "ready":float(i + 10), "t":float(i)})
	var big := Ledger.freight_entries(many)
	expect(big.size() == 300, "300 distinct synthetic arrive rows")
	var acc := {"rows":[], "discarded":0}
	Ledger.accumulate_freight(acc, big.slice(0, 100))
	Ledger.accumulate_freight(acc, big.slice(100))
	expect(acc.rows.size() == Ledger.CAP and int(acc.discarded) == 300 - Ledger.CAP, "Accumulator keeps newest CAP rows and counts discarded")
	if acc.rows.size() == Ledger.CAP and big.size() == 300:
		expect(acc.rows[Ledger.CAP - 1].get("rid") == big[299].get("rid") and acc.rows[0].get("rid") == big[300 - Ledger.CAP].get("rid"), "Accumulator rotates oldest first")
	var bound := {"committed":5}
	expect(Ledger.append_freight(bound, acc.rows, int(acc.discarded)) == Ledger.CAP, "All retained rows appended")
	var broot: Dictionary = bound.get("ledger", {})
	expect((broot.get("entries", []) as Array).size() == Ledger.CAP and int(broot.get("dropped", 0)) == 44 and int(broot.get("seq", 0)) == 300, "discarded added to both seq and dropped")
	expect(Ledger.valid(json_copy(bound), World.REGIONS.ALL), "Bounded synthetic ledger validates")
	var extra_events: Array = []
	for i in 10:extra_events.append({"ev":"hold", "actor":A, "items":{"stone":1}, "cell":DST, "ready":float(1000 + i), "t":float(400 + i)})
	expect(Ledger.append_freight(bound, Ledger.freight_entries(extra_events)) == 10, "Ten more rows appended")
	broot = bound.get("ledger", {})
	expect((broot.get("entries", []) as Array).size() == Ledger.CAP and int(broot.get("dropped", 0)) == 54 and int(broot.get("seq", 0)) == 310, "Rotation keeps CAP and counts dropped")
	expect(Ledger.valid(json_copy(bound), World.REGIONS.ALL), "Rotated ledger still validates")

## 2. MineFreight.step / MineAutoFreight.step append events only when given an Array.
func case_event_api() -> void:
	var w = freight_world(sandbox.path_join("api.json"), 9)
	w.state.time = 100.0  # PRESET (direct pure-step call, no World.step)
	var plain = w.state.duplicate(true)
	var logged = w.state.duplicate(true)
	var ev: Array = []
	var changed_plain: bool = Auto.step(plain)
	var changed_logged: bool = Auto.step(logged, ev)
	expect(changed_plain and changed_logged and canon(plain) == canon(logged), "Auto.step state is identical with or without events")
	expect(ev.size() == 1 and ev[0] is Dictionary, "Auto.step appends one load event")
	if ev.size() == 1 and ev[0] is Dictionary:
		var e: Dictionary = ev[0]
		expect(e.get("ev") == "load" and e.get("actor") == A and e.get("region") == "mine_4" and e.get("cell") == SRC, "Load event names actor, region and source cell")
		expect(int(dig(e, ["items", "copper_ore"], 0)) == 4 and is_equal_approx(float(e.get("ready", 0)), 100.0 + Freight.TRANSIT) and is_equal_approx(float(e.get("t", 0)), 100.0), "Load event items, ready and t")
	var arrive_state = logged
	arrive_state.time = 100.0 + Freight.TRANSIT  # PRESET
	var plain2 = arrive_state.duplicate(true)
	var ev2: Array = []
	var a_changed: bool = Freight.step(arrive_state, ev2)
	var p_changed: bool = Freight.step(plain2)
	expect(a_changed and p_changed and canon(arrive_state) == canon(plain2), "MineFreight.step state is identical with or without events")
	expect(ev2.size() == 1 and ev2[0] is Dictionary and ev2[0].get("ev") == "arrive" and ev2[0].get("cell") == DST, "MineFreight.step appends one arrive event")
	if ev2.size() == 1 and ev2[0] is Dictionary:
		expect(is_equal_approx(float(ev2[0].get("ready", 0)), 100.0 + Freight.TRANSIT) and is_equal_approx(float(ev2[0].get("t", 0)), 100.0 + Freight.TRANSIT), "Arrive event ready is the job's arrival time")
	var rows := Ledger.freight_entries(ev + ev2)
	expect(rows.size() == 2 and rows[0].get("act") == Ledger.FREIGHT_ARRIVE_ACT and rows[1].get("act") == Ledger.FREIGHT_LOAD_ACT, "Events turn into arrive-then-load rows")
	var held_state = plain2.duplicate(true)
	held_state.mine_freight.jobs[A] = {"status":"transit", "items":{"copper_ore":4}, "target":job_of(w).get("target", {"cell":DST, "id":"a".repeat(32)}), "ready":held_state.time}
	held_state.mine_freight.jobs[A].target = {"cell":"43,36", "id":"b".repeat(32)}
	var ev3: Array = []
	expect(Freight.step(held_state, ev3) and ev3.size() == 1 and ev3[0].get("ev") == "hold", "Missing destination yields a hold event")

## 3. Auto load, then a later arrival (source stock leaves nothing for a second batch).
func case_auto_load_and_arrival() -> void:
	var path := sandbox.path_join("auto.json")
	var w = freight_world(path, 5)
	expect(freight_rows(w).is_empty(), "No freight rows before any tick")
	var t0 := float(w.state.time)
	var c0 := int(w.state.committed)
	expect(go(w, 1.0), "First tick succeeds")
	var t1 := float(w.state.time)
	var list := freight_rows(w)
	expect(list.size() == 1, "Exactly one row after the auto load")
	if list.size() != 1:return
	var load_row: Dictionary = list[0]
	expect(shape_ok(load_row), "Load row has exactly the committed keys")
	expect(load_row.get("ok") == true and load_row.get("act") == "freight_auto_load" and load_row.get("kind") == "container" and load_row.get("by") == pid(A), "Load row act/kind/by")
	expect(load_row.get("rid") == Ledger.freight_rid(A, "load", float(load_row.get("t", 0.0)) + Freight.TRANSIT), "Load rid uses tick time + transit")
	expect(float(load_row.get("t", -1.0)) >= t0 and float(load_row.get("t", -1.0)) <= t1, "Load t lies inside the tick")
	expect(int(load_row.get("c", -1)) == int(w.state.committed) and int(w.state.committed) > c0, "Load row carries the committed number of its save")
	var d = load_row.get("d", {})
	expect(d is Dictionary and d.size() == 1 and canon(freight_part(load_row, pid(A))) == canon({"transit":{"copper_ore":4}}), "Load d is only +transit for the owner")
	expect(canon(dig(load_row, ["d", pid(A)], {})) == canon({"freight":{"transit":{"copper_ore":4}}}), "No coins/items deltas in the load row")
	var b := box_of(load_row)
	expect((load_row.get("box", []) as Array).size() == 1 and b.get("r") == "mine_4" and b.get("cell") == SRC and b.get("type") == "private_chest" and b.get("owner") == pid(A) and canon(b.get("items", {})) == canon({"copper_ore":-4}), "Load box is the source chest with -4")
	expect(ore(src(w)) == 1 and job_of(w).get("status") == "transit", "Gameplay: source drained by one batch, job in transit")
	var ready := float(load_row.t) + Freight.TRANSIT
	expect(until(w, ready - 1.0) and freight_rows(w).size() == 1, "Nothing is journaled while cargo is in flight")
	var history_field: String = Schema.CHEST_HISTORY.FIELD
	var history_before := (dst(w).get(history_field, []) as Array).size()
	expect(until(w, ready), "Arrival tick succeeds")
	list = freight_rows(w)
	expect(list.size() == 2 and list[1].get("act") == Ledger.FREIGHT_ARRIVE_ACT, "Arrival adds one freight_arrive row")
	if list.size() == 2:
		var arrive: Dictionary = list[1]
		expect(shape_ok(arrive) and arrive.get("kind") == "container" and arrive.get("by") == pid(A), "Arrive row shape")
		expect(arrive.get("rid") == Ledger.freight_rid(A, "arrive", ready), "Arrive rid uses the job's ready time")
		expect(canon(dig(arrive, ["d", pid(A)], {})) == canon({"freight":{"transit":{"copper_ore":-4}}}), "Arrive d is only -transit")
		var ab := box_of(arrive)
		expect((arrive.get("box", []) as Array).size() == 1 and ab.get("r") == "home" and ab.get("cell") == DST and ab.get("type") == "private_chest" and ab.get("owner") == pid(A) and canon(ab.get("items", {})) == canon({"copper_ore":4}), "Arrive box is the destination chest with +4")
		expect(int(arrive.get("c", -1)) == int(w.state.committed) and float(arrive.get("t", -1.0)) <= float(w.state.time) and float(arrive.get("t", -1.0)) >= ready - 1.0, "Arrive c and t belong to its tick")
		expect(int(arrive.seq) > int(load_row.seq), "Seq increases")
	expect(ore(dst(w)) == 4 and job_of(w).get("status") == "delivered", "Gameplay: destination credited once")
	expect((dst(w).get(history_field, []) as Array).size() == history_before + 1, "Per-chest ChestHistory still records the arrival once")
	expect(until(w, ready + 120.0) and freight_rows(w).size() == 2, "Later ticks add nothing")
	var tl := tally(freight_rows(w))
	expect(tl.load == 4 and tl.arrive == 4 and tl.src_box == -4 and tl.dst_box == 4, "Quantities balance")
	var reloaded := World.new()
	expect(reloaded.load_world(path) and canon(freight_rows(reloaded)) == canon(freight_rows(w)), "Reload keeps the rows")
	expect(Ledger.valid(json_copy(w.state), World.REGIONS.ALL) and no_secrets(w.state.ledger, [A, "ftj-owner"]), "Ledger valid and token-free")
	remove_save(path)

## 4. The tick where the previous batch lands also loads the next: arrive then load.
func case_same_tick_arrival_and_load() -> void:
	var path := sandbox.path_join("same.json")
	var w = freight_world(path, 9)
	expect(go(w, 1.0), "Load tick")
	var list := freight_rows(w)
	if list.size() != 1:
		expect(false, "One row after first tick")
		return
	var ready := float(list[0].t) + Freight.TRANSIT
	expect(until(w, ready), "Transition tick succeeds")
	list = freight_rows(w)
	expect(list.size() == 3 and canon(acts_of(list)) == canon(["freight_auto_load", "freight_arrive", "freight_auto_load"]), "Order inside the tick: arrive before the next load")
	if list.size() != 3:return
	var arrive: Dictionary = list[1]
	var load2: Dictionary = list[2]
	expect(int(arrive.get("c", 0)) == int(load2.get("c", -1)) and int(arrive.get("c", 0)) == int(w.state.committed), "Both rows joined the same save")
	expect(float(arrive.get("t", 0.0)) == float(load2.get("t", -1.0)), "Both rows share the tick time")
	expect(load2.get("rid") == Ledger.freight_rid(A, "load", float(load2.t) + Freight.TRANSIT) and arrive.get("rid") == Ledger.freight_rid(A, "arrive", ready), "Rids use their own ready")
	expect(list[0].rid != load2.rid and arrive.rid != load2.rid and list[0].rid != arrive.rid, "Three distinct rids")
	expect(int(list[2].seq) > int(list[1].seq) and int(list[1].seq) > int(list[0].seq), "Seq order matches journal order")
	expect(ore(dst(w)) == 4 and ore(src(w)) == 1 and inflight(w) == 4, "Gameplay: delivered 4, loaded the next 4")
	var tl := tally(list)
	expect(tl.load == 8 and tl.arrive == 4 and tl.load == tl.arrive + inflight(w), "Loads equal arrivals plus cargo in flight")
	expect(tl.src_box == -tl.load and tl.dst_box == tl.arrive, "Box deltas mirror the counters")
	remove_save(path)

## 5. Destination replaced / moved / full: cargo is held at the board, one hold row.
func case_held_destination() -> void:
	for mode in ["replaced", "moved", "full"]:
		var path := sandbox.path_join("held-%s.json" % mode)
		var w = freight_world(path, 5)
		expect(go(w, 1.0), "Load tick (%s)" % mode)
		var list := freight_rows(w)
		if list.size() != 1:
			expect(false, "One load row (%s)" % mode)
			continue
		var ready := float(list[0].t) + Freight.TRANSIT
		match mode:
			"replaced":w.state.objects[DST] = chest(A, {})  # PRESET
			"moved":
				var original: Dictionary = w.state.objects[DST]
				w.state.objects["42,36"] = original  # PRESET
				w.state.objects.erase(DST)  # PRESET
			_:dst(w).items.copper_ore = 1000000000  # PRESET
		expect(until(w, ready), "Hold tick succeeds (%s)" % mode)
		list = freight_rows(w)
		expect(list.size() == 2 and list[1].get("act") == Ledger.FREIGHT_HOLD_ACT, "One freight_hold row (%s)" % mode)
		if list.size() != 2:continue
		var hold: Dictionary = list[1]
		expect(shape_ok(hold) and hold.get("kind") == "transfer" and hold.get("by") == pid(A), "Hold row shape (%s)" % mode)
		expect(hold.get("rid") == Ledger.freight_rid(A, "hold", ready), "Hold rid uses ready (%s)" % mode)
		expect(canon(dig(hold, ["d", pid(A)], {})) == canon({"freight":{"transit":{"copper_ore":-4}, "held":{"copper_ore":4}}}), "Hold d moves transit to held (%s)" % mode)
		expect((hold.get("box", [1]) as Array).is_empty(), "Hold row has no box (%s)" % mode)
		expect(int(hold.get("c", -1)) == int(w.state.committed), "Hold c is its save (%s)" % mode)
		expect(job_of(w).get("status") == "held", "Gameplay: job held (%s)" % mode)
		expect(until(w, ready + 100.0) and freight_rows(w).size() == 2, "Held cargo logs nothing further (%s)" % mode)
		remove_save(path)

## 6. Manual dispatch: arrival and hold are logged by the tick, with no load row.
func case_manual_dispatch() -> void:
	for hold in [false, true]:
		var label := "hold" if hold else "arrive"
		var path := sandbox.path_join("manual-%s.json" % label)
		var w = manual_world(path)
		var ready := float(job_of(w).get("ready", -1.0))
		expect(ready > 0.0 and job_of(w).get("status") == "transit", "Manual job in transit (%s)" % label)
		expect(freight_rows(w).is_empty(), "Dispatch itself writes no freight_* tick row (%s)" % label)
		if hold:w.state.objects[DST] = chest(A, {})  # PRESET
		expect(until(w, ready - 1.0) and freight_rows(w).is_empty(), "Nothing before ready (%s)" % label)
		expect(until(w, ready), "Tick at ready succeeds (%s)" % label)
		var list := freight_rows(w)
		expect(list.size() == 1 and count_act(list, Ledger.FREIGHT_LOAD_ACT) == 0, "Exactly one tick row, never a load (%s)" % label)
		if list.size() != 1:continue
		var e: Dictionary = list[0]
		if hold:
			expect(e.get("act") == Ledger.FREIGHT_HOLD_ACT and e.get("rid") == Ledger.freight_rid(A, "hold", ready), "Manual hold row (%s)" % label)
			expect(canon(dig(e, ["d", pid(A)], {})) == canon({"freight":{"transit":{"copper_ore":-6}, "held":{"copper_ore":6}}}), "Manual hold d")
		else:
			expect(e.get("act") == Ledger.FREIGHT_ARRIVE_ACT and e.get("rid") == Ledger.freight_rid(A, "arrive", ready), "Manual arrive row (%s)" % label)
			expect(canon(box_of(e).get("items", {})) == canon({"copper_ore":6}) and box_of(e).get("cell") == DST and box_of(e).get("owner") == pid(A), "Manual arrive box")
			expect(ore(dst(w)) == 6, "Gameplay: destination credited")
		expect(shape_ok(e) and int(e.get("c", -1)) == int(w.state.committed), "Manual row shape and c (%s)" % label)
		var reloaded := World.new()
		expect(reloaded.load_world(path) and canon(freight_rows(reloaded)) == canon(freight_rows(w)), "Manual row reloads (%s)" % label)
		remove_save(path)

## 7. Failed save rolls the tick back byte-identically; retry appends once; reload once.
func case_failed_save_retry_reload() -> void:
	var path := sandbox.path_join("retry.json")
	var w = freight_world(path, 9)
	w.save_path = missing_path("a")
	var pre := canon(w.state)
	expect(not go(w, 1.0) and w.step_error == World.STEP_FAIL_SAVE, "Failed save fails the load tick with STEP_FAIL_SAVE")
	expect(canon(w.state) == pre and freight_rows(w).is_empty(), "Failed load tick leaves state byte-identical with no rows")
	w.save_path = path
	expect(go(w, 1.0) and freight_rows(w).size() == 1 and ore(src(w)) == 5, "Retry loads exactly once")
	var ready := float(freight_rows(w)[0].t) + Freight.TRANSIT
	w.save_path = missing_path("b")
	var pre2 := canon(w.state)
	expect(not until(w, ready) and w.step_error == World.STEP_FAIL_SAVE, "Failed save fails the arrive+load tick")
	expect(canon(w.state) == pre2 and freight_rows(w).size() == 1, "Failed arrive+load tick adds no rows and restores everything")
	expect(ore(dst(w)) == 0 and job_of(w).get("status") == "transit", "Cargo still in flight after the failed tick")
	w.save_path = path
	expect(until(w, ready), "Retry after fixing save_path succeeds")
	var list := freight_rows(w)
	expect(canon(acts_of(list)) == canon(["freight_auto_load", "freight_arrive", "freight_auto_load"]), "Retry appends the arrive and the next load exactly once")
	var rids := {}
	for e in list:rids[e.get("rid")] = true
	expect(rids.size() == list.size(), "Row rids are unique")
	var before_live := canon(w.state.get("ledger"))
	expect(go(w, 1.0) and canon(w.state.get("ledger")) == before_live, "Stepping the live world again adds nothing")
	var again := World.new()
	expect(again.load_world(path), "Reload from disk")
	expect(canon(freight_rows(again)) == canon(freight_rows(w)) and freight_rows(again).size() == 3, "Reload holds each row once")
	var snapshot := canon(again.state.get("ledger"))
	again.step(1.0, true)
	expect(canon(again.state.get("ledger")) == snapshot, "Stepping after reload adds nothing")
	remove_save(path)

## 8. persist=false outside rest transitions in memory only: no rows, no commit, no retroactive log.
func case_unlogged_without_persist() -> void:
	var path := sandbox.path_join("unlogged.json")
	var w = freight_world(path, 5)
	var committed := int(w.state.committed)
	var before_ledger := canon(w.state.get("ledger", {}))
	expect(go(w, 1.0, false), "persist=false tick succeeds")
	expect(ore(src(w)) == 1 and job_of(w).get("status") == "transit", "The load still happened in memory")
	expect(freight_rows(w).is_empty() and int(w.state.committed) == committed and canon(w.state.get("ledger", {})) == before_ledger, "No freight row and committed unchanged")
	expect(w.get("_freight_rest_journal") == null, "No rest journal outside rest")
	expect(go(w, 1.0) and freight_rows(w).is_empty(), "A later persist=true tick does not retroactively log the load")
	var ready := float(job_of(w).get("ready", 0.0))
	expect(until(w, ready - 1.0, false) and freight_rows(w).is_empty(), "More unpersisted ticks stay silent")
	expect(until(w, ready, false) and job_of(w).get("status") == "delivered" and ore(dst(w)) == 4, "Unpersisted arrival happens in memory")
	expect(freight_rows(w).is_empty() and int(w.state.committed) == committed, "Unpersisted arrival is not logged either")
	expect(go(w, 1.0) and freight_rows(w).is_empty(), "Persisted tick after the fact logs neither load nor arrival")
	remove_save(path)

## 9. SALT_PAN step failure rolls back a freight transition tick: no rows, no residue.
func case_salt_rollback() -> void:
	var path := sandbox.path_join("salt.json")
	var w = freight_world(path, 5)
	expect(go(w, 1.0) and freight_rows(w).size() == 1, "Load tick before the fault")
	var pans = dig(w.state, ["salt_pan", "pans"], [])
	if not (pans is Array and pans.size() > 0 and pans[0] is Dictionary):
		expect(true, "salt_pan.pans missing in this build: STEP_FAIL_SALT freight rollback not exercised")
		remove_save(path)
		return
	var saved_state = pans[0].get("s")
	var ready := float(freight_rows(w)[0].t) + Freight.TRANSIT
	pans[0].s = "mud"  # PRESET (fault injection, not gameplay)
	var pre := canon(w.state)
	expect(not until(w, ready) and w.step_error == World.STEP_FAIL_SALT, "Salt fault fails the arrival tick")
	expect(canon(w.state) == pre and freight_rows(w).size() == 1, "Salt rollback leaves state identical and journals nothing")
	expect(w.get("_freight_rest_journal") == null and job_of(w).get("status") == "transit" and ore(dst(w)) == 0, "No accumulator residue; cargo still in flight")
	# The rollback replaces the live state, so repair the restored pan.
	w.state.salt_pan.pans[0].s = saved_state
	expect(until(w, ready) and freight_rows(w).size() == 2 and count_act(freight_rows(w), Ledger.FREIGHT_ARRIVE_ACT) == 1, "After repair the arrival is journaled once")
	# A rest hitting the same fault also leaves nothing behind.
	var r = freight_world(sandbox.path_join("salt-rest.json"), 100)
	var rpans = dig(r.state, ["salt_pan", "pans"], [])
	if rpans is Array and rpans.size() > 0 and rpans[0] is Dictionary:
		rpans[0].s = "mud"  # PRESET (fault injection)
		var rpre := canon(r.state)
		expect(not bool(r.rest_until_dawn(A).get("ok", true)) and canon(r.state) == rpre, "Salt-failed rest restores state")
		expect(freight_rows(r).is_empty() and r.get("_freight_rest_journal") == null and r.step_error == World.STEP_FAIL_SALT, "Salt-failed rest: no rows, journal cleared")
	remove_save(path)
	remove_save(sandbox.path_join("salt-rest.json"))

## 10. Rest: per-tick transitions accumulate and commit with the morning save.
func case_rest_night() -> void:
	var path := sandbox.path_join("rest.json")
	var w = freight_world(path, 100)
	expect(float(w.state.time) < World.REST_DAWN, "Fixture starts before 06:00")
	w.save_path = missing_path("rest")
	var pre := canon(w.state)
	var res = w.rest_until_dawn(A)
	expect(res is Dictionary and not bool(res.get("ok", true)), "Failed morning save fails the rest")
	expect(canon(w.state) == pre, "Failed rest restores state byte-identically")
	expect(freight_rows(w).is_empty() and w.get("_freight_rest_journal") == null, "Failed rest leaves no rows and no journal")
	w.save_path = path
	var committed := int(w.state.committed)
	res = w.rest_until_dawn(A)
	expect(res is Dictionary and bool(res.get("ok", false)), "Retry rest succeeds")
	expect(int(w.state.committed) == committed + 1, "Rest commits exactly once")
	expect(w.get("_freight_rest_journal") == null, "Journal cleared after the morning commit")
	var list := freight_rows(w)
	var loads := count_act(list, Ledger.FREIGHT_LOAD_ACT)
	var arrives := count_act(list, Ledger.FREIGHT_ARRIVE_ACT)
	expect(loads >= 5 and loads <= 7 and arrives >= loads - 1 and arrives <= loads and count_act(list, Ledger.FREIGHT_HOLD_ACT) == 0, "Night yields alternating arrive/load cycles (loads %d, arrives %d)" % [loads, arrives])
	expect(market_rows(w) == 0, "No market rows without a stall")
	var all_morning := true
	var in_window := true
	var rids := {}
	var by_load_ready := {}
	for e in list:
		if int(e.get("c", -1)) != int(w.state.committed):all_morning = false
		if float(e.get("t", -1.0)) < 0.0 or float(e.get("t", -1.0)) > float(w.state.time):in_window = false
		if not shape_ok(e):in_window = false
		rids[e.get("rid")] = true
		if e.get("act") == Ledger.FREIGHT_LOAD_ACT:by_load_ready[Ledger.freight_rid(A, "arrive", float(e.get("t", 0.0)) + Freight.TRANSIT)] = true
	expect(all_morning, "Every rest row has the morning committed number")
	expect(in_window and rids.size() == list.size(), "Rows have valid shape, t inside the night, unique rids")
	var matched := 0
	for e in list:
		if e.get("act") == Ledger.FREIGHT_ARRIVE_ACT and by_load_ready.has(e.get("rid")):matched += 1
	expect(matched == arrives, "Every arrive rid matches a prior load's ready")
	var ordered := true
	for i in list.size():
		var e: Dictionary = list[i]
		if e.get("act") == Ledger.FREIGHT_LOAD_ACT and i > 0 and list[i - 1].get("t") == e.get("t") and list[i - 1].get("act") != Ledger.FREIGHT_ARRIVE_ACT:ordered = false
	expect(ordered, "A load sharing a tick with an arrival follows it")
	var tl := tally(list)
	expect(tl.load == tl.arrive + tl.hold + inflight(w), "Loaded quantity = arrived + held + in flight")
	expect(tl.src_box == -tl.load and tl.dst_box == tl.arrive and ore(dst(w)) == tl.arrive, "Box deltas match the chests")
	expect(ore(src(w)) == 100 - tl.load, "Source chest drained by exactly the loaded quantity")
	var reloaded := World.new()
	expect(reloaded.load_world(path) and canon(freight_rows(reloaded)) == canon(list), "Rest rows survive a disk reload")
	expect(Ledger.valid(json_copy(w.state), World.REGIONS.ALL), "Rest ledger validates")
	expect(go(w, 1.0) and freight_rows(w).size() >= list.size(), "Daytime tick keeps the rows")
	expect(canon(freight_rows(w).slice(0, list.size())) == canon(list), "Earlier rows are untouched")
	remove_save(path)

## 11. World ledger and accumulator never exceed CAP; rotation counts dropped.
func case_bounds() -> void:
	var path := sandbox.path_join("bounds.json")
	var w = freight_world(path, 100)
	if int(w.state.committed) < 1:w.state.committed = 1  # PRESET
	var filler: Array = []
	for i in 250:filler.append({"ev":"arrive", "actor":"ftj-filler", "items":{"stone":1}, "cell":"40,30", "ready":float(5000 + i), "t":0.0})
	Ledger.append_freight(w.state, Ledger.freight_entries(filler))  # PRESET (synthetic history)
	var before_size := entries_of(w.state).size()
	var root_before: Dictionary = ledger(w)
	var dropped_before := int(root_before.get("dropped", 0))
	var seq_before := int(root_before.get("seq", 0))
	var res = w.rest_until_dawn(A)
	expect(res is Dictionary and bool(res.get("ok", false)), "Rest over a nearly full ledger succeeds")
	var root: Dictionary = ledger(w)
	var size := entries_of(w.state).size()
	expect(size <= Ledger.CAP and size == Ledger.CAP, "Persisted entries never exceed CAP")
	var added := (size - before_size) + (int(root.get("dropped", 0)) - dropped_before)
	expect(added >= 10 and int(root.get("dropped", 0)) > dropped_before, "Rows were rotated out and dropped increased")
	expect(int(root.get("seq", 0)) == seq_before + added, "seq advanced by every new row, rotated or not")
	expect(int(root.get("seq", 0)) >= size + int(root.get("dropped", 0)), "seq stays at least retained plus dropped")
	var last: Dictionary = entries_of(w.state).back() if entries_of(w.state).size() > 0 else {}
	expect(last.get("act") in Ledger.FREIGHT_ACTS, "Newest row is a freight row")
	expect(w.get("_freight_rest_journal") == null, "Rest journal cleared")
	expect(Ledger.valid(json_copy(w.state), World.REGIONS.ALL), "Rotated ledger validates after JSON round trip")
	var reloaded := World.new()
	expect(reloaded.load_world(path) and entries_of(reloaded.state).size() == Ledger.CAP, "Rotated ledger reloads at CAP")
	remove_save(path)

## 12. Validation and tampering.
func case_validation() -> void:
	var path := sandbox.path_join("valid.json")
	var w = journey_world(path)
	var list := freight_rows(w)
	expect(canon(acts_of(list)) == canon(["freight_auto_load", "freight_arrive", "freight_auto_load", "freight_hold"]), "Journey journals load, arrive, load, hold")
	var base := json_copy(w.state)
	expect(Ledger.valid(json_copy(base), World.REGIONS.ALL), "Ledger.valid accepts freight rows after a JSON round trip")
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	expect(parsed is Dictionary and schema_ok(parsed), "Saved JSON passes the save schema")
	var legacy := json_copy(base)
	if legacy.get("ledger") is Dictionary:
		legacy.ledger.entries = legacy.ledger.entries.filter(func(x): return x.get("act") not in Ledger.FREIGHT_ACTS)
	expect(Ledger.valid(json_copy(legacy), World.REGIONS.ALL) and schema_ok(legacy), "Saves without freight rows stay valid")
	var none := json_copy(base)
	none.erase("ledger")
	expect(Ledger.valid(none, World.REGIONS.ALL), "Saves without a ledger stay valid")
	tamper(base, Ledger.FREIGHT_LOAD_ACT, "load with a positive box delta", func(r): r.box[0].items = {"copper_ore":4})
	tamper(base, Ledger.FREIGHT_LOAD_ACT, "load with a zero transit", func(r): r.d[r.by].freight.transit = {})
	tamper(base, Ledger.FREIGHT_LOAD_ACT, "load with a negative transit", func(r): r.d[r.by].freight.transit = {"copper_ore":-4})
	tamper(base, Ledger.FREIGHT_LOAD_ACT, "load carrying wallet coins", func(r): r.d[r.by].coins = 5)
	tamper(base, Ledger.FREIGHT_LOAD_ACT, "load carrying inventory items", func(r): r.d[r.by].items = {"copper_ore":-4})
	tamper(base, Ledger.FREIGHT_LOAD_ACT, "load without a box", func(r): r.box = [])
	tamper(base, Ledger.FREIGHT_HOLD_ACT, "hold with held != -transit", func(r): r.d[r.by].freight.held = {"copper_ore":3})
	tamper(base, Ledger.FREIGHT_HOLD_ACT, "hold with a destination box", func(r): r.box = [{"r":"home", "cell":DST, "type":"private_chest", "owner":r.by, "items":{"copper_ore":4}}])
	tamper(base, Ledger.FREIGHT_ARRIVE_ACT, "arrive with box owner != by", func(r): r.box[0].owner = "0000000000000000")
	tamper(base, Ledger.FREIGHT_ARRIVE_ACT, "arrive with a non-private_chest box", func(r): r.box[0].type = "wooden_chest")
	tamper(base, Ledger.FREIGHT_ARRIVE_ACT, "arrive with an extra box key id", func(r): r.box[0]["id"] = "x")
	tamper(base, Ledger.FREIGHT_ARRIVE_ACT, "arrive with positive transit", func(r): r.d[r.by].freight.transit = {"copper_ore":4})
	tamper(base, Ledger.FREIGHT_ARRIVE_ACT, "arrive box not matching transit", func(r): r.box[0].items = {"copper_ore":3})
	tamper(base, Ledger.FREIGHT_ARRIVE_ACT, "freight key on a deposit", func(r): r.act = "deposit")
	tamper(base, Ledger.FREIGHT_ARRIVE_ACT, "item not in MineFreight.ITEMS", Callable(self, "mutate_wood"))
	tamper(base, Ledger.FREIGHT_ARRIVE_ACT, "balanced cargo over the freight capacity", func(r):
		r.d[r.by].freight.transit = {"copper_ore":-Freight.CAPACITY, "stone":-1}
		r.box[0].items = {"copper_ore":Freight.CAPACITY, "stone":1})
	tamper(base, Ledger.FREIGHT_ARRIVE_ACT, "freight row with an unknown extra d field", func(r): r.d[r.by].freight["extra"] = {"copper_ore":1})
	tamper(base, Ledger.FREIGHT_LOAD_ACT, "load with a wrong region", func(r): r.box[0]["r"] = "home")
	remove_save(path)

func mutate_wood(r: Dictionary) -> void:
	r.d[r.by].freight.transit = {"wood":-4}
	r.box[0].items = {"wood":4}

func tamper(base: Dictionary, action: String, label: String, mutate: Callable) -> void:
	var bad := json_copy(base)
	var target: Dictionary = {}
	for e in entries_of(bad):
		if e is Dictionary and e.get("act") == action:
			target = e
			break
	if target.is_empty():
		expect(false, "Tamper fixture has a %s row (%s)" % [action, label])
		return
	mutate.call(target)
	expect(not Ledger.valid(bad, World.REGIONS.ALL), "Tampered row rejected: " + label)

## 13. Privacy: owner sees the rows; others and JSON never leak tokens or freight ids.
func case_privacy() -> void:
	var path := sandbox.path_join("privacy.json")
	var w = journey_world(path, [B])
	var list := freight_rows(w)
	expect(list.size() == 4, "Journey rows present")
	var owner_view: Array = w.ledger_view(A)
	var other_view: Array = w.ledger_view(B)
	var owner_rids := {}
	for e in owner_view:owner_rids[e.get("rid")] = true
	var owner_all := true
	for e in list:
		if not owner_rids.has(e.get("rid")):owner_all = false
	expect(owner_all, "ledger_view(owner) contains every freight row")
	var leaked := false
	for e in other_view:
		if e.get("act") in Ledger.FREIGHT_ACTS or e.get("by") == pid(A):leaked = true
	expect(not leaked, "Another player's ledger_view contains none of the owner's freight rows")
	var ids: Array = []
	for id in [src(w).get("freight_id"), dig(w.state, ["mine_auto_freight", "routes", A, "source", "id"]), dig(w.state, ["mine_auto_freight", "routes", A, "target", "id"]), dig(job_of(w), ["target", "id"])]:
		if id is String and not id.is_empty():ids.append(id)
	expect(ids.size() >= 3, "Freight ids exist in state (%d found)" % ids.size())
	expect(no_secrets(w.state.ledger, ids), "Ledger JSON carries no freight_id")
	expect(no_secrets(w.state.ledger, [A, B, "ftj-owner", "ftj-bystander"]), "Ledger JSON carries no raw token")
	expect(no_secrets([owner_view, other_view], ids + [A, B]), "Views carry no token or freight_id")
	remove_save(path)

## 14. Same scenario in two fresh worlds yields identical canonical rows.
func case_determinism() -> void:
	var first = journey_world(sandbox.path_join("det-1.json"))
	var second = journey_world(sandbox.path_join("det-2.json"))
	var a := freight_rows(first)
	var b := freight_rows(second)
	expect(a.size() == 4 and canon(a) == canon(b), "Identical scenarios journal identical rows")
	var ra: Array = []
	var rb: Array = []
	for e in a:ra.append(e.get("rid"))
	for e in b:rb.append(e.get("rid"))
	expect(ra == rb, "Identical rid order")
	var third = journey_world(sandbox.path_join("det-3.json"))
	expect(canon(freight_rows(third)) == canon(a), "Third run agrees as well")
	for i in range(1, 4):remove_save(sandbox.path_join("det-%d.json" % i))

# ------------------------------------------------- T015 manual freight rows --
## Contract: work/claude-agents/manual-freight-ledger/contract.md. Manual freight
## acts (Ledger.MANUAL_FREIGHT_ACTS) journal balanced "transfer" rows between the
## actor's inventory and the draft / transit / held buckets, in the same save.

func act_rid(w, token: String, request_text: String, action: String, cell: Vector2i, extra: String = "") -> Dictionary:
	var raw = w.act(token, request_text, action, cell, extra)
	return raw if raw is Dictionary else {"ok": false, "message": ""}

func manual_rows(state: Dictionary) -> Array:
	var out: Array = []
	for e in entries_of(state):
		if e is Dictionary and e.get("act") in Ledger.MANUAL_FREIGHT_ACTS.values():out.append(e)
	return out

func ecount(w) -> int:
	return entries_of(w.state).size()

func last_entry(w) -> Dictionary:
	var list := entries_of(w.state)
	return list.back() if list.size() > 0 else {}

func inv_ore(w, item: String = "copper_ore") -> int:
	return int(dig(w.state, ["players", A, "inventory", item], 0))

## Parks the owner at the freight board ("home") or at the mine load cell.
func park(w, where: String) -> void:
	var person: Dictionary = w.state.players[A]
	if where == "home":
		person.region = "home"  # PRESET
		person.x = 40.5  # PRESET
		person.y = 30.5  # PRESET
	else:
		person.region = "mine_4"  # PRESET
		person.x = float(Freight.LOAD_CELL.x) + 0.5  # PRESET
		person.y = float(Freight.LOAD_CELL.y) + 0.5  # PRESET
	w.switch_region(World.REGIONS.HOME)

## Owner at the mine load cell with 10 copper_ore and a private destination chest; nothing loaded yet.
func manual_start(path: String, extra: Array = []):
	var w := World.new()
	w.save_path = path
	w.add_player(A, "ftj-a")
	for token in extra:w.add_player(str(token), "ftj-b")
	w.state.mine_depths.unlocked = 5  # PRESET
	w.state.mine_depths.pumped = 24  # PRESET
	w.state.players[A].inventory.copper_ore = 10  # PRESET
	w.state.objects[DST] = chest(A, {})  # PRESET
	park(w, "mine")
	return w

## Per-ore sum of the row's items and every freight bucket is zero (and non-empty).
func conserved(row: Dictionary) -> bool:
	var body = dig(row, ["d", str(row.get("by"))], {})
	if not body is Dictionary:return false
	var maps: Array = []
	if body.has("items"):maps.append(body.items)
	var buckets = body.get("freight", {})
	if buckets is Dictionary:
		for bucket in buckets:maps.append(buckets[bucket])
	var sums := {}
	for m in maps:
		if not m is Dictionary:return false
		for k in m:sums[k] = int(sums.get(k, 0)) + int(m[k])
	for k in sums:
		if int(sums[k]) != 0:return false
	return not sums.is_empty()

func check_manual(w, row: Dictionary, act_name: String, want_d: Dictionary, request_text: String, label: String) -> void:
	expect(not row.is_empty() and row.get("act") == act_name and row.get("kind") == "transfer" and row.get("ok") == true, label + ": act/kind/ok")
	expect(row.get("by") == pid(A) and row.get("rid") == Ledger.rid(request_text), label + ": by and rid are hashed ids")
	expect((row.get("box", [1]) as Array).is_empty() and not row.has("trunc"), label + ": empty box, no trunc")
	expect(canon(row.get("d", {})) == canon(want_d), label + ": d is exactly the movement")
	expect(shape_ok(row) and int(row.get("c", -1)) == int(w.state.committed), label + ": committed keys and c")
	expect(conserved(row), label + ": items plus buckets balance to zero")

## Full manual journey: load 6, unload 2, target, dispatch, forced hold, claim, load 2 again.
## Appends the target freight_id to `ids`. Rows: load, unload, dispatch, claim, load.
func manual_flow(path: String, extra: Array = [], ids: Array = []):
	var w = manual_start(path, extra)
	var cell: Vector2i = Freight.LOAD_CELL
	expect(bool(act_rid(w, A, "mf-load-1", "freight_load", cell, "copper_ore:6").get("ok", false)), "Flow load")
	expect(bool(act_rid(w, A, "mf-unload-1", "freight_unload", cell, "copper_ore:2").get("ok", false)), "Flow unload")
	expect(bool(act_rid(w, A, "mf-target-1", "freight_target", cell, DST).get("ok", false)), "Flow target")
	var id = dig(job_of(w), ["target", "id"], "")
	if id is String and not id.is_empty():ids.append(id)
	expect(bool(act_rid(w, A, "mf-dispatch-1", "freight_dispatch", cell).get("ok", false)), "Flow dispatch")
	var ready := float(job_of(w).get("ready", -1.0))
	park(w, "home")
	w.state.objects[DST] = chest(A, {})  # PRESET (same-cell replacement forces a hold)
	expect(until(w, ready) and job_of(w).get("status") == "held", "Flow cargo held at the board")
	expect(bool(act_rid(w, A, "mf-claim-1", "freight_claim", Freight.CLAIM_CELL).get("ok", false)), "Flow claim")
	park(w, "mine")
	expect(bool(act_rid(w, A, "mf-load-2", "freight_load", cell, "copper_ore:2").get("ok", false)), "Flow second load")
	return w

## 1. Every movement journals one balanced row; no-economy acts journal nothing.
func case_manual_movements() -> void:
	expect(canon(Ledger.MANUAL_FREIGHT_ACTS) == canon({"freight_load":"freight_manual_load", "freight_unload":"freight_manual_unload", "freight_dispatch":"freight_manual_dispatch", "freight_claim":"freight_manual_claim"}),"MANUAL_FREIGHT_ACTS maps wire actions to manual journal acts")
	expect(Ledger.FREIGHT_ACTS.size() == 3 and not ("freight_manual_load" in Ledger.FREIGHT_ACTS), "FREIGHT_ACTS stays the three tick acts")
	var path := sandbox.path_join("mf-move.json")
	var w = manual_start(path)
	var cell: Vector2i = Freight.LOAD_CELL
	var who := pid(A)
	var n0 := ecount(w)
	# Load 6.
	expect(bool(act_rid(w, A, "mv-load", "freight_load", cell, "copper_ore:6").get("ok", false)), "Load 6 succeeds")
	expect(ecount(w) == n0 + 1 and manual_rows(w.state).size() == 1 and count_act(entries_of(w.state), "freight_manual_load") == 1, "Load adds exactly one freight_manual_load row")
	check_manual(w, last_entry(w), "freight_manual_load", {who:{"items":{"copper_ore":-6}, "freight":{"draft":{"copper_ore":6}}}}, "mv-load", "Load")
	expect(inv_ore(w) == 4 and job_of(w).get("status") == "draft", "Gameplay: 4 left in the bag, draft holds 6")
	# Unload 2.
	var n1 := ecount(w)
	expect(bool(act_rid(w, A, "mv-unload", "freight_unload", cell, "copper_ore:2").get("ok", false)), "Unload 2 succeeds")
	expect(ecount(w) == n1 + 1, "Unload adds exactly one row")
	check_manual(w, last_entry(w), "freight_manual_unload", {who:{"items":{"copper_ore":2}, "freight":{"draft":{"copper_ore":-2}}}}, "mv-unload", "Unload")
	expect(inv_ore(w) == 6, "Gameplay: unload returns 2 to the bag")
	# Target: no economic movement, no row.
	var n2 := ecount(w)
	expect(bool(act_rid(w, A, "mv-target", "freight_target", cell, DST).get("ok", false)), "Target succeeds")
	expect(ecount(w) == n2 and manual_rows(w.state).size() == 2, "Target writes no row")
	# Dispatch: freight only.
	var inv_before := canon(w.state.players[A].inventory)
	expect(bool(act_rid(w, A, "mv-dispatch", "freight_dispatch", cell).get("ok", false)), "Dispatch succeeds")
	expect(ecount(w) == n2 + 1, "Dispatch adds exactly one row")
	var dispatch := last_entry(w)
	check_manual(w, dispatch, "freight_manual_dispatch", {who:{"freight":{"draft":{"copper_ore":-4}, "transit":{"copper_ore":4}}}}, "mv-dispatch", "Dispatch")
	expect(not dig(dispatch, ["d", who], {}).has("items") and canon(w.state.players[A].inventory) == inv_before, "Dispatch row has no items key and the bag is unchanged")
	var ready := float(job_of(w).get("ready", -1.0))
	# Forced hold by the tick: the existing freight_hold row, no manual row.
	park(w, "home")
	w.state.objects[DST] = chest(A, {})  # PRESET (forces a hold)
	var manual_before := manual_rows(w.state).size()
	expect(until(w, ready) and job_of(w).get("status") == "held", "Cargo held at the board")
	var holds := freight_rows(w)
	expect(holds.size() == 1 and holds[0].get("act") == Ledger.FREIGHT_HOLD_ACT and manual_rows(w.state).size() == manual_before, "The tick adds the existing freight_hold row and no manual row")
	# Claim.
	var n3 := ecount(w)
	expect(bool(act_rid(w, A, "mv-claim", "freight_claim", Freight.CLAIM_CELL).get("ok", false)), "Claim succeeds")
	expect(ecount(w) == n3 + 1, "Claim adds exactly one row")
	check_manual(w, last_entry(w), "freight_manual_claim", {who:{"items":{"copper_ore":4}, "freight":{"held":{"copper_ore":-4}}}}, "mv-claim", "Claim")
	expect(inv_ore(w) == 10 and job_of(w).get("status") == "delivered", "Gameplay: all 10 ore back in the bag, job delivered")
	# A delivered job is not freight value: the next load starts a new draft normally.
	park(w, "mine")
	var n4 := ecount(w)
	expect(bool(act_rid(w, A, "mv-load-2", "freight_load", cell, "copper_ore:3").get("ok", false)), "Load after a delivered job succeeds")
	expect(ecount(w) == n4 + 1, "Load after delivery adds one row")
	check_manual(w, last_entry(w), "freight_manual_load", {who:{"items":{"copper_ore":-3}, "freight":{"draft":{"copper_ore":3}}}}, "mv-load-2", "Load after delivery")
	var all_balanced := true
	for e in manual_rows(w.state):
		if not conserved(e):all_balanced = false
	expect(manual_rows(w.state).size() == 5 and all_balanced, "Five manual rows, every one balanced")
	# Empty draft: target / cancel and unload-all journal only the unload.
	var w2 = manual_start(sandbox.path_join("mf-move2.json"))
	expect(bool(act_rid(w2, A, "e-load", "freight_load", cell, "copper_ore:3").get("ok", false)), "Empty-draft fixture load")
	expect(bool(act_rid(w2, A, "e-unload", "freight_unload", cell, "copper_ore:3").get("ok", false)) and job_of(w2).get("items", {1:1}).is_empty(), "Fixture unload empties the draft")
	var e0 := ecount(w2)
	expect(bool(act_rid(w2, A, "e-target", "freight_target", cell, DST).get("ok", false)) and ecount(w2) == e0, "Target of an empty draft writes no row")
	expect(bool(act_rid(w2, A, "e-cancel", "freight_cancel", cell).get("ok", false)) and ecount(w2) == e0 and job_of(w2).is_empty(), "Cancel of an empty draft writes no row")
	expect(manual_rows(w2.state).size() == 2, "Only the load and unload rows exist")
	remove_save(path)
	remove_save(sandbox.path_join("mf-move2.json"))

## 2. Replaying a request returns the stored receipt: no extra row, nothing moved twice.
func case_manual_replay() -> void:
	var path := sandbox.path_join("mf-replay.json")
	var w = manual_start(path)
	var cell: Vector2i = Freight.LOAD_CELL
	var first = act_rid(w, A, "rp-load", "freight_load", cell, "copper_ore:5")
	var snap := canon([w.state.players[A].inventory, job_of(w), int(w.state.committed), w.state.get("ledger", {})])
	var n := ecount(w)
	var again = act_rid(w, A, "rp-load", "freight_load", cell, "copper_ore:5")
	expect(bool(first.get("ok", false)) and canon(first) == canon(again), "Load replay returns the identical result")
	expect(ecount(w) == n and manual_rows(w.state).size() == 1 and inv_ore(w) == 5, "Load replay adds no row and does not move ore twice")
	expect(canon([w.state.players[A].inventory, job_of(w), int(w.state.committed), w.state.get("ledger", {})]) == snap, "Load replay leaves inventory, job, committed and ledger identical")
	expect(bool(act_rid(w, A, "rp-target", "freight_target", cell, DST).get("ok", false)), "Replay fixture target")
	var dispatch = act_rid(w, A, "rp-dispatch", "freight_dispatch", cell)
	var job_snap := canon(job_of(w))
	n = ecount(w)
	var dispatch_again = act_rid(w, A, "rp-dispatch", "freight_dispatch", cell)
	expect(bool(dispatch.get("ok", false)) and canon(dispatch) == canon(dispatch_again), "Dispatch replay returns the identical result")
	expect(ecount(w) == n and manual_rows(w.state).size() == 2 and canon(job_of(w)) == job_snap, "Dispatch replay adds no row and keeps the job")
	var ready := float(job_of(w).get("ready", -1.0))
	park(w, "home")
	w.state.objects[DST] = chest(A, {})  # PRESET (forces a hold)
	expect(until(w, ready) and job_of(w).get("status") == "held", "Replay fixture held")
	var claim = act_rid(w, A, "rp-claim", "freight_claim", Freight.CLAIM_CELL)
	n = ecount(w)
	var bag := inv_ore(w)
	var claim_again = act_rid(w, A, "rp-claim", "freight_claim", Freight.CLAIM_CELL)
	expect(bool(claim.get("ok", false)) and canon(claim) == canon(claim_again), "Claim replay returns the identical result")
	expect(ecount(w) == n and manual_rows(w.state).size() == 3 and inv_ore(w) == bag and bag == 10, "Claim replay adds no row and does not double the ore")
	remove_save(path)

## 3. Rejected acts and failed saves leave no manual row; a retry journals exactly once.
func case_manual_rejects_and_failed_save() -> void:
	var path := sandbox.path_join("mf-reject.json")
	var w = manual_start(path)
	w.state.players[A].inventory.copper_ore = 100  # PRESET
	var cell: Vector2i = Freight.LOAD_CELL
	expect(bool(act_rid(w, A, "rj-load", "freight_load", cell, "copper_ore:3").get("ok", false)), "Reject fixture load")
	var n := ecount(w)
	var snap := canon([w.state.players[A].inventory, job_of(w), int(w.state.committed)])
	var over = act_rid(w, A, "rj-over", "freight_load", cell, "copper_ore:30")
	expect(not bool(over.get("ok", true)) and ecount(w) == n and manual_rows(w.state).size() == 1, "Load above CAPACITY is refused with no row")
	var excess = act_rid(w, A, "rj-excess", "freight_unload", cell, "copper_ore:4")
	expect(not bool(excess.get("ok", true)) and ecount(w) == n and manual_rows(w.state).size() == 1, "Unload of more than drafted is refused with no row")
	var wrong_ore = act_rid(w, A, "rj-ore", "freight_unload", cell, "stone:1")
	expect(not bool(wrong_ore.get("ok", true)) and manual_rows(w.state).size() == 1, "Unload of an ore that was never drafted is refused with no row")
	park(w, "home")
	var nothing = act_rid(w, A, "rj-claim", "freight_claim", Freight.CLAIM_CELL)
	expect(not bool(nothing.get("ok", true)) and ecount(w) == n and manual_rows(w.state).size() == 1, "Claim with nothing held is refused with no row")
	park(w, "mine")
	expect(canon([w.state.players[A].inventory, job_of(w), int(w.state.committed)]) == snap, "Refused acts change nothing")
	# Failed save on a load: rolled back, no row, same request succeeds after the path is repaired.
	var w2 = manual_start(sandbox.path_join("mf-save.json"))
	var good: String = w2.save_path
	w2.save_path = missing_path("mf-load")
	var pre := canon([w2.state.players[A].inventory, job_of(w2), int(w2.state.committed), w2.state.get("ledger", {})])
	var failed = act_rid(w2, A, "sv-load", "freight_load", cell, "copper_ore:6")
	expect(not bool(failed.get("ok", true)), "Load with a failing save reports ok=false")
	expect(canon([w2.state.players[A].inventory, job_of(w2), int(w2.state.committed), w2.state.get("ledger", {})]) == pre and manual_rows(w2.state).is_empty(), "Failed-save load leaves state unchanged and journals no row")
	w2.save_path = good
	var m := ecount(w2)
	var retried = act_rid(w2, A, "sv-load", "freight_load", cell, "copper_ore:6")
	expect(bool(retried.get("ok", false)) and manual_rows(w2.state).size() == 1 and ecount(w2) == m + 1, "Retrying the same request journals exactly one row")
	check_manual(w2, last_entry(w2), "freight_manual_load", {pid(A):{"items":{"copper_ore":-6}, "freight":{"draft":{"copper_ore":6}}}}, "sv-load", "Retried load")
	# Failed save on a dispatch.
	expect(bool(act_rid(w2, A, "sv-target", "freight_target", cell, DST).get("ok", false)), "Failed-save fixture target")
	w2.save_path = missing_path("mf-dispatch")
	var pre2 := canon([w2.state.players[A].inventory, job_of(w2), int(w2.state.committed), w2.state.get("ledger", {})])
	var failed2 = act_rid(w2, A, "sv-dispatch", "freight_dispatch", cell)
	expect(not bool(failed2.get("ok", true)) and job_of(w2).get("status") == "draft", "Dispatch with a failing save is refused and the draft stays")
	expect(canon([w2.state.players[A].inventory, job_of(w2), int(w2.state.committed), w2.state.get("ledger", {})]) == pre2 and manual_rows(w2.state).size() == 1, "Failed-save dispatch leaves state unchanged and journals no row")
	w2.save_path = good
	var retry2 = act_rid(w2, A, "sv-dispatch", "freight_dispatch", cell)
	expect(bool(retry2.get("ok", false)) and manual_rows(w2.state).size() == 2 and job_of(w2).get("status") == "transit", "Retrying the dispatch journals exactly one row")
	check_manual(w2, last_entry(w2), "freight_manual_dispatch", {pid(A):{"freight":{"draft":{"copper_ore":-6}, "transit":{"copper_ore":6}}}}, "sv-dispatch", "Retried dispatch")
	remove_save(path)
	remove_save(good)

## 4 + 5. Manual rows survive save/load and the schema; legacy freight_load rows still load.
func case_manual_reload_and_legacy() -> void:
	var path := sandbox.path_join("mf-reload.json")
	var w = manual_flow(path)
	var rows := manual_rows(w.state)
	expect(rows.size() == 5 and canon(acts_of(rows)) == canon(["freight_manual_load", "freight_manual_unload", "freight_manual_dispatch", "freight_manual_claim", "freight_manual_load"]), "Flow journals load, unload, dispatch, claim, load")
	expect(Ledger.valid(json_copy(w.state), World.REGIONS.ALL), "Ledger.valid accepts manual rows after a JSON round trip")
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	expect(parsed is Dictionary and schema_ok(parsed), "Saved JSON with manual rows passes the save schema")
	var reloaded := World.new()
	expect(reloaded.load_world(path), "World.load_world reads the save with manual rows")
	expect(canon(manual_rows(reloaded.state)) == canon(rows), "Manual rows round-trip through load_world")
	expect(Ledger.valid(json_copy(reloaded.state), World.REGIONS.ALL), "Reloaded ledger validates")
	# Legacy generic row (pre-change saves): consume, items only, empty box.
	var base := json_copy(w.state)
	var root: Dictionary = base.ledger
	root.seq = int(root.seq) + 1
	var legacy := {"seq":int(root.seq), "c":int(base.committed), "t":0.0, "ok":true, "act":"freight_load", "kind":"consume", "by":pid(A), "rid":Ledger.rid("legacy-load"), "d":{pid(A):{"items":{"copper_ore":-3}}}, "box":[]}
	root.entries.append(legacy)
	expect(Ledger.valid(json_copy(base), World.REGIONS.ALL), "A legacy freight_load consume row still validates beside manual rows")
	expect(schema_ok(json_copy(base)), "Save with a legacy freight_load row passes the schema")
	var legacy_path := sandbox.path_join("mf-legacy.json")
	var file := FileAccess.open(legacy_path, FileAccess.WRITE)
	if file == null:
		expect(false, "Legacy fixture file can be written")
	else:
		file.store_string(JSON.stringify(base))
		file.close()
		var loaded := World.new()
		expect(loaded.load_world(legacy_path), "A save containing a legacy freight_load row loads")
		expect(count_act(entries_of(loaded.state), "freight_load") == 1 and manual_rows(loaded.state).size() == 5, "Legacy row and manual rows both kept")
	remove_save(path)
	remove_save(legacy_path)

## 6. Tampered manual rows are rejected on load validation.
func case_manual_tamper() -> void:
	var path := sandbox.path_join("mf-tamper.json")
	var w = manual_flow(path)
	var base := json_copy(w.state)
	var root: Dictionary = base.ledger
	root.seq = int(root.seq) + 1
	root.entries.append({"seq":int(root.seq), "c":int(base.committed), "t":0.0, "ok":true, "act":"freight_load", "kind":"consume", "by":pid(A), "rid":Ledger.rid("legacy-load"), "d":{pid(A):{"items":{"copper_ore":-3}}}, "box":[]})
	expect(Ledger.valid(json_copy(base), World.REGIONS.ALL), "Tamper fixture validates untouched")
	var load_act := "freight_manual_load"
	tamper(base, load_act, "load with the wrong sign", func(r): r.d[r.by] = {"items":{"copper_ore":6}, "freight":{"draft":{"copper_ore":-6}}})
	tamper(base, load_act, "load with unbalanced amounts", func(r): r.d[r.by] = {"items":{"copper_ore":-6}, "freight":{"draft":{"copper_ore":5}}})
	tamper(base, load_act, "load into the transit bucket", func(r): r.d[r.by] = {"items":{"copper_ore":-6}, "freight":{"transit":{"copper_ore":6}}})
	tamper(base, load_act, "load into the held bucket", func(r): r.d[r.by] = {"items":{"copper_ore":-6}, "freight":{"held":{"copper_ore":6}}})
	tamper(base, load_act, "load with an extra row field", func(r): r.d[r.by] = {"items":{"copper_ore":-6}, "freight":{"draft":{"copper_ore":6}}, "coins":5})
	tamper(base, load_act, "load with an extra bucket", func(r): r.d[r.by] = {"items":{"copper_ore":-6}, "freight":{"draft":{"copper_ore":3}, "extra":{"copper_ore":3}}})
	tamper(base, load_act, "load of a non-ore item", func(r): r.d[r.by] = {"items":{"wood":-6}, "freight":{"draft":{"wood":6}}})
	tamper(base, load_act, "load above the 32 capacity", func(r): r.d[r.by] = {"items":{"copper_ore":-33}, "freight":{"draft":{"copper_ore":33}}})
	tamper(base, load_act, "load with a two-ore movement", func(r): r.d[r.by] = {"items":{"copper_ore":-3, "stone":-2}, "freight":{"draft":{"copper_ore":3, "stone":2}}})
	tamper(base, load_act, "load without the freight part", func(r): r.d[r.by] = {"items":{"copper_ore":-6}})
	tamper(base, load_act, "load with an empty freight part", func(r): r.d[r.by] = {"items":{"copper_ore":-6}, "freight":{}})
	tamper(base, load_act, "load with trunc", func(r): r.trunc = true)
	tamper(base, load_act, "load with a non-empty box", func(r): r.box = [{"r":"home", "cell":"40,30", "type":"private_chest", "items":{"copper_ore":6}}])
	tamper(base, load_act, "load keyed by another pid", func(r): r.d = {"0".repeat(Ledger.PID_LENGTH):{"items":{"copper_ore":-6}, "freight":{"draft":{"copper_ore":6}}}})
	tamper(base, load_act, "load with a second player entry", func(r): r.d["0".repeat(Ledger.PID_LENGTH)] = {"items":{"copper_ore":1}})
	tamper(base, load_act, "load with kind consume", func(r): r.kind = "consume")
	tamper(base, load_act, "load with kind container", func(r): r.kind = "container")
	tamper(base, "freight_manual_unload", "unload with the wrong sign", func(r): r.d[r.by] = {"items":{"copper_ore":-2}, "freight":{"draft":{"copper_ore":2}}})
	tamper(base, "freight_manual_unload", "unload from the transit bucket", func(r): r.d[r.by] = {"items":{"copper_ore":2}, "freight":{"transit":{"copper_ore":-2}}})
	tamper(base, "freight_manual_dispatch", "dispatch carrying an items key", func(r): r.d[r.by] = {"items":{"copper_ore":4}, "freight":{"draft":{"copper_ore":-4}, "transit":{"copper_ore":4}}})
	tamper(base, "freight_manual_dispatch", "dispatch with swapped signs", func(r): r.d[r.by] = {"freight":{"draft":{"copper_ore":4}, "transit":{"copper_ore":-4}}})
	tamper(base, "freight_manual_dispatch", "dispatch without a transit bucket", func(r): r.d[r.by] = {"freight":{"draft":{"copper_ore":-4}}})
	tamper(base, "freight_manual_dispatch", "dispatch unbalanced", func(r): r.d[r.by] = {"freight":{"draft":{"copper_ore":-4}, "transit":{"copper_ore":3}}})
	tamper(base, "freight_manual_claim", "claim with the wrong sign", func(r): r.d[r.by] = {"items":{"copper_ore":-4}, "freight":{"held":{"copper_ore":4}}})
	tamper(base, "freight_manual_claim", "claim from the draft bucket", func(r): r.d[r.by] = {"items":{"copper_ore":4}, "freight":{"draft":{"copper_ore":-4}}})
	tamper(base, "freight_manual_claim", "claim without items", func(r): r.d[r.by] = {"freight":{"held":{"copper_ore":-4}}})
	tamper(base, "freight_load", "legacy freight_load row carrying a freight field", func(r): r.d[r.by].freight = {"draft":{"copper_ore":3}})
	remove_save(path)

## 7. Privacy of manual rows.
func case_manual_privacy() -> void:
	var path := sandbox.path_join("mf-privacy.json")
	var ids: Array = []
	var w = manual_flow(path, [B], ids)
	var rows := manual_rows(w.state)
	expect(rows.size() == 5, "Privacy fixture has five manual rows")
	var owner_view: Array = w.ledger_view(A)
	var other_view: Array = w.ledger_view(B)
	var owner_rids := {}
	for e in owner_view:owner_rids[e.get("rid")] = true
	var seen := true
	for e in rows:
		if not owner_rids.has(e.get("rid")):seen = false
	expect(seen, "ledger_view(owner) contains every manual row")
	var leaked := false
	for e in other_view:
		if e.get("by") == pid(A) or e.get("act") in Ledger.MANUAL_FREIGHT_ACTS.values():leaked = true
	expect(not leaked, "Another player's ledger_view contains none of the owner's manual rows")
	expect(ids.size() == 1, "Freight id captured for the privacy scan")
	var secrets: Array = [A, "ftj-owner", "mf-", DST]
	secrets.append_array(ids)
	expect(no_secrets(rows, secrets), "Manual rows carry no raw token, request text, freight id or target cell")
	expect(no_secrets([owner_view, other_view], secrets), "Views carry no raw token, request text, freight id or target cell")
	expect(no_secrets(rows, [B, "ftj-bystander"]), "Manual rows never mention the bystander")
	remove_save(path)
