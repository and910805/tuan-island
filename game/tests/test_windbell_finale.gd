extends SceneTree
# 風鈴節開幕・尾聲播放 (contract: work/claude-agents/windbell-finale/contract.md). UI-only: no state may change.
const World=preload("res://scripts/world.gd")
const Almanac=preload("res://scripts/life_ui_almanac.gd")
const Finale=preload("res://scripts/windbell_finale.gd")
const Art=preload("res://scripts/festival_opening_art.gd")
const FAST:=12.0
var checks:=0
var failures:=0
var app
var destination:=""
var native:=false

func _initialize()->void:
	run.call_deferred()

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)

func button_at(node:Node,caption:String)->Button:
	if node==null:return null
	if node is Button and node.text==caption:return node
	for child in node.get_children():
		var found:=button_at(child,caption)
		if found!=null:return found
	return null

func fully_visible(control:Control)->bool:
	if control==null or not control.is_visible_in_tree():return false
	var parent:=control.get_parent()
	while parent!=null:
		if parent is ScrollContainer and not parent.get_global_rect().encloses(control.get_global_rect()):return false
		parent=parent.get_parent()
	return true

func named(node_name:String)->Node:
	if app.modal==null:return null
	return app.modal.find_child(node_name,true,false)

func player()->Node:
	return named(Finale.NODE_NAME)

func page_text()->String:
	var label:=named("FestivalScenePage") as Label
	return label.text if label!=null else ""

func art_node()->Control:
	return named("FestivalOpeningArt") as Control

# Waits real time while keeping every freshly attached player on the fast test clock.
func wait_fast(seconds:float,scale:=FAST,seen:Array=[])->void:
	var until:=Time.get_ticks_msec()+int(seconds*1000.0)
	while Time.get_ticks_msec()<until:
		var current:=player()
		if current!=null and current.get("time_scale")!=null:current.time_scale=scale
		if seen.is_empty() or seen.back()!=page_text():seen.append(page_text())
		await process_frame

func wait_for_page(text:String,seconds:float,scale:=FAST,seen:Array=[])->bool:
	var until:=Time.get_ticks_msec()+int(seconds*1000.0)
	while Time.get_ticks_msec()<until:
		await wait_fast(0.03,scale,seen)
		if page_text()==text:
			if seen.is_empty() or seen.back()!=text:seen.append(text)
			return true
	return false

func story(index:int,playing:bool,from_journal:=true)->void:
	Almanac.festival_story(app,from_journal,index,Callable(),"返回島嶼近況",playing)
	app._layout_preview()

func set_opened(opened:bool)->Dictionary:
	var snapshot:Dictionary=app.session.snapshot
	snapshot.festival_story={"opened":opened}
	return snapshot

func capture(stage:String)->void:
	if destination.is_empty() or not native:return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(destination.path_join(stage+".png"))==OK,"Captured "+stage)

func run()->void:
	native=DisplayServer.get_name()!="headless"
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	app.menu.hide()
	app.hud.show()
	destination=app.arg_value("windbell-finale-capture","")
	var world:=World.new()
	world.add_player("tester","島民")
	app.session.own_id="tester"
	app.session.snapshot=world.state
	var original_reduced:bool=app.sound.reduced_motion
	var original_master:float=app.sound.master_volume
	var original_effects:float=app.sound.volume
	app.sound.reduced_motion=false
	app.sound.master_volume=0.8
	app.sound.volume=0.4
	root.size=Vector2i(1024,640)
	await process_frame
	await test_helpers()
	await test_art()
	var before:Dictionary=set_opened(true).duplicate(true)
	await test_layout_and_capture(before)
	await test_timed_play(before)
	await test_pause(before)
	await test_manual_and_skip(before)
	await test_close_mid_play(before)
	await test_reduced_and_mute(before)
	await test_exits(before)
	check(app.session.snapshot==before,"Whole playback flow leaves the snapshot untouched")
	await test_autoplay_sources()
	app._close_modal()
	app.sound.reduced_motion=original_reduced
	app.sound.master_volume=original_master
	app.sound.volume=original_effects
	print("checks=%d failures=%d"%[checks,failures])
	quit(1 if failures>0 or checks==0 else 0)

