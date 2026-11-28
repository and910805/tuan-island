extends "res://tests/test_spring_garden_scene.gd"
## Real Windows graphical flow for 北門・鹽田鏡夜 (Salt Mirror Night).
## Run (normal window, no --headless):
##   Godot.exe --path game --script res://tests/test_salt_mirror_night_scene.gd -- [--capture-dir=<dir>]
##
## PRESET (written into state, not played): isolated host save in %TEMP%; the fixture actor is the
## local player, region beimen, state.salt_pan.players[actor] = SaltPan.RECORD + intro=true, raked=1;
## state.time (a sunny day, then a rainy day, both at 16:45 = 1005); picnic/board flags.
## REALLY EXERCISED: World.move_player routes from the shed to each pool cell, the real E key,
## the named buttons (SaltMirrorLink/Join/Adjust_*/Watch/Claim), the session perform path, the
## running world clock for the 5 minute settle, the keepsake in the backpack and as furniture.
## Matrix: 1024x640 @125% text + reduced motion, 1280x800 normal; each with a sunny (shared outdoor
## pools) and a rainy (private shed model) run.
const Mirror=World.SALT_MIRROR
const Venue=World.SALT_MIRROR_VENUE
const SaltPan=World.SALT_PAN
const UI=preload("res://scripts/salt_mirror_night_ui.gd")
const SOLVE:=[[0,"up"],[1,"down"],[2,"up"]]
var capture_frames:=false
var mode:=""
var request:=0

func ok(condition:bool,message:String)->bool:
	return check(condition,message+" ["+mode+"]")

func capture(name:String)->void:
	if capture_frames:
		await super.capture(name)
	else:
		app._layout_preview()
		await settle()

func mirror()->Dictionary:
	return app.session.snapshot.get(Mirror.VIEW_KEY,{})

func bag()->Dictionary:
	return world.state.players[player_id].inventory

func shown(id:String)->bool:
	var control:=button(id)
	return control!=null and control.is_visible_in_tree()

func tap(id:String)->bool:
	var control:=button(id)
	if not ok(control!=null and control.is_visible_in_tree() and not control.disabled,"Visible, enabled control "+id):return false
	control.grab_focus()
	control.pressed.emit()
	await settle()
	refresh()
	await settle()
	return true

## The page is the salt mirror layout, inside the window, every label and button whole.
func page(label:String)->void:
	if not ok(is_instance_valid(app.modal) and str(app.modal.get_meta("life_modal_layout",""))==UI.LAYOUT,"Salt mirror page is open ("+label+")"):return
	app._layout_preview()
	await settle()
	var modal:Control=app.modal
	ok(root.get_visible_rect().encloses(modal.get_global_rect()),"Page fits the window ("+label+")")
	ok(modal.find_child(UI.SCENE,true,false)!=null,"Night scene is drawn ("+label+")")
	for node in modal.find_children("*","Label",true,false):
		var text:=node as Label
		if text.is_visible_in_tree():
			ok(modal.get_global_rect().grow(0.5).encloses(text.get_global_rect()) and text.get_visible_line_count()>=text.get_line_count(),"Label whole inside the page: "+text.text+" ("+label+")")
	for node in modal.find_children("*","Button",true,false):
		var control:=node as Button
		if control.is_visible_in_tree():
			ok(modal.get_global_rect().grow(0.5).encloses(control.get_global_rect()),"Button whole inside the page: "+control.text+" ("+label+")")

func close_page()->void:
	if is_instance_valid(app.modal):
		await key(KEY_ESCAPE)
	ok(not is_instance_valid(app.modal) or not app.modal.visible,"Escape closes the page")

# ------------------------------------------------------------------ world --

func day_time(want_rain:bool)->float:
	for day in 14:
		var time:=float(day)*World.WEATHER.DAY_SECONDS+1005.0
		var rains:=SaltPan.raining(time)
		if rains==want_rain and (want_rain or World.WEATHER.outdoor_id(float(day))=="sunny"):return time
	return -1.0

