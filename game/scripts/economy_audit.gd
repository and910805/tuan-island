extends RefCounted
## T093 經濟、配方與解鎖依賴檢查的模型。只給 tests/test_economy_audit.gd 與稽核用，
## 遊戲流程不呼叫、不讀寫存檔。
##
## 把「拿什麼換到什麼」寫成一張轉換表（conversions），再做三件事：
##   1. reachable()：從新角色的起始背包出發，哪些物品與解鎖拿得到（沒有來源的必要
##      材料、互相等待的解鎖都會留在拿不到的那一邊）。
##   2. certificate()：替每個物品找一個「價值」，讓所有不靠時間的轉換（工作台、料理、
##      加工、買、賣、建造與拆除…）都不會讓總價值變多。找得到就證明：不靠採集、種植、
##      釣魚、採礦、畜養這些要花時間的來源，沒有任何一組轉換可以憑空多出鈴幣或物品。
##   3. seed_returns()：一包種子種到底，再全部換回種子，會變成幾包。
##
## 資料來源：能直接讀常數的都讀常數（World.CRAFT／RECIPES／BUILD／CROPS／FISH／
## OTHER_SALES、Industry.PROCESS、SeedMaker.recipes、Mines.COSTS／ORES／YIELDS／finds、
## 各模組的成本表）。寫在動作程式裡、沒有常數表的規則（採集量、茶陶、種子攤的樹苗價…）
## 是照程式手抄的，逐條標了出處；那些規則改了，這裡要跟著改。
##
## 章節順序涵蓋渡口野餐、北線首次轉乘、茶陶比較與田尾花圃。其他交通支線、章節、
## 露天作物納入季節等待，另有玻璃棚與田尾全年育苗床。其他天候、地塊權限與每日上限仍視為已滿足；
## 技能涵蓋下列設備與配方的一條有效練等路線。
## 實際數量與時間由 World 旅程另外驗證。

const World=preload("res://scripts/world.gd")
const Industry=preload("res://scripts/industry.gd")
const Shipping=preload("res://scripts/shipping.gd")
const Market=preload("res://scripts/market_stall.gd")
const SeedMaker=preload("res://scripts/seed_maker.gd")
const Mines=preload("res://scripts/mine_depths.gd")
const MineDrill=preload("res://scripts/mine_drill.gd")
const Forestry=preload("res://scripts/forestry.gd")
const Waterworks=preload("res://scripts/waterworks.gd")
const Bobo=preload("res://scripts/bobo_workshop.gd")
const Tea=preload("res://scripts/tea_ceramics.gd")
const Flower=preload("res://scripts/flower_nursery.gd")
const Salt=preload("res://scripts/salt_pan.gd")
const SaltRevisit=preload("res://scripts/salt_revisit.gd")
const Livestock=preload("res://scripts/livestock.gd")
const Lanyang=preload("res://scripts/lanyang_life.gd")
const StationLife=preload("res://scripts/station_life.gd")
const Village=preload("res://scripts/village.gd")
const ChapterOne=preload("res://scripts/chapter_one.gd")
const PublicKitchen=preload("res://scripts/public_kitchen.gd")
const TableWarmer=preload("res://scripts/table_warmer.gd")
const Outlying=preload("res://scripts/outlying_commissions.gd")
const JinguashiRevisit=preload("res://scripts/jinguashi_revisit.gd")
const Jinguashi=preload("res://scripts/jinguashi.gd")
const GoldPanning=preload("res://scripts/gold_panning.gd")
const OreRoute=preload("res://scripts/ore_route.gd")
const PortErrand=preload("res://scripts/port_errand.gd")
const Souvenir=preload("res://scripts/souvenir_exchange.gd")
const Goals=preload("res://scripts/resident_goals.gd")
const Bond=preload("res://scripts/resident_bond.gd")
const Shop=preload("res://scripts/xiaoli_shop.gd")

## 假物品：鈴幣、時間（任何要等、要走、有冷卻或每日上限的來源都吃一份），以及
## "@built:<種類>"、"@mine:<層>"、"@hoist" 這些解鎖。
const COIN:="@coin"
const TIME:="@time"
const HOIST:="@hoist"
const GARDEN_DONE:="@flower_garden"
const PICNIC_DONE:="@progress:picnic"
const FIRST_SHIPMENT:="@progress:first_shipment"
const FIRST_IRRIGATION:="@progress:first_irrigation"
const CHAPTER_ONE_DONE:="@progress:chapter_one_complete"
const TEA_LETTER:="@progress:tea_letter"
const TEA_POTTER:="@progress:tea_potter"
const TEA_FIBER_TRIAL:="@progress:tea_fiber"
const TEA_JAR_TRIAL:="@progress:tea_jar"
const TEA_RETURN:="@progress:tea_return"
const TEA_COMPARISON:="@progress:tea_comparison"
const TIANWEI_LETTER:="@progress:tianwei_letter"
const TIANWEI_VISIT:="@progress:visit:tianwei"
const TIANWEI_INTRO:="@progress:tianwei_intro"
const TIANWEI_ORDER:="@progress:tianwei_order"
const TIANWEI_COMPLETE:="@progress:tianwei_complete"
const SALT_LETTER:="@progress:salt_letter"
const SALT_INTRO:="@progress:salt_intro"
const SALT_GATES:="@progress:salt_gates"
const SALT_HAND_RAKED:="@progress:salt_hand_raked"
const SALT_WHEEL_RAKED:="@progress:salt_wheel_raked"
const SALT_AUTO_RAKED:="@progress:salt_auto_raked"
const SALT_LOT:="@progress:salt_lot"
const SALT_ORDER:="@progress:salt_order"
const SALT_COMPLETE:="@progress:salt_complete"
const DOCK_REPAIRED:="@progress:dock_repaired"
const BOAT_READY:="@progress:boat_ready"
const JIBEI_WEIR_WATCHED:="@progress:jibei_weir_watched"
const CANAL_REPAIRED:="@progress:lanyang_canal_repaired"
const KITCHEN_REGISTERED:="@progress:public_kitchen_registered"
const KITCHEN_OPEN:="@progress:public_kitchen_open"
const FESTIVAL_PROJECTS:="@progress:festival_projects"
const FESTIVAL_MEAL:="@progress:festival_meal"
const FESTIVAL_LIGHTS:="@progress:festival_lights"
const FESTIVAL_OPEN:="@progress:festival_open"
const DEER_SEEN:="@progress:windbell_deer_seen"
const HUAZHAI_JOINED:="@progress:huazhai_joined"
const DRAGON_JOINED:="@progress:dragon_boat_joined"
const DRAGON_QUALIFIED:="@progress:dragon_boat_qualified"
const MADOU_ARRIVED:="@progress:madou_crate_arrived"
const MOON_POMELO:="@progress:moon_pomelo"
const MOON_INVITED:="@progress:moon_guest_invited"
const SOLSTICE_EARNED:="@progress:solstice_earned"
const FISHING_DAYLIGHT:="@progress:fishing_daylight"
const FISHING_BAMBOO_MORNING:="@progress:fishing_bamboo_morning"
const SUPPLY_BOX_UNLOCK:="@progress:supply_box"
const BOBO_TRUST:="@progress:bobo_trust"
const BOBO_REST_SIGN:="@progress:bobo_rest_sign"
const BOBO_REST_BOX:="@progress:bobo_rest_box"
const WORKSHOP_DONE:="@workshop_upgrade"
const BOARD_REPAIRED:="@board_repaired"
const BRIDGE_FOUNDATION:="@bridge_foundation"
const BRIDGE_OPEN:="@bridge_open"
const COW_ADOPTED:="@cow_adopted"
const XIAOLI_SIGN_HUNG:="@xiaoli_sign_hung"
const PICK:="reinforced_pick"
const FIRST_TRANSFERS:=[
	["home","ferry","toucheng"], ["toucheng","rail","ruifang"],
	["ruifang","bus","jiufen"], ["jiufen","shuttle","jinguashi"],
	["ruifang","rail","maokong"], ["maokong","transfer","yingge"],
	["yingge","transfer","tianwei"],
	["tianwei","transfer","beimen"],
]
const EPS:=0.000001
## certificate() 給每個真實物品的最低價值：讓「沒有價目的東西互相越換越多」也會被抓到。
const FLOOR:=0.01

