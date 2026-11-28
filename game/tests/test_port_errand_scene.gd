extends "res://tests/test_spring_garden_scene.gd"

const Errand=World.PORT_ERRAND
const SHOP:=Vector2i(43,29)

func step()->int:
	return int(app.session.snapshot.get(Errand.VIEW_KEY,{}).get("step",-1))

func open_board()->bool:
	if not await walk_to(Errand.BOARD):return false
	await key(KEY_E)
	return await press("PortErrandBoardLink")

func panel_contains(id:String)->void:
	var control:=button(id)
	var scroll:=app.modal.find_child("ModalScroll",true,false) as ScrollContainer
	check(scroll!=null and control!=null and scroll.get_global_rect().encloses(control.get_global_rect()),
		"The essential control is readable without scrolling: "+id)

func exercise()->void:
	if not await walk_to(SHOP):return
	await key(KEY_E)
	if not await press("StallBuy_radish"):return
	if not check(button("StallOffer").disabled,"No coins: the seed purchase is initially unavailable"):return
	if not await press("PortErrandShopRoute"):return
	check(app.map_view.home_route==Errand.ACTION and not app.map_view.home_route_cells.is_empty(),"The shop points to the noticeboard")
	await capture("01-shop-route")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	if not await open_board():return
	check(step()==0 and not world.state.board and not world.state.picnic,"The unrepaired noticeboard offers the job before the picnic")
	panel_contains("PortErrandAccept")
	await capture("02-sign-up")
	if not await press("PortErrandAccept"):return
	if not check(step()==1,"Signing up opens the inspection station"):return
	panel_contains("PortErrandRoute")
	if not await press("PortErrandRoute"):return
	check(app.map_view.home_route==Errand.ACTION and not app.map_view.home_route_cells.is_empty(),"The map draws a walkable route to the inspection station")
	await capture("03-dock-route")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	if not await walk_to(Errand.SITE):return
	check(app.view.interaction_focus()==Errand.POINT,"A real walk reaches the inspection prompt")
	app.toast.hide()
	await capture("04-inspection")
	await key(KEY_E)
	if not check(step()==2,"Interact inspects the mooring rope"):return
	if not await open_board():return
	panel_contains("PortErrandClaim")
	if not await press("PortErrandClaim"):return
	var wallet:=int(world.state.players[player_id].coins)
	check(step()==3 and wallet==Errand.PAY,"The board pays exactly once today")
	await capture("05-paid")
	await key(KEY_ESCAPE)
	if not await walk_to(SHOP):return
	await key(KEY_E)
	if not await press("StallBuy_radish") or not await press("StallOffer"):return
	var character:Dictionary=world.state.players[player_id]
	check(int(character.inventory.get("radish_seed",0))==1 and int(character.coins)==Errand.PAY-int(World.CROPS.radish.seed_price),"The earned pay buys a first seed through the real shop")
	if not await press("StallOffer"):return
	check(int(character.inventory.get("radish_seed",0))==2 and int(character.coins)==0,"The same payout buys a second seed")
	check(not button("PortErrandShopRoute").visible,"The shop does not advertise another payout on the same day")
	await capture("06-seed-purchased")
	world.state.time+=World.WEATHER.DAY_SECONDS
	refresh()
	await settle()
	check(button("PortErrandShopRoute").visible,"The open shop shows the recovery route when the next day begins")
	await key(KEY_ESCAPE)

func run()->void:
	create_timer(120.0).timeout.connect(func():check(false,"Port errand watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../outputs/port-errand")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native renderer"):finish();return
	for extent:Vector2i in [Vector2i(1024,640),Vector2i(1280,800)]:
		root.size=extent
		size_tag="%dx%d"%[extent.x,extent.y]
		path=OS.get_environment("TEMP").path_join("port-errand-native-%d-%d.json"%[OS.get_process_id(),extent.x])
		app=preload("res://main.tscn").instantiate()
		app.village_art_preview=true
		root.add_child(app)
		app.set_process(false)
		app.session.set_physics_process(false)
		if not check(app.session.host(0,"渡口試玩",path)==OK,"Start a new isolated local game"):finish();return
		world=app.session.world
		player_id=app.session.profile.token
		world.state.time=600.0
		var character:Dictionary=world.state.players[player_id]
		character.coins=0
		character.inventory={}
		app.playing=true
		app.menu.hide()
		app.hud.show()
		app.WanganUI.dismiss(app)
		app.sound.preferred_text_scale=3 if extent.x==1024 else 1
		app._apply_font_scale_tree()
		refresh()
		await settle()
		await exercise()
		app.session.shutdown()
		app.free()
		clear_save()
		await settle()
	finish()

func clear_save()->void:
	for suffix:String in ["",".bak",".writer-lock"]:
		if not path.is_empty() and FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)

func finish()->void:
	if finished:return
	finished=true
	if is_instance_valid(app):app.session.shutdown()
	clear_save()
	print("PORT_ERRAND_SCENE checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))
