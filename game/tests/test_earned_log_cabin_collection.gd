extends "res://tests/test_earned_coast_collection.gd"
## T069 earned acquisition gate: the 原木小屋 (log cabin) furniture style, end to end.
## CANDIDATE: written statically, NEVER EXECUTED (see findings.md). Install target:
## game/tests/test_earned_log_cabin_collection.gd (extends the canonical coast journey).
##
## PROGRAM VERIFICATION WITH AN ACCELERATED IN-PROCESS CLOCK, NOT HUMAN PACING.
## One fresh single-player World with the default new-player backpack (world.gd:807). Everything
## goes through World.act (after walking cell by cell with World.move_player, inherited walk_to)
## and World.step(dt,true). NOTHING here writes state, inventory, coins, flags, goals, objects,
## crops, forest, position or world time. Reused unmodified parent journeys supply real prerequisites:
##   chapter_one()   (test_flower_journey)  board repaired, 渡口野餐
##   tea_route()     (test_flower_journey)  tea comparison = the only door to 田尾 (風鈴香草)
##   phase_workshop / phase_copper / phase_loom (test_earned_coast_collection) bench, sawmill, kiln,
##                   planks, charcoal, stone workbench, smelter, copper ingots, loom
##
## Pieces (build_folio.gd:32-37 LOG_CABIN_COLLECTION, order kept in LG_COLLECTION):
##   cedar bed, rounded table, wood chair, master bench (GATED: 阿榆 goal 2), cotton sofa, tool board
##   (wall fixture), grid bookcase, forest wardrobe, lamp, braided rug, table vase (crafted, put on
##   the rounded table), home sign (wall fixture).
##
## STAGES. The journey is three stages. Each stage ends with World.save() into a checkpoint file plus
## a provenance record (sha256 of the file, action counts, placed cells, inventory, coins, world time).
## The next stage loads that file through World.load_world, recomputes the sha256, and asserts every
## recorded fact against the LOADED world before continuing (lg_load). Nothing is rebuilt by hand.
##   default (no arg)  : stages 1..3 in one process; checkpoints live beside the temp save and are
##                       removed at the end. This is the mode the runner executes (120 s limit).
##   -- --stage=N      : run only stage N (N=1,2,3) in this process. Checkpoints live under user://
##                       (APPDATA must be an isolated directory shared by the three runs).

const LgGoals=World.RESIDENT_GOALS
const LgBond=World.RESIDENT_BOND
const LgFlower=preload("res://scripts/flower_nursery.gd")
const LgTea=preload("res://scripts/tea_ceramics.gd")
const LG_AROUND:="這格有東西，請選空地"
const LG_MASTER_LOCK:="先完成阿榆的長椅修繕關係事件，再回家園建造。"
const LG_BED_LOCK:="先放置委託需要的家具（必須是你放的）"
const LG_SAPLINGS:=6
const LG_HARDWOOD_NEED:=9     # goal 2 (4) + master bench (4) + woodwork_parts (1)
const LG_COLLECTION:=[
	World.INDUSTRY.CEDAR_BED, World.INDUSTRY.ROUNDED_TABLE, World.INDUSTRY.WOOD_CHAIR,
	World.RESIDENT_GOALS.MASTER_BENCH, World.RESIDENT_GOALS.COTTON_SOFA, World.WALL_FIXTURES.TOOL_BOARD,
	World.INDUSTRY.GRID_BOOKCASE, World.RESIDENT_GOALS.FOREST_WARDROBE, "lamp",
	World.INDUSTRY.BRAIDED_RUG, World.INDUSTRY.TABLE_VASE, World.WALL_FIXTURES.HOME_SIGN,
]
const LG_SIGN_TEXT:=["林間小屋","歡迎回家","慢慢坐"]

var lg_dir:=""
var lg_only:=0
var lg_bench_site:=NONE
var lg_stage_ms:={}
var lg_stage_actions:={}
var lg_start:={}

func lg_requested() -> int:
	for arg in OS.get_cmdline_user_args():
		if str(arg).begins_with("--stage="):
			return int(str(arg).substr(8))
	return 0