## world.gd join()：新角色的背包與鈴幣（手抄）。
const START:={"wood":12,"stone":4,"fiber":10,"radish_seed":5,"lettuce_seed":3,"wheat_seed":3,"sapling":2}
## world.gd 種子攤 buy sapling（手抄，程式裡是寫死的 20）。
const SAPLING_PRICE:=20
## 回訪紀念物（各回訪模組完成時給一個，手抄）；huazhai_keepsake_lantern＝花宅燈路首次終曲的紀念（每人一次）。
const MEMENTO_KITS:=[World.PINGLIN_WINTER_TEA.REWARD,World.XINGANG_TILE_DAY.REWARD,World.QIGU_BIRD_DAY.REWARD,World.LANYANG_CANAL_DAY.REWARD,World.WANGAN_STAR_NIGHT.REWARD,World.NANLIAO_KITE_ART.CHARM,"pingxi_wish_lamp","water_share_plaque_kit","mine_lantern_kit","tea_ware_kit","salt_basket_kit","huazhai_keepsake_lantern","dragon_boat_model","pomelo_platter","solstice_pattern_bowl","salt_mirror_tray","rail_desk_lamp","two_tone_tea_cup","flower_cart_mini","weir_scene_tray",World.DONGSHI_OYSTER.KEEPSAKE,
	World.NANLIAO_TIDE.REWARD,World.DONGGANG_SHIPWRIGHT.REWARD,World.WANGAN_DRIFT_POST.REWARD,
	World.XINPU_DAY.REWARD,World.YUANLI_DAY.REWARD,World.MAGONG_FIREWORKS.REWARD,
	preload("res://scripts/chishang_rice_feast.gd").REWARD,preload("res://scripts/sanyi_wood_grain_day.gd").REWARD,
	preload("res://scripts/fucheng_qixi_day.gd").REWARD]
## world.gd craft 的前置（手抄）：採掘機要先開到第 5 層、水力加工台要先開到第 4 層。
const CRAFT_NEEDS:={"mine_drill_kit":5,"waterworks_kit":4}

## 持有即可使用的工具。動作不扣除工具，所以不列為消耗或經濟轉換。
const TOOL_USES:={
	"pick":World.MINING_PICKS,
	"axe":World.FORESTRY_AXES,
	"hoe":World.FARM_HOES,
	"water":World.WATERING_CANS,
	"fish":World.FishingTracking.ROD_TIERS,
	"seed":World.SEED_POUCHES,
	"harvest":World.HARVEST_SICKLES,
}

static func built(kind:String) -> String:
	return "@built:"+kind

static func mine(depth:int) -> String:
	return "@mine:%d"%depth

static func is_pseudo(item:String) -> bool:
	return item.begins_with("@")

## 解鎖本身沒有價值、也不會被消耗（只出現在 needs）。
static func is_gate(item:String) -> bool:
	return item in [HOIST,XIAOLI_SIGN_HUNG,GARDEN_DONE] or item.begins_with("@mine:") or item.begins_with("@progress:") or item.begins_with("@skill:")

static func skill(id:String,level:int) -> String:
	return "@skill:%s:%d"%[id,level]

static func skill_source(id:String) -> String:
	return "@skill:%s:source"%id

static func visited(region:String) -> String:
	return "@progress:visit:"+region

static func season_available(season:String) -> String:
	return "@progress:season:"+season

static func crop_window(kind:String) -> String:
	return "@progress:grow_season:"+kind

static func calendar_conversions() -> Array:
	var result:=[]
	# Time can pass in any season. Removing wait conversions bounds the audit to
	# a specified season while leaving previously harvested inventory available.
	for season:String in World.WEATHER.SEASONS:
		result.append(conv("calendar:"+season,"unlock",{},{season_available(season):1},[],true))
	for kind:String in World.CROP_SEASONS:
		if kind in Flower.FLOWERS:continue
		for season:String in World.CROP_SEASONS[kind]:
			result.append(conv("calendar:grow:%s:%s"%[kind,season],"unlock",{},
				{crop_window(kind):1},[season_available(season)]))
	result.append(conv("calendar:daylight","unlock",{},{FISHING_DAYLIGHT:1},[],true))
	result.append(conv("calendar:bamboo_morning","unlock",{},{FISHING_BAMBOO_MORNING:1},[FISHING_DAYLIGHT],true))
	return result

static func building_skill_needs(kind:String) -> Array:
	var farming:int=World.sprinkler_level(kind)
	if farming>1:return [skill("farming",farming)]
	match kind:
		"seed_maker":return [skill("farming",World.SEED_MAKER_LEVEL)]
		"master_flower_bed":return [skill("farming",World.MASTER_FARMING_LEVEL)]
		"author_sign","author_shelf":return [skill("crafting",10)]
		"fish_display":return [skill("angling",World.Collections.FISH_DISPLAY_LEVEL)]
		"expedition_tent":return [skill("exploration",World.EXPEDITION_TENT_LEVEL)]
		"supply_box":return [SUPPLY_BOX_UNLOCK]
	return []

## Repeating a successful starter action can award skill progression. Exploration
## instead witnesses distinct mine visits; walking into one floor again adds no point.
static func training_conversions() -> Array:
	var result:=[]
	var levels:={
		"farming":[World.SEED_MAKER_LEVEL,World.MEDIUM_SPRINKLER_LEVEL,World.LARGE_SPRINKLER_LEVEL,World.MASTER_FARMING_LEVEL],
		"crafting":[World.WORKSHOP_LEVEL,10],
		"gathering":[World.SAPLING_RECOVERY_LEVEL],
		"angling":[World.Collections.FISH_DISPLAY_LEVEL],
	}
	var thresholds:={"farming":World.FARMING_LEVEL_THRESHOLDS,"crafting":World.CRAFTING_LEVEL_THRESHOLDS,
		"gathering":World.GATHERING_LEVEL_THRESHOLDS,"angling":World.Collections.ANGLING_THRESHOLDS}
	for id:String in levels:
		for level:int in levels[id]:
			var unlock:=skill(id,level)
			var training:=conv("train:%s:%d"%[id,level],"unlock",{},{unlock:1},[skill_source(id)],true)
			training.training_points=thresholds[id][level-1]
			result.append(training)
	var required_zones:int=World.EXPLORATION_LEVEL_THRESHOLDS[World.EXPEDITION_TENT_LEVEL-1]
	var visits:=[]
	for depth:int in range(1,required_zones+1):
		var discovered:="@skill:visited_mine:%d"%depth
		var needs:=[mine(depth)]
		if not visits.is_empty():needs.append(visits[-1])
		result.append(conv("visit_mine:%d"%depth,"unlock",{},{discovered:1},needs,true))
		visits.append(discovered)
	for level:int in [World.SUPPLY_BOX_LEVEL,World.EXPEDITION_TENT_LEVEL]:
		var threshold:int=World.EXPLORATION_LEVEL_THRESHOLDS[level-1]
		var exploration:=conv("train:exploration:%d"%level,"unlock",{},
			{skill("exploration",level):1},visits.slice(0,threshold),true)
		exploration.training_points=threshold
		result.append(exploration)
	return result

static func conv(id:String,kind:String,inputs:Dictionary,outputs:Dictionary,needs:Array=[],timed:bool=false) -> Dictionary:
	var taken:Dictionary=inputs.duplicate()
	if timed:taken[TIME]=1
	return {"id":id,"kind":kind,"in":taken,"out":outputs.duplicate(),"needs":needs.duplicate(),"timed":timed}

static func _add(target:Dictionary,item:String,amount:int) -> void:
	target[item]=int(target.get(item,0))+amount

static func sale_table() -> Dictionary:
	return Shipping.prices(World.CROPS,World.FISH,World.OTHER_SALES,true)

## 一個物品賣給系統最多能拿到的鈴幣：出貨箱價，或市集攤位在主題日的價（×1.3 進位）。
static func best_sale(item:String,prices:Dictionary={}) -> int:
	var table:Dictionary=prices if not prices.is_empty() else sale_table()
	var base:int=int(World.MARKET_MERCH.BASE_PRICES.get(item,table.get(item,0)))
	if base<=0:return 0
	var category:String=Market.category_of(item,table)
	if category.is_empty():return base
	var best:int=base
	for day_index in Market.THEMES.size():
		best=maxi(best,Market.price_for(base,category,day_index))
	return best

static func build_cost(kind:String) -> Dictionary:
	var cost:={}
	var entry:Dictionary=World.BUILD[kind]
	for key:String in entry:
		if key!="name":cost[key]=int(entry[key])
	return cost

