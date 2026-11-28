extends "res://tests/test_spring_garden_scene.gd"
## Native Windows acceptance: Dadaocheng New Year night market (World.DADAOCHENG_NEW_YEAR) on the existing
## Dadaocheng street (World.DADAOCHENG_STREET, region "dadaocheng").
## Run (normal window, no --headless), from the project root:
##   & .\work\engine\Godot_v4.7.2-stable_win64_console.exe --path game --script res://tests/test_dadaocheng_new_year_scene.gd -- --capture-dir="$PWD\outputs\dadaocheng-new-year"
## Screenshots default to outputs/dadaocheng-new-year (prefixed 1024x640_ / 1280x800_).
##
## PRESET (written into state, NOT played; disclosed):
##   * isolated host save + settings in %TEMP%; state.picnic=true; state.time set per step (the clock);
##   * actor placed directly on Street.ARRIVAL in region dadaocheng (no ride; the ride is covered by
##     test_dadaocheng_street_scene.gd);
##   * stage 2 only: the market record is erased (one-year-later clock) and one of each recipe supply is put
##     in the backpack so the donate verb can be exercised through the UI.
## REALLY EXERCISED (UI): World.move_player walking between stalls, the real E key at each stall
##   (board/stock/pack/deliver), the root-window native panel: choose 1 of the 3 recipes, stock supplies
##   (stage 2: donate one from the backpack), pack, deliver, claim; free taste if the UI exposes it.
## DIRECT World.act is used only to assert refusals (wrong stall, too far, outside 17:00-22:00, duplicate claim);
##   each refusal must leave the record and the backpack untouched.
## Contract: SITE_CELLS board (30,26) stock (31,23) pack (34,27) deliver (37,23); verbs select:recipe,
##   stock:item, donate:item, pack, deliver, claim; winter 11-13 17:00-22:00 open, winter 14 replay;
##   E prompt only within the fixed world radius Street.REACH (independent of camera zoom);
##   reward World.NEW_YEAR_SEED x World.NEW_YEAR_SEED_COUNT exactly once.
## Matrix: 1024x640 @125% text + reduced motion, 1280x800 regular.
## UI control names are discovered from string literals in the UI source that contain "NewYear".

const Street=World.DADAOCHENG_STREET
const Event=World.DADAOCHENG_NEW_YEAR
const UI_PATH:="res://scripts/dadaocheng_new_year_ui.gd"
const D:=1440.0
const YEAR:=56
const WINTER_FIRST:=42+11-1   # winter 11 (doy 52); winter 13 = 54, winter 14 (replay) = 55
const OPEN_MIN:=17*60
const CLOSE_MIN:=22*60
const STATIONS:=["board","stock","pack","deliver"]
const WANT_CELLS:={"board":Vector2i(30,26),"stock":Vector2i(31,23),"pack":Vector2i(34,27),"deliver":Vector2i(37,23)}
const VERB_STATION:={"select":"board","stock":"stock","donate":"stock","pack":"pack","deliver":"deliver","claim":"deliver"}
const STEP_WORDS:=["stock","donate","pack","deliver","claim","taste","sample","close","back","map"]
var ny_mode:=""
var ny_settings:=""
var ny_req:=0
var ny_year:=0
var ui_script:Script
var exposed:PackedStringArray=[]
var recipes:Array=[]
var tasted:=false

# ---------------------------------------------------------------- helpers --

func ny_ok(condition:bool,message:String)->bool:
	return check(condition,message+" ["+ny_mode+"]")

func ny_note(message:String)->void:
	print("NOTE dadaocheng-new-year %s: %s"%[ny_mode,message])

func capture(name:String)->void:
	if is_instance_valid(app) and is_instance_valid(app.toast):app.toast.hide()
	await super.capture(name)

func at(doy:int,minute:float)->void:
	world.state.time=float(doy+ny_year*YEAR)*D+minute
	refresh()
	await settle()

func view()->Dictionary:
	return app.session.snapshot.get(Event.VIEW_KEY,{})

func record_json()->String:
	return JSON.stringify(world.state.get(Event.KEY,{}))

