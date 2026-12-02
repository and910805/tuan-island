extends SceneTree
const World=preload("res://scripts/world.gd")
const Tea=World.TEA_CERAMICS
var app
var world
var actor:String
var checks:=0
var failures:=0
var output:=""
func _initialize()->void:run.call_deferred()
func check(ok:bool,message:String)->void:
	checks+=1
	if not ok:failures+=1;push_error(message)
func settle()->void:
	app.session._send_snapshot(1)
	app._refresh_hud()
	for i in range(5):await process_frame
	app._layout_preview()
	await process_frame
func place(region:String,cell:Vector2i)->void:
	world.state.players[actor].region=region
	world.state.players[actor].x=cell.x+0.5
	world.state.players[actor].y=cell.y+1.5
func shot(name:String)->void:
	if output.is_empty():return
	app.toast.hide()
	var arrival:=app.hud.get_node_or_null("TravelArrival") as Control
	if arrival:arrival.hide()
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(name+".png"))==OK,"Save "+name)
func tea_map(expected_cell:Vector2i,travelling:bool,name:String)->void:
	app._map_menu()
	await settle()
	if not is_instance_valid(app.map_view):
		check(false,"Tea workshop local map opens")
		return
	var guide:Dictionary=app.map_view.tea_map_guide(app.map_view.data,app.session.own_id)
	check(guide.get("target")==expected_cell and guide.get("travelling")==travelling,"The map marks the correct navigation point for "+name)
	await shot(name)
	app._close_modal()
func home_letter_map(cell:Vector2i,expected_text:String,name:String)->void:
	app._map_menu()
	await settle()
	var target:Dictionary=app.map_view.letter_target(app.map_view.data,app.session.own_id)
	check(target.get("tea_route",false) and target.get("at")==Vector2(cell)+Vector2(0.5,0.5) and str(target.get("text","")).contains(expected_text),"Home map marks the current tea objective: "+name)
	await shot(name)
	app._close_modal()

func walk_to_tea_site(expected:Vector2i,name:String)->bool:
	app._map_menu()
	await settle()
	var site:Dictionary=app.map_view.walking_site
	check(site.get("cell")==expected,"Walking map chooses the expected tea site: "+name)
	if site.get("cell")!=expected:return false
	var route:Array=app.map_view.walking_site_route_cells
	check(not route.is_empty(),"A walk is marked from the starting position: "+name)
	if not output.is_empty():await create_timer(0.22).timeout
	await shot(name)
	var player:Dictionary=world.state.players[actor]
	for tile:Vector2i in route:
		var waypoint:=Vector2(tile)+Vector2(0.5,0.5)
		for tick in range(7):
			var delta:=waypoint-Vector2(player.x,player.y)
			world.move_player(actor,delta.normalized(),minf(delta.length(),0.25)/World.MOVE_TILES_PER_SECOND)
		check(waypoint.distance_to(Vector2(player.x,player.y))<0.01,"The plotted step can be walked: "+str(tile))
	await settle()
	var status:=app.modal.find_child("WalkDestinationStatus",true,false) as Label
	check(status!=null and status.text.begins_with("已到"),"Map recognizes the arrival: "+name)
	app._close_modal()
	app._interact()
	await settle()
	return true

func press_station(name:String)->bool:
	var control:=app.modal.find_child(name,true,false) as Button if is_instance_valid(app.modal) else null
	check(control!=null and not control.disabled,"Arrived at the real interaction for "+name)
	if control==null or control.disabled:return false
	app.session.rates[1].clear()
	control.pressed.emit()
	await settle()
	return true

