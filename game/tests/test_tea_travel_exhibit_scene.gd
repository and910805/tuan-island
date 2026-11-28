extends "res://tests/test_spring_garden_scene.gd"
## Real Windows graphical flow for the tea travel exhibit (World.TEA_EXHIBIT / World.TEA_EXHIBIT_VENUE),
## same harness as test_mine_lantern_night_scene.gd. Run (normal window, no --headless):
##   Godot.exe --path game --script res://tests/test_tea_travel_exhibit_scene.gd -- [--capture-dir=<dir>]
##
## PRESET (written into state, NOT played; disclosed):
##   * isolated host save in %TEMP%; chapter one done (shipped/watered/board/picnic) so the tea branch is open;
##   * the tea comparison is marked complete in state.tea_ceramics.players[actor] (every field that
##     TeaCeramics.valid()/comparison_ready() needs), so World.TEA_REVISIT.player_ready(state,token) is true;
##   * the actor is relocated INTO YINGGE (state fixture relocation, no travel) at the Yingge arrival cell,
##     bag = clay + one tea_light + one tea_deep (the two roasted teas); the exhibit record is erased;
##   * state.time = day 1 10:00.
## REALLY EXERCISED: World.move_player along BFS routes to every station cell in World.TEA_EXHIBIT_VENUE.CELLS,
##   the real E key, the real buttons through the session perform path:
##   kiln: join + fire jade/amber; the 5 game minutes are waited out by the running session ticking the real
##   world clock (physics on; measured and printed as NOTE, time is not written); rack: pack jade/amber;
##   Yingge -> Maokong with the game's normal "transit" contract (session.perform at the Yingge transfer
##   point; Yingge and Maokong are directly linked in Transit.CONNECTIONS, Ruifang is not on this leg);
##   Maokong leaf panel TeaExhibitTea_light/deep; table TeaExhibitDeliver, TeaExhibitGuest_chacha/xinghe,
##   TeaExhibitPickTea_*, TeaExhibitPickCup_*, TeaExhibitServe (mismatching pairs must not consume),
##   claim, and the keepsake placed at home.
## GUESSED names (resolved at run time, a miss fails a check with the name): station keys kiln/rack/leaf/table
##   (aliases below), join/fire/pack/claim button ids (candidate lists below), the view/state key
##   (Exhibit.VIEW_KEY / Exhibit.KEY if defined).
## Matrix: 1024x640 @125%+ text + reduced motion, 1280x800 regular. --capture-dir=<dir> saves PNGs.
const Exhibit=World.TEA_EXHIBIT
const Venue=World.TEA_EXHIBIT_VENUE
const Transit=World.TRANSIT
const Revisit=World.TEA_REVISIT
const NAMES:=["kiln","rack","leaf","table"]
const ALIASES:={"kiln":["kiln"],"rack":["rack","pack"],"leaf":["leaf","leaves","panel","tea"],"table":["table","guest","serve"]}
const JOIN_IDS:=["TeaExhibitJoin","TeaExhibitJoinLink","TeaExhibitStart"]
const CLAIM_IDS:=["TeaExhibitClaim"]
const START_TIME:=600.0
const FIRE_MINUTES:=5
var capture_frames:=false
var mode:=""
var request:=0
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

func cname(name:String,fallback:String)->String:
	return str(consts.get(name,fallback))

func bag()->Dictionary:
	return world.state.players[player_id].inventory

func own_rec()->Dictionary:
	var view:Variant=app.session.snapshot.get(cname("VIEW_KEY","own_tea_exhibit"),null)
	if view is Dictionary:return view
	var raw:Variant=world.state.get(cname("KEY","tea_exhibit"),{})
	if raw is Dictionary:
		var players:Variant=(raw as Dictionary).get("players")
		if players is Dictionary and (players as Dictionary).has(player_id):return (players as Dictionary)[player_id]
		return raw
	return {}

## Find `name` in the own record (top level first, then one level of nesting).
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

func tap_any(ids:Array)->bool:
	for id:String in ids:
		if shown(id):return await tap(id)
	return ok(false,"One of the controls is visible: "+str(ids))

