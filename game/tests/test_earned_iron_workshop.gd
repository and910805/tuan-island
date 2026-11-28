extends "res://tests/test_mine_deep_journey.gd"
## CANDIDATE (UNCOMPILED / UNEXECUTED): earned iron workshop route for T069 catalog items
## C17 glass_furnace, C20 assembly_table, C22 medium_sprinkler, C23 large_sprinkler,
## C24 animal_collector. Written statically during the 8-hour soak; see notes-iron.md.
##
## PROGRAM VERIFICATION WITH AN ACCELERATED IN-PROCESS CLOCK, NOT HUMAN PACING.
## Base: tests/test_mine_deep_journey.gd (one fresh World; chapter_one -> B1..B15 commissions,
## hoist repair, glass furnace, B15 save and in-process reload). Differences from the base:
##   * smelt_furnace_iron() is overridden: the base calls stone_station_fixture.install() (a state
##     write, tests/test_mine_deep_journey.gd:593). Here the stone workbench is BUILT with
##     act("build") (cost stone 20 + wood 8, world.gd:380; board flag earned by chapter one, 7083),
##     then the small smelter (stone 25 + copper_ore 5, world.gd:367) smelts the first six ingots
##     (industry.gd:541 lets the smelter run METAL_RECIPES) -> glass furnace (stone 25 + iron 6).
##   * persistence() is extended: after the base finishes (player home, furnace built, reloaded
##     world) the workshop phases below run on the reloaded world.
## NOTHING here writes state, inventory, coins, flags, goals, objects, crops, forest, position or
## time. Time passes only through the inherited wait() / world.step(dt,true), labelled below.

const IW_NONE:=Vector2i(-1,-1)
const IW_ORIGIN:=Vector2i(44,37)          # same open search origin as test_earned_coast_collection.gd:37
const IW_TREES:=13                        # 26 hardwood = assembly table 20 + 6 for 12 woodwork_parts
const IW_IRON_TOTAL:=28                   # table 6 + medium 5 + large 10 + collector 6 = 27, rounded up to even: iron_ingot batches are 2 ore -> 2 ingots (industry.gd:663)
const IW_BLOCK:=5                         # 5x5 plot block with the sprinkler on the centre cell

var iw_reserved:={}
var iw_placed:={}                         # kind -> {"cell":Vector2i,"obj":Dictionary}
var iw_tree_cells:Array[Vector2i]=[]
var iw_plots_a:Array[Vector2i]=[]
var iw_plots_b:Array[Vector2i]=[]
var iw_centre_a:=IW_NONE
var iw_centre_b:=IW_NONE
var iw_table:=IW_NONE
var iw_started_ms:=0
var iw_sim_seconds:=0.0
var iw_rounds:=0
var iw_strikes:=0
var iw_summary:={}

func finish() -> void:
	print("IRON_WORKSHOP stats label=\"%s\" strikes=%d farm_rounds=%d world_seconds_after_deep=%.1f placed=%s summary=%s runtime_ms=%d"%[LABEL,iw_strikes,iw_rounds,iw_sim_seconds,JSON.stringify(iw_placed.keys()),JSON.stringify(iw_summary),Time.get_ticks_msec()-iw_started_ms])
	print("IRON_WORKSHOP_TESTS checks=%d failures=%d (the base prints MINE_DEEP_JOURNEY_TESTS next)"%[checks,failures])
	super.finish()

# ------------------------------------------------------------------ base override: earned smelter

func smelt_furnace_iron() -> void:
	if failed:return
	var bench_cost:Dictionary=World.BUILD[World.INDUSTRY.STONE_WORKBENCH]
	var smelter_cost:Dictionary=World.BUILD[World.INDUSTRY.SMELTER]
	expect(world.state.get("board",false)==true,"board flag earned by chapter one gates the stone workbench (world.gd:7083)")
	# Charcoal (kiln) and copper (vein/pick) spend wood/stone, so gather wood and stone LAST (run2: bench build short of wood 8).
	obtain("copper_ore",int(smelter_cost.copper_ore))
	obtain("charcoal",3)
	obtain("stone",int(bench_cost.stone)+int(smelter_cost.stone))
	obtain("wood",int(bench_cost.wood))
	if failed:return
	var bench_site:=open_square_site()
	if not expect(bench_site.x>=0,"open site for the stone workbench"):return
	stand_for_square_station(bench_site)
	var before:=bag().duplicate(true)
	act("build",bench_site,World.INDUSTRY.STONE_WORKBENCH)
	if failed:return
	expect_delta(before,{"stone":-int(bench_cost.stone),"wood":-int(bench_cost.wood)},"stone workbench build debits exactly %s"%JSON.stringify(bench_cost))
	var wb:Dictionary=world.state.objects.get(World.key(bench_site),{})
	expect(str(wb.get("type",""))==World.INDUSTRY.STONE_WORKBENCH and str(wb.get("owner",""))==tok,"own stone workbench stands at %s"%str(bench_site))
	var smelter:=open_square_site()
	if not expect(smelter.x>=0,"open four-cell site for the small smelter"):return
	stand_for_square_station(smelter)
	before=bag().duplicate(true)
	act("build",smelter,"small_smelter")
	if failed:return
	expect_delta(before,{"stone":-int(smelter_cost.stone),"copper_ore":-int(smelter_cost.copper_ore)},"small smelter build debits exactly %s"%JSON.stringify(smelter_cost))
	for batch in range(3):act("queue_processing",smelter,"iron_ingot")
	wait(float(World.INDUSTRY.PROCESS.iron_ingot.time)*3.0+0.1)
	for batch in range(3):act("claim_processing",smelter)
	expect(int(bag().get("iron_ingot",0))==6,"smelter (no iron facility yet) turned B6 iron ore into the six ingots the glass furnace costs")

