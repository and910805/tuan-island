extends "res://tests/test_madou_supply_scene.gd"
## Native Windows test with an isolated save and an earned-route fixture.

const Wetland := World.QIGU
const Birds := World.QIGU_BIRD_DAY
const BirdsUI := preload("res://scripts/qigu_bird_day_ui.gd")
const Flyover := preload("res://scripts/qigu_flyover_ui.gd")

func facts() -> Dictionary:
	return app.session.snapshot.get(Birds.VIEW_KEY,{})

func visit_wetland(site:String) -> bool:
	if not await open_point(Wetland.SITES[site],Wetland.POINT_PREFIX+site):return false
	return check(BirdsUI.is_open(app),"E opens "+site)

func choice(index:int) -> bool:
	var id:="QiguBirdDayChoice%d"%index
	var target:=button(id)
	var outer:=app.modal.find_child("ModalScroll",true,false) as Control
	if not check(target!=null and target.visible and outer.get_global_rect().encloses(target.get_global_rect()),"Choice requires no scrolling "+id):return false
	return await dd_tap(id)

func route_is(site:String) -> bool:
	if not check(is_instance_valid(app.map_view) and app.map_view.qigu_route_site==site,"The local map selects "+site):return false
	var visible_area:=app.modal.find_child("ModalScroll",true,false) as Control
	if not check(visible_area.get_global_rect().encloses(app.map_view.get_global_rect()),"The whole route map and its legend are in view without scrolling"):return false
	var route: Array[Vector2i] = app.map_view.qigu_route_cells
	if not check(not route.is_empty() and route.front()==Vector2i(point().floor()) and route.back()==Wetland.SITES[site],"The route starts beneath the player and reaches the chosen site"):return false
	var previous:=world._region
	world.switch_region(Wetland.REGION)
	var passable:=world.can_stand(Vector2(route.front())+HALF)
	for i in range(1,route.size()):
		passable=passable and world._activity_can_step(player_id,route[i-1],route[i])
	world.switch_region(previous)
	return check(passable,"The real wetland movement rules allow each route step")

func visit_host() -> bool:
	world.switch_region(Wetland.REGION)
	if not await open_point(Wetland.HOST_CELL,Wetland.HOST_POINT):return false
	return check(BirdsUI.is_open(app) and app.modal.get_meta(BirdsUI.SITE_META)=="deck","E at the host opens the boardwalk invitation")

func exercise_flyover(year:int,doy:int) -> bool:
	await clock(year,doy,995.0)
	if not await visit_host():return false
	if not check(not button("QiguWatchFlyover").visible,"The host says when to return before 17:00"):return false
	await dd_close()
	await clock(year,doy,1024.0)
	if not await visit_host():return false
	await capture("03-host-invitation")
	var prior_position:=point()
	var prior_world:=float(world.state.time)
	var actor:Dictionary=world.state.players[player_id]
	if not check(not actor.inventory.has(Birds.REWARD) and facts().marks==[false,false,false],"The show is available before any observation or prize"):return false
	app.view.reduced_motion=false
	app.sound.reduced_motion=false
	if not await dd_tap("QiguWatchFlyover"):return false
	var stage:=app.modal.find_child(Flyover.SCENE,true,false) as Flyover.Stage
	if not check(Flyover.is_open(app) and stage!=null and stage.is_processing() and stage.state=="playing","The animation starts only after pressing Watch"):return false
	var scroll:=app.modal.find_child("ModalScroll",true,false) as Control
	check(scroll.get_global_rect().encloses(button("QiguFlyoverSkip").get_global_rect()) and scroll.get_global_rect().encloses(stage.get_global_rect()),"The stage and skip button fit together without scrolling")
	app.session.set_physics_process(true)
	await create_timer(3.0).timeout
	await capture("03-flyover-in-motion")
	app.session.set_physics_process(false)
	if not check(float(world.state.time)>prior_world and point().distance_to(prior_position)<0.001,"Watching leaves the island clock running and the player where they stood"):return false
	if not await dd_tap("QiguFlyoverSkip"):return false
	if not check(stage.state=="ended" and not stage.is_processing() and button("QiguFlyoverReplay").visible,"Skipping lands on the still and exposes replay"):return false
	await capture("03-after-skip")
	if not await dd_tap("QiguFlyoverReplay"):return false
	if not check(stage.state=="playing" and stage.elapsed<1.0,"Replay starts the full sequence over"):return false
	await create_timer(Flyover.SECONDS+0.35).timeout
	if not check(stage.state=="ended" and not stage.is_processing(),"The replay also ends naturally"):return false
	if not await dd_tap("QiguFlyoverBack"):return false
	if not check(BirdsUI.is_open(app) and not is_instance_valid(stage),"Returning to the boardwalk disposes the personal stage"):return false
	app.view.reduced_motion=true
	app.sound.reduced_motion=true
	if not await dd_tap("QiguWatchFlyover"):return false
	var still:=app.modal.find_child(Flyover.SCENE,true,false) as Flyover.Stage
	if not check(still!=null and still.state=="still" and not still.is_processing() and not button("QiguFlyoverSkip").visible and not button("QiguFlyoverReplay").visible,"Reduced motion immediately displays a still"):return false
	await capture("03-reduced-motion-still")
	await key(KEY_ESCAPE)
	if not check(not Flyover.is_open(app) and not is_instance_valid(still),"Esc leaves the show and frees the still"):return false
	return check(facts().marks==[false,false,false] and not actor.inventory.has(Birds.REWARD),"Viewing and replaying award no items and leave observations untouched")

