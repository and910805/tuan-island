extends "res://tests/test_spring_garden_scene.gd"

const Festival = World.HUAZHAI
const FestivalArt = preload("res://scripts/huazhai_festival_art.gd")

func board_open() -> bool:
	if not await walk_to(Festival.BOARD):
		return false
	await key(KEY_E)
	return await press("FestivalCalendarLink") and await press("CalendarRow_huazhai") and await press("CalendarGuide")

func verify_stall(year: int, item: String, other: String) -> bool:
	var heading:=app.modal.find_child("HuazhaiSeasonalYear",true,false) as Label
	var seasonal:=button("HuazhaiBuy_"+item)
	var art:=app.modal.find_child("HuazhaiSeasonalArt",true,false) as TextureRect
	var scroll:=app.modal.find_child("ModalScroll",true,false) as ScrollContainer
	if not check(heading!=null and heading.text.contains(str(year)) and seasonal!=null and art!=null and art.texture!=null,
		"The current year offers the matching named lantern with pixel art"):
		return false
	check(button("HuazhaiBuy_"+other)==null,"The other year's lantern is absent from the shop")
	for available:Button in [seasonal,button("HuazhaiBuy_paper_tea_lamp"),button("HuazhaiBuy_flower_pot")]:
		check(available!=null and scroll.get_global_rect().encloses(available.get_global_rect()),"Every offer is fully visible without scrolling")
	return true

func buy_seasonal(item: String) -> bool:
	var person:Dictionary=world.state.players[player_id]
	var before:int=person.coins
	var held:=int(person.inventory.get(item,0))
	if not await press("HuazhaiBuy_"+item):return false
	person=world.state.players[player_id]
	return check(int(person.coins)==before-Festival.SEASONAL_LANTERN_PRICE and int(person.inventory.get(item,0))==held+1,
		"Buying the annual lantern charges once and adds the art item")

func place_market_lantern() -> void:
	var item:=Festival.WAVE_LANTERN
	var target:=Vector2i(-1,-1)
	for index:int in 16:
		var cell:=Vector2i(50+index%4,22+floori(float(index)/4.0))
		if not world.blocked(cell) and not world.state.objects.has(World.key(cell)):
			target=cell
			break
	if not check(target.x>=0,"Find a clean placement cell") or not await walk_to(target+Vector2i.RIGHT):return
	app._build_menu()
	if not await press("BuildTab2") or not await press("BuildSlot_"+item+"_2"):return
	await capture("07-build-preview")
	if not await press("BuildPlace"):return
	if not check(app.building==item,"The normal build folio equips the purchased lantern"):return
	app._perform_build_action("build",target,app.building)
	refresh()
	await settle()
	check(world.state.objects.get(World.key(target),{}).get("type", "")==item and not world.blocked(target),
		"Placement displays the lantern on the map and the tile stays walkable")
	app._select_tool("hoe")
	app.toast.hide()
	await capture("08-placed-lantern")