func test_helpers()->void:
	check(Finale.SCENES==3 and Finale.ENDING==3,"Finale constants match the four-page story")
	check(Finale.NODE_NAME=="WindbellFinalePlayer" and Finale.REQUEST_META=="festival_open_requested","Finale node and meta names are the contract's")
	check(is_equal_approx(Finale.scene_seconds(0,false),7.0) and is_equal_approx(Finale.scene_seconds(1,false),7.0) and is_equal_approx(Finale.scene_seconds(2,false),7.5),"Scene durations")
	check(is_equal_approx(Finale.scene_seconds(2,true),7.5*Finale.REDUCED_FACTOR),"Reduced motion reads longer")
	check(Finale.scene_seconds(0,true)>Finale.scene_seconds(0,false),"Reduced motion duration exceeds normal")
	check(Finale.should_autoplay(1000,2000,true),"Fresh own click that opened autoplays")
	check(Finale.should_autoplay(1000,1000+Finale.AUTOPLAY_WINDOW_MSEC,true),"Window boundary still autoplays")
	check(not Finale.should_autoplay(1000,1001+Finale.AUTOPLAY_WINDOW_MSEC,true),"Stale request does not autoplay")
	check(not Finale.should_autoplay(-1,2000,true),"No request does not autoplay")
	check(not Finale.should_autoplay(1000,2000,false),"Unopened story does not autoplay")
	var snapshot:Dictionary=app.session.snapshot
	var open_state:Dictionary=snapshot.duplicate(true)
	open_state.festival_story={"opened":true}
	var copy:=open_state.duplicate(true)
	var exits:Array=Finale.ending_exits(open_state,"tester")
	check(exits.size()>=3,"Ending offers at least the memory, joint and travel exits")
	check(open_state==copy,"ending_exits has no side effects")
	var shaped:=true
	for exit:Dictionary in exits:
		shaped=shaped and exit.has("id") and exit.has("caption") and exit.has("hint") and exit.has("enabled")
		if not exit.get("enabled",true):check(str(exit.get("hint","")).length()>0,"Disabled exit %s explains itself"%str(exit.get("id")))
	check(shaped,"Exit rows carry id, caption, hint, enabled")
	var closed_state:Dictionary=snapshot.duplicate(true)
	closed_state.erase("festival_story")
	for exit:Dictionary in Finale.ending_exits(closed_state,"tester"):
		if not exit.get("enabled",true):check(str(exit.get("hint","")).length()>0,"Locked exit %s keeps an honest hint"%str(exit.get("id")))

func test_art()->void:
	set_opened(true)
	story(0,false)
	await process_frame
	var art:=art_node()
	check(art!=null and art.has_method("set_paused"),"Art exposes set_paused")
	if art==null or not art.has_method("set_paused"):return
	check(art.frame<12 and art.voice==null,"Entrance starts before the cue")
	art.set_paused(true)
	var frozen:int=art.frame
	var ambient:float=art.ambient
	await create_timer(0.5).timeout
	check(art.frame==frozen and is_equal_approx(art.ambient,ambient),"Paused art freezes the entrance and ambient clock")
	art.set_paused(false)
	await create_timer(0.4).timeout
	check(art.frame>frozen,"Resumed art continues the entrance")
	await create_timer(1.6).timeout
	check(art.frame==12,"Entrance ends at frame 12 within about 1.6 s of unpaused time")
	var settled:float=art.ambient
	await create_timer(0.5).timeout
	check(art.ambient>settled+0.2 and art.frame==12,"Ambient life keeps running after the entrance")
	art.set_paused(true)
	settled=art.ambient
	await create_timer(0.3).timeout
	check(is_equal_approx(art.ambient,settled),"Pausing freezes the idle loop")
	app.sound.reduced_motion=true
	story(1,false)
	await process_frame
	var still:=art_node()
	check(still!=null and still.frame==12 and still.reduced_motion,"Reduced motion art starts finished")
	await create_timer(0.5).timeout
	check(still!=null and still.frame==12 and is_equal_approx(still.ambient,0.0),"Reduced motion art has no ambient motion")
	app.sound.reduced_motion=false
	app._close_modal()

