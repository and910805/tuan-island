extends "res://tests/test_dadaocheng_street_scene.gd"

const Fair:=World.WANGAN_SEED_FAIR
const Calendar:=preload("res://scripts/festival_calendar.gd")
const UI:=preload("res://scripts/wangan_seed_fair_ui.gd")
const Music:=preload("res://scripts/scene_music.gd")
var request:=0

func time_of(year:int,day:int,minute:float) -> float:
	return float((year-1)*World.WEATHER.DAYS_PER_SEASON*4+day)*World.WEATHER.DAY_SECONDS+minute

func stage(year:int,day:int,minute:float) -> void:
	world.state.time=time_of(year,day,minute)
	refresh()
	await settle()

func action(verb:String,cell:Vector2i,extra:="") -> Dictionary:
	request+=1
	return world.act(player_id,"seed-fair-scene-%d"%request,verb,cell,extra)

func earn_radish() -> Vector2i:
	for tile:Vector2i in [Vector2i(41,34),Vector2i(42,34),Vector2i(41,35),Vector2i(42,35),Vector2i(38,36)]:
		var approach:=tile+Vector2i.DOWN
		if world.protected(tile) or not world.can_stand(Vector2(approach)+HALF):continue
		if not await walk_to(approach):return Vector2i(-1,-1)
		if not action("hoe",tile).get("ok",false):continue
		if not check(action("seed",tile,"radish").ok and action("water",tile).ok,"Seed and water an actual plot"):return Vector2i(-1,-1)
		if not check(world.step(float(World.CROPS.radish.time)+5.0,true),"Advance the watered crop"):return Vector2i(-1,-1)
		if not check(action("harvest",tile).ok,"Harvest the radish used at the fair"):return Vector2i(-1,-1)
		refresh()
		await settle()
		return tile
	check(false,"Find a workable home plot")
	return Vector2i(-1,-1)

func enter_role(role:String) -> bool:
	var cell:Vector2i=app.session.snapshot[Fair.VIEW_KEY].sites[role]
	if not await walk_to(cell):return false
	await key(KEY_E)
	return check(UI.is_open(app) and app.modal.get_meta("seed_fair_role","")==role,"World E opens the "+role+" table")

func play_fair(year:int) -> bool:
	await stage(year,Fair.INVITE_DAY,540.0)
	check(World.WEATHER.rains(World.WEATHER.day_index(world.state.time)),"Invitation arrives during the rain")
	check(Calendar.letter(app.session.snapshot,Fair.KEY,app.session.own_id).get("host")=="小栗","The rain letter comes from 小栗")
	var farmland:=await earn_radish()
	if farmland.x<0:return false
	await stage(year,Fair.OPEN_DAY,570.0)
	var person:Dictionary=world.state.players[player_id]
	var scheme:=Fair.program(year)
	if not await enter_role("desk"):return false
	check(Music.local_track(app.session.snapshot,"home",person)==Fair.KEY and ResourceLoader.exists("res://assets/music/%s.ogg"%Fair.KEY),"Market plays its own BGM near the canopy")
	await dd_page_fit("seed exchange and sign pickup")
	await capture("seed-fair-desk")
	var seed:String=scheme.seed
	var before:=int(person.inventory.get(seed,0))
	if not await dd_tap("SeedFairTrade_radish"):return false
	check(int(person.inventory.get("radish",0))==0 and int(person.inventory.get(seed,0))==before+Fair.SEED_COUNT,"Trade consumes the harvested crop and gives the year's seed")
	if not await dd_tap("SeedFairTake"):return false
	check(bool(person[Fair.KEY].taken),"Pickup records all three nursery signs")
	if not await dd_tap("SeedFairVisit_root"):return false
	check(app.map_view.festival_pin==app.session.snapshot[Fair.VIEW_KEY].sites.root,"Map highlights the root table")
	await capture("seed-fair-map")
	await dd_close()
	var gift:String=scheme.helper_seed
	var gift_before:=int(person.inventory.get(gift,0))
	for role:String in Fair.SIGNS:
		if not await enter_role(role):return false
		if role=="root":
			if not await dd_tap("SeedFairSign_bloom"):return false
			check(person[Fair.KEY].returned==0,"A wrongly matched sign is kept")
			await capture("seed-fair-signs")
		if not await dd_tap("SeedFairSign_"+role):return false
		await dd_close()
	check(int(person[Fair.KEY].returned)==Fair.ALL and int(person.inventory.get(gift,0))==gift_before+Fair.SEED_COUNT,"Returning all three signs awards planting seeds")
	var flower_table:Vector2i=app.session.snapshot[Fair.VIEW_KEY].sites.bloom
	if not await walk_to(flower_table+Vector2i.DOWN):return false
	dd_center_on(Vector2i(40,31))
	await settle()
	await capture("seed-fair-village")
	if not await walk_to(farmland+Vector2i.DOWN):return false
	check(action("seed",farmland,seed.trim_suffix("_seed")).ok,"Exchange seeds can be planted at home immediately")
	refresh()
	var saved:=World.new()
	check(world.save() and saved.load_world(path) and int(saved.state.players[player_id][Fair.KEY].returned)==Fair.ALL,"Save and reload preserve the annual result")
	return true

func run() -> void:
	create_timer(110.0).timeout.connect(func():check(false,"Seed fair watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../work/verification-current/wangan-seed-fair/native")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native renderer"):finish();return
	path=OS.get_environment("TEMP").path_join("seed-fair-native-%d.json"%OS.get_process_id())
	app=preload("res://main.tscn").instantiate()
	app.settings_path=path+".cfg"
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"換苗旅人",path)==OK,"Start isolated test island"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	world.state.picnic=true
	world.state.board=true
	app.playing=true
	app.menu.hide()
	app.hud.show()
	preload("res://scripts/wangan_opening_ui.gd").dismiss(app)
	refresh()
	await settle()
	for year in [1,2]:
		var extent:=Vector2i(1024,640) if year==1 else Vector2i(1280,800)
		root.size=extent
		size_tag="%dx%d"%[extent.x,extent.y]
		app.sound.preferred_text_scale=3 if year==1 else 1
		app._apply_font_scale_tree()
		await settle()
		if not await play_fair(year):break
	finish()

func finish() -> void:
	if not finished:print("WANGAN_SEED_FAIR_SCENE checks=%d failures=%d"%[checks,failures])
	super.finish()
