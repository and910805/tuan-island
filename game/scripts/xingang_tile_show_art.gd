extends RefCounted
## 新港「彩陶牌日」的原創像素圖（全部程式繪製，沒有外部素材）。
## 三種釉色 × 三種紋樣 = 九種 12×12 陶片；另有四站導覽圖、17:00 的陶片牆（馬賽克）與回憶頁的修復插圖。
## 所有函式都是純函式：同樣的輸入給同樣的圖，圖按輸入快取。紋樣與釉色編號與快照的 [glaze, pattern] 一致。

const TILE := 12
const COLS := 8
const ROWS := 3
const MAX_TILES := COLS * ROWS
const GLAZE_NAMES := ["松綠釉", "朱紅釉", "蛋黃釉"]
const PATTERN_NAMES := ["回紋", "魚鱗", "菱花"]
## [底色, 亮色, 暗色]
const PALETTE := [
	[Color("4f8a6b"), Color("9bd0a8"), Color("2c5644")],
	[Color("b9553b"), Color("eb9f76"), Color("763022")],
	[Color("d9a93f"), Color("f6e08f"), Color("8f6a26")],
]
const OUTLINE := Color("3a2c24")
const GROUT := Color("6b5a4c")
const PLASTER := Color("d8c9a8")
const PLASTER_DARK := Color("b9a784")
const ROOF := Color("5b3d34")
const ROOF_LIGHT := Color("87604f")
const GOLD := Color("ffd45e")

static var _cache: Dictionary = {}

# ------------------------------------------------------------------ helpers --

static func clean(g: int, p: int) -> bool:
	return g >= 0 and g < 3 and p >= 0 and p < 3

static func _image(w: int, h: int, fill: Color = Color(0, 0, 0, 0)) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(fill)
	return img

static func _rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	var r := Rect2i(x, y, w, h).intersection(Rect2i(0, 0, img.get_width(), img.get_height()))
	if r.size.x > 0 and r.size.y > 0:
		img.fill_rect(r, c)

static func _dot(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)

static func _grey(c: Color) -> Color:
	var l: float = c.r * 0.3 + c.g * 0.59 + c.b * 0.11
	return Color(l * 0.9 + 0.08, l * 0.9 + 0.08, l * 0.9 + 0.08, c.a)

static func _texture(key: String, build: Callable) -> Texture2D:
	if not _cache.has(key):
		if _cache.size()>=96:_cache.erase(_cache.keys()[0])
		_cache[key] = ImageTexture.create_from_image(build.call() as Image)
	return _cache[key] as Texture2D

## 0 底、1 亮、2 暗；x、y 在 10×10 內。三種紋樣的輪廓差得夠遠，縮小也分得出來。
static func _shade(p: int, x: int, y: int) -> int:
	match p:
		0:  # 回紋：同心方框，左上留一個缺口
			var d: int = mini(mini(x, y), mini(9 - x, 9 - y))
			if d == 0:
				return 0 if (x == 0 and y < 4) else 1
			if d == 2:
				return 2
			if d == 4 and x < 6 and x > 3:
				return 1
			return 0
		1:  # 魚鱗：一排排錯位的小弧
			var xo: int = (x + ((y / 2) % 2) * 2) % 4
			if y % 2 == 0:
				return 1 if (xo == 1 or xo == 2) else 0
			return 2 if (xo == 0 or xo == 3) else 0
		_:  # 菱花：中心花蕊、外圈菱形、四角小點
			var dx: float = absf(float(x) - 4.5)
			var dy: float = absf(float(y) - 4.5)
			var m: float = dx + dy
			if m < 1.6:
				return 1
			if m < 2.6:
				return 0
			if m < 3.6:
				return 2
			if dx >= 3.5 and dy >= 3.5:
				return 1
			return 0

