extends SceneTree
## Native screenshot check for production sprites during real queue transitions.
const World = preload("res://scripts/world.gd")
const Art = preload("res://scripts/industry_art.gd")
const ItemArt = preload("res://scripts/inventory_item_art.gd")
const STATIONS := [
	{"kind":"seed_maker", "cell":Vector2i(38,36), "recipe":"radish_seed", "detail":Rect2(11,14,9,3), "footprint":Vector2i.ONE},
	{"kind":"loom", "cell":Vector2i(41,36), "recipe":"cotton_cloth", "detail":Rect2(20,24,24,6), "footprint":Vector2i(2,2)},
	{"kind":"glass_furnace", "cell":Vector2i(44,36), "recipe":"glass", "detail":Rect2(22,38,22,10), "footprint":Vector2i(2,2)},
	{"kind":"clay_kiln", "cell":Vector2i(35,41), "recipe":"fired_brick", "detail":Rect2(23,42,18,6), "footprint":Vector2i(2,2)},
	{"kind":"dye_table", "cell":Vector2i(38,41), "recipe":"blue_dye", "detail":Rect2(12,5,9,3),
		"other_bowl":Rect2(41,5,9,3), "footprint":Vector2i(2,1)},
	{"kind":"jam_pot", "cell":Vector2i(41,41), "recipe":"strawberry_jam", "detail":Rect2(8,2,9,3), "footprint":Vector2i.ONE},
	{"kind":"dye_table", "cell":Vector2i(44,41), "recipe":"orange_dye", "detail":Rect2(12,30,9,3),
		"other_bowl":Rect2(12,5,9,3), "footprint":Vector2i(1,2)},
	{"kind":"small_smelter", "cell":Vector2i(47,41), "recipe":"copper_ingot", "detail":Rect2(18,42,25,6), "footprint":Vector2i(2,2)},
]
const AUTOMATION := [
	{"kind":"mine_drill", "cell":Vector2i(35,38), "detail":Rect2(-8,-8,48,48)},
	{"kind":"waterworks", "cell":Vector2i(39,38), "detail":Rect2(-8,-16,48,48)},
	{"kind":"mill", "cell":Vector2i(46,38), "detail":Rect2(0,-16,32,48)},
]

var app
var checks := 0
var failures := 0
var directory := ""

func _initialize() -> void:
	run.call_deferred()

