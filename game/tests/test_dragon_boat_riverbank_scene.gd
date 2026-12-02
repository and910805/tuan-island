extends "res://tests/test_spring_garden_scene.gd"
## 端午・划槳聽鼓 河岸市集的原生流程。夏 4 日、野餐與時間為種子；移動走 World.move_player，
## 開啟用真正的 E，商店只按 DragonBankBuy_<item>。不碰任何實際存檔（獨立主機與暫存檔）。
const Bank=World.DRAGON_BANK
const Festival=World.DRAGON_BOAT
const Bank_UI=preload("res://scripts/dragon_boat_riverbank_ui.gd")
const DAY:=1440.0
const MORNING:=400.0
const SUMMER_4:=17 # 夏 4 日 = 年內第 17 日（0 起算），與 Festival.OPEN_FIRST 相同
const SITES:=["snacks","crafts","host"]
const DUMPLING:="festival_rice_dumpling"
const SACHET_ODD:="river_sachet"
const SACHET_EVEN:="river_woven_sachet"

func day_time(game_year:int,doy:int)->float:
	return float((game_year-1)*Festival.YEAR_DAYS+doy)*DAY+MORNING

func set_day(game_year:int,doy:int)->void:
	world.state.time=day_time(game_year,doy)
	refresh()
	await settle()

func offered(site_name:String,item:String)->bool:
	for entry:Dictionary in Bank_UI.entries(Bank.offers(site_name,world.state.time)):
		if entry.item==item:return true
	return false

func person_data()->Dictionary:
	return world.state.players[player_id]

func held(item:String)->int:
	return int(person_data().inventory.get(item,0))

func coins()->int:
	return int(person_data().get("coins",0))

func snapshot_sites()->Dictionary:
	return Bank.sites(app.session.snapshot)

## Walk to a reachable adjacent tile that actually focuses this stand.
func visit(site_name:String)->bool:
	var sites:=snapshot_sites()
	if not check(sites.has(site_name),"Riverbank site "+site_name+" is published "+str(sites)):return false
	var site:Vector2i=sites[site_name]
	var expected:String=Bank.PREFIX+site_name
	for offset:Vector2i in OFFSETS:
		world.switch_region(Festival.REGION)
		var stand:=site+offset
		if not world.can_stand(Vector2(stand)+HALF) or route_to(stand).is_empty():continue
		if not await walk_to(stand):return false
		if app.view.interaction_focus()==expected:
			return check(point().distance_to(Vector2(site)+HALF)<=Bank.REACH,"Reach and focus agree for "+site_name)
	return check(false,"A reachable adjacent tile focuses "+site_name)

func open_here(site_name:String)->bool:
	await key(KEY_E)
	var opened:bool=is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout","")=="dragon_boat_riverbank" \
		and str(app.modal.get_meta("dragon_bank_site",""))==site_name
	return check(opened,"E opens the "+site_name+" panel")

func fit_bank_panel()->void:
	if not check(is_instance_valid(app.modal),"Bank panel is open"):return
	check(root.get_visible_rect().encloses(app.modal.get_global_rect()),"Bank panel fits in the window")
	for control in app.modal.find_children("DragonBank*","Control",true,false):
		if control.is_visible_in_tree():
			check(app.modal.get_global_rect().encloses(control.get_global_rect()),"%s stays inside the panel"%control.name)

func shop_buy(site_name:String,item:String,price:int)->void:
	if not await visit(site_name):return
	app.toast.hide()
	await capture("01-morning-market" if site_name=="snacks" else "03-crafts-approach")
	if not await open_here(site_name):return
	check(button("DragonBankBuy_"+item)!=null,"Shop lists "+item)
	var focus_owner:=root.gui_get_focus_owner()
	check(focus_owner!=null and app.modal.is_ancestor_of(focus_owner),"Keyboard focus lands inside the shop")
	fit_bank_panel()
	await capture("02-focused-shop" if site_name=="snacks" else "04-focused-crafts")
	var coins_before:=coins()
	var held_before:=held(item)
	if not await press("DragonBankBuy_"+item):return
	check(held(item)==held_before+1,"Bought %s is held (%d)"%[item,held(item)])
	check(coins()==coins_before-price,"Coins drop by %d (was %d, now %d)"%[price,coins_before,coins()])
	check(not button("DragonBankBuy_"+item).disabled,"Acknowledgement re-enables the purchase control")
	await key(KEY_ESCAPE)

func host_actions()->void:
	if not await visit("host"):return
	if not await open_here("host"):return
	fit_bank_panel()
	var story:=app.modal.find_child("DragonBankStoryText",true,false) as Label
	check(story!=null and story.text.is_empty(),"The host stays quiet until asked")
	if not await press("DragonBankStory"):return
	check(story!=null and not story.text.is_empty(),"Talking to the host shows the race story")
	await capture("05-host")
	var race:=button("DragonBankRace")
	if check(race!=null,"Race button exists") and not race.disabled:
		if not await press("DragonBankRace"):return
		check(is_instance_valid(app.modal) and app.modal.find_child("DragonBoatCourse",true,false)!=null,
			"The host links to the existing race desk")
	else:
		check(true,"Race button waits for the notice board")
	if is_instance_valid(app.modal):await key(KEY_ESCAPE)

