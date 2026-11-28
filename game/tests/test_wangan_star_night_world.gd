extends "res://tests/network_egg_basket.gd"

const Event := World.WANGAN_STAR_NIGHT
const Venue := World.WANGAN_STAR_NIGHT_VENUE
const A := "star-night-first"
const B := "star-night-second"

func finish(code: int) -> void:
	print("WANGAN_STAR_NIGHT_WORLD checks=%d failures=%d" % [checks, code])
	super.finish(code)

func open_time(rain: bool) -> float:
	for year in 24:
		var day: int = Event.OPEN_FIRST + Event.YEAR_DAYS * year
		var time: float = day * World.WEATHER.DAY_SECONDS + Event.SHOW_MINUTE + 12.0
		if Venue.raining({"time": time}) == rain:
			return time
	return -1.0

func stand(world: World, id: String, cell: Vector2i) -> void:
	world.state.players[id].x = cell.x + 0.5
	world.state.players[id].y = cell.y + 0.5

func star(scene: Session, cell: Vector2i, index: int, year: int) -> bool:
	return await action(scene, Event.ACTION, cell, "mark:%d:%d" % [index, Event.answer(index, year)])

func page(scene: Session) -> Dictionary:
	return scene.snapshot.get(Event.VIEW_KEY, {})

func run() -> void:
	var world := World.new()
	world.save_path = path
	world.state.picnic = true
	world.state.time = open_time(false)
	if not check(world.state.time > 0 and open_time(true) > 0, "Calendar can have a clear and rainy event year"):return
	var outlook := Venue.cell_for(world.state)
	for id in [A, B]:
		world.add_player(id, "觀星人")
		stand(world, id, outlook)
	if not check(outlook != Venue.NONE and world.can_stand(Vector2(outlook) + Vector2(0.5, 0.5)) and world.save(), "Save a reachable event fixture"):return
	var server := TCPServer.new()
	if not check(server.listen(0, "127.0.0.1") == OK, "Allocate a loopback port"):return
	var port := server.get_local_port()
	server.stop()
	var host := make_session("StarsHost", "stars-host")
	if not check(host.host(port, "星圖夜", path, ROOM, "127.0.0.1", true, "websocket") == OK, "Start the star night server"):return
	var a := make_session("StarsFirst", A)
	var b := make_session("StarsSecond", B)
	var url := "ws://127.0.0.1:%d" % port
	if not check(a.join(url, port, "觀星人甲", ROOM) == OK and b.join(url, port, "觀星人乙", ROOM) == OK, "Join both clients"):return
	if not check(await wait_for(func():return page(a).get("watching", false) and page(b).get("watching", false)), "Both can watch before marking anything"):return
	var year := int(page(a).year)
	var first: String = "mark:0:%d" % Event.answer(0, year)
	if not check(not await action(a, Event.ACTION, outlook + Vector2i.UP, first), "Wrong location rejected"):return
	if not check(not await action(a, Event.ACTION, outlook, "claim"), "Cannot claim before the chart is solved"):return
	if not check(await star(b, outlook, 2, year), "Friend marks the third star first"):return
	if not check(await star(a, outlook, 0, year), "First player marks another star"):return
	if not check(await star(a, outlook, 1, year), "Finish the shared chart"):return
	if not check(await wait_for(func(): return page(a).get("can_claim", false) and page(b).get("can_claim", false)), "Both contributors see the same complete chart"):return
	if not check(a.snapshot.get(Event.PUBLIC_KEY, {}).get("marks") == [true, true, true] and not a.snapshot.has(Event.KEY) and not JSON.stringify(a.snapshot.get(Event.PUBLIC_KEY, {})).contains(B), "Public marks synchronize and raw contributor data is absent"):return
	if not check(await action(a, Event.ACTION, outlook, "claim"), "First player gets a chart"):return
	if not check(await action(b, Event.ACTION, outlook, "claim"), "Friend independently gets a chart"):return
	if not check(not await action(a, Event.ACTION, outlook, "claim"), "Duplicate claim rejected"):return
	if not check(int(host.world.state.players[A].inventory.get(Event.REWARD, 0)) == 1 and int(host.world.state.players[B].inventory.get(Event.REWARD, 0)) == 1, "One keepsake each"):return
	if not check(host.world.save(), "Persist chart and inventory"):return
	var restored := World.new()
	if not check(restored.load_world(path) and Event.view(restored.state[Event.KEY], A, restored.state.time, false).claimed, "Reload the validated chart record"):return
	if not check(check_furniture(restored), "Placing and lifting the star chart returns exactly one keepsake"):return
	host.world.state.time = open_time(true)
	var shelter := Venue.cell_for(host.world.state)
	stand(host.world, A, shelter)
	stand(host.world, B, shelter)
	if not check(shelter != outlook and await wait_for(func():return page(a).get("indoor", false) and page(b).get("indoor", false)), "Rain moves play to the shelter"):return
	if not check(await star(a, shelter, 1, int(page(a).year)), "Mark a paper chart in the rain"):return
	if not check(await wait_for(func():return page(a).get("marks") == [false, true, false]), "Paper chart updates for its owner"):return
	if not check(page(b).get("marks") == [false, false, false] and b.snapshot.get(Event.PUBLIC_KEY, {}).get("marks") == [false, false, false], "Other player and public chart stay untouched by paper progress"):return
	finish(0)

func check_furniture(world: World) -> bool:
	var bag: Dictionary = world.state.players[A].inventory
	for index in 40:
		var cell := Vector2i(50 + index % 4, 22 + floori(float(index) / 4.0))
		if world.blocked(cell) or world.state.objects.has(World.key(cell)) or world.state.objects.has(World.key(cell + Vector2i.RIGHT)):
			continue
		stand(world, A, cell + Vector2i.RIGHT)
		var built := world.act(A, "star-build-%d" % index, "build", cell, Event.REWARD)
		if not built.get("ok", false):
			continue
		if world.state.objects.get(World.key(cell), {}).get("type") != Event.REWARD or int(bag.get(Event.REWARD, 0)) != 0:
			return false
		var lifted := world.act(A, "star-remove", "remove", cell, "")
		return lifted.get("ok", false) and int(bag.get(Event.REWARD, 0)) == 1
	return false
