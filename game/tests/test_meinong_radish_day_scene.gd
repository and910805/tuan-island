extends "res://tests/test_dongshi_harbor_scene.gd"

const Farm := World.MEINONG_FARM
const Day := World.MEINONG_DAY
const Calendar := preload("res://scripts/festival_calendar.gd")
const FarmUI := preload("res://scripts/meinong_farm_ui.gd")
const Score := preload("res://scripts/scene_music.gd")

func farm_clock(year:int,day:int,minute:float)->void:
	world.state.time=float((year-1)*World.WEATHER.DAYS_PER_SEASON*4+day)*World.WEATHER.DAY_SECONDS+minute
	refresh()
	await settle()

func state()->Dictionary:
	return app.session.snapshot.get(Day.VIEW_KEY,{})

func visit(site:String)->bool:
	if not await walk_to(Farm.SITES[site]):return false
	await key(KEY_E)
	return dd_ok(FarmUI.is_open(app),"E opens the "+site+" activity")

func tap_farm(id:String)->bool:
	await create_timer(0.14).timeout
	return await dd_tap(id)

func harvest(first:int)->bool:
	var site:="patch_a" if first==0 else "patch_b"
	if not await visit(site):return false
	await dd_page_fit("radish patch")
	if first==0:await capture("02-pull")
	for i in range(first,first+3):
		if not await tap_farm("MeiPull_%d"%i):return false
		if not dd_ok(state().plots[i]=="" and state().carry.size()==i-first+1,"Pull removes one visible root and adds it to the harvest basket"):return false
	if first==0:await capture("03-harvested")
	await dd_close()
	return true

func finish_farm(year:int)->bool:
	var main_day := year==1
	await farm_clock(year,Day.OPEN_DAY if main_day else Day.REPLAY_FIRST,580.0)
	if not dd_ok(Score.local_track(app.session.snapshot,Farm.REGION,world.state.players[player_id])==Day.KEY and ResourceLoader.exists("res://assets/music/meinong_radish_day.ogg"),"The active venue has a separate festival track"):return false
	if not await harvest(0 if main_day else 3):return false
	if not await visit("sort"):return false
	await dd_page_fit("sort station")
	await capture("04-sorting")
	for size:String in ["small","medium","large"]:
		if not await tap_farm("MeiSort_"+size):return false
		if not dd_ok(state().sorted[size]==1,"Sort moves the matching size"):return false
	await dd_close()
	var destination:="dry" if main_day else "soup"
	if not await visit(destination):return false
	if not await tap_farm("MeiDeliver"):return false
	if not dd_ok(state().delivered==destination,"The basket reaches the chosen kitchen or drying yard"):return false
	if not await tap_farm("MeiClaim"):return false
	if not dd_ok(state().claimed and app.session.snapshot.get("own_meinong_recipe")==true,"The villager teaches a reusable recipe"):return false
	await capture("05-delivery")
	await dd_close()
	if main_day:await farm_clock(year,Day.OPEN_DAY,float(Day.SHOW_MINUTE)+4.0)
	if not await visit("soup"):return false
	if not dd_ok(state().meal and not state().tasted,"The meal is ready and available once per year"):return false
	world.state.players[player_id].mine_energy=75
	if not await tap_farm("MeiTaste"):return false
	if not dd_ok(state().tasted and int(world.state.players[player_id].mine_energy)==95,"The player joins the meal and recovers stamina"):return false
	await dd_close()
	await capture("06-shared-meal")
	if not await visit("guide"):return false
	if not await tap_farm("MeiMap"):return false
	if not dd_ok(is_instance_valid(app.map_view) and app.map_view.visible,"The local walking map opens"):return false
	await capture("07-farm-map")
	await dd_close()
	return true

func run()->void:
	create_timer(145.0).timeout.connect(func():check(false,"Meinong Windows watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../work/verification-current/meinong/gallery")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native Windows renderer"):finish();return
	path=OS.get_environment("TEMP").path_join("meinong-native-%d.json"%OS.get_process_id())
	settings_file=path.get_basename()+".cfg"
	app=preload("res://main.tscn").instantiate()
	app.settings_path=settings_file
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"白玉旅人",path)==OK,"Start isolated island"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	world.state.picnic=true
	world.state.board=true
	world.state.chapter_one.shipped=true
	world.state.chapter_one.watered=true
	SaltFixture.seed_salt_access(world,[player_id])
	app.playing=true
	app.menu.hide()
	app.hud.show()
	preload("res://scripts/wangan_opening_ui.gd").dismiss(app)
	if not await ds_seed_beimen():finish();return
	var year:=0
	for extent:Vector2i in [Vector2i(1024,640),Vector2i(1280,800)]:
		year+=1
		root.size=extent
		size_tag="%dx%d"%[extent.x,extent.y]
		dd_mode=size_tag
		app.sound.preferred_text_scale=3 if extent.x==1024 else 1
		app._apply_font_scale_tree()
		app.view.reduced_motion=extent.x==1024
		await farm_clock(year,Day.INVITE_DAY,630.0)
		if not dd_ok(Calendar.letter(app.session.snapshot,Day.KEY,app.session.own_id).get("host")=="桂姨","Annual invitation comes from 桂姨"):finish();return
		if not await dd_ride(Farm.REGION,"00-from-beimen"):finish();return
		await capture("01-arrival")
		if not await finish_farm(year):finish();return
		world.switch_region(Regions.HOME)
		var saved:=World.new()
		dd_ok(world.save() and saved.load_world(path) and saved.player_region(player_id)==Farm.REGION and World.has_recipe(saved.state.players[player_id],World.MEINONG_DISH),"Completed recipe and farm location survive a reload")
		if not await dd_ride("beimen","08-return-to-beimen"):finish();return
	finish()

func finish()->void:
	if not finished:print("MEINONG_RADISH_DAY_SCENE checks=%d failures=%d"%[checks,failures])
	super.finish()