# ------------------------------------------------------------------ base extension

func persistence() -> void:
	super.persistence()
	if failed:return
	iw_started_ms=Time.get_ticks_msec()
	ledger_on[tok]=false
	expect(world.player_region(tok)=="home","workshop phases start at home after the base journey")
	var t0:=now()
	for step in ["furnace_record","saplings","iron_trip","smelt","hardwood","parts","upgrade","table","farm_a","medium","farm_b","large","collector","reload"]:
		if failed:break
		print("IRON_WORKSHOP phase %s (actions %d, world s %.0f)"%[step,actions,now()])
		call("phase_"+step)
	iw_sim_seconds=now()-t0

# ------------------------------------------------------------------ helpers

func iw_held(item:String) -> int:
	return int(bag().get(item,0))

func iw_here() -> Vector2i:
	return Vector2i(floori(person().x),floori(person().y))

func iw_free(c:Vector2i) -> bool:
	var k:=World.key(c)
	if iw_reserved.has(k):return false
	if not world.is_land(c) or world.water(c) or world.protected(c) or world.blocked(c) or world.resource(c)!="":return false
	for layer in ["objects","ground","roofs","crops","forest"]:
		if world.state[layer].has(k):return false
	return true

## Nearest free w x h block (top-left) around origin; reserved so later searches skip it.
func iw_block(w:int,h:int,label:String,origin:=IW_ORIGIN) -> Vector2i:
	for d in range(0,26):
		for y in range(origin.y-d,origin.y+d+1):
			for x in range(origin.x-d,origin.x+d+1):
				if maxi(absi(x-origin.x),absi(y-origin.y))!=d:continue
				var ok_block:=true
				for dy in h:
					for dx in w:
						if not iw_free(Vector2i(x+dx,y+dy)):
							ok_block=false
							break
					if not ok_block:break
				if not ok_block:continue
				if route(Vector2i(x+w/2,y+h-1),2.0).is_empty():continue
				for dy in h:
					for dx in w:iw_reserved[World.key(Vector2i(x+dx,y+dy))]=true
				print("IRON_WORKSHOP site %s block %dx%d at (%d,%d)"%[label,w,h,x,y])
				return Vector2i(x,y)
	expect(false,"no free %dx%d block for %s"%[w,h,label])
	return IW_NONE

## 5x4 block, anchor at (x+1,y+1) so footprints up to 3x2 plus a margin fit (as test_earned_coast_collection.gd:120).
func iw_site(label:String) -> Vector2i:
	var block:=iw_block(5,4,label)
	return IW_NONE if block==IW_NONE else block+Vector2i(1,1)

## Walk to a tile outside the whole footprint before building ("這裡有人" rule, world.gd:7198-7201).
func iw_stand_clear(cell:Vector2i,w:int,h:int) -> void:
	if failed:return
	var outside:=func(t:Vector2i)->bool:return t.x<cell.x-1 or t.x>cell.x+w or t.y<cell.y-1 or t.y>cell.y+h
	var path:=route(cell,2.4,outside)
	if path.is_empty():path=route(cell,2.6,outside)
	if path.is_empty():return
	for index in range(1,path.size()):
		var direction:=Vector2(path[index]-path[index-1])
		for tick in range(4):world.move_player(tok,direction,0.25/3.6)
		walking+=1

