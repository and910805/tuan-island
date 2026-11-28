extends "res://tests/test_flower_journey.gd"
## T069 earned acquisition gate: the 海邊 (coast) furniture style, end to end.
##
## PROGRAM VERIFICATION WITH AN ACCELERATED IN-PROCESS CLOCK, NOT HUMAN PACING.
## One fresh single-player World. Everything goes through World.act (after walking
## cell by cell with World.move_player, inherited walk_to) and World.step(dt,true).
## NOTHING in this file writes inventory, coins, flags, objects, crops, forest,
## position or world time. The only prerequisite is the reused (unmodified)
## test_flower_journey.chapter_one(): chapter one earned on a fresh world, which
## ends with the 渡口野餐 (the only unlock gate of the 招牌攤車).
##
## Pieces of the style (World.BUILD / World.CRAFT, build_folio COAST_COLLECTION):
##   fish counter, shell round table, rope rack, wooden oar sign, three glass shell
##   bottles (crafted, then put on the shell table), white register, signature cart,
##   striped awning, beach chair, coast wardrobe, lifebuoy wall fixture.
## The 海風明信片架 is gated by 洛洛's second goal; this file only proves that gate
## refuses (the story itself is earned in test_resident_goal_journey).
##
## Material chains (each unit comes from a source the player can reach):
##   wood/stone/fiber  axe on trees, pick on rocks, axe on grass
##   hardwood          two planted saplings left to mature (TREE_TIME), then axe
##   plank, charcoal   bench-built sawmill and charcoal kiln (kits crafted at the bench)
##   rope              handcraft_rope from fiber
##   crystal sand, seashell  Wangan star coast after the planks repair the boardwalk
##   glass, bottles    bench recipes
##   copper ore        pick at World.COPPER_CELL after a crafted 強化石鎬
##   copper ingot      small smelter (stone + 5 copper ore) with charcoal
##   cotton_cloth      cotton seeds bought from 小栗 with earned coins, farmed
##                     (sell-and-replant compounding), woven at a loom
##                     (loom needs woodwork_parts: planks + hardwood)

const Coast=preload("res://scripts/wangan_coast.gd")
const Cards=World.POSTCARDS
const OarSign=preload("res://scripts/oar_sign.gd")
const Fixtures=World.WALL_FIXTURES
const NONE:=Vector2i(-1,-1)
const SEARCH_ORIGIN:=Vector2i(44,37)
const PLOT_COUNT:=20
const COTTON_NEED_MARGIN:=0

var reserved:={}
var sim_seconds:=0.0
var hits:=0
var trees_cut:=0
var rocks_hit:=0
var grass_hit:=0
var started_ms:=0
var bench:=NONE
var sawmill:=NONE
var kiln:=NONE
var smelter:=NONE
var loom:=NONE
var placed:={}          # kind -> cell
var start_fixture:={}
var cotton_rounds:=0
var seeds_bought:=0
var cotton_sold:=0
var sapling_cells:Array[Vector2i]=[]
var plot_cells:Array[Vector2i]=[]

func finish() -> void:
	print("EARNED_COAST stats label=\"%s\" actions=%d walk_tiles=%d world_seconds_simulated=%.1f total_world_seconds=%.1f trees_cut=%d rocks_hit=%d grass_hit=%d cotton_rounds=%d seeds_bought=%d cotton_sold=%d placed=%s runtime_ms=%d"%[LABEL,actions,walking,sim_seconds,float(world.state.get("time",0.0)),trees_cut,rocks_hit,grass_hit,cotton_rounds,seeds_bought,cotton_sold,JSON.stringify(placed),Time.get_ticks_msec()-started_ms])
	print("EARNED_COAST_TESTS checks=%d failures=%d"%[checks,failures])
	quit(1 if failures>0 or checks==0 else 0)

func expect(condition:bool,message:String) -> bool:
	checks+=1
	if not condition:
		failures+=1
		failed=true
		push_error("EARNED_COAST FAIL: "+message)
		print("EARNED_COAST FAIL: "+message)
	return condition

# ---------------------------------------------------------------- helpers

func held(item:String) -> int:
	return int(bag().get(item,0))

