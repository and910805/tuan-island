extends "res://tests/test_dongshi_harbor_scene.gd"

const Orchard := World.MADOU
const Fruit := World.MADOU_SUPPLY
const OrchardUI := preload("res://scripts/madou_orchard_ui.gd")
const Supper := World.MOON_SUPPER
const Table := World.COMMUNITY
const Venue := World.MOON_SUPPER_VENUE

func clock(year:int,day:int,minute:float)->void:
	world.state.time=float((year-1)*56+day)*World.WEATHER.DAY_SECONDS+minute
	refresh()
	await settle()

func fruit()->Dictionary:
	return app.session.snapshot.get(Fruit.VIEW_KEY,{})

func delivery()->Dictionary:
	return app.session.snapshot.get(World.MADOU_DELIVERY_KEY,{})

func moon()->Dictionary:
	return app.session.snapshot.get(Supper.VIEW_KEY,{})

func open_point(cell:Vector2i,focus:String)->bool:
	for offset:Vector2i in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.DOWN,Vector2i.RIGHT,Vector2i.UP]:
		if not world.can_stand(Vector2(cell+offset)+HALF):continue
		if not await walk_to(cell+offset):return false
		if app.view.interaction_focus()!=focus:continue
		await key(KEY_E)
		return true
	return dd_ok(false,"Reach the actual interaction point "+focus)

func visit(site:String)->bool:
	if not await open_point(Orchard.SITES[site],Orchard.POINT_PREFIX+site):return false
	return dd_ok(OrchardUI.is_open(app),"E opens "+site)

func tap_orchard(id:String)->bool:
	await create_timer(0.14).timeout
	return await dd_tap(id)

func origin(year:int,day:int,departure:float)->bool:
	await clock(year,day,departure)
	if not await dd_ride(Orchard.REGION,"00-from-beimen"):return false
	await capture("01-orchard")
	if not dd_ok(ResourceLoader.exists("res://assets/music/madou.ogg"),"The orchard has an imported outdoor soundtrack"):return false
	if not await visit("guide") or not await tap_orchard("MadouMap"):return false
	if not dd_ok(is_instance_valid(app.map_view) and app.map_view.visible,"The guide opens the actual orchard map"):return false
	await capture("02-orchard-map")
	await dd_close()
	for row:int in 3:
		var site:String=["tree_a","tree_b","tree_c"][row]
		if row==0 and await walk_to(Orchard.SITES[site]):
			await capture("03-orchard-walk")
		if not await visit(site):return false
		var correct:int=fruit().ripe[row]
		var other:int=row*2+(1-correct%2)
		if row==0:
			await dd_page_fit("orchard picking")
			await capture("03-fruit-choices")
			if not await tap_orchard("MadouPick_%d"%other):return false
			if not dd_ok(fruit().picked.is_empty() and not app.modal_feedback.text.is_empty(),"A wrong fruit can be retried with useful feedback"):return false
		if not await tap_orchard("MadouPick_%d"%correct):return false
		if not dd_ok(correct in fruit().picked and fruit().picked.size()==row+1,"The chosen crate crop increments once"):return false
		await dd_close()
	if not await visit("pack") or not await tap_orchard("MadouPack"):return false
	if not dd_ok(fruit().packed and not fruit().dispatched,"All three fruits are packed at the shed"):return false
	await capture("04-packed-crate")
	await dd_close()
	if not await visit("dock") or not await tap_orchard("MadouDispatch"):return false
	if not dd_ok(fruit().dispatched and not fruit().arrived and int(fruit().remaining)==90,"The crate is in transit for ninety game minutes"):return false
	await capture("05-crate-in-transit")
	await dd_close()
	var saved:=World.new()
	dd_ok(world.save() and saved.load_world(path) and Fruit.view(saved.state[Fruit.KEY],saved.state.time).dispatched,"The crate stays dispatched on save reload")
	if not await dd_ride("beimen","06-back-to-beimen"):return false
	if not await dd_ride("home","07-return-to-wangan"):return false
	return true

