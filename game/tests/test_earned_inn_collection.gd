extends "res://tests/test_earned_coast_collection.gd"
## T069 earned acquisition gate: the 暖泉旅舍 (INN) furniture style, end to end.
## CANDIDATE: written statically, NEVER EXECUTED (see findings.md). Install target:
## game/tests/test_earned_inn_collection.gd (extends the canonical coast journey, itself a test_flower_journey child).
## REVISION 2 (layer-correct checkpoints): spring_pebble_path lives in state.ground (world.gd:7238, blueprint_design.gd:44), so
## inn_checkpoint/inn_load/inn_final now read each `placed` kind from ITS layer via inn_layer_of() (rev 1 read state.objects for every
## kind in inn_load, which would have failed "spring_pebble_path survives the stage 3 checkpoint" at the first reload).
##
## PROGRAM VERIFICATION WITH AN ACCELERATED IN-PROCESS CLOCK, NOT HUMAN PACING.
## One fresh single-player World with the default backpack (world.gd:807). Everything goes through World.act (after
## walking cell by cell with World.move_player, inherited walk_to) and World.step(dt,true). NOTHING here writes state,
## inventory, coins, flags, goals, objects, crops, forest, position or world time. The footbath journey
## (test_inn_footbath.gd) is NOT reused because it teleports and injects stone/clay/hardwood/ginger/picnic.
## Reused, unmodified inherited journeys: chapter_one() (picnic, board), tea_route() (door to 鶯歌 clay),
## phase_workshop(), phase_boardwalk(), phase_loom(), grow(), act(), refuse(), travel(), walk_to(), site(), find_block().
##
## STAGES (World.save + provenance record + World.load_world between them; see inn_checkpoint/inn_load):
##   S1 base     : chapter one, workshop, 10 saplings, boardwalk+sand+glass, wheat/radish farm, feed + sheep clock, first fells
##   S2 clay+暖暖: tea route, 26 clay swaps, gate refusals, Jiaoxi trip over three calendar days, goals 1 and 2
##   S3 build    : hardwood to 81, cotton, wool, loom, 12 collection pieces + shared room pieces, final reload
## default (no arg): all three in one process (runner mode, needs a longer limit, see queued-commands.md).
## -- --stage=N    : only stage N; checkpoints live under user://inn-ckpt (APPDATA must be shared by the three runs).

const BuildFolio=preload("res://scripts/build_folio.gd")
const InnGoals=World.RESIDENT_GOALS
const InnBond=World.RESIDENT_BOND
const Springs=World.WARM_SPRINGS
const INN_COLLECTION:=["inn_quilt_bed","inn_stone_footbath","inn_lattice_wardrobe","inn_fabric_screen","inn_tea_table","spring_stone_bench","towel_rack","ceramic_eave_chime","warm_lamp_niche","inn_luggage_rack","spring_pebble_path","inn_welcome_sign"]
const INN_OBJECTS:=["inn_quilt_bed","inn_stone_footbath","inn_lattice_wardrobe","inn_fabric_screen","inn_tea_table","spring_stone_bench","towel_rack","ceramic_eave_chime","warm_lamp_niche","inn_luggage_rack","inn_welcome_sign"]
const INN_TREES:=10
const INN_GATE_FOOTBATH:="完成暖暖的〈池邊的裂縫〉後可建造暖石泡腳池。"   # world.gd:7068
const INN_GATE_SIGN:="完成暖暖的〈一直沒亮的門牌〉後可建造旅舍迎賓牌。"    # world.gd:7132
const INN_AROUND:="這格有東西，請選空地"
const INN_WHOLE:="整件家具的占地都需要留空。"
const INN_SIGN_TEXT:=["暖泉旅舍","歡迎住下來","熱水剛好"]
const INN_CRACK_ORDER:=[2,0,1]
const INN_STOVE:=Vector2i(40,34)   # chapter_one() builds the stove here (test_flower_journey.gd:279)

var inn_dir:=""
var inn_only:=0
var inn_stage_ms:={}
var inn_stage_actions:={}
var inn_sites:={}          # kind -> anchor chosen by site() (kept across stages for footbath/sign probes)
var inn_fed_at:=-1.0
var inn_start:={}
var inn_shared:={}         # shared C-pieces placed in S3: kind -> cell

func inn_requested() -> int:
	for arg in OS.get_cmdline_user_args():
		if str(arg).begins_with("--stage="):
			return int(str(arg).substr(8))
	return 0

func finish() -> void:
	print("EARNED_INN stats label=\"%s\" only_stage=%d actions=%d walk_tiles=%d world_seconds_simulated=%.1f total_world_seconds=%.1f trees_cut=%d rocks_hit=%d grass_hit=%d cotton_rounds=%d seeds_bought=%d cotton_sold=%d stage_ms=%s stage_actions=%s placed=%s runtime_ms=%d"%[LABEL,inn_only,actions,walking,sim_seconds,float(world.state.get("time",0.0)),trees_cut,rocks_hit,grass_hit,cotton_rounds,seeds_bought,cotton_sold,JSON.stringify(inn_stage_ms),JSON.stringify(inn_stage_actions),JSON.stringify(placed),Time.get_ticks_msec()-started_ms])
	print("EARNED_INN_TESTS checks=%d failures=%d"%[checks,failures])
	quit(1 if failures>0 or checks==0 else 0)

func expect(condition:bool,message:String) -> bool:
	checks+=1
	if not condition:
		failures+=1
		failed=true
		push_error("EARNED_INN FAIL: "+message)
		print("EARNED_INN FAIL: "+message)
	return condition

# ---------------------------------------------------------------- cost bookkeeping (all read from World.BUILD / World.CRAFT / PROCESS)

func inn_need(item:String) -> int:
	var total:=0
	for kind in INN_COLLECTION:total+=int(World.BUILD[kind].get(item,0))
	return total

