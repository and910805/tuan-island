extends "res://tests/test_spring_garden_scene.gd"
## Acceptance: 原創・望安風鈴交換日 (plan outputs/糰糰島_完整遊戲規劃書.html #s19-next-fairs / #s19-wangan-chime).
##
## Two layers, both always reported in one run:
##  A. Integration checks that never instantiate main.tscn (they run even before the UI file lands and
##     even headless): World.WANGAN_CHIME_FAIR / WANGAN_CHIME_CELL contract, calendar phases and year
##     rollover, calendar/map/session/main wiring, and a real World.act flow on an in-memory world
##     (rejections, observe-only, material use, photo rules, closed/replay, privacy, save -> reload).
##  B. Native Windows player route (needs a non-headless renderer AND game/scripts/wangan_chime_fair_ui.gd):
##     board E -> pocket calendar (invite) -> route on the local map -> walk to the dock table -> E ->
##     exchange through the UI -> evening show through the UI -> photo through the UI -> memento page
##     after closing (calendar guide) -> replay-day receipt. Runs at 1024x640 with 125% text and reduced
##     motion (year 1, free style) and at 1280x800 with motion (year 2, own-material style, rollover).
##     UI control names are discovered from the live UI source at each stage (string literals that
##     contain "Chime"), never hard-coded.
## Direct World.act is used only to assert rejections (and to prepare the save: picnic, clock, one fiber).
## Scope guard from the design note: the fair is held only at the dock table (other/old sites are
## rejected without writing), and there is no yearly winner, ranking or score anywhere in record or view.
## Settings, notices and saves live in TEMP; screenshots go to outputs/wangan-chime-fair. No release
## manifest is touched.
const Chime=World.WANGAN_CHIME_FAIR
const CELL:=World.WANGAN_CHIME_CELL
const UI_PATH:="res://scripts/wangan_chime_fair_ui.gd"
const D:=1440.0
const SCOPE_WORDS:=["winner","rank","score","vote","prize","leader"]
const STAGE_PLAN:=[
	{"guest":"milu","style":"shell"},   # 1024x640, year 1: guests xiaoli/milu, free style
	{"guest":"aru","style":"knot"},     # 1280x800, year 2: guests milu/aru, own material (fiber)
]
var settings:=""
var mode:="native"
var ui_script:Script
var exposed:PackedStringArray=[]
var calendar_ui:Script
var year_offset:=0
var req:=0
var pending_hooks:PackedStringArray=[]

# ---------------------------------------------------------------- helpers --

func at(doy:int,minute:float)->void:
	world.state.time=float(doy+year_offset*Chime.YEAR_DAYS)*D+minute
	refresh()
	await settle()

func fair()->Dictionary:
	return app.session.snapshot.get(Chime.VIEW_KEY,{})

func inventory()->Dictionary:
	return (world.state.players[player_id].get("inventory",{}) as Dictionary).duplicate(true)

func wait_for(cond:Callable,ms:int=3000)->bool:
	var stop:=Time.get_ticks_msec()+ms
	while not bool(cond.call()) and Time.get_ticks_msec()<stop:
		refresh()
		await settle()
	return bool(cond.call())

func ctl(id:String)->Node:
	return app.modal.find_child(id,true,false) if is_instance_valid(app.modal) else null

func close_all()->void:
	for attempt in 4:
		if not is_instance_valid(app.modal):break
		await key(KEY_ESCAPE)
	if is_instance_valid(app.modal):
		app._close_modal()
		await settle()

func shot(name:String)->void:
	app.toast.hide()
	await capture(name)

func script_has(script:Script,method:String)->bool:
	if script==null:return false
	for entry:Dictionary in script.get_script_method_list():
		if str(entry.get("name",""))==method:return true
	return false

func ui_open()->bool:
	if not is_instance_valid(app.modal):return false
	if script_has(ui_script,"is_open"):return bool(ui_script.call("is_open",app))
	return not ui_nodes().is_empty()

static func id_in(name:String,id:String)->bool:
	var low:=name.to_lower()
	return RegEx.create_from_string("(^|_)"+id+"(_|$)").search(low)!=null or low.ends_with(id)

static func scan_exposed(source:String)->PackedStringArray:
	var out:PackedStringArray=[]
	var rx:=RegEx.create_from_string("\"([A-Za-z0-9_]*Chime[A-Za-z0-9_]*)\"")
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

## Exposed buttons matching: any of `words` in the name (or none given), every id in need_ids,
## none of avoid_words, none of avoid_ids. Visible-only unless include_hidden.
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

func tap(control:BaseButton,label:String)->bool:
	if not check(control!=null and control.is_visible_in_tree() and not control.disabled,"UI control available: "+label):return false
	control.grab_focus()
	if control.toggle_mode:control.set_pressed_no_signal(true)
	control.pressed.emit()
	await settle()
	return true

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

