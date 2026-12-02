extends RefCounted

const CropCatalog=preload("res://scripts/crop_catalog.gd")
const STARTER_CELL := Vector2i(38,29)
const BOARD_COST := {"wood":30,"stone":10}
const STARTER_COST := {"wood":12,"stone":8,"fiber":4}
const STARTER_ITEMS := {"sprinkler_kit":1,"pipe_kit":2,"tank_kit":1}

const MAX_TRACKED := 1000000000
const STEPS := {
	"grow": {"npc": "xiaoli", "cell": Vector2i(43, 29), "line": "先種一批吧。自己採下來的菜，我才知道下次向誰訂。", "action": "種下作物並親手採收"},
	"ship": {"npc": "xiaoli", "cell": Vector2i(43, 29), "line": "留一些給米露，剩下的我收。下一批種子就用今天的收入買。", "action": "在出貨箱售出已有採收紀錄的同類作物"},
	"works": {"npc": "aru", "cell": Vector2i(40, 29), "line": "貨有了。把公告板修好，大家就能在這裡張貼生活訂單。", "action": "捐材料修好渡口公告板"},
	"water": {"npc": "aru", "cell": Vector2i(38, 29), "line": "下一批田不能總等人有空。讓灑水器真的澆到一格乾田，我們再開飯。", "action": "讓灑水器用管網供水澆濕一格乾田"},
	"meal": {"npc": "milu", "cell": Vector2i(40, 29), "line": "有兩份蘿蔔湯和一份麵包，我就能替大家留個位子。", "action": "把料理送到公告板完成渡口野餐"},
	"complete": {"npc": "xiaoli", "cell": Vector2i(43, 29), "line": "給北部工坊的朋友：渡口有新夥伴了。這一籃菜讓大家又坐在一起。下回，我想借你們的陶罐，帶湯去找你。", "action": "讀小栗的介紹信"},
}
const DETAILS := {
	"grow":"用鋤頭開墾，播種並澆水，成熟後用採收籃。先種三株蘿蔔、一株小麥（一株收兩份）。留兩份蘿蔔、兩份小麥做野餐，也留一包種子測試灑水器。",
	"ship":"到渡口出貨箱寄出一份自己採收過的作物。小栗攤位的直接出售不算出貨。留兩份蘿蔔、兩份小麥做野餐；賣完了可用剩餘種子補種，或到小栗攤位買種子。",
	"works":"用斧頭砍樹、十字鎬敲岩石，走近撿起掉落的材料。公告板需要木材 30、石材 10，可以分次捐入，也能和朋友一起準備。",
	"water":"帶木材12、石材8、纖維4找阿榆換設備，或沿用既有管網。先在田邊空草地放儲水桶、水管和灑水器，沿上下左右連接；耕地不能直接放設備。再在灑水器上下左右任一格自己的乾田播種。補滿儲水桶，啟用灑水器後等它澆水。直接補給灑水器的水不算；若已補滿，拆除重放後再接管。",
	"meal":"建一座小石灶（木材12、石材15）。用蘿蔔2煮出湯2，小麥2烤出麵包1；料理完成後領取，再交到公告板。舊世界已辦過的野餐會保留。",
	"complete":"找小栗收下茶陶介紹信。從渡口搭交通船，經頭城轉乘到瑞芳，在鐵路門選經臺北轉乘至貓空，再到鶯歌合作陶坊製罐。先試寄一罐茶，讓空罐回來，往後就能帶湯去拜訪朋友。M 可查看旅圖與免費回程。",
}
const PLACES := {"grow":"小栗種子攤東北邊的田", "ship":"渡口出貨箱", "works":"村中央公告板", "water":"阿榆與你的農田", "meal":"小石灶與公告板", "complete":"小栗的種子攤"}

