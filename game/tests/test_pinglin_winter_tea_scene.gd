extends "res://tests/test_xingang_tile_day_scene.gd"
## Native Windows input with an isolated save, seeded route access, and seasonal clock.

const Tea := World.PINGLIN_WINTER_TEA
const TeaStreet := World.PINGLIN
const TeaUI := preload("res://scripts/pinglin_winter_tea_ui.gd")
const TeaDialog := preload("res://scripts/pinglin_resident_dialog.gd")

func tea() -> Dictionary:
	return app.session.snapshot.get(Tea.VIEW_KEY,{})

func visit_tea(site:String) -> bool:
	if not await open_point(TeaStreet.SITES[site],TeaStreet.POINT_PREFIX+site):return false
	return check(TeaUI.is_open(app),"E opens "+site)

func choose(group:String,value:int) -> bool:
	return await dd_tap("Pwt%s%d"%[group,value])

func resident_world(id:String) -> Vector2:
	for resident:Dictionary in TeaStreet.residents(app.session.snapshot):
		if resident.id==id:return resident.at
	return Vector2.INF

func visit_resident(id:String,branch:String,shot:String) -> bool:
	var at:=resident_world(id)
	if not check(at.is_finite(),"A local resident is at the venue"):return false
	var focus:=TeaStreet.RESIDENT_PREFIX+id
	if not await open_point(Vector2i(at.floor()),focus):return false
	if not check(TeaDialog.is_open(app) and app.modal.get_meta(TeaDialog.ID_META)==id and app.modal.get_meta(TeaDialog.BRANCH_META)==branch,"E opens the correct resident's current conversation"):return false
	var portrait:=app.modal.find_child("ResidentPortrait",true,false) as TextureRect
	if not check(portrait!=null and portrait.texture!=null,"Conversation shows a pixel portrait"):return false
	if not fit_control("ResidentMapButton"):return false
	await capture(shot)
	if not await dd_tap("ResidentMapButton"):return false
	var site:Vector2i=TeaStreet.SITES.share if branch=="show" else (TeaStreet.SITES.brew if branch=="replay" else TeaStreet.SITES.board)
	check(is_instance_valid(app.map_view) and app.map_view.festival_pin==site,"Conversation pin leads to the current tea activity")
	await dd_close()
	return true

func brew(year:int,replay:bool) -> bool:
	if not await visit_tea("brew"):return false
	await settle()
	if not fit_control("PwtBrewButton"):return false
	var correct:=Tea.temp_answer(year)
	var player:Dictionary=world.state.players[player_id]
	if not check(button("PwtSource1").text==("霧竹茶 ×0" if replay else "霧竹茶 ×1"),"Brew choices show the actual amount of homegrown tea"):return false
	if not await choose("Steep",Tea.steep_answer(year)):return false
	if not replay:
		if not await choose("Source",1) or not await choose("Temp",(correct+1)%3):return false
		if not await dd_tap("PwtBrewButton"):return false
		if not check(tea().own_brew.is_empty() and int(player.inventory.mist_tea)==1 and not app.modal_feedback.text.is_empty(),"Incorrect water temperature leaves the tea intact and shows feedback"):return false
	else:
		if not await choose("Source",0):return false
	if not await choose("Temp",correct):return false
	await capture("03-brew")
	if not await dd_tap("PwtBrewButton"):return false
	return check(tea().own_brew==[correct,Tea.steep_answer(year),0 if replay else 1],"Correct recipe is brewed")