func fit(tag:String)->void:
	if not check(is_instance_valid(app.modal),tag+": a panel is open"):return
	check(root.get_visible_rect().encloses(app.modal.get_global_rect()),tag+": panel fits the %s window"%size_tag)

func practice_chimes()->void:
	var bag:=inventory()
	var prior:Dictionary=world.state.get(Chime.KEY,{}).duplicate(true)
	if not await tap(ctl("WanganChimeFairPractice") as Button,"open the daytime chime activity"):return
	var scene:=ctl("WanganChimeFairScene")
	var exchange_button:=ctl("WanganChimeFairExchange") as Button
	check(not exchange_button.is_visible_in_tree(),"Exchange controls leave room for the chime activity")
	var previous_gain:float=app.sound.master_volume
	var muted:bool=app.view.reduced_motion
	app.sound.master_volume=0.0 if muted else 1.0
	var previous_cue:String=app.sound.cue_kind
	var cues:=["shell_chime","water_chime","ceramic_chime"]
	for i in Chime.FREE_STYLES.size():
		var id:String=Chime.FREE_STYLES[i]
		var note:=ctl("WanganChimeFairNote_"+id) as Button
		if await tap(note,"ring "+id):
			var status:=ctl("WanganChimeFairStatus") as Label
			check(status.text.contains(Chime.STYLE_NAMES[id]+"響了"),"The selected chime is identified in text")
			check(int(scene.get("note_index"))==i,"Only the selected chime is marked")
			check(not scene.is_processing() if muted else float(scene.get("note_age"))>0.0,"The tap follows the reduced-motion setting")
			check(app.sound.cue_kind==(previous_cue if muted else cues[i]),"The tap selects the right audio or respects mute")
	app.sound.master_volume=previous_gain
	check(inventory()==bag and world.state.get(Chime.KEY,{})==prior,"Chime taps do not spend items or advance the festival record")
	fit("chime activity")
	await shot("04a-chime-practice")
	if await tap(ctl("WanganChimeFairPracticeBack") as Button,"return to the exchange table"):
		check(exchange_button.is_visible_in_tree() and int(scene.get("note_index"))==-1,"Return restores the exchange and resets the highlight")

func direct(extra:String,cell:=CELL)->Dictionary:
	req+=1
	var result:=world.act(player_id,"chime-accept-%d"%req,Chime.ACTION,cell,extra)
	refresh()
	return result

## Assert a direct action is refused and writes neither the fair record nor the backpack.
func reject(extra:String,why:String,cell:=CELL)->void:
	var raw:Variant=world.state.get(Chime.KEY,{})
	var before:Variant=(raw as Dictionary).duplicate(true) if raw is Dictionary else raw
	var bag:=inventory()
	var result:=direct(extra,cell)
	var after:Variant=world.state.get(Chime.KEY,{})
	check(not bool(result.get("ok",true)) and after==before and inventory()==bag,
		"%s is refused without writing (%s)"%[why,str(result.get("message",""))])

func scope_clean(data:Variant,tag:String)->void:
	var text:=JSON.stringify(data).to_lower()
	var hit:=""
	for word:String in SCOPE_WORDS:
		if text.contains("\""+word):hit=word
	check(hit.is_empty(),tag+": no yearly winner/ranking field (found '%s')"%hit)

# ------------------------------------------------- A. integration (no main) --