func test_layout_and_capture(before:Dictionary)->void:
	for size in [Vector2i(1024,640),Vector2i(1280,800)]:
		root.size=size
		await process_frame
		story(0,false)
		await process_frame
		await process_frame
		check(Rect2(Vector2.ZERO,Vector2(size)).encloses(app.modal.get_global_rect()),"Story modal fits %s"%str(size))
		for caption in ["播放開幕","跳到尾聲","下一幕"]:
			check(fully_visible(button_at(app.modal,caption)),"%s is fully visible at %s"%[caption,str(size)])
		check(named("FestivalPlay")!=null and named("FestivalSkip")!=null,"Play and skip use the contract node names")
		check(player()==null or not player().playing,"Entering by hand does not play")
		story(0,true)
		await process_frame
		await process_frame
		check(fully_visible(named("FestivalPause") as Control) and fully_visible(button_at(app.modal,"跳到尾聲")),"Pause and skip are visible while playing at %s"%str(size))
		check(player()!=null and player().playing,"Playing entry attaches a running player")
		var beat:=named("FestivalBeat") as Control
		check(beat!=null and beat.size.y<=6.0+0.01 or beat!=null and beat.custom_minimum_size.y<=6.0,"The beat bar is thin")
		story(3,false)
		await process_frame
		await process_frame
		for exit_name in ["FinaleMemoryExhibit","FinaleJointExhibit","FinaleTravel","FestivalReplay"]:
			check(fully_visible(named(exit_name) as Control),"%s is fully visible at %s"%[exit_name,str(size)])
		check(named("FestivalFinaleExits")!=null and button_at(app.modal,"下一幕")==null and page_text()=="4 / 4","Ending shows the exits card and no next page")
		if size.x==1024:
			await capture("finale-1024-ending")
		else:
			await capture("finale-1280-ending")
		app._close_modal()
	root.size=Vector2i(1024,640)
	await process_frame
	for index in range(3):
		story(index,true)
		await create_timer(0.9).timeout
		await capture("finale-1024-scene%d"%(index+1))
		app._close_modal()
	story(1,true)
	await create_timer(0.5).timeout
	var pause:=named("FestivalPause") as Button
	if pause!=null:pause.pressed.emit()
	await process_frame
	await capture("finale-1024-paused")
	app._close_modal()
	check(app.session.snapshot==before,"Layout and capture leave the snapshot untouched")

func test_timed_play(before:Dictionary)->void:
	story(0,true)
	await process_frame
	var seen:Array=[]
	var reached:bool=await wait_for_page("4 / 4",12.0,FAST,seen)
	check(reached,"Playback reaches the ending on its own")
	check(seen.has("1 / 4") and seen.has("2 / 4") and seen.has("3 / 4") and seen.back()=="4 / 4","Playback advances 1 -> 2 -> 3 -> ending in order: %s"%str(seen))
	var ending_modal:Variant=app.modal
	await wait_fast(1.5)
	check(page_text()=="4 / 4" and app.modal==ending_modal,"Playback stops on the ending and never leaves it")
	var live:=player()
	check(live==null or not live.playing,"No player keeps running on the ending")
	check(app.session.snapshot==before,"Timed playback leaves the snapshot untouched")
	app._close_modal()

func test_pause(before:Dictionary)->void:
	story(0,true)
	await process_frame
	await wait_fast(0.3)
	var pause:=named("FestivalPause") as Button
	check(pause!=null,"A playing scene offers 暫停")
	if pause==null:return
	var modal:Variant=app.modal
	pause.pressed.emit()
	check(app.modal==modal and named("FestivalResume")!=null,"Pause toggles in place without re-rendering")
	var paused_player:=player()
	var at:String=page_text()
	var progress:float=paused_player.progress()
	var art:=art_node()
	var art_frame:int=art.frame
	await wait_fast(2.0)  # > 2 normal scene durations at FAST
	check(page_text()==at and is_equal_approx(paused_player.progress(),progress),"Pause freezes progress across more than one scene duration")
	check(art.frame==art_frame or art.frame>=art_frame and art.paused,"Paused art does not keep animating its entrance")
	check(paused_player.paused,"Paused player reports paused")
	var resume:=named("FestivalResume") as Button
	if resume!=null:resume.pressed.emit()
	check(named("FestivalPause")!=null and app.modal==modal,"Resume restores the pause button in place")
	check(await wait_for_page("2 / 4",6.0),"Playback continues after resume")
	check(app.session.snapshot==before,"Pause and resume leave the snapshot untouched")
	app._close_modal()

