extends "res://tests/test_dongshi_harbor_scene.gd"

const Event := World.BEIMEN_TASTING
const Venue := World.BEIMEN_TASTING_VENUE
const Host := World.BEIMEN_TASTING_HOST
const TastingUI := preload("res://scripts/beimen_tasting_ui.gd")
const Calendar := preload("res://scripts/festival_calendar.gd")
const Music := preload("res://scripts/scene_music.gd")

func clock(day: int, minute: float) -> void:
	world.state.time = day * World.WEATHER.DAY_SECONDS + minute
	refresh()

func event_view() -> Dictionary:
	return app.session.snapshot.get(Event.VIEW_KEY, {})

func host_view() -> Dictionary:
	return app.session.snapshot.get(Host.ID, {})

func talk_to_host(host_name: String, capture_tag: String) -> bool:
	var host := host_view()
	if not dd_ok(host.get("name") == host_name and host.get("pose") == "stand", host_name + " is standing next to the exchange table"):
		return false
	var at := Vector2i((host.position as Vector2).floor())
	if not await walk_to(at + Vector2i.RIGHT):return false
	await capture(capture_tag + "-world")
	await key(KEY_E)
	var art := app.modal.find_child("BeimenHostPortrait", true, false) as TextureRect if is_instance_valid(app.modal) else null
	if not dd_ok(art != null and art.texture != null, "E opens " + host_name + " portrait and dialogue"):
		return false
	await dd_page_fit(host_name)
	await capture(capture_tag + "-dialogue")
	if not await tap("BeimenHostOysterCalendar"):return false
	dd_ok(app.modal.get_meta("fc_sel") == World.DONGSHI_OYSTER.KEY, "The dialogue opens the Dongshi calendar entry")
	await key(KEY_ESCAPE)
	return true

func check_salt_memo() -> bool:
	if not await walk_to(World.SALT_PAN.SALT_WORKER):return false
	await key(KEY_E)
	var memo := app.modal.find_child("SaltSpeakerName", true, false) as Label if is_instance_valid(app.modal) else null
	if not dd_ok(memo != null and memo.text == "鹽田留言簿", "The worksite shows a memo while the host is away"):
		return false
	await capture("09-worksite-note")
	if not await tap("SaltIntro"):return false
	dd_ok(World.SALT_PAN.own_record(world.state, player_id).intro, "New players can still register at the worksite")
	await key(KEY_ESCAPE)
	return true

func tap(id: String) -> bool:
	var control := button(id)
	var scroll := app.modal.find_child("ModalScroll", true, false) as Control
	if not dd_ok(control != null and control.is_visible_in_tree() and not control.disabled and scroll.get_global_rect().grow(1).encloses(control.get_global_rect()), "Reachable button " + id):
		return false
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = control.get_global_rect().get_center()
		event.global_position = event.position
		event.pressed = pressed
		root.push_input(event)
	await settle()
	refresh()
	await settle()
	return true

func at_site(site: String) -> bool:
	var locations := Venue.sites(float(world.state.time))
	if not dd_ok(locations.has(site), "Site is open " + site):
		return false
	if not await walk_to(locations[site]):
		return false
	await key(KEY_E)
	return dd_ok(TastingUI.is_open(app) and app.modal.get_meta(TastingUI.SITE_META) == site, "Interact with " + site)

func workshop(day: int, use_own: bool) -> bool:
	var bag: Dictionary = world.state.players[player_id].inventory
	var salt_before := int(bag.get("sea_salt", 0))
	var item_before := int(bag.get(Venue.TASTING_PACK, 0))
	if not await at_site("flag"):
		return false
	await capture("01-route")
	await key(KEY_ESCAPE)
	if not await at_site("craft"):
		return false
	await dd_page_fit("tasting choices")
	await capture("02-choices")
	var choice := "BeimenTastingChoice_cracker_own" if use_own else "BeimenTastingChoice_rice_ball_stall"
	if not await tap(choice):
		return false
	dd_ok(event_view().step == "shape", "Choose a recipe through the visible button")
	dd_ok(int(bag.get("sea_salt", 0)) == salt_before - int(use_own), "Only self-supplied salt is debited")
	await create_timer(2.15).timeout
	if not await tap("BeimenTastingShape"):
		return false
	await capture("03-shaping")
	await create_timer(2.15).timeout
	if not await tap("BeimenTastingWrap"):
		return false
	await create_timer(2.15).timeout
	dd_ok(event_view().step == "exchange", "The parcel is packed")
	await key(KEY_ESCAPE)
	if not await at_site("exchange"):
		return false
	if day % 56 == Event.OPEN_FIRST:
		dd_ok(not event_view().can_perform, "Lamp ceremony cannot start early")
		clock(day, Venue.SHOW_MINUTE)
		await settle()
		if not await tap("BeimenTastingLamp"):
			return false
		await capture("04-lantern")
		await create_timer(2.15).timeout
	if not await tap("BeimenTastingTrade"):
		return false
	await create_timer(2.15).timeout
	dd_ok(event_view().step == "done", "Exchange commits the player's annual card")
	dd_ok(int(bag.get(Venue.TASTING_PACK, 0)) == item_before + 1, "Receive exactly one reward parcel")
	await capture("05-annual-card")
	var target: Vector2i = Venue.sites(float(world.state.time)).exchange
	app.session.perform(Event.ACTION, target, "exchange")
	refresh()
	dd_ok(int(bag.get(Venue.TASTING_PACK, 0)) == item_before + 1, "A repeated packet cannot pay again")
	await key(KEY_ESCAPE)
	return true

