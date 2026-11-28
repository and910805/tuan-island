extends "res://tests/test_spring_garden_scene.gd"
## Real Windows graphical flow for the Tianwei flower parade day (World.FLOWER_PARADE / World.FLOWER_PARADE_VENUE),
## same harness as test_mine_lantern_night_scene.gd / test_tea_travel_exhibit_scene.gd. Run (normal window, no --headless):
##   Godot.exe --path game --script res://tests/test_flower_parade_scene.gd -- [--capture-dir=<dir>]
##
## PRESET (written into state, NOT played; disclosed):
##   * isolated host save in %TEMP%; chapter one done so the world is open;
##   * FlowerNursery.own_record(state, token).complete is written true (the chapter-three gate);
##   * the actor is relocated INTO region "tianwei" at the Tianwei arrival cell (state fixture, no travel);
##   * NO basic flowers in the bag (bluebell/orange_blossom/chime_herb erased) and no keepsake, parade record erased,
##     so the starter bundle is what supplies the flowers;
##   * state.time = year one, spring day 12, 17:20 (day index 11 -> 11*1440 + 17*60 + 20), inside the open window.
## REALLY EXERCISED: World.move_player along BFS routes to the board/cart/finish cells of
##   World.FLOWER_PARADE_VENUE.CELLS, the real E key, the real buttons (FlowerParadeJoin, FlowerParadeStarter,
##   FlowerParadeAdd_<flower>, FlowerParadeStart, FlowerParadeWatch, FlowerParadeClaim) through the session perform
##   path; the cart's 10 game minutes are waited out by the running session ticking the real world clock (physics on;
##   measured and printed as NOTE, time is not written); keepsake claimed and built at home as furnishing.
## Matrix: 1024x640 @125% text + reduced motion, 1280x800 default. --capture-dir=<dir> saves PNGs.
const Parade=World.FLOWER_PARADE
const Venue=World.FLOWER_PARADE_VENUE
const Nursery=World.FLOWER_NURSERY
const NAMES:=["board","cart","finish"]
const ALIASES:={"board":["board"],"cart":["cart"],"finish":["finish"]}
const BASIC:=["bluebell","orange_blossom","chime_herb"]
const START_TIME:=16880.0 # year 1, spring day 12 (index 11), 17:20
const RIDE_MINUTES:=10.0
const PREFIX_EXPECTED:="flower_parade:"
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

# ------------------------------------------------------------------ state access

func bag()->Dictionary:
	return world.state.players[player_id].inventory

func view()->Dictionary:
	var v:Variant=app.session.snapshot.get(str(Parade.VIEW_KEY),{})
	return v if v is Dictionary else {}

func fingerprint()->String:
	return JSON.stringify([bag(),view(),world.state.players[player_id].get("coins",0)],"",true)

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
	if not ok(is_instance_valid(app.modal) and app.modal.visible,"Parade page is open ("+label+")"):return
	if ui!=null and ui.get("LAYOUT")!=null:ok(str(app.modal.get_meta("life_modal_layout",""))==str(ui.LAYOUT),"Parade layout ("+label+")")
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
	var prefix:=str(Venue.PREFIX)
	return not focus.is_empty() and (focus.ends_with(":"+name) or focus.ends_with(":"+k) or focus==prefix+name or focus==prefix+k)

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

## Walk to the station, press E, expect the page, optionally press `action`.
func station(name:String,action:String)->bool:
	if not await reach(name):return false
	await key(KEY_E)
	if not ok(is_instance_valid(app.modal) and app.modal.visible,"E opens the "+name+" page"):return false
	if action.is_empty():return true
	return await tap(action)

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
	return ok(float(world.state.time)>=until,"Clock reached %.2f (now %.2f)"%[until,float(world.state.time)])

# ------------------------------------------------------------------ seed

