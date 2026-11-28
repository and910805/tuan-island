extends "res://tests/test_dongshi_harbor_scene.gd"
## Native Windows acceptance flow for 新埔・柿餅曬秋日 (region "xinpu"), reached from Nanliao.
## Run (normal window, no --headless):
##   Godot.exe --path game --script res://tests/test_xinpu_persimmon_day_scene.gd -- [--capture-dir=<dir>]
## Matrix: 1024x640 @125% text + reduced motion (year 1, sunny open day, racks route)
##         1280x800 regular (year 2, open day from 14:00 local shower, rain-shelter route).
## PRESET (disclosed): isolated host save in %TEMP%; picnic/board/chapter-one flags; actor written into Nanliao on
##   the station arrival with travel_book visited {home,yingge,nanliao}; world time written directly.
## REAL: Nanliao bus gate E -> SelectRoute_xinpu -> TravelDepart (dd_ride), walking to every site, E at each site,
##   XinpuSlot*/XinpuDir*/XinpuClaim buttons, M map, return bus E -> SelectRoute_nanliao -> TravelDepart.
## Wrong actions are sent through world.act (real server rule) because the UI only offers enabled buttons.

const Day := World.XINPU_DAY
const Calendar := preload("res://scripts/festival_calendar.gd")
const XinpuUI := preload("res://scripts/xinpu_persimmon_day_ui.gd")
const Farmer := preload("res://scripts/xinpu_farmer.gd")
const FarmerDialog := preload("res://scripts/xinpu_farmer_dialog.gd")
const Score := preload("res://scripts/scene_music.gd")
const Collect := preload("res://scripts/collections.gd")
const XP_NANLIAO := "nanliao"
var xp_seq := 0

func xp_clock(year:int,day:int,minute:float)->void:
	world.state.time=float((year-1)*World.WEATHER.DAYS_PER_SEASON*4+day)*World.WEATHER.DAY_SECONDS+minute
	refresh()
	await settle()

func xp_view()->Dictionary:
	return app.session.snapshot.get(Day.VIEW_KEY,{})

func xp_person()->Dictionary:
	return world.state.players[player_id]

func xp_seed_nanliao()->bool:
	if is_instance_valid(app.modal):app._close_modal()
	var person:=xp_person()
	person.region=XP_NANLIAO
	for stop in ["home","yingge","nanliao"]:person.travel_book.visited[stop]=true
	var stand:Vector2=Transit.STATIONS.nanliao.arrival
	person.x=stand.x
	person.y=stand.y
	world.state.time=maxf(630.0,float(world.state.time))
	world.switch_region(XP_NANLIAO)
	refresh()
	await settle()
	await dd_clear_ribbon()
	return dd_ok(app.session.snapshot.get("region_id","")==XP_NANLIAO,"The view shows Nanliao after the seed")

func xp_visit(site:String)->bool:
	if not await walk_to(Day.SITE_CELLS[site]):return false
	dd_ok(app.view.interaction_focus()==World.XINPU_POINT_PREFIX+site,"Interaction focus at %s is %s (got '%s')"%[site,World.XINPU_POINT_PREFIX+site,app.view.interaction_focus()])
	await key(KEY_E)
	if not dd_ok(XinpuUI.is_open(app),"E opens the "+site+" page"):return false
	dd_ok(str(app.modal.get_meta(XinpuUI.SITE_META,""))==site,"The opened page is the %s site"%site)
	refresh()
	await settle()
	return true

func xp_tap(id:String)->bool:
	await create_timer(0.14).timeout
	return await dd_tap(id)

## Sends a rule-breaking action through the real server rule; it must be refused and change nothing.
func xp_refused(site:String,extra:String,message:String,label:String)->void:
	var before:Array=(xp_view().get("own_trays",[]) as Array).duplicate()
	xp_seq+=1
	var result:=world.act(player_id,"xp-wrong-%d"%xp_seq,Day.ACTION,Day.SITE_CELLS[site],extra)
	dd_ok(not bool(result.get("ok",true)),"%s is refused"%label)
	if message!="":dd_ok(str(result.get("message",""))==message,"%s says the rule line (%s)"%[label,str(result.get("message",""))])
	refresh()
	await settle()
	dd_ok((xp_view().get("own_trays",[]) as Array)==before,"%s leaves the trays untouched"%label)

