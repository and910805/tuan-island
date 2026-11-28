extends "res://tests/network_egg_basket.gd"
## Dedicated room, isolated save and two real loopback WebSocket clients at the Wangan lighthouse.
## Fixture: picnic room, host clock at summer 13 18:05 (open phase), players placed at legitimate venue cells.
const Event = preload("res://scripts/wangan_lighthouse.gd")
const Venue = preload("res://scripts/wangan_lighthouse_venue.gd")
const ALPHA := "lighthouse-net-alpha"
const BETA := "lighthouse-net-beta"
const DAY := 1440.0
const OPEN_TIME := float(Event.OPEN_FIRST) * DAY + 1085.0 # summer 13, 18:05
var host: Session
var members: Dictionary = {}
var responses: Dictionary = {}

func own(client: Session) -> Dictionary:
	return client.snapshot.get(Event.VIEW_KEY, {})

func pub(client: Session) -> Dictionary:
	return client.snapshot.get(Venue.PUBLIC_KEY, {})

func raw() -> Dictionary:
	return (host.world.state.get(Event.KEY, {}) as Dictionary).duplicate(true)

func member(node_name: String, token: String) -> Session:
	var client := make_session(node_name, token)
	members[client] = token
	responses[client] = {}
	client.action_completed.connect(func(sequence: int, action: String, result: Dictionary):
		if action == Event.ACTION:
			responses[client][sequence] = result)
	return client

func site_cell(site: String) -> Vector2i:
	return Venue.cell_for(host.world.state, site)

func stand_at(client: Session, cell: Vector2i) -> void:
	var person: Dictionary = host.world.state.players[members[client]]
	person.x = float(cell.x) + 0.5
	person.y = float(cell.y) + 0.5

## Moves the player beside `stand` (host-authoritative) and sends `extra` targeting `site`'s cell.
func act(client: Session, extra: String, site: String, stand: String = "") -> bool:
	await create_timer(0.14).timeout
	stand_at(client, site_cell(stand if not stand.is_empty() else site))
	var sequence := client.perform(Event.ACTION, site_cell(site), extra)
	if not await wait_for(func(): return responses[client].has(sequence)):
		return false
	return responses[client][sequence].get("ok", false) == true

func join_client(client: Session, port: int) -> bool:
	return client.join("ws://127.0.0.1:%d" % port, port, "守夜人", ROOM) == OK

func finish(code: int) -> void:
	print("WANGAN_LIGHTHOUSE_SESSION checks=%d failures=%d" % [checks, code])
	super.finish(code)

