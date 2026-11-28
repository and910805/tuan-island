extends "res://tests/test_festival_calendar_scene.gd"

const Stalls = World.WANGAN_LATE_STALLS
const Score = preload("res://scripts/scene_music.gd")

func stall_view() -> Dictionary:
	return app.session.snapshot.get(Stalls.VIEW_KEY, {})

func control_fits(id: String) -> bool:
	var scroll := ctl("ModalScroll") as ScrollContainer
	var control := ctl(id) as Control
	return scroll != null and control != null and scroll.get_global_rect().grow(1.0).encloses(control.get_global_rect())

func click(id: String) -> bool:
	var control := button(id)
	if not check(control != null and not control.disabled, "Usable control " + id):return false
	var scroll := ctl("ModalScroll") as ScrollContainer
	if scroll != null:scroll.ensure_control_visible(control)
	await settle()
	var center := control.get_global_rect().get_center()
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = center
		event.global_position = center
		event.pressed = pressed
		root.push_input(event)
	await settle()
	return true

func exercise_stalls(year: int) -> void:
	var day := (year - 1) * 56 + Stalls.OPEN_FIRST
	set_time(day, Stalls.OPEN_MINUTE - 1)
	refresh()
	check(app.session.snapshot.get(World.WANGAN_LATE_STALLS_SITES, {}).is_empty(), "Stalls are absent until opening")
	set_time(day, Stalls.OPEN_MINUTE + 1)
	refresh()
	await settle()
	var sites: Dictionary = app.session.snapshot.get(World.WANGAN_LATE_STALLS_SITES, {})
	if not check(sites.size() == 3 and sites.repair != Festival.BOARD, "Three ordinary world stalls open"):return
	var notice := app.hud.get_node_or_null("FestivalTodayButton") as Button
	if not check(notice != null and notice.is_visible_in_tree(), "HUD offers today's festival"):return
	await mouse_click(notice)
	if not check(CalendarUI.is_open(app), "HUD opens the festival calendar"):return
	if selected_id()!=Stalls.KEY:
		if not await click("CalendarTab3"):return
		if not await click("CalendarRow_"+Stalls.KEY):return
	if not check(selected_id()==Stalls.KEY,"The late stalls can be selected on the winter page"):return
	if not await click("CalendarRoute"):return
	check(is_instance_valid(app.map_view) and app.map_view.festival_pin == sites.repair, "Calendar pins the actual repair stall")
	await shot("01-route")
	await close_all()
	for station: String in ["snack","curios","repair"]:
		if not await walk_to(sites[station]):return
		check(app.view.interaction_focus() == World.WANGAN_LATE_STALLS_PREFIX + station, "Visible prompt recognizes " + station)
		await key(KEY_E)
		check(app.LateStallsUI.is_open(app), "E opens " + station)
		if station == "repair":break
		var info := ctl("LateStallsInfo") as Label
		check(info != null and info.text == stall_view()[station], "Resident flavor for " + station)
		await shot(station)
		await close_all()
	var player: Dictionary = world.state.players[player_id]
	var before: Dictionary = player.inventory.duplicate(true)
	var coins := int(player.coins)
	check(Score.local_track(app.session.snapshot, "home", player) == Stalls.KEY, "The plaza switches to its own music")
	check(ResourceLoader.exists("res://assets/music/wangan_late_stalls.ogg"), "Festival mix is imported")
	var music: Score = app.sound.music
	var music_deadline := Time.get_ticks_msec() + 4600
	while music.scene_id != Stalls.KEY and Time.get_ticks_msec() < music_deadline:
		await process_frame
	check(music.scene_id == Stalls.KEY and music.current.playing, "The festival mix actually starts playing")
	await shot("02-repair")
	check(control_fits("LateStallsRepair"), "First repair step fits without scrolling")
	for stage in 3:
		if not await click("LateStallsRepair"):return
		check(int(stall_view().get("stage",-1)) == stage + 1, "Repair operation advances exactly one stage")
		if stage == 0:
			await close_all()
			set_time(day + 1, Stalls.OPEN_MINUTE + 2)
			refresh()
			await key(KEY_E)
			check(int(stall_view().stage) == 1, "First evening's repair resumes on the second")
		await create_timer(0.42).timeout
	check(stall_view().get("stamps",[]) == ([1] if year == 1 else [2,1]), "One stamp per completed year")
	check(player.inventory == before and int(player.coins) == coins, "Free activity never changes inventory or money")
	var complete := button("LateStallsRepair")
	check(complete != null and complete.disabled, "Completed repair cannot repeat")
	await shot("03-stamp")
	check(control_fits("LateStallsJournalButton"), "The finished stamp links to the journal without scrolling")
	await close_all()
	await key(KEY_J)
	if not await click("WanganLateStallsBookmark"):return
	var journal := ctl("LateStallsJournalStatus") as Label
	check(journal != null and journal.is_visible_in_tree(), "Stamp can be revisited in the resident handbook")
	await shot("04-handbook")
	await close_all()
	set_time(day + 1, Stalls.CLOSE_MINUTE)
	refresh()
	check(app.session.snapshot.get(World.WANGAN_LATE_STALLS_SITES,{}).is_empty(), "Stalls disappear after closing")

func run() -> void:
	create_timer(100.0).timeout.connect(func():check(false,"Late stalls scene watchdog");finish())
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../work/verification-current/wangan-late-stalls/native")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Windows renderer"):finish();return
	path=OS.get_environment("TEMP").path_join("late-stalls-%d.json"%OS.get_process_id())
	settings=path.get_basename()+".cfg"
	# Open an existing island so the picnic completion jingle does not overlap the season fixture.
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.board=true
	if not check(fixture.save(),"Save the existing picnic island"):finish();return
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	app.settings_path=settings
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"晚班訪客",path)==OK,"Start isolated game"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	var start:=world.safe_arrival(Vector2(Festival.BOARD)+Vector2(0.5,1.5),player_id)
	world.state.players[player_id].x=start.x
	world.state.players[player_id].y=start.y
	app.playing=true
	refresh()
	await settle()
	if app.WanganUI.card_open(app):await key(KEY_E)
	var sizes := [Vector2i(1024,640),Vector2i(1280,800)]
	for i in sizes.size():
		root.size=sizes[i]
		size_tag="%dx%d"%[root.size.x,root.size.y]
		app.sound.preferred_text_scale=3 if i==0 else 1
		app._apply_font_scale_tree()
		await settle()
		await exercise_stalls(i+1)
	finish()