func finish() -> void:
	print("EARNED_LOG stats label=\"%s\" only_stage=%d actions=%d walk_tiles=%d world_seconds_simulated=%.1f total_world_seconds=%.1f trees_cut=%d rocks_hit=%d grass_hit=%d cotton_rounds=%d seeds_bought=%d cotton_sold=%d stage_ms=%s stage_actions=%s placed=%s runtime_ms=%d"%[LABEL,lg_only,actions,walking,sim_seconds,float(world.state.get("time",0.0)),trees_cut,rocks_hit,grass_hit,cotton_rounds,seeds_bought,cotton_sold,JSON.stringify(lg_stage_ms),JSON.stringify(lg_stage_actions),JSON.stringify(placed),Time.get_ticks_msec()-started_ms])
	print("EARNED_LOG_TESTS checks=%d failures=%d"%[checks,failures])
	quit(1 if failures>0 or checks==0 else 0)

func expect(condition:bool,message:String) -> bool:
	checks+=1
	if not condition:
		failures+=1
		failed=true
		push_error("EARNED_LOG FAIL: "+message)
		print("EARNED_LOG FAIL: "+message)
	return condition

# ---------------------------------------------------------------- cost bookkeeping

## Cloth for the three cloth pieces only (overrides the coast total; used by the inherited phase_loom).
func cotton_total_needed() -> int:
	var cloth:=0
	for kind in [LgGoals.COTTON_SOFA,LgGoals.FOREST_WARDROBE,World.INDUSTRY.BRAIDED_RUG]:
		cloth+=int(World.BUILD[kind].get("cotton_cloth",0))
	return cloth

## Footprint offsets of a placed piece as the plain `build` action places it.
## world.gd:6681 builds these kinds vertically, so their second cell is below the anchor.
func lg_build_vertical(kind:String) -> bool:
	return kind in [World.INDUSTRY.INN_BED,World.INDUSTRY.BEACH_CHAIR,World.INDUSTRY.BAMBOO_LOUNGER,World.INDUSTRY.GRID_BOOKCASE,World.INDUSTRY.CEDAR_BED]
func lg_cells(kind:String) -> Array:
	if kind in LgGoals.DOUBLE_BENCHES:return [Vector2i.ZERO,Vector2i.RIGHT]
	if kind in World.INDUSTRY.TWO_CELL_STATIONS or kind in World.INDUSTRY.FIXED_SQUARE_STATIONS:return World.INDUSTRY.station_cells(kind,lg_build_vertical(kind))
	return [Vector2i.ZERO]

func lg_cell_of(value:Variant) -> Vector2i:
	if value is Array and value.size()==2:return Vector2i(int(value[0]),int(value[1]))
	return NONE

# ---------------------------------------------------------------- checkpoints

func lg_ckpt_path(stage:int) -> String:
	return lg_dir.path_join("log-cabin-s%d.json"%stage)

func lg_prepare() -> bool:
	lg_only=lg_requested()
	if lg_only<0 or lg_only>3:
		return expect(false,"--stage must be 1, 2 or 3 (got %d)"%lg_only)
	if lg_only==0:
		lg_dir=save_path+".ckpt"
	else:
		var appdata:=OS.get_environment("APPDATA").replace("\\","/").to_lower()
		lg_dir=ProjectSettings.globalize_path("user://log-cabin-ckpt")
		if not expect(not appdata.is_empty() and lg_dir.replace("\\","/").to_lower().begins_with(appdata),"user:// checkpoints must resolve under an isolated APPDATA (%s)"%lg_dir):return false
	DirAccess.make_dir_recursive_absolute(lg_dir)
	if not expect(DirAccess.dir_exists_absolute(lg_dir),"checkpoint directory exists: "+lg_dir):return false
	if lg_only<=1:
		return expect(not FileAccess.file_exists(lg_ckpt_path(1)),"stage 1 starts without a stale checkpoint")
	return true

func lg_cleanup() -> void:
	if lg_only!=0:return
	for stage in range(1,4):
		for suffix in ["",".prov.json",".bak",".tmp",".bak.staged"]:
			var f:String=lg_ckpt_path(stage)+suffix
			if FileAccess.file_exists(f):DirAccess.remove_absolute(f)
	DirAccess.remove_absolute(lg_dir)

