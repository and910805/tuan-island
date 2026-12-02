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
	var scroll := app.modal.find_child("ModalScroll",true,false) as ScrollContainer
	expect(app.modal.find_child("CollectionRegister_lanyang_sluice_model",true,false)==null,"The unearned model cannot yet be registered")
	for arg:String in OS.get_cmdline_user_args():
		if not arg.begins_with("--festival-preview="):continue
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png(arg.trim_prefix("--festival-preview="))==OK,"Capture the festival souvenirs")
	if register != null:
		if scroll!=null:scroll.ensure_control_visible(register)
		await process_frame
		expect(scroll != null and scroll.get_global_rect().encloses(register.get_global_rect()),"Scrolling reaches the exact keepsake registration button")
		await click_button(register)
		expect(world.state.players[TOKEN].collection_donations.get(chart,false),"Clicking the story card registers the placed chart")
		expect(world.state.objects[World.key(BOARD+Vector2i(2,0))].type==chart,"The UI action leaves the placed chart intact")
	await verify_exhibit_detail(app,world)
	await verify_fish_almanac(app,world)
	app.queue_free()
	await process_frame

func verify_fish_almanac(app,original_world:World)->void:
	root.size=Vector2i(1024,640)
	app.sound.preferred_text_scale=3
	app._apply_font_scale_tree()
	var world:=World.new()
	world.state=original_world.state.duplicate(true)
	world.add_player(TOKEN,"田園島民")
	app.session.world=world
	var fisherman:Dictionary=world.state.players[TOKEN]
	fisherman.x=World.SPAWN.x
	fisherman.y=World.SPAWN.y
	expect(world.can_stand(World.SPAWN),"The fishing guide starts from a walkable spawn point")
	fisherman.collection.fish.carp=true
	fisherman.inventory.snow_trout=1
	fisherman.jiaoxi_trout_misses=7
	app.session._send_snapshot(1)
	app._collection_gallery()
	await process_frame
	var fish_tab:=app.modal.find_child("CollectionTab2",true,false) as Button
	await click_button(fish_tab)
	var grid:=app.modal.find_child("FishCollectionGrid",true,false) as GridContainer
	var progress:=app.modal.find_child("FishCollectionProgress",true,false) as Label
	expect(grid!=null and grid.get_child_count()==12 and progress.text=="已釣到 1／12 種","Fish tab counts only personal catches")
	if grid==null:return
	for card:Control in grid.get_children():
		var place:=card.find_child("FishPlace",true,false) as Label
		var timing:=card.find_child("FishTiming",true,false) as Label
		expect(place!=null and not place.text.is_empty() and timing!=null and not timing.text.is_empty(),
			"Each fish card names a water and its conditions: "+str(card.name))
	var trout:=grid.get_node("FishCard_snow_trout") as Control
	var guarantee:=trout.find_child("FishGuarantee",true,false) as Label
	expect(guarantee!=null and guarantee.text.ends_with("7／20"),"The trout clue shows this player's own guarantee counter")
	var missing:=app.modal.find_child("FishFilterMissing",true,false) as Button
	var scroll:=app.modal.find_child("ModalScroll",true,false) as ScrollContainer
	expect(scroll.get_global_rect().encloses(missing.get_global_rect()),"Fish filters are visible at 1024x640 and 125% text")
	await click_button(missing)
	var carp:=grid.get_node("FishCard_carp") as Control
	expect(missing.button_pressed and not carp.visible and trout.visible,"Missing filter hides caught fish while keeping fish acquired from elsewhere")
	for arg:String in OS.get_cmdline_user_args():
		if not arg.begins_with("--fish-preview="):continue
		await create_timer(0.25).timeout
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png(arg.trim_prefix("--fish-preview="))==OK,"Capture the filtered fish almanac")
	await verify_fish_route(app,world)
	grid=app.modal.find_child("FishCollectionGrid",true,false) as GridContainer
	carp=grid.get_node("FishCard_carp") as Control
	progress=app.modal.find_child("FishCollectionProgress",true,false) as Label
	var all:=app.modal.find_child("FishFilterAll",true,false) as Button
	scroll=app.modal.find_child("ModalScroll",true,false) as ScrollContainer
	scroll.ensure_control_visible(all)
	await process_frame
	await click_button(all)
	expect(carp.visible and all.button_pressed and progress.text=="已釣到 2／12 種","The full guide includes the catch from the mapped shore")
	world.state.picnic=true
	app.session._send_snapshot(1)
	app.LifeAlmanac.collection_menu(app,2)
	await process_frame
	var ticket:=app.modal.find_child("FishTicket_snow_trout",true,false) as Button
	expect(ticket!=null,"The unlocked Jiaoxi itinerary is available from the trout card")
	if ticket!=null:
		var ticket_scroll:=app.modal.find_child("ModalScroll",true,false) as ScrollContainer
		ticket_scroll.ensure_control_visible(ticket)
		await process_frame
		await click_button(ticket)
		expect(app.modal.has_meta("travel_body") and app.modal.get_meta("travel_selected","")=="toucheng",
			"First Jiaoxi visit shows the correct boat ticket toward the Toucheng transfer")
		await verify_angler_transfer(app,world)
	app._close_modal()
	app.session.world=original_world
	app.session._send_snapshot(1)