func here() -> Vector2i:
	return Vector2i(floori(person().x),floori(person().y))

func advance(seconds:float) -> void:
	var left:=seconds
	while left>0.0 and not failed:
		var chunk:=minf(left,240.0)
		expect(world.step(chunk,true),"world step %.0f s: %s"%[chunk,str(world.step_error)])
		left-=chunk
		sim_seconds+=chunk

func cell_free(c:Vector2i) -> bool:
	var k:=World.key(c)
	if reserved.has(k):return false
	if not world.is_land(c) or world.water(c) or world.protected(c) or world.blocked(c) or world.resource(c)!="":return false
	for layer in ["objects","ground","roofs","crops","forest"]:
		if world.state[layer].has(k):return false
	return true

## Nearest free w x h block (top-left) around SEARCH_ORIGIN; reserves it.
func find_block(w:int,h:int,label:String) -> Vector2i:
	for d in range(0,26):
		for y in range(SEARCH_ORIGIN.y-d,SEARCH_ORIGIN.y+d+1):
			for x in range(SEARCH_ORIGIN.x-d,SEARCH_ORIGIN.x+d+1):
				if maxi(absi(x-SEARCH_ORIGIN.x),absi(y-SEARCH_ORIGIN.y))!=d:continue
				var ok_block:=true
				for dy in h:
					for dx in w:
						if not cell_free(Vector2i(x+dx,y+dy)):ok_block=false;break
					if not ok_block:break
				if not ok_block:continue
				if route(Vector2i(x+w/2,y+h-1),2.0).is_empty():continue
				for dy in h:
					for dx in w:reserved[World.key(Vector2i(x+dx,y+dy))]=true
				print("EARNED_COAST site %s block %dx%d at (%d,%d)"%[label,w,h,x,y])
				return Vector2i(x,y)
	expect(false,"no free %dx%d block for %s"%[w,h,label])
	return NONE

## 5x4 block; the piece sits at its inner anchor (x+1,y+1) so every footprint up to 3x2 plus a one-cell margin fits.
func site(label:String) -> Vector2i:
	var block:=find_block(5,4,label)
	return NONE if block==NONE else block+Vector2i(1,1)

func gather_until(item:String,minimum:int,kind:String) -> void:
	var rounds:=0
	while held(item)<minimum and not failed:
		rounds+=1
		if not expect(rounds<=120,"gathering %s exceeded 120 sources"%item):return
		var target:=find_resource(kind)
		if not expect(target!=NONE,"no reachable natural %s for %s"%[kind,item]):return
		var n:=3 if kind=="tree" else (2 if kind=="rock" else 1)
		for i in n:act("axe" if kind!="rock" else "pick",target)
		hits+=n
		match kind:
			"tree":trees_cut+=1
			"rock":rocks_hit+=1
			_:grass_hit+=1

func want(item:String,amount:int) -> void:
	match item:
		"wood":gather_until("wood",amount,"tree")
		"stone":gather_until("stone",amount,"rock")
		"fiber":
			if held("fiber")<amount:
				if find_resource("grass")!=NONE:gather_until("fiber",amount,"grass")
				if held("fiber")<amount:gather_until("fiber",amount,"tree")
		_:expect(false,"want: unsupported item "+item)

func spend_cost(cost:Dictionary) -> void:
	for item in cost:
		if item in ["name"]:continue
		if item in ["wood","stone","fiber"]:want(item,int(cost[item]))

func build_piece(kind:String,cell:Vector2i,label:String) -> void:
	var cost:Dictionary=World.BUILD[kind]
	spend_cost(cost)
	if failed:return
	for item in cost:
		if item=="name":continue
		if not expect(held(item)>=int(cost[item]),"%s: holding %d %s of %d needed before building"%[label,held(item),item,int(cost[item])]):return
	stand_clear(cell)
	var before:=bag().duplicate(true)
	var result:=act("build",cell,kind)
	if failed:return
	for item in cost:
		if item=="name":continue
		expect(int(before.get(item,0))-held(item)==int(cost[item]),"%s: %s debited exactly %d"%[label,item,int(cost[item])])
	expect(world.state.objects.has(World.key(cell)) and str(world.state.objects[World.key(cell)].type)==kind and str(world.state.objects[World.key(cell)].owner)==tok,"%s: %s stands at %s owned by me (%s)"%[label,kind,str(cell),str(result.get("message",""))])
	placed[kind]=cell