func integration_checks()->void:
	check(typeof(CELL)==TYPE_VECTOR2I,"World.WANGAN_CHIME_CELL is a public Vector2i")
	check(Chime.KEY=="wangan_chime_fair" and Chime.ACTION==Chime.KEY and Chime.VIEW_KEY=="wangan_chime_fair_view","Rules API names KEY/ACTION/VIEW_KEY")
	check(Chime.OPEN_FIRST==28+11 and Chime.OPEN_LAST==Chime.OPEN_FIRST and Chime.INVITE_DAY==Chime.OPEN_FIRST-1,"Festival is autumn 12 (doy 39), invite autumn 11")
	check(Chime.FREE_STYLES.size()>=3 and Chime.MATERIALS.get("knot","")=="fiber","Three free styles and an own-material style")
	var cases:=[[0*D+600.0,"upcoming",1],[38*D,"invite",1],[39*D+539.0,"invite",1],[39*D+540.0,"open",1],
		[39*D+1319.0,"open",1],[39*D+1320.0,"closed",1],[40*D,"replay",1],[41*D+1439.0,"replay",1],[42*D,"closed",1],
		[(56+39)*D+600.0,"open",2]]
	for row:Array in cases:
		var cal:Dictionary=Chime.calendar(float(row[0]))
		check(str(cal.phase)==row[1] and int(cal.year)==row[2],"Phase at t=%d is %s/year %d (got %s/%d)"%[int(row[0]),row[1],row[2],cal.phase,int(cal.year)])
	check(Chime.guests_for(1)!=Chime.guests_for(2) and Chime.guests_for(1).size()>=2,"Visiting residents rotate each year and offer a choice")
	check(Chime.topic_for(1)!=Chime.topic_for(2),"The told story rotates each year")
	check(World.wangan_chime_fair_site({"picnic":true,"time":39*D+600.0}) and World.wangan_chime_fair_site({"picnic":true,"time":40*D+60.0}),"Dock table prompt exists while open and in replay")
	check(not World.wangan_chime_fair_site({"picnic":false,"time":39*D+600.0}) and not World.wangan_chime_fair_site({"picnic":true,"time":38*D+1140.0}),"No table prompt before picnic or on invite day")
	var calendar:Script=load("res://scripts/festival_calendar.gd")
	check(calendar!=null and (calendar.get_script_constant_map().get("IDS",[]) as Array).has(Chime.KEY),"Pocket calendar lists the chime fair")
	var map_script:Script=load("res://scripts/island_map.gd")
	if check(map_script!=null,"Island map script loads"):
		var map:Control=map_script.new()
		map.set("data",{"picnic":true,"time":39*D+600.0})
		map.set("home_route",Chime.KEY)
		var dest:Variant=map.call("_festival_destination")
		check(dest is Dictionary and (dest as Dictionary).get("cell")==CELL,"Local map route for the fair targets WANGAN_CHIME_CELL")
		map.free()
	var main_src:=FileAccess.get_file_as_string("res://scripts/main.gd")
	for needle:String in ["WanganChimeFairUI.open(self)","World.WANGAN_CHIME_CELL","World.WANGAN_CHIME_FAIR.ACTION"]:
		check(main_src.contains(needle),"main.gd wires "+needle)
	var session_src:=FileAccess.get_file_as_string("res://scripts/session.gd")
	check(session_src.contains("World.WANGAN_CHIME_FAIR.VIEW_KEY") and session_src.contains("World.WANGAN_CHIME_FAIR.ACTION"),"session.gd sends the view and treats the action like other festivals")
	# Hooks the UI needs from main (moon_supper_ui pattern). Required once the UI declares them.
	var hooks:={"handle_result":"WanganChimeFairUI.handle_result(","refresh_open":"WanganChimeFairUI.refresh_open(","LAYOUT":"WanganChimeFairUI.LAYOUT"}
	for hook:String in hooks:
		var declared:=false
		if ui_script!=null:
			declared=script_has(ui_script,hook) or ui_script.get_script_constant_map().has(hook)
		if declared:
			check(main_src.contains(hooks[hook]),"main.gd calls "+hooks[hook]+" (UI declares "+hook+")")
		elif not main_src.contains(hooks[hook]):
			pending_hooks.append(hooks[hook])
	world_flow()

