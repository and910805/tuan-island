extends "res://tests/test_spring_garden_scene.gd"

const Solstice=World.WINTER_SOLSTICE
const Table=World.COMMUNITY
const Village=World.Village
const Stories=preload("res://scripts/winter_solstice_stories.gd")
const StoryArt=preload("res://scripts/winter_solstice_story_ui.gd")
const WINTER_EVENT_DAY:=49
var capture_frames:=false
var edition_offset:=0

func capture(name:String)->void:
	if capture_frames:
		await super.capture(name)
	else:
		app._layout_preview()
		await settle()

func festival()->Dictionary:
	return app.session.snapshot.get(Solstice.VIEW_KEY,{})

func date(day:int)->void:
	world.state.time=float(day+edition_offset*Solstice.YEAR_DAYS)*World.WEATHER.DAY_SECONDS+1005.0
	refresh()
	await settle()

func open_table()->bool:
	var site:=Table.table_cell(world.state)
	for offset:Vector2i in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.DOWN,Vector2i.RIGHT,Vector2i.UP]:
		if not world.can_stand(Vector2(site+offset)+HALF):continue
		if not await walk_to(site+offset):return false
		if app.view.interaction_focus()!="community":continue
		await key(KEY_E)
		return await press("SolsticeKitchenLink")
	return check(false,"An accessible tile reaches the community table")

func carrying()->String:
	return str(festival().get("carrying",""))

## Public take closed the modal; walk by normal movement to the exact resident and press E.
func deliver(id:String)->bool:
	if not check(carrying()==id,"The player carries the bowl for "+id):return false
	var site:=Village.resident_cell(world.state,id)
	var target:="shop" if id=="xiaoli" else id
	var reached:=false
	for offset:Vector2i in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.DOWN,Vector2i.RIGHT,Vector2i.UP]:
		if not world.can_stand(Vector2(site+offset)+HALF):continue
		if not await walk_to(site+offset):return false
		if app.view.interaction_focus()==target:
			reached=true
			break
	if not check(reached,"Taking a walk toward "+id+" reaches the delivery prompt"):return false
	if id=="milu":await capture("05-near-recipient")
	await key(KEY_E)
	var until:=Time.get_ticks_msec()+3000
	while carrying()!="" and Time.get_ticks_msec()<until:
		refresh()
		await settle()
	return check(carrying()=="" and festival().batch.served.has(id),"E beside "+id+" hands over the bowl")

## Reopen the table, take a bowl for id (modal closes), walk, deliver.
func serve(id:String)->bool:
	if not await open_table() or not await press("SolsticeGift_"+id):return false
	if not check(not is_instance_valid(app.modal) or not app.modal.visible or button("SolsticeGift_"+id)==null,"Taking the bowl closes the table"):return false
	refresh()
	await settle()
	return await deliver(id)

## Optional illustrated stories. Assumes the story UI lives under app.modal (falls back to the whole app tree).
func story_node(id:String)->Node:
	var found:Node=app.modal.find_child(id,true,false) if is_instance_valid(app.modal) else null
	return found if found!=null else app.find_child(id,true,false)

func story_open_button()->Button:
	return button("SolsticeStories")

func story_hidden()->bool:
	var control:=story_open_button()
	return control==null or not control.is_visible_in_tree()

func story_guests()->Array:
	var ids:Array=[]
	var stack:Array=[app.modal if is_instance_valid(app.modal) else app]
	while not stack.is_empty():
		var node:Node=stack.pop_back()
		stack.append_array(node.get_children())
		if str(node.name).begins_with("SolsticeStoryGuest_") and node is Button:
			ids.append(str(node.name).trim_prefix("SolsticeStoryGuest_"))
	ids.sort()
	return ids

func story_line()->String:
	var line:=story_node("SolsticeStoryLine") as Label
	return line.text if line!=null else ""

func story_press(id:String)->bool:
	var control:=story_node(id) as Button
	if not check(control!=null and not control.disabled and control.is_visible_in_tree(),"Available story control "+id):return false
	control.grab_focus()
	control.pressed.emit()
	await settle()
	return true

## Coins/inventory/festival progress must not change while reading stories.
func economy()->Dictionary:
	var person:Dictionary=world.state.players[player_id]
	return {"coins":person.get("coins",null),"inventory":(person.get("inventory",{}) as Dictionary).duplicate(true),"batch":festival().get("batch",{}).duplicate(true),"claimed":festival().get("claimed",false)}

