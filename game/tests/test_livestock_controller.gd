extends SceneTree
## 牧場家畜（奶糖牛 / 雲朵羊 / 花斑鴨）livestock card must be fully operable with a gamepad at 125% text
## in 1024x640 and 1280x800, for each of cow, sheep and duck in that order.
##
## FIXTURE SEEDING (not reached through gameplay): a private host world is seeded directly through
## world.state, per species and per window size: the wooden-chest/equipment keys "collector" and
## "managed_pen" are erased from the livestock record; state.picnic = true (station unlock); the player is
## placed in region "home" on the station cell + (0.5,0.5); inventory feed = 1 and the product item = 0
## (the product and quality_<product> counts are recorded as baselines, never assumed). Cow: the
## state.livestock.cow record is erased (unadopted) and the player gets 60 coins plus a margin.
## Sheep/duck: state.livestock[id] = World.LIVESTOCK.fresh() with last_pet = state.time so the pet/brush
## cooldown keeps those buttons disabled. After the cow is adopted through the UI, its last_pet is set to
## state.time (seeding, same reason). After the accelerated clock the player is re-placed on the station
## and last_pet is refreshed again (the clock passed the 30 s pet cooldown); both are recorded below as
## seeding. Snapshots are pushed with app.session._send_snapshot(1).
##
## ACCELERATED CLOCK (not real waiting): after the animal was fed through the UI, world.step(20.0,true)
## is called in 20 s chunks until the real LIVESTOCK.step produces state.livestock[id].ready >= 1. The test
## never writes ready itself. Only livestock and inventory facts are asserted afterwards.
##
## NORMAL ACTIONS (everything else): only simulated InputEventJoypadButton events pushed with
## root.push_input, which reach Session.perform through the UI. A at the station opens the card, D-pad taps
## move focus, A presses the focused button (every livestock action closes the modal by design), B closes.
## No button.pressed.emit(), no menu function calls, no grab_focus() on target controls.
##
## The test uses a temporary session save and removes it at shutdown.
## Set APPDATA to a temporary directory to isolate the game's settings.
## Optional: --shots=<dir> saves PNGs (skipped under the headless display server).
## Success line: LIVESTOCK_CONTROLLER_TESTS checks=N failures=0 (checks=0 is a failure).

const World=preload("res://scripts/world.gd")
const SIZES:=[Vector2i(1024,640),Vector2i(1280,800)]
const SPECIES:=["cow","sheep","duck"]
const LOCK_WAIT:=0.7
const DAY:=1440.0
const COIN_MARGIN:=40
var app
var world:World
var actor:=""
var checks:=0
var failures:=0
var shots_dir:=""
var save_path:=""
var finished:=false
var size_tag:=""

func _initialize()->void:
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):shots_dir=arg.trim_prefix("--shots=")
	create_timer(600.0).timeout.connect(func():
		print("LIVESTOCK_CONTROLLER_TESTS timeout checks=%d failures=%d"%[checks,failures])
		cleanup_files()
		quit(2))
	run.call_deferred()

