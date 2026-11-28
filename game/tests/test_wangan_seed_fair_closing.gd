extends "res://tests/test_dadaocheng_street_scene.gd"
## Native acceptance for the optional 交換桌收市 closing scene of 望安・雨後換苗市.
## Run (graphical, not --headless):
##   Godot.exe --path game --script res://tests/test_wangan_seed_fair_closing.gd -- --village-art-preview --profile=isolated-regression [--capture-dir=<dir>]
## The actor never trades or takes signs: the scene must be reachable and must change no save or world state.

const Fair:=World.WANGAN_SEED_FAIR
const UI:=preload("res://scripts/wangan_seed_fair_ui.gd")
const BUTTON_WATCH:="SeedFairWatchClosing"
const STAGE_NAME:="SeedFairClosingStage"
const CAPTION_NAME:="SeedFairClosingCaption"
const BUTTON_PLAY:="SeedFairClosingPlay"
const BUTTON_SKIP:="SeedFairClosingSkip"
const BUTTON_BACK:="SeedFairClosingBack"
var before_record:="null"
var before_inventory:=""
var before_keys:=""
var before_counter:=-1

func time_of(year:int,day:int,minute:float) -> float:
	return float((year-1)*World.WEATHER.DAYS_PER_SEASON*4+day)*World.WEATHER.DAY_SECONDS+minute

func stage_time(year:int,day:int,minute:float) -> void:
	world.state.time=time_of(year,day,minute)
	refresh()
	await settle()

func modal_ok() -> bool:
	return is_instance_valid(app.modal) and app.modal.visible

func modal_node(id:String) -> Node:
	return app.modal.find_child(id,true,false) if modal_ok() else null

func visible_button(id:String) -> bool:
	var control:=button(id)
	return control!=null and control.is_visible_in_tree()

func stage_node() -> Control:
	return modal_node(STAGE_NAME) as Control

func stage_value(method:String,fallback:Variant) -> Variant:
	var stage:=stage_node()
	return stage.call(method) if stage!=null and stage.has_method(method) else fallback

func caption_text() -> String:
	var label:=modal_node(CAPTION_NAME) as Label
	return label.text if label!=null else "<missing caption>"

func actor_record() -> Dictionary:
	return world.state.players[player_id]

func snapshot_state() -> void:
	var own:=actor_record()
	before_record=JSON.stringify(own.get(Fair.KEY),"",true)
	before_inventory=JSON.stringify(own.get("inventory",{}),"",true)
	var keys:Array=own.keys()
	keys.sort()
	before_keys=JSON.stringify(keys)
	before_counter=int(app.session.counter)

func check_unchanged(label:String) -> void:
	var own:=actor_record()
	var keys:Array=own.keys()
	keys.sort()
	check(JSON.stringify(own.get(Fair.KEY),"",true)==before_record,"Closing scene leaves the fair record untouched "+label)
	check(JSON.stringify(own.get("inventory",{}),"",true)==before_inventory,"Closing scene leaves the inventory untouched "+label)
	check(JSON.stringify(keys)==before_keys,"Closing scene adds no player keys "+label)
	check(int(app.session.counter)==before_counter,"Closing scene sends no world command "+label)

func tap(id:String) -> bool:
	var control:=button(id)
	if not check(control!=null and control.is_visible_in_tree() and not control.disabled,"Visible, enabled control "+id):return false
	control.grab_focus()
	control.pressed.emit()
	await settle()
	refresh()
	await settle()
	return true

func enter_desk() -> bool:
	var cell:Vector2i=app.session.snapshot[Fair.VIEW_KEY].sites["desk"]
	if not await walk_to(cell):return false
	await key(KEY_E)
	return check(UI.is_open(app) and app.modal.get_meta("seed_fair_role","")=="desk","World E opens the desk page")

