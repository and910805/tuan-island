extends "res://tests/test_madou_supply_scene.gd"
## Native Windows input, isolated save. North Gate access and game clock are seeded.

const Pottery := World.XINGANG
const Tiles := World.XINGANG_TILE_DAY
const TileUI := preload("res://scripts/xingang_tile_day_ui.gd")
const TileArt := preload("res://scripts/xingang_tile_show_art.gd")

func capture(name:String) -> void:
	app.toast.hide()
	app._layout_preview()
	await create_timer(0.24).timeout
	RenderingServer.force_draw()
	var frame:=root.get_texture().get_image()
	check(frame!=null and frame.get_size()==root.size and frame.save_png(output.path_join(size_tag+"_"+name+".png"))==OK,"Screenshot saved "+name)

func tile_state() -> Dictionary:
	return app.session.snapshot.get(Tiles.VIEW_KEY,{})

func visit_pottery(site:String) -> bool:
	if not await open_point(Pottery.SITES[site],Pottery.POINT_PREFIX+site):return false
	return check(TileUI.is_open(app),"E opens "+site)

func fit_control(id:String) -> bool:
	var control:=app.modal.find_child(id,true,false) as Control
	var scroll:=app.modal.find_child("ModalScroll",true,false) as Control
	return check(control!=null and control.visible and scroll.get_global_rect().encloses(control.get_global_rect()),id+" stays visible without scrolling")

func visit_potter() -> bool:
	world.switch_region(Pottery.REGION)
	if not await open_point(Pottery.HOST_CELL,Pottery.HOST_POINT):return false
	return check(TileUI.is_open(app) and app.modal.get_meta(TileUI.SITE_META)=="kiln","The pottery host opens the kiln page")

func blank_kiln_show() -> bool:
	if not await visit_potter():return false
	if not check(tile_state().watching and tile_state().gallery.is_empty() and tile_state().own_tile.is_empty(),"A new year offers the ceremony before the player has contributed"):return false
	if not check(not button("XtdClaimKiln").visible,"Watching an empty show will not award a prize"):return false
	var at:=point()
	var before:=float(world.state.time)
	if not fit_control("XtdWatchKiln") or not await dd_tap("XtdWatchKiln"):return false
	if not fit_control("XtdSkipKiln"):return false
	app.session.set_physics_process(true)
	await create_timer(3.6).timeout
	await capture("05-opening-animation")
	app.session.set_physics_process(false)
	check(app.sound.cue_kind=="kiln_shutter","The lifting kiln door triggers its own local sound")
	if not check(world.state.time>before and point().distance_to(at)<0.001,"The local show does not stop island time or move the visitor"):return false
	if not await dd_tap("XtdSkipKiln"):return false
	var wall:=app.modal.find_child("XtdWall",true,false) as TextureRect
	if not check(wall!=null and wall.is_visible_in_tree() and tile_state().gallery.is_empty(),"Skipping returns to the actual, still empty, wall"):return false
	if not await dd_tap("XtdWatchKiln"):return false
	await create_timer(TileArt.KILN_SEQUENCE_SECONDS+0.4).timeout
	if not check(wall.is_visible_in_tree() and not button("XtdSkipKiln").visible,"Replay finishes on the wall without extra clicks"):return false
	await capture("05-empty-wall-after-opening")
	await dd_close()
	return true

func go_to_pottery() -> bool:
	if not await ds_seed_beimen():return false
	if not await dd_ride(World.DONGSHI_HARBOR.REGION,"01-from-beimen"):return false
	if not await dd_ride(Pottery.REGION,"02-from-dongshi"):return false
	check(world.protected(Pottery.SITES.bench),"Workshop is protected against construction")
	check(ResourceLoader.exists("res://assets/music/xingang.ogg") and ResourceLoader.exists("res://assets/music/xingang_tile_day.ogg"),"Workshop and show have separate music")
	await capture("03-workshop")
	return true