static func salt_conversions() -> Array:
	var result:=[conv("story:salt_letter","quest",{},{SALT_LETTER:1},[TIANWEI_COMPLETE],true),
		conv("story:salt_intro","quest",{},{SALT_INTRO:1},[visited(Salt.REGION),SALT_LETTER],true)]
	var gates:=[]
	for index in Salt.GATE_ROWS.size():
		var gate:="@progress:salt_gate:%d"%index
		result.append(conv("salt:repair_gate:%d"%index,"quest",Salt.GATE_NEEDS_EACH,{gate:1},[SALT_INTRO],true))
		gates.append(gate)
	result.append(conv("salt:open_gates","unlock",{},{SALT_GATES:1},gates))
	result.append(conv("salt_pan","source",{},{"sea_salt":Salt.YIELD,SALT_HAND_RAKED:1},[SALT_INTRO,SALT_GATES],true))
	result.append(conv("salt:claim_lot","unlock",{},{SALT_LOT:1},[SALT_HAND_RAKED],true))
	var wheel:=built(Salt.KITS.wheel)
	var rake:=built(Salt.KITS.rake)
	var chest:=built("salt_collection_chest")
	result.append(conv("salt:install_wheel","build",{Salt.KITS.wheel:1},{wheel:1},[SALT_LOT]))
	result.append(conv("salt:wheel_harvest","source",{},{"sea_salt":Salt.YIELD,SALT_WHEEL_RAKED:1},[wheel],true))
	result.append(conv("salt:install_rake","build",{Salt.KITS.rake:1},{rake:1},[SALT_LOT,wheel]))
	result.append(conv("salt:place_chest","build",build_cost("chest"),{chest:1},[SALT_LOT]))
	result.append(conv("salt:auto_harvest","source",{},{"sea_salt":Salt.YIELD,SALT_AUTO_RAKED:1},[wheel,rake,chest],true))
	result.append(conv("salt:uninstall_rake","remove",{rake:1},{Salt.KITS.rake:1}))
	result.append(conv("salt:uninstall_wheel","remove",{wheel:1},{Salt.KITS.wheel:1}))
	result.append(conv("salt:remove_chest","remove",{chest:1},build_cost("chest")))
	result.append(conv("salt_order","quest",Salt.ORDER,{COIN:Salt.ORDER_PAY,SALT_ORDER:1},[SALT_AUTO_RAKED],true))
	result.append(conv("story:salt_report","quest",{},{SALT_COMPLETE:1},[SALT_ORDER],true))
	# All four seasonal packing lists use six batches and the same total materials.
	var packing_cost:={"sea_salt":SaltRevisit.TOTAL*SaltRevisit.LOT_SALT,"fiber":SaltRevisit.TOTAL*SaltRevisit.FIBER_PER_BASKET}
	result.append(conv("memento:"+SaltRevisit.BASKET_ITEM,"reward",packing_cost,{SaltRevisit.BASKET_ITEM:1},[SALT_HAND_RAKED],true))
	return result

static func coastal_conversions() -> Array:
	# Shared chapter milestones open the dock. A player's own flower order is
	# independent; it only gates that player's next story chapter in Beimen.
	var result:=[conv("dock:repair", "quest",World.DOCK_REPAIRS[0],{DOCK_REPAIRED:1},[CHAPTER_ONE_DONE,GARDEN_DONE],true),
		conv("dock:fit_boat","quest",World.DOCK_REPAIRS[1],{BOAT_READY:1},[DOCK_REPAIRED],true)]
	var bamboo:=visited(Outlying.REGION_BAMBOO)
	var spring:=visited(Outlying.REGION_SPRINGS)
	result.append(conv("transit:bamboo_trail","transit",{},{bamboo:1},[visited(Tea.MAOKONG),CHAPTER_ONE_DONE],true))
	result.append(conv("transit:springs_rail","transit",{},{spring:1},[visited("toucheng")],true))
	for id:String in Outlying.ids():
		var region:String=Outlying.DEFS[id].region
		result.append(conv("transit:boat:"+region,"transit",{},{visited(region):1},[BOAT_READY],true))
		result.append(conv("outlying:"+id,"quest",Outlying.DEFS[id].needs,
			{COIN:int(Outlying.DEFS[id].reward_coins)},[BOAT_READY,visited(region)],true))
	var jibei:=visited(World.TRANSIT.JIBEI_STOP)
	result.append(conv("transit:jibei","transit",{},{jibei:1},[BOAT_READY],true))
	result.append(conv("jibei:watch_weir","quest",{},{JIBEI_WEIR_WATCHED:1},[jibei,BOAT_READY],true))
	result.append(conv("memento:"+World.JIBEI_WEIR.KEEPSAKE,"reward",{},
		{World.JIBEI_WEIR.KEEPSAKE:1},[JIBEI_WEIR_WATCHED,BOAT_READY],true))
	return result

static func festival_conversions() -> Array:
	var lanyang:=visited(World.REGIONS.LANYANG)
	var result:=[conv("transit:lanyang","transit",{},{lanyang:1},[PICNIC_DONE],true)]
	var clearances:=[]
	for index in Lanyang.BLOCKAGES.size():
		var cleared:="@progress:lanyang_clear:%d"%index
		result.append(conv("lanyang:clear:%d"%index,"quest",{},{cleared:1},[lanyang],true))
		clearances.append(cleared)
	result.append(conv("lanyang:repair","quest",Lanyang.REPAIR_COST,{CANAL_REPAIRED:1},clearances,true))
	# Witness using the early small stove. The kitchen also accepts the C12 stove.
	result.append(conv("kitchen:register","quest",{built("stove"):1,built("long_bench"):2},
		{KITCHEN_REGISTERED:1},[PICNIC_DONE],true))
	result.append(conv("kitchen:open","quest",PublicKitchen.REQUIREMENTS,{KITCHEN_OPEN:1},[KITCHEN_REGISTERED],true))
	var projects:=[BRIDGE_OPEN,CANAL_REPAIRED,GARDEN_DONE,SALT_GATES,KITCHEN_OPEN,mine(5)]
	result.append(conv("festival:projects","unlock",{},{FESTIVAL_PROJECTS:1},projects))
	for dish:String in World.COMMUNITY.DISHES:
		var item:String=World.COMMUNITY.DISHES[dish]
		result.append(conv("festival:serve:"+dish,"quest",{item:World.COMMUNITY.HOTPOT_PORTIONS},
			{FESTIVAL_MEAL:1},[PICNIC_DONE],true))
	result.append(conv("festival:light_table","quest",{built("lamp"):2},{FESTIVAL_LIGHTS:1},[PICNIC_DONE],true))
	result.append(conv("festival:open","unlock",{},{FESTIVAL_OPEN:1},[FESTIVAL_PROJECTS,BOAT_READY,FESTIVAL_MEAL,FESTIVAL_LIGHTS]))
	result.append(conv(World.Deer.ACTION,"quest",{},{DEER_SEEN:1},[FESTIVAL_OPEN],true))
	return result