func workshop_walk()->void:
	if not await walk_to_tea_site(Tea.POTTER,"walk-to-potter"):return
	if not await press_station("TeaPotter"):return
	check(app.objective.text.contains("燒") and app.selected_label.text.contains("公共工坊"),"Starter clay leads to firing and contextual tools")
	app._close_modal()
	if not await walk_to_tea_site(Tea.KILN,"walk-to-kiln"):return
	if not await press_station("TeaFire"):return
	world.step(Tea.KILN_SECONDS,true)
	await settle()
	check(app.objective.text.contains("取出陶罐"),"Actual completed kiln updates HUD")
	app._close_modal()
	await tea_map(Tea.KILN,false,"yingge-kiln-map")
	await shot("kiln-ready-hud")
	app._tea_next_step()
	await settle()
	check(app.modal.get_meta("tea_site")=="kiln","Local next step opens the correct station")
	if not await press_station("TeaFireTake"):return
	app._close_modal()
	if not await walk_to_tea_site(World.TRANSIT.STATIONS.yingge.cell,"walk-back-to-transfer"):return
	check(app.modal.get_meta("travel_station","")=="transfer","The route ends beside the actual transfer sign")
	var next:=app.modal.find_child("TravelDepart",true,false) as Button
	if next==null or next.disabled or app.modal.get_meta("travel_selected")!="maokong":
		app._tea_next_step()
		await settle()
	if not await press_station("TravelDepart"):return
	check(world.state.players[actor].region=="maokong","Actual transfer reaches the tea garden")
	if not await walk_to_tea_site(Tea.TEA_NODES[0],"walk-to-tea-bush"):return
	if not await press_station("TeaPick"):return
	app._close_modal()
	if not await walk_to_tea_site(Tea.ROASTER,"walk-to-roaster"):return
	if not await press_station("TeaLight"):return
	app._close_modal()
func working_frames()->void:
	if output.is_empty():return
	var old_motion:bool=app.view.reduced_motion
	for mode in ["normal","reduced"]:
		app.view.reduced_motion=mode=="reduced"
		for index in range(16):
			await create_timer(0.12).timeout
			await shot("roast-"+mode+"-%02d"%index)
	app.view.reduced_motion=old_motion
