extends RefCounted
## 高雄・美濃農庄：冬季白蘿蔔節的固定、可走小區（80x60 標準格）。純地形與文字資料：沒有節點、狀態、亂數或美術。
## Cells are Vector2i; every query also accepts a Vector2 world position (floored to a cell).
## 版面與人物為遊戲原創縮編；真實地點與活動只當靈感（美濃區公所「白蘿蔔季」）。
##
## 版面（x 向右、y 向下），BOUNDS x12..62 / y13..41：
##  - 西側站牌（15,28），往東一條主巷 y28 貫穿全區，直達東邊的灶間與曬場；
##  - 灌溉大圳 x23..24 由北到南切開全區，只有 y27..29 的小橋可過，圳岸兩側各一排草岸；
##  - 兩條支圳：北邊進水圳 y19（x25..40）供水給兩塊蘿蔔田，南邊排水圳 y32（x25..50）；
##  - 中央兩塊蘿蔔田（田 A、田 B），各有三個蘿蔔位置；田前以短巷接主巷；
##  - 東邊是分揀棚、湯灶棚（共食）和蘿蔔乾曬架。
## 整區是公共保留：不可施工、不可長出任何採集資源。這個模組沒有存檔狀態。

const REGION := "meinong"
const NAME := "高雄・美濃農庄"
const SIZE := Vector2i(80, 60)
const BOUNDS := Rect2i(12, 13, 51, 29)
const STATION := Vector2i(15, 28)
const ARRIVAL := Vector2(16.5, 28.5)
const POINT_PREFIX := "meinong:"
const REACH := 2.8
## 臺灣總圖上的簡化標點（約 120.542E, 22.897N，高雄市美濃區一帶）。不是精確座標。
const LONLAT := Vector2(120.542, 22.897)

## 節期（遊戲日序，零日為 0）：冬三邀請、冬四正日（09:00–20:00，18:00 共食）、冬五至冬六重播。
const INVITE_DAY := 44
const MAIN_DAY := 45
const REPLAY_DAYS := [46, 47]
const OPEN_HOUR := 9
const CLOSE_HOUR := 20
const MEAL_HOUR := 18

## 水：灌溉大圳（南北向）、北邊進水圳、南邊排水圳。小橋壓過大圳。
const CANAL := Rect2i(23, 13, 2, 29)
const FEEDER := Rect2i(25, 19, 16, 1)
const DRAIN := Rect2i(25, 32, 26, 1)
const WATERS := [CANAL, FEEDER, DRAIN]
const BRIDGE := Rect2i(23, 27, 2, 3)

## 巷道：主巷、兩條田前短巷、湯灶前一格。
const LANES := [
	Rect2i(16, 28, 43, 1),
	Rect2i(29, 25, 1, 3),
	Rect2i(36, 25, 1, 3),
	Rect2i(49, 27, 1, 1),
]

## 蘿蔔田（可走地景）。
const FIELD_A := Rect2i(27, 21, 5, 4)
const FIELD_B := Rect2i(34, 21, 5, 4)
const FIELDS := [FIELD_A, FIELD_B]

## 建物底座（不可走）。
const GUIDE_BOARD := Rect2i(19, 26, 3, 2)
const SORT_SHED := Rect2i(41, 26, 5, 2)
const SOUP_KITCHEN := Rect2i(47, 25, 5, 2)
const MEAL_TABLE := Rect2i(45, 29, 8, 1)
const DRY_RACKS := Rect2i(53, 26, 5, 2)
const PROPS := [GUIDE_BOARD, SORT_SHED, SOUP_KITCHEN, DRY_RACKS]
## 各處前方的庭院／曬場（可走）。
const YARDS := [
	Rect2i(17, 29, 5, 2), Rect2i(27, 25, 5, 1), Rect2i(34, 25, 5, 1),
	Rect2i(40, 29, 7, 2), Rect2i(48, 29, 5, 2), Rect2i(53, 29, 6, 2),
]
## 單格樹（不可走，只落在草地上）。
const TREES := [
	Vector2i(13, 20), Vector2i(14, 35), Vector2i(18, 22), Vector2i(19, 36),
	Vector2i(31, 17), Vector2i(44, 22), Vector2i(52, 22), Vector2i(56, 22),
	Vector2i(60, 30), Vector2i(60, 38), Vector2i(38, 36), Vector2i(30, 38),
]

