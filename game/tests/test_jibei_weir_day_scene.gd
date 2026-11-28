extends "res://tests/test_spring_garden_scene.gd"
## Real Windows graphical flow for the Jibei weir day (World.JIBEI_WEIR / World.JIBEI_VENUE),
## same harness as test_flower_parade_scene.gd / test_tea_travel_exhibit_scene.gd. Run (normal window, no --headless):
##   Godot.exe --path game --script res://tests/test_jibei_weir_day_scene.gd -- [--capture-dir=<dir>]
##
## PRESET (written into state, NOT played; disclosed):
##   * isolated host save in %TEMP%; chapter one done (picnic/board/shipped/watered), dock_stage=2 so the
##     home ferry (World.TRANSIT boat_open) offers Jibei; the weir record is erased; the actor starts at home;
##   * state.time is written to pick the CONDITION for each observation (low tide + dry day, then high tide,
##     then rain), chosen with WanganCoast.high_tide(time) and Weather.outdoor_id(day). Nothing else is faked.
## REALLY EXERCISED: normal home -> Jibei -> home -> Jibei transit through the travel ticket at the ferry / Jibei
##   transit cells, World.move_player BFS walks to the cells of World.JIBEI_VENUE.CELLS (board, model,
##   field0..field2), the real E key, the real buttons JibeiJoin, JibeiInspect0/1/2, JibeiWatch, JibeiClaim.
## GUESSED (resolved at run time, a miss fails a check with the name): the region id (JIBEI_VENUE.REGION or
##   "jibei"), the KEY / VIEW_KEY / KEEPSAKE constants if defined, and WHICH station hosts Inspect1/2 and Watch
##   (several are tried, model first for Inspect1/2).
## Matrix: 1024x640 @125% text + reduced motion, 1280x800 regular. --capture-dir=<dir> saves PNGs.
const Weir=World.JIBEI_WEIR
const Venue=World.JIBEI_VENUE
const Transit=World.TRANSIT
const Coast=preload("res://scripts/wangan_coast.gd")
const Rain=preload("res://scripts/weather.gd")
const PREFIX_EXPECTED:="jibei_weir:"
const STATION_NAMES:=["board","model","field0","field1","field2"]
var capture_frames:=false
var mode:=""
var ui:Variant=null
var consts:Dictionary={}

func ok(condition:bool,message:String)->bool:
	return check(condition,message+" ["+mode+"]")

func capture(name:String)->void:
	if capture_frames:
		await super.capture(mode.replace(" ","_")+"_"+name)
	else:
		app._layout_preview()
		await settle()

# ------------------------------------------------------------------ state access

func cname(name:String,fallback:Variant)->Variant:
	return consts.get(name,fallback)

func region_id()->String:
	return str(cname("REGION","jibei"))

func bag()->Dictionary:
	return world.state.players[player_id].inventory

func own_rec()->Dictionary:
	var view:Variant=app.session.snapshot.get(str(cname("VIEW_KEY","own_jibei_weir")),null)
	if view is Dictionary:return view
	var raw:Variant=world.state.get(str(cname("KEY","jibei_weir")),{})
	if raw is Dictionary:
		var players:Variant=(raw as Dictionary).get("players")
		if players is Dictionary and (players as Dictionary).has(player_id):return (players as Dictionary)[player_id]
		return raw
	return {}

func val(name:String)->Variant:
	var rec:=own_rec()
	if rec.has(name):return rec[name]
	for k in rec:
		if rec[k] is Dictionary and (rec[k] as Dictionary).has(name):return rec[k][name]
	return null

func truthy(v:Variant)->bool:
	if v==null:return false
	match typeof(v):
		TYPE_BOOL:return v
		TYPE_INT,TYPE_FLOAT:return float(v)>0.0
		TYPE_STRING:return not (v as String).is_empty()
		TYPE_DICTIONARY,TYPE_ARRAY:return not v.is_empty()
	return true

func fingerprint()->String:
	return JSON.stringify([bag(),own_rec(),world.state.players[player_id].get("coins",0)],"",true)

# ------------------------------------------------------------------ conditions (state.time picks the real tide/weather)