func hooks(year:int) -> void:
	check(Fair.FINALE_MINUTE==1050,"Finale starts at 17:30")
	check(not Fair.finale(time_of(year,Fair.OPEN_DAY,1049.0)),"No finale at 17:29")
	check(Fair.finale(time_of(year,Fair.OPEN_DAY,1050.0)),"Finale at 17:30")
	check(Fair.finale(time_of(year,Fair.OPEN_DAY,1079.0)),"Finale at 17:59")
	check(not Fair.finale(time_of(year,Fair.OPEN_DAY,1080.0)),"No finale at 18:00")
	check(not Fair.finale(time_of(year,Fair.INVITE_DAY,1060.0)),"No finale on the invitation day")
	check(not Fair.finale(time_of(year,20,1060.0)),"No finale outside the fair")
	check(UI.CLOSING_BEATS.size()==2 and UI.CLOSING_BEATS[0].size()==3 and UI.CLOSING_BEATS[1].size()==3,"Closing script is 2 variants x 3 beats")
	check(not str(UI.CLOSING_TITLE).is_empty(),"Closing scene has a title")
	for beat in 3:
		check(not UI.closing_caption(1,beat).is_empty() and UI.closing_caption(1,beat)!=UI.closing_caption(2,beat),"Odd and even years word beat %d differently"%beat)
		check(UI.closing_caption(1,beat)==UI.closing_caption(3,beat) and UI.closing_caption(2,beat)==UI.closing_caption(4,beat),"Wording alternates by year parity at beat %d"%beat)

