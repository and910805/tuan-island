extends "res://tests/network_egg_basket.gd"
## Same-machine WebSocket round trip from the Nanliao bus stop.

const ORIGIN := "nanliao"
const DESTINATION := "sanyi"
const VISITOR := "sanyi-route-visitor"
const FRIEND_AT_PORT := "sanyi-route-friend"
const HALF := Vector2(0.5, 0.5)

func connect_visitor(label: String, token: String, port: int) -> Session:
	var client := make_session(label, token)
	if not check(client.join("ws://127.0.0.1:%d" % port, port, label, ROOM) == OK, "Connect over loopback WebSocket"):
		return null
	if not check(await wait_for(func(): return not client.own_id.is_empty() and client.snapshot.has("region_id")), "Receive the initial region"):
		return null
	return client

func ride(client: Session, stop: Vector2i, destination: String) -> Dictionary:
	await create_timer(0.14).timeout
	var offset: int = notices[client].size()
	client.perform("transit", stop, destination)
	if not await wait_for(func(): return notices[client].size() > offset):
		return {}
	return notices[client][offset]

func finish(code: int) -> void:
	for index in range(sessions.size() - 1, -1, -1):
		if not sessions[index].shutting_down:
			sessions[index].shutdown()
	for suffix: String in ["", ".bak", ".tmp", ".bak.staged", ".writer-lock"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	print("SANYI_WORKSHOP_SESSION checks=%d exit=%d" % [checks, code])
	quit(code)

func run() -> void:
	path = "user://sanyi-route-test-%d.json" % OS.get_process_id()
	var route = World.TRANSIT
	var bus: Vector2i = route.points(ORIGIN).bus.cell
	var return_stop: Vector2i = route.STATIONS[DESTINATION].cell
	var fixture := World.new()
	fixture.save_path = path
	fixture.state.picnic = true
	fixture.state.board = true
	fixture.state.chapter_one.shipped = true
	fixture.state.chapter_one.watered = true
	var initial_position := Vector2(bus) + HALF
	for token: String in [VISITOR, FRIEND_AT_PORT]:
		fixture.add_player(token, "木雕街訪客")
		var person: Dictionary = fixture.state.players[token]
		person.region = ORIGIN
		person.travel_book.visited[ORIGIN] = true
		person.x = initial_position.x
		person.y = initial_position.y
	if not check(route.tea_unlocked(fixture.state) and fixture.save(), "Save an isolated island with the bus unlock"):
		return

	var listener := TCPServer.new()
	if not check(listener.listen(0, "127.0.0.1") == OK, "Allocate a loopback port"):
		return
	var port := listener.get_local_port()
	listener.stop()
	var host := make_session("Host", "sanyi-route-host")
	if not check(host.host(port, "三義測試", path, ROOM, "127.0.0.1", true, "websocket") == OK, "Host a WebSocket room"):
		return
	var visitor := await connect_visitor("Visitor", VISITOR, port)
	if visitor == null:
		return
	var friend := await connect_visitor("Friend", FRIEND_AT_PORT, port)
	if friend == null:
		return
	if not check(visitor.snapshot.region_id == ORIGIN and friend.snapshot.region_id == ORIGIN, "Both clients begin at Nanliao"):
		return
	if not check((await ride(visitor, bus + Vector2i.DOWN, DESTINATION)).get("ok") == false, "The host rejects boarding away from the bus point"):
		return
	if not check((await ride(visitor, bus, DESTINATION)).get("ok") == true, "Take the actual bus to Sanyi"):
		return
	if not check(await wait_for(func(): return visitor.snapshot.region_id == DESTINATION and visitor.snapshot.get("players", {}).size() == 1), "The destination snapshot contains only the traveler"):
		return
	if not check(friend.snapshot.region_id == ORIGIN and host.world.player_region(FRIEND_AT_PORT) == ORIGIN, "The waiting friend remains in Nanliao"):
		return
	var saved := World.new()
	if not check(host.world.save() and saved.load_world(path) and saved.player_region(VISITOR) == DESTINATION, "The save retains the traveler in Sanyi"):
		return
	if not check(saved.state.players[VISITOR].travel_book.visited.has(DESTINATION), "Sanyi stays in the travel journal"):
		return
	var peer_count := host.peers.size()
	visitor.shutdown()
	if not check(await wait_for(func(): return host.peers.size() < peer_count), "Host registers the visitor's disconnect"):
		return
	visitor = await connect_visitor("VisitorBack", VISITOR, port)
	if visitor == null:
		return
	if not check(visitor.snapshot.region_id == DESTINATION, "The same profile reconnects in Sanyi"):
		return
	if not check((await ride(visitor, return_stop, ORIGIN)).get("ok") == true, "The return bus leaves from the Sanyi station"):
		return
	if not check(await wait_for(func(): return visitor.snapshot.region_id == ORIGIN and visitor.snapshot.get("players", {}).size() == 2), "The friends see each other again in Nanliao"):
		return
	finish(0)
