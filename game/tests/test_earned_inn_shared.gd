extends "res://tests/test_earned_inn_collection.gd"
## T069 shared-piece additions on top of the (REV2, layer-correct) inn route: C05 roof, C09 stone_floor, C12 kitchen_stove,
## C15 jam_pot, C16 clay_kiln, C19 seed_maker, C21 sprinkler. UNCOMPILED / UNEXECUTED static candidate.
## Install target: game/tests/test_earned_inn_shared.gd (after the REV2 inn candidate is installed as test_earned_inn_collection.gd).
##
## EARNED ONLY: every extra material is acquired through World.act exactly like the inn route does (clay swaps at 鶯歌 via the
## inherited inn_clay_chain with an overridden total; copper ore by picking World.COPPER_CELL with a crafted reinforced_pick;
## ingots from a smelter batch; stone/wood/fiber by gathering; woodwork_parts at the bench; charcoal at the kiln). NO writes to
## inventory/coins/flags/goals/objects/position. Time moves only through advance() == world.step(dt,true) (accelerated in-process
## clock, program verification, not human pacing).
##
## C15 jam_pot PRODUCTION (JAM revision): strawberry seeds (70 coins) and sugar_beet seeds (30 coins) are bought at 小栗's stall
## (world.gd:6436-6446), each crop is grown in ITS season through the inherited inn_farm()/inn_wait_season() (world.gd:336-348, 1825),
## beets are cooked into sugar at the chapter-one stove (RECIPES.sugar, world.gd:553), then the placed jam_pot runs strawberry_jam
## (industry.gd:669). Whichever crop's season comes first is grown first. Extra world time is only world.step via advance().
##
## act.ok alone is never the proof: every piece is checked in ITS layer (roofs / ground / objects), owner, other-layer absence,
## footprint cells, blocked()/walkable per World.UNDO_SOLID, debit, a USE/effect where the source makes one reachable, and the
## stage-3 JSON checkpoint reload (inn_checkpoint/inn_load, now layer-aware through the REV2 inn_layer_of()).

const SH_CHAPTER_SPRINKLER:=Vector2i(43,34)   # test_flower_journey.gd:277 builds it from the starter kit
const SH_NO_FLOOR:="先鋪地板，再蓋上屋頂"      # world.gd:7172
const SH_ROOF_TAKEN:="這裡已經有屋頂"          # world.gd:7171
const SH_PAVED:="這裡已經鋪好了"              # world.gd:7188
const SH_KINDS:=["roof","stone_floor",World.INDUSTRY.KITCHEN_STOVE,"clay_kiln","jam_pot","seed_maker","sprinkler"]
const SH_FUND_SALES:=["cotton","wheat","lettuce"]   # spare crops the inn route may still hold; radish is kept for the seed maker / sprinkler

var sh_info:={}              # kind -> {"layer":String,"cell":Vector2i}
var sh_probe_stone_floor:=NONE
var sh_jam_record:={}        # jam_pot object record right after the claim (JSON-compared after the stage-3 reload)
var sh_jam_after:={}         # strawberry / sugar / strawberry_jam counts right after the claim
var sh_jam_waited:=0.0       # world seconds spent waiting for crop seasons (labelled, via advance)

# ---------------------------------------------------------------- extra-material bookkeeping (all read from World tables)

func sh_clay_extra() -> int:
	return int(World.BUILD[World.INDUSTRY.KITCHEN_STOVE].clay)+int(World.BUILD.clay_kiln.clay)+int(World.BUILD.jam_pot.clay)+int(World.INDUSTRY.PROCESS.fired_brick.ingredients.clay)

func sh_ingots() -> int:
	return int(World.BUILD.jam_pot.copper_ingot)+int(World.BUILD.seed_maker.copper_ingot)+int(World.BUILD.sprinkler.copper_ingot)

func sh_batches() -> int:
	return ceili(float(sh_ingots())/float(World.INDUSTRY.PROCESS.copper_ingot.yield))

func sh_ore() -> int:
	return int(World.BUILD.small_smelter.copper_ore)+sh_batches()*int(World.INDUSTRY.PROCESS.copper_ingot.ingredients.copper_ore)