func exercise_lantern_route(reduced: bool) -> void:
	world.state.erase(Festival.KEY)
	world.state.players[player_id].inventory.erase(Festival.KEEPSAKE)
	world.state.players[player_id].coins = 500
	app.view.reduced_motion = reduced
	refresh()
	check(World.Village.resident_cell(app.session.snapshot, "milu") == World.Village.FESTIVAL_SPOTS.milu,
		"Milu joins the public festival gathering")
	if not await board_open() or not await press("HuazhaiStallRoute"):
		return
	check(app.map_view.home_route == "huazhai:stall" and app.map_view.home_route_cells.size() > 1,
		"The calendar shows a walkable route to the lantern stall")
	var route_hint := app.modal.find_child("HomeWalkRouteStatus", true, false) as Label
	check(route_hint != null and route_hint.text.contains("手作燈攤") and route_hint.size.y <= 64.0,
		"The route hint fits in its own row at the selected text size")
	await capture("00-route")
	if not await press("LocalMapTravel"):
		return
	await key(KEY_ESCAPE)
	if not await walk_to(Festival.STALL_CELL + Vector2i.DOWN):
		return
	app.toast.hide()
	await capture("00-venue")
	await key(KEY_E)
	if not check(is_instance_valid(app.modal) and app.modal.find_child("HuazhaiStallStory", true, false) != null,
			"The festival stall can be visited before joining the riddles"):
		return
	if not verify_stall(1,Festival.PLUM_LANTERN,Festival.WAVE_LANTERN):return
	await capture("00-stall")
	var item: String = Festival.STALL_OFFERS.keys().front()
	var coins: int = world.state.players[player_id].coins
	var amount: int = world.state.players[player_id].inventory.get(item, 0)
	if not await press("HuazhaiBuy_" + item):
		return
	check(world.state.players[player_id].coins == coins - int(Festival.STALL_OFFERS[item])
		and int(world.state.players[player_id].inventory.get(item, 0)) == amount + 1,
		"Buying one decoration charges the displayed price and adds one item")
	if not await buy_seasonal(Festival.PLUM_LANTERN):return
	await key(KEY_ESCAPE)
	if not await board_open() or not await press("HuazhaiJoin"):
		return
	var status := app.modal.find_child("FestivalCalendarStatus", true, false) as Label
	check(status != null and status.text.contains("0 / 3"), "The calendar explains the first action after joining")
	await capture("01-joined")
	if not await press("HuazhaiRoute"):
		return
	check(app.map_view.home_route == "huazhai:1" and app.map_view.home_route_cells.size() > 1,
		"The calendar sends the player toward the next unlit lantern")
	if not await press("LocalMapTravel"):
		return
	await key(KEY_ESCAPE)
	for stop: int in Festival.STATION_CELLS:
		if not await walk_to(Festival.STATION_CELLS[stop]):
			return
		app.toast.hide()
		app.view.queue_redraw()
		if stop == 1:
			await capture("02-before")
		await key(KEY_E)
		if not check(is_instance_valid(app.modal) and int(app.modal.get_meta("huazhai_festival_page", 0)) == stop,
				"The interaction key opens the matched lantern riddle"):
			return
		check(app.modal.size.x <= 520.5 and root.get_visible_rect().encloses(app.modal.get_global_rect()), "The riddle leaves the surrounding lane visible")
		var reading := app.modal.find_child("ModalScroll", true, false) as Control
		var last_choice := app.modal.find_child("HuazhaiAnswer2", true, false) as Control
		check(reading.get_global_rect().encloses(last_choice.get_global_rect()), "All three choices are visible without scrolling")
		if stop == 1:
			await capture("03-riddle")
			if not await press("HuazhaiAnswer1"):
				return
			check(app.session.snapshot[Festival.VIEW_KEY].lit.is_empty(), "Wrong answer leaves the lantern dark and retryable")
		if not await press("HuazhaiAnswer%d" % (stop - 1)):
			return
		check(stop in app.session.snapshot[Festival.VIEW_KEY].lit, "Right answer is visible in the shared progress")
		await key(KEY_ESCAPE)
		if stop == 1:
			app.toast.hide()
			await capture("04-after")
	if not await board_open() or not await press("HuazhaiFinale"):
		return
	check(app.modal.has_meta("huazhai_finale_shown"), "Accepted finale reveals the local performance")
	check(app.modal.find_child("HuazhaiRiceTurtle", true, false) != null, "The rice-turtle sprite is part of the finale")
	var caption := app.modal.find_child("FestivalCalendarStatus",true,false) as Label
	check(caption != null and caption.text.contains("〔風鈴聲〕"),"Personal finale has a caption even at zero volume")
	var final_scroll := app.modal.find_child("ModalScroll", true, false) as ScrollContainer
	var final_bar := final_scroll.get_v_scroll_bar()
	check(final_bar.max_value <= final_bar.page + 1.0, "The finale fits without scrolling")
	check(int(world.state.players[player_id].inventory.get(Festival.KEEPSAKE, 0)) == 1, "The first finale awards one lantern")
	await create_timer(1.55).timeout
	await capture("05-finale")
	app.sound.activity_captions = false
	if not await press("HuazhaiFinale"):
		return
	check(not caption.text.contains("〔風鈴聲〕") and caption.text.contains("米龜"),"Caption preference hides the sound description but retains visual context")
	app.sound.activity_captions = true
	check(int(world.state.players[player_id].inventory.get(Festival.KEEPSAKE, 0)) == 1, "Replaying never awards a second lantern")
	await key(KEY_ESCAPE)

