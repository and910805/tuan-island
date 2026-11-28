extends SceneTree
## T074/T072: controller (pad) ordinary home workflow for blueprints (contract:
## work/claude-agents/blueprint-controller-flow/contract.md, section "Test").
##
## Real main.tscn in village-art preview mode, REAL Session host, REAL isolated World entered through
## Session._attach_registered(1) (same harness as test_blueprint_client_ui.gd). Player steps are driven ONLY by
## InputEventJoypadButton / InputEventJoypadMotion pushed to the root viewport (plus one mouse click and one Esc
## key for the unchanged-input spot checks). Labelled FIXTURE steps (not player input): world seeding / teleport,
## choose()/begin_capture() where a case is not about reaching that mode, the SIMULATED submitting/unknown states,
## and the injected blueprint clock. Main's _process (OS cursor polling) is disabled; the blueprint frame method is
## driven explicitly with a point far outside the world, so only the controller aim can move the origin.
## Library / pending / world files live in one per-run user:// directory that is removed at the end.
## Missing nodes / APIs / vars are counted failures, never skips.
##
## Run: godot --path game --script res://tests/test_blueprint_controller_flow.gd -- --profile=isolated-regression
## Optional: --qa-output=<ABS DIR> saves PNGs.

const World=preload("res://scripts/world.gd")
const Library=preload("res://scripts/blueprint_library.gd")
const REGIONS=preload("res://scripts/regions.gd")
const EXTENTS:=[Vector2i(1024,640),Vector2i(1280,800)]
const LAYOUT:="blueprint_folio"
const FOLIO_MAX:=Vector2(900,560)
const T:="tok-flow-tester-SECRET-blueprint"
const B:="tok-flow-neighbour-SECRET-bp"
const PARK:=World.SPAWN
const NODE_CAP:=6000
const FAR_POINT:=Vector2(-4000,-4000)
const DIR_PREFIX:="user://test-blueprint-controller-flow-"

class Ticks extends RefCounted:
	var ms:int=7000000
	func now() -> int:return ms

var checks:=0
var failures:=0
var finished:=false
var app
var w
var ctrl
var dir:=""
var lib:=""
var scope:=""
var tag:=""
var bclock:Ticks
var qa_dir:=""
var src:=Vector2i(-1,-1)
var site1:=Vector2i(-1,-1)
var site2:=Vector2i(-1,-1)
var own:=""
var default_library:=""
var mouse_point:=FAR_POINT

func _initialize() -> void:
	create_timer(170.0).timeout.connect(func():
		if finished:return
		failures+=1
		print("BLUEPRINT_CONTROLLER_FLOW watchdog expired at checks=%d failures=%d"%[checks,failures])
		quit(2))
	call_deferred("run")

func expect(value:bool,message:String) -> bool:
	checks+=1
	if not value:
		failures+=1
		push_error("FAIL "+message+" ["+tag+"]")
		print("FAIL "+message+" ["+tag+"]")
	return value

# ------------------------------------------------------------- tree helpers --

func descendants(node:Node,cap:int=NODE_CAP) -> Array[Node]:
	var result:Array[Node]=[]
	if node==null:return result
	var queue:Array[Node]=[node]
	var head:=0
	while head<queue.size() and result.size()<cap:
		var current:Node=queue[head]
		head+=1
		for child in current.get_children():
			result.append(child)
			queue.append(child)
			if result.size()>=cap:break
	return result

func strip() -> Control:
	var node=app.get("blueprint_strip")
	return node as Control if node is Control else null

func layout() -> String:
	return str(app.modal.get_meta("life_modal_layout","")) if is_instance_valid(app.modal) else ""

## Named control inside `scope_node`; null when missing OR not visible in the tree.
func ctl(node_name:String,scope_node:Node) -> Control:
	if scope_node==null:return null
	var hit:=scope_node.find_child(node_name,true,false) as Control
	if hit!=null and hit.is_visible_in_tree():return hit
	return null

func focus_node() -> Control:
	return root.gui_get_focus_owner()

func focus_name() -> String:
	var holder:=root.gui_get_focus_owner()
	return str(holder.name) if holder!=null else ""

func in_modal() -> bool:
	var holder:=root.gui_get_focus_owner()
	return holder!=null and is_instance_valid(app.modal) and app.modal.is_ancestor_of(holder)

func armed() -> String:
	if not ("blueprint_pad_armed" in app):return "<missing>"
	return str(app.get("blueprint_pad_armed"))

func armed_set() -> bool:
	var a:=armed()
	return a!="" and a!="<missing>"

func in_view(c:Control) -> bool:
	return root.get_visible_rect().grow(0.5).encloses(c.get_global_rect())

func unclipped(c:Control) -> bool:
	var ancestor:=c.get_parent()
	while ancestor!=null:
		if ancestor is Control and ancestor.clip_contents:
			if not ancestor.get_global_rect().grow(0.5).encloses(c.get_global_rect()):return false
		ancestor=ancestor.get_parent()
	return true

# ---------------------------------------------------------------- fixture --

func settle(frames:int=3) -> void:
	for i in frames:await process_frame
	if is_instance_valid(app) and app.playing:
		app._refresh_hud()
		# Main._process is disabled; drive the blueprint frame method with a point outside the world.
		app._blueprint_process(mouse_point)
		app._blueprint_sync()

func wait(seconds:float) -> void:
	await create_timer(seconds).timeout
	await settle(2)

