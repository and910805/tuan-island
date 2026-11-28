extends SceneTree

const World=preload("res://scripts/world.gd")
const History=preload("res://scripts/history_ui.gd")
const IndexUI=preload("res://scripts/history_index_ui.gd")
var app:Node
var checks:=0
var failures:=0
var capture_dir:=""

func _initialize() -> void:
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
	run.call_deferred()

func check(ok:bool,message:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(message)

func push(name:String) -> void:
	var control:=app.modal.find_child(name,true,false) as Button
	check(control!=null and not control.disabled,"Available button "+name)
	if control!=null and not control.disabled:
		control.pressed.emit()

func click_text(line:String) -> void:
	for control:Button in app.modal.find_children("*","Button",true,false):
		if control.text==line and not control.disabled:
			control.pressed.emit()
			check(true,"Clicked "+line)
			return
	check(false,"Missing button "+line)

func check_index(view:String,place:String) -> void:
	check(IndexUI.is_open(app),"Opened actual history index")
	check(app.modal.get_meta("history_index_view","")==view,"History view is "+view)
	check(app.modal.get_meta("history_index_place","")==place,"History place is "+place)

func settle(frames:=5) -> void:
	for frame in frames:await process_frame

func joy(button:JoyButton) -> void:
	for pressed in [true,false]:
		var event:=InputEventJoypadButton.new()
		event.button_index=button
		event.pressed=pressed
		root.push_input(event)
	await settle()

func visible_focus() -> Control:
	var focus:=root.gui_get_focus_owner()
	var inside:bool=is_instance_valid(focus) and is_instance_valid(app.modal) and app.modal.is_ancestor_of(focus)
	check(inside,"Controller focus stays in the history modal")
	if not inside:return null
	var center:=focus.get_global_rect().get_center()
	check(focus.is_visible_in_tree() and root.get_visible_rect().has_point(center),"Focus is visible within the window")
	var scroll:=app.modal.find_child("ModalScroll",true,false) as ScrollContainer
	if is_instance_valid(scroll) and scroll.is_ancestor_of(focus):
		check(scroll.get_global_rect().has_point(center),"The scroller reveals the focused control")
	return focus

func capture(name:String) -> void:
	if capture_dir.is_empty() or DisplayServer.get_name()=="headless":return
	app.view.queue_redraw()
	await RenderingServer.frame_post_draw
	var shot:=root.get_texture().get_image()
	check(shot.save_png(capture_dir.path_join(name+".png"))==OK,"Saved "+name)

func check_large_text(world:World) -> void:
	app.session.world=world
	app.session.peers[1]="tester"
	app.playing=true
	app.sound.master_volume=0.0
	app.sound.refresh_gains()
	app.sound.preferred_text_scale=3
	app._apply_font_scale_tree()
	check(is_equal_approx(app.font_scale_factor(),1.25),"The in-game font scale is 125 percent")
	world.state.players.tester.region="lanyang"
	world.state.players.tester.x=33.5
	world.state.players.tester.y=29.5
	var snapshot:=world.region_snapshot("lanyang")
	snapshot.history_memory["mine_fieldwork"]={"panned":true,"delivered":true}
	for extent:Vector2i in [Vector2i(1024,640),Vector2i(1280,800)]:
		root.size=extent
		app.session.snapshot=snapshot
		app.view.update_snapshot(snapshot,app.session.own_id)
		app.controller_navigation=false
		IndexUI.open(app,"","year",app._map_menu)
		await settle()
		app._layout_preview()
		await settle()
		var window:=root.get_visible_rect()
		var scroll:=app.modal.find_child("ModalScroll",true,false) as ScrollContainer
		check(window.encloses(app.modal.get_global_rect().grow(-1.0)),"History modal fits %s"%str(extent))
		check(is_instance_valid(scroll) and scroll.horizontal_scroll_mode==ScrollContainer.SCROLL_MODE_DISABLED,"History keeps a vertical scroll path")
		for name:String in ["HistoryIndexByYear","HistoryIndexByPlace","HistoryIndexPlace_yilan","HistoryIndexPlace_beimen"]:
			var button:=app.modal.find_child(name,true,false) as Button
			check(is_instance_valid(scroll) and is_instance_valid(button) and scroll.get_global_rect().encloses(button.get_global_rect().grow(-1.0)),"Visible 125 percent control "+name)
		var first_action:=app.modal.find_child("HistoryIndexOpen_yilan_1813",true,false) as Button
		check(is_instance_valid(scroll) and is_instance_valid(first_action) and scroll.get_global_rect().encloses(first_action.get_global_rect().grow(-1.0)),"The first story can be opened without scrolling")
		await capture("history-years-%dx%d"%[extent.x,extent.y])
		await joy(JOY_BUTTON_DPAD_DOWN)
		var first:=visible_focus()
		var moved:=false
		for step in 4:
			await joy(JOY_BUTTON_DPAD_DOWN)
			var focused:=visible_focus()
			moved=moved or (focused!=null and focused!=first)
		check(moved,"D-pad moves focus between controls")
		var places:=app.modal.find_child("HistoryIndexByPlace",true,false) as Button
		if is_instance_valid(places):places.grab_focus()
		await joy(JOY_BUTTON_A)
		check_index("place","")
		var restored:=visible_focus()
		check(restored!=null and restored.name=="HistoryIndexByPlace","Switching views keeps the focus on the selected tab")
		await capture("history-places-%dx%d"%[extent.x,extent.y])
		await joy(JOY_BUTTON_B)
		check(not is_instance_valid(app.modal),"B closes the index")
		world.state.players.tester.region="home"
		app.session.snapshot=world.region_snapshot("home")
		app.view.update_snapshot(app.session.snapshot,app.session.own_id)
		app._map_menu()
		await settle()
		var legend:=app.modal.find_child("IslandMapLegend",true,false) as Label
		check(is_instance_valid(legend) and legend.text.contains("紅點：你") and legend.text.contains("棕色：農田與建物"),"The island map footer shows its marker legend")
		var map_scroll:=app.modal.find_child("ModalScroll",true,false) as ScrollContainer
		check(is_instance_valid(legend) and is_instance_valid(map_scroll) and not map_scroll.is_ancestor_of(legend) and root.get_visible_rect().encloses(legend.get_global_rect().grow(-1.0)),"The island legend stays fully visible outside scrolling")
		check(is_instance_valid(legend) and legend.get_line_count()==1,"The map legend stays on one line at 125 percent")
		await capture("home-map-%dx%d"%[extent.x,extent.y])
		var notice:="同行島民已抵達風鈴渡口，現在可以一起出發。"
		app._notice(notice,true)
		await settle()
		check(is_instance_valid(legend) and legend.text.contains("紅點：你") and app.modal_feedback.text==notice and root.get_visible_rect().encloses(legend.get_global_rect().grow(-1.0)),"Map notifications leave the legend readable")
		app._close_modal()

func run() -> void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	app.menu.hide()
	app.hud.show()
	app.session.own_id="tester"
	var world:=World.new()
	world.add_player("tester","旅人")
	world.state.players.tester.region="lanyang"
	world.state.lanyang_life.repaired=true
	app.session.snapshot=world.region_snapshot("lanyang")
	History.open(app,"journal")
	push("HistoryIndexButton")
	check_index("year","")
	push("HistoryIndexByPlace")
	await process_frame
	push("HistoryIndexPlace_yilan")
	await process_frame
	check_index("place","yilan")
	push("HistoryIndexOpen_yilan_1813")
	check(app.modal.get_meta("history_mode","")=="sources","Chronology card opens its original source page")
	click_text("回到記憶頁")
	check_index("place","yilan")
	push("HistoryIndexBack")
	check(app.modal.get_meta("history_mode","")=="journal","Index returns to the resident journal")
	for location:String in ["lanyang","home"]:
		world.state.players.tester.region=location
		app.session.snapshot=world.region_snapshot(location)
		app._map_menu()
		push("MapPlaceMemory")
		check_index("place","yilan" if location=="lanyang" else "wangan")
		push("HistoryIndexBack")
		check(app.modal.get_meta("life_modal_layout","")=="island_map","Index returns to local map "+location)
	world.state.players.tester.region="beimen"
	app.session.snapshot=world.region_snapshot("beimen")
	app.session.snapshot.salt_pan["own"]={"record":{"raked":1}}
	IndexUI.open(app,"beimen","place",app._map_menu)
	push("HistoryIndexOpen_salt_1818")
	check(app.modal.get_meta("salt_site","")=="journal","Beimen card opens salt journal")
	push("SaltBookClose")
	check_index("place","beimen")
	app._close_modal()
	await check_large_text(world)
	app.queue_free()
	await process_frame
	print("HISTORY_INDEX_CONTROLS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