static func annual_festival_conversions() -> Array:
	var lantern:=World.HUAZHAI
	var dragon:=World.DRAGON_BOAT
	var bank:=World.DRAGON_BANK
	var result:=[]
	var lanyang:=visited(World.REGIONS.LANYANG)
	var day_seconds:float=World.WEATHER.DAY_SECONDS
	for year:int in [1,2]:
		var lantern_open:="@progress:huazhai_public:%d"%year
		var lantern_replay:="@progress:huazhai_replay:%d"%year
		var lantern_time:=((year-1)*lantern.YEAR_DAYS+lantern.FEST_DAY)*day_seconds+lantern.OPEN_START
		var dragon_open:="@progress:dragon_public:%d"%year
		var dragon_time:=((year-1)*dragon.YEAR_DAYS+dragon.OPEN_FIRST)*day_seconds
		result.append(conv("calendar:huazhai_public:%d"%year,"unlock",{},{lantern_open:1},[PICNIC_DONE,season_available("spring")],true))
		result.append(conv("huazhai:join_public:%d"%year,"quest",{},{HUAZHAI_JOINED:1},[lantern_open],true))
		result.append(conv("huazhai:join_replay:%d"%year,"quest",{},{HUAZHAI_JOINED:1,lantern_replay:1},[PICNIC_DONE],true))
		for item:String in lantern.stall_offers(lantern_time):
			var price:int=lantern.ALL_STALL_OFFERS[item]
			result.append(conv("buy:huazhai_stall:%s:%d"%[item,year],"buy",{COIN:price},{item:1},[lantern_open],true))
			result.append(conv("buy:huazhai_replay:%s:%d"%[item,year],"buy",{COIN:price},{item:1},[lantern_replay],true))
		result.append(conv("calendar:dragon_public:%d"%year,"unlock",{},{dragon_open:1},[lanyang,season_available("summer")],true))
		result.append(conv("dragon:join_public:%d"%year,"quest",{},{DRAGON_JOINED:1},[dragon_open],true))
		for site:String in ["snacks","crafts"]:
			var offers:Dictionary=bank.offers(site,dragon_time)
			for item:String in offers:
				result.append(conv("dragon_bank:%s:%d"%[item,year],"buy",{COIN:int(offers[item])},{item:1},[dragon_open],true))
	result.append(conv("dragon:join_replay","quest",{},{DRAGON_JOINED:1},[lanyang],true))
	result.append(conv("dragon:finish_qualified","quest",{},{DRAGON_QUALIFIED:1},[DRAGON_JOINED],true))
	result.append(conv("memento:"+lantern.KEEPSAKE,"reward",{},{lantern.KEEPSAKE:1},[HUAZHAI_JOINED],true))
	result.append(conv("memento:"+dragon.KEEPSAKE,"reward",{},{dragon.KEEPSAKE:1},[DRAGON_QUALIFIED],true))
	return result

static func moon_supper_conversions() -> Array:
	var moon:=World.MOON_SUPPER
	var supply:=World.MADOU_SUPPLY
	var madou:=visited(World.MADOU.REGION)
	var orchard_open:="@progress:madou_orchard_open"
	var packed:="@progress:madou_crate_packed"
	var dispatched:="@progress:madou_crate_dispatched"
	var open:="@progress:moon_supper_public"
	var replay:="@progress:moon_supper_replay"
	var joined:="@progress:moon_supper_joined"
	var plated:="@progress:moon_plated"
	var finished:="@progress:moon_finished"
	var result:=[conv("transit:madou","transit",{},{madou:1},[visited(Salt.REGION),SALT_LETTER],true),
		conv("calendar:madou","unlock",{},{orchard_open:1},[madou,season_available("autumn")],true)]
	var picks:=[]
	for row in supply.ROWS:
		var picked:="@progress:madou_picked:%d"%row
		result.append(conv("madou:pick:%d"%row,"quest",{},{picked:1},[orchard_open],true))
		picks.append(picked)
	result.append(conv("madou:pack","quest",{},{packed:1},picks,true))
	result.append(conv("madou:dispatch","quest",{},{dispatched:1},[packed],true))
	var transit:=conv("madou:arrive","unlock",{},{MADOU_ARRIVED:1},[dispatched],true)
	transit.wait_minutes=supply.TRAVEL_MINUTES
	result.append(transit)
	result.append(conv("calendar:moon_public","unlock",{},{open:1},[PICNIC_DONE,season_available("autumn")],true))
	result.append(conv("calendar:moon_replay","unlock",{},{replay:1},[PICNIC_DONE],true))
	for phase:String in [open,replay]:
		var name:="public" if phase==open else "replay"
		result.append(conv("moon:join:"+name,"quest",{},{joined:1},[phase],true))
		# The orchard option can sign up and select the fruit in one interaction.
		result.append(conv("moon:orchard:"+name,"quest",{},{joined:1,MOON_POMELO:1},[phase,MADOU_ARRIVED],true))
	result.append(conv("moon:pick_at_table","quest",{},{MOON_POMELO:1},[joined],true))
	result.append(conv("moon:plate","quest",{},{plated:1},[MOON_POMELO],true))
	result.append(conv("moon:invite","quest",{},{MOON_INVITED:1},[plated],true))
	result.append(conv("moon:finish","quest",{},{finished:1},[joined],true))
	result.append(conv("memento:"+moon.KEEPSAKE,"reward",{},{moon.KEEPSAKE:1},[MOON_INVITED,finished],true))
	return result

static func winter_solstice_conversions() -> Array:
	var solstice:=World.WINTER_SOLSTICE
	var result:=[]
	for phase:String in ["public","replay"]:
		var joined:="@progress:solstice_joined:"+phase
		var red:="@progress:solstice_red:"+phase
		var white:="@progress:solstice_white:"+phase
		var boiling:="@progress:solstice_boiling:"+phase
		var bowls:="@progress:solstice_bowls:"+phase
		var needs:=[PICNIC_DONE]
		if phase=="public":needs.append(season_available("winter"))
		result.append(conv("solstice:join:"+phase,"quest",{},{joined:1},needs,true))
		result.append(conv("solstice:roll_red:"+phase,"quest",{},{red:1},[joined],true))
		result.append(conv("solstice:roll_white:"+phase,"quest",{},{white:1},[joined],true))
		result.append(conv("solstice:boil:"+phase,"quest",{},{boiling:1},[red,white],true))
		var scoop:=conv("solstice:scoop:"+phase,"quest",{},{bowls:1},[boiling],true)
		scoop.wait_minutes=solstice.BOIL_MINUTES
		result.append(scoop)
		if phase=="public":
			var carried:="@progress:solstice_carried"
			result.append(conv("solstice:take","quest",{},{carried:1},[bowls],true))
			result.append(conv("solstice:deliver","quest",{},{SOLSTICE_EARNED:1},[carried],true))
		else:
			result.append(conv("solstice:gift","quest",{},{SOLSTICE_EARNED:1},[bowls],true))
	result.append(conv("memento:"+solstice.KEEPSAKE,"reward",{},{solstice.KEEPSAKE:1},[SOLSTICE_EARNED],true))
	return result

