extends "res://tests/test_wangan_harvest_show_windows.gd"

const Canal := World.LANYANG_CANAL_DAY
const Venue := World.LANYANG_CANAL_DAY_VENUE
const CanalUI = preload("res://scripts/lanyang_canal_day_ui.gd")
const Fixture = preload("res://tests/test_lanyang_canal_day_world.gd")

func canal_page() -> Dictionary:
	return app.session.snapshot.get(Canal.VIEW_KEY,{})

func walk_to(site: Vector2i) -> bool:
	world.switch_region(world.player_region(player_id))
	var arrived := await super.walk_to(site)
	world.switch_region(World.REGIONS.HOME)
	return arrived

func approach(site: String) -> bool:
	await close_all()
	var cell := Venue.cell_for(app.session.snapshot,site)
	if not await walk_to(cell):return false
	if not check(app.view.interaction_focus() == Venue.PREFIX + site,"World focuses " + site):return false
	await key(KEY_E)
	return check(CanalUI.is_open(app) and app.modal.get_meta(CanalUI.SITE_META) == site,"E opens " + site)

func exercise_day() -> bool:
	set_time(Canal.INVITE_DAY,900.0)
	refresh()
	var letter := Calendar.letter(app.session.snapshot,Canal.KEY,app.session.own_id)
	check(letter.get("host")=="星禾" and letter.get("time")=="09:00–23:00","Invite names the host and hours")
	if not await open_calendar() or not await press("CalendarRow_" + Canal.KEY):return false
	if not await press("CalendarLetter"):return false
	check(ctl("CanalDayLetterRoute") != null,"The invitation includes the three illustrated stops")
	var signature := ctl("FestivalLetterFrom") as Control
	var scroll := ctl("ModalScroll") as Control
	check(signature != null and scroll != null and scroll.get_global_rect().encloses(signature.get_global_rect()),"Illustrated invitation shows its signature without scrolling")
	await shot("01-invite")
	await close_all()
	Fixture.stand(world,player_id,Vector2i(32,29))
	set_time(Canal.OPEN_FIRST,1165.0)
	refresh()
	await settle()
	if not await approach("board"):return false
	check(canal_page().watching and canal_page().next_gate == 0,"A spectator can see evening reflections without progress")
	await shot("02-evening")
	var route: Vector2i = Venue.route_target(app.session.snapshot).cell
	if not await click_exhibit_button("LanyangCanalDayRoute"):return false
	check(is_instance_valid(app.map_view) and app.map_view.festival_pin == route,"Regional map pins the next gate")
	await shot("03-route")
	if not await approach("gate2"):return false
	var skip := button("LanyangCanalDayGate")
	check(skip != null and not skip.visible,"Downstream gate waits for upstream")
	for index in 3:
		if not await approach("gate%d" % index):return false
		check(root.get_visible_rect().encloses(app.modal.get_global_rect()),"The gate panel fits in the window")
		if not await click_exhibit_button("LanyangCanalDayGate"):return false
		check(canal_page().next_gate == index + 1,"Water reaches the next part of the canal")
		if index == 1:await shot("04-middle-gate")
	if not await approach("board") or not await click_exhibit_button("LanyangCanalDayClaim"):return false
	check(canal_page().claimed and world.state.players[player_id].inventory.get(Canal.REWARD,0) == 1,"The model appears in the backpack")
	await shot("05-keepsake")
	await close_all()
	app.view.camera = Vector2(33,27)*32.0-Vector2(root.size)/(2.0*app.view.view_zoom())
	app.view.queue_redraw()
	await shot("05-filled-field")
	return true

func exercise_replay() -> void:
	set_time(Canal.REPLAY_FIRST,700.0)
	refresh()
	if not await approach("gate0") or not await click_exhibit_button("LanyangCanalDayGate"):return
	check(canal_page().phase == "replay" and canal_page().next_gate == 1 and not canal_page().watching,"Daytime replay uses personal progress")
	await shot("06-replay")

func run() -> void:
	create_timer(110.0).timeout.connect(func():check(false,"Canal day native watchdog");finish())
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../work/verification-current/lanyang-canal-day/gallery")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native renderer"):finish();return
	path=OS.get_environment("TEMP").path_join("lanyang-canal-day-%d.json"%OS.get_process_id())
	settings=path+".cfg"
	app=preload("res://main.tscn").instantiate()
	app.settings_path=settings
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"春圳試玩",path)==OK,"Start isolated game"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	world.state.picnic=true
	world.state.board=true
	Fixture.unlock_fixture(world,player_id)
	app.playing=true
	app.menu.hide()
	app.hud.show()
	preload("res://scripts/wangan_opening_ui.gd").dismiss(app)
	root.size=Vector2i(1024,640)
	size_tag="1024x640"
	app.sound.preferred_text_scale=3
	app.view.reduced_motion=true
	app._apply_font_scale_tree()
	refresh()
	await settle()
	if await exercise_day():
		root.size=Vector2i(1280,800)
		size_tag="1280x800"
		app.sound.preferred_text_scale=1
		app.view.reduced_motion=false
		app._apply_font_scale_tree()
		await settle()
		await exercise_replay()
	finish()
