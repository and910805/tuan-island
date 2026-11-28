extends RefCounted

# Original procedural pixel art for 風停後的修繕小日 (Wangan, region "home"). Static, cached,
# nearest-filtered textures; no text glyphs anywhere in the art.
#   sign_texture(color_id) 32x48 (post foot = bottom centre, pivot (16,47)), vane_frame(i) 32x48 x4,
#   rope_coil_texture() 20x14, rope_carry_texture() 16x12, shed_texture(stowed, snack) 64x48,
#   closed_notice_texture() 32x32, journal_icon() 32x32, story_frame(i) 192x108 x4 (shared journal replay).
# Motion helpers draw onto a CanvasItem; "reduced" always means a static result.

const Rules := preload("res://scripts/wangan_repair_day.gd")

const INK := Color("1c2230")
const WOOD_DARK := Color("4a3426")
const WOOD := Color("7a5636")
const WOOD_LIGHT := Color("a8794a")
const ROPE := Color("d8bd86")
const ROPE_DARK := Color("a98a52")
const ROPE_LIGHT := Color("f0dcab")
const METAL := Color("6e7c8c")
const METAL_LIGHT := Color("b9c6d0")
const ROOF := Color("8c4f3c")
const ROOF_DARK := Color("63362b")
const ROOF_LIGHT := Color("b56f56")
const BOWL := Color("f4e9d0")
const BOWL_SHADE := Color("c9b88f")
const SOUP := Color("9fc77a")
const RED := Color("c4503f")
const LEAF := Color("5f9e6e")
const LEAF_DARK := Color("3f7452")
const SAND := Color("e8cfa2")
const SEA := Color("5b8fb8")
const SEA_DARK := Color("3d6a98")
const FOAM := Color("e4f1f1")

const SIGN_TILT_DEGREES := -24.0
const SIGN_SETTLE_SECONDS := 0.6
const VANE_FPS := 6.0
const VANE_FRAMES := 4
const VANE_CRANK_SECONDS := 1.0
const GUST_SECONDS := 1.8
const STORY_FRAMES := 4
const STORY_FRAME_SECONDS := 1.6

static var cache: Dictionary = {}

static func clear_cache() -> void:
	cache.clear()

# ---------------------------------------------------------------- pixel helpers

static func _new(w: int, h: int) -> Image:
	return Image.create_empty(w, h, false, Image.FORMAT_RGBA8)