## Save through the game's real save path, then record the provenance of the file just written.
func lg_checkpoint(stage:int) -> void:
	if failed:return
	var path:=lg_ckpt_path(stage)
	world.save_path=path
	if not expect(world.save(),"stage %d checkpoint saved through World.save (%s)"%[stage,world.save_error]):return
	var objects:={}
	var cells:={}
	for kind in placed:
		var c:Vector2i=placed[kind]
		cells[kind]=[c.x,c.y]
		objects[kind]=world.state.objects[World.key(c)].duplicate(true)
	var saplings:Array=[]
	# Planted trees the player has since felled for hardwood are gone from the forest layer; record only the live ones.
	for c in sapling_cells:
		if world.state.forest.has(World.key(c)):saplings.append([c.x,c.y])
	var plots:Array=[]
	for c in plot_cells:plots.append([c.x,c.y])
	var prov:={
		"stage":stage,"sha256":FileAccess.get_sha256(path),"actions":actions,"walking":walking,
		"counters":{"hits":hits,"trees_cut":trees_cut,"rocks_hit":rocks_hit,"grass_hit":grass_hit,"cotton_rounds":cotton_rounds,"seeds_bought":seeds_bought,"cotton_sold":cotton_sold,"sim_seconds":sim_seconds},
		"time":float(world.state.time),"coins":int(person().coins),"inventory":bag().duplicate(true),
		"placed":cells,"objects":objects,"saplings":saplings,"plots":plots,
		"bond_goals":person().get("bond_goals",{}).duplicate(true),"bonds":person().get("bonds",{}).duplicate(true),
		"stories":person().get("stories",{}).duplicate(true),
		"bench_site":[lg_bench_site.x,lg_bench_site.y],
		"object_count":world.state.objects.size(),"stage_actions":lg_stage_actions.duplicate(true)}
	var file:=FileAccess.open(path+".prov.json",FileAccess.WRITE)
	if not expect(file!=null,"provenance record opens for writing"):return
	file.store_string(JSON.stringify(prov))
	file.close()
	print("EARNED_LOG checkpoint stage=%d sha256=%s actions=%d placed=%d"%[stage,str(prov.sha256),actions,placed.size()])

## Load the checkpoint written by `stage` into a NEW World and assert the recorded provenance against it.
func lg_load(stage:int) -> void:
	if failed:return
	var path:=lg_ckpt_path(stage)
	var prov_path:=path+".prov.json"
	if not expect(FileAccess.file_exists(path) and FileAccess.file_exists(prov_path),"stage %d checkpoint and provenance exist (%s)"%[stage,path]):return
	var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(prov_path))
	if not expect(parsed is Dictionary and int(parsed.get("stage",-1))==stage,"provenance record names stage %d"%stage):return
	var prov:Dictionary=parsed
	expect(FileAccess.get_sha256(path)==str(prov.sha256),"checkpoint sha256 equals the hash recorded by stage %d"%stage)
	if failed:return
	var reopened:=World.new()
	if not expect(reopened.load_world(path) and not reopened.recovered_from_backup,"stage %d checkpoint loads through SaveSchema"%stage):return
	reopened.add_player(tok,"Log A")
	world=reopened
	world.save_path=lg_ckpt_path(stage+1)
	expect(int(prov.object_count)==world.state.objects.size(),"loaded object count equals the recorded %d"%int(prov.object_count))
	expect_same(bag(),prov.inventory,"stage %d inventory equals the recorded one"%stage)
	expect(int(person().coins)==int(prov.coins),"stage %d coins equal the recorded %d"%[stage,int(prov.coins)])
	expect(is_equal_approx(float(world.state.time),float(prov.time)),"stage %d world time equals the recorded %.1f"%[stage,float(prov.time)])
	expect_same(person().get("bond_goals",{}),prov.bond_goals,"stage %d resident goals equal the recorded ones"%stage)
	expect_same(person().get("bonds",{}),prov.bonds,"stage %d bonds equal the recorded ones"%stage)
	expect_same(person().get("stories",{}),prov.stories,"stage %d stories equal the recorded ones"%stage)
	placed={}
	reserved={}
	for kind in prov.placed:
		var c:=lg_cell_of(prov.placed[kind])
		placed[kind]=c
		var record:Dictionary=world.state.objects.get(World.key(c),{})
		expect(str(record.get("type",""))==kind and str(record.get("owner",""))==tok,"%s survives the stage %d checkpoint at %s"%[kind,stage,str(c)])
		expect_same(record,prov.objects[kind],"%s record equals the recorded one after JSON canonicalisation"%kind)
		for dy in range(-1,3):
			for dx in range(-1,4):reserved[World.key(c+Vector2i(dx,dy))]=true
	sapling_cells.clear()
	for value in prov.saplings:
		var c:=lg_cell_of(value)
		sapling_cells.append(c)
		expect(world.state.forest.has(World.key(c)),"planted tree at %s survives the checkpoint"%str(c))
		reserved[World.key(c)]=true
	plot_cells.clear()
	for value in prov.plots:
		var c:=lg_cell_of(value)
		plot_cells.append(c)
		expect(world.state.crops.has(World.key(c)) and str(world.state.crops[World.key(c)].get("owner",""))==tok,"cotton plot %s survives the checkpoint"%str(c))
		reserved[World.key(c)]=true
	lg_bench_site=lg_cell_of(prov.bench_site)
	bench=placed.get("bench",NONE)
	sawmill=placed.get("sawmill",NONE)
	kiln=placed.get("charcoal_kiln",NONE)
	smelter=placed.get("small_smelter",NONE)
	loom=placed.get("loom",NONE)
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
	lg_stage_actions=prov.stage_actions.duplicate(true)
	print("EARNED_LOG resumed from stage %d checkpoint: %d placed kinds, %d actions, world s %.0f"%[stage,placed.size(),actions,float(world.state.time)])