## Returns a world time on a day where rain==(Weather.outdoor_id(day)=="rainy") and the tide is high/low as asked.
func condition_time(high:bool,rain:bool,after_day:int=0)->float:
	for day in range(after_day,after_day+14):
		if (Rain.outdoor_id(float(day))=="rainy")!=rain:continue
		var base:=float(day)*1440.0
		for step in range(62,108):
			var t:=base+step*10.0+5.0
			if Coast.high_tide(t)==high:return t
	return -1.0

func set_condition(high:bool,rain:bool,label:String)->void:
	var t:=condition_time(high,rain)
	if not ok(t>=0.0,"A world time exists for "+label):return
	world.state.time=t
	ok(Coast.high_tide(t)==high and (Rain.outdoor_id(floorf(t/1440.0))=="rainy")==rain,"Condition set: "+label+" (time %.0f, %s)"%[t,Rain.outdoor_id(floorf(t/1440.0))])
	refresh()
	await settle()

# ------------------------------------------------------------------ UI helpers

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

func page(label:String)->void:
	if not ok(is_instance_valid(app.modal) and app.modal.visible,"Weir page is open ("+label+")"):return
	if ui!=null and ui.get("LAYOUT")!=null:ok(str(app.modal.get_meta("life_modal_layout",""))==str(ui.LAYOUT),"Weir layout ("+label+")")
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

# ------------------------------------------------------------------ stations

func station_key(name:String)->Variant:
	var cells:Variant=Venue.CELLS
	if cells is Dictionary:
		if (cells as Dictionary).has(name):return name
		for k in cells:
			if str(k).to_lower()==name:return k
		return null
	return STATION_NAMES.find(name)

func cell(name:String)->Vector2i:
	var k:Variant=station_key(name)
	if k==null:return Vector2i(-1,-1)
	return Vector2i(Venue.CELLS[k])

func focus_matches(focus:String,name:String)->bool:
	var k:=str(station_key(name))
	var prefix:=str(cname("PREFIX",PREFIX_EXPECTED))
	return not focus.is_empty() and (focus.ends_with(":"+name) or focus.ends_with(":"+k) or focus==prefix+name or focus==prefix+k)

func reach(name:String)->bool:
	if not ok(station_key(name)!=null,"Venue.CELLS has a station for "+name):return false
	var site:=cell(name)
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
		var focus:String=app.view.interaction_focus()
		if focus_matches(focus,name):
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
	return ok(false,"Walking reaches the prompt for station "+name)

func station(name:String,action:String)->bool:
	if not await reach(name):return false
	await key(KEY_E)
	if not ok(is_instance_valid(app.modal) and app.modal.visible,"E opens the "+name+" page"):return false
	if action.is_empty():return true
	return await tap(action)

## Try the stations in order until one shows `action`; presses it. Leaves the page open.
func station_with(names:Array,action:String)->bool:
	for name:String in names:
		if station_key(name)==null:continue
		if not await reach(name):continue
		await key(KEY_E)
		if not (is_instance_valid(app.modal) and app.modal.visible):continue
		if shown(action):
			print("NOTE %s %s is hosted by station %s"%[mode,action,name])
			return await tap(action)
		await close_page()
	return ok(false,"One of the stations "+str(names)+" shows "+action)

# ------------------------------------------------------------------ transit

func ribbon_clear()->void:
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

func jibei_gate()->Vector2i:
	var pts:Dictionary=Transit.points(region_id())
	for id in pts:
		if "home" in pts[id].links:return Vector2i(pts[id].cell)
	for id in pts:return Vector2i(pts[id].cell)
	return Vector2i(-1,-1)

