extends RefCounted

const TOWER := preload("res://assets/life-art/festival-scenes/wangan-lighthouse.png")
const TOWER_REGION := Rect2(80, 39, 816, 1536)
const BOATS := preload("res://assets/transit/achao-voyage.png")
const Lantern := preload("res://scripts/warm_lantern_night_art.gd")

static func tower(canvas: CanvasItem, feet: Vector2, height: float, lit: bool) -> void:
	var extent := Vector2(height * 0.53, height).round()
	if lit:
		canvas.draw_texture_rect(Lantern.pool("harvest"), Rect2(feet - Vector2(height, height * 1.43), Vector2(height * 2.0, height * 1.45)), false, Color(1.0, 0.86, 0.55, 0.8))
	canvas.draw_texture_rect_region(TOWER, Rect2((feet - Vector2(extent.x * 0.5, extent.y)).round(), extent), TOWER_REGION,
		Color.WHITE if lit else Color(0.75, 0.77, 0.83))

static func shore_lamp(canvas: CanvasItem, feet: Vector2, lit: bool) -> void:
	if lit:
		canvas.draw_texture_rect(Lantern.pool("harvest"), Rect2(feet - Vector2(29, 44), Vector2(58, 46)), false, Color(1.0, 0.86, 0.55, 0.7))
	canvas.draw_texture_rect(Lantern.LAMP, Rect2(feet - Vector2(10, 27), Vector2(20, 27)), false,
		Color.WHITE if lit else Lantern.UNLIT_PAPER.darkened(0.12))