## Hardwood for the 8 collection pieces plus the one woodwork_parts craft (world.gd:296,360) the loom needs.
func inn_hardwood_total() -> int:
	return inn_need("hardwood")+int(World.CRAFT.woodwork_parts.ingredients.hardwood)

## Cloth for the four cloth pieces; overrides the coast total used by the inherited phase_loom().
func cotton_total_needed() -> int:
	return inn_need("cotton_cloth")

func inn_wool_cloth() -> int:
	return inn_need("wool_cloth")

func inn_clay_total() -> int:
	return inn_need("clay")+int(InnGoals.goal("nuannuan",2).items.clay)

## world.gd:6681 builds these kinds vertically (second cell below the anchor), same as test_earned_log_cabin_collection.gd:85.
func inn_build_vertical(kind:String) -> bool:
	return kind in [World.INDUSTRY.INN_BED,World.INDUSTRY.BEACH_CHAIR,World.INDUSTRY.BAMBOO_LOUNGER,World.INDUSTRY.GRID_BOOKCASE,World.INDUSTRY.CEDAR_BED]

func inn_cells(kind:String) -> Array:
	if kind in InnGoals.DOUBLE_BENCHES:return [Vector2i.ZERO,Vector2i.RIGHT]
	if kind=="inn_stone_footbath" or kind in World.INDUSTRY.TWO_CELL_STATIONS or kind in World.INDUSTRY.FIXED_SQUARE_STATIONS:return World.INDUSTRY.station_cells(kind,inn_build_vertical(kind))
	return [Vector2i.ZERO]

func inn_cell_of(value:Variant) -> Vector2i:
	if value is Array and value.size()==2:return Vector2i(int(value[0]),int(value[1]))
	return NONE

## REV2: which World.state layer a built kind is stored in (world.gd:7237-7239): roofs / ground / objects.
func inn_layer_of(kind:String) -> String:
	if kind in World.BLUEPRINT_DESIGN.ROOF_KINDS:return "roofs"
	if kind in World.BLUEPRINT_DESIGN.GROUND_KINDS:return "ground"
	return "objects"

## Like parent refuse() but compares inventory/coins/objects/ground (a refused resident action may normalise player defaults).
func inn_refuse(action:String,target:Vector2i,extra:String,message:String,label:String,walk:=true) -> void:
	if failed:return
	if walk:walk_to(target)
	if failed:return
	actions+=1
	var bag_before:=bag().duplicate(true)
	var objects_before:Dictionary=world.state.objects.duplicate(true)
	var ground_before:Dictionary=world.state.ground.duplicate(true)
	var coins_before:=int(person().coins)
	var result:=world.act(tok,"inn-refuse-%d"%actions,action,target,extra)
	expect(not result.ok and str(result.get("message",""))==message,"%s refused with exact '%s' (got ok=%s '%s')"%[label,message,str(result.ok),str(result.get("message",""))])
	expect_same(bag(),bag_before,"%s refusal consumed nothing"%label)
	expect_same(world.state.objects,objects_before,"%s refusal placed/changed no object"%label)
	expect_same(world.state.ground,ground_before,"%s refusal changed no ground"%label)
	expect(int(person().coins)==coins_before,"%s refusal charged no coins"%label)

# ---------------------------------------------------------------- checkpoints (same pattern as the log-cabin sibling)

func inn_ckpt_path(stage:int) -> String:
	return inn_dir.path_join("inn-s%d.json"%stage)

func inn_prepare() -> bool:
	inn_only=inn_requested()
	if inn_only<0 or inn_only>3:
		return expect(false,"--stage must be 1, 2 or 3 (got %d)"%inn_only)
	if inn_only==0:
		inn_dir=save_path+".ckpt"
	else:
		var appdata:=OS.get_environment("APPDATA").replace("\\","/").to_lower()
		inn_dir=ProjectSettings.globalize_path("user://inn-ckpt")
		if not expect(not appdata.is_empty() and inn_dir.replace("\\","/").to_lower().begins_with(appdata),"user:// checkpoints must resolve under an isolated APPDATA (%s)"%inn_dir):return false
	DirAccess.make_dir_recursive_absolute(inn_dir)
	if not expect(DirAccess.dir_exists_absolute(inn_dir),"checkpoint directory exists: "+inn_dir):return false
	if inn_only<=1:
		return expect(not FileAccess.file_exists(inn_ckpt_path(1)),"stage 1 starts without a stale checkpoint")
	return true

func inn_cleanup() -> void:
	if inn_only!=0:return
	for stage in range(1,4):
		for suffix in ["",".prov.json",".bak",".tmp",".bak.staged"]:
			var f:String=inn_ckpt_path(stage)+str(suffix)
			if FileAccess.file_exists(f):DirAccess.remove_absolute(f)
	DirAccess.remove_absolute(inn_dir)

func inn_cell_list(cells:Array) -> Array:
	var out:Array=[]
	for c in cells:out.append([c.x,c.y])
	return out

