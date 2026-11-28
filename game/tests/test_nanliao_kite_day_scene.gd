extends "res://tests/test_dadaocheng_street_scene.gd"

const Harbor := World.NANLIAO_HARBOR
const Kite := World.NANLIAO_KITE
const Calendar := preload("res://scripts/festival_calendar.gd")
const Music := preload("res://scripts/scene_music.gd")
var settings_file := ""

func dd_ticket(origin:String,destination:String)->void:
	super.dd_ticket(origin,destination)
	var layer := app.modal.find_child("TravelMapMarks",true,false) as Control
	if not dd_ok(layer!=null,"Ticket has travel map marks"):return
	var marks: Dictionary = layer.get_meta("travel_marks",{})
	if destination==Harbor.REGION:dd_ok(marks.get("selected_region")==Harbor.REGION,"Ticket points to Nanliao")
	if origin==Harbor.REGION:dd_ok(not marks.get("current",{}).is_empty(),"Return ticket has a current Nanliao marker")

func kite_time(year:int,day:int,minute:float)->void:
	world.state.time = float((year-1)*World.WEATHER.DAYS_PER_SEASON*4+day)*World.WEATHER.DAY_SECONDS+minute
	refresh()
	await settle()

func own_kite()->Dictionary:
	return app.session.snapshot[Kite.VIEW_KEY]

func enter(site:String)->bool:
	if not await walk_to(Harbor.SITES[site]):return false
	await key(KEY_E)
	return dd_ok(is_instance_valid(app.modal) and app.modal.find_child("NanoStatus",true,false)!=null,"E opens the Nanliao " + site + " page")

func play_day()->bool:
	var indoor:=size_tag=="1280x800"
	var year:=2 if indoor else 1
	await kite_time(year,Kite.INVITE_DAY,720.0)
	if not dd_ok(not Calendar.letter(app.session.snapshot,Kite.KEY,app.session.own_id).is_empty(),"Festival calendar delivers a letter"):return false
	await kite_time(year,Kite.OPEN_DAY,540.0)
	var person:Dictionary=world.state.players[player_id]
	if not dd_ok(Music.local_track(app.session.snapshot,Harbor.REGION,person)==Kite.KEY and ResourceLoader.exists("res://assets/music/%s.ogg"%Kite.KEY),"The festival selects its imported theme"):return false
	if not await enter("craft"):return false
	await dd_page_fit("kite designs")
	await capture("02-designs")
	if not await dd_tap("NanoKite_fish"):return false
	if indoor:
		if not await dd_tap("NanoKite_bird"):return false
	await dd_close()
	if not await enter("wind"):return false
	if not dd_ok(own_kite().wind=="lull","Wind sock starts with a lull"):return false
	await capture("03-wind")
	await dd_close()
	if not await walk_to(Harbor.SITES.field):return false
	await capture("04-coast")
	if not indoor:
		await key(KEY_E)
		var launch := button("NanoLaunch")
		if not dd_ok(launch==null or launch.disabled or not launch.visible,"The first lull cannot launch"):return false
		await kite_time(year,Kite.OPEN_DAY,548.0)
		if not dd_ok(own_kite().can_launch and own_kite().wind=="steady","A live snapshot enables launch when the line is steady"):return false
		if not await dd_tap("NanoLaunch"):return false
		if not dd_ok(own_kite().launched and app.session.snapshot.has("nanliao_kite_flight"),"Normal launch creates a shared public kite"):return false
		await dd_close()
		await kite_time(year,Kite.OPEN_DAY,550.5)
		await capture("05-personal-flight")
	await kite_time(year,Kite.OPEN_DAY,Kite.SHOW_MINUTE+5.0)
	if not dd_ok(World.nanliao_relay(float(world.state.time))>=0.0,"The public relay is active at 17:05"):return false
	await capture("06-kite-relay")
	if indoor:
		await kite_time(year,Kite.REPLAY_FIRST,720.0)
		if not dd_ok(own_kite().phase=="replay" and own_kite().indoor and own_kite().pattern=="bird","Rainy makeup preserves the motif and moves painting indoors"):return false
		if not await enter("craft"):return false
		if not await dd_tap("NanoIndoor"):return false
		await dd_page_fit("rainy indoor painting")
		await capture("07-rainy-paint")
		await dd_close()
	var charm := World.NANLIAO_KITE_ART.CHARM
	if not dd_ok(own_kite().history.size()==year and own_kite().launched and int(world.state.players[player_id].inventory.get(charm,0))==1,"One record per year, one lifetime charm"):return false
	await kite_time(year,Kite.REPLAY_LAST+1,720.0)
	if not await enter("craft"):return false
	if not await dd_tap("NanoMap"):return false
	if not dd_ok(is_instance_valid(app.map_view) and app.map_view.visible,"The harbor notes open the local map"):return false
	await capture("08-harbor-map")
	await dd_close()
	return true

func run()->void:
	create_timer(100.0).timeout.connect(func():check(false,"Nanliao scene watchdog");finish())
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../work/verification-current/nanliao/gallery")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native renderer"):finish();return
	path = OS.get_environment("TEMP").path_join("nanliao-native-%d.json"%OS.get_process_id())
	settings_file = path.get_basename()+".cfg"
	app = preload("res://main.tscn").instantiate()
	app.settings_path=settings_file
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"南寮旅人",path)==OK,"Start isolated island"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	world.state.picnic=true
	world.state.board=true
	world.state.chapter_one.shipped=true
	world.state.chapter_one.watered=true
	var person:Dictionary=world.state.players[player_id]
	person.region="yingge"
	person.x=Transit.STATIONS.yingge.arrival.x
	person.y=Transit.STATIONS.yingge.arrival.y
	world.switch_region("yingge")
	app.playing=true
	app.menu.hide()
	app.hud.show()
	preload("res://scripts/wangan_opening_ui.gd").dismiss(app)
	refresh()
	await settle()
	await dd_clear_ribbon()
	for extent: Vector2i in [Vector2i(1024,640),Vector2i(1280,800)]:
		root.size=extent
		size_tag="%dx%d"%[extent.x,extent.y]
		app.sound.preferred_text_scale=3 if extent.x==1024 else 1
		app.view.reduced_motion=extent.x==1024
		app._apply_font_scale_tree()
		await settle()
		if not await dd_ride(Harbor.REGION,"00-from-yingge"):finish();return
		await capture("01-arrival")
		if not await play_day():finish();return
		world.switch_region(Regions.HOME)
		var saved := World.new()
		dd_ok(world.save() and saved.load_world(path) and saved.player_region(player_id)==Harbor.REGION,"World saves the completed season at Nanliao")
		if not await dd_ride("yingge","09-return-to-yingge"):finish();return
	finish()

func finish()->void:
	if not finished and is_instance_valid(world):world.switch_region(Regions.HOME)
	if not finished and not settings_file.is_empty() and FileAccess.file_exists(settings_file):DirAccess.remove_absolute(settings_file)
	if not finished:print("NANLIAO_KITE_SCENE checks=%d failures=%d"%[checks,failures])
	super.finish()
