extends SceneTree
## Market settlement journal through the real World actions and clock.
##
## Contract: when MARKET.step settles a stall inside World.step, one committed
## ledger row per settled owner (act "market_settlement", kind "sale") joins the
## same save; failed save rolls everything back. Only a durable tick or rest
## records the journal row. Rows are private and contain no raw tokens.
##
## PRESET (written straight into world state, not earned):
##   state.picnic, state.time, player x/y, inventories (make_world); the second
##   world day via state.time; world.active_tokens.erase(offline owner);
##   player.market.till/total (cap and zero-sale cases); world._ledger_pending
##   (one injected rejected row); world.save_path (sandbox / missing directory).
## Stalls are stocked and opened through World.act; settlement runs in World.step.

const World = preload("res://scripts/world.gd")
const Market = preload("res://scripts/market_stall.gd")
const Schema = preload("res://scripts/save_schema.gd")
const Ledger = preload("res://scripts/transaction_ledger.gd")
const Session = preload("res://scripts/session.gd")
const DAY := 1440.0
const A := "msj-owner-alpha-token"
const B := "msj-owner-beta-token"
const C := "msj-bystander-gamma-token"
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

func plr(w, token: String) -> Dictionary:
	return w.state.players[token]

func market_of(w, token: String) -> Dictionary:
	var m = plr(w, token).get("market")
	return m if m is Dictionary else {}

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

func act(w, token: String, action: String, cell: Vector2i, extra: String = "") -> Dictionary:
	serial += 1
	var raw = w.act(token, "msj-req-%d" % serial, action, cell, extra)
	return raw if raw is Dictionary else {"ok": false, "message": ""}

func make_world(tokens: Array, day_index: int = 0) -> World:
	var w := World.new()
	for token: String in tokens:w.add_player(token, token.left(6))
	w.state.picnic = true  # PRESET
	w.state.time = DAY * day_index + 120.0  # PRESET
	var cell := Market.cell_for(w.state)
	for token: String in tokens:
		plr(w, token).x = float(cell.x) + 0.5  # PRESET
		plr(w, token).y = float(cell.y) + 1.5  # PRESET
		var inv: Dictionary = plr(w, token).inventory
		for item in ["radish", "soup", "carrot", "bluebell"]:inv[item] = 20  # PRESET
	return w

func open_with(w, token: String, stock: Dictionary) -> void:
	var cell := Market.cell_for(w.state)
	for item: String in stock:
		var r := act(w, token, "market_stock", cell, "%s:%d" % [item, int(stock[item])])
		expect(bool(r.get("ok", false)), "%s stocks %s" % [token.left(8), item])
	expect(bool(act(w, token, "market_open", cell).get("ok", false)), "%s opens" % token.left(8))

func next_day(w) -> void:
	w.state.time = (floorf(float(w.state.time) / DAY) + 1.0) * DAY + 5.0  # PRESET

func ledger(w) -> Dictionary:
	var root = w.state.get("ledger")
	return root if root is Dictionary else {}

func rows(w) -> Array:
	var list = ledger(w).get("entries", [])
	var out: Array = []
	if list is Array:
		for e in list:
			if e is Dictionary and e.get("act") == Ledger.MARKET_SETTLEMENT_ACT:out.append(e)
	return out

func row_for(w, token: String) -> Dictionary:
	for e in rows(w):
		if e.get("by") == pid(token):return e
	return {}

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

## Fixture shared by several cases: A online radish 12 and B offline soup 12.
func two_owner_world(path: String = ""):
	var w = make_world([A, B, C])
	open_with(w, A, {"radish": 12})
	open_with(w, B, {"soup": 12})
	w.active_tokens.erase(B)  # PRESET
	if not path.is_empty():w.save_path = path
	next_day(w)
	return w

# -------------------------------------------------------------------- cases --

