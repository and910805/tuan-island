extends "res://tests/test_xinpu_persimmon_day_scene.gd"
## Native Windows acceptance flow for 東港・港邊船匠夜 (region "donggang"), reached from Meinong by the plain bus.
## Run (normal window, no --headless):
##   Godot.exe --path game --script res://tests/test_donggang_shipwright_scene.gd -- [--capture-dir=<dir>]
## Matrix: 1024x640 @125% text + reduced motion, festival year 1 (rest state = "upcoming", autumn day 10)
##         1280x800 regular, festival year 4 (rest state = gap year 2 "rest").
## PRESET (disclosed): isolated host save in %TEMP%; picnic/board/chapter-one flags and the salt letter gate
##   (SaltFixture.seed_salt_access, after host); actor written into Meinong on the bus arrival with travel_book
##   visited {home,tianwei,beimen,meinong}; world time written directly (xp_clock).
## REAL: Meinong bus E -> SelectRoute_donggang -> TravelDepart (dd_ride) east, walking to every site, E at each site,
##   actual DonggangColor_*/DonggangFlag_*/DonggangClaim/DonggangLights/DonggangOverview button presses, return ride.
## Home display: the earned boat is placed and lifted by the real world rules. The home
## arrival and unvisited-reader flag are seeded to exercise the focused E action at two sizes.
## Screenshots: *-dock, *-source-history (illustrated story + sources), *-evening (lights + 18:00 world light).
## ASSUMPTIONS: Meinong station is a real bus gate (Transit.points("meinong").bus); a gap/pre-festival phase
##   keeps every DonggangColor_* disabled but still opens DonggangOverview; claim/paint go through DonggangUI.

const Ship := World.DONGGANG_SHIPWRIGHT
const ShipUI := preload("res://scripts/donggang_shipwright_ui.gd")
const Host := preload("res://scripts/donggang_shipwright_host.gd")
const HostArt := preload("res://scripts/donggang_shipwright_host_art.gd")
const HistoryIndex := preload("res://scripts/history_index.gd")
const HistoryStage := preload("res://scripts/donggang_memory_stage.gd")
const DG_MEINONG := "meinong"

func dg_view() -> Dictionary:
	return app.session.snapshot.get(Ship.VIEW_KEY, {})

func dg_enabled(pattern: String) -> int:
	var n := 0
	for node in app.modal.find_children(pattern, "Button", true, false):
		if (node as Button).is_visible_in_tree() and not (node as Button).disabled:n += 1
	return n

func dg_seed_meinong() -> bool:
	if is_instance_valid(app.modal):app._close_modal()
	var person := xp_person()
	person.region = DG_MEINONG
	for stop in ["home", "tianwei", "beimen", DG_MEINONG]:person.travel_book.visited[stop] = true
	var stand: Vector2 = Transit.STATIONS[DG_MEINONG].arrival
	person.x = stand.x
	person.y = stand.y
	world.switch_region(DG_MEINONG)
	refresh()
	await settle()
	await dd_clear_ribbon()
	return dd_ok(app.session.snapshot.get("region_id", "") == DG_MEINONG, "The view shows Meinong after the seed")

## Walk to a site, check the real focus prompt, optionally shoot the scene, then E opens the site page.
func dg_visit(site: String, shot: String = "", guided := false) -> bool:
	var cell: Vector2i = Ship.SITE_CELLS[site]
	if guided:
		if not await dg_walk_from_map(site):return false
	elif not await walk_to(cell):return false
	var want: String = World.DONGGANG_POINT_PREFIX + site
	dd_center_on(cell)
	if dd_ok(app.view.interaction_focus() == want, "Interaction focus at %s is %s (got '%s')" % [site, want, app.view.interaction_focus()]):
		await dd_prompt_drawn(want)
	if shot != "":await capture(shot)
	await key(KEY_E)
	if not dd_ok(ShipUI.is_open(app), "E opens the %s page" % site):return false
	dd_ok(str(app.modal.get_meta(ShipUI.SITE_META, "")) == site, "The opened page is the %s site" % site)
	refresh()
	await settle()
	return true