func seed_run(time:float)->void:
	if is_instance_valid(app.modal):app._close_modal()
	world.state.erase(Mirror.KEY)
	var person:Dictionary=world.state.players[player_id]
	person.inventory.erase(Mirror.KEEPSAKE)
	var record:Dictionary=SaltPan.RECORD.duplicate(true)
	record.intro=true
	record.raked=1
	world.state.salt_pan.players[player_id]=record
	person.region=SaltPan.REGION
	world.state.time=time
	world.switch_region(SaltPan.REGION)
	var safe:=world.safe_arrival(SaltPan.ARRIVAL,player_id)
	person.x=safe.x
	person.y=safe.y
	refresh()
	await settle()
	var me:String=app.session.own_id
	if app.view.goals.has(me):
		app.view.starts[me]=app.view.goals[me]
		app.view.display_positions[me]=app.view.goals[me]
	var ribbon:Node=app.hud.get_node_or_null("TravelArrival")
	if ribbon!=null:
		app.hud.remove_child(ribbon)
		ribbon.queue_free()
	app.toast.hide()
	await settle()

## Standing cells inside the world's reach whose own interaction focus is `focus`.
func focus_cells(site:Vector2i,focus:String)->Array:
	var center:=Vector2(site)+HALF
	var found:Array=[]
	for dx in range(-3,4):
		for dy in range(-3,4):
			var cell:=site+Vector2i(dx,dy)
			var at:=Vector2(cell)+HALF
			if at.distance_to(center)>Venue.REACH-0.2 or not world.can_stand(at):continue
			var seen:String=app.view.salt_focus(at)
			if seen==focus:found.append(cell)
	found.sort_custom(func(a:Vector2i,b:Vector2i)->bool:
		return absf((Vector2(a)+HALF).distance_to(center)-1.5)<absf((Vector2(b)+HALF).distance_to(center)-1.5))
	return found

## The E prompt for `focus` is really drawn, whole inside the window and clear of the marker.
func label_visible(focus:String,site:Vector2i,keep_clear:bool)->bool:
	app.view.camera=(Vector2(site)+HALF)*32-Vector2(root.size)/(2.0*app.view.view_zoom())
	app.view.queue_redraw()
	app.toast.hide()
	await create_timer(0.15).timeout
	var scale:float=app.view.view_zoom()
	var screen_box:=Rect2(Vector2.ZERO,Vector2(root.size)/scale)
	var tile:=Rect2(app.view.screen(Vector2(site)),Vector2(32,32))
	var drawn:=false
	for entry:Dictionary in app.view.world_label_placements(screen_box):
		if entry.id!=focus:continue
		drawn=true
		ok(screen_box.encloses(entry.rect),"Prompt for "+focus+" is inside the window")
		if keep_clear:ok(not tile.intersects(entry.rect),"Prompt keeps the "+focus+" marker visible")
	return ok(drawn,"A visible interaction prompt is drawn for "+focus)

## Real movement from wherever the actor stands to a cell that focuses `focus`, within reach.
func reach(site:Vector2i,focus:String,keep_clear:bool)->bool:
	world.switch_region(world.player_region(player_id))
	refresh()
	await settle()
	var cells:=focus_cells(site,focus)
	if not ok(not cells.is_empty(),"A standable cell focuses "+focus+" within reach"):return false
	for cell:Vector2i in cells:
		if route_to(cell).is_empty():continue
		if not await walk_to(cell):return false
		if app.view.interaction_focus()==focus and point().distance_to(Vector2(site)+HALF)<=Venue.REACH:
			return await label_visible(focus,site,keep_clear)
	return ok(false,"Walking reaches the prompt for "+focus)

func open_shed()->bool:
	if not await reach(Venue.SHED,"salt:worker",false):return false
	await key(KEY_E)
	if not await tap("SaltMirrorLink"):return false
	return ok(int(app.modal.get_meta(UI.STATION,-9))==-1,"The shed page is station -1")

func open_pool(index:int)->bool:
	var site:Vector2i=Venue.POOLS[index]
	if not await reach(site,Venue.PREFIX+str(index),true):return false
	await key(KEY_E)
	if not ok(is_instance_valid(app.modal) and int(app.modal.get_meta(UI.STATION,-9))==index,"E opens the page of pool "+str(index+1)):return false
	return true