# ---------------------------------------------------------------- journey

func run() -> void:
	started_ms=Time.get_ticks_msec()
	tok=TOKEN_A
	if not lg_prepare():return
	var first:=1 if lg_only==0 else lg_only
	var last:=3 if lg_only==0 else lg_only
	for stage in range(first,last+1):
		if failed:break
		var t0:=Time.get_ticks_msec()
		if stage==1:
			lg_begin_fresh()
		elif lg_only!=0:
			lg_load(stage-1)
		if failed:break
		print("EARNED_LOG stage %d begins (actions %d, world s %.0f, coins %d)"%[stage,actions,float(world.state.time),int(person().coins)])
		call("lg_stage_%d"%stage)
		lg_stage_actions[str(stage)]=actions
		lg_stage_ms[str(stage)]=Time.get_ticks_msec()-t0
		lg_checkpoint(stage)
		if failed:break
		if lg_only==0 or stage==3:lg_load(stage)
	if not failed and last==3:lg_final()
	lg_cleanup()

func lg_begin_fresh() -> void:
	world.add_player(TOKEN_A,"Log A")
	lg_start={"inventory":bag().duplicate(true),"coins":int(person().coins),"time":float(world.state.time),"objects":world.state.objects.size(),"crops":world.state.crops.size(),"players":world.state.players.size(),"picnic":world.state.picnic}
	print("EARNED_LOG start fixture (fresh world, no grants) = %s"%JSON.stringify(lg_start))
	expect(world.state.objects.is_empty() and not world.state.picnic and world.state.players.size()==1,"fresh world: no objects, no picnic, one player")
	expect(int(lg_start.coins)==120 and lg_start.inventory=={"wood":12,"stone":4,"fiber":10,"radish_seed":5,"lettuce_seed":3,"wheat_seed":3,"sapling":2},"default new-player backpack is exactly the world.gd:807 kit")
	expect(LG_COLLECTION.size()==12,"LOG_CABIN_COLLECTION mirror has 12 ids")
	for kind in LG_COLLECTION:
		var is_recipe:bool=World.BUILD.has(kind) or World.CRAFT.has(kind)
		expect(is_recipe,"a BUILD or CRAFT recipe exists for %s"%str(kind))
	expect(not LgGoals.done(person(),"aru").has(2) and int(person().stories.aru)==0,"fresh world: no 阿榆 progress")

# ---------------------------------------------------------------- stage 1: prerequisites, workshop, saplings, vase

