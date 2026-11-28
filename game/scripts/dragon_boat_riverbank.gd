extends RefCounted
## 第 19 章「宜蘭端午」河岸市集的純規則模組：蘭陽西岸、端午告示牌 (32,23) 附近的
## 三個公共攤位（粽攤、香包攤、集合處）。場景與內容為原創虛構。
## 純函式：不做 IO、不用隨機、不讀系統時鐘、不 preload World；曆法只透過 DragonBoat.calendar。
##
## 開放：蘭陽、野餐已開放 (picnic == true)、端午開放期（夏 4 日至夏 6 日，calendar phase == "open")。
## 場地：每個攤位有 2–3 個固定備選格，依序取第一個「仍然空著」的格子（同樣的快照永遠得到
## 同樣的結果）。舊存檔若已在格子上蓋了東西、種了作物、鋪了地板／屋頂、種了樹、立了牆，
## 或該格有未採集的原生資源，攤位就讓位給下一個備選；全部被占用時該攤位不出現。
## 各攤位的備選格互不重複，所以選出的格子不會彼此相撞。
## sites() 允許快照缺少 region_id（World 包裝層自行檢查 _region），但若有 region_id 必須是蘭陽。

const DragonBoat := preload("res://scripts/dragon_boat_festival.gd")
const Regions := preload("res://scripts/regions.gd")
const EdgeGrid := preload("res://scripts/edge_grid.gd")

const REGION := DragonBoat.REGION
const BOARD := DragonBoat.DOCK
const PREFIX := "dragon_bank:"
const ACTION := "dragon_boat_stall"
const REACH := 3.2
const SITE_IDS := ["snacks", "crafts", "host"]
const VENDORS := {"snacks":"桂姨","crafts":"阿絮","host":"小川"}
const TITLES := {"snacks": "河岸粽攤", "crafts": "手作香包攤", "host": "河岸集合處"}
## 西岸（x <= 32）的備選格，依優先順序；已避開水道、公共步道、稻田埂、告示牌與原生樹石。
const CANDIDATES := {
	"snacks": [Vector2i(30, 22), Vector2i(29, 25), Vector2i(30, 26)],
	"crafts": [Vector2i(28, 22), Vector2i(27, 25), Vector2i(28, 26)],
	"host": [Vector2i(31, 21), Vector2i(30, 20), Vector2i(26, 23)],
}
## 其他固定公共設施或出入口；即使地圖規則沒標成保留，攤位也不占用。
const RESERVED := [BOARD, Vector2i(32, 29), Vector2i(33, 29), Vector2i(35, 28), Vector2i(35, 29),
	Vector2i(11, 20), Vector2i(12, 20)]
const LAYERS := ["objects", "ground", "roofs", "crops", "forest"]
const SNACK_ITEM := "festival_rice_dumpling"
const SNACK_PRICE := 24
const CRAFT_ODD := "river_sachet"
const CRAFT_EVEN := "river_woven_sachet"
const CRAFT_PRICE := 90
const MAX_WHOLE := 1.0e12

const STORIES := {
	"snacks": [
		"竹葉剛蒸好，河風把粽香吹過稻田埂。",
		"今年包的是花生粽，綁繩的手比去年更快了。",
		"攤主說：先吃一顆再上船，划起來才有力。",
	],
	"crafts": [
		"艾草與香茅縫進小布袋，掛在船頭求平安。",
		"今年改用河邊藺草編香包，摸起來有稻香。",
	],
	"host": [
		"鼓聲一響，大家就在柳樹下集合看龍舟。",
		"今年多了新來的槳手，岸邊的加油聲更響。",
		"看完比賽別急著走，河岸的晚風最舒服。",
	],
}

# ---------- 基本判斷 ----------

static func _number(v: Variant) -> bool:
	return (v is int or v is float) and is_finite(float(v))

static func _whole(v: Variant) -> bool:
	return _number(v) and float(v) == floorf(float(v)) and absf(float(v)) <= MAX_WHOLE

static func _region_ok(snapshot: Dictionary) -> bool:
	return str(snapshot.get("region_id", REGION)) == REGION

static func _key(p: Vector2i) -> String:
	return "%d,%d" % [p.x, p.y]

static func _year(time: float) -> int:
	return int(DragonBoat.calendar(time)["year"])

static func is_public(snapshot: Dictionary) -> bool:
	if not _region_ok(snapshot):
		return false
	var picnic: Variant = snapshot.get("picnic", false)
	if not (picnic is bool) or not picnic:
		return false
	var time: Variant = snapshot.get("time", 0.0)
	if not _number(time):
		return false
	return str(DragonBoat.calendar(float(time))["phase"]) == "open"

# ---------- 場地 ----------

static func _layer(snapshot: Dictionary, name: String) -> Dictionary:
	var value: Variant = snapshot.get(name, {})
	return value if value is Dictionary else {}