func rotation()->void:
	await set_day(1,SUMMER_4)
	check(offered("crafts",SACHET_ODD) and not offered("crafts",SACHET_EVEN),"Odd year sells "+SACHET_ODD)
	await set_day(2,SUMMER_4)
	check(offered("crafts",SACHET_EVEN) and not offered("crafts",SACHET_ODD),"Even year rotates to "+SACHET_EVEN)
	if not await visit("crafts"):return
	if not await open_here("crafts"):return
	check(button("DragonBankBuy_"+SACHET_EVEN)!=null and button("DragonBankBuy_"+SACHET_ODD)==null,"Even-year panel shows only the woven sachet")
	var before:=held(SACHET_EVEN)
	if await press("DragonBankBuy_"+SACHET_EVEN):
		check(held(SACHET_EVEN)==before+1,"Even-year sachet is held")
	await capture("06-even-year")
	await key(KEY_ESCAPE)

func market_walk_map()->void:
	await key(KEY_M)
	await settle()
	var map:Variant=app.map_view
	var snacks:=button("DragonBankRoute_snacks")
	var status:=app.modal.find_child("DragonBankRouteStatus",true,false) as Label
	if not check(is_instance_valid(map) and snacks!=null and is_instance_valid(status),"The local map offers the riverbank walking routes"):return
	if not await press("DragonBankRoute_snacks"):return
	var start:=Vector2i(point().floor())
	var before:Vector2i=snapshot_sites().snacks
	var route_cells:Array[Vector2i]=map.home_route_cells
	if not check(route_cells.size()>=2 and route_cells[0]==start and route_cells[-1].distance_to(before)==1.0,"The marked route runs from the player to a tile beside the snack stand"):return
	for i in range(1,route_cells.size()):
		check(world._activity_can_step(player_id,route_cells[i-1],route_cells[i]),"Each marked tile is walkable under the actual world rules")
	check(status.text.contains(Bank.TITLES.snacks) and snacks.button_pressed,"The active path labels the selected snack stand")
	await capture("00-market-route")
	world.switch_region(Festival.REGION)
	var objects:Dictionary=world.state.objects
	var blocked:=World.key(before)
	objects[blocked]={"type":"chair","owner":player_id,"items":{}}
	refresh()
	await settle()
	var after:Vector2i=snapshot_sites().snacks
	route_cells=map.home_route_cells
	check(after!=before and route_cells.size()>=2 and route_cells[-1].distance_to(after)==1.0 and blocked!=World.key(route_cells[-1]),"The open map reroutes to the stand's spare position")
	objects.erase(blocked)
	await set_day(1,Festival.OPEN_LAST+1)
	check(not snacks.visible and map.home_route_cells.is_empty(),"Closing the festival hides the stand route while the map stays open")
	var board:=button("DragonBankRoute_board")
	check(board!=null and board.visible,"The replay day keeps the path to the festival board")
	await key(KEY_ESCAPE)
	await set_day(1,SUMMER_4)

func replay_day()->void:
	await set_day(1,Festival.OPEN_LAST+1)
	check(not Bank.is_public(app.session.snapshot),"Replay day closes the market")
	check(snapshot_sites().is_empty(),"Replay day removes every shop and visitor site")
	check(not str(app.view.interaction_focus()).begins_with("dragon_bank:"),"No riverbank focus remains")
	for site_name in SITES:
		check(not Bank.points(app.session.snapshot).has("dragon_bank:"+site_name),"Point for "+site_name+" is gone")
	world.switch_region(Festival.REGION)
	if not await walk_to(Festival.DOCK):return
	await capture("07-replay-day")
	await key(KEY_E)
	check(is_instance_valid(app.modal) and app.modal.find_child("DragonBoatCourse",true,false)!=null,"Existing race desk still opens on the replay day")
	if is_instance_valid(app.modal):await key(KEY_ESCAPE)

func exercise()->void:
	var person:=person_data()
	person.inventory.erase(DUMPLING)
	person.inventory.erase(SACHET_ODD)
	person.inventory.erase(SACHET_EVEN)
	person.coins=500
	person.region=Festival.REGION
	world.switch_region(Festival.REGION)
	var safe:Vector2=world.safe_arrival(Vector2(Festival.DOCK)+Vector2(-2.5,2.5),player_id)
	person.x=safe.x
	person.y=safe.y
	await set_day(1,SUMMER_4)
	check(Bank.is_public(app.session.snapshot),"Summer 4 opens the riverbank market")
	var sites:=snapshot_sites()
	check(sites.size()==3 and sites.has("snacks") and sites.has("crafts") and sites.has("host"),"Snack, craft and host sites are present")
	check(Bank.points(app.session.snapshot).size()==3,"Three interaction points are published")
	await market_walk_map()
	await shop_buy("snacks",DUMPLING,24)
	await shop_buy("crafts",SACHET_ODD,90)
	await host_actions()
	await rotation()
	await replay_day()

func run()->void:
	create_timer(85.0).timeout.connect(func():check(false,"Native suite watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../work/verification-current/dragon-bank-scene-latest")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native renderer"):finish();return
	path=OS.get_environment("TEMP").path_join("dragon-bank-native-%d.json"%OS.get_process_id())
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"河岸旅人",path)==OK,"Start an isolated native save"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	world.state.picnic=true
	world.state.board=true
	app.playing=true
	app.menu.hide()
	app.hud.show()
	for extent:Vector2i in [Vector2i(1024,640),Vector2i(1280,800)]:
		root.size=extent
		size_tag="%dx%d"%[extent.x,extent.y]
		app.sound.preferred_text_scale=3 if extent.x==1024 else 1
		app.view.reduced_motion=extent.x==1024
		app._apply_font_scale_tree()
		await exercise()
	finish()

func finish()->void:
	if finished:return
	finished=true
	if is_instance_valid(app):app.session.shutdown()
	for suffix:String in ["",".bak",".writer-lock"]:
		if not path.is_empty() and FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("DRAGON_BANK_SCENE checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))