func sh_charcoal() -> int:
	var seed_recipe:Dictionary=World.processing_recipes("seed_maker").radish_seed
	return sh_batches()*int(World.INDUSTRY.PROCESS.copper_ingot.ingredients.charcoal)+int(World.INDUSTRY.PROCESS.fired_brick.ingredients.charcoal)+int(seed_recipe.ingredients.charcoal)

## Inn clay chain (stage 2) swaps for the extra clay too: stove 5 + kiln 10 + jam pot 10 + one fired_brick batch 3.
func inn_clay_total() -> int:
	return super.inn_clay_total()+sh_clay_extra()

## One more woodwork_parts craft (2 parts) for the seed maker needs one more hardwood (world.gd:296,369).
func inn_hardwood_total() -> int:
	return super.inn_hardwood_total()+int(World.CRAFT.woodwork_parts.ingredients.hardwood)

## Same search as the coast helper (test_earned_coast_collection.gd:100) but out to radius 45: the inn route plus the shared
## pieces exhaust the 25-ring around SEARCH_ORIGIN (run1: "no free 5x4 block for stone floor").
func find_block(w:int,h:int,label:String) -> Vector2i:
	for d in range(0,46):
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

# ---------------------------------------------------------------- hooks into the inn route

func inn_build_shared() -> void:
	super.inn_build_shared()
	if failed:return
	sh_stage()

func inn_final() -> void:
	super.inn_final()
	sh_final()

func sh_stage() -> void:
	sh_start_checks()
	if failed:return
	sh_roof()
	sh_stone_floor_refusal()
	sh_copper_chain()
	sh_stone_floor()
	sh_kitchen_stove()
	sh_clay_kiln()
	sh_jam_pot()
	sh_seed_maker()
	sh_sprinkler()
	sh_storage_and_door()   # C03/C06/C07 use: door open/close, chest and private chest deposit/withdraw (persisted through the stage-3 reload)
	sh_jam_production()   # last: it may move the world clock by many days (crop seasons); nothing after it depends on the season
	sh_chapter_sprinkler()

func sh_start_checks() -> void:
	expect(inn_shared.has("floor"),"the inn route left its wood floor tile (needed under the roof)")
	expect(held("clay")>=sh_clay_extra(),"clay left for the shared pieces: %d >= %d (inn_clay_total override)"%[held("clay"),sh_clay_extra()])
	expect(not World.STONE_WORKSHOP.has_station(world.state.objects),"no stone workbench exists yet (the inn route never builds one)")
	expect(held("copper_ingot")==0 and held("copper_ore")==0,"no copper in the backpack before the shared chain")
	expect(bench!=NONE and sawmill!=NONE and kiln!=NONE,"workbench, sawmill and charcoal kiln from phase_workshop are known")

# ---------------------------------------------------------------- layered build helper (roof / ground pieces)

func sh_build_layer(kind:String,cell:Vector2i,layer:String,label:String) -> bool:
	var cost:Dictionary=World.BUILD[kind]
	spend_cost(cost)   # gathers wood/stone/fiber only (coast helper); everything else must already be held
	if failed:return false
	for item in cost:
		if item=="name":continue
		if not expect(held(item)>=int(cost[item]),"%s: holding %d %s of %d needed before building"%[label,held(item),item,int(cost[item])]):return false
	stand_clear(cell)
	var before:=bag().duplicate(true)
	var result:=act("build",cell,kind)
	if failed:return false
	for item in cost:
		if item!="name":expect(int(before.get(item,0))-held(item)==int(cost[item]),"%s: %s debited exactly %d"%[label,item,int(cost[item])])
	var k:=World.key(cell)
	var record:Dictionary=world.state[layer].get(k,{})
	expect(str(record.get("type",""))==kind and str(record.get("owner",""))==tok,"%s: %s record stands in state.%s at %s, owned by me (%s)"%[label,kind,layer,str(cell),str(result.get("message",""))])
	for other in ["objects","ground","roofs"]:
		if other!=layer:expect(str(world.state[other].get(k,{}).get("type",""))!=kind,"%s: %s did NOT write state.%s"%[label,kind,other])
	expect(inn_layer_of(kind)==layer,"inn_layer_of(%s) is %s (blueprint_design.gd:44/47)"%[kind,layer])
	expect(not world.blocked(cell),"%s: the cell stays walkable (not in UNDO_SOLID, world.gd:801)"%label)
	sh_info[kind]={"layer":layer,"cell":cell}
	placed[kind]=cell
	inn_shared[kind]=cell
	return true