## 全部的轉換。timed=true 的是要花時間的來源或一次性的獎勵，不列入 certificate()。
static func conversions() -> Array:
	var list:=[]
	var prices:=sale_table()
	# --- 工作台（world.gd craft）---
	for id:String in World.CRAFT:
		var recipe:Dictionary=World.CRAFT[id]
		var needs:=[built("bench")]
		if CRAFT_NEEDS.has(id):needs.append(mine(int(CRAFT_NEEDS[id])))
		if id=="supply_box_kit":needs.append(SUPPLY_BOX_UNLOCK)
		if id==Salt.KITS.wheel:needs.append(SALT_HAND_RAKED)
		if id==Salt.KITS.rake:needs.append(SALT_WHEEL_RAKED)
		list.append(conv("craft:"+id,"craft",recipe.ingredients,{id:int(recipe.yield)},needs))
	# --- 料理（world.gd RECIPES，石灶）---
	for id:String in World.RECIPES:
		var recipe:Dictionary=World.RECIPES[id]
		# C12: D05 / D14 exist only on the 2x2 公共廚房灶台 (their RECIPES numbers are the canonical ones).
		# The other dishes are modelled with the early stove's numbers; the canonical C12 variants of
		# D03/D04/D07/D09/D13/D15/D16 (KitchenStove.DISHES) are modelled as `cook_c12:` below.
		var station:=Industry.KITCHEN_STOVE if id in World.KITCHEN_STOVE.EXCLUSIVE else "stove"
		list.append(conv("cook:"+id,"cook",recipe.ingredients,{id:int(recipe.yield)},[built(station)]))
	# C12: the 2x2 公共廚房灶台 cooks the canonical D01-D16 numbers (the very table World.stove_recipes serves). A dish
	# whose ingredients or yield differ from the early stove's row above is its own conversion, so both are checked.
	# Seconds are modelled by neither; D05 / D14 are already `cook:` above (their RECIPES row IS the canonical one).
	var canonical:Dictionary=World.stove_recipes(Industry.KITCHEN_STOVE)
	for dish:Dictionary in World.KITCHEN_STOVE.DISHES:
		var dish_id:String=dish.id
		if dish_id in World.KITCHEN_STOVE.EXCLUSIVE:continue
		var early:Dictionary=World.RECIPES[dish_id]
		var c12:Dictionary=canonical[dish_id]
		if c12.ingredients==early.ingredients and int(c12["yield"])==int(early["yield"]):continue
		var needs:=[built(Industry.KITCHEN_STOVE)]
		if dish_id==World.KITCHEN_STOVE.FESTIVAL_DISH:needs.append(FESTIVAL_PROJECTS)
		list.append(conv("cook_c12:"+dish_id,"cook",c12.ingredients,{dish_id:int(c12["yield"])},needs))
	# --- 加工站（industry.gd PROCESS）與種子機（seed_maker.gd）---
	for id:String in Industry.PROCESS:
		var recipe:Dictionary=Industry.PROCESS[id]
		list.append(conv("process:"+id,"process",recipe.ingredients,{id:int(recipe.yield)},[built(str(recipe.station))]))
		if id in World.INDUSTRY.METAL_RECIPES:list.append(conv("smelter:"+id,"process",recipe.ingredients,{id:int(recipe.yield)},[built(World.INDUSTRY.SMELTER)]))
	var seed_recipes:Dictionary=SeedMaker.recipes(World.CROPS)
	for id:String in seed_recipes:
		var recipe:Dictionary=seed_recipes[id]
		list.append(conv("seed_maker:"+id,"process",recipe.ingredients,{id:int(recipe.yield)},[built("seed_maker")]))
	# --- 建造與拆除（拆除全額退回材料）---
	for kind:String in World.BUILD:
		var cost:=build_cost(kind)
		var needs:=building_skill_needs(kind)
		if kind=="glass_furnace":needs.append(HOIST)
		if kind==Industry.DYE_TABLE:needs.append(GARDEN_DONE)
		if kind==Industry.ASSEMBLY_TABLE:needs.append(WORKSHOP_DONE)
		if kind==Industry.STONE_WORKBENCH:needs.append(BOARD_REPAIRED)
		if kind in World.STONE_WORKSHOP.STATION_BUILDS:needs.append(built(Industry.STONE_WORKBENCH))
		list.append(conv("build:"+kind,"build",cost,{built(kind):1},needs))
		list.append(conv("remove:"+kind,"remove",{built(kind):1},cost))
	# Kit and metal models return different materials, so each has its own node.
	var kit_cost:=World.KIT_SPRINKLER_COST.duplicate()
	kit_cost.erase("name")
	var kit_device:=built("sprinkler_kit")
	list.append(conv("build:sprinkler_kit","build",kit_cost,{kit_device:1}))
	list.append(conv("remove:sprinkler_kit","remove",{kit_device:1},kit_cost))
	list.append(conv("workshop_upgrade","unlock",{},{WORKSHOP_DONE:1},[built("bench"),skill("crafting",World.WORKSHOP_LEVEL)],true))
	list.append(conv("repair_board","quest",{"wood":30,"stone":10},{BOARD_REPAIRED:1},[],true))
	list.append(conv("story:picnic","quest",ChapterOne.PICNIC_PORTIONS,{PICNIC_DONE:1,"radish_seed":3},[BOARD_REPAIRED],true))
	var radish_sale:=int(Shipping.prices(World.CROPS,World.FISH,World.OTHER_SALES).get("radish",0))
	list.append(conv("story:first_shipment","quest",{"radish":1},{FIRST_SHIPMENT:1,COIN:radish_sale},[skill_source("farming")],true))
	list.append(conv("story:first_irrigation","quest",{},{FIRST_IRRIGATION:1},
		[FIRST_SHIPMENT,BOARD_REPAIRED,built("sprinkler_kit"),built("water_pipe"),built("water_tank"),"radish_seed"],true))
	list.append(conv("story:chapter_one_complete","unlock",{},{CHAPTER_ONE_DONE:1},[FIRST_IRRIGATION,PICNIC_DONE]))
	# Transit takes no bells. A visited destination can be revisited from home for free.
	for leg:Array in FIRST_TRANSFERS:
		var destination:String=leg[2]
		var needs:=[PICNIC_DONE]
		if leg[0]!="home":needs.append(visited(leg[0]))
		if destination in World.TRANSIT.TEA_STOPS:needs.append(CHAPTER_ONE_DONE)
		if destination==Flower.REGION:needs.append(TIANWEI_LETTER)
		if destination==Salt.REGION:needs.append(SALT_LETTER)
		var id:="story:tianwei_visit" if destination==Flower.REGION else "transit:first:"+destination
		list.append(conv(id,"transit",{},{visited(destination):1},needs,true))
	list.append(conv("bridge_foundation","quest",World.STONE_WORKSHOP.FOUNDATION_COST,{BRIDGE_FOUNDATION:1},[BOARD_REPAIRED,built(Industry.STONE_WORKBENCH)],true))
	# Q05 河對岸的鈴聲: the board takes the wood and the hand-woven rope; the 20 stone is only the two foundations above.
	list.append(conv("bridge_open","quest",{"wood":World.STONE_WORKSHOP.WOOD_NEEDED,"rope":World.STONE_WORKSHOP.ROPE_NEEDED},{BRIDGE_OPEN:1},[BOARD_REPAIRED,BRIDGE_FOUNDATION],true))
	for kind:String in Industry.assembly_items():
		var kit:String=Industry.assembly_items()[kind]
		var station:=built(kit)
		var skill_needs:=building_skill_needs(kind)
		list.append(conv("assemble:"+kit,"craft",World.assembly_recipe(kind),{kit:1},[built(Industry.ASSEMBLY_TABLE)]+skill_needs))
		if kind==Industry.ANIMAL_COLLECTOR:continue
		list.append(conv("build:"+kit,"build",{kit:1},{station:1},skill_needs))
		list.append(conv("remove:"+kit,"remove",{station:1},{kit:1}))
	# --- 用鈴幣買 ---
	for kind:String in World.CROPS:
		var needs:=[TIANWEI_COMPLETE] if kind in Flower.FLOWERS else []
		list.append(conv("buy:"+kind+"_seed","buy",{COIN:int(World.CROPS[kind].seed_price)},{kind+"_seed":1},needs))
	for item:String in Flower.MARKET_PRICES:
		list.append(conv("buy_tianwei:"+item,"buy",{COIN:int(Flower.MARKET_PRICES[item])},{item:1},[TIANWEI_INTRO]))
	list.append(conv("buy:sapling","buy",{COIN:SAPLING_PRICE},{"sapling":1}))
	list.append(conv("buy:stall_flour","buy",{COIN:World.FLOUR_PRICE},{World.FLOUR_ITEM:1},[],true))
	list.append(conv("buy:stall_sugar","buy",{COIN:World.SUGAR_PRICE},{World.SUGAR_ITEM:1},[],true))
	list.append(conv("buy:summer_roots","buy",{COIN:World.SUMMER_MARKET.ROOTS_PRICE},{"radish":1,"carrot":1},[],true))
	# 第 19 章花宅手作燈攤（只在會場開時營業，所以 timed）。成品燈擺放後是另一個節點：
	# 拆除只退回那盞燈，不會退成材料（world.gd HUAZHAI.STALL_FIELD）。
	for item:String in World.HUAZHAI.ALL_STALL_OFFERS:
		if World.BUILD[item].has(item):continue
		var placed:=built(item+"@"+World.HUAZHAI.STALL_FIELD)
		list.append(conv("build_stall:"+item,"build",{item:1},{placed:1}))
		list.append(conv("remove_stall:"+item,"remove",{placed:1},{item:1}))
	# --- 賣給系統 ---
	for item:String in prices:
		list.append(conv("sell:"+item,"sell",{item:1},{COIN:best_sale(item,prices)}))
	for item:String in World.MARKET_MERCH.BASE_PRICES:
		list.append(conv("sell:market:"+item,"sell",{item:1},{COIN:best_sale(item,prices)}))
	# --- 茶陶（tea_ceramics.gd，手抄）---
	list.append(conv("story:tea_letter","quest",{},{TEA_LETTER:1},[CHAPTER_ONE_DONE],true))
	list.append(conv("story:tea_potter","quest",{},{TEA_POTTER:1,"clay":2},[TEA_LETTER,visited(Tea.YINGGE)],true))
	list.append(conv("tea:clay","tea",{"stone":2},{"clay":1},[TEA_POTTER]))
	list.append(conv("tea:fire","tea",{"clay":2},{"tea_jar":1},[TEA_POTTER]))
	list.append(conv("tea:flower_pot","tea",{"clay":Tea.POT_CLAY},{"flower_pot":1},[TEA_POTTER],Tea.POT_SECONDS>0.0))
	list.append(conv("tea:repair","tea",{"clay":1,"tea_spent_jar":1},{"tea_jar":1},[TEA_POTTER]))
	for style:String in ["light","deep"]:
		var tea:String="tea_"+style
		var tea_needs:=[TEA_LETTER,visited(Tea.MAOKONG)]
		list.append(conv("tea:roast_"+style,"tea",{"tea_leaf":2},{tea:1},tea_needs))
		list.append(conv("tea:sell_%s_fiber"%style,"tea",{tea:1,"fiber":1},{COIN:Tea.price_for(style,"fiber"),TEA_FIBER_TRIAL:1},tea_needs))
		for jar:String in Tea.RETURN_ITEM:
			list.append(conv("tea:sell_%s_%s"%[style,jar],"tea",{tea:1,jar:1},{COIN:Tea.price_for(style,"jar"),str(Tea.RETURN_ITEM[jar]):1,TEA_JAR_TRIAL:1},tea_needs))
	# tea_reclaim sets reused when the first empty jar is collected in Maokong.
	list.append(conv("story:tea_return","quest",{},{TEA_RETURN:1},[TEA_JAR_TRIAL],true))
	list.append(conv("story:tea_compare","quest",{},{TEA_COMPARISON:1},[TEA_JAR_TRIAL,TEA_FIBER_TRIAL,TEA_RETURN],true))
	# --- 田尾留種與染料（flower_nursery.gd）---
	list.append(conv("story:tianwei_letter","quest",{},{TIANWEI_LETTER:1},[TEA_COMPARISON],true))
	var starter:Dictionary=Flower.STARTER.duplicate()
	starter[TIANWEI_INTRO]=1
	list.append(conv("story:tianwei_intro","quest",{},starter,[TIANWEI_VISIT],true))
	var flower_order_needs:Array=[TIANWEI_INTRO]
	for kind:String in Flower.SEEDS:
		var retained:="@progress:tianwei_saved:"+kind
		list.append(conv("flower_save:"+kind,"flower",{kind:Flower.save_flower_cost(kind)},{str(Flower.SEEDS[kind]):1,retained:1},[TIANWEI_INTRO]))
		flower_order_needs.append(retained)
	flower_order_needs.append_array(Flower.RESERVE.keys())
	list.append(conv("flower_order","quest",Flower.ORDER,{COIN:int(Flower.ORDER_PAY),TIANWEI_ORDER:1},flower_order_needs,true))
	list.append(conv("flower_dye","flower",Flower.DYE.ingredients,{str(Flower.DYE.item):int(Flower.DYE["yield"])},[TIANWEI_INTRO]))
	list.append(conv("flower_garden","quest",Flower.GARDEN_NEEDS,{GARDEN_DONE:1},[TIANWEI_INTRO],true))
	var memento:Dictionary=Flower.MEMENTO.duplicate()
	memento[TIANWEI_COMPLETE]=1
	list.append(conv("story:tianwei_report","quest",{},memento,[TIANWEI_ORDER,GARDEN_DONE],true))
	# --- 其他不靠時間的轉換 ---
	list.append(conv("lanyang_nursery","other",Lanyang.NURSERY_COST,{"sapling":int(Lanyang.NURSERY_YIELD)}))
	list.append(conv("handcraft:rope","craft",{"fiber":World.ROPE_FIBER_COST},{"rope":1,skill_source("crafting"):1}))
	list.append(conv("bobo_sorting","other",{"gold_ore":int(Bobo.INPUT)},{"gold_sample":int(Bobo.OUTPUT)},[visited(World.REGIONS.JINGUASHI)]))
	var blooms:=World.INDUSTRY.TABLE_VASE_BLOOMS
	for current:String in blooms:
		for replacement:String in blooms:
			if current!=replacement:
				list.append(conv("table_vase:%s:%s"%[current,replacement],"other",{current:1,blooms[replacement]:1},{replacement:1,blooms[current]:1},[built("table")]))
	list.append(conv("waterworks","other",Waterworks.INPUTS,{"copper_joint":1},[built("waterworks")]))
	# --- 礦層工程與升降台（解鎖）---
	var jinguashi_visit:=visited(World.REGIONS.JINGUASHI)
	list.append(conv("mine_enter","unlock",{},{mine(1):1},[PICK,jinguashi_visit],true))
	for depth in range(2,Mines.MAX_DEPTH+1):
		list.append(conv("mine_open:%d"%depth,"unlock",Mines.COSTS[depth-2],{mine(depth):1},[mine(depth-1)]))
	list.append(conv("mine_hoist","unlock",Mines.HOIST_COST,{HOIST:1},[mine(int(Mines.HOIST_DEPTH))]))
	# --- 要花時間的來源（world.gd 採集量為手抄）---
	list.append(conv("gather:tree","source",{},{"wood":6,"fiber":2,"sapling":1,"resin":1,skill_source("gathering"):1},[],true))
	list.append(conv("grow:mature_sapling","source",{"sapling":1},{built("mature_sapling"):1},[],true))
	list.append(conv("remove:mature_sapling","remove",{built("mature_sapling"):1},{"sapling":1},[skill("gathering",World.SAPLING_RECOVERY_LEVEL)]))
	list.append(conv("gather:bamboo","source",{},{World.REGIONS.Bamboo.ITEM:World.REGIONS.Bamboo.YIELD},[visited(Outlying.REGION_BAMBOO)],true))
	list.append(conv("gather:planted_tree","source",{"sapling":1},{"wood":6,"fiber":2,"sapling":1,"resin":1,"hardwood":World.HARDWOOD_YIELD},[],true))
	list.append(conv("gather:rock","source",{},{"stone":5},[],true))
	list.append(conv("gather:grass","source",{},{"fiber":4},[],true))
	list.append(conv("gather:quarry","source",{},{"stone":6},[],true))
	list.append(conv("gather:copper_home","source",{},{"copper_ore":2},[PICK],true))
	list.append(conv("gather:copper_jinguashi","source",{},{"copper_ore":int(Jinguashi.YIELD)},[PICK,jinguashi_visit],true))
	list.append(conv("gold_panning","source",{},{str(GoldPanning.ITEM):1},[jinguashi_visit],true))
	list.append(conv("ore_route","source",{},{COIN:int(OreRoute.PAY)},[jinguashi_visit],true))
	list.append(conv("port_errand","source",{},{COIN:int(PortErrand.PAY)},[],true)) # 第 20 章渡口跑腿：每角色每世界日 24 鈴幣，不收費

	for depth in range(1,Mines.MAX_DEPTH+1):
		var out:={}
		_add(out,str(Mines.ORES[depth-1]),int(Mines.YIELDS[depth-1]))
		for find in Mines.finds(depth):_add(out,str(find),1)
		list.append(conv("mine:%d"%depth,"source",{},out,[mine(depth),PICK],true))
	for depth in range(1,MineDrill.OUTPUTS.size()+1):
		var output:Dictionary=MineDrill.OUTPUTS[depth-1]
		list.append(conv("drill:%d"%depth,"source",{"charcoal":1},{str(output.item):int(output.quantity)},[built("mine_drill"),mine(depth)],true))
	list.append(conv("forester","source",{"charcoal":1,"sapling":1},Forestry.OUTPUT,[built("forester")],true))
	for fish:String in World.FISH:
		var haul:Dictionary={fish:1}
		if fish=="minnow":haul[skill_source("angling")]=1
		var fishing_needs:=[]
		match fish:
			"bamboo_ayu":fishing_needs=[visited(Outlying.REGION_BAMBOO),FISHING_BAMBOO_MORNING]
			"glass_shrimp":fishing_needs=[visited(Outlying.REGION_SPRINGS),FISHING_DAYLIGHT]
			"snow_trout":fishing_needs=[visited(Outlying.REGION_SPRINGS),season_available("winter")]
		list.append(conv("fish:"+fish,"source",{},haul,fishing_needs,true))
	for kind:String in World.CROPS:
		var crop:Dictionary=World.CROPS[kind]
		# 星夜菇只能種在金瓜石第五層的洞內菌床（world.gd planting_problem，手抄）。
		var farm_needs:=[mine(5)] if kind=="star_mushroom" else []
		if kind=="mist_tea":farm_needs.append(visited(Outlying.REGION_BAMBOO))
		if kind in Flower.FLOWERS:farm_needs.append(TIANWEI_INTRO)
		elif World.CROP_SEASONS.has(kind):farm_needs.append(crop_window(kind))
		var yield_per_seed:=int(crop.yield)*int(crop.get("cycles",1))
		var haul:Dictionary={kind:yield_per_seed}
		if kind=="radish":haul[skill_source("farming")]=1
		list.append(conv("farm:"+kind,"source",{kind+"_seed":1},haul,farm_needs,true))
		var cared:=World.CROP_CATALOG.CARE_TARGET
		var quality_haul:={kind:yield_per_seed*cared,World.CROP_CATALOG.QUALITY_PREFIX+kind:1}
		list.append(conv("farm_quality:"+kind,"source",{kind+"_seed":cared},quality_haul,farm_needs,true))
		if World.CROP_SEASONS.has(kind) and kind not in Flower.FLOWERS:
			var greenhouse:=[built(World.GREENHOUSE_GLASS.LEGACY_ROOF)]
			list.append(conv("farm_glass:"+kind,"source",{kind+"_seed":1},haul,greenhouse,true))
			list.append(conv("farm_glass_quality:"+kind,"source",{kind+"_seed":cared},quality_haul,greenhouse,true))
	list.append(conv("chicken","source",{"feed":1},{"egg":1},[],true))
	list.append(conv("chicken_quality","source",{"feed":Livestock.BONUS_INTERVAL},
		{"egg":Livestock.BONUS_INTERVAL,"quality_egg":1},[],true))
	list.append(conv("adopt:cow","unlock",{COIN:Livestock.ADOPTION_COST.cow},{COW_ADOPTED:1},[],true))
	for animal:String in Livestock.ANIMALS:
		var product:=str(Livestock.ANIMALS[animal].item)
		var needs: Array = [COW_ADOPTED] if animal=="cow" else []
		list.append(conv("livestock:"+animal,"source",{"feed":1},{product:1},needs,true))
		list.append(conv("livestock_quality:"+animal,"source",{"feed":Livestock.BONUS_INTERVAL},
			{product:Livestock.BONUS_INTERVAL,"quality_"+product:1},needs,true))
	list.append(conv("tea:pick","source",{},{"tea_leaf":2},[TEA_LETTER,visited(Tea.MAOKONG)],true))
	list.append_array(salt_conversions())
	list.append(conv("shore:seaweed","source",{},{"seaweed":1},[],World.SEAWEED_REGROW_SECONDS>0.0))
	list.append(conv("shore:wangan_shell","source",{},{World.WANGAN_COAST.SHELL_ITEM:1},[],true))
	list.append(conv("woodland:acorn","source",{},{World.Squirrel.ACORN:1},[],true))
	list.append(conv("woodland:ornament","other",{World.Squirrel.ACORN:World.Squirrel.COST},{World.Squirrel.KIT:1}))
	list.append(conv("mine_survey","source",{},{"gold_sample":1},[],true))
	list.append(conv("starter_kit","source",ChapterOne.STARTER_COST,ChapterOne.STARTER_ITEMS,[FIRST_SHIPMENT,BOARD_REPAIRED],true))
	var shiitake := World.XINSHE_MUSHROOM_WORKSHOP
	list.append(conv("xinshe:harvest","source",{},{shiitake.FRESH:shiitake.HARVEST_YIELD},[],true))
	list.append(conv("xinshe:dry","process",{shiitake.FRESH:shiitake.START_COST},{shiitake.DRIED:1},[],true))
	var tasting_pack := World.BEIMEN_TASTING_VENUE.TASTING_PACK
	list.append(conv("beimen:tasting_pack","reward",{},{tasting_pack:1},[],true))
	# --- 任務、訂單、委託（一次性或每日一次）---
	for resident:String in Village.QUESTS:
		var quests:Array=Village.QUESTS[resident]
		for index in quests.size():
			var quest:Dictionary=quests[index]
			var out:Dictionary=quest.get("reward",{}).duplicate()
			if int(quest.get("coins",0))>0:out[COIN]=int(quest.coins)
			var needs:=[]
			if quest.has("object"):needs.append(built(str(quest.object)))
			if quest.has("second_object"):needs.append(built(str(quest.second_object)))
			list.append(conv("quest:%s:%d"%[resident,index],"quest",quest.get("items",{}),out,needs,true))
	for order:Dictionary in Village.ORDERS:
		list.append(conv("order:"+str(order.id),"quest",order.items,{COIN:int(order.coins)},[],true))
	list.append_array(coastal_conversions())
	list.append_array(festival_conversions())
	list.append_array(annual_festival_conversions())
	list.append_array(moon_supper_conversions())
	list.append_array(winter_solstice_conversions())
	# --- 活動與故事給的擺設套件 ---
	for id:String in Souvenir.ENTRIES:
		list.append(conv("souvenir:"+id,"reward",{},{id+"_kit":1},[],true))
	for id:String in Goals.KEEPSAKES:
		list.append(conv("keepsake:"+id,"reward",{},{id+str(Goals.KIT_SUFFIX):1},[],true))
	# 前三段為故事前置。此處核對最後一段掛招牌的材料與本人限領一次的獎勵。
	list.append(conv("xiaoli:hang_sign","quest",Goals.cost(Goals.goal("xiaoli",4),"none"),{XIAOLI_SIGN_HUNG:1},[],true))
	list.append(conv(Shop.SCALE_ACTION,"reward",{},{Shop.SCALE_ITEM:1},[XIAOLI_SIGN_HUNG],true))
	for item:String in MEMENTO_KITS:
		if item in [SaltRevisit.BASKET_ITEM,World.JIBEI_WEIR.KEEPSAKE,World.HUAZHAI.KEEPSAKE,
				World.DRAGON_BOAT.KEEPSAKE,World.MOON_SUPPER.KEEPSAKE,World.WINTER_SOLSTICE.KEEPSAKE]:continue
		list.append(conv("memento:"+item,"reward",{},{item:1},[],true))
	for id:String in World.MAGONG_FIREWORKS.STALL_IDS:
		var offer:Dictionary=World.MAGONG_FIREWORKS.STALL_OFFERS[id]
		list.append(conv("magong_stall:"+id,"buy",{COIN:int(offer.price)},{String(offer.item):1},[],true))
	list.append_array(training_conversions())
	list.append_array(calendar_conversions())
	list.append(conv("supply_box:exploration","unlock",{},{SUPPLY_BOX_UNLOCK:1},[skill("exploration",World.SUPPLY_BOX_LEVEL)]))
	# Once B1 is reached, the player can return to Bobo in Jinguashi to talk once a day.
	list.append(conv("bobo:daily_talks","unlock",{},{BOBO_TRUST:1},[mine(1)],true))
	list.append(conv("bobo:rest_sign","quest",Goals.REST_KIT_PARTS.sign.cost,{BOBO_REST_SIGN:1},[mine(1),BOBO_TRUST],true))
	list.append(conv("bobo:rest_box","quest",Goals.REST_KIT_PARTS.box.cost,{BOBO_REST_BOX:1},[mine(1),BOBO_TRUST],true))
	list.append(conv("bobo:rest_report","quest",{},{SUPPLY_BOX_UNLOCK:1},[BOBO_REST_SIGN,BOBO_REST_BOX],true))
	return list

