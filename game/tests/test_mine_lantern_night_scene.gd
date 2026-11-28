extends "res://tests/test_spring_garden_scene.gd"
## Real Windows graphical flow for the mine lantern night (own_mine_lantern_night), same harness as
## test_salt_mirror_night_scene.gd. Run (normal window, no --headless):
##   Godot.exe --path game --script res://tests/test_mine_lantern_night_scene.gd -- [--capture-dir=<dir>]
##
## PRESET (written into state, not played): isolated host save in %TEMP%; the fixture actor is the
## local player in ORE_ROUTE.REGION; state.ore_route.players[actor] = one finished transport
## (total=1, so the app's nearest points are active after the first transport); state.time = day 1
## 18:30 (1110); picnic/board flags; the actor stands next to the load platform.
## REALLY EXERCISED: World.move_player to every station cell (exact cells of
## World.MINE_LANTERN_VENUE.CELLS), the real E key, buttons MineLanternJoin, MineLanternHang0/1/2,
## MineLanternSwitch0_left, MineLanternSwitch1_right, MineLanternSend, MineLanternUnload,
## MineLanternClaim through the session perform path, stages idle/preparing/ready/rolling/arrived/
## unloaded, the memory shown after unloading, exactly one keepsake in the backpack, built at home.
## TIME: NOT written. The 8 world minutes are waited out by letting the running session tick the real
## world clock (physics process on, measured and printed as NOTE); the roll to the platform likewise.
## Matrix: 1024x640 @125%+ text + reduced motion, 1280x800 regular. --capture-dir=<dir> saves PNGs.
const Mine=World.MINE_LANTERN
const Venue=World.MINE_LANTERN_VENUE
const Route=World.ORE_ROUTE
const START_TIME:=1110.0
const NAMES:=["board","lamp0","lamp1","lamp2","switch0","switch1","platform"]
var capture_frames:=false
var mode:=""
var request:=0
var ui:Variant=null

func ok(condition:bool,message:String)->bool:
	return check(condition,message+" ["+mode+"]")

func capture(name:String)->void:
	if capture_frames:
		await super.capture(mode.replace(" ","_")+"_"+name)
	else:
		app._layout_preview()
		await settle()

func lantern()->Dictionary:
	return app.session.snapshot.get(Mine.VIEW_KEY,{})

func stage()->String:
	return str(lantern().get("stage",""))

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

## Exact venue cell of a station name (CELLS may be keyed by name or listed in NAMES order).
func cell(name:String)->Vector2i:
	var cells:Variant=Venue.CELLS
	if cells is Dictionary:return Vector2i((cells as Dictionary)[name])
	return Vector2i((cells as Array)[NAMES.find(name)])

func page(label:String)->void:
	if not ok(is_instance_valid(app.modal) and app.modal.visible,"Lantern page is open ("+label+")"):return
	if ui!=null:ok(str(app.modal.get_meta("life_modal_layout",""))==str(ui.LAYOUT),"Mine lantern layout ("+label+")")
	app._layout_preview()
	await settle()
	var modal:Control=app.modal
	ok(root.get_visible_rect().encloses(modal.get_global_rect()),"Page fits the window ("+label+")")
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

func seed_run()->void:
	if is_instance_valid(app.modal):app._close_modal()
	world.state.erase(Mine.KEY)
	var person:Dictionary=world.state.players[player_id]
	person.inventory.erase(Mine.KEEPSAKE)
	# PRESET: one finished transport, so the nearest points are active.
	world.state[Route.STATE_KEY]={"players":{player_id:{"stage":0,"day":Route.today(world.state),"count":1,"total":1}}}
	world.state.time=START_TIME
	person.region=Route.REGION
	world.switch_region(Route.REGION)
	var start:=Vector2.ZERO
	for offset:Vector2i in [Vector2i.ZERO]+OFFSETS:
		var at:=Vector2(Route.STOPS[0]+offset)+HALF
		if world.can_stand(at):
			start=at
			break
	person.x=start.x
	person.y=start.y
	refresh()
	await settle()
	ok(Route.total(world.state,player_id)>0,"Seed: first transport delivered")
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