func check(ok:bool,message:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		push_error("FAIL [%s] %s"%[size_tag,message])
	return ok

func settle(frames:=5)->void:
	for i in frames:await process_frame

func tap(button:JoyButton)->void:
	for pressed in [true,false]:
		var event:=InputEventJoypadButton.new()
		event.device=0
		event.button_index=button
		event.pressed=pressed
		event.pressure=1.0 if pressed else 0.0
		root.push_input(event)
	await settle(3)

func shot(label:String)->void:
	if shots_dir.is_empty() or DisplayServer.get_name().to_lower().contains("headless"):return
	await create_timer(0.24).timeout
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(shots_dir)
	root.get_viewport().get_texture().get_image().save_png("%s/%dx%d-%s.png"%[shots_dir,root.size.x,root.size.y,label])

func cleanup_files()->void:
	if save_path.is_empty():return
	for suffix in ["",".bak",".writer-lock"]:DirAccess.remove_absolute(save_path+suffix)

func finish()->void:
	if finished:return
	finished=true
	if app!=null and is_instance_valid(app):
		if is_instance_valid(app.modal):app._close_modal()
		app.session.shutdown()
		await create_timer(0.3).timeout
		app.queue_free()
		await settle(2)
	cleanup_files()
	print("LIVESTOCK_CONTROLLER_TESTS checks=%d failures=%d"%[checks,failures])
	quit(1 if failures>0 or checks==0 else 0)

# ---------- small accessors ----------
func person()->Dictionary:
	return world.state.players[actor]

func inventory()->Dictionary:
	return person().inventory

func spec(id:String)->Dictionary:
	return World.LIVESTOCK.ANIMALS[id]

func product(id:String)->String:
	return str(spec(id).item)

func product_name(id:String)->String:
	return str(World.NAMES.get(product(id),product(id)))

func record(id:String)->Dictionary:
	var value:Variant=world.state.livestock.get(id)
	return value if value is Dictionary else {}

func node(id:String)->Control:
	if app==null or not is_instance_valid(app.modal):return null
	return app.modal.find_child(id,true,false) as Control

func label_text(id:String)->String:
	var label:=node(id) as Label
	return label.text if label!=null else ""

func enabled(id:String)->bool:
	var button:=node(id) as BaseButton
	return button!=null and not button.disabled

func present_disabled(id:String)->bool:
	var button:=node(id) as BaseButton
	return button!=null and button.disabled

func focus_name()->String:
	var focus:=root.gui_get_focus_owner()
	return String(focus.name) if focus!=null else ""

func layout()->String:
	return str(app.modal.get_meta("life_modal_layout","")) if is_instance_valid(app.modal) else ""

func modal_open()->bool:
	return is_instance_valid(app.modal)

func snapshot_sync()->void:
	app.session._send_snapshot(1)
	await settle(5)

func lock_wait()->void:
	await create_timer(LOCK_WAIT).timeout
	await settle(2)

# ---------- geometry ----------
func in_view(control:Control)->bool:
	if control==null or not control.is_visible_in_tree() or control.size.x<=0.0 or control.size.y<=0.0:return false
	var rect:=control.get_global_rect()
	if not root.get_visible_rect().grow(1.0).encloses(rect):return false
	var parent:=control.get_parent()
	while parent!=null:
		if parent is ScrollContainer and not (parent as ScrollContainer).get_global_rect().grow(1.0).encloses(rect):return false
		parent=parent.get_parent()
	return true

func verify_focus(target:String,trail:Array)->void:
	var focus:=root.gui_get_focus_owner() as Control
	var ok:=check(focus!=null and app.modal!=null and app.modal.is_ancestor_of(focus),"%s: focus inside modal (trail %s)"%[target,trail])
	if not ok:return
	check(focus.is_visible_in_tree(),"%s: focus visible_in_tree"%target)
	check(focus.size.x>0.0 and focus.size.y>0.0,"%s: focus has non-zero size"%target)
	var rect:=focus.get_global_rect()
	var view:=root.get_visible_rect()
	check(view.has_point(rect.get_center()),"%s: focus centred inside viewport %s vs %s"%[target,rect,view])
	var scroll:=app.modal.find_child("ModalScroll",true,false) as ScrollContainer
	if scroll!=null and scroll.is_ancestor_of(focus):
		check(scroll.get_global_rect().has_point(rect.get_center()),"%s: focus centred inside ModalScroll %s vs %s"%[target,rect,scroll.get_global_rect()])
	check(in_view(focus),"%s: control fully in viewport and scroll rect %s"%[target,rect])

# D-pad only navigation. Sweeps DOWN, RIGHT, UP, LEFT (each up to max_taps), then a second pass.
# Focus must stay inside the modal after every tap.
func pad_focus(target:String,max_taps:=12)->bool:
	var trail:Array=[focus_name()]
	var found:=focus_name()==target
	var directions:Array=[JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_LEFT]
	var pass_index:=0
	while not found and pass_index<2:
		for direction in directions:
			var stale:=0
			for i in max_taps:
				var before:=focus_name()
				await tap(direction)
				var now:=focus_name()
				trail.append(now)
				var focus:=root.gui_get_focus_owner()
				check(focus!=null and is_instance_valid(app.modal) and app.modal.is_ancestor_of(focus),"focus stays inside the modal while seeking %s (now %s)"%[target,now])
				if now==target:
					found=true
					break
				stale=stale+1 if now==before else 0
				if stale>=2:break
			if found:break
		pass_index+=1
	if not check(found,"pad reaches %s; focus trail: %s"%[target,trail]):return false
	await settle(3)
	verify_focus(target,trail)
	return true

# One tap in each direction; focus must stay inside the modal every time.
func dpad_stays_inside(tag:String)->void:
	for direction in [JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_LEFT]:
		await tap(direction)
		var focus:=root.gui_get_focus_owner()
		check(modal_open() and focus!=null and app.modal.is_ancestor_of(focus),"%s: D-pad %s keeps focus inside the modal (now %s)"%[tag,direction,focus_name()])

# ---------- fixtures (FIXTURE SEEDING) ----------
func place_player(id:String)->void:
	var cell:Vector2i=spec(id).cell
	var p:Dictionary=person()
	p.region="home"
	p.x=float(cell.x)+0.5
	p.y=float(cell.y)+0.5

func seed_fixture(id:String)->bool:
	if is_instance_valid(app.modal):app._close_modal()
	await settle(3)
	var state:Dictionary=world.state
	state.picnic=true
	if not state.has("livestock"):state.livestock={}
	if id=="cow":
		state.livestock.erase("cow")
		person().coins=int(World.LIVESTOCK.ADOPTION_COST.cow)+COIN_MARGIN
	else:
		var fresh:Dictionary=World.LIVESTOCK.fresh()
		fresh["last_pet"]=float(state.time)
		state.livestock[id]=fresh
	var inv:Dictionary=inventory()
	inv["feed"]=1
	inv[product(id)]=0
	place_player(id)
	await snapshot_sync()
	app._layout_preview()
	await settle(5)
	var cell:Vector2i=spec(id).cell
	return check(str(person().region)=="home" and Vector2i(int(floorf(float(person().x))),int(floorf(float(person().y))))==cell and state.picnic==true,"%s fixture: picnic unlocked and player stands on the station cell"%id)

# Structural checks right after the card opened. `focus` is the expected initially focused button.
func open_checks(id:String,focus:String,adopted:bool)->void:
	check(modal_open() and layout()=="livestock_card","%s: layout is livestock_card (got '%s')"%[id,layout()])
	if not modal_open():return
	var scroll:=node("ModalScroll") as ScrollContainer
	check(scroll!=null and scroll.get("follow_focus")==true,"%s: ModalScroll.follow_focus is true"%id)
	var summary:=node("LivestockSummary")
	check(summary!=null,"%s: LivestockSummary exists"%id)
	for part:String in ["LivestockStatus","LivestockHint","LivestockActions"]:
		var part_node:=node(part)
		check(part_node!=null and summary!=null and summary.is_ancestor_of(part_node),"%s: %s is inside LivestockSummary"%[id,part])
	check(node("LivestockActions") is HFlowContainer,"%s: LivestockActions is an HFlowContainer"%id)
	check(node("LivestockBack") is BaseButton and enabled("LivestockBack"),"%s: LivestockBack present and enabled"%id)
	if adopted:
		for button:String in ["LivestockCollect","LivestockFeed","LivestockPet"]:
			check(node(button) is BaseButton,"%s: %s is a button"%[id,button])
		check((node("SheepBrush")!=null)==(id=="sheep"),"%s: SheepBrush exists only for the sheep"%id)
		check(node("LivestockAdopt")==null,"%s: no LivestockAdopt once adopted"%id)
	else:
		check(node("LivestockAdopt") is BaseButton,"%s: LivestockAdopt is a button"%id)
		check(node("LivestockFeed")==null and node("LivestockCollect")==null,"%s: unadopted card has no feed/collect buttons"%id)
	check(in_view(node("LivestockStatus")),"%s: LivestockStatus in view without scrolling"%id)
	check(in_view(node("LivestockHint")),"%s: LivestockHint in view without scrolling"%id)
	check(root.get_visible_rect().grow(1.0).encloses(app.modal.get_global_rect()),"%s: modal fits viewport"%id)
	check(focus_name()==focus,"%s: initial focus is %s (got %s)"%[id,focus,focus_name()])
	verify_focus(focus,["open"])

func open_station(id:String,expected_focus:String,adopted:bool)->bool:
	check(not modal_open(),"%s: no modal before opening"%id)
	await tap(JOY_BUTTON_A)
	await settle(5)
	if not check(modal_open() and layout()=="livestock_card","%s: A at the station opens livestock_card (layout '%s')"%[id,layout()]):return false
	open_checks(id,expected_focus,adopted)
	return true

# ---------- main ----------
func run()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	save_path=OS.get_environment("TEMP").path_join("livestock-controller-%d.json"%OS.get_process_id())
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	root.add_child(app)
	await settle(3)
	if not check(app.session.host(0,"牧場手把旅人",save_path)==OK,"private session hosts"):
		await finish()
		return
	app.session.set_physics_process(false)
	app.WanganUI.dismiss(app)
	if is_instance_valid(app.modal):app._close_modal()
	app.sound.preferred_text_scale=3
	app._apply_font_scale_tree()
	await settle(5)
	check(is_equal_approx(app.font_scale_factor(),1.25),"text scale is 125%")
	world=app.session.world
	actor=app.session.profile.token
	for dims:Vector2i in SIZES:
		size_tag="%dx%d"%[dims.x,dims.y]
		root.size=dims
		await settle(5)
		for id:String in SPECIES:
			await run_species(id)
	await finish()

func run_species(id:String)->bool:
	var seeded:bool=await seed_fixture(id)
	if not seeded:return false
	var item:=product(id)
	var premium:="quality_"+item
	var days:int=int(spec(id).days)
	var base_item:=int(inventory().get(item,0))
	var base_quality:=int(inventory().get(premium,0))
	# a) cow only: adopt through the pad
	if id=="cow":
		if not (await open_station(id,"LivestockAdopt",false)):return false
		check(enabled("LivestockAdopt"),"cow: LivestockAdopt enabled with enough coins")
		var hint_unadopted:=label_text("LivestockHint")
		check(not hint_unadopted.is_empty(),"cow: unadopted hint is not empty: '%s'"%hint_unadopted)
		await shot("cow-adopt")
		var coins_before:=int(person().coins)
		await tap(JOY_BUTTON_A)
		await snapshot_sync()
		check(int(person().coins)==coins_before-int(World.LIVESTOCK.ADOPTION_COST.cow),"cow: adoption cost 60 coins (%d -> %d)"%[coins_before,int(person().coins)])
		check(world.state.livestock.get("cow") is Dictionary,"cow: livestock record exists after adoption")
		check(not modal_open(),"cow: adoption closes the modal")
		await lock_wait()
		# FIXTURE SEEDING: pet cooldown for the freshly adopted cow so pet cannot be the initial focus.
		if record("cow").is_empty():return false
		world.state.livestock.cow["last_pet"]=float(world.state.time)
		await snapshot_sync()
	# b) open with feed in the bag: Feed is the initial focus
	if not (await open_station(id,"LivestockFeed",true)):return false
	check(enabled("LivestockFeed"),"%s: LivestockFeed enabled with feed in the bag"%id)
	check(present_disabled("LivestockCollect"),"%s: LivestockCollect present but disabled before production"%id)
	var collect_button:=node("LivestockCollect") as BaseButton
	check(collect_button!=null and not collect_button.tooltip_text.strip_edges().is_empty(),"%s: disabled LivestockCollect has a tooltip"%id)
	check(present_disabled("LivestockPet"),"%s: LivestockPet disabled by cooldown"%id)
	if id=="sheep":check(present_disabled("SheepBrush"),"sheep: SheepBrush disabled by cooldown")
	check(label_text("LivestockHint").contains("補充飼料"),"%s: hint offers feeding: '%s'"%[id,label_text("LivestockHint")])
	await shot("%s-open"%id)
	var time_at_feed:=float(world.state.time)
	await tap(JOY_BUTTON_A)
	await snapshot_sync()
	var inv:Dictionary=inventory()
	check(int(inv.get("feed",-1))==0,"%s: feed spent exactly once (feed=%s)"%[id,inv.get("feed")])
	check(int(record(id).get("feed",-1))==1,"%s: animal feed is 1 (%s)"%[id,record(id).get("feed")])
	check(float(record(id).get("next",-1.0))>=0.0 and absf(float(record(id).get("next",-1.0))-(time_at_feed+DAY*days))<1.0,"%s: next production is feed time plus %d day(s) (%s)"%[id,days,record(id).get("next")])
	check(not modal_open(),"%s: feeding closes the modal"%id)
	await lock_wait()
	# c) reopen while production is waiting
	if not (await open_station(id,"LivestockBack",true)):return false
	check(present_disabled("LivestockFeed"),"%s: LivestockFeed disabled while the trough is full of the one feed"%id)
	check(present_disabled("LivestockCollect"),"%s: LivestockCollect disabled while waiting"%id)
	check(label_text("LivestockHint").contains("下次產出"),"%s: hint shows the production wait: '%s'"%[id,label_text("LivestockHint")])
	if not (await pad_focus("LivestockBack")):return false
	await dpad_stays_inside("%s waiting"%id)
	if not (await pad_focus("LivestockBack")):return false
	await shot("%s-waiting"%id)
	var before_inventory:Dictionary=inventory().duplicate(true)
	var before_record:Dictionary=record(id).duplicate(true)
	await tap(JOY_BUTTON_B)
	await settle(5)
	check(not modal_open(),"%s: B closes the card (layout '%s')"%[id,layout()])
	check(inventory()==before_inventory,"%s: B leaves the inventory unchanged"%id)
	check(record(id)==before_record,"%s: B leaves the livestock record unchanged"%id)
	await lock_wait()
	# d) ACCELERATED CLOCK: real LIVESTOCK.step produces the item
	var cap:=int(DAY*days/20.0)+50
	var steps:=0
	var stepped:=true
	while int(record(id).get("ready",0))<1 and steps<cap:
		stepped=world.step(20.0,true) and stepped
		steps+=1
	check(int(record(id).get("ready",0))==1,"%s: real step produced exactly one item after %d steps (ready=%s)"%[id,steps,record(id).get("ready")])
	check(int(record(id).get("feed",-1))==0,"%s: production consumed the one feed"%id)
	# FIXTURE SEEDING (after the clock): re-place the player, refresh the pet cooldown the clock expired.
	place_player(id)
	if not record(id).is_empty():world.state.livestock[id]["last_pet"]=float(world.state.time)
	inventory()["feed"]=0
	await snapshot_sync()
	check(int(inventory().get("feed",-1))==0,"%s: feed is 0 after the clock"%id)
	if int(record(id).get("ready",0))<1:return false
	# e) collect through the pad
	if not (await open_station(id,"LivestockCollect",true)):return false
	check(enabled("LivestockCollect"),"%s: LivestockCollect enabled when product is ready"%id)
	check(label_text("LivestockHint").contains(product_name(id)),"%s: hint names the product %s: '%s'"%[id,product_name(id),label_text("LivestockHint")])
	var feed_button:=node("LivestockFeed") as BaseButton
	check(feed_button!=null and feed_button.disabled and not feed_button.tooltip_text.strip_edges().is_empty(),"%s: disabled LivestockFeed has a tooltip"%id)
	await shot("%s-ready"%id)
	var item_before:=int(inventory().get(item,0))
	var quality_before:=int(inventory().get(premium,0))
	await tap(JOY_BUTTON_A)
	await snapshot_sync()
	inv=inventory()
	var item_gain:=int(inv.get(item,0))-item_before
	var quality_gain:=int(inv.get(premium,0))-quality_before
	check(item_gain+quality_gain==1 and item_gain>=0 and quality_gain>=0 and quality_gain<=1,"%s: exactly one product collected (ordinary %d, quality %d)"%[id,item_gain,quality_gain])
	check(int(inv.get(item,0))-base_item+int(inv.get(premium,0))-base_quality==1,"%s: product totals exceed baseline by one"%id)
	check(int(record(id).get("ready",-1))==0,"%s: ready back to 0 (%s)"%[id,record(id).get("ready")])
	check(not modal_open(),"%s: collecting closes the modal"%id)
	await lock_wait()
	# f) no-feed state
	if not (await open_station(id,"LivestockBack",true)):return false
	check(label_text("LivestockHint").contains("沒有飼料"),"%s: hint names the missing feed: '%s'"%[id,label_text("LivestockHint")])
	check(present_disabled("LivestockFeed") and present_disabled("LivestockCollect"),"%s: feed and collect disabled with no feed and nothing ready"%id)
	await shot("%s-no-feed"%id)
	before_inventory=inventory().duplicate(true)
	before_record=record(id).duplicate(true)
	await tap(JOY_BUTTON_B)
	await settle(5)
	check(not modal_open(),"%s: B closes the no-feed card"%id)
	check(inventory()==before_inventory,"%s: B leaves the inventory unchanged (no-feed)"%id)
	check(record(id)==before_record,"%s: B leaves the livestock record unchanged (no-feed)"%id)
	await lock_wait()
	return true