## 會收走物品、但不在 conversions() 裡的需求（公共工程、交貨、送禮）。每一項的材料都
## 必須拿得到。
static func demands() -> Array:
	var list:=[]
	for index in World.DOCK_REPAIRS.size():
		list.append({"id":"dock_repair:%d"%index,"items":World.DOCK_REPAIRS[index]})
	list.append({"id":"bridge_fund","items":World.FUND_MATERIAL_PRICES})
	list.append({"id":"livestock_collector","items":Livestock.COLLECTOR_COST})
	list.append({"id":"install_egg_basket","items":{"egg_basket":1}})
	list.append({"id":"collector_bind","items":{"egg_basket":1}})
	list.append({"id":"eat_rice_ball","items":{"star_rice_ball":1}})
	list.append({"id":"drink_ginger_tea","items":{"ginger_tea":1}})
	# C12 eat_meal (world.gd): one serving of any D01-D16 dish that has no older eating action, taken in a mine.
	for dish:Dictionary in World.KITCHEN_STOVE.DISHES:
		if not dish.id in World.KITCHEN_STOVE.LEGACY_EAT:list.append({"id":"eat_meal:"+str(dish.id),"items":{str(dish.id):1}})
	var shiitake_dish := World.XINSHE_MUSHROOM_WORKSHOP.DISH
	list.append({"id":"eat_meal:"+shiitake_dish,"items":{shiitake_dish:1}})
	list.append({"id":"eat_meal:"+World.MEINONG_DISH,"items":{World.MEINONG_DISH:1}})
	var dumpling:String=World.DRAGON_BANK.SNACK_ITEM
	list.append({"id":"eat_meal:"+dumpling,"items":{dumpling:1}})
	list.append({"id":"table_warmer","items":TableWarmer.INSTALL_COST})
	list.append({"id":"lanyang_repair","items":Lanyang.REPAIR_COST})
	list.append({"id":"station_repair","items":StationLife.REPAIR_COST})
	list.append({"id":"salt_gate","items":Salt.GATE_NEEDS_EACH})
	# 鹽田水車與收鹽台不是用 build 擺的，是在北門鹽田裝上去（salt_pan.gd KITS）。
	var salt_kits:={}
	for slot:String in Salt.KITS:salt_kits[str(Salt.KITS[slot])]=1
	list.append({"id":"salt_machines","items":salt_kits})
	list.append({"id":"flower_garden","items":Flower.GARDEN_NEEDS})
	for pigment:String in Industry.FURNITURE_DYES:
		list.append({"id":"dye_furniture:"+pigment,"items":{pigment:1}})
	list.append({"id":"public_kitchen","items":PublicKitchen.REQUIREMENTS})
	list.append({"id":"mill_restoration","items":World.MILL_RESTORATION.COST})
	list.append({"id":"jinguashi_revisit","items":JinguashiRevisit.AMOUNTS})
	list.append({"id":"tea_revisit","items":{"tea_light":1,"tea_deep":1}})
	list.append({"id":"salt_revisit","items":{"sea_salt":1}})
	var gifts:={}
	for item:String in Bond.COMMON_GIFTS:gifts[item]=1
	list.append({"id":"resident_gifts","items":gifts})
	list.append({"id":"aru_bench_repair","items":World.RESIDENT_GOALS.cost(World.RESIDENT_GOALS.goal("aru",2),"")})
	list.append({"id":"chacha_bamboo_blind","items":Goals.cost(Goals.goal("chacha",2),"")})
	list.append({"id":"lingpopo_memorial_bell","items":World.RESIDENT_GOALS.cost(World.RESIDENT_GOALS.goal("lingpopo",3),"soup")})
	return list