static func cell_clear(snapshot: Dictionary, p: Vector2i) -> bool:
	if p.x < 0 or p.y < 0 or p.x >= Regions.SIZE.x or p.y >= Regions.SIZE.y:
		return false
	# 地圖邊緣一圈不擺攤，避免卡住出入或繪圖越界。
	if p.x <= 0 or p.y <= 0 or p.x >= Regions.SIZE.x - 1 or p.y >= Regions.SIZE.y - 1:
		return false
	if p.x > BOARD.x or p in RESERVED:
		return false
	if not Regions.land(p, REGION) or Regions.water(p, REGION) or Regions.protected(p, REGION):
		return false
	if Regions.transit_walkway(p, REGION) or Regions.rice_paddy(p, REGION):
		return false
	var k := _key(p)
	for layer: String in LAYERS:
		if _layer(snapshot, layer).has(k):
			return false
	if Regions.resource(p, REGION) != "" and not _layer(snapshot, "removed").has(k):
		return false
	var drops: Variant = _layer(snapshot, "gather_drops").get(REGION, {})
	if drops is Dictionary and (drops as Dictionary).has(k):
		return false
	var edges := _layer(snapshot, "edges")
	for side in EdgeGrid.SIDE_COUNT:
		var ek := EdgeGrid.key(p, side)
		if ek != "" and edges.has(ek):
			return false
	return true

## site -> Vector2i；被占用且沒有備選的攤位不列出。
static func sites(snapshot: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	if not is_public(snapshot):
		return result
	var published: Variant = snapshot.get("dragon_bank_sites")
	if published is Dictionary:
		return published
	var taken: Dictionary = {}
	for site: String in SITE_IDS:
		for p: Vector2i in CANDIDATES[site]:
			if not taken.has(p) and cell_clear(snapshot, p):
				result[site] = p
				taken[p] = true
				break
	return result

static func points(snapshot: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	if not is_public(snapshot):
		return result
	var chosen := sites(snapshot)
	for site: String in chosen:
		result[PREFIX + site] = Vector2(chosen[site]) + Vector2(0.5, 0.5)
	return result

# ---------- 商品與故事 ----------

## item -> price；集合處不賣東西。
static func offers(site: String, time: float) -> Dictionary:
	if not is_finite(time):
		return {}
	match site:
		"snacks":
			return {SNACK_ITEM: SNACK_PRICE}
		"crafts":
			return {(CRAFT_ODD if posmod(_year(time), 2) == 1 else CRAFT_EVEN): CRAFT_PRICE}
	return {}

static func story(site: String, time: float) -> String:
	if not STORIES.has(site) or not is_finite(time):
		return ""
	var year := _year(time)
	var lines: Array = STORIES[site]
	return "%s：「%s」" % [VENDORS[site], lines[posmod(year - 1, lines.size())]]

# ---------- 購買 ----------

static func _fail(message: String) -> Dictionary:
	return {"ok": false, "message": message, "cost": 0}

## 驗證一次購買（一份）。只判斷、不寫入；呼叫端在 ok 時扣 cost 並放入一份 item。
## units 為目前背包已用量，max_units 為上限。
static func purchase(snapshot: Dictionary, site: String, item: String, cell: Variant, position: Variant,
		coins: Variant, units: Variant, max_units: Variant) -> Dictionary:
	if not is_public(snapshot):
		return _fail("端午河岸市集只在夏 4 日至夏 6 日開放。")
	if not TITLES.has(site):
		return _fail("沒有這個攤位。")
	var chosen := sites(snapshot)
	if not chosen.has(site):
		return _fail("%s今年沒有擺出來。" % TITLES[site])
	if not (cell is Vector2i) or cell != chosen[site]:
		return _fail("攤位不在這裡。")
	var at: Vector2i = cell
	if not (position is Vector2):
		return _fail("位置不正確。")
	var foot: Vector2 = position
	if not is_finite(foot.x) or not is_finite(foot.y):
		return _fail("位置不正確。")
	if foot.distance_to(Vector2(at) + Vector2(0.5, 0.5)) > REACH:
		return _fail("請走近%s再購買。" % TITLES[site])
	var stock := offers(site, float(snapshot.get("time", 0.0)))
	if stock.is_empty():
		return _fail("%s不販售物品。" % TITLES[site])
	if not stock.has(item):
		return _fail("這個攤位今年沒有賣這樣東西。")
	if not _whole(coins) or not _whole(units) or not _whole(max_units):
		return _fail("背包資料無法使用。")
	var cost: int = int(stock[item])
	if int(coins) < cost:
		return _fail("錢幣不夠，需要 %d 枚。" % cost)
	if int(units) < 0 or int(units) + 1 > int(max_units):
		return _fail("背包滿了，先整理一下再來。")
	return {"ok": true, "message": "買到了%s的好東西，祝端午平安。" % TITLES[site], "cost": cost}
