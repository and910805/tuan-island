extends "res://tests/test_moon_supper_scene.gd"
## Ch 19 evening guests, native renderer. 秋 8 日 (day 35) 米露 and 小栗 are invited
## with real World actions (two actors, one guest each), the clock is staged by
## setting world.state.time and re-sending the local snapshot, and every pose is read
## through World.MOON_SUPPER_GUESTS.pose. The seated 米露 is opened with a real E.
const Guests=World.MOON_SUPPER_GUESTS
const IDS:=["milu","xiaoli"]
const OTHER:="moon_guest_two"
const EVENT_DAY:=35
const LATE_DAY:=38
var baseline:Dictionary={}

func at(day:int,hour:int,minute:int)->void:
	world.state.time=float(day)*World.WEATHER.DAY_SECONDS+float(hour*60+minute)
	refresh()

func pose(id:String)->Dictionary:
	return Guests.pose(app.session.snapshot,id,baseline[id])

func resident(id:String)->Vector2i:
	return World.Village.resident_cell(app.session.snapshot,id)

func act(token:String,extra:String)->bool:
	var table:=Table.table_cell(world.state)
	var result:Dictionary=world.act(token,"guests-"+size_tag+extra+token,Supper.ACTION,table,extra)
	return check(result.get("ok",false),"Invitation action "+extra+": "+str(result.get("message","")))

func invite(token:String,guest:String)->bool:
	var table:=Table.table_cell(world.state)
	var safe:=world.safe_arrival(Vector2(table)+Vector2(0.5,1.5),token)
	world.state.players[token].x=safe.x
	world.state.players[token].y=safe.y
	for extra:String in ["join","pick:"+Supper.CORRECT_PICK,"plate","gift:"+guest]:
		if not act(token,extra):return false
	return true

func valid_pose(id:String,entry:Dictionary)->bool:
	return check(entry.get("position") is Vector2 and entry.get("cell") is Vector2i and entry.get("facing") is Vector2i \
		and entry.get("walking") is bool and entry.get("at_table") is bool,"Pose contract for "+id)

func look_at_table()->void:
	app.view.camera=(Vector2(Table.table_cell(world.state))+HALF)*32.0-Vector2(root.size)/(2.0*app.view.view_zoom())
	app.view.queue_redraw()
	app.toast.hide()

func shot(name:String)->void:
	look_at_table()
	await capture(name)