func wait_for(cond:Callable,frames:int=150) -> bool:
	for i in frames:
		if cond.call():return true
		await process_frame
	var ok:bool=cond.call()
	await settle(2)
	return ok

func tick() -> void:
	bclock.ms+=2000

func pending_path() -> String:
	return lib+".pending-"+scope.sha256_text().left(16)+".json"

func clear_cell(c:Vector2i) -> bool:
	if not w.is_land(c) or w.water(c) or w.protected(c) or w.blocked(c) or w.resource(c)!="":return false
	var k:=World.key(c)
	for f in ["objects","ground","roofs","crops","forest"]:
		if w.state[f].has(k):return false
	return true

func site_ok(o:Vector2i,size:Vector2i) -> bool:
	for y in range(o.y,o.y+size.y):
		if not clear_cell(Vector2i(o.x-1,y)):return false
		for x in range(o.x,o.x+size.x):
			if not clear_cell(Vector2i(x,y)):return false
	return true

func zone(o:Vector2i,size:Vector2i) -> Rect2i:
	return Rect2i(o-Vector2i(4,4),size+Vector2i(8,8))

func find_site(size:Vector2i,avoid:Array) -> Vector2i:
	for oy in range(4,REGIONS.SIZE.y-size.y-4):
		for ox in range(5,REGIONS.SIZE.x-size.x-4):
			var o:=Vector2i(ox,oy)
			var z:=zone(o,size)
			if z.has_point(Vector2i(PARK)):continue
			var hit:=false
			for r in avoid:
				if z.intersects(r):
					hit=true
					break
			if not hit and site_ok(o,size):return o
	expect(false,"found a naturally clear %s site"%size)
	return Vector2i(-1,-1)

func setup_world() -> void:
	w=World.new()
	w.save_path=dir+"/world.json"
	w.add_player(T,"島民")
	w.add_player(B,"鄰居")
	w.state.players[T].inventory={"wood":400,"stone":160,"fiber":200}
	src=find_site(Vector2i(2,2),[])
	site1=find_site(Vector2i(3,3),[zone(src,Vector2i(2,2))])
	site2=find_site(Vector2i(3,3),[zone(src,Vector2i(2,2)),zone(site1,Vector2i(3,3))])
	if src.x>=0:
		for y in 2:
			for x in 2:w.state.ground[World.key(src+Vector2i(x,y))]={"type":"floor","owner":T,"items":{}}
		w.state.objects[World.key(src+Vector2i(1,0))]={"type":"bench","owner":T,"items":{}}
		w.state.roofs[World.key(src+Vector2i(0,1))]={"type":"roof","owner":T,"auto":true,"items":{}}
	w.state.players[T].x=float(src.x)-0.5
	w.state.players[T].y=float(src.y)+0.5
	expect(w.save(),"isolated fixture world saved")

func pose_cell(c:Vector2i) -> void:
	var person:Dictionary=w.state.players[T]
	person.x=float(c.x)+0.5
	person.y=float(c.y)+0.5
	app.session._send_snapshot(1)
	await wait(0.3)

func set_bag(values:Dictionary) -> void:
	for k in values:w.state.players[T].inventory[k]=values[k]
	app.session._send_snapshot(1)
	await settle()

func wipe_site(o:Vector2i) -> void:
	for y in range(o.y-1,o.y+4):
		for x in range(o.x-1,o.x+4):
			var k:=World.key(Vector2i(x,y))
			for f in ["objects","ground","roofs","crops"]:
				if w.state[f] is Dictionary:(w.state[f] as Dictionary).erase(k)

## World signature: ground, objects, roofs, crops, inventory, coins.
func world_sig() -> String:
	var p:Dictionary=w.state.players[T]
	return var_to_str([w.state.ground,w.state.objects,w.state.roofs,w.state.crops,p.inventory,p.get("coins",0)])

func bag_sig() -> String:
	var p:Dictionary=w.state.players[T]
	return var_to_str([p.inventory,p.get("coins",0)])

func floors_at(o:Vector2i) -> bool:
	for y in 2:
		for x in 2:
			var g=w.state.ground.get(World.key(o+Vector2i(x,y)))
			if not (g is Dictionary and g.get("type")=="floor" and g.get("owner")==T):return false
	return true

func bench_in(o:Vector2i) -> bool:
	for y in 2:
		for x in 2:
			var b=w.state.objects.get(World.key(o+Vector2i(x,y)))
			if b is Dictionary and b.get("type")=="bench" and b.get("owner")==T:return true
	return false

func cell_screen(c:Vector2i) -> Vector2:
	var view=app.view
	return ((Vector2(c)+Vector2(0.5,0.5))*32.0-view.camera)*view.view_zoom()

# -------------------------------------------------------------------- input --

func tap(button:JoyButton,advance:bool=false) -> void:
	if advance:tick()
	mouse_point=FAR_POINT
	if is_instance_valid(app):app.set("action_clock",0.0)
	for pressed in [true,false]:
		var event:=InputEventJoypadButton.new()
		event.button_index=button
		event.pressed=pressed
		event.pressure=1.0 if pressed else 0.0
		root.push_input(event)
	await settle()

func stick(x:float,y:float) -> void:
	mouse_point=FAR_POINT
	var ex:=InputEventJoypadMotion.new()
	ex.axis=JOY_AXIS_LEFT_X
	ex.axis_value=x
	root.push_input(ex)
	var ey:=InputEventJoypadMotion.new()
	ey.axis=JOY_AXIS_LEFT_Y
	ey.axis_value=y
	root.push_input(ey)
	await settle(2)

