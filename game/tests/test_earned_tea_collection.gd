extends "res://tests/test_earned_coast_collection.gd"
## T069 earned acquisition gate: the 茶屋 (tea) furniture style, end to end.
## CANDIDATE: NOT RUNTIME-VALIDATED. This script has never been executed.
##
## PROGRAM VERIFICATION WITH AN ACCELERATED IN-PROCESS CLOCK, NOT HUMAN PACING.
## Extends the (unmodified) earned coast journey for its helpers (held, advance, site,
## find_block, build_piece, craft, process, want, refuse_check, ...) and, through it, the
## flower journey for chapter_one(), tea_route(), flower_a(), act(), walk_to(), travel().
## One fresh single-player World with the default new-player backpack
## (coins 120; wood 12, stone 4, fiber 10, radish_seed 5, lettuce_seed 3, wheat_seed 3, sapling 2).
## NOTHING here writes inventory, coins, flags, objects, crops, position or world time.
## The only place the clock moves is World.step through advance()/grow()/world.step, all of it
## counted in "world_seconds_simulated" and labelled in the stats line.
##
## Style: World build folio TEA_COLLECTION (12 ids). Acquisition coverage of this file:
##   bamboo_tea_table, bamboo_double_bench, indigo_cushion, bamboo_curtain, paper_tea_lamp,
##   tea_display_cabinet, small_ceramic_tea_set (crafted, then served onto the tea table),
##   riverside_screen, water_listening_chime, bamboo_lounger, tea_snack_shelf = 11 ids earned.
##   imperfect_tea_pavilion (12th) is only asserted as correctly refused here (chacha story 3 is
##   not done in this journey); its full earned route is the separate T12 native test.
##
## Material chains (every unit from a reachable, ungated-by-fixture source):
##   wood/stone/fiber       axe / pick / axe on natural resources (home)
##   planks, charcoal       bench-made sawmill + kiln kits, manual batches
##   bamboo                 four clumps at the 貓空 霧竹溪谷 (axe; 4 each; 120 s regrowth), reached by
##                          chapter-one -> tea letter -> ferry/rail/transfer -> grove trail
##   clay                   Yingge supply station: 2 stone -> 1 clay, 10 s cooldown (after tea_potter)
##   mist_tea               grown in the grove tea bed inside tea_route (visit_bamboo_grove)
##   crystal sand -> glass  Wangan star coast after plank boardwalk repair; bench glass recipe
##   copper ore -> ingot    reinforced pick, stone workbench (board flag), small smelter, charcoal
##   cotton -> cotton_cloth bought seeds, farmed with sell-and-replant, woven on a loom
##   hardwood (1)           two own saplings, axe, only for the loom's woodwork_parts
##   blue_dye               bluebell bought/planted at home AFTER the Tianwei garden is completed
##                          (the home 染色桌 is gated by the finished public garden)

const Bamboo=World.REGIONS.Bamboo
const Ind=World.INDUSTRY
const Goals=World.RESIDENT_GOALS
const TEA_FOLIO_IDS:=[Ind.BAMBOO_TEA_TABLE,Goals.BAMBOO_BENCH,Ind.INDIGO_CUSHION,Fixtures.BAMBOO_CURTAIN,Ind.PAPER_TEA_LAMP,Ind.TEA_DISPLAY_CABINET,Ind.TEA_SET,Ind.RIVERSIDE_SCREEN,Fixtures.WATER_LISTENING_CHIME,Ind.BAMBOO_LOUNGER,Ind.TEA_SNACK_SHELF,Ind.IMPERFECT_TEA_PAVILION]
const BUILT_KINDS:=[Ind.BAMBOO_TEA_TABLE,Goals.BAMBOO_BENCH,Ind.INDIGO_CUSHION,Ind.PAPER_TEA_LAMP,Ind.TEA_DISPLAY_CABINET,Ind.RIVERSIDE_SCREEN,Ind.BAMBOO_LOUNGER,Ind.TEA_SNACK_SHELF,Fixtures.BAMBOO_CURTAIN,Fixtures.WATER_LISTENING_CHIME]
const DYE_GATE_MESSAGE:="完成田尾公共花園後，即可建造染色桌。"

var bamboo_cuts:=0
var clay_swaps:=0
var dye_table:=NONE
var bluebell_rounds:=0