func dg_walk_from_map(site: String) -> bool:
	if site == "flags":
		app._calendar_open_route(Ship.KEY, Ship.REGION)
		await settle()
	else:
		await key(KEY_M)
	if not dd_ok(is_instance_valid(app.map_view) and app.map_view.walking_site.get("cell") == Ship.SITE_CELLS[site],
		"Harbor map leads to the current "+site+" step"):return false
	var route: Array[Vector2i] = app.map_view.walking_site_route_cells.duplicate()
	if site in ["flags", "pier"] and not dg_view().get("watching", false):
		dd_ok(route.size() > 1, "Route has walkable steps to "+site)
		await capture("walk-to-"+site)
	world.switch_region(Ship.REGION)
	for tile: Vector2i in route:
		var goal := dd_cell(tile)
		for tick in range(7):
			var delta := goal-point()
			world.move_player(player_id, delta.normalized(), minf(delta.length(),0.25)/World.MOVE_TILES_PER_SECOND)
		if not dd_ok(point().distance_to(goal) < 0.01, "Walked the map waypoint "+str(tile)):return false
	refresh()
	await settle()
	var status := app.modal.find_child("WalkDestinationStatus", true, false) as Label
	if not dd_ok(status != null and status.text.begins_with("已到"), "The map recognizes arrival at "+site):return false
	if site == "flags":
		await key(KEY_ESCAPE)
		dd_ok(is_instance_valid(app.modal) and app.modal.get_meta("fc_sel", "") == Ship.KEY, "Map returns to the selected festival")
	await dd_close()
	return true

func dg_feedback() -> String:
	return app.modal_feedback.text if is_instance_valid(app.modal_feedback) else ""

func dg_history_from_map() -> bool:
	await key(KEY_M)
	if not await xp_tap("MapPlaceMemory"):return false
	dd_ok(app.modal.get_meta("history_index_place","")=="donggang","The local map opens the Donggang history filter")
	await capture("history-local-index")
	if not await xp_tap("HistoryIndexOpen_"+HistoryIndex.DONGGANG_FACT_ID):return false
	var year := app.modal.find_child("DonggangHistoryYear",true,false) as Label
	var source := app.modal.find_child("DonggangHistorySource1",true,false) as LinkButton
	dd_ok(year!=null and year.text.contains("1973") and source!=null and source.uri.begins_with("https://"),"1973 has a year label and a primary source")
	await dd_page_fit("Donggang recorded history")
	await capture("history-record-1973")
	if not await xp_tap("DonggangHistoryBack"):return false
	dd_ok(app.modal.get_meta("history_index_place","")=="donggang","The source card returns to the filtered history index")
	if not await xp_tap("HistoryIndexBack"):return false
	dd_ok(app.modal.get_meta("life_modal_layout","")=="island_map","The filtered index returns to the local map")
	await dd_close()
	return true

func dg_history_from_journal() -> bool:
	await key(KEY_J)
	if not await xp_tap("HistoryJournalBookmark"):return false
	if not await xp_tap("HistoryIndexButton"):return false
	if not await xp_tap("HistoryIndexPlace_donggang"):return false
	if not await xp_tap("HistoryIndexOpen_"+HistoryIndex.DONGGANG_STORY_ID):return false
	var label := app.modal.find_child("DonggangHistoryLabel",true,false) as Label
	dd_ok(label!=null and label.text.contains("原創") and app.modal.find_child("DonggangHistoryYear",true,false)==null,"Ah-Hai's story is marked as fiction without a real-world date")
	dd_ok(app.session.snapshot.get("region_id","")==DG_MEINONG,"The journal story opens outside Donggang")
	await dd_page_fit("Ah-Hai's dock story")
	await capture("history-journal-story")
	var stage:=app.modal.find_child("DonggangHistoryStage",true,false) as HistoryStage
	if not dd_ok(stage!=null,"The journal includes the illustrated dock memory"):return false
	var started_at:float=world.state.time
	if not await xp_tap("DonggangHistoryPlay"):return false
	if not app.view.reduced_motion:
		await create_timer(2.2).timeout
		dd_ok(stage.is_playing() and stage.beat_index()==1,"The dock memory advances to the painted boat")
		await capture("history-story-painted")
		if not await xp_tap("DonggangHistorySkip"):return false
	dd_ok(stage.is_finished() and stage.beat_index()==2,"The final lit boat is available with and without motion")
	dd_ok(is_equal_approx(float(world.state.time),started_at),"Memory playback leaves island time untouched")
	await capture("history-story-lantern")
	if not await xp_tap("DonggangHistoryPlay"):return false
	dd_ok(stage.beat_index()==(2 if app.view.reduced_motion else 0),"The replay starts from the correct frame")
	await dd_close()
	return true