# ---------------------------------------------------------------- C05 roof (roofs layer, on the inn's own wood floor)

func sh_roof() -> void:
	var bare:=site("roof probe without floor")
	if bare==NONE:return
	refuse_check("build",bare,"roof",SH_NO_FLOOR,"roof refused on a tile with no floor (world.gd:7172)")
	expect(not world.state.roofs.has(World.key(bare)),"the refused roof placed nothing")
	var cell:Vector2i=inn_shared["floor"]
	expect(str(world.state.ground.get(World.key(cell),{}).get("type",""))=="floor","the inn wood floor is still there under the future roof")
	if not sh_build_layer("roof",cell,"roofs","C05 roof"):return
	expect(str(world.state.ground[World.key(cell)].get("type",""))=="floor","the wood floor under the roof is untouched (ground layer)")
	refuse_check("build",cell,"roof",SH_ROOF_TAKEN,"second roof on the same tile refused (world.gd:7171)")

# ---------------------------------------------------------------- C09 stone_floor (ground; needs the stone workbench, world.gd:7084)

func sh_stone_floor_refusal() -> void:
	sh_probe_stone_floor=site("stone floor")
	if sh_probe_stone_floor==NONE:return
	refuse_check("build",sh_probe_stone_floor,"stone_floor",World.STONE_WORKSHOP.STATION_MSG,"stone floor refused before any stone workbench (world.gd:7084, stone_workshop.gd:59)")
	expect(not world.state.ground.has(World.key(sh_probe_stone_floor)),"the refused stone floor placed nothing")

func sh_stone_floor() -> void:
	if sh_probe_stone_floor==NONE or failed:return
	expect(World.STONE_WORKSHOP.has_station(world.state.objects),"the stone workbench stands now (stone_workshop.gd:134)")
	if not sh_build_layer("stone_floor",sh_probe_stone_floor,"ground","C09 stone floor"):return
	refuse_check("build",sh_probe_stone_floor,"stone_floor",SH_PAVED,"second stone floor on the same tile refused (world.gd:7188)")

# ---------------------------------------------------------------- copper chain (mirrors greenhouse phase_metal; coast phase_copper hard-codes 6 ingots)

func sh_copper_chain() -> void:
	if failed:return
	craft("reinforced_pick")
	var goal:=sh_ore()
	var guard:=0
	while held("copper_ore")<goal and guard<200 and not failed:
		guard+=1
		var before:=held("copper_ore")
		act("pick",World.COPPER_CELL)
		expect(held("copper_ore")>before,"copper mining %d adds ore"%guard)
		if held("copper_ore")>=int(World.BUILD.small_smelter.copper_ore) and smelter==NONE:
			expect(world.state.get("board",false)==true,"board flag earned by chapter one gates the stone workbench (world.gd:7083)")
			build_piece(World.INDUSTRY.STONE_WORKBENCH,site("stone workbench"),"stone workbench")
			smelter=site("smelter")
			build_piece("small_smelter",smelter,"small smelter")
		advance(12.0)   # world.step: lets the mining node recover between picks (same as coast phase_copper)
	expect(held("copper_ore")>=goal,"ore %d >= %d"%[held("copper_ore"),goal])
	if failed:return
	var short:=sh_charcoal()-held("charcoal")
	if short>0:process(kiln,"charcoal",ceili(float(short)/float(World.INDUSTRY.PROCESS.charcoal.yield)))
	expect(held("charcoal")>=sh_charcoal(),"charcoal %d >= %d for ingots, one brick batch and one seed batch"%[held("charcoal"),sh_charcoal()])
	process(smelter,"copper_ingot",sh_batches())
	expect(held("copper_ingot")>=sh_ingots(),"copper ingots %d >= %d"%[held("copper_ingot"),sh_ingots()])

# ---------------------------------------------------------------- footprint (objects layer, multi-cell pieces)