func inventory()->Dictionary:
	return (world.state.players[player_id].get("inventory",{}) as Dictionary).duplicate(true)

func bag_delta(before:Dictionary,after:Dictionary)->Dictionary:
	var out:={}
	for item in before.keys()+after.keys():
		var d:=int(after.get(item,0))-int(before.get(item,0))
		if d!=0:out[item]=d
	return out

func seeds()->int:
	return int(inventory().get(World.NEW_YEAR_SEED,0))

func wait_for(cond:Callable,ms:int=3000)->bool:
	var stop:=Time.get_ticks_msec()+ms
	while not bool(cond.call()) and Time.get_ticks_msec()<stop:
		refresh()
		await settle()
	return bool(cond.call())

func route_to(site:Vector2i)->Array[Vector2i]:
	world.switch_region(world.player_region(player_id))
	return super.route_to(site)

func center_on(cell:Vector2i)->void:
	app.view.camera=(Vector2(cell)+HALF)*32-Vector2(root.size)/(2.0*app.view.view_zoom())
	app.view.queue_redraw()

func close_all()->void:
	for attempt in 4:
		if not is_instance_valid(app.modal) and not (is_instance_valid(app.map_view) and app.map_view.is_visible_in_tree()):break
		await key(KEY_ESCAPE)
	if is_instance_valid(app.modal):
		app._close_modal()
		await settle()

func center(station:String)->Vector2:
	return Vector2(Event.SITE_CELLS[station])+HALF

func point_id(station:String)->String:
	return Event.KEY+":"+station

func script_has(script:Script,method:String)->bool:
	if script==null:return false
	for entry:Dictionary in script.get_script_method_list():
		if str(entry.get("name",""))==method:return true
	return false

static func id_in(name:String,id:String)->bool:
	var low:=name.to_lower()
	return RegEx.create_from_string("(^|_)"+id.to_lower()+"(_|$)").search(low)!=null or low.ends_with(id.to_lower())

static func scan_exposed(source:String)->PackedStringArray:
	var out:PackedStringArray=[]
	var rx:=RegEx.create_from_string("\"([A-Za-z0-9_]*NewYear[A-Za-z0-9_]*)\"")
	for m:RegExMatch in rx.search_all(source):
		var n:=m.get_string(1)
		if n.length()>=5 and n[0]==n[0].to_upper() and not out.has(n):out.append(n)
	return out

func exposed_name(n:String)->bool:
	if exposed.is_empty():return true
	for e:String in exposed:
		if n==e or n.begins_with(e):return true
	return false

func ui_nodes()->Array:
	var out:Array=[]
	if not is_instance_valid(app.modal):return out
	var stack:Array=[app.modal]
	while not stack.is_empty():
		var n:Node=stack.pop_back()
		stack.append_array(n.get_children())
		if n!=app.modal and exposed_name(str(n.name)):out.append(n)
	return out

func ui_open()->bool:
	if not is_instance_valid(app.modal):return false
	if script_has(ui_script,"is_open"):return bool(ui_script.call("is_open",app))
	return not ui_nodes().is_empty()

## Exposed buttons: any of `words` in the name (or none given), all need_ids, none of avoid_words / avoid_ids.
func ui_buttons(words:Array,need_ids:Array=[],avoid_words:Array=[],avoid_ids:Array=[],include_hidden:=false)->Array:
	var out:Array=[]
	for node:Node in ui_nodes():
		if not node is BaseButton:continue
		if not include_hidden and not (node as CanvasItem).is_visible_in_tree():continue
		var raw:=str(node.name)
		var low:=raw.to_lower()
		if not words.is_empty() and not words.any(func(w:String)->bool:return low.contains(w)):continue
		if need_ids.any(func(t:String)->bool:return not id_in(raw,t)):continue
		if avoid_words.any(func(w:String)->bool:return low.contains(w)):continue
		if avoid_ids.any(func(t:String)->bool:return id_in(raw,t)):continue
		out.append(node)
	return out

