extends "res://tests/test_spring_garden_scene.gd"

const Supper=World.MOON_SUPPER
const Table=World.COMMUNITY
const Venue=World.MOON_SUPPER_VENUE

func status()->Dictionary:
	return app.session.snapshot.get(Supper.VIEW_KEY,{})

func set_date(day:int)->void:
	world.state.time=float(day)*World.WEATHER.DAY_SECONDS+1130.0
	refresh()
	await settle()

func open_table()->bool:
	return await open_point(Table.table_cell(world.state),"community") and await press("MoonSupperTableLink")

func open_point(site:Vector2i,focus:String)->bool:
	for offset:Vector2i in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.DOWN,Vector2i.RIGHT,Vector2i.UP]:
		if not world.can_stand(Vector2(site+offset)+HALF):continue
		if not await walk_to(site+offset):return false
		if app.view.interaction_focus()!=focus:continue
		await key(KEY_E)
		return true
	return check(false,"An accessible tile focuses "+focus)

func exercise()->void:
	await set_date(34) # 秋 7 日，遊戲內請帖
	if not await walk_to(Vector2i(40,29)):return
	await key(KEY_E)
	if not await press("FestivalCalendarLink") or not await press("CalendarRow_moon_supper") or not await press("CalendarGuide"):return
	check(status().calendar.phase=="invite" and not button("MoonSupperJoin").visible,"Invite day previews the supper")
	if not await press("MoonSupperRoute"):return
	check(app.map_view.home_route==Supper.KEY and app.map_view._festival_destination().get("cell")==Table.table_cell(world.state),"Map directs the guest to the current table cell")
	await capture("01-route")
	await key(KEY_ESCAPE)
	if is_instance_valid(app.modal):await key(KEY_ESCAPE)

	await set_date(35)
	if not await open_table():return
	if not await press("MoonSupperView"):return
	check(status().viewing and not status().joined,"A visitor can see the moon without preparing food")
	if not await press("MoonSupperFinish"):return
	check(status().finished and not status().earned and button("MoonSupperRouteStall").visible,"Watching leaves festival preparation available")
	await key(KEY_ESCAPE)
	if not await open_point(Venue.SITES.stall,Venue.PREFIX+"stall"):return
	if not await press("MoonSupperJoin"):return
	if not await press("MoonSupperPick_green"):return
	check(not status().picked and app.modal_feedback.text.contains("再挑"),"Wrong pomelo remains retryable with feedback")
	await capture("02-choose")
	if not await press("MoonSupperPick_yellow"):return
	await key(KEY_ESCAPE)
	if not await open_table() or not await press("MoonSupperPlate"):return
	check(status().picked and status().plated and status().table_count==1,"Free fruit adds a plated dish to the public table")
	await capture("03-invite-resident")
	if not await press("MoonSupperGift_milu") or not await press("MoonSupperView"):return
	await create_timer(4.2 if not app.view.reduced_motion else 0.15).timeout
	var art=app.modal.find_child("MoonSupperScene",true,false)
	check(art.moon>=0.93 and art.lamps_lit==6 and art.guest=="milu","Moon rises, six lanterns are lit and the invited resident appears")
	var words:=app.modal.find_child("MoonSupperWords",true,false) as Label
	check(words.text.begins_with("米露"),"The player sees the invitee’s unique line")
	check(app.modal.get_global_rect().encloses(button("MoonSupperFinish").get_global_rect()),"Finish remains readable inside the event frame")
	await capture("04-moonrise")
	if not await press("MoonSupperFinish") or not await press("MoonSupperClaim"):return
	check(status().claimed and int(world.state.players[player_id].inventory.get(Supper.KEEPSAKE,0))==1,"First completed supper awards one fruit platter")
	check(not button("MoonSupperClaim").visible,"The claimed reward is no longer offered")
	await capture("05-collected")
	await key(KEY_ESCAPE)

func bake_in_venue()->void:
	world.state.erase(Supper.KEY)
	world.state.time=35.0*World.WEATHER.DAY_SECONDS+930.0
	refresh()
	if not await open_point(Venue.SITES.stall,Venue.PREFIX+"stall"):return
	if not await press("MoonSupperJoin") or not await press("MoonSupperPick_yellow"):return
	check(status().picked and not status().plated,"The vendor supplies the chosen pomelo")
	await capture("06-pomelo-stall")
	await key(KEY_ESCAPE)
	if not await open_point(Venue.SITES.oven,Venue.PREFIX+"oven"):return
	if not await press("MoonSupperBake_sesame"):return
	check(status().oven.stage=="baking" and status().oven.minutes>0,"The oven reports the active bake time")
	await capture("07-baking")
	await key(KEY_ESCAPE)
	world.state.time+=9.0
	refresh()
	if not await open_table():return
	if not await press("MoonSupperServe"):return
	check(int(status().oven.served)==4 and status().oven.stage=="idle","The baked tray is served to the shared table")
	await capture("08-served")
	await key(KEY_ESCAPE)
	await set_date(35)
	check(Venue.evening(app.session.snapshot),"The table lights are active after sunset on a festival day")
	app.view.camera=Vector2(40,30)*32.0-Vector2(root.size)/(2.0*app.view.view_zoom())
	app.view.queue_redraw()
	app.toast.hide()
	await capture("09-evening-venue")
	await set_date(38)
	check(Venue.points(app.session.snapshot).is_empty(),"No public stalls after the festival closes")

func run()->void:
	create_timer(70.0).timeout.connect(func():check(false,"Moon supper native watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../work/verification-current/moon-supper-native")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native renderer"):finish();return
	path=OS.get_environment("TEMP").path_join("moon-supper-%d.json"%OS.get_process_id())
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"月宴試玩",path)==OK,"Start isolated native game"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	world.state.picnic=true
	world.state.board=true
	app.playing=true
	app.menu.hide()
	app.hud.show()
	for extent:Vector2i in [Vector2i(1024,640),Vector2i(1280,800)]:
		root.size=extent
		size_tag="%dx%d"%[extent.x,extent.y]
		app.sound.preferred_text_scale=3 if extent.x==1024 else 1
		app._apply_font_scale_tree()
		app.view.reduced_motion=extent.x==1024
		world.state.erase(Supper.KEY)
		world.state.players[player_id].inventory.erase(Supper.KEEPSAKE)
		world.state.community={"table":Table.cell_key(Table.CANDIDATES[0 if extent.x==1024 else 2])}
		var safe:=world.safe_arrival(Vector2(36.5,33.5),player_id)
		world.state.players[player_id].x=safe.x
		world.state.players[player_id].y=safe.y
		refresh()
		await settle()
		await exercise()
		await bake_in_venue()
	finish()

func finish()->void:
	if finished:return
	finished=true
	if is_instance_valid(app):app.session.shutdown()
	for suffix:String in ["",".bak",".writer-lock"]:
		if not path.is_empty() and FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("MOON_SUPPER_SCENE checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))