func lg_stage_1() -> void:
	chapter_one()
	if failed:return
	expect(world.state.picnic==true,"picnic earned through chapter one")
	expect(world.state.get("board",false)==true,"board repaired through chapter one donations")
	tea_route()
	if failed:return
	phase_workshop()
	if failed:return
	lg_plant_saplings()
	lg_vase_chain()

func lg_plant_saplings() -> void:
	gather_until("sapling",LG_SAPLINGS,"tree")
	for i in LG_SAPLINGS:
		if failed:return
		var spot:=find_block(1,1,"sapling %d"%i)
		if spot==NONE:return
		act("plant_tree",spot)
		sapling_cells.append(spot)
		expect(world.state.forest.has(World.key(spot)) and not world.state.forest[World.key(spot)].mature,"sapling %d planted, not yet mature"%i)

## 桌邊花瓶 = clay 4 + chime_herb 1 (world.gd:262). Clay: tea_clay swaps (tea_ceramics.gd:167-174),
## chime herb: 田尾 starter seed after the tea comparison (flower_nursery.gd:42), planted and harvested.
func lg_vase_chain() -> void:
	var recipe:Dictionary=World.CRAFT[World.INDUSTRY.TABLE_VASE].ingredients
	var clay_need:=int(recipe.clay)
	want("stone",clay_need*2)
	refuse("buy",RECEIVER,"chime_herb",World.FLOWER_HOME_SEED_MSG)
	act("flower_letter",LgFlower.RECEIVER_HOME)
	travel(FERRY,LgTea.YINGGE)
	var clay0:=held("clay")
	for i in clay_need:
		act("tea_clay",LgTea.CLAY)
		expect(held("clay")==clay0+i+1,"clay swap %d gives one clay (%d held)"%[i+1,held("clay")])
		advance(LgTea.COOLDOWN+0.5)
	travel(World.TRANSIT.points(LgTea.YINGGE).transfer.cell,LgFlower.REGION)
	act("flower_intro",LgFlower.FARMER)
	expect(held("chime_herb_seed")>=1,"starter chime-herb seed granted by the 田尾 intro (%d)"%held("chime_herb_seed"))
	var bed:Vector2i=LgFlower.NURSERY_BEDS.position
	act("hoe",bed)
	act("seed",bed,"chime_herb")
	grow([bed])
	act("harvest",bed)
	expect(held("chime_herb")>=int(recipe.chime_herb),"harvested chime herb %d >= %d"%[held("chime_herb"),int(recipe.chime_herb)])
	travel(LgFlower.TRANSFER,"home")
	craft(World.INDUSTRY.TABLE_VASE)

# ---------------------------------------------------------------- stage 2: 阿榆 route, wood pieces, hardwood, master bench

func lg_stage_2() -> void:
	lg_aru_to_stage_two()
	lg_wood_pieces()
	lg_vase_on_table()
	lg_hardwood_goal_and_bench()

