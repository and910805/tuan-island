extends RefCounted

const REGION := "chishang"
const REGION_NAME := "臺東・池上"
const GRID_SIZE := Vector2i(80, 60)
const BOUNDS := Rect2i(10, 10, 60, 40)
const STATION := Vector2i(18, 29)
const ARRIVAL := Vector2(19.5, 29.5)
const STATION_NAME := "縱谷接駁站・回頭城"
const POINT_PREFIX := "chishang:"
const REACH := 2.4

const SITES := {
	"guide": Vector2i(28, 29),
	"thresh": Vector2i(37, 24),
	"kitchen": Vector2i(45, 32),
	"table": Vector2i(53, 29),
}
const SITE_LABELS := {
	"guide": "田邊導覽牌",
	"thresh": "打穀棚",
	"kitchen": "田邊灶",
	"table": "共餐長桌",
}

const PADDIES := [
	Rect2i(14, 15, 10, 9), Rect2i(26, 16, 11, 6),
	Rect2i(14, 36, 13, 9), Rect2i(30, 36, 8, 9),
	Rect2i(45, 15, 10, 10), Rect2i(57, 17, 9, 8),
	Rect2i(47, 37, 8, 8), Rect2i(57, 35, 9, 8),
]
const IRRIGATION := Rect2i(40, 10, 2, 40)
const BRIDGES := [Rect2i(40, 23, 2, 2), Rect2i(40, 28, 2, 3), Rect2i(40, 43, 2, 2)]
const WAREHOUSE := Rect2i(31, 11, 5, 4)

static func tile(cell: Vector2i) -> String:
	if not BOUNDS.has_point(cell):
		return "out"
	for bridge: Rect2i in BRIDGES:
		if bridge.has_point(cell):
			return "bridge"
	if IRRIGATION.has_point(cell):
		return "water"
	if WAREHOUSE.has_point(cell):
		return "warehouse"
	for paddy: Rect2i in PADDIES:
		if paddy.has_point(cell):
			return "paddy"
	if cell.y in [28, 29, 30] or (cell.x in [36,37] and cell.y in [23,24,25,26,27]) or (cell.x in [44,45] and cell.y in [31,32,33]):
		return "path"
	return "grass"

static func land(cell: Vector2i) -> bool:
	return tile(cell) not in ["out", "water"]

static func blocked(cell: Vector2i) -> bool:
	return SITES.values().has(cell) or tile(cell) in ["out", "water", "paddy", "warehouse"]
