extends RefCounted
## 臺南・麻豆柚園：中秋月夜晚餐「年度寄送」的固定、可走小區（80x60 標準格）。純地形與文字資料：沒有節點、狀態、亂數或美術。
## Cells are Vector2i; every query also accepts a Vector2 world position (floored to a cell).
## 版面與人物為遊戲原創縮編；由北門出發的路線只是遊戲世界裡的路線，不是真實班次。
##
## 版面（x 向右、y 向下），BOUNDS x12..58 / y13..40：
##  - 西側站牌（15,27），一條主巷 y27 由站牌一路走到東邊碼頭；
##  - 南北向灌溉大圳 x23，只有 y26..28 的小橋可過；東西向進水圳 y19、排水圳 y33 從圳旁分水（x24 留一格陸地涵洞）；
##  - 三列柚子樹（一、二、三列）各有一條短巷接主巷，樹列上緣有進水圳；
##  - 紅磚老倉（包裝站）在主巷北側，東邊是河岸碼頭；
##  - 北、南、西三邊有稀疏的防風林，每隔一格留縫，整區沒有死角。
## 整區是公共保留：不可施工。這個模組沒有存檔狀態。

const REGION := "madou"
const NAME := "臺南・麻豆柚園"
const SIZE := Vector2i(80, 60)
const BOUNDS := Rect2i(12, 13, 47, 28)
const STATION := Vector2i(15, 27)
const ARRIVAL := Vector2(16.5, 27.5)
const POINT_PREFIX := "madou:"
const REACH := 2.8
## 臺灣總圖上的簡化標點（約 120.25E, 23.183N，臺南市麻豆區一帶）。不是精確座標。
const LONLAT := Vector2(120.25, 23.183)

## 水：灌溉大圳（南北向）、進水圳、排水圳、東邊河道。小橋壓過大圳。
const DITCH := Rect2i(23, 13, 1, 28)
const FEEDER := Rect2i(25, 19, 30, 1)
const DRAIN := Rect2i(25, 33, 30, 1)
const RIVER := Rect2i(55, 13, 4, 28)
const WATERS := [DITCH, FEEDER, DRAIN, RIVER]
const BRIDGE := Rect2i(23, 26, 1, 3)

## 巷道：主巷，以及三條接樹列的短巷。
const LANES := [
	Rect2i(16, 27, 39, 1),
	Rect2i(27, 24, 1, 3),
	Rect2i(34, 24, 1, 3),
	Rect2i(41, 24, 1, 3),
]

## 三列柚園（可走地景，樹木另列）。
const ROW_A := Rect2i(24, 21, 7, 4)
const ROW_B := Rect2i(31, 21, 7, 4)
const ROW_C := Rect2i(38, 21, 7, 4)
const ORCHARDS := [ROW_A, ROW_B, ROW_C]

## 建物底座（不可走）：導覽木牌、紅磚老倉。
const GUIDE_BOARD := Rect2i(19, 25, 3, 2)
const PACK_BARN := Rect2i(44, 25, 5, 2)
const PROPS := [GUIDE_BOARD, PACK_BARN]
## 各處前方的庭院／碼頭空地（可走）。
const YARDS := [
	Rect2i(17, 28, 5, 2), Rect2i(44, 28, 7, 2), Rect2i(51, 26, 4, 3),
]

## 柚子樹（不可走，落在柚園地形上）：每列五棵，避開短巷與採收位置。
const ORCHARD_TREES := [
	Vector2i(25, 21), Vector2i(27, 21), Vector2i(29, 21), Vector2i(25, 23), Vector2i(29, 23),
	Vector2i(32, 21), Vector2i(34, 21), Vector2i(36, 21), Vector2i(32, 23), Vector2i(36, 23),
	Vector2i(39, 21), Vector2i(41, 21), Vector2i(43, 21), Vector2i(39, 23), Vector2i(43, 23),
]
## 防風林（不可走，只落在草地上）：北、南兩排隔格種植，西側零星幾棵。
const WINDBREAK := [
	Vector2i(26, 15), Vector2i(28, 15), Vector2i(30, 15), Vector2i(32, 15), Vector2i(34, 15),
	Vector2i(36, 15), Vector2i(38, 15), Vector2i(40, 15), Vector2i(42, 15), Vector2i(44, 15),
	Vector2i(46, 15), Vector2i(48, 15), Vector2i(50, 15), Vector2i(52, 15),
	Vector2i(26, 37), Vector2i(28, 37), Vector2i(30, 37), Vector2i(32, 37), Vector2i(34, 37),
	Vector2i(36, 37), Vector2i(38, 37), Vector2i(40, 37), Vector2i(42, 37), Vector2i(44, 37),
	Vector2i(46, 37), Vector2i(48, 37), Vector2i(50, 37), Vector2i(52, 37),
	Vector2i(13, 20), Vector2i(13, 24), Vector2i(13, 31), Vector2i(13, 35), Vector2i(14, 38),
]