func test_manual_and_skip(before:Dictionary)->void:
	story(0,true)
	await process_frame
	var next:=button_at(app.modal,"下一幕")
	check(next!=null,"Playing scene keeps manual 下一幕")
	if next!=null:next.pressed.emit()
	check(page_text()=="2 / 4","Manual next moves one scene")
	var live:=player()
	check(live==null or not live.playing,"Manual paging stops playback")
	check(named("FestivalPlay")!=null,"Manual paging offers 播放開幕 again")
	await wait_fast(1.5)
	check(page_text()=="2 / 4","A manually paged scene never auto-advances")
	var previous:=button_at(app.modal,"上一幕")
	if previous!=null:previous.pressed.emit()
	check(page_text()=="1 / 4" and (player()==null or not player().playing),"Manual previous also stays still")
	var play:=named("FestivalPlay") as Button
	check(play!=null,"Scene 1 offers 播放開幕")
	if play!=null:play.pressed.emit()
	check(player()!=null and player().playing and named("FestivalPause")!=null,"播放開幕 starts the current scene in place")
	var skip:=button_at(app.modal,"跳到尾聲")
	if skip!=null:skip.pressed.emit()
	check(page_text()=="4 / 4" and named("FestivalFinaleExits")!=null,"跳到尾聲 jumps to the ending")
	await wait_fast(1.0)
	check(page_text()=="4 / 4","Skipping leaves nothing that advances later")
	var replay:=named("FestivalReplay") as Button
	check(replay!=null and replay.text=="從頭播放","The ending can replay from the start")
	if replay!=null:replay.pressed.emit()
	check(page_text()=="1 / 4" and player()!=null and player().playing,"從頭播放 restarts scene 1 playing")
	check(app.session.snapshot==before,"Manual paging and skip leave the snapshot untouched")
	app._close_modal()

func test_close_mid_play(before:Dictionary)->void:
	story(1,true)
	await process_frame
	await wait_fast(0.2)
	var old_player:=player()
	var old_modal:Variant=app.modal
	var art:=art_node()
	var voice:AudioStreamPlayer=art.voice if art!=null else null
	app._close_modal()
	check(app.modal==null,"Closing the story mid-play closes the modal")
	check(voice==null or not voice.playing,"Closing mid-play stops the scene sound")
	await create_timer(3.0).timeout  # several scene durations at FAST would have passed
	check(app.modal==null,"No modal is reopened after closing mid-play")
	check(not is_instance_valid(old_player) or not old_player.is_inside_tree(),"The player does not outlive the modal")
	check(not is_instance_valid(old_modal) or not old_modal.is_inside_tree(),"The old modal is gone")
	check(app.session.snapshot==before,"Closing mid-play leaves the snapshot untouched")
	# Replacing the modal under a running player must not make it advance into the new page.
	story(0,true)
	await process_frame
	var replaced:=player()
	if replaced!=null:replaced.time_scale=FAST
	app._journal()
	await wait_fast(2.0)
	check(app.modal!=null and app.modal.find_child("FestivalScenePage",true,false)==null,"A replaced modal is never overwritten by a stale player")
	app._close_modal()

func test_reduced_and_mute(before:Dictionary)->void:
	app.sound.reduced_motion=true
	story(0,true)
	await process_frame
	var art:=art_node()
	check(art!=null and art.frame==12 and art.reduced_motion,"Reduced motion playback shows the still pose")
	var duration:float=player().duration() if player()!=null else 0.0
	check(duration>=Finale.scene_seconds(0,true)-0.01 or duration>Finale.scene_seconds(0,false),"Reduced player waits longer per scene")
	var seen:Array=[]
	check(await wait_for_page("4 / 4",15.0,FAST,seen),"Reduced motion playback still advances on its timer")
	art=art_node()
	check(art==null or art.frame==12,"Reduced motion art stays still")
	app.sound.reduced_motion=false
	app._close_modal()
	app.sound.volume=0.0
	story(0,true)
	await process_frame
	await create_timer(1.0).timeout
	var muted:=art_node()
	check(muted!=null and muted.voice==null,"Effects mute: no scene voice while playing")
	app._close_modal()
	app.sound.volume=0.4
	story(0,true)
	await process_frame
	await create_timer(1.0).timeout
	var loud:=art_node()
	check(loud!=null and loud.voice!=null and loud.voice.playing,"Unmuted scene plays its cue (control)")
	app._close_modal()
	check(app.session.snapshot==before,"Reduced motion and mute leave the snapshot untouched")