func iw_footprint(kind:String) -> Array:
	# Mirrors world.gd:7077 / 7092 and industry.gd:211,399-409.
	if kind in World.INDUSTRY.FIXED_SQUARE_STATIONS or kind in World.INDUSTRY.EXPANDABLE_STATIONS:return World.INDUSTRY.SQUARE_CELLS.duplicate()
	if kind in World.INDUSTRY.TWO_CELL_STATIONS:return [Vector2i.ZERO,Vector2i.RIGHT]
	return [Vector2i.ZERO]

## Build one catalog piece with an exact debit and a record/collision check from the source rules.
func iw_build(kind:String,cell:Vector2i,w:int,h:int,label:String) -> void:
	if failed:return
	var recipe:Dictionary=World.build_recipe(kind,bag())
	for item in recipe:
		if item=="name":continue
		if not expect(iw_held(item)>=int(recipe[item]),"%s: holding %d %s of %d needed"%[label,iw_held(item),item,int(recipe[item])]):return
	iw_stand_clear(cell,w,h)
	var before:=bag().duplicate(true)
	var count_before:int=world.state.objects.size()
	act("build",cell,kind)
	if failed:return
	var delta:={}
	for item in recipe:
		if item!="name":delta[item]=-int(recipe[item])
	expect_delta(before,delta,"%s build debits exactly %s"%[label,JSON.stringify(delta)])
	var key:=World.key(cell)
	var obj:Dictionary=world.state.objects.get(key,{})
	expect(str(obj.get("type",""))==kind and str(obj.get("owner",""))==tok,"%s: record %s at %s in the objects layer owned by me"%[label,kind,str(cell)])
	expect(not world.state.ground.has(key) and not world.state.roofs.has(key) and not world.state.crops.has(key),"%s: no stray ground/roof/crop record at the cell"%label)
	var offsets:=iw_footprint(kind)
	expect(world.state.objects.size()==count_before+offsets.size(),"%s: object layer grew by the footprint size %d (%d -> %d)"%[label,offsets.size(),count_before,world.state.objects.size()])
	for offset:Vector2i in offsets:
		var part_key:=World.key(cell+offset)
		var part:Dictionary=world.state.objects.get(part_key,{})
		expect(not part.is_empty(),"%s: footprint cell %s holds a record"%[label,str(cell+offset)])
		var solid:bool=str(part.get("type","")) in World.UNDO_SOLID and not World.INDUSTRY.is_folded_passage(part)
		expect(world.blocked(cell+offset)==solid,"%s: collision at %s is %s per World.UNDO_SOLID (world.gd:801)"%[label,str(cell+offset),str(solid)])
	if offsets.size()>1:expect(obj.has(World.INDUSTRY.square_part_field(kind)),"%s: anchor carries %s"%[label,World.INDUSTRY.square_part_field(kind)])
	iw_placed[kind]={"cell":cell,"obj":(world.state.objects[key] as Dictionary).duplicate(true)}

func iw_expect_refused(kind:String,cell:Vector2i,message:String,label:String) -> void:
	if failed:return
	refuse_deep("build",cell,kind,message,label)

func iw_season_crop(sample:Vector2i) -> String:
	for guard in range(0,400):
		for kind in ["wheat","radish","lettuce"]:
			if World.crop_grows_in_season(kind,"home",sample,float(world.state.time)):return kind
		expect(world.step(World.WEATHER.DAY_SECONDS,true),"wait a day for a crop season: %s"%str(world.step_error))
		if failed:return ""
	expect(false,"no crop season within 400 days")
	return ""

## Sell the harvested crop and its quality_ twin (world.gd:6435 accepts quality_<crop>; 6449 prices it at 5/4).
## "buy"/"sell" are only valid at the seed stall cell (43,29) in the home region (world.gd:6407, 5735), which is RECEIVER.
func iw_sell_crop(kind:String) -> void:
	if failed:return
	if iw_held(kind)>0:act("sell",RECEIVER,kind)
	var quality:="quality_"+kind
	if iw_held(quality)>0:act("sell",RECEIVER,quality)

