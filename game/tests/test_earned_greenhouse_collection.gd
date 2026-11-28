extends "res://tests/test_earned_coast_collection.gd"
## T069 earned acquisition gate: the 溫室 (greenhouse) furniture style, 14 ids of
## build_folio.gd:45 GREENHOUSE_COLLECTION. NEVER EXECUTED (static authoring only).
## REVISION 2 (layer-correct): roof kinds live in state.roofs (world.gd:7237 BLUEPRINT_DESIGN.ROOF_KINDS), never in `placed`
## (the inherited coast phase_reload reads every `placed` kind from state.objects); the hanging pot lives in state.objects
## and additionally needs an own roof at the same cell (world.gd:7184, roof_fixtures.gd supported()).
##
## PROGRAM VERIFICATION WITH AN ACCELERATED IN-PROCESS CLOCK (World.step, counted in
## sim_seconds), NOT HUMAN PACING. Fresh World, default kit, everything through World.act
## (walk_to / route inherited from test_flower_journey). No writes to inventory, coins,
## flags, goals, objects, position or time anywhere in this file.
## Reused UNMODIFIED helpers: chapter_one(), tea_route(), flower_a() (test_flower_journey),
## phase_workshop/hardwood_plant/boardwalk/cotton/loom (test_earned_coast_collection).
## Override: cotton_total_needed() = 2 cloth (observation desk only).
##
## --stage=N (user arg) or a stage wrapper caps the run after stage N (1..5); each stage
## replays everything before it in-process (APPDATA is fresh per suite, so no cross-suite
## save is relied on) and prints GREENHOUSE_CKPT sha256 of the canonical state for provenance.
##   1 ch1 + workshop + sapling plant + tea route (clay x2) + clay trip + flower chapter 3
##   2 chime herb farm + boardwalk + star sand + glass
##   3 copper (ore, smelter, ingots, joints) + cotton + hardwood + loom
##   4 locked refusals + Xinghe talks/gifts, stage 2 (layout) and stage 3 hand-ins
##   5 builds of all 14 ids (+ roof/enclosure rules) + reload (+ hanging-pot/roof dependency)

const Goals=World.RESIDENT_GOALS
const Bond=preload("res://scripts/resident_bond.gd")
const Nursery=World.NURSERY_BOX
const ROOF:=World.GREENHOUSE_GLASS.XINGHE_ROOF
const LEGACY_ROOF:="greenhouse_roof"
const Pot=World.ROOF_FIXTURES
const COLLECTION:=[World.GREENHOUSE_GLASS.XINGHE_ROOF,World.ROOF_FIXTURES.HANGING_POT,World.NURSERY_BOX.KIND,World.INDUSTRY.POT_RACK,World.INDUSTRY.VINE_ARCH,World.INDUSTRY.GLASS_FLOWER_TABLE,World.RESIDENT_GOALS.GARDEN_CHAIR,World.INDUSTRY.SEED_CABINET,World.INDUSTRY.AQUARIUM,World.STAR_GARDEN_LAMP,"garden_basin",World.INDUSTRY.OBSERVATION_DESK,"greenhouse_rack","greenhouse_roof"]
const ROOF_KINDS:=[World.GREENHOUSE_GLASS.XINGHE_ROOF,"greenhouse_roof"]   # layer = state.roofs (blueprint_design.gd:47)
const POT_TAKEN:="這格已有物件，請選其他掛點。"   # world.gd:7183
const ROOF_TILES:=4
const PIECES:={}   # filled by need_table()
const XINGHE:="xinghe"
const STORY_ITEMS:={"glass":2,"copper_joint":2}
const GIFT:="chime_herb"
const FERRY_CELL:=Vector2i(47,30)  # == test_flower_journey FERRY

var room:=NONE
var room_cells:Array[Vector2i]=[]
var ckpts:={}
var chime_plots:Array[Vector2i]=[]
var roof_placed:={}      # roof kind -> Array[Vector2i] (state.roofs layer); NEVER mixed into `placed` (objects layer)
var ring_cells_built:Array[Vector2i]=[]   # wall/door ring (state.objects)

func stage_cap() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):return clampi(int(arg.trim_prefix("--stage=")),1,5)
	return 5

func finish() -> void:
	var roof_text:={}
	for kind in roof_placed:
		var cells:Array=[]
		for c in roof_placed[kind]:cells.append([c.x,c.y])
		roof_text[kind]=cells
	print("EARNED_GREENHOUSE stats label=\"%s\" actions=%d walk_tiles=%d world_seconds_simulated=%.1f total_world_seconds=%.1f placed=%s roofs=%s ckpts=%s runtime_ms=%d"%[LABEL,actions,walking,sim_seconds,float(world.state.get("time",0.0)),JSON.stringify(placed),JSON.stringify(roof_text),JSON.stringify(ckpts),Time.get_ticks_msec()-started_ms])
	print("EARNED_GREENHOUSE_TESTS checks=%d failures=%d"%[checks,failures])
	quit(1 if failures>0 or checks==0 else 0)