func ferry(destination:String,gate:Vector2i)->bool:
	if not ok(gate.x>=0,"A transit cell exists for the trip to "+destination):return false
	var before:=world.player_region(player_id)
	world.switch_region(before)
	var point_id:=Transit.point_at(before,gate)
	var reached:=false
	for offset:Vector2i in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
		var stand:=gate+offset
		if not world.can_stand(Vector2(stand)+HALF) or route_to(stand).is_empty():continue
		if not await walk_to(stand):return false
		if app.view.interaction_focus()=="transit:"+point_id:
			reached=true
			break
	if not ok(reached,"Walk to the ferry interaction point in "+before):return false
	await key(KEY_E)
	if not await tap("SelectRoute_"+destination):return false
	if destination==Venue.REGION:await capture("00-ferry-ticket")
	if not await tap("TravelDepart"):return false
	refresh()
	await settle()
	if not ok(world.player_region(player_id)==destination,"Normal transit carries the actor %s -> %s (now %s)"%[before,destination,world.player_region(player_id)]):return false
	world.switch_region(destination)
	refresh()
	await settle()
	await ribbon_clear()
	return true

# ------------------------------------------------------------------ seed

func seed_run()->void:
	if is_instance_valid(app.modal):app._close_modal()
	world.state.erase(str(cname("KEY","jibei_weir")))
	var person:Dictionary=world.state.players[player_id]
	var keepsake:=str(cname("KEEPSAKE",""))
	if not keepsake.is_empty():person.inventory.erase(keepsake)
	world.state.picnic=true
	world.state.dock_stage=2
	await set_condition(false,false,"low tide, dry day")
	# PRESET: actor at home (state fixture, no travel).
	person.region=World.REGIONS.HOME
	world.switch_region(World.REGIONS.HOME)
	var landing:Vector2=Transit.STATIONS.home.arrival
	person.x=landing.x
	person.y=landing.y
	refresh()
	await settle()
	await ribbon_clear()

# ------------------------------------------------------------------ flow

func flow()->void:
	mode=size_tag+(" reduced" if app.view.reduced_motion else " regular")
	await seed_run()
	ok(str(cname("PREFIX",Venue.PREFIX))==PREFIX_EXPECTED,"Venue.PREFIX is "+PREFIX_EXPECTED)
	for name:String in STATION_NAMES:ok(station_key(name)!=null,"Venue.CELLS has "+name)
	ok(Transit.boat_open(world.state),"Dock stage 2 opens the ferry")
	var home_gate:Vector2i=Transit.POINTS[World.REGIONS.HOME].ferry.cell
	var options:=Transit.route_options(world.state,player_id,"ferry")
	var offered:=false
	for option:Dictionary in options:offered=offered or str(option.region)==region_id()
	ok(offered,"Home ferry offers Jibei (%s)"%JSON.stringify(options.map(func(o):return o.region)))
	ok(world.player_region(player_id)==World.REGIONS.HOME,"Start at home")
	# Normal transit there and back, then there again.
	if not await ferry(region_id(),home_gate):return
	await capture("00-arrival")
	await key(KEY_M)
	if not ok(is_instance_valid(app.map_view) and app.map_view.is_visible_in_tree(),"Map opens and shows the Jibei coast"):return
	await capture("00-shore-map")
	await close_page()
	if not await ferry(World.REGIONS.HOME,jibei_gate()):return
	ok(world.player_region(player_id)==World.REGIONS.HOME,"Returned home")
	if not await ferry(region_id(),home_gate):return
	ok(not truthy(val("joined")),"Not joined yet")
	# Low-tide shore (dry day).
	await set_condition(false,false,"low tide, dry day")
	var field0:=cell("field0")
	app.view.camera=(Vector2(field0)+HALF)*32-Vector2(root.size)/(2.0*app.view.view_zoom())
	app.view.queue_redraw()
	await capture("01-low-shore")
	# Board: join.
	if not await station("board","JibeiJoin"):return
	ok(truthy(val("joined")),"Joining sets joined (%s)"%str(val("joined")))
	await page("board joined")
	await capture("02-board")
	await close_page()
	# Field 0 under low tide + dry: record it.
	await set_condition(false,false,"low tide, dry day")
	var before:=fingerprint()
	if not await station("field0","JibeiInspect0"):return
	ok(fingerprint()!=before,"Inspect0 recorded the low-dry observation (%s)"%JSON.stringify(own_rec()))
	await page("field0 recorded")
	await capture("03-field0-low")
	ok(not truthy(val("earned")) and not truthy(val("claimed")),"One field is only a partial model: nothing earned yet")
	await close_page()
	# Partial shared-field model.
	if not await station("model",""):return
	await page("model partial")
	await capture("04-model-partial")
	ok(not shown("JibeiClaim") or button("JibeiClaim").disabled,"Claim is unavailable while the model is partial")
	await close_page()
	# High tide, then rain: the other two fields.
	await set_condition(true,false,"high tide, dry day")
	before=fingerprint()
	if not await station_with(["model","field1"],"JibeiInspect1"):return
	ok(fingerprint()!=before,"Inspect1 recorded a high-tide observation (%s)"%JSON.stringify(own_rec()))
	await page("high recorded")
	await capture("05-high-tide")
	await close_page()
	await set_condition(false,true,"low tide, rain")
	before=fingerprint()
	if not await station_with(["model","field2"],"JibeiInspect2"):return
	ok(fingerprint()!=before,"Inspect2 recorded a rain observation (%s)"%JSON.stringify(own_rec()))
	await page("rain recorded")
	await capture("06-rain")
	await close_page()
	# Mixed model complete.
	if not await station("model",""):return
	await page("model mixed")
	await capture("07-model-mixed")
	await close_page()
	# Watch, claim once.
	if not await station_with(["model","board","field0","field1","field2"],"JibeiWatch"):return
	ok(truthy(val("earned")),"Watching earns the reward (%s)"%str(val("earned")))
	await page("watched")
	await capture("08-watch")
	if not app.view.reduced_motion:
		await create_timer(2.3).timeout
		await capture("08b-rising")
		await create_timer(3.0).timeout
		await capture("08c-high-water")
	if not await tap("JibeiClaim"):return
	ok(truthy(val("claimed")),"Claimed (%s)"%str(val("claimed")))
	ok(not shown("JibeiClaim") or button("JibeiClaim").disabled,"Claim is gone after claiming")
	var keepsake:=str(cname("KEEPSAKE",""))
	if not keepsake.is_empty():ok(int(bag().get(keepsake,0))==1,"Exactly one keepsake after claiming (%s)"%keepsake)
	var claimed_state:=fingerprint()
	if shown("JibeiClaim") and not button("JibeiClaim").disabled:await tap("JibeiClaim")
	ok(fingerprint()==claimed_state,"A second claim changes nothing")
	await page("claimed")
	await capture("09-finished")
	await close_page()
	# Finished shore, low tide again, then home.
	await set_condition(false,false,"low tide, dry day")
	app.view.camera=(Vector2(field0)+HALF)*32-Vector2(root.size)/(2.0*app.view.view_zoom())
	app.view.queue_redraw()
	await capture("10-finished-shore")
	await ferry(World.REGIONS.HOME,jibei_gate())

