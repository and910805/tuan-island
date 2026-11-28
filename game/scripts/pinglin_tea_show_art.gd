extends RefCounted
## 坪林「冬日茶席」的原創像素圖（全部程式繪製，沒有外部素材）。
## 茶杯依 [溫度 0..2, 浸泡 0..2, 茶源 0..1] 變色；另有四站導覽圖、17:00 三張茶桌（可動畫）與回憶頁山坡插圖。
## 全部是純函式：同樣輸入同樣的圖，並按輸入快取。

const TEMP_NAMES := ["溫水 80°", "熱水 90°", "滾水 98°"]
const STEEP_NAMES := ["短泡 30秒", "中泡 1分", "長泡 2分"]
const SOURCE_NAMES := ["茶屋茶葉", "霧竹茶"]
const MAX_CUPS := 9
const FRAMES := 4

const LIQUID := [Color("e8dc8c"), Color("cfa63f"), Color("8f5a22")]
const MIST_TINT := Color("a9d6c4")
const OUTLINE := Color("3a2c24")
const CHINA := Color("f1ebdc")
const CHINA_DARK := Color("c9bfa8")
const WOOD := Color("8a5e38")
const WOOD_DARK := Color("6e4a2f")
const LEAF := Color("4f8a4b")
const LEAF_LIGHT := Color("8cc46a")
const LEAF_DARK := Color("2f5a33")
const GOLD := Color("ffd45e")
const STEAM := Color(1, 1, 1, 0.85)

static var _cache: Dictionary = {}

# ------------------------------------------------------------------ helpers --

static func clean(t: int, s: int, src: int) -> bool:
	return t >= 0 and t < 3 and s >= 0 and s < 3 and src >= 0 and src < 2

static func clean_gallery(gallery: Array) -> Array:
	var out: Array = []
	for item in gallery:
		if item is Array and (item as Array).size() == 3:
			var a: Array = item
			if clean(int(a[0]), int(a[1]), int(a[2])):
				out.append([int(a[0]), int(a[1]), int(a[2])])
	if out.size() > MAX_CUPS:
		out = out.slice(out.size() - MAX_CUPS)
	return out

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
		if _cache.size() >= 96:
			_cache.erase(_cache.keys()[0])
		_cache[key] = ImageTexture.create_from_image(build.call() as Image)
	return _cache[key] as Texture2D

static func liquid_color(s: int, src: int) -> Color:
	var c: Color = LIQUID[clampi(s, 0, 2)]
	return c.lerp(MIST_TINT, 0.35) if src == 1 else c

## 一只小茶杯（寬 w，高 h），左上角 (x,y)。steam 為熱氣柱數，frame 讓熱氣上下飄。
static func _cup(img: Image, x: int, y: int, w: int, h: int, liquid: Color, steam: int, frame: int, gold: bool = false) -> void:
	_rect(img, x, y, w, h, OUTLINE)
	_rect(img, x + 1, y + 1, w - 2, 1, CHINA)
	_rect(img, x + 1, y + 2, w - 2, h - 3, liquid)
	_rect(img, x + 1, y + h - 1, w - 2, 1, CHINA_DARK)
	_rect(img, x + w, y + 2, 2, maxi(2, h - 5), OUTLINE)
	_dot(img, x + w, y + 3, CHINA_DARK)
	if gold:
		_rect(img, x - 1, y - 1, w + 2, 1, GOLD)
		_dot(img, x - 1, y, GOLD)
		_dot(img, x + w, y, GOLD)
	for i in steam:
		var sx: int = x + 1 + (i * (w - 2)) / maxi(steam, 1) + (w - 2) / (steam * 2)
		for k in 4:
			var sway: int = 1 if ((k + frame + i) % 4) < 2 else 0
			_dot(img, sx + sway, y - 2 - k - ((frame + i) % 2), STEAM)

# ------------------------------------------------------------------ icons ---