## One plant/water/grow/harvest/sell round on `plots` (all hoed, empty). Seeds are bought with earned coins.
func iw_farm_round(plots:Array,watered_by_hand:=true) -> int:
	var kind:=iw_season_crop(plots[0])
	if failed or kind=="":return 0
	var seed_item:=kind+"_seed"
	var planted:Array[Vector2i]=[]
	for c:Vector2i in plots:
		if world.state.crops.get(World.key(c),{}).get("kind","")!="":continue
		if iw_held(seed_item)<1:
			if int(person().coins)<int(World.CROPS[kind].seed_price):
				expect(not planted.is_empty(),"farm round %d: %d coins cannot buy one %s seed (price %d, world.gd:6439-6441); earn coins first (runtime-dependent)"%[iw_rounds+1,int(person().coins),kind,int(World.CROPS[kind].seed_price)])
				break
			act("buy",RECEIVER,kind)
			if iw_held(seed_item)<1:break
		act("seed",c,kind)
		if watered_by_hand:act("water",c)
		planted.append(c)
		if failed:return 0
	if not expect(not planted.is_empty(),"farm round %d planted at least one %s (coins %d)"%[iw_rounds+1,kind,int(person().coins)]):return 0
	iw_rounds+=1
	grow(planted)
	var harvests_before:=int(person().harvests)
	for c:Vector2i in planted:act("harvest",c)
	expect(int(person().harvests)-harvests_before==planted.size(),"each harvest action adds one to player.harvests (world.gd:8314)")
	iw_sell_crop(kind)
	print("IRON_WORKSHOP farm round %d kind=%s planted=%d harvests=%d farming_level=%d coins=%d"%[iw_rounds,kind,planted.size(),int(person().harvests),World.farming_level(person()),int(person().coins)])
	return planted.size()

func iw_farm_until(level:int,plots:Array) -> void:
	var guard:=0
	while World.farming_level(person())<level and not failed:
		guard+=1
		if not expect(guard<=30,"farming level %d reached within 30 rounds (now %d, harvests %d)"%[level,World.farming_level(person()),int(person().harvests)]):return
		if iw_farm_round(plots)==0:return
	expect(World.farming_level(person())>=level,"farming level %d earned through real harvests (%d harvests)"%[level,int(person().harvests)])

func iw_hoe_all(plots:Array) -> void:
	for c:Vector2i in plots:act("hoe",c)

## Assemble a kit at the own assembly table: exact ingredient debit, +1 kit, +1 crafting point (world.gd:6983-6997).
func iw_assemble(kind:String) -> void:
	if failed:return
	var kit:String=World.INDUSTRY.assembly_items()[kind]
	var ingredients:Dictionary=World.assembly_recipe(kind)
	for item in ingredients:
		if not expect(iw_held(item)>=int(ingredients[item]),"assemble %s: holding %d %s of %d"%[kind,iw_held(item),item,int(ingredients[item])]):return
	var before:=bag().duplicate(true)
	var points:=int(person().get("crafting_points",0))
	act("assemble",iw_table,kind)
	if failed:return
	var delta:={kit:1}
	for item in ingredients:delta[item]=-int(ingredients[item])
	expect_delta(before,delta,"assemble %s debits %s and credits one %s"%[kind,JSON.stringify(ingredients),kit])
	expect(int(person().get("crafting_points",0))==points+1,"assembly adds one crafting point")

## Sprinkler use: dry crops on the offsets the sprinkler reaches, refill (real action), enable, step, assert watered.
func iw_sprinkler_use(kind:String,centre:Vector2i,label:String) -> void:
	if failed:return
	var reach:Array[Vector2i]=[]
	for offset:Vector2i in World.INDUSTRY.sprinkler_offsets(kind):reach.append(centre+offset)
	var crop_kind:=iw_season_crop(reach[0])
	if failed:return
	var seed_item:=crop_kind+"_seed"
	var seeded:Array[Vector2i]=[]
	for c in reach:
		if world.state.crops.get(World.key(c),{}).get("kind","")!="":continue
		if iw_held(seed_item)<1:
			if int(person().coins)<int(World.CROPS[crop_kind].seed_price):break
			act("buy",RECEIVER,crop_kind)
		if iw_held(seed_item)<1:break
		act("seed",c,crop_kind)
		seeded.append(c)
	if not expect(seeded.size()>=4,"%s: at least four reachable plots seeded (%d of %d)"%[label,seeded.size(),reach.size()]):return
	var raining:=World.WEATHER.rains(World.WEATHER.day_index(float(world.state.time)),World.REGIONS.HOME)
	if not raining:
		for c in seeded:expect(world.state.crops[World.key(c)].get("wet",false)!=true,"%s: seeded plot %s starts dry"%[label,str(c)])
	var capacity:int=World.INDUSTRY.SPRINKLER_CAPACITIES[kind]
	var obj:Dictionary=world.state.objects[World.key(centre)]
	expect(int(obj.water)==0 and obj.enabled==false and obj.get("sprinkler_daily",false)==true,"%s: fresh sprinkler record has water 0, disabled, daily (world.gd:7214)"%label)
	act("refill_sprinkler",centre)
	expect(int(world.state.objects[World.key(centre)].water)==capacity,"%s: refill fills capacity %d (industry.gd:633)"%[label,capacity])
	act("toggle_sprinkler",centre)
	expect(world.state.objects[World.key(centre)].enabled==true,"%s: toggled on"%label)
	expect(world.step(2.0,true),"sprinkler step (world.step, labelled): %s"%str(world.step_error))
	var wet:=0
	for c in seeded:
		if world.state.crops[World.key(c)].get("wet",false)==true:wet+=1
	expect(wet==seeded.size(),"%s watered all %d seeded plots without a watering action (%d wet)"%[label,seeded.size(),wet])
	if not raining:expect(int(world.state.objects[World.key(centre)].water)==capacity-seeded.size(),"%s spent one water per plot (%d left)"%[label,int(world.state.objects[World.key(centre)].water)])
	grow(seeded)
	for c in seeded:act("harvest",c)
	iw_sell_crop(crop_kind)
	iw_summary[kind+"_plots_watered"]=wet