func page(label:String)->void:
	if not ok(is_instance_valid(app.modal) and app.modal.visible,"Exhibit page is open ("+label+")"):return
	if ui!=null and ui.get("LAYOUT")!=null:ok(str(app.modal.get_meta("life_modal_layout",""))==str(ui.LAYOUT),"Exhibit layout ("+label+")")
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
		for alias:String in ALIASES[name]:
			for k in cells:
				if str(k).to_lower().contains(alias):return k
		return null
	return NAMES.find(name)

func cell(name:String)->Vector2i:
	var k:Variant=station_key(name)
	if k==null:return Vector2i(-1,-1)
	return Vector2i(Venue.CELLS[k])

func focus_matches(focus:String,name:String)->bool:
	var k:=str(station_key(name))
	return not focus.is_empty() and (focus.ends_with(":"+name) or focus.ends_with(":"+k) or focus==cname("PREFIX","")+name or focus==cname("PREFIX","")+k)

## Real walking to the station; true when its interaction prompt is on screen.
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

func station(name:String,action:Variant)->bool:
	if not await reach(name):return false
	await key(KEY_E)
	if not ok(is_instance_valid(app.modal) and app.modal.visible,"E opens the "+name+" page"):return false
	if action is Array:return await tap_any(action)
	if str(action).is_empty():return true
	return await tap(str(action))

## Let the running session tick the real world clock until `until` (world minutes).
func tick_until(until:float,limit_s:float)->bool:
	var before:=float(world.state.time)
	var real:=Time.get_ticks_msec()
	var deadline:=real+int(limit_s*1000.0)
	app.session.set_physics_process(true)
	while float(world.state.time)<until and Time.get_ticks_msec()<deadline:
		await process_frame
		if int(Time.get_ticks_msec()-real)%500<20:refresh()
	app.session.set_physics_process(false)
	refresh()
	await settle()
	print("NOTE %s REAL world clock advanced %.2f minutes in %.1f s (no time written)"%[mode,float(world.state.time)-before,float(Time.get_ticks_msec()-real)/1000.0])
	return ok(float(world.state.time)>=until,"Clock reached %.1f (now %.1f)"%[until,float(world.state.time)])

# ------------------------------------------------------------------ seed

func seed_run()->void:
	if is_instance_valid(app.modal):app._close_modal()
	world.state.erase(cname("KEY","tea_exhibit"))
	var person:Dictionary=world.state.players[player_id]
	for item in ["clay","tea_light","tea_deep",cname("KEEPSAKE","")]:person.inventory.erase(item)
	person.inventory.clay=6
	person.inventory.tea_light=1
	person.inventory.tea_deep=1
	# PRESET: tea comparison complete (fields per TeaCeramics.valid / comparison_ready).
	var rec:Dictionary=world.state.tea_ceramics.players.get(player_id,{}).duplicate(true)
	if rec.is_empty():rec=World.TEA_CERAMICS.FRESH.duplicate(true)
	rec.intro=true
	rec.potter=true
	rec.tea_discussed=true
	rec.potter_story=true
	rec.reused=true
	rec.reuse_count=1
	rec.trials={"jar":true,"fiber":true}
	rec.comparison_complete=true
	world.state.tea_ceramics.players[player_id]=rec
	ok(Revisit.player_ready(world.state,player_id),"Seed: World.TEA_REVISIT.player_ready is true via the completed comparison")
	world.state.time=START_TIME
	# PRESET: relocation into Yingge by state fixture (no travel).
	person.region=World.TEA_CERAMICS.YINGGE
	world.switch_region(World.TEA_CERAMICS.YINGGE)
	var arrival:Vector2=Transit.STATIONS.yingge.arrival
	person.x=arrival.x
	person.y=arrival.y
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

# ------------------------------------------------------------------ flow pieces