func lg_aru_to_stage_two() -> void:
	var aru:Vector2i=World.Village.NPCS.aru.cell
	expect(LgBond.stage(person(),"aru")==0,"no 阿榆 bond before the first visit")
	refuse(LgGoals.ACTION,aru,"aru:1::","和%s的關係到「%s」之後，才能一起做這件事。"%[LgBond.name_of("aru"),LgBond.stage_name(1)])
	refuse("quest",aru,"aru:0",LG_BED_LOCK)
	# 阿榆's own-bed requirement is the plain "bed" piece (resident_goals.gd:706-711), not the cedar bed.
	var bed_cell:=site("阿榆's bed")
	build_piece("bed",bed_cell,"阿榆's own bed")
	var quest0:Dictionary=World.Village.QUESTS.aru[0]
	want("wood",int(quest0.items.wood))
	var coins:=int(person().coins)
	act("quest",aru,"aru:0")
	expect(int(person().stories.aru)==1 and int(person().coins)==coins+int(quest0.coins),"quest 0 paid %d coins and advanced the story"%int(quest0.coins))
	act("resident_talk",aru,"aru")
	expect(LgBond.stage(person(),"aru")>=1,"阿榆 known after quest + talk (stage %d)"%LgBond.stage(person(),"aru"))
	var goal1:Dictionary=LgGoals.goal("aru",1)
	want("wood",int(goal1.items.wood))
	act(LgGoals.ACTION,aru,"aru:1::")
	expect(LgGoals.done(person(),"aru").has(1),"goal 1 〈%s〉 done through the real action"%str(goal1.title))
	refuse(LgGoals.ACTION,aru,"aru:1::","〈%s〉已經一起完成了，手帳可以重看。"%str(goal1.title))
	var quest1:Dictionary=World.Village.QUESTS.aru[1]
	want("wood",int(quest1.items.wood))
	want("stone",int(quest1.items.stone))
	act("quest",aru,"aru:1")
	expect(int(person().stories.aru)==2 and LgBond.stage(person(),"aru")>=2,"quest 1 done: bond stage %d"%LgBond.stage(person(),"aru"))
	# The master bench gate is goal 2 (world.gd:7070), not the quest: refused now, materials in hand but no hardwood.
	lg_bench_site=site("master bench")
	want("wood",int(World.BUILD[LgGoals.MASTER_BENCH].wood))
	var before_bag:=bag().duplicate(true)
	refuse("build",lg_bench_site,LgGoals.MASTER_BENCH,LG_MASTER_LOCK)
	expect_same(bag(),before_bag,"refused master bench consumed nothing")
	expect(not world.state.objects.has(World.key(lg_bench_site)),"refused master bench placed nothing")
	expect(not LgGoals.done(person(),"aru").has(2),"阿榆 goal 2 not done before the hardwood")
	refuse(LgGoals.ACTION,aru,"aru:2::012","還差%s %d／%d。"%[str(World.NAMES.get("hardwood","hardwood")),held("hardwood"),int(LgGoals.goal("aru",2).items.hardwood)])

func lg_wood_pieces() -> void:
	for kind in ["lamp",World.INDUSTRY.WOOD_CHAIR,World.INDUSTRY.ROUNDED_TABLE,World.INDUSTRY.GRID_BOOKCASE,World.INDUSTRY.CEDAR_BED]:
		if failed:return
		var cell:=site(kind)
		if cell==NONE:return
		build_piece(kind,cell,kind)
		lg_collision(kind)
	lg_hang_home_sign()

func lg_hang_home_sign() -> void:
	var block:=find_block(3,3,"home sign wall")
	if failed:return
	var hook:=block+Vector2i(1,2)
	var wall_cell:=hook+Vector2i.UP
	refuse("build",hook,Fixtures.HOME_SIGN,Fixtures.SUPPORT_MESSAGE)
	expect(not world.state.objects.has(World.key(hook)),"unsupported home sign placed nothing")
	want("wood",int(World.BUILD.wall.wood))
	act("build",wall_cell,"wall")
	expect(str(world.state.objects.get(World.key(wall_cell),{}).get("type",""))=="wall","own wall stands north of the sign hook")
	build_piece(Fixtures.HOME_SIGN,hook,"home sign")
	expect(str(world.state.objects[World.key(hook)].get("author",""))==str(person().name),"home sign records its builder as author (world.gd:7212)")
	act(World.WELCOME_SIGN.WRITE,hook,JSON.stringify(LG_SIGN_TEXT))
	expect_same(world.state.objects[World.key(hook)].get("welcome",[]),LG_SIGN_TEXT,"home sign carries the written name and welcome lines")
	lg_collision(Fixtures.HOME_SIGN)

func lg_vase_on_table() -> void:
	if failed:return
	var table:Vector2i=placed[World.INDUSTRY.ROUNDED_TABLE]
	expect(held(World.INDUSTRY.TABLE_VASE)==1,"crafted vase is in the backpack")
	act(World.INDUSTRY.SHELL_PUT,table,World.INDUSTRY.TABLE_VASE)
	expect(world.state.objects[World.key(table)].items=={World.INDUSTRY.TABLE_VASE:1},"vase stands on the rounded table (tabletop item, no placed object of its own)")
	expect(held(World.INDUSTRY.TABLE_VASE)==0,"vase left the backpack")

