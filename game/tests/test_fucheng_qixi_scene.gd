extends "res://tests/test_fucheng_street_scene.gd"
## Native Windows flow on an isolated save. The clock advances between festival sessions.

const Day := preload("res://scripts/fucheng_qixi_day.gd")
const Hosts := preload("res://scripts/fucheng_qixi_ui.gd")

var visits := 0

func festival_view() -> Dictionary:
	return app.session.snapshot.get(Day.VIEW_KEY,{})

func at_festival_site(site:String) -> bool:
	await close_all()
	world.switch_region(Street.REGION)
	if not await walk_to(Street.SITES[site]):return false
	await key(KEY_E)
	return check(is_instance_valid(app.modal),"Interact with the festival "+site)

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
	if not check(selected_id()==Day.KEY and phase_of(Day.KEY)=="open","Fucheng Qixi is open in the calendar"):return false
	fit_calendar("Fucheng programme")
	check(ctl("CalendarProgramme")!=null,"The calendar has a festival programme")
	await shot("01-calendar")
	if not await press("CalendarRoute"):return false
	if not check(is_instance_valid(app.modal) and str(app.modal.get_meta("travel_selected",""))==Street.REGION,"The calendar opens a bus ticket from Madou to Fucheng"):return false
	await close_all()
	return await travel(Street.REGION,"bus")

func talk_to_host(id:String) -> bool:
	await close_all()
	var residents:Dictionary=app.view.fucheng_hosts()
	if not check(residents.has(id),"Festival resident is visible: "+id):return false
	var location:Vector2=residents[id].position
	var tile:=Vector2i(location.floor())+Vector2i.LEFT
	world.switch_region(Street.REGION)
	if not await walk_to(tile):return false
	if not check(app.view.interaction_focus()==Hosts.HOST_PREFIX+id,"The visible key prompt belongs to the resident"):return false
	await key(KEY_E)
	return check(ctl("FqHostGreeting")!=null and button("FqHostMap")!=null,"E opens the resident's dialogue")

func check_hosts_before_show(year_day:int) -> bool:
	if not await talk_to_host("xiaotang"):return false
	if visits==2:check(ctl("FqHostMemory").text.contains("玉綠"),"Xiaotang remembers this player's own fold from the prior year")
	await shot("02a-host-talk")
	if not await click_action("FqHostMap"):return false
	check(is_instance_valid(app.map_view) and app.map_view.festival_pin==Street.SITES.paper,"The host marks the paper stall on the local map")
	await shot("02b-host-map")
	if not await press("LocalMapTravel"):return false
	check(ctl("FqHostGreeting")!=null,"The map returns to the same personal dialogue")
	await close_all()
	set_time(year_day,1038.0)
	refresh()
	var walking:Dictionary=app.view.fucheng_hosts()
	if not check(walking.size()==2,"Both hosts appear before the performance"):return false
	check(not bool(walking.xiaotang.walking),"Reduced motion uses fixed poses")
	return true

