extends "res://tests/test_xinshe_market_scene.gd"

const Fair := World.XINSHE_FAIR
const Venue := World.XINSHE_FAIR_VENUE
const Music := preload("res://scripts/scene_music.gd")

func stalls() -> bool:
	var replay := size_tag == "1280x800"
	world.state.time = (World.WEATHER.DAYS_PER_SEASON * 4 + Fair.REPLAY_FIRST if replay else Fair.OPEN_FIRST) * World.WEATHER.DAY_SECONDS + 600.0
	refresh()
	await settle()
	var initial: Dictionary = app.session.snapshot[Fair.VIEW_KEY]
	if not dd_ok(initial.phase == ("replay" if replay else "open") and initial.choices.is_empty(), "New basket starts during the expected window"):return false
	var track := Music.local_track(app.session.snapshot, Market.REGION, world.state.players[player_id])
	if not dd_ok((track == Fair.KEY) != replay and ResourceLoader.exists("res://assets/music/%s.ogg" % Fair.KEY), "The fair uses its score during the main event"):return false
	if not await walk_to(Venue.BASKET):return false
	await key(KEY_E)
	var submit := app.modal.find_child("XinsheSubmit", true, false) as Button
	if not dd_ok(submit != null and submit.disabled, "Empty basket cannot be submitted"):return false
	await dd_close()
	for site: String in Market.ORDER:
		if not await walk_to(Market.SITES[site]):return false
		await key(KEY_E)
		var art := app.modal.find_child("XinsheFruitBasket" if site == "fruit" else "XinshePicture", true, false) as TextureRect
		if not dd_ok(art != null and art.texture != null, "Booth has original illustrated art at " + site):return false
		if not await dd_tap("XinshePick0"):return false
		if site == "fruit" and not await dd_tap("XinshePick1"):return false
		var picked: Dictionary = app.session.snapshot[Fair.VIEW_KEY].choices
		if not dd_ok(picked.has(site), "Clicking a sample updates the basket at " + site):return false
		await dd_page_fit(site)
		await capture("02-pick-" + site)
		await dd_close()
	if not await walk_to(Venue.BASKET):return false
	await key(KEY_E)
	await dd_page_fit("basket")
	await capture("03-basket")
	if not await dd_tap("XinsheSubmit"):return false
	var result: Dictionary = app.session.snapshot[Fair.VIEW_KEY]
	if not dd_ok(result.submitted and result.history.size() == (2 if replay else 1) and not str(result.feedback).is_empty(), "Submit grants one annual illustrated memory"):return false
	await dd_page_fit("memory")
	await capture("03-memory")
	await dd_close()
	if replay:
		world.state.time = (World.WEATHER.DAYS_PER_SEASON * 4 + Fair.REPLAY_LAST + 1) * World.WEATHER.DAY_SECONDS + 600.0
		refresh()
		if not await walk_to(Market.SITES.fruit):return false
		await key(KEY_E)
		if not await dd_tap("XinsheMemoryBook"):return false
		var binder := app.modal.find_child("XinsheHistory", true, false) as Control
		if not dd_ok(binder != null and binder.get_child_count() == 2 and binder.visible, "Ordinary stall can reopen both annual cards after the fair"):return false
		await capture("04-archive")
		await dd_close()
	return true

func finish() -> void:
	if not finished:print("XINSHE_FLOWER_MARKET_SCENE checks=%d failures=%d" % [checks, failures])
	super.finish()