func run()->void:
	create_timer(180.0).timeout.connect(func():check(false,"Jibei weir native watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	capture_frames=not output.is_empty()
	if capture_frames:DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native renderer"):finish();return
	consts={"KEY":Weir.KEY,"VIEW_KEY":Weir.VIEW_KEY,"KEEPSAKE":Weir.KEEPSAKE,"REGION":Venue.REGION,"PREFIX":Venue.PREFIX}
	for ui_path:String in ["res://scripts/jibei_weir_ui.gd","res://scripts/jibei_weir_day_ui.gd"]:
		if ResourceLoader.exists(ui_path):ui=load(ui_path)
	path=OS.get_environment("TEMP").path_join("jibei-weir-native-%d.json"%OS.get_process_id())
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"吉貝巡滬試玩",path)==OK,"Start isolated Windows game"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	world.state.picnic=true
	world.state.board=true
	world.state.dock_stage=2
	world.state.chapter_one.shipped=true
	world.state.chapter_one.watered=true
	app.playing=true
	app.menu.hide()
	app.hud.show()
	preload("res://scripts/wangan_opening_ui.gd").dismiss(app)
	for extent:Vector2i in [Vector2i(1024,640),Vector2i(1280,800)]:
		root.size=extent
		size_tag="%dx%d"%[extent.x,extent.y]
		app.sound.preferred_text_scale=3 if extent.x==1024 else 1 # index 3 = 125%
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
	print("JIBEI_WEIR_SCENE checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))