func ui_button(words:Array,need_ids:Array=[],avoid_words:Array=[],avoid_ids:Array=[])->BaseButton:
	var found:=ui_buttons(words,need_ids,avoid_words,avoid_ids)
	return found[0] as BaseButton if not found.is_empty() else null

func enabled(found:Array)->Array:
	return found.filter(func(b:BaseButton)->bool:return b.is_visible_in_tree() and not b.disabled)

func tap(control:BaseButton,label:String)->bool:
	if not ny_ok(control!=null and control.is_visible_in_tree() and not control.disabled,"UI control available: "+label):return false
	control.grab_focus()
	if control.toggle_mode:control.set_pressed_no_signal(true)
	control.pressed.emit()
	await settle()
	refresh()
	await settle()
	return true

## Tap a control and require the market record to change (the action reached the server rule).
func tap_world(control:BaseButton,label:String)->bool:
	var before:=record_json()
	if not await tap(control,label):return false
	return ny_ok(await wait_for(func()->bool:return record_json()!=before),label+" reaches the world")

func modal_text()->String:
	var parts:PackedStringArray=[]
	if not is_instance_valid(app.modal):return ""
	var stack:Array=[app.modal]
	while not stack.is_empty():
		var n:Node=stack.pop_back()
		stack.append_array(n.get_children())
		if not (n is CanvasItem) or not (n as CanvasItem).is_visible_in_tree():continue
		if n is Label:parts.append((n as Label).text)
		elif n is RichTextLabel:parts.append((n as RichTextLabel).get_parsed_text())
		elif n is Button:parts.append((n as Button).text)
	return "\n".join(parts)

## Root-window native panel that fits the window with every label and button whole.
func panel_fit(tag:String)->void:
	if not ny_ok(is_instance_valid(app.modal) and app.modal.visible,"Panel is open ("+tag+")"):return
	app._layout_preview()
	await settle()
	var modal:Control=app.modal
	ny_ok(modal.get_viewport()==root and modal.get_window()==root,"Panel is native in the root window ("+tag+")")
	ny_ok(root.get_visible_rect().encloses(modal.get_global_rect()),"Panel fits the %s window (%s)"%[size_tag,tag])
	for node in modal.find_children("*","Label",true,false):
		var text:=node as Label
		if text.is_visible_in_tree():
			ny_ok(modal.get_global_rect().grow(0.5).encloses(text.get_global_rect()) and text.get_visible_line_count()>=text.get_line_count(),"Label whole inside the panel: "+text.text.left(24)+" ("+tag+")")
	for node in modal.find_children("*","Button",true,false):
		var control:=node as Button
		if control.is_visible_in_tree():
			ny_ok(modal.get_global_rect().grow(0.5).encloses(control.get_global_rect()),"Button whole inside the panel: "+control.text+" ("+tag+")")

func direct(extra:String,cell:Vector2i)->Dictionary:
	ny_req+=1
	var result:=world.act(player_id,"ny-accept-%d"%ny_req,Event.ACTION,cell,extra)
	refresh()
	return result

## A direct action is refused and writes neither the market record nor the backpack.
func reject(extra:String,cell:Vector2i,why:String)->void:
	var before:=record_json()
	var bag:=inventory()
	var result:=direct(extra,cell)
	ny_ok(not bool(result.get("ok",true)) and record_json()==before and inventory()==bag,
		"%s is refused without writing (%s)"%[why,str(result.get("message",""))])

func prompt_drawn(focus:String)->void:
	app.toast.hide()
	await create_timer(0.15).timeout
	var scale:float=app.view.view_zoom()
	var screen_box:=Rect2(Vector2.ZERO,Vector2(root.size)/scale)
	for entry:Dictionary in app.view.world_label_placements(screen_box):
		if entry.id==focus:
			ny_ok(screen_box.encloses(entry.rect),"Prompt for "+focus+" is inside the window")
			return
	ny_ok(false,"A visible interaction prompt is drawn for "+focus)

# ------------------------------------------------------------ discovery --

func discover_recipes()->Array:
	return Event.RECIPE_ORDER.duplicate()