func verify_fish_route(app,world:World)->void:
	var scroll:=app.modal.find_child("ModalScroll",true,false) as ScrollContainer
	var map:=app.modal.find_child("FishMap_sardine",true,false) as Button
	expect(map!=null,"The home sardine card opens its fishing map")
	if map==null:return
	scroll.ensure_control_visible(map)
	await process_frame
	await click_button(map)
	var water:=World.WANGAN_COAST.FISHING_WATER.position
	expect(is_instance_valid(app.map_view) and app.map_view.walking_site.get("cell")==water,"Pinned tile is the south coast fishing water")
	if not is_instance_valid(app.map_view):return
	var route:Array[Vector2i]=app.map_view.walking_site_route_cells.duplicate()
	expect(route.size()>1,"The map plots a route to the shore")
	for arg:String in OS.get_cmdline_user_args():
		if not arg.begins_with("--fish-route-preview="):continue
		await create_timer(0.25).timeout
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png(arg.trim_prefix("--fish-route-preview="))==OK,"Capture the fishing map")
	await walk_fish_map(app,world,route)
	# The normal server fishing rules validate the route endpoint and actual cast tile.
	world.state.time=720.0
	catch_on_route(world,water,"sardine")
	app.session._send_snapshot(1)
	app._cancel_navigation()
	await process_frame
	expect(app.modal.get_meta("collection_tab")==2 and app.modal.get_meta("fish_missing_only"),"Returning preserves the fish tab and filter")

func walk_fish_map(app,world:World,route:Array[Vector2i])->void:
	var fisher:Dictionary=world.state.players[TOKEN]
	for tile:Vector2i in route:
		var target:=Vector2(tile)+Vector2(0.5,0.5)
		for tick in range(7):
			var delta:=target-Vector2(fisher.x,fisher.y)
			world.move_player(TOKEN,delta.normalized(),minf(delta.length(),0.25)/World.MOVE_TILES_PER_SECOND)
		var reached:=target.distance_to(Vector2(fisher.x,fisher.y))<0.01
		expect(reached,"Walked the fishing route to "+str(tile))
		if not reached:break
	app.session._send_snapshot(1)
	await process_frame
	var status:=app.modal.find_child("WalkDestinationStatus",true,false) as Label
	expect(status!=null and status.text.begins_with("已到"),"The map recognizes arrival beside usable water")

func catch_on_route(world:World,water:Vector2i,fish:String)->void:
	var cast:=world.act(TOKEN,"fish-guide-cast-"+fish,"fish_start",water)
	expect(cast.ok,"The marked water accepts a cast from the walked endpoint")
	if cast.ok:
		world.step(3.1,true)
		var catch_result:=world.act(TOKEN,"fish-guide-catch-"+fish,"fish_catch",water)
		expect(catch_result.ok and catch_result.get("fish_species")==fish,"The representative water actually yields "+fish)

func click_named(app,button_name:String)->bool:
	var button:=app.modal.find_child(button_name,true,false) as Button
	expect(button!=null and not button.disabled,"Can use "+button_name)
	if button==null or button.disabled:return false
	await click_button(button)
	return true