static func _r(i: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	var box := Rect2i(x, y, w, h).intersection(Rect2i(Vector2i.ZERO, i.get_size()))
	if box.has_area():
		i.fill_rect(box, c)

static func _p(i: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < i.get_width() and y < i.get_height():
		i.set_pixel(x, y, c)

static func _noise(x: int, y: int) -> float:
	return float(((x * 73856093) ^ (y * 19349663) ^ 0x5bd1e995) & 1023) / 1023.0

static func _line(i: Image, x0: int, y0: int, x1: int, y1: int, c: Color) -> void:
	var dx := absi(x1 - x0)
	var dy := -absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1
	var sy := 1 if y0 < y1 else -1
	var err := dx + dy
	var x := x0
	var y := y0
	for _n in 400:
		_p(i, x, y, c)
		if x == x1 and y == y1:
			return
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x += sx
		if e2 <= dx:
			err += dx
			y += sy

static func _ell(i: Image, cx: int, cy: int, rx: int, ry: int, c: Color) -> void:
	for y in range(-ry, ry + 1):
		for x in range(-rx, rx + 1):
			var nx := float(x) / float(maxi(rx, 1))
			var ny := float(y) / float(maxi(ry, 1))
			if nx * nx + ny * ny <= 1.0:
				_p(i, cx + x, cy + y, c)

static func _ring(i: Image, cx: int, cy: int, rx: int, ry: int, c: Color) -> void:
	for y in range(-ry, ry + 1):
		for x in range(-rx, rx + 1):
			var nx := float(x) / float(maxi(rx, 1))
			var ny := float(y) / float(maxi(ry, 1))
			var d := nx * nx + ny * ny
			if d <= 1.0 and d > 0.55:
				_p(i, cx + x, cy + y, c)

static func _tri(i: Image, a: Vector2i, b: Vector2i, c: Vector2i, col: Color) -> void:
	var lo := Vector2i(mini(a.x, mini(b.x, c.x)), mini(a.y, mini(b.y, c.y)))
	var hi := Vector2i(maxi(a.x, maxi(b.x, c.x)), maxi(a.y, maxi(b.y, c.y)))
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var d1 := (x - b.x) * (a.y - b.y) - (a.x - b.x) * (y - b.y)
			var d2 := (x - c.x) * (b.y - c.y) - (b.x - c.x) * (y - c.y)
			var d3 := (x - a.x) * (c.y - a.y) - (c.x - a.x) * (y - a.y)
			var neg := d1 < 0 or d2 < 0 or d3 < 0
			var pos := d1 > 0 or d2 > 0 or d3 > 0
			if not (neg and pos):
				_p(i, x, y, col)

static func _tex(key: String, i: Image) -> Texture2D:
	var t := ImageTexture.create_from_image(i)
	t.set_meta("art_id", "wangan_repair_day_" + key)
	cache[key] = t
	return t

static func _board_color(color_id: String) -> Color:
	return Rules.COLOR_VALUES.get(color_id, Rules.COLOR_VALUES[Rules.COLOR_FADED])

# ---------------------------------------------------------------- sign

## 32x48 shop signboard hanging from a post; no lettering, just a wooden frame, board tint and a little fish-free
## stripe motif. Foot of the post is the bottom centre (16,47).
static func sign_texture(color_id: String) -> Texture2D:
	var key := "sign_" + color_id
	if cache.has(key):
		return cache[key]
	var board := _board_color(color_id)
	var i := _new(32, 48)
	# post
	_r(i, 14, 14, 4, 33, WOOD_DARK)
	_r(i, 14, 14, 1, 33, WOOD)
	_r(i, 12, 45, 8, 2, WOOD_DARK)
	_r(i, 13, 44, 6, 1, WOOD_LIGHT)
	# crossbar and board
	_r(i, 2, 3, 28, 2, WOOD_DARK)
	_r(i, 3, 5, 1, 3, ROPE_DARK)
	_r(i, 28, 5, 1, 3, ROPE_DARK)
	_r(i, 3, 8, 26, 16, INK)
	_r(i, 4, 9, 24, 14, board)
	_r(i, 4, 9, 24, 2, board.lightened(0.28))
	_r(i, 4, 21, 24, 2, board.darkened(0.25))
	for x in range(6, 26, 4):
		_r(i, x, 13, 2, 6, board.darkened(0.14))
	_r(i, 8, 15, 16, 2, board.lightened(0.45))
	for y in range(9, 23):
		for x in range(4, 28):
			if _noise(x, y) > 0.93:
				_p(i, x, y, board.darkened(0.12))
	_p(i, 3, 8, WOOD_LIGHT)
	_p(i, 28, 23, WOOD_DARK)
	return _tex(key, i)

## Ease-out from the tilt to upright. tilted=true -> SIGN_TILT_DEGREES. When not tilted: since_done < 0 means "no
## animation running" (upright); otherwise cubic ease-out over SIGN_SETTLE_SECONDS. reduced -> instant.
static func sign_angle(tilted: bool, since_done: float, reduced: bool) -> float:
	if tilted:
		return SIGN_TILT_DEGREES
	if reduced or since_done < 0.0 or since_done >= SIGN_SETTLE_SECONDS:
		return 0.0
	var t := clampf(since_done / SIGN_SETTLE_SECONDS, 0.0, 1.0)
	var inv := 1.0 - t
	return SIGN_TILT_DEGREES * inv * inv * inv

static func _zoom_of(canvas: CanvasItem) -> float:
	if canvas.has_method("view_zoom"):
		return float(canvas.call("view_zoom"))
	return 1.0

## base = post foot in canvas (pre-zoom) coordinates; the board pivots around the foot.
static func draw_sign(canvas: CanvasItem, base: Vector2, color_id: String, angle_deg: float) -> void:
	var z := _zoom_of(canvas)
	canvas.draw_set_transform(base * z, deg_to_rad(angle_deg), Vector2(z, z))
	canvas.draw_texture(sign_texture(color_id), Vector2(-16, -47))
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2(z, z))

# ---------------------------------------------------------------- vane

static func vane_frame(index: int) -> Texture2D:
	var f := posmod(index, VANE_FRAMES)
	var key := "vane_%d" % f
	if cache.has(key):
		return cache[key]
	var i := _new(32, 48)
	# stand
	_r(i, 15, 12, 2, 35, METAL)
	_r(i, 15, 12, 1, 35, METAL_LIGHT)
	_r(i, 10, 44, 12, 3, WOOD_DARK)
	_r(i, 11, 43, 10, 1, WOOD)
	# crank box and handle (rotates a quarter turn per frame)
	_r(i, 12, 31, 8, 7, WOOD_DARK)
	_r(i, 13, 32, 6, 5, WOOD)
	var ang := float(f) * PI * 0.5
	var hx := 16 + int(roundf(cos(ang) * 6.0))
	var hy := 34 + int(roundf(sin(ang) * 6.0))
	_line(i, 16, 34, hx, hy, METAL_LIGHT)
	_r(i, hx - 1, hy - 1, 3, 3, RED)
	_p(i, 16, 34, INK)
	# arrow: head triangle + fin tail, turns 90 degrees per frame
	var dir := Vector2(cos(ang + 0.5), sin(ang + 0.5) * 0.45)
	var cx := 16
	var cy := 9
	var tip := Vector2i(cx + int(roundf(dir.x * 11.0)), cy + int(roundf(dir.y * 11.0)))
	var tail := Vector2i(cx - int(roundf(dir.x * 11.0)), cy - int(roundf(dir.y * 11.0)))
	_line(i, tail.x, tail.y, tip.x, tip.y, METAL_LIGHT)
	var side := Vector2i(int(roundf(-dir.y * 4.0)) + 0, int(roundf(dir.x * 3.0)))
	_tri(i, tip, tip - Vector2i(int(roundf(dir.x * 4.0)), int(roundf(dir.y * 4.0))) + side,
		tip - Vector2i(int(roundf(dir.x * 4.0)), int(roundf(dir.y * 4.0))) - side, Rules.PENNANT_COLOR)
	_tri(i, tail, tail + Vector2i(int(roundf(dir.x * 5.0)), int(roundf(dir.y * 5.0))) + side,
		tail + Vector2i(int(roundf(dir.x * 5.0)), int(roundf(dir.y * 5.0))) - side, RED)
	_ell(i, cx, cy, 2, 2, INK)
	_p(i, cx, cy, METAL_LIGHT)
	return _tex(key, i)

static func vane_frame_for(t: float) -> Texture2D:
	return vane_frame(int(floorf(maxf(t, 0.0) * VANE_FPS)) % VANE_FRAMES)

# ---------------------------------------------------------------- rope

static func _coil(i: Image, w: int, h: int, outline: bool) -> void:
	var cx := w / 2
	var cy := h / 2 + 1
	var rx := w / 2 - 1
	var ry := h / 2 - 1
	if outline:
		_ell(i, cx, cy, rx + 1, ry + 1, INK)
	_ell(i, cx, cy, rx, ry, ROPE)
	_ring(i, cx, cy, rx, ry, ROPE_DARK)
	_ell(i, cx, cy, maxi(rx - 3, 1), maxi(ry - 2, 1), ROPE_LIGHT if w > 16 else ROPE)
	_ring(i, cx, cy, maxi(rx - 3, 1), maxi(ry - 2, 1), ROPE_DARK)
	_ell(i, cx, cy, maxi(rx - 6, 1), maxi(ry - 4, 1), INK if w > 16 else ROPE_DARK)
	# loose end
	_line(i, cx + rx - 1, cy + 1, mini(cx + rx + 1, w - 1), mini(cy + ry + 1, h - 1), ROPE_DARK)

static func rope_coil_texture() -> Texture2D:
	if cache.has("coil"):
		return cache["coil"]
	var i := _new(20, 14)
	_coil(i, 20, 14, false)
	_ell(i, 10, 12, 8, 1, Color(0, 0, 0, 0.18))
	_coil(i, 20, 13, false)
	return _tex("coil", i)

static func rope_carry_texture() -> Texture2D:
	if cache.has("carry"):
		return cache["carry"]
	var i := _new(16, 12)
	_coil(i, 16, 12, true)
	return _tex("carry", i)

# ---------------------------------------------------------------- shed

## 64x48 open-fronted shed: coil rack on the left (stowed 0..3 coils hang on pegs), small table on the right which
## shows snack bowls when snack is true.
static func shed_texture(stowed: int, snack: bool) -> Texture2D:
	var n := clampi(stowed, 0, Rules.ROPE_COUNT)
	var key := "shed_%d_%d" % [n, 1 if snack else 0]
	if cache.has(key):
		return cache[key]
	var i := _new(64, 48)
	# floor shadow
	_r(i, 2, 44, 60, 3, Color(0, 0, 0, 0.18))
	# back wall
	_r(i, 4, 14, 56, 30, WOOD_DARK)
	for x in range(6, 58, 6):
		_r(i, x, 15, 1, 29, Color("3a281e"))
	# posts
	_r(i, 3, 12, 4, 33, WOOD)
	_r(i, 3, 12, 1, 33, WOOD_LIGHT)
	_r(i, 57, 12, 4, 33, WOOD)
	_r(i, 57, 12, 1, 33, WOOD_LIGHT)
	# sloped roof, overhang, tiles
	for k in 11:
		var y := 3 + k
		var inset := 11 - k
		_r(i, inset, y, 64 - inset * 2, 1, ROOF.lerp(ROOF_DARK, float(k) / 11.0))
	_r(i, 0, 13, 64, 2, ROOF_DARK)
	_r(i, 12, 3, 40, 1, ROOF_LIGHT)
	for k in range(0, 11, 3):
		var inset2 := 11 - k
		for x in range(inset2 + 1, 63 - inset2, 4):
			_p(i, x, 3 + k, ROOF_LIGHT)
	# blue pennant tab on the ridge (festival colour)
	_tri(i, Vector2i(32, 0), Vector2i(32, 5), Vector2i(40, 2), Rules.PENNANT_COLOR)
	# rack on the left: horizontal beam with three pegs
	_r(i, 8, 20, 22, 2, WOOD_LIGHT)
	_r(i, 8, 22, 22, 1, WOOD)
	for peg in 3:
		var px := 12 + peg * 7
		_r(i, px, 22, 2, 3, WOOD_LIGHT)
		if peg < n:
			_ell(i, px + 1, 30, 4, 5, INK)
			_ell(i, px + 1, 30, 3, 4, ROPE)
			_ring(i, px + 1, 30, 3, 4, ROPE_DARK)
			_ell(i, px + 1, 30, 1, 2, INK)
			_line(i, px + 1, 25, px + 1, 26, ROPE_DARK)
	# table with optional bowls on the right
	_r(i, 36, 36, 22, 3, WOOD_LIGHT)
	_r(i, 36, 39, 22, 1, WOOD)
	_r(i, 38, 40, 2, 5, WOOD_DARK)
	_r(i, 54, 40, 2, 5, WOOD_DARK)
	if snack:
		_r(i, 36, 36, 22, 1, Color("f4e9d0"))
		for b in 3:
			var bx := 39 + b * 6
			_ell(i, bx + 2, 33, 3, 2, BOWL)
			_r(i, bx, 34, 5, 2, BOWL_SHADE)
			_r(i, bx + 1, 31, 3, 1, SOUP if b != 1 else Color("e9b949"))
			_p(i, bx + 1, 28 - (b % 2), Color(1, 1, 1, 0.55))
			_p(i, bx + 3, 27 + (b % 2), Color(1, 1, 1, 0.4))
	return _tex(key, i)

# ---------------------------------------------------------------- notice

## 32x32: wooden board on a stick with a wind pictogram (three swirling streaks) and a red cross. No glyphs.
static func closed_notice_texture() -> Texture2D:
	if cache.has("notice"):
		return cache["notice"]
	var i := _new(32, 32)
	_r(i, 15, 20, 3, 11, WOOD_DARK)
	_r(i, 3, 2, 26, 19, INK)
	_r(i, 4, 3, 24, 17, Color("e9dcb8"))
	_r(i, 4, 3, 24, 1, Color("f6ecd0"))
	# wind streaks with curls
	for row in 3:
		var y := 7 + row * 4
		_r(i, 6, y, 14 + (row % 2) * 3, 1, Color("5b7d96"))
		_ring(i, 21 + (row % 2) * 3, y - 1, 2, 2, Color("5b7d96"))
	# cross
	_line(i, 18, 11, 26, 18, RED)
	_line(i, 18, 12, 26, 19, RED)
	_line(i, 26, 11, 18, 18, RED)
	_line(i, 26, 12, 18, 19, RED)
	return _tex("notice", i)

static func journal_icon() -> Texture2D:
	if cache.has("journal"):
		return cache["journal"]
	var i := _new(32, 32)
	_r(i, 4, 3, 24, 26, INK)
	_r(i, 5, 4, 22, 24, Color("efe1bd"))
	_r(i, 5, 4, 3, 24, ROPE_DARK)
	# tiny pennant string
	_line(i, 9, 9, 25, 9, WOOD_DARK)
	for k in 4:
		var x := 10 + k * 4
		_tri(i, Vector2i(x, 10), Vector2i(x + 3, 10), Vector2i(x + 1, 14), Rules.PENNANT_COLOR)
	# tiny upright sign
	_r(i, 15, 21, 2, 6, WOOD_DARK)
	_r(i, 10, 16, 12, 6, INK)
	_r(i, 11, 17, 10, 4, Rules.COLOR_VALUES["sea_blue"])
	return _tex("journal", i)

# ---------------------------------------------------------------- pennants and gust (dynamic)

## Blue triangular flags hanging along a sagging string between from and to (pre-zoom canvas coordinates).
static func draw_pennants(canvas: CanvasItem, from: Vector2, to: Vector2, t: float, reduced: bool) -> void:
	var length := from.distance_to(to)
	if length < 4.0:
		return
	var segments := maxi(int(length / 6.0), 4)
	var sag := minf(length * 0.08, 9.0)
	var prev := from
	var points: Array[Vector2] = [from]
	for s in range(1, segments + 1):
		var u := float(s) / float(segments)
		var p := from.lerp(to, u) + Vector2(0, sag * 4.0 * u * (1.0 - u))
		points.append(p)
		canvas.draw_line(prev.round(), p.round(), Color("5b4636"), 1.0)
		prev = p
	var flags := maxi(int(length / 15.0), 2)
	for f in range(flags):
		var u2 := (float(f) + 0.7) / float(flags)
		var anchor := from.lerp(to, u2) + Vector2(0, sag * 4.0 * u2 * (1.0 - u2))
		var wave := 0.0 if reduced else sin(t * 3.0 + float(f) * 1.3) * 1.5
		var colour := Rules.PENNANT_COLOR.lightened(0.18) if f % 2 == 1 else Rules.PENNANT_COLOR
		var a := anchor.round()
		var tip := (anchor + Vector2(wave * 0.5, 9.0)).round()
		canvas.draw_colored_polygon(PackedVector2Array([a + Vector2(-3, 0), a + Vector2(4, 0), tip]), colour)
		canvas.draw_line(a + Vector2(-3, 0), a + Vector2(4, 0), colour.darkened(0.3), 1.0)

static func _gust_streaks(rect: Rect2, t: float, reduced: bool) -> Array:
	var out: Array = []
	for n in 14:
		var lane := _noise(n, 7)
		var y := rect.position.y + rect.size.y * (0.08 + 0.84 * lane)
		var speed := 0.7 + 0.6 * _noise(n, 13)
		var phase := _noise(n, 29)
		var prog := fposmod(t * speed / GUST_SECONDS * 1.4 + phase, 1.0)
		if reduced:
			prog = phase
		var x := rect.position.x - 60.0 + (rect.size.x + 120.0) * prog
		out.append(Rect2(x, y, 38.0 + 34.0 * _noise(n, 41), 1.0 + float(n % 2)))
	return out

## Streaks + leaves sweeping across rect. t = seconds since the gust began; fades in/out across GUST_SECONDS.
## reduced -> one static faint frame (no time dependence).
static func draw_gust(canvas: CanvasItem, rect: Rect2, t: float, reduced: bool) -> void:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var envelope := 0.22 if reduced else sin(clampf(t / GUST_SECONDS, 0.0, 1.0) * PI)
	if envelope <= 0.0:
		return
	if not reduced:
		canvas.draw_rect(rect, Color(0.85, 0.92, 0.95, 0.10 * envelope), true)
	for s in _gust_streaks(rect, t, reduced):
		var r: Rect2 = s
		var clipped := r.intersection(rect)
		if clipped.has_area():
			canvas.draw_rect(clipped, Color(1, 1, 1, 0.55 * envelope), true)
	var leaf_count := 3 if reduced else 9
	for n in leaf_count:
		var phase := _noise(n, 53)
		var prog := phase if reduced else fposmod(t / GUST_SECONDS * 1.2 + phase, 1.0)
		var x := rect.position.x - 20.0 + (rect.size.x + 40.0) * prog
		var wob := 0.0 if reduced else sin(t * 6.0 + float(n)) * 6.0
		var y := rect.position.y + rect.size.y * (0.15 + 0.7 * _noise(n, 61)) + wob
		if not rect.has_point(Vector2(x, y)):
			continue
		var tint := (LEAF if n % 2 == 0 else Color("c9a557"))
		tint.a = 0.85 * envelope
		var a := Vector2(x, y).round()
		canvas.draw_colored_polygon(PackedVector2Array([a + Vector2(-3, 0), a + Vector2(0, -2), a + Vector2(3, 0), a + Vector2(0, 2)]), tint)

# ---------------------------------------------------------------- story (shared journal animation)

static func story_frame_at(t: float) -> Texture2D:
	return story_frame(clampi(int(floorf(maxf(t, 0.0) / STORY_FRAME_SECONDS)), 0, STORY_FRAMES - 1))

static func story_frame(index: int) -> Texture2D:
	var f := clampi(index, 0, STORY_FRAMES - 1)
	var key := "story_%d" % f
	if cache.has(key):
		return cache[key]
	var i := _new(192, 108)
	match f:
		0:
			_story_scene(i, Color("f3e2b4"), Color("8fb4c9"), 0)
			_story_shop(i, false, 0.0, false)
			_story_sign_post(i, 50, 0.0, Rules.COLOR_VALUES["faded"])
			_line(i, 52, 66, 108, 92, ROPE_DARK)
			_story_person(i, 112, 96, Color("d88f73"), 0)
			_story_coil(i, 138, 96)
			_story_coil(i, 70, 98)
			_story_palm(i, 20, 0.0)
		1:
			_story_scene(i, Color("8c97a3"), Color("5b6f84"), 1)
			_story_shop(i, true, 0.0, false)
			_story_palm(i, 22, 0.9)
			_story_coil(i, 150, 30)
			_story_streaks(i)
		2:
			_story_scene(i, Color("cfe6ef"), Color("7fb2cf"), 2)
			_story_shop(i, true, 0.0, true)
			_story_sign_post(i, 50, -6.0, Rules.COLOR_VALUES["faded"])
			_story_palm(i, 20, 0.0)
			_story_sun(i, 160, 22)
		_:
			_story_scene(i, Color("9ed2ec"), Color("6fa7cc"), 3)
			_story_shop(i, false, 0.0, true)
			_story_sign_post(i, 50, 0.0, Rules.COLOR_VALUES["coral"])
			_story_palm(i, 20, 0.0)
			_story_sun(i, 168, 16)
			_story_pennants(i)
			_story_table(i, 132, 92)
			_story_person(i, 120, 96, Color("d88f73"), 1)
			_story_person(i, 158, 96, Color("a1bac6"), 2)
	return _tex(key, i)

static func _story_scene(i: Image, sky_top: Color, sea: Color, mood: int) -> void:
	for y in 62:
		_r(i, 0, y, 192, 1, sky_top.lerp(Color("f6f0dc") if mood != 1 else Color("a9b2bb"), float(y) / 62.0 * 0.6))
	# clouds
	if mood == 1:
		for k in 6:
			_ell(i, 18 + k * 34, 12 + (k % 3) * 7, 22, 6, Color("6c7886"))
			_ell(i, 24 + k * 34, 10 + (k % 3) * 7, 14, 4, Color("7e8a97"))
	elif mood == 0:
		_ell(i, 150, 14, 18, 4, Color("fff6dc"))
		_ell(i, 40, 20, 14, 3, Color("fff6dc"))
	elif mood == 3:
		_ell(i, 80, 12, 16, 3, Color("fffaf0"))
	# sea band
	for y in range(56, 74):
		var base := sea.lerp(SEA_DARK, float(y - 56) / 18.0 * (0.9 if mood == 1 else 0.4))
		_r(i, 0, y, 192, 1, base)
	for n in 60:
		var wx := int(_noise(n, 3) * 192.0)
		var wy := 57 + int(_noise(n, 9) * 16.0)
		if mood == 1:
			_r(i, wx, wy, 5 + n % 4, 1, FOAM)
			_r(i, wx + 2, wy - 1, 3, 1, FOAM)
		elif mood == 2:
			if n % 4 == 0:
				_r(i, wx, wy, 7, 1, Color("d4e8ee"))
		elif n % 3 == 0:
			_r(i, wx, wy, 3 + n % 3, 1, Color("c8e2ec"))
	# ground: sand lane and stone edge
	_r(i, 0, 74, 192, 34, SAND)
	for n in 120:
		var gx := int(_noise(n, 71) * 192.0)
		var gy := 75 + int(_noise(n, 77) * 32.0)
		_p(i, gx, gy, Color("d4b982"))
	_r(i, 0, 74, 192, 2, Color("b99c68"))
	_r(i, 0, 102, 192, 6, Color("c9aa72"))

static func _story_palm(i: Image, x: int, bend: float) -> void:
	# trunk curves with bend (0 upright .. 1 bent over)
	var px := x
	var py := 92
	for s in 22:
		var u := float(s) / 21.0
		var nx := x + int(roundf(bend * 26.0 * u * u))
		var ny := 92 - s * 2
		_r(i, nx, ny, 3, 2, WOOD)
		_p(i, nx, ny, WOOD_DARK)
		px = nx
		py = ny
	var crown := Vector2i(px + 1, py)
	for k in 6:
		var a := -PI * 0.5 + (float(k) - 2.5) * 0.55 + bend * 1.0
		var tip := crown + Vector2i(int(roundf(cos(a) * 17.0)), int(roundf(sin(a) * 11.0)) + int(roundf(4.0 * bend)))
		_line(i, crown.x, crown.y, tip.x, tip.y, LEAF)
		_line(i, crown.x, crown.y + 1, tip.x, tip.y + 1, LEAF_DARK)
	_ell(i, crown.x, crown.y + 1, 2, 2, WOOD_DARK)

static func _story_shop(i: Image, shuttered: bool, _unused: float, sign_upright_view: bool) -> void:
	# small corner shop: wall, roof, door/window, awning
	_r(i, 66, 38, 52, 40, Color("e9d9b0"))
	_r(i, 66, 38, 52, 2, Color("fff1cf"))
	_r(i, 64, 28, 56, 10, ROOF)
	_r(i, 64, 28, 56, 2, ROOF_LIGHT)
	for x in range(66, 118, 5):
		_r(i, x, 31, 1, 7, ROOF_DARK)
	_r(i, 64, 38, 56, 2, ROOF_DARK)
	# window
	_r(i, 72, 50, 22, 16, INK)
	if shuttered:
		_r(i, 73, 51, 20, 14, WOOD)
		for y in range(53, 65, 3):
			_r(i, 73, y, 20, 1, WOOD_DARK)
	else:
		_r(i, 73, 51, 20, 14, Color("9ed2ec") if sign_upright_view else Color("cfe6ef"))
		_r(i, 73, 57, 20, 1, INK)
		_r(i, 82, 51, 1, 14, INK)
	# door
	_r(i, 100, 50, 12, 28, INK)
	_r(i, 101, 51, 10, 27, WOOD if shuttered else Color("b7794a"))
	_p(i, 109, 65, Color("f4e9d0"))
	_r(i, 66, 76, 52, 2, Color("b99c68"))

static func _story_sign_post(i: Image, x: int, tilt: float, color: Color) -> void:
	_r(i, x, 56, 3, 22, WOOD_DARK)
	_r(i, x - 9 + int(tilt), 50, 21, 11, INK)
	_r(i, x - 8 + int(tilt), 51, 19, 9, color)
	_r(i, x - 8 + int(tilt), 51, 19, 2, color.lightened(0.3))

static func _story_person(i: Image, x: int, y: int, shirt: Color, pose: int) -> void:
	# 8x16 villager; pose 0 stooping with rope, 1/2 standing
	var head_y := y - 14 + (3 if pose == 0 else 0)
	_ell(i, x, head_y, 3, 3, Color("e8bd96"))
	_r(i, x - 3, head_y - 3, 7, 2, Color("3a2a22"))
	_r(i, x - 3, head_y + 3, 7, 7, shirt)
	_r(i, x - 3, head_y + 10, 3, 4, Color("3f4a63"))
	_r(i, x + 1, head_y + 10, 3, 4, Color("3f4a63"))
	if pose == 0:
		_line(i, x + 3, head_y + 5, x + 9, head_y + 8, shirt)
	elif pose == 1:
		_line(i, x + 3, head_y + 5, x + 6, head_y + 2, shirt)

static func _story_coil(i: Image, x: int, y: int) -> void:
	_ell(i, x, y, 5, 3, ROPE_DARK)
	_ell(i, x, y - 1, 4, 2, ROPE)
	_ell(i, x, y - 1, 1, 1, INK)

static func _story_streaks(i: Image) -> void:
	for n in 22:
		var x := int(_noise(n, 5) * 170.0)
		var y := 8 + int(_noise(n, 17) * 90.0)
		_r(i, x, y, 18 + n % 14, 1, Color("f1f6f8"))
	# leaves in the wind
	for n in 8:
		var x2 := 10 + int(_noise(n, 83) * 170.0)
		var y2 := 14 + int(_noise(n, 89) * 70.0)
		_tri(i, Vector2i(x2, y2), Vector2i(x2 + 5, y2 + 1), Vector2i(x2 + 2, y2 + 3), LEAF)

static func _story_sun(i: Image, cx: int, cy: int) -> void:
	for k in 12:
		var a := float(k) / 12.0 * TAU
		_line(i, cx + int(roundf(cos(a) * 10.0)), cy + int(roundf(sin(a) * 10.0)),
			cx + int(roundf(cos(a) * 15.0)), cy + int(roundf(sin(a) * 15.0)), Color("ffe08a"))
	_ell(i, cx, cy, 8, 8, Color("ffd45e"))
	_ell(i, cx - 2, cy - 2, 4, 4, Color("fff0a8"))

static func _story_pennants(i: Image) -> void:
	var from := Vector2(8, 22)
	var to := Vector2(184, 26)
	var prev := from
	for s in range(1, 25):
		var u := float(s) / 24.0
		var p := from.lerp(to, u) + Vector2(0, 8.0 * 4.0 * u * (1.0 - u))
		_line(i, int(prev.x), int(prev.y), int(p.x), int(p.y), Color("5b4636"))
		prev = p
	for f in 12:
		var u2 := (float(f) + 0.5) / 12.0
		var a := from.lerp(to, u2) + Vector2(0, 8.0 * 4.0 * u2 * (1.0 - u2))
		var c := Rules.PENNANT_COLOR if f % 2 == 0 else Rules.PENNANT_COLOR.lightened(0.2)
		_tri(i, Vector2i(int(a.x) - 3, int(a.y)), Vector2i(int(a.x) + 4, int(a.y)), Vector2i(int(a.x), int(a.y) + 9), c)

static func _story_table(i: Image, x: int, y: int) -> void:
	_r(i, x - 14, y - 8, 30, 3, WOOD_LIGHT)
	_r(i, x - 12, y - 5, 2, 12, WOOD_DARK)
	_r(i, x + 12, y - 5, 2, 12, WOOD_DARK)
	for b in 3:
		var bx := x - 10 + b * 10
		_ell(i, bx + 2, y - 11, 4, 2, BOWL)
		_r(i, bx - 1, y - 10, 7, 2, BOWL_SHADE)
		_r(i, bx, y - 13, 5, 1, SOUP if b != 1 else Color("e9b949"))