func checkpoint(label:String) -> void:
	if failed:return
	var canon:=JSON.stringify(world.state,"",true)
	ckpts[label]=canon.sha256_text()
	print("GREENHOUSE_CKPT %s sha256=%s actions=%d world_s=%.0f"%[label,ckpts[label],actions,float(world.state.time)])

# ------------------------------------------------------------ requirements (read from World.BUILD at runtime)

func cloth_needed() -> int:
	return int(World.BUILD[World.INDUSTRY.OBSERVATION_DESK].cotton_cloth)

func cotton_total_needed() -> int:
	return cloth_needed()   # coast phase_cotton/phase_loom read this

func plan() -> Array:   # [kind, count]
	return [[ROOF,ROOF_TILES],[LEGACY_ROOF,1],[Pot.HANGING_POT,1],[Nursery.KIND,1],[World.INDUSTRY.POT_RACK,1],[World.INDUSTRY.VINE_ARCH,1],[World.INDUSTRY.GLASS_FLOWER_TABLE,1],[Goals.GARDEN_CHAIR,1],[World.INDUSTRY.SEED_CABINET,1],[World.INDUSTRY.AQUARIUM,1],[World.STAR_GARDEN_LAMP,1],["garden_basin",1],[World.INDUSTRY.OBSERVATION_DESK,1],["greenhouse_rack",1]]

func need(item:String) -> int:
	var total:=int(STORY_ITEMS.get(item,0))   # Xinghe stage-3 hand-in (glass 2 + copper_joint 2)
	for entry in plan():total+=int(entry[1])*int(World.BUILD[entry[0]].get(item,0))
	return total

func need_ingots() -> int:
	return need("copper_ingot")

func need_joints() -> int:
	return need("copper_joint")

func need_glass() -> int:
	return need("glass")

func glass_batches() -> int:
	return ceili(float(need_glass())/float(World.CRAFT.glass.yield))

func sand_needed() -> int:
	return glass_batches()*int(World.CRAFT.glass.ingredients.crystal_sand)+need("crystal_sand")

func ingot_batches() -> int:
	return ceili(float(need_ingots())/float(World.INDUSTRY.PROCESS.copper_ingot.yield))

func ore_needed() -> int:
	return int(World.BUILD.small_smelter.copper_ore)+ingot_batches()*int(World.INDUSTRY.PROCESS.copper_ingot.ingredients.copper_ore)+need_joints()*int(World.CRAFT.copper_joint.ingredients.copper_ore)

func charcoal_needed() -> int:
	return glass_batches()*int(World.CRAFT.glass.ingredients.charcoal)+ingot_batches()*int(World.INDUSTRY.PROCESS.copper_ingot.ingredients.charcoal)

func chime_needed() -> int:
	return need("chime_herb")+4+2   # vine arch + 4 daily gifts + stage-2 layout (2)

# ------------------------------------------------------------ run

func run() -> void:
	started_ms=Time.get_ticks_msec()
	tok=TOKEN_A
	world.add_player(TOKEN_A,"Greenhouse A")
	start_fixture={"inventory":bag().duplicate(true),"coins":int(person().coins),"time":float(world.state.time),"objects":world.state.objects.size(),"players":world.state.players.size()}
	print("EARNED_GREENHOUSE start fixture (fresh world, no grants) = %s"%JSON.stringify(start_fixture))
	expect(world.state.objects.is_empty() and not world.state.picnic and world.state.players.size()==1,"fresh world: no objects, no picnic, one player")
	expect(world.state.roofs.is_empty() and world.state.ground.is_empty(),"fresh world: no roofs, no ground tiles")
	print("EARNED_GREENHOUSE needs glass=%d sand=%d ingots=%d joints=%d ore=%d charcoal=%d chime=%d clay=%d cloth=%d plank=%d"%[need_glass(),sand_needed(),need_ingots(),need_joints(),ore_needed(),charcoal_needed(),chime_needed(),need("clay"),cloth_needed(),need("plank")])
	var stages:=[
		["ch1_workshop_tea_flowers",["chapter_one","workshop","hardwood_plant","tea","clay","flowers"]],
		["chime_boardwalk_glass",["chime","boardwalk","sand","glass"]],
		["metal_cotton_loom",["metal","cotton","hardwood_cut","loom"]],
		["locked_and_xinghe",["locked","xinghe"]],
		["build_and_reload",["build","reload"]],
	]
	var cap:=stage_cap()
	for index in range(cap):
		for step in stages[index][1]:
			if failed:break
			print("EARNED_GREENHOUSE phase %s (stage %d, actions %d, world s %.0f)"%[step,index+1,actions,float(world.state.time)])
			if step=="chapter_one":
				chapter_one()
				expect(world.state.picnic==true,"picnic earned through chapter one")
			else:call("phase_"+step)
		checkpoint("stage%d_%s"%[index+1,stages[index][0]])
		if failed:break