func sh_footprint(kind:String) -> void:
	if failed or not placed.has(kind):return
	var anchor:Vector2i=placed[kind]
	var cells:Array=inn_cells(kind)
	var field:String=World.INDUSTRY.square_part_field(kind)
	var want_cells:=4 if kind in [World.INDUSTRY.KITCHEN_STOVE,"clay_kiln"] else 1
	expect(cells.size()==want_cells,"%s footprint is %d cell(s) (industry.gd FIXED_SQUARE_STATIONS %s)"%[kind,want_cells,str(kind in World.INDUSTRY.FIXED_SQUARE_STATIONS)])
	for index in cells.size():
		var record:Dictionary=world.state.objects.get(World.key(anchor+cells[index]),{})
		if cells.size()>1 and field!="":expect(int(record.get(field,-1))==index,"%s cell %d carries %s=%d"%[kind,index,field,index])
		expect(world.blocked(anchor+cells[index])==(kind in World.UNDO_SOLID),"%s cell %d blocked() equals membership in UNDO_SOLID"%[kind,index])

# ---------------------------------------------------------------- C12 kitchen_stove (2x2, solid) + USE: cook soup, claim it

func sh_kitchen_stove() -> void:
	if failed:return
	var kind:String=World.INDUSTRY.KITCHEN_STOVE
	var cell:=site("kitchen stove")
	if cell==NONE:return
	build_piece(kind,cell,"kitchen stove")
	inn_collision(kind)
	sh_footprint(kind)
	inn_shared[kind]=cell
	sh_info[kind]={"layer":"objects","cell":cell}
	var recipe:Dictionary=World.stove_recipes(kind).soup   # kitchen_stove.gd:42 D01: radish 2 -> 2 soup, 30 s
	inn_farm("radish",3,"radish for soup and seed maker")   # 3 radish: 2 soup + 1 seed (seed maker use below)
	if failed:return
	expect(held("radish")>=int(recipe.ingredients.radish)+1,"radish %d for soup + one seed batch"%held("radish"))
	var radish0:=held("radish")
	var soup0:=held("soup")
	act("cook",cell,"soup")
	advance(float(recipe.time))   # LABEL: world.step accelerated clock
	act("claim_cook",cell)
	expect(held("soup")==soup0+int(recipe.yield),"kitchen stove cooked soup: +%d (%d -> %d)"%[int(recipe.yield),soup0,held("soup")])
	expect(radish0-held("radish")==int(recipe.ingredients.radish),"soup debited exactly %d radish"%int(recipe.ingredients.radish))
	expect(World.cooking_idle(world.state.objects[World.key(cell)]),"the stove queue is idle after claiming (world.gd:2072)")

# ---------------------------------------------------------------- C16 clay_kiln (2x2, solid) + USE: fire one fired_brick batch

func sh_clay_kiln() -> void:
	if failed:return
	var cell:=site("clay kiln")
	if cell==NONE:return
	build_piece("clay_kiln",cell,"clay kiln")
	inn_collision("clay_kiln")
	sh_footprint("clay_kiln")
	inn_shared["clay_kiln"]=cell
	sh_info["clay_kiln"]={"layer":"objects","cell":cell}
	expect(held("clay")>=int(World.INDUSTRY.PROCESS.fired_brick.ingredients.clay) and held("charcoal")>=int(World.INDUSTRY.PROCESS.fired_brick.ingredients.charcoal),"clay and charcoal held for a brick batch")
	process(cell,"fired_brick",1)   # coast helper: start_processing, advance(time), claim_processing, exact yield (industry.gd:651 yield 2)

# ---------------------------------------------------------------- C15 jam_pot (1x1, solid)

func sh_jam_pot() -> void:
	if failed:return
	expect(World.MARKET.unlocked(world.state),"market open after the picnic (world.gd:7145)")
	var cell:=site("jam pot")
	if cell==NONE:return
	build_piece("jam_pot",cell,"jam pot")
	inn_collision("jam_pot")
	sh_footprint("jam_pot")
	expect(world.state.objects[World.key(cell)].get("ceramic_pot",false)==true,"jam pot carries the ceramic_pot marker (world.gd:7218)")
	inn_shared["jam_pot"]=cell
	sh_info["jam_pot"]={"layer":"objects","cell":cell}
	# Refusal without ingredients (nothing is held yet: strawberries are grown later in sh_jam_production, which proves the positive use).
	refuse_check("start_processing",cell,"strawberry_jam","","jam pot refuses strawberry_jam without strawberries or sugar (world.gd:7784)")