## 溫度計：液柱高度隨 t。
static func temp_icon(t: int) -> Texture2D:
	t = clampi(t, 0, 2)
	return _texture("temp:%d" % t, func() -> Image:
		var img := _image(12, 12)
		_rect(img, 4, 0, 4, 9, OUTLINE)
		_rect(img, 5, 1, 2, 7, CHINA)
		_rect(img, 5, 7 - t * 3, 2, 1 + t * 3, Color("d1472f"))
		_rect(img, 3, 8, 6, 4, OUTLINE)
		_rect(img, 4, 9, 4, 2, Color("d1472f"))
		return img)

## 沙漏：沙量隨 s。
static func steep_icon(s: int) -> Texture2D:
	s = clampi(s, 0, 2)
	return _texture("steep:%d" % s, func() -> Image:
		var img := _image(12, 12)
		_rect(img, 1, 0, 10, 1, OUTLINE)
		_rect(img, 1, 11, 10, 1, OUTLINE)
		for y in 5:
			_rect(img, 2 + y, 1 + y, 8 - y * 2, 1, CHINA)
			_rect(img, 2 + y, 10 - y, 8 - y * 2, 1, CHINA)
			_dot(img, 1 + y, 1 + y, OUTLINE)
			_dot(img, 10 - y, 1 + y, OUTLINE)
			_dot(img, 1 + y, 10 - y, OUTLINE)
			_dot(img, 10 - y, 10 - y, OUTLINE)
		var sand := Color("d9a93f")
		_rect(img, 5, 5, 2, 2, sand)
		_rect(img, 4, 8 - s, 4, 1 + s, sand)
		_rect(img, 5, 2, 2, 2 - mini(s, 1) , sand)
		return img)

static func source_icon(src: int) -> Texture2D:
	src = clampi(src, 0, 1)
	return _texture("source:%d" % src, func() -> Image:
		var img := _image(12, 12)
		if src == 0:
			for i in 8:
				_rect(img, 2 + i, 9 - i, 3, 1, LEAF)
			_rect(img, 3, 4, 6, 4, LEAF)
			_rect(img, 4, 5, 3, 2, LEAF_LIGHT)
			_dot(img, 2, 10, OUTLINE)
		else:
			_rect(img, 1, 6, 10, 4, MIST_TINT)
			_rect(img, 3, 4, 6, 3, MIST_TINT)
			_rect(img, 1, 10, 10, 1, OUTLINE)
			_rect(img, 4, 1, 4, 3, LEAF)
			_dot(img, 5, 2, LEAF_LIGHT)
		return img)

# ------------------------------------------------------------------- cups ---

## 預覽大杯（24×22）。
static func cup_texture(t: int, s: int, src: int, frame: int = 0) -> Texture2D:
	if not clean(t, s, src):
		return null
	return _texture("cup:%d:%d:%d:%d" % [t, s, src, frame % FRAMES], func() -> Image:
		var img := _image(24, 22)
		_rect(img, 3, 19, 16, 2, OUTLINE)
		_rect(img, 4, 19, 14, 1, CHINA_DARK)
		_cup(img, 5, 8, 12, 11, liquid_color(s, src), t + 1, frame)
		if src == 1:
			for p in [[2, 3], [19, 5], [8, 1], [14, 2]]:
				_dot(img, int(p[0]), int(p[1]), MIST_TINT)
				_dot(img, int(p[0]) + 1, int(p[1]), MIST_TINT)
		return img)

# ----------------------------------------------------------- three tea tables --

static func share_size() -> Vector2i:
	return Vector2i(108, 50)

