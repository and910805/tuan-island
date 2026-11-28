extends "res://tests/test_spring_garden_scene.gd"

const Project=World.YEAR_GREENHOUSE
const Glass=World.GREENHOUSE_GLASS
const Session=preload("res://scripts/session.gd")
const ROOF:=Glass.XINGHE_ROOF
const CROPS:=[Vector2i(40,34),Vector2i(41,34),Vector2i(40,35),Vector2i(41,35)]
const WALLS:=[Vector2i(40,33),Vector2i(41,33),Vector2i(39,34),Vector2i(42,34),Vector2i(39,35),Vector2i(42,35),Vector2i(41,36)]
const DOOR:=Vector2i(40,36)
var serial:=0
var network_copy:=""

func take(action:String,tile:Vector2i,extra:="")->bool:
	serial+=1
	var person:Dictionary=world.state.players[player_id]
	person.x=tile.x+0.5
	person.y=tile.y+0.5
	if action=="door":person.y+=1.0
	if action=="build" and extra in ["wall","window","door"]:person.y+=1.0
	var result:=world.act(player_id,"year-greenhouse-test-"+str(serial),action,tile,extra)
	return check(result.ok,"%s %s %s, %s"%[action,str(tile),extra,result.message])

func open_board()->bool:
	var person:Dictionary=world.state.players[player_id]
	person.x=40.5
	person.y=30.5
	refresh()
	await settle()
	await key(KEY_E)
	return await press("YearGreenhouseLink")

func view()->Dictionary:
	return world.year_greenhouse_view()

func make_garden()->bool:
	for i in WALLS.size():
		if not take("build",WALLS[i],"window" if i==1 else "wall"):return false
	if not take("build",DOOR,"door"):return false
	for tile:Vector2i in CROPS:
		if not take("hoe",tile) or not take("build",tile,ROOF):return false
	var species:Array=Project.CROP_FOR.values()
	for i in CROPS.size():
		if not take("seed",CROPS[i],species[i]) or not take("water",CROPS[i]):return false
	return true

func play()->void:
	if not await open_board():return
	check(not view().complete,"The project starts with an empty room")
	await capture("01-four-seasons-plan")
	await key(KEY_ESCAPE)
	if not await make_garden():return
	var growing:=view()
	check(growing.planted.size()==4 and growing.grown.is_empty() and growing.marker=="","All four live seeds belong to one sealed room")
	if not await open_board():return
	await capture("02-seedlings")
	await key(KEY_ESCAPE)
	check(world.step(305.0,true),"Advance the real winter crop clock to maturity")
	var finished_room:=view()
	check(finished_room.complete and finished_room.grown.size()==4 and not finished_room.marker.is_empty(),
		"The winter garden actually grew all four out-of-season and in-season crops")
	if not await open_board():return
	await capture("03-four-seasons-ready")
	if not await press("YearGreenhouseMap"):return
	check(app.map_view.home_route==Project.VIEW_KEY and not app.map_view.home_route_cells.is_empty(),"The map leads visitors to the greenhouse")
	await capture("04-map")
	for i in 2:
		if is_instance_valid(app.modal):await key(KEY_ESCAPE)
	root.size=Vector2i(1280,800)
	size_tag="1280x800"
	app.sound.preferred_text_scale=1
	app._apply_font_scale_tree()
	var person:Dictionary=world.state.players[player_id]
	person.x=43.5
	person.y=36.5
	refresh()
	await settle()
	app.view.camera=Vector2(40.8,35.4)*32-Vector2(root.size)/(2.0*app.view.view_zoom())
	app.view.queue_redraw()
	app.toast.hide()
	await capture("05-four-seasons-roof")
	if not take("door",DOOR):return
	check(not view().complete and view().marker=="" and world.state.crops.size()==4,"Opening the door removes the display while preserving the live crops")
	if not take("door",DOOR):return
	check(view()==finished_room,"Closing the door restores the same greenhouse and marker")
	check(world.save(),"Save the actual enclosed greenhouse and its crops")
	var loaded:=World.new()
	check(loaded.load_world(path) and loaded.year_greenhouse_view()==finished_room and not loaded.state.has(Project.VIEW_KEY),
		"Existing save fields fully restore the project")
	await share_greenhouse()
	if not take("harvest",CROPS[2]):return
	check(not view().complete and view().grown.size()==3 and view().marker=="","Harvesting the autumn crop withdraws the live display")