## Supplies a recipe needs, read from the rule constants (RECIPES[id] items/supplies/needs/ingredients).
func recipe_items(recipe:String)->Array:
	return Event.RECIPES.get(recipe,{}).get("items",[]).duplicate()

# -------------------------------------------------------- static contract --

func contract()->void:
	ny_mode="static"
	ny_ok(Event.KEY==Event.ACTION or not str(Event.ACTION).is_empty(),"Rule names KEY/ACTION (%s/%s)"%[Event.KEY,Event.ACTION])
	ny_ok(not str(Event.VIEW_KEY).is_empty(),"Rule names VIEW_KEY")
	for station:String in STATIONS:
		ny_ok(Event.SITE_CELLS.get(station,Vector2i(-1,-1))==WANT_CELLS[station],"SITE_CELLS.%s is %s (%s)"%[station,str(WANT_CELLS[station]),str(Event.SITE_CELLS.get(station,"missing"))])
	ny_ok(Event.SITE_CELLS.size()==STATIONS.size(),"Exactly four stalls (%s)"%str(Event.SITE_CELLS.keys()))
	for station:String in STATIONS:
		var cell:Vector2i=WANT_CELLS[station]
		ny_ok(Street.BOUNDS.has_point(cell) and Street.land(cell) and not Street.water(cell),"Stall %s stands on the existing street's dry ground"%station)
	recipes=discover_recipes()
	ny_ok(recipes.size()==3,"Exactly three recipes to choose from (%s)"%str(recipes))
	ny_ok(World.NEW_YEAR_SEED_COUNT>0 and not World.NEW_YEAR_SEED.is_empty(),"Seed reward is %d x %s"%[World.NEW_YEAR_SEED_COUNT,World.NEW_YEAR_SEED])
	# Calendar: winter 11-13 17:00-22:00 open, winter 14 replay.
	var rows:=[
		[WINTER_FIRST-1,1100.0,"other"],[WINTER_FIRST,OPEN_MIN-1.0,"other"],[WINTER_FIRST,float(OPEN_MIN),"open"],
		[WINTER_FIRST,CLOSE_MIN-1.0,"open"],[WINTER_FIRST,float(CLOSE_MIN),"other"],[WINTER_FIRST+1,1100.0,"open"],
		[WINTER_FIRST+2,1100.0,"open"],[WINTER_FIRST+2,float(CLOSE_MIN),"other"],[WINTER_FIRST+3,1100.0,"replay"],
		[YEAR+WINTER_FIRST,1100.0,"open"],[YEAR,1100.0,"other"]]
	for row:Array in rows:
		var t:=float(row[0])*D+float(row[1])
		var phase:=str(Event.calendar(t).get("phase",""))
		var good:bool=(phase==str(row[2])) if str(row[2])!="other" else not (phase in ["open","replay"])
		ny_ok(good,"Calendar doy %d %02d:%02d is %s (got %s)"%[int(row[0])%YEAR,int(row[1])/60,int(row[1])%60,row[2],phase])
	ny_ok(not World.dadaocheng_new_year_live({"picnic":false,"time":WINTER_FIRST*D+1100.0}),"No market prompt before the picnic")
	ny_ok(World.dadaocheng_new_year_live({"picnic":true,"time":WINTER_FIRST*D+1100.0}),"Market prompt is live in the evening")
	# Fixed world radius: the point list is a pure function of position.
	var snap:={"picnic":true,"time":WINTER_FIRST*D+1100.0}
	for station:String in STATIONS:
		var c:=center(station)
		ny_ok(World.dadaocheng_points(snap,c+Vector2(Street.REACH-0.05,0)).has(point_id(station)) or World.dadaocheng_points(snap,c+Vector2(0,Street.REACH-0.05)).has(point_id(station)),"%s is offered just inside the fixed radius"%station)
		ny_ok(not World.dadaocheng_points(snap,c+Vector2(Street.REACH+0.05,0)).has(point_id(station)),"%s is not offered just outside the fixed radius"%station)

# --------------------------------------------------------------- stage flow --

