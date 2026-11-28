extends RefCounted
## Fixed walkable Hsinchu Nanliao fishing-harbor map (canonical 80x60). Pure geometry and copy: no nodes, no state, no art.
## Cells are Vector2i; every query also accepts a Vector2 world position (floored to a cell).
## The layout and the residents are original game settings; the real place is only referenced through SOURCES.
## Layout (x right, y down), BOUNDS x14..60 / y14..39:
##  - sea on the west, x<=18 (not walkable);
##  - a non-walkable seawall of stones at x19, with scalloped "fish scale" steps bulging to x20 on y%4 in {1,2};
##  - a sand strip east of the wall (x20..21) and along the south edge (y>=37);
##  - a kite field x22..37, y23..31 (walkable open ground);
##  - one east-west path y27 (x20..53) linking field, wind flag, craft stall and station, with two short spurs;
##  - grass everywhere else, with an office and a workshop footprint in the north-east.

const REGION := "nanliao"
const SIZE := Vector2i(80, 60)
const NAME := "新竹・南寮漁港"
const BOUNDS := Rect2i(14, 14, 47, 26)
const STATION := Vector2i(52, 27)
const ARRIVAL := Vector2(51.5, 27.5)
const POINT_PREFIX := "nanliao:"
const REACH := 2.6
## Approximate position of Nanliao (lon, lat). Display/reference only.
const LONLAT := Vector2(120.924, 24.849)
## Official tourism map showing the fish scale steps and the kite grounds. Reference only.
const SOURCES := ["https://www.taiwan.net.tw/att/travelcenter/10082.pdf"]

const SEA_MAX_X := 18        # water occupies x<=18 inside BOUNDS
const WALL_X := 19           # seawall column
const SAND_MAX_X := 21       # sand strip east of the wall
const SAND_MIN_Y := 37       # sand along the south edge
const FIELD := Rect2i(22, 23, 16, 9)   # x22..37, y23..31
const JETTY := Rect2i(19, 30, 3, 3)
const PATHS := [
	Rect2i(20, 27, 34, 1),   # main lane y27, x20..53
	Rect2i(33, 26, 1, 1),    # spur to the wind flag
	Rect2i(45, 25, 1, 3),    # spur to the craft stall, y25..27
]

const SITES := {
	"craft": Vector2i(45, 25),
	"wind": Vector2i(33, 26),
	"field": Vector2i(25, 27),
}

## Blocking footprints only; this module draws nothing.
const FOOTPRINTS := {
	"office": Rect2i(51, 22, 5, 4),
	"workshop": Rect2i(42, 21, 6, 4),
}

const LABELS := {
	"office": "港務小屋",
	"workshop": "風箏工坊",
	"craft": "工坊前的攤位",
	"wind": "風向旗",
	"field": "風箏草地",
}

## Walking order from the station westward.
const ORDER := ["craft", "wind", "field"]

## One entry per ORDER key (same index). "next" is the following key, "" after the last.
const CASE := [
	{
		"title": "阿潮的竹骨",
		"text": "阿潮把幾根削好的細竹條攤在攤位上，一根一根彎給你看。「骨架要輕，也要有彈性，風才抓得住。」他把最短的那根塞進你手裡。",
		"next": "wind",
	},
	{
		"title": "風向旗下",
		"text": "小蓉每天早上都先看一眼旗子。旗尾甩向海那邊，她就把線軸抱在胸前。「今天風從岸上來，線放慢一點。」",
		"next": "field",
	},
	{
		"title": "草地上的線",
		"text": "海堤邊的石階一層疊著一層，像魚身上的鱗。林伯坐在階梯上看孩子們跑過草地，手指在空中跟著風箏的線一起上下。",
		"next": "",
	},
]

static func cell(p) -> Vector2i:
	if p is Vector2i:
		return p
	return Vector2i(floori(p.x), floori(p.y))

## True where the fish scale steps bulge one cell east of the wall.
static func _scallop(y: int) -> bool:
	var m := posmod(y, 4)
	return m == 1 or m == 2

static func _in_footprint(c: Vector2i) -> bool:
	for key in FOOTPRINTS:
		if FOOTPRINTS[key].has_point(c):
			return true
	return false

static func _on_path(c: Vector2i) -> bool:
	for r in PATHS:
		if r.has_point(c):
			return true
	return false

## Roles: "outside", "water", "stones", "pier", "path", "field", "sand", else "grass".
static func terrain(p) -> String:
	var c := cell(p)
	if not BOUNDS.has_point(c):
		return "outside"
	if c.x <= SEA_MAX_X:
		return "water"
	if JETTY.has_point(c):
		return "pier"
	if c.x == WALL_X or (c.x == WALL_X + 1 and _scallop(c.y)):
		return "stones"
	if _on_path(c):
		return "path"
	if FIELD.has_point(c):
		return "field"
	if c.x <= SAND_MAX_X or c.y >= SAND_MIN_Y:
		return "sand"
	return "grass"

## Dry ground a player may stand on before footprints are subtracted.
static func land(p) -> bool:
	var t := terrain(p)
	return t in ["sand", "path", "grass", "field", "pier"]

static func water(p) -> bool:
	return terrain(p) == "water"

static func blocked(p) -> bool:
	var c := cell(p)
	return not land(c) or _in_footprint(c)

## Everything in this small public harbour is protected from player changes.
static func protected(_p) -> bool:
	return true

static func points(position: Vector2) -> Dictionary:
	var out := {}
	for key in SITES:
		var center := Vector2(SITES[key]) + Vector2(0.5, 0.5)
		if position.distance_squared_to(center) <= REACH * REACH:
			out[POINT_PREFIX + key] = center
	return out