# ------------------------------------------------------------------ phases

func phase_furnace_record() -> void:
	# C17: the base built the furnace (stone 25 + iron 6, exact debit asserted in glass_furnace_leg). Add record/collision checks.
	var obj:Dictionary=world.state.objects.get(World.key(furnace_cell),{})
	expect(str(obj.get("type",""))=="glass_furnace" and str(obj.get("owner",""))==tok and obj.get("iron_furnace",false)==true,"C17 furnace record: glass_furnace, owner me, iron_furnace flag (world.gd:7222)")
	for offset:Vector2i in iw_footprint("glass_furnace"):
		var part:Dictionary=world.state.objects.get(World.key(furnace_cell+offset),{})
		var solid:bool=str(part.get("type","")) in World.UNDO_SOLID and not World.INDUSTRY.is_folded_passage(part)
		expect(not part.is_empty() and world.blocked(furnace_cell+offset)==solid,"C17 footprint cell %s recorded, collision %s per World.UNDO_SOLID"%[str(furnace_cell+offset),str(solid)])
	iw_placed["glass_furnace"]={"cell":furnace_cell,"obj":obj.duplicate(true)}
	for offset:Vector2i in World.INDUSTRY.SQUARE_CELLS:iw_reserved[World.key(furnace_cell+offset)]=true

## Plant IW_TREES saplings now so they mature (TREE_TIME 180 s, world.gd:252) during the long smelting and farming waits.
## Felling wild trees (gather_one) gives one sapling each (tests/test_mine_deep_journey.gd:97).
func phase_saplings() -> void:
	var guard:=0
	while iw_held("sapling")<IW_TREES and not failed:
		guard+=1
		if not expect(guard<=40,"saplings from wild trees: %d of %d"%[iw_held("sapling"),IW_TREES]):return
		gather_one("wood")
	for i in IW_TREES:
		var spot:=iw_block(1,1,"sapling %d"%i)
		if spot==IW_NONE:return
		act("plant_tree",spot)
		iw_tree_cells.append(spot)
		expect(world.state.forest.has(World.key(spot)) and not world.state.forest[World.key(spot)].mature,"sapling %d planted, not mature yet"%i)

func phase_iron_trip() -> void:
	var need_ore:=maxi(0,IW_IRON_TOTAL-iw_held("iron_ingot")-iw_held("iron_ore"))
	var sand_need:=maxi(0,4-iw_held("crystal_sand"))
	print("IRON_WORKSHOP iron trip need_ore=%d sand_need=%d"%[need_ore,sand_need])
	if need_ore==0 and sand_need==0:return
	ride_to_mine_town()
	hoist(6)
	var i:=0
	while iw_held("iron_ore")<need_ore and not failed:
		if not expect(i<120,"B6 iron strikes made progress (%d ore of %d)"%[iw_held("iron_ore"),need_ore]):return
		strike(6,World.MINES.NODES[i%World.MINES.NODES.size()],"pick")
		i+=1
		iw_strikes+=1
	if sand_need>0:
		# B5 strikes find crystal sand (mine_depths.gd:81); climb the stairs from B6 and come back for the lift.
		act("mine_travel",World.MINES.UP,"mine_5")
		expect(world.player_region(tok)=="mine_5","stairs B6 -> B5 for crystal sand")
		var j:=0
		while iw_held("crystal_sand")<4 and not failed:
			if not expect(j<30,"B5 strikes found crystal sand (%d)"%iw_held("crystal_sand")):return
			strike(5,World.MINES.NODES[j%World.MINES.NODES.size()],"pick" if j%2==0 else "mine_extract")
			j+=1
			iw_strikes+=1
		act("mine_travel",World.MINES.DOWN,"mine_6")
		expect(world.player_region(tok)=="mine_6","stairs B5 -> B6")
	lift_up()
	travel(World.TRANSIT.STATIONS.jinguashi.cell,"home")
	expect(iw_held("iron_ore")+iw_held("iron_ingot")>=IW_IRON_TOTAL,"holding enough iron ore for %d ingots (%d ore)"%[IW_IRON_TOTAL,iw_held("iron_ore")])