func verify_angler_transfer(app,world:World)->void:
	for stop:String in ["toucheng","jiaoxi"]:
		expect(app.modal.get_meta("travel_selected","")==stop,"Fishing trip selects the leg to "+stop)
		var connection:=app.modal.find_child("TravelFishConnection",true,false) as Label
		expect(connection!=null and connection.text.contains("雪點鱒魚"),"The current ticket identifies the tracked fish")
		if not await click_named(app,"TravelLocalMap"):return
		await walk_fish_map(app,world,app.map_view.walking_site_route_cells.duplicate())
		if not await click_named(app,"LocalMapTravel"):return
		app.session.rates[1].clear()
		if not await click_named(app,"TravelDepart"):return
		expect(world.player_region(TOKEN)==stop,"Boards a real service to "+stop)
		app.TravelUI.dismiss_arrival(app)
		app._map_menu()
		await process_frame
		if stop=="toucheng":
			expect(app.map_view.walking_site.get("cell")==World.TRANSIT.points(stop).rail.cell,
				"The transfer map selects the Toucheng platform")
			if not await click_named(app,"LocalMapTravel"):return
	var water:=Vector2i(32,25)
	expect(app.map_view.walking_site.get("cell")==water,"Arriving in Jiaoxi switches from transit to the actual cold-pool fishing tile")
	for arg:String in OS.get_cmdline_user_args():
		if not arg.begins_with("--cold-pool-preview="):continue
		await create_timer(0.25).timeout
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png(arg.trim_prefix("--cold-pool-preview="))==OK,"Capture the cold-pool route after transfer")
	await walk_fish_map(app,world,app.map_view.walking_site_route_cells.duplicate())
	var status:=app.modal.find_child("WalkDestinationStatus",true,false) as Label
	expect(status.text.contains("目前條件不適合釣雪點鱒魚"),"The cold pool explains that the spring visit cannot yield the target trout")
	app._close_modal()
	await reel_tracked_fish(app,world,water,"minnow")
	expect(app.has_meta(app.TravelUI.FISH_TRIP),"Catching a different fish keeps the trout trip active")
	app._map_menu()
	await process_frame
	world.state.time=3*World.WEATHER.DAYS_PER_SEASON*World.WEATHER.DAY_SECONDS+720.0
	app.session._send_snapshot(1)
	status=app.modal.find_child("WalkDestinationStatus",true,false) as Label
	expect(status.text.contains("目前可遇到雪點鱒魚"),"An open map updates when winter makes trout available")
	for arg:String in OS.get_cmdline_user_args():
		if not arg.begins_with("--cold-pool-ready-preview="):continue
		await create_timer(0.25).timeout
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png(arg.trim_prefix("--cold-pool-ready-preview="))==OK,"Capture the winter fishing hint")
	world.state.players[TOKEN].jiaoxi_trout_misses=19
	app._close_modal()
	await reel_tracked_fish(app,world,water,"snow_trout")
	expect(not app.has_meta(app.TravelUI.FISH_TRIP),"The actual trout catch completes the tracking")
	app._map_menu()
	await process_frame
	expect(app.map_view.walking_site.is_empty() and app.modal.find_child("StopFishTrip",true,false)==null,"The map no longer tracks the completed trip")

func reel_tracked_fish(app,world:World,water:Vector2i,fish:String)->void:
	var fisher:Dictionary=world.state.players[TOKEN]
	var stock:=int(fisher.inventory.get(fish,0))
	app.session.rates[1].clear()
	app.session.perform("fish_start",water)
	await process_frame
	expect(fisher.has("fishing"),"The session accepted the cast")
	world.step(3.1,true)
	app.session.rates[1].clear()
	app.session.perform("fish_catch",water)
	await process_frame
	expect(int(fisher.inventory.get(fish,0))==stock+1,"The authority awarded "+fish)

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
	var model_card := app.modal.find_child("FestivalKeepsake_"+model,true,false) as Control
	var seen := false
	if model_card != null:
		for label: Label in model_card.find_children("*","Label",true,false):
			seen = seen or label.text.begins_with("✓見過  ○取得")
	expect(seen and app.modal.find_child("CollectionRegister_"+model,true,false)==null,"The story card separates viewed and acquired status")