# ------------------------------------------------------------ stage 1

func hop(cell:Vector2i,destination:String) -> void:
	act("transit",cell,destination)
	expect(world.player_region(tok)==destination,"arrived in "+destination)

func phase_tea() -> void:
	tea_route()   # inherited: tea_intro, ferry->toucheng->ruifang->maokong->yingge, tea_potter (2 clay) ... home
	# tea_route's tea_fire spends both trial clay on the first jar (tea_ceramics.gd:178), so the grant is proven by the potter record plus a kiln-made jar, not a held balance.
	expect(bool(Tea.own_record(world.state,tok).potter),"陶師 gave the two trial clay (tea_ceramics.gd:151)")

## Clay for garden_basin 8 + hanging pot 4 (world.gd:423,441): 供土處 swaps 2 stone for 1 clay every COOLDOWN.
func phase_clay() -> void:
	var Tea=preload("res://scripts/tea_ceramics.gd")
	var target:=need("clay")
	if held("clay")>=target:return
	want("stone",2*(target-held("clay"))+held("stone"))   # rocks live at home; gather every swap's stone before leaving (as test_earned_tea_collection.gd:196 does)
	if failed:return
	hop(FERRY_CELL,"toucheng")
	hop(World.TRANSIT.points("toucheng").rail.cell,"ruifang")
	hop(World.TRANSIT.points("ruifang").rail.cell,Tea.MAOKONG)
	hop(World.TRANSIT.points(Tea.MAOKONG).transfer.cell,Tea.YINGGE)
	var guard:=0
	while held("clay")<target and guard<40 and not failed:
		guard+=1
		expect(held("stone")>=2,"stone in bag for the swap (%d)"%held("stone"))
		var before:=held("clay")
		act("tea_clay",Tea.CLAY)
		expect(held("clay")==before+1,"clay swap yields exactly 1 (%d)"%held("clay"))
		advance(Tea.COOLDOWN)
	expect(held("clay")>=target,"clay %d >= %d"%[held("clay"),target])
	hop(World.TRANSIT.points(Tea.YINGGE).transfer.cell,Tea.MAOKONG)
	hop(World.TRANSIT.points(Tea.MAOKONG).transfer.cell,"home")

## Full 田尾 chapter 3 (inherited flower_a): unlocks 小栗's flower seeds at home (world.gd:6438).
func phase_flowers() -> void:
	flower_a()
	ledger_on[tok]=false   # parent ledger only tracks its own ids; we craft and spend freely afterwards (test-local bookkeeping)
	expect(world.player_region(tok)=="home","back home after the flower chapter")
	expect(F.phase(world.state,tok)=="complete","flower chapter complete (home seeds now sold)")

# ------------------------------------------------------------ stage 2

func phase_chime() -> void:
	var plots_total:=14
	var block:=find_block(7,2,"chime plots")
	if failed:return
	for i in plots_total:chime_plots.append(block+Vector2i(i%7,i/7))
	for c in chime_plots:act("hoe",c)
	var rounds:=0
	while held(GIFT)<chime_needed() and rounds<6 and not failed:
		rounds+=1
		if int(person().coins)<int(World.CROPS[GIFT].seed_price) and held(GIFT)>0:   # earned funding as in test_earned_coast_collection.gd:350: sell the harvest (48) to buy more seeds (24)
			var coins_before:=int(person().coins)
			act("sell",RECEIVER,GIFT)
			expect(int(person().coins)>coins_before,"sold chime_herb harvest to fund the next planting")
		var affordable:=mini(chime_plots.size(),int(person().coins)/int(World.CROPS[GIFT].seed_price))
		if not expect(affordable>0,"coins %d buy at least one %s seed (round %d)"%[int(person().coins),GIFT,rounds]):return
		var planted:Array[Vector2i]=[]
		for i in affordable:
			act("buy",RECEIVER,GIFT)
			act("seed",chime_plots[i],GIFT)
			act("water",chime_plots[i])
			planted.append(chime_plots[i])
		grow(planted)
		for c in planted:act("harvest",c)
		print("EARNED_GREENHOUSE chime round %d planted %d held %d coins %d"%[rounds,planted.size(),held(GIFT),int(person().coins)])
	expect(held(GIFT)>=chime_needed(),"chime_herb %d >= %d"%[held(GIFT),chime_needed()])

