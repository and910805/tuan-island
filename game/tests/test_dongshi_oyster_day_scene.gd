extends "res://tests/test_dongshi_harbor_scene.gd"
## Windows playthrough from the Beimen bus stop. Progression and clock are seeded
## in an isolated save; travel, movement, crafting and decoration use game code.
const E=preload("res://scripts/dongshi_oyster_day.gd")
const OysterUI=preload("res://scripts/dongshi_oyster_day_ui.gd")
const DISPLAY:=Vector2i(47,27)

func set_clock(year:int,day:int,minute:float)->void:
	world.state.time=(float(year*56+day))*1440.0+minute
	refresh()

func oyster()->Dictionary:
	return app.session.snapshot.get(E.VIEW_KEY,{})

func tap_oyster(id:String)->bool:
	await create_timer(0.14).timeout
	return await dd_tap(id)

func check_workbench_fit()->void:
	await dd_page_fit("oyster workshop")
	var scroll:=app.modal.find_child("ModalScroll",true,false) as ScrollContainer
	var footer:Control=app.modal
	if scroll!=null:footer=scroll
	var bounds:=footer.get_global_rect().grow(1.0)
	for name:String in ["OysterHints","OysterSlots","OysterPuts","OysterActions"]:
		var row:=app.modal.find_child(name,true,false) as Control
		dd_ok(row!=null and (not row.is_visible_in_tree() or bounds.encloses(row.get_global_rect())),name+" is visible without scrolling")
	for i in 4:
		var icon:=app.modal.find_child("OysterHint%d"%i,true,false).get_node("Picture") as TextureRect
		dd_ok(icon.texture!=null,"Pattern clue %d has its own pixel art"%(i+1))

func station(site:String)->bool:
	if not await walk_to(E.SITE_CELLS[site]):return false
	await key(KEY_E)
	return dd_ok(OysterUI.is_open(app),"The normal interaction opens the "+site+" station")

func invitation_trip()->bool:
	if not await ds_seed_beimen():return false
	set_clock(0,E.INVITE_DAY,615.0)
	await settle()
	var envelope:=app.hud.get_node_or_null("FestivalLetterIcon") as Button
	if not dd_ok(envelope!=null and envelope.is_visible_in_tree(),"A letter arrives the day before the festival"):return false
	for pressed:bool in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
		event.position=envelope.get_global_rect().get_center()
		event.pressed=pressed
		root.push_input(event)
	await settle()
	var sender:=app.modal.find_child("FestivalLetterFrom",true,false) as Label if is_instance_valid(app.modal) else null
	if not dd_ok(sender!=null and sender.text.contains("阿珠"),"A real click opens the host's invitation"):return false
	var scroll:=app.modal.find_child("ModalScroll",true,false) as Control
	dd_ok(scroll.get_global_rect().grow(1.0).encloses(sender.get_global_rect()),"The full invitation fits at large text")
	await capture("00-invitation")
	if not await dd_tap("FestivalLetterCalendar") or not await dd_tap("CalendarRoute"):return false
	if not dd_ok(app.modal.get_meta("travel_selected","")==DS_REGION,"The calendar selects the coastal bus to Dongshi"):return false
	await capture("00-from-beimen")
	if not await dd_tap("TravelDepart"):return false
	await dd_clear_ribbon()
	return dd_ok(world.player_region(player_id)==DS_REGION,"The bus arrives for the festival")