func inn_checkpoint(stage:int) -> void:
	if failed:return
	var path:=inn_ckpt_path(stage)
	world.save_path=path
	if not expect(world.save(),"stage %d checkpoint saved through World.save (%s)"%[stage,world.save_error]):return
	var objects:={}
	var cells:={}
	for kind in placed:
		var c:Vector2i=placed[kind]
		cells[kind]=[c.x,c.y]
		objects[kind]=world.state[inn_layer_of(kind)].get(World.key(c),{}).duplicate(true)   # REV2: layer-aware (ground/roofs/objects)
	var site_cells:={}
	for kind in inn_sites:site_cells[kind]=[inn_sites[kind].x,inn_sites[kind].y]
	var prov:={
		"stage":stage,"sha256":FileAccess.get_sha256(path),"actions":actions,"walking":walking,
		"counters":{"hits":hits,"trees_cut":trees_cut,"rocks_hit":rocks_hit,"grass_hit":grass_hit,"cotton_rounds":cotton_rounds,"seeds_bought":seeds_bought,"cotton_sold":cotton_sold,"sim_seconds":sim_seconds},
		"time":float(world.state.time),"coins":int(person().coins),"inventory":bag().duplicate(true),
		"placed":cells,"objects":objects,"sites":site_cells,"saplings":inn_cell_list(sapling_cells),"plots":inn_cell_list(plot_cells),
		"bond_goals":person().get("bond_goals",{}).duplicate(true),"bonds":person().get("bonds",{}).duplicate(true),
		"stories":person().get("stories",{}).duplicate(true),"crack_mask":int(person().get(Springs.CRACK_KEY,0)),
		"bath_open":world.state.get(Springs.BATH_KEY,false),"sheep":world.state.livestock.get("sheep",{}).duplicate(true),
		"fed_at":inn_fed_at,"object_count":world.state.objects.size(),"ground_count":world.state.ground.size(),"roof_count":world.state.roofs.size(),
		"stage_actions":inn_stage_actions.duplicate(true)}
	var file:=FileAccess.open(path+".prov.json",FileAccess.WRITE)
	if not expect(file!=null,"provenance record opens for writing"):return
	file.store_string(JSON.stringify(prov))
	file.close()
	print("EARNED_INN checkpoint stage=%d sha256=%s actions=%d placed=%d"%[stage,str(prov.sha256),actions,placed.size()])

func inn_load(stage:int) -> void:
	if failed:return
	var path:=inn_ckpt_path(stage)
	var prov_path:=path+".prov.json"
	if not expect(FileAccess.file_exists(path) and FileAccess.file_exists(prov_path),"stage %d checkpoint and provenance exist (%s)"%[stage,path]):return
	var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(prov_path))
	if not expect(parsed is Dictionary and int(parsed.get("stage",-1))==stage,"provenance record names stage %d"%stage):return
	var prov:Dictionary=parsed
	expect(FileAccess.get_sha256(path)==str(prov.sha256),"checkpoint sha256 equals the hash recorded by stage %d"%stage)
	if failed:return
	var reopened:=World.new()
	if not expect(reopened.load_world(path) and not reopened.recovered_from_backup,"stage %d checkpoint loads through SaveSchema"%stage):return
	reopened.add_player(tok,"Inn A")
	world=reopened
	world.save_path=inn_ckpt_path(stage+1)
	save_path=world.save_path   # the inherited reload() reads the member save_path; keep it on the live world's save file
	expect(int(prov.object_count)==world.state.objects.size() and int(prov.ground_count)==world.state.ground.size() and int(prov.roof_count)==world.state.roofs.size(),"loaded object/ground/roof counts equal the recorded %d/%d/%d"%[int(prov.object_count),int(prov.ground_count),int(prov.roof_count)])
	expect_same(bag(),prov.inventory,"stage %d inventory equals the recorded one"%stage)
	expect(int(person().coins)==int(prov.coins),"stage %d coins equal the recorded %d"%[stage,int(prov.coins)])
	expect(is_equal_approx(float(world.state.time),float(prov.time)),"stage %d world time equals the recorded %.1f"%[stage,float(prov.time)])
	expect_same(person().get("bond_goals",{}),prov.bond_goals,"stage %d resident goals equal the recorded ones"%stage)
	expect_same(person().get("bonds",{}),prov.bonds,"stage %d bonds equal the recorded ones"%stage)
	expect_same(person().get("stories",{}),prov.stories,"stage %d stories equal the recorded ones"%stage)
	expect(int(person().get(Springs.CRACK_KEY,0))==int(prov.crack_mask) and world.state.get(Springs.BATH_KEY,false)==prov.bath_open,"stage %d crack mask and public bath flag equal the recorded ones"%stage)
	expect_same(world.state.livestock.get("sheep",{}),prov.sheep,"stage %d sheep record equals the recorded one"%stage)
	placed={}
	reserved={}
	inn_sites={}
	for kind in prov.placed:
		var c:=inn_cell_of(prov.placed[kind])
		placed[kind]=c
		var layer:=inn_layer_of(kind)   # REV2: spring_pebble_path -> ground, roof -> roofs, everything else -> objects
		var record:Dictionary=world.state[layer].get(World.key(c),{})
		expect(str(record.get("type",""))==kind and str(record.get("owner",""))==tok,"%s survives the stage %d checkpoint at %s (%s layer)"%[kind,stage,str(c),layer])
		expect_same(record,prov.objects[kind],"%s record equals the recorded one after JSON canonicalisation (%s layer)"%[kind,layer])
		for dy in range(-1,3):
			for dx in range(-1,4):reserved[World.key(c+Vector2i(dx,dy))]=true
	for kind in prov.sites:
		var c:=inn_cell_of(prov.sites[kind])
		inn_sites[kind]=c
		for dy in range(-1,3):
			for dx in range(-1,4):reserved[World.key(c+Vector2i(dx,dy))]=true
	sapling_cells.clear()
	for value in prov.saplings:
		var c:=inn_cell_of(value)
		sapling_cells.append(c)
		reserved[World.key(c)]=true
	plot_cells.clear()
	for value in prov.plots:
		var c:=inn_cell_of(value)
		plot_cells.append(c)
		reserved[World.key(c)]=true
	bench=placed.get("bench",NONE)
	sawmill=placed.get("sawmill",NONE)
	kiln=placed.get("charcoal_kiln",NONE)
	smelter=placed.get("small_smelter",NONE)
	loom=placed.get("loom",NONE)
	inn_fed_at=float(prov.fed_at)
	# Test-side counters only (never game state). The action counter keeps World.act nonces unique across stages.
	actions=int(prov.actions)
	walking=int(prov.walking)
	hits=int(prov.counters.hits)
	trees_cut=int(prov.counters.trees_cut)
	rocks_hit=int(prov.counters.rocks_hit)
	grass_hit=int(prov.counters.grass_hit)
	cotton_rounds=int(prov.counters.cotton_rounds)
	seeds_bought=int(prov.counters.seeds_bought)
	cotton_sold=int(prov.counters.cotton_sold)
	sim_seconds=float(prov.counters.sim_seconds)
	inn_stage_actions=prov.stage_actions.duplicate(true)
	print("EARNED_INN resumed from stage %d checkpoint: %d placed kinds, %d actions, world s %.0f"%[stage,placed.size(),actions,float(world.state.time)])

