extends RefCounted
## 第 19 章・臺中新社山城（第一階段）：固定、可走的縮編山城小區。純地形與文字資料：沒有節點、狀態、亂數或美術。
## Cells are Vector2i; every query also accepts a Vector2 world position (floored to a cell).
##
## 版面（x 向右、y 向下）：
##   山城區 BOUNDS x17..54, y14..40；西北角、東北角和南緣是山坡斷崖（不可走）。
##   主巷 y25..27 貫穿東西，站牌在西端（20,26）；北巷 x30..32 往山上，南巷 x40..42 往梯田。
##   三個互動點：香菇寮（北巷東側）、水果攤（主巷南側）、蘭花花攤（東段）。花帶與梯田只是地景，可以走過。
## 整區是公共保留：不可施工、沒有採集資源。第一階段沒有任何存檔狀態、沒有節慶功能。

const REGION := "xinshe"
const NAME := "臺中・新社山城"
const SIZE := Vector2i(80, 60)
const BOUNDS := Rect2i(17, 14, 38, 27)
const STATION := Vector2i(20, 26)
const ARRIVAL := Vector2(21.5, 26.5)
const POINT_PREFIX := "xinshe:"
const REACH := 2.6

## 臺灣總圖上的簡化標點（約 120.81E, 24.23N，臺中市新社區一帶）。不是精確座標；地景為遊戲縮編。
const LONLAT := Vector2(120.81, 24.23)

## 斷崖（不可走）。
const CLIFF_NW := Rect2i(17, 14, 5, 6)
const CLIFF_NE := Rect2i(46, 14, 9, 4)
const CLIFF_SOUTH := Rect2i(17, 37, 38, 4)
const CLIFFS := [CLIFF_NW, CLIFF_NE, CLIFF_SOUTH]

## 巷道（整段可走）。
const LANE_MAIN := Rect2i(18, 25, 34, 3)
const LANE_NORTH := Rect2i(30, 17, 3, 8)
const LANE_SOUTH := Rect2i(40, 28, 3, 8)
const LANES := [LANE_MAIN, LANE_NORTH, LANE_SOUTH]

## 地景（可走）：花帶與梯田。
const FLOWER_BEDS := [Rect2i(39, 17, 8, 2), Rect2i(24, 23, 6, 1), Rect2i(46, 28, 6, 1)]
const TERRACES := [Rect2i(23, 17, 7, 3), Rect2i(22, 31, 8, 2), Rect2i(32, 30, 6, 2), Rect2i(44, 30, 8, 3)]

## 建物底座（不可走）。
const SHED := Rect2i(33, 20, 5, 3)
const FRUIT_STALL := Rect2i(26, 28, 3, 2)
const FLOWER_STALL := Rect2i(44, 22, 3, 2)
const PROPS := [SHED, FRUIT_STALL, FLOWER_STALL]
const TREES := [
	Vector2i(19, 22), Vector2i(19, 32), Vector2i(22, 20), Vector2i(24, 34),
	Vector2i(27, 18), Vector2i(29, 21), Vector2i(32, 30), Vector2i(34, 17),
	Vector2i(36, 34), Vector2i(38, 17), Vector2i(40, 20), Vector2i(45, 34),
	Vector2i(51, 20), Vector2i(51, 24), Vector2i(52, 29), Vector2i(53, 34),
]
## 各建物前的庭院（繪製用，可走）。
const YARDS := [Rect2i(33, 23, 5, 2), Rect2i(25, 30, 5, 1), Rect2i(43, 24, 5, 1)]

const SITES := {
	"mushrooms": Vector2i(35, 23),
	"fruit": Vector2i(27, 27),
	"flowers": Vector2i(45, 24),
}
## 閱讀順序：水果攤 → 香菇寮 → 花攤。
const ORDER := ["fruit", "mushrooms", "flowers"]
const LABELS := {
	"mushrooms": "香菇寮",
	"fruit": "水果攤",
	"flowers": "蘭花花攤",
}

const CASE := {
	"fruit": {
		"label": "水果攤",
		"title": "山腰的水果攤",
		"text": "果農把葡萄、枇杷和柑橘分開擺。看竹籃上的小木牌，就知道哪一種正當季。",
		"next": "往北巷走，看看香菇寮。",
	},
	"mushrooms": {
		"label": "香菇寮",
		"title": "香菇寮",
		"text": "寮裡又涼又濕，一排排太空包長出香菇。菇農說，要看天氣和濕度，才知道哪天最好採。",
		"next": "回主巷往東，去花攤看看。",
	},
	"flowers": {
		"label": "蘭花花攤",
		"title": "蘭花花攤",
		"text": "棚下的文心蘭開著小黃花。從攤前往南看，花帶一層層沿山坡排開。",
		"next": "想回去，就沿主巷往西走到站牌。",
	},
}

static func cell(p) -> Vector2i:
	if p is Vector2i:
		return p
	return Vector2i(floori(p.x), floori(p.y))

static func _in_any(c: Vector2i, rects: Array) -> bool:
	for r: Rect2i in rects:
		if r.has_point(c):
			return true
	return false

## 山城地面（扣除斷崖；尚未扣除建物底座）。
static func land(p) -> bool:
	var c := cell(p)
	return BOUNDS.has_point(c) and not _in_any(c, CLIFFS)

static func blocked(p) -> bool:
	var c := cell(p)
	return not land(c) or c == STATION or c in TREES or _in_any(c, PROPS)

## 整個山城都是公共區域：不可施工。
static func protected(_p) -> bool:
	return true

## 美術查詢："cliff" / "yard" / "path" / "flowers" / "hill" / "grass"。
static func terrain(p) -> String:
	var c := cell(p)
	if not land(c):
		return "cliff"
	if _in_any(c, PROPS) or _in_any(c, YARDS):
		return "yard"
	if _in_any(c, LANES):
		return "path"
	if _in_any(c, FLOWER_BEDS):
		return "flowers"
	if _in_any(c, TERRACES):
		return "hill"
	return "grass"

## 互動點：{POINT_PREFIX+site: 格子中心}。position 有限時只回傳 REACH 內的點；預設（INF）回傳全部。
static func points(pos: Vector2 = Vector2.INF) -> Dictionary:
	var out := {}
	for key in SITES:
		var center := Vector2(SITES[key]) + Vector2(0.5, 0.5)
		if not pos.is_finite() or pos.distance_squared_to(center) <= REACH * REACH:
			out[POINT_PREFIX + key] = center
	return out

## 轉乘資料：區域圖與旅圖用。
static func transfer() -> Dictionary:
	return {"region": REGION, "name": NAME, "size": SIZE, "cell": STATION, "arrival": ARRIVAL, "lonlat": LONLAT}

## 文字內容的深拷貝；不存在的站點回傳空字典。
static func copy(site: String) -> Dictionary:
	return CASE[site].duplicate(true) if CASE.has(site) else {}