func test_exits(before:Dictionary)->void:
	for exit_name in ["FinaleMemoryExhibit","FinaleJointExhibit","FinaleTravel"]:
		story(3,false)
		await process_frame
		var card:=named("FestivalFinaleExits")
		var exit:=named(exit_name) as Button
		check(card!=null and exit!=null,"%s exists on the ending"%exit_name)
		if card==null or exit==null:continue
		var labels:=0
		for node in card.find_children("*","Label",true,false):
			if (node as Label).text.strip_edges().length()>0:labels+=1
		check(labels>=2,"%s card carries its title and hints"%exit_name)
		if exit.disabled:
			check(labels>=4 or exit.tooltip_text.length()>0,"%s is disabled with an honest hint"%exit_name)
			continue
		var ending_modal:Variant=app.modal
		exit.pressed.emit()
		await process_frame
		check(app.modal!=null and app.modal!=ending_modal or exit_name=="FinaleTravel","%s opens its own page"%exit_name)
		if exit_name=="FinaleJointExhibit" and app.modal!=null:
			var back:=button_at(app.modal,"返回")
			if back==null:
				for node in app.modal.find_children("*","Button",true,false):
					if (node as Button).text.begins_with("返回"):back=node
			if back!=null:
				back.pressed.emit()
				await process_frame
				check(named("FestivalFinaleExits")!=null and page_text()=="4 / 4","Joint exhibit returns to the ending")
		app._close_modal()
		check(app.session.snapshot==before,"%s opens without changing the snapshot"%exit_name)
	# Locked: before the opening the ending is still reachable by index but unlocks stay honest.
	var locked:Dictionary=before.duplicate(true)
	locked.erase("festival_story")
	for exit:Dictionary in Finale.ending_exits(locked,"tester"):
		if not exit.get("enabled",true):check(str(exit.hint).length()>0,"Locked exit keeps a hint")
	app._close_modal()

func test_autoplay_sources()->void:
	var base:Dictionary=app.session.snapshot.duplicate(true)
	var ready:=base.duplicate(true)
	ready.festival_story={"opened":false,"projects":World.ISLAND_NOTES.project_mask(),"meal":true,"lights":2,"boat_ready":true}
	app.session.receive_state(ready,"tester")
	var opened:=ready.duplicate(true)
	opened.festival_story.opened=true
	# 1. Own click, opened snapshot inside the window -> autoplay.
	Almanac.festival_story(app)
	var click:=named("FestivalOpen") as Button
	check(click!=null and not click.disabled,"The prepared story offers the opening")
	if click==null:return
	var modal:Variant=app.modal
	app.session.shutting_down=true  # perform() becomes a no-op: no server in this harness
	click.pressed.emit()
	app.session.shutting_down=false
	check(modal.has_meta(Finale.REQUEST_META),"Own click records the open request on the modal")
	app.session.receive_state(opened,"tester")
	await process_frame
	check(player()!=null and player().playing,"Own click then opened snapshot autoplays scene 1")
	check(app.session.snapshot==opened,"Receiving the opening stores exactly the received snapshot")
	app._close_modal()
	# 2. Remote opening (no own click) -> static, not playing.
	app.session.receive_state(ready,"tester")
	Almanac.festival_story(app)
	app.session.receive_state(opened,"tester")
	await process_frame
	check(button_at(app.modal,"下一幕")!=null and page_text()=="1 / 4","Remote opening shows scene 1")
	check(player()==null or not player().playing,"Remote opening does not autoplay")
	check(named("FestivalPlay")!=null,"Remote opening offers 播放開幕")
	app._close_modal()
	# 3. Stale request older than the window -> not playing.
	app.session.receive_state(ready,"tester")
	Almanac.festival_story(app)
	click=named("FestivalOpen") as Button
	if click!=null:
		app.session.shutting_down=true
		click.pressed.emit()
		app.session.shutting_down=false
		app.modal.set_meta(Finale.REQUEST_META,Time.get_ticks_msec()-Finale.AUTOPLAY_WINDOW_MSEC-1000)
		app.session.receive_state(opened,"tester")
		await process_frame
		check(player()==null or not player().playing,"A stale open request does not autoplay")
		check(named("FestivalPlay")!=null,"A stale request still offers 播放開幕")
	app._close_modal()
	# 4. Later entries (journal / re-entry) never autoplay even after a recent click.
	app.session.receive_state(opened,"tester")
	story(0,false)
	await process_frame
	check(player()==null or not player().playing,"Re-entering an opened story starts still")
	check(app.session.snapshot==opened,"Autoplay entry points do not mutate the snapshot")
