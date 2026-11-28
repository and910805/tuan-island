extends SceneTree
## T074/T092: the manual and automatic B4/B5 ore-freight menus must be fully operable with a gamepad
## at 125% text in 1024x640 and 1280x800.
##
## FIXTURE SEEDING (not reached through gameplay): a private host world is seeded directly through
## world.state: the player is placed at B4 in the small window and B5 in the larger window, on
## World.MINE_FREIGHT.LOAD_CELL (service
## station) + (0.5,0.5); mine_depths={"unlocked":5,"ready":{},"pumped":24}; picnic=true; board=true;
## fresh World.MINE_FREIGHT / World.MINE_AUTO_FREIGHT state; inventory stone 10 / copper_ore 40 /
## gold_ore 6; a private chest at home "41,35" and a source private chest at "26,24" holding
## 20 copper_ore. Snapshots are pushed with app.session._send_snapshot(1) and time advances with
## world.step / World.MINE_AUTO_FREIGHT.step(world.state).
## Every UI action afterwards is a simulated InputEventJoypadButton pushed with root.push_input: A at
## the station opens the service modal, D-pad taps move focus, A presses the focused button, B closes.
## No button.pressed.emit(), no menu function calls, no grab_focus() on target controls.
##
## The test uses a temporary session save and removes it at shutdown.
## Set APPDATA to a temporary directory to isolate the game's settings.
## Optional: --shots=<dir> saves PNGs (skipped under the headless display server).
## Success line: FREIGHT_CONTROLLER_TESTS checks=N failures=0 (checks=0 is a failure).

const World=preload("res://scripts/world.gd")
const SIZES:=[Vector2i(1024,640),Vector2i(1280,800)]
var app
var world:World
var actor:=""
var checks:=0
var failures:=0
var shots_dir:=""
var save_path:=""
var finished:=false
var size_tag:=""
var mine_region:="mine_4"

