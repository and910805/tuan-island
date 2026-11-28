extends "res://tests/test_earned_tea_collection.gd"
## T069 gated style piece (B): 不完美的茶亭 (Industry.IMPERFECT_TEA_PAVILION), earned end to end.
## CANDIDATE: UNCOMPILED / UNEXECUTED. Written under an 8-hour soak; never loaded by Godot.
## Requires the sibling candidate test_earned_tea_collection.gd installed in game/tests first
## (it extends the canonical test_earned_coast_collection.gd, which extends test_flower_journey.gd).
##
## PROGRAM VERIFICATION WITH AN ACCELERATED IN-PROCESS CLOCK, NOT HUMAN PACING.
## Fresh World + default kit; chapter_one() earned; tea letter, Yingge, tea batches, grove, bamboo, clay,
## cotton, loom, hardwood all inherited from the tea candidate (every material via World.act).
## This file adds, in the SAME live World:
##   * +30 bamboo and +8 cotton cloth on top of the 11-piece shopping list (World.BUILD pavilion, world.gd:455),
##     wood 10 comes from build_piece -> spend_cost -> want("wood") (axe on trees).
##   * chacha trust earned by real daily resident_talk + resident_gift at 貓空 (talk once/day, gift once/day,
##     liked 茶葉 +3, resident_bond.gd:323-343), 14 points = stage 3 (THRESHOLDS[2], resident_bond.gd:63),
##     leaves from real tea_pick (tea_ceramics.gd:205-210), days via World.step(DAY_SECONDS).
##   * resident_goal "chacha:3::012" (resident_goals.gd:301-303 steps, :930 apply, :975 stores topics).
##   * build of the 3x3 pavilion, standable/walk-through asserts (as test_imperfect_tea_pavilion.gd:339-353
##     but via real movement from a real position), pavilion_inspect (world.gd:3045), World.save(), reload.
## NOTHING writes inventory, coins, flags, goals, bonds, objects, position or world time.

const RBond:=World.RESIDENT_BOND
const KIND:=Ind.IMPERFECT_TEA_PAVILION
const PAVILION_COST:Dictionary={"bamboo":30,"wood":10,"cotton_cloth":8}

var days_advanced:=0
var gifts_given:Array=[]
var leaf_picks:=0
var pavilion_cell:=NONE
var tea_days:=0

func finish() -> void:
	print("EARNED_TEA_PAVILION stats days_advanced=%d gifts=%s leaf_picks=%d chacha_points=%d chacha_goals=%s pavilion_cell=%s"%[days_advanced,JSON.stringify(gifts_given),leaf_picks,RBond.points(person(),"chacha") if world.state.players.has(tok) else -1,JSON.stringify(Goals.done(person(),"chacha")) if world.state.players.has(tok) else "{}",str(pavilion_cell)])
	super()

## The parent lists are summed from BUILT_KINDS; the pavilion adds its own bamboo and cloth.
func bamboo_total_needed() -> int:
	return super()+int(PAVILION_COST.bamboo)

func cotton_total_needed() -> int:
	return super()+int(PAVILION_COST.cotton_cloth)

# ---------------------------------------------------------------- helpers

func gift_item(resident:String) -> String:
	for item:String in RBond.gift_items(resident):
		if held(item)>0:return item
	return ""

## Non-asserting pick: first ready tea bush (a bush on cooldown is not a failure of the journey).
func pick_leaves() -> void:
	for node:Vector2i in Tea.TEA_NODES:
		walk_to(node)
		if failed:return
		actions+=1
		var result:=world.act(tok,"tea-pavilion-pick-%d"%actions,"tea_pick",node,"")
		if result.ok:
			leaf_picks+=1
			return

func standing_cells(anchor:Vector2i) -> Array[Vector2i]:
	var cells:Array[Vector2i]=[]
	for offset:Vector2i in Ind.station_cells(KIND):cells.append(anchor+offset)
	return cells

func piece_ok(w:World,anchor:Vector2i) -> bool:
	var cells:Array=Ind.station_cells(KIND)
	for part in cells.size():
		var tile:Vector2i=anchor+Vector2i(cells[part])
		var piece:Dictionary=w.state.objects.get(World.key(tile),{})
		if piece.get("type")!=KIND or piece.get("owner")!=tok or int(piece.get(Ind.square_part_field(KIND),-1))!=part:return false
	return true

## 3x3 candidate whose nine cells are free of everything cell_free() checks AND of the shelter's own
## essential-cell rule (world.gd:2575-2609, static so no private _region is needed).
func pavilion_site() -> Vector2i:
	for attempt in 12:
		var anchor:=site("imperfect tea pavilion %d"%attempt)
		if anchor==NONE:return NONE
		var clear:=true
		for tile in standing_cells(anchor):
			if not World.essential_cell_reason(world.state,"home",tile).is_empty() or world.protected(tile) or world.blocked(tile):clear=false
		if clear:return anchor
	expect(false,"no essential-cell-free 3x3 for the pavilion in 12 candidate blocks")
	return NONE