## Real walking to a cell whose interaction focus is PREFIX+name, then true if the prompt is on screen.
func reach(name:String)->bool:
	var site:=cell(name)
	var focus:String=Venue.PREFIX+name
	world.switch_region(world.player_region(player_id))
	refresh()
	await settle()
	var center:=Vector2(site)+HALF
	var tried:Array=[]
	for dx in range(-3,4):
		for dy in range(-3,4):
			var c:=site+Vector2i(dx,dy)
			if world.can_stand(Vector2(c)+HALF) and Vector2(c)+HALF!=center:tried.append(c)
	tried.sort_custom(func(a:Vector2i,b:Vector2i)->bool:
		return (Vector2(a)+HALF).distance_to(center)<(Vector2(b)+HALF).distance_to(center))
	tried.push_front(site)
	for c:Vector2i in tried:
		if not world.can_stand(Vector2(c)+HALF) or route_to(c).is_empty():continue
		if not await walk_to(c):return false
		if app.view.interaction_focus()==focus:
			app.view.camera=center*32-Vector2(root.size)/(2.0*app.view.view_zoom())
			app.view.queue_redraw()
			app.toast.hide()
			await create_timer(0.15).timeout
			var scale:float=app.view.view_zoom()
			var screen_box:=Rect2(Vector2.ZERO,Vector2(root.size)/scale)
			var drawn:=false
			for entry:Dictionary in app.view.world_label_placements(screen_box):
				if entry.id!=focus:continue
				drawn=true
				ok(screen_box.encloses(entry.rect),"Prompt for "+focus+" is inside the window")
			return ok(drawn,"A visible interaction prompt is drawn for "+focus)
	return ok(false,"Walking reaches the prompt for "+focus)

func station(name:String,action:String)->bool:
	if not await reach(name):return false
	await key(KEY_E)
	if not ok(is_instance_valid(app.modal) and app.modal.visible,"E opens the "+name+" page"):return false
	if action.is_empty():return true
	return await tap(action)

## Let the running session tick the real world clock until `until` (world minutes) or stage `want`.
func tick_until(until:float,want:String,limit_s:float)->bool:
	var before:=float(world.state.time)
	var real:=Time.get_ticks_msec()
	var deadline:=real+int(limit_s*1000.0)
	app.session.set_physics_process(true)
	while (float(world.state.time)<until or (not want.is_empty() and stage()!=want)) and Time.get_ticks_msec()<deadline:
		await process_frame
		if int(Time.get_ticks_msec()-real)%500<20:refresh()
	app.session.set_physics_process(false)
	refresh()
	await settle()
	var gone:=float(world.state.time)-before
	print("NOTE %s REAL world clock advanced %.2f minutes in %.1f s (no time written)"%[mode,gone,float(Time.get_ticks_msec()-real)/1000.0])
	return ok(float(world.state.time)>=until and (want.is_empty() or stage()==want),"Clock reached %.1f, stage %s (now %s)"%[until,want,stage()])

func furniture(name:String)->bool:
	var person:Dictionary=world.state.players[player_id]
	person.region=World.REGIONS.HOME
	world.switch_region(World.REGIONS.HOME)
	var spot:=Vector2i(-1,-1)
	for probe in 40:
		var c:=Vector2i(50+probe%4,22+probe/4)
		if not world.blocked(c) and not world.state.objects.has(World.key(c)) and not world.state.objects.has(World.key(c+Vector2i.RIGHT)):
			spot=c
			break
	if not ok(spot.x>=0,"A free home cell for the lamp"):return false
	person.x=spot.x+1.5
	person.y=spot.y+0.5
	request+=1
	var built:=world.act(player_id,"ml-%d"%request,"build",spot,Mine.KEEPSAKE)
	if not ok(built.get("ok")==true and str(world.state.objects.get(World.key(spot),{}).get("type",""))==Mine.KEEPSAKE and int(bag().get(Mine.KEEPSAKE,0))==0,"The rail desk lamp is built at home: "+str(built.get("message",""))):return false
	refresh()
	await settle()
	app.view.camera=(Vector2(spot)+HALF)*32-Vector2(root.size)/(2.0*app.view.view_zoom())
	app.view.queue_redraw()
	await capture(name)
	request+=1
	var removed:=world.act(player_id,"ml-%d"%request,"remove",spot,"")
	return ok(removed.get("ok")==true and int(bag().get(Mine.KEEPSAKE,0))==1 and not world.state.objects.has(World.key(spot)),"Removing the lamp refunds it once: "+str(removed.get("message","")))

