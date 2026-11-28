extends SceneTree
## Independent QA logic test for the 石殼蟹 (B5) client glue, stone_shelled_crab_ui.gd.
## Loads only the pure rules, the glue and its audio module (no main.gd / world_view.gd / art).
## world.gd is loaded late, by path, only to compare item display names.
## Contract: work/claude-agents/stone-crab-server-integration/client-contract.md

const Crab=preload("res://scripts/stone_shelled_crab.gd")
const UI=preload("res://scripts/stone_shelled_crab_ui.gd")
const Audio=preload("res://scripts/stone_shelled_crab_audio.gd")

const SECTIONS:=10
const ME:="p1"
## One tile below the unsettled crab: 1.0 from Crab.CRAB, 2.24 from the cart.
const NEAR:=Vector2(47.5,23.5)
## Between cart and crab, one row down: 1.22 from the cart, Crab.CRAB and Crab.CRAB_REST.
const BETWEEN:=Vector2(46.5,23.2)
const SURVEY:=Vector2(46.5,24.5)
const OPEN_AT:=100.0
const CLOSE_AT:=102.5

var checks:=0
var failures:=0
var notes:=0
var done:=0
var finished:=false

class FakeSession extends RefCounted:
	var snapshot:Dictionary={}
	var own_id:="p1"
	var sent:Array=[]
	func perform(action:String,cell:Vector2i,extra:String="") -> int:
		sent.append([action,cell,extra])
		return sent.size()

class FakeSound extends Node:
	var player=null
	var cue_kind:=""
	var level:=0.2
	func cue_gain(_kind:String) -> float:
		return level

class FakeMain extends Node:
	var session:=FakeSession.new()
	var sound:Node=null
	var notices:Array=[]
	func _notice(message:String,success:bool=true) -> void:
		notices.append([message,success])
	func binding_text(text:String) -> String:
		return text.replace("{interact}","E")