func make_tile(year:int,replay:bool) -> bool:
	if not await visit_pottery("bench"):return false
	if not fit_control("XtdGlaze1") or not await dd_tap("XtdGlaze1"):return false
	if not fit_control("XtdMake2"):return false
	await capture("04-glaze")
	if not await dd_tap("XtdMake2"):return false
	check(tile_state().get("own_tile",[])==[1,2],"Selected glaze and pattern reach the server")
	if replay:
		if not check(tile_state().gallery.is_empty(),"Replay never adds to the public wall"):return false
		check(not button("XtdClaimBench").visible,"Lifetime reward is already claimed")
		await dd_close()
		return true
	check(tile_state().gallery.is_empty(),"The tiles remain hidden until 17:00")
	await dd_close()
	await clock(year,Tiles.OPEN_FIRST,995.0)
	if not await visit_potter():return false
	check(not button("XtdWatchKiln").visible,"Before 17:00 the host cannot start the ceremony")
	await dd_close()
	await clock(year,Tiles.OPEN_FIRST,17.0*60)
	if not await visit_potter():return false
	check(tile_state().get("watching",false) and tile_state().gallery==[[1,2]],"The kiln reveals the correct mosaic")
	if not fit_control("XtdClaimKiln") or not await dd_tap("XtdWatchKiln"):return false
	await capture("05-reduced-motion-opening")
	if not check(button("XtdKilnWall").visible and not button("XtdSkipKiln").visible,"Reduced motion opens the finished still instead of playing a timer"):return false
	if not fit_control("XtdKilnWall") or not await dd_tap("XtdKilnWall"):return false
	await create_timer(0.75).timeout
	await capture("05-open-kiln")
	if not fit_control("XtdClaimKiln") or not await dd_tap("XtdClaimKiln"):return false
	var player:Dictionary=world.state.players[player_id]
	check(int(player.inventory.get(Tiles.REWARD,0))==1 and player.get(World.XINGANG_PLAQUE.FIELD)=="12","The earned plaque saves the chosen glaze and pattern")
	await dd_close()
	return true

func house_plaque() -> bool:
	if not await dd_ride(World.DONGSHI_HARBOR.REGION,"07-return-dongshi"):return false
	if not await dd_ride("beimen","08-return-beimen"):return false
	if not await dd_ride("home","09-return-home"):return false
	if not await walk_to(Vector2i(30,31)):return false
	var center:=Vector2i(point().floor())
	var site:=Vector2i.ZERO
	for offset:Vector2i in OFFSETS:
		var candidate:=center+offset
		var key:=World.key(candidate)
		if world.can_stand(Vector2(candidate)+HALF) and not world.protected(candidate) and not world.state.objects.has(key) and not world.state.crops.has(key):
			site=candidate
			break
	if not check(site!=Vector2i.ZERO,"An empty spot is available at home"):return false
	var result:=world.act(player_id,"xingang-plaque-native-build","build",site,Tiles.REWARD)
	if not check(result.ok,"Place the plaque through the build rule: "+str(result.message)):return false
	var placed:Dictionary=world.state.objects[World.key(site)]
	check(placed.get(World.XINGANG_PLAQUE.FIELD)=="12","Placed plaque keeps its design")
	var restored:=World.new()
	check(world.save() and restored.load_world(path) and restored.state.objects.get(World.key(site),{}).get(World.XINGANG_PLAQUE.FIELD)=="12","Placed design survives reload")
	refresh()
	await settle()
	await capture("10-plaque-home")
	result=world.act(player_id,"xingang-plaque-native-remove","remove",site)
	return check(result.ok and int(world.state.players[player_id].inventory.get(Tiles.REWARD,0))==1,"Packing up returns the original plaque")

func run() -> void:
	create_timer(125.0).timeout.connect(func():check(false,"Windows test watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../work/verification-current/xingang-tile-day/gallery")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native Windows renderer"):finish();return
	path=OS.get_environment("TEMP").path_join("xingang-native-%d.json"%OS.get_process_id())
	settings_file=path.get_basename()+".cfg"
	app=preload("res://main.tscn").instantiate()
	app.settings_path=settings_file
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"新港陶坊旅人",path)==OK,"Isolated island"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	world.state.picnic=true
	world.state.board=true
	world.state.chapter_one.shipped=true
	world.state.chapter_one.watered=true
	SaltFixture.seed_salt_access(world,[player_id])
	app.playing=true
	app.menu.hide()
	app.hud.show()
	app.WanganUI.dismiss(app)
	for year in [1,2]:
		var small:bool=year==1
		root.size=Vector2i(1024,640) if small else Vector2i(1280,800)
		size_tag="%dx%d"%[root.size.x,root.size.y]
		dd_mode=size_tag
		app.sound.preferred_text_scale=3 if small else 1
		app._apply_font_scale_tree()
		app.view.reduced_motion=small
		await clock(year,Tiles.OPEN_FIRST,600.0 if small else 1025.0)
		if not await go_to_pottery():finish();return
		if not await visit_pottery("board") or not await dd_tap("XtdMapButton"):finish();return
		check(is_instance_valid(app.map_view) and app.map_view.festival_pin==Pottery.SITES.board,"Festival map highlights the meeting place")
		await capture("06-local-map")
		await dd_close()
		if not await visit_pottery("memory"):finish();return
		check(fit_control("XtdRefLink"),"History citation fits")
		await capture("06-memory")
		await dd_close()
		if not small:
			if not await blank_kiln_show():finish();return
			await clock(year,Tiles.REPLAY_FIRST,600.0)
		if not await make_tile(year,not small):finish();return
	if not await house_plaque():finish();return
	finish()

func finish() -> void:
	if not finished:print("XINGANG_TILE_DAY_SCENE checks=%d failures=%d"%[checks,failures])
	super.finish()
