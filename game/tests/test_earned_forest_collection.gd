extends "res://tests/test_festival_earned_journey.gd"
## T069 earned acquisition gate: the 蘑菇森林 (forest) furniture style, end to end.
## CANDIDATE: written statically, never executed (see report.md).
##
## PROGRAM VERIFICATION WITH AN ACCELERATED IN-PROCESS CLOCK, NOT HUMAN PACING.
## One fresh single-player World with the default new-player backpack (world.gd:807:
## 120 coins; wood 12, stone 4, fiber 10, radish_seed 5, lettuce_seed 3, wheat_seed 3,
## sapling 2). Everything goes through World.act (after walking cell by cell with
## World.move_player, inherited walk_to) and World.step(dt,true). NOTHING in this file
## writes state, inventory, coins, flags, goals, objects, crops, forest, position or
## world time. Reused unmodified parent journeys supply the real prerequisites:
##   chapter_one()  (test_flower_journey)  board repaired, 渡口野餐, irrigation, stove
##   tea_route()    (test_flower_journey)  chapter two tea comparison (letter prerequisite)
##   flower_a()     (test_flower_journey)  chapter three 田尾 nursery + public garden:
##                  opens (a) home chime-herb seeds from 小栗 (FLOWER_HOME_SEED_MSG gate),
##                  (b) the star garden trail where 點點 lives
##   commission_mine(false) (test_festival_earned_journey)  mine commissions B1-B4,
##                  pump, drainage: B5 open; leaves the bench, sawmill and kiln standing
## Parent bookkeeping state (ledger_on) is test-side only; it is switched off after
## flower_a because this file spends coins and holds flower items the ledger does not know.
##
## Pieces (build_folio.gd:44 FOREST_COLLECTION), sources in route.md:
##   hollow bed, mushroom table, mushroom stool, leaf mat (ground layer), spore lamp,
##   acorn cabinet, hedgehog basket, bark frame (wall fixture, gated by 點點 goal 2),
##   forest arch, leaf desk, mushroom post, quiet birdhouse.
## Gated piece: only the 樹皮畫框 (world.gd:7053). Its refusal state is asserted before the
## story and the story is then earned through real actions (talk/gift/sketch/sit/goal).
## UNVERIFIED RISKS are listed in report.md (energy in mine_5, season windows, sapling replant).

const FoCoast=preload("res://scripts/wangan_coast.gd")
const FoFixtures=World.WALL_FIXTURES
const FO_NONE:=Vector2i(-1,-1)
const FO_ORIGIN:=Vector2i(44,37)
const FO_PLOTS:=12
const FO_SAPLING_BATCH:=12
const FO_MUSHROOM_BED:=Vector2i(30,21)  # test_crop_economy_world.gd:41 (mine_5 culture bed)
const FO_GIFT_DAYS:=2
const FO_ORDER:=[
	"quiet_birdhouse","hedgehog_basket","leaf_desk","mushroom_post","mushroom_stool","spore_lamp",
	"acorn_cabinet","mushroom_table","hollow_bed","forest_arch","leaf_mat"]

var fo_reserved:={}
var fo_sim_seconds:=0.0
var fo_trees:Array[Vector2i]=[]
var fo_plot_cells:Array[Vector2i]=[]
var fo_placed:={}          # kind -> cell
var fo_layer:={}           # kind -> "objects" | "ground"
var fo_started_ms:=0
var fo_trees_cut:=0
var fo_rocks_hit:=0
var fo_grass_hit:=0
var fo_cotton_rounds:=0
var fo_seeds_bought:=0
var fo_hard_cycles:=0
var fo_start:={}
var fo_gifts:=0
var fo_talks:=0
var fo_loom:=FO_NONE
var fo_smelter:=FO_NONE
var fo_kiln:=FO_NONE
var fo_hook:=FO_NONE
var fo_collection:Array=[]

func finish() -> void:
	print("EARNED_FOREST stats label=\"%s\" actions=%d walk_tiles=%d world_seconds_simulated=%.1f total_world_seconds=%.1f trees_cut=%d rocks_hit=%d grass_hit=%d cotton_rounds=%d seeds_bought=%d hardwood_cycles=%d gifts=%d talks=%d placed=%s runtime_ms=%d"%[LABEL,actions,walking,fo_sim_seconds,float(world.state.get("time",0.0)),fo_trees_cut,fo_rocks_hit,fo_grass_hit,fo_cotton_rounds,fo_seeds_bought,fo_hard_cycles,fo_gifts,fo_talks,JSON.stringify(fo_placed),Time.get_ticks_msec()-fo_started_ms])
	print("EARNED_FOREST_TESTS checks=%d failures=%d"%[checks,failures])
	quit(1 if failures>0 or checks==0 else 0)

# ---------------------------------------------------------------- helpers

func fo_held(item:String) -> int:
	return int(bag().get(item,0))

func fo_here() -> Vector2i:
	return Vector2i(floori(person().x),floori(person().y))

