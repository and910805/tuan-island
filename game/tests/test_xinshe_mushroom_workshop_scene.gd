extends "res://tests/test_xinshe_flower_market_scene.gd"

const Workshop := World.XINSHE_MUSHROOM_WORKSHOP

func workshop_view() -> Dictionary:
	return app.session.snapshot[Workshop.VIEW_KEY]

func enter_station(site: String) -> bool:
	if not await walk_to(Workshop.SITES[site]):return false
	await key(KEY_E)
	if site == "shed" and not await dd_tap("XinsheWorkshopDoor"):return false
	if not dd_ok(is_instance_valid(app.modal) and app.modal.find_child("XinsheWorkshopStatus", true, false) != null, "E enters the real workshop at " + site):return false
	await dd_page_fit("workshop " + site)
	return true

func stalls() -> bool:
	if not await super.stalls():return false
	var first_visit := size_tag == "1024x640"
	if not await enter_station("shed"):return false
	if first_visit:
		if not await dd_tap("XinsheWorkshopAccept"):return false
		if not dd_ok(workshop_view().accepted and not workshop_view().learned, "Accept the grower's work after the festival basket"):return false
	await capture("05-grower")
	await dd_close()
	if not await enter_station("bed"):return false
	if not await dd_tap("XinsheWorkshopHarvest"):return false
	if not dd_ok(int(workshop_view().fresh_count) == 2 and not workshop_view().can_harvest, "Harvest two mushrooms, once each day"):return false
	await capture("06-harvest")
	await dd_close()
	if not await enter_station("rack"):return false
	if not await dd_tap("XinsheWorkshopStart"):return false
	if not dd_ok(int(workshop_view().fresh_count) == 0 and not workshop_view().can_collect and int(workshop_view().minutes_remaining) > 0, "Drying takes the fresh mushrooms and takes time"):return false
	await capture("07-drying")
	var saved := World.new()
	if not dd_ok(world.save() and saved.load_world(path) and saved.state.players[player_id][Workshop.KEY].brewing, "In-progress batch survives a save and reopen"):return false
	world.state.time += 45.0
	refresh()
	await settle()
	if not await dd_tap("XinsheWorkshopCollect"):return false
	if not dd_ok(int(workshop_view().dried_count) == (1 if first_visit else 2) and not workshop_view().can_collect, "Collect one dried mushroom from the completed batch"):return false
	await dd_close()
	if not await enter_station("shed"):return false
	if first_visit:
		if not await dd_tap("XinsheWorkshopLearn"):return false
	if not dd_ok(workshop_view().learned and app.session.snapshot.get("own_xinshe_recipe", false), "Keep the recipe after the fair closes"):return false
	await capture("08-recipe")
	await dd_close()
	return true

func finish() -> void:
	if not finished:print("XINSHE_WORKSHOP_SCENE checks=%d failures=%d" % [checks, failures])
	super.finish()