func story_visible_ok(label:String)->void:
	var art:=story_node("SolsticeStoryArt") as Control
	if not check(art!=null and art.is_visible_in_tree(),label+": SolsticeStoryArt is visible"):return
	var rect:=art.get_global_rect()
	check(rect.size.x>=64 and rect.size.y>=64 and root.get_visible_rect().encloses(rect),label+": the portrait art is sized and inside the viewport")
	var line:=story_node("SolsticeStoryLine") as Label
	check(line!=null and line.is_visible_in_tree() and not line.text.strip_edges().is_empty(),label+": a story line is shown")
	var portrait:=story_node("SolsticeStoryPortrait") as TextureRect
	check(portrait!=null and portrait.texture!=null and portrait.is_visible_in_tree(),label+": a resident portrait is shown")
	var back:=story_node("SolsticeStoryBack") as Button
	var scroll:=story_node("ModalScroll") as Control
	check(back!=null and scroll!=null and scroll.get_global_rect().encloses(back.get_global_rect()),label+": return is visible without scrolling")
	if is_instance_valid(app.modal):check(root.get_visible_rect().encloses(app.modal.get_global_rect()),label+": the story frame fits the viewport")

## Table page must be open. delivered = ids served so far this edition.
func exercise_stories(delivered:Array,shot:String="")->void:
	var before:=economy()
	if not check(not story_hidden(),"SolsticeStories appears with "+str(delivered.size())+" delivered guest(s)"):return
	if not await press("SolsticeStories"):return
	story_visible_ok("Stories")
	var listed:=story_guests()
	var want:=delivered.duplicate()
	want.sort()
	check(listed==want,"Stories list only delivered guests "+str(want)+" got "+str(listed))
	if delivered.size()==1:
		check(story_line()==Stories.chapter(str(delivered[0]),edition_offset+1).line,"The single guest tells this year's story")
	for id:String in ["milu","xiaoli","aru"]:
		if not delivered.has(id):check(story_node("SolsticeStoryGuest_"+id)==null or not (story_node("SolsticeStoryGuest_"+id) as CanvasItem).is_visible_in_tree(),"Undelivered "+id+" has no story")
	if delivered.size()>=3:
		if not await story_press("SolsticeStoryGuest_"+str(delivered[1])):return
		var second:=story_line()
		if not await story_press("SolsticeStoryGuest_"+str(delivered[2])):return
		check(story_line()!=second and not story_line().is_empty(),"Switching guest 2 to 3 changes the story line")
		check(story_line()==Stories.chapter(str(delivered[2]),edition_offset+1).line,"The selected guest tells this year's original story")
		var portrait_frame:=story_node("SolsticeStoryPortraitFrame") as Control
		if app.view.reduced_motion:
			check(portrait_frame.position==StoryArt.PORTRAIT_AT,"Reduced motion places the portrait at its final point immediately")
		else:
			await create_timer(0.26).timeout
			check(portrait_frame.position==StoryArt.PORTRAIT_AT,"The normal portrait transition reaches its final point")
		story_visible_ok("Third guest")
	if not shot.is_empty():await capture(shot)
	if not await story_press("SolsticeStoryBack"):return
	var art:=story_node("SolsticeStoryArt") as CanvasItem
	check(is_instance_valid(app.modal) and app.modal.visible and (art==null or not art.is_visible_in_tree()),"Back closes the story art")
	check(not story_hidden(),"Back restores the cooking/claim page with the story button")
	check(root.get_visible_rect().encloses(app.modal.get_global_rect()),"The restored page fits the viewport")
	check(economy()==before,"Reading stories leaves coins, backpack and the pot untouched")

