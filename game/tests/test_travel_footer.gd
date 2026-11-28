extends SceneTree
## 旅途車票的出發列：特大字、1024×640 長路線時，「出發」仍固定在視窗底部，不必下捲。
## 用法：godot --path game --resolution 1024x640 --script res://tests/test_travel_footer.gd -- <截圖輸出目錄>
const World=preload("res://scripts/world.gd")
const Transit=preload("res://scripts/transit.gd")
const Travel=preload("res://scripts/travel_ui.gd")
var app
var output:=""
var checks:=0
var failures:=0
var token:String
var actor:Dictionary

func _initialize()->void:run.call_deferred()

func check(ok:bool,message:String)->void:
	checks+=1
	if not ok:failures+=1
	print("%s %s"%["PASS" if ok else "FAIL",message])

func frames(count:=4)->void:
	for i in count:await process_frame

func inside_scroll(control:Control)->bool:
	var parent:=control.get_parent()
	while parent!=null:
		if parent is ScrollContainer:return true
		parent=parent.get_parent()
	return false

func joy(button:JoyButton)->void:
	for down in [true,false]:
		var event:=InputEventJoypadButton.new()
		event.button_index=button
		event.pressed=down
		root.push_input(event)
	await frames()

func key(code:Key)->void:
	for down in [true,false]:
		var event:=InputEventKey.new()
		event.keycode=code
		event.physical_keycode=code
		event.pressed=down
		root.push_input(event)
	await frames()

func click(control:Control)->void:
	var pos:=control.get_global_transform_with_canvas()*(control.size*0.5)
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
		event.position=pos
		event.global_position=pos
		event.pressed=down
		event.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(event,true)
	await create_timer(0.5).timeout

func place(region:String,far:=false)->void:
	Travel.dismiss_arrival(app)
	if is_instance_valid(app.modal):app._close_modal()
	actor.region=region
	var cell:Vector2i=Transit.points(region).trail.cell
	var at:=Vector2(cell)+(Vector2(40,40) if far else Vector2(0.5,1.5))
	actor.x=at.x
	actor.y=at.y
	app.session._send_snapshot(1)
	await frames(6)

func open_ticket()->void:
	app._travel_menu("trail","home")
	await create_timer(0.45).timeout
	app._layout_preview()
	await frames(3)

func depart()->Button:
	return app.modal.find_child("TravelDepart",true,false) as Button if is_instance_valid(app.modal) else null

func shot(name:String)->void:
	if output.is_empty():return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(name+".png"))==OK,"wrote "+name+".png")

func verify_open(label:String)->void:
	var button:=depart()
	check(button!=null and not button.disabled,label+": departure available")
	if button==null:return
	var view:=root.get_visible_rect()
	var box:=button.get_global_rect()
	check(button.is_visible_in_tree() and view.encloses(box),label+": departure inside the viewport")
	check(app.modal.get_global_rect().encloses(box),label+": departure inside the modal")
	check(not inside_scroll(button),label+": departure is outside every scroll container")
	var scroll:=app.modal.find_child("ModalScroll",true,false) as ScrollContainer
	check(scroll!=null and scroll.scroll_vertical==0 and not scroll.get_global_rect().intersects(box),label+": no scroll is needed to reach departure")
	check(app.modal.find_child("TravelLocalMap",true,false)!=null and app.modal.find_child("TravelMapMarks",true,false)!=null,label+": local map link and map markers remain")
	check(app.modal.find_child("TravelTicket",true,false)!=null and app.modal.find_child("SelectRoute_home",true,false)!=null,label+": ticket and route choices remain")
	var marks:Dictionary=app.modal.find_child("TravelMapMarks",true,false).get_meta("travel_marks")
	check(marks.labels.any(func(l):return l.id=="star_garden" and str(l.text).ends_with("・目前")) and marks.selected_region=="home" and marks.current.at!=marks.selected.at,label+": current and selected markers stay distinct")