func fo_advance(seconds:float) -> void:
	var left:=seconds
	while left>0.0 and not failed:
		var chunk:=minf(left,240.0)
		expect(world.step(chunk,true),"world step %.0f s: %s"%[chunk,str(world.step_error)])
		left-=chunk
		fo_sim_seconds+=chunk

func fo_next_day() -> void:
	var length:=float(World.WEATHER.DAY_SECONDS)
	var t:=float(world.state.time)
	fo_advance((floorf(t/length)+1.0)*length+1.0-t)

func fo_cell_free(c:Vector2i) -> bool:
	var k:=World.key(c)
	if fo_reserved.has(k):return false
	if not world.is_land(c) or world.water(c) or world.protected(c) or world.blocked(c) or world.resource(c)!="":return false
	for layer in ["objects","ground","roofs","crops","forest"]:
		if world.state[layer].has(k):return false
	return true

func fo_find_block(w:int,h:int,label:String) -> Vector2i:
	for d in range(0,26):
		for y in range(FO_ORIGIN.y-d,FO_ORIGIN.y+d+1):
			for x in range(FO_ORIGIN.x-d,FO_ORIGIN.x+d+1):
				if maxi(absi(x-FO_ORIGIN.x),absi(y-FO_ORIGIN.y))!=d:continue
				var ok_block:=true
				for dy in h:
					for dx in w:
						if not fo_cell_free(Vector2i(x+dx,y+dy)):ok_block=false;break
					if not ok_block:break
				if not ok_block:continue
				if route(Vector2i(x+w/2,y+h-1),2.0).is_empty():continue
				for dy in h:
					for dx in w:fo_reserved[World.key(Vector2i(x+dx,y+dy))]=true
				print("EARNED_FOREST site %s block %dx%d at (%d,%d)"%[label,w,h,x,y])
				return Vector2i(x,y)
	expect(false,"no free %dx%d block for %s"%[w,h,label])
	return FO_NONE

## 5x4 block; the piece sits at the inner anchor (x+1,y+1) so footprints up to 3x2 plus a margin fit.
func fo_site(label:String) -> Vector2i:
	var block:=fo_find_block(5,4,label)
	return FO_NONE if block==FO_NONE else block+Vector2i(1,1)

func fo_gather_until(item:String,minimum:int,kind:String) -> void:
	var rounds:=0
	while fo_held(item)<minimum and not failed:
		rounds+=1
		if not expect(rounds<=160,"gathering %s exceeded 160 sources"%item):return
		var target:=find_resource(kind)
		if not expect(target!=FO_NONE,"no reachable natural %s for %s"%[kind,item]):return
		var n:=3 if kind=="tree" else (2 if kind=="rock" else 1)
		for i in n:act("axe" if kind!="rock" else "pick",target)
		match kind:
			"tree":fo_trees_cut+=1
			"rock":fo_rocks_hit+=1
			_:fo_grass_hit+=1

func fo_want(item:String,amount:int) -> void:
	match item:
		"wood","resin","sapling":fo_gather_until(item,amount,"tree")
		"stone":fo_gather_until(item,amount,"rock")
		"fiber":
			if fo_held("fiber")<amount:
				if find_resource("grass")!=FO_NONE:fo_gather_until("fiber",amount,"grass")
				if fo_held("fiber")<amount:fo_gather_until("fiber",amount,"tree")
		_:expect(false,"fo_want: unsupported natural item "+item)

func fo_spend_cost(cost:Dictionary) -> void:
	for item in cost:
		if item=="name":continue
		if item in ["wood","stone","fiber","resin"]:fo_want(item,int(cost[item]))

func fo_stand_clear(cell:Vector2i) -> void:
	if failed:return
	var outside:=func(t:Vector2i)->bool:return t.x<cell.x-1 or t.x>cell.x+3 or t.y<cell.y-1 or t.y>cell.y+2
	var path:=route(cell,2.6,outside)
	if path.is_empty():return
	for index in range(1,path.size()):
		var direction:=Vector2(path[index]-path[index-1])
		for step in range(4):world.move_player(tok,direction,0.25/3.6)
		walking+=1

func fo_build(kind:String,cell:Vector2i,label:String,layer:="objects") -> void:
	var cost:Dictionary=World.BUILD[kind]
	fo_spend_cost(cost)
	if failed:return
	for item in cost:
		if item=="name":continue
		if not expect(fo_held(item)>=int(cost[item]),"%s: holding %d %s of %d needed before building"%[label,fo_held(item),item,int(cost[item])]):return
	fo_stand_clear(cell)
	var before:=bag().duplicate(true)
	var result:=act("build",cell,kind)
	if failed:return
	for item in cost:
		if item=="name":continue
		expect(int(before.get(item,0))-fo_held(item)==int(cost[item]),"%s: %s debited exactly %d"%[label,item,int(cost[item])])
	var k:=World.key(cell)
	if layer=="ground":
		expect(world.state.ground.has(k) and str(world.state.ground[k].type)==kind,"%s: %s lies on the ground layer at %s (%s)"%[label,kind,str(cell),str(result.get("message",""))])
	else:
		expect(world.state.objects.has(k) and str(world.state.objects[k].type)==kind and str(world.state.objects[k].owner)==tok,"%s: %s stands at %s owned by me (%s)"%[label,kind,str(cell),str(result.get("message",""))])
	fo_placed[kind]=cell
	fo_layer[kind]=layer