func run() -> void:
	create_timer(80.0).timeout.connect(func(): check(false, "Beimen native watchdog"); finish())
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			output = arg.trim_prefix("--capture-dir=")
	if output.is_empty():
		output = ProjectSettings.globalize_path("res://../work/verification-current/beimen-tasting/gallery")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name() != "headless", "Native renderer"):
		finish()
		return
	path = OS.get_environment("TEMP").path_join("beimen-tasting-%d.json" % OS.get_process_id())
	settings_file = path.get_basename() + ".cfg"
	app = preload("res://main.tscn").instantiate()
	app.village_art_preview = true
	app.settings_path = settings_file
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0, "鹽田試玩", path) == OK, "Start isolated island"):
		finish()
		return
	world = app.session.world
	player_id = app.session.profile.token
	world.state.picnic = true
	world.state.board = true
	world.state.chapter_one.shipped = true
	world.state.chapter_one.watered = true
	SaltFixture.seed_salt_access(world, [player_id])
	app.playing = true
	app.menu.hide()
	app.hud.show()
	preload("res://scripts/wangan_opening_ui.gd").dismiss(app)
	if not await ds_seed_beimen():
		finish()
		return
	root.size = Vector2i(1024, 640)
	size_tag = "1024x640"
	app.sound.preferred_text_scale = 3
	app._apply_font_scale_tree()
	app.view.reduced_motion = true
	clock(Event.INVITE_DAY, 630.0)
	dd_ok(Calendar.letter(app.session.snapshot, Event.KEY, app.session.own_id).get("host") == "阿曬", "Invitation is available the day before")
	if not await dd_ride(DS_REGION, "00-to-dongshi") or not await dd_ride(Event.REGION, "00-return-to-beimen"):
		finish()
		return
	clock(Event.OPEN_FIRST, Event.OPEN_MINUTE + 4.0)
	dd_ok(host_view().get("pose") == "walk", "The first host walks in")
	var first_cell := Vector2i((host_view().get("position", Vector2.ZERO) as Vector2).floor())
	if await walk_to(first_cell + Vector2i.RIGHT):await capture("07-ashai-arriving")
	clock(Event.OPEN_FIRST, 660.0)
	if not await talk_to_host("阿曬", "08-ashai") or not await check_salt_memo():
		finish()
		return
	var flag: Vector2i = Venue.sites(float(world.state.time)).flag
	dd_ok(Music.local_track(app.session.snapshot, Event.REGION, {"x": flag.x + 0.5, "y": flag.y + 0.5}) == Event.KEY, "The active venue selects its original music")
	dd_ok(ResourceLoader.exists("res://assets/music/beimen_tasting.ogg"), "The music asset is imported")
	if not await workshop(Event.OPEN_FIRST, false):
		finish()
		return
	clock(Event.OPEN_FIRST, Event.CLOSE_MINUTE)
	dd_ok(Venue.points(app.session.snapshot).is_empty() and host_view().is_empty(), "Market and its host leave at 19:00")
	if await walk_to(World.SALT_PAN.SALT_WORKER):
		await key(KEY_E)
		var worker: Node = app.modal.find_child("SaltPortrait", true, false) if is_instance_valid(app.modal) else null
		dd_ok(worker != null, "The normal worker portrait returns after closing")
		await key(KEY_ESCAPE)
	root.size = Vector2i(1280, 800)
	size_tag = "1280x800"
	app.sound.preferred_text_scale = 1
	app._apply_font_scale_tree()
	app.view.reduced_motion = false
	clock(56 + Event.INVITE_DAY, 630.0)
	dd_ok(Calendar.letter(app.session.snapshot, Event.KEY, app.session.own_id).get("host") == "海蘭", "The new host signs the annual invitation")
	clock(56 + Event.OPEN_FIRST, 660.0)
	if not await talk_to_host("海蘭", "10-hailan"):
		finish()
		return
	world.state.players[player_id].inventory.sea_salt = 1
	clock(56 + Event.REPLAY_FIRST, 660.0)
	dd_ok(event_view().story.host == "海蘭" and host_view().is_empty(), "Replay keeps the annual story without moving the host")
	if not await workshop(56 + Event.REPLAY_FIRST, true):
		finish()
		return
	dd_ok(event_view().history.size() == 2, "History keeps both years")
	preload("res://scripts/life_ui_tasks.gd").journal(app, "")
	await settle()
	if await dd_tap("BeimenTastingAlbumLink"):
		await dd_page_fit("festival album")
		await capture("06-journal")
	await key(KEY_ESCAPE)
	world.switch_region(Regions.HOME)
	var reload := World.new()
	dd_ok(world.save() and reload.load_world(path), "Festival state survives saving and reopening")
	dd_ok(reload.beimen_tasting_view(player_id).history.size() == 2, "Both cards survive reopening")
	finish()

func finish() -> void:
	if not finished:
		print("BEIMEN_TASTING_SCENE checks=%d failures=%d" % [checks, failures])
	super.finish()