# ---------------------------------------------------------------- driver

func run() -> void:
	started_ms=Time.get_ticks_msec()
	tok=TOKEN_A
	if not inn_prepare():return
	var first:=1 if inn_only==0 else inn_only
	var last:=3 if inn_only==0 else inn_only
	for stage in range(first,last+1):
		if failed:break
		var t0:=Time.get_ticks_msec()
		if stage==1:
			inn_begin_fresh()
		elif inn_only!=0:
			inn_load(stage-1)
		if failed:break
		print("EARNED_INN stage %d begins (actions %d, world s %.0f, coins %d)"%[stage,actions,float(world.state.time),int(person().coins)])
		call("inn_stage_%d"%stage)
		inn_stage_actions[str(stage)]=actions
		inn_stage_ms[str(stage)]=Time.get_ticks_msec()-t0
		inn_checkpoint(stage)
		if failed:break
		if inn_only==0 or stage==3:inn_load(stage)
	if not failed and last==3:inn_final()
	inn_cleanup()

func inn_begin_fresh() -> void:
	world.add_player(TOKEN_A,"Inn A")
	inn_start={"inventory":bag().duplicate(true),"coins":int(person().coins),"time":float(world.state.time),"objects":world.state.objects.size(),"crops":world.state.crops.size(),"players":world.state.players.size(),"picnic":world.state.picnic}
	print("EARNED_INN start fixture (fresh world, no grants) = %s"%JSON.stringify(inn_start))
	expect(world.state.objects.is_empty() and not world.state.picnic and world.state.players.size()==1,"fresh world: no objects, no picnic, one player")
	expect(int(inn_start.coins)==120 and inn_start.inventory=={"wood":12,"stone":4,"fiber":10,"radish_seed":5,"lettuce_seed":3,"wheat_seed":3,"sapling":2},"default new-player backpack is exactly the world.gd:807 kit")
	expect(BuildFolio.INN_COLLECTION==INN_COLLECTION,"mirror equals build_folio.gd INN_COLLECTION (12 ids, same order)")
	for kind in INN_COLLECTION:expect(World.BUILD.has(kind),"a BUILD recipe exists for %s"%kind)
	expect(not InnGoals.done(person(),"nuannuan").has(1) and not InnGoals.done(person(),"nuannuan").has(2),"fresh world: no 暖暖 goals")
	print("EARNED_INN needs hardwood=%d (trees %d) clay=%d cotton_cloth=%d wool_cloth=%d stone_recipes=%d"%[inn_hardwood_total(),ceili(inn_hardwood_total()/float(World.HARDWOOD_YIELD)),inn_clay_total(),cotton_total_needed(),inn_wool_cloth(),inn_need("stone")])

# ---------------------------------------------------------------- stage 1: base

func inn_stage_1() -> void:
	chapter_one()
	if failed:return
	expect(world.state.picnic==true and world.state.get("board",false)==true,"picnic and board earned through chapter one")
	phase_workshop()
	if failed:return
	inn_plant_trees()
	# phase_workshop() made 10 planks and 6 charcoal: 8 planks repair the boardwalk, 2 go to woodwork_parts, 2 charcoal go to glass.
	phase_boardwalk()
	inn_sand_and_glass()
	inn_farm("radish",3,"radish gift plots")
	inn_farm("wheat",2,"wheat plots")
	inn_feed_sheep()
	inn_hardwood_pass()

func inn_plant_trees() -> void:
	gather_until("sapling",INN_TREES,"tree")
	for i in INN_TREES:
		if failed:return
		var spot:=find_block(1,1,"sapling %d"%i)
		if spot==NONE:return
		act("plant_tree",spot)
		sapling_cells.append(spot)
		expect(world.state.forest.has(World.key(spot)) and not world.state.forest[World.key(spot)].mature,"sapling %d planted, not yet mature"%i)

func inn_sand_and_glass() -> void:
	var batches:=2
	var sand:=batches*int(World.CRAFT.glass.ingredients.crystal_sand)
	var guard:=0
	while held("crystal_sand")<sand and guard<200 and not failed:
		guard+=1
		if float(world.state.time)>=float(world.state.wangan_star_sand_ready):act(Coast.STAR_SAND_POINT,Coast.STAR_SAND)
		else:advance(30.0)
	expect(held("crystal_sand")>=sand,"gathered %d star sand (%d)"%[sand,held("crystal_sand")])
	for i in batches:craft("glass")
	expect(held("glass")==2*batches,"two glass batches give %d glass"%(2*batches))

## Grow `count` plots of an in-season crop; seeds come from the starting kit or are bought from 小栗 with earned coins.
func inn_farm(kind:String,count:int,label:String) -> void:
	var block:=find_block(count,1,label)
	if failed:return
	var cells:Array[Vector2i]=[]
	for i in count:cells.append(block+Vector2i(i,0))
	inn_wait_season(kind,cells[0])
	for c in cells:act("hoe",c)
	for c in cells:
		if held(kind+"_seed")<1:
			act("buy",RECEIVER,kind)
			seeds_bought+=1
		act("seed",c,kind)
		act("water",c)
	grow(cells)
	var before:=held(kind)
	for c in cells:act("harvest",c)
	expect(held(kind)>before,"%s harvested (%d -> %d)"%[kind,before,held(kind)])

func inn_wait_season(kind:String,cell:Vector2i) -> void:
	var guard:=0
	var grow_seconds:=float(World.CROPS[kind].time)+60.0
	while not failed and not (World.crop_grows_in_season(kind,"home",cell,float(world.state.time)) and World.crop_grows_in_season(kind,"home",cell,float(world.state.time)+grow_seconds)):
		guard+=1
		if not expect(guard<=400,"%s never came into season"%kind):return
		advance(240.0)