## Walks (same cell-by-cell movement as walk_to) to a tile outside the piece's whole 5x4 block so the
## builder never stands in the footprint ("someone is standing there" rule).
func stand_clear(cell:Vector2i) -> void:
	if failed:return
	var outside:=func(t:Vector2i)->bool:return t.x<cell.x-1 or t.x>cell.x+3 or t.y<cell.y-1 or t.y>cell.y+2
	var path:=route(cell,2.6,outside)
	if path.is_empty():return
	for index in range(1,path.size()):
		var direction:=Vector2(path[index]-path[index-1])
		for step in range(4):world.move_player(tok,direction,0.25/3.6)
		walking+=1

func craft(kind:String) -> void:
	var recipe:Dictionary=World.CRAFT[kind]
	spend_cost(recipe.ingredients)
	if failed:return
	var before:=bag().duplicate(true)
	act("craft",bench,kind)
	if failed:return
	for item in recipe.ingredients:
		expect(int(before.get(item,0))-held(item)==int(recipe.ingredients[item]) or item==kind,"craft %s: %s debited %d"%[kind,item,int(recipe.ingredients[item])])
	expect(held(kind)==int(before.get(kind,0))+int(recipe.yield),"craft %s yields exactly %d"%[kind,int(recipe.yield)])

## One start/advance/claim cycle at a manual or sawmill-like station.
func process(station:Vector2i,kind:String,batches:int) -> void:
	var recipe:Dictionary=World.INDUSTRY.PROCESS[kind]
	for batch in batches:
		if failed:return
		spend_cost(recipe.ingredients)
		var before:=held(kind)
		act("start_processing",station,kind)
		advance(float(recipe.time))
		act("claim_processing",station)
		expect(held(kind)==before+int(recipe.yield),"%s batch %d yields exactly %d"%[kind,batch+1,int(recipe.yield)])

# ---------------------------------------------------------------- journey

func run() -> void:
	started_ms=Time.get_ticks_msec()
	tok=TOKEN_A
	world.add_player(TOKEN_A,"Coast A")
	start_fixture={"inventory":bag().duplicate(true),"coins":int(person().coins),"time":float(world.state.time),"objects":world.state.objects.size(),"crops":world.state.crops.size(),"players":world.state.players.size(),"picnic":world.state.picnic}
	print("EARNED_COAST start fixture (fresh world, no grants) = %s"%JSON.stringify(start_fixture))
	expect(world.state.objects.is_empty() and not world.state.picnic and world.state.players.size()==1,"fresh world: no objects, no picnic, one player")
	chapter_one()
	if failed:return
	expect(world.state.picnic==true,"picnic earned through chapter one")
	var after_ch1:={"actions":actions,"coins":int(person().coins),"wood":held("wood"),"stone":held("stone"),"fiber":held("fiber"),"sapling":held("sapling"),"time":float(world.state.time),"day":WEATHER.day_index(float(world.state.time)),"season":WEATHER.season_on_day(WEATHER.day_index(float(world.state.time)))}
	print("EARNED_COAST after chapter one = %s"%JSON.stringify(after_ch1))
	var steps:=["workshop","hardwood_plant","boardwalk","coast_gather","glass_and_bottles","copper","cotton","hardwood_cut","loom","pieces","gates","reload"]
	for step in steps:
		if failed:break
		print("EARNED_COAST phase %s (actions %d, world s %.0f)"%[step,actions,float(world.state.time)])
		call("phase_"+step)

func phase_workshop() -> void:
	var bench_block:=site("bench")
	bench=bench_block
	build_piece("bench",bench,"workbench")
	sawmill=site("sawmill")
	kiln=site("kiln")
	if failed:return
	craft("sawmill_kit")
	craft("kiln_kit")
	build_piece("sawmill",sawmill,"sawmill")
	build_piece("charcoal_kiln",kiln,"charcoal kiln")
	# 10 planks (8 boardwalk + 2 woodwork_parts), 6 charcoal (3 glass + 3 copper ingot batches).
	process(sawmill,"plank",5)
	process(kiln,"charcoal",3)