## One start/advance/claim cycle at a manual or sawmill-like station.
func fo_process(station:Vector2i,kind:String,batches:int) -> void:
	var recipe:Dictionary=World.INDUSTRY.PROCESS[kind]
	for batch in batches:
		if failed:return
		fo_spend_cost(recipe.ingredients)
		var before:=fo_held(kind)
		act("start_processing",station,kind)
		fo_advance(float(recipe.time))
		act("claim_processing",station)
		expect(fo_held(kind)==before+int(recipe.yield),"%s batch %d yields exactly %d"%[kind,batch+1,int(recipe.yield)])

func fo_craft(kind:String) -> void:
	var recipe:Dictionary=World.CRAFT[kind]
	fo_spend_cost(recipe.ingredients)
	if failed:return
	var before:=bag().duplicate(true)
	act("craft",bench_cell,kind)
	if failed:return
	for item in recipe.ingredients:
		expect(int(before.get(item,0))-fo_held(item)==int(recipe.ingredients[item]) or item==kind,"craft %s: %s debited %d"%[kind,item,int(recipe.ingredients[item])])
	expect(fo_held(kind)==int(before.get(kind,0))+int(recipe.yield),"craft %s yields exactly %d"%[kind,int(recipe.yield)])

func fo_total(item:String) -> int:
	var total:=0
	for kind in fo_collection:total+=int(World.BUILD[kind].get(item,0))
	return total

func fo_refuse_check(action:String,target:Vector2i,extra:String,message:String,label:String,walk:=true) -> void:
	if failed:return
	if walk:walk_to(target)
	if failed:return
	actions+=1
	var before:=world.state.duplicate(true)
	var result:=world.act(tok,"forest-refuse-%d"%actions,action,target,extra)
	expect(not result.ok,"%s refused (%s)"%[label,str(result.get("message",""))])
	expect(str(result.get("message",""))==message,"%s refusal message is exact ('%s')"%[label,str(result.get("message",""))])
	expect(world.state==before,"%s refusal changed nothing"%label)

func fo_find_kiln() -> Vector2i:
	for k in world.state.objects:
		var obj:Dictionary=world.state.objects[k]
		if str(obj.get("type",""))=="charcoal_kiln" and str(obj.get("owner",""))==tok:return World.cell(k)
	return FO_NONE

func fo_travel_to_star_garden() -> void:
	travel(FERRY,Tea.YINGGE)
	travel(World.TRANSIT.points(Tea.YINGGE).transfer.cell,F.REGION)
	travel(F.TRANSFER,"star_garden")

func fo_return_from_star_garden() -> void:
	travel(World.REGIONS.exit_cell("star_garden"),"tianwei")
	travel(F.TRANSFER,"home")

func fo_wait_season(kind:String,cell:Vector2i) -> void:
	var guard:=0
	while not failed and not (World.crop_grows_in_season(kind,"home",cell,float(world.state.time)) and World.crop_grows_in_season(kind,"home",cell,float(world.state.time)+900.0)):
		guard+=1
		if not expect(guard<=400,"%s never came into season"%kind):return
		fo_advance(240.0)

# ---------------------------------------------------------------- journey

func run() -> void:
	fo_started_ms=Time.get_ticks_msec()
	tok=TOKEN_A
	world.add_player(TOKEN_A,"Forest A")
	names[TOKEN_A]="Forest A"
	fo_start={"inventory":bag().duplicate(true),"coins":int(person().coins),"time":float(world.state.time),"objects":world.state.objects.size(),"crops":world.state.crops.size(),"players":world.state.players.size(),"picnic":world.state.picnic}
	print("EARNED_FOREST start fixture (fresh world, no grants) = %s"%JSON.stringify(fo_start))
	expect(world.state.objects.is_empty() and not world.state.picnic and world.state.players.size()==1,"fresh world: no objects, no picnic, one player")
	expect(int(fo_start.coins)==120 and fo_start.inventory=={"wood":12,"stone":4,"fiber":10,"radish_seed":5,"lettuce_seed":3,"wheat_seed":3,"sapling":2},"default new-player backpack is exactly the world.gd:807 kit")
	var catalog:Array=load("res://scripts/build_folio.gd").FOREST_COLLECTION
	fo_collection=catalog.duplicate()
	expect(fo_collection.size()==12,"FOREST_COLLECTION has 12 ids")
	for kind in fo_collection:expect(World.BUILD.has(kind),"BUILD has a recipe for %s"%str(kind))
	expect(not world.state.get("flower_nursery",{}).get("garden",{}).get("complete",true),"fresh world: public garden not complete")
	chapter_one()
	if failed:return
	tea_route()
	if failed:return
	flower_a()
	if failed:return
	ledger_on[TOKEN_A]=false   # test-side bookkeeping only; flower ledger cannot track later spending
	expect(world.state.flower_nursery.garden.complete==true,"chapter three garden complete through earned actions")
	var steps:=["mine_commission","saplings","alloys","cotton","hardwood","loom","fund","star","chime","gate","diandian","pieces","frame","reload"]
	for step in steps:
		if failed:break
		print("EARNED_FOREST phase %s (actions %d, world s %.0f, coins %d)"%[step,actions,float(world.state.time),int(person().coins)])
		call("fo_phase_"+step)

