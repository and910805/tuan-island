extends SceneTree

const World=preload("res://scripts/world.gd")
const Porter=World.PORTER
const Audio=preload("res://scripts/soft_audio.gd")
var app
var checks:=0
var failures:=0

func _initialize()->void:
	run.call_deferred()

func expect(value:bool,message:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error(message)

func place(person:Dictionary,position:Vector2)->void:
	person.x=position.x
	person.y=position.y
	app.session._send_snapshot(1)

func interact(stage:int)->void:
	var step:=Porter.next_step(stage)
	app.session.perform(step.action,step.cell)

func capture(name:String)->void:
	if DisplayServer.get_name()=="headless":return
	for arg:String in OS.get_cmdline_user_args():
		if not arg.begins_with("--capture-dir="):continue
		app.view.queue_redraw()
		await RenderingServer.frame_post_draw
		var labels:Array=app.view.world_labels.filter(func(entry:Dictionary):return entry.id==Porter.POINT)
		expect(labels.size()==1 and not labels[0].show_badge,"Moving or retreating has no unavailable interaction key")
		var path:=arg.trim_prefix("--capture-dir=").path_join(name+".png")
		expect(root.get_texture().get_image().save_png(path)==OK,"Captured "+name)

func run()->void:
	var path:="user://porter-feedback-%d.json"%Time.get_ticks_usec()
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if app.session.host(0,"落石試玩",path)!=OK:
		expect(false,"The local game hosts")
		quit(1)
		return
	var world:World=app.session.world
	var token:String=app.session.profile.token
	var person:Dictionary=world.state.players[token]
	world.state.picnic=true
	world.state.board=true
	world.state.mine_depths.unlocked=6
	world.state.mine_depths.pumped=24
	person.region=Porter.REGION
	place(person,Porter.START)
	app._select_tool("pick")
	app._refresh_hud()
	expect(Porter.rock_feedback(app.view.data).is_empty(),"Life mode has no warning overlay")
	world.state.world_mode="adventure"
	app.sound.activity_captions=true
	interact(Porter.Stage.WAITING)
	place(person,Porter.MIDDLE)
	interact(Porter.Stage.TO_MIDDLE)
	var first:=Porter.rock_feedback(app.view.data)
	expect(first.get("phase",-1)==Porter.RockPhase.WARNING,"The live snapshot opens the warning overlay")
	expect(Porter.visible_step(Porter.Stage.TO_MIDDLE,app.view.data).prompt=="離開落石圈","The checkpoint gives a concrete action")
	expect(app.sound.meadow_warning.playing and app.sound.meadow_warning.stream==app.sound.sounds[Audio.PORTER_ROCK_WARNING],
		"The rock warning plays through the action-volume warning channel")
	expect(app.activity_caption.text.contains("離開地上的圓圈"),"The warning has a matching caption")
	await capture("rock-warning")
	await create_timer(0.12).timeout
	app.sound.master_volume=0.0
	app.sound.refresh_gains()
	expect(not app.sound.meadow_warning.playing,"Muting stops an active warning")
	app.sound.master_volume=1.0
	app.sound.refresh_gains()
	app.session._send_snapshot(1)
	expect(not app.sound.meadow_warning.playing,"Refreshing the warning does not replay the sound")
	expect(world.step(Porter.ROCK_WARNING_SECONDS+0.05,true),"The first rock resolves on the server")
	app.session._send_snapshot(1)
	expect(Porter.rock_feedback(app.view.data).get("phase",-1)==Porter.RockPhase.RETREAT,"The client gets the retreat marker")
	expect(Porter.visible_step(Porter.Stage.TO_MIDDLE,app.view.data).prompt=="回到出發處","The checkpoint now directs a retry")
	await capture("retreat-marker")
	place(person,Porter.START)
	expect(world.step(0.05,true),"Returning to the waypoint prepares a retry")
	place(person,Porter.MIDDLE)
	app.sound.master_volume=0.0
	app.sound.refresh_gains()
	interact(Porter.Stage.TO_MIDDLE)
	expect(not app.sound.meadow_warning.playing and not Porter.rock_feedback(app.view.data).is_empty(),"Mute leaves the warning visible without a sound")
	for frame in 24:world.move_player(token,Vector2.UP,1.0/60.0)
	expect(world.step(Porter.ROCK_WARNING_SECONDS+0.05,true),"The solo retry resolves after moving")
	app.session._send_snapshot(1)
	expect(Porter.rock_feedback(app.view.data).get("phase",-1)==Porter.RockPhase.CLEAR,"An actual side step removes the danger circle")
	place(person,Porter.MIDDLE)
	interact(Porter.Stage.TO_MIDDLE)
	expect(Porter.rock_feedback(app.view.data).is_empty() and person[Porter.FIELD]==Porter.Stage.TO_CRATE,"The cleared checkpoint advances normally")
	app.sound.master_volume=1.0
	app.sound.refresh_gains()
	person.region=World.MEADOW.REGION
	app.session._send_snapshot(1)
	app.sound.play_meadow_warning()
	expect(app.sound.meadow_warning.playing and app.sound.meadow_warning.stream==app.sound.sounds[Audio.MEADOW_WARNING],
		"The meadow still plays its own warning on the shared voice")
	await create_timer(0.12).timeout
	person.region=World.REGIONS.HOME
	app.session._send_snapshot(1)
	expect(not app.sound.meadow_warning.playing,"Leaving a region stops its warning")
	app.session.shutdown()
	app.sound.close()
	await create_timer(0.2).timeout
	app.queue_free()
	await process_frame
	print("PORTER_ROCK_FEEDBACK checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