func phase_hardwood_plant() -> void:
	expect(held("sapling")>=2,"felled trees gave at least two saplings (%d)"%held("sapling"))
	for i in 2:
		var spot:=find_block(1,1,"sapling %d"%i)
		if spot==NONE:return
		act("plant_tree",spot)
		sapling_cells.append(spot)
		expect(world.state.forest.has(World.key(spot)) and not world.state.forest[World.key(spot)].mature,"sapling %d planted, not yet mature"%i)

func phase_boardwalk() -> void:
	expect(not world.state.wangan_star_walk and held("crystal_sand")==0 and held(Coast.SHELL_ITEM)==0,"boardwalk unrepaired, no sand or shells yet")
	expect(held("plank")>=int(Coast.STAR_COST.plank),"holding sawmill planks %d"%held("plank"))
	want("fiber",int(Coast.STAR_COST.fiber))
	var early:=refuse_check(Coast.STAR_SAND_POINT,Coast.STAR_SAND,"","先修好星砂海岸的步道。","sand before repair (shore unreachable on foot, direct request)",false)
	act(Coast.STAR_REPAIR_POINT,Coast.STAR_REPAIR)
	expect(world.state.wangan_star_walk==true,"boardwalk repaired with earned planks")

## refuse() requires an exact message; this variant only needs the action to fail and the state to stay put.
func refuse_check(action:String,target:Vector2i,extra:String,message:String,label:String,walk:=true) -> bool:
	if failed:return false
	if walk:walk_to(target)
	if failed:return false
	actions+=1
	var before:=world.state.duplicate(true)
	var result:=world.act(tok,"coast-refuse-%d"%actions,action,target,extra)
	expect(not result.ok,"%s refused (%s)"%[label,str(result.get("message",""))])
	if str(result.get("message",""))!=message:print("EARNED_COAST note %s message differs: '%s'"%[label,str(result.get("message",""))])
	expect(world.state==before,"%s refusal changed nothing"%label)
	return true

func phase_coast_gather() -> void:
	var sand_needed:=0
	for batch in 3:sand_needed+=int(World.CRAFT.glass.ingredients.crystal_sand)
	var shells_needed:=int(World.BUILD[World.INDUSTRY.SHELL_TABLE].seashell)+3*int(World.INDUSTRY.SHELL_BOTTLE_COST.seashell)
	var guard:=0
	while (held("crystal_sand")<sand_needed or held(Coast.SHELL_ITEM)<shells_needed) and guard<400 and not failed:
		guard+=1
		var progressed:=false
		if held("crystal_sand")<sand_needed and float(world.state.time)>=float(world.state.wangan_star_sand_ready):
			act(Coast.STAR_SAND_POINT,Coast.STAR_SAND)
			progressed=true
		if held(Coast.SHELL_ITEM)<shells_needed and float(world.state.time)>=float(world.state.wangan_shell_ready) and not Coast.high_tide(float(world.state.time)):
			act(Coast.SHELL_POINT,Coast.SHELL_CELL)
			progressed=true
		if not progressed:advance(30.0)
	expect(held("crystal_sand")==sand_needed and held(Coast.SHELL_ITEM)==shells_needed,"gathered %d sand and %d shells (%d / %d)"%[sand_needed,shells_needed,held("crystal_sand"),held(Coast.SHELL_ITEM)])

func phase_glass_and_bottles() -> void:
	for batch in 3:craft("glass")
	expect(held("glass")==6,"three glass batches give six glass")
	for kind in World.INDUSTRY.SHELL_BOTTLES:craft(kind)
	expect(held("glass")==0,"all glass spent on bottles")
	for kind in World.INDUSTRY.SHELL_BOTTLES:expect(held(kind)==1,"holding one %s"%kind)