## Smelt at the (earned) glass furnace: iron_ingot is a glass_furnace PROCESS recipe (industry.gd:663), as test_mining_pick_tiers_journey.gd:27 already does.
func phase_smelt() -> void:
	var name_in_game:String=str(World.NAMES.iron_ingot)
	obtain("charcoal",(IW_IRON_TOTAL+1)/2+1+2)   # iron batches + 1 copper batch + 2 bench glass crafts
	obtain("copper_ore",int(World.processing_recipes("glass_furnace").copper_ingot.ingredients.copper_ore))   # the furnace copper batch (industry.gd:664); the smelter build used the earlier ore
	if failed:return
	var guard:=0
	while iw_held("iron_ingot")<IW_IRON_TOTAL and not failed:
		guard+=1
		if not expect(guard<=20,"smelting iron: %d of %d"%[iw_held("iron_ingot"),IW_IRON_TOTAL]):return
		var batches:=mini(2,(IW_IRON_TOTAL-iw_held("iron_ingot")+1)/2)
		for b in batches:furnace_queue("iron_ingot","開始加工："+name_in_game if b==0 else "已排入加工：%s（共 %d 份）"%[name_in_game,b+1])
		furnace_wait(float(World.processing_recipes("glass_furnace").iron_ingot.time)*batches+0.1)
		for b in batches:furnace_claim("iron_ingot")
	var copper_name:=str(World.NAMES.copper_ingot)
	furnace_queue("copper_ingot","開始加工："+copper_name)
	furnace_wait(float(World.processing_recipes("glass_furnace").copper_ingot.time)+0.1)
	furnace_claim("copper_ingot")
	expect(iw_held("iron_ingot")>=IW_IRON_TOTAL and iw_held("copper_ingot")>=2,"iron %d and copper %d ingots from the furnace"%[iw_held("iron_ingot"),iw_held("copper_ingot")])

func phase_hardwood() -> void:
	var need:=int(World.BUILD.assembly_table.hardwood)+6
	for cycle in 4:
		if iw_held("hardwood")>=need or failed:break
		var waited:=false
		for c in iw_tree_cells:
			var tree:Dictionary=world.state.forest.get(World.key(c),{})
			if tree.is_empty() or not tree.get("mature",false):
				if not waited:
					wait(World.TREE_TIME+1.0)
					waited=true
		for c in iw_tree_cells:
			if iw_held("hardwood")>=need:break
			if not world.state.forest.has(World.key(c)):continue
			var before:=iw_held("hardwood")
			for hit in 4:
				if iw_held("hardwood")>before or not world.state.forest.has(World.key(c)):break
				act("axe",c)
		# Felled planted trees return saplings (test route.md note): replant on the freed cells.
		if iw_held("hardwood")<need:
			for c in iw_tree_cells:
				if iw_held("sapling")>0 and not world.state.forest.has(World.key(c)) and iw_free_after_fell(c):act("plant_tree",c)
	expect(iw_held("hardwood")>=need,"hardwood %d >= %d from planted trees (HARDWOOD_YIELD %d, world.gd:253)"%[iw_held("hardwood"),need,World.HARDWOOD_YIELD])

func iw_free_after_fell(c:Vector2i) -> bool:
	var k:=World.key(c)
	return world.resource(c)=="" and not world.state.objects.has(k) and not world.state.crops.has(k)

func phase_parts() -> void:
	obtain("woodwork_parts",12)   # table 4 + large kit 4 + collector kit 4; plank 2 + hardwood 1 -> 2 per craft (world.gd:296)
	expect(iw_held("woodwork_parts")>=12 and iw_held("hardwood")>=int(World.BUILD.assembly_table.hardwood),"12 woodwork_parts made and hardwood 20 still held")

func phase_upgrade() -> void:
	var guard:=0
	while World.crafting_level(person())<World.WORKSHOP_LEVEL and not failed:
		guard+=1
		if not expect(guard<=70,"crafting level %d via handcraft_rope (%d points)"%[World.WORKSHOP_LEVEL,int(person().get("crafting_points",0))]):return
		obtain("fiber",World.ROPE_FIBER_COST)
		act("handcraft_rope",iw_here())
	expect(World.crafting_level(person())>=World.WORKSHOP_LEVEL,"crafting level %d earned (%d points)"%[World.WORKSHOP_LEVEL,int(person().get("crafting_points",0))])
	var site:=iw_site("assembly table")
	if site==IW_NONE:return
	iw_expect_refused(World.INDUSTRY.ASSEMBLY_TABLE,site,"先到工作台完成工坊升級。","assembly table refused before the workshop upgrade (world.gd:7079)")
	expect(not person().get("workshop_upgraded",false),"workshop not yet upgraded")
	var result:=act("upgrade_workshop",bench_cell)
	expect(person().get("workshop_upgraded",false)==true and str(result.message)=="工坊已升級，家園工坊開放裝配桌。","workshop upgraded at the bench (world.gd:5640-5645)")
	iw_table=site

