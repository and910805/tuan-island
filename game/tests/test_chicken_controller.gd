extends SceneTree
## T074/T092: the 糯米雞 (chicken) care panel must be fully operable with a gamepad at 125% text in
## 1024x640 and 1280x800.
##
## FIXTURE SEEDING (not reached through gameplay): a private host world is seeded directly through
## world.state, once per window size: the player is placed on the hen's interaction point
## (45.7,33.8) in region "home"; state.animal = {bond 0, egg_ready -1.0 (not fed), last_pet = state.time
## (so petting is on cooldown)} with basket_eggs / hug / feed-follow fields erased; inventory feed = 1
## and egg = 0 (the quality_egg count is recorded as a baseline, never assumed). Snapshots are pushed
## with app.session._send_snapshot(1).
##
## ACCELERATED WORLD CLOCK (not real waiting): once the hen has been fed through the UI, world.step(dt,true)
## is called in 20 s chunks until state.time passes state.animal.egg_ready (World.CHICKEN_EGG_SECONDS later).
## Only chicken and inventory facts are asserted afterwards.
##
## NORMAL ACTIONS (everything else): only simulated InputEventJoypadButton events pushed with
## root.push_input, which reach Session.perform through the UI. A near the hen opens the care panel, D-pad
## taps move focus, A presses the focused button, B closes. No button.pressed.emit(), no menu function
## calls, no grab_focus() on target controls.
##
## The test uses a temporary session save and removes it at shutdown.
## Set APPDATA to a temporary directory to isolate the game's settings.
## Optional: --shots=<dir> saves PNGs (skipped under the headless display server).
## Success line: CHICKEN_CONTROLLER_TESTS checks=N failures=0 (checks=0 is a failure).