func seed_arrival(doy:int,minute:float)->bool:
	await close_all()
	var person:Dictionary=world.state.players[player_id]
	person.region=Street.REGION
	person.x=Street.ARRIVAL.x
	person.y=Street.ARRIVAL.y
	world.switch_region(Street.REGION)
	await at(doy,minute)
	return ny_ok(app.session.snapshot.get("region_id","")==Street.REGION,"Preseeded arrival shows Dadaocheng")

## A standable cell whose center lies at a world distance in [lo,hi] from the stall and whose nearest stall is it.
func probe_cell(station:String,lo:float,hi:float)->Vector2i:
	var c:=center(station)
	var best:=Vector2i(-1,-1)
	for dy in range(-4,5):
		for dx in range(-4,5):
			var cell:Vector2i=Event.SITE_CELLS[station]+Vector2i(dx,dy)
			var d:=(Vector2(cell)+HALF).distance_to(c)
			if d<lo or d>hi or not world.can_stand(Vector2(cell)+HALF):continue
			var others_near:=false
			for other:String in STATIONS:
				if other!=station and (Vector2(cell)+HALF).distance_to(center(other))<=Street.REACH+0.7:others_near=true
			for site:String in Street.SITES:
				if (Vector2(cell)+HALF).distance_to(Vector2(Street.SITES[site])+HALF)<=Street.REACH+0.7:others_near=true
			if others_near or route_to(cell).is_empty():continue
			return cell
	return best

func radius_probe(station:String,far_extra:String)->void:
	var inside:=probe_cell(station,1.4,Street.REACH-0.1)
	var outside:=probe_cell(station,Street.REACH+0.1,3.2)
	if ny_ok(inside!=Vector2i(-1,-1),"A standable cell inside the %s radius exists"%station) and await walk_to(inside):
		ny_ok(app.view.interaction_focus()==point_id(station),"E focus at %s (%.2f from %s) is %s (got '%s')"%[str(inside),(Vector2(inside)+HALF).distance_to(center(station)),station,point_id(station),app.view.interaction_focus()])
		var zoom:float=app.view.zoom
		app.view.zoom=1.5 if zoom<1.4 else 1.0
		refresh()
		await settle()
		ny_ok(app.view.interaction_focus()==point_id(station),"Camera zoom does not change the %s focus"%station)
		app.view.zoom=zoom
		refresh()
		await settle()
	if ny_ok(outside!=Vector2i(-1,-1),"A standable cell just outside the %s radius exists"%station) and await walk_to(outside):
		var zoom:float=app.view.zoom
		for z:float in [zoom,1.5 if zoom<1.4 else 1.0]:
			app.view.zoom=z
			refresh()
			await settle()
			ny_ok(app.view.interaction_focus()!=point_id(station),"No %s focus at %s (%.2f away, zoom %.2f)"%[station,str(outside),(Vector2(outside)+HALF).distance_to(center(station)),z])
		app.view.zoom=zoom
		refresh()
		await settle()
		await key(KEY_E)
		ny_ok(not ui_open(),"E outside the %s radius opens no market panel"%station)
		await close_all()
		reject(far_extra,Event.SITE_CELLS[station],"%s from outside the fixed radius"%far_extra)

func approach(station:String)->bool:
	var want:=point_id(station)
	var cell:Vector2i=Event.SITE_CELLS[station]
	for offset:Vector2i in [Vector2i.ZERO,Vector2i.DOWN,Vector2i.UP,Vector2i.LEFT,Vector2i.RIGHT,Vector2i(0,2),Vector2i(1,1),Vector2i(-1,1)]:
		var stand:=cell+offset
		if not world.can_stand(Vector2(stand)+HALF) or route_to(stand).is_empty():continue
		if not await walk_to(stand):return false
		if app.view.interaction_focus()==want:
			ny_ok(point().distance_to(center(station))<=Street.REACH,"Standing within the fixed radius of "+station)
			return true
	return ny_ok(false,"Walking next to %s gives the E prompt (focus '%s')"%[station,app.view.interaction_focus()])