func lg_hardwood_goal_and_bench() -> void:
	if failed:return
	var aru:Vector2i=World.Village.NPCS.aru.cell
	var guard:=0
	# A sapling inside a later building block can be cleared by the player's own axe work; only live trees are waited on,
	# and the hardwood >= LG_HARDWOOD_NEED expectation below still has to be met by the surviving trees.
	var live_cells:Array[Vector2i]=[]
	for c in sapling_cells:
		if world.state.forest.has(World.key(c)):live_cells.append(c)
		else:print("EARNED_LOG note planted tree at %s was cleared earlier by the player's own site clearing"%str(c))
	sapling_cells=live_cells
	while not failed and sapling_cells.any(func(c:Vector2i)->bool:return not world.state.forest.get(World.key(c),{}).get("mature",false)):
		guard+=1
		if not expect(guard<=20,"planted trees matured within %d world seconds"%(20*60)):return
		advance(60.0)
	for c in sapling_cells:
		if held("hardwood")>=LG_HARDWOOD_NEED:break
		expect(world.state.forest.has(World.key(c)) and world.state.forest[World.key(c)].mature,"planted tree at %s matured"%str(c))
		var before:=held("hardwood")
		for i in 3:act("axe",c)
		expect(held("hardwood")-before==World.HARDWOOD_YIELD,"felling the mature tree at %s gave %d hardwood"%[str(c),World.HARDWOOD_YIELD])
	expect(held("hardwood")>=LG_HARDWOOD_NEED,"hardwood %d >= %d"%[held("hardwood"),LG_HARDWOOD_NEED])
	act(LgGoals.ACTION,aru,"aru:2::012")
	expect(LgGoals.done(person(),"aru").has(2),"goal 2 〈%s〉 done through the real action: master bench unlocked"%str(LgGoals.goal("aru",2).title))
	build_piece(LgGoals.MASTER_BENCH,lg_bench_site,"master bench")
	expect(world.state.objects.get(World.key(lg_bench_site+Vector2i.RIGHT),{}).get("bench_end",false)==true,"master bench writes its second half (bench_end)")
	lg_collision(LgGoals.MASTER_BENCH)

# ---------------------------------------------------------------- stage 3: copper, tool board, cotton, cloth pieces

func lg_stage_3() -> void:
	expect(held("copper_ingot")==0,"no copper ingots before the smelter chain")
	phase_copper()
	if failed:return
	lg_tool_board()
	lg_cotton()
	phase_loom()
	if failed:return
	for kind in [LgGoals.COTTON_SOFA,LgGoals.FOREST_WARDROBE,World.INDUSTRY.BRAIDED_RUG]:
		if failed:return
		var cell:=site(kind)
		if cell==NONE:return
		build_piece(kind,cell,kind)
		lg_collision(kind)

func lg_tool_board() -> void:
	var anchor:=site("tool board")
	if failed:return
	refuse("build",anchor,Fixtures.TOOL_BOARD,Fixtures.TOOL_BOARD_SUPPORT)
	expect(not world.state.objects.has(World.key(anchor)),"unsupported tool board placed nothing")
	for dx in 2:
		want("wood",int(World.BUILD.wall.wood))
		act("build",anchor+Vector2i(dx,-1),"wall")
		expect(str(world.state.objects.get(World.key(anchor+Vector2i(dx,-1)),{}).get("type",""))=="wall","wall segment %d stands north of the board"%dx)
	build_piece(Fixtures.TOOL_BOARD,anchor,"tool board")
	act(Fixtures.TOOL_BOARD_WRITE,anchor,"0:axe")
	act(Fixtures.TOOL_BOARD_WRITE,anchor+Vector2i.RIGHT,"1:fish")
	expect_same(world.state.objects[World.key(anchor)].get(Fixtures.TOOL_BOARD_FIELD,[]),["axe","fish"],"tool board shows the two chosen tools")
	lg_collision(Fixtures.TOOL_BOARD)

## Cotton farming with a season wait before every round (the coast version asserts in-season without waiting).
func lg_wait_season(cell:Vector2i) -> void:
	var guard:=0
	while not failed and not (World.crop_grows_in_season("cotton","home",cell,float(world.state.time)) and World.crop_grows_in_season("cotton","home",cell,float(world.state.time)+900.0)):
		guard+=1
		if not expect(guard<=400,"cotton never came into season"):return
		advance(240.0)