func phase_sand() -> void:
	# After the boardwalk (inherited phase_boardwalk repairs it with sawmill planks). Sand respawns every STAR_SAND_RESPAWN s.
	var target:=sand_needed()
	var guard:=0
	while held("crystal_sand")<target and guard<400 and not failed:
		guard+=1
		if float(world.state.time)>=float(world.state.wangan_star_sand_ready):act(Coast.STAR_SAND_POINT,Coast.STAR_SAND)
		else:advance(30.0)
	expect(held("crystal_sand")>=target,"crystal sand %d >= %d"%[held("crystal_sand"),target])

func phase_glass() -> void:
	# charcoal for glass+ingots from the kiln (coast phase_workshop made 6); top up with more kiln batches.
	var per:=int(World.INDUSTRY.PROCESS.charcoal.yield)
	var short:=charcoal_needed()-held("charcoal")
	if short>0:process(kiln,"charcoal",ceili(float(short)/float(per)))
	var planks_short:=need("plank")+int(Coast.STAR_COST.plank)*0+int(World.CRAFT.woodwork_parts.ingredients.get("plank",0))-held("plank")
	if planks_short>0:process(sawmill,"plank",ceili(float(planks_short)/float(World.INDUSTRY.PROCESS.plank.yield)))
	var before_flag:=bool(person().get("greenhouse_glass_crafted",false))
	expect(not before_flag,"no crafted glass yet (flag false) before the first bench craft")
	for batch in glass_batches():craft("glass")
	expect(bool(person().get("greenhouse_glass_crafted",false)),"first bench craft sets greenhouse_glass_crafted (the stage-3 'glass_crafted' need)")
	expect(held("glass")>=need_glass(),"glass %d >= %d"%[held("glass"),need_glass()])
	expect(held("crystal_sand")>=need("crystal_sand"),"sand left for the star garden lamp (%d)"%held("crystal_sand"))

# ------------------------------------------------------------ stage 3

func phase_metal() -> void:
	craft("reinforced_pick")
	var ore_goal:=ore_needed()
	var guard:=0
	while held("copper_ore")<ore_goal and guard<200 and not failed:
		guard+=1
		var before:=held("copper_ore")
		act("pick",World.COPPER_CELL)
		expect(held("copper_ore")>before,"copper mining %d adds ore"%guard)
		if held("copper_ore")>=int(World.BUILD.small_smelter.copper_ore) and smelter==NONE:
			expect(world.state.get("board",false)==true,"board flag earned by chapter-one donations (gates the stone workbench, world.gd:7083)")
			build_piece(World.INDUSTRY.STONE_WORKBENCH,site("stone workbench"),"stone workbench")
			smelter=site("smelter")
			build_piece("small_smelter",smelter,"small smelter")
		advance(12.0)
	expect(held("copper_ore")>=ore_goal,"ore %d >= %d"%[held("copper_ore"),ore_goal])
	process(smelter,"copper_ingot",ingot_batches())
	expect(held("copper_ingot")>=need_ingots(),"ingots %d >= %d"%[held("copper_ingot"),need_ingots()])
	for i in need_joints():craft("copper_joint")
	expect(held("copper_joint")>=need_joints(),"copper joints %d >= %d"%[held("copper_joint"),need_joints()])

## Inherited find_resource() returns the nearest tree, which after planting includes our own saplings (run 6: sapling (43,36) was felled by wood gathering before phase_hardwood_cut). Skip them so they survive to be cut for hardwood.
func find_resource(kind:String) -> Vector2i:
	var origin:=Vector2i(int(person().x),int(person().y))
	for distance in range(1,30):
		for y in range(origin.y-distance,origin.y+distance+1):
			for x in range(origin.x-distance,origin.x+distance+1):
				var tile:=Vector2i(x,y)
				if maxi(absi(x-origin.x),absi(y-origin.y))!=distance:continue
				if tile in sapling_cells:continue
				if world.resource(tile)==kind and not world.protected(tile) and not route(tile).is_empty():return tile
	return Vector2i(-1,-1)

func phase_hardwood_cut() -> void:
	for c in sapling_cells:expect(world.state.forest.has(World.key(c)) and world.state.forest[World.key(c)].mature,"planted tree at %s matured"%str(c))
	var hard:=int(World.CRAFT.woodwork_parts.ingredients.hardwood)
	for c in sapling_cells:
		if held("hardwood")>=hard:break
		for i in 3:act("axe",c)
	expect(held("hardwood")>=hard,"hardwood %d >= %d for woodwork_parts (loom)"%[held("hardwood"),hard])

# ------------------------------------------------------------ stage 4

func here_site() -> Vector2i:
	return site("locked-gate probe")