func finish() -> void:
	print("EARNED_TEA stats label=\"%s\" actions=%d walk_tiles=%d world_seconds_simulated=%.1f total_world_seconds=%.1f trees_cut=%d rocks_hit=%d grass_hit=%d cotton_rounds=%d seeds_bought=%d cotton_sold=%d bamboo_cuts=%d clay_swaps=%d bluebell_rounds=%d placed=%s runtime_ms=%d"%[LABEL,actions,walking,sim_seconds,float(world.state.get("time",0.0)),trees_cut,rocks_hit,grass_hit,cotton_rounds,seeds_bought,cotton_sold,bamboo_cuts,clay_swaps,bluebell_rounds,JSON.stringify(placed),Time.get_ticks_msec()-started_ms])
	print("EARNED_TEA_TESTS checks=%d failures=%d"%[checks,failures])
	quit(1 if failures>0 or checks==0 else 0)

func expect(condition:bool,message:String) -> bool:
	checks+=1
	if not condition:
		failures+=1
		failed=true
		push_error("EARNED_TEA FAIL: "+message)
		print("EARNED_TEA FAIL: "+message)
	return condition

# ---------------------------------------------------------------- helpers

## Exact-message refusal that must leave the whole state untouched.
func refuse_msg(action:String,target:Vector2i,extra:String,message:String,label:String) -> void:
	if failed:return
	walk_to(target)
	if failed:return
	actions+=1
	var before:=world.state.duplicate(true)
	var result:=world.act(tok,"tea-refuse-%d"%actions,action,target,extra)
	expect(not result.ok and str(result.get("message",""))==message,"%s refused with the gate message (ok=%s '%s')"%[label,str(result.ok),str(result.get("message",""))])
	expect(world.state==before,"%s refusal changed nothing"%label)

func sum_cost(kinds:Array,item:String) -> int:
	var total:=0
	for kind in kinds:total+=int(World.BUILD[kind].get(item,0))
	return total

func bamboo_total_needed() -> int:
	return sum_cost(BUILT_KINDS,"bamboo")

func cotton_total_needed() -> int:
	return sum_cost(BUILT_KINDS,"cotton_cloth")

func glass_total_needed() -> int:
	return sum_cost(BUILT_KINDS,"glass")+int(World.BUILD.window.glass)

func clay_total_needed() -> int:
	return int(World.BUILD[Ind.DYE_TABLE].clay)+int(Ind.TEA_SET_COST.clay)+sum_cost(BUILT_KINDS,"clay")

func wait_for_season(kind:String,cell:Vector2i) -> void:
	var guard:=0
	while not World.crop_grows_in_season(kind,"home",cell,float(world.state.time)) and guard<400 and not failed:
		guard+=1
		advance(WEATHER.DAY_SECONDS)
	expect(World.crop_grows_in_season(kind,"home",cell,float(world.state.time)),"%s is in season at home (after %d waited days)"%[kind,guard])

# ---------------------------------------------------------------- journey

func run() -> void:
	started_ms=Time.get_ticks_msec()
	tok=TOKEN_A
	world.add_player(TOKEN_A,"Tea A")
	start_fixture={"inventory":bag().duplicate(true),"coins":int(person().coins),"time":float(world.state.time),"objects":world.state.objects.size(),"crops":world.state.crops.size(),"players":world.state.players.size(),"picnic":world.state.picnic}
	print("EARNED_TEA start fixture (fresh world, no grants) = %s"%JSON.stringify(start_fixture))
	expect(world.state.objects.is_empty() and not world.state.picnic and world.state.players.size()==1,"fresh world: no objects, no picnic, one player")
	expect_same(bag(),{"wood":12,"stone":4,"fiber":10,"radish_seed":5,"lettuce_seed":3,"wheat_seed":3,"sapling":2},"default new-player backpack")
	expect(int(person().coins)==120,"default coins 120")
	for id in TEA_FOLIO_IDS:expect(World.BUILD.has(id) or World.CRAFT.has(id),"tea style id %s has a build or craft recipe"%id)
	chapter_one()
	if failed:return
	expect(world.state.picnic==true,"picnic earned through chapter one")
	var steps:=["gates_early","tea_story","flower_story","workshop","hardwood_plant","boardwalk","coast_gather","glass","copper","clay","cotton","dye","bamboo","hardwood_cut","loom","pieces","gates_late","reload"]
	for step in steps:
		if failed:break
		print("EARNED_TEA phase %s (actions %d, world s %.0f)"%[step,actions,float(world.state.time)])
		call("phase_"+step)

## Refusals that must hold before the story and garden are earned.
func phase_gates_early() -> void:
	expect(not Goals.done(person(),"chacha").has(3),"chacha story 3 is not done")
	refuse_msg("build",site("pavilion before the tea party"),Ind.IMPERFECT_TEA_PAVILION,World.PAVILION.LOCK_MESSAGE,"tea pavilion before chacha's tea party")
	refuse_msg("build",site("dye table before the garden"),Ind.DYE_TABLE,DYE_GATE_MESSAGE,"dye table before the public garden")
	expect(not placed.has(Ind.IMPERFECT_TEA_PAVILION) and not placed.has(Ind.DYE_TABLE),"neither gated piece placed")