# ---------------------------------------------------------------- phases

## Parent: asserts the pavilion is still refused with LOCK_MESSAGE and that 11 of 12 pieces are acquired.
## Then this override earns chacha stage 3 and builds the 12th.
func phase_gates_late() -> void:
	super()
	if failed:return
	expect(not Goals.done(person(),"chacha").has(3),"chacha stage 3 not done before the tea party")
	earn_tea_party()
	if failed:return
	return_home_for_pavilion()
	if failed:return
	build_pavilion()
	if failed:return
	check_walkable_and_inspect()

func earn_tea_party() -> void:
	travel(FERRY,Tea.MAOKONG)
	if failed:return
	var cell:=bond_cell("chacha")
	expect(cell==Tea.TEA_NPC,"chacha stands at TEA_NPC (world.gd:1774)")
	var guard:=0
	while RBond.stage(person(),"chacha")<3 and guard<8 and not failed:
		guard+=1
		var before:int=RBond.points(person(),"chacha")
		act("resident_talk",cell,"chacha")
		var item:=gift_item("chacha")
		if item.is_empty():
			pick_leaves()
			item=gift_item("chacha")
		if not expect(not item.is_empty(),"day %d: a giftable item in the bag (tea_leaf from tea_pick); bag %s"%[guard,JSON.stringify(bag())]):return
		var had:=held(item)
		act("resident_gift",cell,"chacha:"+item)
		gifts_given.append(item)
		expect(held(item)==had-1,"gift %s taken exactly once"%item)
		expect(RBond.points(person(),"chacha")>=before+2,"day %d: talk plus gift added at least 2 points (%d -> %d)"%[guard,before,RBond.points(person(),"chacha")])
		if RBond.stage(person(),"chacha")<3:
			advance(WEATHER.DAY_SECONDS)
			days_advanced+=1
	tea_days=guard
	if not expect(RBond.stage(person(),"chacha")>=3,"chacha reached 信任 (>=14 points) after %d visit days, points %d"%[guard,RBond.points(person(),"chacha")]):return
	var bag_before:=bag().duplicate(true)
	var finished:=act(Goals.ACTION,cell,"chacha:3::012")
	expect(str(finished.message).ends_with(Goals.PAVILION_UNLOCK_NOTE),"completion message names where the pattern went (resident_goals.gd:982)")
	expect_same(Goals.done(person(),"chacha"),{3:""},"only stage 3 recorded")
	expect(World.PAVILION.unlocked(person()),"PAVILION.unlocked (imperfect_tea_pavilion.gd:30) is true for this player")
	expect(Goals.tea_topic_order(person())==[0,1,2],"topic order stored (resident_goals.gd:975, 895-898)")
	expect_same(bag(),bag_before,"the goal costs nothing (chacha 3 has no items)")

func return_home_for_pavilion() -> void:
	travel(World.TRANSIT.points(Tea.MAOKONG).transfer.cell,"home")

func bond_cell(resident:String) -> Vector2i:
	return World.bond_place(world.state,resident)[1]

func build_pavilion() -> void:
	spend_cost(PAVILION_COST)
	if failed:return
	for item in PAVILION_COST:expect(held(item)>=int(PAVILION_COST[item]),"holding %d %s of %d before building the pavilion"%[held(item),item,int(PAVILION_COST[item])])
	if failed:return
	# Essential-route refusal with materials in hand (path cells; ESSENTIAL_MESSAGE, world.gd:2602-2609, 7109-7111).
	var path_anchor:=Vector2i(38,34)
	if standing_cells(path_anchor).any(func(t:Vector2i)->bool:return not World.essential_cell_reason(world.state,"home",t).is_empty()):
		refuse_msg("build",path_anchor,KIND,World.PAVILION.ESSENTIAL_MESSAGE,"pavilion over the village footpath")
	pavilion_cell=pavilion_site()
	if pavilion_cell==NONE:return
	build_piece(KIND,pavilion_cell,"imperfect tea pavilion (earned)")
	if failed:return
	expect(piece_ok(world,pavilion_cell),"all nine parts stand for the owner with consecutive part indexes")
	for tile in standing_cells(pavilion_cell):
		expect(not world.blocked(tile) and world.can_stand(Vector2(tile)+Vector2(0.5,0.5)),"pavilion cell %s is walkable (not solid; world.gd UNDO_SOLID excludes it)"%str(tile))
	expect(not World.UNDO_SOLID.has(KIND),"the shelter kind is not in World.UNDO_SOLID")
	expect(not world.state.objects.has(World.key(pavilion_cell+Vector2i(-1,0))) and not world.state.objects.has(World.key(pavilion_cell+Vector2i(3,0))) and not world.state.objects.has(World.key(pavilion_cell+Vector2i(0,3))),"nothing placed outside the 3x3")