func phase_locked() -> void:
	# Exact refusals BEFORE any unlock (home, no wealth needed: gates precede the material check).
	var probe:=here_site()
	if probe==NONE:return
	expect(not Goals.done(person(),XINGHE).has(3) and not Goals.flower_rack_unlocked(person()),"Xinghe stage 3 not done and rack locked before the story")
	refuse_check("build",probe,Nursery.KIND,Nursery.UNLOCK_MESSAGE,"nursery box before 〈不必把冬天趕走〉 (world.gd:7141)")
	refuse_check("build",probe,ROOF,"完成星禾的〈不必把冬天趕走〉後可建造。","xinghe roof before the story (world.gd:7165)")
	refuse_check("build",probe,"greenhouse_rack","完成星禾的「空花圃的圖紙」或「冬天也開花」後解鎖。","greenhouse rack before stage 2 / greenhouse report (world.gd:7139)")
	refuse_check("build",probe,Pot.HANGING_POT,Pot.SUPPORT_MESSAGE,"hanging pot with no roof overhead (world.gd:7184)")
	expect(not world.state.roofs.has(World.key(probe)) and not world.state.objects.has(World.key(probe)),"the refused probes left the probe cell empty in both the roof and object layers")
	for kind in [World.INDUSTRY.POT_RACK,World.INDUSTRY.VINE_ARCH,World.INDUSTRY.GLASS_FLOWER_TABLE,Goals.GARDEN_CHAIR,World.INDUSTRY.SEED_CABINET,World.INDUSTRY.AQUARIUM,World.STAR_GARDEN_LAMP,"garden_basin",World.INDUSTRY.OBSERVATION_DESK,LEGACY_ROOF]:
		expect(World.BUILD.has(kind),"%s is in World.BUILD (no recipe gate beyond materials; world.gd:399-441)"%kind)

func xinghe_cell() -> Vector2i:
	return World.bond_place(world.state,XINGHE)[1]

func xinghe_talk_gift(day:int) -> void:
	var cell:=xinghe_cell()
	act("resident_talk",cell,XINGHE)
	var before:=Bond.points(person(),XINGHE)
	act("resident_gift",cell,"%s:%s"%[XINGHE,GIFT])
	expect(Bond.points(person(),XINGHE)==before+Bond.LIKED_POINTS,"day %d: liked gift adds %d points (resident_bond.gd:342)"%[day,Bond.LIKED_POINTS])

func phase_xinghe() -> void:
	act("travel",World.REGIONS.exit_cell("home"),"lanyang")
	expect(world.player_region(tok)=="lanyang","in 蘭陽 by the normal exit (test_regions_journey pattern)")
	var cell:=xinghe_cell()
	expect(Bond.points(person(),XINGHE)==0,"Xinghe friendship starts at 0")
	var stage2_done:=false
	var day:=0
	while Bond.stage(person(),XINGHE)<3 and day<8 and not failed:
		day+=1
		if day>1:
			expect(world.step(World.WEATHER.DAY_SECONDS,true),"advance to day %d (counted below)"%day)
			sim_seconds+=World.WEATHER.DAY_SECONDS
		xinghe_talk_gift(day)
		if Bond.stage(person(),XINGHE)<3:
			refuse_check(Goals.ACTION,cell,"%s:3::"%XINGHE,"和星禾的關係到「%s」之後，才能一起做這件事。"%Bond.stage_name(3),"stage 3 refused below friendship stage 3 (resident_goals.gd:938)",false)
		if Bond.stage(person(),XINGHE)>=2 and not stage2_done:
			stage2_done=true
			do_stage2(cell)
	expect(Bond.stage(person(),XINGHE)==3 and Bond.points(person(),XINGHE)>=Bond.THRESHOLDS[2],"friendship reached stage 3 by talk + gifts")
	var ib:=bag().duplicate(true)
	act(Goals.ACTION,cell,"%s:3::"%XINGHE)
	expect(Goals.done(person(),XINGHE).has(3),"〈不必把冬天趕走〉 hand-in accepted (glass_crafted need + exact bundle)")
	for item in STORY_ITEMS:expect(int(ib.get(item,0))-held(item)==int(STORY_ITEMS[item]),"hand-in took exactly %d %s"%[int(STORY_ITEMS[item]),item])
	refuse_check(Goals.ACTION,cell,"%s:3::"%XINGHE,"〈%s〉已經一起完成了，手帳可以重看。"%Goals.GOALS[XINGHE][3].title,"second hand-in refused",false)
	act("travel",World.REGIONS.exit_cell("lanyang"),"home")
	expect(world.player_region(tok)=="home","back home")