func open_station(station:String)->bool:
	await close_all()
	if not await approach(station):return false
	center_on(Event.SITE_CELLS[station])
	await prompt_drawn(point_id(station))
	await key(KEY_E)
	if not ny_ok(await wait_for(ui_open,1500),"E at the %s stall opens the market panel"%station):return false
	var note:Node=app.modal.find_child("DadaochengStreetNote",true,false)
	ny_ok(note==null,"E at %s opens the market, not a street plaque"%station)
	return true

func maybe_taste()->void:
	if tasted:return
	var found:=enabled(ui_buttons(["taste","sample"]))
	if found.is_empty():return
	tasted=true
	var bag:=inventory()
	if await tap(found[0],"free taste "+str(found[0].name)):
		await wait_for(func()->bool:return false,400)
		ny_ok(inventory()==bag,"Free taste costs nothing and gives no item (delta %s)"%str(bag_delta(bag,inventory())))
		await capture("07-free-taste")

func stage(recipe:String,doy:int,minute:float,donate:bool,replay:bool)->void:
	ny_mode=size_tag+(" reduced" if app.view.reduced_motion else " regular")
	tasted=false
	# ---- Before 17:00: no market prompt; the goods plaque is still there.
	if not await seed_arrival(doy,OPEN_MIN-1.0):return
	ny_ok(not World.dadaocheng_new_year_live(app.session.snapshot),"No market before 17:00")
	if await walk_to(Event.SITE_CELLS.stock):
		ny_ok(app.view.interaction_focus()==Street.POINT_PREFIX+"goods","Before 17:00 the goods plaque keeps its prompt (got '%s')"%app.view.interaction_focus())
		await key(KEY_E)
		ny_ok(not ui_open(),"Before 17:00 E opens no market panel")
		await close_all()
	if await walk_to(Event.SITE_CELLS.board):
		reject("select:"+recipe,Event.SITE_CELLS.board,"Choosing a recipe at 16:59")
	# ---- Market open.
	await at(doy,minute)
	ny_ok(World.dadaocheng_new_year_live(app.session.snapshot) and str(Event.calendar(world.state.time).phase)=="open","Market is open at %02d:%02d"%[int(minute)/60,int(minute)%60])
	ny_ok(not view().is_empty(),"Snapshot carries the market view")
	center_on(Vector2i(33,25))
	await capture("01-night-market")
	await radius_probe("board","select:"+recipe)
	# ---- Wrong stall (direct refusals; the verb's stall is fixed).
	if await walk_to(Event.SITE_CELLS.board+Vector2i.DOWN):
		reject("select:"+recipe,Event.SITE_CELLS.stock,"select at the stock stall")
		reject("pack",Event.SITE_CELLS.board,"pack at the board")
		reject("claim",Event.SITE_CELLS.board,"claim at the board")
	# ---- 1. Board: choose 1 of 3 recipes.
	if not await open_station("board"):return
	await maybe_taste()
	for r:String in recipes:
		ny_ok(not ui_buttons([],[r],STEP_WORDS,[],true).is_empty(),"Recipe %s has a control on the board"%r)
	var pick:=ui_button([],[recipe],STEP_WORDS)
	if not await tap_world(pick,"recipe "+recipe):return
	ny_ok(record_json().contains(recipe),"The record keeps the chosen recipe "+recipe)
	await panel_fit("board")
	await capture("02-board-recipe")
	# ---- 2. Stock supplies (stage 2 donates one from the backpack first).
	var items:=recipe_items(recipe)
	if donate:
		for item:String in items:world.state.players[player_id].inventory[item]=int(inventory().get(item,0))+1
		ny_ok(not items.is_empty(),"Recipe %s lists its supplies in the rule (to preseed the donate)"%recipe)
		refresh()
		await settle()
	if not await open_station("stock"):return
	await maybe_taste()
	if donate:
		var give:=enabled(ui_buttons(["donate"]))
		if ny_ok(not give.is_empty(),"A donate control is offered while the backpack holds a needed supply"):
			var bag:=inventory()
			if await tap_world(give[0],"donate "+str(give[0].name)):
				var delta:=bag_delta(bag,inventory())
				ny_ok(delta.size()==1 and delta.values()[0]==-1 and items.has(delta.keys()[0]),"Donating takes exactly one supply from the backpack (%s)"%str(delta))
	var tapped:={}
	for attempt in 12:
		var next:Array=enabled(ui_buttons(["stock"],[],["donate","taste","sample"])).filter(func(b:BaseButton)->bool:return not tapped.has(str(b.name)))
		if next.is_empty():break
		var bag:=inventory()
		tapped[str(next[0].name)]=true
		await tap(next[0],"stock "+str(next[0].name))
		await wait_for(func()->bool:return false,200)
		ny_ok(inventory()==bag,"Stocking from the stall leaves the backpack untouched (%s)"%str(bag_delta(bag,inventory())))
	ny_ok(not tapped.is_empty() or donate,"At least one stock control was offered")
	await panel_fit("stock")
	await capture("03-stock")
	# ---- 3. Pack.
	if not await open_station("pack"):return
	await maybe_taste()
	var bag_pack:=inventory()
	if not await tap_world(ui_button(["pack"],[],["taste","sample"]),"pack"):return
	ny_ok(inventory()==bag_pack,"Packing does not touch the backpack")
	await panel_fit("pack")
	await capture("04-pack")
	# ---- 4. Deliver and claim.
	if not await open_station("deliver"):return
	await maybe_taste()
	var bag_before:=inventory()
	var seeds_before:=seeds()
	if not await tap_world(ui_button(["deliver"],[],["claim","taste","sample"]),"deliver"):return
	if seeds()==seeds_before:
		if not ui_open():await open_station("deliver")
		if not await tap_world(ui_button(["claim"],[],["taste","sample"]),"claim"):return
	ny_ok(await wait_for(func()->bool:return seeds()>seeds_before),"The claim adds seeds to the backpack")
	ny_ok(bag_delta(bag_before,inventory())=={World.NEW_YEAR_SEED:World.NEW_YEAR_SEED_COUNT},"Deliver+claim give exactly %d %s and nothing else (%s)"%[World.NEW_YEAR_SEED_COUNT,World.NEW_YEAR_SEED,str(bag_delta(bag_before,inventory()))])
	await panel_fit("deliver")
	await capture("05-deliver-claim")
	# ---- No duplicate.
	var claim_again:Array=enabled(ui_buttons(["claim"],[],["taste","sample"]))
	ny_ok(claim_again.is_empty(),"The claim control is locked after claiming")
	var bag_after:=inventory()
	reject("claim",Event.SITE_CELLS.deliver,"A second claim")
	reject("deliver",Event.SITE_CELLS.deliver,"A second delivery")
	ny_ok(inventory()==bag_after and seeds()==seeds_before+World.NEW_YEAR_SEED_COUNT,"No duplicate seeds")
	if not tasted:ny_note("no free-taste control exposed by the UI; skipped")
	await close_all()
	# ---- Close at 22:00.
	await at(doy,float(CLOSE_MIN))
	ny_ok(not World.dadaocheng_new_year_live(app.session.snapshot),"22:00 closes the market")
	await walk_to(Event.SITE_CELLS.deliver)
	ny_ok(app.view.interaction_focus()!=point_id("deliver"),"No deliver prompt after 22:00")
	reject("claim",Event.SITE_CELLS.deliver,"Claim after 22:00")
	# ---- Winter 14 replay: the stall still shows, but nothing is paid twice.
	if replay:
		await at(WINTER_FIRST+3,1100.0)
		ny_ok(str(Event.calendar(world.state.time).phase)=="replay","Winter 14 is the replay day")
		if await open_station("deliver"):
			ny_ok(enabled(ui_buttons(["claim"],[],["taste","sample"])).is_empty(),"Replay offers no second claim")
			reject("claim",Event.SITE_CELLS.deliver,"Claim again on the replay day")
			ny_ok(seeds()==seeds_before+World.NEW_YEAR_SEED_COUNT,"Replay keeps the single reward")
			await panel_fit("replay")
			await capture("06-replay")
		await close_all()