func fo_phase_mine_commission() -> void:
	expect(int(world.state.mine_depths.unlocked)==1,"mine depth 1 before the commissions")
	commission_mine(false)
	if failed:return
	expect(int(world.state.mine_depths.unlocked)==5,"B1-B4 commissions earned: B5 open")
	expect(bench_cell!=FO_NONE and saw_cells.has(tok),"bench and sawmill built by the earned commission prerequisite")
	fo_kiln=fo_find_kiln()
	expect(fo_kiln!=FO_NONE,"own charcoal kiln standing from the commission prerequisite")
	for c in [bench_cell,saw_cells.get(tok,FO_NONE),fo_kiln]:
		if c is Vector2i:
			for dy in range(-1,3):
				for dx in range(-1,3):fo_reserved[World.key(c+Vector2i(dx,dy))]=true

func fo_phase_saplings() -> void:
	fo_want("sapling",FO_SAPLING_BATCH)
	fo_plant_saplings(FO_SAPLING_BATCH)

func fo_plant_saplings(count:int) -> void:
	count=mini(count,fo_held("sapling"))
	for i in count:
		var spot:=fo_find_block(1,1,"sapling")
		if spot==FO_NONE:return
		act("plant_tree",spot)
		fo_trees.append(spot)
		expect(world.state.forest.has(World.key(spot)) and not world.state.forest[World.key(spot)].mature,"sapling at %s planted, not yet mature"%str(spot))

func fo_phase_alloys() -> void:
	# --- boardwalk, crystal sand, glass (spore lamp) ---
	var planks_needed:=int(FoCoast.STAR_COST.plank)
	if fo_held("plank")<planks_needed:fo_process(saw_cells[tok],"plank",int(ceil(float(planks_needed-fo_held("plank"))/float(World.INDUSTRY.PROCESS.plank.yield))))
	fo_want("fiber",int(FoCoast.STAR_COST.fiber))
	# The mine commissions' shallow finds (mine_depths.gd:81) already put crystal sand in the backpack; the shore must add none before repair.
	var sand_held_before_shore:=fo_held("crystal_sand")
	expect(not world.state.wangan_star_walk and sand_held_before_shore<int(World.CRAFT.glass.ingredients.crystal_sand),"boardwalk unrepaired, no crystal sand yet")
	# Real walking to the closest dry cell (shore rows are blocked until repair), so the request passes the 3.2 reach gate and meets the repair lock.
	walk_to(FoCoast.STAR_SAND,3.0)
	fo_refuse_check(FoCoast.STAR_SAND_POINT,FoCoast.STAR_SAND,"","先修好星砂海岸的步道。","sand before repair (direct request, shore unreachable on foot)",false)
	act(FoCoast.STAR_REPAIR_POINT,FoCoast.STAR_REPAIR)
	expect(world.state.wangan_star_walk==true,"boardwalk repaired with earned planks")
	var sand_needed:=int(World.CRAFT.glass.ingredients.crystal_sand)
	var guard:=0
	while fo_held("crystal_sand")<sand_needed and guard<200 and not failed:
		guard+=1
		if float(world.state.time)>=float(world.state.wangan_star_sand_ready):act(FoCoast.STAR_SAND_POINT,FoCoast.STAR_SAND)
		else:fo_advance(30.0)
	expect(fo_held("crystal_sand")>=sand_needed,"gathered %d crystal sand"%fo_held("crystal_sand"))
	# --- charcoal: 1 for glass, 1 for the copper ingot batch ---
	var charcoal_needed:=int(World.CRAFT.glass.ingredients.charcoal)+int(World.INDUSTRY.PROCESS.copper_ingot.ingredients.charcoal)
	if fo_held("charcoal")<charcoal_needed:fo_process(fo_kiln,"charcoal",int(ceil(float(charcoal_needed-fo_held("charcoal"))/float(World.INDUSTRY.PROCESS.charcoal.yield))))
	fo_craft("glass")
	expect(fo_held("glass")>=int(World.BUILD[World.INDUSTRY.SPORE_LAMP].glass),"glass for the spore lamp")
	# --- copper ingots (mushroom post): reinforced pick, copper vein, smelter ---
	if fo_held("reinforced_pick")<1:fo_craft("reinforced_pick")
	var ore_needed:=int(World.BUILD.small_smelter.copper_ore)+int(World.INDUSTRY.PROCESS.copper_ingot.ingredients.copper_ore)*int(ceil(float(fo_total("copper_ingot"))/float(World.INDUSTRY.PROCESS.copper_ingot.yield)))
	var mined:=0
	guard=0
	while fo_held("copper_ore")<ore_needed and guard<30 and not failed:
		guard+=1
		var before:=fo_held("copper_ore")
		var ready:=float(world.state.copper.ready)-float(world.state.time)
		if ready>0.0:fo_advance(ready)
		act("pick",World.COPPER_CELL)
		mined+=1
		expect(fo_held("copper_ore")>before,"copper mining %d adds ore"%mined)
		if fo_held("copper_ore")>=int(World.BUILD.small_smelter.copper_ore) and fo_smelter==FO_NONE:
			expect(world.state.get("board",false)==true,"board flag earned by chapter-one donations (gates the stone workbench)")
			fo_build(World.INDUSTRY.STONE_WORKBENCH,fo_site("stone workbench"),"stone workbench")
			fo_smelter=fo_site("smelter")
			fo_build("small_smelter",fo_smelter,"small smelter")
	var ingot_batches:=int(ceil(float(fo_total("copper_ingot"))/float(World.INDUSTRY.PROCESS.copper_ingot.yield)))
	fo_process(fo_smelter,"copper_ingot",ingot_batches)
	expect(fo_held("copper_ingot")>=fo_total("copper_ingot"),"copper ingots %d >= %d for the mushroom post"%[fo_held("copper_ingot"),fo_total("copper_ingot")])