func expect(ok:bool,message:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		print("FAIL: "+message)
		push_error(message)

func note(message:String) -> void:
	notes+=1
	print("NOTE: "+message)

func _initialize() -> void:
	check_records()
	check_available()
	check_points()
	check_materials()
	check_view_of()
	check_interact()
	check_handle_result()
	check_view_state()
	check_labels()
	check_item_names()
	expect(done==SECTIONS,"All %d sections ran to the end (completed %d); a lower number means a runtime error aborted one"%[SECTIONS,done])
	finish()

## Watchdog: _initialize is synchronous, so reaching a frame means it was aborted by an error.
func _process(_delta:float) -> bool:
	if not finished:
		failures+=1
		print("FAIL: test aborted before the end (runtime error in _initialize)")
		finish()
	return true

func finish() -> void:
	if finished:return
	finished=true
	print("STONE_SHELLED_CRAB_UI_LOGIC_TESTS checks=%d failures=%d"%[checks,failures])
	quit(int(failures>0 or checks==0))

# ---------------------------------------------------------------------------
# Fixtures
# ---------------------------------------------------------------------------

func rec(stage:int,claimed:bool=false) -> Dictionary:
	return {"stage":stage,"claimed":claimed}

func snap(pos:Vector2,record=null,mode:String="life",time:float=0.0,inventory:Dictionary={}) -> Dictionary:
	var me:Dictionary={"x":pos.x,"y":pos.y,"name":"me","inventory":inventory.duplicate(true)}
	if record!=null:me["stone_crab"]=record
	# The Session strips other players' records; keep one here to prove the glue never reads it.
	var other:Dictionary={"x":47.5,"y":23.0,"name":"other","inventory":{"plank":9,"copper_joint":9},"stone_crab":{"stage":2,"claimed":true}}
	return {"region_id":"mine_5","picnic":true,"mine_depths":{"unlocked":5},"world_mode":mode,"time":time,
		"objects":{},"ground":{},"roofs":{},"crops":{},"forest":{},"players":{"p1":me,"p2":other}}

func reply(outcome:String,ok:bool,stage:int,claimed:bool=false,cues:Array=[],open_at:float=-1.0,close_at:float=-1.0,missing:Dictionary={}) -> Dictionary:
	return {"ok":ok,"message":"host says "+outcome,"crab":{"outcome":outcome,"stage":stage,"claimed":claimed,"cues":cues.duplicate(),
		"missing":missing.duplicate(),"open_at":open_at,"close_at":close_at}}

func windup(open_at:float=OPEN_AT,close_at:float=CLOSE_AT) -> Dictionary:
	return reply("windup",true,1,false,["crab_rumble"],open_at,close_at)

func new_main(snapshot:Dictionary) -> FakeMain:
	var main:=FakeMain.new()
	main.session.snapshot=snapshot
	return main

func watch(main:FakeMain) -> Dictionary:
	if not main.has_meta(UI.META):return {}
	var state=main.get_meta(UI.META)
	if not state is Dictionary:return {}
	var value=state.get("watch",{})
	return value if value is Dictionary else {}

func count(main:FakeMain,text:String) -> int:
	var total:=0
	for entry in main.notices:
		if str(entry[0])==text:total+=1
	return total

func phase_of(view:Dictionary) -> String:
	return str(view.get("phase",""))

func width(text:String) -> float:
	var total:=0.0
	for i in text.length():
		total+=1.0 if text.unicode_at(i)>=0x2E80 else 0.5
	return total

# ---------------------------------------------------------------------------
# 1. clean_record / record_of
# ---------------------------------------------------------------------------

func check_records() -> void:
	for raw in [null,"x",5,[],{},1.5,true]:
		expect(UI.clean_record(raw)==Crab.fresh(),"Missing/malformed record reads as fresh: %s"%str(raw))
	var floaty:Dictionary=UI.clean_record({"stage":1.0,"claimed":false})
	expect(floaty=={"stage":1,"claimed":false} and typeof(floaty.stage)==TYPE_INT,"Float stage from JSON becomes int 1: %s"%str(floaty))
	var two:Dictionary=UI.clean_record({"stage":2.0,"claimed":true})
	expect(two=={"stage":2,"claimed":true} and typeof(two.stage)==TYPE_INT,"Float stage 2 with claimed stays claimed: %s"%str(two))
	# Lead change after review: the client now applies the host's own rule (Crab.valid), so an
	# out-of-range stage reads as fresh exactly like World._crab_record, instead of clamping.
	expect(UI.clean_record({"stage":99,"claimed":false})==Crab.fresh(),"Stage above range reads as fresh, like the host")
	expect(int(UI.clean_record({"stage":-3,"claimed":false}).stage)==0,"Negative stage clamps to 0")
	for junk in [NAN,INF,-INF,"2",null,[2],{"a":1},true]:
		var cleaned:Dictionary=UI.clean_record({"stage":junk,"claimed":true})
		expect(cleaned==Crab.fresh(),"Junk stage %s reads as fresh (and claimed is dropped): %s"%[str(junk),str(cleaned)])
	expect(UI.clean_record({"stage":0,"claimed":true}).claimed==false,"claimed before stage 2 is ignored (stage 0)")
	expect(UI.clean_record({"stage":1,"claimed":true}).claimed==false,"claimed before stage 2 is ignored (stage 1)")
	expect(UI.clean_record({"stage":2,"claimed":true}).claimed==true,"claimed at stage 2 is kept")
	for junk in ["yes",1,1.0,null,[true]]:
		expect(UI.clean_record({"stage":2,"claimed":junk}).claimed==false,"Non-bool claimed %s is not claimed"%str(junk))
	expect(UI.clean_record({"stage":1}).claimed==false and UI.clean_record({"claimed":true})==Crab.fresh(),"Partial records are safe")
	var source:={"stage":2.0,"claimed":true}
	var before:=source.duplicate(true)
	UI.clean_record(source)
	expect(source==before and typeof(source.stage)==TYPE_FLOAT,"clean_record does not mutate its argument")
	var a:Dictionary=UI.clean_record(null)
	a.stage=2
	expect(UI.clean_record(null)==Crab.fresh() and Crab.fresh()=={"stage":0,"claimed":false},"Each call returns a new record (no shared default)")
	# Every cleaned record is one the host would call valid.
	for raw in [null,{"stage":1.0,"claimed":false},{"stage":99,"claimed":true},{"stage":1,"claimed":true},{"stage":NAN,"claimed":true},{"stage":2.7,"claimed":true}]:
		expect(Crab.valid(UI.clean_record(raw)),"Cleaned record is host-valid for %s"%str(raw))
	# record_of
	expect(UI.record_of({},ME)==Crab.fresh(),"No players: fresh")
	expect(UI.record_of({"players":"x"},ME)==Crab.fresh() and UI.record_of({"players":[]},ME)==Crab.fresh(),"players not a Dictionary: fresh")
	expect(UI.record_of({"players":{ME:"x"}},ME)==Crab.fresh() and UI.record_of({"players":{ME:null}},ME)==Crab.fresh(),"Own player entry not a Dictionary: fresh")
	expect(UI.record_of(snap(NEAR),ME)==Crab.fresh(),"Field missing = fresh, even when another player has a finished record")
	expect(UI.record_of(snap(NEAR,rec(1)),ME)==rec(1),"Own record is read")
	expect(UI.record_of(snap(NEAR,rec(1)),"p2")==rec(2,true),"record_of follows the id it is given")
	expect(UI.record_of(snap(NEAR,rec(1)),"")==Crab.fresh() and UI.record_of(snap(NEAR,rec(1)),"nobody")==Crab.fresh(),"Unknown own id: fresh, never someone else's record")
	var only_other:=snap(NEAR)
	only_other.players.erase(ME)
	expect(UI.record_of(only_other,ME)==Crab.fresh(),"Own entry absent: the other player's record is never used")
	# Host/client divergence on shapes SaveSchema rejects (unreachable through a valid save): report only.
	for odd in [{"stage":1,"claimed":true},{"stage":2.5,"claimed":false},{"stage":1,"claimed":false,"extra":1}]:
		var host:Dictionary=odd if Crab.valid(odd) else Crab.fresh()
		var client:Dictionary=UI.clean_record(odd)
		if int(host.stage)!=int(client.stage):note("clean_record(%s) -> stage %d but the host's _crab_record treats it as fresh (stage 0). Only reachable with a save SaveSchema rejects."%[str(odd),int(client.stage)])
	done+=1

# ---------------------------------------------------------------------------
# 2. available
# ---------------------------------------------------------------------------

func host_available(s:Dictionary) -> bool:
	var picnic=s.get("picnic",false)
	var depths=s.get("mine_depths",{})
	var unlocked:=0
	if depths is Dictionary:
		var value=depths.get("unlocked",0)
		if value is int or value is float:unlocked=int(value)
	return picnic is bool and picnic and Crab.available(str(s.get("region_id","home")),unlocked) and Crab.site_clear(s)

func check_available() -> void:
	var base:=snap(NEAR)
	expect(UI.available(base),"Picnic + mine_5 + unlocked 5 + clear site is available")
	expect(not UI.points(base,base.players.p1).is_empty(),"Baseline offers a point next to the crab")
	var cases:Array=[]
	for value in [false,null,"true",1,0]:
		var s:=snap(NEAR)
		s.picnic=value
		cases.append(["picnic=%s"%str(value),s,false])
	var no_picnic:=snap(NEAR)
	no_picnic.erase("picnic")
	cases.append(["picnic missing",no_picnic,false])
	for region in ["mine_4","mine_6","mine_15","home","jinguashi","","mine_5 "]:
		var s:=snap(NEAR)
		s.region_id=region
		cases.append(["region '%s'"%region,s,false])
	var no_region:=snap(NEAR)
	no_region.erase("region_id")
	cases.append(["region missing",no_region,false])
	for unlocked in [0,1,4,4.0,4.9]:
		var s:=snap(NEAR)
		s.mine_depths={"unlocked":unlocked}
		cases.append(["unlocked %s"%str(unlocked),s,false])
	for unlocked in [5,5.0,6,15]:
		var s:=snap(NEAR)
		s.mine_depths={"unlocked":unlocked}
		cases.append(["unlocked %s"%str(unlocked),s,true])
	for depths in [{},null,"x",[5]]:
		var s:=snap(NEAR)
		s.mine_depths=depths
		cases.append(["mine_depths=%s"%str(depths),s,false])
	var no_depths:=snap(NEAR)
	no_depths.erase("mine_depths")
	cases.append(["mine_depths missing",no_depths,false])
	for entry in cases:
		var s:Dictionary=entry[1]
		expect(UI.available(s)==bool(entry[2]),"available with %s should be %s"%[str(entry[0]),str(entry[2])])
		if not bool(entry[2]):expect(UI.points(s,s.players.p1).is_empty(),"No points with %s"%str(entry[0]))
	# Site layers: any of the three cells in any of the five layers hides everything.
	expect(Crab.SITE_LAYERS==["objects","ground","roofs","crops","forest"],"Crab.SITE_LAYERS is the documented five layers: %s"%str(Crab.SITE_LAYERS))
	for layer:String in Crab.SITE_LAYERS:
		for cell:Vector2i in [Crab.CART,Crab.CRAB,Crab.CRAB_REST]:
			var s:=snap(BETWEEN,rec(1))
			s[layer][Crab.tile_key(cell)]={"type":"chest","owner":"p2"}
			expect(not UI.available(s) and host_available(s)==false,"Occupied %s at %s hides the encounter"%[layer,str(cell)])
			expect(UI.points(s,s.players.p1).is_empty(),"Occupied %s at %s offers no points"%[layer,str(cell)])
		var beside:=snap(BETWEEN,rec(1))
		beside[layer]["46,24"]={"type":"sign"}
		beside[layer]["44,22"]={"type":"sign"}
		beside[layer]["48,22"]={"type":"sign"}
		expect(UI.available(beside),"Things in %s on neighbouring cells do not hide it"%layer)
		var gone:=snap(BETWEEN,rec(1))
		gone.erase(layer)
		expect(UI.available(gone)==host_available(gone) and UI.available(gone),"A missing %s layer counts as empty (same as the host)"%layer)
		var weird:=snap(BETWEEN,rec(1))
		weird[layer]="x"
		expect(UI.available(weird)==host_available(weird),"A malformed %s layer is handled like the host handles it"%layer)
	expect(not UI.available({}),"Empty snapshot is not available")
	expect(UI.adventure({"world_mode":"adventure"}) and not UI.adventure({"world_mode":"life"}) and not UI.adventure({}) and not UI.adventure({"world_mode":"Adventure"}) and not UI.adventure({"world_mode":null}),"adventure() only for world_mode=='adventure'")
	done+=1

# ---------------------------------------------------------------------------
# 3. points
# ---------------------------------------------------------------------------

func points_at(pos:Vector2,record=null,mode:String="life") -> Dictionary:
	var s:=snap(pos,record,mode)
	return UI.points(s,s.players.p1)

func check_points() -> void:
	var crab_centre:=Vector2(Crab.CRAB)+Vector2(0.5,0.5)
	var rest_centre:=Vector2(Crab.CRAB_REST)+Vector2(0.5,0.5)
	var cart_centre:=Vector2(Crab.CART)+Vector2(0.5,0.5)
	expect(Crab.CART==Vector2i(45,22) and Crab.CRAB==Vector2i(47,22) and Crab.CRAB_REST==Vector2i(46,22) and is_equal_approx(Crab.REACH,1.8),"Contract cells and reach")
	expect(UI.POINT!=UI.CART_POINT and not UI.POINT.is_empty() and not UI.CART_POINT.is_empty(),"Two distinct point ids")
	for id:String in [UI.POINT,UI.CART_POINT]:
		expect(id!="mine_survey" and not id.begins_with("mine_site:") and not id.begins_with("extract:") and not id.begins_with("mine_guardian") and id!="mine_shy_mushroom" and id!="mine_mud","Point id %s does not collide with an existing mine point id or prefix"%id)
	for stage in [0,1]:
		var at_crab:=points_at(NEAR,rec(stage))
		expect(at_crab.size()==1 and at_crab.get(UI.POINT)==crab_centre,"Stage %d below the crab: only the crab point, at Crab.CRAB centre (%s)"%[stage,str(at_crab)])
		var both:=points_at(BETWEEN,rec(stage))
		expect(both.size()==2 and both.get(UI.POINT)==crab_centre and both.get(UI.CART_POINT)==cart_centre,"Stage %d between them: both points (%s)"%[stage,str(both)])
		var at_cart:=points_at(Vector2(45.5,23.5),rec(stage))
		expect(at_cart.size()==1 and at_cart.get(UI.CART_POINT)==cart_centre,"Stage %d below the cart: only the cart point (%s)"%[stage,str(at_cart)])
	expect(points_at(NEAR)==points_at(NEAR,rec(0)),"No record behaves as stage 0")
	var settled:=points_at(BETWEEN,rec(2))
	expect(settled.size()==1 and settled.get(UI.POINT)==rest_centre,"Stage 2: crab point moves to CRAB_REST and the cart point is gone (%s)"%str(settled))
	expect(points_at(Vector2(48.4,22.5),rec(2)).is_empty(),"Stage 2: nothing at the crab's old cell once CRAB_REST is out of reach")
	expect(points_at(Vector2(48.4,22.5),rec(1)).has(UI.POINT),"Stage 1: the same spot does reach the unsettled crab")
	expect(points_at(Vector2(45.5,23.5),rec(2)).get(UI.POINT)==rest_centre and not points_at(Vector2(45.5,23.5),rec(2)).has(UI.CART_POINT),"Stage 2 below the cart: only the (claim) crab point")
	for pos in [NEAR,BETWEEN,Vector2(46.5,22.5),Vector2(45.5,23.5),SURVEY]:
		expect(points_at(pos,rec(2,true)).is_empty(),"Claimed: no points at %s"%str(pos))
	for record in [null,rec(0),rec(1),rec(2),rec(2,true)]:
		expect(points_at(SURVEY,record).is_empty(),"Standing on the survey point (46.5,24.5) offers no crab/cart point for %s"%str(record))
	# Reach edge (kept away from the exact 1.8 float boundary).
	expect(points_at(crab_centre+Vector2(0,1.79),rec(1)).has(UI.POINT),"Crab point at 1.79")
	expect(not points_at(crab_centre+Vector2(0,1.81),rec(1)).has(UI.POINT),"No crab point at 1.81")
	expect(points_at(cart_centre+Vector2(-1.79,0),rec(1)).has(UI.CART_POINT),"Cart point at 1.79")
	expect(not points_at(cart_centre+Vector2(-1.81,0),rec(1)).has(UI.CART_POINT),"No cart point at 1.81")
	# Malformed player data.
	var s:=snap(NEAR,rec(1))
	expect(UI.points(s,{}).is_empty() and UI.points(s,{"x":47.5}).is_empty() and UI.points(s,{"x":"a","y":"b"}).is_empty() and UI.points(s,{"x":NAN,"y":23.5}).is_empty(),"No usable position: no points")
	expect(UI.points(s,{"x":47.5,"y":23.5}).has(UI.POINT),"points() reads the record from the player it is given (missing = fresh)")
	expect(UI.points(s,s.players.p1,"mine_2",1)==UI.points(s,s.players.p1),"Legacy region/unlocked arguments are ignored (the snapshot decides)")
	var before:=s.duplicate(true)
	UI.points(s,s.players.p1)
	expect(s==before,"points() does not mutate the snapshot")
	# Sweep: a point is offered exactly where the host's own reach test passes, and never steals the survey cell.
	var survey_cell:=Rect2(46,24,1,1)
	for record in [rec(0),rec(1),rec(2),rec(2,true)]:
		var mismatches:=0
		var wrong_place:=0
		var steals:=0
		var ties:=0
		for ix in 33:
			for iy in 33:
				var pos:=Vector2(43.0+ix*0.25,20.0+iy*0.25)
				var got:=points_at(pos,record)
				var want_crab:=not bool(record.claimed) and Crab.near(pos,Crab.crab_cell(record))
				var want_cart:=int(record.stage)<2 and Crab.near(pos,Crab.CART)
				if got.has(UI.POINT)!=want_crab or got.has(UI.CART_POINT)!=want_cart or got.size()!=int(want_crab)+int(want_cart):mismatches+=1
				if got.has(UI.POINT) and got[UI.POINT]!=Vector2(Crab.crab_cell(record))+Vector2(0.5,0.5):wrong_place+=1
				if got.has(UI.CART_POINT) and got[UI.CART_POINT]!=cart_centre:wrong_place+=1
				for id in got:
					var mine:=pos.distance_to(got[id])
					var theirs:=pos.distance_to(SURVEY)
					if survey_cell.has_point(pos) and mine<=theirs:steals+=1
					if is_equal_approx(mine,theirs):ties+=1
		expect(mismatches==0,"Sweep %s: points offered exactly inside Crab.REACH of their own cell (%d mismatches)"%[str(record),mismatches])
		expect(wrong_place==0,"Sweep %s: point positions are the cell centres"%str(record))
		expect(steals==0,"Sweep %s: inside the survey tile the survey point is always strictly nearer (%d steals)"%[str(record),steals])
		if ties>0:note("Record %s: %d sampled positions are equidistant from a crab/cart point and the mine_survey point; main picks the first inserted (mine_survey) on a tie."%[str(record),ties])
	done+=1

# ---------------------------------------------------------------------------
# 4. needs_text / cart_label / can_repair
# ---------------------------------------------------------------------------

func bag(items:Dictionary) -> Dictionary:
	return {"inventory":items}

func expected_needs(items:Dictionary) -> String:
	var parts:PackedStringArray=[]
	for item:String in Crab.REPAIR_COST:
		var need:=int(Crab.REPAIR_COST[item])
		var have:=0
		var value=items.get(item,0)
		if (value is int or value is float) and is_finite(value):have=clampi(int(value),0,need)
		parts.append("%s %d/%d"%[str(UI.ITEM_NAMES.get(item,"?")),have,need])
	return " · ".join(parts)

func check_materials() -> void:
	expect(Crab.REPAIR_COST=={"plank":2,"copper_joint":1},"Contract repair cost: %s"%str(Crab.REPAIR_COST))
	var names_ok:=UI.ITEM_NAMES.size()==Crab.REPAIR_COST.size()
	for item:String in Crab.REPAIR_COST:
		if not UI.ITEM_NAMES.has(item) or str(UI.ITEM_NAMES[item]).is_empty():names_ok=false
	expect(names_ok,"ITEM_NAMES has exactly one non-empty name per REPAIR_COST item")
	expect(UI.needs_text(bag({}))=="木板 0/2 · 銅接頭 0/1","Empty bag: "+UI.needs_text(bag({})))
	expect(UI.needs_text(bag({"plank":1}))=="木板 1/2 · 銅接頭 0/1","One plank: "+UI.needs_text(bag({"plank":1})))
	expect(UI.needs_text(bag({"plank":2,"copper_joint":1}))=="木板 2/2 · 銅接頭 1/1","Exact: "+UI.needs_text(bag({"plank":2,"copper_joint":1})))
	expect(UI.needs_text(bag({"plank":999,"copper_joint":1000000000}))=="木板 2/2 · 銅接頭 1/1","Held count clamps at the need")
	expect(UI.needs_text(bag({"plank":2.0,"copper_joint":1.0}))=="木板 2/2 · 銅接頭 1/1","JSON float counts are read")
	for junk in [-5,"3",NAN,INF,null,[2],{"n":2},true]:
		var items:={"plank":junk,"copper_joint":junk}
		expect(UI.needs_text(bag(items))==expected_needs(items),"Junk count %s -> %s (got %s)"%[str(junk),expected_needs(items),UI.needs_text(bag(items))])
		expect(not UI.can_repair(bag(items)) or (junk is float and junk==INF and false),"Junk count %s can never repair"%str(junk))
		expect(UI.held(bag(items),"plank")>=0,"held() is never negative for %s"%str(junk))
	for player in [{},{"inventory":null},{"inventory":"x"},{"inventory":[]}]:
		expect(UI.needs_text(player)=="木板 0/2 · 銅接頭 0/1" and not UI.can_repair(player),"No usable inventory: zero held, cannot repair (%s)"%str(player))
	for plank in 4:
		for joint in 3:
			var items:={"plank":plank,"copper_joint":joint,"gold_ore":7}
			expect(UI.can_repair(bag(items))==Crab.missing(items).is_empty(),"can_repair mirrors Crab.missing for plank %d joint %d"%[plank,joint])
			expect(UI.can_repair(bag(items))==(plank>=2 and joint>=1),"can_repair truth table plank %d joint %d"%[plank,joint])
			expect(UI.needs_text(bag(items))==expected_needs(items),"needs_text plank %d joint %d"%[plank,joint])
	var short_bag:=bag({"plank":1})
	var full_bag:=bag({"plank":5,"copper_joint":2})
	var l0:=UI.cart_label(rec(0),short_bag)
	var l1:=UI.cart_label(rec(1),short_bag)
	var l1_full:=UI.cart_label(rec(1),full_bag)
	var l2:=UI.cart_label(rec(2),short_bag)
	expect(not l0.is_empty() and not l1.is_empty() and not l2.is_empty() and l0!=l1 and l1!=l2 and l0!=l2,"Cart label is non-empty and distinct per stage: %s | %s | %s"%[l0,l1,l2])
	expect(l1.contains(UI.needs_text(short_bag)) and l1_full.contains(UI.needs_text(full_bag)) and l1!=l1_full,"Stage 1 cart label carries the held/needed counts")
	expect(not l0.contains("/") and not l2.contains("/"),"Stage 0 and 2 cart labels show no material counts")
	expect(UI.cart_label({},short_bag)==l0 and UI.cart_label({"stage":1.0,"claimed":false},short_bag)==l1,"Cart label tolerates a missing/float stage")
	var held_before:=short_bag.duplicate(true)
	UI.needs_text(short_bag)
	UI.can_repair(short_bag)
	UI.cart_label(rec(1),short_bag)
	expect(short_bag==held_before,"Material helpers do not touch the inventory")
	done+=1

# ---------------------------------------------------------------------------
# 5. view_of
# ---------------------------------------------------------------------------

func check_view_of() -> void:
	var cycle:={"open_at":OPEN_AT,"close_at":CLOSE_AT}
	var start:=OPEN_AT-Crab.SHELL_WINDUP
	expect(is_equal_approx(Crab.SHELL_WINDUP,3.0) and is_equal_approx(Crab.SHELL_WINDOW,2.5),"Contract wind-up 3.0 s and window 2.5 s")
	var shape:Dictionary=UI.view_of(rec(1),cycle,98.0,true)
	expect(shape.has("phase") and shape.has("progress") and shape.has("seconds") and shape.has("lift") and shape.has("responding"),"view has phase/progress/seconds/lift/responding: %s"%str(shape))
	var life_bad:=0
	var stage_bad:=0
	for i in 140:
		var now:=95.0+i*0.05
		if phase_of(UI.view_of(rec(1),cycle,now,false))!="":life_bad+=1
		for record in [rec(0),rec(2),rec(2,true),{}]:
			if phase_of(UI.view_of(record,cycle,now,true))!="":stage_bad+=1
	expect(life_bad==0,"Life mode never shows a phase (%d samples did)"%life_bad)
	expect(stage_bad==0,"Stage 0 / 2 / claimed / empty record never shows a phase (%d samples did)"%stage_bad)
	expect(phase_of(UI.view_of(rec(1),{},98.0,true))=="","No watch: no phase")
	# Boundaries.
	var at_start:Dictionary=UI.view_of(rec(1),cycle,start,true)
	expect(phase_of(at_start)==UI.PHASE_WINDUP and is_zero_approx(float(at_start.progress)) and int(at_start.seconds)==3 and is_zero_approx(float(at_start.lift)),"Start of wind-up: progress 0, 3 seconds, shell down (%s)"%str(at_start))
	var just_before:Dictionary=UI.view_of(rec(1),cycle,OPEN_AT-0.001,true)
	expect(phase_of(just_before)==UI.PHASE_WINDUP and int(just_before.seconds)==1 and float(just_before.lift)<=UI.WINDUP_LIFT+0.0001,"Just before open_at is still wind-up with 1 second (%s)"%str(just_before))
	var at_open:Dictionary=UI.view_of(rec(1),cycle,OPEN_AT,true)
	expect(phase_of(at_open)==UI.PHASE_OPEN and is_zero_approx(float(at_open.progress)) and is_equal_approx(float(at_open.lift),1.0),"Exactly open_at is open (%s)"%str(at_open))
	var last:Dictionary=UI.view_of(rec(1),cycle,CLOSE_AT-0.001,true)
	expect(phase_of(last)==UI.PHASE_OPEN and float(last.progress)>0.99 and is_equal_approx(float(last.lift),1.0),"Just before close_at is still open (%s)"%str(last))
	var at_close:Dictionary=UI.view_of(rec(1),cycle,CLOSE_AT,true)
	expect(phase_of(at_close)=="" and is_zero_approx(float(at_close.progress)) and is_zero_approx(float(at_close.lift)) and int(at_close.seconds)==0,"Exactly close_at shows nothing (%s)"%str(at_close))
	expect(phase_of(UI.view_of(rec(1),cycle,CLOSE_AT+50.0,true))=="","Long after close_at shows nothing")
	for pair in [[97.0,3],[97.5,3],[97.99,3],[98.0,2],[98.01,2],[98.99,2],[99.0,1],[99.5,1],[99.99,1]]:
		var view:Dictionary=UI.view_of(rec(1),cycle,float(pair[0]),true)
		expect(int(view.seconds)==int(pair[1]),"seconds at now=%s should be %d (got %d)"%[str(pair[0]),int(pair[1]),int(view.seconds)])
	var lagging:Dictionary=UI.view_of(rec(1),cycle,start-0.4,true)
	expect(phase_of(lagging)==UI.PHASE_WINDUP and is_zero_approx(float(lagging.progress)) and int(lagging.seconds)==3,"Snapshot lagging the reply by 0.4 s: wind-up, progress 0, never more than 3 seconds (%s)"%str(lagging))
	# Sweep.
	var seen_seconds:Array=[]
	var phases:Array=[]
	var order_bad:=0
	var lift_bad:=0
	var range_bad:=0
	var host_bad:=0
	var last_progress:=-1.0
	var last_lift:=-1.0
	var last_phase:=""
	var steps:=int(round((CLOSE_AT+0.5-start)/0.05))
	for i in steps+1:
		var now:=start+i*0.05
		var view:Dictionary=UI.view_of(rec(1),cycle,now,true)
		var phase:=phase_of(view)
		var progress:=float(view.progress)
		var lift:=float(view.lift)
		if phases.is_empty() or phases[-1]!=phase:phases.append(phase)
		if phase!=last_phase:last_progress=-1.0
		if phase!="":
			if progress<last_progress-0.000001:order_bad+=1
			if progress<0.0 or progress>1.0 or not is_finite(progress):range_bad+=1
			last_progress=progress
		if phase==UI.PHASE_WINDUP:
			var seconds:=int(view.seconds)
			if seen_seconds.is_empty() or seen_seconds[-1]!=seconds:seen_seconds.append(seconds)
			if lift<0.0 or lift>UI.WINDUP_LIFT+0.0001 or lift<last_lift-0.000001:lift_bad+=1
		elif phase==UI.PHASE_OPEN:
			if not is_equal_approx(lift,1.0):lift_bad+=1
		elif not is_zero_approx(lift):lift_bad+=1
		last_lift=lift if phase!="" else -1.0
		last_phase=phase
		# The picture agrees with what the host would answer to a tap at the same world time.
		var host:=str(Crab.shell_tap(rec(1),{"open_at":OPEN_AT},NEAR,now).outcome)
		var want:=UI.PHASE_OPEN if host=="soft" else (UI.PHASE_WINDUP if host=="early" else "")
		if phase!=want:host_bad+=1
	expect(phases==[UI.PHASE_WINDUP,UI.PHASE_OPEN,""],"Phase order over a cycle is windup -> open -> nothing: %s"%str(phases))
	expect(seen_seconds==[3,2,1],"seconds counts 3,2,1 over the wind-up: %s"%str(seen_seconds))
	expect(order_bad==0,"progress never goes backwards within a phase (%d times)"%order_bad)
	expect(range_bad==0,"progress stays in 0..1 (%d outside)"%range_bad)
	expect(lift_bad==0,"lift: rising and <= WINDUP_LIFT before open, 1.0 while open, 0 otherwise (%d wrong)"%lift_bad)
	expect(host_bad==0,"Phase matches the host's own tap rule at every sampled time (%d disagree)"%host_bad)
	expect(UI.WINDUP_LIFT>0.0 and UI.WINDUP_LIFT<1.0,"WINDUP_LIFT is a partial lift")
	# A reply-provided window is used as given (close_at is not recomputed locally).
	var long_cycle:={"open_at":200.0,"close_at":207.0}
	expect(phase_of(UI.view_of(rec(1),long_cycle,206.0,true))==UI.PHASE_OPEN and phase_of(UI.view_of(rec(1),long_cycle,207.0,true))=="","close_at comes from the watch, not from a client constant")
	var short_cycle:={"open_at":200.0,"close_at":200.5}
	expect(phase_of(UI.view_of(rec(1),short_cycle,201.0,true))=="","A shorter host window closes when the host says")
	# Garbage.
	var garbage:Array=[{"open_at":NAN,"close_at":CLOSE_AT},{"open_at":OPEN_AT,"close_at":NAN},{"open_at":INF,"close_at":INF},{"open_at":-INF,"close_at":CLOSE_AT},
		{"open_at":OPEN_AT,"close_at":INF},{"open_at":"100","close_at":"102.5"},{"open_at":OPEN_AT},{"close_at":CLOSE_AT},{"open_at":null,"close_at":null},
		{"open_at":OPEN_AT,"close_at":OPEN_AT},{"open_at":OPEN_AT,"close_at":OPEN_AT-1.0},{"open_at":-1.0,"close_at":-1.0},{"open_at":-5.0,"close_at":3.0},
		{"open_at":[1],"close_at":{"a":1}},{"x":1}]
	for bad in garbage:
		var silent:=true
		for now in [0.0,98.0,OPEN_AT,101.0,CLOSE_AT]:
			var view:Dictionary=UI.view_of(rec(1),bad,now,true)
			if phase_of(view)!="" or not is_finite(float(view.progress)) or not is_finite(float(view.lift)):silent=false
		expect(silent,"Garbage watch %s shows nothing"%str(bad))
	for now in [NAN,INF,-INF]:
		var view:Dictionary=UI.view_of(rec(1),cycle,now,true)
		expect(phase_of(view)=="" and is_finite(float(view.progress)) and is_finite(float(view.lift)),"Non-finite now=%s shows nothing"%str(now))
	var negative:Dictionary=UI.view_of(rec(1),cycle,-50.0,true)
	expect(is_finite(float(negative.progress)) and float(negative.progress)>=0.0 and int(negative.seconds)<=3,"Negative now stays finite and bounded (%s)"%str(negative))
	# Time jump: the host clock (new host / rolled-back save / other world) is far behind open_at.
	# The host forgets every wait on restart or reconnect, so no cycle can open more than
	# SHELL_WINDUP (+ snapshot lag) in the future; such a watch is stale and should not draw a ring.
	var stale:Dictionary=UI.view_of(rec(1),cycle,OPEN_AT-60.0,true)
	expect(phase_of(stale)=="","[time-jump] A watch whose open_at is 60 s ahead of the world clock is stale and should show nothing; got phase '%s' seconds %d (frozen at the first second until the player presses)"%[phase_of(stale),int(stale.seconds)])
	# responding only once settled.
	expect(bool(UI.view_of(rec(2),{},0.0,true,true).responding) and bool(UI.view_of(rec(2),{},0.0,false,true).responding),"responding shows once the record is settled")
	expect(not bool(UI.view_of(rec(1),{},0.0,true,true).responding) and not bool(UI.view_of(rec(0),{},0.0,false,true).responding),"responding never shows before stage 2")
	expect(not bool(UI.view_of(rec(2),{},0.0,true,false).responding),"responding off by default")
	var cycle_before:=cycle.duplicate(true)
	UI.view_of(rec(1),cycle,98.0,true)
	expect(cycle==cycle_before,"view_of does not mutate the watch")
	# watch_of
	expect(UI.watch_of({"open_at":OPEN_AT,"close_at":CLOSE_AT})=={"open_at":OPEN_AT,"close_at":CLOSE_AT},"watch_of keeps host times")
	for bad in [{"open_at":-1.0,"close_at":-1.0},{},{"open_at":OPEN_AT},{"open_at":OPEN_AT,"close_at":-1.0},{"open_at":OPEN_AT,"close_at":OPEN_AT},{"open_at":"100","close_at":"103"},{"open_at":NAN,"close_at":CLOSE_AT},{"open_at":OPEN_AT,"close_at":INF}]:
		expect(UI.watch_of(bad).is_empty(),"watch_of(%s) is empty"%str(bad))
	expect(UI.watch_of({"open_at":100,"close_at":103})=={"open_at":100.0,"close_at":103.0},"watch_of accepts integer times")
	done+=1

# ---------------------------------------------------------------------------
# 6. interact_request + interact
# ---------------------------------------------------------------------------

func request_ok(request:Array,action:String,cell:Vector2i,extra:String) -> bool:
	return request.size()==3 and request[0] is String and request[0]==action and request[1] is Vector2i and request[1]==cell and request[2] is String and request[2]==extra

func check_interact() -> void:
	var idle:={"phase":""}
	var winding:={"phase":UI.PHASE_WINDUP}
	var opened:={"phase":UI.PHASE_OPEN}
	expect(Crab.SURVEY_ACTION=="crab_survey" and Crab.REPAIR_ACTION=="crab_repair" and Crab.CLAIM_ACTION=="crab_claim" and Crab.SHELL_ACTION=="crab_shell" and Crab.SHELL_WAIT=="wait" and Crab.SHELL_TAP=="tap","Contract action and extra strings")
	for mode in [false,true]:
		for view in [idle,winding,opened,{}]:
			expect(request_ok(UI.interact_request(rec(0),view,mode),"crab_survey",Crab.CRAB,""),"Stage 0 -> crab_survey at CRAB (adventure=%s view=%s)"%[str(mode),str(view)])
			expect(request_ok(UI.interact_request({},view,mode),"crab_survey",Crab.CRAB,""),"No record -> crab_survey at CRAB (adventure=%s)"%str(mode))
			expect(request_ok(UI.interact_request(rec(2),view,mode),"crab_claim",Crab.CRAB_REST,""),"Stage 2 -> crab_claim at CRAB_REST (adventure=%s view=%s)"%[str(mode),str(view)])
	for view in [idle,winding,opened,{}]:
		expect(request_ok(UI.interact_request(rec(1),view,false),"crab_survey",Crab.CRAB,""),"Life stage 1 -> crab_survey (repeatable), never crab_shell (view=%s)"%str(view))
	expect(request_ok(UI.interact_request(rec(1),idle,true),"crab_shell",Crab.CRAB,"wait"),"Adventure stage 1 idle -> crab_shell wait")
	expect(request_ok(UI.interact_request(rec(1),{},true),"crab_shell",Crab.CRAB,"wait"),"Adventure stage 1 with an empty view -> crab_shell wait")
	expect(request_ok(UI.interact_request(rec(1),winding,true),"crab_shell",Crab.CRAB,"tap"),"Adventure stage 1 during wind-up -> crab_shell tap")
	expect(request_ok(UI.interact_request(rec(1),opened,true),"crab_shell",Crab.CRAB,"tap"),"Adventure stage 1 while open -> crab_shell tap")
	expect(request_ok(UI.interact_request({"stage":1.0,"claimed":false},idle,true),"crab_shell",Crab.CRAB,"wait"),"Float stage 1 is handled")
	# Entry point with a stub main.
	var life:=new_main(snap(NEAR))
	UI.interact(life,UI.POINT)
	expect(life.session.sent==[["crab_survey",Crab.CRAB,""]],"Life stage 0 crab press: %s"%str(life.session.sent))
	life.session.snapshot=snap(BETWEEN,rec(1))
	UI.interact(life,UI.POINT)
	UI.interact(life,UI.POINT)
	UI.interact(life,UI.CART_POINT)
	expect(life.session.sent.slice(1)==[["crab_survey",Crab.CRAB,""],["crab_survey",Crab.CRAB,""],["crab_repair",Crab.CART,""]],"Life stage 1: survey twice, then cart repair with extra \"\": %s"%str(life.session.sent.slice(1)))
	life.session.snapshot=snap(BETWEEN,rec(2))
	UI.interact(life,UI.POINT)
	expect(life.session.sent[-1]==["crab_claim",Crab.CRAB_REST,""],"Life stage 2 crab press claims at CRAB_REST: %s"%str(life.session.sent[-1]))
	var sent_types:=true
	for entry in life.session.sent:
		if not (entry[0] is String and entry[1] is Vector2i and entry[2] is String):sent_types=false
		if not (str(entry[0]) in Crab.ACTIONS or str(entry[0])==Crab.SHELL_ACTION):sent_types=false
	expect(sent_types,"Every perform() call is (contract action, Vector2i, String)")
	expect(life.notices.is_empty(),"interact itself posts no notice (the host reply does)")
	life.free()
	# Unavailable: nothing is sent.
	for change in ["picnic","region","occupied","depth"]:
		var s:=snap(BETWEEN,rec(1),"adventure")
		match change:
			"picnic":s.picnic=false
			"region":s.region_id="mine_4"
			"occupied":s.objects[Crab.tile_key(Crab.CRAB_REST)]={"type":"chest"}
			"depth":s.mine_depths={"unlocked":4}
		var blocked:=new_main(s)
		UI.interact(blocked,UI.POINT)
		UI.interact(blocked,UI.CART_POINT)
		expect(blocked.session.sent.is_empty(),"Unavailable (%s): the interact key sends nothing"%change)
		blocked.free()
	# Adventure flow.
	var adv:=new_main(snap(NEAR,null,"adventure",90.0))
	UI.interact(adv,UI.POINT)
	expect(adv.session.sent[-1]==["crab_survey",Crab.CRAB,""],"Adventure stage 0 still looks first: %s"%str(adv.session.sent[-1]))
	adv.session.snapshot=snap(BETWEEN,rec(1),"adventure",96.9)
	UI.interact(adv,UI.CART_POINT)
	expect(adv.session.sent[-1]==["crab_repair",Crab.CART,""],"Adventure keeps the repair route on the cart: %s"%str(adv.session.sent[-1]))
	UI.interact(adv,UI.POINT)
	expect(adv.session.sent[-1]==["crab_shell",Crab.CRAB,"wait"],"Adventure stage 1 without a cycle waits: %s"%str(adv.session.sent[-1]))
	UI.interact(adv,UI.POINT)
	expect(adv.session.sent[-1]==["crab_shell",Crab.CRAB,"wait"],"No windup reply yet: still wait (the client never assumes a cycle started)")
	UI.handle_result(adv,"crab_shell",windup())
	adv.session.snapshot=snap(BETWEEN,rec(1),"adventure",98.0)
	UI.interact(adv,UI.POINT)
	expect(adv.session.sent[-1]==["crab_shell",Crab.CRAB,"tap"],"During the wind-up the key taps (host answers early at no cost): %s"%str(adv.session.sent[-1]))
	adv.session.snapshot=snap(BETWEEN,rec(1),"adventure",OPEN_AT)
	UI.interact(adv,UI.POINT)
	expect(adv.session.sent[-1]==["crab_shell",Crab.CRAB,"tap"],"At open_at the key taps: %s"%str(adv.session.sent[-1]))
	adv.session.snapshot=snap(BETWEEN,rec(1),"adventure",CLOSE_AT-0.01)
	UI.interact(adv,UI.POINT)
	expect(adv.session.sent[-1]==["crab_shell",Crab.CRAB,"tap"],"Just before close_at the key taps")
	UI.interact(adv,UI.CART_POINT)
	expect(adv.session.sent[-1]==["crab_repair",Crab.CART,""],"The cart still repairs during a cycle")
	adv.session.snapshot=snap(BETWEEN,rec(1),"adventure",CLOSE_AT)
	UI.interact(adv,UI.POINT)
	expect(adv.session.sent[-1]==["crab_shell",Crab.CRAB,"wait"],"After close_at the key waits again (retry): %s"%str(adv.session.sent[-1]))
	adv.session.snapshot=snap(BETWEEN,rec(2),"adventure",CLOSE_AT+1.0)
	UI.interact(adv,UI.POINT)
	expect(adv.session.sent[-1]==["crab_claim",Crab.CRAB_REST,""],"Adventure stage 2 claims at CRAB_REST: %s"%str(adv.session.sent[-1]))
	adv.free()
	# A cycle remembered from an adventure world is never used in a life world.
	var mixed:=new_main(snap(NEAR,rec(1),"adventure",97.0))
	UI.handle_result(mixed,"crab_shell",windup())
	mixed.session.snapshot=snap(NEAR,rec(1),"life",98.0)
	UI.interact(mixed,UI.POINT)
	expect(mixed.session.sent[-1]==["crab_survey",Crab.CRAB,""],"Life world never sends crab_shell even with a remembered cycle: %s"%str(mixed.session.sent[-1]))
	mixed.free()
	done+=1

# ---------------------------------------------------------------------------
# 7. handle_result
# ---------------------------------------------------------------------------

func check_handle_result() -> void:
	var hammer:=[Crab.CUE_HAMMER,Crab.CUE_WHEEL,Crab.CUE_SCUTTLE]
	var soft:=[Crab.CUE_SOFT,Crab.CUE_WHEEL,Crab.CUE_SCUTTLE]
	# [outcome, ok, stage, claimed, cues, missing] : replies with no running cycle (-1/-1).
	var rows:Array=[
		["look",true,1,false,[Crab.CUE_CLACK],{}],
		["alert",true,1,false,[Crab.CUE_CLACK],{}],
		["settled",true,2,false,[],{}],
		["settled",false,2,false,[],{}],
		["too_early",false,0,false,[],{}],
		["short",false,1,false,[],{"plank":2,"copper_joint":1}],
		["repair",true,2,false,hammer,{}],
		["waiting",false,1,false,[],{}],
		["claim",true,2,true,[Crab.CUE_CHIME],{}],
		["claimed",false,2,true,[],{}],
		["full",false,2,false,[],{}],
		["far",false,1,false,[],{}],
		["unavailable",false,0,false,[],{}],
		["occupied",false,1,false,[],{}],
		["invalid",false,1,false,[],{}],
		["life_mode",false,1,false,[],{}],
		["late",false,1,false,[],{}],
		["soft",true,2,false,soft,{}],
	]
	for row in rows:
		var outcome:=str(row[0])
		var main:=new_main(snap(NEAR,rec(1),"adventure",98.0,{"plank":1}))
		UI.handle_result(main,"crab_shell",windup())
		expect(watch(main)=={"open_at":OPEN_AT,"close_at":CLOSE_AT},"[%s] setup: windup reply stored the host times"%outcome)
		var before:Dictionary=main.session.snapshot.duplicate(true)
		var sent_before:=main.session.sent.size()
		var result:=reply(outcome,bool(row[1]),int(row[2]),bool(row[3]),row[4],-1.0,-1.0,row[5])
		var result_before:=result.duplicate(true)
		UI.handle_result(main,"crab_any",result)
		expect(watch(main).is_empty(),"[%s] a reply with open_at/close_at -1 leaves no cycle (got %s)"%[outcome,str(watch(main))])
		expect(main.session.snapshot==before,"[%s] the client does not touch stage / claimed / inventory in the snapshot"%outcome)
		expect(result==result_before,"[%s] the reply dictionary is not mutated"%outcome)
		expect(main.session.sent.size()==sent_before,"[%s] handling a reply sends nothing by itself"%outcome)
		expect(main.notices.is_empty(),"[%s] handling a reply posts no extra notice (main shows the host message)"%outcome)
		# The ring is gone silently; the sidestep frame shows only after repair / soft.
		main.session.snapshot=snap(NEAR,rec(int(row[2]),bool(row[3])),"adventure",98.2)
		var view:Dictionary=UI.view_state(main)
		expect(phase_of(view)=="","[%s] no ring after the cycle was cleared"%outcome)
		expect(bool(view.get("responding",false))==(outcome in ["repair","soft"]),"[%s] responding frame only for repair/soft (got %s)"%[outcome,str(view.get("responding"))])
		expect(main.notices.is_empty(),"[%s] clearing through a reply is silent (no cancel/expired notice): %s"%[outcome,str(main.notices)])
		expect(not JSON.stringify(main.get_meta(UI.META,{})).contains(ME),"[%s] UI state holds no player id"%outcome)
		main.free()
	# Replies that still carry the running cycle keep it.
	for row in [["watching",false],["early",false],["short",false],["far",false],["alert",true]]:
		var outcome:=str(row[0])
		var main:=new_main(snap(NEAR,rec(1),"adventure",OPEN_AT+0.5))
		UI.handle_result(main,"crab_shell",windup())
		expect(phase_of(UI.view_state(main))==UI.PHASE_OPEN and count(main,main.binding_text(UI.OPEN_NOTICE))==1,"[%s+times] setup: open and announced once"%outcome)
		var before:Dictionary=main.session.snapshot.duplicate(true)
		UI.handle_result(main,"crab_shell",reply(outcome,bool(row[1]),1,false,[],OPEN_AT,CLOSE_AT))
		expect(watch(main)=={"open_at":OPEN_AT,"close_at":CLOSE_AT},"[%s+times] the cycle is kept"%outcome)
		expect(phase_of(UI.view_state(main))==UI.PHASE_OPEN,"[%s+times] the ring is still open"%outcome)
		expect(main.notices.size()==1,"[%s+times] same cycle is not announced again: %s"%[outcome,str(main.notices)])
		expect(main.session.snapshot==before,"[%s+times] snapshot untouched"%outcome)
		main.free()
	# `early` during the wind-up keeps the countdown exactly as it was.
	var early:=new_main(snap(NEAR,rec(1),"adventure",98.0))
	UI.handle_result(early,"crab_shell",windup())
	var view_before:Dictionary=UI.view_state(early)
	UI.handle_result(early,"crab_shell",reply("early",false,1,false,[],OPEN_AT,CLOSE_AT))
	var view_after:Dictionary=UI.view_state(early)
	expect(phase_of(view_after)==UI.PHASE_WINDUP and view_after==view_before and early.notices.is_empty(),"early keeps the wind-up unchanged and costs nothing: %s"%str(view_after))
	early.free()
	# Only the reply's open_at/close_at drive the ring.
	var odd:=new_main(snap(NEAR,rec(1),"adventure",200.0))
	UI.handle_result(odd,"crab_shell",windup(205.0,212.0))
	expect(watch(odd)=={"open_at":205.0,"close_at":212.0},"The stored cycle is exactly the reply's times: %s"%str(watch(odd)))
	UI.handle_result(odd,"crab_shell",reply("windup",true,1,false,[Crab.CUE_RUMBLE],-1.0,-1.0))
	expect(watch(odd).is_empty() and phase_of(UI.view_state(odd))=="","A windup reply without times draws no ring (no client-invented timing)")
	UI.handle_result(odd,"crab_shell",reply("windup",true,1,false,[Crab.CUE_RUMBLE],205.0,-1.0))
	expect(watch(odd).is_empty(),"A windup reply with open_at but no close_at draws no ring")
	var stringy:=windup()
	stringy.crab.open_at="100"
	stringy.crab.close_at="102.5"
	UI.handle_result(odd,"crab_shell",stringy)
	expect(watch(odd).is_empty(),"Non-numeric times draw no ring")
	var no_times:=windup()
	no_times.crab.erase("open_at")
	no_times.crab.erase("close_at")
	UI.handle_result(odd,"crab_shell",no_times)
	expect(watch(odd).is_empty(),"Missing time fields draw no ring")
	odd.free()
	# Replies that are not crab replies change nothing and create no state.
	var plain:=new_main(snap(NEAR,rec(1),"adventure",98.0))
	UI.handle_result(plain,"mine_survey",{"ok":true,"message":"x"})
	UI.handle_result(plain,"crab_survey",{"ok":false,"message":"x","crab":"oops"})
	UI.handle_result(plain,"crab_survey",{"ok":false,"message":"x","crab":null})
	UI.handle_result(plain,"crab_survey",{})
	expect(not plain.has_meta(UI.META),"Results without a crab dictionary create no state")
	UI.handle_result(plain,"crab_shell",windup())
	UI.handle_result(plain,"mine_survey",{"ok":true,"message":"x"})
	UI.handle_result(plain,"travel",{"ok":true,"message":"x","shy":{"outcome":"start","since":5.0}})
	expect(watch(plain)=={"open_at":OPEN_AT,"close_at":CLOSE_AT},"Other actions' results leave a running cycle alone")
	# Junk cue lists are harmless.
	for cues in ["x",null,[1,null,"bogus",["crab_clack"]],{"a":1}]:
		var junk:=reply("alert",true,1,false,[],OPEN_AT,CLOSE_AT)
		junk.crab.cues=cues
		UI.handle_result(plain,"crab_survey",junk)
	UI.handle_result(plain,"crab_survey",{"crab":{}})
	expect(watch(plain).is_empty(),"A crab reply with no fields is treated as 'no cycle' and does not crash")
	plain.free()
	# Stage is never taken from the reply: the snapshot stays the authority.
	var lagged:=new_main(snap(NEAR,rec(1),"adventure",OPEN_AT+1.0))
	UI.handle_result(lagged,"crab_shell",windup())
	UI.handle_result(lagged,"crab_shell",reply("soft",true,2,false,soft))
	expect(UI.record_of(lagged.session.snapshot,ME)==rec(1),"After soft the client record still comes from the (older) snapshot")
	UI.interact(lagged,UI.POINT)
	expect(lagged.session.sent[-1]==["crab_shell",Crab.CRAB,"wait"],"Until the snapshot shows stage 2 the key follows the snapshot (host answers 'settled', no cost): %s"%str(lagged.session.sent[-1]))
	expect(not bool(UI.view_state(lagged).get("responding",false)),"responding waits for the snapshot to show stage 2")
	lagged.session.snapshot=snap(NEAR,rec(2),"adventure",OPEN_AT+1.2)
	expect(bool(UI.view_state(lagged).get("responding",false)),"responding shows once the snapshot is settled")
	lagged.free()
	# Race: the ring already expired locally (notice shown), then the host's `late` reply to a tap
	# sent just before arrives. world.gd keeps an expired _crab_watch entry until the player walks
	# off, so _crab_reply still fills open_at/close_at with the OLD cycle's times.
	var race:=new_main(snap(NEAR,rec(1),"adventure",CLOSE_AT-0.05))
	UI.handle_result(race,"crab_shell",windup())
	UI.view_state(race)
	UI.interact(race,UI.POINT)
	race.session.snapshot=snap(NEAR,rec(1),"adventure",CLOSE_AT+0.1)
	UI.view_state(race)
	expect(count(race,UI.EXPIRED_NOTICE)==1,"Race setup: the ring expired locally with one retry notice")
	UI.handle_result(race,"crab_shell",reply("late",false,1,false,[],OPEN_AT,CLOSE_AT))
	UI.view_state(race)
	UI.view_state(race)
	expect(count(race,UI.EXPIRED_NOTICE)==1,"[stale-late] a `late` reply that still carries the expired cycle's times must not announce the expiry a second time (got %d retry notices)"%count(race,UI.EXPIRED_NOTICE))
	expect(phase_of(UI.view_state(race))=="","[stale-late] no ring from the expired times")
	UI.interact(race,UI.POINT)
	expect(race.session.sent[-1]==["crab_shell",Crab.CRAB,"wait"],"[stale-late] the next press waits again")
	race.free()
	# Audio: the reply's cues reach the crab voice (first cue; later ones need main in the tree).
	var sound:=FakeSound.new()
	root.add_child(sound)
	if sound.is_inside_tree():
		var loud:=new_main(snap(NEAR,rec(1),"adventure",98.0))
		loud.sound=sound
		for row in [["look",[Crab.CUE_CLACK]],["repair",hammer],["claim",[Crab.CUE_CHIME]],["windup",[Crab.CUE_RUMBLE]],["soft",soft]]:
			UI.handle_result(loud,"crab_any",reply(str(row[0]),true,1,false,row[1]))
			var voice:=sound.get_node_or_null(Audio.PLAYER_NAME) as AudioStreamPlayer
			expect(voice!=null and voice.stream==Audio.make_stream(str(row[1][0])),"Cue for %s starts with %s"%[str(row[0]),str(row[1][0])])
		var voice_now:=sound.get_node_or_null(Audio.PLAYER_NAME) as AudioStreamPlayer
		if voice_now!=null:voice_now.stream=null
		UI.handle_result(loud,"crab_any",reply("too_early",false,0))
		expect(voice_now!=null and voice_now.stream==null,"A reply without cues plays nothing")
		# The open notice comes with its own clack.
		UI.handle_result(loud,"crab_shell",reply("windup",true,1,false,[],OPEN_AT,CLOSE_AT))
		loud.session.snapshot=snap(NEAR,rec(1),"adventure",OPEN_AT+0.1)
		UI.view_state(loud)
		expect(voice_now!=null and voice_now.stream==Audio.make_stream(Crab.CUE_CLACK),"Shell opening plays an audible cue as well as the notice")
		sound.level=0.0
		if voice_now!=null:voice_now.stream=null
		UI.handle_result(loud,"crab_any",reply("look",true,1,false,[Crab.CUE_CLACK]))
		expect(voice_now!=null and voice_now.stream==null,"Muted: no cue is started")
		loud.free()
	else:
		note("Audio routing checks skipped: the stub sound node could not enter the tree in _initialize.")
	sound.queue_free()
	done+=1

# ---------------------------------------------------------------------------
# 8. view_state / refresh
# ---------------------------------------------------------------------------

func check_view_state() -> void:
	var crab_centre:=Vector2(Crab.CRAB)+Vector2(0.5,0.5)
	# No state yet / no session / freed main.
	var blank:=new_main(snap(NEAR,rec(1),"adventure",98.0))
	expect(UI.view_state(blank)=={} and not blank.has_meta(UI.META),"No reply seen yet: empty view and no state is created")
	UI.refresh(blank)
	expect(not blank.has_meta(UI.META),"refresh without state creates none")
	expect(UI.view_state(null)=={},"view_state(null) is empty")
	blank.free()
	expect(UI.view_state(blank)=={},"view_state on a freed main is empty")
	# Walk away during the wind-up.
	var main:=new_main(snap(NEAR,rec(1),"adventure",97.0))
	UI.handle_result(main,"crab_shell",windup())
	var first:Dictionary=UI.view_state(main)
	expect(phase_of(first)==UI.PHASE_WINDUP and int(first.seconds)==3 and main.notices.is_empty(),"Wind-up starts with 3 seconds and no notice: %s"%str(first))
	main.session.snapshot=snap(crab_centre+Vector2(0,1.79),rec(1),"adventure",97.5)
	expect(phase_of(UI.view_state(main))==UI.PHASE_WINDUP and main.notices.is_empty(),"1.79 from the crab keeps the ring (host keeps the wait too)")
	main.session.snapshot=snap(crab_centre+Vector2(0,1.81),rec(1),"adventure",98.0)
	var before:Dictionary=main.session.snapshot.duplicate(true)
	var gone:Dictionary=UI.view_state(main)
	expect(phase_of(gone)=="" and watch(main).is_empty(),"1.81 from the crab drops the ring")
	expect(main.notices.size()==1 and count(main,UI.CANCEL_NOTICE)==1,"Walking away posts the cancel notice once: %s"%str(main.notices))
	expect(main.notices.size()==1 and bool(main.notices[0][1]),"The cancel notice is a gentle (success-style) notice, not an error")
	for i in 5:UI.view_state(main)
	main.session.snapshot=snap(NEAR,rec(1),"adventure",98.5)
	for i in 5:UI.view_state(main)
	expect(main.notices.size()==1 and phase_of(UI.view_state(main))=="","The cancel notice is not repeated and coming back does not revive the ring")
	UI.interact(main,UI.POINT)
	expect(main.session.sent[-1]==["crab_shell",Crab.CRAB,"wait"],"After walking away the key waits again")
	# Second cycle: open notice once, then expiry once.
	UI.handle_result(main,"crab_shell",windup(110.0,112.5))
	main.session.snapshot=snap(NEAR,rec(1),"adventure",109.9)
	UI.view_state(main)
	expect(main.notices.size()==1,"No open notice during the wind-up")
	main.session.snapshot=snap(NEAR,rec(1),"adventure",110.0)
	var open_view:Dictionary=UI.view_state(main)
	var open_text:=main.binding_text(UI.OPEN_NOTICE)
	expect(phase_of(open_view)==UI.PHASE_OPEN and count(main,open_text)==1 and main.notices.size()==2,"Opening posts the open notice once: %s"%str(main.notices))
	expect(open_text.contains("E") and not open_text.contains("{interact}") and count(main,UI.OPEN_NOTICE)==0,"The open notice names the real interact binding")
	for i in 6:
		main.session.snapshot=snap(NEAR,rec(1),"adventure",110.0+i*0.4)
		UI.view_state(main)
	expect(main.notices.size()==2,"The open notice fires once per cycle")
	main.session.snapshot=snap(NEAR,rec(1),"adventure",112.5)
	var closed:Dictionary=UI.view_state(main)
	expect(phase_of(closed)=="" and watch(main).is_empty() and count(main,UI.EXPIRED_NOTICE)==1 and main.notices.size()==3,"Passing close_at drops the ring with the retry notice once: %s"%str(main.notices))
	for i in 5:UI.view_state(main)
	main.session.snapshot=snap(NEAR,rec(1),"adventure",130.0)
	UI.view_state(main)
	expect(main.notices.size()==3,"The retry notice is not repeated")
	expect(bool(main.notices[2][1]),"The retry notice is gentle (success-style)")
	# Third cycle (retry without penalty): the open notice fires again.
	UI.interact(main,UI.POINT)
	expect(main.session.sent[-1]==["crab_shell",Crab.CRAB,"wait"],"Retry sends wait again")
	UI.handle_result(main,"crab_shell",windup(133.0,135.5))
	main.session.snapshot=snap(NEAR,rec(1),"adventure",133.2)
	expect(phase_of(UI.view_state(main))==UI.PHASE_OPEN and count(main,open_text)==2,"A second cycle announces its opening again: %s"%str(main.notices))
	# A snapshot that skips the whole window goes straight to the retry notice.
	UI.handle_result(main,"crab_shell",windup(140.0,142.5))
	main.session.snapshot=snap(NEAR,rec(1),"adventure",139.0)
	UI.view_state(main)
	main.session.snapshot=snap(NEAR,rec(1),"adventure",150.0)
	UI.view_state(main)
	expect(count(main,open_text)==2 and count(main,UI.EXPIRED_NOTICE)==2,"A time jump past the window expires it without a late 'open' notice")
	var all_text:=""
	for entry in main.notices:all_text+=str(entry[0])
	for bad in ["失敗","扣","傷害","懲罰","生命"]:expect(not all_text.contains(bad),"Notices carry no penalty wording (%s)"%bad)
	expect(not JSON.stringify(main.get_meta(UI.META,{})).contains(ME),"UI state never holds a player id")
	main.free()
	# view_state never mutates the snapshot.
	var pure:=new_main(snap(NEAR,rec(1),"adventure",98.0,{"plank":2,"copper_joint":1}))
	UI.handle_result(pure,"crab_shell",windup())
	var pure_before:Dictionary=pure.session.snapshot.duplicate(true)
	UI.view_state(pure)
	UI.refresh(pure)
	UI.interact(pure,UI.POINT)
	UI.interact(pure,UI.CART_POINT)
	expect(pure.session.snapshot==pure_before,"view_state / refresh / interact leave the snapshot untouched")
	# Own position missing: the ring is kept rather than cancelled on bad data.
	pure.session.snapshot.players.p1.erase("x")
	expect(phase_of(UI.view_state(pure))==UI.PHASE_WINDUP and pure.notices.is_empty(),"No own position in the snapshot does not cancel the ring")
	pure.free()
	# refresh: silent drops.
	for change in ["occupied","stage2","stage0","life","region","picnic","depth","no_player"]:
		var r:=new_main(snap(NEAR,rec(1),"adventure",98.0))
		UI.handle_result(r,"crab_shell",windup())
		UI.refresh(r)
		expect(phase_of(UI.view_state(r))==UI.PHASE_WINDUP and r.notices.is_empty(),"[refresh %s] setup: refresh keeps a valid running cycle"%change)
		var s:=snap(NEAR,rec(1),"adventure",98.5)
		match change:
			"occupied":s.ground[Crab.tile_key(Crab.CART)]={"type":"floor"}
			"stage2":s.players.p1.stone_crab=rec(2)
			"stage0":s.players.p1.erase("stone_crab")
			"life":s.world_mode="life"
			"region":s.region_id="mine_4"
			"picnic":s.picnic=false
			"depth":s.mine_depths={"unlocked":4}
			"no_player":s.players.erase(ME)
		r.session.snapshot=s
		UI.refresh(r)
		expect(watch(r).is_empty(),"[refresh %s] the cycle is forgotten"%change)
		expect(r.notices.is_empty(),"[refresh %s] ...silently"%change)
		expect(phase_of(UI.view_state(r))=="" and r.notices.is_empty(),"[refresh %s] no ring and no notice afterwards"%change)
		# Back in a valid state the old cycle must not come back.
		r.session.snapshot=snap(NEAR,rec(1),"adventure",99.0)
		UI.refresh(r)
		expect(phase_of(UI.view_state(r))=="" and r.notices.is_empty(),"[refresh %s] the forgotten cycle does not reappear"%change)
		r.free()
	# Without a refresh in between, view_state alone still shows nothing when unavailable.
	var hidden:=new_main(snap(NEAR,rec(1),"adventure",98.0))
	UI.handle_result(hidden,"crab_shell",windup())
	hidden.session.snapshot=snap(NEAR,rec(1),"adventure",98.5)
	hidden.session.snapshot.region_id="mine_4"
	expect(UI.view_state(hidden)=={} and hidden.notices.is_empty(),"view_state is empty outside the encounter")
	hidden.session.snapshot=snap(NEAR,rec(1),"life",98.5)
	expect(phase_of(UI.view_state(hidden))=="","view_state shows no ring in a life world")
	hidden.session.snapshot=snap(NEAR,rec(2),"adventure",98.5)
	expect(phase_of(UI.view_state(hidden))=="","view_state shows no ring once settled")
	hidden.free()
	# Reconnect mid-cycle: the host dropped the wait (Session calls crab_forget). The client still
	# shows its ring until the first tap is answered `late` with -1; that press must cost nothing.
	var back:=new_main(snap(NEAR,rec(1),"adventure",98.0))
	UI.handle_result(back,"crab_shell",windup())
	back.session.snapshot=snap(NEAR,rec(1),"adventure",98.4)
	UI.refresh(back)
	if phase_of(UI.view_state(back))==UI.PHASE_WINDUP:
		note("Reconnect mid-cycle: refresh() has no signal that the host forgot the wait, so the ring keeps counting; the first tap is answered `late` (-1) and clears it. No cost, one wasted press.")
	UI.interact(back,UI.POINT)
	UI.handle_result(back,"crab_shell",reply("late",false,1))
	expect(watch(back).is_empty() and phase_of(UI.view_state(back))=="" and back.notices.is_empty(),"Reconnect mid-cycle: the host's `late` clears the leftover ring silently")
	UI.interact(back,UI.POINT)
	expect(back.session.sent[-1]==["crab_shell",Crab.CRAB,"wait"],"...and the next press simply waits again")
	back.free()
	done+=1

# ---------------------------------------------------------------------------
# 9. Labels
# ---------------------------------------------------------------------------

func check_labels() -> void:
	var cycle:={"open_at":OPEN_AT,"close_at":CLOSE_AT}
	var idle:={"phase":""}
	var labels:Dictionary={
		"stage 0":UI.label(rec(0),idle,false),
		"stage 1 life":UI.label(rec(1),idle,false),
		"stage 1 adventure idle":UI.label(rec(1),idle,true),
		"wind-up 3":UI.label(rec(1),UI.view_of(rec(1),cycle,97.2,true),true),
		"wind-up 2":UI.label(rec(1),UI.view_of(rec(1),cycle,98.2,true),true),
		"wind-up 1":UI.label(rec(1),UI.view_of(rec(1),cycle,99.2,true),true),
		"open":UI.label(rec(1),UI.view_of(rec(1),cycle,100.2,true),true),
		"stage 2 gift":UI.label(rec(2),idle,false),
		"stage 2 claimed":UI.label(rec(2,true),idle,false),
	}
	var seen:Dictionary={}
	for state:String in labels:
		var text:=str(labels[state])
		expect(not text.strip_edges().is_empty(),"Label for %s is not empty"%state)
		expect(not seen.has(text),"Label for %s is distinct (same text as %s: %s)"%[state,str(seen.get(text,"")),text])
		seen[text]=state
	for n in [3,2,1]:
		expect(str(labels["wind-up %d"%n]).contains(str(n)),"Wind-up label shows %d remaining second(s): %s"%[n,str(labels["wind-up %d"%n])])
	expect(UI.label(rec(0),idle,true)==labels["stage 0"] and UI.label({},{},false)==labels["stage 0"],"Stage 0 label is the same in both modes and for an empty record")
	expect(UI.label(rec(1),UI.view_of(rec(1),cycle,98.2,false),false)==labels["stage 1 life"],"Life mode never shows a countdown label")
	expect(UI.label(rec(2),{"phase":UI.PHASE_OPEN},true)==labels["stage 2 gift"] and UI.label(rec(2,true),{"phase":UI.PHASE_WINDUP,"seconds":2},true)==labels["stage 2 claimed"],"Stage 2 labels ignore any leftover phase")
	expect(str(labels["stage 0"]).contains("看看牠") and str(labels["stage 2 gift"]).contains("收下小禮物"),"Contract wording for look / gift is used")
	var bags:Dictionary={"empty":{"inventory":{}},"full":{"inventory":{"plank":2,"copper_joint":1}}}
	var carts:Dictionary={"cart stage 0":UI.cart_label(rec(0),bags.empty),"cart stage 1 empty bag":UI.cart_label(rec(1),bags.empty),
		"cart stage 1 full bag":UI.cart_label(rec(1),bags.full),"cart stage 2":UI.cart_label(rec(2),bags.empty)}
	for state:String in carts:
		var text:=str(carts[state])
		expect(not text.strip_edges().is_empty(),"Label for %s is not empty"%state)
		expect(not seen.has(text),"Label for %s is distinct (same text as %s)"%[state,str(seen.get(text,""))])
		seen[text]=state
	expect(str(carts["cart stage 1 empty bag"]).contains("修"),"Stage 1 cart label says it can be mended")
	var all:Dictionary=labels.duplicate()
	all.merge(carts)
	for state:String in all:
		var text:=str(all[state])
		for bad in ["失敗","扣血","傷害","懲罰"]:expect(not text.contains(bad),"Label for %s has no penalty wording (%s)"%[state,bad])
		if width(text)>16.0:note("Label for %s is %.1f full-width characters (over 16), a fit risk at 1024x640 with large text: %s"%[state,width(text),text])
	for text in [UI.OPEN_NOTICE,UI.EXPIRED_NOTICE,UI.CANCEL_NOTICE]:
		expect(not text.is_empty(),"Notice text exists")
	expect(UI.OPEN_NOTICE!=UI.EXPIRED_NOTICE and UI.EXPIRED_NOTICE!=UI.CANCEL_NOTICE and UI.OPEN_NOTICE!=UI.CANCEL_NOTICE,"Three distinct notices")
	expect(UI.OPEN_NOTICE.contains("{interact}"),"The open notice has the binding placeholder")
	done+=1

# ---------------------------------------------------------------------------
# 10. Item names against World.NAMES
# ---------------------------------------------------------------------------

func check_item_names() -> void:
	var script:=load("res://scripts/world.gd") as Script
	if script==null:
		expect(false,"world.gd could not be loaded for the item name comparison")
		done+=1
		return
	var names=script.get_script_constant_map().get("NAMES")
	if not names is Dictionary:
		expect(false,"World.NAMES is not a constant Dictionary; item names not compared")
		done+=1
		return
	for item:String in Crab.REPAIR_COST:
		expect(names.has(item) and str(names.get(item,""))==str(UI.ITEM_NAMES.get(item,"?")),"ITEM_NAMES[%s] '%s' equals World.NAMES '%s'"%[item,str(UI.ITEM_NAMES.get(item,"?")),str(names.get(item,"<missing>"))])
	expect(names.has(Crab.REWARD_ITEM) and not str(names.get(Crab.REWARD_ITEM,"")).is_empty(),"The gift item %s has a World.NAMES entry"%Crab.REWARD_ITEM)
	expect(Crab.REWARD_ITEM=="gold_ore" and Crab.REWARD_COUNT==2,"Contract gift: gold_ore x2")
	done+=1
