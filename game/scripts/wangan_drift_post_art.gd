extends RefCounted

# Original procedural pixel art for the Wangan Drift Post. Static, cached,
# nearest-filtered textures: harbor() 320x144, stamp() 32x32, boat() 64x32
# (transparent cutout, origin = top-left), kiosk() 32x48 (feet at bottom centre).

const INK := Color("111a2e")
const NAVY := Color("1b2a4a")
const DUSK := Color("2f4b7a")
const SEA := Color("3d6a98")
const FOAM := Color("a9d3e0")
const ROCK_DARK := Color("2b3342")
const ROCK := Color("4a5668")
const ROCK_LIGHT := Color("6e7c8c")
const WOOD_DARK := Color("4a3426")
const WOOD := Color("7a5636")
const WOOD_LIGHT := Color("a8794a")
const PAPER := Color("f4dfa8")
const LAMP := Color("ffc866")
const LAMP_DEEP := Color("e8873a")
const RED := Color("c4503f")
const CREAM := Color("fff3d6")
const SAND := Color("e8cfa2")

static var cache: Dictionary = {}

static func clear_cache() -> void:
	cache.clear()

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

static func _disc(i: Image, cx: int, cy: int, rad: int, c: Color) -> void:
	for y in range(-rad, rad + 1):
		for x in range(-rad, rad + 1):
			if x * x + y * y <= rad * rad + rad:
				_p(i, cx + x, cy + y, c)

static func _tex(key: String, i: Image) -> Texture2D:
	var t := ImageTexture.create_from_image(i)
	t.set_meta("art_id", "wangan_drift_post_" + key)
	cache[key] = t
	return t

static func _lantern(i: Image, cx: int, top: int, glow: bool = true) -> void:
	if glow:
		for y in range(-5, 12):
			for x in range(-8, 9):
				if x * x + (y - 3) * (y - 3) <= 60 and (x + y) % 2 == 0:
					_p(i, cx + x, top + y, Color(1.0, 0.78, 0.4, 0.22))
	_r(i, cx - 1, top, 3, 1, INK)
	_r(i, cx - 2, top + 1, 5, 7, LAMP_DEEP)
	_r(i, cx - 1, top + 1, 3, 6, PAPER)
	# tiny envelope flap "V" so the paper lantern reads as a letter
	_p(i, cx - 1, top + 2, LAMP_DEEP)
	_p(i, cx, top + 3, LAMP_DEEP)
	_p(i, cx + 1, top + 2, LAMP_DEEP)
	_r(i, cx - 1, top + 8, 3, 1, INK)