func wait_minutes(since:float)->bool:
	var before:=float(world.state.time)
	var real:=Time.get_ticks_msec()
	var until:=real+25000
	app.session.set_physics_process(true)
	while float(world.state.time)<since+float(Mirror.SETTLE_MINUTES)+0.05 and Time.get_ticks_msec()<until:await process_frame
	app.session.set_physics_process(false)
	refresh()
	await settle()
	var gone:=float(world.state.time)-before
	print("NOTE %s world clock advanced %.2f minutes in %.1f s"%[mode,gone,float(Time.get_ticks_msec()-real)/1000.0])
	return ok(float(world.state.time)>=since+float(Mirror.SETTLE_MINUTES) and mirror().get("stage","")=="ready","Five world minutes later the water is still (stage "+str(mirror().get("stage",""))+")")

# ---------------------------------------------------------------- flows --

func adjust_pool(index:int,dir:String)->bool:
	for step in 2:
		if not await tap("SaltMirrorAdjust_%d_%s"%[index,dir]):return false
	var want:int=int(Mirror.START_LEVELS[index])+(2 if dir=="up" else -2)
	return ok(int((mirror().get("levels",[]) as Array)[index])==want,"Pool "+str(index+1)+" is at "+str(want))

func watch_and_claim(shot_prefix:String)->bool:
	if not await open_shed():return false
	if not ok(shown("SaltMirrorWatch") and not shown("SaltMirrorClaim"),"Watch is offered, claim is not yet"):return false
	if not await tap("SaltMirrorWatch"):return false
	var memory:=app.modal.find_child("SaltMirrorMemory",true,false) as Control
	ok(mirror().get("stage","")=="watched" and bool(mirror().get("earned",false)),"Watching earns the keepsake")
	ok(memory!=null and memory.is_visible_in_tree(),"The memory is displayed after watching")
	await page("memory")
	await capture(shot_prefix+"-memory")
	if not await tap("SaltMirrorClaim"):return false
	ok(bool(mirror().get("claimed",false)) and int(bag().get(Mirror.KEEPSAKE,0))==1,"The mirror tray is in the backpack once")
	ok(not shown("SaltMirrorClaim"),"Claim is gone after claiming")
	await page("claimed")
	await capture(shot_prefix+"-claim")
	await close_page()
	return true

func furniture(name:String)->bool:
	var person:Dictionary=world.state.players[player_id]
	person.region=World.REGIONS.HOME
	world.switch_region(World.REGIONS.HOME)
	var cell:=Vector2i(-1,-1)
	for probe in 40:
		var c:=Vector2i(50+probe%4,22+probe/4)
		if not world.blocked(c) and not world.state.objects.has(World.key(c)) and not world.state.objects.has(World.key(c+Vector2i.RIGHT)):
			cell=c
			break
	if not ok(cell.x>=0,"A free home cell for the tray"):return false
	person.x=cell.x+1.5
	person.y=cell.y+0.5
	request+=1
	var built:=world.act(player_id,"sm-%d"%request,"build",cell,Mirror.KEEPSAKE)
	if not ok(built.get("ok")==true and str(world.state.objects.get(World.key(cell),{}).get("type",""))==Mirror.KEEPSAKE and int(bag().get(Mirror.KEEPSAKE,0))==0,"The tray is placed as furniture: "+str(built.get("message",""))):return false
	refresh()
	await settle()
	app.view.camera=(Vector2(cell)+HALF)*32-Vector2(root.size)/(2.0*app.view.view_zoom())
	app.view.queue_redraw()
	await capture(name)
	request+=1
	var removed:=world.act(player_id,"sm-%d"%request,"remove",cell,"")
	return ok(removed.get("ok")==true and int(bag().get(Mirror.KEEPSAKE,0))==1 and not world.state.objects.has(World.key(cell)),"Removing the tray refunds it once: "+str(removed.get("message","")))