func fo_phase_cotton() -> void:
	var cloth:=int(World.BUILD[World.INDUSTRY.HOLLOW_BED].cotton_cloth)
	var cotton_needed:=cloth*int(World.INDUSTRY.PROCESS.cotton_cloth.ingredients.cotton)
	print("EARNED_FOREST cloth %d -> cotton %d, coins now %d"%[cloth,cotton_needed,int(person().coins)])
	var block:=fo_find_block(5,int(ceil(float(FO_PLOTS)/5.0)),"cotton plots")
	if failed:return
	for i in FO_PLOTS:fo_plot_cells.append(block+Vector2i(i%5,i/5))
	for c in fo_plot_cells:act("hoe",c)
	var guard:=0
	while fo_held("cotton")<cotton_needed and guard<14 and not failed:
		guard+=1
		fo_cotton_rounds+=1
		fo_wait_season("cotton",fo_plot_cells[0])
		var affordable:=mini(FO_PLOTS,int(person().coins)/int(World.CROPS.cotton.seed_price))
		if not expect(affordable>0,"coins %d buy at least one cotton seed"%int(person().coins)):return
		var planted:Array[Vector2i]=[]
		for i in affordable:
			var c:=fo_plot_cells[i]
			act("buy",RECEIVER,"cotton")
			fo_seeds_bought+=1
			act("seed",c,"cotton")
			act("water",c)
			planted.append(c)
		grow(planted)
		for c in planted:act("harvest",c)
		print("EARNED_FOREST cotton round %d planted %d cotton %d coins %d"%[fo_cotton_rounds,planted.size(),fo_held("cotton"),int(person().coins)])
		if fo_held("cotton")>=cotton_needed:break
		var full_cost:=FO_PLOTS*int(World.CROPS.cotton.seed_price)
		if int(person().coins)<full_cost and fo_held("cotton")>0:
			var coins_before:=int(person().coins)
			act("sell",RECEIVER,"cotton")
			expect(int(person().coins)>coins_before,"sold the harvest to fund the next planting")
	expect(fo_held("cotton")>=cotton_needed,"cotton %d >= %d"%[fo_held("cotton"),cotton_needed])

func fo_phase_hardwood() -> void:
	var need:=fo_total("hardwood")+int(World.CRAFT.woodwork_parts.ingredients.hardwood)
	var cycles:=0
	while fo_held("hardwood")<need and cycles<8 and not failed:
		cycles+=1
		fo_hard_cycles+=1
		if fo_trees.is_empty():
			fo_want("sapling",FO_SAPLING_BATCH)
			fo_plant_saplings(FO_SAPLING_BATCH)
		# Trees need TREE_TIME of world time; step in chunks until every planted tree is mature (never write the flag).
		# A tree never matures under a player standing within 0.8 tile (world.gd:1513-1517), so really walk off the saplings first.
		if fo_trees.any(func(c:Vector2i)->bool:return Vector2(person().x,person().y).distance_to(Vector2(c)+Vector2(0.5,0.5))<1.5):walk_to(saw_cells[tok])
		var wait_guard:=0
		while not failed and fo_trees.any(func(c:Vector2i)->bool:return not world.state.forest.get(World.key(c),{}).get("mature",false)):
			wait_guard+=1
			if not expect(wait_guard<=20,"planted trees matured within %d s"%int(20*60)):return
			fo_advance(60.0)
		var cut:=fo_trees.duplicate()
		fo_trees.clear()
		for c in cut:
			if failed:return
			expect(world.state.forest.has(World.key(c)) and world.state.forest[World.key(c)].mature,"planted tree at %s matured"%str(c))
			var before:=fo_held("hardwood")
			for i in 3:act("axe",c)
			expect(fo_held("hardwood")-before==World.HARDWOOD_YIELD,"felling the mature tree at %s gave %d hardwood"%[str(c),World.HARDWOOD_YIELD])
		# Re-plant the returned saplings for the next cycle (new cells; felled cells stay reserved).
		if fo_held("hardwood")<need:fo_plant_saplings(FO_SAPLING_BATCH)
		print("EARNED_FOREST hardwood cycle %d: hardwood %d / %d"%[cycles,fo_held("hardwood"),need])
	expect(fo_held("hardwood")>=need,"hardwood %d >= %d (pieces %d + loom parts)"%[fo_held("hardwood"),need,fo_total("hardwood")])