func xp_work(site:String,verb_state:int,year:int,pick_wind:bool)->bool:
	for i in Day.TRAYS:
		if pick_wind:
			var want:String=Day.RACK_NAMES[Day.wind(year,i)]
			for d in 3:
				var dir_button:=button("XinpuDir%d"%d)
				if dir_button!=null and dir_button.is_visible_in_tree() and dir_button.text.contains(want):
					if not await xp_tap("XinpuDir%d"%d):return false
					break
		if not await xp_tap("XinpuSlot%d"%i):return false
		var trays:Array=xp_view().get("own_trays",[])
		if not dd_ok(trays.size()==Day.TRAYS and int(trays[i])==verb_state,"%s tray %d reaches state %d (own_trays %s)"%[site,i+1,verb_state,str(trays)]):return false
	return true

func xp_meet_farmer(year:int)->bool:
	var resident:=Farmer.visit(app.session.snapshot)
	if not dd_ok(not resident.is_empty() and str(resident.get("name"))==Day.farmer(year),"The year's farmer is physically present"):return false
	var approach:Vector2i=resident.cell+Vector2i.RIGHT
	if not await walk_to(approach):return false
	if not dd_ok(app.view.interaction_focus()==Farmer.POINT,"The farmer is the focused interaction"):return false
	await capture("02-farmer")
	await key(KEY_E)
	if not dd_ok(is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout","")==FarmerDialog.LAYOUT,"E opens the farmer portrait and dialogue"):return false
	var line:=app.modal.find_child("XinpuFarmerLine",true,false) as Label
	dd_ok(line!=null and line.text==resident.line,"The farmer talks about the active station")
	await dd_page_fit("farmer portrait")
	await capture("02-farmer-dialogue")
	var saved_time:float=world.state.time
	var before:=JSON.stringify(world.state.get(Day.KEY,{}))
	if not await xp_tap("XinpuMemoryStart"):return false
	if not dd_ok(FarmerDialog.mode(app)==FarmerDialog.MODE_MEMORY,"The farmer opens the story on demand"):return false
	if year==1:
		dd_ok(app.modal.get_meta(FarmerDialog.STATE_META)=="still","Reduced motion opens the static four scenes")
		await dd_page_fit("still memory")
		await capture("02-memory-still")
	else:
		dd_ok(app.modal.get_meta(FarmerDialog.STATE_META)=="playing","The story starts in the moving mode")
		await create_timer(3.8).timeout
		await capture("02-memory-wind")
		if not await xp_tap("XinpuMemorySkip"):return false
		dd_ok(app.modal.get_meta(FarmerDialog.STATE_META)=="ended","Skip lands on the finished scene")
		if not await xp_tap("XinpuMemoryReplay"):return false
		dd_ok(app.modal.get_meta(FarmerDialog.STATE_META)=="playing","Replay starts the story again")
		await create_timer(FarmerDialog.SECONDS+1.0).timeout
		dd_ok(app.modal.get_meta(FarmerDialog.STATE_META)=="ended","The second playback finishes on its own")
	dd_ok(is_equal_approx(float(world.state.time),saved_time) and JSON.stringify(world.state.get(Day.KEY,{}))==before,"The memory leaves the isolated world and board untouched")
	if not await xp_tap("XinpuMemoryBack"):return false
	dd_ok(FarmerDialog.mode(app)==FarmerDialog.MODE_DIALOG,"Back returns to the farmer dialogue")
	await dd_close()
	return true

func xp_play(year:int)->bool:
	var rainy:=year==2
	await xp_clock(year,Day.OPEN_FIRST,870.0 if rainy else 600.0)
	var public:Dictionary=app.session.snapshot.get(Day.PUBLIC_KEY,{})
	dd_ok(str(xp_view().get("phase",""))=="open" and bool(xp_view().get("rainy",false))==rainy,"Open day weather: rainy=%s (view %s)"%[str(rainy),str(xp_view().get("rainy"))])
	dd_ok(not public.is_empty() and int(public.get("year",0))==year,"Public board snapshot is for year %d"%year)
	dd_ok(Score.local_track(app.session.snapshot,Day.REGION,xp_person())==Day.KEY and ResourceLoader.exists("res://assets/music/xinpu_persimmon_day.ogg"),"The open day selects its own track")
	if not await xp_meet_farmer(year):return false
	if not await xp_visit("guide"):return false
	await dd_page_fit("guide")
	var archive:=app.modal.find_child("XinpuArchive",true,false) as Label
	dd_ok(archive!=null and archive.visible==(year>1) and (year==1 or archive.text.contains("遊戲年 1")),"The guide keeps previous yearly cards on view")
	await capture("02-guide")
	if year==1:
		if not await xp_tap("XinpuGuideMemory"):return false
		dd_ok(FarmerDialog.mode(app)==FarmerDialog.MODE_MEMORY and app.modal.get_meta(FarmerDialog.STATE_META)=="preview","The guide offers a story preview")
		if not await xp_tap("XinpuMemorySource"):return false
		var sources:=app.modal.find_child("XinpuMemorySourceBox",true,false) as Control
		dd_ok(sources!=null and sources.visible and sources.get_child_count()==2,"The memory has two readable source links")
		await dd_page_fit("sources open")
		if not await xp_tap("XinpuMemoryBack"):return false
		dd_ok(XinpuUI.is_open(app),"Back from the memory returns to the guide")
	await dd_close()
	# prep table: three trays
	if not await xp_visit("prep"):return false
	await dd_page_fit("prep table")
	if not await xp_work("prep",Day.PREPARED,year,false):return false
	await capture("03-prep")
	await dd_close()
	var reward_before:=int(xp_person().inventory.get(Day.REWARD,0))
	if rainy:
		if not await xp_visit("racks"):return false
		await xp_refused("racks","dry:0:"+Day.wind(year,0),Day.RAINING,"Hanging a tray on a wet rack in the rain")
		await capture("04-wet-racks")
		await dd_close()
		if not await xp_visit("shelter"):return false
		await dd_page_fit("rain shelter")
		if not await xp_work("shelter",Day.SHELTERED,year,false):return false
		await capture("05-shelter")
	else:
		if not await xp_visit("racks"):return false
		var wrong:String="east" if Day.wind(year,0)!="east" else "south"
		await xp_refused("racks","dry:0:"+wrong,Day.WRONG_RACK,"The wrong wind rack")
		await dd_page_fit("racks")
		if not await xp_work("racks",Day.RACKED,year,true):return false
		await capture("04-racks")
	dd_ok(bool(xp_view().get("done",false)),"The shared board is finished")
	await dd_close()
	# claim at the table
	if not await xp_visit("table"):return false
	if not dd_ok(bool(xp_view().get("can_claim",false)),"The finished board lets this player claim"):return false
	if not await xp_tap("XinpuClaim"):return false
	var feedback:String=app.modal_feedback.text if is_instance_valid(app.modal_feedback) else ""
	var first:=reward_before==0
	dd_ok(feedback.contains(Day.GOT_FIRST if first else Day.GOT_CARD),"Claim feedback: "+feedback)
	dd_ok(bool(xp_view().get("card",false)) and not bool(xp_view().get("can_claim",true)) and int(xp_view().get("cards",0))==year,"Own view holds %d card(s) and no more claims"%year)
	dd_ok(int(xp_person().inventory.get(Day.REWARD,0))==1,"Exactly one lifetime basket is in the inventory (first claim %s)"%str(first))
	dd_ok(bool(xp_person().get("collection_acquired",{}).get(Day.REWARD,false)) and Collect.kept_story_item(Day.REWARD,xp_person()),"The collection records the basket as acquired")
	await capture("06-claim")
	await dd_close()
	# tasting from 18:00 and the local map
	await xp_clock(year,Day.OPEN_FIRST,float(Day.SHOW_MINUTE)+4.0)
	dd_ok(bool(app.session.snapshot.get(Day.PUBLIC_KEY,{}).get("watching",false)),"From 18:00 the yard is tasting")
	if not await xp_visit("table"):return false
	if not await xp_tap("XinpuTaste"):return false
	var tasting:=app.modal.find_child("XinpuStatus",true,false) as Label
	dd_ok(tasting!=null and tasting.text.contains(Day.tasting_line(year)),"The visitor tastes the seasonal sample and receives this year's farmer dialogue")
	await capture("07-tasting")
	await dd_close()
	await key(KEY_M)
	if dd_ok(is_instance_valid(app.map_view) and app.map_view.is_visible_in_tree(),"M opens the Xinpu map"):
		await capture("07-map")
	await dd_close()
	return true

func xp_flow(year:int)->bool:
	await xp_clock(year,Day.INVITE_DAY,630.0)
	if not dd_ok(not Calendar.letter(app.session.snapshot,Day.KEY,app.session.own_id).is_empty(),"The festival calendar delivers the invitation"):return false
	if not await dd_ride(Day.REGION,"00-from-nanliao"):return false
	dd_ok(app.session.snapshot.get("region_id","")==Day.REGION and point().distance_to(Day.ARRIVAL)<=1.5,"Arrival lands by the yard station (%s)"%str(point()))
	dd_ok(xp_person().travel_book.visited.get(Day.REGION,false)==true,"The travel book stamps Xinpu")
	await capture("01-arrival")
	if year==1:
		if not await walk_to(Day.SITE_CELLS.racks):return false
		var previous_zoom:float=app.view.zoom
		app.view.zoom=1.0
		app.view.queue_redraw()
		await settle()
		await capture("01-drying-yard")
		app.view.zoom=previous_zoom
	if not await xp_play(year):return false
	world.switch_region(Regions.HOME)
	var saved:=World.new()
	var loaded:=world.save() and saved.load_world(path)
	dd_ok(loaded and saved.player_region(player_id)==Day.REGION,"The save reloads at the yard")
	if loaded:
		var kept:Dictionary=saved.state.players[player_id]
		var cards:Array=saved.state.get(Day.KEY,{}).get("cards",{}).get(player_id,[])
		dd_ok(int(kept.inventory.get(Day.REWARD,0))==1 and Collect.kept_story_item(Day.REWARD,kept),"Reload keeps the basket and its collection acquisition")
		dd_ok(cards.size()==year and int(cards[cards.size()-1])==year,"Reload keeps %d yearly card(s) (%s)"%[year,str(cards)])
	if not await dd_ride(XP_NANLIAO,"08-return"):return false
	dd_ok(point().distance_to(dd_cell(Transit.STATIONS.nanliao.cell))<=DD_REACH+0.5 and world.player_region(player_id)==XP_NANLIAO,"The return bus lands at the Nanliao stop (%s)"%str(point()))
	return true

func run()->void:
	create_timer(145.0).timeout.connect(func():check(false,"Xinpu Windows watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../work/verification-current/xinpu/gallery")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native Windows renderer"):finish();return
	path=OS.get_environment("TEMP").path_join("xinpu-native-%d.json"%OS.get_process_id())
	settings_file=path.get_basename()+".cfg"
	app=preload("res://main.tscn").instantiate()
	app.settings_path=settings_file
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"新埔旅人",path)==OK,"Start isolated island"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	world.state.picnic=true
	world.state.board=true
	world.state.chapter_one.shipped=true
	world.state.chapter_one.watered=true
	app.playing=true
	app.menu.hide()
	app.hud.show()
	preload("res://scripts/wangan_opening_ui.gd").dismiss(app)
	if not await xp_seed_nanliao():finish();return
	var year:=0
	for extent:Vector2i in [Vector2i(1024,640),Vector2i(1280,800)]:
		year+=1
		root.size=extent
		size_tag="%dx%d"%[extent.x,extent.y]
		dd_mode=size_tag
		app.sound.preferred_text_scale=3 if extent.x==1024 else 1
		app._apply_font_scale_tree()
		app.view.reduced_motion=extent.x==1024
		if not await xp_flow(year):finish();return
	finish()

func finish()->void:
	if not finished:print("XINPU_PERSIMMON_DAY_SCENE checks=%d failures=%d"%[checks,failures])
	super.finish()