## wool_cloth chain, part 1 (route.md): wheat -> stove feed (world.gd:545) -> sheep fed (world.gd:5614, livestock.gd:247). The 2880 s per wool clock starts now.
func inn_feed_sheep() -> void:
	expect(held("wheat")>=2,"harvested wheat for two feed batches (%d)"%held("wheat"))
	want("fiber",4)
	for i in 2:
		var before:=held("feed")
		act("cook",INN_STOVE,"feed")
		advance(float(World.RECIPES.feed.time))
		act("claim_cook",INN_STOVE)
		expect(held("feed")==before+int(World.RECIPES.feed.yield),"stove batch %d gave %d feed"%[i+1,int(World.RECIPES.feed.yield)])
	var sheep_cell:Vector2i=World.LIVESTOCK.ANIMALS.sheep.cell
	for i in 7:
		act("livestock_feed",sheep_cell,"sheep")
	var animal:Dictionary=world.state.livestock.get("sheep",{})
	expect(int(animal.get("feed",0))==7 and int(animal.get("ready",0))==0,"sheep fed to the 7-unit cap, no wool yet (%s)"%JSON.stringify(animal))
	inn_fed_at=float(world.state.time)

## One fell-and-replant pass: wait until the planted trees are mature (TREE_TIME 180 s), fell every mature one (each gives
## HARDWOOD_YIELD hardwood and one sapling back, world.gd:6595-6599), then replant the freed cells.
func inn_hardwood_pass() -> void:
	# A tree never matures under a player standing within 0.8 tile (world.gd:1513-1517): really walk off the saplings first.
	if sapling_cells.any(func(c:Vector2i)->bool:return Vector2(person().x,person().y).distance_to(Vector2(c)+Vector2(0.5,0.5))<1.5):walk_to(bench)
	var guard:=0
	while not failed and sapling_cells.any(func(c:Vector2i)->bool:return world.state.forest.has(World.key(c)) and not world.state.forest[World.key(c)].mature):
		guard+=1
		if not expect(guard<=12,"planted trees matured within %d world seconds"%(12*60)):return
		advance(60.0)
	# Fell the last-planted (outermost) trees first: the dense 1x1 lattice would otherwise wall the player out of an inner felled cell
	# (tree collision margins), and the drop pickup walk (reach 1.0) would find no route.
	var fell_order:Array=sapling_cells.duplicate()
	fell_order.reverse()
	for c in fell_order:
		if not world.state.forest.has(World.key(c)):continue
		expect(world.state.forest[World.key(c)].mature,"planted tree at %s is mature"%str(c))
		var before:=held("hardwood")
		for i in 3:act("axe",c)
		expect(held("hardwood")-before==World.HARDWOOD_YIELD,"felling the mature tree at %s gave %d hardwood"%[str(c),World.HARDWOOD_YIELD])
		trees_cut+=1
	for c in sapling_cells:
		if world.state.forest.has(World.key(c)):continue
		if held("sapling")<1:break
		act("plant_tree",c)

func inn_hardwood_to(target:int) -> void:
	var passes:=0
	while held("hardwood")<target and not failed:
		passes+=1
		if not expect(passes<=12,"hardwood %d did not reach %d within 12 fell passes"%[held("hardwood"),target]):return
		inn_hardwood_pass()

# ---------------------------------------------------------------- stage 2: clay, 暖暖

func inn_stage_2() -> void:
	expect(held("hardwood")>=maxi(int(World.BUILD["inn_stone_footbath"].hardwood),int(World.BUILD["inn_welcome_sign"].hardwood)),"stage 1 left at least the footbath's hardwood (%d)"%held("hardwood"))
	tea_route()
	if failed:return
	inn_clay_chain()
	if failed:return
	inn_gate_probes()
	inn_springs()

## Only clay source: 鶯歌 tea_clay swap, 2 stone -> 1 clay, 10 s cooldown (tea_ceramics.gd:167-174). tea_route() already did tea_potter.
func inn_clay_chain() -> void:
	var clay_need:=inn_clay_total()
	want("stone",clay_need*2)
	travel(FERRY,Tea.YINGGE)
	while held("clay")<clay_need and not failed:
		var before:=held("clay")
		act("tea_clay",Tea.CLAY)
		expect(held("clay")==before+1,"clay swap gives one clay (%d held of %d)"%[held("clay"),clay_need])
		advance(Tea.COOLDOWN+0.5)
	expect(held("clay")==clay_need,"clay %d == %d needed"%[held("clay"),clay_need])
	travel(World.TRANSIT.points(Tea.YINGGE).transfer.cell,Tea.MAOKONG)
	travel(World.TRANSIT.points(Tea.MAOKONG).transfer.cell,"home")

## Both locked pieces are refused with the exact message while every material is in the backpack (so the lock, not the cost, refuses).
func inn_gate_probes() -> void:
	want("stone",int(World.BUILD["inn_stone_footbath"].stone))
	for kind in ["inn_stone_footbath","inn_welcome_sign"]:
		var cell:=site(kind+" (gate probe, built later)")
		if cell==NONE:return
		inn_sites[kind]=cell
		var cost:Dictionary=World.BUILD[kind]
		for item in cost:
			if item!="name":expect(held(item)>=int(cost[item]),"%s: holding %d %s of %d before the gate probe"%[kind,held(item),item,int(cost[item])])
		inn_refuse("build",cell,kind,INN_GATE_FOOTBATH if kind=="inn_stone_footbath" else INN_GATE_SIGN,"%s before 暖暖's goal"%kind)
		expect(not world.state.objects.has(World.key(cell)),"%s gate probe placed nothing"%kind)

func inn_next_day() -> void:
	var day:=float(World.Village.DAY)
	advance((floorf(float(world.state.time)/day)+1.0)*day-float(world.state.time)+1.0)

func inn_pts() -> int:
	return InnBond.points(person(),"nuannuan")