func fo_phase_loom() -> void:
	if fo_held("woodwork_parts")<int(World.BUILD.loom.woodwork_parts):
		if fo_held("plank")<int(World.CRAFT.woodwork_parts.ingredients.plank):fo_process(saw_cells[tok],"plank",1)
		fo_craft("woodwork_parts")
	fo_loom=fo_site("loom")
	fo_build("loom",fo_loom,"loom")
	var cloth:=int(World.BUILD[World.INDUSTRY.HOLLOW_BED].cotton_cloth)
	fo_process(fo_loom,"cotton_cloth",cloth)
	expect(fo_held("cotton_cloth")==cloth,"loom produced %d cotton cloth (%d)"%[cloth,fo_held("cotton_cloth")])

## Coins for the remaining seed purchases: more cotton sell-and-replant rounds (all remaining cotton is surplus now).
func fo_phase_fund() -> void:
	var star_seeds:=int(ceil(float(fo_total("star_mushroom"))/float(World.CROPS.star_mushroom.yield)))
	var chime_plants:=fo_total("chime_herb")+FO_GIFT_DAYS
	var target:=star_seeds*int(World.CROPS.star_mushroom.seed_price)+chime_plants*int(World.CROPS.chime_herb.seed_price)+3*40+60
	var guard:=0
	# The loom is done, so the cotton left over from the last cotton round is pure surplus: sell it for seed money (real sell action).
	if fo_held("cotton")>0 and int(person().coins)<target:
		var surplus_before:=int(person().coins)
		act("sell",RECEIVER,"cotton")
		expect(int(person().coins)>surplus_before,"sold leftover surplus cotton (coins %d -> %d)"%[surplus_before,int(person().coins)])
	while int(person().coins)<target and guard<10 and not failed:
		guard+=1
		fo_cotton_rounds+=1
		fo_wait_season("cotton",fo_plot_cells[0])
		var affordable:=mini(FO_PLOTS,int(person().coins)/int(World.CROPS.cotton.seed_price))
		if not expect(affordable>0,"coins %d fund cotton seeds"%int(person().coins)):return
		var planted:Array[Vector2i]=[]
		for i in affordable:
			var c:=fo_plot_cells[i]
			act("buy",RECEIVER,"cotton")
			fo_seeds_bought+=1
			act("seed",c,"cotton")
			act("water",c)
			planted.append(c)
		grow(planted)
		for c in planted:act("harvest",c)
		var coins_before:=int(person().coins)
		act("sell",RECEIVER,"cotton")
		expect(int(person().coins)>coins_before,"fund round %d sold cotton"%guard)
	expect(int(person().coins)>=target,"coins %d >= %d for star-mushroom and chime-herb seeds"%[int(person().coins),target])

func fo_phase_star() -> void:
	var rounds:=int(ceil(float(fo_total("star_mushroom"))/float(World.CROPS.star_mushroom.yield)))
	for i in rounds:act("buy",RECEIVER,"star_mushroom")
	expect(fo_held("star_mushroom_seed")==rounds,"bought %d star-mushroom seeds from 小栗"%rounds)
	var plot:=empty_home_plot()
	expect(plot!=FO_NONE,"own empty home plot for the refusal check")
	if plot!=FO_NONE:refuse("seed",plot,"star_mushroom","星夜菇要種在金瓜石第五層的洞內菌床")
	expect(fo_held("star_mushroom_seed")==rounds,"refused home planting keeps the seeds")
	var mine:=World.MINES
	travel(FERRY,"toucheng")
	travel(World.TRANSIT.points("toucheng").rail.cell,"ruifang")
	travel(World.TRANSIT.points("ruifang").bus.cell,"jiufen")
	travel(World.TRANSIT.points("jiufen").shuttle.cell,"jinguashi")
	act("mine_travel",mine.ENTRY,mine.IDS[0])
	for depth in range(4):act("mine_travel",mine.DOWN,mine.IDS[depth+1])
	expect(world.player_region(tok)==mine.IDS[4],"standing on B5 by the stairs")
	act("hoe",FO_MUSHROOM_BED)
	for n in rounds:
		if failed:return
		act("seed",FO_MUSHROOM_BED,"star_mushroom")
		grow([FO_MUSHROOM_BED])
		var before:=fo_held("star_mushroom")
		act("harvest",FO_MUSHROOM_BED)
		expect(fo_held("star_mushroom")-before==int(World.CROPS.star_mushroom.yield),"mushroom round %d yields %d"%[n+1,int(World.CROPS.star_mushroom.yield)])
	expect(fo_held("star_mushroom")>=fo_total("star_mushroom"),"star mushrooms %d >= %d"%[fo_held("star_mushroom"),fo_total("star_mushroom")])
	for level in range(mine.SHALLOW_DEPTH,1,-1):act("mine_travel",mine.UP,mine.IDS[level-2])
	act("mine_travel",mine.UP,"jinguashi")
	travel(World.TRANSIT.STATIONS.jinguashi.cell,"home")