# ---------------------------------------------------------------- C19 seed_maker (1x1, solid, farming level 3) + USE: radish -> radish_seed

func sh_seed_maker() -> void:
	if failed:return
	expect(World.farming_level(person())>=World.SEED_MAKER_LEVEL,"farming level %d >= %d (world.gd:7144)"%[World.farming_level(person()),World.SEED_MAKER_LEVEL])
	var plank_short:=int(World.CRAFT.woodwork_parts.ingredients.plank)-held("plank")
	if plank_short>0:process(sawmill,"plank",ceili(float(plank_short)/float(World.INDUSTRY.PROCESS.plank.yield)))
	craft("woodwork_parts")
	expect(held("woodwork_parts")>=int(World.BUILD.seed_maker.woodwork_parts),"woodwork_parts %d >= %d"%[held("woodwork_parts"),int(World.BUILD.seed_maker.woodwork_parts)])
	var cell:=site("seed maker")
	if cell==NONE:return
	build_piece("seed_maker",cell,"seed maker")
	inn_collision("seed_maker")
	sh_footprint("seed_maker")
	expect(world.state.objects[World.key(cell)].get("joinery_seed_maker",false)==true,"seed maker carries the joinery marker (world.gd:7219)")
	inn_shared["seed_maker"]=cell
	sh_info["seed_maker"]={"layer":"objects","cell":cell}
	var recipe:Dictionary=World.processing_recipes("seed_maker").radish_seed   # seed_maker.gd:14
	var seeds0:=held("radish_seed")
	var radish0:=held("radish")
	var charcoal0:=held("charcoal")
	act("start_processing",cell,"radish_seed")
	advance(float(recipe.time))   # LABEL: world.step accelerated clock
	act("claim_processing",cell)
	expect(held("radish_seed")==seeds0+int(recipe.yield),"seed maker yields %d radish_seed (%d -> %d)"%[int(recipe.yield),seeds0,held("radish_seed")])
	expect(radish0-held("radish")==int(recipe.ingredients.radish) and charcoal0-held("charcoal")==int(recipe.ingredients.charcoal),"seed batch debited exactly radish %d + charcoal %d"%[int(recipe.ingredients.radish),int(recipe.ingredients.charcoal)])

# ---------------------------------------------------------------- C21 sprinkler (1x1, solid) built from BUILD materials + USE: waters adjacent seeded plots

func sh_sprinkler() -> void:
	if failed:return
	expect(held("sprinkler_kit")==0,"no sprinkler kit left over: the build is paid with the BUILD copper_ingot + stone (world.gd:7033-7040)")
	var block:=find_block(3,1,"sprinkler plots")
	if block==NONE:return
	var left:=block
	var spot:=block+Vector2i.RIGHT
	var right:=block+Vector2i(2,0)
	inn_wait_season("radish",left)
	for c in [left,right]:act("hoe",c)
	for c in [left,right]:
		if held("radish_seed")<1:act("buy",RECEIVER,"radish")
		act("seed",c,"radish")   # deliberately NOT watered by hand
	if failed:return
	build_piece("sprinkler",spot,"sprinkler")
	inn_collision("sprinkler")
	sh_footprint("sprinkler")
	inn_shared["sprinkler"]=spot
	sh_info["sprinkler"]={"layer":"objects","cell":spot}
	var k:=World.key(spot)
	var capacity:=int(World.INDUSTRY.SPRINKLER_CAPACITIES.sprinkler)
	expect(world.state.objects[k].get("sprinkler_daily",false)==true and int(world.state.objects[k].water)==0 and world.state.objects[k].enabled==false,"fresh sprinkler: sprinkler_daily, water 0, disabled (world.gd:7213-7214)")
	act("refill_sprinkler",spot)
	expect(int(world.state.objects[k].water)==capacity,"refill_sprinkler fills to capacity %d (world.gd:5884-5886)"%capacity)
	act("toggle_sprinkler",spot)
	expect(world.state.objects[k].enabled==true,"toggle_sprinkler enables it (world.gd:5887)")
	advance(8.0)   # LABEL: world.step accelerated clock (same 8 s as chapter one's irrigation check)
	var device:Dictionary=world.state.objects[k]
	expect(int(device.water)<capacity and float(device.last_water)>=0.0,"the sprinkler watered at least one adjacent crop (water %d -> %d, last_water %.0f) (world.gd:1985-2000)"%[capacity,int(device.water),float(device.last_water)])
	for c in [left,right]:expect(str(world.state.crops.get(World.key(c),{}).get("kind",""))=="radish","seeded radish plot %s still stands"%str(c))