func inn_talk_and_gift(spot:Vector2i,label:String) -> void:
	var before:=inn_pts()
	act("resident_talk",spot,"nuannuan")
	act("resident_gift",spot,"nuannuan:radish")
	expect(inn_pts()==before+InnBond.TALK_POINTS+InnBond.GIFT_POINTS,"%s: talk + radish gift earn %d points (%d -> %d)"%[label,InnBond.TALK_POINTS+InnBond.GIFT_POINTS,before,inn_pts()])

func inn_springs() -> void:
	var spot:Vector2i=InnBond.SPRING_CELL
	# Goal 1 materials (stone 8 + wood 8) and goal 2 stone 12 are earned at home before leaving.
	want("stone",int(InnGoals.goal("nuannuan",1).items.stone)+int(InnGoals.goal("nuannuan",2).items.stone))
	want("wood",int(InnGoals.goal("nuannuan",1).items.wood))
	expect(held("radish")>=3,"three radishes for gifts (%d)"%held("radish"))
	travel(FERRY,"toucheng")
	travel(World.TRANSIT.points("toucheng").rail.cell,Springs.REGION)
	if failed:return
	expect(InnBond.stage(person(),"nuannuan")==0,"no 暖暖 bond before the first visit")
	inn_refuse(InnGoals.ACTION,spot,"nuannuan:1::","和%s的關係到「%s」之後，才能一起做這件事。"%[InnBond.name_of("nuannuan"),InnBond.stage_name(1)],"goal 1 before any bond")
	# Day one: talk once (second talk the same day is refused), gift, clear the entrance, finish goal 1.
	act("resident_talk",spot,"nuannuan")
	inn_refuse("resident_talk",spot,"nuannuan","今天已經和%s聊過了，明天再來坐坐。"%InnBond.name_of("nuannuan"),"second talk on the same day")
	act("resident_gift",spot,"nuannuan:radish")
	expect(inn_pts()==2 and InnBond.stage(person(),"nuannuan")==1,"day 1: two points, stage 1 (%d)"%inn_pts())
	walk_to(Springs.CRACK_SITES[0],1.0)
	inn_refuse(Springs.CRACK_ACTION,Springs.CRACK_SITES[0],"","先認識暖暖，和她聊聊池邊的裂縫。","crack mark below stage 2",false)
	expect(int(person().get(Springs.CRACK_KEY,0))==0,"no crack recorded by the refused mark")
	var stone0:=held("stone")
	var wood0:=held("wood")
	inn_refuse(InnGoals.ACTION,spot,"nuannuan:1::","還不能一起做這件事：要先「%s」。"%InnGoals.need_label("inn_entrance",world.state,tok),"goal 1 before clearing the entrance")
	act(InnGoals.INN_CLEAR_ACTION,spot)
	act(InnGoals.ACTION,spot,"nuannuan:1::")
	expect(InnGoals.done(person(),"nuannuan").has(1),"goal 1 done through the real action")
	expect(stone0-held("stone")==int(InnGoals.goal("nuannuan",1).items.stone) and wood0-held("wood")==int(InnGoals.goal("nuannuan",1).items.wood),"goal 1 debited exactly stone 8 and wood 8")
	# Day two: points 4 = stage 1 only, goal 2 still refused.
	inn_next_day()
	inn_talk_and_gift(spot,"day 2")
	expect(InnBond.stage(person(),"nuannuan")==1 and inn_pts()==4,"day 2: points 4 are still stage 1 (%d)"%inn_pts())
	inn_refuse(InnGoals.ACTION,spot,"nuannuan:2::","和%s的關係到「%s」之後，才能一起做這件事。"%[InnBond.name_of("nuannuan"),InnBond.stage_name(2)],"goal 2 below stage 2")
	# Day three: points 6 = stage 2.
	inn_next_day()
	inn_talk_and_gift(spot,"day 3")
	expect(InnBond.stage(person(),"nuannuan")==2 and inn_pts()==6,"day 3: points 6 reach stage 2 (%d)"%inn_pts())
	inn_refuse(InnGoals.ACTION,spot,"nuannuan:2::","還不能一起做這件事：要先「%s」。"%InnGoals.need_label("inn_cracks",world.state,tok),"goal 2 before the three crack marks")
	var mask:=0
	for index in INN_CRACK_ORDER:
		var site_cell:Vector2i=Springs.CRACK_SITES[index]
		walk_to(site_cell,1.0)
		act(Springs.CRACK_ACTION,site_cell)
		mask|=1<<index
		expect(int(person().get(Springs.CRACK_KEY,0))==mask,"crack %d recorded, mask now %d"%[index,mask])
	expect(mask==Springs.CRACK_MASK,"all three cracks marked")
	var clay0:=held("clay")
	stone0=held("stone")
	act(InnGoals.ACTION,spot,"nuannuan:2::")
	expect(InnGoals.done(person(),"nuannuan").has(2),"goal 2 done through the real action")
	expect(clay0-held("clay")==int(InnGoals.goal("nuannuan",2).items.clay) and stone0-held("stone")==int(InnGoals.goal("nuannuan",2).items.stone),"goal 2 debited exactly clay 8 and stone 12")
	expect(world.state.get(Springs.BATH_KEY,false)==true,"the repair opens the public bath (world.gd:6123)")
	travel(World.TRANSIT.points(Springs.REGION).rail.cell,"toucheng")
	travel(World.TRANSIT.points("toucheng").street.cell,"home")
	inn_hardwood_pass()

# ---------------------------------------------------------------- stage 3: cotton, wool, build

func inn_stage_3() -> void:
	inn_hardwood_to(inn_hardwood_total())
	if failed:return
	inn_cotton()
	if failed:return
	inn_collect_wool()
	if failed:return
	phase_loom()
	if failed:return
	process(loom,"wool_cloth",inn_wool_cloth())
	expect(held("wool_cloth")==inn_wool_cloth(),"loom produced %d wool_cloth (%d)"%[inn_wool_cloth(),held("wool_cloth")])
	inn_build_collection()
	inn_build_shared()