## 從 start（物品 ID 陣列）出發，反覆套用拿得到材料與解鎖的轉換，直到不再增加。
## 回傳 {"have":{物品:true},"fired":{轉換 id:true},"rounds":輪數}。
static func reachable(convs:Array,start:Array) -> Dictionary:
	var have:={}
	for item in start:have[str(item)]=true
	var fired:={}
	var rounds:=0
	var changed:=true
	while changed:
		changed=false
		rounds+=1
		for entry:Dictionary in convs:
			if fired.has(entry.id):continue
			var ready:=true
			for item:String in entry["in"]:
				if not have.has(item):
					ready=false
					break
			if ready:
				for item in entry.needs:
					if not have.has(str(item)):
						ready=false
						break
			if not ready:continue
			fired[entry.id]=true
			changed=true
			for item:String in entry.out:have[item]=true
	return {"have":have,"fired":fired,"rounds":rounds}

static func start_items() -> Array:
	var items:=[COIN,TIME]
	for item:String in START:items.append(item)
	return items

static func _total(amounts:Dictionary,value:Dictionary) -> float:
	var total:=0.0
	for item:String in amounts:
		total+=float(value.get(item,0.0))*float(amounts[item])
	return total

## 找一組價值 value（鈴幣固定為 1、其他物品 >= FLOOR），讓每個 timed=false 的轉換
## 「產出的總價值 <= 投入的總價值」。作法：從最低價值開始，哪個轉換產出比投入值錢，就把
## 投入的價值往上調（用鈴幣買得到的東西不超過買價）；調到都不用再調為止。
## 回傳 {"value","caps","stable","rounds","violations"}。violations 是「投入全部買得到、
## 買價加起來卻低於產出價值」的轉換——真正的套利候選。stable=false 表示價值一直往上漲，
## 也就是有一圈轉換越換越多。
static func certificate(convs:Array,max_rounds:int=400) -> Dictionary:
	var value:={COIN:1.0}
	var caps:={}
	var pure:=[]
	for entry:Dictionary in convs:
		if entry.timed:continue
		pure.append(entry)
		for group:String in ["in","out"]:
			for item:String in entry[group]:
				if item!=COIN and not is_gate(item) and not value.has(item):value[item]=FLOOR
		if entry.kind=="buy":
			for item:String in entry.out:
				var unit:=float(entry["in"][COIN])/float(entry.out[item])
				caps[item]=minf(float(caps.get(item,INF)),unit)
	var violations:=[]
	var stable:=false
	var rounds:=0
	while rounds<max_rounds and not stable:
		rounds+=1
		stable=true
		violations=[]
		for entry:Dictionary in pure:
			if entry.kind=="buy":continue
			var out_value:=_total(entry.out,value)
			var in_value:=_total(entry["in"],value)
			var need:=out_value-in_value
			if need<=EPS:continue
			var free:=[]
			var capped:=[]
			for item:String in entry["in"]:
				if item==COIN or is_gate(item):continue
				if caps.has(item):capped.append(item)
				else:free.append(item)
			if not free.is_empty():
				var weight:=0.0
				for item:String in free:weight+=float(value[item])*float(entry["in"][item])
				for item:String in free:
					var quantity:=float(entry["in"][item])
					var share:=need*(float(value[item])*quantity/weight) if weight>0.0 else need/float(free.size())
					value[item]=float(value[item])+share/quantity
				stable=false
				continue
			for item:String in capped:
				if need<=EPS:break
				var quantity:=float(entry["in"][item])
				var room:=(float(caps[item])-float(value[item]))*quantity
				if room<=EPS:continue
				var used:=minf(room,need)
				value[item]=float(value[item])+used/quantity
				need-=used
				stable=false
			if need>EPS:
				violations.append({"id":entry.id,"in_value":_total(entry["in"],value),"out_value":out_value})
	return {"value":value,"caps":caps,"stable":stable and violations.is_empty(),"rounds":rounds,"violations":violations}