func run()->void:
	# 回歸執行器只傳旗標（--profile=isolated-regression）；只有不以 -- 開頭的參數才是截圖輸出目錄。
	var args:=Array(OS.get_cmdline_user_args()).filter(func(a):return not str(a).begins_with("--"))
	output=str(args[0]) if args.size()>0 else ""
	app=preload("res://main.tscn").instantiate()
	root.add_child(app)
	app.session.profile.token="travel-footer-test"
	var world_path:=(output if not output.is_empty() else OS.get_environment("TEMP")).path_join("travel-footer-world.json")
	# 每次從全新世界開始：不沿用上一輪留下的存檔。
	for stale in [world_path,world_path+".bak"]:
		if FileAccess.file_exists(stale):DirAccess.remove_absolute(stale)
	if app.session.host(0,"車票出發列",world_path)!=OK:
		print("FAIL host");quit(1);return
	await create_timer(0.3).timeout
	app.session.set_physics_process(false)
	if is_instance_valid(app.modal):app._close_modal()
	app.WanganUI.dismiss(app)
	app.sound.preferred_text_scale=app.TEXT_SCALE_FACTORS.size()-1
	app._apply_font_scale_tree()
	var world:World=app.session.world
	token=app.session.peers[1]
	actor=world.state.players[token]
	world.state.board=true
	world.state.picnic=true
	world.state.chapter_one.shipped=true
	world.state.chapter_one.watered=true
	var tea:Dictionary=World.TEA_CERAMICS.FRESH.duplicate(true)
	tea.merge({"intro":true,"potter":true,"reused":true,"reuse_count":1,"trials":{"jar":true,"fiber":true},"tea_discussed":true,"comparison_complete":true},true)
	world.state.tea_ceramics.players[token]=tea
	var flower:Dictionary=World.FLOWER_NURSERY.FRESH.duplicate(true)
	flower.merge({"letter":true,"intro":true,"shipped":true,"complete":true},true)
	for kind in World.FLOWER_NURSERY.FLOWERS:
		flower.planted[kind]=true
		flower.harvested[kind]=2
		flower.saved[kind]=true
	world.state.flower_nursery.players[token]=flower
	world.state.flower_nursery.garden={"given":{"blue_dye":4,"orange_blossom":4,"chime_herb":2},"contributors":{token:10},"complete":true,"completed_at":0.0}
	for stop in ["maokong","yingge","tianwei"]:actor.travel_book.visited[stop]=true
	actor.travel_book.visited["star_garden"]=true
	for extent in [Vector2i(1024,640),Vector2i(1280,800)]:
		root.size=extent
		await frames(6)
		var label:="%dx%d"%[extent.x,extent.y]
		world.state.picnic=true
		# 真實滑鼠點擊
		await place("star_garden")
		await open_ticket()
		verify_open(label+" mouse")
		await shot("travel-footer-"+label)
		var button:=depart()
		if button!=null:
			await click(button)
			check(actor.region=="home","%s: mouse click on the footer button arrives home"%label)
		# 鍵盤：Enter 啟動已聚焦的出發鍵
		await place("star_garden")
		await open_ticket()
		button=depart()
		if button!=null:
			button.grab_focus()
			await key(KEY_ENTER)
			await create_timer(0.5).timeout
			check(actor.region=="home","%s: keyboard Enter on the focused departure arrives home"%label)
		# 手把：X 聚焦出發、方向鍵到「地方路線圖」、A 開啟、B 返回、Esc 關閉
		await place("star_garden")
		await open_ticket()
		await joy(JOY_BUTTON_X)
		check(root.gui_get_focus_owner()==depart(),label+": controller X focuses the departure")
		await joy(JOY_BUTTON_DPAD_RIGHT)
		var local:=app.modal.find_child("TravelLocalMap",true,false) as Button
		check(root.gui_get_focus_owner()==local,label+": D-pad right reaches the route-information link")
		await joy(JOY_BUTTON_A)
		await frames(4)
		check(is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout","")=="island_map",label+": A opens the route information map")
		await joy(JOY_BUTTON_B)
		check(is_instance_valid(app.modal) and app.modal.get_meta("travel_station","")=="trail" and app.modal.get_meta("travel_selected","")=="home" and depart()!=null,label+": B returns to the same ticket")
		await key(KEY_ESCAPE)
		check(not is_instance_valid(app.modal) and actor.region=="star_garden",label+": Esc closes the ticket without travelling")
		# 滑鼠打開路線資訊連結
		await open_ticket()
		local=app.modal.find_child("TravelLocalMap",true,false) as Button
		await click(local)
		check(is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout","")=="island_map",label+": mouse opens the route information map")
		await joy(JOY_BUTTON_B)
		# 鎖定車票：清楚可見的停用動作
		for locked in [["picnic",false,"先完成渡口共餐"],["far",true,"請先走到乘車點"]]:
			world.state.picnic=locked[0]!="picnic"
			await place("star_garden",locked[0]=="far")
			await open_ticket()
			button=depart()
			var reason:=app.modal.find_child("TravelDepartReason",true,false) as Label
			check(button!=null and button.disabled and button.is_visible_in_tree() and root.get_visible_rect().encloses(button.get_global_rect()),"%s: locked (%s) departure is visible and disabled"%[label,locked[0]])
			check(reason!=null and reason.visible and reason.text.contains(str(locked[2])) and root.get_visible_rect().encloses(reason.get_global_rect()),"%s: locked (%s) shows reason: %s"%[label,locked[0],reason.text if reason else "none"])
			var style:=button.get_theme_stylebox("disabled") as StyleBoxTexture
			check(style!=null and style.modulate_color!=Color.WHITE and button.get_theme_color("font_disabled_color")!=button.get_theme_color("font_color"),label+": disabled look differs from the enabled look")
			if locked[0]=="picnic":await shot("travel-footer-locked-"+label)
			await click(button)
			check(is_instance_valid(app.modal) and actor.region=="star_garden",label+": clicking a locked departure does nothing")
		world.state.picnic=true
	app.session.shutdown()
	print("TRAVEL_FOOTER checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