func test_session(label:String,token:String)->Session:
	var branch:=Node.new()
	branch.name=label
	root.add_child(branch)
	set_multiplayer(MultiplayerAPI.create_default_interface(),branch.get_path())
	var session:=Session.new()
	branch.add_child(session)
	session.profile={"token":token}
	return session

func wait_for_snapshot(condition:Callable)->bool:
	var until:=Time.get_ticks_msec()+8000
	while not condition.call() and Time.get_ticks_msec()<until:await process_frame
	return condition.call()

func share_greenhouse()->void:
	network_copy=path.trim_suffix(".json")+"-network.json"
	if not check(DirAccess.copy_absolute(path,network_copy)==OK,"Copy the actual grown window-test save for multiplayer"):return
	var port_probe:=TCPServer.new()
	if not check(port_probe.listen(0,"127.0.0.1")==OK,"Choose a local WebSocket port"):return
	var port:=port_probe.get_local_port()
	port_probe.stop()
	var host:=test_session("YearGreenhouseHost","year-round-greenhouse-server")
	var builder:=test_session("YearGreenhouseBuilder",player_id)
	var visitor:=test_session("YearGreenhouseVisitor","year-round-greenhouse-visitor")
	var address:="ws://127.0.0.1:%d"%port
	if check(host.host(port,"全年溫室多人試玩",network_copy,"glass-room","127.0.0.1",true,"websocket")==OK
			and builder.join(address,port,"園丁","glass-room")==OK and visitor.join(address,port,"訪客","glass-room")==OK,
			"Two local clients join the dedicated WebSocket world"):
		if check(await wait_for_snapshot(func():
			var displayed:Dictionary=builder.snapshot.get(Project.VIEW_KEY,{})
			return displayed.get("complete",false) and displayed==visitor.snapshot.get(Project.VIEW_KEY,{})),
			"Both players receive the same finished greenhouse"):
			var owner:Dictionary=host.world.state.players[player_id]
			owner.x=DOOR.x+0.5
			owner.y=DOOR.y+1.5
			builder.perform("door",DOOR)
			check(await wait_for_snapshot(func():
				var open_room:Dictionary=builder.snapshot.get(Project.VIEW_KEY,{})
				return open_room.get("ready",false) and not open_room.get("complete",true) and open_room==visitor.snapshot.get(Project.VIEW_KEY,{})),
				"A real multiplayer door action hides the display for both players")
	for session:Session in [builder,visitor,host]:
		session.shutdown()
		session.get_parent().queue_free()
	await process_frame

func run()->void:
	create_timer(110.0).timeout.connect(func():check(false,"Year greenhouse watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1024,640)
	size_tag="1024x640"
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../outputs/year-round-greenhouse")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native Windows renderer"):finish();return
	path=OS.get_environment("TEMP").path_join("year-greenhouse-native-%d.json"%OS.get_process_id())
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"四季溫室試玩",path)==OK,"Start an isolated save"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	var person:Dictionary=world.state.players[player_id]
	person.bonds={"xinghe":{"points":14,"talk_day":-1,"gift_day":-1}}
	person.greenhouse_glass_crafted=true
	person.inventory.merge({"glass":26,"copper_joint":2,"copper_ingot":8,"wood":100,"stone":35,"bluebell_seed":1,"tomato_seed":1,"pumpkin_seed":1,"cabbage_seed":1},true)
	var site:=World.bond_place(world.state,"xinghe")
	person.region=site[0]
	if not take(World.RESIDENT_GOALS.ACTION,site[1],"xinghe:3::"):finish();return
	person.region=World.REGIONS.HOME
	world.state.board=true
	world.state.picnic=true
	world.state.time=World.WEATHER.DAY_SECONDS*World.WEATHER.DAYS_PER_SEASON*3+650.0
	app.playing=true
	app.menu.hide()
	app.hud.show()
	app.WanganUI.dismiss(app)
	app.sound.preferred_text_scale=3
	app._apply_font_scale_tree()
	refresh()
	await settle()
	await play()
	finish()

func finish()->void:
	if finished:return
	finished=true
	if is_instance_valid(app):
		app.session.shutdown()
		app.queue_free()
		await process_frame
	for save:String in [path,network_copy]:
		for suffix:String in ["",".bak",".writer-lock"]:
			if not save.is_empty() and FileAccess.file_exists(save+suffix):DirAccess.remove_absolute(save+suffix)
	print("YEAR_GREENHOUSE_SCENE checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))