func fo_phase_chime() -> void:
	var plants:=fo_total("chime_herb")+FO_GIFT_DAYS
	var batch:Array[Vector2i]=[]
	for i in plants:
		act("buy",RECEIVER,"chime_herb")
		fo_seeds_bought+=1
		var c:=fo_plot_cells[i%FO_PLOTS]
		act("seed",c,"chime_herb")
		act("water",c)
		batch.append(c)
	grow(batch)
	var before:=fo_held("chime_herb")
	for c in batch:act("harvest",c)
	expect(fo_held("chime_herb")-before==plants*int(World.CROPS.chime_herb.yield),"chime herb harvest gives %d"%(plants*int(World.CROPS.chime_herb.yield)))
	expect(fo_held("chime_herb")>=fo_total("chime_herb")+FO_GIFT_DAYS,"chime herb %d >= %d"%[fo_held("chime_herb"),fo_total("chime_herb")+FO_GIFT_DAYS])

## Gated piece asserted in its refusal state before the story: nothing spent, nothing placed, state identical.
func fo_phase_gate() -> void:
	var frame:Dictionary=World.BUILD[FoFixtures.BARK_FRAME]
	fo_want("wood",int(frame.wood))
	fo_want("resin",int(frame.resin))
	var cell:=fo_site("bark frame gate probe")
	if cell==FO_NONE:return
	expect(not World.RESIDENT_GOALS.done(person(),"diandian").has(2),"點點 goal 2 not done before the story")
	var before_bag:=bag().duplicate(true)
	refuse("build",cell,FoFixtures.BARK_FRAME,World.RESIDENT_GOALS.BARK_FRAME_LOCK)
	expect_same(bag(),before_bag,"refused bark frame consumed nothing")
	expect(not world.state.objects.has(World.key(cell)),"refused bark frame placed nothing")

## 點點 goals 1 and 2 (resident_goals.gd:404-413) through talk, liked gift (chime herb), sketches, sitting at the pool.
func fo_phase_diandian() -> void:
	var bond=World.RESIDENT_BOND
	var goals=World.RESIDENT_GOALS
	expect(bond.stage(person(),"diandian")==0 and not goals.done(person(),"diandian").has(1),"no 點點 bond before the first visit")
	# Visit A: first talk and liked gift.
	fo_travel_to_star_garden()
	if failed:return
	var spot:Vector2i=bond.GARDEN_CELL
	act("resident_talk",spot,"diandian")
	fo_talks+=1
	act("resident_gift",spot,"diandian:chime_herb")
	fo_gifts+=1
	expect(bond.stage(person(),"diandian")>=1,"點點 known after the first visit (stage %d)"%bond.stage(person(),"diandian"))
	var day_a:=int(bond.day(float(world.state.time)))
	fo_refuse_check("resident_talk",spot,"diandian","今天已經和點點聊過了，明天再來坐坐。","second talk on the same day",false)
	fo_return_from_star_garden()
	if failed:return
	# Three different crops sketched at home.
	var sketch_kinds:=["radish","wheat","potato"]
	var cells:Array[Vector2i]=[]
	for i in sketch_kinds.size():
		var kind:String=sketch_kinds[i]
		var c:=fo_plot_cells[i]
		if fo_held(kind+"_seed")<1:act("buy",RECEIVER,kind)
		act("seed",c,kind)
		cells.append(c)
	for c in cells:act("sketch_crop",c)
	expect(person().get(goals.SKETCH_KEY,{}).size()==goals.SKETCH_TARGET,"three crop sketches recorded")
	# Visit B on a later world day: talk + liked gift reach the second stage.
	fo_next_day()
	fo_travel_to_star_garden()
	if failed:return
	expect(int(bond.day(float(world.state.time)))>day_a,"visit B is a later world day")
	act("resident_talk",spot,"diandian")
	fo_talks+=1
	act("resident_gift",spot,"diandian:chime_herb")
	fo_gifts+=1
	expect(bond.stage(person(),"diandian")>=2,"點點 reached stage 2 (points %d)"%bond.points(person(),"diandian"))
	act(goals.ACTION,spot,"diandian:1::")
	expect(goals.done(person(),"diandian").has(1),"goal 1 〈帽沿底下的顏色〉 done")
	act(goals.DIANDIAN_SEAT_ACTION,spot)
	expect(person().get(goals.DIANDIAN_SEAT_KEY,false)==true,"seated by the reflecting pool")
	act(goals.ACTION,spot,"diandian:2:knees:")
	expect(goals.done(person(),"diandian").has(2),"goal 2 〈沒畫好的手〉 done: bark frame unlocked")
	fo_return_from_star_garden()