func dg_talk(site:String, tag:String, show_map:bool) -> bool:
	var visit:=Host.visit(app.session.snapshot)
	if not dd_ok(visit.get("site")==site,"The shipwright is by the %s station" % site):return false
	if not await walk_to(visit.cell+Vector2i.DOWN):return false
	dd_center_on(visit.cell)
	if not dd_ok(app.view.interaction_focus()==Host.POINT,"The walking route reaches the shipwright interaction"):return false
	await dd_prompt_drawn(Host.POINT)
	await capture(tag+"-harbor")
	await key(KEY_E)
	var portrait := app.modal.find_child("DonggangHostPortrait",true,false) as TextureRect if is_instance_valid(app.modal) else null
	if not dd_ok(portrait!=null and portrait.texture==HostArt.portrait(),"E opens the shipwright's portrait"):return false
	var line := app.modal.find_child("DonggangHostLine",true,false) as Label
	dd_ok(line!=null and line.text==visit.line,"The line matches this year and stop")
	await dd_page_fit("shipwright "+site)
	await capture(tag+"-dialogue")
	if show_map:
		if not await xp_tap("DonggangHostMap"):return false
		dd_ok(is_instance_valid(app.map_view),"The shipwright opens the harbor map")
		await capture(tag+"-map")
		await key(KEY_ESCAPE)
		dd_ok(is_instance_valid(app.modal) and app.modal.find_child("DonggangHostPortrait",true,false)!=null,"Escape returns from the harbor map to the shipwright")
	await dd_close()
	return true

## Pre-festival (year 1) or gap year (year 2): workshop and story only, nothing can be painted.
func dg_rest(year: int, day: int, tag: String) -> bool:
	await xp_clock(year, day, 630.0)
	var phase: String = str(Ship.calendar(world.state.time).phase)
	dd_ok(phase == ("upcoming" if year == 1 else "rest"), "Rest state phase is %s (got %s)" % [("upcoming" if year == 1 else "rest"), phase])
	if not await dg_visit("paint"):return false
	await dd_page_fit("rest paint")
	dd_ok(not bool(dg_view().get("can_paint", true)) and not bool(dg_view().get("can_flag", true)), "The view offers no painting or flags")
	dd_ok(dg_enabled("DonggangColor_*") == 0, "Every colour button is disabled in the rest state")
	xp_seq += 1
	var refused := world.act(player_id, "dg-rest-%d" % xp_seq, Ship.ACTION, Ship.SITE_CELLS.paint, "paint:blue")
	dd_ok(not bool(refused.get("ok", true)) and str(refused.get("message", "")) == (Ship.NOT_OPEN if year == 1 else Ship.NOT_FESTIVAL), "The real server rule refuses painting (%s)" % str(refused.get("message", "")))
	dd_ok(str(dg_view().get("color", "")) == "", "Nothing was painted")
	await dd_close()
	if not await dg_visit("guide"):return false
	if not await xp_tap("DonggangOverview"):return false
	var story := app.modal.find_child("DonggangStory", true, false) as Label
	dd_ok(story != null and story.is_visible_in_tree() and story.text.contains("阿海的船塢回憶"), "The workshop story is readable")
	var portrait := app.modal.find_child("DonggangPortrait", true, false) as TextureRect
	dd_ok(portrait != null and portrait.is_visible_in_tree() and portrait.texture != null, "Ah-Hai has a visible pixel portrait")
	var scene := app.modal.find_child("DonggangScene", true, false) as TextureRect
	dd_ok(scene != null and scene.texture != null, "The page shows the illustrated harbor scene")
	for i in 2:
		var link := app.modal.find_child("DonggangSource%d" % (i + 1), true, false) as LinkButton
		dd_ok(link != null and link.is_visible_in_tree() and link.uri==ShipUI.SOURCES[i][1], "Source link %d is visible and points to the ministry database" % (i + 1))
	dd_ok(app.modal.find_child("DonggangCommunityNote", true, false).text.contains("1973"), "The historical note dates the documented material change")
	await dd_page_fit("story " + tag)
	await capture("02-source-history-" + tag)
	await dd_close()
	return true