# ---------------------------------------------------------------- C03 door + C06/C07 chests: USE through real actions (world.gd:6520-6566)

## deposit/withdraw one wood through the real CHEST_MOVES actions, door toggled open then closed. No state writes.
func sh_storage_and_door() -> void:
	if failed:return
	for kind in ["chest","private_chest"]:
		if not expect(inn_shared.has(kind),"%s was built by the inn route"%kind):return
		var cell:Vector2i=inn_shared[kind]
		var k:=World.key(cell)
		want("wood",1)
		var wood0:=held("wood")
		act("deposit",cell,"wood")
		expect(held("wood")==wood0-1 and int(world.state.objects[k].items.get("wood",0))==1,"%s: deposit moved exactly one wood into the box (%d -> %d)"%[kind,wood0,held("wood")])
		act("withdraw",cell,"wood")
		expect(held("wood")==wood0 and int(world.state.objects[k].items.get("wood",0))==0,"%s: withdraw returned the same wood (%d)"%[kind,held("wood")])
		act("deposit",cell,"wood")   # leave one wood stored so the stage-3 reload proves the box contents
		expect(int(world.state.objects[k].items.get("wood",0))==1 and held("wood")==wood0-1,"%s: one wood stays stored for the reload check"%kind)
	if not expect(inn_shared.has("door"),"door was built by the inn route"):return
	var door:Vector2i=inn_shared["door"]
	var dk:=World.key(door)
	expect(world.state.objects[dk].get("open",false)==false and world.blocked(door),"door starts closed and blocks walking")
	act("door",door)
	expect(world.state.objects[dk].get("open",false)==true and not world.blocked(door),"door opened by the real door action and no longer blocks")
	act("door",door)
	expect(world.state.objects[dk].get("open",true)==false and world.blocked(door),"door closed again and blocks walking")

func sh_chapter_sprinkler() -> void:
	if failed:return
	var record:Dictionary=world.state.objects.get(World.key(SH_CHAPTER_SPRINKLER),{})
	expect(str(record.get("type",""))=="sprinkler" and str(record.get("owner",""))==tok,"C21 chapter-one sprinkler still stands at %s, owned by me"%str(SH_CHAPTER_SPRINKLER))

# ---------------------------------------------------------------- C15 jam_pot PRODUCTION: berries + beet sugar -> strawberry_jam in the placed pot

## World seconds (multiple of 240 s, the inn_wait_season step) until `kind` can be sown AND finish growing inside its season. Pure read.
func sh_season_wait(kind:String) -> float:
	var cell:Vector2i=inn_shared["floor"]
	var span:=float(World.CROPS[kind].time)+60.0   # same window inn_wait_season() requires
	var now:=float(world.state.time)
	for i in 401:
		var t:=now+240.0*float(i)
		if World.crop_grows_in_season(kind,"home",cell,t) and World.crop_grows_in_season(kind,"home",cell,t+span):return 240.0*float(i)
	return INF

## Seeds cost coins (world.gd:6439-6442). Coins come from the route's own earnings; spare crops are sold at the stall (world.gd:6447-6455) only if short.
func sh_fund(kind:String,count:int) -> void:
	var need:=int(World.CROPS[kind].seed_price)*count
	for item in SH_FUND_SALES:
		if failed or int(person().coins)>=need:break
		if held(item)>0:
			var before:=int(person().coins)
			act("sell",RECEIVER,item)
			expect(int(person().coins)>before,"sold spare %s to fund %s seeds (%d -> %d coins)"%[item,kind,before,int(person().coins)])
	expect(int(person().coins)>=need,"coins %d >= %d for %d %s seed(s) at %d each"%[int(person().coins),need,count,kind,int(World.CROPS[kind].seed_price)])