func exercise()->void:
	await date(WINTER_EVENT_DAY-1)
	if not await walk_to(Vector2i(40,29)):return
	await key(KEY_E)
	if not await press("FestivalCalendarLink") or not await press("CalendarRow_winter_solstice") or not await press("CalendarGuide"):return
	check(festival().calendar.phase=="invite","The board previews the invitation the day before")
	await capture("01-invitation")
	if not await press("SolsticeRoute"):return
	check(app.map_view.home_route==Solstice.KEY and app.map_view._festival_destination().get("cell")==Table.table_cell(world.state),"The invitation map points to the shared winter table")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	await date(WINTER_EVENT_DAY)
	if not await open_table() or not await press("SolsticeJoin"):return
	for id:String in ["SolsticeRollRed","SolsticeRollWhite","SolsticeRollRed","SolsticeRollWhite"]:
		if not await press(id):return
	check(festival().batch.red==2 and festival().batch.white==2,"Two red and white dumplings reach the shared pot")
	await capture("02-dough")
	if not await press("SolsticeBoil"):return
	check(festival().batch.stage=="boiling" and festival().batch.minutes>0,"The pot does not finish instantly")
	await capture("03-boiling")
	app.session.set_physics_process(true)
	var until:=Time.get_ticks_msec()+11000
	while festival().batch.get("stage","")=="boiling" and Time.get_ticks_msec()<until:await process_frame
	app.session.set_physics_process(false)
	if not check(festival().batch.stage=="floating","The running world clock makes the dumplings float"):return
	await capture("04-floating")
	if not await press("SolsticeScoop"):return
	check(festival().batch.bowls==3,"One pot gives three festival servings")
	check(story_hidden(),"SolsticeStories stays hidden before any delivery")
	# Optional put-back: take, return to the table, take again.
	if not await press("SolsticeGift_milu"):return
	refresh()
	await settle()
	if not check(carrying()=="milu" and (festival().get("carried_destinations",[]) as Array).has("milu") and festival().batch.bowls==3,"Taking holds the bowl for 米露 without distributing it"):return
	await capture("05-carrying")
	await key(KEY_M)
	if check(is_instance_valid(app.map_view) and app.map_view.home_route==Solstice.KEY+":milu","The normal map shortcut shows 米露's delivery route"):
		check(app.map_view._festival_destination().get("cell")==Village.resident_cell(world.state,"milu"),"The route pin follows the current resident cell")
		await capture("05-delivery-map")
	await key(KEY_ESCAPE)
	if not await open_table() or not await press("SolsticePutBack"):return
	check(carrying()=="" and festival().batch.bowls==3 and festival().batch.served.is_empty(),"Put-back returns the bowl to the table")
	check(story_hidden(),"Taking and putting back a bowl does not reveal stories")
	if not await press("SolsticeGift_milu"):return
	refresh()
	await settle()
	if not check(carrying()=="milu","The bowl is taken again"):return
	if not await deliver("milu"):return
	check(festival().batch.bowls==2 and festival().batch.served.has("milu") and festival().earned,"Hand a bowl to 米露 and earn the keepsake")
	await capture("05-gift")
	if not await open_table() or not await press("SolsticeClaim"):return
	check(festival().claimed and int(world.state.players[player_id].inventory.get(Solstice.KEEPSAKE,0))==1,"The flower-patterned bowl is in the backpack once")
	check(root.get_visible_rect().encloses(app.modal.get_global_rect()),"The event frame fits this Windows viewport")
	await capture("06-keepsake")
	await exercise_stories(["milu"],"06-milu-story")
	await key(KEY_ESCAPE)
	if not await serve("xiaoli") or not await serve("aru"):return
	if not await open_table():return
	await exercise_stories(["milu","xiaoli","aru"],"07-stories")
	if not await press("SolsticeRestart"):return
	check(festival().batch.stage=="idle" and festival().claimed,"Restart opens the pot to more players and preserves the award")
	check(story_hidden(),"A freshly reset table cannot reopen a served guest story")
	await key(KEY_ESCAPE)

func run()->void:
	create_timer(150.0).timeout.connect(func():check(false,"Solstice native watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	capture_frames=not output.is_empty()
	if capture_frames:DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Native renderer"):finish();return
	path=OS.get_environment("TEMP").path_join("solstice-native-%d.json"%OS.get_process_id())
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"圓仔日試玩",path)==OK,"Start isolated Windows game"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	world.state.picnic=true
	world.state.board=true
	app.playing=true
	app.menu.hide()
	app.hud.show()
	preload("res://scripts/wangan_opening_ui.gd").dismiss(app)
	for extent:Vector2i in [Vector2i(1024,640),Vector2i(1280,800)]:
		edition_offset=0 if extent.x==1024 else 1
		root.size=extent
		size_tag="%dx%d"%[extent.x,extent.y]
		app.sound.preferred_text_scale=3 if extent.x==1024 else 1
		app._apply_font_scale_tree()
		app.view.reduced_motion=extent.x==1024
		world.state.erase(Solstice.KEY)
		world.state.players[player_id].inventory.erase(Solstice.KEEPSAKE)
		world.state.community={"table":Table.cell_key(Table.CANDIDATES[0 if extent.x==1024 else 2])}
		var safe:=world.safe_arrival(Vector2(36.5,33.5),player_id)
		world.state.players[player_id].x=safe.x
		world.state.players[player_id].y=safe.y
		refresh()
		await settle()
		await exercise()
		if is_instance_valid(app.modal):await key(KEY_ESCAPE)
	finish()

func finish()->void:
	if finished:return
	finished=true
	if is_instance_valid(app):app.session.shutdown()
	for suffix:String in ["",".bak",".writer-lock"]:
		if not path.is_empty() and FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	print("SOLSTICE_SCENE checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))