## Left-stick deflect + release: turns controller navigation back on after a key / mouse event.
func wake() -> void:
	await stick(0.6,0.0)
	await stick(0.0,0.0)

func key(code:Key) -> void:
	for pressed in [true,false]:
		var e:=InputEventKey.new()
		e.keycode=code
		e.physical_keycode=code
		e.pressed=pressed
		root.push_input(e)
	await settle()

func click_at(p:Vector2) -> void:
	for pressed in [true,false]:
		var e:=InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.pressed=pressed
		e.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
		e.position=p
		e.global_position=p
		root.push_input(e)
		await settle(2)

func mouse_aim(c:Vector2i) -> Vector2:
	var p:=cell_screen(c)
	var e:=InputEventMouseMotion.new()
	e.position=p
	e.global_position=p
	root.push_input(e)
	mouse_point=p
	app._blueprint_process(p)
	return p

## D-pad until controller_offset == want (bounded). Reading state only.
func aim_to(want:Vector2i) -> bool:
	for i in 10:
		var cur:Vector2i=app.controller_offset
		if cur==want:break
		var b:JoyButton=JOY_BUTTON_DPAD_DOWN
		if cur.x<want.x:b=JOY_BUTTON_DPAD_RIGHT
		elif cur.x>want.x:b=JOY_BUTTON_DPAD_LEFT
		elif cur.y>want.y:b=JOY_BUTTON_DPAD_UP
		await tap(b)
	var done:Vector2i=app.controller_offset
	return done==want

## D-pad focus search for a control name; bounded by `limit` presses, each direction until focus stops moving.
## Plans a path over the engine's own focus graph (find_valid_focus_neighbor), then
## walks it with REAL D-pad presses, checking each hop. `limit` caps the presses.
func reach(wanted:String,limit:int=16) -> bool:
	if focus_name()==wanted:return true
	if root.gui_get_focus_owner()==null:await tap(JOY_BUTTON_DPAD_DOWN)
	var start:=root.gui_get_focus_owner()
	if start==null:return false
	var sides:={JOY_BUTTON_DPAD_UP:SIDE_TOP,JOY_BUTTON_DPAD_DOWN:SIDE_BOTTOM,JOY_BUTTON_DPAD_LEFT:SIDE_LEFT,JOY_BUTTON_DPAD_RIGHT:SIDE_RIGHT}
	var came:={start:[]}
	var queue:Array[Control]=[start]
	var goal:Control=null
	while not queue.is_empty() and goal==null:
		var at:Control=queue.pop_front()
		if str(at.name)==wanted:
			goal=at
			break
		for button in sides:
			var next:Control=at.find_valid_focus_neighbor(sides[button])
			if next==null or came.has(next):continue
			var path:Array=(came[at] as Array).duplicate()
			path.append(button)
			came[next]=path
			queue.append(next)
	if goal==null:return false
	var steps:Array=came[goal]
	if steps.size()>limit:return false
	for button in steps:await tap(button)
	return focus_name()==wanted

func quoted_ok() -> bool:
	var got:bool=await wait_for(func():return not ctrl.quote_waiting and not (ctrl.quote as Dictionary).is_empty())
	return got and (ctrl.quote as Dictionary).get("ok")==true

func idle_reset() -> void:
	if is_instance_valid(app.modal):
		app._close_modal()
		await settle()
	if ctrl.mode!="idle" and ctrl.mode!="submitting" and ctrl.mode!="unknown":
		ctrl.cancel()
	await settle()

func reset_pass() -> void:
	await idle_reset()
	for e in (ctrl.entries as Array).duplicate():ctrl.delete_entry(str(e.id))
	wipe_site(site1)
	wipe_site(site2)
	app.set("controller_offset",Vector2i.DOWN)
	await set_bag({"wood":400,"stone":160,"fiber":200})
	await wake()

func first_id() -> String:
	var list:=ctrl.entries as Array
	return str((list[0] as Dictionary).id) if not list.is_empty() else ""

# -------------------------------------------------------------------- run --

