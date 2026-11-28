extends RefCounted
## Pingxi wish-lantern art: original 32px pixel icons plus the annual shared
## lantern release drawn over the square. Pure drawing; no world references.

const SIZE := 32
const TILE := 32.0
const SQUARE := Vector2i(43, 28)
const RELEASE_X0 := 40.0
const RELEASE_X1 := 47.0
const RELEASE_Y_START := 28.0
const RELEASE_Y_END := 20.0
const SHOW_GAME_MINUTES := 14.0
const LANTERN_COUNT := 10 # deterministic, inside 7..12
const IDS := ["plum", "river", "star", "lamp"]

const CLEAR := Color(0, 0, 0, 0)
const WOOD := Color("5a3a22")
const WOOD_LIGHT := Color("8a5c36")
const WOOD_DARK := Color("3a2415")
const INK := Color("2b1a14")

# Seasonal rice-paper palettes: [paper, light, shade, stamp, fringe]
const PALETTES := {
	"plum": [Color("f2b8c0"), Color("fde4e4"), Color("c9788a"), Color("a02c4c"), Color("e8607a")], # winter bloom
	"river": [Color("a8d8e0"), Color("e0f4f4"), Color("5f9eb4"), Color("1f5e8c"), Color("3c9ab8")], # summer water
	"star": [Color("f4d27a"), Color("fff0b8"), Color("c99a3a"), Color("6a3a8c"), Color("e0a030")], # autumn night
}

static var _cache: Dictionary = {}

# ---------------------------------------------------------------- icons

static func icon(id: String) -> Texture2D:
	if not IDS.has(id):
		return null
	if _cache.has(id):
		return _cache[id]
	var img := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(CLEAR)
	if id == "lamp":
		_paint_lamp(img)
	else:
		_paint_lantern(img, id)
	var tex := ImageTexture.create_from_image(img) # no mipmaps; 1px transparent margin kept
	_cache[id] = tex
	return tex