func phase_copper() -> void:
	craft("reinforced_pick")
	var ore_needed:=int(World.BUILD.small_smelter.copper_ore)+6
	var mined:=0
	var guard:=0
	while held("copper_ore")<ore_needed and guard<20 and not failed:
		guard+=1
		var before:=held("copper_ore")
		act("pick",World.COPPER_CELL)
		mined+=1
		expect(held("copper_ore")>before,"copper mining %d adds ore"%mined)
		if held("copper_ore")>=int(World.BUILD.small_smelter.copper_ore) and smelter==NONE:
			expect(world.state.get("board",false)==true,"board flag earned by chapter-one donations (gates the stone workbench)")
			build_piece(World.INDUSTRY.STONE_WORKBENCH,site("stone workbench"),"stone workbench")
			smelter=site("smelter")
			build_piece("small_smelter",smelter,"small smelter")
		advance(12.0)
	process(smelter,"copper_ingot",3)
	expect(held("copper_ingot")==6,"three smelter batches give six copper ingots (%d)"%held("copper_ingot"))

func cotton_total_needed() -> int:
	var cloth:=0
	for kind in [World.INDUSTRY.COAST_CART,World.INDUSTRY.COAST_AWNING,World.INDUSTRY.BEACH_CHAIR,World.RESIDENT_GOALS.COAST_WARDROBE]:cloth+=int(World.BUILD[kind].cotton_cloth)
	cloth+=int(World.BUILD[Fixtures.LIFEBUOY].cotton_cloth)
	return cloth

func phase_cotton() -> void:
	var cloth:=cotton_total_needed()
	var cotton_needed:=cloth*int(World.INDUSTRY.PROCESS.cotton_cloth.ingredients.cotton)
	print("EARNED_COAST cloth %d -> cotton %d, coins now %d"%[cloth,cotton_needed,int(person().coins)])
	var block:=find_block(5,PLOT_COUNT/5,"cotton plots")
	if failed:return
	for i in PLOT_COUNT:plot_cells.append(block+Vector2i(i%5,i/5))
	for c in plot_cells:act("hoe",c)
	var guard:=0
	while held("cotton")<cotton_needed and guard<14 and not failed:
		guard+=1
		cotton_rounds+=1
		expect(World.crop_grows_in_season("cotton","home",plot_cells[0],float(world.state.time)),"cotton in season on round %d"%cotton_rounds)
		var affordable:=mini(PLOT_COUNT,int(person().coins)/int(World.CROPS.cotton.seed_price))
		if not expect(affordable>0,"coins %d buy at least one cotton seed"%int(person().coins)):return
		var planted:Array[Vector2i]=[]
		for i in affordable:
			var c:=plot_cells[i]
			act("buy",RECEIVER,"cotton")
			seeds_bought+=1
			act("seed",c,"cotton")
			act("water",c)
			planted.append(c)
		grow(planted)
		for c in planted:act("harvest",c)
		print("EARNED_COAST cotton round %d planted %d cotton %d coins %d"%[cotton_rounds,planted.size(),held("cotton"),int(person().coins)])
		if held("cotton")>=cotton_needed:break
		# Keep the harvest once a full plot of seeds is affordable without selling; otherwise sell to fund more plots.
		var full_cost:=PLOT_COUNT*int(World.CROPS.cotton.seed_price)
		if int(person().coins)<full_cost and held("cotton")>0:
			var before:=int(person().coins)
			cotton_sold+=held("cotton")
			act("sell",RECEIVER,"cotton")
			expect(int(person().coins)>before,"sold the harvest to fund the next planting")
	expect(held("cotton")>=cotton_needed,"cotton %d >= %d"%[held("cotton"),cotton_needed])

func phase_loom() -> void:
	craft("woodwork_parts")
	loom=site("loom")
	build_piece("loom",loom,"loom")
	process(loom,"cotton_cloth",cotton_total_needed())
	expect(held("cotton_cloth")==cotton_total_needed(),"loom produced %d cloth (%d)"%[cotton_total_needed(),held("cotton_cloth")])