## 望安開場：小栗在種子攤 (43,29) 東北邊留給新島民的一小塊田（3×2）。
## 只是指引，不是保留地：沒有預先開墾、沒有額外種子、誰都可以在這裡建造或種田。
## 六格在新世界都是草地：(45,26..27) 在村中心無樹石區 (35..45,27..37) 或其北側
## 且雜湊不出樹石，(46..47,26..27) 在渡口東北的空地 (46..51,22..29) 內。
## 不在保護區 (38..44,28..31)、出貨箱候選、市集攤位候選、公告板、阿榆起始格 (38,29)、
## 風鈴樹 (41,28)、風鈴節訪客 (43..44,28)、鈴婆婆／洛洛／阿潮／棉棉站位、
## 渡口轉乘點 (47,30) 與到站點 (46,30)、出生點 (39,33)、糯米雞 (45,34) 上。
const STARTER_PLOT: Array[Vector2i] = [Vector2i(45,26),Vector2i(46,26),Vector2i(47,26),Vector2i(45,27),Vector2i(46,27),Vector2i(47,27)]
const FIRST_CROP_STEPS: Array[String] = ["find","till","fund_seed","buy_seed","sow","water","wait","harvest","ship"]
const STARTER_CROPS: Dictionary = {"radish":"蘿蔔","lettuce":"萵苣","wheat":"小麥","potato":"馬鈴薯","carrot":"胡蘿蔔","cabbage":"高麗菜"}
## 距離田地最近一格中心超過這個距離時，第一步是「去小栗留的田」。
const FIND_REACH := 3.5
const NO_PLOT_CELL := Vector2i(-1,-1)
const PERSONAL_START:="wangan_personal_start"
## 「find」步驟的文案（只是指引；判定仍是離田的距離 FIND_REACH）。
## 田在下船點 (52.5,30.5) 的西北邊，所以「往左」只在還站在起始碼頭時成立；
## 其他位置用不帶方向的說法。
const FIND_FROM_DOCK := "沿碼頭往上，跟著箭頭左轉"
const FIND_FROM_ELSEWHERE := "回小栗留的田：找圍繩和木樁"
const DOCK_REACH := 3.0

## 還站在起始碼頭（下船點 DOCK_REACH 格內）；只讀位置，伺服器 state 與用戶端快照皆可。
static func at_starting_dock(person: Dictionary) -> bool:
	var landing: Vector2 = preload("res://scripts/wangan_coast.gd").FERRY_LANDING
	return Vector2(float(person.get("x", 0.0)), float(person.get("y", 0.0))).distance_to(landing) <= DOCK_REACH

static func fresh() -> Dictionary:
	return {"shipped": false, "watered": false, "harvests": {}, "starter_claims": {}}

static func record_harvest(state: Dictionary, owner: String, item: String, quantity: int) -> void:
	var chapter: Dictionary = state.chapter_one
	if chapter.shipped:
		return
	var harvests: Dictionary = chapter.harvests
	if not harvests.has(owner):
		harvests[owner] = {}
	var amounts: Dictionary = harvests[owner]
	amounts[item] = mini(MAX_TRACKED, int(amounts.get(item, 0)) + quantity)

static func record_shipment(state: Dictionary, owner: String, quantities: Dictionary) -> void:
	var chapter: Dictionary = state.chapter_one
	var person:Dictionary=state.get("players",{}).get(owner,{})
	var harvests: Dictionary = chapter.harvests.get(owner, {})
	if person.get(PERSONAL_START,false):
		var known:Dictionary=person.get("crops_discoveries",{})
		for item in quantities:
			var kind:=preload("res://scripts/crop_catalog.gd").base_kind(str(item))
			if not known.has(kind) and int(harvests.get(kind,0))<=0:continue
			person.erase(PERSONAL_START)
			break
	for item in quantities:
		if int(harvests.get(preload("res://scripts/crop_catalog.gd").base_kind(str(item)), 0)) > 0:
			chapter.shipped = true
			chapter.harvests.clear()
			return

static func record_irrigation(state: Dictionary) -> void:
	if state.chapter_one.shipped and state.board:
		state.chapter_one.watered = true

static func phase(state: Dictionary) -> String:
	var chapter: Dictionary = state.get("chapter_one", fresh())
	if not chapter.shipped:
		return "grow" if chapter.harvests.is_empty() else "ship"
	if not state.board:
		return "works"
	if not chapter.watered:
		return "water"
	return "complete" if state.picnic else "meal"

static func next_step(state: Dictionary) -> Dictionary:
	var id := phase(state)
	var result: Dictionary = STEPS[id].duplicate()
	result.id = id
	result.detail = DETAILS[id]
	result.place = PLACES[id]
	if id == "ship":
		var shipping:Vector2i=preload("res://scripts/shipping.gd").cell_for(state)
		if shipping!=Vector2i(-1,-1):result.cell=shipping
	return result