func dg_play(year: int, color: String, flag: String) -> bool:
	await xp_clock(year, Ship.OPEN_FIRST, 600.0)
	dd_ok(str(app.session.snapshot.get(Ship.PUBLIC_KEY, {}).get("phase", "")) == "open" and int(dg_view().get("year", 0)) == year, "Open day for festival year %d" % year)
	if not await dg_talk("paint","host-morning",true):return false
	if not await dg_visit("paint","",true):return false
	await dd_page_fit("paint")
	dd_ok(dg_enabled("DonggangColor_*") == Ship.COLORS.size(), "Every colour button is enabled on the open day")
	if not await xp_tap("DonggangColor_" + color):return false
	dd_ok(str(dg_view().get("color", "")) == color, "Painted %s (view %s)" % [color, str(dg_view().get("color", ""))])
	await capture("03-paint")
	await dd_close()
	if not await dg_visit("flags","",true):return false
	await dd_page_fit("flags")
	if not await xp_tap("DonggangFlag_" + flag):return false
	dd_ok(str(dg_view().get("flag", "")) == flag and bool(app.session.snapshot.get(Ship.PUBLIC_KEY, {}).get("done", false)), "Flag %s completes the shared boat" % flag)
	dd_ok(dg_feedback().contains(Ship.BOARD_DONE_SUFFIX), "Flag feedback: " + dg_feedback())
	await capture("04-flag")
	await dd_close()
	var first := int(xp_person().inventory.get(Ship.REWARD, 0)) == 0
	if not await dg_visit("pier", "05-dock",true):return false
	if not dd_ok(bool(dg_view().get("can_claim", false)) and dg_enabled("DonggangClaim") == 1, "The finished boat lets this player claim"):return false
	if not await xp_tap("DonggangClaim"):return false
	dd_ok(dg_feedback().contains(Ship.GOT_FIRST if first else Ship.GOT_CARD), "Claim feedback: " + dg_feedback())
	dd_ok(bool(dg_view().get("card", false)) and not bool(dg_view().get("can_claim", true)) and int(dg_view().get("cards", 0)) == (1 if year == 1 else 2), "Own view holds the card and no more claims (cards %s)" % str(dg_view().get("cards")))
	dd_ok(int(xp_person().inventory.get(Ship.REWARD, 0)) == 1, "Exactly one lifetime model boat is in the inventory (first claim %s)" % str(first))
	await dd_page_fit("claimed pier")
	await capture("06-claim")
	await dd_close()
	await key(KEY_M)
	dd_ok(app.map_view.walking_site.is_empty(), "Claiming clears the daytime work route")
	await dd_close()
	# 18:00: everyone watches; the board stays closed but the harbor lights and the dusk preview work.
	await xp_clock(year, Ship.OPEN_FIRST, float(Ship.SHOW_MINUTE) + 4.0)
	dd_ok(bool(app.session.snapshot.get(Ship.PUBLIC_KEY, {}).get("watching", false)), "From 18:00 the harbor is watching")
	dd_ok(Score.local_track(app.session.snapshot, Ship.REGION, xp_person()) == Ship.KEY, "The evening selects the shipwright night track")
	if not await dg_visit("pier","",true):return false
	dd_ok(dg_enabled("DonggangColor_*") == 0 and dg_enabled("DonggangClaim") == 0, "Evening offers no paint and no second claim")
	if not await xp_tap("DonggangLights"):return false
	if not app.view.reduced_motion:
		await create_timer(2.5).timeout
		if not await xp_tap("DonggangLightsSkip"):return false
	dd_ok(str(app.modal.get_meta(ShipUI.LIGHTS_META, "")) == "done", "The pier lights finish (%s)" % str(app.modal.get_meta(ShipUI.LIGHTS_META, "")))
	var dusk := app.modal.find_child("DonggangDusk", true, false) as ColorRect
	dd_ok(dusk != null and dusk.is_visible_in_tree() and dusk.color.a > 0.3, "The pier page shows the evening lighting")
	await dd_page_fit("evening pier")
	await capture("07-evening-lights")
	await dd_close()
	if not await dg_talk("pier","host-dusk",false):return false
	await xp_clock(year, Ship.OPEN_FIRST, 19.0*60.0+30.0)
	var standard_zoom:float=app.view.zoom
	app.view.zoom=1.0
	dd_center_on(Ship.SITE_CELLS.pier+Vector2i(0,3))
	await capture("09-harbor-night-wide")
	app.view.zoom=standard_zoom
	await capture("08-evening")
	return true

