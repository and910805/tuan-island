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
	app.session.shutdown()
	for suffix in ["",".bak",".tmp",".writer-lock"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	app.queue_free()
	await process_frame
	print("SEED_STOCK_CHECK checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