func fire_and_wait()->void:
	var fired:=false
	for pair in [["TeaExhibitFire_jade","jade"],["TeaExhibitFire_amber","amber"]]:
		if not shown(pair[0]):continue
		fired=await tap(pair[0]) or fired
	ok(fired,"Both firing controls pressed (jade, amber)")
	var firing:Variant=val("firing")
	if ok(firing is Dictionary,"Stage has a firing record"):
		for glaze:String in ["jade","amber"]:
			ok(typeof(firing.get(glaze))==TYPE_INT,"firing."+glaze+" is an integer number of minutes ("+str(firing.get(glaze))+")")
	await page("fired")
	await capture("02-kiln-fired")
	await close_page()

func pack_cargo()->bool:
	var before_cargo:=JSON.stringify(val("cargo"))
	for id in ["TeaExhibitPack_jade","TeaExhibitPack_amber"]:
		if shown(id):
			if not await tap(id):return false
	ok(truthy(val("cargo")) and JSON.stringify(val("cargo"))!=before_cargo,"Cargo is packed (%s)"%JSON.stringify(val("cargo")))
	await page("rack")
	await capture("03-rack")
	await close_page()
	return true

func travel_to_maokong()->bool:
	var cargo:=JSON.stringify(val("cargo"))
	var gate:Vector2i=Transit.points("yingge").transfer.cell
	if not await walk_to(gate):return false
	var result:Variant=app.session.perform("transit",gate,"maokong")
	refresh()
	await settle()
	if not ok(world.player_region(player_id)=="maokong","Normal transit contract carries the actor from Yingge to Maokong"):return false
	ok(JSON.stringify(val("cargo"))==cargo,"Own cargo survives the journey")
	world.switch_region("maokong")
	refresh()
	await settle()
	return true

## One serve attempt for guest/tea/cup. Returns "served", "refused" or "missing".
func try_serve(guest:String,tea:String,cup:String)->String:
	for id in ["TeaExhibitGuest_"+guest,"TeaExhibitPickTea_"+tea,"TeaExhibitPickCup_"+cup]:
		var pick:=button(id)
		if pick!=null and pick.button_pressed:continue
		if not await tap(id):return "missing"
	var before:=fingerprint()
	var served_before:Variant=val("served")
	var serve:=button("TeaExhibitServe")
	if not ok(serve!=null and serve.is_visible_in_tree(),"TeaExhibitServe is visible"):return "missing"
	if serve.disabled:
		ok(fingerprint()==before,"Disabled serve for %s/%s/%s changes nothing"%[guest,tea,cup])
		return "refused"
	serve.grab_focus()
	serve.pressed.emit()
	await settle()
	refresh()
	await settle()
	if JSON.stringify(val("served"))!=JSON.stringify(served_before):return "served"
	ok(fingerprint()==before,"Mismatching pair %s/%s/%s consumes nothing (bag, stage, coins unchanged)"%[guest,tea,cup])
	return "refused"

func furniture(name:String)->bool:
	var item:=cname("KEEPSAKE","")
	if not ok(not item.is_empty() and int(bag().get(item,0))==1,"One keepsake in the backpack after claiming (%s)"%item):return false
	var person:Dictionary=world.state.players[player_id]
	person.region=World.REGIONS.HOME
	world.switch_region(World.REGIONS.HOME)
	var spot:=Vector2i(-1,-1)
	for probe in 40:
		var c:=Vector2i(50+probe%4,22+probe/4)
		if not world.blocked(c) and not world.state.objects.has(World.key(c)) and not world.state.objects.has(World.key(c+Vector2i.RIGHT)):
			spot=c
			break
	if not ok(spot.x>=0,"A free home cell for the keepsake"):return false
	person.x=spot.x+1.5
	person.y=spot.y+0.5
	request+=1
	var built:=world.act(player_id,"te-%d"%request,"build",spot,item)
	if not ok(built.get("ok")==true and str(world.state.objects.get(World.key(spot),{}).get("type",""))==item and int(bag().get(item,0))==0,"The keepsake is built at home: "+str(built.get("message",""))):return false
	refresh()
	await settle()
	app.view.camera=(Vector2(spot)+HALF)*32-Vector2(root.size)/(2.0*app.view.view_zoom())
	app.view.queue_redraw()
	await capture(name)
	request+=1
	var removed:=world.act(player_id,"te-%d"%request,"remove",spot,"")
	return ok(removed.get("ok")==true and int(bag().get(item,0))==1 and not world.state.objects.has(World.key(spot)),"Removing the keepsake refunds it once: "+str(removed.get("message","")))