func dg_flow(year: int, rest_year: int, rest_day: int, color: String, flag: String) -> bool:
	await xp_clock(rest_year, rest_day, 630.0)
	if not await dd_ride(Ship.REGION, "00-from-meinong"):return false
	dd_ok(app.session.snapshot.get("region_id", "") == Ship.REGION and point().distance_to(Ship.ARRIVAL) <= 1.5, "Arrival lands by the dock station (%s)" % str(point()))
	dd_ok(xp_person().travel_book.visited.get(Ship.REGION, false) == true, "The travel book stamps Donggang")
	dd_ok(app.sound.music.scene_id == Ship.REGION, "The harbor plays its own soundtrack")
	await capture("01-arrival")
	if not await dg_history_from_map():return false
	if not await dg_rest(rest_year, rest_day, "year%d-rest" % rest_year):return false
	if not await dg_play(year, color, flag):return false
	world.switch_region(Regions.HOME)
	var saved := World.new()
	dd_ok(world.save() and saved.load_world(path) and saved.player_region(player_id) == Ship.REGION, "The save reloads at the dock")
	if not await dd_ride(DG_MEINONG, "09-return"):return false
	dd_ok(world.player_region(player_id) == DG_MEINONG and point().distance_to(dd_cell(Transit.STATIONS[DG_MEINONG].cell)) <= DD_REACH + 0.5, "The return bus lands at Meinong (%s)" % str(point()))
	return await dg_history_from_journal()

