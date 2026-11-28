extends "res://tests/network_egg_basket.gd"
## Isolated dedicated room and two loopback WebSocket clients. Clock and initial bags are seeded.
const Show = preload("res://scripts/wangan_harvest_show.gd")
const FIRST := "harvest-net-first"
const SECOND := "harvest-net-second"
const MORNING := Show.OPEN_FIRST * 1440.0 + 600.0
var completions: Dictionary = {}

func own(client: Session) -> Dictionary:
	return client.snapshot.get(Show.VIEW_KEY, {})

func pub_exhibit(client: Session) -> Dictionary:
	return client.snapshot.get(Show.EXHIBIT_KEY, {})

func connect_client(address: String, port: int, node_name: String, token: String, nickname: String = "農友") -> Session:
	var client := make_session(node_name, token)
	completions[client] = {}
	client.action_completed.connect(func(sequence: int, action: String, result: Dictionary):
		if action == Show.ACTION:
			completions[client][sequence] = result
	)
	if client.join(address, port, nickname, ROOM) != OK:
		return null
	return client

func arrange(client: Session, items: String, cell := Show.CELL) -> Dictionary:
	await create_timer(0.13).timeout
	var sequence := client.perform(Show.ACTION, cell, "arrange:" + items)
	if not await wait_for(func(): return completions[client].has(sequence), 3.0):
		return {}
	return completions[client][sequence]

