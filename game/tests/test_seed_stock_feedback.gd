extends SceneTree
const App=preload("res://scripts/main.gd")
const World=preload("res://scripts/world.gd")
const FIELD:=Vector2i(39,34)
var checks:=0
var failures:=0
var app:App
var path:="user://seed-stock-%d.json"%OS.get_process_id()

func _initialize()->void:
	create_timer(35.0).timeout.connect(func():quit(2))
	run.call_deferred()

func expect(ok:bool,message:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(message)

func run()->void:
	app=preload("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	if "--large-text" in OS.get_cmdline_user_args():
		app.sound.preferred_text_scale=3
		app._apply_font_scale_tree()
	app.session.profile.token="seed-stock-qa"
	if app.session.host(0,"種子用量測試",path)!=OK:
		quit(1)
		return
	app.session.set_physics_process(false)
	app.WanganUI.dismiss(app)
	var world:World=app.session.world
	var token:String=app.session.profile.token
	var player:Dictionary=world.state.players[token]
	# Fixture: one seed, an empty field and the player beside it.
	player.x=37.5
	player.y=34.5
	player.inventory.radish_seed=1
	world.state.crops[World.key(FIELD)]={"kind":"","growth":0.0,"wet":false,"owner":token}
	app.session._send_snapshot(1)
	app.crop="radish"
	app._select_tool("seed")
	expect(app.selected_label.text.contains("種子 ×1"),"The toolbar shows the last seed")
	app._use_selected_at(FIELD)
	expect(world.state.crops[World.key(FIELD)].kind=="radish" and player.inventory.radish_seed==0,"The last seed goes into the plot")
	await create_timer(0.25).timeout
	expect(app.selected_label.text.contains("×0"),"The toolbar warns immediately after the stock update")
	var request_count:int=app.session.counter
	app._use_selected_at(FIELD)
	expect(app.toast.text.contains("種子用完了") and app.toast.text.contains("小栗"),"Trying the same plot again explains the empty stock and where to replenish")
	app._use_selected_at(FIELD+Vector2i.DOWN)
	expect(app.session.counter==request_count,"Empty clicks leave both planted and unprepared plots alone")
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--shot=") or DisplayServer.get_name()=="headless":continue
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png(arg.trim_prefix("--shot="))==OK,"Capture the empty stock warning")
	app.controller_navigation=true
	app._use_selected_at(FIELD)
	expect(app.toast.text.contains("作物種子"),"Controller guidance names the seed menu")
	app.crop="lettuce"
	app._select_tool("seed")
	expect(app.selected_label.text.contains("種子 ×") and not app.selected_label.text.contains("用完"),"Selecting a stocked seed updates the count")
	player.inventory.seeder=1
	app.crop="radish"
	app.session._send_snapshot(1)
	app._select_tool("seed_area")
	app._use_selected_at(FIELD)
	expect(app.selected_label.text.contains("×0") and app.toast.text.contains("種子用完") and app.session.counter==request_count,"A machine also explains empty seed stock without starting work")
	if app.village_art_preview:
		await test_seed_catalog(player)
		await test_seed_controller(player)
	app.session.shutdown()
	for suffix in ["",".bak",".tmp",".writer-lock"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	app.queue_free()
	await process_frame
	print("SEED_STOCK_CHECK checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))

func test_seed_catalog(player:Dictionary) -> void:
	app._seed_menu()
	await process_frame
	var empty:=app.modal.find_child("SeedSlot_radish",true,false) as Button
	var stocked:=app.modal.find_child("SeedSlot_lettuce",true,false) as Button
	var choose:=app.modal.find_child("SeedConfirm",true,false) as Button
	expect(empty!=null and stocked!=null and choose!=null,"Seed menu exposes both stock states")
	if empty==null or stocked==null or choose==null:
		app._close_modal()
		return
	empty.pressed.emit()
	var badge:=empty.get_node("SeedStock") as Label
	var stocked_badge:=stocked.get_node("SeedStock") as Label
	expect(badge.text=="0" and stocked_badge.text=="3" and choose.disabled,"The grid shows current quantities and refuses choosing a depleted seed")
	choose.pressed.emit()
	expect(app.modal!=null and app.crop=="radish","A stale confirmation cannot close the menu with empty stock")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed-shot=") and DisplayServer.get_name()!="headless":
			await process_frame
			await RenderingServer.frame_post_draw
			var ancestor:=choose.get_parent()
			while ancestor!=null and not ancestor is ScrollContainer:
				ancestor=ancestor.get_parent()
			var scroll:=ancestor as ScrollContainer
			expect(scroll!=null and scroll.get_global_rect().encloses(choose.get_global_rect()),"Seed confirmation is visible without scrolling")
			expect(root.get_texture().get_image().save_png(arg.trim_prefix("--seed-shot="))==OK,"Capture stocked and empty seeds on the grid")
	player.inventory.radish_seed=2
	app.session._send_snapshot(1)
	app.life_panels.refresh(app)
	expect(badge.text=="2" and not choose.disabled,"Restocking refreshes the open grid and confirmation")
	stocked.pressed.emit()
	choose.pressed.emit()
	expect(app.modal==null and app.crop=="lettuce" and app.selected=="seed_area","Changing to an available seed keeps the portable seeder equipped")

func tap_pad(button:JoyButton) -> void:
	for pressed in [true,false]:
		var event:=InputEventJoypadButton.new()
		event.button_index=button
		event.device=0
		event.pressed=pressed
		root.push_input(event)
	await process_frame

func test_seed_controller(player:Dictionary) -> void:
	player.inventory.radish_seed=0
	app.crop="radish"
	app.session._send_snapshot(1)
	app.controller_navigation=true
	app._seed_menu()
	await process_frame
	await process_frame
	var radish:=app.modal.find_child("SeedSlot_radish",true,false) as Button
	var lettuce:=app.modal.find_child("SeedSlot_lettuce",true,false) as Button
	var choose:=app.modal.find_child("SeedConfirm",true,false) as Button
	expect(root.gui_get_focus_owner()==radish,"Controller opens on the currently selected crop")
	expect(app.modal_feedback.text=="A 選取 · X 移到確認 · B 返回","Seed picker explains controller selection and confirmation")
	app._refresh_hud()
	expect(app.view.hide_interaction_prompt and not app.selected_label.visible,"World action prompts do not compete with seed selection")
	await tap_pad(JOY_BUTTON_X)
	expect(root.gui_get_focus_owner()==radish and choose.disabled,"X leaves focus on the depleted crop")
	await tap_pad(JOY_BUTTON_DPAD_RIGHT)
	expect(root.gui_get_focus_owner()==lettuce,"D-pad moves across the seed grid")
	await tap_pad(JOY_BUTTON_A)
	expect(lettuce.button_pressed and not choose.disabled,"A selects the stocked crop")
	await tap_pad(JOY_BUTTON_X)
	expect(root.gui_get_focus_owner()==choose and app.modal!=null,"X moves to confirmation without planting or equipping")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed-controller-shot=") and DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			expect(root.get_texture().get_image().save_png(arg.trim_prefix("--seed-controller-shot="))==OK,"Capture the focused seed confirmation and controller hints")
	player.inventory.lettuce_seed=0
	app.session._send_snapshot(1)
	app.life_panels.refresh(app)
	expect(choose.disabled and root.gui_get_focus_owner()==lettuce,"A stock change returns focus to the selected crop")
	player.inventory.lettuce_seed=3
	app.session._send_snapshot(1)
	app.life_panels.refresh(app)
	await tap_pad(JOY_BUTTON_X)
	await tap_pad(JOY_BUTTON_DPAD_LEFT)
	expect(root.gui_get_focus_owner()==lettuce,"Left from confirmation returns to the selected crop")
	await tap_pad(JOY_BUTTON_X)
	await tap_pad(JOY_BUTTON_A)
	expect(app.modal==null and app.crop=="lettuce" and app.selected=="seed_area","A confirms the crop and keeps the seeder equipped")
	app.crop="radish"
	app._seed_menu()
	await process_frame
	await process_frame
	for _row in 6:
		await tap_pad(JOY_BUTTON_DPAD_DOWN)
	var sapling:=app.modal.find_child("SeedSlot_sapling",true,false) as Button
	var ancestor:=sapling.get_parent()
	while ancestor!=null and not ancestor is ScrollContainer:
		ancestor=ancestor.get_parent()
	var grid_scroll:=ancestor as ScrollContainer
	expect(root.gui_get_focus_owner()==sapling and grid_scroll!=null and grid_scroll.scroll_vertical>0,"D-pad scrolls to the final row of the seed grid")
	await tap_pad(JOY_BUTTON_B)
	expect(app.modal==null,"B closes the seed menu")
	app._refresh_hud()
	expect(not app.view.hide_interaction_prompt and app.selected_label.visible,"Closing the seed picker restores the world action prompts")