## 互動點：依閱讀順序。
const ORDER := ["guide", "patch_a", "patch_b", "sort", "soup", "dry"]
const SITES := {
	"guide": Vector2i(20, 28),
	"patch_a": Vector2i(29, 25),
	"patch_b": Vector2i(36, 25),
	"sort": Vector2i(43, 28),
	"soup": Vector2i(49, 27),
	"dry": Vector2i(55, 28),
}
const LABELS := {
	"guide": "導覽木牌",
	"patch_a": "西畦蘿蔔田",
	"patch_b": "東畦蘿蔔田",
	"sort": "分揀棚",
	"soup": "湯灶棚",
	"dry": "蘿蔔乾曬架",
}
## 六個蘿蔔位置：田 A 在 (28..30,24)，田 B 在 (35..37,24)。
const RADISHES := [
	Vector2i(28, 24), Vector2i(29, 24), Vector2i(30, 24),
	Vector2i(35, 24), Vector2i(36, 24), Vector2i(37, 24),
]

## 每個 ORDER 鍵一筆（同索引）。"next" 是下一個鍵，最後一個為 ""。
const CASE := [
	{
		"title": "圳邊的導覽木牌",
		"text": "木牌上畫著美濃的冬天：大圳從北邊引水，分成兩條小圳，繞著蘿蔔田流。老農說，冬天水少，每一畦都要輪流灌。",
		"next": "patch_a",
	},
	{
		"title": "西畦蘿蔔田",
		"text": "西邊這畦的蘿蔔葉子已經攤開，白白的肩膀露出土面。農夫蹲下來，輕輕轉一轉，說：「有鬆土的聲音，就是可以拔了。」",
		"next": "patch_b",
	},
	{
		"title": "東畦蘿蔔田",
		"text": "東邊這畦靠近進水圳，土壤特別濕潤。孩子們學著把蘿蔔葉綁成一把，等一下要送去分揀棚。",
		"next": "sort",
	},
	{
		"title": "分揀棚",
		"text": "棚下的婆婆把蘿蔔分成三堆：直又白的做湯，有點彎的切塊做菜，太小的留給蘿蔔乾。「每一根都有去處。」她笑著說。",
		"next": "soup",
	},
	{
		"title": "湯灶棚",
		"text": "大鍋裡的蘿蔔湯咕嚕咕嚕冒著熱氣，旁邊還有客家小炒的香味。傍晚六點，大家會在這裡一起吃飯。",
		"next": "dry",
	},
	{
		"title": "蘿蔔乾曬架",
		"text": "竹架上一排排蘿蔔條在冬陽下慢慢變乾。曬場的阿伯說：「冬天太陽溫、風乾，最適合做菜脯。」想回去，就沿主巷往西走到站牌。",
		"next": "",
	},
]

static func cell(p) -> Vector2i:
	if p is Vector2i:
		return p
	return Vector2i(floori(p.x), floori(p.y))

static func _in_any(c: Vector2i, rects: Array) -> bool:
	for r: Rect2i in rects:
		if r.has_point(c):
			return true
	return false

## 地形："outside" / "grass" / "path" / "field" / "yard" / "water"。小橋與巷道算 "path"。
static func terrain(p) -> String:
	var c := cell(p)
	if not BOUNDS.has_point(c):
		return "outside"
	if BRIDGE.has_point(c):
		return "path"
	if _in_any(c, WATERS):
		return "water"
	if _in_any(c, PROPS):
		return "yard"
	if _in_any(c, LANES):
		return "path"
	if _in_any(c, YARDS):
		return "yard"
	if _in_any(c, FIELDS):
		return "field"
	return "grass"

## 乾地（尚未扣除建物、樹與站牌）。
static func land(p) -> bool:
	var t := terrain(p)
	return t != "outside" and t != "water"

static func water(p) -> bool:
	return terrain(p) == "water"

static func blocked(p) -> bool:
	var c := cell(p)
	return not land(c) or c == STATION or c in TREES or MEAL_TABLE.has_point(c) or _in_any(c, PROPS)

## 圳岸：緊鄰水面（上下左右）的乾地，且不是小橋。美術畫草岸／石岸用。
static func bank(p) -> bool:
	var c := cell(p)
	if not land(c) or BRIDGE.has_point(c):
		return false
	for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if water(c + d):
			return true
	return false

## 整區都是公共風景，不可施工。
static func protected(_p) -> bool:
	return true

## 整區不可長出採集資源（草、石、樹枝等）。
static func resource_allowed(_p) -> bool:
	return false

## 互動點：{POINT_PREFIX+key: 格子中心}，只回傳 REACH 內的點。站牌不在這裡處理。
static func points(position: Vector2) -> Dictionary:
	var out := {}
	for key in ORDER:
		var center := Vector2(SITES[key]) + Vector2(0.5, 0.5)
		if position.distance_squared_to(center) <= REACH * REACH:
			out[POINT_PREFIX + key] = center
	return out