func workshop(year:int)->bool:
	set_clock(year,E.OPEN_FIRST,575.0)
	await settle()
	if not await station("shed"):return false
	if not dd_ok(oyster().get("phase","")=="open" and oyster().get("rain",false),"The shed opens in the rainy first window"):return false
	await check_workbench_fit()
	if not await tap_oyster("OysterPrepare"):return false
	var pattern:Array=oyster().get("pattern",[])
	if not dd_ok(pattern.size()==4 and oyster().get("stage","")=="threading","Preparation reveals the string and its four-part clue"):return false
	await capture("01-workbench")
	if not await tap_oyster("OysterPut_"+str(pattern[0])):return false
	if not await tap_oyster("OysterSlot0"):return false
	dd_ok(str(oyster().slots[0]).is_empty(),"Clicking a filled slot removes the piece")
	for part:Variant in pattern:
		if not await tap_oyster("OysterPut_"+str(part)):return false
	await check_workbench_fit()
	dd_ok(oyster().get("slots",[])==pattern,"The laid-out string matches its picture")
	await capture("02-threaded")
	if not await tap_oyster("OysterFinish"):return false
	dd_ok(oyster().get("stage","")=="finished","The solo player completes a full string")
	if year==0:
		if not await tap_oyster("OysterClaim"):return false
	else:
		dd_ok(not oyster().get("can_claim",true),"The next year's round cannot duplicate the souvenir")
	dd_ok(int(world.state.players[player_id].inventory.get(E.KEEPSAKE,0))==1,"The inventory holds one souvenir")
	await dd_close()
	return true

func watch_boat(year:int)->bool:
	set_clock(year,E.OPEN_LAST,650.0)
	await settle()
	if not await station("boat"):return false
	if not await tap_oyster("OysterWatch"):return false
	if OysterUI.is_open(app) and button("OysterOutdoors")!=null and button("OysterOutdoors").visible:
		if not await tap_oyster("OysterOutdoors"):return false
	await dd_close()
	set_clock(year,E.OPEN_LAST,654.0)
	await settle()
	var progress:=float(oyster().get("boat_progress",-1.0))
	dd_ok(progress>0.0 and progress<1.0,"The outdoor boat return has a visible halfway state")
	await capture("03-boat-return")
	return true

func build_keepsake()->void:
	if not await dd_ride("home","04-return"):return
	if not await walk_to(DISPLAY+Vector2i(0,2)):return
	app.building=E.KEEPSAKE
	app._select_tool("build")
	app._use_selected_at(DISPLAY)
	refresh()
	await settle()
	var item:=World.key(DISPLAY)
	dd_ok(world.state.objects.get(item,{}).get("type","")==E.KEEPSAKE,"The normal build tool places the souvenir")
	dd_ok(int(world.state.players[player_id].inventory.get(E.KEEPSAKE,0))==0,"Placement consumes the item once")
	app._select_tool("hoe")
	await capture("05-pendant-at-home")
	world.switch_region(Regions.HOME)
	if dd_ok(world.save(),"Save the display"):
		var saved:=World.new()
		dd_ok(saved.load_world(path) and saved.state.objects.get(item,{}).get("type","")==E.KEEPSAKE,"The mounted keepsake survives reopening the world")
	app._select_tool("remove")
	app._use_selected_at(DISPLAY)
	refresh()
	await settle()
	dd_ok(not world.state.objects.has(item) and int(world.state.players[player_id].inventory.get(E.KEEPSAKE,0))==1,"Taking the pendant down returns exactly one")

func run()->void:
	create_timer(105.0).timeout.connect(func():check(false,"Oyster day native watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../outputs/dongshi-oyster-day")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native renderer"):finish();return
	path=OS.get_environment("TEMP").path_join("dongshi-oyster-native-%d.json"%OS.get_process_id())
	settings_file=path.get_basename()+".cfg"
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	app.settings_path=settings_file
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"蚵棚日試玩",path)==OK,"Start the isolated save"):finish();return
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
	preload("res://scripts/wangan_opening_ui.gd").dismiss(app)
	root.size=Vector2i(1024,640)
	size_tag="1024x640"
	app.sound.preferred_text_scale=3
	app._apply_font_scale_tree()
	app.view.reduced_motion=true
	if not await invitation_trip():finish();return
	if not await workshop(0):finish();return
	if not await watch_boat(0):finish();return
	root.size=Vector2i(1280,800)
	size_tag="1280x800"
	app.sound.preferred_text_scale=1
	app._apply_font_scale_tree()
	app.view.reduced_motion=false
	if not await workshop(1):finish();return
	if not await watch_boat(1):finish();return
	await build_keepsake()
	finish()

func finish()->void:
	if not finished:print("DONGSHI_OYSTER_DAY_SCENE checks=%d failures=%d"%[checks,failures])
	super.finish()
