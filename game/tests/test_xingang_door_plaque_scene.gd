extends "res://tests/test_xingang_tile_day_scene.gd"
## Native construction folio and front-door interaction with an isolated home save.

const Design := World.XINGANG_PLAQUE
const Plaque := World.XINGANG_TILE_DAY.REWARD
const Mounted := World.WALL_FIXTURES.DOOR_PLAQUE
const Pattern := "12"

func garden_site() -> Vector2i:
	for y in range(26,35):
		for x in range(27,38):
			var cell:=Vector2i(x,y)
			var clear:=true
			for offset:Vector2i in [Vector2i.ZERO,Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT,Vector2i(-1,-1),Vector2i(1,-1)]:
				var spot:=cell+offset
				if world.protected(spot) or world.resource(spot)!="" or world.state.objects.has(World.key(spot)) or world.state.edges.has(World.WALL_FIXTURES.north_edge_id(spot)) or not world.can_stand(Vector2(spot)+HALF):
					clear=false
					break
			if clear and not route_to(cell+Vector2i.DOWN).is_empty():return cell
	return Vector2i(-1,-1)

func test_door(edge:bool) -> bool:
	var anchor:=garden_site()
	if not check(anchor.x>=0,"An empty home doorway site is reachable") or not await walk_to(anchor+Vector2i.DOWN):return false
	var door:=anchor if edge else anchor+Vector2i.UP
	var id:String=World.WALL_FIXTURES.north_edge_id(anchor) if edge else World.key(door)
	var layer:Dictionary=world.state.edges if edge else world.state.objects
	var door_action:="build_edge" if edge else "build"
	var door_options:="edge_door|0" if edge else "door"
	var result:Dictionary=world.act(player_id,"test-native-door-"+size_tag,door_action,door,door_options)
	if not check(result.ok and layer.has(id),"Build a real front door: "+str(result.get("message",""))):return false
	for offset:Vector2i in [Vector2i.LEFT,Vector2i.RIGHT]:
		var wall_options:="edge_wall|0" if edge else "wall"
		result=world.act(player_id,"test-native-wall-%s-%d"%[size_tag,offset.x],door_action,door+offset,wall_options)
		if not check(result.ok,"Frame the front door with matching walls: "+str(result.get("message",""))):return false
	refresh()
	await settle()
	if not await walk_to(anchor):return false
	app._select_tool("hoe")
	if not await walk_to(anchor+Vector2i.DOWN+Vector2i.RIGHT):return false
	await capture("00-before")
	await key(KEY_B)
	await settle()
	var slot_id:="BuildSlot_"+Mounted+"_2"
	if button(slot_id)==null:slot_id="BuildSlot_"+Mounted+"_3"
	if not await dd_tap("BuildTab"+slot_id.right(1)) or not await dd_tap(slot_id):return false
	await capture("01-folio")
	if not await dd_tap("BuildPlace") or not check(app.building==Mounted,"The build folio equips the mounted plaque"):return false
	await walk_to(anchor+Vector2i.DOWN)
	app._use_selected_at(anchor)
	refresh()
	await settle()
	var mounted:Dictionary=world.state.objects.get(World.key(anchor),{})
	if not check(mounted.get("type")==Mounted and mounted.get(Design.FIELD)==Pattern,"Mounted plaque uses the original glaze and pattern"):return false
	if not check(int(world.state.players[player_id].inventory.get(Plaque,0))==0,"The placed plaque spends the single original item"):return false
	var restored:=World.new()
	if not check(world.save() and restored.load_world(path) and restored.state.objects.get(World.key(anchor),{}).get(Design.FIELD)==Pattern,"Mounted pattern and support survive reloading"):return false
	app._select_tool("hoe")
	if not await walk_to(anchor+Vector2i.DOWN+Vector2i.RIGHT):return false
	await capture("02-closed")
	if not await walk_to(anchor):return false
	await key(KEY_E)
	refresh()
	await settle()
	if not check((world.state.edges if edge else world.state.objects)[id].get("open",false),"Interact with the decorated door to open it"):return false
	if not await walk_to(anchor+Vector2i.UP):return false
	await capture("03-open")
	if not await walk_to(anchor):return false
	await key(KEY_E)
	refresh()
	await settle()
	if not check(not (world.state.edges if edge else world.state.objects)[id].get("open",false),"Interact with the decorated door to close it"):return false
	var remove_action:="remove_edge" if edge else "remove"
	if not check(not world.act(player_id,"test-native-supported-"+size_tag,remove_action,door,"0" if edge else "").ok,"The door stays in place until its plaque is taken down"):return false
	if not await walk_to(anchor+Vector2i.DOWN):return false
	app._select_tool("remove")
	app._use_selected_at(anchor)
	refresh()
	await settle()
	return check(not world.state.objects.has(World.key(anchor)) and int(world.state.players[player_id].inventory.get(Plaque,0))==1,"Remove tool packs the original item back")

func run() -> void:
	create_timer(110.0).timeout.connect(func():check(false,"Windows test watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	output=ProjectSettings.globalize_path("res://../work/verification-current/xingang-door-plaque/gallery")
	DirAccess.make_dir_recursive_absolute(output)
	path=OS.get_environment("TEMP").path_join("xingang-door-native-%d.json"%OS.get_process_id())
	settings_file=path.get_basename()+".cfg"
	app=preload("res://main.tscn").instantiate()
	app.settings_path=settings_file
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(DisplayServer.get_name()!="headless","Native Windows renderer"):finish();return
	if not check(app.session.host(0,"屋門陶牌測試",path)==OK,"Isolated island"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	var player:Dictionary=world.state.players[player_id]
	player.inventory[Plaque]=1
	player.inventory.wood=200
	player.inventory.fiber=20
	player[Design.FIELD]=Pattern
	app.playing=true
	app.menu.hide()
	app.hud.show()
	app.WanganUI.dismiss(app)
	if not check(World.BUILD.get(Mounted,{}).get(Plaque,0)==1,"Build catalog has a door mount that uses the original item"):finish();return
	for edge:bool in [true,false]:
		root.size=Vector2i(1024,640) if edge else Vector2i(1280,800)
		size_tag="%dx%d"%[root.size.x,root.size.y]
		dd_mode=size_tag
		app.sound.preferred_text_scale=3 if edge else 1
		app._apply_font_scale_tree()
		await clock(1,2,600.0)
		if not await test_door(edge):finish();return
	finish()

func finish() -> void:
	if not finished:print("XINGANG_DOOR_PLAQUE_SCENE checks=%d failures=%d"%[checks,failures])
	super.finish()