func one_day(year:int,doy:int,dry:bool) -> bool:
	if not await ds_seed_beimen():return false
	await clock(year,doy,11*60.0)
	if dry:
		BirdsUI.open(app,"board")
		await settle()
		if not await dd_tap("QiguBirdDayRoute"):return false
		if not check(is_instance_valid(app.modal) and app.modal.has_meta("travel_body"),"Opening the guide from Beimen still offers the bus trip"):return false
		await dd_close()
	if not await dd_ride(Wetland.REGION,"00-at-the-bus-stop"):return false
	await capture("00-wetland")
	check(facts().get("mode","")==("outdoor" if dry else "indoor"),"Weather determines the venue")
	check(not app.session.snapshot.has(Birds.KEY),"The raw host record is private")
	check(not world.can_stand(Vector2(Wetland.FLAT_N.position)+HALF),"Mudflat is protected from walking")
	check(not world.can_stand(Vector2(Wetland.LAGOON.position)+HALF),"Open water cannot be walked")
	check(ResourceLoader.exists("res://assets/music/qigu.ogg") and ResourceLoader.exists("res://assets/music/qigu_bird_day.ogg"),"The wetland and show have separate soundtracks")
	if not await visit_wetland("board"):return false
	if not await dd_tap("QiguBirdDayRoute"):return false
	check(is_instance_valid(app.map_view) and app.map_view.festival_pin==Wetland.SITES.board,"Festival detail marks the meeting point on the local map")
	if not route_is("scope0" if dry else "shelter"):return false
	await capture("01-wetland-map")
	if not await dd_tap("QiguMapDeck") or not route_is("deck"):return false
	await capture("01-dusk-boardwalk-route")
	if not await dd_tap("QiguMapNext") or not route_is("scope0" if dry else "shelter"):return false
	await dd_close()
	await key(KEY_M)
	if not route_is("scope0" if dry else "shelter"):return false
	await dd_close()
	if dry and not await exercise_flyover(year,doy):return false
	if not dry and not await visit_wetland("shelter"):return false
	for index in 3:
		if dry and not await visit_wetland("scope%d"%index):return false
		var correct:=Birds.answer(index,year-1)
		if index==0:
			if not await choice((correct+1)%3):return false
			check(not facts().marks[0] and app.modal_feedback.text.contains("線索"),"Wrong observation leaves useful retry feedback")
			await capture("02-observe")
		if not await choice(correct):return false
		check(facts().marks[index],"Record observation %d"%(index+1))
		if dry:
			if not await dd_tap("QiguBirdDayNext") or not route_is(["scope1","scope2","board"][index]):return false
			if index==0:await capture("02-next-observation-route")
			if index==2:await capture("04-claim-route")
			await dd_close()
	if not dry:await dd_close()
	if not await visit_wetland("board"):return false
	if year==1:
		if not await dd_tap("QiguBirdDayClaim"):return false
	else:
		check(not button("QiguBirdDayClaim").visible,"Prior souvenir is not awarded again")
	check(int(world.state.players[player_id].inventory.get(Birds.REWARD,0))==1,"Collect one souvenir across the two years")
	check(world.state.players[player_id].get("collection_acquired",{}).has(Birds.REWARD),"The plaque enters the collection immediately")
	await capture("04-at-the-board")
	await dd_close()
	await clock(year,doy,1080.0 if dry else 1020.0)
	if not await visit_wetland("deck"):return false
	check(facts().watching==dry,"The dusk show depends on weather")
	check(button("QiguWatchFlyover").visible==dry,"Rain hides the show and leaves the boardwalk accessible")
	var score := preload("res://scripts/scene_music.gd").local_track(app.session.snapshot,Wetland.REGION,world.state.players[player_id])
	check((score==Birds.KEY)==dry,"Dusk picks its own music on the clear day")
	await capture("03-dusk" if dry else "03-rain-at-the-deck")
	await dd_close()
	return await dd_ride("beimen","05-return-ticket")

func run() -> void:
	create_timer(120.0).timeout.connect(func():check(false,"Native watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../work/verification-current/qigu-bird-day/gallery")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native Windows renderer"):finish();return
	path=OS.get_environment("TEMP").path_join("qigu-native-%d.json"%OS.get_process_id())
	settings_file=path.get_basename()+".cfg"
	app=preload("res://main.tscn").instantiate()
	app.settings_path=settings_file
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"七股賞鳥旅人",path)==OK,"Isolated island"):finish();return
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
		if not await one_day(year,Birds.OPEN_LAST if small else Birds.OPEN_FIRST,small):finish();return
	finish()

func finish() -> void:
	if not finished:print("QIGU_BIRD_DAY_SCENE checks=%d failures=%d"%[checks,failures])
	super.finish()