func phase_table() -> void:
	iw_build(World.INDUSTRY.ASSEMBLY_TABLE,iw_table,2,1,"C20 assembly table")
	if failed:return
	if World.farming_level(person())<World.MEDIUM_SPRINKLER_LEVEL:
		refuse_deep("assemble",iw_table,"medium_sprinkler","農耕需達到 %d 級。"%World.MEDIUM_SPRINKLER_LEVEL,"medium kit refused below farming level 6 (world.gd:6988)")
	iw_summary["farming_level_at_table"]=World.farming_level(person())

func phase_farm_a() -> void:
	var block:=iw_block(IW_BLOCK,IW_BLOCK,"plot block A (medium sprinkler)")
	if block==IW_NONE:return
	iw_centre_a=block+Vector2i(2,2)
	for y in IW_BLOCK:
		for x in IW_BLOCK:
			var c:=block+Vector2i(x,y)
			if c!=iw_centre_a:iw_plots_a.append(c)
	iw_hoe_all(iw_plots_a)
	if World.farming_level(person())<World.MEDIUM_SPRINKLER_LEVEL:
		iw_expect_refused("medium_sprinkler",iw_centre_a,"農耕達到六級後，即可建造中型灑水器。","medium sprinkler refused below farming level 6 (world.gd:7142)")
	iw_farm_until(World.MEDIUM_SPRINKLER_LEVEL,iw_plots_a)

func phase_medium() -> void:
	iw_assemble("medium_sprinkler")
	if failed:return
	iw_build("medium_sprinkler",iw_centre_a,1,1,"C22 medium sprinkler (from kit)")
	if failed:return
	expect(world.state.objects[World.key(iw_centre_a)].get("assembled_sprinkler",false)==true and iw_held("medium_sprinkler_kit")==0,"medium sprinkler built from the assembled kit (world.gd:7216)")
	iw_sprinkler_use("medium_sprinkler",iw_centre_a,"C22")

func phase_farm_b() -> void:
	var block:=iw_block(IW_BLOCK,IW_BLOCK,"plot block B (large sprinkler)")
	if block==IW_NONE:return
	iw_centre_b=block+Vector2i(2,2)
	for y in IW_BLOCK:
		for x in IW_BLOCK:
			var c:=block+Vector2i(x,y)
			if c!=iw_centre_b:iw_plots_b.append(c)
	iw_hoe_all(iw_plots_b)
	if World.farming_level(person())<World.LARGE_SPRINKLER_LEVEL:
		iw_expect_refused("large_sprinkler",iw_centre_b,"農耕達到八級後，即可建造大型灑水器。","large sprinkler refused below farming level 8 (world.gd:7143)")
		refuse_deep("assemble",iw_table,"large_sprinkler","農耕需達到 %d 級。"%World.LARGE_SPRINKLER_LEVEL,"large kit refused below farming level 8 (world.gd:6988)")
	iw_farm_until(World.LARGE_SPRINKLER_LEVEL,iw_plots_a)

func phase_large() -> void:
	# Four glass for the large kit from bench glass (crystal sand 2 + charcoal 1 -> 2, world.gd:294).
	obtain("glass",int(World.BUILD.large_sprinkler.glass))
	if failed:return
	iw_assemble("large_sprinkler")
	if failed:return
	iw_build("large_sprinkler",iw_centre_b,1,1,"C23 large sprinkler (from kit)")
	if failed:return
	expect(world.state.objects[World.key(iw_centre_b)].get("assembled_sprinkler",false)==true,"large sprinkler built from the assembled kit")
	iw_sprinkler_use("large_sprinkler",iw_centre_b,"C23")