## Stage 2 layout (rack unlock). Out-of-season flowers are covered by 星禾's training seedlings (resident_goals.gd:816);
## in-season ones must be held. Chime herb is never seasonal; its partner flower must be out of season or held.
func do_stage2(cell:Vector2i) -> void:
	var picked:=""
	for entry in [["bluebell_chime","bluebell"],["orange_chime","orange_blossom"]]:
		if not Goals.flower_in_season(entry[1],world.state) or held(entry[1])>=2:picked=entry[0];break
	if not expect(picked!="","stage-2 flower available (out of season or 2 held); else grow it first"):return
	var layout:="%s-0101"%picked
	var chime_before:=held(GIFT)
	act(Goals.ACTION,cell,"%s:2:%s:"%[XINGHE,layout])
	expect(Goals.done(person(),XINGHE).has(2) and Goals.flower_rack_unlocked(person()),"stage 2 done; greenhouse_rack unlocked (resident_goals.gd:851)")
	expect(chime_before-held(GIFT)==2,"layout took exactly 2 chime_herb")

# ------------------------------------------------------------ stage 5

func ring_cells(b:Vector2i) -> Array:
	return [b+Vector2i(2,1),b+Vector2i(3,1),b+Vector2i(2,4),b+Vector2i(3,4),b+Vector2i(1,2),b+Vector2i(1,3),b+Vector2i(4,2),b+Vector2i(4,3)]

func spend_for(kind:String) -> void:
	spend_cost(World.BUILD[kind])

func place_checked(kind:String,cell:Vector2i,label:String,retry_msg:="這格有東西，請選空地") -> void:
	build_piece(kind,cell,label)
	if failed:return
	# collision/placement assertion: the same cell now refuses a second piece (no stacking)
	refuse_check("build",cell,kind,retry_msg,label+": cell occupied, second build refused")

