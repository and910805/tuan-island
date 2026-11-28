extends "res://tests/test_sanyi_workshop_scene.gd"
## Windows route, seasonal workshop, exhibit and keepsake in an isolated save.

const Day := preload("res://scripts/sanyi_wood_grain_day.gd")
const ItemArt := preload("res://scripts/inventory_item_art.gd")

var visits := 0

func festival_view() -> Dictionary:
	return app.session.snapshot.get(Day.VIEW_KEY,{})

func at_festival_site(site:String) -> bool:
	await close_all()
	world.switch_region(Street.REGION)
	if not await walk_to(Street.SITES[site]):return false
	if not check(app.view.interaction_focus()==Street.POINT_PREFIX+site,"Approach "+site):return false
	await key(KEY_E)
	return check(is_instance_valid(app.modal),"Interact with "+site)

func click_action(id:String) -> bool:
	var control:=button(id)
	if not check(control!=null and not control.disabled and control.is_visible_in_tree(),"Action is available: "+id):return false
	var scroll:=ctl("ModalScroll") as ScrollContainer
	if scroll!=null and scroll.is_ancestor_of(control):
		scroll.ensure_control_visible(control)
		await settle()
	await mouse_click(control)
	return true

func reach_through_calendar() -> bool:
	app._festival_calendar_open(Day.KEY)
	await settle()
	if not check(selected_id()==Day.KEY and phase_of(Day.KEY)=="open","Sanyi is open and selectable in the calendar"):return false
	fit_calendar("Sanyi programme")
	var programme:=ctl("CalendarProgramme") as VBoxContainer
	check(programme!=null and programme.get_child_count()>=4,"Calendar shows making, exhibition and catch-up")
	await shot("01-calendar")
	if not await press("CalendarRoute"):return false
	if not check(is_instance_valid(app.modal) and str(app.modal.get_meta("travel_selected",""))==Street.REGION,"The calendar opens the Nanliao ticket to Sanyi"):return false
	await close_all()
	return await travel(Street.REGION,"bus")

func exercise_street() -> void:
	visits+=1
	app.view.reduced_motion=visits==2
	app.sound.reduced_motion=visits==2
	var year_day:=(visits-1)*Day.YEAR_DAYS+Day.MAIN_DAY
	set_time(year_day,Day.OPEN_MINUTE+45)
	refresh()
	if not await reach_through_calendar():return
	check(app.sound.music.scene_id==Day.KEY and app.sound.music.current.playing,"The festival arrangement plays on arrival")
	var person:Dictionary=world.state.players[player_id]
	var old_bag:Dictionary=person.inventory.duplicate(true)
	var expected_teacher:=str(Day.teacher_for_year(visits).name)
	check(festival_view().teacher_name==expected_teacher,"This year has its own tutor")
	if not await at_festival_site("workshop"):return
	var answer:=str(festival_view().clue.grain)
	var other:=str(Day.DIRS[0] if answer!=Day.DIRS[0] else Day.DIRS[1])
	await shot("02-grain")
	if not await click_action("SanyiWoodCarve_"+other):return
	check(not bool(festival_view().carved) and world.state.players[player_id].inventory==old_bag,"A wrong cut leaves the wood and bag intact")
	check(app.modal_feedback.text.contains("不同向"),"A wrong cut leaves a readable retry hint")
	if not await click_action("SanyiWoodCarve_"+answer):return
	check(bool(festival_view().carved),"Carved once at the workbench")
	if visits==2:
		var board:Variant=ctl("SanyiWoodBoard")
		check(board!=null and board.fx_kind=="","Reduced motion completes the visual change immediately")
	await shot("03-stamp")
	if not await click_action("SanyiWoodStamp_free"):return
	check(festival_view().stain=="natural" and world.state.players[player_id].inventory==old_bag,"Natural stain is free")

	if not await at_festival_site("rack"):return
	check(not bool(festival_view().can_hang),"The rack waits for the evening exhibit")
	set_time(year_day,Day.GALLERY_MINUTE+1)
	refresh()
	if not await at_festival_site("rack"):return
	if not await click_action("SanyiWoodHang"):return
	var finished_view:=festival_view()
	check(finished_view.hung and finished_view.hung_count==1,"The room displays one public sample this year")
	check(finished_view.history.size()==visits and finished_view.history[0].teacher_name==expected_teacher,"The record preserves all finished years")
	check(int(world.state.players[player_id].inventory.get(Day.REWARD,0))==1,"Only the first exhibition awards a keepsake")
	check(World.Collections.kept_story_item(Day.REWARD,world.state.players[player_id]),"The keepsake can be recorded in the collection")
	await shot("04-gallery")
	if not await click_action("SanyiWoodJournal"):return
	await shot("05-journal")
	await close_all()
	if not await travel(Nanliao.REGION,Street.STATION_ID):return
	check(festival_view().is_empty(),"A departed traveler receives no active workbench data")
	await key(KEY_J)
	if not await click_action("SanyiWoodBookmark"):return
	var journal:=ctl("SanyiWoodJournalList")
	check(journal!=null and journal.get_child_count()==visits,"The island handbook keeps this travel memory outside Sanyi")
	if visits==2:await shot("07-handbook-outside-sanyi")
	await close_all()
	if visits==2:await place_at_home()

func place_at_home() -> void:
	if not await travel("yingge","bus"):return
	if not await travel("home","transfer"):return
	var tile:=Vector2i(point().floor())
	var cell:=Vector2i(-1,-1)
	for offset:Vector2i in [Vector2i(-1,-1),Vector2i(-2,0),Vector2i(0,2),Vector2i(-2,1),Vector2i(2,0),Vector2i(0,-2)]:
		var candidate:=tile+offset
		if world.can_stand(Vector2(candidate)+HALF) and not world.protected(candidate):
			cell=candidate
			break
	if not check(cell.x>=0,"Find an empty home tile for the keepsake"):return
	var result:=world.act(player_id,"place-sanyi-keepsake","build",cell,Day.REWARD)
	check(result.ok and world.state.objects.get(World.key(cell),{}).get("type")==Day.REWARD,"Place the keepsake at the home island")
	check(ItemArt.icon(Day.REWARD).get_size()==Vector2(32,32),"The game renders the original 32px keepsake sprite")
	refresh()
	await shot("06-home-plaque")

func run() -> void:
	output=ProjectSettings.globalize_path("res://../work/verification-current/sanyi-festival-1128/native")
	await super.run()
