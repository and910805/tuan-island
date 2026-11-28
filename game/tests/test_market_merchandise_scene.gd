extends "res://tests/test_spring_garden_scene.gd"
## Real Windows renderer and input from the workbench through the market sale.
## The test starts with an isolated save, stocked raw materials and a placed bench.
const Market=preload("res://scripts/market_stall.gd")
const Items=preload("res://scripts/inventory_item_art.gd")
const TYPES:=["market_bouquet","market_flower_box","market_woven_mat"]
const BENCH:=Vector2i(41,35)
const BOX:=Vector2i(47,27)
const MAT:=Vector2i(48,27)
var settings_file:=""

func refresh_ui()->void:
	refresh()
	await settle()

func click(id:String)->bool:
	await create_timer(0.14).timeout
	if not await press(id):return false
	await refresh_ui()
	return true

func open_at(cell:Vector2i)->bool:
	await close_screen()
	if not await walk_to(cell):return false
	await key(KEY_E)
	return check(is_instance_valid(app.modal),"Interaction opens a page from "+str(cell))

func close_screen()->void:
	for attempt in 4:
		if not is_instance_valid(app.modal):break
		await key(KEY_ESCAPE)
	if is_instance_valid(app.modal):app._close_modal()
	await settle()

func record()->Dictionary:
	return app.session.snapshot.get("own_market",{})

func carry(item:String)->int:
	return int(world.state.players[player_id].inventory.get(item,0))

func fit(id:String)->void:
	var control:=button(id)
	if control==null and is_instance_valid(app.modal):
		var node:=app.modal.find_child(id,true,false) as Control
		check(node!=null and app.modal.get_global_rect().encloses(node.get_global_rect()),id+" fits inside the panel")
	elif control!=null:
		check(app.modal.get_global_rect().encloses(control.get_global_rect()),id+" fits inside the panel")

func craft_goods()->bool:
	if not await open_at(BENCH+Vector2i.DOWN):return false
	for item:String in TYPES:
		var choice:=button("WorkbenchRecipe_"+item)
		if not check(choice!=null and choice.icon!=null,"Workbench has an illustrated recipe for "+item):return false
		if not await click("WorkbenchRecipe_"+item):return false
		fit("CraftRecipe")
		if item==TYPES[0]:await capture("01-bouquet-recipe")
		if not await click("CraftRecipe"):return false
		if not check(carry(item)==1,"Crafting adds one "+item):return false
	await close_screen()
	return true

func show_furniture()->bool:
	if not await walk_to(BOX+Vector2i(0,2)):return false
	for choice:Array in [[BOX,TYPES[1]],[MAT,TYPES[2]]]:
		var tile:Vector2i=choice[0]
		var item:String=choice[1]
		check(Items.icon(item)!=null,"The crafted furnishing has a bag icon")
		app.building=item
		app._select_tool("build")
		app._use_selected_at(tile)
		await refresh_ui()
		if not check(world.state.objects.get(World.key(tile),{}).get("type","")==item,"The build tool places "+item):return false
	app._select_tool("hoe")
	await capture("02-furniture-at-home")
	app._select_tool("remove")
	for tile:Vector2i in [BOX,MAT]:
		app._use_selected_at(tile)
		await refresh_ui()
	app._select_tool("hoe")
	return check(carry(TYPES[1])==1 and carry(TYPES[2])==1,"Pick up the displayed furniture before stocking")

func market_flow(day:int)->bool:
	world.state.time=day*1440.0+665.0
	world.state.players[player_id].inventory.merge({"plank":4,"fiber":4,"bluebell":2,"orange_blossom":2},true)
	await refresh_ui()
	if not await craft_goods() or not await show_furniture():return false
	var stall:=Market.active_cell(world.state)
	if not await open_at(stall+Vector2i.DOWN):return false
	if not check(button("MarketStock_"+TYPES[0]+"_1")!=null,"The real stall opens with the crafted bouquet"):return false
	await capture("03-merchandise-available")
	for id:String in TYPES:
		fit("MarketStock_"+id+"_1")
		if not await click("MarketStock_"+id+"_1"):return false
	if not check(int(record().get("stock_count",0))==3,"Three crafted goods are stocked in the real market"):return false
	await capture("04-merchandise-stocked")
	if not await click("MarketOpen"):return false
	await close_screen()
	await capture("05-plaza-shelf")
	world.state.time=(day+1)*1440.0+10.0
	Market.step(world.state)
	await refresh_ui()
	var report:Dictionary=record().get("report",{})
	if not check(int(report.get("coins",0))==212 and report.get("sold",{}).size()==3,"The shop settles all three items for 212 bells"):return false
	if not await open_at(stall+Vector2i.DOWN):return false
	await capture("06-sale-receipt")
	var before:=int(world.state.players[player_id].coins)
	if not await click("MarketCollect"):return false
	check(int(world.state.players[player_id].coins)==before+212,"Collect credits the exact shown amount")
	await close_screen()
	return true

func run()->void:
	create_timer(105.0).timeout.connect(func():check(false,"Market merchandise native watchdog");finish())
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../outputs/market-merchandise")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native Windows renderer"):finish();return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	path=OS.get_environment("TEMP").path_join("market-goods-native-%d.json"%OS.get_process_id())
	settings_file=path.get_basename()+".cfg"
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	app.settings_path=settings_file
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"手作攤試玩",path)==OK,"Start isolated market save"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	world.state.picnic=true
	world.state.board=true
	world.state.objects[World.key(BENCH)]={"type":"bench","owner":player_id}
	world.state.players[player_id].x=41.5
	world.state.players[player_id].y=36.5
	app.playing=true
	app.menu.hide()
	app.hud.show()
	preload("res://scripts/wangan_opening_ui.gd").dismiss(app)
	var index:=0
	for extent:Vector2i in [Vector2i(1024,640),Vector2i(1280,800)]:
		root.size=extent
		size_tag="%dx%d"%[extent.x,extent.y]
		app.sound.preferred_text_scale=3 if index==0 else 1
		app._apply_font_scale_tree()
		app.view.reduced_motion=index==0
		if not await market_flow(2+3*index):finish();return
		index+=1
	finish()

func finish()->void:
	if finished:return
	finished=true
	if is_instance_valid(app):app.session.shutdown()
	for candidate:String in [path,path+".bak",path+".tmp",path+".bak.staged",settings_file,settings_file.get_basename()+"-festival-notices.cfg"]:
		if not candidate.is_empty() and FileAccess.file_exists(candidate):DirAccess.remove_absolute(candidate)
	print("MARKET_MERCHANDISE_SCENE checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))