func phase_hardwood_cut() -> void:
	# Saplings were planted before the long waits; they have had well over TREE_TIME.
	for c in sapling_cells:
		expect(world.state.forest.has(World.key(c)) and world.state.forest[World.key(c)].mature,"planted tree at %s matured"%str(c))
	var need:=int(World.BUILD[World.OAR_SIGN.KIND].hardwood)+int(World.CRAFT.woodwork_parts.ingredients.hardwood)
	for c in sapling_cells:
		if held("hardwood")>=need:break
		for i in 3:act("axe",c)
	expect(held("hardwood")>=need,"hardwood %d >= %d for the oar sign"%[held("hardwood"),need])

func phase_pieces() -> void:
	var order:Array=[World.INDUSTRY.COAST_FISH_COUNTER,World.INDUSTRY.SHELL_TABLE,"rope_rack",World.OAR_SIGN.KIND,World.INDUSTRY.COAST_REGISTER,World.INDUSTRY.COAST_CART,World.INDUSTRY.COAST_AWNING,World.INDUSTRY.BEACH_CHAIR,World.RESIDENT_GOALS.COAST_WARDROBE]
	for kind in order:
		if failed:return
		if kind=="rope_rack":
			var cost:Dictionary=World.BUILD[kind]
			want("fiber",int(cost.rope)*World.ROPE_FIBER_COST)
			while held("rope")<int(cost.rope) and not failed:
				act("handcraft_rope",here())
		var cell:=site(kind)
		if cell==NONE:return
		build_piece(kind,cell,kind)
		if kind==World.INDUSTRY.SHELL_TABLE:put_bottles(cell)
	# Lifebuoy: a coast wall one cell north of the hook cell.
	var block:=find_block(3,3,"lifebuoy wall")
	if failed:return
	var hook:=block+Vector2i(1,2)
	var wall_cell:=hook+Vector2i.UP
	want("wood",int(World.BUILD.wall.wood))
	want("fiber",int(World.BUILD[Fixtures.LIFEBUOY].fiber))
	act("build",wall_cell,"wall@coast")
	build_piece(Fixtures.LIFEBUOY,hook,"lifebuoy")

func put_bottles(table:Vector2i) -> void:
	# Tabletop put/take: the shell table accepts one bottle; the player displays the first pattern.
	var kind:String=World.INDUSTRY.SHELL_BOTTLES[0]
	act(World.INDUSTRY.SHELL_PUT,table,kind)
	expect(world.state.objects[World.key(table)].items=={kind:1},"%s placed on the shell table"%kind)

func phase_gates() -> void:
	# The 海風明信片架 stays gated by 洛洛's second goal in this journey (not earned here).
	want("wood",int(World.BUILD[Cards.RACK].wood))
	want("fiber",int(World.BUILD[Cards.RACK].fiber))
	var cell:=site("postcard rack")
	refuse_check("build",cell,Cards.RACK,Cards.UNLOCK_MESSAGE,"postcard rack before 洛洛's goal")
	expect(not placed.has(Cards.RACK),"postcard rack not placed")

func phase_reload() -> void:
	var expected_objects:={}
	for kind in placed:
		expected_objects[kind]=world.state.objects[World.key(placed[kind])].duplicate(true)
	var expected_inventory:=bag().duplicate(true)
	var expected_coins:=int(person().coins)
	var reopened:=World.new()
	if not expect(reopened.load_world(save_path) and not reopened.recovered_from_backup,"primary save loads through SaveSchema"):return
	reopened.add_player(tok,"Coast A")
	for kind in placed:
		var k:=World.key(placed[kind])
		expect(reopened.state.objects.has(k) and str(reopened.state.objects[k].type)==kind,"%s survives save/reload at %s"%[kind,str(placed[kind])])
		expect_same(reopened.state.objects.get(k,{}),expected_objects[kind],"%s record equal after JSON canonicalisation"%kind)
	expect_same(reopened.state.players[tok].inventory,expected_inventory,"inventory preserved")
	expect(int(reopened.state.players[tok].coins)==expected_coins,"coins preserved")
	expect(reopened.state.picnic==true,"picnic flag preserved")
	var count:=0
	for kind in placed:count+=1
	print("EARNED_COAST reload verified %d placed kinds (the %d crafted/placed coast pieces plus stations)"%[count,count])