## Reused unmodified journeys: letter, Yingge pottery, two tea batches, comparison, bamboo grove
## tea bed (this is where the mist_tea for the tea set is earned).
func phase_tea_story() -> void:
	tea_route()
	if failed:return
	expect(Tea.own_record(world.state,tok).comparison_complete,"tea comparison completed")
	expect(int(bag().get("mist_tea",0))>=int(Ind.TEA_SET_COST.mist_tea),"grove tea bed left mist_tea for the tea set (%d)"%int(bag().get("mist_tea",0)))
	expect(world.player_region(tok)=="home","back home after the tea story")

## Reused unmodified Tianwei chapter (completes the public garden, which unlocks the home dye table).
func phase_flower_story() -> void:
	flower_a()
	if failed:return
	ledger_on[TOKEN_A]=false   # test bookkeeping only: the flower ledger ends with the chapter
	expect(world.state.flower_nursery.garden.complete==true,"public garden complete")
	expect(world.player_region(tok)=="home","back home after the flower story")

func phase_workshop() -> void:
	bench=site("bench")
	build_piece("bench",bench,"workbench")
	sawmill=site("sawmill")
	kiln=site("kiln")
	if failed:return
	craft("sawmill_kit")
	craft("kiln_kit")
	build_piece("sawmill",sawmill,"sawmill")
	build_piece("charcoal_kiln",kiln,"charcoal kiln")
	# 10 planks (8 boardwalk + 2 woodwork_parts); charcoal 4 = 3 glass batches + 1 copper batch (2 per kiln batch).
	process(sawmill,"plank",5)
	process(kiln,"charcoal",2)

func phase_coast_gather() -> void:
	var sand_needed:=0
	for batch in 3:sand_needed+=int(World.CRAFT.glass.ingredients.crystal_sand)
	var guard:=0
	while held("crystal_sand")<sand_needed and guard<400 and not failed:
		guard+=1
		if float(world.state.time)>=float(world.state.wangan_star_sand_ready):act(Coast.STAR_SAND_POINT,Coast.STAR_SAND)
		else:advance(30.0)
	expect(held("crystal_sand")>=sand_needed,"gathered %d sand (%d)"%[sand_needed,held("crystal_sand")])

func phase_glass() -> void:
	for batch in 3:craft("glass")
	expect(held("glass")==6 and held("glass")>=glass_total_needed(),"three glass batches give six glass (>= %d needed)"%glass_total_needed())

func phase_copper() -> void:
	craft("reinforced_pick")
	var batch_ore:=int(Ind.PROCESS.copper_ingot.ingredients.copper_ore)
	var mined:=0
	var guard:=0
	while (smelter==NONE or held("copper_ore")<batch_ore) and guard<30 and not failed:
		guard+=1
		var before:=held("copper_ore")
		act("pick",World.COPPER_CELL)
		mined+=1
		expect(held("copper_ore")>before,"copper mining %d adds ore"%mined)
		if smelter==NONE and held("copper_ore")>=int(World.BUILD.small_smelter.copper_ore):
			expect(world.state.get("board",false)==true,"board flag earned by chapter-one donations (gates the stone workbench)")
			build_piece(Ind.STONE_WORKBENCH,site("stone workbench"),"stone workbench")
			smelter=site("smelter")
			build_piece("small_smelter",smelter,"small smelter")
		advance(12.0)
	process(smelter,"copper_ingot",1)
	expect(held("copper_ingot")>=sum_cost(BUILT_KINDS,"copper_ingot"),"copper ingots %d cover the lamp and chime"%held("copper_ingot"))

## Yingge supply station: 2 stone -> 1 clay with a 10 s cooldown. 15 clay: dye table, tea set, snack shelf.
func phase_clay() -> void:
	var need:=clay_total_needed()-held("clay")
	print("EARNED_TEA clay: need %d more (total %d)"%[need,clay_total_needed()])
	want("stone",2*need)
	if failed:return
	travel(FERRY,Tea.YINGGE)
	for i in need:
		if failed:return
		var before:=held("clay")
		var stone_before:=held("stone")
		act("tea_clay",Tea.CLAY)
		clay_swaps+=1
		expect(held("clay")==before+1 and stone_before-held("stone")==2,"swap %d: 2 stone -> 1 clay"%clay_swaps)
		advance(Tea.COOLDOWN)
	expect(held("clay")>=clay_total_needed(),"holding %d clay of %d"%[held("clay"),clay_total_needed()])
	travel(World.TRANSIT.points(Tea.YINGGE).transfer.cell,Tea.MAOKONG)
	travel(World.TRANSIT.points(Tea.MAOKONG).transfer.cell,"home")