func spring_thank_you()->void:
	ny_mode="spring thanks"
	world.switch_region(Street.REGION)
	if not await walk_to(Street.STATION):return
	var travel:=world.act(player_id,"new-year-spring-return","transit",Street.STATION,World.REGIONS.HOME)
	if not ny_ok(travel.ok,"The player takes the usual return trip home"):return
	world.switch_region(World.REGIONS.HOME)
	ny_year+=1
	await at(0,600.0)
	var lines:Dictionary=app.session.snapshot.get("dadaocheng_new_year_greetings",{})
	ny_ok(str(lines.get("milu","")).ends_with(Event.THANKS_OWN),"Milu remembers the year-end contribution in the following spring")
	if not await walk_to(World.Village.resident_cell(app.session.snapshot,"milu")):return
	await key(KEY_E)
	if not ny_ok(is_instance_valid(app.modal),"E opens Milu's dialog in spring"):return
	var thanks:=app.modal.find_child("DadaochengNewYearThanks",true,false) as Label
	if ny_ok(thanks!=null and thanks.text.contains("茶和小麥"),"Milu's actual conversation includes her thanks"):
		await capture("08-spring-thanks")
	await close_all()

# ---------------------------------------------------------------- run ------

func run()->void:
	create_timer(300.0).timeout.connect(func():check(false,"Dadaocheng New Year native watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../outputs/dadaocheng-new-year")
	DirAccess.make_dir_recursive_absolute(output)
	contract()
	if not check(FileAccess.file_exists(UI_PATH),"dadaocheng_new_year_ui.gd has landed"):finish();return
	ui_script=load(UI_PATH)
	exposed=scan_exposed(FileAccess.get_file_as_string(UI_PATH))
	check(not exposed.is_empty(),"UI file exposes NewYear-named controls")
	if not check(DisplayServer.get_name()!="headless","Native renderer"):finish();return
	path=OS.get_environment("TEMP").path_join("dadaocheng-new-year-native-%d.json"%OS.get_process_id())
	ny_settings=OS.get_environment("TEMP").path_join("dadaocheng-new-year-settings-%d.cfg"%OS.get_process_id())
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	app.settings_path=ny_settings
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"年貨夜市試走",path)==OK,"Start isolated Windows game"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	world.state.picnic=true
	world.state.board=true
	world.state.erase(Event.KEY)
	app.playing=true
	app.menu.hide()
	app.hud.show()
	preload("res://scripts/wangan_opening_ui.gd").dismiss(app)
	if recipes.size()<2:recipes=discover_recipes()
	if not check(recipes.size()>=2,"Recipes discovered for the two stages (%s)"%str(recipes)):finish();return
	var sizes:Array[Vector2i]=[Vector2i(1024,640),Vector2i(1280,800)]
	for index in sizes.size():
		ny_year=index
		if index>0:world.state.erase(Event.KEY)   # PRESET: a fresh market record one year later
		root.size=sizes[index]
		size_tag="%dx%d"%[sizes[index].x,sizes[index].y]
		app.sound.preferred_text_scale=3 if index==0 else 1   # index 3 = 125%
		app._apply_font_scale_tree()
		app.view.reduced_motion=index==0
		await settle()
		if index==0:
			await stage(recipes[0],WINTER_FIRST,18*60.0,false,true)
		else:
			await stage(recipes[1],WINTER_FIRST+2,21*60.0,true,false)
		await close_all()
	await spring_thank_you()
	finish()

func finish()->void:
	if finished:return
	finished=true
	if is_instance_valid(app):app.session.shutdown()
	for suffix:String in ["",".bak",".bak.staged",".writer-lock",".tmp"]:
		if not path.is_empty() and FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	if not ny_settings.is_empty() and FileAccess.file_exists(ny_settings):DirAccess.remove_absolute(ny_settings)
	print("DADAOCHENG_NEW_YEAR_SCENE exposed=[%s] recipes=%s"%[", ".join(exposed),str(recipes)])
	print("DADAOCHENG_NEW_YEAR_SCENE checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))