func phase_collector() -> void:
	# Kit: iron 6 + woodwork_parts 4 + wood 12 (industry.gd:170); no level gate (world.gd:6980).
	obtain("wood",int(World.INDUSTRY.COLLECTOR_MATERIALS.wood)+int(World.CRAFT.egg_basket.ingredients.wood))
	obtain("fiber",int(World.CRAFT.egg_basket.ingredients.fiber)+2)
	if failed:return
	iw_assemble(World.INDUSTRY.ANIMAL_COLLECTOR)
	deep_craft("egg_basket")
	if failed:return
	# Site within the collector reach (manhattan 4) of the hen (animal_collector.gd:6,29,36).
	var site:=IW_NONE
	var hen:Vector2i=World.CHICKEN_CELL
	for d in range(1,5):
		for dy in range(-d,d+1):
			for dx in range(-d,d+1):
				if absi(dx)+absi(dy)!=d:continue
				var c:=hen+Vector2i(dx,dy)
				if site==IW_NONE and iw_free(c) and not route(c,2.4).is_empty():site=c
	if not expect(site!=IW_NONE,"free cell within four tiles of the hen at %s"%str(hen)):return
	iw_reserved[World.key(site)]=true
	iw_build(World.INDUSTRY.ANIMAL_COLLECTOR,site,1,1,"C24 animal collector")
	if failed:return
	var basket_before:=iw_held("egg_basket")
	act("collector_bind",site,"chicken")
	expect(world.state.objects[World.key(site)].get("collector_animal","")=="chicken" and iw_held("egg_basket")==basket_before-1,"collector bound to the hen, one egg_basket spent (animal_collector.gd:111-117)")
	# Feed: wheat (farmed) + fiber -> feed at the stove, as test_flower_journey.gd:233-246.
	iw_get_wheat()
	var stove:=find_object("stove")
	if not expect(stove!=IW_NONE,"chapter one left a stove to cook feed on"):return
	act("cook",stove,"feed")
	expect(world.step(float(World.RECIPES.feed.time),true),"finish the homemade feed (world.step, labelled)")
	act("claim_cook",stove)
	expect(iw_held("feed")>=1,"feed claimed")
	var eggs_before:=iw_held("egg")
	act("feed",hen)
	expect(world.step(float(World.CHICKEN_EGG_SECONDS)+0.1,true),"hen lays (world.step, labelled): %s"%str(world.step_error))
	var stored:=int(world.state.objects[World.key(site)].get("collector_count",0))
	expect(stored==1 or stored==2,"the collector took the new egg (stored %d; a bond bonus can add one)"%stored)
	act("collector_collect",site)
	expect(iw_held("egg")>=eggs_before+1 and int(world.state.objects[World.key(site)].get("collector_count",0))==0,"collected eggs reached the backpack, basket empty")
	iw_summary["collector_eggs"]=iw_held("egg")-eggs_before

func iw_get_wheat() -> void:
	if iw_held("wheat")>=1 or failed:return
	var plot:=iw_plots_b[0]
	var guard:=0
	while not World.crop_grows_in_season("wheat","home",plot,float(world.state.time)) and guard<400 and not failed:
		guard+=1
		expect(world.step(World.WEATHER.DAY_SECONDS,true),"wait a day for wheat season")
	if iw_held("wheat_seed")<1:act("buy",RECEIVER,"wheat")
	act("seed",plot,"wheat")
	act("water",plot)
	grow([plot])
	act("harvest",plot)
	expect(iw_held("wheat")>=1,"wheat harvested for the feed")

func phase_reload() -> void:
	expect(world.save(),"explicit save of the finished workshop world")
	var expected_inventory:=bag().duplicate(true)
	var reopened:=World.new()
	if not expect(reopened.load_world(save_path) and not reopened.recovered_from_backup,"workshop save loads through SaveSchema"):return
	reopened.save_path=save_path
	reopened.add_player(TOKEN_A,"Bloom A")
	for kind in iw_placed:
		var cell:Vector2i=iw_placed[kind].cell
		var live:Dictionary=reopened.state.objects.get(World.key(cell),{})
		expect_same(live,world.state.objects.get(World.key(cell),{}),"reload: %s record at %s identical to the live record (JSON-canonical)"%[kind,str(cell)])
		expect(str(live.get("type",""))==kind and str(live.get("owner",""))==tok,"reload: %s still owned by me at %s"%[kind,str(cell)])
		for offset:Vector2i in iw_footprint(kind):
			expect(reopened.state.objects.has(World.key(cell+offset)),"reload: %s footprint cell %s present"%[kind,str(cell+offset)])
	expect_same(reopened.state.players[tok].inventory,expected_inventory,"reload: backpack identical")
	expect(bool(reopened.state.players[tok].get("workshop_upgraded",false)) and World.farming_level(reopened.state.players[tok])>=World.LARGE_SPRINKLER_LEVEL,"reload: workshop upgrade and farming level kept")
	var sprinkler:Dictionary=reopened.state.objects.get(World.key(iw_centre_b),{})
	expect(int(sprinkler.get("water",-1))>=0 and sprinkler.get("sprinkler_daily",false)==true,"reload: large sprinkler state kept")
	iw_summary["placed"]=iw_placed.size()