func seed_run()->void:
	if is_instance_valid(app.modal):app._close_modal()
	world.state.erase(str(Parade.KEY))
	var person:Dictionary=world.state.players[player_id]
	for item in BASIC+[str(Parade.KEEPSAKE)]:person.inventory.erase(item)
	# PRESET: a completed tea-comparison and the actual nursery chapter dependencies.
	var tea:Dictionary=World.TEA_CERAMICS.FRESH.duplicate(true)
	tea.merge({"intro":true,"potter":true,"reused":true,"reuse_count":1,"trials":{"jar":true,"fiber":true},"tea_discussed":true,"comparison_complete":true},true)
	world.state.tea_ceramics.players[player_id]=tea
	for stop in ["maokong","yingge","tianwei"]:person.travel_book.visited[stop]=true
	var data:Dictionary=Nursery.fresh()
	var total:=0
	for flower:String in Nursery.GARDEN_NEEDS:total+=int(Nursery.GARDEN_NEEDS[flower])
	data.garden.given=Nursery.GARDEN_NEEDS.duplicate(true)
	data.garden.complete=true
	data.garden.completed_at=100.0
	data.garden.contributors={player_id:total}
	var rec:Dictionary=Nursery.FRESH.duplicate(true)
	for field in ["letter","intro","shipped","complete"]:rec[field]=true
	for kind in Nursery.FLOWERS:
		rec.planted[kind]=true
		rec.harvested[kind]=1
		rec.saved[kind]=true
	data.players[player_id]=rec
	world.state.flower_nursery=data
	ok(bool(Nursery.own_record(world.state,player_id).complete),"Seed: FlowerNursery.own_record(...).complete is true")
	world.state.time=START_TIME
	# PRESET: relocation into Tianwei by state fixture (no travel).
	person.region="tianwei"
	world.switch_region("tianwei")
	var arrival:Vector2=World.TRANSIT.STATIONS.tianwei.arrival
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

func furniture(name:String)->bool:
	var item:=str(Parade.KEEPSAKE)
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
	var built:=world.act(player_id,"fp-%d"%request,"build",spot,item)
	if not ok(built.get("ok")==true and str(world.state.objects.get(World.key(spot),{}).get("type",""))==item and int(bag().get(item,0))==0,"The keepsake is built at home: "+str(built.get("message",""))):return false
	refresh()
	await settle()
	app.view.camera=(Vector2(spot)+HALF)*32-Vector2(root.size)/(2.0*app.view.view_zoom())
	app.view.queue_redraw()
	var travel:Node=app.hud.get_node_or_null("TravelArrival")
	if travel!=null:travel.queue_free()
	await capture(name)
	await key(KEY_E)
	refresh()
	await settle()
	if not ok(str(world.state.objects[World.key(spot)].get("parade_bloom",""))=="orange_blossom","E beside the keepsake changes its flowers"):return false
	await capture("09-furniture-bloom")
	request+=1
	var removed:=world.act(player_id,"fp-%d"%request,"remove",spot,"")
	return ok(removed.get("ok")==true and int(bag().get(item,0))==1 and not world.state.objects.has(World.key(spot)),"Removing the keepsake refunds it once: "+str(removed.get("message","")))