func run() -> void:
	var file := World.new()
	file.save_path = path
	file.state.picnic = true
	file.state.time = OPEN_TIME
	for token: String in [ALPHA, BETA]:
		file.add_player(token, "守夜人")
	var dock := Venue.cell_for(file.state, "dock")
	if not check(dock != Venue.NONE, "Dock has a legitimate venue cell"): return
	for token: String in [ALPHA, BETA]:
		file.state.players[token].x = float(dock.x) + 0.5
		file.state.players[token].y = float(dock.y) + 0.5
	if not check(file.save(), "Save the isolated lighthouse fixture"): return
	var server := TCPServer.new()
	if not check(server.listen(0, "127.0.0.1") == OK, "Allocate a loopback port"): return
	var port := server.get_local_port()
	server.stop()
	host = make_session("Lighthouse host", "lighthouse-net-host")
	if not check(host.host(port, "燈塔守夜", path, ROOM, "127.0.0.1", true, "websocket") == OK, "Start the dedicated room"): return
	host.world.state.picnic = true
	host.world.state.time = OPEN_TIME
	var a := member("Lighthouse alpha", ALPHA)
	var b := member("Lighthouse beta", BETA)
	if not check(join_client(a, port) and join_client(b, port), "Both WebSocket clients connect"): return
	if not check(await wait_for(func(): return own(a).get("phase") == "open" and own(b).get("phase") == "open"), "Both clients receive the open view"): return
	for site: String in ["lamp0", "lamp1", "lamp2", "dock"]:
		if not check(site_cell(site) != Venue.NONE and Venue.cell_for(a.snapshot, site) == site_cell(site), "Venue cell %s is legitimate and agrees with the client snapshot" % site): return
	if not check(pub(a).get("light") == true and pub(a).get("checked") == [false, false, false] and pub(a).get("launched") == false, "The venue is open and all three lamps are unlit before anyone inspects"): return
	var untouched := raw()
	# Rejections: offsite, wrong cell, bad point, too early. None may change the record.
	if not check(not await act(a, "inspect:0", "lamp0", "dock"), "Inspecting a lamp from the dock is rejected"): return
	if not check(not await act(a, "inspect:0", "lamp1", "lamp0"), "Targeting the wrong cell for the lamp is rejected"): return
	if not check(not await act(a, "inspect:3", "lamp0"), "An out-of-range lamp number is rejected"): return
	if not check(not await act(a, "inspect:00", "lamp0"), "A malformed lamp number is rejected"): return
	if not check(not await act(a, "launch", "dock"), "Launching before all three checks is rejected"): return
	if not check(not await act(a, "remember", "dock"), "Remembering before any launch is rejected"): return
	if not check(not await act(a, "launch", "lamp0", "dock"), "Launching away from the dock is rejected"): return
	if not check(raw() == untouched, "Rejected requests leave the record untouched"): return
	if not check(pub(a).get("checked") == [false, false, false] and pub(b).get("launched") == false, "Rejected requests change nothing public"): return
	# Work split: Alpha checks 0 and 2, Beta checks 1.
	if not check(await act(a, "inspect:0", "lamp0"), "Alpha inspects lamp 0"): return
	if not check(await act(b, "inspect:1", "lamp1"), "Beta inspects lamp 1"): return
	if not check(await act(a, "inspect:2", "lamp2"), "Alpha inspects lamp 2"): return
	if not check(await wait_for(func(): return pub(a).get("checked") == [true, true, true] and pub(b).get("checked") == [true, true, true]), "Both clients see all three lamps lit"): return
	var contributors: Dictionary = raw().get("contributors", {})
	if not check(contributors.size() == 2 and contributors.has(ALPHA) and contributors.has(BETA), "Both players are recorded as contributors"): return
	if not check(not await act(b, "remember", "dock"), "Remembering before launching is rejected after all checks"): return
	if not check(await act(b, "launch", "dock"), "Beta launches from the dock"): return
	if not check(not await act(a, "launch", "dock"), "A second launch is rejected"): return
	if not check(await wait_for(func(): return pub(a).get("launched") == true and pub(b).get("launched") == true), "Both clients see the launch"): return
	if not check(pub(a).get("launch_start") == pub(b).get("launch_start"), "Both clients share the same launch time"): return
	var before_arrival := raw()
	if not check(not await act(a, "remember", "dock") and not await act(b, "remember", "dock"), "Remember while the boat is at sea is rejected"): return
	if not check(raw() == before_arrival and (raw().get("cards", {}) as Dictionary).is_empty(), "Early remember writes no card and changes no checks"): return
	# Public return progress.
	var launch_time := float(before_arrival.launch)
	host.world.state.time = launch_time + float(Event.BOAT_MINUTES) / 2.0
	if not check(await wait_for(func():
		var pa := float(pub(a).get("boat_progress", 0.0))
		var pb := float(pub(b).get("boat_progress", 0.0))
		return pa > 0.2 and pa < 0.9 and absf(pa - pb) < 0.05), "Both clients see the same mid-way public boat progress"): return
	if not check(pub(a).get("boat_arrived") == false and pub(b).get("boat_arrived") == false, "The boat has not arrived at half time"): return
	host.world.state.time = launch_time + float(Event.BOAT_MINUTES) + 1.0
	if not check(await wait_for(func(): return pub(a).get("boat_arrived") == true and pub(b).get("boat_arrived") == true), "Both clients see the boat arrive"): return
	if not check(float(pub(a).get("boat_progress")) == 1.0 and float(pub(b).get("boat_progress")) == 1.0, "Both clients show full progress"): return
	if not check(await wait_for(func(): return own(a).get("can_remember") == true and own(b).get("can_remember") == true), "Both contributors may now remember"): return
	# Each contributor writes their own card, then duplicates are rejected.
	if not check(await act(a, "remember", "dock"), "Alpha writes an annual card"): return
	if not check(own(b).get("remembered") == false, "Beta has not been given Alpha's card"): return
	if not check(await act(b, "remember", "dock"), "Beta writes their own annual card"): return
	if not check(not await act(a, "remember", "dock") and not await act(b, "remember", "dock"), "Duplicate cards are rejected for both"): return
	if not check(await wait_for(func(): return own(a).get("remembered") == true and own(b).get("remembered") == true), "Both clients see their own card recorded"): return
	var cards: Dictionary = raw().get("cards", {})
	if not check(cards.size() == 2 and cards.get(ALPHA) == [0] and cards.get(BETA) == [0], "Exactly one card per contributor in the raw record"): return
	if not check((own(a).get("cards", []) as Array).size() == 1 and (own(b).get("cards", []) as Array).size() == 1, "Each client's own view lists one card"): return
	# Packets: no raw record, no tokens, no identities in the public view.
	var public_keys: Array = ["phase", "year", "minute", "light", "checked", "launched", "launch_start", "boat_progress", "boat_arrived"]
	for client: Session in [a, b]:
		var text := JSON.stringify(client.snapshot)
		if not check(not client.snapshot.has(Event.KEY), "Snapshot has no raw lighthouse record"): return
		if not check(not text.contains(ALPHA) and not text.contains(BETA), "Snapshot has no raw player tokens"): return
		var keys := pub(client).keys()
		if not check(keys.size() == public_keys.size() and keys.all(func(k): return public_keys.has(k)), "Public view only has the shared progress fields"): return
		for actor: Variant in client.snapshot.get("players", {}).values():
			if client.snapshot.players.get(client.own_id) == actor:
				continue
			var packet := JSON.stringify(actor)
			if not check(not (actor as Dictionary).has(Event.VIEW_KEY) and not packet.contains("remembered") and not packet.contains("\"cards\""), "Other-actor packets carry no lighthouse state"): return
	if not check(pub(a) == pub(b) or absf(float(pub(a).minute) - float(pub(b).minute)) <= 1.0, "Both clients receive the same public view"): return
	# Persistence and rejoin.
	if not check(host.world.save(), "Save the finished room"): return
	var restored := World.new()
	if not check(restored.load_world(path) and Event.valid(restored.state.get(Event.KEY, {})), "Reload a valid lighthouse record"): return
	var saved_cards: Dictionary = restored.state[Event.KEY].cards
	var cards_a: Array = saved_cards.get(ALPHA, [])
	var cards_b: Array = saved_cards.get(BETA, [])
	if not check(cards_a.size() == 1 and cards_b.size() == 1 and int(cards_a[0]) == 0 and int(cards_b[0]) == 0, "Reload keeps both cards"): return
	if not check(restored.state[Event.KEY].checks == [true, true, true] and is_equal_approx(float(restored.state[Event.KEY].launch), launch_time), "Reload keeps checks and launch"): return
	a.shutdown()
	if not check(await wait_for(func(): return host.peers.size() == 1), "Host sees Alpha leave"): return
	var again := member("Lighthouse alpha again", ALPHA)
	if not check(join_client(again, port), "Alpha rejoins with the same profile"): return
	if not check(await wait_for(func(): return own(again).get("remembered") == true and pub(again).get("boat_arrived") == true), "Rejoined client sees its card and the arrived boat"): return
	if not check((own(again).get("cards", []) as Array).size() == 1, "Rejoined client still lists its card"): return
	if not check(not await act(again, "remember", "dock"), "Rejoined client cannot write a second card"): return
	if not check(raw().get("cards", {}) == cards, "Cards unchanged after rejoin"): return
	finish(0)