func exercise_guests()->void:
	var table:=Vector2(Table.table_cell(world.state))+HALF
	at(EVENT_DAY,17,50)
	await settle()
	for id:String in IDS:
		baseline[id]=resident(id)
		check(pose(id).is_empty() and baseline[id]==World.Village.NPCS[id].cell,id+" keeps the normal daytime place before the evening")
	if not await open_point(baseline["milu"],"milu"):return
	var setup_line:=app.modal.find_child("MoonSupperEveningGreeting",true,false) as Label if is_instance_valid(app.modal) else null
	check(setup_line!=null and setup_line.text.contains("先去攤上挑一顆") and setup_line.text.contains("六點"),"E on daytime 米露 tells visitors where to go before the supper")
	await capture("09-afternoon-greeting")
	await key(KEY_ESCAPE)
	if is_instance_valid(app.modal):await key(KEY_ESCAPE)
	check(invite(player_id,"milu") and invite(OTHER,"xiaoli"),"米露 and 小栗 are invited through valid World actions")
	at(EVENT_DAY,17,50)
	for id:String in IDS:check(pose(id).is_empty(),id+" is still home at 17:50 after the invitation")

	# Dusk walk: one-minute samples must move continuously and report walking.
	var previous:={}
	var walked:={"milu":false,"xiaoli":false}
	var moved:={"milu":false,"xiaoli":false}
	for minute:int in range(3,16):
		at(EVENT_DAY,18,minute)
		for id:String in IDS:
			var entry:=pose(id)
			if not check(not entry.is_empty() and valid_pose(id,entry),id+" has an evening pose at 18:%02d"%minute):continue
			check(resident(id)==entry.cell,id+" resident_cell follows the pose cell")
			walked[id]=walked[id] or entry.walking
			if previous.has(id):
				var step:float=entry.position.distance_to(previous[id])
				moved[id]=moved[id] or step>0.01
				check(step<=3.0,id+" moves continuously, not teleporting (%.2f tiles/min)"%step)
			previous[id]=entry.position
	for id:String in IDS:check(walked[id] and moved[id],id+" visibly walks toward the table shortly after 18:00")
	at(EVENT_DAY,18,5)
	var start_draw:Dictionary=app.view.supper_poses.get("milu",{})
	if check(not start_draw.is_empty() and start_draw.get("walking",false),"米露's current walk reaches the renderer"):
		app.session.set_physics_process(true)
		await create_timer(1.2).timeout
		app.session.set_physics_process(false)
		var latest:Dictionary=app.view.supper_poses.get("milu",{})
		check(not latest.is_empty() and latest.get("position")==pose("milu").get("position") and start_draw.position!=latest.position,"The drawn position advances with the running host clock")
	await shot("10-dusk-walk")

	# Table: seated or standing near it; E opens the usual resident menu plus the greeting.
	at(EVENT_DAY,18,35)
	await settle()
	for id:String in IDS:
		var entry:=pose(id)
		if not valid_pose(id,entry):continue
		check(not entry.walking and (entry.at_table or entry.position.distance_to(table)<=4.0),id+" is settled at the table at 18:35")
	await shot("11-table")
	var milu:=pose("milu")
	if not milu.is_empty() and await open_point(milu.cell,"milu"):
		await settle()
		check(is_instance_valid(app.modal) and app.modal.find_child("MoonSupperEveningGreeting",true,false) is Label,"E on seated 米露 shows MoonSupperEveningGreeting")
		var greeting:=app.modal.find_child("MoonSupperEveningGreeting",true,false) as Label if is_instance_valid(app.modal) else null
		check(greeting!=null and not greeting.text.is_empty(),"The evening greeting has text")
		var usual:=false
		if is_instance_valid(app.modal):
			for node:Node in app.modal.find_children("*","Button",true,false):
				usual=usual or (node as Button).text.contains("交付這段委託")
		check(usual,"The existing resident interactions are still offered")
		await key(KEY_ESCAPE)
		if is_instance_valid(app.modal):await key(KEY_ESCAPE)
	at(EVENT_DAY,20,20)
	await shot("11-table-lit")

	# Return walk after the supper, then the ordinary day.
	var returning:={"milu":false,"xiaoli":false}
	for minute:int in range(5,16):
		at(EVENT_DAY,22,minute)
		for id:String in IDS:
			var entry:=pose(id)
			returning[id]=returning[id] or (not entry.is_empty() and entry.walking and not entry.at_table)
	for id:String in IDS:check(returning[id],id+" walks back home around 22:10")
	at(EVENT_DAY,22,6)
	await shot("12-return-walk")
	for stamp:Array in [[EVENT_DAY,22,35],[EVENT_DAY,23,50],[EVENT_DAY+1,8,30]]:
		at(stamp[0],stamp[1],stamp[2])
		for id:String in IDS:
			check(pose(id).is_empty() and resident(id)==baseline[id],"%s has the same daily place at day %d %02d:%02d"%[id,stamp[0],stamp[1],stamp[2]])
	at(EVENT_DAY,22,35)
	await settle()
	await shot("13-returned")

	# Private replay (after the public days) and a table without invitations: no roster.
	at(LATE_DAY,18,35)
	for id:String in IDS:check(pose(id).is_empty() and resident(id)==baseline[id],id+" is not rostered in a private replay")
	var kept:Variant=world.state.get(Supper.KEY,{})
	world.state.erase(Supper.KEY)
	at(EVENT_DAY,18,35)
	for id:String in IDS:check(pose(id).is_empty(),id+" is not rostered without an invitation")
	world.state[Supper.KEY]=kept

func run()->void:
	create_timer(90.0).timeout.connect(func():check(false,"Moon supper guests watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../work/verification-current/moon-supper-guests-native")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native renderer"):finish();return
	path=OS.get_environment("TEMP").path_join("moon-supper-guests-%d.json"%OS.get_process_id())
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"月宴賓客試玩",path)==OK,"Start isolated native game"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	world.state.picnic=true
	world.state.board=true
	world.add_player(OTHER,"同桌朋友")
	app.playing=true
	app.menu.hide()
	app.hud.show()
	preload("res://scripts/wangan_opening_ui.gd").dismiss(app)
	for extent:Vector2i in [Vector2i(1024,640),Vector2i(1280,800)]:
		root.size=extent
		size_tag="%dx%d"%[extent.x,extent.y]
		app.sound.preferred_text_scale=3 if extent.x==1024 else 1
		app._apply_font_scale_tree()
		app.view.reduced_motion=extent.x==1024
		world.state.erase(Supper.KEY)
		world.state.community={"table":Table.cell_key(Table.CANDIDATES[0])}
		var safe:=world.safe_arrival(Vector2(36.5,33.5),player_id)
		world.state.players[player_id].x=safe.x
		world.state.players[player_id].y=safe.y
		at(EVENT_DAY,17,50)
		preload("res://scripts/wangan_opening_ui.gd").dismiss(app)
		await settle()
		await exercise_guests()
	finish()

func finish()->void:
	if finished:return
	finished=true
	if is_instance_valid(app):app.session.shutdown()
	for suffix:String in ["",".bak",".writer-lock"]:
		if not path.is_empty() and FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("MOON_SUPPER_GUESTS_SCENE checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))