func _initialize()->void:
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):shots_dir=arg.trim_prefix("--shots=")
	create_timer(300.0).timeout.connect(func():
		print("FREIGHT_CONTROLLER_TESTS timeout checks=%d failures=%d"%[checks,failures])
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
	print("FREIGHT_CONTROLLER_TESTS checks=%d failures=%d"%[checks,failures])
	quit(1 if failures>0 or checks==0 else 0)

# ---------- small accessors ----------
func person()->Dictionary:
	return world.state.players[actor]

func inventory()->Dictionary:
	return person().inventory

func job()->Dictionary:
	var jobs:Dictionary=world.state.mine_freight.jobs
	return jobs.get(actor,{})

func route()->Dictionary:
	var routes:Dictionary=world.state.mine_auto_freight.routes
	return routes.get(actor,{})

func node(id:String)->Control:
	if app==null or not is_instance_valid(app.modal):return null
	return app.modal.find_child(id,true,false) as Control

func label_text(id:String)->String:
	var label:=node(id) as Label
	return label.text if label!=null else ""

func spin_value(id:String)->int:
	var spin:=node(id) as SpinBox
	return int(spin.value) if spin!=null else -1

func focus_name()->String:
	var focus:=root.gui_get_focus_owner()
	return String(focus.name) if focus!=null else ""

func layout()->String:
	return str(app.modal.get_meta("life_modal_layout","")) if is_instance_valid(app.modal) else ""

func snapshot_sync()->void:
	app.session._send_snapshot(1)
	await settle(5)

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
func pad_focus(target:String,max_taps:=24)->bool:
	var trail:Array=[focus_name()]
	var found:=focus_name()==target
	var from:=root.gui_get_focus_owner()
	var goal:=app.modal.find_child(target,true,false) as Control
	if not found and from!=null and goal!=null:
		var offset:=goal.get_global_rect().get_center()-from.get_global_rect().get_center()
		if absf(offset.y)<3.0 and absf(offset.x)>3.0:
			await tap(JOY_BUTTON_DPAD_RIGHT if offset.x>0 else JOY_BUTTON_DPAD_LEFT)
			trail.append(focus_name())
			found=focus_name()==target
		elif absf(offset.x)<3.0 and absf(offset.y)>3.0:
			await tap(JOY_BUTTON_DPAD_DOWN if offset.y>0 else JOY_BUTTON_DPAD_UP)
			trail.append(focus_name())
			found=focus_name()==target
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
				if focus is LineEdit:check(false,"pad focus landed on a LineEdit (%s) while seeking %s"%[now,target])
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

func press_a()->void:
	await tap(JOY_BUTTON_A)
	await settle(5)

func act(target:String)->bool:
	var reached:bool=await pad_focus(target)
	if not reached:return false
	await press_a()
	return true

# While the auto form is editable no D-pad direction may park focus in a SpinBox LineEdit.
func sweep_traps(tag:String)->void:
	if not (await pad_focus("AutoReservePlus")):return
	for direction in [JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_DPAD_UP]:
		for i in 10:
			await tap(direction)
			var focus:=root.gui_get_focus_owner()
			check(not (focus is LineEdit),"%s: no D-pad sweep lands on a LineEdit (focus %s)"%[tag,focus_name()])
			check(focus!=null and app.modal.is_ancestor_of(focus),"%s: focus stays inside the modal (%s)"%[tag,focus_name()])
	if await pad_focus("AutoBatchMinus"):
		await pad_focus("AutoBatchPlus")

func all_buttons_reachable_in_view(tag:String)->void:
	check(root.get_visible_rect().grow(1.0).encloses(app.modal.get_global_rect()),"%s: modal fits viewport"%tag)

# ---------- fixtures ----------
func seed_fixture()->bool:
	if is_instance_valid(app.modal):app._close_modal()
	await settle(3)
	var state:Dictionary=world.state
	if not check(state.regions.has(mine_region),"fixture: %s region exists"%mine_region):return false
	state.picnic=true
	state.board=true
	state.mine_depths={"unlocked":5,"ready":{},"pumped":24}
	state.mine_freight=World.MINE_FREIGHT.fresh()
	state.mine_auto_freight=World.MINE_AUTO_FREIGHT.fresh()
	var inv:Dictionary=inventory()
	inv["stone"]=10
	inv["copper_ore"]=40
	inv["gold_ore"]=6
	state.objects["41,35"]={"type":"private_chest","owner":actor,"items":{}}
	state.regions[mine_region].objects["26,24"]={"type":"private_chest","owner":actor,"items":{"copper_ore":20}}
	var p:Dictionary=person()
	p.region=mine_region
	p.x=float(World.MINE_FREIGHT.LOAD_CELL.x)+0.5
	p.y=float(World.MINE_FREIGHT.LOAD_CELL.y)+0.5
	await snapshot_sync()
	app._layout_preview()
	await settle(5)
	return true

func source_chest()->Dictionary:
	return world.state.regions[mine_region].objects["26,24"]

func home_chest()->Dictionary:
	return world.state.objects["41,35"]

# ---------- main ----------
func run()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	save_path=OS.get_environment("TEMP").path_join("freight-controller-%d.json"%OS.get_process_id())
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	root.add_child(app)
	await settle(3)
	if not check(app.session.host(0,"運礦手把旅人",save_path)==OK,"private session hosts"):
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
		mine_region="mine_4" if dims.x==1024 else "mine_5"
		root.size=dims
		await settle(5)
		var proceed:bool=await run_size()
		if not proceed:break
	await finish()

func run_size()->bool:
	var seeded:bool=await seed_fixture()
	if not seeded:return false
	var expected_inventory:Dictionary=inventory().duplicate(true)
	check(expected_inventory.get("copper_ore")==40 and expected_inventory.get("gold_ore")==6 and expected_inventory.get("stone")==10,"fixture inventory seeded")
	# 1. connect: A beside the service station
	check(not is_instance_valid(app.modal),"no modal before the first A")
	await press_a()
	if not check(is_instance_valid(app.modal) and app.modal.get_meta("mine_site","")=="service","A beside the service station opens the service modal"):return false
	if not (await act("MineFreight")):return false
	if not check(layout()=="mine_freight","MineFreight opens the manual freight layout"):return false
	all_buttons_reachable_in_view("manual-open")
	# 2. load
	if not (await act("Load_copper_ore")):return false
	expected_inventory["copper_ore"]=35
	check(inventory()==expected_inventory,"Load_copper_ore debits exactly five: %s"%inventory())
	check(job().get("items",{})=={"copper_ore":5},"manual job holds exactly five copper: %s"%job())
	if not (await act("LoadOne_gold_ore")):return false
	expected_inventory["gold_ore"]=5
	check(inventory()==expected_inventory,"LoadOne_gold_ore debits exactly one: %s"%inventory())
	check(job().get("items",{})=={"copper_ore":5,"gold_ore":1},"job items copper 5 gold 1: %s"%job())
	await settle(5)
	var restored:=root.gui_get_focus_owner() as Control
	check(restored!=null and restored is BaseButton and not (restored as BaseButton).disabled and restored.is_visible_in_tree() and app.modal.is_ancestor_of(restored),"focus is restored to a visible enabled control after the rebuild (%s)"%focus_name())
	if not (await act("Unload_gold_ore")):return false
	expected_inventory["gold_ore"]=6
	check(inventory()==expected_inventory,"Unload_gold_ore returns the gold: %s"%inventory())
	check(job().get("items",{})=={"copper_ore":5},"gold removed from the job: %s"%job())
	await shot("manual-loaded")
	# 3. send
	if not (await act("Target_41_35")):return false
	check(str(job().get("target",{}).get("cell",""))=="41,35","target cell is 41,35: %s"%job())
	if not (await act("FreightDispatch")):return false
	check(job().get("status")=="transit" and job().get("items",{})=={"copper_ore":5},"dispatch commits exactly five copper in transit: %s"%job())
	check(inventory()==expected_inventory,"dispatch leaves the bag untouched: %s"%inventory())
	await settle(5)
	await shot("manual-transit")
	world.step(60,true)
	await snapshot_sync()
	check(home_chest().items=={"copper_ore":5},"home chest receives exactly five copper: %s"%home_chest())
	check(inventory()==expected_inventory,"delivery leaves the bag untouched")
	# 4. switch to auto
	if not (await act("FreightAuto")):return false
	if not check(layout()=="auto_freight","FreightAuto opens the automatic layout"):return false
	all_buttons_reachable_in_view("auto-open")
	# 5. configure
	if not (await act("AutoOre_copper_ore")):return false
	var draft:Dictionary=app.modal.get_meta("auto_freight_draft",{})
	check(draft.get("item")=="copper_ore","copper ore selected in the draft: %s"%draft)
	if not (await act("AutoSourceNext")):return false
	for i in 4:
		if label_text("AutoSourceLabel").ends_with("26,24"):break
		if not (await act("AutoSourceNext")):return false
	check(label_text("AutoSourceLabel").ends_with("26,24"),"source label ends with 26,24: %s"%label_text("AutoSourceLabel"))
	if not (await act("AutoTargetNext")):return false
	for i in 4:
		if label_text("AutoTargetLabel")=="41,35":break
		if not (await act("AutoTargetNext")):return false
	check(label_text("AutoTargetLabel")=="41,35","target label is 41,35: %s"%label_text("AutoTargetLabel"))
	for i in 4:
		if not (await act("AutoReservePlus")):return false
		check(spin_value("AutoReserve")==i+1,"AutoReserve is %d after plus #%d (got %d)"%[i+1,i+1,spin_value("AutoReserve")])
	check(spin_value("AutoBatch")==8,"AutoBatch defaults to 8 (got %d)"%spin_value("AutoBatch"))
	if not (await act("AutoBatchMinus")):return false
	check(spin_value("AutoBatch")==7,"AutoBatch is 7 after minus (got %d)"%spin_value("AutoBatch"))
	if not (await act("AutoBatchPlus")):return false
	check(spin_value("AutoBatch")==8,"AutoBatch is 8 after plus (got %d)"%spin_value("AutoBatch"))
	check(spin_value("AutoReserve")==4,"AutoReserve still 4")
	var hint:=app.modal.find_child("AutoFreightHint",true,false) as Control
	check(hint!=null and in_view(hint),"125% text shows the route hint without scrolling")
	await shot("auto-config")
	# 6. pad trap check while editable
	await sweep_traps("auto-editable")
	if not (await act("AutoSave")):return false
	var saved:Dictionary=route()
	check(saved.get("item")=="copper_ore" and int(saved.get("reserve",-1))==4 and int(saved.get("batch",-1))==8,"saved route item/reserve/batch: %s"%saved)
	check(saved.get("source",{}).get("cell")=="26,24" and saved.get("target",{}).get("cell")=="41,35","saved route source/target cells: %s"%saved)
	check(saved.get("enabled",true)==false,"saved route starts disabled")
	if not (await act("AutoToggle")):return false
	check(route().get("enabled",false)==true,"AutoToggle enables the route: %s"%route())
	# A delivered manual job does not block auto jobs (status() only blocks transit/draft/held).
	World.MINE_AUTO_FREIGHT.step(world.state)
	await snapshot_sync()
	check(job().get("status")=="transit" and job().get("items",{})=={"copper_ore":8},"auto job in transit with eight copper: %s"%job())
	check(source_chest().items=={"copper_ore":12},"source chest keeps 12 copper: %s"%source_chest())
	check(home_chest().items=={"copper_ore":5},"home chest unchanged until delivery: %s"%home_chest())
	check(inventory()==expected_inventory,"auto freight never touches the bag: %s"%inventory())
	await shot("auto-active")
	# 7. return and close
	if not (await act("AutoManual")):return false
	check(layout()=="mine_freight","AutoManual returns to the manual layout")
	var before_inventory:Dictionary=inventory().duplicate(true)
	var before_jobs:Dictionary=world.state.mine_freight.jobs.duplicate(true)
	var before_routes:Dictionary=world.state.mine_auto_freight.routes.duplicate(true)
	await tap(JOY_BUTTON_B)
	await settle(5)
	check(not is_instance_valid(app.modal),"B closes the freight modal")
	check(inventory()==before_inventory,"B leaves the inventory unchanged")
	check(world.state.mine_freight.jobs==before_jobs,"B leaves the freight jobs unchanged")
	check(world.state.mine_auto_freight.routes==before_routes,"B leaves the auto routes unchanged")
	return true