func inn_cotton() -> void:
	var cloth:=cotton_total_needed()
	var cotton_needed:=cloth*int(World.INDUSTRY.PROCESS.cotton_cloth.ingredients.cotton)
	print("EARNED_INN cloth %d -> cotton %d, coins now %d"%[cloth,cotton_needed,int(person().coins)])
	var block:=find_block(5,PLOT_COUNT/5,"cotton plots")
	if failed:return
	for i in PLOT_COUNT:plot_cells.append(block+Vector2i(i%5,i/5))
	for c in plot_cells:act("hoe",c)
	var guard:=0
	while held("cotton")<cotton_needed and guard<20 and not failed:
		guard+=1
		cotton_rounds+=1
		inn_wait_season("cotton",plot_cells[0])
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
		print("EARNED_INN cotton round %d planted %d cotton %d coins %d"%[cotton_rounds,planted.size(),held("cotton"),int(person().coins)])
		if held("cotton")>=cotton_needed:break
		if int(person().coins)<PLOT_COUNT*int(World.CROPS.cotton.seed_price) and held("cotton")>0:
			var before:=int(person().coins)
			cotton_sold+=held("cotton")
			act("sell",RECEIVER,"cotton")
			expect(int(person().coins)>before,"sold the harvest to fund the next planting")
	expect(held("cotton")>=cotton_needed,"cotton %d >= %d"%[held("cotton"),cotton_needed])

## wool_cloth chain, part 2: wait for the 2880 s per-wool clock (livestock.gd:188-211), collect one wool per action.
func inn_collect_wool() -> void:
	var wool_needed:=inn_wool_cloth()*int(World.INDUSTRY.PROCESS.wool_cloth.ingredients.wool)
	var guard:=0
	while int(world.state.livestock.get("sheep",{}).get("ready",0))<wool_needed and not failed:
		guard+=1
		if not expect(guard<=140,"sheep produced %d wool within 140 steps of 240 s (fed at %.0f, now %.0f)"%[wool_needed,inn_fed_at,float(world.state.time)]):return
		advance(240.0)
	var sheep_cell:Vector2i=World.LIVESTOCK.ANIMALS.sheep.cell
	for i in wool_needed:
		var before:=held("wool")
		act("livestock_collect",sheep_cell,"sheep")
		expect(held("wool")==before+1,"collect %d gave one wool (%d)"%[i+1,held("wool")])
	expect(held("wool")==wool_needed,"wool %d == %d needed"%[held("wool"),wool_needed])

# ---------------------------------------------------------------- build

func inn_site(kind:String) -> Vector2i:
	if inn_sites.has(kind):return inn_sites[kind]
	var cell:=site(kind)
	if cell!=NONE:inn_sites[kind]=cell
	return cell

func inn_build_collection() -> void:
	for kind in ["inn_stone_footbath","inn_quilt_bed","inn_lattice_wardrobe","inn_fabric_screen","inn_tea_table","spring_stone_bench","towel_rack","inn_luggage_rack","inn_welcome_sign"]:
		if failed:return
		var cell:=inn_site(kind)
		if cell==NONE:return
		build_piece(kind,cell,kind)
		inn_collision(kind)
		match kind:
			"inn_quilt_bed":
				act("inn_bed_rest",placed[kind])
			"inn_luggage_rack":
				want("fiber",1)
				want("wood",1)
				want("stone",1)
				act("inn_luggage_place",placed[kind],"fiber")
				act("inn_luggage_place",placed[kind],"wood")
				expect_same(world.state.objects[World.key(placed[kind])].items,{"fiber":1,"wood":1},"luggage rack shows the two chosen items")
				inn_refuse("inn_luggage_place",placed[kind],"stone","兩個展示位已滿。","third luggage item",false)
			"inn_welcome_sign":
				act(World.WELCOME_SIGN.WRITE,placed[kind],JSON.stringify(INN_SIGN_TEXT))
				expect_same(world.state.objects[World.key(placed[kind])].get("welcome",[]),INN_SIGN_TEXT,"welcome sign carries the written name and two lines")
	inn_wall_fixture("ceramic_eave_chime")
	if not failed:act(InnGoals.FESTIVAL_BELL_RING,placed["ceramic_eave_chime"])
	inn_wall_fixture("warm_lamp_niche")
	inn_pebble_path()

## A fixture hangs on the south side of an own wall (wall_fixtures.gd SUPPORT_MESSAGE): unsupported hook refused, then wall, then fixture.
func inn_wall_fixture(kind:String) -> void:
	var block:=find_block(3,3,kind+" wall")
	if failed:return
	var hook:=block+Vector2i(1,2)
	var wall_cell:=hook+Vector2i.UP
	want("wood",int(World.BUILD[kind].get("wood",0)))
	inn_refuse("build",hook,kind,Fixtures.SUPPORT_MESSAGE,"unsupported %s"%kind)
	expect(not world.state.objects.has(World.key(hook)),"unsupported %s placed nothing"%kind)
	want("wood",int(World.BUILD.wall.wood))
	act("build",wall_cell,"wall")
	expect(str(world.state.objects.get(World.key(wall_cell),{}).get("type",""))=="wall" and str(world.state.objects[World.key(wall_cell)].owner)==tok,"own wall stands north of the %s hook"%kind)
	build_piece(kind,hook,kind)
	inn_collision(kind)

func inn_pebble_path() -> void:
	var kind:="spring_pebble_path"
	var cell:=inn_site(kind)
	if cell==NONE:return
	var cost:Dictionary=World.BUILD[kind]
	spend_cost(cost)
	expect(held("clay")>=int(cost.clay),"path: holding clay %d of %d"%[held("clay"),int(cost.clay)])
	stand_clear(cell)
	var before:=bag().duplicate(true)
	act("build",cell,kind)
	if failed:return
	for item in cost:
		if item!="name":expect(int(before.get(item,0))-held(item)==int(cost[item]),"path: %s debited exactly %d"%[item,int(cost[item])])
	var record:Dictionary=world.state.ground.get(World.key(cell),{})
	expect(str(record.get("type",""))==kind and str(record.get("owner",""))==tok,"pebble path ground tile stands at %s owned by me"%str(cell))
	expect(not world.blocked(cell),"pebble path tile stays walkable")
	expect(not world.state.objects.has(World.key(cell)),"pebble path occupies the ground layer, not the object layer")
	expect(inn_layer_of(kind)=="ground","inn_layer_of maps spring_pebble_path to the ground layer (blueprint_design.gd:44)")
	placed[kind]=cell