static func board_contribution(state:Dictionary,bag:Dictionary) -> Dictionary:
	var donations:Dictionary=state.get("donations",{})
	var amount:Dictionary={}
	for item:String in BOARD_COST:
		var remaining:=maxi(0,int(BOARD_COST[item])-int(donations.get(item,0)))
		amount[item]=mini(remaining,int(bag.get(item,0)))
	return amount

const PICNIC_PORTIONS:={"soup":2,"bread":1}

static func picnic_contribution(state:Dictionary,owner:String) -> Dictionary:
	if state.get("picnic",false):return {}
	var bag:Dictionary=state.get("players",{}).get(owner,{}).get("inventory",{})
	var delivered:Dictionary=state.get("picnic_materials",{})
	var contribution:Dictionary={}
	for item in PICNIC_PORTIONS:
		var amount:=mini(int(PICNIC_PORTIONS[item])-int(delivered.get(item,0)),int(bag.get(item,0)))
		if amount>0:contribution[item]=amount
	return contribution

static func can_serve_picnic(state:Dictionary,owner:String) -> bool:
	return not picnic_contribution(state,owner).is_empty()

static func starter_shortfall(bag:Dictionary) -> Dictionary:
	var missing:={}
	for item:String in STARTER_COST:
		var amount:=int(STARTER_COST[item])-int(bag.get(item,0))
		if amount>0:missing[item]=amount
	return missing

static func needs_starter_kit(state:Dictionary,owner:String) -> bool:
	if state.get("region_id","home")!="home" or not state.get("players",{}).has(owner) or phase(state)!="water":
		return false
	if state.get("chapter_one",{}).get("starter_claims",{}).get(owner,false):return false
	var bag:Dictionary=state.players[owner].get("inventory",{})
	var sprinkler:=["sprinkler_kit","field_sprinkler_kit","medium_sprinkler_kit","large_sprinkler_kit"].any(
		func(item):return int(bag.get(item,0))>0)
	var pipe:=int(bag.get("pipe_kit",0))>0
	var supply:=["tank_kit","water_tower_kit","pump_kit"].any(func(item):return int(bag.get(item,0))>0)
	for device:Dictionary in state.get("objects",{}).values():
		if device.get("owner","")!=owner:continue
		match device.get("type",""):
			"sprinkler","medium_sprinkler","large_sprinkler":sprinkler=true
			"water_pipe":pipe=true
			"water_tank","water_tower","water_pump":supply=true
	return not (sprinkler and pipe and supply)