static func harbor() -> Texture2D:
	if cache.has("harbor"):
		return cache["harbor"]
	var i := _new(320, 144)
	# blue-hour sky: banded gradient from navy to a warm-teal horizon
	for y in 72:
		var b := floorf(float(y) / 72.0 * 8.0) / 8.0
		_r(i, 0, y, 320, 1, NAVY.lerp(Color("6f8fae"), b * b).lerp(Color("e0a77a"), maxf(0.0, b - 0.8) * 2.5))
	for n in 70:
		var sx := int(_noise(n, 3) * 320.0)
		var sy := int(_noise(n, 9) * 40.0)
		_p(i, sx, sy, CREAM if n % 5 == 0 else Color("8ea6c8"))
	_disc(i, 248, 22, 6, Color("f2ead0"))
	_disc(i, 251, 20, 5, Color("2d466f"))
	# far headland silhouette
	for x in 320:
		var h := 7 + int(5.0 * sin(x * 0.045) + 3.0 * sin(x * 0.13 + 1.0))
		_r(i, x, 72 - h, 1, h, Color("233a5e"))
	# sea bands with glints
	for y in range(72, 112):
		var t := float(y - 72) / 40.0
		_r(i, 0, y, 320, 1, DUSK.lerp(SEA, t).darkened(0.1 * float(y % 2)))
	for n in 90:
		var wx := int(_noise(n, 21) * 320.0)
		var wy := 74 + int(_noise(n, 5) * 36.0)
		_r(i, wx, wy, 3 + n % 4, 1, FOAM if n % 3 == 0 else Color("5c8bb4"))
	for y in range(72, 100):
		_r(i, 252 + int(sin(y * 0.9) * 2.0), y, 2, 1, Color("d8e4e0", 0.6))
	# piling posts and dock deck
	for px in [78, 118, 158, 198, 238]:
		_r(i, px, 104, 4, 20, WOOD_DARK)
		_r(i, px, 104, 1, 20, WOOD)
	_r(i, 56, 110, 208, 34, WOOD)
	_r(i, 56, 110, 208, 2, WOOD_LIGHT)
	for y in range(114, 144, 7):
		_r(i, 56, y, 208, 1, WOOD_DARK)
	for y in range(112, 144):
		var off := ((y - 112) / 7) * 17
		for x in range(56 + off % 23, 264, 23):
			_p(i, x, y, WOOD_DARK)
		for x in range(56, 264):
			if _noise(x, y) > 0.94:
				_p(i, x, y, WOOD_LIGHT)
	_r(i, 56, 144 - 1, 208, 1, WOOD_DARK)
	# rock banks (left and right), faceted with lit tops
	for side in 2:
		for k in 72:
			var x := k if side == 0 else 319 - k
			var rise := 1.0 - float(k) / 72.0
			var h := 20 + int(rise * 46.0 + 7.0 * _noise(k / 3, side + 4))
			for y in range(144 - h, 144):
				var n := _noise(x / 3, y / 3)
				var c := ROCK_DARK if n < 0.35 else (ROCK if n < 0.8 else ROCK_LIGHT)
				if y == 144 - h:
					c = ROCK_LIGHT
				elif y < 144 - h + 3 and c == ROCK_DARK:
					c = ROCK
				_p(i, x, y, c)
	# lamp poles with a looped line of letter lanterns
	for px in [74, 246]:
		_r(i, px, 36, 3, 76, WOOD_DARK)
		_r(i, px, 36, 1, 76, WOOD)
		_r(i, px - 2, 34, 7, 2, WOOD_DARK)
	for k in range(75, 247):
		var u := float(k - 75) / 171.0
		_p(i, k, 38 + int(sin(u * PI) * 12.0), INK)
	for n in 7:
		var u := (float(n) + 0.5) / 7.0
		var lx := 75 + int(u * 171.0)
		_lantern(i, lx, 38 + int(sin(u * PI) * 12.0) + 1)
	# bollards, a stray mail crate and a gull-white rope coil
	for bx in [96, 224]:
		_r(i, bx, 118, 6, 8, WOOD_DARK)
		_r(i, bx - 1, 117, 8, 2, WOOD_LIGHT)
	_r(i, 150, 124, 16, 10, WOOD_DARK)
	_r(i, 151, 125, 14, 8, WOOD_LIGHT)
	_r(i, 151, 128, 14, 1, WOOD_DARK)
	_r(i, 156, 126, 4, 3, CREAM)
	_p(i, 157, 127, RED)
	return _tex("harbor", i)

static func stamp(kind: String = "shell") -> Texture2D:
	var key := "stamp_" + ("wave" if kind == "wave" else "shell")
	if cache.has(key):
		return cache[key]
	var i := _new(32, 32)
	_r(i, 0, 0, 32, 32, CREAM)
	# perforated edge: transparent teeth every 4px
	for k in range(0, 32, 4):
		for e in [0, 31]:
			_p(i, k + 1, e, Color(0, 0, 0, 0))
			_p(i, k + 2, e, Color(0, 0, 0, 0))
			_p(i, e, k + 1, Color(0, 0, 0, 0))
			_p(i, e, k + 2, Color(0, 0, 0, 0))
	for c in [Vector2i(0, 0), Vector2i(31, 0), Vector2i(0, 31), Vector2i(31, 31)]:
		_p(i, c.x, c.y, Color(0, 0, 0, 0))
	_r(i, 3, 3, 26, 26, DUSK)
	_r(i, 4, 4, 24, 24, NAVY)
	for y in range(4, 28):
		_r(i, 4, y, 24, 1, NAVY.lerp(Color("3f6a98"), float(y - 4) / 24.0))
	_disc(i, 23, 9, 3, Color("f2ead0"))
	if kind == "wave":
		for row in 3:
			var y0 := 15 + row * 4
			for x in range(5, 27):
				var yy := y0 + int(round(1.6 * sin((x + row * 3) * 0.7)))
				_p(i, x, yy, FOAM if row == 0 else Color("7fb0cf"))
				_p(i, x, yy + 1, SEA if row < 2 else DUSK)
		_p(i, 12, 13, CREAM)
		_p(i, 13, 12, CREAM)
	else:
		# scallop shell: fan of ribs on a sandy sea-floor
		_r(i, 4, 23, 24, 5, SAND.darkened(0.25))
		for a in range(-4, 5):
			for d in range(2, 11):
				var x := 16 + int(round(sin(a * 0.3) * d))
				var y := 22 - int(round(cos(a * 0.3) * d))
				_p(i, x, y, Color("f0b394") if (a + 4) % 2 == 0 else Color("fbd9bf"))
		for a in range(-4, 5):
			var x := 16 + int(round(sin(a * 0.3) * 10.5))
			var y := 22 - int(round(cos(a * 0.3) * 10.5))
			_p(i, x, y, RED)
		_r(i, 13, 22, 6, 3, Color("c98a6a"))
		_r(i, 14, 25, 4, 1, WOOD_DARK)
	# denomination mark
	_r(i, 6, 25, 4, 1, CREAM)
	_p(i, 6, 26, CREAM)
	_r(i, 24, 25, 3, 1, LAMP)
	return _tex(key, i)