func run() -> void:
	dir=DIR_PREFIX+"%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	var made:=DirAccess.make_dir_recursive_absolute(dir)==OK
	expect(made,"isolated test directory created")
	if not made:
		await finish()
		return
	lib=dir+"/library.json"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--qa-output="):qa_dir=a.trim_prefix("--qa-output=")
	app=load("res://main.tscn").instantiate()
	app.village_art_preview=true
	app.settings_path=dir+"/settings.cfg"
	root.add_child(app)
	app.set_process(false)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=EXTENTS[0]
	bclock=Ticks.new()
	var session=app.session
	session.set_physics_process(false)
	session.set("blueprint_clock",Callable(bclock,"now"))
	session.profile={"token":"flow-isolated-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()]}
	default_library="user://blueprints-%s.json"%str(session.profile.token).sha256_text().left(16)
	setup_world()
	session.world=w
	session._attach_registered(1,T)
	await settle(6)
	own=T.sha256_text().left(16)
	expect(app.playing and not app.menu.visible and app.hud.visible,"entered through Session.connected_world -> Main._entered")
	ctrl=app.get("blueprints")
	var wired:bool=ctrl is Node and ctrl.has_method("setup") and app.get("blueprint_overlay") is Node2D and strip()!=null
	expect(wired,"Main created blueprints / blueprint_overlay / blueprint_strip")
	expect("blueprint_pad_armed" in app,"Main declares the blueprint_pad_armed var")
	if not wired or src.x<0 or site1.x<0 or site2.x<0:
		expect(false,"controller flow cannot continue (wiring or fixture sites missing)")
		await finish()
		return
	scope=str(app.call("_blueprint_scope")) if app.has_method("_blueprint_scope") else ""
	if scope.is_empty():scope="host:flow-test"
	ctrl.call("dispose")
	ctrl.call("setup",session,lib,scope)
	await settle()
	expect((ctrl.entries as Array).is_empty() and str(ctrl.library_error)=="" and ctrl.mode=="idle","controller re-pointed to the isolated library")
	if app.has_method("_controller_connection_changed"):app._controller_connection_changed(0,true)
	app.sound.preferred_text_scale=3  # TEXT_SCALE_FACTORS[3] == 1.25
	app._apply_font_scale_tree()
	expect(app.font_scale_factor()==1.25,"text scale is 125%")
	for extent in EXTENTS:
		root.size=extent
		tag="%dx%d"%[extent.x,extent.y]
		await settle(4)
		await reset_pass()
		await case_book()
		await case_capture()
		await case_place(site1)
		await case_pending(site2)
		wipe_site(site1)
		await case_cancel(site1)
		wipe_site(site1)
		await case_modal(site1)
		wipe_site(site1)
		await case_defect(site1)
		wipe_site(site1)
		await case_layout(site1)
		wipe_site(site1)
		await case_mouse(site1)
	app.sound.preferred_text_scale=1
	await finish()

# --------------------------------------------------------------------- cases --

## Case 1: Y -> build folio; D-pad to BlueprintBook (<= 40 presses); A -> blueprint folio; focus inside.
func case_book() -> void:
	var label:="1 book"
	await idle_reset()
	await pose_cell(Vector2i(src.x-1,src.y))
	await wake()
	await tap(JOY_BUTTON_Y)
	var build_open:=expect(layout()=="build_folio","%s: pad Y opens the build folio (layout=%s)"%[label,layout()])
	if not build_open:
		app._build_menu()
		await settle()
	var found:=await reach("BlueprintBook",40)
	expect(found,"%s: D-pad reaches BlueprintBook within 40 presses (focus=%s)"%[label,focus_name()])
	if found:await tap(JOY_BUTTON_A)
	var opened:=expect(layout()==LAYOUT,"%s: A on BlueprintBook opens the blueprint folio (layout=%s)"%[label,layout()])
	if opened:expect(in_modal(),"%s: focus owner is inside the folio (%s)"%[label,focus_name()])
	else:
		app._blueprint_menu()
		await settle()

## Case 2: capture by pad (D-pad + X X), save with A, library gets 新藍圖, world untouched.
func case_capture() -> void:
	var label:="2 capture"
	if layout()!=LAYOUT:
		app._blueprint_menu()
		await settle()
	var counter0:=int(app.session.counter)
	var sig0:=world_sig()
	var at_capture:=await reach("BlueprintCapture",16)
	expect(at_capture,"%s: D-pad reaches BlueprintCapture (focus=%s)"%[label,focus_name()])
	if at_capture:await tap(JOY_BUTTON_A)
	expect(app.modal==null and ctrl.mode=="capture","%s: A starts capture mode and closes the folio (mode=%s)"%[label,ctrl.mode])
	if ctrl.mode!="capture":
		ctrl.begin_capture()
		await settle()
	var aimed:=await aim_to(Vector2i(1,0))
	expect(aimed and app._controller_target()==src,"%s: D-pad aims at the first corner"%label)
	await tap(JOY_BUTTON_X)
	expect(app.capture_drag==true and app.capture_start==src,"%s: first X starts the corner at the aim cell"%label)
	await stick(0.6,0.0)
	await stick(0.0,0.0)
	expect(ctrl.mode=="capture" and app.capture_drag==true and (ctrl.captured as Dictionary).is_empty(),"%s: stick input leaves the started corner alone"%label)
	aimed=await aim_to(Vector2i(2,1))
	expect(aimed and app._controller_target()==src+Vector2i(1,1),"%s: D-pad aims at the opposite corner"%label)
	var overlay=app.get("blueprint_overlay")
	expect(overlay!=null and overlay.capture_visible==true and overlay.capture_rect==Rect2i(src,Vector2i(2,2)),"%s: preview rectangle follows the aim"%label)
	await tap(JOY_BUTTON_X)
	await wait_for(func():return layout()==LAYOUT,60)
	var cap=ctrl.captured
	expect(cap is Dictionary and not (cap as Dictionary).is_empty() and int(cap.get("width",0))==2 and int(cap.get("height",0))==2,"%s: second X captured the 2x2 layout"%label)
	expect(layout()==LAYOUT and app.capture_drag==false,"%s: capture opens the folio and clears the corner"%label)
	expect(focus_name()=="BlueprintPrimary","%s: focus lands on BlueprintPrimary (%s)"%[label,focus_name()])
	expect(int(app.session.counter)==counter0 and world_sig()==sig0,"%s: capturing never changes the world"%label)
	await tap(JOY_BUTTON_A)
	var disk:=Library.load_library(lib,World.BUILD,World.NAMES)
	var entries_ok:bool=disk.get("ok")==true and (disk.entries as Array).size()==1 and str(disk.entries[0].design.name)=="新藍圖"
	expect(entries_ok and (ctrl.entries as Array).size()==1,"%s: A on the primary button saved one entry named 新藍圖"%label)
	expect(world_sig()==sig0,"%s: saving leaves objects / ground / inventory / coins unchanged"%label)
	expect(layout()==LAYOUT and focus_name()=="BlueprintPrimary","%s: focus stays on BlueprintPrimary after saving (%s)"%[label,focus_name()])

## Case 3: pocket / primary focus, placing, D-pad bounded origin, RB rotate, X lock + quote, two-step A confirm.
func case_place(site:Vector2i) -> void:
	var label:="3 place"
	var pc:=Vector2i(site.x,site.y+1)
	var target:=pc+Vector2i(1,0)
	await idle_reset()
	await pose_cell(pc)
	await set_bag({"wood":400,"stone":160,"fiber":200})
	app._blueprint_menu()
	await settle()
	expect(layout()==LAYOUT,"%s: folio reopened"%label)
	expect(await reach("BlueprintPocket0",12),"%s: D-pad focus reaches the saved pocket (%s)"%[label,focus_name()])
	expect(await reach("BlueprintPrimary",12),"%s: D-pad focus reaches BlueprintPrimary (%s)"%[label,focus_name()])
	await tap(JOY_BUTTON_A)
	expect(app.modal==null and ctrl.mode=="placing" and ctrl.locked==false,"%s: A on the primary button enters placing (mode=%s)"%[label,ctrl.mode])
	if ctrl.mode!="placing":
		ctrl.choose(first_id())
		await settle()
	# D-pad moves the origin, bounded to +-2 around the player.
	for i in 6:await tap(JOY_BUTTON_DPAD_RIGHT)
	var off:Vector2i=app.controller_offset
	expect(off.x==2 and absi(off.y)<=2,"%s: controller offset is clamped to +-2 (%s)"%[label,off])
	expect(absi(ctrl.origin.x-pc.x)<=2 and absi(ctrl.origin.y-pc.y)<=2,"%s: origin stays within 2 cells of the player (%s vs %s)"%[label,ctrl.origin,pc])
	expect(await aim_to(Vector2i(1,0)) and ctrl.origin==target,"%s: origin follows the D-pad aim (%s)"%[label,ctrl.origin])
	await stick(0.6,0.0)
	await stick(0.0,0.0)
	expect(ctrl.mode=="placing" and ctrl.locked==false and ctrl.origin==target,"%s: stick input does not pin or cancel"%label)
	await tap(JOY_BUTTON_RIGHT_SHOULDER)
	expect(int(ctrl.turns)==1,"%s: RB rotates once (turns=%d)"%[label,int(ctrl.turns)])
	var inv0:=bag_sig()
	await tap(JOY_BUTTON_X,true)
	expect(ctrl.locked==true and ctrl.origin==target,"%s: X pins the origin at the aim"%label)
	expect(await quoted_ok(),"%s: quote ok after X (%s)"%[label,str((ctrl.quote as Dictionary).get("message",""))])
	await settle()
	# ONE A: arm only.
	await tap(JOY_BUTTON_A)
	var confirm_btn:=ctl("BlueprintConfirm",strip())
	expect(ctrl.mode=="placing" and bag_sig()==inv0 and not floors_at(target),"%s: first A submits nothing"%label)
	expect(armed_set(),"%s: first A arms the confirmation (armed=%s)"%[label,armed()])
	expect(confirm_btn!=null and focus_node()==confirm_btn,"%s: first A moves focus to BlueprintConfirm"%label)
	# RB after arming invalidates; next A must not submit.
	await tap(JOY_BUTTON_RIGHT_SHOULDER)
	expect(int(ctrl.turns)==2 and (ctrl.quote as Dictionary).get("ok")!=true,"%s: RB after arming invalidates the quote (turns=%d)"%[label,int(ctrl.turns)])
	await tap(JOY_BUTTON_A,true)
	expect(ctrl.mode=="placing" and bag_sig()==inv0 and not floors_at(target),"%s: A after rotation does not submit"%label)
	# X re-lock + quote, then A, A builds.
	await tap(JOY_BUTTON_X,true)
	expect(ctrl.locked==true and ctrl.origin==target,"%s: X re-locks the origin"%label)
	expect(await quoted_ok(),"%s: fresh quote ok after re-lock"%label)
	var direct:Dictionary=w.quote_blueprint(T,ctrl.draft,ctrl.origin,int(ctrl.turns))
	var cost:Dictionary=direct.get("cost",{})
	expect(direct.get("ok")==true and not cost.is_empty(),"%s: authoritative quote for the final request is ok"%label)
	var bag:Dictionary=(w.state.players[T].inventory as Dictionary).duplicate()
	await tap(JOY_BUTTON_A,true)
	expect(ctrl.mode=="placing" and bag_sig()==inv0 and armed_set(),"%s: first A after re-lock only arms"%label)
	await tap(JOY_BUTTON_A,true)
	var left:bool=await wait_for(func():return ctrl.mode!="placing",180)
	await settle(4)
	expect(left and ctrl.mode=="idle","%s: second A leaves placing (mode=%s)"%[label,ctrl.mode])
	expect(floors_at(target) and bench_in(target),"%s: the real World received the floors and bench"%label)
	var charged:=true
	for item in cost:
		if int(w.state.players[T].inventory.get(item,0))!=int(bag.get(item,0))-int(cost[item]):charged=false
	expect(charged,"%s: materials deducted exactly once"%label)
	expect(armed()=="","%s: armed state cleared after the build (%s)"%[label,armed()])

## Case 4: pending safety (submitting / unknown are explicitly SIMULATED).
func pending_keys(label:String,expect_armed:String) -> void:
	var counter0:=int(app.session.counter)
	var sig0:=world_sig()
	var mode0:String=ctrl.mode
	var nonce0:=str((ctrl.pending as Dictionary).get("nonce",""))
	var cell0:Vector2i=app._controller_target()
	var ground0=w.state.ground.get(World.key(cell0))
	var names:=["X","RB","LB","R3","A"]
	var buttons:Array[JoyButton]=[JOY_BUTTON_X,JOY_BUTTON_RIGHT_SHOULDER,JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_STICK,JOY_BUTTON_A]
	for i in buttons.size():
		await tap(buttons[i])
		expect(int(app.session.counter)==counter0,"%s: %s sends nothing new"%[label,names[i]])
		expect(ctrl.mode==mode0 and str((ctrl.pending as Dictionary).get("nonce",""))==nonce0,"%s: %s leaves mode / pending nonce alone"%[label,names[i]])
		expect(world_sig()==sig0 and w.state.ground.get(World.key(cell0))==ground0,"%s: %s causes no ordinary tool action"%[label,names[i]])
	expect(armed()==expect_armed,"%s: armed state is '%s' (got '%s')"%[label,expect_armed,armed()])

func case_pending(site:Vector2i) -> void:
	var label:="4 pending"
	await idle_reset()
	if not expect(not (ctrl.entries as Array).is_empty(),"%s: fixture library has the saved entry"%label):return
	var pc:=Vector2i(site.x,site.y+1)
	await key(KEY_1)
	expect(str(app.selected)=="hoe","%s: fixture selects the hoe tool"%label)
	await pose_cell(pc)
	await wake()
	expect(await aim_to(Vector2i(1,0)),"%s: aim parked on clear ground"%label)
	var design:Dictionary=(ctrl.entries[0] as Dictionary).design
	# SIMULATED submitting: no real in-flight transaction exists in the isolated host.
	ctrl.set("mode","submitting")
	ctrl.set("_submit_ms",bclock.now())
	ctrl.changed.emit()
	await settle()
	expect(ctrl.busy() and ctrl.mode=="submitting","%s: simulated submitting state is busy"%label)
	await pending_keys(label+" submitting","")
	ctrl.set("mode","idle")
	ctrl.changed.emit()
	await settle()
	# SIMULATED unknown: a pending record as if the reply was lost.
	var direct:Dictionary=w.quote_blueprint(T,design,site+Vector2i(0,0),0)
	expect(direct.get("ok")==true,"%s: fixture site quotes ok: %s"%[label,str(direct.get("message"))])
	var nonce:=Crypto.new().generate_random_bytes(16).hex_encode()
	var record:={"version":1,"scope":scope,"actor":own,"nonce":nonce,"design":design,"origin":{"x":site.x,"y":site.y},
		"turns":0,"hash":str(direct.get("hash","")),"region":"home","epoch":int(w.state.players[T].get("travel_epoch",0))}
	var f:=FileAccess.open(pending_path(),FileAccess.WRITE)
	if not expect(f!=null,"%s: simulated pending record written"%label):return
	f.store_string(JSON.stringify(record))
	f.close()
	ctrl.call("dispose")
	ctrl.call("setup",app.session,lib,scope)
	app._blueprint_sync()
	await settle()
	expect(ctrl.mode=="unknown" and str((ctrl.pending as Dictionary).get("nonce",""))==nonce,"%s: simulated record restores the unknown state"%label)
	await pending_keys(label+" unknown","retry|"+nonce)
	var retry_btn:=ctl("BlueprintRetry",strip())
	expect(retry_btn!=null and focus_node()==retry_btn,"%s: first A focuses BlueprintRetry"%label)
	await tap(JOY_BUTTON_A,true)
	var cleared:bool=await wait_for(func():return ctrl.mode=="idle",180)
	await settle(4)
	expect(cleared and floors_at(site),"%s: second A retries with the same nonce and the world builds it"%label)
	expect(w.state.players[T].receipts.has("blueprint:"+nonce),"%s: receipt stored under the same nonce"%label)
	expect(armed()=="","%s: armed state cleared after the retry"%label)

## Case 5: cancel / rollback by B.
func case_cancel(site:Vector2i) -> void:
	var label:="5 cancel"
	await idle_reset()
	var pc:=Vector2i(site.x,site.y+1)
	var target:=pc+Vector2i(1,0)
	await pose_cell(pc)
	await set_bag({"wood":400,"stone":160,"fiber":200})
	await wake()
	expect(ctrl.choose(first_id()),"%s: fixture enters placing"%label)
	await settle()
	expect(await aim_to(Vector2i(1,0)) and ctrl.origin==target,"%s: aimed at the site"%label)
	await tap(JOY_BUTTON_X,true)
	expect(await quoted_ok(),"%s: quote ok"%label)
	await tap(JOY_BUTTON_A)
	expect(armed_set(),"%s: armed before cancelling"%label)
	var inv0:=bag_sig()
	var sig0:=world_sig()
	await tap(JOY_BUTTON_B)
	expect(ctrl.mode=="idle","%s: B leaves placing (mode=%s)"%[label,ctrl.mode])
	expect(not floors_at(target) and bag_sig()==inv0 and world_sig()==sig0,"%s: nothing built, inventory unchanged"%label)
	expect(armed()=="","%s: armed state cleared by B (%s)"%[label,armed()])
	# Capture: first B drops the corner, second B leaves capture.
	ctrl.begin_capture()
	await settle()
	expect(await aim_to(Vector2i(1,0)),"%s: capture aim set"%label)
	await tap(JOY_BUTTON_X)
	expect(app.capture_drag==true,"%s: first X starts a corner"%label)
	await tap(JOY_BUTTON_B)
	expect(ctrl.mode=="capture" and app.capture_drag==false,"%s: first B drops the corner but stays in capture (mode=%s)"%[label,ctrl.mode])
	await tap(JOY_BUTTON_B)
	expect(ctrl.mode=="idle","%s: second B leaves capture (mode=%s)"%[label,ctrl.mode])
	expect(world_sig()==sig0,"%s: capture cancel changes nothing"%label)

## Case 6: modal safety.
func case_modal(site:Vector2i) -> void:
	var label:="6 modal"
	await idle_reset()
	var pc:=Vector2i(site.x,site.y+1)
	var target:=pc+Vector2i(1,0)
	await pose_cell(pc)
	await set_bag({"wood":400,"stone":160,"fiber":200})
	await wake()
	expect(ctrl.choose(first_id()),"%s: fixture enters placing"%label)
	ctrl.pin_origin(target)
	tick()
	expect(await quoted_ok(),"%s: fixture locked with an ok quote"%label)
	var counter0:=int(app.session.counter)
	var sig0:=world_sig()
	# Build menu open, no focus: A must not confirm.
	app._build_menu()
	await settle()
	root.gui_release_focus()
	await tap(JOY_BUTTON_A,true)
	expect(ctrl.mode=="placing" and int(app.session.counter)==counter0 and world_sig()==sig0 and not floors_at(target),"%s: A in the Build menu never confirms"%label)
	app._close_modal()
	await settle()
	# Folio open: A acts only on the focused folio button, never on confirm.
	if ctrl.mode!="placing" or not ctrl.locked:
		ctrl.choose(first_id())
		ctrl.pin_origin(target)
		tick()
		await quoted_ok()
	app._blueprint_menu()
	await settle()
	await tap(JOY_BUTTON_A,true)
	expect(ctrl.mode=="placing" and int(app.session.counter)==counter0 and world_sig()==sig0 and not floors_at(target),"%s: A in the folio never confirms (mode=%s)"%[label,ctrl.mode])
	await idle_reset()

## Case 7: baseline defect regression, X never performs an ordinary tool action.
func case_defect(site:Vector2i) -> void:
	var label:="7 no tool action"
	await idle_reset()
	var pc:=Vector2i(site.x,site.y+1)
	var target:=pc+Vector2i(1,0)
	await key(KEY_1)
	expect(str(app.selected)=="hoe","%s: hoe tool selected"%label)
	await pose_cell(pc)
	await wake()
	expect(ctrl.choose(first_id()),"%s: fixture enters placing"%label)
	await settle()
	expect(await aim_to(Vector2i(1,0)),"%s: aimed at clear ground"%label)
	var sig0:=world_sig()
	var key0:=World.key(app._controller_target())
	expect(not w.state.ground.has(key0) and not w.state.crops.has(key0),"%s: target cell is untouched ground"%label)
	await tap(JOY_BUTTON_X,true)
	await settle(4)
	expect(ctrl.locked==true and ctrl.origin==target,"%s: X in placing pins instead"%label)
	expect(world_sig()==sig0 and not w.state.ground.has(key0) and not w.state.crops.has(key0),"%s: X in placing leaves the target ground cell alone"%label)
	expect(str(app.selected)=="hoe","%s: the tool selection is unchanged"%label)
	await tap(JOY_BUTTON_B)
	expect(ctrl.mode=="idle","%s: B cancels placing"%label)
	# Capture mode: X / R3 / LB / RB / A never run ordinary actions or cancel the mode.
	ctrl.begin_capture()
	await settle()
	await aim_to(Vector2i(1,0))
	await tap(JOY_BUTTON_X)
	expect(app.capture_drag==true,"%s: X in capture starts a corner, no hoe action"%label)
	await tap(JOY_BUTTON_RIGHT_STICK)
	expect(app.area_drag==false and ctrl.mode=="capture","%s: R3 starts no ordinary area drag"%label)
	await tap(JOY_BUTTON_LEFT_SHOULDER)
	await tap(JOY_BUTTON_RIGHT_SHOULDER)
	expect(ctrl.mode=="capture" and str(app.selected)=="hoe","%s: LB / RB do not switch tools or cancel capture"%label)
	await tap(JOY_BUTTON_A)
	expect(ctrl.mode=="capture" and world_sig()==sig0,"%s: A in capture only shows a hint"%label)
	await tap(JOY_BUTTON_B)
	await tap(JOY_BUTTON_B)
	expect(ctrl.mode=="idle" and world_sig()==sig0,"%s: capture left, world unchanged"%label)

## Case 8: layout at the current size.
func hud_overlap(r:Rect2) -> bool:
	for child in app.hud.get_children():
		if child is Control and child.is_visible_in_tree() and child.size.x>0 and child.size.y>0:
			var cr:Rect2=(child as Control).get_global_rect()
			if cr.get_center().x<float(root.size.x)*0.5 and r.grow(-1.0).intersects(cr.grow(-1.0)):return true
	return false

func check_strip_layout(label:String,names:Array) -> void:
	var s:=strip()
	if not expect(s!=null and s.is_visible_in_tree(),"%s: strip visible"%label):return
	var r:Rect2=s.get_global_rect()
	expect(in_view(s),"%s: strip fully inside the viewport (%s)"%[label,r])
	expect(not hud_overlap(r),"%s: strip does not overlap the left HUD"%label)
	for n in names:
		var c:=ctl(str(n),s)
		if expect(c!=null,"%s: %s visible"%[label,n]):
			expect(in_view(c) and unclipped(c) and r.grow(0.5).encloses(c.get_global_rect()),"%s: %s inside the strip and viewport"%[label,n])
	var f:=focus_node()
	if f!=null:expect(f.is_visible_in_tree() and in_view(f),"%s: focused control %s is visible in the viewport"%[label,f.name])

func case_layout(site:Vector2i) -> void:
	var label:="8 layout "+tag
	await idle_reset()
	var pc:=Vector2i(site.x,site.y+1)
	await pose_cell(pc)
	await set_bag({"wood":400,"stone":160,"fiber":200})
	await wake()
	ctrl.begin_capture()
	await settle(4)
	check_strip_layout(label+" capture",["BlueprintCancel"])
	ctrl.cancel()
	await settle()
	expect(ctrl.choose(first_id()),"%s: fixture enters placing"%label)
	await settle(4)
	await aim_to(Vector2i(1,0))
	check_strip_layout(label+" placing",["BlueprintRotate","BlueprintCancel"])
	await tap(JOY_BUTTON_X,true)
	expect(await quoted_ok(),"%s: quote ok"%label)
	await tap(JOY_BUTTON_A)
	check_strip_layout(label+" armed",["BlueprintRotate","BlueprintReposition","BlueprintConfirm","BlueprintCancel"])
	var cb:=ctl("BlueprintConfirm",strip())
	expect(cb!=null and not (cb as BaseButton).disabled and focus_node()==cb,"%s: BlueprintConfirm enabled and focused"%label)
	await tap(JOY_BUTTON_B)
	expect(ctrl.mode=="idle","%s: B leaves placing"%label)
	app._blueprint_menu()
	await settle(4)
	for i in 30:
		if not is_instance_valid(app.modal) or app.modal.modulate.a>=1.0:break
		await process_frame
	if expect(layout()==LAYOUT,"%s: folio open"%label):
		var mr:Rect2=app.modal.get_global_rect()
		expect(root.get_visible_rect().grow(0.5).encloses(mr),"%s: folio inside the viewport (%s)"%[label,mr])
		expect(mr.size.x<=FOLIO_MAX.x+0.5 and mr.size.y<=FOLIO_MAX.y+0.5,"%s: folio at most 900x560 (%s)"%[label,mr.size])
		var f:=focus_node()
		if expect(f!=null and in_modal(),"%s: pad focus inside the folio"%label):
			expect(f.is_visible_in_tree() and in_view(f) and unclipped(f),"%s: focused folio control %s visible and unclipped"%[label,f.name])
		for n in ["BlueprintCapture","BlueprintPrimary"]:
			var c:=ctl(n,app.modal)
			if expect(c!=null,"%s: folio %s visible"%[label,n]):expect(in_view(c) and unclipped(c),"%s: folio %s inside the viewport"%[label,n])
	await idle_reset()

## Case 9: mouse unchanged (one spot check) + Esc.
func case_mouse(site:Vector2i) -> void:
	var label:="9 mouse"
	await idle_reset()
	var pc:=Vector2i(site.x,site.y+1)
	var target:=pc+Vector2i(1,0)
	await pose_cell(pc)
	await set_bag({"wood":400,"stone":160,"fiber":200})
	expect(ctrl.choose(first_id()),"%s: fixture enters placing"%label)
	await settle()
	var spot:=target+Vector2i(0,1)
	mouse_aim(spot)
	await settle(2)
	mouse_aim(spot)
	expect(ctrl.origin==spot,"%s: unlocked origin follows the mouse cell (%s)"%[label,ctrl.origin])
	tick()
	var p:=cell_screen(spot)
	mouse_point=p
	await click_at(p)
	expect(ctrl.locked==true and ctrl.origin==spot,"%s: a mouse click on the world still pins via the mouse path"%label)
	await key(KEY_ESCAPE)
	expect(ctrl.mode=="idle","%s: Esc still cancels placing"%label)

# ------------------------------------------------------------------ finish --

func finish() -> void:
	if finished:return
	finished=true
	if is_instance_valid(app):
		app._close_modal()
		app.queue_free()
	await process_frame
	await process_frame
	expect(not FileAccess.file_exists(default_library),"Main's default library path was never written")
	remove_tree(dir)
	expect(not DirAccess.dir_exists_absolute(dir),"isolated test directory removed")
	print("BLUEPRINT_CONTROLLER_FLOW checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

func remove_tree(path:String) -> void:
	if not path.begins_with(DIR_PREFIX):return
	for sub in DirAccess.get_directories_at(path):remove_tree(path+"/"+sub)
	for f in DirAccess.get_files_at(path):DirAccess.remove_absolute(path+"/"+f)
	DirAccess.remove_absolute(path)