func sunny()->void:
	mode=size_tag+" sunny"
	var time:=day_time(false)
	if not ok(time>=0.0,"The calendar has a sunny day"):return
	print("NOTE %s day %d season %s"%[mode,int(World.WEATHER.day_index(time))+1,World.WEATHER.season_label(time)])
	await seed_run(time)
	ok(not SaltPan.raining(world.state.time) and bool(mirror().get("available",false)) and not bool(mirror().get("model",true)),"Sunny day: shared pools, experienced actor")
	# Shed: link, join.
	if not await reach(Venue.SHED,"salt:worker",false):return
	await capture("01-outdoor")
	await key(KEY_E)
	if not await tap("SaltMirrorLink"):return
	await page("join")
	ok(shown("SaltMirrorJoin") and not shown("SaltMirrorWatch") and not shown("SaltMirrorClaim"),"Only join is offered at first")
	if not await tap("SaltMirrorJoin"):return
	ok(bool(mirror().get("joined",false)) and mirror().get("stage","")=="tuning","Joining starts the tuning")
	ok(not shown("SaltMirrorAdjust_0_up"),"The shed does not offer outdoor adjustments on a sunny day")
	ok(Venue.points(app.view.data).size()==Venue.POOLS.size(),"Three pool marks appear on the map after joining")
	await page("joined")
	await capture("02-join")
	await close_page()
	# Pools: each is walked to from where the previous one left the actor.
	for step in SOLVE.size():
		var index:int=SOLVE[step][0]
		var dir:String=SOLVE[step][1]
		if not await open_pool(index):return
		if index==0:await capture("03-pool-marker")
		ok(not shown("SaltMirrorAdjust_%d_up"%((index+1)%3)),"Only this pool's gate is offered")
		if not await adjust_pool(index,dir):return
		await page("pool %d"%(index+1))
		if index==1:await capture("04-pool-adjust")
		await close_page()
	var levels:Array=mirror().get("levels",[])
	ok(levels==Mirror.TARGETS and mirror().get("stage","")=="settling" and int(mirror().get("minutes",0))==Mirror.SETTLE_MINUTES,"All three pools match and the water settles for five minutes")
	var since:=ceilf(float(world.state.time))
	# Back at the shed: too early.
	if not await open_shed():return
	ok(not shown("SaltMirrorWatch") and not shown("SaltMirrorClaim"),"No watch button while settling")
	var memory_early:=app.modal.find_child("SaltMirrorMemory",true,false) as Control
	ok(memory_early!=null and not memory_early.is_visible_in_tree(),"The memory stays hidden before the watch")
	await page("settling")
	await capture("05-settling")
	await close_page()
	if not await wait_minutes(since):return
	if not await watch_and_claim("06"):return
	await furniture("08-furniture")
	var record:Dictionary=world.state.get(Mirror.KEY,{})
	ok(record.has("shared") and not record.has("models"),"Sunny play used the shared outdoor pools only")

func rainy()->void:
	mode=size_tag+" rainy"
	var time:=day_time(true)
	if not ok(time>=0.0,"The calendar has a rainy day"):return
	print("NOTE %s day %d season %s"%[mode,int(World.WEATHER.day_index(time))+1,World.WEATHER.season_label(time)])
	await seed_run(time)
	ok(SaltPan.raining(world.state.time) and bool(mirror().get("model",false)),"Rainy day: private shed model")
	if not await open_shed():return
	if not await tap("SaltMirrorJoin"):return
	ok(bool(mirror().get("joined",false)),"Joined the private model")
	ok(Venue.points(app.view.data).is_empty(),"No outdoor pool marks in the rain")
	for step in SOLVE.size():
		var index:int=SOLVE[step][0]
		if not await adjust_pool(index,SOLVE[step][1]):return
	ok((mirror().get("levels",[]) as Array)==Mirror.TARGETS and mirror().get("stage","")=="settling","The model is balanced and settling")
	await page("model")
	await capture("09-rain-model")
	await close_page()
	var since:=ceilf(float(world.state.time))
	if not await wait_minutes(since):return
	if not await watch_and_claim("10-rain"):return
	var record:Dictionary=world.state.get(Mirror.KEY,{})
	ok(record.has("models") and (record.models as Dictionary).has(player_id) and not record.has("shared"),"Rain play used the private model only")

func run()->void:
	create_timer(170.0).timeout.connect(func():check(false,"Salt mirror native watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	capture_frames=not output.is_empty()
	if capture_frames:DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native renderer"):finish();return
	path=OS.get_environment("TEMP").path_join("salt-mirror-native-%d.json"%OS.get_process_id())
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"鏡夜試玩",path)==OK,"Start isolated Windows game"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	world.state.picnic=true
	world.state.board=true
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
		await sunny()
		if is_instance_valid(app.modal):await key(KEY_ESCAPE)
		await rainy()
		if is_instance_valid(app.modal):await key(KEY_ESCAPE)
	finish()

func finish()->void:
	if finished:return
	finished=true
	if is_instance_valid(app):app.session.shutdown()
	for suffix:String in ["",".bak",".writer-lock"]:
		if not path.is_empty() and FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("SALT_MIRROR_SCENE checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))