func exercise_street() -> void:
	visits+=1
	app.view.reduced_motion=visits==2
	app.sound.reduced_motion=visits==2
	var year_start:=(visits-1)*Day.YEAR_DAYS
	var year_day:=year_start+Day.MAIN_DAY
	set_time(year_day,Day.OPEN_MINUTE+15)
	refresh()
	if not await reach_through_calendar():return
	check(app.sound.music.scene_id==Day.KEY and app.sound.music.current.playing,"The street plays its festival arrangement")
	check(festival_view().protagonist_name==Day.protagonist_for_year(visits).name,"The story rotates by year")
	for id:String in ["xiaotang","acheng"]:
		var sprite:Texture2D=app.view._fucheng_host_sheet(id)
		check(sprite!=null and sprite.get_size()==Vector2(128,192),"The host uses its own imported 16-frame sprite sheet")
	await shot("02-arrival")
	if not await at_festival_site("paper"):return
	check(root.get_visible_rect().encloses(app.modal.get_global_rect()),"The festival panel fits")
	await shot("03-paper")
	if visits==1:
		if not await click_action("FqPaper_jade"):return
		check(festival_view().pick=="paper" and festival_view().color=="jade","The paper stall records the chosen jade paper")
		await close_all()
	if visits==1:
		check(app.view.fucheng_hosts().size()==2,"Two hosts are present throughout the public event")
	else:
		if not await check_hosts_before_show(year_day):return
	if visits==1:
		set_time(year_day,1038.0)
		refresh()
		check(bool(app.view.fucheng_hosts().get("xiaotang",{}).get("walking",false)),"Xiaotang walks toward the stage in regular motion")
		if not await talk_to_host("xiaotang"):return
		if not await click_action("FqHostMap"):return
		check(is_instance_valid(app.map_view) and app.map_view.festival_pin==Street.SITES.stage,"After folding the host points toward the performance")
		await shot("03b-stage-map")
		await close_all()
		await shot("04a-hosts-walking")
	if not await at_festival_site("stage"):return
	check(not bool(festival_view().can_watch),"The show waits until evening")
	set_time(year_day,Day.SCENE_MINUTE+1)
	refresh()
	var cast:Dictionary=app.view.fucheng_hosts()
	check(cast.size()==2 and not cast.xiaotang.walking and not cast.acheng.walking,"Both festival hosts reach the stage before the show")
	if not await at_festival_site("stage"):return
	await shot("04-stage")
	if not await click_action("FqWatch"):return
	check(bool(festival_view().watched),"The show records attendance, including empty-handed visitors")
	var story_scroll:=ctl("ModalScroll") as ScrollContainer
	var story_return:=button("FqStorySkip")
	check(story_scroll!=null and story_return!=null and story_scroll.get_global_rect().grow(1).encloses(story_return.get_global_rect()),"The story's return control is on screen without scrolling")
	if visits==1:
		var caption:=ctl("FqStoryCaption") as Label
		check(caption!=null and story_scroll.get_global_rect().encloses(caption.get_global_rect()),"The first subtitle is fully visible")
	else:
		check(ctl("FqStill0")!=null and ctl("FqStill2")!=null,"Reduced motion shows all three beats together")
	await shot("05-story")
	if visits==1:
		await create_timer(4.0).timeout
		var caption:=ctl("FqStoryCaption") as Label
		check(caption!=null and caption.text==Day.episode(1)[1].text,"The illustrated story progresses to the tea table")
		await shot("05b-tea-story")
	if not await click_action("FqStorySkip"):return
	check(button("FqStoryReplay")!=null,"The player can skip or return to the stage")
	await close_all()
	if visits==2:
		check(festival_view().pick=="","The second visit started as an empty-handed spectator")
		set_time(year_start+Day.CATCHUP_DAY,Day.CATCHUP_OPEN+15)
		refresh()
		if not await at_festival_site("tea"):return
		await shot("06-tea-catchup")
		if not await click_action("FqServe_grandma"):return
		if not await click_action("FqTeaPour"):return
		check(festival_view().pick=="tea" and not bool(festival_view().show),"Catch-up can serve tea without reopening the performance")
	check(int(world.state.players[player_id].inventory.get(Day.REWARD,0))==1,"A returning visitor keeps their original reward")
	await close_all()
	if not await travel(Madou.REGION,Street.STATION_ID):return
	var record:Dictionary=app.session.snapshot.get(Day.JOURNAL_KEY,{})
	check(festival_view().is_empty() and record.get("trail",[]).size()==visits,"The visitor keeps their own record after leaving the street")
	await key(KEY_J)
	if not await click_action("FuchengQixiBookmark"):return
	await shot("07-handbook")
	if not await click_action("FqReplay_1"):return
	check(ctl("FqStory")!=null,"The earlier story replays away from Fucheng")
	if not await click_action("FqStorySkip"):return
	check(ctl("FqJournalList")!=null,"Replay returns to the hand-written record")
	await close_all()

func run() -> void:
	if output.is_empty():output=ProjectSettings.globalize_path("res://../work/verification-current/fucheng-qixi-street-life/native")
	await super.run()