## 17:00 三張茶桌：gallery 為 [[溫度,浸泡,茶源],…]，own 為自己的杯（找到第一杯相同的畫金框）。
## frame 讓熱氣與觀眾輕輕晃動；shown<0 表示全部顯示。
static func share_texture(gallery: Array, own: Array, frame: int = 0, shown: int = -1) -> Texture2D:
	var cups: Array = clean_gallery(gallery)
	var count: int = cups.size() if shown < 0 else clampi(shown, 0, cups.size())
	var mine := -1
	if own.size() == 3 and clean(int(own[0]), int(own[1]), int(own[2])):
		for i in cups.size():
			var c: Array = cups[i]
			if c[0] == own[0] and c[1] == own[1] and c[2] == own[2]:
				mine = i
				break
	var f: int = frame % FRAMES
	var key := "share:%s:%d:%d:%d" % [JSON.stringify(cups), count, mine, f]
	return _texture(key, func() -> Image:
		var size := share_size()
		var img := _image(size.x, size.y, Color("f0c98a"))
		_rect(img, 0, 0, size.x, 8, Color("c9735a"))
		_rect(img, 0, 8, size.x, 6, Color("e49e6e"))
		_rect(img, 0, 36, size.x, 14, Color("9b8a68"))
		_rect(img, 0, 36, size.x, 1, OUTLINE)
		for y in range(39, 50, 4):
			_rect(img, 0, y, size.x, 1, Color("a59474"))
		for x in [14, 48, 82]:
			_rect(img, x, 15, 12, 8, WOOD_DARK)
			_rect(img, x+1, 16, 10, 6, Color("8ba989"))
			_rect(img, x+6, 16, 1, 6, WOOD_DARK)
		# 燈籠
		for lx in [10, 40, 70, 98]:
			_rect(img, lx, 0, 1, 3, OUTLINE)
			_rect(img, lx - 2, 3, 5, 5, Color("d9503a"))
			_rect(img, lx - 1, 4, 3, 3, GOLD if (f + lx) % 2 == 0 else Color("f0a04b"))
		# 三張桌
		var featured:Array[Color]=[Color("c9ac60"),Color("a95c37"),Color("a5a75c")]
		for ti in 3:
			var cx: int = 20 + ti * 34
			_rect(img, cx - 14, 27, 29, 3, WOOD)
			_rect(img, cx - 14, 27, 29, 1, WOOD_DARK)
			_rect(img, cx - 14, 28, 29, 1, Color("b37848"))
			_rect(img, cx - 12, 30, 2, 6, WOOD_DARK)
			_rect(img, cx + 11, 30, 2, 6, WOOD_DARK)
			_cup(img,cx-3,21,7,6,featured[ti],1,f+ti)
			for k in 3:
				var idx: int = ti * 3 + k
				var ox: int = cx - 11 + k * 9
				if idx < count:
					var c: Array = cups[idx]
					_cup(img, ox, 24, 6, 5, liquid_color(int(c[1]), int(c[2])), int(c[0]) + 1, f + idx, idx == mine)
		# 觀眾（歡迎旁觀）
		var coats := [Color("5a7f9b"), Color("b9553b"), Color("6f8f4a"), Color("8a6aa8"), Color("c79a3a"), Color("4f8a8a")]
		for i in 6:
			var px: int = 8 + i * 17 + (i % 2) * 3
			var bob: int = 1 if (f + i) % 4 == 1 else 0
			_rect(img, px-1, 47-bob, 8, 2, Color("73684f"))
			_rect(img, px, 41-bob, 6, 6, OUTLINE)
			_rect(img, px+1, 42-bob, 4, 4, coats[i])
			_rect(img, px+1, 37-bob, 5, 5, OUTLINE)
			_rect(img, px+2, 38-bob, 3, 3, Color("e8c39a"))
			_dot(img, px+4, 39-bob, OUTLINE)
			_rect(img, px, 36-bob, 7, 1, coats[i].darkened(.25))
			_rect(img, px+2, 34-bob, 4, 2, coats[i])
			_dot(img, px+5, 42-bob, GOLD)
		return img)

# ----------------------------------------------------------- four-site route --

