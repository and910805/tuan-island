extends RefCounted
## 嘉義・新港陶坊：由東石搭沿海接駁抵達的固定、可走小區（80x60 標準格）。純地形與文字資料：沒有節點、狀態、亂數或美術。
## Cells are Vector2i; every query also accepts a Vector2 world position (floored to a cell).
## 版面與人物為遊戲原創縮編；東石↔新港的接駁只是遊戲世界裡的路線，不是真實班次。
##
## 版面（x 向右、y 向下），BOUNDS x12..58 / y13..40：
##  - 西側站牌（15,27），一條乾燥主巷 y27 由站牌一路走到東邊曬坯院；
##  - 陶坊解說板在站牌旁，陶土長凳在巷南側；
##  - 柴燒窯房在巷北，由一條短支線（x39, y24..26）通到窯口前；
##  - 陶坊記憶牆（老陶坊）在巷南東側，周圍是曬坯院（泥坯乾燥的黏土地）；
##  - 東北有一處灌溉蓄水池，岸邊是乾地，可站著看水面；
##  - 村樹零星種在草地，每處都有繞行的空隙，整區沒有死角。
## 整區是公共保留：不可施工。這個模組沒有存檔狀態。

const REGION := "xingang"
const NAME := "嘉義・新港陶坊"
const SIZE := Vector2i(80, 60)
const BOUNDS := Rect2i(12, 13, 47, 28)
const STATION := Vector2i(15, 27)
const ARRIVAL := Vector2(16.5, 27.5)
const POINT_PREFIX := "xingang:"
const REACH := 2.8
const TileDay := preload("res://scripts/xingang_tile_day.gd")
const HOST_NAME := "阿土師"
const HOST_CELL := Vector2i(40,24)
const HOST_POINT := POINT_PREFIX+"host"
const HOST_LOOK := {"skin":2,"hair":1,"shirt":2,"pants":1}
## 臺灣總圖上的簡化標點（約 120.35E, 23.55N，嘉義縣新港鄉一帶）。不是精確座標。
const LONLAT := Vector2(120.35, 23.55)
## 背包／世界繪製用的紀念陶牌物品名（圖由 xingang_pottery_art.gd 的 icon() 提供）。
const PLAQUE_ITEM := "xingang_ceramic_plaque"

## 水：東北灌溉蓄水池。
const POND := Rect2i(44, 16, 10, 5)
const WATERS := [POND]

## 曬坯院：泥坯在這裡陰乾（乾黏土地）；老陶坊座落其中。
const YARD := Rect2i(43, 25, 8, 6)

## 步道：主巷，以及通往窯口的支線。
const TRAILS := [
	Rect2i(16, 27, 35, 1),
	Rect2i(39, 24, 1, 3),
]

## 建物底座（不可走）：解說板、長凳、柴燒窯房、老陶坊。
const BOARD_BASE := Rect2i(18, 26, 2, 1)
const BENCH_BASE := Rect2i(23, 28, 2, 1)
const KILN_BASE := Rect2i(38, 22, 4, 2)
const WORKSHOP_BASE := Rect2i(45, 28, 4, 2)
const PROPS := [BOARD_BASE, BENCH_BASE, KILN_BASE, WORKSHOP_BASE]

## 村樹（不可走，只落在草地上）。
const TREES := [
	Vector2i(13, 20), Vector2i(13, 24), Vector2i(13, 31), Vector2i(13, 35), Vector2i(14, 38),
	Vector2i(16, 17), Vector2i(20, 16), Vector2i(22, 18), Vector2i(18, 38), Vector2i(20, 36),
	Vector2i(22, 34), Vector2i(30, 18), Vector2i(34, 20), Vector2i(33, 33), Vector2i(36, 36),
	Vector2i(28, 37), Vector2i(52, 34), Vector2i(55, 28), Vector2i(56, 22), Vector2i(55, 36),
	Vector2i(50, 38),
]

## 互動點：依閱讀順序。
const ORDER := ["board", "bench", "kiln", "memory"]
const SITES := {
	"board": Vector2i(19, 27),
	"bench": Vector2i(24, 27),
	"kiln": Vector2i(39, 24),
	"memory": Vector2i(46, 27),
}
## 互動點編號（與 points() 回傳的鍵相同）。
const MAP := {
	"board": "xingang:board",
	"bench": "xingang:bench",
	"kiln": "xingang:kiln",
	"memory": "xingang:memory",
}
const LABELS := {
	"board": "陶坊解說板",
	"bench": "陶土長凳",
	"kiln": "柴燒窯房",
	"memory": "陶坊記憶牆",
}

## 每個 ORDER 鍵一筆（同索引）。
const CASE := [
	{
		"title": "陶坊解說板",
		"text": "解說板上寫著：新港一帶自古以黏土與燒陶聞名，這裡的陶坊、師傅與窯火都是遊戲原創的縮編。從東石過來的接駁是遊戲裡的路線，不是真的班次。",
	},
	{
		"title": "陶土長凳",
		"text": "長凳是用舊陶坯墊高的，坐上去還有一點黏土味。巷子很安靜，只聽得見遠處拍打陶土的聲音。",
	},
	{
		"title": "柴燒窯房",
		"text": "窯房的拱口還留著餘溫，旁邊堆著劈好的木柴。師傅說，柴燒的釉色每一窯都不一樣，要靠火候和一點運氣。",
	},
	{
		"title": "陶坊記憶牆",
		"text": "老陶坊的牆邊排著一排排曬坯與舊陶片，每一片都記著一位師傅的手印。這裡的紀念陶牌只是展示，不能在公共院落採挖或施工。",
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

## 地形："outside" / "water" / "yard" / "path" / "grass"。建物底座依所在地形判定（窯房與解說板座落草地）。
static func terrain(p) -> String:
	var c := cell(p)
	if not BOUNDS.has_point(c):
		return "outside"
	if _in_any(c, WATERS):
		return "water"
	if WORKSHOP_BASE.has_point(c):
		return "yard"
	if _in_any(c, TRAILS):
		return "path"
	if YARD.has_point(c):
		return "yard"
	return "grass"

## 乾地（尚未扣除建物、樹與站牌）；不含水。
static func land(p) -> bool:
	var t := terrain(p)
	return t != "outside" and t != "water"

static func water(p) -> bool:
	return terrain(p) == "water"

static func blocked(p) -> bool:
	var c := cell(p)
	return not land(c) or c == STATION or c in TREES or _in_any(c, PROPS)

## 岸邊：緊鄰水面（上下左右）的乾地。
static func bank(p) -> bool:
	var c := cell(p)
	if not land(c):
		return false
	for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if water(c + d):
			return true
	return false

## 整區都是公共風景，不可施工。
static func protected(_p) -> bool:
	return true

## 互動點：{POINT_PREFIX+key: 格子中心}，只回傳 REACH 內的點。站牌不在這裡處理。
static func points(position: Vector2,snapshot:Dictionary={}) -> Dictionary:
	var out := {}
	for key in ORDER:
		var center := Vector2(SITES[key]) + Vector2(0.5, 0.5)
		if position.distance_squared_to(center) <= REACH * REACH:
			out[POINT_PREFIX + key] = center
	var host:=Vector2(HOST_CELL)+Vector2(0.5,0.5)
	if host_present(snapshot) and position.distance_squared_to(host)<=4.0:
		out[HOST_POINT]=host
	return out

static func host_present(snapshot:Dictionary) -> bool:
	var event:Dictionary=snapshot.get(TileDay.PUBLIC_KEY,{})
	return event.get("phase")=="open" and int(event.get("minute",0))>=TileDay.SHOW_MINUTE-30