## Real movement through the footprint, then the read-only memento.
func check_walkable_and_inspect() -> void:
	var anchor:=pavilion_cell
	var west:=anchor+Vector2i(-1,1)
	var path:=route(anchor+Vector2i(1,1),2.6,func(t:Vector2i)->bool:return t==west)
	if not expect(not path.is_empty(),"a walkable route reaches the cell west of the pavilion"):return
	for index in range(1,path.size()):
		var direction:=Vector2(path[index]-path[index-1])
		for step in range(4):world.move_player(tok,direction,0.25/3.6)
		walking+=1
	var y0:float=float(person().y)
	var started:float=float(person().x)
	var guard:=0
	while float(person().x)<float(anchor.x)+3.5 and guard<80:
		guard+=1
		world.move_player(tok,Vector2.RIGHT,0.10)
	expect(float(person().x)>=float(anchor.x)+3.5 and absf(float(person().y)-y0)<0.01 and started<float(anchor.x),"player walks west to east straight through the 3x3 (x %.2f -> %.2f)"%[started,float(person().x)])
	var clock:=float(world.state.time)
	var bag_before:=bag().duplicate(true)
	var objects_before:=var_to_str(world.state.objects)
	var memory:=act(Ind.PAVILION_INSPECT,anchor+Vector2i(1,1))
	expect(str(memory.message).contains("茶涼了，可是大家還在說話。") and str(memory.message).contains("沒照流程走的茶會筆記"),"inspect shows the earned trust-stage quote and keepsake (imperfect_tea_pavilion.gd:40-47)")
	expect(float(world.state.time)==clock and var_to_str(world.state.objects)==objects_before,"inspect passes no time and changes no object")
	expect_same(bag(),bag_before,"inspect grants nothing")

func phase_reload() -> void:
	if failed:return
	if not expect(world.save(),"World.save() writes the checkpoint in-process"):return
	var expected_objects:={}
	for kind in placed:expected_objects[kind]=world.state.objects[World.key(placed[kind])].duplicate(true)
	var expected_inventory:=bag().duplicate(true)
	var expected_coins:=int(person().coins)
	var expected_goals:Dictionary=person().bond_goals.duplicate(true)
	var expected_garden:Dictionary=world.state.flower_nursery.garden.duplicate(true)
	var reopened:=World.new()
	if not expect(reopened.load_world(save_path) and not reopened.recovered_from_backup,"primary save loads through SaveSchema"):return
	reopened.add_player(tok,"Tea A")
	for kind in placed:
		var k:=World.key(placed[kind])
		expect(reopened.state.objects.has(k) and str(reopened.state.objects[k].type)==kind,"%s survives save/reload at %s"%[kind,str(placed[kind])])
		expect_same(reopened.state.objects.get(k,{}),expected_objects[kind],"%s record equal after JSON canonicalisation"%kind)
	var table_key:=World.key(placed[Ind.BAMBOO_TEA_TABLE])
	expect(reopened.state.objects[table_key].get(Ind.TEA_SET_FIELD,false)==true,"tea set still on the table after reload")
	expect(placed.has(KIND) and piece_ok(reopened,placed[KIND]),"all nine pavilion parts survive reload")
	for tile in standing_cells(placed[KIND]):expect(reopened.can_stand(Vector2(tile)+Vector2(0.5,0.5)),"reloaded pavilion cell %s still standable"%str(tile))
	expect_same(reopened.state.players[tok].bond_goals,expected_goals,"bond goals preserved")
	expect(Goals.done(reopened.state.players[tok],"chacha").has(3) and World.PAVILION.unlocked(reopened.state.players[tok]),"chacha stage 3 and the pavilion unlock survive reload")
	expect(Goals.tea_topic_order(reopened.state.players[tok])==[0,1,2],"topic order survives reload")
	expect_same(reopened.state.players[tok].inventory,expected_inventory,"inventory preserved")
	expect(int(reopened.state.players[tok].coins)==expected_coins,"coins preserved")
	expect_same(reopened.state.flower_nursery.garden,expected_garden,"garden record preserved")
	expect(Tea.own_record(reopened.state,tok).comparison_complete==true,"tea comparison preserved")
	world=reopened
	var memory:=act(Ind.PAVILION_INSPECT,placed[KIND]+Vector2i(1,1))
	expect(str(memory.message).contains("茶涼了，可是大家還在說話。"),"after reload the pavilion still replays the earned memento")
	print("EARNED_TEA_PAVILION reload verified %d placed kinds incl. the 9-part pavilion"%placed.size())