static func route_texture() -> Texture2D:
	return _texture("route", func() -> Image:
		var img := _image(104, 44, Color("e6efe0"))
		# 遠山
		for x in 104:
			var h: int = 6 + int(4.0 * sin(float(x) / 9.0)) + int(2.0 * sin(float(x) / 4.0))
			_rect(img, x, 14 - h, 1, h, Color("b8d1b0"))
		_rect(img, 0, 30, 104, 14, Color("c9a96e"))
		_rect(img, 0, 30, 104, 1, Color("8f6f42"))
		var xs := [12, 38, 64, 90]
		for x in range(14, 90, 4):
			_rect(img, x, 36, 2, 1, Color("8f6f42"))
		# 1 木牌
		_rect(img, xs[0] - 1, 14, 2, 16, WOOD_DARK)
		_rect(img, xs[0] - 8, 8, 17, 11, Color("a67848"))
		_rect(img, xs[0] - 8, 8, 17, 1, OUTLINE)
		_rect(img, xs[0] - 8, 18, 17, 1, OUTLINE)
		for i in 3:
			_rect(img, xs[0] - 5, 11 + i * 3, 11, 1, Color("f1e2b8"))
		# 2 煮水桌：小爐、壺、杯
		_rect(img, xs[1] - 10, 22, 21, 3, WOOD)
		_rect(img, xs[1] - 9, 25, 2, 5, WOOD_DARK)
		_rect(img, xs[1] + 7, 25, 2, 5, WOOD_DARK)
		_rect(img, xs[1] - 8, 14, 9, 8, Color("5b5b66"))
		_rect(img, xs[1] - 6, 12, 5, 2, Color("3f3f48"))
		_rect(img, xs[1] + 1, 17, 3, 2, Color("5b5b66"))
		_cup(img, xs[1] + 4, 16, 5, 6, LIQUID[1], 1, 0)
		# 3 三張茶桌
		for i in 3:
			var tx: int = xs[2] - 12 + i * 12
			_rect(img, tx - 4, 24, 9, 2, WOOD)
			_rect(img, tx - 3, 26, 1, 4, WOOD_DARK)
			_rect(img, tx + 3, 26, 1, 4, WOOD_DARK)
			_cup(img, tx - 2, 19, 4, 5, LIQUID[i], 1, i)
		# 4 茶園回憶
		_rect(img, xs[3] - 11, 20, 23, 10, LEAF_DARK)
		for row in 3:
			for col in 5:
				_rect(img, xs[3] - 10 + col * 5 + (row % 2) * 2, 20 + row * 3, 4, 2, LEAF if (row + col) % 2 == 0 else LEAF_LIGHT)
		_rect(img, xs[3] - 1, 12, 2, 8, WOOD_DARK)
		_rect(img, xs[3] - 4, 9, 9, 4, Color("e8d9b0"))
		for i in 4:
			_rect(img, xs[i] - 2, 38, 5, 5, GOLD)
			_rect(img, xs[i] - 2, 38, 5, 1, OUTLINE)
			_rect(img, xs[i] - 2, 42, 5, 1, OUTLINE)
			for k in i + 1:
				_dot(img, xs[i] - 1 + k, 40, OUTLINE)
		return img)

# ----------------------------------------------------------- memory hillside --

## stage 0 = 枯黃冷清、1 = 茶園轉綠、2 = 滿園綠意與一杯熱茶。
static func memory_texture(stage: int) -> Texture2D:
	stage = clampi(stage, 0, 2)
	return _texture("memory:%d" % stage, func() -> Image:
		var img := _image(88, 46, Color("dfe9e2") if stage > 0 else Color("d9d9d4"))
		for x in 88:
			var h: int = 10 + int(5.0 * sin(float(x) / 11.0 + 1.0))
			_rect(img, x, 18 - h, 1, h, Color("b3c8b4") if stage > 0 else Color("b8b8b2"))
		_rect(img, 0, 18, 88, 28, Color("7a5b3c"))
		for row in 5:
			var y: int = 19 + row * 5
			_rect(img, 0, y + 3, 88, 1, Color("5b4228"))
			for col in 14:
				var x: int = col * 6 + (row % 2) * 3
				var green: bool = stage >= 2 or (stage == 1 and col < 7)
				var c: Color = LEAF if green else Color("a69a62")
				if green and (col + row) % 3 == 0:
					c = LEAF_LIGHT
				_rect(img, x, y, 5, 3, c)
				_dot(img, x + 1, y, c.lightened(0.2))
		if stage >= 2:
			_rect(img, 34, 34, 20, 10, WOOD)
			_rect(img, 34, 34, 20, 1, WOOD_DARK)
			_cup(img, 40, 27, 8, 7, LIQUID[1], 2, 0, true)
		else:
			# 霧很淡：沒有熱茶，只有一張空桌
			_rect(img, 34, 38, 20, 3, WOOD)
			_rect(img, 36, 41, 2, 4, WOOD_DARK)
			_rect(img, 50, 41, 2, 4, WOOD_DARK)
		return img)