func world_flow()->void:
	var save:=OS.get_environment("TEMP").path_join("wangan-chime-world-%d.json"%OS.get_process_id())
	var w:=World.new()
	w.save_path=save
	var a:="chime-a"
	var b:="chime-b"
	var c:="chime-c"
	var d:="chime-d"
	for token:String in [a,b,c,d]:
		w.add_player(token,"風鈴"+token.right(1))
		w.state.players[token].x=float(CELL.x)+0.5
		w.state.players[token].y=float(CELL.y)+1.5
	w.state.picnic=true
	var n:=[0]
	var act:=func(token:String,extra:String,cell:Vector2i)->Dictionary:
		n[0]+=1
		return w.act(token,"wf-%d"%n[0],Chime.ACTION,cell,extra)
	var refused:=func(token:String,extra:String,why:String,cell:Vector2i)->void:
		var before:Variant=(w.state.get(Chime.KEY,{}) as Dictionary).duplicate(true)
		var bag:Dictionary=(w.state.players[token].inventory as Dictionary).duplicate(true)
		var r:Dictionary=act.call(token,extra,cell)
		check(not bool(r.get("ok",true)) and w.state.get(Chime.KEY,{})==before and w.state.players[token].inventory==bag,
			"World: %s refused without writing (%s)"%[why,str(r.get("message",""))])
	var ok:=func(token:String,extra:String,why:String)->Dictionary:
		var r:Dictionary=act.call(token,extra,CELL)
		check(bool(r.get("ok",false)),"World: "+why+" ("+str(r.get("message",""))+")")
		return r
	w.state.time=20*D+600.0
	refused.call(a,"exchange:milu:shell","upcoming exchange",CELL)
	w.state.time=38*D+1140.0
	refused.call(a,"exchange:milu:shell","invite-day exchange",CELL)
	refused.call(a,"show","invite-day show",CELL)
	w.state.time=39*D+530.0
	refused.call(a,"exchange:milu:shell","exchange before 09:00",CELL)
	w.state.time=39*D+600.0
	refused.call(a,"exchange:milu:shell","exchange at the Huazhai board (old/other site)",World.HUAZHAI.BOARD)
	refused.call(a,"exchange:milu:shell","exchange one tile off the table",CELL+Vector2i(1,0))
	w.state.players[a].y=float(CELL.y)+8.5
	refused.call(a,"exchange:milu:shell","exchange from far away",CELL)
	w.state.players[a].y=float(CELL.y)+1.5
	w.state.picnic=false
	refused.call(a,"exchange:milu:shell","exchange before the picnic",CELL)
	w.state.picnic=true
	refused.call(a,"exchange:aru:shell","exchange with a resident not visiting this year",CELL)
	refused.call(a,"exchange:milu:moon","exchange with an unknown style",CELL)
	refused.call(a,"show","show at 10:00",CELL)
	var bag_a:Dictionary=(w.state.players[a].inventory as Dictionary).duplicate(true)
	ok.call(a,"exchange:milu:shell","A exchanges a free shell chime with 米露")
	check(w.state.players[a].inventory==bag_a,"World: a free style and the first memento never touch the backpack")
	refused.call(a,"exchange:xiaoli:wave","a second exchange in the same year",CELL)
	refused.call(a,"photo:milu","photo before the show",CELL)
	w.state.players[b].inventory.erase("fiber")
	refused.call(b,"exchange:xiaoli:knot","own-material style without fiber",CELL)
	w.state.players[b].inventory["fiber"]=int(w.state.players[b].inventory.get("fiber",0))+1
	var fiber:=int(w.state.players[b].inventory["fiber"])
	var rk:Dictionary=ok.call(b,"exchange:xiaoli:knot","B uses one fiber for a knot chime")
	check(str(rk.get("consume",""))=="fiber" and int(w.state.players[b].inventory.get("fiber",0))==fiber-1,"World: exactly one fiber is consumed")
	w.state.time=39*D+1110.0
	ok.call(c,"show","C watches the show empty-handed")
	ok.call(c,"photo:xiaoli","C takes a photo without exchanging")
	ok.call(a,"show","A watches the show")
	ok.call(a,"show","A rewatching is harmless")
	ok.call(a,"photo:milu","A takes a photo with 米露")
	refused.call(a,"photo:xiaoli","a second photo in the same year",CELL)
	w.state.time=39*D+1350.0
	refused.call(d,"exchange:milu:wave","exchange after the stalls close",CELL)
	refused.call(d,"show","show after the stalls close",CELL)
	w.state.time=40*D+480.0
	ok.call(d,"exchange:xiaoli:star","D catches up on the replay day")
	ok.call(d,"show","D sees the show right away in replay")
	var view_a:Dictionary=w.wangan_chime_fair_view(a)
	var view_b:Dictionary=w.wangan_chime_fair_view(b)
	check(view_a.keys().all(func(k:Variant)->bool:return Chime.VIEW_KEYS.has(k)) and Chime.VIEW_KEYS.all(func(k:Variant)->bool:return view_a.has(k)),"World: view has exactly the agreed contract fields")
	check(view_a.memento.get("guest","")=="milu" and view_a.memento.get("style","")=="shell" and (view_a.collage as Array).size()==1,"World: A's memento and photo are in the journal")
	check(view_b.memento.get("style","")=="knot" and (view_b.collage as Array).is_empty() and not bool(view_b.photo),"World: B sees only B's own memento, no photo offered without the show")
	var leak:=JSON.stringify(view_a)+JSON.stringify(view_b)
	check(not leak.contains("chime-"),"World: views never contain another player's identity")
	scope_clean(w.state.get(Chime.KEY,{}),"World record")
	scope_clean(view_a,"World view")
	if check(w.save(),"World: save the fair record"):
		var loaded:=World.new()
		if check(loaded.load_world(save),"World: reload passes save_schema validation"):
			var again:Dictionary=loaded.wangan_chime_fair_view(a)
			check(again.memento==view_a.memento and again.collage==view_a.collage,"World: memento and photo survive reload")
			loaded.state.time=(56+39)*D+600.0
			n[0]+=1
			var r2:=loaded.act(a,"wf-%d"%n[0],Chime.ACTION,CELL,"exchange:aru:wave")
			var y2:Dictionary=loaded.wangan_chime_fair_view(a)
			check(bool(r2.get("ok",false)) and int(y2.exchange.get("year",0))==2 and int(y2.memento.get("year",0))==1 and y2.memento.get("guest","")=="milu",
				"World: year 2 allows a new exchange with the new visitor and keeps the first-year memento")
	for suffix:String in ["",".bak",".writer-lock",".tmp"]:
		if FileAccess.file_exists(save+suffix):DirAccess.remove_absolute(save+suffix)

# ------------------------------------------------- B. native player route --