static func _blit_tile(img: Image, ox: int, oy: int, g: int, p: int, grey: bool = false) -> void:
	var pal: Array = PALETTE[g]
	var edge: Color = OUTLINE
	_rect(img, ox, oy, TILE, TILE, _grey(edge) if grey else edge)
	for y in 10:
		for x in 10:
			var c: Color = pal[_shade(p, x, y)]
			_dot(img, ox + 1 + x, oy + 1 + y, _grey(c) if grey else c)
	# 左上一格高光，看起來像上過釉的立體陶片
	var hi: Color = (pal[1] as Color).lightened(0.25)
	_dot(img, ox + 1, oy + 1, _grey(hi) if grey else hi)

# ------------------------------------------------------------------- tiles --

## 單片陶片（TILE×TILE）。編號不合法回 null。
static func tile_texture(g: int, p: int) -> Texture2D:
	if not clean(g, p):
		return null
	return _texture("tile:%d:%d" % [g, p], func() -> Image:
		var img := _image(TILE, TILE)
		_blit_tile(img, 0, 0, g, p)
		return img)

## 九片全部排成 3×3 的小圖樣冊（備用／縮圖）。
static func swatch_texture() -> Texture2D:
	return _texture("swatch", func() -> Image:
		var img := _image(TILE * 3 + 4, TILE * 3 + 4, PLASTER)
		for g in 3:
			for p in 3:
				_blit_tile(img, 2 + p * TILE, 2 + g * TILE, g, p)
		return img)

# ----------------------------------------------------------- tile wall (kiln) --

## 17:00 的陶片牆。shown 是目前翻出幾片（動畫用）；own 是自己的 [g,p]，找到第一片相同的畫金框。
## gallery 是 [[g,p],…]，只取合法的、最後 MAX_TILES 片；沒有身分資訊。
static func clean_gallery(gallery: Array) -> Array:
	var out: Array = []
	for item in gallery:
		if item is Array and (item as Array).size() == 2:
			var g: int = int((item as Array)[0])
			var p: int = int((item as Array)[1])
			if clean(g, p):
				out.append([g, p])
	if out.size() > MAX_TILES:
		out = out.slice(out.size() - MAX_TILES)
	return out

static func wall_size() -> Vector2i:
	return Vector2i(COLS * (TILE + 1) + 3, ROWS * (TILE + 1) + 11)

static func wall_texture(gallery: Array, own: Array, shown: int = -1) -> Texture2D:
	var tiles: Array = clean_gallery(gallery)
	var count: int = tiles.size() if shown < 0 else clampi(shown, 0, tiles.size())
	var mine: int = -1
	if own.size() == 2 and clean(int(own[0]), int(own[1])):
		for i in tiles.size():
			if int((tiles[i] as Array)[0]) == int(own[0]) and int((tiles[i] as Array)[1]) == int(own[1]):
				mine = i
				break
	var key := "wall:%s:%d:%d" % [JSON.stringify(tiles), count, mine]
	return _texture(key, func() -> Image:
		var size := wall_size()
		var img := _image(size.x, size.y, PLASTER)
		# 屋簷：兩排瓦片
		_rect(img, 0, 0, size.x, 8, ROOF)
		for x in range(0, size.x, 4):
			_rect(img, x, 5, 3, 3, ROOF_LIGHT)
			_rect(img, x + 2, 1, 2, 2, ROOF_LIGHT)
		_rect(img, 0, 8, size.x, 1, OUTLINE)
		# 牆面灰縫與空格
		_rect(img, 0, 9, size.x, size.y - 9, GROUT)
		for i in MAX_TILES:
			var cx: int = 2 + (i % COLS) * (TILE + 1)
			var cy: int = 10 + (i / COLS) * (TILE + 1)
			if i < count:
				var t: Array = tiles[i]
				_blit_tile(img, cx, cy, int(t[0]), int(t[1]))
			else:
				_rect(img, cx, cy, TILE, TILE, PLASTER_DARK)
				_dot(img, cx + 5, cy + 5, GROUT)
				_dot(img, cx + 6, cy + 6, GROUT)
		if mine >= 0 and mine < count:
			var ox: int = 2 + (mine % COLS) * (TILE + 1) - 1
			var oy: int = 10 + (mine / COLS) * (TILE + 1) - 1
			for k in TILE + 2:
				for edge in [[k, 0], [k, TILE + 1], [0, k], [TILE + 1, k]]:
					_dot(img, ox + int(edge[0]), oy + int(edge[1]), GOLD)
		return img)