static func boat() -> Texture2D:
	if cache.has("boat"):
		return cache["boat"]
	var i := _new(64, 32)
	# sail and mast
	_r(i, 30, 2, 2, 20, WOOD_DARK)
	for y in range(4, 19):
		_r(i, 32, y, 2 + (y - 4) * 2 / 3 + 1, 1, CREAM.darkened(0.06 * float(y % 3)))
	for y in range(5, 17):
		_r(i, 26 - (y - 5) / 3, y, 4 + (y - 5) / 3, 1, SAND)
	_r(i, 30, 1, 5, 2, RED)
	_p(i, 35, 0, RED)
	# hull
	for y in range(20, 28):
		var inset := (y - 20) / 2 + int(y > 24)
		_r(i, 4 + inset * 2, y, 56 - inset * 4 + (4 if y < 22 else 0) - 2, 1, WOOD if y < 24 else WOOD_DARK)
	_r(i, 6, 20, 54, 1, WOOD_LIGHT)
	_r(i, 8, 23, 48, 1, RED)
	# cabin with lantern and letter sacks
	_r(i, 40, 12, 12, 8, WOOD_LIGHT)
	_r(i, 39, 11, 14, 2, RED)
	_r(i, 43, 14, 4, 4, LAMP)
	_p(i, 44, 15, LAMP_DEEP)
	_p(i, 45, 16, LAMP_DEEP)
	_r(i, 11, 15, 7, 5, SAND)
	_r(i, 12, 14, 5, 1, SAND)
	_r(i, 12, 16, 5, 1, WOOD_DARK)
	_r(i, 19, 17, 6, 3, Color("b3875a"))
	_r(i, 20, 18, 4, 1, CREAM)
	# bow lantern, wake foam under the keel
	_r(i, 60, 17, 1, 3, WOOD_DARK)
	_r(i, 59, 14, 3, 3, LAMP)
	for x in range(2, 62):
		if (x + x / 7) % 3 != 0:
			_p(i, x, 28, FOAM if x % 2 == 0 else Color("7fb0cf"))
	for x in range(6, 56, 5):
		_r(i, x, 30, 3, 1, Color("7fb0cf"))
	for x in range(3, 60):
		if _noise(x, 7) > 0.8:
			_p(i, x, 21 + x % 3, INK)
	return _tex("boat", i)

static func kiosk() -> Texture2D:
	if cache.has("kiosk"):
		return cache["kiosk"]
	var i := _new(32, 48)
	# posts and counter
	_r(i, 5, 14, 2, 33, WOOD_DARK)
	_r(i, 25, 14, 2, 33, WOOD_DARK)
	_r(i, 4, 30, 24, 14, WOOD)
	_r(i, 4, 30, 24, 2, WOOD_LIGHT)
	for x in range(8, 28, 6):
		_r(i, x, 33, 1, 11, WOOD_DARK)
	_r(i, 4, 44, 24, 3, WOOD_DARK)
	# scalloped striped awning
	for x in range(2, 30):
		var stripe := RED if (x / 4) % 2 == 0 else CREAM
		_r(i, x, 7, 1, 7, stripe)
		if x % 4 in [1, 2]:
			_r(i, x, 14, 1, 2, stripe)
	_r(i, 4, 4, 24, 3, WOOD_DARK)
	_r(i, 8, 2, 16, 2, WOOD_DARK)
	_r(i, 2, 7, 28, 1, Color("8c2f2a"))
	# hanging lantern, letter sign and the letterbag on the counter
	_r(i, 15, 16, 2, 1, INK)
	_r(i, 14, 17, 4, 5, LAMP)
	_p(i, 15, 18, LAMP_DEEP)
	_p(i, 16, 19, LAMP_DEEP)
	_r(i, 8, 23, 6, 5, CREAM)
	_p(i, 9, 24, RED)
	_p(i, 10, 25, RED)
	_p(i, 11, 24, RED)
	_r(i, 16, 22, 10, 8, Color("b3875a"))
	_r(i, 17, 21, 8, 1, Color("b3875a"))
	_r(i, 16, 24, 10, 1, WOOD_DARK)
	_r(i, 20, 25, 2, 2, LAMP)
	_r(i, 18, 29, 6, 1, INK)
	# envelope poking out of the bag
	_r(i, 6, 29, 5, 1, CREAM)
	return _tex("kiosk", i)