func sh_jam_production() -> void:
	if failed or not sh_info.has("jam_pot"):return
	var pot:Vector2i=sh_info["jam_pot"].cell
	var recipe:Dictionary=World.processing_recipes("jam_pot").strawberry_jam   # industry.gd:669: strawberry 3 + sugar 1 -> 2 jars, 180 s
	var sugar_recipe:Dictionary=World.RECIPES.sugar                              # world.gd:553: sugar_beet 2 -> 2 sugar, 60 s (stove)
	var berries:=int(recipe.ingredients.strawberry)
	var sugar_need:=int(recipe.ingredients.sugar)
	var beets:=int(sugar_recipe.ingredients.sugar_beet)
	var plots:={"strawberry":ceili(float(berries)/float(World.CROPS.strawberry.yield)),"sugar_beet":ceili(float(beets)/float(World.CROPS.sugar_beet.yield))}
	expect(berries==3 and sugar_need==1 and int(recipe.time)==180 and int(recipe["yield"])==2,"strawberry_jam recipe is 3 strawberry + 1 sugar, 180 s, 2 jars (industry.gd:669)")
	var waits:={"strawberry":sh_season_wait("strawberry"),"sugar_beet":sh_season_wait("sugar_beet")}
	var order:=["strawberry","sugar_beet"]
	if float(waits.sugar_beet)<float(waits.strawberry):order=["sugar_beet","strawberry"]
	print("EARNED_INN_SHARED jam plan: day %d (%s), wait strawberry %.0f s, sugar_beet %.0f s, order %s"%[int(World.WEATHER.day_index(float(world.state.time))),World.WEATHER.season_on_day(World.WEATHER.day_index(float(world.state.time))),float(waits.strawberry),float(waits.sugar_beet),str(order)])
	expect(not is_inf(float(waits.strawberry)) and not is_inf(float(waits.sugar_beet)),"both crops come into season within 401 steps of 240 s")
	var t0:=float(world.state.time)
	for kind in order:
		if failed:return
		sh_fund(kind,int(plots[kind]))
		inn_farm(kind,int(plots[kind]),"%s plots for jam"%kind)   # buy seed, wait for season (advance), hoe, sow, water, grow, harvest
	sh_jam_waited=float(world.state.time)-t0
	if failed:return
	expect(held("strawberry")>=berries,"harvested strawberries %d >= %d"%[held("strawberry"),berries])
	expect(held("sugar_beet")>=beets,"harvested sugar beets %d >= %d"%[held("sugar_beet"),beets])
	if failed:return
	# Sugar: chapter-one stove (INN_STOVE), the same act()/advance/claim cycle as the feed batches.
	var sugar0:=held("sugar")
	var beet0:=held("sugar_beet")
	act("cook",INN_STOVE,"sugar")
	advance(float(sugar_recipe.time))   # LABEL: world.step accelerated clock
	act("claim_cook",INN_STOVE)
	expect(held("sugar")==sugar0+int(sugar_recipe.yield),"stove sugar batch gave +%d sugar (%d -> %d)"%[int(sugar_recipe.yield),sugar0,held("sugar")])
	expect(beet0-held("sugar_beet")==beets,"sugar batch debited exactly %d sugar_beet"%beets)
	expect(held("sugar")>=sugar_need,"sugar %d >= %d for the jam"%[held("sugar"),sugar_need])
	if failed:return
	# Jam: the placed jam_pot.
	var before:=bag().duplicate(true)
	act("start_processing",pot,"strawberry_jam")
	for item in recipe.ingredients:
		expect(int(before.get(item,0))-held(item)==int(recipe.ingredients[item]),"jam batch debited exactly %d %s on start (%d -> %d)"%[int(recipe.ingredients[item]),item,int(before.get(item,0)),held(item)])
	refuse_check("claim_processing",pot,"","","jam cannot be claimed before its 180 s are up (world.gd:7807)")
	advance(float(recipe.time))   # LABEL: world.step accelerated clock
	act("claim_processing",pot)
	expect(held("strawberry_jam")==int(before.get("strawberry_jam",0))+int(recipe["yield"]),"jam pot yields exactly %d strawberry_jam (%d -> %d)"%[int(recipe["yield"]),int(before.get("strawberry_jam",0)),held("strawberry_jam")])
	for item in recipe.ingredients:
		expect(int(before.get(item,0))-held(item)==int(recipe.ingredients[item]),"after the claim %s is still debited exactly %d only"%[item,int(recipe.ingredients[item])])
	var record:Dictionary=world.state.objects[World.key(pot)]
	var queue:Dictionary=record.get("processing",{})
	expect((queue.get("active",{}) as Dictionary).is_empty() and (queue.get("waiting",[]) as Array).is_empty() and (queue.get("ready",[]) as Array).is_empty() and not record.has("job"),"the jam pot queue is idle after the claim (world.gd:7812)")
	sh_jam_record=record.duplicate(true)
	sh_jam_after={"strawberry":held("strawberry"),"sugar":held("sugar"),"strawberry_jam":held("strawberry_jam")}
	print("EARNED_INN_SHARED jam produced: %s, season waits %.0f world s (accelerated step), record %s"%[JSON.stringify(sh_jam_after),sh_jam_waited,JSON.stringify(sh_jam_record).left(200)])