func exercise_new_edition() -> void:
	var year_seconds: float = World.WEATHER.DAY_SECONDS * Festival.YEAR_DAYS
	world.state.time = year_seconds + World.WEATHER.DAY_SECONDS * Festival.PREP_DAY + 600.0
	refresh()
	await settle()
	var snapshot: Dictionary = app.session.snapshot
	var last: Dictionary = snapshot[Festival.VIEW_KEY]
	check(last.lit.size() == 3 and not last.current_edition, "Last year's three lit lamps remain archived")
	var prep_points:=FestivalArt.points(snapshot)
	check(FestivalArt.cells(snapshot).size() == 3 and prep_points.size() == 3,
		"Preparation offers a shade interaction at each lamp")
	for point:String in prep_points:
		check(point.begins_with(FestivalArt.PREP_PREFIX), "Preparation does not restore last year's riddle prompts")

	world.state.time = year_seconds + 9.0 * World.WEATHER.DAY_SECONDS + 1140.0
	refresh()
	await settle()
	check(FestivalArt.points(app.session.snapshot).keys() == [FestivalArt.STALL_POINT],
		"Opening night offers the public stall without last year's riddle prompts")
	if not await walk_to(Festival.STALL_CELL+Vector2i.DOWN):return
	await key(KEY_E)
	if not verify_stall(2,Festival.WAVE_LANTERN,Festival.PLUM_LANTERN):return
	await capture("06-even-year-stall")
	if not await buy_seasonal(Festival.WAVE_LANTERN):return
	await key(KEY_ESCAPE)
	if not await board_open():
		return
	var finale := app.modal.find_child("HuazhaiFinale", true, false) as Button
	check(finale.visible and finale.text == "補看上屆點燈", "The archived show has a distinct replay caption")
	if not await press("HuazhaiJoin"):
		return
	var open: Dictionary = app.session.snapshot[Festival.VIEW_KEY]
	check(open.current_edition and open.joined and open.lit.is_empty(), "This year's lantern route starts unlit")
	check(FestivalArt.points(app.session.snapshot).size() == 4, "All three current riddle prompts appear after joining")
	check(int(world.state.players[player_id].inventory.get(Festival.KEEPSAKE, 0)) == 1,
		"Joining a new edition preserves the past keepsake without granting another")
	await capture("06-new-edition")
	await key(KEY_ESCAPE)

