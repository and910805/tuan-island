extends RefCounted
## Fixed walkable Pingxi-Shifen map. Pure geometry and copy: no nodes, no state, no art.
## Cells are Vector2i; every query also accepts a Vector2 world position (floored to a cell).
## Layout (x right, y down), BOUNDS x16..58 / y13..40:
##  - north of the rail (y<=18) is hillside, never walked; the rail row y18 (x18..53) is blocked;
##  - one east-west path y25 (x19..54) links station, paper workshop and lookout;
##  - a small plaza y26..28 (x40..46) leads to the square, whose footprint sits just south;
##  - grass to the south (y29..40); river x55..58 on the east; BOUNDS corners are cut as cliffs.

const REGION := "pingxi"
const SIZE := Vector2i(80, 60)
const NAME := "新北・平溪十分"
const BOUNDS := Rect2i(16, 13, 43, 28)
const STATION := Vector2i(21, 25)
const ARRIVAL := Vector2(22.5, 25.5)
const POINT_PREFIX := "pingxi:"
const REACH := 2.6
## Approximate position of Shifen station (lon, lat). Display/reference only.
const LONLAT := Vector2(121.775, 25.041)
const SOURCES := [
	"https://newtaipei.travel/zh-tw/tour/21",
	"https://newtaipei.travel/zh-tw/attractions/detail/110699",
]

const RIVER_X := 55          # river occupies x55..58 inside BOUNDS
const RAIL_Y := 18
const RAIL_X0 := 18
const RAIL_X1 := 53
const CORNER_CUT := 4
const PATH := Rect2i(19, 25, 36, 1)   # x19..54, y25
const PLAZA := Rect2i(40, 26, 7, 3)   # x40..46, y26..28

const SITES := {
	"paper": Vector2i(32, 25),
	"square": Vector2i(43, 28),
	"lookout": Vector2i(52, 25),
}

## Blocking footprints only; this module draws nothing.
const FOOTPRINTS := {
	"station": Rect2i(19, 20, 7, 4),
	"paper": Rect2i(29, 21, 6, 4),
	"square": Rect2i(42, 29, 4, 2),
	"lookout": Rect2i(52, 26, 3, 2),
}

const LABELS := {
	"station": "十分車站",
	"paper": "紙燈舖",
	"square": "河岸廣場",
	"lookout": "河岸觀景臺",
}

const ORDER := ["paper", "square", "lookout"]

## Flat local fact, limited to what the two SOURCES pages document.
const FACT := "平溪線為支線鐵道，沿線與煤礦運輸有關；十分車站設有雙月台。"

## One entry per ORDER key (same index). "next" is the following key, "" after the last.
const CASE := [
	{
		"title": "阿桂的紙燈舖",
		"text": "阿桂把裁好的紙靠在窗邊。「墨還沒乾，先別碰。」她把趴在紙堆上的貓抱下來，留了一張空白紙給你。",
		"next": "square",
	},
	{
		"title": "廣場上的約定",
		"text": "老陳把小板凳朝河岸擺好。「傍晚在這裡抬頭看，山把風擋住一半，燈就會慢慢飄。」",
		"next": "lookout",
	},
	{
		"title": "從觀景臺望回車站",
		"text": "河風吹過欄杆，下方能聽見水聲。小潔指向老街的另一頭，說聲音傳得遠時，這裡也聽得見列車進站。" + FACT,
		"next": "",
	},
]

static func cell(p) -> Vector2i:
	if p is Vector2i:
		return p
	return Vector2i(floori(p.x), floori(p.y))

static func _corner(c: Vector2i) -> bool:
	var dx := mini(c.x - BOUNDS.position.x, BOUNDS.end.x - 1 - c.x)
	var dy := mini(c.y - BOUNDS.position.y, BOUNDS.end.y - 1 - c.y)
	return dx + dy < CORNER_CUT

static func _rail(c: Vector2i) -> bool:
	return c.y == RAIL_Y and c.x >= RAIL_X0 and c.x <= RAIL_X1

static func _in_footprint(c: Vector2i) -> bool:
	for key in FOOTPRINTS:
		if FOOTPRINTS[key].has_point(c):
			return true
	return false

## "cliff" outside BOUNDS and on cut corners, then "river", "rail", "hill", "plaza", "path", else "grass".
static func terrain(p) -> String:
	var c := cell(p)
	if not BOUNDS.has_point(c) or _corner(c):
		return "cliff"
	if c.x >= RIVER_X:
		return "river"
	if _rail(c):
		return "rail"
	if c.y <= RAIL_Y:
		return "hill"
	if PLAZA.has_point(c):
		return "plaza"
	if PATH.has_point(c):
		return "path"
	return "grass"

## Dry ground a player may stand on before footprints are subtracted.
static func land(p) -> bool:
	var t := terrain(p)
	return t == "grass" or t == "path" or t == "plaza"

static func water(p) -> bool:
	return terrain(p) == "river"

static func blocked(p) -> bool:
	var c := cell(p)
	return not land(c) or _in_footprint(c)

## Everything in this small public district is protected from player changes.
static func protected(_p) -> bool:
	return true

static func points(position: Vector2) -> Dictionary:
	var out := {}
	for key in SITES:
		var center := Vector2(SITES[key]) + Vector2(0.5, 0.5)
		if position.distance_squared_to(center) <= REACH * REACH:
			out[POINT_PREFIX + key] = center
	return out