func run() -> void:
	var room := World.new()
	room.save_path = path
	room.state.picnic = true
	room.state.time = MORNING
	var player_names := {FIRST: "農友甲", SECOND: "農友乙"}
	for token: String in [FIRST, SECOND]:
		room.add_player(token, player_names[token])
		room.state.players[token].x = Show.CELL.x + 0.5
		room.state.players[token].y = Show.CELL.y + 1.5
		room.state.players[token].inventory.radish = 3
	room.state.players[FIRST].inventory.wheat = 2
	room.state.players[SECOND].inventory.carrot = 1
	if not check(room.save(), "Save isolated two-player fixture"): return
	var listener := TCPServer.new()
	if not check(listener.listen(0, "127.0.0.1") == OK, "Allocate loopback port"): return
	var port := listener.get_local_port()
	listener.stop()
	var host := make_session("HarvestHost", "harvest-net-host")
	if not check(host.host(port, "收成測試", path, ROOM, "127.0.0.1", true, "websocket") == OK, "Start dedicated room"): return
	var address := "ws://127.0.0.1:%d" % port
	var first := connect_client(address, port, "First", FIRST, "農友甲")
	var second := connect_client(address, port, "Second", SECOND, "農友乙")
	if not check(first != null and second != null, "Both clients join"): return
	if not check(await wait_for(func(): return own(first).get("phase") == "open" and own(second).get("phase") == "open"), "Both receive open state"): return
	if not check(pub_exhibit(first).get("entries", [null]).is_empty(), "No submitted goods before players arrange them"): return
	if not check(pub_exhibit(first).get("authors", [null]).is_empty(), "No authors before anyone arranges"): return
	var resident_key := World.WANGAN_HARVEST_RESIDENTS_KEY
	if not check(first.snapshot.get(resident_key, []).size() == 2 and first.snapshot.get(resident_key) == second.snapshot.get(resident_key), "Two same-room players see the same resident exhibits before submitting"): return
	for token: String in [FIRST, SECOND]:
		host.world.state.players[token].x = Show.CELL.x + 0.5
		host.world.state.players[token].y = Show.CELL.y + 1.5
	var first_bag: Dictionary = host.world.state.players[FIRST].inventory.duplicate(true)
	var second_bag: Dictionary = host.world.state.players[SECOND].inventory.duplicate(true)
	if not check((await arrange(first, "radish,wheat", Show.CELL + Vector2i.RIGHT)).get("ok") == false, "Wrong tile rejected"): return
	if not check((await arrange(second, "radish,wheat")).get("ok") == false, "Cannot show a crop in the other player's bag"): return
	if not check((await arrange(first, "radish,wheat")).get("ok") == true, "First player's assortment succeeds"): return
	if not check(await wait_for(func(): return own(first).get("arranged") == true), "First result reaches its client"): return
	if not check(own(second).get("arranged") == false and own(second).get("items", []).is_empty(), "Second client never sees the first entry"): return
	if not check(own(second).get("log", []).is_empty(), "First player's album never reaches the other client"): return
	# After first submits: exhibit carries one official entry visible to both clients.
	if not check(await wait_for(func(): return pub_exhibit(first).get("phase") == "open" and (pub_exhibit(first).get("entries", []) as Array).size() == 1), "Exhibit shows first entry after first submits"): return
	if not check((pub_exhibit(second).get("entries", []) as Array).size() == 1, "Second client receives same exhibit"): return
	if not check((pub_exhibit(first).get("entries", [[]])[0] as Array) == ["radish", "wheat"], "Exhibit entry matches submitted items"): return
	if not check((pub_exhibit(first).get("authors", []) as Array).size() == 1 and pub_exhibit(first).get("authors", [])[0] == "農友甲", "Single author matches first player's nickname"): return
	if not check(pub_exhibit(first).get("authors", []) == pub_exhibit(second).get("authors", []), "Both clients see the same authors after first submits"): return
	if not check((await arrange(first, "radish,wheat")).get("ok") == false, "Duplicate submission rejected"): return
	if not check((await arrange(second, "radish,carrot")).get("ok") == true, "Second player can enter independently"): return
	if not check(await wait_for(func(): return int(own(first).get("score", 0)) == 2 and int(own(second).get("score", 0)) == 1), "Clients receive their different results"): return
	# Both submitted: exhibit must carry two entries, same on both clients, no tokens.
	if not check(await wait_for(func(): return (pub_exhibit(first).get("entries", []) as Array).size() == 2), "Exhibit grows to two entries"): return
	if not check((pub_exhibit(second).get("entries", []) as Array).size() == 2, "Second client exhibit also shows two entries"): return
	if not check(pub_exhibit(first) == pub_exhibit(second), "Both clients receive identical ordered assortments"): return
	if not check((pub_exhibit(first).get("authors", []) as Array).size() == 2, "Authors array grows to two entries"): return
	var entries: Array = pub_exhibit(first).entries
	var authors: Array = pub_exhibit(first).authors
	var first_index := entries.find(["radish", "wheat"])
	var second_index := entries.find(["radish", "carrot"])
	if not check(first_index >= 0 and second_index >= 0 and authors[first_index] == "農友甲" and authors[second_index] == "農友乙", "Names stay paired with the corresponding goods after sorting"): return
	for client: Session in [first, second]:
		var snapshot_text := JSON.stringify(client.snapshot)
		if not check(not client.snapshot.has(Show.KEY) and not snapshot_text.contains(FIRST) and not snapshot_text.contains(SECOND), "Public snapshots contain no raw festival record or user token"): return
		var exhibit_keys := pub_exhibit(client).keys()
		var allowed_exhibit_keys: Array = ["phase", "entries", "authors"]
		if not check(exhibit_keys.size() == 3 and exhibit_keys.all(func(k): return allowed_exhibit_keys.has(k)), "Public exhibit exposes only phase, entries, and authors"): return
	if not check(host.world.state.players[FIRST].inventory == first_bag and host.world.state.players[SECOND].inventory == second_bag, "No inventory is consumed or granted"): return
	if not check(host.world.save(), "Save submitted entries"): return
	var restored := World.new()
	if not check(restored.load_world(path), "Reload submitted entries"): return
	var record: Dictionary = restored.state.get(Show.KEY, {})
	if not check(Show.valid(record) and record.players.get(FIRST, {}).get("items") == ["radish", "wheat"] and record.players.get(SECOND, {}).get("items") == ["radish", "carrot"], "Both entries survive reload"): return
	if not check(restored.wangan_harvest_show_view(FIRST).log == [{"year":1,"score":2,"items":["radish","wheat"],"official":true}], "Player album persists across save and reload"): return
	if not check(restored.wangan_harvest_show_exhibit() == pub_exhibit(first), "Reload reconstructs the public exhibit from existing saves"): return
	var host_key := World.WANGAN_HARVEST_HOST_POINT
	host.world.state.time = Show.OPEN_FIRST * 1440.0 + Show.CEREMONY_MINUTE + 12.0
	if not check(await wait_for(func(): return first.snapshot.has(host_key) and second.snapshot.has(host_key)), "Both clients receive the dusk patrol"): return
	if not check(first.snapshot[host_key] == second.snapshot[host_key] and not first.snapshot[host_key].has("name"), "Same public host pose arrives without player identities"): return
	host.world.state.time = MORNING + Show.DAY_MINUTES
	if not check(await wait_for(func(): return pub_exhibit(first).get("phase") == "replay" and pub_exhibit(second).get("phase") == "replay"), "Both clients enter replay day"): return
	if not check(pub_exhibit(first).get("entries", [null]).is_empty() and pub_exhibit(second).get("entries", [null]).is_empty(), "Public table clears during replay"): return
	if not check(pub_exhibit(first).get("authors", [null]).is_empty() and pub_exhibit(second).get("authors", [null]).is_empty(), "Authors cleared during replay"): return
	if not check(not first.snapshot.has(host_key) and not second.snapshot.has(host_key), "The host vanishes from both clients on replay day"): return
	if not check(not first.snapshot.has(resident_key) and not second.snapshot.has(resident_key), "Replay day clears both resident tables from both clients"): return
	host.world.state.time = MORNING + float(Show.YEAR_DAYS) * Show.DAY_MINUTES
	if not check(await wait_for(func():
		var rows: Array = first.snapshot.get(resident_key, [])
		return rows.size() == 2 and rows.all(func(row): return row.has("guest")) and rows == second.snapshot.get(resident_key, [])), "Second-year visitors reach the same positions for both clients"): return
	host.world.state.players[FIRST].region = "lanyang"
	host.world.state.players[FIRST].x = 20.5
	host.world.state.players[FIRST].y = 20.5
	if not check(await wait_for(func(): return first.snapshot.get("region_id") == "lanyang"), "First client moves to another region"): return
	if not check(not first.snapshot.has(Show.EXHIBIT_KEY) and own(first).get("log", []) == restored.wangan_harvest_show_view(FIRST).log, "Private album travels to Yilan while the public table remains in Wangan"): return
	if not check(not first.snapshot.has(resident_key), "Wangan's visiting actors stay out of another region's snapshot"): return
	if not check(own(second).get("log", [])[0].items == ["radish","carrot"], "Second client retains only its own history"): return
	var guest_away_key := World.WANGAN_HARVEST_AWAY_KEY
	host.world.state.players[FIRST].region = "maokong"
	host.world.state.players[FIRST].x = 30.5
	host.world.state.players[FIRST].y = 30.5
	host.world.state.players[SECOND].region = "tianwei"
	host.world.state.players[SECOND].x = 40.5
	host.world.state.players[SECOND].y = 40.5
	if not check(await wait_for(func(): return first.snapshot.get("region_id") == "maokong" and second.snapshot.get("region_id") == "tianwei"), "Both clients arrive at their cross-region destinations during year2 10:00 guest presence"): return
	if not check(first.snapshot.get(guest_away_key) == true and second.snapshot.get(guest_away_key) == true, "Cross-region clients each see harvest_guest_away true at 10:00 with active year2 guests"): return
	if not check(not first.snapshot.has(resident_key) and not second.snapshot.has(resident_key), "Wangan resident actor array absent from both cross-region snapshots at 10:00"): return
	var second_year := (float(Show.OPEN_FIRST) + Show.YEAR_DAYS) * Show.DAY_MINUTES
	host.world.state.time = second_year + 510.0
	if not check(await wait_for(func(): return first.snapshot.get(guest_away_key, false) and not second.snapshot.has(guest_away_key)), "Only the first nursery loses its host at 08:30"): return
	host.world.state.time = second_year + 525.0
	if not check(await wait_for(func(): return first.snapshot.has(guest_away_key) and second.snapshot.has(guest_away_key)), "Second nursery changes to its notice at 08:45"): return
	host.world.state.time = MORNING + float(Show.YEAR_DAYS) * Show.DAY_MINUTES + 600.0
	if not check(await wait_for(func(): return not first.snapshot.has(guest_away_key) and not second.snapshot.has(guest_away_key)), "harvest_guest_away key absent from both cross-region clients at 20:00"): return
	finish(0)

func finish(code: int) -> void:
	print("WANGAN_HARVEST_SHOW_SESSION checks=%d failures=%d" % [checks, code])
	super.finish(code)
