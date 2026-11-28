extends RefCounted

const Street := preload("res://scripts/pingxi_street.gd")
const Terrain := preload("res://assets/village-preview/terrain.png")
const RIVER_OFFSET := [Vector2(5, 10), Vector2(17, 20), Vector2(9, 25), Vector2(21, 6)]

static func ground(canvas: CanvasItem, at: Vector2, cell: Vector2i, elapsed: float) -> void:
	var variation := posmod(cell.x * 37 + cell.y * 67, 13)
	var index := 0
	var tint := Color("a9be9a")
	var kind := Street.terrain(cell)
	match kind:
		"hill":
			index = 12 if variation < 2 else 13
			tint = Color("91aa90")
		"cliff":
			index = 6
			tint = Color("797d6f")
		"path":
			index = 4 if variation < 10 else 14
			tint = Color("e0c7a5")
		"plaza":
			index = 11
			tint = Color("b4aca1")
		"rail":
			index = 11
			tint = Color("8f8171")
		"river":
			index = 9 if not Street.water(cell + Vector2i.LEFT) else 8
			tint = Color("8cb7bc") if index == 9 else Color("719eac")
		_:
			index = 1 if variation < 4 else (12 if variation == 4 else 0)
	var area := Rect2(Vector2(index % 4, index >> 2) * 32.0, Vector2(32, 32))
	canvas.draw_texture_rect_region(Terrain, Rect2(at, Vector2(32, 32)), area, tint)
	if kind == "river" and variation % 4 == 0:
		var shimmer: Vector2 = RIVER_OFFSET[variation >> 2]
		shimmer.y = fposmod(shimmer.y + floorf(elapsed * 1.3), 29.0)
		canvas.draw_rect(Rect2(at + shimmer, Vector2(6, 1)), Color(0.77, 0.93, 0.89, 0.36))