func flow()->void:
	mode=size_tag+(" reduced" if app.view.reduced_motion else " regular")
	await seed_run()
	ok(str(Venue.PREFIX)==PREFIX_EXPECTED,"Venue.PREFIX is "+PREFIX_EXPECTED)
	ok(world.player_region(player_id)=="tianwei" and not bool(view().get("joined",false)),"Start in Tianwei, not joined")
	for flower:String in BASIC:ok(int(bag().get(flower,0))==0,"Seed: no "+flower+" in the bag")
	var calendar:Dictionary=view().get("calendar",{})
	ok(int(calendar.get("year",-1))==1 and str(calendar.get("phase",""))=="open","Calendar is year 1, open day (%s)"%JSON.stringify(calendar))
	# Board: join + starter.
	if not await station("board","FlowerParadeJoin"):return
	ok(bool(view().get("joined",false)),"Joining sets joined")
	await page("board joined")
	await capture("01-board")
	ok(not bool(view().get("starter",false)),"Starter not yet taken")
	if not await tap("FlowerParadeStarter"):return
	ok(bool(view().get("starter",false)),"Starter taken is recorded")
	var needs:Dictionary=view().get("needs",{})
	ok(needs.size()==2,"Theme needs two flowers (%s, theme %s)"%[JSON.stringify(needs),str(calendar.get("theme",""))])
	ok(needs.has("bluebell") and needs.has("orange_blossom"),"Year 0 needs bluebell + orange_blossom (color theme)")
	for flower:String in needs:ok(int(bag().get(flower,0))>=int(needs[flower]),"Starter supplied "+flower+" (bag "+str(bag().get(flower,0))+")")
	await page("board starter")
	await capture("02-starter")
	await close_page()
	# Cart: add bluebell + orange_blossom, start.
	if not await station("cart","FlowerParadeAdd_bluebell"):return
	ok(int(view().get("flowers",{}).get("bluebell",0))==1,"bluebell is on the cart (%s)"%JSON.stringify(view().get("flowers",{})))
	ok(int(bag().get("bluebell",0))==0,"bluebell left the backpack")
	ok(not bool(shown("FlowerParadeStart") and not button("FlowerParadeStart").disabled),"Start is not available before the cart is full")
	await capture("03-cart-half")
	if not await tap("FlowerParadeAdd_orange_blossom"):return
	ok(int(view().get("flowers",{}).get("orange_blossom",0))==1,"orange_blossom is on the cart (%s)"%JSON.stringify(view().get("flowers",{})))
	ok(str(view().get("stage",""))=="ready","Cart stage is ready when full (%s)"%str(view().get("stage","")))
	await page("cart ready")
	await capture("04-cart-ready")
	if not await tap("FlowerParadeStart"):return
	ok(str(view().get("stage",""))=="rolling","Cart is rolling after start (%s)"%str(view().get("stage","")))
	await page("cart rolling")
	await capture("05-rolling")
	await close_page()
	# Real 10 game minutes (progress is sampled at the half-way mark).
	var started_at:=float(world.state.time)
	if not await tick_until(started_at+RIDE_MINUTES*0.5,120.0):return
	var half:=float(view().get("progress",-1.0))
	ok(half>0.0 and half<1.0,"Progress is continuous mid-ride (%.3f)"%half)
	if capture_frames:
		var position:=Venue.cart_position(half)
		var processing:bool=app.view.is_processing()
		app.view.set_process(false)
		app.toast.hide()
		app.view.camera=(position+HALF)*32-Vector2(root.size)/(2.0*app.view.view_zoom())
		app.view.queue_redraw()
		await capture("05a-lane")
		app.view.set_process(processing)
	if not await tick_until(started_at+RIDE_MINUTES,120.0):return
	ok(str(view().get("stage",""))=="arrived" and float(view().get("progress",0.0))>=1.0,"Cart arrived after 10 game minutes (%s, %.3f)"%[str(view().get("stage","")),float(view().get("progress",0.0))])
	# Finish: watch, claim.
	if not await station("finish","FlowerParadeWatch"):return
	ok(bool(view().get("earned",false)),"Watching the arrival earns the keepsake")
	await page("finish watched")
	await capture("06-watch")
	if not await tap("FlowerParadeClaim"):return
	ok(bool(view().get("claimed",false)),"Claimed")
	ok(not shown("FlowerParadeClaim") or button("FlowerParadeClaim").disabled,"Claim is gone after claiming")
	ok(str(view().get("stage",""))=="celebrated","Stage is celebrated after the arrival (%s)"%str(view().get("stage","")))
	await page("claimed")
	await capture("07-claim")
	await close_page()
	await furniture("08-furniture")

func run()->void:
	create_timer(600.0).timeout.connect(func():check(false,"Flower parade native watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	capture_frames=not output.is_empty()
	if capture_frames:DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native renderer"):finish();return
	if ResourceLoader.exists("res://scripts/flower_parade_ui.gd"):ui=load("res://scripts/flower_parade_ui.gd")
	path=OS.get_environment("TEMP").path_join("flower-parade-native-%d.json"%OS.get_process_id())
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"花車散步日試玩",path)==OK,"Start isolated Windows game"):finish();return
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
	print("FLOWER_PARADE_SCENE checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))