func dg_home_display() -> bool:
	await dd_close()
	var person := xp_person()
	person.region = Regions.HOME
	world.switch_region(Regions.HOME)
	world.state.time = floorf(float(world.state.time) / 1440.0) * 1440.0 + 610.0
	var tile := Vector2i(-1, -1)
	for offset in 25:
		var next := Vector2i(48 + offset % 5, 22 + floori(float(offset) / 5.0))
		var stand: Vector2 = Vector2(next + Vector2i.RIGHT) + HALF
		if not world.can_stand(stand):continue
		person.x = stand.x
		person.y = stand.y
		xp_seq += 1
		if world.act(player_id, "dg-display-%d" % xp_seq, "build", next, Ship.REWARD).ok:
			tile = next
			break
	if not dd_ok(tile.x >= 0, "The earned boat can be placed at home"):return false
	var visited: Dictionary = person.travel_book.visited
	visited.erase(Ship.REGION)
	refresh()
	await settle()
	dd_center_on(tile)
	dd_ok(app.view.interaction_focus() == World.key(tile), "The placed boat has a real interaction prompt")
	await dd_prompt_drawn(World.key(tile))
	await capture("20-home-boat")
	await key(KEY_E)
	var source := app.modal.find_child("DonggangPlacedBoatSource", true, false) as Label if is_instance_valid(app.modal) else null
	if not dd_ok(source != null and source.text.contains("屏東東港"), "Even an unvisited viewer can read the exhibit provenance"):return false
	dd_ok(app.modal.find_child("DonggangPlacedBoatStory", true, false) == null, "Reading a boat does not grant a private travel memory")
	await capture("21-boat-visitor")
	await dd_close()
	visited[Ship.REGION] = true
	refresh()
	await settle()
	await key(KEY_E)
	if not await xp_tap("DonggangPlacedBoatStory"):return false
	dd_ok(app.modal.has_meta("donggang_history_page") and app.modal.get_meta("donggang_history_page") == HistoryIndex.DONGGANG_STORY_ID, "The visited viewer can open the shipyard recollection")
	if not await xp_tap("DonggangHistoryBack"):return false
	if not await xp_tap("DonggangPlacedBoatHistory"):return false
	dd_ok(app.modal.get_meta("donggang_history_page") == HistoryIndex.DONGGANG_FACT_ID, "The fact card opens independently of the fictional story")
	if not await xp_tap("DonggangHistoryBack"):return false
	dd_ok(app.modal.find_child("DonggangPlacedBoatSource", true, false) != null, "The return button restores the boat card")
	await capture("22-boat-return")
	await dd_close()
	xp_seq += 1
	dd_ok(world.act(player_id, "dg-display-%d" % xp_seq, "remove", tile, "").ok and int(person.inventory.get(Ship.REWARD, 0)) == 1, "The original boat returns to the backpack")
	return true

func run() -> void:
	create_timer(150.0).timeout.connect(func():check(false, "Donggang shipwright native watchdog");finish())
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output = arg.trim_prefix("--capture-dir=")
	if output.is_empty():output = ProjectSettings.globalize_path("res://../outputs/donggang-shipwright")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name() != "headless", "Native Windows renderer"):finish();return
	path = OS.get_environment("TEMP").path_join("donggang-native-%d.json" % OS.get_process_id())
	settings_file = path.get_basename() + ".cfg"
	app = preload("res://main.tscn").instantiate()
	app.settings_path = settings_file
	app.village_art_preview = true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0, "東港旅人", path) == OK, "Start isolated island"):finish();return
	world = app.session.world
	player_id = app.session.profile.token
	world.state.picnic = true
	world.state.board = true
	world.state.chapter_one.shipped = true
	world.state.chapter_one.watered = true
	SaltFixture.seed_salt_access(world, [player_id])
	app.playing = true
	app.menu.hide()
	app.hud.show()
	preload("res://scripts/wangan_opening_ui.gd").dismiss(app)
	var plan := [[Vector2i(1024, 640), 1, 1, 10, "blue", "fish"], [Vector2i(1280, 800), 4, 2, 34, "yellow", "lantern"]]
	for row: Array in plan:
		if not await dg_seed_meinong():finish();return
		root.size = row[0]
		size_tag = "%dx%d" % [row[0].x, row[0].y]
		dd_mode = size_tag
		app.sound.preferred_text_scale = 3 if row[0].x == 1024 else 1
		app._apply_font_scale_tree()
		app.view.reduced_motion = row[0].x == 1024
		app.sound.reduced_motion = app.view.reduced_motion
		if not await dg_flow(row[1], row[2], row[3], row[4], row[5]):finish();return
		if not await dg_home_display():finish();return
	finish()

func finish() -> void:
	if not finished:print("DONGGANG_SHIPWRIGHT_SCENE checks=%d failures=%d" % [checks, failures])
	super.finish()