func open_calendar()->bool:
	await close_all()
	if not await walk_to(World.HUAZHAI.BOARD):return false
	await key(KEY_E)
	var link:=button("FestivalCalendarLink")
	if link==null:
		await key(KEY_E)
	if not await press("FestivalCalendarLink"):return false
	return check(bool(calendar_ui.call("is_open",app)),"Board link opens the pocket calendar")

func route_cells_ok()->void:
	var cells:Array[Vector2i]=app.map_view.home_route_cells
	if not check(cells.size()>6,"The route is a real walk (%d cells)"%cells.size()):return
	check(cells[0]==Vector2i(point().floor()),"The route starts under the player")
	var last:Vector2i=cells[cells.size()-1]
	check(absi(last.x-CELL.x)<=1 and absi(last.y-CELL.y)<=1,"The route ends beside the chime table")
	var stepped:=true
	for index in range(1,cells.size()):
		var delta:Vector2i=cells[index]-cells[index-1]
		stepped=stepped and maxi(absi(delta.x),absi(delta.y))==1 and world.can_stand(Vector2(cells[index])+HALF)
	check(stepped,"Every route step is adjacent and standable")

func approach_table()->bool:
	if app.view.interaction_focus()==Chime.ACTION:return true
	for offset:Vector2i in [Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i(0,2),Vector2i(1,1),Vector2i(-1,1),Vector2i(2,0),Vector2i(-2,0)]:
		var cell:=CELL+offset
		if not world.can_stand(Vector2(cell)+HALF):continue
		if not await walk_to(cell):return false
		if app.view.interaction_focus()==Chime.ACTION:return true
	return check(false,"A tile beside the chime table gives the E prompt (focus=%s)"%app.view.interaction_focus())

func open_table()->bool:
	await close_all()
	if not await approach_table():return false
	await key(KEY_E)
	return check(await wait_for(ui_open,1500),"E at the dock table opens the chime fair UI")

func exchange_locked()->bool:
	for node:BaseButton in ui_buttons([],[],["photo","route","show","skip","memento","journal"],[],true):
		var raw:=str(node.name)
		var is_choice:=Chime.STYLES.any(func(s:String)->bool:return id_in(raw,s)) or raw.to_lower().contains("exchange")
		if is_choice and node.is_visible_in_tree() and not node.disabled:return false
	return true

func ui_exchange(guest:String,style:String)->bool:
	var combo:=ui_button([],[guest,style],["photo","route"])
	if combo!=null:return await tap(combo,"guest+style "+str(combo.name))
	var pick:=ui_button([],[guest],["photo","route","story","portrait"],Chime.STYLES)
	if pick!=null and not await tap(pick,"guest "+guest):return false
	var look:=ui_button([],[style],["photo","route"],Chime.GUEST_POOL)
	if not check(look!=null,"A style control for '%s' is exposed (names %s)"%[style,", ".join(exposed)]):return false
	if not await tap(look,"style "+style):return false
	if not (fair().get("exchange",{}) as Dictionary).is_empty():return true
	var confirm:=ui_button(["exchange","trade","swap","confirm","give","send"],[],["photo","show","route"],Chime.GUEST_POOL+Chime.STYLES)
	if not check(confirm!=null,"An exchange confirm control is exposed"):return false
	return await tap(confirm,"exchange confirm")

func ui_photo(guest:String)->bool:
	var words:=["photo","picture","snap","selfie"]
	var b:=ui_button(words,[guest])
	if b==null:
		var pick:=ui_button([],[guest],["route","story","exchange"],Chime.STYLES)
		if pick!=null and not pick.disabled:await tap(pick,"photo guest "+guest)
		b=ui_button(words,[],[],Chime.GUEST_POOL)
	if not check(b!=null,"A photo control for '%s' is exposed"%guest):return false
	return await tap(b,"photo "+guest)

func show_button()->BaseButton:
	return ui_button(["show","hang","perform","listen","watch"],[],["photo","skip","route"])