## 互動點：依閱讀順序。
const ORDER := ["guide", "tree_a", "tree_b", "tree_c", "pack", "dock"]
const SITES := {
	"guide": Vector2i(20, 27),
	"tree_a": Vector2i(27, 23),
	"tree_b": Vector2i(34, 23),
	"tree_c": Vector2i(41, 23),
	"pack": Vector2i(46, 27),
	"dock": Vector2i(53, 27),
}
## 互動點編號（與 points() 回傳的鍵相同）。
const MAP := {
	"guide": "madou:guide",
	"tree_a": "madou:tree_a",
	"tree_b": "madou:tree_b",
	"tree_c": "madou:tree_c",
	"pack": "madou:pack",
	"dock": "madou:dock",
}
const LABELS := {
	"guide": "導覽木牌",
	"tree_a": "第一列柚樹",
	"tree_b": "第二列柚樹",
	"tree_c": "第三列柚樹",
	"pack": "紅磚包裝倉",
	"dock": "河岸碼頭",
}

## 每個 ORDER 鍵一筆（同索引）。
const CASE := [
	{
		"title": "圳邊的導覽木牌",
		"text": "木牌上畫著麻豆的秋天：大圳從北邊引水，分成兩條小圳，繞著三列柚園流。這條路線是從北門出發的遊戲路線，不是真的班次。",
	},
	{
		"title": "第一列柚樹",
		"text": "第一列的柚子垂在枝頭，果皮泛著淡淡的黃綠。農夫說：「挑形狀圓、拿起來沉的，那是水分足的好柚子。」",
	},
	{
		"title": "第二列柚樹",
		"text": "第二列靠近進水圳，樹蔭下的泥土特別濕潤。這裡的柚子比較大顆，摘的時候要兩手一起捧住。",
	},
	{
		"title": "第三列柚樹",
		"text": "第三列的柚子最晚熟，香氣最濃。老農提醒：果園的蘋果不能拿來寄，月夜晚餐要的是柚子。",
	},
	{
		"title": "紅磚包裝倉",
		"text": "老紅磚砌的倉房有一道厚厚的木門。裡面的婆婆把三顆柚子一顆顆包好，放進木箱，說：「要送得慢，也要送得穩。」",
	},
	{
		"title": "河岸碼頭",
		"text": "木箱從碼頭上船，順著河慢慢漂遠。送出之後，約九十遊戲分鐘就會有消息；就算你離開了，它也會繼續走。",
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

## 地形："outside" / "grass" / "path" / "orchard" / "yard" / "water"。小橋與巷道算 "path"。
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
	if _in_any(c, ORCHARDS):
		return "orchard"
	return "grass"

## 乾地（尚未扣除建物、樹與站牌）。
static func land(p) -> bool:
	var t := terrain(p)
	return t != "outside" and t != "water"

static func water(p) -> bool:
	return terrain(p) == "water"

static func blocked(p) -> bool:
	var c := cell(p)
	return not land(c) or c == STATION or c in ORCHARD_TREES or c in WINDBREAK or _in_any(c, PROPS)

## 圳岸：緊鄰水面（上下左右）的乾地，且不是小橋。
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

## 互動點：{POINT_PREFIX+key: 格子中心}，只回傳 REACH 內的點。站牌不在這裡處理。
static func points(position: Vector2) -> Dictionary:
	var out := {}
	for key in ORDER:
		var center := Vector2(SITES[key]) + Vector2(0.5, 0.5)
		if position.distance_squared_to(center) <= REACH * REACH:
			out[POINT_PREFIX + key] = center
	return out