## 獨立複核：拿 certificate() 的 value 重新算一次每個 timed=false 的轉換（含買），
## 回傳產出比投入值錢的那些。空陣列才算證明成立。
static func certificate_gaps(convs:Array,value:Dictionary) -> Array:
	var gaps:=[]
	for entry:Dictionary in convs:
		if entry.timed:continue
		var out_value:=_total(entry.out,value)
		var in_value:=_total(entry["in"],value)
		if out_value>in_value+EPS*maxf(1.0,in_value):
			gaps.append({"id":entry.id,"in_value":in_value,"out_value":out_value})
	return gaps

## 一包種子種到底的收成，全部換回種子會有幾包：{種子:[{"via","ratio"}]}。
## 種子機與田尾留種台都使用整株收成換一包。
static func seed_returns() -> Dictionary:
	var result:={}
	var machine:Dictionary=SeedMaker.recipes(World.CROPS)
	for kind:String in World.CROPS:
		var crop:Dictionary=World.CROPS[kind]
		var lifetime:=int(crop.yield)*int(crop.get("cycles",1))
		var seed_item:String=kind+"_seed"
		var routes:=[]
		if machine.has(seed_item):
			var recipe:Dictionary=machine[seed_item]
			routes.append({"via":"seed_maker","ratio":float(lifetime)*float(recipe.yield)/float(recipe.ingredients[kind])})
		if Flower.SEEDS.has(kind):routes.append({"via":"flower_save","ratio":float(lifetime)/Flower.save_flower_cost(kind)})
		result[seed_item]=routes
	return result

## 料理、加工、工作台裡「產出賣價低於材料賣價」的配方（只算材料全部有賣價的）。
## 不是錯誤（成品可能另有用途），列出來給平衡檢查看。
static func losing_recipes() -> Array:
	var prices:=sale_table()
	var result:=[]
	for entry:Dictionary in conversions():
		if entry.kind not in ["craft","cook","process"]:continue
		var in_sale:=0
		var all_priced:=true
		for item:String in entry["in"]:
			var price:=best_sale(item,prices)
			if price<=0:all_priced=false
			in_sale+=price*int(entry["in"][item])
		if not all_priced:continue
		var out_sale:=0
		for item:String in entry.out:out_sale+=best_sale(item,prices)*int(entry.out[item])
		if out_sale>0 and out_sale<in_sale:result.append({"id":entry.id,"in_sale":in_sale,"out_sale":out_sale})
	return result