func run()->void:
	root.size=Vector2i(1024,640)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--qa-preview="):output=arg.trim_prefix("--qa-preview=")
	if not output.is_empty():
		check(DisplayServer.get_name()!="headless","Native capture required")
		DirAccess.make_dir_recursive_absolute(output)
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	var path:=OS.get_environment("TEMP").path_join("tea-guidance-ui-%s.json"%Crypto.new().generate_random_bytes(8).hex_encode())
	check(app.session.host(0,"茶園回訪",path)==OK,"Host starts")
	app.session.set_physics_process(false)
	world=app.session.world
	actor=app.session.peers[1]
	# This fixture starts after the player's own introductory harvest and sale.
	world.state.players[actor][World.CHAPTER_ONE.PERSONAL_START]=false
	world.state.chapter_one.shipped=true
	world.state.chapter_one.watered=true
	world.state.board=true
	world.state.picnic=true
	place("home",Tea.RECEIVER)
	world.state.chapter_one.watered=false
	await settle()
	check(not app._tea_guidance_active() and app.objective.text.contains("找阿榆"),"Early picnic does not hide unfinished irrigation")
	var tracker:Button=app.hud.find_child("TrackerNext",true,false)
	tracker.pressed.emit()
	await settle()
	check(app.modal.has_meta("chapter_content"),"Early picnic tracker opens unfinished chapter")
	app._close_modal()
	world.state.chapter_one.watered=true
	await settle()
	check(app._tea_guidance_active() and app.objective.text.contains("介紹信"),"Complete chapter directs player to accept actual introduction")
	await shot("chapter-handoff")
	await home_letter_map(Tea.RECEIVER,"介紹信","home-introduction-map")
	tracker.pressed.emit()
	await settle()
	check(app.modal.get_meta("tea_site")=="home","Handoff tracker opens Xiaoli tea order before intro")
	app._close_modal()
	app._resident_menu("xiaoli")
	await settle()
	var letter:=app.modal.find_child("ChapterNpcTeaLetter",true,false) as Button
	check(letter!=null,"Xiaoli conversation exposes actual introduction entry")
	if letter:letter.pressed.emit()
	await settle()
	check(app.modal.get_meta("tea_site")=="home","NPC introduction opens actionable tea order")
	var accept:=app.modal.find_child("TeaIntro",true,false) as Button
	check(accept!=null and not accept.disabled,"Nearby player can accept letter")
	if accept:accept.pressed.emit()
	await settle()
	check(app.session.snapshot.tea_ceramics.own_record.intro,"Accepting UI letter commits actual intro")
	app._close_modal()
	check(app._tea_guidance_active() and app.objective.text.contains("陶師"),"Introduction leads to pottery from home")
	check(app.objective.text.contains("渡口轉乘") and app.objective.text.contains("頭城車站"),"Home tracker names the actual boarding point and next stop")
	await shot("home-first-leg-hud")
	await home_letter_map(World.TRANSIT.STATIONS.home.cell,"頭城車站","home-ferry-route-map")
	tracker.pressed.emit()
	await settle()
	check(app.modal.has_meta("travel_body"),"Cross-region next step opens real travel UI")
	check(app.modal.get_meta("travel_station")=="ferry" and app.modal.get_meta("travel_selected")=="toucheng",
		"Pottery guidance chooses the first boat leg to Toucheng")
	var reason:=app.modal.find_child("TravelDepartReason",true,false) as Label
	check(reason!=null and reason.visible and reason.text=="請先走到「渡口轉乘」","Previewing the route names the embarkation point without implying an unlock is missing")
	await shot("pottery-first-leg")
	app._close_modal()
	place("home",World.TRANSIT.STATIONS.home.cell)
	await settle()
	app._tea_next_step()
	await settle()
	var depart:Button=app.modal.find_child("TravelDepart",true,false)
	check(depart!=null and not depart.disabled,"At the ferry the guided first leg can depart")
	if depart!=null:depart.pressed.emit()
	await settle()
	check(world.state.players[actor].region=="toucheng","The selected first leg actually arrives at Toucheng")
	for route in [["toucheng","rail","ruifang"],["ruifang","rail","maokong"],["maokong","transfer","yingge"]]:
		place(route[0],World.TRANSIT.points(route[0])[route[1]].cell)
		await settle()
		check(app._tea_guidance_active(),"Tea guidance continues at "+route[0])
		if route[0] in ["toucheng","ruifang"]:
			check(app.objective.text.contains(World.TRANSIT.points(route[0])[route[1]].label),
				"Tracker names the correct station at "+route[0])
			await shot("onward-"+route[0])
		tracker.pressed.emit()
		await settle()
		check(app.modal.get_meta("travel_station")==route[1] and app.modal.get_meta("travel_selected")==route[2],
			"The route uses the correct departure point in "+route[0])
		depart=app.modal.find_child("TravelDepart",true,false)
		check(depart!=null and not depart.disabled,"The onward guided leg can depart from "+route[0])
		if depart!=null:depart.pressed.emit()
		await settle()
		check(world.state.players[actor].region==route[2],"The actual journey arrives at "+route[2])
	await workshop_walk()
	await settle()
	await working_frames()
	world.step(Tea.ROAST_SECONDS.light,true)
	await settle()
	check(app.objective.text.contains("取出淺焙茶"),"Roast completion becomes next action")
	await tea_map(Tea.ROASTER,false,"maokong-roaster-map")
	await shot("roast-ready-hud")
	app.session.perform("tea_take",Tea.ROASTER)
	# Fixture for someone who stashed their jar and used up their fiber.
	var bag:Dictionary=world.state.players[actor].inventory
	bag.tea_jar=0
	bag.fiber=0
	bag.stone=4
	await settle()
	check(app.objective.text.contains("交換黏土") and not app.objective.text.contains("0 秒"),"Roasted tea with no wrapping points to an available clay exchange")
	tracker.pressed.emit()
	await settle()
	check(app.modal.has_meta("travel_body"),"Missing wrapping opens cross-region travel toward Yingge")
	app._close_modal()
	place("yingge",Tea.CLAY)
	await settle()
	tracker.pressed.emit()
	await settle()
	var exchange:Button=app.modal.find_child("TeaClay",true,false)
	check(exchange!=null and not exchange.disabled,"The guidance opens an actionable clay exchange")
	await shot("wrapping-clay-exchange")
	if exchange:exchange.pressed.emit()
	await settle()
	check(int(bag.get("clay",0))==1 and int(bag.stone)==2 and app.objective.text.contains("補貨中"),"Real exchange consumes two stones and shows the actual restock wait")
	app._close_modal()
	world.step(Tea.COOLDOWN+0.1,true)
	await settle()
	tracker.pressed.emit()
	await settle()
	exchange=app.modal.find_child("TeaClay",true,false)
	check(exchange!=null and not exchange.disabled,"Restocked exchange can supply the second clay")
	if exchange:exchange.pressed.emit()
	await settle()
	check(int(bag.get("clay",0))==2 and app.objective.text.contains("燒製陶罐"),"Two exchanged clays redirect to the kiln")
	app._close_modal()
	place("yingge",Tea.KILN)
	await settle()
	tracker.pressed.emit()
	await settle()
	var replacement:Button=app.modal.find_child("TeaFire",true,false)
	check(replacement!=null and not replacement.disabled,"The guided kiln can fire the replacement jar")
	if replacement:replacement.pressed.emit()
	app._close_modal()
	world.step(Tea.KILN_SECONDS+0.1,true)
	app.session.perform("tea_fire_take",Tea.KILN)
	await settle()
	check(int(bag.get("tea_jar",0))==1 and app.objective.text.contains("包裝烘焙茶"),"Replacement jar returns guidance to packaging the same roasted tea")
	# Resume at the garden's arrival point after the separate repair fixture.
	place("maokong",Vector2i(World.TRANSIT.STATIONS.maokong.arrival)-Vector2i(0,1))
	await settle()
	if await walk_to_tea_site(Tea.PACKER,"walk-to-packer"):
		if await press_station("TeaPackJar"):
			await press_station("TeaPackConfirm")
			await press_station("TeaShip")
		app._close_modal()
	world.step(Tea.SHIPPING_SECONDS,true)
	await settle()
	await tea_map(World.TRANSIT.STATIONS.maokong.cell,true,"maokong-delivery-map")
	place("home",Tea.RECEIVER)
	await settle()
	check(app.objective.text.contains("收款"),"Delivered parcel updates home HUD")
	check(not app.selected_label.text.contains("公共工坊") and app.selected_label.text.contains("鋤頭"),"Returning home restores the selected tool hint")
	await shot("delivered-hud")
	tracker.pressed.emit()
	await settle()
	check(app.modal.get_meta("tea_site")=="home","Next step opens Xiaoli tea order instead of generic map")
	app._close_modal()
	app.session.perform("tea_sell",Tea.RECEIVER)
	await settle()
	check(app.objective.text.contains("寄回"),"Settlement switches to manual return")
	preload("res://scripts/travel_ui.gd").open_toward(app,"yingge")
	await settle()
	check(app.modal.get_meta("travel_selected")=="yingge","An already visited workshop can use its through ticket")
	app._close_modal()
	for size in [Vector2i(1024,640),Vector2i(1280,800)]:
		root.size=size
		await settle()
		check(root.get_visible_rect().encloses(app.preview_tracker.get_global_rect()),"Tracker fits "+str(size))
		check(app.preview_tracker.get_global_rect().encloses(app.objective.get_global_rect()),"Guidance wraps inside tracker "+str(size))
	world.state.festival.active=true
	await settle()
	check(not app._tea_guidance_active() and app.objective.text.contains("風鈴"),"Home festival keeps priority")
	app.session.shutdown()
	app.queue_free()
	await process_frame
	for suffix in ["",".bak",".writer-lock"]:DirAccess.remove_absolute(path+suffix)
	print("TEA_GUIDANCE_UI_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
