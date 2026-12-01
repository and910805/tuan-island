extends SceneTree
## T093 經濟、配方與解鎖依賴檢查（第一批）。純資料：不建立 World、不讀寫存檔。
## 模型與限制見 scripts/economy_audit.gd 檔頭。

const Audit=preload("res://scripts/economy_audit.gd")
const World=preload("res://scripts/world.gd")
const Industry=preload("res://scripts/industry.gd")
const Mines=preload("res://scripts/mine_depths.gd")
const Tea=preload("res://scripts/tea_ceramics.gd")
const Flower=preload("res://scripts/flower_nursery.gd")
const Salt=preload("res://scripts/salt_pan.gd")
const Market=preload("res://scripts/market_stall.gd")

var checks:=0
var failures:=0

func expect(ok:bool,message:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(message)

func _initialize() -> void:
	test_engine_synthetic()
	var convs:Array=Audit.conversions()
	test_model_shape(convs)
	test_coverage(convs)
	test_xiaoli_scale_and_tool_uses(convs)
	test_c12_dishes(convs)
	test_reachability(convs)
	test_unlock_order(convs)
	test_first_transfers(convs)
	test_tianwei_progression(convs)
	test_salt_progression(convs)
	test_coastal_progression(convs)
	test_festival_progression(convs)
	test_seasonal_sources(convs)
	test_annual_festivals(convs)
	test_moon_supper_supply(convs)
	test_winter_solstice_supply(convs)
	test_skill_progression(convs)
	test_supply_box_progression(convs)
	test_certificate(convs)
	test_counterfactuals(convs)
	test_seed_returns()
	test_farming_and_prices()
	report(convs)
	print("ECONOMY AUDIT conversions=%d checks=%d failures=%d"%[convs.size(),checks,failures])
	quit(1 if failures else 0)

func ids_of(entries:Array) -> Array:
	var ids:=[]
	for entry:Dictionary in entries:ids.append(str(entry.id))
	ids.sort()
	return ids

## 檢查器本身：用手寫的小經濟確認抓得到、也不會亂抓。
func test_engine_synthetic() -> void:
	var c:=Audit.COIN
	# 買 5 賣 6：直接套利。
	var pump:=[Audit.conv("buy:x","buy",{c:5},{"x":1}),Audit.conv("sell:x","sell",{"x":1},{c:6})]
	var result:Dictionary=Audit.certificate(pump)
	expect(not result.stable,"buy 5 / sell 6 is not certified")
	expect(ids_of(result.violations)==["sell:x"],"buy 5 / sell 6 names the sale: %s"%str(result.violations))
	expect(not Audit.certificate_gaps(pump,result.value).is_empty(),"buy 5 / sell 6 leaves a gap")
	# 買 6 賣 5：沒有套利。
	var fair:=[Audit.conv("buy:x","buy",{c:6},{"x":1}),Audit.conv("sell:x","sell",{"x":1},{c:5})]
	result=Audit.certificate(fair)
	expect(result.stable and result.violations.is_empty(),"buy 6 / sell 5 is certified")
	expect(Audit.certificate_gaps(fair,result.value).is_empty(),"buy 6 / sell 5 has no gap")
	expect(is_equal_approx(float(result.value.x),5.0),"x is worth its sale price")
	# 買價與賣價相同：不賺不賠，可以通過。
	var even:=[Audit.conv("buy:x","buy",{c:5},{"x":1}),Audit.conv("sell:x","sell",{"x":1},{c:5})]
	result=Audit.certificate(even)
	expect(result.stable and Audit.certificate_gaps(even,result.value).is_empty(),"buy 5 / sell 5 is certified")
	# 買來的東西加工後比買價值錢。
	var craft_pump:=[Audit.conv("buy:x","buy",{c:5},{"x":1}),Audit.conv("craft:y","craft",{"x":2},{"y":1}),Audit.conv("sell:y","sell",{"y":1},{c:11})]
	result=Audit.certificate(craft_pump)
	expect(not result.stable and ids_of(result.violations)==["craft:y"],"buy 2x5, craft, sell 11 is caught at the craft: %s"%str(result.violations))
	craft_pump[2]=Audit.conv("sell:y","sell",{"y":1},{c:10})
	result=Audit.certificate(craft_pump)
	expect(result.stable and Audit.certificate_gaps(craft_pump,result.value).is_empty(),"buy 2x5, craft, sell 10 is certified")
	# 加工時多一樣買不到的材料：價值算在那樣材料上，不算套利。
	var mixed:=[Audit.conv("buy:x","buy",{c:5},{"x":1}),Audit.conv("craft:y","craft",{"x":1,"herb":1},{"y":1}),Audit.conv("sell:y","sell",{"y":1},{c:40}),Audit.conv("farm:herb","source",{},{"herb":1},[],true)]
	result=Audit.certificate(mixed)
	expect(result.stable and Audit.certificate_gaps(mixed,result.value).is_empty(),"a grown ingredient carries the extra value")
	expect(float(result.value.herb)>=35.0-0.001 and float(result.value.x)<=5.0+0.001,"herb >= 35 and x <= 5: %s"%str(result.value))
	# 沒有價目的東西越換越多（A 換 2B、B 換 A）。
	var loop:=[Audit.conv("a_to_b","craft",{"a":1},{"b":2}),Audit.conv("b_to_a","craft",{"b":1},{"a":1})]
	result=Audit.certificate(loop,200)
	expect(not result.stable and int(result.rounds)==200,"an item-doubling loop never settles")
	# 同一圈但每圈要賠（A 換 B、2B 換 A）。
	var lossy:=[Audit.conv("a_to_b","craft",{"a":1},{"b":1}),Audit.conv("b_to_a","craft",{"b":2},{"a":1})]
	result=Audit.certificate(lossy)
	expect(result.stable and Audit.certificate_gaps(lossy,result.value).is_empty(),"a lossy loop is certified")
	# 蓋了再拆、全額退回：中性。
	var neutral:=[Audit.conv("build:t","build",{"wood":3},{"@built:t":1}),Audit.conv("remove:t","remove",{"@built:t":1},{"wood":3}),Audit.conv("sell:wood","sell",{"wood":1},{c:2})]
	result=Audit.certificate(neutral)
	expect(result.stable and Audit.certificate_gaps(neutral,result.value).is_empty(),"build then remove at full refund is certified")
	# 拆除退得比蓋的多。
	neutral[1]=Audit.conv("remove:t","remove",{"@built:t":1},{"wood":4})
	result=Audit.certificate(neutral,200)
	expect(not result.stable,"a refund larger than the cost is caught")
	# 憑空變出東西（沒有投入、也不花時間）。
	var free:=[Audit.conv("gift","craft",{},{"x":1}),Audit.conv("sell:x","sell",{"x":1},{c:3})]
	result=Audit.certificate(free)
	expect(not result.stable and ids_of(result.violations)==["gift"],"an untimed conversion with no input is caught")
	# 要花時間的來源不受限制。
	var timed:=[Audit.conv("gather","source",{},{"x":1},[],true),Audit.conv("sell:x","sell",{"x":1},{c:3})]
	result=Audit.certificate(timed)
	expect(result.stable and Audit.certificate_gaps(timed,result.value).is_empty(),"a timed source is allowed to create value")
	# 解鎖：互相等待的兩項都拿不到；順著來的拿得到。
	var deadlock:=[Audit.conv("open_a","unlock",{"k":1},{"@mine:2":1},["@mine:3"]),Audit.conv("open_b","unlock",{"k":1},{"@mine:3":1},["@mine:2"]),Audit.conv("dig","source",{},{"k":1},[],true)]
	var reach:Dictionary=Audit.reachable(deadlock,[Audit.TIME])
	expect(reach.have.has("k") and not reach.have.has("@mine:2") and not reach.have.has("@mine:3"),"mutually waiting unlocks stay locked")
	deadlock[0]=Audit.conv("open_a","unlock",{"k":1},{"@mine:2":1})
	reach=Audit.reachable(deadlock,[Audit.TIME])
	expect(reach.have.has("@mine:2") and reach.have.has("@mine:3") and reach.fired.size()==3,"an ordered chain opens")
	# 材料只能在它自己解鎖的地方拿到。
	var circular:=[Audit.conv("open","unlock",{"gem":1},{"@mine:2":1}),Audit.conv("dig","source",{},{"gem":1},["@mine:2"],true)]
	reach=Audit.reachable(circular,[Audit.TIME])
	expect(not reach.have.has("gem") and reach.fired.is_empty(),"a material found only behind its own unlock is unreachable")
	reach=Audit.reachable(circular,[])
	expect(reach.have.is_empty() and int(reach.rounds)==1,"nothing is reachable from nothing")

func test_model_shape(convs:Array) -> void:
	var seen:={}
	for entry:Dictionary in convs:
		expect(not seen.has(entry.id),"conversion id is unique: %s"%entry.id)
		seen[entry.id]=true
		expect(not entry.out.is_empty(),"%s produces something"%entry.id)
		expect(bool(entry.timed)==entry["in"].has(Audit.TIME),"%s is timed exactly when it takes time"%entry.id)
		if not entry.timed:
			# 解鎖可以不收材料（第 3 層的工程沒有成本）；解鎖沒有價值、不能轉手。
			var only_gates:=true
			for item:String in entry.out:
				if not Audit.is_gate(item):only_gates=false
			expect(not entry["in"].is_empty() or (entry.kind=="unlock" and only_gates),"%s (untimed) takes something"%entry.id)
		for group:String in ["in","out"]:
			for item in entry[group]:
				expect(item is String and (Audit.is_pseudo(item) or World.NAMES.has(item)),"%s %s item exists: %s"%[entry.id,group,str(item)])
				var amount=entry[group][item]
				expect(amount is int and amount>0,"%s %s amount of %s is a positive integer"%[entry.id,group,str(item)])
		for item in entry.needs:
			expect(item is String and (Audit.is_pseudo(item) or World.NAMES.has(item)),"%s needs an existing item: %s"%[entry.id,str(item)])
		expect(not entry.out.has(Audit.TIME),"%s does not produce time"%entry.id)
		for item:String in entry["in"]:
			expect(not Audit.is_gate(item),"%s does not consume an unlock"%entry.id)
	for demand:Dictionary in Audit.demands():
		expect(not demand.items.is_empty(),"demand %s lists materials"%demand.id)
		for item in demand.items:
			expect(World.NAMES.has(item),"demand %s item exists: %s"%[demand.id,str(item)])
	# 手抄的規則對一下還讀得到的常數。
	expect(Tea.price_for("light","fiber")==36 and Tea.price_for("deep","fiber")==44 and Tea.price_for("light","jar")==48 and Tea.price_for("deep","jar")==56,"tea delivery prices")
	expect(Tea.RETURN_ITEM.size()==3 and not Tea.RETURN_ITEM.has("tea_spent_jar"),"three jar grades can be packed; a spent jar cannot")
	expect(Mines.COSTS.size()==Mines.MAX_DEPTH-1 and Mines.ORES.size()==Mines.MAX_DEPTH and Mines.YIELDS.size()==Mines.MAX_DEPTH,"mine tables cover 15 floors")
	expect(Audit.best_sale("radish")==Market.price_for(int(World.CROPS.radish.price),"produce",0),"best sale of a crop is its themed market price")
	expect(Audit.best_sale("wood")==2 and Audit.best_sale("sugar")==0 and Audit.best_sale("radish_seed")==0 and Audit.sale_table().get("milk")==36 and Audit.sale_table().get("wool")==48 and Audit.best_sale("milk")==47 and Audit.best_sale("wool")==63,"raw materials and livestock products have explicit prices; sugar and seeds do not sell")
	for item:String in Audit.sale_table():
		expect(Audit.best_sale(item)>=int(Audit.sale_table()[item]),"best sale of %s is at least the shipping price"%item)

## 每張表的每一列都進了模型，每個物品都有產出它的轉換。
func test_coverage(convs:Array) -> void:
	var ids:={}
	var produced:={}
	var consumed:={}
	var retained_tools:={}
	for tools:Array in Audit.TOOL_USES.values():
		for item:String in tools:retained_tools[item]=true
	for entry:Dictionary in convs:
		ids[entry.id]=true
		for item:String in entry.out:produced[item]=true
		for item:String in entry["in"]:consumed[item]=true
	for demand:Dictionary in Audit.demands():
		for item:String in demand.items:consumed[item]=true
	for id:String in World.CRAFT:expect(ids.has("craft:"+id),"CRAFT %s is modelled"%id)
	for id:String in World.RECIPES:expect(ids.has("cook:"+id),"RECIPES %s is modelled"%id)
	for id:String in Industry.PROCESS:expect(ids.has("process:"+id),"PROCESS %s is modelled"%id)
	for kind:String in World.BUILD:
		expect(ids.has("build:"+kind) and ids.has("remove:"+kind),"BUILD %s is modelled both ways"%kind)
	for kind:String in World.CROPS:
		expect(ids.has("farm:"+kind) and ids.has("buy:"+kind+"_seed") and (ids.has("seed_maker:"+kind+"_seed") == (kind not in World.SEED_MAKER.NURSERY_CROPS)),"crop %s has farm, seed purchase and its intended processing route"%kind)
		expect(World.NAMES.has(kind+"_seed"),"crop %s has a named seed"%kind)
	for fish:String in World.FISH:expect(ids.has("fish:"+fish),"fish %s is modelled"%fish)
	for item:String in Audit.sale_table():expect(ids.has("sell:"+item),"sale of %s is modelled"%item)
	for item:String in World.MARKET_MERCH.BASE_PRICES:
		expect(ids.has("sell:market:"+item) and not ids.has("sell:"+item),"market-only sale of %s is modelled separately"%item)
	for depth in range(1,Mines.MAX_DEPTH+1):expect(ids.has("mine:%d"%depth),"mine floor %d is modelled"%depth)
	for item:String in World.NAMES:
		if item=="mill_kit":
			expect(not produced.has(item) and World.LEGACY_MILL_COST.get(item)==1,"the original mill kit is tied to old saves and is never newly produced")
			continue
		expect(produced.has(item),"item has a source in the model: %s"%item)
	# 每個物品不是賣得掉、就是有地方用（裝飾套件用在建造）。
	for item:String in World.NAMES:
		# These tabletop pieces can move back to the backpack without being consumed.
		var keepsake_pack := item == World.BEIMEN_TASTING_VENUE.TASTING_PACK and ids.has("beimen:tasting_pack")
		var gallery_memento := World.Collections.story_item(item) and ids.has("memento:"+item)
		expect(consumed.has(item) or retained_tools.has(item) or keepsake_pack or gallery_memento or item in ["tiller","seeder","harvester",World.INDUSTRY.TEA_SET,World.XIAOLI_SHOP.SCALE_ITEM] or item in World.INDUSTRY.SHELL_BOTTLES or (item=="mill_kit" and World.LEGACY_MILL_COST.get(item)==1),"item is used, collected or sold somewhere: %s"%item)

func test_xiaoli_scale_and_tool_uses(convs:Array) -> void:
	var shop=World.XIAOLI_SHOP
	var path:=convs.filter(func(entry:Dictionary):return entry.id in ["xiaoli:hang_sign",shop.SCALE_ACTION])
	expect(path.size()==2,"Scale model contains the sign and the separate reward claim")
	expect(not Audit.reachable(path,[Audit.TIME]).have.has(shop.SCALE_ITEM),"Time alone does not make the scale available")
	expect(Audit.reachable(path,[Audit.TIME,"plank"]).have.has(shop.SCALE_ITEM),"The plank path unlocks the scale")
	for entry:Dictionary in path:
		if entry.id==shop.SCALE_ACTION:
			expect(entry.needs==[Audit.XIAOLI_SIGN_HUNG] and entry.out=={shop.SCALE_ITEM:1} and entry.timed,"The finished sign gives access to one personal story reward")
		else:
			expect(entry["in"]=={"plank":2,Audit.TIME:1} and entry.out=={Audit.XIAOLI_SIGN_HUNG:1},"The sign uses the two planks from Xiaoli's final story stage")
	for action:String in Audit.TOOL_USES:
		for item:String in Audit.TOOL_USES[action]:
			var equipped:=World.active_mining_pick({item:1}) if action=="pick" else World.gathering_tool_upgrade(action,{item:1})
			expect(World.NAMES.has(item) and equipped==item,"Holding %s enables its %s action"%[item,action])

## C12: each D01-D16 dish is modelled with its canonical numbers on the 2x2 stove (its own `cook_c12:` conversion
## wherever they differ from the early stove's row), and every dish eaten through eat_meal has a real sink.
func test_c12_dishes(convs:Array) -> void:
	var by_id:={}
	for entry:Dictionary in convs:by_id[entry.id]=entry
	var sinks:={}
	for demand:Dictionary in Audit.demands():sinks[demand.id]=demand
	var big:=Audit.built(Industry.KITCHEN_STOVE)
	var distinct:=0
	for dish:Dictionary in World.KITCHEN_STOVE.DISHES:
		var id:String=dish.id
		var early:Dictionary=World.RECIPES[id]
		var same:bool=early.ingredients==dish.ingredients and int(early["yield"])==int(dish["yield"])
		if id in World.KITCHEN_STOVE.EXCLUSIVE:
			var only:Dictionary=by_id.get("cook:"+id,{})
			expect(not only.is_empty() and only["in"]==dish.ingredients and only.out=={id:int(dish["yield"])} and only.needs==[big],"%s exists only on the 2x2 stove with its canonical numbers"%id)
			expect(not by_id.has("cook_c12:"+id),"%s needs no second conversion"%id)
			continue
		var legacy:Dictionary=by_id.get("cook:"+id,{})
		expect(not legacy.is_empty() and legacy["in"]==early.ingredients and legacy.out=={id:int(early["yield"])} and legacy.needs==[Audit.built("stove")],"%s keeps the early stove's conversion"%id)
		if same:
			expect(not by_id.has("cook_c12:"+id),"%s has the same numbers on both stoves, so one conversion"%id)
			continue
		distinct+=1
		var canonical:Dictionary=by_id.get("cook_c12:"+id,{})
		var needs:=[big]
		if id==World.KITCHEN_STOVE.FESTIVAL_DISH:needs.append(Audit.FESTIVAL_PROJECTS)
		expect(not canonical.is_empty() and canonical["in"]==dish.ingredients and canonical.out=={id:int(dish["yield"])} and canonical.needs==needs and not canonical.timed,"%s keeps its canonical C12 quantities and prerequisites"%id)
	expect(distinct>0,"at least one dish differs between the stoves")
	# Independent of the data tables: D04 bread is one flour (not the early two wheat).
	var bread:Dictionary=by_id.get("cook_c12:bread",{})
	expect(not bread.is_empty() and bread["in"]=={"flour":1} and bread.out=={"bread":1},"D04 bread is one flour on the 2x2 stove")
	for dish:Dictionary in World.KITCHEN_STOVE.DISHES:
		var id:String=dish.id
		if id in World.KITCHEN_STOVE.LEGACY_EAT:
			continue
		expect(sinks.has("eat_meal:"+id) and sinks["eat_meal:"+id].items=={id:1},"%s is consumed by eat_meal"%id)
	expect(sinks.has("eat_meal:forest_mushroom_soup") and sinks.has("eat_meal:rainbow_skewer"),"both C12-only dishes have an eating sink")
	expect(sinks.has("eat_rice_ball") and sinks.has("drink_ginger_tea"),"the two dishes with older eating actions keep their sinks")

func test_reachability(convs:Array) -> void:
	var reach:Dictionary=Audit.reachable(convs,Audit.start_items())
	var have:Dictionary=reach.have
	for item:String in World.NAMES:
		expect(have.has(item)==(item!="mill_kit"),"fresh character item sources respect acquisition rules: %s"%item)
	for entry:Dictionary in convs:
		expect(reach.fired.has(entry.id),"conversion can eventually be used: %s"%entry.id)
	for kind:String in World.BUILD:
		expect(have.has(Audit.built(kind)),"buildable: %s"%kind)
	for depth in range(1,Mines.MAX_DEPTH+1):
		expect(have.has(Audit.mine(depth)),"mine floor %d can be opened"%depth)
	expect(have.has(Audit.HOIST),"hoist can be repaired")
	for demand:Dictionary in Audit.demands():
		for item:String in demand.items:
			expect(have.has(item),"demand %s material is obtainable: %s"%[demand.id,item])
	# 不靠鈴幣也都拿得到嗎？（種子攤與田尾市集以外的來源）
	var no_coin:=[]
	for item in Audit.start_items():
		if item!=Audit.COIN:no_coin.append(item)
	var no_buy:=[]
	for entry:Dictionary in convs:
		if entry.kind!="buy":no_buy.append(entry)
	var frugal:Dictionary=Audit.reachable(no_buy,no_coin)
	expect(frugal.have.has(Audit.COIN),"coins can be earned without spending any")
	var needs_shop:=[]
	for item:String in World.NAMES:
		if item!="mill_kit" and not frugal.have.has(item):needs_shop.append(item)
	needs_shop.sort()
	print("ECON NOTE items that need a first purchase (%d): %s"%[needs_shop.size(),", ".join(needs_shop)])
	# 沒有起始背包（把起始種子與樹苗用光之後）也回得來。
	var empty_start:Dictionary=Audit.reachable(convs,[Audit.COIN,Audit.TIME])
	for item:String in World.NAMES:
		expect(empty_start.have.has(item)==(item!="mill_kit"),"acquisition rules after using the starter items: %s"%item)
	# 連鈴幣也花光：能再賺到鈴幣，全部都還拿得到。
	var broke:Dictionary=Audit.reachable(convs,[Audit.TIME])
	expect(broke.have.has(Audit.COIN),"a broke character can earn coins again")
	for item:String in World.NAMES:
		expect(broke.have.has(item)==(item!="mill_kit"),"acquisition rules with a broke character: %s"%item)

## 解鎖鏈：拿掉某一層的來源，後面該鎖的就要鎖起來（確認模型真的有依賴）。
func test_unlock_order(convs:Array) -> void:
	var start:=Audit.start_items()
	# 每一層工程的材料，在開那一層之前就拿得到。
	for depth in range(2,Mines.MAX_DEPTH+1):
		var limited:=[]
		for entry:Dictionary in convs:
			var blocked:=false
			for later in range(depth,Mines.MAX_DEPTH+1):
				if entry.id=="mine:%d"%later or entry.id=="drill:%d"%later:blocked=true
			if not blocked:limited.append(entry)
		var reach:Dictionary=Audit.reachable(limited,start)
		expect(reach.have.has(Audit.mine(depth)),"floor %d opens without anything mined on floor %d or deeper"%[depth,depth])
	# 第 5 層的晶砂是第 8 層玻璃燈罩工程的唯一來源：拿掉第 5 層採礦，第 9 層就開不了。
	var without_b5:=[]
	for entry:Dictionary in convs:
		if entry.id!="mine:5":without_b5.append(entry)
	var cut:Dictionary=Audit.reachable(without_b5,start)
	expect(not cut.have.has("glass") and cut.have.has(Audit.mine(8)) and not cut.have.has(Audit.mine(9)),"without floor 5 crystal sand there is no glass and floor 9 stays shut")
	expect(not cut.have.has(Audit.built("greenhouse_roof")) and not cut.have.has(Audit.built("fish_display")),"glass furniture depends on floor 5")
	# 沒有強化石鎬就沒有銅，銅接頭之後的東西都做不出來。
	var no_pick:=[]
	for entry:Dictionary in convs:
		if entry.id!="craft:reinforced_pick":no_pick.append(entry)
	cut=Audit.reachable(no_pick,start)
	expect(not cut.have.has("copper_ore") and not cut.have.has("copper_joint") and not cut.have.has(Audit.mine(1)),"no pick means no copper and no mine")
	expect(cut.have.has("gold_ore") and cut.have.has("gold_sample"),"gold panning still yields gold ore without a pick")
	expect(cut.have.has("plank") and cut.have.has("bread") and cut.have.has("tea_jar"),"wood, cooking and pottery do not need a pick")
	# 星夜菇只能種在第五層的菌床：沒有石鎬就沒有星夜菇，也做不出雪點鱒魚火鍋。
	expect(cut.have.has("star_mushroom_seed") and not cut.have.has("star_mushroom") and not cut.have.has("trout_hotpot"),"star mushrooms need the fifth mine floor")
	var no_b5_gate:=[]
	for entry:Dictionary in convs:
		if entry.id!="mine_open:5":no_b5_gate.append(entry)
	cut=Audit.reachable(no_b5_gate,start)
	expect(cut.have.has(Audit.mine(4)) and not cut.have.has(Audit.mine(5)) and not cut.have.has("star_mushroom") and cut.have.has("snow_trout") and not cut.have.has("trout_hotpot"),"without opening floor 5 there is no star mushroom and no trout hotpot")
	# 玻璃爐要先修升降台，升降台要先開到第 6 層。
	var no_hoist:=[]
	for entry:Dictionary in convs:
		if entry.id!="mine_hoist":no_hoist.append(entry)
	cut=Audit.reachable(no_hoist,start)
	expect(not cut.have.has(Audit.built("glass_furnace")) and cut.have.has("glass") and cut.have.has(Audit.mine(15)),"no hoist: no furnace, but workbench glass still reaches floor 15")
	expect(not cut.have.has("vein_quartz") or cut.fired.has("mine:9"),"vein quartz comes from floor 9 or 10")
	# 赭土仍只在第 6、7 層，玻璃爐改用鐵錠。
	var no_ochre:=[]
	for entry:Dictionary in convs:
		if entry.id not in ["mine:6","mine:7"]:no_ochre.append(entry)
	cut=Audit.reachable(no_ochre,start)
	expect(not cut.have.has("ochre_earth") and cut.have.has(Audit.built("glass_furnace")),"Ochre remains exclusive to floors 6 and 7; the furnace uses iron instead")
	expect(Audit.build_cost("glass_furnace")=={"stone":25,"iron_ingot":6},"Glass furnace requires the intended iron and stone")
	expect(Audit.sale_table().get("ochre_earth")==10,"Surplus ochre earth can be shipped for ten bells")

func test_first_transfers(convs:Array) -> void:
	var start:=Audit.start_items()
	for leg:Array in Audit.FIRST_TRANSFERS:
		var destination:String=leg[2]
		var point:Dictionary=World.TRANSIT.points(leg[0]).get(leg[1],{})
		expect(destination in point.get("links",[]),"The first leg to %s uses an actual departure point"%destination)
		var id:="story:tianwei_visit" if destination==Flower.REGION else "transit:first:"+destination
		var transfer:=convs.filter(func(entry:Dictionary)->bool:return entry.id==id)
		expect(transfer.size()==1 and transfer[0]["in"]=={Audit.TIME:1},"No fare for "+destination)
		var remaining:=convs.filter(func(entry:Dictionary)->bool:return entry.id!=id)
		var cut:Dictionary=Audit.reachable(remaining,start)
		expect(not cut.have.has(Audit.visited(destination)),"No first-trip shortcut to "+destination)
		if destination in ["toucheng","ruifang","jiufen","jinguashi"]:
			expect(not cut.fired.has("gold_panning") and not cut.have.has(Audit.mine(1)),"Gold panning and B1 wait for "+destination)
		if destination in ["toucheng","ruifang",Tea.MAOKONG,Tea.YINGGE]:
			expect(not cut.have.has(Audit.TEA_COMPARISON) and not cut.have.has(Audit.TIANWEI_VISIT),"Tea comparison and Tianwei wait for "+destination)
	for id:String in ["story:first_shipment","story:first_irrigation"]:
		var remaining:=convs.filter(func(entry:Dictionary)->bool:return entry.id!=id)
		var cut:Dictionary=Audit.reachable(remaining,start)
		expect(cut.have.has(Audit.PICNIC_DONE) and cut.have.has(Audit.visited("jinguashi")),"Picnic alone opens the mountain branch")
		expect(not cut.have.has(Audit.TEA_LETTER) and not cut.have.has(Audit.visited(Tea.MAOKONG)),"Tea access also requires "+id)

func test_tianwei_progression(convs:Array) -> void:
	var ordered_ids:=["story:picnic","story:tea_letter","story:tea_return","story:tea_compare",
		"story:tianwei_letter","story:tianwei_visit","story:tianwei_intro","flower_order","flower_garden","story:tianwei_report"]
	var limits:=[Audit.PICNIC_DONE,Audit.TEA_LETTER,Audit.TEA_RETURN,Audit.TEA_COMPARISON,
		Audit.TIANWEI_LETTER,Audit.TIANWEI_VISIT,Audit.TIANWEI_INTRO,Audit.TIANWEI_ORDER,Audit.GARDEN_DONE,Audit.TIANWEI_COMPLETE]
	for index in ordered_ids.size():
		var remaining:=convs.filter(func(entry:Dictionary)->bool:return entry.id!=ordered_ids[index])
		var cut:Dictionary=Audit.reachable(remaining,Audit.start_items())
		expect(not cut.have.has(limits[index]),"Removing %s removes its progression flag"%ordered_ids[index])
		expect(not cut.fired.has("buy:bluebell_seed"),"Xiaoli cannot restock flower seeds without %s"%ordered_ids[index])
		if index<7:
			expect(not cut.have.has("bluebell_seed") and not cut.fired.has("buy_tianwei:sugar"),"Before reaching Alei, the Tianwei seed and sugar counter stays closed")
		else:
			expect(cut.have.has("bluebell_seed") and cut.fired.has("buy_tianwei:bluebell_seed"),"An unfinished report does not close Tianwei's own seed counter")
	for trial:String in [Audit.TEA_FIBER_TRIAL,Audit.TEA_JAR_TRIAL]:
		var remaining:=convs.filter(func(entry:Dictionary)->bool:return not entry.out.has(trial))
		var cut:Dictionary=Audit.reachable(remaining,Audit.start_items())
		expect(not cut.have.has(Audit.TEA_COMPARISON),"The other tea trial cannot substitute for "+trial)
	var without_potter:=convs.filter(func(entry:Dictionary)->bool:return entry.id!="story:tea_potter")
	var before_yingge:Dictionary=Audit.reachable(without_potter,Audit.start_items())
	expect(before_yingge.have.has(Audit.TEA_FIBER_TRIAL) and not before_yingge.fired.has("tea:fire")
		and not before_yingge.have.has(Audit.TIANWEI_LETTER),"Without the Yingge introduction, fiber shipments alone do not open Tianwei")
	for kind:String in Flower.FLOWERS:
		var remaining:=convs.filter(func(entry:Dictionary)->bool:return entry.id!="flower_save:"+kind)
		var cut:Dictionary=Audit.reachable(remaining,Audit.start_items())
		expect(cut.have.has(Flower.SEEDS[kind]) and not cut.have.has(Audit.TIANWEI_ORDER),"Purchasing a seed does not substitute for saving "+kind)

func test_salt_progression(convs:Array) -> void:
	var start:=Audit.start_items()
	var reach:Dictionary=Audit.reachable(convs,start)
	for checkpoint:String in [Audit.SALT_LETTER,Audit.visited(Salt.REGION),Audit.SALT_GATES,Audit.SALT_HAND_RAKED,
			Audit.SALT_WHEEL_RAKED,Audit.SALT_AUTO_RAKED,Audit.SALT_COMPLETE]:
		expect(reach.have.has(checkpoint),"An ordinary new player can reach "+checkpoint)
	var cuts:={
		"story:tianwei_report":["story:salt_letter","transit:first:beimen","salt_pan"],
		"story:salt_letter":["transit:first:beimen","story:salt_intro"],
		"transit:first:beimen":["story:salt_intro","salt_pan"],
		"story:salt_intro":["salt:repair_gate:0","salt_pan"],
		"salt_pan":["craft:salt_wheel_kit","salt:claim_lot","salt:install_wheel","memento:salt_basket_kit"],
		"salt:wheel_harvest":["craft:salt_rake_kit"],
		"salt:place_chest":["salt:auto_harvest","salt_order"],
		"salt:auto_harvest":["salt_order","story:salt_report"],
		"salt_order":["story:salt_report"],
	}
	for index in Salt.GATE_ROWS.size():
		cuts["salt:repair_gate:%d"%index]=["salt:open_gates","salt_pan","craft:salt_wheel_kit"]
	for removed:String in cuts:
		var remaining:=convs.filter(func(entry:Dictionary)->bool:return entry.id!=removed)
		var supplied:=start+["salt_wheel_kit","sea_salt","salt_grilled_fish"]
		var cut:Dictionary=Audit.reachable(remaining,supplied)
		for blocked:String in cuts[removed]:
			expect(not cut.fired.has(blocked),"%s cannot substitute carried supplies for %s"%[blocked,removed])

func test_coastal_progression(convs:Array) -> void:
	var start:=Audit.start_items()
	var commissions:=["outlying:bamboo_tea_rest","outlying:springs_footbath"]
	var coastal_actions:=commissions+["transit:jibei","memento:"+World.JIBEI_WEIR.KEEPSAKE]
	var reach:Dictionary=Audit.reachable(convs,start)
	for action:String in coastal_actions:
		expect(reach.fired.has(action),"The coastal journey reaches "+action)
	for cut_id:String in ["story:chapter_one_complete","flower_garden","dock:repair","dock:fit_boat"]:
		var remaining:=convs.filter(func(entry:Dictionary)->bool:return entry.id!=cut_id)
		var delivered:=start+["mist_tea","bamboo_ayu","glass_shrimp","plank","copper_joint"]
		var cut:Dictionary=Audit.reachable(remaining,delivered)
		for action:String in coastal_actions:
			expect(not cut.fired.has(action),"%s still requires %s even when materials are supplied"%[action,cut_id])
	var only_land:=convs.filter(func(entry:Dictionary)->bool:return not str(entry.id).begins_with("transit:boat:"))
	var land:Dictionary=Audit.reachable(only_land,start)
	for action:String in commissions:
		expect(land.fired.has(action),"A traveler who arrives overland can deliver after the boat unlock: "+action)
	var no_report:=convs.filter(func(entry:Dictionary)->bool:return entry.id!="story:tianwei_report")
	var shared:Dictionary=Audit.reachable(no_report,start)
	expect(shared.have.has(Audit.BOAT_READY) and not shared.have.has(Audit.SALT_LETTER),"The public garden opens the dock independently of the player's Tianwei report")
	var no_watch:=convs.filter(func(entry:Dictionary)->bool:return entry.id!="jibei:watch_weir")
	var arrived:Dictionary=Audit.reachable(no_watch,start)
	expect(arrived.have.has(Audit.visited(World.TRANSIT.JIBEI_STOP)) and not arrived.have.has(World.JIBEI_WEIR.KEEPSAKE),"Weir observation is required even after arriving in Jibei")

func test_festival_progression(convs:Array) -> void:
	var start:=Audit.start_items()
	var reach:Dictionary=Audit.reachable(convs,start)
	expect(reach.have.has(Audit.FESTIVAL_OPEN) and reach.have.has(Audit.DEER_SEEN),"A new character can reach the finale and observe the deer")
	var project_sources:=["bridge_open","lanyang:repair","flower_garden","salt:open_gates","kitchen:open","mine_open:5"]
	expect(project_sources.size()==World.ISLAND_NOTES.PROJECTS.size(),"The audit covers every public project in the festival checklist")
	for source:String in project_sources:
		var remaining:=convs.filter(func(entry:Dictionary)->bool:return entry.id!=source)
		var cut:Dictionary=Audit.reachable(remaining,start)
		expect(not cut.have.has(Audit.FESTIVAL_PROJECTS) and not cut.have.has(Audit.FESTIVAL_OPEN),"Festival requires "+source)
		expect(not cut.fired.has("cook_c12:"+World.KITCHEN_STOVE.FESTIVAL_DISH),"C12 festival hotpot requires "+source)
	for id:String in ["kitchen:register","dock:fit_boat","festival:light_table","festival:open"]:
		var remaining:=convs.filter(func(entry:Dictionary)->bool:return entry.id!=id)
		var cut:Dictionary=Audit.reachable(remaining,start)
		expect(not cut.have.has(Audit.FESTIVAL_OPEN) and not cut.have.has(Audit.DEER_SEEN),"The festival and encounter still require "+id)
	var without_meal:=convs.filter(func(entry:Dictionary)->bool:return not str(entry.id).begins_with("festival:serve:"))
	var bare_table:Dictionary=Audit.reachable(without_meal,start+World.COMMUNITY.DISHES.values())
	expect(bare_table.have.has(Audit.FESTIVAL_PROJECTS) and bare_table.have.has(Audit.FESTIVAL_LIGHTS)
		and not bare_table.have.has(Audit.FESTIVAL_OPEN),"Holding a meal does not set the community table")
	expect(bare_table.fired.has("cook_c12:"+World.KITCHEN_STOVE.FESTIVAL_DISH),"The completed projects already unlock C12 hotpot before the festival opens")
	for dish:String in World.COMMUNITY.DISHES:
		var changed:=convs.filter(func(entry:Dictionary)->bool:return not str(entry.id).begins_with("festival:serve:") or entry.id=="festival:serve:"+dish)
		var alternate:Dictionary=Audit.reachable(changed,start)
		expect(alternate.have.has(Audit.FESTIVAL_OPEN),"The shared table can open with "+dish)

func test_seasonal_sources(convs:Array) -> void:
	var supplied:=Audit.start_items()+[Audit.TIANWEI_INTRO,Audit.mine(5),Audit.visited("jiaoxi"),Audit.visited("bamboo_grove")]
	for kind:String in World.CROPS:supplied.append(kind+"_seed")
	var point:=Vector2i(42,33)
	for index in World.WEATHER.SEASONS.size():
		var season:String=World.WEATHER.SEASONS[index]
		var current_season_id:="calendar:"+season
		var remaining:=convs.filter(func(entry:Dictionary)->bool:
			return entry.id==current_season_id or not str(entry.id).trim_prefix("calendar:") in World.WEATHER.SEASONS)
		var available:Dictionary=Audit.reachable(remaining,supplied)
		var time:float=index*World.WEATHER.DAYS_PER_SEASON*World.WEATHER.DAY_SECONDS
		for kind:String in World.CROPS:
			var in_nursery:bool=kind in Flower.FLOWERS
			var region:=Flower.REGION if in_nursery else World.REGIONS.HOME
			var tile:Vector2i=Flower.NURSERY_BEDS.position if in_nursery else point
			var can_grow:=World.crop_grows_in_season(kind,region,tile,time)
			expect(available.fired.has("farm:"+kind)==can_grow and available.fired.has("farm_quality:"+kind)==can_grow,
				"Harvest and quality growth for %s follow the region's schedule in %s"%[kind,season])
		var pity:={"jiaoxi_trout_misses":World.Collections.RARE_FISH_LIMIT-1}
		var cold_pool:=World.Collections.fishing_result("jiaoxi",season,0,pity,720.0,"upland")
		expect(available.fired.has("fish:snow_trout")== (cold_pool.id=="snow_trout"),"Snow trout match the cold spring season: "+season)
	var after_dark:=convs.filter(func(entry:Dictionary)->bool:return entry.id!="calendar:daylight")
	var night_only:Dictionary=Audit.reachable(after_dark,supplied)
	expect(not night_only.fired.has("fish:glass_shrimp") and not night_only.fired.has("fish:bamboo_ayu"),"Daylight and morning catches are unavailable overnight")
	var after_morning:=convs.filter(func(entry:Dictionary)->bool:return entry.id!="calendar:bamboo_morning")
	var afternoon:Dictionary=Audit.reachable(after_morning,supplied)
	expect(afternoon.fired.has("fish:glass_shrimp") and not afternoon.fired.has("fish:bamboo_ayu"),"Afternoon daylight retains the shrimp but not the morning ayu")
	for blocked_season:String in ["summer","winter"]:
		var remaining:=convs.filter(func(entry:Dictionary)->bool:
			return entry.id!="calendar:"+blocked_season and (blocked_season!="summer" or entry.id not in ["farm_glass:watermelon","farm_glass_quality:watermelon"]))
		var alternate:Dictionary=Audit.reachable(remaining,Audit.start_items())
		var unavailable:="watermelon" if blocked_season=="summer" else "snow_trout"
		expect(not alternate.have.has(unavailable) and alternate.have.has(Audit.FESTIVAL_OPEN),"An alternate shared dish reaches the finale without "+unavailable)
		if blocked_season=="summer":
			expect(alternate.fired.has("farm_glass:tomato") and not alternate.fired.has("farm:tomato"),"Greenhouse tomatoes supply the opening salad without summer")
	var no_summer_or_glass:=convs.filter(func(entry:Dictionary)->bool:
		return entry.id!="calendar:summer" and entry.id!="build:"+World.GREENHOUSE_GLASS.LEGACY_ROOF)
	var blocked:Dictionary=Audit.reachable(no_summer_or_glass,Audit.start_items())
	expect(blocked.have.has(Audit.BOAT_READY) and not blocked.have.has(Audit.KITCHEN_OPEN),"Without summer or glass, tomatoes for the public kitchen are missing")
	var stocked:Dictionary=Audit.reachable(no_summer_or_glass,Audit.start_items()+["watermelon","tomato"])
	expect(stocked.fired.has("festival:serve:watermelon") and stocked.have.has(Audit.FESTIVAL_OPEN),"Stored watermelon and tomatoes can supply both tables after summer")

func test_annual_festivals(convs:Array) -> void:
	var start:=Audit.start_items()
	var lantern:=World.HUAZHAI
	var dragon:=World.DRAGON_BOAT
	var bank:=World.DRAGON_BANK
	var annual:=Audit.annual_festival_conversions()
	var by_id:={}
	for entry:Dictionary in annual:by_id[entry.id]=entry
	for year:int in [1,2]:
		var lantern_start:=((year-1)*lantern.YEAR_DAYS+lantern.FEST_DAY)*World.WEATHER.DAY_SECONDS+lantern.OPEN_START
		var dragon_start:=((year-1)*dragon.YEAR_DAYS+dragon.OPEN_FIRST)*World.WEATHER.DAY_SECONDS
		var replay_day:=((year-1)*lantern.YEAR_DAYS+lantern.REPLAY_DAY)*World.WEATHER.DAY_SECONDS
		expect(not lantern.calendar(lantern_start-1.0).can_start and lantern.calendar(lantern_start).can_start
			and lantern.calendar(replay_day).replay,"Lantern entry opens at sunset and supports later signups")
		expect(not dragon.calendar(dragon_start-1.0).can_start and dragon.calendar(dragon_start).phase=="open","Dragon racing waits for the first public date")
		var phase_after:=dragon_start+(dragon.OPEN_LAST-dragon.OPEN_FIRST+1)*World.WEATHER.DAY_SECONDS
		expect(dragon.calendar(phase_after).can_start and not bank.is_public({"region_id":dragon.REGION,"picnic":true,"time":phase_after}),"Racing replay does not reopen the riverbank stalls")
		for item:String in lantern.ALL_STALL_OFFERS:
			expect(by_id.has("buy:huazhai_stall:%s:%d"%[item,year])==lantern.stall_offers(lantern_start).has(item),"Only the current year's lantern stock can be bought")
		for item:String in [bank.CRAFT_ODD,bank.CRAFT_EVEN]:
			expect(by_id.has("dragon_bank:%s:%d"%[item,year])==bank.offers("crafts",dragon_start).has(item),"Only the current year's sachet is on sale")
	var no_picnic:=convs.filter(func(entry:Dictionary)->bool:return entry.id!="story:picnic")
	var locked:Dictionary=Audit.reachable(no_picnic,start)
	expect(not locked.have.has(lantern.KEEPSAKE) and not locked.have.has(dragon.KEEPSAKE),"Neither event reward skips the picnic")
	var no_public:=convs.filter(func(entry:Dictionary)->bool:
		return not str(entry.id).begins_with("calendar:huazhai_public:") and not str(entry.id).begins_with("calendar:dragon_public:"))
	var replays:Dictionary=Audit.reachable(no_public,start)
	expect(replays.have.has(lantern.KEEPSAKE) and replays.have.has(dragon.KEEPSAKE),"Both rewards can be earned after the public event")
	expect(replays.have.has(lantern.PLUM_LANTERN) and replays.have.has(lantern.WAVE_LANTERN)
		and not replays.have.has(bank.SNACK_ITEM) and not replays.have.has(bank.CRAFT_ODD) and not replays.have.has(bank.CRAFT_EVEN),
		"Lantern replay members may shop but dragon replay has no sales")
	var no_qualify:=convs.filter(func(entry:Dictionary)->bool:return entry.id!="dragon:finish_qualified")
	var unqualified:Dictionary=Audit.reachable(no_qualify,start)
	expect(unqualified.have.has(Audit.DRAGON_JOINED) and not unqualified.have.has(dragon.KEEPSAKE),"Joining a race by itself cannot give a boat model")

func test_moon_supper_supply(convs:Array) -> void:
	var start:=Audit.start_items()
	var supply:=World.MADOU_SUPPLY
	var moon:=World.MOON_SUPPER
	var delivered:Dictionary=Audit.reachable(convs,start)
	expect(delivered.have.has(Audit.MADOU_ARRIVED) and delivered.fired.has("moon:orchard:public")
		and delivered.fired.has("moon:orchard:replay"),"Madou supplies both forms of the supper")
	var warehouse_cuts:=["story:salt_letter","transit:madou","calendar:madou","madou:pack","madou:dispatch","madou:arrive"]
	for row in supply.ROWS:warehouse_cuts.append("madou:pick:%d"%row)
	for id:String in warehouse_cuts:
		var remaining:=convs.filter(func(entry:Dictionary)->bool:return entry.id!=id)
		var cut:Dictionary=Audit.reachable(remaining,start)
		expect(not cut.have.has(Audit.MADOU_ARRIVED) and not cut.fired.has("moon:orchard:public")
			and not cut.fired.has("moon:orchard:replay") and cut.have.has(moon.KEEPSAKE),
			"Removing %s blocks the crate but the hosted feast still supplies fruit"%id)
	var without_local:=convs.filter(func(entry:Dictionary)->bool:return entry.id!="moon:pick_at_table")
	var remote:Dictionary=Audit.reachable(without_local,start)
	expect(remote.have.has(moon.KEEPSAKE),"Arrived orchard fruit can supply the whole keepsake path")
	for id:String in ["moon:plate","moon:invite","moon:finish"]:
		var remaining:=convs.filter(func(entry:Dictionary)->bool:return entry.id!=id)
		var cut:Dictionary=Audit.reachable(remaining,start)
		expect(not cut.have.has(moon.KEEPSAKE),"The keepsake requires "+id)
	var no_public:=convs.filter(func(entry:Dictionary)->bool:return entry.id!="calendar:moon_public")
	var replay:Dictionary=Audit.reachable(no_public,start)
	expect(not replay.fired.has("moon:orchard:public") and replay.fired.has("moon:orchard:replay")
		and replay.have.has(moon.KEEPSAKE),"A late guest can serve the shipped pomelo and earn the memento")
	var dispatch_time:int=moon.OPEN_FIRST*supply.DAY_MINUTES+600
	var crate:={}
	for fruit:int in supply.ripe(1):crate=supply.apply(crate,"pick",str(fruit),dispatch_time).state
	crate=supply.apply(crate,"pack","",dispatch_time).state
	crate=supply.apply(crate,"dispatch","",dispatch_time).state
	var wait_minutes:int=0
	for entry:Dictionary in Audit.moon_supper_conversions():
		if entry.id=="madou:arrive":wait_minutes=entry.wait_minutes
	expect(wait_minutes>0 and not supply.view(crate,dispatch_time+wait_minutes-1).arrived
		and supply.view(crate,dispatch_time+wait_minutes).arrived,"Crates become usable only after the authority's shipment delay")
	expect(not supply.view(crate,dispatch_time+supply.DAY_MINUTES*supply.YEAR_DAYS).arrived,"Last year's crate cannot serve this year's supper")

func test_winter_solstice_supply(convs:Array) -> void:
	var start:=Audit.start_items()
	var solstice:=World.WINTER_SOLSTICE
	var reward:String=solstice.KEEPSAKE
	var cuts:={"public":"solstice:join:replay","replay":"solstice:join:public"}
	for phase:String in cuts:
		var without_other:=convs.filter(func(entry:Dictionary)->bool:return entry.id!=cuts[phase])
		var route:Dictionary=Audit.reachable(without_other,start)
		expect(route.have.has(reward),"The bowl can be earned in "+phase)
		var steps:=["roll_red:"+phase,"roll_white:"+phase,"boil:"+phase,"scoop:"+phase]
		steps.append_array(["take","deliver"] if phase=="public" else ["gift"])
		for step:String in steps:
			var remaining:=without_other.filter(func(entry:Dictionary)->bool:return entry.id!="solstice:"+step)
			var blocked:Dictionary=Audit.reachable(remaining,start)
			expect(not blocked.have.has(reward),"The %s bowl still requires %s"%[phase,step])
	var early:=convs.filter(func(entry:Dictionary)->bool:return entry.id!="story:picnic")
	expect(not Audit.reachable(early,start).have.has(reward),"Neither winter feast is accessible before the picnic")
	var open:float=solstice.OPEN_FIRST*World.WEATHER.DAY_SECONDS+600.0
	var record:={}
	var cook:="seasonal-cook"
	var courier:="seasonal-courier"
	expect(solstice.apply(record,cook,"join",open).ok and solstice.apply(record,courier,"join",open).ok,"Cook and courier join the shared table")
	for color:String in solstice.COLORS:
		for count in solstice.PER_COLOR:
			expect(solstice.apply(record,cook,"roll",open,color).ok,"The table supplies the right quantity of each color")
	expect(solstice.apply(record,cook,"boil",open).ok,"A red-and-white batch begins to cook")
	var boil_minutes:int=0
	for entry:Dictionary in Audit.winter_solstice_conversions():
		if entry.id=="solstice:scoop:public":boil_minutes=entry.wait_minutes
	expect(boil_minutes>0 and not solstice.apply(record,cook,"scoop",open+boil_minutes-1).ok,"Scoop refuses before the audit's wait time")
	var ready:=open+boil_minutes
	expect(solstice.apply(record,cook,"scoop",ready).ok and solstice.apply(record,courier,"take",ready,"milu").ok,"The cooked batch can be portioned and carried")
	expect(not solstice.apply(record,cook,"claim",ready).ok,"Preparing and carrying bowls alone grants no reward")
	expect(solstice.apply(record,courier,"deliver",ready,"milu").ok,"The courier serves one bowl")
	expect(solstice.apply(record,cook,"claim",ready).ok and solstice.apply(record,courier,"claim",ready).ok,"The first delivery qualifies the cook and courier")

func test_skill_progression(convs:Array) -> void:
	var cases:={
		Audit.skill("farming",World.SEED_MAKER_LEVEL):["build:seed_maker"],
		Audit.skill("farming",World.MEDIUM_SPRINKLER_LEVEL):["build:medium_sprinkler","assemble:medium_sprinkler_kit","build:medium_sprinkler_kit"],
		Audit.skill("farming",World.LARGE_SPRINKLER_LEVEL):["build:large_sprinkler","assemble:large_sprinkler_kit","build:large_sprinkler_kit"],
		Audit.skill("farming",World.MASTER_FARMING_LEVEL):["build:master_flower_bed"],
		Audit.skill("crafting",World.WORKSHOP_LEVEL):["workshop_upgrade","build:"+Industry.ASSEMBLY_TABLE],
		Audit.skill("crafting",10):["build:author_sign","build:author_shelf"],
		Audit.skill("gathering",World.SAPLING_RECOVERY_LEVEL):["remove:mature_sapling"],
		Audit.skill("angling",World.Collections.FISH_DISPLAY_LEVEL):["build:fish_display"],
		Audit.skill("exploration",World.EXPEDITION_TENT_LEVEL):["build:expedition_tent"],
	}
	var start:=Audit.start_items()
	var with_gifted_kits:=start+["medium_sprinkler_kit","large_sprinkler_kit"]
	for gate:String in cases:
		var without:=convs.filter(func(entry:Dictionary)->bool:return not entry.out.has(gate))
		var cut:Dictionary=Audit.reachable(without,with_gifted_kits)
		for id:String in cases[gate]:
			expect(not cut.fired.has(id),"%s stays unavailable without %s"%[id,gate])
	var last_visit:="visit_mine:%d"%World.EXPLORATION_LEVEL_THRESHOLDS[World.EXPEDITION_TENT_LEVEL-1]
	var revisiting:=convs.filter(func(entry:Dictionary)->bool:return entry.id!=last_visit)
	var partial:Dictionary=Audit.reachable(revisiting,start)
	expect(partial.have.has(Audit.mine(15)) and not partial.fired.has("build:expedition_tent"),"Opening a floor without visiting it does not replace the missing exploration point")
	for entry:Dictionary in Audit.training_conversions():
		if not entry.has("training_points"):continue
		var parts:PackedStringArray=entry.id.split(":")
		var current:int=entry.training_points
		var level:int=int(parts[2])
		var lower:int
		var reached:int
		match parts[1]:
			"farming":
				lower=World.farming_level({"harvests":current-1})
				reached=World.farming_level({"harvests":current})
			"crafting":
				lower=World.crafting_level({"crafting_points":current-1})
				reached=World.crafting_level({"crafting_points":current})
			"gathering":
				lower=World.gathering_level({"gathering_points":current-1})
				reached=World.gathering_level({"gathering_points":current})
			"angling":
				lower=World.Collections.angling_level({"fish_caught":current-1})
				reached=World.Collections.angling_level({"fish_caught":current})
			"exploration":
				lower=World.exploration_level(current-1)
				reached=World.exploration_level(current)
		expect(lower==level-1 and reached==level,"%s uses the live game threshold"%entry.id)

func test_supply_box_progression(convs:Array) -> void:
	var actions:=["craft:supply_box_kit","build:supply_box"]
	var bobo:="bobo:rest_report"
	var explorer:="supply_box:exploration"
	for route:String in [bobo,explorer]:
		var other_route_removed:=convs.filter(func(entry:Dictionary)->bool:return entry.id!=route)
		var unlocked:Dictionary=Audit.reachable(other_route_removed,Audit.start_items())
		for id:String in actions:
			expect(unlocked.fired.has(id),"%s can be reached independently of %s"%[id,route])
	var last_visit:="visit_mine:%d"%World.EXPLORATION_LEVEL_THRESHOLDS[World.SUPPLY_BOX_LEVEL-1]
	for blocked_route:String in ["bobo:daily_talks","bobo:rest_sign","bobo:rest_box",bobo,last_visit]:
		var other_route:=bobo if blocked_route==last_visit else explorer
		var cut:=convs.filter(func(entry:Dictionary)->bool:return entry.id not in [blocked_route,other_route])
		var locked:Dictionary=Audit.reachable(cut,Audit.start_items()+["supply_box_kit"])
		for id:String in actions:
			expect(not locked.fired.has(id),"%s remains locked with a borrowed kit when %s and %s are missing"%[id,blocked_route,other_route])

func test_certificate(convs:Array) -> void:
	var result:Dictionary=Audit.certificate(convs)
	expect(result.violations.is_empty(),"no conversion turns bought goods into more value: %s"%str(result.violations))
	expect(result.stable,"values settle (no loop that multiplies items or coins); rounds=%d"%int(result.rounds))
	var gaps:Array=Audit.certificate_gaps(convs,result.value)
	expect(gaps.is_empty(),"every untimed conversion is value-non-increasing: %s"%str(gaps))
	var value:Dictionary=result.value
	expect(is_equal_approx(float(value[Audit.COIN]),1.0),"a coin is worth one coin")
	var untimed:=0
	for entry:Dictionary in convs:
		if entry.timed:continue
		untimed+=1
		# 逐條再算一次（不經過 certificate_gaps）。
		var out_value:=0.0
		for item:String in entry.out:out_value+=float(value.get(item,0.0))*float(entry.out[item])
		var in_value:=0.0
		for item:String in entry["in"]:in_value+=float(value.get(item,0.0))*float(entry["in"][item])
		expect(out_value<=in_value+0.0001,"%s: out %.3f <= in %.3f"%[entry.id,out_value,in_value])
	expect(untimed>150,"the certificate covers the untimed conversions (%d)"%untimed)
	for item:String in value:
		expect(is_finite(float(value[item])) and float(value[item])>=0.0,"value of %s is finite"%item)
		if item!=Audit.COIN and not Audit.is_gate(item):
			expect(float(value[item])>=Audit.FLOOR-0.000001,"value of %s is positive"%item)
	# 買得到的東西，價值不超過買價；賣得掉的東西，價值不低於賣價。
	for item:String in result.caps:
		expect(float(value[item])<=float(result.caps[item])+0.0001,"%s is worth no more than its price"%item)
	for item:String in Audit.sale_table():
		expect(float(value[item])>=float(Audit.best_sale(item))-0.0001,"%s is worth at least its best sale"%item)
	print("ECON NOTE certificate rounds=%d untimed=%d"%[int(result.rounds),untimed])

## 把真實模型改壞一點，確認檢查會亮。
func test_counterfactuals(convs:Array) -> void:
	var c:=Audit.COIN
	# 糖在田尾賣 40；如果糖能以 50 出貨。
	var sugar:=convs.duplicate()
	sugar.append(Audit.conv("sell:sugar","sell",{"sugar":1},{c:50}))
	var result:Dictionary=Audit.certificate(sugar)
	expect(not result.stable and "sell:sugar" in ids_of(result.violations),"selling sugar above its shop price is caught")
	sugar[sugar.size()-1]=Audit.conv("sell:sugar","sell",{"sugar":1},{c:40})
	result=Audit.certificate(sugar)
	expect(result.stable and Audit.certificate_gaps(sugar,result.value).is_empty(),"selling sugar at its shop price is neutral")
	# 種子能以高於買價賣出。
	var seeds:=convs.duplicate()
	seeds.append(Audit.conv("sell:radish_seed","sell",{"radish_seed":1},{c:int(World.CROPS.radish.seed_price)+1}))
	result=Audit.certificate(seeds)
	expect(not result.stable and "sell:radish_seed" in ids_of(result.violations),"selling seeds above the stall price is caught")
	# 樹苗能賣 21（買 20）。
	var sapling:=convs.duplicate()
	sapling.append(Audit.conv("sell:sapling","sell",{"sapling":1},{c:Audit.SAPLING_PRICE+1}))
	result=Audit.certificate(sapling)
	expect(not result.stable,"selling saplings above the stall price is caught")
	# 蘭陽育苗 1 換 3：樹苗只要能賣 1 鈴幣，就會越換越多。
	sapling[sapling.size()-1]=Audit.conv("sell:sapling","sell",{"sapling":1},{c:1})
	result=Audit.certificate(sapling)
	expect(result.stable and Audit.certificate_gaps(sapling,result.value).is_empty(),"a 1-coin sapling is still covered by the fibre and wood the nursery takes")
	# 拆除多退一塊木材。
	var refund:=convs.duplicate()
	for index in refund.size():
		if refund[index].id=="remove:floor":refund[index]=Audit.conv("remove:floor","remove",{Audit.built("floor"):1},{"wood":3})
	result=Audit.certificate(refund,200)
	expect(not result.stable,"a demolition refund above the build cost is caught")
	# 木板能鋸回更多木材。
	var saw:=convs.duplicate()
	saw.append(Audit.conv("unsaw","process",{"plank":1},{"wood":3}))
	result=Audit.certificate(saw,200)
	expect(not result.stable,"plank -> 3 wood against 4 wood -> 2 planks is caught")
	saw[saw.size()-1]=Audit.conv("unsaw","process",{"plank":1},{"wood":2})
	result=Audit.certificate(saw)
	expect(result.stable and Audit.certificate_gaps(saw,result.value).is_empty(),"plank -> 2 wood is exactly neutral")
	# 待修陶罐不用陶土就能修好：罐子可以無限重複使用，但每次仍要一份茶，不是套利。
	var jar:=convs.duplicate()
	jar.append(Audit.conv("free_repair","tea",{"tea_spent_jar":1},{"tea_jar":1}))
	result=Audit.certificate(jar)
	expect(result.stable and Audit.certificate_gaps(jar,result.value).is_empty(),"free jar repair is still bounded by tea leaves")
	# 陶土能換回比原本更多的石材。
	jar[jar.size()-1]=Audit.conv("clay_to_stone","tea",{"clay":1},{"stone":3})
	result=Audit.certificate(jar,200)
	expect(not result.stable,"clay -> 3 stone against 2 stone -> clay is caught")
	var reach:Dictionary=Audit.reachable(convs,Audit.start_items())
	expect(reach.have.has("glass"),"glass is obtainable in the real model")

func test_seed_returns() -> void:
	var returns:Dictionary=Audit.seed_returns()
	expect(returns.size()==World.CROPS.size(),"every crop has a seed-return entry")
	var above_one:={}
	for seed_item:String in returns:
		var routes:Array=returns[seed_item]
		expect(not routes.is_empty(),"%s has a way back to seed"%seed_item)
		for route:Dictionary in routes:
			if route.via=="seed_maker":
				expect(float(route.ratio)<=1.0+0.000001,"seed machine returns at most one %s per packet planted (%.2f)"%[seed_item,float(route.ratio)])
			if float(route.ratio)>1.0+0.000001:above_one[seed_item+":"+str(route.via)]=float(route.ratio)
	expect(above_one.is_empty(),"no seed route multiplies packets: %s"%str(above_one))
	for kind:String in Flower.SEEDS:
		expect(Audit.best_sale(str(Flower.SEEDS[kind]))==0,"%s seed cannot be sold"%kind)
	print("ECON NOTE seed routes above 1.0: %s"%str(above_one))

func test_farming_and_prices() -> void:
	var prices:Dictionary=Audit.sale_table()
	for kind:String in World.CROPS:
		var crop:Dictionary=World.CROPS[kind]
		var lifetime:=int(crop.yield)*int(crop.get("cycles",1))
		expect(int(crop.seed_price)>0 and lifetime>0,"%s has a seed price and a harvest"%kind)
		if prices.has(kind):
			expect(lifetime*int(prices[kind])>=int(crop.seed_price),"growing %s to the end sells for at least the seed price (%d vs %d)"%[kind,lifetime*int(prices[kind]),int(crop.seed_price)])
		expect(not prices.has(kind+"_seed"),"%s seed has no sale price"%kind)
	for item:String in prices:
		expect(int(prices[item])>0,"%s sale price is positive"%item)
		expect(World.NAMES.has(item),"priced item exists: %s"%item)
	# 單品購買：買得到的東西都賣不掉。組合購買（如根菜組）：整組賣出的總收入必須低於購買價。
	for entry:Dictionary in Audit.conversions():
		if entry.kind!="buy":continue
		if entry.out.size()==1 and int(entry.out.values()[0])==1:
			for item:String in entry.out:
				expect(Audit.best_sale(item)==0,"bought item cannot be sold back: %s"%item)
			continue
		var revenue:=0
		for item:String in entry.out:revenue+=Audit.best_sale(item)*int(entry.out[item])
		var cost:=int(entry["in"].get(Audit.COIN,0))
		expect(cost>0 and revenue<cost,"bundle %s sale revenue %d is below purchase %d"%[entry.id,revenue,cost])

## 不算失敗、給平衡檢查看的清單。
func report(convs:Array) -> void:
	var losing:Array=Audit.losing_recipes()
	var lines:=[]
	for entry:Dictionary in losing:lines.append("%s %d->%d"%[entry.id,int(entry.in_sale),int(entry.out_sale)])
	lines.sort()
	print("ECON NOTE recipes selling for less than their ingredients (%d): %s"%[lines.size(),"; ".join(lines)])
	var prices:Dictionary=Audit.sale_table()
	var unsold:=[]
	for item:String in World.NAMES:
		if not prices.has(item) and not item.ends_with("_seed") and not item.ends_with("_kit"):unsold.append(item)
	unsold.sort()
	print("ECON NOTE items with no sale price (%d, seeds and kits omitted): %s"%[unsold.size(),", ".join(unsold)])
	var kinds:={}
	for entry:Dictionary in convs:kinds[entry.kind]=int(kinds.get(entry.kind,0))+1
	print("ECON NOTE conversions by kind: %s"%str(kinds))