func phase_cotton() -> void:
	var cloth:=cotton_total_needed()
	var cotton_needed:=cloth*int(Ind.PROCESS.cotton_cloth.ingredients.cotton)
	print("EARNED_TEA cloth %d -> cotton %d, coins now %d"%[cloth,cotton_needed,int(person().coins)])
	var block:=find_block(5,PLOT_COUNT/5,"cotton plots")
	if failed:return
	for i in PLOT_COUNT:plot_cells.append(block+Vector2i(i%5,i/5))
	for c in plot_cells:act("hoe",c)
	var guard:=0
	while held("cotton")<cotton_needed and guard<14 and not failed:
		guard+=1
		cotton_rounds+=1
		wait_for_season("cotton",plot_cells[0])
		var affordable:=mini(PLOT_COUNT,int(person().coins)/int(World.CROPS.cotton.seed_price))
		# Plant only what the loom still needs so the leftover coins can fund the later bluebell seeds.
		affordable=mini(affordable,ceili(float(cotton_needed-held("cotton"))/float(World.CROPS.cotton.yield)))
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
		print("EARNED_TEA cotton round %d planted %d cotton %d coins %d"%[cotton_rounds,planted.size(),held("cotton"),int(person().coins)])
		if held("cotton")>=cotton_needed:break
		var full_cost:=PLOT_COUNT*int(World.CROPS.cotton.seed_price)
		if int(person().coins)<full_cost and held("cotton")>0:
			var before:=int(person().coins)
			cotton_sold+=held("cotton")
			act("sell",RECEIVER,"cotton")
			expect(int(person().coins)>before,"sold the harvest to fund the next planting")
	expect(held("cotton")>=cotton_needed,"cotton %d >= %d"%[held("cotton"),cotton_needed])

## Home dye table (needs the finished garden) and one blue_dye batch from home-grown bluebell.
func phase_dye() -> void:
	expect(world.state.flower_nursery.garden.complete==true,"garden complete before the home dye table")
	dye_table=site("dye table")
	build_piece(Ind.DYE_TABLE,dye_table,"dye table")
	var need:=int(Ind.PROCESS.blue_dye.ingredients.bluebell)
	var guard:=0
	while held("bluebell")<need and guard<12 and not failed:
		guard+=1
		bluebell_rounds+=1
		var plot:=plot_cells[0]
		wait_for_season("bluebell",plot)
		print("EARNED_TEA dye bluebell round %d coins %d bluebell_seed %d"%[bluebell_rounds,int(person().coins),held("bluebell_seed")])
		if held("bluebell_seed")<1:act("buy",RECEIVER,"bluebell")
		act("seed",plot,"bluebell")
		act("water",plot)
		grow([plot])
		act("harvest",plot)
	expect(held("bluebell")>=need,"bluebell %d >= %d"%[held("bluebell"),need])
	process(dye_table,"blue_dye",1)
	expect(held("blue_dye")>=int(World.BUILD[Ind.INDIGO_CUSHION].blue_dye),"blue dye %d for the cushion"%held("blue_dye"))

## Four bamboo clumps, 4 bamboo each, 120 s regrowth. Cut every ready clump, then wait out the regrowth.
func phase_bamboo() -> void:
	var grove:=Bamboo.REGION
	var station:Vector2i=World.TRANSIT.points(Tea.MAOKONG).transfer.cell
	var need:=bamboo_total_needed()
	print("EARNED_TEA bamboo need %d"%need)
	travel(FERRY,Tea.MAOKONG)
	travel(station,grove)
	var guard:=0
	while held("bamboo")<need and guard<60 and not failed:
		guard+=1
		for clump:Vector2i in Bamboo.CLUMPS:
			if held("bamboo")>=need or failed:break
			if Bamboo.ready(world.state,clump):
				act("axe",clump)
				bamboo_cuts+=1
		if held("bamboo")<need:advance(Bamboo.REGROW_SECONDS)
	expect(held("bamboo")>=need,"bamboo %d >= %d after %d cuts"%[held("bamboo"),need,bamboo_cuts])
	travel(World.REGIONS.exit_cell(grove),Tea.MAOKONG)
	travel(station,"home")