func supper(year:int,day:int,departure:float)->bool:
	if not dd_ok(not app.session.snapshot.has(Fruit.VIEW_KEY) and not delivery().get("arrived",false),"Only the shipping status follows you to Wangan"):return false
	var site:=Table.table_cell(world.state)
	var is_first:=year==1
	if is_first:
		if not await open_point(Venue.SITES.stall,Venue.PREFIX+"stall"):return false
		if not dd_ok(not button("MoonSupperOrchard").visible,"The orchard choice is hidden before the crate arrives"):return false
		await capture("08-before-delivery")
		await clock(year,day,departure+90.0)
	else:
		await clock(year,day+1,departure+90.0-1440.0)
		if not await open_point(site,"community") or not await dd_tap("MoonSupperTableLink"):return false
	if not dd_ok(delivery().get("arrived",false),"The fruit arrives on the shared game clock"):return false
	if is_first:
		await dd_close()
		await capture("09-wangan-stall-crate")
		if not await open_point(Venue.SITES.stall,Venue.PREFIX+"stall"):return false
	await dd_page_fit("arriving orchard crate")
	await capture("09-arrived-at-wangan")
	if not await dd_tap("MoonSupperOrchard"):return false
	if not dd_ok(moon().joined and moon().picked and not moon().plated,"The arrived fruit becomes the player’s preparation"):return false
	if is_first:
		await dd_close()
		if not await open_point(site,"community") or not await dd_tap("MoonSupperTableLink"):return false
	if not await dd_tap("MoonSupperPlate") or not await dd_tap("MoonSupperGift_milu"):return false
	if not await dd_tap("MoonSupperView"):return false
	if not dd_ok(moon().viewing and moon().guest=="milu","The crate leads to the ordinary moonrise with the invited resident"):return false
	await create_timer(3.6 if not app.view.reduced_motion else 0.15).timeout
	await capture("10-moonrise")
	if not await dd_tap("MoonSupperFinish"):return false
	if is_first and not await dd_tap("MoonSupperClaim"):return false
	if not dd_ok(int(world.state.players[player_id].inventory.get(Supper.KEEPSAKE,0))==1,"The existing keepsake stays one per player"):return false
	await dd_close()
	return true

func run()->void:
	create_timer(118.0).timeout.connect(func():check(false,"Madou Windows watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../work/verification-current/madou/gallery")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native Windows renderer"):finish();return
	path=OS.get_environment("TEMP").path_join("madou-native-%d.json"%OS.get_process_id())
	settings_file=path.get_basename()+".cfg"
	app=preload("res://main.tscn").instantiate()
	app.settings_path=settings_file
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"柚園旅人",path)==OK,"Start an isolated island"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	world.state.picnic=true
	world.state.board=true
	world.state.chapter_one.shipped=true
	world.state.chapter_one.watered=true
	world.state.community={"table":Table.cell_key(Table.CANDIDATES[0])}
	SaltFixture.seed_salt_access(world,[player_id])
	app.playing=true
	app.menu.hide()
	app.hud.show()
	preload("res://scripts/wangan_opening_ui.gd").dismiss(app)
	var year:=0
	for extent:Vector2i in [Vector2i(1024,640),Vector2i(1280,800)]:
		year+=1
		root.size=extent
		size_tag="%dx%d"%[extent.x,extent.y]
		dd_mode=size_tag
		app.sound.preferred_text_scale=3 if extent.x==1024 else 1
		app._apply_font_scale_tree()
		app.view.reduced_motion=extent.x==1024
		if not await ds_seed_beimen():finish();return
		var day:=Supper.OPEN_FIRST if year==1 else Fruit.OPEN_LAST
		var departure:=1000.0 if year==1 else 1400.0
		if not await origin(year,day,departure) or not await supper(year,day,departure):finish();return
	finish()

func finish()->void:
	if not finished:print("MADOU_SUPPLY_SCENE checks=%d failures=%d"%[checks,failures])
	super.finish()
