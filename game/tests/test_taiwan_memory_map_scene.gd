extends "res://tests/test_travel_footer.gd"

const Index=preload("res://scripts/history_index.gd")
const MemoryMap=preload("res://scripts/taiwan_memory_map_ui.gd")
const TeaHistory=preload("res://scripts/tea_place_history.gd")

func btn(id:String) -> Button:
	return app.modal.find_child(id,true,false) as Button if is_instance_valid(app.modal) else null

func tap(id:String) -> bool:
	var control:=btn(id)
	var available:=is_instance_valid(control) and control.is_visible_in_tree() and not control.disabled
	check(available,"Clickable "+id)
	if not available:return false
	var owner:=control.get_parent()
	while owner!=null:
		if owner is ScrollContainer:owner.ensure_control_visible(control)
		owner=owner.get_parent()
	await frames()
	await click(control)
	return true

func fits(id:String) -> void:
	var item:Control=app.modal.find_child(id,true,false) as Control
	check(item!=null and item.is_visible_in_tree() and root.get_visible_rect().grow(1).encloses(item.get_global_rect()),id+" fits on screen")

func tea_story(place:String,label:String) -> bool:
	if not await tap("TaiwanMemoryPin_"+place):return false
	if not await tap("TaiwanMemoryOpen"):return false
	var fact_id:String=TeaHistory.IDS[place]
	if not await tap("HistoryIndexOpen_"+fact_id):return false
	var year:=app.modal.find_child("TeaHistoryYear",true,false) as Label
	var source:=app.modal.find_child("TeaHistorySource0",true,false) as LinkButton
	check(year!=null and year.text.begins_with(str(TeaHistory.CARDS[fact_id].year)) and source!=null and source.uri==TeaHistory.CARDS[fact_id].sources[0][1],"The tea-town date opens a card with a verified reference")
	fits("TeaHistoryIllustration")
	fits("TeaHistorySource0")
	await shot("history-"+place+"-"+label)
	if not await tap("TeaHistoryBack"):return false
	if not await tap("HistoryIndexOpen_"+Index.TEA_MEMORY_IDS[place]):return false
	var narration:=app.modal.find_child("TeaMemoryNarration",true,false) as Label
	var art:=app.modal.find_child("TeaMemoryIllustration",true,false) as TextureRect
	if narration==null or art==null:check(false,"Tea memory page opens for "+place);return false
	var first_text:=narration.text
	var first_art:=art.texture
	if not await tap("TeaMemoryStep2"):return false
	check(narration.text!=first_text and art.texture!=null and art.texture!=first_art,"Choosing a story beat updates its text and illustration")
	fits("TeaMemoryNarration")
	await shot("memory-"+place+"-"+label)
	if not await tap("TeaMemoryReadHistory"):return false
	if not await tap("TeaHistoryBack"):return false
	check(app.modal.get_meta("tea_memory_step",-1)==2,"Reading the historic card returns to the same story page")
	await key(KEY_ESCAPE)
	check(app.modal.get_meta("history_index_place","")==place,"Esc returns to the same place index")
	if not await tap("HistoryIndexBack"):return false
	check(app.modal.get_meta("taiwan_memory_place","")==place,"The story route returns to the selected tea location")
	return true

