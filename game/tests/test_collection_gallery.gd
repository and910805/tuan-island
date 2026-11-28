extends SceneTree

const World=preload("res://scripts/world.gd")
const Session=preload("res://scripts/session.gd")
const TOKEN:="gallery-owner"
const BOARD:=Vector2i(40,29)
var checks:=0
var failures:=0

func expect(ok:bool,description:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(description)

func _initialize()->void:
	run.call_deferred()

func run()->void:
	var world:=World.new()
	world.add_player(TOKEN,"田園島民")
	var person:Dictionary=world.state.players[TOKEN]
	person.inventory.merge({"radish":1,"quality_radish":2,"gold_sample":1},true)
	expect(not world.act(TOKEN,"too-far","collection_donate",BOARD,"radish").ok,"Donations require the public board")
	person.x=BOARD.x+0.5
	person.y=BOARD.y+0.5
	expect(not world.act(TOKEN,"not-donated","collection_display",BOARD,"radish").ok,"Cannot display an unregistered item")
	expect(not world.act(TOKEN,"wrong-grade","collection_donate",BOARD,"quality_radish").ok,"Premium crops are not consumed")
	expect(world.act(TOKEN,"donate","collection_donate",BOARD,"radish").ok and int(person.inventory.radish)==0
		and int(person.inventory.quality_radish)==2,"Donate precisely one ordinary item")
	expect(not world.act(TOKEN,"second","collection_donate",BOARD,"radish").ok,"A collection entry is only donated once")
	expect(world.act(TOKEN,"story","collection_donate",BOARD,"gold_sample").ok and int(person.inventory.gold_sample)==1,
		"Recording a story object keeps the original")
	for item in ["radish","gold_sample"]:
		expect(world.act(TOKEN,"display-"+item,"collection_display",BOARD,item).ok,"Show a recorded item")
	expect(not world.act(TOKEN,"duplicate-display","collection_display",BOARD,"radish").ok,"No duplicate public display")
	var path:="user://collection-gallery-%d.json"%Time.get_ticks_usec()
	world.save_path=path
	expect(world.save() and world.load_world(path),"Reload the collection gallery")
	person=world.state.players[TOKEN]
	expect(person.collection_display==["radish","gold_sample"] and int(person.inventory.gold_sample)==1,"Records and keepsake survive reloading")
	var server:=Session.new()
	server.world=world
	var public_view:=server.public_state()
	var exhibited:Array=public_view.collection_exhibits.values()
	expect(exhibited==[{"name":"田園島民","items":["radish","gold_sample"]}],"Public exhibition survives even when the collector is offline")
	server.free()
	if DisplayServer.get_name()!="headless":await verify_scene(world,public_view.collection_exhibits)
	expect(world.act(TOKEN,"remove","collection_unshow",BOARD,"radish").ok and person.collection_display==["gold_sample"]
		and person.collection_donations.radish,"Removing a display preserves the donation")
	var chest:=BOARD+Vector2i.DOWN
	world.state.objects[World.key(chest)]={"type":"chest","owner":TOKEN,"items":{"carrot":1}}
	expect(world.act(TOKEN,"loan","withdraw",chest,"carrot").ok and person.collection_acquired.carrot,
		"An item received through storage counts as acquired")
	expect(world.act(TOKEN,"give-back","deposit",chest,"carrot").ok and int(person.inventory.carrot)==0
		and person.collection_acquired.carrot,"Returning it keeps the acquisition record")
	for item in ["radish","lettuce","wheat","carp","minnow"]:
		if not person.collection_donations.has(item):
			person.inventory[item]=1
			expect(world.act(TOKEN,"donate-"+item,"collection_donate",BOARD,item).ok,"Donate the next gallery item")
		expect(world.act(TOKEN,"fill-"+item,"collection_display",BOARD,item).ok,"Fill the shelf to its limit")
	person.inventory.soup=1
	expect(world.act(TOKEN,"donate-soup","collection_donate",BOARD,"soup").ok,"Additional donations are still accepted")
	expect(not world.act(TOKEN,"overflow","collection_display",BOARD,"soup").ok
		and person.collection_display.size()==World.Collections.DISPLAY_CAP,"The gallery cannot overflow its six public places")
	for suffix in ["",".bak",".tmp"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	verify_festival_souvenirs()
	print("COLLECTION_GALLERY_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0))

## Isolated worlds, so the six-place limit scenario above is untouched.
func verify_festival_souvenirs()->void:
	var chart:="wangan_star_chart"
	var model:="lanyang_sluice_model"
	expect(World.Collections.FESTIVAL_STORIES.has(chart) and World.Collections.FESTIVAL_STORIES.has(model),"Festival souvenirs are catalogued")
	var art = preload("res://scripts/inventory_item_art.gd")
	for item: String in World.Collections.FESTIVAL_STORIES:
		expect(World.NAMES.get(item)==World.Collections.FESTIVAL_STORIES[item].name and art.icon(item)!=null,"The catalogue uses the real souvenir name and art "+item)
		expect(World.BUILD.has(item)==(item!=World.WANGAN_DRIFT_POST.REWARD),"Festival furniture can be placed and the port stamp is an album collectible: "+item)
	var world:=World.new()
	world.add_player("old-owner","舊檔島民")
	world.add_player("visitor","訪客")
	var owner:Dictionary=world.state.players["old-owner"]
	var visitor:Dictionary=world.state.players["visitor"]
	# Old-style save: a valid owned chart is placed, with no acquisition flag or event state.
	var chart_cell:=BOARD+Vector2i(2,0)
	world.state.objects[World.key(chart_cell)]={"type":chart,"owner":"old-owner","items":{}}
	owner.erase("collection_acquired")
	for person:Dictionary in [owner,visitor]:
		person.x=BOARD.x+0.5
		person.y=BOARD.y+0.5
	var path:="user://collection-festival-%d.json"%Time.get_ticks_usec()
	world.save_path=path
	expect(world.save() and world.load_world(path),"Reload the old-style festival save")
	owner=world.state.players["old-owner"]
	visitor=world.state.players["visitor"]
	expect(owner.get("collection_acquired",{}).get(chart,false),"Placed owned chart is backfilled on load")
	expect(not visitor.get("collection_acquired",{}).has(chart),"Being on the island does not grant the chart")
	expect(not world.act("visitor","visitor-chart","collection_donate",BOARD,chart).ok,"Another player cannot register the placed chart")
	expect(world.act("old-owner","owner-chart","collection_donate",BOARD,chart).ok,"Owner registers the placed chart")
	expect(world.act("old-owner","owner-show","collection_display",BOARD,chart).ok and owner.collection_display==[chart],"Owner exhibits the chart")
	expect(world.state.objects.has(World.key(chart_cell)) and world.state.objects[World.key(chart_cell)].type==chart,"Original placed chart stays")
	expect(int(owner.inventory.get(chart,0))==0,"Registering does not add an inventory copy")
	# Holding the model is enough, and registering keeps it in the bag.
	visitor.inventory[model]=1
	expect(world.act("visitor","model","collection_donate",BOARD,model).ok and int(visitor.inventory[model])==1
		and visitor.collection_donations.has(model),"Registering a held sluice model keeps it in inventory")
	expect(not world.act("visitor","model-again","collection_donate",BOARD,model).ok and int(visitor.inventory[model])==1,"Model registers only once")
	for suffix in ["",".bak",".tmp"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)

func verify_scene(world:World,exhibits:Dictionary)->void:
	var chart := "wangan_star_chart"
	world.state.objects[World.key(BOARD+Vector2i(2,0))]={"type":chart,"owner":TOKEN,"items":{}}
	World.Collections.restore_festival_acquisitions(world.state)
	var app=preload("res://main.tscn").instantiate()
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	var small := "--festival-small" in OS.get_cmdline_user_args()
	root.size=Vector2i(1024,640) if small else Vector2i(1280,800)
	root.add_child(app)
	app.set_process(false)
	app.sound.preferred_text_scale=3 if small else 1
	app._apply_font_scale_tree()
	app.session.set_physics_process(false)
	app.session.world=world
	app.session.peers[1]=TOKEN
	app.session.sequences[1]=0
	app.session.rates[1]=[]
	app.session.own_id=TOKEN
	app.session.snapshot=world.region_snapshot("home")
	app.session.snapshot.collection_exhibits=exhibits
	app.playing=true
	app.menu.hide()
	app.hud.show()
	app._state_changed(app.session.snapshot,TOKEN)
	app._collection_gallery()
	await create_timer(0.27).timeout
	var labels:Array=app.modal.find_children("*","Label",true,false)
	expect(labels.any(func(node):return node.text=="渡口收藏展示" and node.is_visible_in_tree()),"The almanac shows the public display")
	for arg:String in OS.get_cmdline_user_args():
		if not arg.begins_with("--gallery-preview="):continue
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png(arg.trim_prefix("--gallery-preview="))==OK,"Capture the gallery")
	var crops:Button=app.modal.find_child("CollectionTab1",true,false)
	crops.pressed.emit()
	expect(labels.any(func(node):return node.text=="✓見過  ✓取得\n✓捐贈  ✓展示" and node.is_visible_in_tree()),"The card displays all four stamps")
	var story:Button=app.modal.find_child("CollectionTab5",true,false)
	await click_button(story)
	expect(story.button_pressed,"The story tab is visibly selected")
	expect(labels.any(func(node):return node.text=="有點歪的第一塊板" and node.is_visible_in_tree()),
		"The story tab displays the resident keepsake catalogue")
	labels=app.modal.find_children("*","Label",true,false)
	for title:String in ["望安手繪星圖","木製水閘模型"]:
		expect(labels.any(func(node):return node.text==title and node.is_visible_in_tree()),"The story tab shows "+title)
	var register := app.modal.find_child("CollectionRegister_"+chart,true,false) as Button
	expect(register != null and register.is_visible_in_tree() and register.text=="登錄故事物件","The placed chart can be registered from the story tab")
	var scroll := app.modal.find_child("ModalScroll",true,false) as Control
	expect(scroll != null and register != null and scroll.get_global_rect().encloses(register.get_global_rect()),"The first keepsake can be registered without scrolling")
	expect(app.modal.find_child("CollectionRegister_lanyang_sluice_model",true,false)==null,"The unearned model cannot yet be registered")
	for arg:String in OS.get_cmdline_user_args():
		if not arg.begins_with("--festival-preview="):continue
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png(arg.trim_prefix("--festival-preview="))==OK,"Capture the festival souvenirs")
	if register != null:
		await click_button(register)
		expect(world.state.players[TOKEN].collection_donations.get(chart,false),"Clicking the story card registers the placed chart")
		expect(world.state.objects[World.key(BOARD+Vector2i(2,0))].type==chart,"The UI action leaves the placed chart intact")
	await verify_exhibit_detail(app,world)
	app.queue_free()
	await process_frame

func click_button(target: Button) -> void:
	var at := target.get_global_rect().get_center()
	for pressed in [true,false]:
		var click := InputEventMouseButton.new()
		click.position=at
		click.global_position=at
		click.button_index=MOUSE_BUTTON_LEFT
		click.pressed=pressed
		root.push_input(click)
	await process_frame
	await process_frame

func verify_exhibit_detail(app,world:World) -> void:
	var model := "lanyang_sluice_model"
	var exhibitor := "gallery-model-owner"
	world.add_player(exhibitor,"圳邊旅人")
	world.state.players[exhibitor].collection_donations={model:true}
	world.state.players[exhibitor].collection_display=[model]
	app.session._send_snapshot(1)
	app._collection_gallery()
	await process_frame
	await process_frame
	var exhibit := app.modal.find_child("CollectionExhibit_"+model,true,false) as Button
	expect(exhibit != null and exhibit.is_visible_in_tree(),"A published model has an exhibit card")
	if exhibit == null:return
	var scroll := app.modal.find_child("ModalScroll",true,false) as ScrollContainer
	if scroll != null:scroll.ensure_control_visible(exhibit)
	await create_timer(0.16).timeout
	await click_button(exhibit)
	var status := app.modal.find_child("CollectionExhibitSeen",true,false) as Label
	expect(status != null and status.text.contains("已記下"),"Inspecting the real display updates the detail's seen status")
	for arg: String in OS.get_cmdline_user_args():
		if not arg.begins_with("--exhibit-preview="):continue
		await create_timer(0.16).timeout
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png(arg.trim_prefix("--exhibit-preview="))==OK,"Capture the exhibit detail")
	var back := app.modal.find_child("CollectionExhibitBack",true,false) as Button
	var detail_scroll := app.modal.find_child("ModalScroll",true,false) as Control
	expect(back != null and detail_scroll != null and detail_scroll.get_global_rect().encloses(back.get_global_rect()),"Return button is fully visible in the exhibit detail")
	if back != null:await click_button(back)
	var story := app.modal.find_child("CollectionTab5",true,false) as Button
	if story != null:await click_button(story)
	var section := app.modal.find_child("FestivalKeepsakeCollection",true,false) as GridContainer
	var model_card := section.get_child(1) if section != null else null
	var seen := false
	if model_card != null:
		for label: Label in model_card.find_children("*","Label",true,false):
			seen = seen or label.text.begins_with("✓見過  ○取得")
	expect(seen and app.modal.find_child("CollectionRegister_"+model,true,false)==null,"The story card separates viewed and acquired status")