func exercise_fair(plan:Dictionary)->void:
	var guest:String=plan.guest
	var style:String=plan.style
	var year:=year_offset+1
	var key_id:=Chime.KEY
	# ---- 1. Invite evening: board -> pocket calendar.
	await at(Chime.INVITE_DAY,1140.0)
	if not await open_calendar():return
	if not await press("CalendarRow_"+key_id):return
	var chip:=ctl("CalendarChip_"+key_id) as Label
	var phase_text:Dictionary=calendar_ui.get_script_constant_map().get("PHASE_TEXT",{})
	check(chip!=null and chip.text==str(phase_text.get("invite","<none>")),"Calendar chip shows the invitation")
	var title:=ctl("CalendarDetailTitle") as Label
	check(title!=null and title.text.contains("風鈴"),"Calendar detail names 望安風鈴交換日")
	check(str(app.modal.get_meta("fc_sel",""))==key_id,"The chime fair is the selected row")
	fit("invite calendar")
	await shot("01-invite-calendar")
	# ---- 2. Route on the local map.
	if not await press("CalendarRoute"):return
	if check(is_instance_valid(app.map_view),"Route opens the local map"):
		check(app.map_view.home_route==key_id,"The map selects the chime fair route")
		check(app.map_view.festival_pin==CELL,"The festival pin sits on WANGAN_CHIME_CELL")
		check((app.map_view._festival_destination() as Dictionary).get("cell")==CELL,"The route destination is the dock table")
		route_cells_ok()
		var hint:=ctl("HomeWalkRouteStatus") as Label
		check(hint!=null and hint.text.contains("風鈴"),"The route hint names the chime table")
		await shot("02-route-map")
		if await press("LocalMapTravel"):
			check(bool(calendar_ui.call("is_open",app)) and str(app.modal.get_meta("fc_sel",""))==key_id,"Back returns to the chime fair in the calendar")
	await close_all()
	# ---- 3. Before 09:00: no prompt, direct exchange refused.
	await at(Chime.OPEN_FIRST,510.0)
	check(not World.wangan_chime_fair_site(app.session.snapshot),"No table prompt before 09:00")
	reject("exchange:%s:%s"%[guest,"shell"],"Exchange before 09:00 (sent from the board; timing itself is covered in the world layer)")
	# ---- 4. Dock table, morning.
	await at(Chime.OPEN_FIRST,600.0)
	check(fair().get("phase","")=="open" and int(fair().get("year",0))==year,"Snapshot view is open for year %d"%year)
	check((fair().get("guests",[]) as Array).size()>=2 and (fair().guests as Array).has(guest),"Year %d offers a choice including %s"%[year,guest])
	reject("exchange:%s:shell"%guest,"Exchange at the Huazhai board (old/other site)",World.HUAZHAI.BOARD)
	if not await approach_table():return
	app.view.camera=(Vector2(CELL)+HALF)*32-Vector2(root.size)/(2.0*app.view.view_zoom())
	app.view.queue_redraw()
	await shot("03-dock-table")
	if not await open_table():return
	check(not ui_nodes().is_empty(),"The open panel exposes Chime-named controls")
	for g:String in fair().get("guests",[]):
		check(not ui_buttons([],[g],["photo","route"],[],true).is_empty() or not ui_buttons([],[g,style],[],[],true).is_empty(),"Visiting resident %s has a control"%g)
	for s:String in Chime.FREE_STYLES:
		check(not ui_buttons([],[s],["photo","route"],[],true).is_empty(),"Free style %s has a control"%s)
	var early_show:=show_button()
	check(early_show==null or early_show.disabled,"The show control is not offered before 18:00")
	fit("exchange table")
	await shot("04-exchange-table")
	await practice_chimes()
	# ---- 5. Exchange through the UI.
	var bag:=inventory()
	if Chime.MATERIALS.has(style):
		world.state.players[player_id].inventory[Chime.MATERIALS[style]]=int(bag.get(Chime.MATERIALS[style],0))+1  # save prep
		bag=inventory()
		refresh()
		await settle()
	if not await ui_exchange(guest,style):return
	if not check(await wait_for(func()->bool:return not (fair().get("exchange",{}) as Dictionary).is_empty()),"UI exchange reaches the world"):return
	var ex:Dictionary=fair().exchange
	check(ex.get("guest","")==guest and ex.get("style","")==style and int(ex.get("year",0))==year,"Exchange recorded as %s/%s year %d"%[guest,style,year])
	var memento:Dictionary=fair().get("memento",{})
	check(int(memento.get("year",0))==1 and memento.get("guest","")==STAGE_PLAN[0].guest,"The first memento is the year-1 chime (kept across years)")
	var expect_bag:=bag.duplicate(true)
	if Chime.MATERIALS.has(style):expect_bag[Chime.MATERIALS[style]]=int(bag[Chime.MATERIALS[style]])-1
	var now_bag:=inventory()
	for item:String in expect_bag.keys():
		if int(expect_bag[item])==0 and not now_bag.has(item):now_bag[item]=0
	check(now_bag==expect_bag,"Backpack changes only by the chosen material (memento lives in the journal)")
	refresh()
	await settle()
	if not ui_open():await open_table()
	check(exchange_locked(),"Exchange choices are locked after this year's exchange")
	reject("exchange:%s:wave"%guest,"A second exchange this year")
	reject("show","The show at 10:00")
	check(modal_text().contains(Chime.GUEST_NAMES[guest]),"The panel names the chosen resident")
	fit("exchanged")
	await shot("05-exchanged")
	# ---- 6. Evening show.
	await close_all()
	await at(Chime.OPEN_FIRST,1079.0)
	var zoom:float=app.view.view_zoom()
	var avatar:Dictionary=app.session.snapshot.players[app.session.own_id]
	var position:Vector2=app.view.display_positions.get(app.session.own_id,Vector2(avatar.x,avatar.y))
	var foot:Vector2i=Vector2i((app.view.screen(position)*zoom).round())
	var crop:=Rect2i(foot+Vector2i(-7,-32),Vector2i(14,18))
	await RenderingServer.frame_post_draw
	var before:=root.get_texture().get_image().get_region(crop)
	await at(Chime.OPEN_FIRST,1110.0)
	await shot("06-world-chimes")
	var after:=root.get_texture().get_image().get_region(crop)
	var aligned:=0
	for y in crop.size.y:
		for x in crop.size.x:
			var match_color:=before.get_pixel(x,y).is_equal_approx(after.get_pixel(x,y))
			if match_color:aligned+=1
	check(aligned>=int(crop.get_area()*0.88),"The evening chime animation preserves the zoom and position of the player sprite")
	if not await open_table():return
	var show:=show_button()
	if not check(show!=null and not show.disabled,"The show control is offered at 18:30"):return
	var counter:int=app.session.counter
	show.grab_focus()
	show.pressed.emit()
	show.pressed.emit()
	await settle()
	check(int(app.session.counter)-counter<=1,"A double press sends at most one remote action")
	if not check(await wait_for(func()->bool:return bool(fair().get("shown",false))),"UI show reaches the world"):return
	var art:Node=null
	for node:Node in ui_nodes():
		if node.get("reduced_motion")!=null:art=node
	if check(art!=null and (art as CanvasItem).is_visible_in_tree(),"A chime show scene is visible after the show"):
		check(bool(art.get("reduced_motion"))==bool(app.view.reduced_motion),"The show follows the reduced-motion setting")
	if not app.view.reduced_motion:
		# The sway only starts from handle_result, so this also proves main forwards action results.
		check(art!=null and bool(art.get("playing")),"The chime sway animation plays after a successful show")
		await create_timer(0.6).timeout
		await shot("06-evening-show")
		var skip:=ui_button(["skip"])
		if check(skip!=null,"A skip control is offered while the chimes sway"):
			await tap(skip,"skip animation")
			check(ui_open() and bool(fair().get("shown",false)) and not bool(art.get("playing")),"Skip stops the sway, keeps the panel and the watched show")
	else:
		check(art!=null and not bool(art.get("playing")) and (art.get("rung")==null or bool(art.get("rung"))),"Reduced motion shows the static rung chimes")
		check(ui_button(["skip"])==null,"No skip control without motion")
		await shot("06-evening-show")
	check(bool(fair().get("photo",false)),"A photo is offered after the show")
	# ---- 7. Photo.
	if not await ui_photo(guest):return
	if not check(await wait_for(func()->bool:return (fair().get("collage",[]) as Array).any(func(p:Dictionary)->bool:return int(p.get("year",0))==year)),"UI photo reaches the journal"):return
	check(not bool(fair().get("photo",true)),"The photo is not offered twice")
	reject("photo:"+guest,"A second photo this year")
	fit("photo")
	await shot("07-photo")
	await close_all()
	# ---- 8. After closing: memento through the calendar guide.
	await at(Chime.OPEN_FIRST,1350.0)
	check(fair().get("phase","")=="closed","22:30 is closed")
	reject("exchange:%s:star"%guest,"Exchange after the stalls close")
	if not await open_calendar():return
	if not await press("CalendarRow_"+key_id) or not await press("CalendarGuide"):return
	if not check(await wait_for(ui_open,1500),"The calendar guide opens the chime fair page after closing"):return
	var book:=ui_button(["memento","journal","keepsake","collage","album","card","receipt"])
	if book!=null:await tap(book,"memento/journal view")
	memento=fair().get("memento",{})
	var text:=modal_text()
	var who:=str(Chime.GUEST_NAMES.get(str(memento.get("guest","")),"<no memento>"))
	var what:=str(Chime.STYLE_NAMES.get(str(memento.get("style","")),"<no memento>"))
	check(text.contains(who) and text.contains(what),"The memento card is readable (%s %s)"%[who,what])
	var collage:Array=fair().get("collage",[])
	check(collage.size()==year,"The journal holds one photo per attended year")
	if collage.size()>1:
		var older:=ui_button(["older","prev"])
		var latest_text:=modal_text()
		if check(older!=null,"The album can page back to an earlier year") and await tap(older,"older photo"):
			var first:Dictionary=collage[0]
			var paged:=modal_text()
			check(paged!=latest_text and paged.contains("第 %d 年"%int(first.get("year",0))) and paged.contains(str(Chime.GUEST_NAMES.get(str(first.get("guest","")),"?"))),
				"Paging back shows the year-1 photo again")
			await shot("08b-album-year1")
	scope_clean(fair(),"Snapshot view")
	scope_clean(world.state.get(Chime.KEY,{}),"Saved record")
	fit("memento")
	await shot("08-memento")
	await close_all()
	# ---- 9. Replay day: receipt still readable, nothing re-offered.
	await at(Chime.OPEN_LAST+1,600.0)
	check(fair().get("phase","")=="replay","The day after is replay")
	if not await open_table():return
	check(modal_text().contains(Chime.GUEST_NAMES[guest]),"The exchange receipt is readable on the replay day")
	check(not (ctl("WanganChimeFairPractice") as Button).is_visible_in_tree(),"The live chime activity is absent on a replay day")
	check(exchange_locked() and not bool(fair().get("photo",true)),"Replay offers neither a second exchange nor a second photo")
	var again:=ctl("WanganChimeFairReplay") as Button
	check(again!=null and not again.disabled,"The show can be rewatched on the replay day")
	fit("replay")
	await shot("09-replay-receipt")
	await close_all()
	await key(KEY_J)
	var bookmark:=ctl("WanganChimeFairBookmark") as Button
	if check(bookmark!=null,"The resident journal keeps a permanent link to the album"):
		bookmark.pressed.emit()
		await settle()
		check(ui_open() and modal_text().contains("棧橋合照"),"The journal reopens the saved album")
	await close_all()

