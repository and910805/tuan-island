extends "res://tests/test_spring_garden_scene.gd"

const Street=World.SHOP_STREET
const Market=World.MARKET

func project()->Dictionary:
	return app.session.snapshot.get(Street.VIEW_KEY,{})

func placing(cell:Vector2i,kind:String)->bool:
	var approach:=cell+Vector2i.DOWN
	if not world.can_stand(Vector2(approach)+HALF):approach=cell
	if not await walk_to(approach):return false
	app.building=kind
	app._select_tool("build")
	app._use_selected_at(cell)
	refresh()
	await settle()
	var layer:Dictionary=world.state.ground if kind=="path" else world.state.objects
	return check(layer.get(World.key(cell),{}).get("type","")==kind,"Normal build input places %s at %s"%[kind,str(cell)])

func open_board()->bool:
	if not await walk_to(Vector2i(40,30)):return false
	await key(KEY_E)
	return await press("ShopStreetLink")

func exercise()->void:
	if not await open_board():return
	var modal_scroll:=app.modal.find_child("ModalScroll",true,false) as Control
	var map_button:=button("ShopStreetMap")
	check(map_button!=null and modal_scroll.get_global_rect().encloses(map_button.get_global_rect()),"The route button is visible with big text")
	await capture("01-project-and-materials")
	if not await press("ShopStreetMap"):return
	check(app.map_view.home_route.begins_with(Street.VIEW_KEY) and not app.map_view.home_route_cells.is_empty(),"The map gives a valid walking route")
	await capture("02-route")
	for i in 2:
		if is_instance_valid(app.modal):await key(KEY_ESCAPE)
	for tile:Vector2i in Street.paving_cells():
		if not await placing(tile,"path"):return
	for stop:Dictionary in Street.STOPS.values():
		if not await placing(stop.cell,stop.kind):return
	app._select_tool("hoe")
	check(project().get("complete",false) and not project().get("open",true),"A built street waits for market opening")
	var stall:=Market.active_cell(world.state)
	if not await walk_to(stall+Vector2i.DOWN):return
	await key(KEY_E)
	for item in ["radish","soup","market_bouquet"]:
		if not await press("MarketStock_"+item+"_1"):return
	if not await press("MarketOpen"):return
	check(project().get("open",false),"Normal stocking and opening bring the street to life")
	await key(KEY_ESCAPE)
	root.size=Vector2i(1280,800)
	size_tag="1280x800"
	app.sound.preferred_text_scale=1
	app._apply_font_scale_tree()
	var center:=Street.STOPS.dish.cell+Vector2i.DOWN
	if not await walk_to(center+Vector2i.DOWN):return
	app.view.camera=(Vector2(center)+Vector2(0.5,-0.5))*32-Vector2(root.size)/(2.0*app.view.view_zoom())
	app.view.queue_redraw()
	app.toast.hide()
	var guests:Array=app.view.market_guests()
	check(guests.size()==2 and guests[0].position!=guests[1].position and is_equal_approx(float(guests[0].position.y),center.y+0.5),"Market guests occupy distinct places on the new street")
	await capture("03-opening-day")
	if not await open_board():return
	await capture("04-open-project")

func run()->void:
	create_timer(115.0).timeout.connect(func():check(false,"Shop street watchdog");finish())
	if not check(DisplayServer.get_name()!="headless","Native Windows renderer"):finish();return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1024,640)
	size_tag="1024x640"
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../outputs/shop-street")
	DirAccess.make_dir_recursive_absolute(output)
	path=OS.get_environment("TEMP").path_join("shop-street-native-%d.json"%OS.get_process_id())
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"商店街試玩",path)==OK,"Start an isolated save"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	var player:Dictionary=world.state.players[player_id]
	player.stories.milu=2
	player.inventory.merge({"wood":80,"stone":80,"market_flower_box":1,"radish":1,"soup":1,"market_bouquet":1},true)
	world.state.board=true
	world.state.picnic=true
	world.state.time=3640.0
	app.playing=true
	app.menu.hide()
	app.hud.show()
	app.WanganUI.dismiss(app)
	app.sound.preferred_text_scale=3
	app._apply_font_scale_tree()
	refresh()
	await settle()
	await exercise()
	finish()

func finish()->void:
	if finished:return
	finished=true
	if is_instance_valid(app):
		app.session.shutdown()
		app.queue_free()
		await process_frame
	for suffix:String in ["",".bak",".writer-lock"]:
		if not path.is_empty() and FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("SHOP_STREET_SCENE checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))