## 望安開場的第一株作物指引：{id, text, cell}，id 依序為
## find → till → sow → water → wait → harvest → ship；不在這段開場時回傳 {}。
## 只讀既有狀態（本人的作物、背包、位置、第一章紀錄與出貨箱位置），伺服器 state
## （owner = token）與用戶端快照（owner = own_id 公開 id）都適用；別人的作物不會
## 推進我的步驟。純讀取，不修改傳入的字典。
static func first_crop_step(state: Dictionary, owner: String) -> Dictionary:
	var chapter = state.get("chapter_one")
	if not chapter is Dictionary:
		return {}
	if str(state.get("region_id", "home")) != "home":
		return {}
	var people = state.get("players")
	if not people is Dictionary or not people.get(owner) is Dictionary:
		return {}
	var person: Dictionary = people[owner]
	if str(person.get("region", "home")) != "home":
		return {}
	var personal:bool=person.get(PERSONAL_START,false)
	if chapter.get("shipped",true) and not personal:return {}
	var bag = person.get("inventory", {})
	if not bag is Dictionary:
		bag = {}
	var records = chapter.get("harvests", {})
	var mine = records.get(owner, {}) if records is Dictionary else {}
	if personal and chapter.get("shipped",true):
		mine={}
		for item in person.get("crops_discoveries",{}):mine[item]=1
	if mine is Dictionary and not mine.is_empty():
		var carried := ""
		for kind in ["radish"] + mine.keys():
			if int(mine.get(kind,0))<=0:continue
			if int(bag.get(kind,0))>0:
				carried=str(kind)
				break
			var quality:=CropCatalog.QUALITY_PREFIX+str(kind)
			if CropCatalog.quality_item(quality) and int(bag.get(quality,0))>0:
				carried=quality
				break
		if not carried.is_empty():
			var bin: Vector2i = preload("res://scripts/shipping.gd").cell_for(state)
			var text := "把蘿蔔帶到出貨箱" if carried == "radish" else "把收成帶到出貨箱"
			if CropCatalog.quality_item(carried):text="把優良%s帶到出貨箱"%CropCatalog.CROPS[CropCatalog.base_kind(carried)].name
			if bin == NO_PLOT_CELL:
				text = "出貨箱被擋住了，先清出位置"
			return {"id": "ship", "text": text, "cell": bin, "item": carried}
	var crops = state.get("crops", {})
	if not crops is Dictionary:
		crops = {}
	var catalog: Dictionary = preload("res://scripts/crop_catalog.gd").CROPS
	var world=load("res://scripts/world.gd")
	var glass:=preload("res://scripts/greenhouse_glass.gd")
	var roofs:Dictionary=state.get("roofs",{})
	var covered:Dictionary={}
	var now:=float(state.get("time",0.0))
	var dormant:=false
	var ready: Array[Vector2i] = []
	var dry: Array[Vector2i] = []
	var growing: Array[Vector2i] = []
	var soil: Array[Vector2i] = []
	for tile in crops:
		var plot = crops[tile]
		if not plot is Dictionary or str(plot.get("owner", "")) != owner:
			continue
		var parts := str(tile).split(",")
		if parts.size() != 2:
			continue
		var at := Vector2i(int(parts[0]), int(parts[1]))
		var kind := str(plot.get("kind", ""))
		if kind.is_empty():
			soil.append(at)
		elif catalog.has(kind) and float(plot.get("growth", 0.0)) >= float(catalog[kind].time):
			ready.append(at)
		elif world.plot_dormant(plot,roofs.get(tile,{}),"home",at,now,roofs.has(tile) and glass.covered(state,tile,covered)):
			dormant=true
		elif catalog.has(kind) and plot.get("wet", false) == true:
			growing.append(at)
		else:
			dry.append(at)
	if not ready.is_empty():
		return {"id": "harvest", "text": "作物熟了，用採收籃收成", "cell": _closest_to_plot(ready)}
	if not dry.is_empty():
		return {"id": "water", "text": "替剛種下的作物澆水", "cell": _closest_to_plot(dry)}
	if not growing.is_empty():
		var cell:=_closest_to_plot(growing)
		var plot:Dictionary=crops["%d,%d"%[cell.x,cell.y]]
		var remaining:=ceili(float(catalog[plot.kind].time)-float(plot.get("growth",0.0)))
		return {"id": "wait", "text": "作物正在長大，等它成熟", "cell": cell, "remaining": remaining}
	if not soil.is_empty():
		var target:=_closest_to_plot(soil)
		var target_key:="%d,%d"%[target.x,target.y]
		var warmed:=roofs.has(target_key) and glass.covered(state,target_key,covered)
		var seeds := 0
		var usable:=""
		for kind:String in STARTER_CROPS:
			if int(bag.get(kind+"_seed",0))>0 and (warmed or world.crop_grows_in_season(kind,"home",target,now)):
				usable=kind
				break
		for kind in catalog:
			var count:=maxi(0,int(bag.get(str(kind)+"_seed",0)))
			seeds+=count
			if usable.is_empty() and count>0 and world.crop_terrain_problem(kind,target,"home").is_empty() and (warmed or world.crop_grows_in_season(kind,"home",target,now)):
				usable=kind
		if usable.is_empty():
			var stall:Vector2i=preload("res://scripts/village.gd").resident_cell(state,"xiaoli")
			var recommended:=starter_seed_for_season(now)
			var price := int(catalog[recommended].seed_price)
			var shortfall := price - int(person.get("coins", price))
			if shortfall > 0:
				return _seed_funding_step(state, bag, recommended, shortfall, world.SHIPPING.prices(catalog, world.FISH, world.OTHER_SALES, true))
			var line:="種子用完了，找小栗補貨" if seeds==0 else "這季可以種%s，找小栗買種子"%STARTER_CROPS[recommended]
			return {"id":"buy_seed","text":line,"cell":stall,"seed":recommended}
		var sow_text:="在翻好的土播下%s種子"%STARTER_CROPS.get(usable,catalog[usable].name)
		return {"id":"sow","text":sow_text,"cell":target,"seed":usable}
	var free := starter_plot_free(state)
	if free.is_empty():
		return {"id": "till", "text": "小栗留的田被占用了\n到附近任一塊空草地翻土", "cell": NO_PLOT_CELL}
	var position := Vector2(float(person.get("x", 0.0)), float(person.get("y", 0.0)))
	var nearest: Vector2i = free[0]
	for cell in free:
		if position.distance_to(Vector2(cell) + Vector2(0.5, 0.5)) < position.distance_to(Vector2(nearest) + Vector2(0.5, 0.5)):
			nearest = cell
	if position.distance_to(Vector2(nearest) + Vector2(0.5, 0.5)) > FIND_REACH:
		return {"id": "find", "text": FIND_FROM_DOCK if at_starting_dock(person) else FIND_FROM_ELSEWHERE, "cell": nearest}
	var till_text:="原來的作物在休眠，旁邊再開一格" if dormant else "用鋤頭在小栗留的田翻一格土"
	return {"id":"till","text":till_text,"cell":nearest}

