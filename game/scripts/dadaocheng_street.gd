extends RefCounted
## Fixed walkable Dadaocheng street map. Pure geometry: no nodes, no state, no art.
## Cells are Vector2i; every query also accepts a Vector2 world position (floored to a cell).
## Layout (x right, y down): river x13..18 on the left, pier x15..19 at y25..27,
## dry ground x19..43 / y15..32, three shops with bases y18..21 facing south,
## one wide east-west avenue y22..24 (interaction row y23), packing/display row y27 kept clear.

const REGION := "dadaocheng"
const NAME := "臺北・大稻埕"
const BOUNDS := Rect2i(13, 14, 32, 20)
const STATION := Vector2i(19, 26)
const ARRIVAL := Vector2(20.5, 26.5)
const POINT_PREFIX := "dadaocheng:"
const REACH := 2.6
const CITATION := "https://www.travel.taipei/zh-tw/attraction/details/105"

const DRY := Rect2i(19, 15, 25, 18)    # x19..43, y15..32
const PIER := Rect2i(15, 25, 5, 3)     # x15..19, y25..27 (x19 overlaps shore)
const LANE := Rect2i(19, 22, 25, 3)    # paint: avenue y22..24, shops interact from y23
const PACK_ROW := Rect2i(19, 27, 25, 1) # reserved for future packing/display, never blocked

const SITES := {
	"dock": Vector2i(17, 26),
	"tea": Vector2i(25, 23),
	"goods": Vector2i(31, 23),
	"cloth": Vector2i(37, 23),
}

## Shop base anchors (bottom-centre cell of each shop, facing south). Footprints and roofs derive from these.
const ANCHORS := [Vector2i(25, 21), Vector2i(31, 21), Vector2i(37, 21)]
## Paint rects, one per ANCHORS entry. BASES (5x4, y18..21) block movement; ROOFS (7x4, y15..18) are visual only.
const BASES := [Rect2i(23, 18, 5, 4), Rect2i(29, 18, 5, 4), Rect2i(35, 18, 5, 4)]
const ROOFS := [Rect2i(22, 15, 7, 4), Rect2i(28, 15, 7, 4), Rect2i(34, 15, 7, 4)]

const CASE := {
	"dock": {
		"label": "河岸碼頭",
		"title": "碼頭與街市",
		"text": "站在碼頭望向河面，再轉身看街屋，就能明白這裡為何成為商貨集散地：船運到岸邊，貨物不必走遠，就進了後方的店鋪與倉間。",
	},
	"tea": {
		"label": "茶行",
		"title": "茶行街屋",
		"text": "今天走進茶行，先看到的是門面與櫃台，真正的深度卻藏在後方。老街屋多為窄面寬、縱深長，一進接一進，以天井採光通風，前店後倉的分工一目了然。",
	},
	"goods": {
		"label": "南北貨行",
		"title": "亭仔腳與南北貨",
		"text": "貨行門前的騎樓，當地稱亭仔腳。遮陽避雨，也讓行人與攤位共用一條連續的走廊。抬頭看山牆與立面，常見洋式裝飾與閩南磚作並置。",
	},
	"cloth": {
		"label": "布行",
		"title": "布行門面",
		"text": "布行的長櫃台正對街道，捲布堆在架上。細看立面，灰泥浮雕與拱窗的線腳，是店家向過往行人展示門面的方式，也是這條街最容易辨認的特色。",
	},
}

static func cell(p) -> Vector2i:
	if p is Vector2i:
		return p
	return Vector2i(floori(p.x), floori(p.y))

static func _in_bases(c: Vector2i) -> bool:
	for r in BASES:
		if r.has_point(c):
			return true
	return false

static func points(position:Vector2) -> Dictionary:
	var out := {}
	for key in SITES:
		var center:=Vector2(SITES[key])+Vector2(0.5,0.5)
		if position.distance_squared_to(center)<=REACH*REACH:
			out[POINT_PREFIX+key]=center
	return out

static func pier(p) -> bool:
	return PIER.has_point(cell(p))

## Any ground a player can stand on before shop bases are subtracted: dry land plus pier.
static func land(p) -> bool:
	var c := cell(p)
	return DRY.has_point(c) or PIER.has_point(c)

## River cells: left strip of BOUNDS (x13..18) except the pier.
static func water(p) -> bool:
	var c := cell(p)
	return BOUNDS.has_point(c) and c.x < DRY.position.x and not PIER.has_point(c)

static func blocked(p) -> bool:
	var c := cell(p)
	return not land(c) or _in_bases(c)

## The pedestrian district is public, including the future market's packing row.
static func protected(_p: Vector2i) -> bool:
	return true

## Shop frontage steps (y22, directly south of each base) for paint.
static func terrace(p) -> bool:
	var c := cell(p)
	for r in BASES:
		if c.y == r.end.y and c.x >= r.position.x and c.x < r.end.x:
			return true
	return false