func run() -> void:
	sandbox = OS.get_temp_dir().path_join("msj-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(sandbox)
	case_single_owner()
	case_two_owners()
	case_blocked_save()
	case_unpersisted()
	case_overnight()
	case_non_settlement()
	case_cap_and_zero()
	case_pending_rejects()
	case_determinism()
	print("MARKET_SETTLEMENT_JOURNAL checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0 or checks == 0))

## 1. One online owner: exact row, gameplay numbers unchanged.
func case_single_owner() -> void:
	var path := sandbox.path_join("single.json")
	var w = make_world([A])
	open_with(w, A, {"radish": 3, "soup": 5, "bluebell": 4})
	w.save_path = path
	next_day(w)
	var coins_before := int(plr(w, A).coins)
	var committed_before := int(w.state.committed)
	expect(not w.state.has("ledger") or rows(w).is_empty(), "No settlement row before the tick")
	expect(w.step(0.5, true), "Settling step succeeds")
	var m := market_of(w, A)
	expect(int(m.till) == 261 and int(m.report.coins) == 261 and m.pending == false, "Market numbers match market_stall (till 261)")
	expect(int(plr(w, A).coins) == coins_before, "Settlement does not touch player.coins")
	expect(int(w.state.committed) == committed_before + 1, "Tick committed once")
	var list := rows(w)
	expect(list.size() == 1, "Exactly one settlement row")
	var e := row_for(w, A)
	expect(e.get("ok") == true and e.get("kind") == "sale" and e.get("act") == "market_settlement", "Row is a committed sale / market_settlement")
	expect(e.get("rid") == Ledger.market_settlement_rid(A, 0) and e.get("by") == pid(A), "Row rid is market_settlement_rid(owner, open_day), by is pid")
	expect(int(e.get("c", -1)) == int(w.state.committed) and is_equal_approx(float(e.get("t", -1)), float(w.state.time)), "Row carries post-commit c and state.time")
	var d: Dictionary = e.get("d", {}).get(pid(A), {})
	var market_row: Dictionary = d.get("market", {})
	expect(e.get("d", {}).size() == 1 and d.size() == 1 and int(market_row.get("proceeds", 0)) == 261, "The settlement records till proceeds, not wallet coins")
	var items: Dictionary = market_row.get("sold", {})
	expect(items.size() == 3 and int(items.get("radish", 0)) == 3 and int(items.get("bluebell", 0)) == 3 and int(items.get("soup", 0)) == 2, "Sold quantities represent stall stock")
	expect((e.get("box", [1]) as Array).is_empty(), "box is empty")
	expect(no_secrets(w.state.ledger, [A, "msj-owner"]), "No raw token in the ledger JSON")
	var reloaded = World.new()
	expect(reloaded.load_world(path), "Saved file reloads")
	expect(canon(rows(reloaded)) == canon(rows(w)), "Row is in the same save as the settlement")
	expect(int(market_of(reloaded, A).till) == 261, "Saved settlement is present with the row")
	var disk := json_copy(w.state)
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	expect(parsed is Dictionary and schema_ok(parsed), "Saved JSON passes the save schema")
	expect(Ledger.valid(disk, World.REGIONS.ALL), "Ledger.valid accepts the live ledger after JSON round trip")
	expect(w.ledger_view(A).any(func(x): return x.get("rid") == e.rid), "ledger_view(owner) contains the row")
	var collect := act(w,A,"market_collect",Market.cell_for(w.state))
	var wallet: Dictionary = w.state.ledger.entries.back()
	expect(collect.ok and wallet.act == "market_collect" and wallet.kind == "transfer" and wallet.d[pid(A)].coins == 261,"Collect transfers proceeds into the wallet")
	expect(rows(w).size() == 1 and int(plr(w,A).coins) == coins_before + 261 and int(market_of(w,A).till) == 0,"Collect credits the wallet once without a second sale")
	var bad := json_copy(w.state)
	for bad_entry: Dictionary in bad.ledger.entries:
		if bad_entry.act == Ledger.MARKET_SETTLEMENT_ACT:bad_entry.d[pid(A)].coins = 261
	expect(not Ledger.valid(bad,World.REGIONS.ALL),"A settlement cannot masquerade as a wallet credit")
	remove_save(path)

## 2. Online + offline owners in one tick; bystander sees nothing.
func case_two_owners() -> void:
	var w = two_owner_world()
	var wallet_a := int(plr(w, A).coins)
	var wallet_b := int(plr(w, B).coins)
	expect(w.step(0.5, true), "Two-owner tick succeeds")
	var list := rows(w)
	expect(list.size() == 2, "One row per settled owner")
	if list.size() != 2:return
	var by_order: Array = [str(list[0].by), str(list[1].by)]
	var sorted_by := by_order.duplicate()
	sorted_by.sort()
	expect(by_order == sorted_by, "Rows are ordered by pid")
	expect(list[0].rid != list[1].rid and list[0].rid == Ledger.market_settlement_rid(A if list[0].by == pid(A) else B, 0), "Two distinct rids")
	var ra := row_for(w, A)
	var rb := row_for(w, B)
	expect(int(ra.d[pid(A)].market.proceeds) == 160 and int(ra.d[pid(A)].market.sold.radish) == 5, "Online owner row: 5 radish for 160")
	expect(int(rb.d[pid(B)].market.proceeds) == 180 and int(rb.d[pid(B)].market.sold.soup) == 5, "Offline owner row: 5 soup for 180")
	expect(not w.active_tokens.has(B) and market_of(w, B).pending == false, "Offline owner was settled")
	expect(int(market_of(w, A).till) == 160 and int(market_of(w, B).till) == 180, "Tills match the rows")
	expect(int(plr(w, A).coins) == wallet_a and int(plr(w, B).coins) == wallet_b, "Wallets untouched by settlement")
	var va: Array = w.ledger_view(A)
	var vb: Array = w.ledger_view(B)
	var vc: Array = w.ledger_view(C)
	expect(va.any(func(x): return x.get("rid") == ra.rid) and not va.any(func(x): return x.get("rid") == rb.rid), "Owner A sees only A's row")
	expect(vb.any(func(x): return x.get("rid") == rb.rid) and not vb.any(func(x): return x.get("rid") == ra.rid), "Owner B sees only B's row")
	expect(not vc.any(func(x): return x.get("act") == Ledger.MARKET_SETTLEMENT_ACT), "Bystander sees no settlement row")
	expect(no_secrets(w.state.ledger, [A, B, C]) and no_secrets([va, vb, vc], [A, B, C]), "No raw token in ledger or views")
	var session := Session.new()
	root.add_child(session)
	session.set_physics_process(false)
	session.world = w
	session.peers = {1: A, 2: B}
	var leaked := false
	var public: Dictionary = session.public_state("home")
	if public.has("ledger") or JSON.stringify(public).contains(str(ra.rid)):leaked = true
	for region in World.REGIONS.ALL:
		if w.region_snapshot(region).has("ledger"):leaked = true
	expect(not leaked, "Public state and region snapshots never carry the ledger")
	session.world = null
	session.queue_free()
	expect(schema_ok(json_copy(w.state)) and Ledger.valid(json_copy(w.state), World.REGIONS.ALL), "Two-owner state is schema and ledger valid")

## 3. Blocked save: full rollback, retry once, reload once.
func case_blocked_save() -> void:
	var path := sandbox.path_join("retry.json")
	var w = two_owner_world(path)
	var pre := canon(w.state)
	var pre_pending := canon(w._ledger_pending)
	w.save_path = sandbox.path_join("missing-dir").path_join("world.json")
	expect(not w.step(0.5, true) and w.step_error == World.STEP_FAIL_SAVE, "Blocked save fails the step with STEP_FAIL_SAVE")
	expect(canon(w.state) == pre, "Failed tick leaves state byte-identical (ledger, till, time, committed)")
	# market_stock already journaled "consume" rows, so the root exists; only settlement rows must be absent.
	expect(rows(w).is_empty(), "No settlement row survives the rollback")
	expect(market_of(w, A).pending == true and market_of(w, B).pending == true, "Stalls are still pending")
	expect(canon(w._ledger_pending) == pre_pending, "Pending rejects unchanged by the failed tick")
	w.save_path = path
	expect(w.step(0.5, true), "Retry after fixing save_path succeeds")
	expect(rows(w).size() == 2 and row_for(w, A).size() > 0 and row_for(w, B).size() > 0, "Exactly one row per owner after retry")
	expect(int(market_of(w, A).till) == 160, "Settlement happened once")
	var again = World.new()
	expect(again.load_world(path), "Reload from disk")
	expect(rows(again).size() == 2, "Reload keeps each row once")
	var snapshot := canon(again.state.get("ledger"))
	again.step(0.5, true)
	expect(rows(again).size() == 2 and canon(again.state.get("ledger")) == snapshot, "Stepping after reload adds nothing")
	w.step(0.5, true)
	expect(rows(w).size() == 2, "Stepping the live world again adds nothing")
	remove_save(path)

## 4. A simulated tick settles the stall in memory without logging a commit.
func case_unpersisted() -> void:
	var path := sandbox.path_join("never-written.json")
	var w = two_owner_world(path)
	remove_save(path)
	var committed := int(w.state.committed)
	expect(w.step(0.5, true, false), "persist=false settling step succeeds")
	expect(rows(w).is_empty() and market_of(w, A).pending == false, "Simulation does not log an uncommitted settlement")
	expect(int(w.state.committed) == committed, "committed is not incremented")
	expect(not FileAccess.file_exists(path), "Nothing was written to disk")
	expect(w.step(0.5, true, false) and rows(w).is_empty(), "Further simulation still logs nothing")

func case_overnight() -> void:
	var path := sandbox.path_join("overnight.json")
	var w: World = two_owner_world(path)
	w.state.time = DAY + World.REST_DAWN - 0.5
	var before := canon(w.state)
	w.save_path = sandbox.path_join("missing-rest-dir").path_join("world.json")
	expect(not w.rest_until_dawn(A).ok and canon(w.state) == before, "A failed morning save rolls back settlement and journal")
	w.save_path = path
	expect(w.rest_until_dawn(A).ok and rows(w).size() == 2, "Rest commits both settlements and their rows")
	var committed := int(w.state.committed)
	for entry: Dictionary in rows(w):
		expect(int(entry.c) == committed, "Rest rows use the morning save's commit number")
	var loaded := World.new()
	expect(loaded.load_world(path) and canon(rows(loaded)) == canon(rows(w)), "Morning rows survive a disk reload")
	remove_save(path)

## 5. Ticks without a settlement leave the ledger alone.
func case_non_settlement() -> void:
	var w = make_world([A])
	var had: bool = w.state.has("ledger")
	expect(w.step(0.5, true), "Tick with no stall")
	expect(w.state.has("ledger") == had and rows(w).is_empty(), "No stall: no rows, no ledger created")
	open_with(w, A, {"radish": 4})
	had = w.state.has("ledger")
	var before := canon(w.state.get("ledger", {}))
	expect(w.step(0.5, true), "Tick on the opening day")
	expect(market_of(w, A).pending == true and rows(w).is_empty(), "Same day: stall stays pending, no row")
	expect(w.state.has("ledger") == had and canon(w.state.get("ledger", {})) == before, "Same-day tick leaves the ledger untouched")
	next_day(w)
	expect(w.step(0.5, true) and rows(w).size() == 1, "Next-day tick settles once")
	var after := canon(w.state.get("ledger"))
	w.state.time = float(w.state.time) + 1.0  # PRESET
	expect(w.step(0.5, true) and canon(w.state.get("ledger")) == after, "Later tick adds nothing")

## 6. Cap-limited sales and zero revenue.
func case_cap_and_zero() -> void:
	var w = make_world([A])
	open_with(w, A, {"radish": 3})
	var m := market_of(w, A)
	m.till = World.SHIPPING.MAX_COINS - 40  # PRESET
	m.total = World.SHIPPING.MAX_COINS  # PRESET
	next_day(w)
	expect(w.step(0.5, true), "Capped settlement step")
	var after := market_of(w, A)
	var delta := int(after.till) - (World.SHIPPING.MAX_COINS - 40)
	expect(delta == 32 and after.report.sold == {"radish": 1}, "Cap allows exactly one radish (32)")
	var e := row_for(w, A)
	expect(rows(w).size() == 1 and int(e.d[pid(A)].market.proceeds) == delta and int(e.d[pid(A)].market.sold.radish) == 1, "Row proceeds equal the capped till delta")
	var z = make_world([B])
	open_with(z, B, {"radish": 3})
	var zm := market_of(z, B)
	zm.till = World.SHIPPING.MAX_COINS - 10  # PRESET
	zm.total = World.SHIPPING.MAX_COINS  # PRESET
	next_day(z)
	expect(z.step(0.5, true), "Zero-sale settlement step")
	expect(int(market_of(z, B).report.coins) == 0 and market_of(z, B).pending == false, "Cap blocks every sale")
	expect(rows(z).is_empty(), "Zero revenue and nothing sold: no row")
	var e2 = make_world([C])
	open_with(e2, C, {"soup": 1})
	expect(bool(act(e2, C, "market_take", Market.cell_for(e2.state), "soup:1").get("ok", false)), "Owner empties the opened stall")
	next_day(e2)
	expect(e2.step(0.5, true) and rows(e2).is_empty(), "Emptied stall settles with nothing: no row")

## 7. Pending rejected requests survive a settlement tick.
func case_pending_rejects() -> void:
	var path := sandbox.path_join("pending.json")
	var w = two_owner_world(path)
	w._ledger_pending.append(Ledger.rejected_entry("deposit", A, "msj-rejected", "refused", float(w.state.time)))  # PRESET
	var pending := canon(w._ledger_pending)
	expect(w.step(0.5, true), "Settlement tick with a pending reject")
	expect(canon(w._ledger_pending) == pending, "Pending rejects untouched")
	expect((ledger(w).get("rejected", []) as Array).is_empty(), "Settlement never writes into root.rejected")
	expect(rows(w).size() == 2, "Settlement rows still added")
	remove_save(path)

## 8. Same scenario in two fresh worlds yields identical rows.
func case_determinism() -> void:
	var first := run_scenario()
	var second := run_scenario()
	expect(first.size() == 2 and canon(first) == canon(second), "Identical scenarios journal identical rows")
	expect(canon(first) == canon(run_scenario()), "Third run agrees as well")

func run_scenario() -> Array:
	var w = two_owner_world()
	w.step(0.5, true)
	return rows(w)