func lg_cotton() -> void:
	var cloth:=cotton_total_needed()
	var cotton_needed:=cloth*int(World.INDUSTRY.PROCESS.cotton_cloth.ingredients.cotton)
	print("EARNED_LOG cloth %d -> cotton %d, coins now %d"%[cloth,cotton_needed,int(person().coins)])
	var block:=find_block(5,PLOT_COUNT/5,"cotton plots")
	if failed:return
	for i in PLOT_COUNT:plot_cells.append(block+Vector2i(i%5,i/5))
	for c in plot_cells:act("hoe",c)
	var guard:=0
	while held("cotton")<cotton_needed and guard<14 and not failed:
		guard+=1
		cotton_rounds+=1
		lg_wait_season(plot_cells[0])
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
		print("EARNED_LOG cotton round %d planted %d cotton %d coins %d"%[cotton_rounds,planted.size(),held("cotton"),int(person().coins)])
		if held("cotton")>=cotton_needed:break
		var full_cost:=PLOT_COUNT*int(World.CROPS.cotton.seed_price)
		if int(person().coins)<full_cost and held("cotton")>0:
			var before:=int(person().coins)
			cotton_sold+=held("cotton")
			act("sell",RECEIVER,"cotton")
			expect(int(person().coins)>before,"sold the harvest to fund the next planting")
	expect(held("cotton")>=cotton_needed,"cotton %d >= %d"%[held("cotton"),cotton_needed])

# ---------------------------------------------------------------- per-piece placement / collision

## Every footprint cell carries the piece record, solid kinds block walking (World.UNDO_SOLID), the rug stays
## walkable, a lamp probe on any footprint cell is refused with the exact occupied-cell message, and a
## two-cell probe overlapping the footprint is refused.
func lg_collision(kind:String) -> void:
	if failed or not placed.has(kind):return
	var anchor:Vector2i=placed[kind]
	var offsets:Array=lg_cells(kind)
	for offset in offsets:
		var c:Vector2i=anchor+offset
		var record:Dictionary=world.state.objects.get(World.key(c),{})
		expect(str(record.get("type",""))==kind and str(record.get("owner",""))==tok,"%s: footprint cell %s carries the piece record"%[kind,str(c)])
		if kind in World.UNDO_SOLID:expect(world.blocked(c),"%s: footprint cell %s blocks walking"%[kind,str(c)])
		if kind==World.INDUSTRY.BRAIDED_RUG:expect(not world.blocked(c),"rug cell %s stays walkable"%str(c))
		refuse("build",c,"lamp",LG_AROUND)
	if offsets.size()>1 and kind!=Fixtures.TOOL_BOARD:
		refuse_check("build",anchor-Vector2i.RIGHT,World.INDUSTRY.ROUNDED_TABLE,"整件家具的占地都需要留空。","%s: overlapping two-cell probe"%kind)

# ---------------------------------------------------------------- final assertions (read-only, on the reloaded world)

func lg_final() -> void:
	if failed:return
	var person_record:Dictionary=person()
	for kind in LG_COLLECTION:
		if kind==World.INDUSTRY.TABLE_VASE:continue
		expect(placed.has(kind),"collection id %s was placed"%str(kind))
		if not placed.has(kind):continue
		var record:Dictionary=world.state.objects.get(World.key(placed[kind]),{})
		expect(str(record.get("type",""))==kind and str(record.get("owner",""))==tok,"%s survives the final reload at %s"%[str(kind),str(placed[kind])])
	var table:Dictionary=world.state.objects.get(World.key(placed.get(World.INDUSTRY.ROUNDED_TABLE,NONE)),{})
	expect(table.get("items",{})=={World.INDUSTRY.TABLE_VASE:1},"vase survives the final reload on the rounded table")
	expect(LgGoals.done(person_record,"aru").has(1) and LgGoals.done(person_record,"aru").has(2),"阿榆 goals 1 and 2 survive the final reload")
	expect(World.Village.unlocked(person_record,LgGoals.COTTON_SOFA) and World.Village.unlocked(person_record,LgGoals.FOREST_WARDROBE),"sofa and wardrobe have no earned gate in Village.unlocked (village.gd:65-71)")
	expect(world.state.picnic==true and world.state.get("board",false)==true,"picnic and board preserved")
	print("EARNED_LOG final verified %d log cabin ids (vase on table) after the stage-3 checkpoint reload"%LG_COLLECTION.size())