func phase_hardwood_cut() -> void:
	var guard:=0
	while guard<30 and not failed:
		var mature:=true
		for c in sapling_cells:
			if not (world.state.forest.has(World.key(c)) and world.state.forest[World.key(c)].mature):mature=false
		if mature:break
		guard+=1
		advance(60.0)
	var need:=int(World.CRAFT.woodwork_parts.ingredients.hardwood)
	for c in sapling_cells:
		if held("hardwood")>=need:break
		for i in 3:act("axe",c)
	expect(held("hardwood")>=need,"hardwood %d >= %d for woodwork parts"%[held("hardwood"),need])

# phase_hardwood_plant, phase_boardwalk and phase_loom are inherited unchanged (loom reads the
# overridden cotton_total_needed()).

func phase_pieces() -> void:
	expect(held("mist_tea")>=int(Ind.TEA_SET_COST.mist_tea) and held("clay")>=clay_total_needed()-int(World.BUILD[Ind.DYE_TABLE].clay),"clay and mist_tea left for the tea set and snack shelf")
	craft(Ind.TEA_SET)
	expect(held(Ind.TEA_SET)==1,"tea set crafted at the workbench")
	var order:Array=[Ind.BAMBOO_TEA_TABLE,Goals.BAMBOO_BENCH,Ind.INDIGO_CUSHION,"curtain",Ind.PAPER_TEA_LAMP,Ind.TEA_DISPLAY_CABINET,Ind.RIVERSIDE_SCREEN,"chime",Ind.BAMBOO_LOUNGER,Ind.TEA_SNACK_SHELF]
	for kind in order:
		if failed:return
		match kind:
			"curtain":build_curtain()
			"chime":build_chime()
			_:
				var cell:=site(kind)
				if cell==NONE:return
				build_piece(kind,cell,kind)
				if kind==Ind.BAMBOO_TEA_TABLE:serve_tea_set(cell)
	for kind in BUILT_KINDS:expect(placed.has(kind),"%s placed"%kind)

func serve_tea_set(table:Vector2i) -> void:
	act(Ind.MUSHROOM_SERVE,table,Ind.TEA_SET)
	expect(world.state.objects[World.key(table)].get(Ind.TEA_SET_FIELD,false)==true and held(Ind.TEA_SET)==0,"tea set served onto the tea table (leaves the bag)")

## The curtain hangs on an owner window (wood 4 + glass 1); it is its own object on the cell south of it.
func build_curtain() -> void:
	var window_cell:=site("curtain window")
	if window_cell==NONE:return
	build_piece("window",window_cell,"window for the curtain")
	build_piece(Fixtures.BAMBOO_CURTAIN,window_cell+Vector2i.DOWN,"bamboo curtain")

## The water chime hangs on an owner wall one cell north of its hook cell.
func build_chime() -> void:
	var block:=find_block(3,3,"chime wall")
	if failed:return
	var hook:=block+Vector2i(1,2)
	want("wood",int(World.BUILD.wall.wood))
	act("build",hook+Vector2i.UP,"wall")
	build_piece(Fixtures.WATER_LISTENING_CHIME,hook,"water listening chime")

## The pavilion stays gated: the tea party story (chacha stage 3) is not part of this journey.
func phase_gates_late() -> void:
	expect(not Goals.done(person(),"chacha").has(3),"chacha story 3 still not done")
	refuse_msg("build",site("pavilion after the collection"),Ind.IMPERFECT_TEA_PAVILION,World.PAVILION.LOCK_MESSAGE,"tea pavilion without the tea party")
	var acquired:=0
	for id in TEA_FOLIO_IDS:
		if placed.has(id) or id==Ind.TEA_SET:acquired+=1
	expect(acquired==11,"11 of 12 tea style ids acquired by earned actions (%d); the 12th is asserted refused"%acquired)

func phase_reload() -> void:
	var expected_objects:={}
	for kind in placed:
		expected_objects[kind]=world.state.objects[World.key(placed[kind])].duplicate(true)
	var expected_inventory:=bag().duplicate(true)
	var expected_coins:=int(person().coins)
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
	expect_same(reopened.state.players[tok].inventory,expected_inventory,"inventory preserved")
	expect(int(reopened.state.players[tok].coins)==expected_coins,"coins preserved")
	expect(reopened.state.picnic==true,"picnic flag preserved")
	expect_same(reopened.state.flower_nursery.garden,expected_garden,"garden record preserved")
	expect(Tea.own_record(reopened.state,tok).comparison_complete==true,"tea comparison preserved")
	expect(not Goals.done(reopened.state.players[tok],"chacha").has(3),"pavilion gate still closed after reload")
	print("EARNED_TEA reload verified %d placed kinds"%placed.size())