func expect(ok:bool,message:String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func render(label:String="") -> Image:
	app.view.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	if not directory.is_empty() and not label.is_empty():
		expect(frame.save_png(directory.path_join(label+".png"))==OK,"Screenshot saved")
	return frame

func shot(label:String="", stations:Array=STATIONS) -> Array[Image]:
	var frame := await render(label)
	var crops:Array[Image] = []
	for station:Dictionary in stations:
		var detail:Rect2 = station.detail
		var zoom:float = app.view.view_zoom()
		var screen:Vector2 = app.view.screen(Vector2(station.cell))
		var box := Rect2i(Rect2((screen+detail.position)*zoom,detail.size*zoom))
		expect(Rect2i(Vector2i.ZERO,frame.get_size()).encloses(box),"Station detail is inside the screenshot")
		crops.append(frame.get_region(box))
	for station:Dictionary in stations:
		if not station.has("other_bowl"):continue
		var bowl:Rect2 = station.other_bowl
		var zoom:float = app.view.view_zoom()
		var screen:Vector2 = app.view.screen(Vector2(station.cell))
		crops.append(frame.get_region(Rect2i(Rect2((screen+bowl.position)*zoom,bowl.size*zoom))))
	return crops

func verify_automation_art() -> void:
	# Exercise the production renderer with representative replicated job records.
	# The drill and waterworks gameplay suites cover authoring those jobs in their own regions.
	app.view.hide_interaction_prompt = true
	var objects:Dictionary = app.view.data.objects.duplicate(true)
	app.view.data.objects = objects
	for station:Dictionary in AUTOMATION:
		objects[World.key(station.cell)] = {"type":station.kind,"items":{}}
	var idle := await shot("automation-idle",AUTOMATION)
	var deadline:float = float(app.view.data.time)+30.0
	for station:Dictionary in AUTOMATION:
		objects[World.key(station.cell)].job = {"kind":"flour","owner":"preview","ready":deadline,"yield":1}
	app.view.elapsed = 0.05
	var running_a := await shot("automation-working",AUTOMATION)
	app.view.elapsed = 0.37
	var running_b := await shot("",AUTOMATION)
	for index:int in AUTOMATION.size():
		expect(running_a[index].get_data()!=running_b[index].get_data(),AUTOMATION[index].kind+" animates while working")
	for mode:String in ["reduced","photograph"]:
		app.view.reduced_motion = mode=="reduced"
		app.view.photograph_mode = mode=="photograph"
		app.view.elapsed = 0.05
		var still_a := await shot("automation-"+mode,AUTOMATION)
		app.view.elapsed = 0.37
		var still_b := await shot("",AUTOMATION)
		for index:int in AUTOMATION.size():
			var kind:String = AUTOMATION[index].kind
			expect(still_a[index].get_data()==still_b[index].get_data(),kind+" is still in "+mode)
			expect(still_a[index].get_data()!=idle[index].get_data(),kind+" working state remains visible in "+mode)
	app.view.reduced_motion = false
	app.view.photograph_mode = false

func run() -> void:
	app = preload("res://main.tscn").instantiate()
	app.village_art_preview = true
	root.add_child(app)
	root.size = Vector2i(1024,640) if app.arg_value("qa-small","")=="true" else Vector2i(1280,800)
	directory = app.arg_value("qa-dir","")
	if not directory.is_empty():DirAccess.make_dir_recursive_absolute(directory)
	var path := "user://motion-%s.json"%Time.get_ticks_usec()
	if app.session.host(0,"工坊動畫測試",path)!=OK:
		push_error("Could not start isolated island")
		quit(1)
		return
	await create_timer(0.25).timeout
	app.WanganUI.dismiss(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	var world:World = app.session.world
	world.state.time = 8.0*60.0
	var token:String = app.session.peers[1]
	var person:Dictionary = world.state.players[token]
	for station:Dictionary in STATIONS:
		var footprint:Vector2i = station.footprint
		for part:int in footprint.x*footprint.y:
			var tile:String = World.key(station.cell + Vector2i(part%footprint.x,part/footprint.x))
			var object := {"type":station.kind,"owner":token,"items":{}}
			if footprint!=Vector2i.ONE:object[World.INDUSTRY.square_part_field(station.kind)] = part
			if footprint==Vector2i(1,2):object[World.INDUSTRY.vertical_field(station.kind)] = true
			world.state.objects[tile] = object
			world.state.removed[tile] = true
		var ingredients:Dictionary = World.processing_recipes(station.kind)[station.recipe].ingredients
		for item:String in ingredients:person.inventory[item] = int(person.inventory.get(item,0))+int(ingredients[item])
	person.x = 41.5
	person.y = 39.5
	app.session._send_snapshot(1)
	await create_timer(0.25).timeout
	app.view.set_process(false)
	app.view.hide_interaction_prompt = true
	var idle := await shot("idle")
	for station:Dictionary in STATIONS:
		person.x = station.cell.x + 0.5
		person.y = station.cell.y + 2.5
		app.session.rates[1] = []
		app.session.perform("queue_processing",station.cell,station.recipe)
		expect(Art.processing_active(world.state.objects[World.key(station.cell)],float(world.state.time)),
			"Official queue starts "+str(station.kind))
	person.x = 41.5
	person.y = 39.5
	app.session._send_snapshot(1)
	# Capture the equipment after the transient queue notice, independent of HUD layout.
	app.toast_time = 0.0
	app.toast.hide()
	var fixed_state:Dictionary = world.state.duplicate(true)
	var camera:Vector2 = app.view.camera
	app.view.elapsed = 0.05
	var working_a := await shot("working-a")
	app.view.elapsed = 0.37
	var working_b := await shot("working-b")
	for index:int in STATIONS.size():
		var kind:String = STATIONS[index].kind
		expect(working_a[index].get_data()!=working_b[index].get_data(),kind+" moves with fixed world time")
		expect(idle[index].get_data()!=working_a[index].get_data(),kind+" working art differs from idle")
	for index in range(STATIONS.size(),idle.size()):
		expect(idle[index].get_data()==working_a[index].get_data() and idle[index].get_data()==working_b[index].get_data(),
			"The other dye bowl remains inactive")
	for mode:String in ["reduced","photograph"]:
		app.view.reduced_motion = mode=="reduced"
		app.view.photograph_mode = mode=="photograph"
		app.view.elapsed = 0.05
		var steady_a := await shot(mode)
		app.view.elapsed = 0.37
		var steady_b := await shot()
		for index:int in STATIONS.size():
			expect(steady_a[index].get_data()==steady_b[index].get_data(),"Calm mode has no moving highlights")
			expect(steady_a[index].get_data()!=idle[index].get_data(),"Calm mode still marks working stations")
	expect(world.state==fixed_state and app.view.camera==camera,"Rendering leaves jobs and camera untouched")
	app.view.reduced_motion = false
	app.view.photograph_mode = false
	var last_finish := 0.0
	for station:Dictionary in STATIONS:
		var object:Dictionary = world.state.objects[World.key(station.cell)]
		last_finish = maxf(last_finish,float(object.get("processing",{}).get("active",{}).get("finish",0.0)))
	expect(world.step(last_finish-float(world.state.time)+1.0,true),"Advance all batches")
	app.session._send_snapshot(1)
	var finished := await shot("finished")
	app.view.elapsed += 0.32
	var finished_later := await shot()
	app.view.hide_interaction_prompt = false
	for index:int in STATIONS.size():
		var station:Dictionary = STATIONS[index]
		var object:Dictionary = world.state.objects[World.key(station.cell)]
		expect(not Art.processing_active(object,float(world.state.time)) and not object.processing.ready.is_empty(),
			"Completed job no longer shows as working")
		expect(finished[index].get_data()==finished_later[index].get_data(),"Completed station returns to still artwork")
		person.x = station.cell.x + 0.5
		person.y = station.cell.y + float(station.footprint.y) + 0.5
		app.session._send_snapshot(1)
		app.toast_time = 0.0
		app.toast.hide()
		var jam:bool = station.kind=="jam_pot"
		await render("jam-ready" if jam else "")
		var focus:String = app.view.focused_label
		expect(app.view.data.objects.has(focus) and World.station_anchor(app.view.data.objects,World.cell(focus))==station.cell,
			"Proximity focuses "+str(station.kind))
		var region := Rect2(Vector2.ZERO,root.get_visible_rect().size / float(app.view.view_zoom()))
		var found:Dictionary = {}
		for label:Dictionary in app.view.world_label_placements(region):
			if label.id==focus and label.active:found=label
		var recipe:Dictionary = World.processing_recipes(station.kind)[station.recipe]
		expect(found.get("icon") is Texture2D and found.get("icon")==ItemArt.icon(station.recipe) and
			str(found.get("title","")).contains("可領取 ×%d"%int(recipe.yield)) and found.get("show_badge",false),
			"Ready prompt shows oldest batch, product quantity and interaction key")
		expect(found.has("rect") and region.encloses(found.rect),"Ready prompt fits inside the viewport")
		var previous := int(person.inventory.get(station.recipe,0))
		app.session.rates[1] = []
		if jam:
			app._interact()
			await process_frame
			var claim:Button = app.modal.find_child("ProcessingClaim",true,false) as Button if is_instance_valid(app.modal) else null
			expect(claim!=null and not claim.disabled,"Interact opens the jam pot and enables its claim")
			if claim!=null and not claim.disabled:claim.pressed.emit()
			await process_frame
			app._close_modal()
		else:
			app.session.perform("claim_processing",station.cell)
		expect(int(person.inventory.get(station.recipe,0))==previous+int(recipe.yield),
			station.kind+" keeps its original yield")
		app.session._send_snapshot(1)
		await render()
		var cleared := false
		for label:Dictionary in app.view.world_labels:
			if label.id==focus:
				cleared=not label.has("icon") and not str(label.title).contains("可領取")
		expect(cleared,"Claim clears the ready prompt")
	person.x = 41.5
	person.y = 39.5
	app.session._send_snapshot(1)
	await verify_automation_art()
	app.session.shutdown()
	print("SMALL_PROCESSING_MOTION checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))