func flow()->void:
	mode=size_tag+(" reduced" if app.view.reduced_motion else " regular")
	await seed_run()
	ok(stage()=="idle",'Stage is "idle" after the first transport (%s)'%stage())
	# Board: join.
	if not await station("board",""):return
	ok(shown("MineLanternJoin"),"Join is offered at the board")
	await page("board")
	await capture("01-board")
	if not await tap("MineLanternJoin"):return
	ok(stage()=="preparing",'Joining sets stage "preparing" (%s)'%stage())
	await page("joined")
	await close_page()
	# Lamps and switches.
	for index in 3:
		if not await station("lamp%d"%index,"MineLanternHang%d"%index):return
		await page("lamp %d"%index)
		if index==1:await capture("02-lamp")
		await close_page()
	if not await station("switch0","MineLanternSwitch0_left"):return
	await close_page()
	if not await station("switch1","MineLanternSwitch1_right"):return
	await page("switches")
	await capture("03-switches")
	await close_page()
	if not ok(stage()=="ready",'All three lamps and the two switches are ready (%s)'%stage()):return
	if not await station("platform",""):return
	ok(not shown("MineLanternUnload"),"Unloading is unavailable before dispatch")
	await close_page()
	if not await station("board","MineLanternSend"):return
	if not ok(stage()=="rolling",'Sending sets "rolling" (%s)'%stage()):return
	var launched_at:=float(world.state.time)
	if not await tick_until(launched_at+3.0,"rolling",10.0):return
	await page("rolling")
	await capture("04-rolling")
	await close_page()
	if not await tick_until(0.0,"arrived",20.0):return
	ok(stage()=="arrived",'Stage "arrived" (%s)'%stage())
	if not await station("platform","MineLanternUnload"):return
	ok(stage()=="unloaded",'Unloading sets "unloaded" (%s)'%stage())
	var memory:=app.modal.find_child("MineLanternMemory",true,false) as Control if is_instance_valid(app.modal) else null
	ok(memory!=null and memory.is_visible_in_tree(),"The memory is shown after unloading")
	await page("memory")
	await capture("05-memory")
	if not await tap("MineLanternClaim"):return
	ok(int(bag().get(Mine.KEEPSAKE,0))==1,"Exactly one rail desk lamp in the backpack")
	ok(not shown("MineLanternClaim"),"Claim is gone after claiming")
	await page("claimed")
	await capture("06-claim")
	await close_page()
	await furniture("07-furniture")

func run()->void:
	create_timer(165.0).timeout.connect(func():check(false,"Mine lantern native watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	capture_frames=not output.is_empty()
	if capture_frames:DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native renderer"):finish();return
	if ResourceLoader.exists("res://scripts/mine_lantern_night_ui.gd"):ui=load("res://scripts/mine_lantern_night_ui.gd")
	path=OS.get_environment("TEMP").path_join("mine-lantern-native-%d.json"%OS.get_process_id())
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"礦燈夜試玩",path)==OK,"Start isolated Windows game"):finish();return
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
		await flow()
		if is_instance_valid(app.modal):await key(KEY_ESCAPE)
	finish()

func finish()->void:
	if finished:return
	finished=true
	if is_instance_valid(app):app.session.shutdown()
	for suffix:String in ["",".bak",".writer-lock"]:
		if not path.is_empty() and FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("MINE_LANTERN_SCENE checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))