static func _seed_funding_step(state: Dictionary, bag: Dictionary, seed: String, shortfall: int, prices: Dictionary) -> Dictionary:
	var shipping := preload("res://scripts/shipping.gd")
	var step := {"id": "fund_seed", "source": "gather", "seed": seed, "shortfall": shortfall,
		"text": "買%s種子還差 %d 鈴幣" % [STARTER_CROPS[seed], shortfall], "cell": NO_PLOT_CELL}
	var value := 0
	for item: String in prices:
		var count := mini(int(bag.get(item, 0)), shipping.MAX_QUANTITY)
		if count <= 0:
			continue
		var price := int(prices[item])
		value += count * price
		if count * price >= shortfall:
			step["item"] = item
			step["quantity"] = ceili(float(shortfall) / price)
			break
	if value >= shortfall:
		step.cell = shipping.cell_for(state)
		step.source = "blocked" if step.cell == NO_PLOT_CELL else "ship"
	return step

static func starter_seed_for_season(now:float) -> String:
	var world=load("res://scripts/world.gd")
	for kind:String in STARTER_CROPS:
		if world.crop_grows_in_season(kind,"home",STARTER_PLOT[0],now):return kind
	return "radish"

## Plot cells that are still plain grass in this snapshot (no crop, object, floor,
## roof or planted tree). Read-only; works on server state and client snapshots.
static func starter_plot_free(state: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for cell in STARTER_PLOT:
		var tile := "%d,%d" % [cell.x, cell.y]
		var taken := false
		for field in ["crops", "objects", "ground", "roofs", "forest"]:
			var layer = state.get(field, {})
			if layer is Dictionary and layer.has(tile):
				taken = true
				break
		if not taken:
			result.append(cell)
	return result

static func _closest_to_plot(cells: Array[Vector2i]) -> Vector2i:
	var center := Vector2(46.5, 27.0)
	var best: Vector2i = cells[0]
	for cell in cells:
		var a := Vector2(cell) + Vector2(0.5, 0.5)
		var b := Vector2(best) + Vector2(0.5, 0.5)
		if a.distance_to(center) < b.distance_to(center) or (is_equal_approx(a.distance_to(center), b.distance_to(center)) and (cell.y < best.y or (cell.y == best.y and cell.x < best.x))):
			best = cell
	return best

static func valid(data: Variant, players: Dictionary, crops: Dictionary, board: bool) -> bool:
	if not data is Dictionary or data.size() != 4 or not data.get("shipped") is bool or not data.get("watered") is bool:
		return false
	if not data.get("harvests") is Dictionary or (data.watered and (not data.shipped or not board)) or (data.shipped and not data.harvests.is_empty()):
		return false
	if not data.get("starter_claims") is Dictionary or (not data.starter_claims.is_empty() and (not data.shipped or not board)):
		return false
	for owner in data.starter_claims:
		if not players.has(owner) or data.starter_claims[owner] != true or not data.starter_claims[owner] is bool:
			return false
	for owner in data.harvests:
		var entries = data.harvests[owner]
		if not players.has(owner) or not entries is Dictionary or entries.is_empty() or entries.size() > crops.size():
			return false
		for item in entries:
			var count = entries[item]
			if not crops.has(item) or not (count is int or count is float) or not is_finite(count) or count < 1 or count > MAX_TRACKED or floor(count) != count:
				return false
	return true