const World=preload("res://scripts/world.gd")
const SIZES:=[Vector2i(1024,640),Vector2i(1280,800)]
const LOCK_WAIT:=0.7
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
	create_timer(300.0).timeout.connect(func():
		print("CHICKEN_CONTROLLER_TESTS timeout checks=%d failures=%d"%[checks,failures])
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
	print("CHICKEN_CONTROLLER_TESTS checks=%d failures=%d"%[checks,failures])
	quit(1 if failures>0 or checks==0 else 0)

# ---------- small accessors ----------
func person()->Dictionary:
	return world.state.players[actor]

func inventory()->Dictionary:
	return person().inventory

func animal()->Dictionary:
	return world.state.animal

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

func readiness()->float:
	var bar:=node("ChickenReadiness") as ProgressBar
	if bar==null:return -1.0
	var span:=bar.max_value-bar.min_value
	if span<=0.0:return -1.0
	return (bar.value-bar.min_value)/span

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

func snapshot_status()->String:
	var snap:Dictionary=app.session.snapshot
	return World.chicken_status(snap.get("animal",{}),float(snap.get("time",0.0)))

# ---------- geometry ----------
func in_view(control:Control)->bool:
	if not control.is_visible_in_tree() or control.size.x<=0.0 or control.size.y<=0.0:return false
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

# ---------- fixtures ----------
func seed_fixture()->bool:
	if is_instance_valid(app.modal):app._close_modal()
	await settle(3)
	var state:Dictionary=world.state
	var hen:Dictionary=state.animal
	hen["bond"]=0
	hen["egg_ready"]=-1.0
	hen["last_pet"]=float(state.time)
	hen.erase("basket_eggs")
	hen.erase("basket_eggs_quality")
	hen.erase(World.CHICKEN_CUDDLE.FIELD)
	hen.erase(World.CHICKEN_FEED_FOLLOW.FIELD)
	var inv:Dictionary=inventory()
	inv["feed"]=1
	inv["egg"]=0
	var p:Dictionary=person()
	p.region="home"
	p.x=45.7
	p.y=33.8
	await snapshot_sync()
	app._layout_preview()
	await settle(5)
	return check(is_equal_approx(float(person().x),45.7) and str(person().region)=="home","fixture: player stands at the hen")

# ---------- main ----------
func run()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	save_path=OS.get_environment("TEMP").path_join("chicken-controller-%d.json"%OS.get_process_id())
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	root.add_child(app)
	await settle(3)
	if not check(app.session.host(0,"糯米雞手把旅人",save_path)==OK,"private session hosts"):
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
		var proceed:bool=await run_size()
		if not proceed:break
	await finish()

func run_size()->bool:
	var seeded:bool=await seed_fixture()
	if not seeded:return false
	var baseline_egg:=int(inventory().get("egg",0))
	var baseline_quality:=int(inventory().get("quality_egg",0))
	# 1. open the panel with A beside the hen
	check(not modal_open(),"no modal before the first A")
	await tap(JOY_BUTTON_A)
	await settle(5)
	if not check(modal_open() and layout()=="animal_card","A beside the hen opens the animal_card panel (layout '%s')"%layout()):return false
	verify_focus("ChickenFeed",["open"])
	check(focus_name()=="ChickenFeed","initial focus is ChickenFeed, not pet/hug (got %s)"%focus_name())
	for id:String in ["ChickenStatus","ChickenReadiness","ChickenFeedStock","ChickenHint"]:
		check(node(id)!=null,"%s exists"%id)
	for id:String in ["ChickenFeed","ChickenEgg","ChickenPet","ChickenBack"]:
		check(node(id) is BaseButton,"%s is a button"%id)
	check(node("ModalScroll") is ScrollContainer,"content lives in ModalScroll")
	check(enabled("ChickenFeed"),"ChickenFeed is enabled with one feed and an unfed hen")
	check(present_disabled("ChickenEgg"),"ChickenEgg is disabled before feeding")
	check(present_disabled("ChickenPet"),"ChickenPet is disabled (cooldown)")
	check(enabled("ChickenBack"),"ChickenBack is enabled")
	var hint:=label_text("ChickenHint")
	var hint_ok:=false
	for word:String in ["等","餵","蛋","飼料","準備"]:
		if hint.contains(word):hint_ok=true
	check(hint_ok,"ChickenHint explains the wait/feeding: '%s'"%hint)
	check(label_text("ChickenStatus")==snapshot_status(),"ChickenStatus matches World.chicken_status: '%s' vs '%s'"%[label_text("ChickenStatus"),snapshot_status()])
	check(label_text("ChickenFeedStock").contains("1"),"ChickenFeedStock shows the single feed: '%s'"%label_text("ChickenFeedStock"))
	var status_node:=node("ChickenStatus")
	var ready_node:=node("ChickenReadiness")
	check(status_node!=null and in_view(status_node),"ChickenStatus visible without scrolling")
	check(ready_node!=null and in_view(ready_node),"ChickenReadiness visible without scrolling")
	check(readiness()<=0.01,"fresh hen readiness is empty (%s)"%readiness())
	check(root.get_visible_rect().grow(1.0).encloses(app.modal.get_global_rect()),"open: modal fits viewport")
	await shot("open")
	# 2. feed once; a second A inside the 400 ms lock must be ignored
	var time_at_feed:=float(world.state.time)
	await tap(JOY_BUTTON_A)
	await tap(JOY_BUTTON_A)
	await snapshot_sync()
	var inv:Dictionary=inventory()
	check(int(inv.get("feed",-1))==0,"feed spent exactly once (feed=%s)"%inv.get("feed"))
	check(int(animal().get("bond",-1))==1,"bond is exactly 1 after one feed (%s)"%animal().get("bond"))
	check(absf(float(animal().get("egg_ready",-1.0))-(time_at_feed+float(World.CHICKEN_EGG_SECONDS)))<0.5,"egg_ready is feed time plus CHICKEN_EGG_SECONDS (%s)"%animal().get("egg_ready"))
	check(int(inv.get("egg",0))==baseline_egg and int(inv.get("quality_egg",0))==baseline_quality,"no egg appeared while fed-waiting")
	if not check(modal_open() and layout()=="animal_card","feeding keeps the panel open"):return false
	check(present_disabled("ChickenFeed"),"ChickenFeed disabled after feeding")
	check(label_text("ChickenFeedStock").contains("飼料 0 份"),"Displayed feed stock reflects the accepted action")
	check(present_disabled("ChickenEgg"),"ChickenEgg still disabled while waiting")
	var waiting:=label_text("ChickenStatus")
	check(waiting==snapshot_status() and waiting.contains("秒"),"ChickenStatus shows the countdown: '%s'"%waiting)
	check(readiness()>=0.0 and readiness()<1.0,"readiness below 1 while waiting (%s)"%readiness())
	verify_focus("ChickenBack",["fed"])
	check(focus_name()=="ChickenBack","focus falls to ChickenBack once feed is disabled (got %s)"%focus_name())
	await shot("fed-waiting")
	await lock_wait()
	# 3. ACCELERATED WORLD CLOCK: pass the egg time instead of waiting
	var due:=float(animal().get("egg_ready",-1.0))
	var stepped:=true
	for i in 20:
		if float(world.state.time)>=due:break
		stepped=world.step(20.0,true) and stepped
	check(stepped and float(world.state.time)>=due,"accelerated clock passed egg_ready")
	await snapshot_sync()
	check(label_text("ChickenStatus")==snapshot_status() and label_text("ChickenStatus")=="有一顆雞蛋等著你！","ChickenStatus announces the egg: '%s'"%label_text("ChickenStatus"))
	check(readiness()>=0.99,"readiness is full (%s)"%readiness())
	check(enabled("ChickenEgg"),"ChickenEgg enabled when the egg is ready")
	check(present_disabled("ChickenFeed"),"ChickenFeed disabled with no feed left")
	check(label_text("ChickenHint").contains("蛋"),"ChickenHint points at the ready egg: '%s'"%label_text("ChickenHint"))
	# 4. collect the egg through the pad only
	if not modal_open():return false
	if not (await pad_focus("ChickenEgg")):return false
	check(in_view(node("ChickenStatus")) and in_view(node("ChickenReadiness")),"Readiness stays visible alongside the focused collection button")
	check(not app.modal_feedback.text.contains("一分鐘"),"The footer no longer shows the feeding notice when an egg is ready")
	await shot("egg-ready")
	var egg_before:=int(inventory().get("egg",0))
	var quality_before:=int(inventory().get("quality_egg",0))
	await tap(JOY_BUTTON_A)
	await tap(JOY_BUTTON_A)
	await snapshot_sync()
	inv=inventory()
	check(int(inv.get("egg",0))==egg_before+1,"exactly one egg collected (%d -> %d)"%[egg_before,int(inv.get("egg",0))])
	var quality_gain:=int(inv.get("quality_egg",0))-quality_before
	check(quality_gain>=0 and quality_gain<=1,"quality egg gain is 0 or 1 (%d)"%quality_gain)
	check(float(animal().get("egg_ready",0.0))<0.0,"egg cycle reset (egg_ready %s)"%animal().get("egg_ready"))
	if not check(modal_open() and layout()=="animal_card","collecting keeps the panel open"):return false
	check(present_disabled("ChickenEgg"),"ChickenEgg disabled after collecting")
	check(present_disabled("ChickenFeed") and label_text("ChickenHint").contains("飼料"),"no-feed state: ChickenFeed disabled and hint names the missing feed: '%s'"%label_text("ChickenHint"))
	verify_focus("ChickenBack",["egg"])
	check(focus_name()=="ChickenBack","focus falls to ChickenBack after the egg (got %s)"%focus_name())
	check(label_text("ChickenStatus")==snapshot_status(),"ChickenStatus rebuilt in place: '%s'"%label_text("ChickenStatus"))
	await shot("egg-collected")
	await lock_wait()
	# 5. B closes without changing the world
	var before_inventory:Dictionary=inventory().duplicate(true)
	var before_animal:Dictionary=animal().duplicate(true)
	await tap(JOY_BUTTON_B)
	await settle(5)
	check(not modal_open(),"B closes the chicken panel (remaining layout: '%s')"%layout())
	check(inventory()==before_inventory,"B leaves the inventory unchanged")
	check(animal()==before_animal,"B leaves the animal unchanged")
	return true