func exercise_public_caption() -> void:
	if not await walk_to(Festival.BOARD):return
	var last_light:float=(Festival.YEAR_DAYS+Festival.FEST_DAY)*World.WEATHER.DAY_SECONDS+Festival.OPEN_END-1.0
	world.state.time=last_light
	refresh()
	app.sound.master_volume = 0.0
	app.toast_time = 0.0
	app.activity_caption_time = 0.0
	var other := "huazhai-caption-other-player"
	world.add_player(other,"點燈島民",Vector2(Festival.BOARD)+Vector2(0.5,0.5))
	if not check(world.act(other,"caption-join",Festival.ACTION,Festival.BOARD,"join").ok,"Another player joins the public venue"):return
	refresh()
	await settle()
	app._open_modal("測試中的手冊",false,true)
	if not check(world.act(other,"caption-finale",Festival.ACTION,Festival.BOARD,"finale").ok,"Another player triggers the public finale"):return
	refresh()
	await settle()
	check(not app.activity_caption.visible and app.huazhai_caption_until>0,"An open menu holds a nearby caption instead of covering the page")
	await key(KEY_ESCAPE)
	check(app.activity_caption.visible and app.activity_caption.text==FestivalArt.SHOW_CAPTION,"A nearby player sees the public caption at zero volume")
	await capture("09-public-caption-muted")
	app.activity_caption_time = 1.0
	refresh()
	check(app.activity_caption_time==1.0,"An unchanged show snapshot does not repeat its caption")
	var lit:Dictionary=app.session.snapshot
	var viewer:String=app.session.own_id
	check(not FestivalArt.sees_live_show({},lit,viewer),"Joining after the turtle is lit does not replay the announcement")
	var prior:=lit.duplicate()
	prior.huazhai_public_show=false
	var far:=lit.duplicate(true)
	far.players[viewer].x=FestivalArt.DISPLAY_CELL.x+10.0
	check(not FestivalArt.sees_live_show(prior,far,viewer),"Players out of range do not see the local festival announcement")
	world.state.time=last_light+1.0
	refresh()
	await settle()
	check(Festival.calendar(world.state.time).phase=="after" and app.session.snapshot.get("huazhai_public_show",false),"The late show stays visible at 23:00")
	await capture("10-still-lit-after-close")
	world.state.time=last_light+8.0
	refresh()
	await settle()
	check(app.session.snapshot.get("huazhai_public_show",true)==false,"The late show ends eight game minutes after it began")
	await capture("11-show-ended")

func run() -> void:
	create_timer(100.0).timeout.connect(func(): check(false, "Native suite watchdog"); finish())
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			output = arg.trim_prefix("--capture-dir=")
	if output.is_empty():
		output = ProjectSettings.globalize_path("res://../outputs/huazhai-festival")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name() != "headless", "Native renderer"):
		finish()
		return
	path = OS.get_environment("TEMP").path_join("huazhai-native-%d.json" % OS.get_process_id())
	app = preload("res://main.tscn").instantiate()
	app.village_art_preview = true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0, "燈路試玩島民", path) == OK, "Start isolated native save"):
		finish()
		return
	world = app.session.world
	player_id = app.session.profile.token
	world.state.picnic = true
	world.state.board = true
	world.state.time = 9.0 * World.WEATHER.DAY_SECONDS + 1140.0
	var safe: Vector2 = world.safe_arrival(Vector2(Festival.BOARD) + Vector2(0.5, 1.5), player_id)
	world.state.players[player_id].x = safe.x
	world.state.players[player_id].y = safe.y
	app.playing = true
	app.sound.activity_captions = true
	app.sound.master_volume = 0.0
	refresh()
	await settle()
	if app.WanganUI.card_open(app):
		await key(KEY_E)
	for extent: Vector2i in [Vector2i(1024, 640), Vector2i(1280, 800)]:
		root.size = extent
		size_tag = "%dx%d" % [extent.x, extent.y]
		app.sound.preferred_text_scale = 3 if extent.x == 1024 else 1
		app._apply_font_scale_tree()
		await exercise_lantern_route(extent.x == 1024)
	var before := World.Village.lantern_festival_line(app.session.snapshot, "milu")
	var later: Dictionary = app.session.snapshot.duplicate()
	later.time += World.WEATHER.DAY_SECONDS * Festival.YEAR_DAYS
	check(World.Village.lantern_festival_line(later, "milu") != before, "A later year gives Milu a different festival line")
	await exercise_new_edition()
	await place_market_lantern()
	await exercise_public_caption()
	check(World.Village.resident_cell(app.session.snapshot, "milu") == World.Village.NPCS.milu.cell,
		"At 23:00 the resident returns to the ordinary schedule")
	finish()

func finish() -> void:
	if finished:
		return
	finished = true
	if is_instance_valid(app):
		app.session.shutdown()
	for suffix: String in ["", ".bak", ".writer-lock"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	print("HUAZHAI_SCENE checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0 or checks == 0))