static func _px(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < SIZE and y < SIZE:
		img.set_pixel(x, y, c)

static func _rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			_px(img, xx, yy, c)

static func _paint_lantern(img: Image, id: String) -> void:
	var pal: Array = PALETTES[id]
	var paper: Color = pal[0]
	var light: Color = pal[1]
	var shade: Color = pal[2]
	var stamp: Color = pal[3]
	var fringe: Color = pal[4]
	# hanging hook + cap
	_rect(img, 15, 2, 2, 3, WOOD_DARK)
	_px(img, 14, 2, WOOD_DARK)
	_px(img, 17, 2, WOOD_DARK)
	_rect(img, 10, 5, 12, 2, WOOD)
	_rect(img, 10, 5, 12, 1, WOOD_LIGHT)
	# rice-paper body: rounded, lit from within toward the middle
	for y in range(7, 26):
		var t := (float(y) - 16.0) / 9.5
		var hw := int(round(10.0 * sqrt(maxf(0.0, 1.0 - t * t)))) + 1
		hw = clampi(hw, 5, 11)
		for x in range(16 - hw, 16 + hw):
			var d := absf(float(x) + 0.5 - 16.0) / float(hw)
			var c := paper
			if d < 0.35:
				c = light
			elif d > 0.78:
				c = shade
			_px(img, x, y, c)
		_px(img, 16 - hw, y, shade.darkened(0.25))
		_px(img, 16 + hw - 1, y, shade.darkened(0.25))
	# bamboo ribs
	for ry in [10, 16, 22]:
		var t2 := (float(ry) - 16.0) / 9.5
		var hw2 := clampi(int(round(10.0 * sqrt(maxf(0.0, 1.0 - t2 * t2)))) + 1, 5, 11)
		for x in range(16 - hw2 + 1, 16 + hw2 - 1):
			_px(img, x, ry, shade)
	# bottom cap, tassel
	_rect(img, 10, 26, 12, 2, WOOD)
	_rect(img, 10, 27, 12, 1, WOOD_DARK)
	_rect(img, 15, 28, 2, 2, fringe)
	_rect(img, 14, 30, 4, 1, fringe)
	_px(img, 13, 31, fringe)
	_px(img, 18, 31, fringe)
	_stamp(img, id, stamp, light)

static func _stamp(img: Image, id: String, c: Color, hi: Color) -> void:
	match id:
		"plum":
			for p in [Vector2i(15, 12), Vector2i(19, 15), Vector2i(18, 19), Vector2i(13, 19), Vector2i(12, 15)]:
				_rect(img, p.x, p.y, 3, 3, c)
			_rect(img, 15, 15, 2, 2, hi)
			_px(img, 15, 15, c.lightened(0.3))
		"river":
			for row in range(3):
				var y := 12 + row * 4
				for x in range(11, 22):
					var up := 1 if int((x - 11) / 2) % 2 == 0 else 0
					_px(img, x, y + up, c)
					if row == 1 and x % 3 == 0:
						_px(img, x, y + up + 1, c.darkened(0.1))
		"star":
			_rect(img, 15, 10, 2, 11, c)
			_rect(img, 11, 14, 10, 2, c)
			for k in range(1, 4):
				_px(img, 15 - k - 1, 14 - k, c)
				_px(img, 16 + k + 1, 14 - k, c)
				_px(img, 15 - k - 1, 16 + k - 1, c)
				_px(img, 16 + k + 1, 16 + k - 1, c)
			_rect(img, 15, 14, 2, 2, hi)

static func _paint_lamp(img: Image) -> void:
	# compact wooden stand with a small paper lamp
	_rect(img, 8, 28, 16, 2, WOOD_DARK)
	_rect(img, 9, 27, 14, 1, WOOD)
	_rect(img, 15, 15, 2, 12, WOOD)
	_px(img, 15, 15, WOOD_LIGHT)
	_rect(img, 12, 24, 8, 1, WOOD_LIGHT) # brace
	_px(img, 13, 25, WOOD)
	_px(img, 18, 25, WOOD)
	# lamp cage
	_rect(img, 9, 4, 14, 2, WOOD)
	_rect(img, 10, 3, 12, 1, WOOD_LIGHT)
	_rect(img, 9, 14, 14, 2, WOOD)
	_rect(img, 9, 6, 2, 8, WOOD)
	_rect(img, 21, 6, 2, 8, WOOD)
	_rect(img, 11, 6, 10, 8, Color("f6dc9a"))
	_rect(img, 13, 7, 6, 6, Color("fff0c0"))
	_rect(img, 15, 8, 2, 4, Color("ffd060")) # flame
	_px(img, 15, 7, Color("fff8e0"))
	_rect(img, 15, 6, 2, 1, Color("f6dc9a"))
	_px(img, 16, 12, Color("e08a30"))

# ---------------------------------------------------------------- show

static func _hash01(n: int) -> float:
	var h: int = (n * 1103515245 + 12345) & 0x7fffffff
	h = (h ^ (h >> 13)) & 0x7fffffff
	h = (h * 1274126177) & 0x7fffffff
	return float(h % 10007) / 10007.0

static func draw_show(canvas: CanvasItem, origin: Vector2, phase: float, reduced_motion: bool) -> void:
	if canvas == null or phase < 0.0 or phase >= 1.0:
		return
	var ids := ["plum", "river", "star"]
	# draw far/small layer first so near lanterns overlap it
	for layer in range(3):
		for i in range(LANTERN_COUNT):
			if i % 3 != layer:
				continue
			_draw_lantern(canvas, origin, phase, reduced_motion, i, layer, String(ids[(i + layer) % 3]))

static func _draw_lantern(canvas: CanvasItem, origin: Vector2, phase: float, reduced: bool, i: int, layer: int, id: String) -> void:
	var tex := icon(id)
	if tex == null:
		return
	var span := RELEASE_X1 - RELEASE_X0
	var fx := (float(i) + _hash01(i * 7 + 3) * 0.6) / float(LANTERN_COUNT)
	var x_tiles := RELEASE_X0 + span * fx
	var scale := 0.42 + 0.14 * float(layer)  # layered depth: small/far -> large/near
	var alpha := 1.0
	var t: float
	var sway := 0.0
	if reduced:
		# static readable pose: staggered heights across the climb, fully opaque
		t = 0.18 + 0.72 * fmod(float(i) * 0.381966 + 0.07, 1.0)
	else:
		var delay := clampf(float(i) / float(LANTERN_COUNT) * 0.34 + _hash01(i * 13 + 5) * 0.06, 0.0, 0.4)
		var life := 0.58
		var raw := (phase - delay) / life
		if raw <= 0.0 or raw >= 1.0:
			return
		t = raw
		t = clampf(1.0 - pow(1.0 - t, 2.0) * 0.6 - 0.4 * (1.0 - t), 0.0, 1.0) # gentle ease
		alpha = clampf(raw / 0.1, 0.0, 1.0) * clampf((1.0 - raw) / 0.2, 0.0, 1.0)
		sway = sin(phase * TAU * 3.0 + float(i) * 1.7) * 0.18
	var y_tiles := lerpf(RELEASE_Y_START, RELEASE_Y_END, t)
	var pos := origin + Vector2(x_tiles + sway, y_tiles) * TILE
	var side := float(SIZE) * scale
	var rect := Rect2(pos - Vector2(side * 0.5, side), Vector2(side, side))
	# subtle glow: wide faint rings, constant when reduced
	var gc := Color(1.0, 0.82, 0.45)
	var centre := rect.get_center() + Vector2(0, side * 0.05)
	for k in range(3):
		var r := side * (0.85 - 0.22 * float(k))
		canvas.draw_circle(centre, r, Color(gc.r, gc.g, gc.b, 0.035 * alpha))
	canvas.draw_texture_rect(tex, rect, false, Color(1, 1, 1, alpha))

# ---------------------------------------------------------------- decor

## `at` is the ground point (px) under the table lamp; signs stand to its right.
static func draw_square_decor(canvas: CanvasItem, at: Vector2) -> void:
	if canvas == null:
		return
	var lamp := icon("lamp")
	if lamp != null:
		canvas.draw_texture_rect(lamp, Rect2(at + Vector2(-8, -16), Vector2(16, 16)), false)
	canvas.draw_circle(at + Vector2(0, -10), 9.0, Color(1.0, 0.82, 0.45, 0.05))
	# little festival sign stand: two poles, string, hanging coloured papers
	var left := at + Vector2(12, 0)
	var right := at + Vector2(38, 0)
	canvas.draw_rect(Rect2(left + Vector2(-1, -16), Vector2(2, 16)), WOOD)
	canvas.draw_rect(Rect2(right + Vector2(-1, -16), Vector2(2, 16)), WOOD)
	canvas.draw_line(left + Vector2(0, -15), right + Vector2(0, -15), WOOD_DARK, 1.0)
	var keys := ["plum", "river", "star"]
	for k in range(3):
		var pal: Array = PALETTES[keys[k]]
		var px := left.x + 3.0 + float(k) * 8.0
		var top := left.y - 14.0
		var paper: Color = pal[0]
		var stamp: Color = pal[3]
		canvas.draw_rect(Rect2(Vector2(px, top), Vector2(6, 9)), paper)
		canvas.draw_rect(Rect2(Vector2(px, top), Vector2(6, 1)), (pal[1] as Color))
		canvas.draw_rect(Rect2(Vector2(px, top + 8), Vector2(6, 1)), (pal[2] as Color))
		match k:
			0: # plum: dot cluster
				canvas.draw_rect(Rect2(Vector2(px + 1, top + 3), Vector2(2, 2)), stamp)
				canvas.draw_rect(Rect2(Vector2(px + 3, top + 4), Vector2(2, 2)), stamp)
			1: # river: wave
				canvas.draw_line(Vector2(px + 1, top + 4), Vector2(px + 5, top + 4), stamp, 1.0)
				canvas.draw_line(Vector2(px + 1, top + 6), Vector2(px + 5, top + 6), stamp, 1.0)
			2: # star: cross
				canvas.draw_rect(Rect2(Vector2(px + 2, top + 2), Vector2(2, 5)), stamp)
				canvas.draw_rect(Rect2(Vector2(px + 1, top + 4), Vector2(4, 1)), stamp)