func visit_map(label:String) -> void:
	await key(KEY_M)
	if not await tap("LocalMapTravel"):return
	var expected_station:=str(app.modal.get_meta("travel_station",""))
	var expected_route:=str(app.modal.get_meta("travel_selected",""))
	var departure_locked:=depart().disabled
	check(expected_station=="ferry" and not expected_route.is_empty() and departure_locked,"Original ticket has a destination and respects distance to the ferry")
	fits("TravelMemoryMap")
	await shot("ticket-"+label)
	if not await tap("TravelMemoryMap"):return

	check(app.modal.get_meta("life_modal_layout","")==MemoryMap.LAYOUT,"Travel opens the Taiwan memory map")
	var markers:Array[Rect2]=[]
	for place:String in Index.PLACE_ORDER:
		var id:="TaiwanMemoryPin_"+place
		fits(id)
		var pin:=btn(id)
		if pin==null:continue
		check(pin.focus_mode==Control.FOCUS_ALL,"Map pin is keyboard focusable: "+place)
		var box:=pin.get_global_rect()
		check(not markers.any(func(other:Rect2):return other.intersects(box)),"Separate hit area for "+place)
		markers.append(box)
	fits("TaiwanMemoryOpen")
	fits("TaiwanMemoryBack")
	for place:String in ["wangan","yilan","beimen"]:
		if not await tap("TaiwanMemoryPin_"+place):return
		var title:=app.modal.find_child("TaiwanMemoryTitle",true,false) as Label
		check(app.modal.get_meta("taiwan_memory_place","")==place and title.text==Index.place_name(place),"The pin shows its matching place: "+place)
	if not await tap("TaiwanMemoryPin_jinguashi"):return
	check(app.modal.get_meta("taiwan_memory_place","")=="jinguashi","A mouse click selects the northern mine")
	var hint:=app.modal.find_child("TaiwanMemoryHint",true,false) as Label
	check(hint!=null and hint.text.contains("淘砂"),"Locked mine describes the next activity")
	await shot("memory-map-locked-"+label)
	if not await tap("TaiwanMemoryOpen"):return
	check(app.modal.get_meta("history_index_place","")=="jinguashi","The open button filters the mine in the index")
	check(btn("HistoryIndexOpen_mine_1890")==null,"A locked chapter has no source story action")
	if not await tap("HistoryIndexBack"):return
	check(app.modal.get_meta("taiwan_memory_place","")=="jinguashi","Returning retains the last map pin")
	btn("TaiwanMemoryPin_jinguashi").grab_focus()
	await joy(JOY_BUTTON_DPAD_DOWN)
	check(root.gui_get_focus_owner()==btn("TaiwanMemoryPin_yilan"),"A simulated controller can move focus to the nearby pin")
	await joy(JOY_BUTTON_A)
	check(app.modal.get_meta("taiwan_memory_place","")=="yilan","The controller selects the focused place")

	var dock:=btn("TaiwanMemoryPin_donggang")
	if dock==null:return
	dock.grab_focus()
	await key(KEY_ENTER)
	check(app.modal.get_meta("taiwan_memory_place","")=="donggang","Enter selects Donggang")
	fits("TaiwanMemoryTitle")
	fits("TaiwanMemoryCount")
	var count:=app.modal.find_child("TaiwanMemoryCount",true,false) as Label
	check(count!=null and count.text.count("2")>=2,"The memory map shows both collected chapters")
	await shot("memory-map-visited-"+label)
	if not await tap("TaiwanMemoryOpen"):return
	check(app.modal.get_meta("history_index_place","")=="donggang" and btn("HistoryIndexOpen_"+Index.DONGGANG_FACT_ID)!=null,"Collected memory opens in the filtered index")
	if not await tap("HistoryIndexBack"):return
	check(app.modal.get_meta("taiwan_memory_place","")=="donggang","Returning retains the southern pin too")
	check(root.gui_get_focus_owner()==btn("TaiwanMemoryPin_donggang"),"Returning restores focus to the selected port")
	await joy(JOY_BUTTON_DPAD_DOWN)
	check(root.gui_get_focus_owner()==btn("TaiwanMemoryPin_haikou"),"D-pad reaches Haikou from Donggang")
	await joy(JOY_BUTTON_A)
	var selected_haikou:bool=is_instance_valid(app.modal) and app.modal.get_meta("taiwan_memory_place","")=="haikou"
	check(selected_haikou,"A selects Haikou instead of the neighboring port")
	if not selected_haikou:return
	await shot("memory-map-haikou-"+label)
	if not await tap("TaiwanMemoryOpen"):return
	check(app.modal.get_meta("history_index_place","")=="haikou","Haikou opens its own place index")
	if not await tap("HistoryIndexOpen_"+Index.HAIKOU_STORY_ID):return
	fits("HaikouWindStoryArt")
	await shot("memory-haikou-story-"+label)
	if not await tap("HaikouWindStoryBack"):return
	if not await tap("HistoryIndexBack"):return
	check(app.modal.get_meta("taiwan_memory_place","")=="haikou","Returning from the story retains the Haikou pin")
	if not await tea_story("maokong",label):return
	if not await tea_story("yingge",label):return
	if not await tap("TaiwanMemoryBack"):return
	check(app.modal.get_meta("travel_station","")==expected_station and app.modal.get_meta("travel_selected","")==expected_route,"The original station and ticket selection are restored")
	check(depart().disabled==departure_locked,"Returning preserves departure gating")
	if not await tap("TravelMemoryMap"):return
	await key(KEY_ESCAPE)
	check(app.modal.get_meta("travel_selected","")==expected_route,"Escape from the map returns to the original ticket")
	await key(KEY_ESCAPE)

func run() -> void:
	create_timer(90.0).timeout.connect(func():check(false,"Taiwan memory map watchdog");quit(1))
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if not output.is_empty():DirAccess.make_dir_recursive_absolute(output)
	if DisplayServer.get_name()=="headless":check(false,"Windows native renderer required");quit(1);return
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	var prefix:=OS.get_environment("TEMP").path_join("taiwan-memory-map-%d"%OS.get_process_id())
	app.settings_path=prefix.get_file()+".cfg"
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	app.session.profile.token="taiwan-memory-map-qa"
	var path:=prefix+".json"
	if app.session.host(0,"旅圖旅人",path)!=OK:check(false,"Open isolated world");quit(1);return
	var world:World=app.session.world
	token=app.session.peers[1]
	actor=world.state.players[token]
	# Use a saved-style tea record and real session projection for cross-region reading.
	for place:String in ["donggang","maokong","yingge","haikou"]:actor.travel_book.visited[place]=true
	var tea_record:Dictionary=World.TEA_CERAMICS.FRESH.duplicate(true)
	tea_record.merge({"intro":true,"potter":true,"potter_story":true,"tea_discussed":true,"reused":true,"trials":{"jar":true,"fiber":false}},true)
	world.state.tea_ceramics.players[token]=tea_record
	world.state.picnic=true
	app.playing=true
	app.menu.hide()
	app.hud.show()
	app.WanganUI.dismiss(app)
	app.session._send_snapshot(1)
	var original:=JSON.stringify(actor)
	var clock:float=world.state.time
	for extent:Vector2i in [Vector2i(1024,640),Vector2i(1280,800)]:
		root.size=extent
		app.sound.preferred_text_scale=3 if extent.x==1024 else 1
		app._apply_font_scale_tree()
		await frames(8)
		await visit_map("%dx%d"%[extent.x,extent.y])
		if is_instance_valid(app.modal):app._close_modal()
	check(original==JSON.stringify(actor) and float(world.state.time)==clock,"Map navigation does not change the player profile or island clock")
	app.session.shutdown()
	for suffix:String in ["",".bak",".tmp",".writer-lock"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("TAIWAN_MEMORY_MAP_SCENE checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))