# ----------------------------------------------------------- kiln opening --

## 開窯動畫總長（秒）。0–1.2 窯門閘落下 → 1.2–2.2 靜止 → 2.2–4.6 緩緩升起 → 之後餘燼微光與飄塵。
const KILN_SEQUENCE_SECONDS := 6.0
const KILN_LIFT_SECONDS := 2.2
const KILN_W := 160
const KILN_H := 90
const KILN_FLOOR := 70
const KILN_CX := 80

static func _kr(c: CanvasItem, x: float, y: float, w: float, h: float, col: Color) -> void:
	if w > 0.0 and h > 0.0:
		c.draw_rect(Rect2(x, y, w, h), col)

static func _ease(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

static func _hash(i: int, salt: float) -> float:
	return fposmod(sin(float(i) * 12.9898 + salt * 78.233) * 43758.5453, 1.0)

## 窯口與穹頂在第 y 列的半寬（0 表示該列不在輪廓內）。
static func _dome_half(y: int) -> float:
	if y < 16 or y >= KILN_FLOOR:
		return 0.0
	if y >= 34:
		return 34.0
	var dy: float = (34.0 - float(y) - 0.5) / 18.0
	return 34.0 * sqrt(maxf(0.0, 1.0 - dy * dy))

static func _mouth_half(y: int) -> float:
	if y < 32 or y >= KILN_FLOOR:
		return 0.0
	if y >= 46:
		return 14.0
	var dy: float = 46.0 - float(y) - 0.5
	return sqrt(maxf(0.0, 196.0 - dy * dy))

## 窯門閘覆蓋比例 0..1：先落下、停一拍、再升起。
static func _kiln_cover(t: float) -> float:
	if t < 1.2:
		return _ease(t / 1.2)
	if t < KILN_LIFT_SECONDS:
		return 1.0
	return 1.0 - _ease((t - KILN_LIFT_SECONDS) / 2.4)

## 開窯開場畫面。固定像素鏡頭（160×90 的虛擬畫布，置中、整數倍放大）。
## reduced 為 true 時不動，直接畫收尾定格（閘門全開、餘燼微光、塵粒靜止）。
## 不畫使用者作品：之後由 UI 疊上 wall_texture。
static func draw_opening(canvas: CanvasItem, size: Vector2, elapsed: float, reduced: bool) -> void:
	if canvas == null or size.x <= 0.0 or size.y <= 0.0:
		return
	var t: float = KILN_SEQUENCE_SECONDS if reduced else clampf(elapsed, 0.0, KILN_SEQUENCE_SECONDS)
	var cover: float = _kiln_cover(t)
	var open: float = 1.0 - cover
	var breath: float = 0.0 if reduced else sin(t * 1.7) * 0.5 + 0.5
	var glow: float = open * (0.85 + 0.15 * breath)
	# 開場淡入，避免第一幀突兀
	var fade: float = 1.0 if reduced else _ease(t / 0.6)

	var s: float = minf(size.x / KILN_W, size.y / KILN_H)
	if s >= 1.0:
		s = floorf(s)
	var off := Vector2((size.x - KILN_W * s) * 0.5, (size.y - KILN_H * s) * 0.5)
	if s >= 1.0:
		off = off.floor()
	canvas.draw_rect(Rect2(Vector2.ZERO, size), Color("1b120e"))
	canvas.draw_set_transform(off, 0.0, Vector2(s, s))

	# --- 牆與地板
	var wall := Color("7a604c")
	var wall_d := Color("65503f")
	_kr(canvas, 0, 0, KILN_W, KILN_FLOOR, wall)
	for y in range(6, KILN_FLOOR, 8):
		_kr(canvas, 0, y, KILN_W, 1, wall_d)
	_kr(canvas, 0, 0, KILN_W, 5, ROOF)
	for x in range(0, KILN_W, 6):
		_kr(canvas, x, 3, 4, 2, ROOF_LIGHT)
	_kr(canvas, 0, 5, KILN_W, 1, OUTLINE)
	var floor_c := Color("56412f")
	_kr(canvas, 0, KILN_FLOOR, KILN_W, KILN_H - KILN_FLOOR, floor_c)
	_kr(canvas, 0, KILN_FLOOR, KILN_W, 1, OUTLINE)
	for y in range(KILN_FLOOR + 5, KILN_H, 5):
		_kr(canvas, 0, y, KILN_W, 1, Color("473426"))
	for x in range(10, KILN_W, 23):
		_kr(canvas, x, KILN_FLOOR + 1, 1, KILN_H - KILN_FLOOR, Color("473426"))

	# --- 左：木架與陶罐
	_kr(canvas, 6, 46, 38, 2, Color("8a5e38"))
	_kr(canvas, 8, 48, 2, 22, Color("6e4a2f"))
	_kr(canvas, 40, 48, 2, 22, Color("6e4a2f"))
	_kr(canvas, 6, 62, 38, 2, Color("8a5e38"))
	var jars := [[10, 0], [22, 1], [33, 2]]
	for j in jars:
		var pal: Array = PALETTE[j[1]]
		var jx: int = j[0]
		_kr(canvas, jx + 1, 36, 5, 2, OUTLINE)
		_kr(canvas, jx + 2, 38, 3, 2, pal[2])
		_kr(canvas, jx, 40, 7, 6, pal[0])
		_kr(canvas, jx, 40, 1, 6, pal[1])
		_kr(canvas, jx + 5, 40, 2, 6, pal[2])
		_kr(canvas, jx + 1, 43, 5, 1, pal[1])
	for k in 3:
		var pal2: Array = PALETTE[k]
		_kr(canvas, 10 + k * 10, 56, 8, 6, OUTLINE)
		_kr(canvas, 11 + k * 10, 57, 6, 4, pal2[0])
		_kr(canvas, 11 + k * 10, 57, 6, 1, pal2[1])

	# --- 右：工作桌與待燒陶片
	_kr(canvas, 116, 56, 40, 3, Color("8a5e38"))
	_kr(canvas, 116, 56, 40, 1, Color("a67848"))
	_kr(canvas, 118, 59, 3, 11, Color("6e4a2f"))
	_kr(canvas, 151, 59, 3, 11, Color("6e4a2f"))
	for k in 3:
		var pal3: Array = PALETTE[(k + 1) % 3]
		_kr(canvas, 122 + k * 10, 48, 8, 8, OUTLINE)
		_kr(canvas, 123 + k * 10, 49, 6, 6, pal3[0])
		_kr(canvas, 123 + k * 10, 49, 6, 1, pal3[1])
		_kr(canvas, 125 + k * 10, 51, 2, 2, pal3[2])

	# --- 窯體：煙囪、穹頂、磚縫
	var brick := Color("a4513a")
	var brick_hi := Color("c26a4c")
	var mortar := Color("5e3a2e")
	_kr(canvas, KILN_CX - 8, 4, 16, 14, Color("8a3f2e"))
	_kr(canvas, KILN_CX - 9, 4, 18, 2, OUTLINE)
	for y in range(8, 18, 4):
		_kr(canvas, KILN_CX - 8, y + 3, 16, 1, mortar)
	for y in range(16, KILN_FLOOR):
		var hw: float = _dome_half(y)
		if hw <= 0.0:
			continue
		var x0: float = KILN_CX - hw
		_kr(canvas, x0, y, hw * 2.0, 1, brick)
		_kr(canvas, x0, y, 2, 1, brick_hi)
		_kr(canvas, KILN_CX + hw - 2, y, 2, 1, Color("8a3f2e"))
		if y % 4 == 3:
			_kr(canvas, x0, y, hw * 2.0, 1, mortar)
		else:
			var shift: int = 4 if (y / 4) % 2 == 1 else 0
			for bx in range(int(x0) + shift, int(KILN_CX + hw), 8):
				_kr(canvas, bx, y, 1, 1, mortar)
	_kr(canvas, KILN_CX - 36, KILN_FLOOR - 3, 72, 3, Color("6f3a2c"))
	# 窯口框（磚拱）
	for y in range(30, KILN_FLOOR):
		var mh: float = _mouth_half(y + 2)
		if mh > 0.0:
			_kr(canvas, KILN_CX - mh - 2, y, 2, 1, Color("d8c9a8"))
			_kr(canvas, KILN_CX + mh, y, 2, 1, Color("b9a784"))
	for y in range(30, 34):
		var h2: float = _mouth_half(y + 2)
		if h2 > 0.0:
			_kr(canvas, KILN_CX - h2, y, h2 * 2.0, 1, Color("d8c9a8"))

	# --- 窯內：暗到暖的階梯漸層與餘燼
	for y in range(32, KILN_FLOOR):
		var mh2: float = _mouth_half(y)
		if mh2 <= 0.0:
			continue
		var v: float = float(y - 32) / float(KILN_FLOOR - 32)
		v = floorf(v * 6.0) / 6.0
		var col: Color = Color("1c100c").lerp(Color("c8561f"), v * glow)
		_kr(canvas, KILN_CX - mh2, y, mh2 * 2.0, 1, col)
		# 兩側內壁較暗，窯口看起來有深度
		var side: Color = Color("1c100c").lerp(Color("4a1c10"), glow * 0.6)
		_kr(canvas, KILN_CX - mh2, y, 3, 1, side)
		_kr(canvas, KILN_CX + mh2 - 3, y, 3, 1, side)
	var ember_cols := [Color("ff9e3d"), Color("ffb85a"), Color("d8582a"), Color("8f2f1c")]
	for i in 34:
		var ex: int = KILN_CX - 13 + int(_hash(i, 1.0) * 26.0)
		var ey: int = 60 + int(_hash(i, 2.0) * 9.0)
		var tw: float = 0.5 if reduced else 0.5 + 0.5 * sin(t * (0.8 + _hash(i, 3.0)) + float(i))
		var ec: Color = ember_cols[i % 4]
		ec.a = clampf(glow * (0.55 + 0.4 * tw), 0.0, 1.0)
		_kr(canvas, ex, ey, 2 if i % 3 == 0 else 1, 1, ec)
	# 窯內遠處一排陶坯剪影
	if glow > 0.0:
		for k in 3:
			var sil := Color("2a1510")
			sil.a = clampf(glow, 0.0, 1.0)
			_kr(canvas, KILN_CX - 10 + k * 8, 54, 5, 8, sil)
			_kr(canvas, KILN_CX - 9 + k * 8, 52, 3, 2, sil)

	# --- 窯門閘：自上緣落下，蓋住窯口
	var mouth_h: int = KILN_FLOOR - 32
	var cover_rows: int = int(round(cover * float(mouth_h)))
	for y in range(32, 32 + cover_rows):
		var mh3: float = _mouth_half(y)
		if mh3 <= 0.0:
			continue
		var slat: bool = (y - 32) % 4 == 3
		var sc: Color = Color("6b6460") if not slat else Color("45403d")
		_kr(canvas, KILN_CX - mh3, y, mh3 * 2.0, 1, sc)
		_kr(canvas, KILN_CX - mh3, y, 2, 1, Color("8a837c"))
	if cover_rows > 0 and cover_rows < mouth_h:
		var ey2: int = 32 + cover_rows
		var mh4: float = _mouth_half(ey2 - 1)
		_kr(canvas, KILN_CX - mh4, ey2 - 1, mh4 * 2.0, 1, Color("2d2926"))
		# 閘縫透出的暖光（柔，不閃）
		var seam := Color("ff9e3d")
		seam.a = 0.35 * clampf(cover * (1.0 - cover) * 4.0, 0.0, 1.0)
		_kr(canvas, KILN_CX - mh4, ey2, mh4 * 2.0, 1, seam)

	# --- 整體暗角：隨窯火慢慢變亮，但始終偏暗
	var dim := Color("120a07")
	dim.a = (0.42 - 0.18 * glow) * fade + (1.0 - fade) * 0.5
	_kr(canvas, 0, 0, KILN_W, KILN_H, dim)

	# --- 地面暖光（分層橢圓，低透明度）
	if glow > 0.0:
		for layer in 4:
			var lc := Color("ff9e3d")
			lc.a = 0.07 * glow
			var lw: float = 26.0 + float(layer) * 9.0
			var lh: int = 3 + layer * 3
			_kr(canvas, KILN_CX - lw, KILN_FLOOR + 1, lw * 2.0, lh, lc)
		var rim := Color("ffb85a")
		rim.a = 0.18 * glow
		for y in range(32, KILN_FLOOR):
			var mh5: float = _mouth_half(y + 2)
			if mh5 > 0.0:
				_kr(canvas, KILN_CX - mh5 - 2, y, 1, 1, rim)
				_kr(canvas, KILN_CX + mh5 + 1, y, 1, 1, rim)

	# --- 飄塵：極小、緩慢、淡入
	var dust_fade: float = 1.0 if reduced else _ease((t - 1.8) / 2.0)
	var dust_on: float = maxf(dust_fade, 0.0) * 0.6 + 0.4 * open * dust_fade
	if dust_fade > 0.0:
		for i in 30:
			var px: float = fposmod(_hash(i, 4.0) * KILN_W + t * (1.5 + _hash(i, 5.0) * 2.5), float(KILN_W))
			var py: float = fposmod(10.0 + _hash(i, 6.0) * 60.0 - t * (0.6 + _hash(i, 7.0) * 1.2) + sin(t * 0.7 + float(i)) * 1.5, 70.0)
			var near: float = clampf(1.0 - absf(px - KILN_CX) / 60.0, 0.0, 1.0)
			var a: float = (0.12 + 0.28 * near * glow) * dust_on
			if not reduced:
				a *= 0.7 + 0.3 * sin(t * 1.3 + float(i) * 2.0)
			var dc := Color("f6d9a0")
			dc.a = clampf(a, 0.0, 0.5)
			_kr(canvas, floorf(px), floorf(py), 1, 1, dc)

	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# ----------------------------------------------------------- four-site route --

## 四站導覽圖：木牌 → 拼陶桌 → 開窯處 → 回憶屋簷，沿路小石子表示走向。
static func route_texture() -> Texture2D:
	return _texture("route", func() -> Image:
		var img := _image(104, 44, Color("e8dcc0"))
		_rect(img, 0, 30, 104, 14, Color("c9a96e"))
		_rect(img, 0, 30, 104, 1, Color("8f6f42"))
		var xs := [12, 38, 64, 90]
		# 小石子路
		for x in range(14, 90, 4):
			_dot(img, x, 36, Color("8f6f42"))
			_dot(img, x + 1, 36, Color("8f6f42"))
		# 1 木牌
		_rect(img, xs[0] - 1, 14, 2, 16, Color("6e4a2f"))
		_rect(img, xs[0] - 8, 8, 17, 11, Color("a67848"))
		_rect(img, xs[0] - 8, 8, 17, 1, OUTLINE)
		_rect(img, xs[0] - 8, 18, 17, 1, OUTLINE)
		for i in 3:
			_rect(img, xs[0] - 5, 11 + i * 3, 11, 1, Color("f1e2b8"))
		# 2 拼陶桌
		_rect(img, xs[1] - 10, 22, 21, 3, Color("8a5e38"))
		_rect(img, xs[1] - 9, 25, 2, 5, Color("6e4a2f"))
		_rect(img, xs[1] + 7, 25, 2, 5, Color("6e4a2f"))
		_blit_tile(img, xs[1] - 9, 10, 0, 0)
		_blit_tile(img, xs[1] + 1, 10, 1, 2)
		# 3 開窯
		var kx: int = xs[2]
		for r in 10:
			# 圓頂：由上往下一列比一列寬
			var half: int = int(sqrt(float(100 - (10 - r) * (10 - r))))
			_rect(img, kx - half, 10 + r, half * 2 + 1, 1, Color("8f4b36"))
		_rect(img, kx - 10, 20, 21, 10, Color("8f4b36"))
		_rect(img, kx - 4, 23, 9, 7, Color("2d1c18"))
		_rect(img, kx - 2, 26, 5, 4, Color("ff9e3d"))
		_rect(img, kx - 1, 27, 3, 3, GOLD)
		_rect(img, kx - 3, 9, 3, 6, Color("c9c2b4"))
		_rect(img, kx + 1, 5, 3, 6, Color("ddd7cb"))
		# 4 回憶屋簷
		_rect(img, xs[3] - 11, 16, 23, 5, ROOF)
		for x in range(xs[3] - 11, xs[3] + 12, 4):
			_rect(img, x, 19, 3, 2, ROOF_LIGHT)
		_rect(img, xs[3] - 13, 14, 4, 3, ROOF)
		_rect(img, xs[3] + 10, 14, 4, 3, ROOF)
		_rect(img, xs[3] - 9, 21, 19, 9, PLASTER)
		_blit_tile(img, xs[3] - 5, 22, 2, 1)
		_rect(img, xs[3] + 2, 22, 7, 8, PLASTER_DARK)
		# 站號圓點
		for i in 4:
			_rect(img, xs[i] - 2, 38, 5, 5, GOLD)
			_rect(img, xs[i] - 2, 38, 5, 1, OUTLINE)
			_rect(img, xs[i] - 2, 42, 5, 1, OUTLINE)
			for k in i + 1:
				_dot(img, xs[i] - 1 + k, 40, OUTLINE)
		return img)

# ----------------------------------------------------------- memory restoration --

## 回憶頁：屋簷下一面陶片牆。stage 0 = 褪色缺片，1 = 左半修復，2 = 全部修復。
static func memory_texture(stage: int) -> Texture2D:
	stage = clampi(stage, 0, 2)
	return _texture("memory:%d" % stage, func() -> Image:
		var img := _image(88, 46, Color("efe6cf"))
		# 屋脊與屋簷
		_rect(img, 4, 2, 80, 4, ROOF)
		_rect(img, 0, 0, 6, 3, ROOF)
		_rect(img, 82, 0, 6, 3, ROOF)
		_rect(img, 2, 6, 84, 6, ROOF)
		for x in range(2, 86, 4):
			_rect(img, x, 9, 3, 3, ROOF_LIGHT)
		_rect(img, 2, 12, 84, 1, OUTLINE)
		# 牆面
		_rect(img, 6, 13, 76, 31, PLASTER)
		_rect(img, 6, 43, 76, 3, PLASTER_DARK)
		# 陶片：2 排 × 6 片
		for row in 2:
			for col in 6:
				var ox: int = 8 + col * 12
				var oy: int = 14 + row * 14
				var g: int = (col + row) % 3
				var p: int = (col * 2 + row) % 3
				var restored: bool = stage >= 2 or (stage == 1 and col < 3)
				if restored:
					_blit_tile(img, ox, oy, g, p)
				elif (col + row) % 3 == 1:
					# 掉了的位置：只剩灰泥凹槽
					_rect(img, ox, oy, TILE, TILE, PLASTER_DARK)
					_rect(img, ox + 1, oy + 1, TILE - 2, TILE - 2, GROUT)
				else:
					_blit_tile(img, ox, oy, g, p, true)
		# 裂縫（還沒修好的部分）
		if stage < 2:
			var cx: int = 44 if stage == 0 else 62
			for k in 24:
				_dot(img, cx + ((k * 3) % 5) - 2 + (k / 6), 14 + k, OUTLINE)
		return img)