## C01/C02/C03/C04/C06/C07 in a small room beside the inn pieces: floor (ground), door, window, shared chest, private chest.
func inn_build_shared() -> void:
	for kind in ["door","window","chest","private_chest"]:
		if failed:return
		var cell:=site(kind)
		if cell==NONE:return
		build_piece(kind,cell,kind)
		inn_shared[kind]=cell
		expect(str(world.state.objects[World.key(cell)].owner)==tok,"shared piece %s is owned by the builder"%kind)
	var floor_cell:=site("floor")
	if floor_cell==NONE:return
	want("wood",int(World.BUILD.floor.wood))
	act("build",floor_cell,"floor")
	expect(str(world.state.ground.get(World.key(floor_cell),{}).get("type",""))=="floor","wood floor tile stands at %s"%str(floor_cell))
	inn_shared["floor"]=floor_cell

## Every footprint cell carries the piece record; World.UNDO_SOLID kinds block walking; a lamp probe on any footprint cell is refused with the
## exact occupied-cell message; a two-cell probe overlapping a multi-cell footprint is refused.
func inn_collision(kind:String) -> void:
	if failed or not placed.has(kind):return
	var anchor:Vector2i=placed[kind]
	var offsets:Array=inn_cells(kind)
	# Probe pieces are never built (refused); hold their wood so the occupied-cell rule, not the cost, speaks.
	spend_cost(World.BUILD.lamp)
	spend_cost(World.BUILD[World.INDUSTRY.ROUNDED_TABLE])
	for offset in offsets:
		var c:Vector2i=anchor+offset
		var record:Dictionary=world.state.objects.get(World.key(c),{})
		expect(str(record.get("type",""))==kind and str(record.get("owner",""))==tok,"%s: footprint cell %s carries the piece record"%[kind,str(c)])
		if kind in World.UNDO_SOLID:expect(world.blocked(c),"%s: footprint cell %s blocks walking"%[kind,str(c)])
		inn_refuse("build",c,"lamp",INN_AROUND,"%s: probe on footprint cell %s"%[kind,str(c)])
	if kind=="inn_stone_footbath":expect(offsets.size()==6,"footbath footprint is 3x2 = 6 cells")
	if offsets.size()>1:
		# The probe table would cover anchor-RIGHT and anchor; really walk to a free nearby cell outside that span first,
		# otherwise the "someone is standing there" rule answers before the overlap rule this probe is about.
		var probe:=anchor-Vector2i.RIGHT
		var span:=[probe,anchor]
		# Nearest reachable standing tile within 2.5 tiles of the probe and outside the span (BFS over can_stand).
		var path:=route(probe,2.5,func(t:Vector2i)->bool:return not (t in span))
		if not expect(not path.is_empty(),"%s: a reachable cell beside the overlap probe exists"%kind):return
		for index in range(1,path.size()):
			var direction:=Vector2(path[index]-path[index-1])
			for step in range(4):world.move_player(tok,direction,0.25/3.6)
			walking+=1
			if not expect(Vector2(person().x,person().y).distance_to(Vector2(path[index])+Vector2(0.5,0.5))<=0.001,"movement followed a passable route"):return
		var me:=Vector2i(floori(float(person().x)),floori(float(person().y)))
		expect(not (me in span),"%s: player stands outside the overlap probe span (at %s)"%[kind,str(me)])
		inn_refuse("build",probe,World.INDUSTRY.ROUNDED_TABLE,INN_WHOLE,"%s: overlapping two-cell probe"%kind,false)

# ---------------------------------------------------------------- final assertions (on the reloaded stage-3 world)

func inn_final() -> void:
	if failed:return
	var record_person:Dictionary=person()
	for kind in INN_COLLECTION:
		expect(placed.has(kind),"collection id %s was placed"%kind)
		if not placed.has(kind):continue
		var layer:=inn_layer_of(kind)   # REV2: one generic layer lookup (ground for spring_pebble_path)
		var record:Dictionary=world.state[layer].get(World.key(placed[kind]),{})
		expect(str(record.get("type",""))==kind and str(record.get("owner",""))==tok,"%s survives the final reload at %s (%s layer)"%[kind,str(placed[kind]),layer])
	expect(InnGoals.done(record_person,"nuannuan").has(1) and InnGoals.done(record_person,"nuannuan").has(2),"暖暖 goals 1 and 2 survive the final reload")
	expect(world.state.get(Springs.BATH_KEY,false)==true and int(record_person.get(Springs.CRACK_KEY,0))==Springs.CRACK_MASK,"public bath repaired and all cracks recorded after reload")
	expect_same(world.state.objects[World.key(placed["inn_welcome_sign"])].get("welcome",[]),INN_SIGN_TEXT,"welcome text survives the reload")
	expect_same(world.state.objects[World.key(placed["inn_luggage_rack"])].items,{"fiber":1,"wood":1},"luggage display survives the reload")
	for kind in inn_shared:
		var layer:Dictionary=world.state[inn_layer_of(kind)]   # REV2: floor/stone_floor ground, roof roofs, rest objects
		expect(str(layer.get(World.key(inn_shared[kind]),{}).get("type",""))==kind,"shared piece %s survives the reload"%kind)
	expect(world.state.picnic==true and world.state.get("board",false)==true,"picnic and board preserved")
	print("EARNED_INN final verified %d inn ids after the stage-3 checkpoint reload"%INN_COLLECTION.size())