func fo_phase_pieces() -> void:
	# Hedgehog basket must not sit on a food site (world.gd:7062).
	for kind in FO_ORDER:
		if failed:return
		var cell:=fo_site(kind)
		if cell==FO_NONE:return
		if kind=="hedgehog_basket" and World.Hedgehog.is_food_site(cell):
			cell=fo_site(kind+" retry")
		var folio_kind:String=fo_kind(kind)
		fo_build(folio_kind,cell,kind,"ground" if folio_kind==World.INDUSTRY.LEAF_MAT else "objects")
	expect(fo_placed.size()>=FO_ORDER.size(),"eleven ungated pieces placed")

## Short name -> World constant (names equal the FOREST_COLLECTION constants).
func fo_kind(short:String) -> String:
	match short:
		"quiet_birdhouse":return World.INDUSTRY.QUIET_BIRDHOUSE
		"hedgehog_basket":return World.INDUSTRY.HEDGEHOG_BASKET
		"leaf_desk":return World.INDUSTRY.LEAF_DESK
		"mushroom_post":return World.INDUSTRY.MUSHROOM_POST
		"mushroom_stool":return World.INDUSTRY.MUSHROOM_STOOL
		"spore_lamp":return World.INDUSTRY.SPORE_LAMP
		"acorn_cabinet":return World.INDUSTRY.ACORN_CABINET
		"mushroom_table":return World.INDUSTRY.MUSHROOM_TABLE
		"hollow_bed":return World.INDUSTRY.HOLLOW_BED
		"forest_arch":return World.INDUSTRY.FOREST_ARCH
		"leaf_mat":return World.INDUSTRY.LEAF_MAT
	expect(false,"unknown short kind "+short)
	return ""

func fo_phase_frame() -> void:
	# A wooden wall hook cell: wall one north of the hook (wall_fixtures.gd:49-53).
	var block:=fo_find_block(3,3,"bark frame wall")
	if failed:return
	fo_hook=block+Vector2i(1,2)
	var wall_cell:=fo_hook+Vector2i.UP
	fo_want("wood",int(World.BUILD.wall.wood)+int(World.BUILD[FoFixtures.BARK_FRAME].wood))
	fo_want("resin",int(World.BUILD[FoFixtures.BARK_FRAME].resin))
	fo_stand_clear(fo_hook)
	act("build",wall_cell,"wall")
	expect(world.state.objects.has(World.key(wall_cell)) and str(world.state.objects[World.key(wall_cell)].type)=="wall","own wall stands above the hook")
	# The story was earned in fo_phase_diandian, so the frame builds now.
	fo_build(FoFixtures.BARK_FRAME,fo_hook,"bark frame")
	expect(not world.blocked(fo_hook),"frame front stays walkable")

func fo_phase_reload() -> void:
	expect(fo_placed.size()==12 or fo_placed.size()>=12,"all 12 forest pieces are in placed (%d incl. stations)"%fo_placed.size())
	for kind in fo_collection:expect(fo_placed.has(kind),"collection id %s placed"%str(kind))
	world.save()
	var expected_objects:={}
	for kind in fo_placed:
		var table:String="ground" if fo_layer.get(kind,"objects")=="ground" else "objects"
		expected_objects[kind]=world.state[table][World.key(fo_placed[kind])].duplicate(true)
	var expected_inventory:=bag().duplicate(true)
	var expected_coins:=int(person().coins)
	var expected_goals:Dictionary=person().get("bond_goals",{}).duplicate(true)
	var expected_bonds:Dictionary=person().get("bonds",{}).duplicate(true)
	var reopened:=World.new()
	if not expect(reopened.load_world(save_path) and not reopened.recovered_from_backup,"primary save loads through SaveSchema"):return
	reopened.add_player(tok,"Forest A")
	for kind in fo_placed:
		var table:String="ground" if fo_layer.get(kind,"objects")=="ground" else "objects"
		var k:=World.key(fo_placed[kind])
		expect(reopened.state[table].has(k) and str(reopened.state[table][k].type)==kind,"%s survives save/reload at %s"%[kind,str(fo_placed[kind])])
		expect_same(reopened.state[table].get(k,{}),expected_objects[kind],"%s record equal after JSON canonicalisation"%kind)
	expect_same(reopened.state.players[tok].inventory,expected_inventory,"inventory preserved")
	expect(int(reopened.state.players[tok].coins)==expected_coins,"coins preserved")
	expect_same(reopened.state.players[tok].get("bond_goals",{}),expected_goals,"resident goals preserved (點點 1 and 2)")
	expect_same(reopened.state.players[tok].get("bonds",{}),expected_bonds,"bond points preserved")
	expect(World.RESIDENT_GOALS.done(reopened.state.players[tok],"diandian").has(2),"點點 goal 2 survives reload")
	expect(reopened.state.picnic==true and reopened.state.flower_nursery.garden.complete==true and int(reopened.state.mine_depths.unlocked)==5,"picnic, garden and mine depth preserved")
	print("EARNED_FOREST reload verified %d placed kinds (12 forest pieces plus stations)"%fo_placed.size())