func closing_flow(year:int) -> bool:
	hooks(year)
	await stage_time(year,Fair.OPEN_DAY,1049.0)
	if not await enter_desk():return false
	check(not visible_button(BUTTON_WATCH) and modal_node(BUTTON_WATCH)==null,"17:29 desk page has no closing button")
	snapshot_state()
	# 17:30 appears while the page stays open
	await stage_time(year,Fair.OPEN_DAY,1050.0)
	check(UI.is_open(app) and visible_button(BUTTON_WATCH),"17:30 adds the closing button to the open desk page")
	# a table the actor is far from still offers it (not-near branch)
	await dd_close()
	UI.open(app,"root")
	refresh()
	await settle()
	check(UI.is_open(app) and visible_button(BUTTON_WATCH),"A far table offers the closing scene too")
	await dd_close()
	if not await enter_desk():return false
	check(visible_button(BUTTON_WATCH),"Desk page offers the closing scene at 17:30")
	check(int(app.session.counter)==before_counter,"Showing the button sends no command")
	# open the scene
	if not await tap(BUTTON_WATCH):return false
	check(app.modal.get_meta("seed_fair_closing",false)==true,"Modal meta marks the closing page")
	var stage:=stage_node()
	if not check(stage!=null,"Closing stage exists"):return false
	var stage_id:=stage.get_instance_id()
	check(not bool(stage_value("is_playing",true)) and not bool(stage_value("is_finished",true)),"No auto-play before Play")
	check(caption_text()==UI.closing_caption(year,0),"Caption starts at beat 0 for year %d"%year)
	check(visible_button(BUTTON_PLAY) and visible_button(BUTTON_BACK) and not visible_button(BUTTON_SKIP),"Play and Back are shown, Skip is hidden before Play")
	await dd_page_fit("closing page beat 0")
	await capture("seed-fair-closing-0")
	# play
	if not await tap(BUTTON_PLAY):return false
	check(bool(stage_value("is_playing",false)),"Play starts the scene")
	check(visible_button(BUTTON_SKIP),"Skip is shown while playing")
	var wait:=float(stage.get("beat_seconds"))+0.6
	await create_timer(wait).timeout
	refresh()
	await settle()
	check(is_instance_valid(stage) and stage.get_instance_id()==stage_id and int(stage_value("beat_index",-1))>=1,"Scene advances past beat 0 by itself")
	var beat:=int(stage_value("beat_index",-1))
	if beat==1:
		check(caption_text()==UI.closing_caption(year,1),"Caption follows beat 1")
		await capture("seed-fair-closing-1")
	# skip
	if visible_button(BUTTON_SKIP):
		if not await tap(BUTTON_SKIP):return false
	check(int(stage_value("beat_index",-1))==2 and bool(stage_value("is_finished",false)) and not bool(stage_value("is_playing",true)),"Skip shows the final beat and finishes")
	check(not visible_button(BUTTON_SKIP),"Skip is hidden once finished")
	check(caption_text()==UI.closing_caption(year,2),"Caption shows the final beat")
	await dd_page_fit("closing page beat 2")
	await capture("seed-fair-closing-2")
	# replay, then prove time and the page are not disturbed
	if not await tap(BUTTON_PLAY):return false
	check(bool(stage_value("is_playing",false)) and int(stage_value("beat_index",-1))==0,"Replay restarts from beat 0")
	check(caption_text()==UI.closing_caption(year,0),"Replay caption returns to beat 0")
	var time_before:=float(world.state.time)
	check(world.step(10.0,true),"World keeps stepping during playback")
	refresh()
	await settle()
	check(float(world.state.time)>time_before,"Island time is not frozen by the scene")
	var same:=stage_node()
	check(same!=null and same.get_instance_id()==stage_id,"Snapshot refresh does not rebuild the closing page")
	check(bool(stage_value("is_playing",false)) or bool(stage_value("is_finished",false)),"Playback continues after a snapshot refresh")
	check(app.modal.get_meta("seed_fair_closing",false)==true,"Still on the closing page after refresh")
	if visible_button(BUTTON_SKIP):
		if not await tap(BUTTON_SKIP):return false
	check_unchanged("after play, skip and replay")
	# back
	if not await tap(BUTTON_BACK):return false
	check(modal_node(STAGE_NAME)==null and not bool(app.modal.get_meta("seed_fair_closing",false)),"Back removes the stage and clears the closing meta")
	check(UI.is_open(app) and visible_button(BUTTON_WATCH),"Back returns to the normal page with the closing button")
	# reduced motion
	app.sound.reduced_motion=true
	if not await tap(BUTTON_WATCH):
		app.sound.reduced_motion=false
		return false
	var calm:=stage_node()
	if check(calm!=null,"Closing stage exists under reduced motion"):
		check(bool(calm.get("reduced_motion")),"Stage honours reduced motion")
		var play:=button(BUTTON_PLAY)
		check(play!=null and play.text.contains("靜態"),"Play button announces the static ending")
		check(not bool(stage_value("is_playing",true)),"Reduced motion still needs an explicit action")
		if await tap(BUTTON_PLAY):
			check(int(stage_value("beat_index",-1))==2 and not bool(stage_value("is_playing",true)) and bool(stage_value("is_finished",false)),"Reduced motion shows the final beat at once")
			check(caption_text()==UI.closing_caption(year,2),"Reduced motion caption is the final beat")
		await capture("seed-fair-closing-reduced")
	app.sound.reduced_motion=false
	if not await tap(BUTTON_BACK):return false
	check(modal_node(STAGE_NAME)==null,"Back leaves the reduced-motion scene")
	check_unchanged("after reduced motion")
	# 18:00 closes the market
	await dd_close()
	await stage_time(year,Fair.OPEN_DAY,1080.0)
	await key(KEY_E)
	check(modal_node(BUTTON_WATCH)==null,"No closing button at 18:00")
	await dd_close()
	check(not modal_ok(),"Navigation still closes the page after 18:00")
	check_unchanged("at the end of the fair")
	return true

func run() -> void:
	create_timer(240.0).timeout.connect(func():check(false,"Seed fair closing watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../work/verification-current/wangan-seed-fair-closing/native")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native renderer"):finish();return
	path=OS.get_environment("TEMP").path_join("seed-fair-closing-%d.json"%OS.get_process_id())
	app=preload("res://main.tscn").instantiate()
	app.settings_path=path+".cfg"
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"收市旅人",path)==OK,"Start isolated test island"):finish();return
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
		if not await closing_flow(year):break
		if modal_ok():await dd_close()
	finish()

func finish() -> void:
	if not finished:print("WANGAN_SEED_FAIR_CLOSING checks=%d failures=%d"%[checks,failures])
	super.finish()