func run() -> void:
	create_timer(125.0).timeout.connect(func():check(false,"Windows test watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../work/verification-current/pinglin-winter-tea/gallery")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native Windows renderer"):finish();return
	path=OS.get_environment("TEMP").path_join("pinglin-native-%d.json"%OS.get_process_id())
	settings_file=path.get_basename()+".cfg"
	app=preload("res://main.tscn").instantiate()
	app.settings_path=settings_file
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"冬茶旅人",path)==OK,"Isolated island"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	world.state.picnic=true
	world.state.board=true
	world.state.chapter_one.shipped=true
	world.state.chapter_one.watered=true
	var player:Dictionary=world.state.players[player_id]
	player.region="maokong"
	player.travel_book.visited.maokong=true
	var arrival:Vector2=World.TRANSIT.STATIONS.maokong.arrival
	player.x=arrival.x
	player.y=arrival.y
	player.inventory.mist_tea=1
	world.switch_region("maokong")
	app.playing=true
	app.menu.hide()
	app.hud.show()
	app.WanganUI.dismiss(app)
	for year in [0,1]:
		var replay:bool=year==1
		root.size=Vector2i(1280,800) if replay else Vector2i(1024,640)
		size_tag="%dx%d"%[root.size.x,root.size.y]
		dd_mode=size_tag
		app.sound.preferred_text_scale=1 if replay else 3
		app._apply_font_scale_tree()
		await clock(year+1,Tea.REPLAY_DAY if replay else Tea.OPEN_DAY,600.0 if replay else 525.0)
		await dd_clear_ribbon()
		if not await dd_ride(TeaStreet.REGION,"01-from-maokong"):finish();return
		check(ResourceLoader.exists("res://assets/music/pinglin.ogg") and ResourceLoader.exists("res://assets/music/pinglin_winter_tea.ogg"),"Street and ceremony music imported")
		await capture("02-tea-street")
		if not await visit_tea("board") or not await dd_tap("PwtMapButton"):finish();return
		check(is_instance_valid(app.map_view) and app.map_view.festival_pin==TeaStreet.SITES.board,"Map highlights the tea street festival")
		await capture("02-map")
		await dd_close()
		if not replay:
			if not await visit_resident("awu","before9","02-host-before-opening"):finish();return
			if not await walk_to(Vector2i(resident_world("awu").floor())+Vector2i(-1,1)):finish();return
			await capture("02-courtyard-before-opening")
			await clock(1,Tea.OPEN_DAY,600.0)
		else:
			if not await visit_resident("awu","replay","02-host-replay"):finish();return
		if not await brew(year,replay):finish();return
		await dd_close()
		if not replay:
			check(int(player.inventory.mist_tea)==0,"Successful brew uses one homegrown leaf")
			var daytime:=resident_world("awu")
			await clock(1,Tea.OPEN_DAY,Tea.SHOW_MINUTE+10.0)
			check(daytime.distance_to(resident_world("awu"))>1.0,"Tea host changes locations when sharing starts")
			if not await visit_resident("amei","show","04-guest-at-dusk"):finish();return
			if not await visit_tea("share"):finish();return
			check(tea().watching and TeaUI.gallery(app.session.snapshot).size()==1,"Published brew appears in the tea party")
			await capture("04-sharing")
			var frame_before:Variant=app.modal.get_meta(TeaUI.FRAME)
			await create_timer(0.4).timeout
			check(app.modal.get_meta(TeaUI.FRAME)!=frame_before,"Tea steam animates in the ceremony")
			if not fit_control("PwtClaimShare") or not await dd_tap("PwtClaimShare"):finish();return
			check(tea().claimed and int(player.inventory.get(Tea.REWARD,0))==1,"First successful tea earns one tea mat")
			await dd_close()
			if not await walk_to(TeaStreet.SITES.share+Vector2i(0,2)):finish();return
			await capture("04-teahouse-at-dusk")
		else:
			check(int(player.inventory.get(Tea.REWARD,0))==1 and not tea().can_claim,"Next year's replay does not duplicate the one-time collection prize")
		if not await visit_tea("memory"):finish();return
		check(fit_control("PwtRefLink"),"Source link fits on the memory page")
		await capture("05-memory")
		await dd_close()
		if not await dd_ride("maokong","06-return"):finish();return
	finish()

func finish() -> void:
	if not finished:print("PINGLIN_WINTER_TEA_SCENE checks=%d failures=%d"%[checks,failures])
	super.finish()