# ---------------------------------------------------------------- final (reloaded stage-3 world; inn_load already compared every placed record to the recorded one)

func sh_final() -> void:
	if failed:return
	for kind in SH_KINDS:
		expect(sh_info.has(kind) or inn_shared.has(kind),"shared id %s was built"%kind)
	for kind in sh_info:
		var cell:Vector2i=sh_info[kind].cell
		var layer:String=sh_info[kind].layer
		var record:Dictionary=world.state[layer].get(World.key(cell),{})
		expect(str(record.get("type",""))==kind and str(record.get("owner",""))==tok,"%s survives the final reload in state.%s at %s"%[kind,layer,str(cell)])
		for other in ["objects","ground","roofs"]:
			if other!=layer:expect(str(world.state[other].get(World.key(cell),{}).get("type",""))!=kind,"%s did not leak into state.%s after the reload"%[kind,other])
		if layer!="objects":expect(not world.blocked(cell),"%s cell is walkable after the reload"%kind)
		else:
			for offset in inn_cells(kind):expect(world.blocked(cell+offset)==(kind in World.UNDO_SOLID),"%s cell %s blocked() after reload"%[kind,str(cell+offset)])
	var floor_cell:Vector2i=inn_shared["floor"]
	expect(str(world.state.ground.get(World.key(floor_cell),{}).get("type",""))=="floor" and str(world.state.roofs.get(World.key(floor_cell),{}).get("type",""))=="roof","the roof tile still sits over the wood floor after the reload (roofs + ground)")
	expect(world.state.objects[World.key(sh_info["jam_pot"].cell)].get("ceramic_pot",false)==true,"jam pot marker survives the reload")
	expect(world.state.objects[World.key(sh_info["seed_maker"].cell)].get("joinery_seed_maker",false)==true,"seed maker marker survives the reload")
	expect(str(world.state.objects.get(World.key(SH_CHAPTER_SPRINKLER),{}).get("type",""))=="sprinkler","chapter-one sprinkler survives the reload")
	# C15 production survives the JSON round trip: station record (queue state) and the produced jars / leftover ingredients.
	expect(not sh_jam_record.is_empty() and not sh_jam_after.is_empty(),"jam production ran before the stage-3 checkpoint")
	if not sh_jam_record.is_empty():
		expect_same(world.state.objects[World.key(sh_info["jam_pot"].cell)],sh_jam_record,"jam pot record (processing queue) equals the one recorded right after the claim, after JSON canonicalisation")
		for item in sh_jam_after:
			expect(held(item)==int(sh_jam_after[item]),"%s count %d equals the recorded %d after the reload"%[item,held(item),int(sh_jam_after[item])])
		expect(held("strawberry_jam")>=int(World.INDUSTRY.PROCESS.strawberry_jam["yield"]),"the produced strawberry_jam jars are still in the reloaded backpack")
	for kind in ["chest","private_chest"]:
		if inn_shared.has(kind):
			expect(int(world.state.objects[World.key(inn_shared[kind])].items.get("wood",0))==1,"%s keeps its one stored wood after the reload"%kind)
	if inn_shared.has("door"):
		expect(world.state.objects[World.key(inn_shared["door"])].get("open",true)==false,"door is closed after the reload")
	print("EARNED_INN_SHARED final verified %d shared ids (roof, stone_floor, kitchen_stove, clay_kiln, jam_pot, seed_maker, sprinkler)"%SH_KINDS.size())