# ---------------------------------------------------------------- run ------

func run()->void:
	create_timer(240.0).timeout.connect(func():check(false,"Wangan chime fair watchdog");finish())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../outputs/wangan-chime-fair")
	if FileAccess.file_exists(UI_PATH):
		ui_script=load(UI_PATH)
		exposed=scan_exposed(FileAccess.get_file_as_string(UI_PATH))
	size_tag="integration"
	integration_checks()
	if ui_script==null:
		mode="integration-only"
		check(false,"wangan_chime_fair_ui.gd has landed and loads (native route skipped; main.tscn preloads it)")
		finish()
		return
	check(not exposed.is_empty(),"UI file exposes Chime-named controls")
	if not check(DisplayServer.get_name()!="headless","Native renderer for the player route"):
		mode="integration-headless"
		finish()
		return
	DirAccess.make_dir_recursive_absolute(output)
	var scene:=load("res://main.tscn") as PackedScene
	if not check(scene!=null,"main.tscn loads with the chime UI"):finish();return
	calendar_ui=load("res://scripts/festival_calendar_ui.gd")
	path=OS.get_environment("TEMP").path_join("wangan-chime-native-%d.json"%OS.get_process_id())
	settings=OS.get_environment("TEMP").path_join("wangan-chime-settings-%d.cfg"%OS.get_process_id())
	app=scene.instantiate()
	app.village_art_preview=true
	app.settings_path=settings
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0,"風鈴交換旅人",path)==OK,"Start isolated native save"):finish();return
	world=app.session.world
	player_id=app.session.profile.token
	world.state.picnic=true
	world.state.board=true
	world.state.erase(Chime.KEY)
	world.state.time=350.0
	var safe:=world.safe_arrival(Vector2(World.HUAZHAI.BOARD)+Vector2(0.5,1.5),player_id)
	world.state.players[player_id].x=safe.x
	world.state.players[player_id].y=safe.y
	app.playing=true
	app.menu.hide()
	app.hud.show()
	load("res://scripts/wangan_opening_ui.gd").dismiss(app)
	refresh()
	await settle()
	var sizes:Array[Vector2i]=[Vector2i(1024,640),Vector2i(1280,800)]
	for index in sizes.size():
		year_offset=index
		root.size=sizes[index]
		size_tag="%dx%d"%[sizes[index].x,sizes[index].y]
		app.sound.preferred_text_scale=3 if index==0 else 1   # TEXT_SCALE_FACTORS[3]==1.25
		app._apply_font_scale_tree()
		app.view.reduced_motion=index==0
		await settle()
		await exercise_fair(STAGE_PLAN[index])
		await close_all()
	finish()

func finish()->void:
	if finished:return
	finished=true
	var notices:=""
	if app!=null and is_instance_valid(app):
		notices=app._festival_notice_path()
		app.session.shutdown()
	for suffix:String in ["",".bak",".writer-lock"]:
		if not path.is_empty() and FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
	for extra:String in [settings,notices]:
		if not extra.is_empty() and FileAccess.file_exists(extra):DirAccess.remove_absolute(extra)
	if not pending_hooks.is_empty():print("WANGAN_CHIME_FAIR_SCENE pending main hooks: "+", ".join(pending_hooks))
	print("WANGAN_CHIME_FAIR_SCENE mode=%s exposed=[%s]"%[mode,", ".join(exposed)])
	print("WANGAN_CHIME_FAIR_SCENE checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))