func phase_build() -> void:
	room=find_block(6,6,"greenhouse room")
	if failed:return
	var tiles:Array[Vector2i]=[room+Vector2i(2,2),room+Vector2i(3,2),room+Vector2i(2,3),room+Vector2i(3,3)]
	room_cells=tiles
	# 1. 星禾的溫室頂: four tiles (copper_ingot 1 + glass 2 each); not sealed until the ring is closed.
	roof_placed[ROOF]=[]
	for tile in tiles:
		var ib:=bag().duplicate(true)
		stand_clear_ring(tile)
		act("build",tile,ROOF)
		expect(str(world.state.roofs.get(World.key(tile),{}).get("type",""))==ROOF and str(world.state.roofs[World.key(tile)].owner)==tok,"roof tile %s stands, owned by me (roof layer, world.gd:7161-7169, 7237)"%str(tile))
		expect(not world.state.objects.has(World.key(tile)) and not world.state.ground.has(World.key(tile)),"roof tile %s did NOT write the object or ground layer"%str(tile))
		expect(int(ib.get("glass",0))-held("glass")==int(World.BUILD[ROOF].glass) and int(ib.get("copper_ingot",0))-held("copper_ingot")==int(World.BUILD[ROOF].copper_ingot),"roof tile debited glass+ingot per World.BUILD")
		roof_placed[ROOF].append(tile)   # roof layer only; deliberately NOT placed[ROOF]
	expect(not placed.has(ROOF) and not placed.has(LEGACY_ROOF),"roof kinds are not in `placed` (that dict is the objects-layer set the coast reload loop reads)")
	expect(not world.greenhouse_covers(World.key(tiles[0])),"roof with NO enclosure is not a covered greenhouse (greenhouse_glass.gd covered(): exposed edge)")
	refuse_check("build",tiles[0],ROOF,"這裡已經有屋頂","second roof on same tile refused (world.gd:7162)")
	# 1b. hanging pot refused where no own roof is overhead although the object cell is free (world.gd:7184), roofs elsewhere exist.
	var bare:=find_block(1,1,"hanging pot without roof")
	if bare!=NONE:
		refuse_check("build",bare,Pot.HANGING_POT,Pot.SUPPORT_MESSAGE,"hanging pot on a roofless free cell although own roofs exist elsewhere (world.gd:7184)")
		expect(not world.state.objects.has(World.key(bare)),"the roofless pot probe placed nothing")
	# 2. 溫室育苗箱 (2 cells) on the top row, under the roof.
	place_checked(Nursery.KIND,tiles[0],"nursery box")
	expect(world.state.roofs.has(World.key(tiles[0])) and world.state.roofs.has(World.key(tiles[1])),"both halves of the box sit under roof tiles")
	expect(str(world.state.objects.get(World.key(tiles[1]),{}).get("type",""))==Nursery.KIND,"nursery box second half carries the box record in the object layer (world.gd:7243)")
	# 3. 吊掛花盆: needs an own roof overhead and a free object cell (world.gd:7182-7185); object layer + roof layer at the same cell.
	var hang:=tiles[2]
	spend_for(Pot.HANGING_POT)
	place_checked(Pot.HANGING_POT,hang,"hanging pot",POT_TAKEN)
	expect(Pot.supported(world.state.roofs.get(World.key(hang)),tok),"hanging pot hangs under my roof (roof_fixtures.gd supported)")
	expect(str(world.state.objects.get(World.key(hang),{}).get("type",""))==Pot.HANGING_POT and str(world.state.roofs.get(World.key(hang),{}).get("type",""))==ROOF,"the same cell holds the pot (objects) AND the glass roof (roofs): two layers")
	expect(world.has_hanging_pot(World.key(hang)),"World.has_hanging_pot sees the pot (world.gd:3750)")
	# 4. seal the room: seven walls + one door (closed door keeps it sealed).
	for cell in ring_cells(room):
		var kind:="door" if cell==room+Vector2i(3,4) else "wall"
		want("wood",int(World.BUILD[kind].wood))
		if kind=="door":want("fiber",int(World.BUILD.door.fiber))
		act("build",cell,kind)
		expect(str(world.state.objects.get(World.key(cell),{}).get("type",""))==kind and str(world.state.objects[World.key(cell)].owner)==tok,"%s stands at %s (object layer)"%[kind,str(cell)])
		ring_cells_built.append(cell)
	expect(world.greenhouse_covers(World.key(tiles[0])) and world.greenhouse_covers(World.key(tiles[3])),"walls + door + glass roof seal the room: every tile covered")
	# (the roof-under-pot rule is exercised in pot_dependency() after the reload checks; REMOVE_MESSAGE is only reachable via area/undo paths, see notes)
	# 5. legacy 溫室玻璃棚 (glass 2 + copper_joint 1): open-air covered tile on its own.
	var legacy_site:=find_block(1,1,"legacy glass roof")
	if legacy_site!=NONE:
		act("hoe",legacy_site)   # the legacy roof only goes on the builder's own farm plot (plot_permissions.gd:167), so till it first
		act("build",legacy_site,LEGACY_ROOF)
		expect(str(world.state.roofs.get(World.key(legacy_site),{}).get("type",""))==LEGACY_ROOF and str(world.state.roofs[World.key(legacy_site)].owner)==tok,"EXTRA id greenhouse_roof placed as legacy glass roof (roof layer)")
		expect(not world.state.objects.has(World.key(legacy_site)) and not world.state.ground.has(World.key(legacy_site)),"legacy roof did NOT write the object or ground layer")
		expect(world.greenhouse_covers(World.key(legacy_site)),"legacy glass roof is covered with no enclosure (greenhouse_glass.gd covered(): LEGACY_ROOF true)")
		roof_placed[LEGACY_ROOF]=[legacy_site]
	# 6. free-standing pieces, each on its own 5x4 site via build_piece (debit + owner + type) and a second-build collision refusal.
	for kind in [World.INDUSTRY.POT_RACK,World.INDUSTRY.VINE_ARCH,World.INDUSTRY.GLASS_FLOWER_TABLE,Goals.GARDEN_CHAIR,World.INDUSTRY.SEED_CABINET,World.INDUSTRY.AQUARIUM,World.STAR_GARDEN_LAMP,"garden_basin",World.INDUSTRY.OBSERVATION_DESK,"greenhouse_rack"]:
		if failed:return
		var cell:=site(kind)
		if cell==NONE:return
		place_checked(kind,cell,kind)
	# 7. every one of the 14 collection ids is now present in ITS OWN layer
	for id in COLLECTION:
		if id in ROOF_KINDS:
			var cells:Array=roof_placed.get(id,[])
			expect(not cells.is_empty(),"%s placed (roof layer)"%id)
			for c in cells:expect(str(world.state.roofs.get(World.key(c),{}).get("type",""))==id,"%s present in state.roofs at %s"%[id,str(c)])
		else:
			expect(placed.has(id),"%s placed (object layer)"%id)
			if placed.has(id):expect(str(world.state.objects.get(World.key(placed[id]),{}).get("type",""))==id,"%s present in state.objects at %s"%[id,str(placed[id])])
	expect(placed.get(Pot.HANGING_POT,NONE)==hang,"placed[hanging pot] is the pot's object-layer cell (set by build_piece)")
	# 8. pieces with an interaction: nursery slot and pot-rack/ aquarium/ cabinet are proved by their own suites
	#    (test_greenhouse_nursery_box, test_crop_observation_desk ...); here only placement + persistence.
	#    There are NO table items (state.objects[*].items stay {}) and no ground tiles in this style.

func stand_clear_ring(cell:Vector2i) -> void:
	# walk to a tile outside the 6x6 room block so builds never happen from inside the future room
	if room==NONE:return
	var outside:=func(t:Vector2i)->bool:return t.x<room.x-1 or t.x>room.x+6 or t.y<room.y-1 or t.y>room.y+6
	var path:=route(cell,2.6,outside)
	if path.is_empty():return
	for index in range(1,path.size()):
		var direction:=Vector2(path[index]-path[index-1])
		for step in range(4):world.move_player(tok,direction,0.25/3.6)
		walking+=1

