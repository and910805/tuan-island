extends "res://tests/test_chishang_valley_scene.gd"

const Feast=World.CHISHANG_FEAST

func own_feast() -> Dictionary:
	return app.session.snapshot.get(Feast.VIEW_KEY,{})

func click_feast(id:String) -> bool:
	var target:=button(id)
	if not check(target!=null and target.is_visible_in_tree() and not target.disabled,"Active control "+id):return false
	var scroll:=ctl("ModalScroll") as ScrollContainer
	if scroll!=null:scroll.ensure_control_visible(target)
	await settle()
	await mouse_click(target)
	return true

func at_site(site:String) -> bool:
	await close_all()
	world.switch_region(Valley.REGION)
	if not await walk_to(Valley.SITES[site]):return false
	check(app.view.interaction_focus()==Valley.POINT_PREFIX+site,"Interaction prompt points at "+site)
	await key(KEY_E)
	return check(is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout","")==app.ChishangFeastUI.LAYOUT,"E opens the feast panel for "+site)

func meet_walking_host(day:int) -> void:
	# Use the portion of the walk clear of other interaction markers.
	var host_cell:=Vector2i(-1,-1)
	for quarter_minute in range(1,120):
		set_time(day,Feast.SHOW_MINUTE-quarter_minute*0.25)
		var pose:=Feast.host_pose(world.state.time)
		if not pose.get("walking",false):continue
		var position:Vector2=pose.position
		if position.distance_to(Vector2(Valley.SITES.table)+HALF)<3.0 or position.distance_to(Vector2(Valley.SITES.kitchen)+HALF)<3.0:continue
		host_cell=Vector2i(position.floor())
		break
	if not check(host_cell.x>=0,"The host walks between the kitchen and the table"):return
	world.switch_region(Valley.REGION)
	if not await walk_to(host_cell+Vector2i.DOWN):return
	check(app.view.interaction_focus()==Valley.POINT_PREFIX+"host","The interaction prompt follows the walking host")
	await shot("09-walking-host")
	await key(KEY_E)
	var status:=ctl("ChishangStatus") as Label
	check(status!=null and status.text.contains(Feast.HOSTS[0].name),"Pressing E beside the walking host opens their greeting")
	await close_all()

func exercise_feast(year:int) -> void:
	var day:=56*(year-1)+Feast.EVENT_DAY
	set_time(day,Feast.OPEN_MINUTE+45)
	refresh()
	if not await open_calendar():return
	if not await press("CalendarTab2"):return
	if not await press("CalendarRow_"+Feast.KEY):return
	check(selected_id()==Feast.KEY,"The festival has a playable calendar entry")
	var programme := ctl("CalendarProgramme") as VBoxContainer
	var schedule_scroll := ctl("CalendarDescription") as ScrollContainer
	if check(programme != null and schedule_scroll != null and programme.get_child_count() == 5, "The calendar shows four programme entries"):
		var farmer := str(Feast.host_for_year(year - 1).name)
		var kitchen := programme.get_child(2) as Label
		var final_show := programme.get_child(3) as Label
		var makeup := programme.get_child(4) as Label
		check(kitchen.text.begins_with("14:00") and kitchen.text.contains(farmer) and kitchen.text.contains("田邊灶"), "The itinerary shows the annual farmer's kitchen stop")
		check(schedule_scroll.get_global_rect().grow(1.0).encloses(kitchen.get_global_rect()), "The farmer's stop is visible before scrolling")
		check(final_show.text.begins_with("17:30") and final_show.text.contains("空手"), "The calendar invites visitors to watch without bringing anything")
		await shot("01-festival-calendar-year-%d" % year)
		schedule_scroll.ensure_control_visible(makeup)
		await settle()
		check(schedule_scroll.get_global_rect().grow(1.0).encloses(makeup.get_global_rect()), "Scrolling reveals the full makeup row")
	if not await press("CalendarRoute"):return
	check(is_instance_valid(app.modal) and str(app.modal.get_meta("travel_selected",""))=="toucheng","The calendar route offers the real first leg")
	await close_all()
	if not await travel("toucheng","ferry"):return
	if not await travel(Valley.REGION,Transit.CHISHANG_ORIGIN_POINT):return
	check(app.sound.music.scene_id==Feast.KEY and app.sound.music.current.playing,"Feast score plays at arrival")
	if not await at_site("thresh"):return
	var host:=str(own_feast().host)
	check(host==Feast.host_for_year(year-1).id,"Annual host reaches the site")
	await shot("02-thresh")
	if not await click_feast("ChishangThresh"):return
	check(own_feast().threshed,"Threshing earns the on-site rice allowance")
	if not await at_site("kitchen"):return
	var actor:Dictionary=world.state.players[player_id]
	var before:int=int(actor.inventory.get("egg",0))
	var pick:="egg" if year==1 else "free"
	await shot("03-kitchen")
	if not await click_feast("ChishangCook_"+pick):return
	check(own_feast().dish==Feast.DISH_BY_ARG[pick] and int(actor.inventory.get("egg",0))==before-int(year==1),"Recipe and ingredient debit match selection")
	await close_all()
	world.switch_region(Valley.REGION)
	if not await walk_to(Valley.SITES.table):return
	await shot("07-table-before-opening")
	if not await at_site("table"):return
	var watch:=button("ChishangWatch")
	check(watch!=null and watch.disabled,"Show is locked before 17:30")
	await close_all()
	if year==1:await meet_walking_host(day)
	world.switch_region(Valley.REGION)
	if not await walk_to(Valley.SITES.table):return
	set_time(day,Feast.SHOW_MINUTE+1)
	refresh()
	await shot("08-table-serving")
	if not await at_site("table"):return
	if not await click_feast("ChishangWatch"):return
	check(own_feast().attended,"The server records that the player attended")
	for i in 8:await process_frame
	if not check(is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout","")==app.ChishangShow.LAYOUT,"Accepted watch opens the reveal"):return
	var stage:=ctl("ChishangShowStage")
	check(stage!=null and bool(stage.get_meta("static"))==(year==2),"Show honors reduced motion")
	await create_timer(2.6 if year==1 else 0.2).timeout
	var skip:=button("ChishangShowSkip")
	var show_scroll:=ctl("ModalScroll") as ScrollContainer
	check(skip!=null and show_scroll!=null and show_scroll.get_global_rect().encloses(skip.get_global_rect()),"The reveal button fits without scrolling")
	await shot("04-reveal")
	if not await click_feast("ChishangShowSkip"):return
	if year==1:
		if not await click_feast("ChishangClaim"):return
		check(own_feast().claimed and int(actor.inventory.get(Feast.REWARD,0))==1,"Rice basket appears in inventory once")
	else:
		check(own_feast().claimed and int(own_feast().history.size())==2,"The second annual story preserves the first")
	await close_all()
	await key(KEY_J)
	if not await click_feast("ChishangFeastBookmark"):return
	check(ctl("ChishangJournalCard%d"%(year-1))!=null and ctl("ChishangJournalCard%d"%year)==null,"The handbook shows exactly one card per attended year")
	await shot("05-journal")
	if year==2:
		if not await click_feast("ChishangJournalReplay1"):return
		var dialogue:=ctl("ChishangShowDialogue") as Label
		check(dialogue!=null and dialogue.text.contains(Feast.HOSTS[0].name),"A historical replay uses the original year's host")
		if not await click_feast("ChishangShowSkip"):return
		check(ctl("ChishangFeastJournal")!=null,"The old film returns to the handbook")
	await close_all()
	if not await travel("toucheng",Transit.CHISHANG_STATION_ID):return
	if not await travel("home","street"):return
	if year==2:
		world.switch_region("home")
		var position:=point()
		var tile:=Vector2i(position.floor())
		var build_cell:=Vector2i(-1,-1)
		for offset:Vector2i in [Vector2i(-1,-1),Vector2i(-2,0),Vector2i(0,2),Vector2i(-2,1),Vector2i(2,0),Vector2i(0,-2)]:
			var candidate:=tile+offset
			if world.can_stand(Vector2(candidate)+HALF) and not world.protected(candidate):
				build_cell=candidate
				break
		if not check(build_cell.x>=0,"Find a usable home tile for the basket"):return
		var built:=world.act(player_id,"feast-basket-place","build",build_cell,Feast.REWARD)
		check(built.ok and world.state.objects.get(World.key(build_cell),{}).get("type")==Feast.REWARD,"The received basket is a placeable decoration")
		refresh()
		await shot("06-basket-at-home")

func run() -> void:
	create_timer(110.0).timeout.connect(func():check(false,"Rice feast watchdog");finish())
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../work/verification-current/chishang-festival-life/native")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native window"):finish();return
	path=OS.get_environment("TEMP").path_join("chishang-feast-%d.json"%OS.get_process_id())
	settings=path.get_basename()+".cfg"
	var fixture:=World.new()
	fixture.save_path=path
	fixture.state.picnic=true
	fixture.state.board=true
	if not check(fixture.save(),"Save prerequisite picnic island"):finish();return
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	app.settings_path=settings
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"共餐訪客",path)==OK,"Start isolated island"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	world.state.players[player_id].inventory.egg=1
	app.playing=true
	refresh()
	await settle()
	if app.WanganUI.card_open(app):await key(KEY_E)
	var viewports:=[Vector2i(1024,640),Vector2i(1280,800)]
	for i:int in viewports.size():
		root.size=viewports[i]
		size_tag="%dx%d"%[root.size.x,root.size.y]
		app.sound.preferred_text_scale=3 if i==0 else 1
		app.view.reduced_motion=i==1
		app.sound.reduced_motion=i==1
		app._apply_font_scale_tree()
		await settle()
		await exercise_feast(i+1)
		if failures>0:break
	finish()