func flow()->void:
	mode=size_tag+(" reduced" if app.view.reduced_motion else " regular")
	await seed_run()
	ok(world.player_region(player_id)=="yingge" and not truthy(val("joined")),"Start in Yingge, not joined")
	# Kiln: join, fire jade + amber.
	if not await station("kiln",JOIN_IDS):return
	ok(truthy(val("joined")),"Joining sets joined (%s)"%str(val("joined")))
	await page("kiln joined")
	await capture("01-kiln")
	await fire_and_wait()
	ok(truthy(val("firing")),"Firing progress recorded (%s)"%JSON.stringify(val("firing")))
	# Real 5 game minutes.
	var fired_at:=float(world.state.time)
	if not await tick_until(fired_at+FIRE_MINUTES,60.0):return
	# Rack: pack jade + amber.
	if not await station("rack",""):return
	if not await pack_cargo():return
	# Travel Yingge -> Maokong.
	if not await travel_to_maokong():return
	# Leaf panel.
	if not await station("leaf",["TeaExhibitTea_light"]):return
	await page("leaf")
	await capture("04-leaf")
	var tea_after_light:=JSON.stringify(val("tea"))
	ok(truthy(val("tea")),"A tea is chosen at the leaf panel (%s)"%tea_after_light)
	if not await tap("TeaExhibitTea_deep"):return
	ok(truthy(val("tea")),"Deep tea chosen too (%s)"%JSON.stringify(val("tea")))
	await close_page()
	# Table.
	if not await station("table","TeaExhibitDeliver"):return
	ok(truthy(val("delivered")),"Delivery recorded (%s)"%str(val("delivered")))
	await page("table")
	await capture("05-table")
	var wrong:=await try_serve("chacha","deep","amber")
	if not ok(wrong=="refused" and not app.modal_feedback.text.is_empty(),"An incorrect blend is refused with a readable hint"):return
	if not ok(await try_serve("chacha","light","jade")=="served","Tea for Chacha"):return
	await page("served chacha")
	await capture("06a-pour")
	if not ok(await try_serve("xinghe","deep","amber")=="served","Tea for Xinghe"):return
	await page("served xinghe")
	ok(truthy(val("served")),"Served progress recorded (%s)"%JSON.stringify(val("served")))
	ok(truthy(val("notes")),"Notes recorded (%s)"%JSON.stringify(val("notes")))
	ok(truthy(val("earned")),"Exhibit earned (%s)"%str(val("earned")))
	await capture("06-served")
	if not await tap_any(CLAIM_IDS):return
	ok(truthy(val("claimed")),"Claimed (%s)"%str(val("claimed")))
	ok(not shown(CLAIM_IDS[0]),"Claim is gone after claiming")
	await page("claimed")
	await capture("07-claim")
	await close_page()
	await furniture("08-furniture")

func run()->void:
	create_timer(280.0).timeout.connect(func():check(false,"Tea travel exhibit native watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	capture_frames=not output.is_empty()
	if capture_frames:DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native renderer"):finish();return
	consts={"KEY":Exhibit.KEY,"VIEW_KEY":Exhibit.VIEW_KEY,"KEEPSAKE":Exhibit.KEEPSAKE,"PREFIX":Venue.PREFIX}
	if ResourceLoader.exists("res://scripts/tea_travel_exhibit_ui.gd"):ui=load("res://scripts/tea_travel_exhibit_ui.gd")
	path=OS.get_environment("TEMP").path_join("tea-travel-exhibit-native-%d.json"%OS.get_process_id())
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"茶旅展示試玩",path)==OK,"Start isolated Windows game"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	world.state.picnic=true
	world.state.board=true
	world.state.chapter_one.shipped=true
	world.state.chapter_one.watered=true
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
	print("TEA_TRAVEL_EXHIBIT_SCENE checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))