## Layers: objects (placed kinds incl. hanging pot, nursery halves, wall/door ring), roofs (xinghe roof x4 + legacy roof), ground (none).
## The inherited coast reload (called through super) now only sees objects-layer kinds because roof kinds never enter `placed`.
func phase_reload() -> void:
	expect(world.save(),"write primary save")
	var expected_roofs:Dictionary=world.state.roofs.duplicate(true)
	var expected_ground:Dictionary=world.state.ground.duplicate(true)
	var expected_ring:={}
	for cell in ring_cells_built:expected_ring[World.key(cell)]=world.state.objects.get(World.key(cell),{}).duplicate(true)
	var expected_nursery_part:Dictionary=world.state.objects.get(World.key(room_cells[1]),{}).duplicate(true)
	super.phase_reload()   # coast: every objects-layer placed kind survives, inventory/coins/picnic equal
	if failed:return
	var reopened:=World.new()
	if not expect(reopened.load_world(save_path) and not reopened.recovered_from_backup,"primary save loads for roofs"):return
	expect_same(reopened.state.roofs,expected_roofs,"whole roofs layer equal after JSON canonicalisation")
	expect_same(reopened.state.ground,expected_ground,"ground layer equal after JSON canonicalisation")
	for kind in roof_placed:
		for c in roof_placed[kind]:
			var record:Dictionary=reopened.state.roofs.get(World.key(c),{})
			expect(str(record.get("type",""))==kind and str(record.get("owner",""))==tok,"%s at %s survives reload in the roof layer"%[kind,str(c)])
			expect(not reopened.state.objects.has(World.key(c)) or str(reopened.state.objects[World.key(c)].get("type",""))!=kind,"%s did not leak into the object layer after reload"%kind)
	for k in expected_ring:expect_same(reopened.state.objects.get(k,{}),expected_ring[k],"wall/door ring record %s equal after reload"%k)
	expect_same(reopened.state.objects.get(World.key(room_cells[1]),{}),expected_nursery_part,"nursery box second-half record equal after reload")
	var hang:Vector2i=placed.get(Pot.HANGING_POT,NONE)
	expect(str(reopened.state.objects.get(World.key(hang),{}).get("type",""))==Pot.HANGING_POT and Pot.supported(reopened.state.roofs.get(World.key(hang)),tok),"reloaded hanging pot still hangs under my roof (pot in objects, roof in roofs)")
	expect(reopened.greenhouse_covers(World.key(room_cells[0])),"reloaded room is still sealed")
	expect(Goals.done(reopened.state.players[tok],XINGHE).has(3) and Goals.flower_rack_unlocked(reopened.state.players[tok]),"Xinghe stage 3 + rack unlock persist")
	pot_dependency(hang)

## Hanging pot <-> roof dependency through plain `remove` (world.gd:3743-3751 _remove_layer): a pot on a roof makes `remove` target the
## POT (objects) first; the roof beneath stays; only after the pot is gone does `remove` target the roof. A pot cannot be rebuilt without a roof.
## (ROOF_FIXTURES.REMOVE_MESSAGE guards the area/undo/blueprint paths, world.gd:4218; not reachable by a single-cell remove, so not asserted.)
## Runs LAST in the file: it mutates the world after every persistence check.
func pot_dependency(hang:Vector2i) -> void:
	if failed:return
	var k:=World.key(hang)
	var ib:=bag().duplicate(true)
	act("remove",hang)
	expect(not world.state.objects.has(k) or str(world.state.objects[k].get("type",""))!=Pot.HANGING_POT,"remove on a roof+pot cell removed the POT (object layer first)")
	expect(str(world.state.roofs.get(k,{}).get("type",""))==ROOF,"the glass roof is still standing after the pot was removed")
	expect(not world.has_hanging_pot(k),"no hanging pot remains")
	print("EARNED_GREENHOUSE pot removal refund observed (clay %d->%d fiber %d->%d)"%[int(ib.get("clay",0)),held("clay"),int(ib.get("fiber",0)),held("fiber")])
	act("remove",hang)
	expect(not world.state.roofs.has(k),"second remove on the now pot-free cell removed the roof (roof layer)")
	refuse_check("build",hang,Pot.HANGING_POT,Pot.SUPPORT_MESSAGE,"pot cannot be rebuilt once the roof above it is gone (world.gd:7184)")
	expect(not world.state.objects.has(k) or str(world.state.objects[k].get("type",""))!=Pot.HANGING_POT,"the refused rebuild placed no pot")
