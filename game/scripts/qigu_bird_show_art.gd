extends RefCounted
## 七股候鳥日的純程式繪製（沒有圖檔）：緩慢飛過的候鳥剪影、泥灘上的涉禽、水面細紋。
## 動作很慢、沒有閃爍；t 傳入 0 或 reduced=true 時畫面完全靜止（鳥群停在固定位置）。
## 位置貼齊像素格，但以連續時間推進，所以移動是平順的。

const PX := 2.0

const SKY_DAY := [Color("8fc4e6"), Color("e8dcae")]
const SKY_DUSK := [Color("4a4f86"), Color("f2a66a")]
const SIL_DAY := Color("2f3b34")
const SIL_DUSK := Color("1d2030")
const WATER_DAY := Color("6fa6a8")
const WATER_DUSK := Color("6d5a86")
const MUD_DAY := Color("9b8a68")
const MUD_DUSK := Color("4e4258")
const SPARK := Color("ffc95e")
const WOOD := Color("6f4e32")
const WOOD_DARK := Color("46301e")

## 翅膀三格：上、平、下（9 欄 × 3 列）。
const FLY := [
	["x.......x", ".xx...xx.", "...xxx..."],
	["xxx...xxx", "..xxxxx..", "....x...."],
	["...xxx...", ".xx...xx.", "x.......x"],
]
const WING_CYCLE := [0, 1, 2, 1]

## ===== 七股觀景台日落儀式（draw_ceremony）=====
const CEREMONY_SECONDS := 8.4

## 較細緻的候鳥（11 欄 × 5 列）：翅上、平、下。
const BIRD := [
	["x.........x", ".xx.....xx.", "..xxx.xxx..", "....xxx....", ".....x....."],
	["...........", "xxxx.x.xxxx", "..xxxxxxx..", "....xxx....", ".....x....."],
	[".....x.....", "....xxx....", "..xxxxxxx..", ".xx..x..xx.", "x....x....x"],
]
const BIRD_DARK := Color("2a2038")
const BIRD_PALE := Color("ffe9d6")

## 鳥群：x0→x1 為畫面寬比例、y0→y1 為地平線高度比例；delay/dur 為秒；dir 飛行方向；
## cell 為像素格（0 表示用預設）；pale 為白鷺。最後一群剛好在 8.4 秒靜止。
const CEREMONY_FLOCKS := [
	{"n": 7, "dir": 1.0, "x0": 0.06, "x1": 0.88, "y0": 0.30, "y1": 0.22, "delay": 0.0, "dur": 7.4, "cell": 0, "pale": false},
	{"n": 5, "dir": 1.0, "x0": -0.16, "x1": 0.56, "y0": 0.54, "y1": 0.40, "delay": 0.9, "dur": 6.8, "cell": 0, "pale": false},
	{"n": 4, "dir": -1.0, "x0": 1.14, "x1": 0.30, "y0": 0.16, "y1": 0.12, "delay": 1.5, "dur": 6.6, "cell": 1, "pale": false},
	{"n": 6, "dir": 1.0, "x0": -0.22, "x1": 0.76, "y0": 0.72, "y1": 0.50, "delay": 2.4, "dur": 6.0, "cell": 0, "pale": false},
	{"n": 3, "dir": -1.0, "x0": 1.16, "x1": 0.17, "y0": 0.42, "y1": 0.33, "delay": 3.4, "dur": 5.0, "cell": 0, "pale": true},
]

## 站立的涉禽（7 欄 × 9 列）；低頭時頭兩列往下一格。
const WADER := [
	"..xx...",
	"..xxxxx",
	"..xx...",
	"..xx...",
	".xxxx..",
	"xxxxxx.",
	".xxxx..",
	"..x.x..",
	"..x.x..",
]

## 鳥群：n 隻、高度比例、速度（像素/秒）、起始偏移、格子大小。
const FLOCKS_DUSK := [
	{"n": 7, "y": 0.22, "speed": 11.0, "off": 20.0, "c": 2.0, "still": 0.30},
	{"n": 5, "y": 0.40, "speed": 7.0, "off": 190.0, "c": 2.0, "still": 0.68},
	{"n": 4, "y": 0.10, "speed": 5.0, "off": 90.0, "c": 1.0, "still": 0.52},
]
const FLOCKS_DAY := [
	{"n": 3, "y": 0.24, "speed": 6.0, "off": 60.0, "c": 2.0, "still": 0.40},
	{"n": 2, "y": 0.12, "speed": 4.0, "off": 200.0, "c": 1.0, "still": 0.74},
]

## "dusk"（17:00 後可看候鳥歸巢）或 "day"。
static func mode_for(watching: bool) -> String:
	return "dusk" if watching else "day"

static func _hash(i: int) -> int:
	return posmod(i * 2654435761 + 12345, 1000003)

static func _sil(canvas: CanvasItem, rows: Array, at: Vector2, c: float, color: Color) -> void:
	for ry in rows.size():
		var row: String = rows[ry]
		var run_start := -1
		for cx in row.length() + 1:
			var on := cx < row.length() and row[cx] == "x"
			if on and run_start < 0:
				run_start = cx
			elif not on and run_start >= 0:
				canvas.draw_rect(Rect2(at.x + run_start * c, at.y + ry * c, (cx - run_start) * c, c), color)
				run_start = -1

## indoor：觀察棚視窗（木框蓋在畫面外緣）；closed：沒有鳥群，畫面靜止。
static func draw(canvas: CanvasItem, size: Vector2, mode: String, marks: Array, t: float, reduced: bool,
		selected: int, indoor: bool = false, closed: bool = false) -> void:
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var dusk := mode == "dusk"
	var tt := 0.0 if reduced else t
	var sky: Array = SKY_DUSK if dusk else SKY_DAY
	var sil: Color = SIL_DUSK if dusk else SIL_DAY
	var horizon := floorf(size.y * 0.58 / 4.0) * 4.0
	var bands := int(horizon / 4.0)
	for b in bands:
		var k := float(b) / float(maxi(bands - 1, 1))
		canvas.draw_rect(Rect2(0, b * 4.0, size.x, 5.0), (sky[0] as Color).lerp(sky[1], k * k))
	# 太陽：白天小而高，傍晚大而低，只有極慢的下沉
	if dusk:
		var sink := floorf(tt * 0.4 / PX) * PX
		canvas.draw_rect(Rect2(size.x * 0.74, horizon - 18.0 + minf(sink, 6.0), 16, 16), Color("ffd9a0"))
	else:
		canvas.draw_rect(Rect2(size.x * 0.74, 10, 10, 10), Color("fff1b8"))
	# 紅樹林剪影
	var step := 8.0
	for i in int(size.x / step) + 1:
		var h := 4.0 + float(_hash(i) % 3) * 4.0
		canvas.draw_rect(Rect2(float(i) * step, horizon - h, step, h), sil.lerp(sky[1], 0.35))
	# 水與泥灘
	var water: Color = WATER_DUSK if dusk else WATER_DAY
	var mud: Color = MUD_DUSK if dusk else MUD_DAY
	canvas.draw_rect(Rect2(0, horizon, size.x, size.y - horizon), water)
	var mud_top := horizon + (size.y - horizon) * 0.5
	canvas.draw_rect(Rect2(0, mud_top, size.x, size.y - mud_top), mud)
	for r in 4:
		var y := horizon + 5.0 + float(r) * 7.0
		if y >= mud_top - 2.0:
			break
		var drift := floorf(sin(tt * 0.35 + float(r) * 1.7) * 10.0 / PX) * PX
		var x := -60.0 + float(r) * 17.0
		while x < size.x:
			canvas.draw_rect(Rect2(x + drift, y, 24, PX), Color(1, 1, 1, 0.16))
			x += 64.0
	# 三處觀察點：記下的畫出一隻涉禽，沒記下的只有淺淺的水圈
	var perch_y := mud_top - 6.0
	for i in 3:
		var cx := floorf(lerpf(size.x * 0.22, size.x * 0.78, float(i) / 2.0) / PX) * PX
		var lit: bool = i < marks.size() and bool(marks[i])
		if lit or i == selected:
			var dip := not reduced and i==0 and fmod(tt*0.75,1.0)>0.4
			var rows: Array = []
			for ry in WADER.size():
				rows.append(WADER[ry])
			var at := Vector2(cx - 7.0, perch_y - 18.0)
			if dip:
				_sil(canvas, rows.slice(2), at + Vector2(0, 2 * PX), PX, sil)
				_sil(canvas, rows.slice(0, 2), at + Vector2(0, 3 * PX), PX, sil)
			else:
				_sil(canvas, rows, at, PX, sil)
			if lit:canvas.draw_rect(Rect2(cx - 1.0, perch_y - 28.0, PX, PX), SPARK)
		else:
			for k in 3:
				canvas.draw_rect(Rect2(cx - 8.0 + float(k) * 6.0, perch_y + 2.0, PX, PX), Color(1, 1, 1, 0.3))
		if i == selected:
			canvas.draw_rect(Rect2(cx - 14.0, perch_y - 30.0, 28.0, 38.0), Color(SPARK, 0.9), false, 2.0)
	# 候鳥群
	if not closed:
		var flocks: Array = FLOCKS_DUSK if dusk else FLOCKS_DAY
		for f in flocks:
			_flock(canvas, size, f, tt, reduced, sil)
	if indoor:
		_window(canvas, size)

static func flyover(canvas:CanvasItem,origin:Vector2,time:float,still:bool)->void:
	for flock:Dictionary in FLOCKS_DUSK:
		_flock(canvas,Vector2(430,130),flock,time,still,SIL_DUSK,origin)

static func _flock(canvas: CanvasItem, size: Vector2, f: Dictionary, tt: float, reduced: bool, color: Color, offset:=Vector2.ZERO) -> void:
	var c: float = f.c
	var span := size.x + 120.0
	var lead_x: float
	if reduced:
		lead_x = size.x * float(f.still)
	else:
		lead_x = fposmod(float(f.off) + tt * float(f.speed), span) - 60.0
	var base_y: float = size.y * float(f.y)
	var n: int = f.n
	for i in n:
		var k := float(i + 1) / 2 if i > 0 else 0.0
		var side := (i % 2) * 2 - 1
		var px := lead_x - floorf(k) * 9.0 * c
		var py := base_y + (float(side) * floorf(k) * 5.0 * c if i > 0 else 0.0)
		if not reduced:
			py += sin(tt * 0.9 + float(i) * 0.6) * 2.0
		var frame := 1
		if not reduced:
			frame = WING_CYCLE[int(fposmod(tt * 1.6 + float(i) * 0.37, 1.0) * 4.0) % 4]
		var at := Vector2(floorf(px / PX) * PX, floorf(py / PX) * PX)
		_sil(canvas, FLY[frame], at+offset, c, color)

static func _window(canvas: CanvasItem, size: Vector2) -> void:
	canvas.draw_rect(Rect2(0, 0, size.x, 8), WOOD)
	canvas.draw_rect(Rect2(0, 0, 12, size.y), WOOD)
	canvas.draw_rect(Rect2(size.x - 12, 0, 12, size.y), WOOD)
	canvas.draw_rect(Rect2(0, size.y - 18, size.x, 18), WOOD)
	canvas.draw_rect(Rect2(size.x * 0.5 - 2, 0, 4, size.y - 18), WOOD)
	canvas.draw_rect(Rect2(12, 8, size.x - 24, size.y - 26), WOOD_DARK, false, 2.0)
	canvas.draw_rect(Rect2(0, size.y - 20, size.x, 2), WOOD_DARK)

## ---------- 七股 E 觀景台日落儀式 ----------
## elapsed 0→8.4 秒；reduced=true 直接畫完成後的靜態構圖（鳥群已在位，第一格即可見）。
## 不畫任何文字或面板；文字請由外層面板負責。
static func draw_ceremony(canvas: CanvasItem, size: Vector2, elapsed: float, reduced: bool) -> void:
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var t: float = CEREMONY_SECONDS if reduced else clampf(elapsed, 0.0, CEREMONY_SECONDS)
	var k: float = t / CEREMONY_SECONDS
	var horizon: float = floorf(size.y * 0.56 / 4.0) * 4.0
	var bank_top: float = floorf(size.y * 0.86 / 2.0) * 2.0
	var sr: float = clampf(size.y * 0.15, 14.0, 28.0)
	var sun_x: float = floorf(size.x * 0.68 / 2.0) * 2.0
	var settle: float = smoothstep(0.0, 1.0, k)
	var sun_y: float = floorf((horizon - sr * 0.55 - (1.0 - settle) * sr * 1.5) / 2.0) * 2.0
	var glow: float = 0.6 + 0.4 * smoothstep(0.7, 1.0, k)

	_c_sky(canvas, size, horizon, k)
	_c_clouds(canvas, size, horizon, t)
	# 太陽暈（階梯式同心圓）與太陽本體
	for g in 3:
		var gr: float = sr * (3.0 - float(g) * 0.7)
		_c_disc(canvas, sun_x, sun_y, gr, 4.0, Color(1.0, 0.72, 0.5, (0.05 + 0.03 * float(g)) * glow), horizon)
	_c_sun(canvas, sun_x, sun_y, sr, horizon)
	# 遠方沙洲、中景與近景紅樹林
	for x in range(0, int(size.x) + 4, 4):
		var fx: float = float(x)
		canvas.draw_rect(Rect2(fx, horizon - _far_h(fx), 4.0, _far_h(fx)), Color("b9759d"))
	for x in range(0, int(size.x) + 4, 4):
		var fx: float = float(x)
		canvas.draw_rect(Rect2(fx, horizon - _mid_h(fx), 4.0, _mid_h(fx)), Color("6e5088"))
	for x in range(0, int(size.x) + 4, 4):
		var fx: float = float(x)
		var nh: float = _near_h(fx, size)
		canvas.draw_rect(Rect2(fx, horizon - nh, 4.0, nh), Color("2d2742"))
		if nh > 8.0 and _hash(x / 4 + 7) % 4 == 0:
			canvas.draw_rect(Rect2(fx, horizon - nh, 2.0, 2.0), Color("5a4466"))
	# 水面：漸層帶
	var wh: float = bank_top - horizon
	var wb: int = int(ceilf(wh / 4.0))
	var wstops: Array = [Color("f2a283"), Color("c0789b"), Color("7e6a9a"), Color("4e4b7a")]
	for b in wb:
		var wk: float = float(b) / float(maxi(wb - 1, 1))
		canvas.draw_rect(Rect2(0.0, horizon + float(b) * 4.0, size.x, 5.0), _grad(wstops, wk))
	# 紅樹林倒影與氣根
	for x in range(0, int(size.x) + 4, 4):
		var fx: float = float(x)
		var rh: float = floorf((_near_h(fx, size) * 0.7 + 2.0) / 2.0) * 2.0
		canvas.draw_rect(Rect2(fx, horizon, 4.0, rh), Color(0.18, 0.15, 0.26, 0.28))
		if _hash(x / 4 + 31) % 5 == 0 and _near_h(fx, size) > 6.0:
			canvas.draw_rect(Rect2(fx, horizon, 2.0, 6.0), Color("2d2742"))
	# 太陽倒影：愈往下愈窄、緩慢左右擺動
	var j: int = 0
	while true:
		var ry: float = horizon + 2.0 + float(j) * 4.0
		var rw: float = sr * (1.7 - float(j) * 0.11)
		if rw < 4.0 or ry > bank_top - 4.0:
			break
		var wob: float = floorf(sin(t * 0.7 + float(j) * 0.9) * 2.0 / 2.0) * 2.0 * (0.0 if reduced else 1.0)
		var rx: float = floorf((sun_x - rw * 0.5 + wob) / 2.0) * 2.0
		canvas.draw_rect(Rect2(rx, ry, floorf(rw / 2.0) * 2.0, 2.0), Color(1.0, 0.82, 0.55, maxf(0.55 - float(j) * 0.04, 0.12)))
		j += 1
	# 水面細紋（慢速漂移）
	for r in 8:
		var ry2: float = horizon + 8.0 + float(r) * 7.0
		if ry2 >= bank_top - 4.0:
			break
		var drift: float = 0.0 if reduced else floorf(sin(t * 0.35 + float(r) * 1.7) * 8.0 / 2.0) * 2.0
		var x2: float = -40.0 + float(r) * 23.0
		while x2 < size.x:
			canvas.draw_rect(Rect2(x2 + drift, ry2, 20.0 + float(r) * 2.0, 2.0), Color(1.0, 0.9, 0.85, 0.14))
			x2 += 72.0
	# 淡淡星點，隨時間緩慢浮現（不閃爍）
	var star_a: float = 0.5 * smoothstep(0.35, 1.0, k)
	for s in 12:
		var sx: float = float(_hash(s * 3 + 1) % int(maxf(size.x, 1.0)))
		var sy: float = float(_hash(s * 5 + 2) % int(maxf(horizon * 0.35, 1.0)))
		canvas.draw_rect(Rect2(floorf(sx / 2.0) * 2.0, floorf(sy / 2.0) * 2.0, 2.0, 2.0), Color(1.0, 0.95, 0.9, star_a))
	# 鳥群倒影，再畫鳥群本體
	_c_birds(canvas, size, horizon, bank_top, t, true)
	_c_birds(canvas, size, horizon, bank_top, t, false)
	# 前景：泥灘、涉禽、蘆葦
	var bank_n: int = int(size.x / 6.0) + 2
	canvas.draw_rect(Rect2(0.0, bank_top + 4.0, size.x, size.y - bank_top), Color("2a2336"))
	for i in bank_n:
		var bt: float = bank_top + float(_hash(i + 90) % 3) * 2.0
		canvas.draw_rect(Rect2(float(i) * 6.0, bt, 6.0, size.y - bt), Color("2a2336"))
		canvas.draw_rect(Rect2(float(i) * 6.0, bt, 6.0, 2.0), Color("4f4058"))
	for wx in [0.30, 0.37]:
		var wxp: float = floorf(size.x * float(wx) / 2.0) * 2.0
		_sil(canvas, WADER, Vector2(wxp, bank_top - 14.0), PX, Color("221c30"))
	_c_reeds(canvas, size, bank_top, t, reduced, false)
	_c_reeds(canvas, size, bank_top, t, reduced, true)

static func _grad(stops: Array, k: float) -> Color:
	var kk: float = clampf(k, 0.0, 1.0) * float(stops.size() - 1)
	var i: int = mini(int(floorf(kk)), stops.size() - 1)
	var a: Color = stops[i]
	var b: Color = stops[mini(i + 1, stops.size() - 1)]
	return a.lerp(b, kk - float(i))

static func _far_h(x: float) -> float:
	var h: float = maxf(sin(x * 0.013 + 1.3), 0.0) * 9.0 + maxf(sin(x * 0.031 + 0.4) - 0.5, 0.0) * 8.0
	return floorf(h / 2.0) * 2.0 + 2.0

static func _mid_h(x: float) -> float:
	var h: float = 5.0 + float(_hash(int(x) / 12) % 3) * 2.0 + sin(x * 0.021 + 2.0) * 3.0
	return floorf(h / 2.0) * 2.0

static func _near_h(x: float, size: Vector2) -> float:
	var e: float = absf(x / maxf(size.x, 1.0) * 2.0 - 1.0)
	var h: float = e * e * e * 26.0 + float(_hash(int(x) / 8) % 3) * 2.0 - 2.0
	return maxf(floorf(h / 2.0) * 2.0, 0.0)

static func _c_sky(canvas: CanvasItem, size: Vector2, horizon: float, k: float) -> void:
	var stops: Array = [Color("3b4580"), Color("7b5a98"), Color("cc7f9c"), Color("f7a56d"), Color("fbd49a")]
	var warm: float = 0.12 * smoothstep(0.0, 1.0, k)
	var bands: int = int(horizon / 4.0)
	for b in bands:
		var bk: float = float(b) / float(maxi(bands - 1, 1))
		var c: Color = _grad(stops, bk)
		canvas.draw_rect(Rect2(0.0, float(b) * 4.0, size.x, 5.0), c.lerp(Color("ff9a68"), warm * bk))

static func _c_clouds(canvas: CanvasItem, size: Vector2, horizon: float, t: float) -> void:
	for i in 5:
		var w: float = 60.0 + float(_hash(i + 3) % 5) * 18.0
		var y: float = floorf(horizon * (0.30 + float(i) * 0.12) / 2.0) * 2.0
		var span: float = size.x + w + 40.0
		var x: float = fposmod(float(_hash(i + 11) % 400) + t * (1.2 + float(i) * 0.5), span) - w
		x = floorf(x / 2.0) * 2.0
		canvas.draw_rect(Rect2(x, y, w, 2.0), Color(0.93, 0.55, 0.6, 0.5))
		canvas.draw_rect(Rect2(x + 10.0, y + 2.0, w * 0.6, 2.0), Color(0.98, 0.7, 0.5, 0.42))
		canvas.draw_rect(Rect2(x + w * 0.2, y - 2.0, w * 0.35, 2.0), Color(0.85, 0.5, 0.65, 0.35))

static func _c_disc(canvas: CanvasItem, cx: float, cy: float, r: float, cell: float, color: Color, clip_y: float) -> void:
	var dy: float = -r
	while dy < r:
		var yy: float = cy + dy
		if yy >= clip_y:
			break
		var m: float = dy + cell * 0.5
		var hw: float = floorf(sqrt(maxf(r * r - m * m, 0.0)) / cell) * cell
		if hw > 0.0:
			canvas.draw_rect(Rect2(cx - hw, yy, hw * 2.0, minf(cell, clip_y - yy)), color)
		dy += cell

static func _c_sun(canvas: CanvasItem, cx: float, cy: float, r: float, horizon: float) -> void:
	var cols: Array = [Color("fff3b8"), Color("ffd980"), Color("fbaa62"), Color("ee7f68")]
	var row: int = 0
	var dy: float = -r
	while dy < r:
		var yy: float = cy + dy
		var frac: float = (dy + r) / (r * 2.0)
		# 下三分之一留出條紋縫隙，呈現復古階梯日落
		var gap: bool = frac > 0.62 and row % 3 == 2
		if yy < horizon and not gap:
			var m: float = dy + 1.0
			var hw: float = floorf(sqrt(maxf(r * r - m * m, 0.0)) / 2.0) * 2.0
			var ci: int = clampi(int(frac * 4.0), 0, 3)
			canvas.draw_rect(Rect2(cx - hw, yy, hw * 2.0, minf(2.0, horizon - yy)), cols[ci])
		dy += 2.0
		row += 1

static func _c_birds(canvas: CanvasItem, size: Vector2, horizon: float, bank_top: float, t: float, reflect: bool) -> void:
	var base_c: float = maxf(2.0, floorf(size.y / 90.0))
	for f: Dictionary in CEREMONY_FLOCKS:
		var u: float = clampf((t - float(f.delay)) / float(f.dur), 0.0, 1.0)
		var e: float = 1.0 - pow(1.0 - u, 1.6)
		var c: float = base_c if int(f.cell) == 0 else float(f.cell)
		var dir: float = f.dir
		var lead_x: float = size.x * lerpf(float(f.x0), float(f.x1), e)
		var lead_y: float = horizon * lerpf(float(f.y0), float(f.y1), e)
		var col: Color = BIRD_PALE if bool(f.pale) else BIRD_DARK
		if reflect:
			col = Color(col, 0.22)
		var n: int = f.n
		for i in n:
			var kk: float = floorf(float(i + 1) / 2.0) if i > 0 else 0.0
			var side: float = float((i % 2) * 2 - 1)
			var px: float = lead_x - dir * kk * 14.0 * c - 5.0 * c
			var py: float = lead_y + (side * kk * 6.0 * c if i > 0 else 0.0)
			py += sin(t * 0.9 + float(i) * 0.6) * 2.0 * (1.0 - e)
			var frame: int = 1
			if u < 0.8:
				frame = WING_CYCLE[int(fposmod(t * 1.7 + float(i) * 0.37, 1.0) * 4.0) % 4]
			var at := Vector2(floorf(px / PX) * PX, floorf(py / PX) * PX)
			if reflect:
				var ry: float = 2.0 * horizon - at.y - 5.0 * c
				if ry + 5.0 * c > bank_top - 2.0 or ry < horizon:
					continue
				var rows: Array = (BIRD[frame] as Array).duplicate()
				rows.reverse()
				_sil(canvas, rows, Vector2(at.x, ry), c, col)
			else:
				_sil(canvas, BIRD[frame], at, c, col)

static func _c_reeds(canvas: CanvasItem, size: Vector2, bank_top: float, t: float, reduced: bool, front: bool) -> void:
	var step: float = 11.0 if front else 8.0
	var count: int = int(size.x / step) + 1
	var stalk: Color = Color("171526") if front else Color("3b3157")
	var head: Color = Color("2c2030") if front else Color("5c4260")
	var tip: Color = Color("d98b66") if front else Color("a8688a")
	var seed: int = 200 if front else 400
	for i in count:
		var hv: int = _hash(i + seed)
		var ex: float = floorf((float(i) * step + float(hv % int(step))) / 2.0) * 2.0
		var edge: float = absf(ex / maxf(size.x, 1.0) - 0.5) * 2.0
		if front and edge < 0.3 and hv % 3 != 0:
			continue
		var h: float = size.y * (0.10 + 0.20 * edge * edge) + float(hv % 12)
		if not front:
			h *= 0.75
		var base_y: float = bank_top + (8.0 if front else 4.0) + float(hv % 4)
		var n: int = int(h / 2.0)
		var lean: float = (float((hv / 7) % 2) * 2.0 - 1.0) * 0.12
		if not reduced:
			lean += sin(t * 0.8 + float(i) * 0.7) * 0.03
		var top_x: float = ex
		var top_y: float = base_y
		for s in n:
			var off: float = floorf(lean * float(s) * 2.0 * (float(s) / float(n)) / 2.0) * 2.0
			var sx: float = ex + off
			var sy: float = base_y - float(s + 1) * 2.0
			canvas.draw_rect(Rect2(sx, sy, 2.0, 2.0), stalk)
			if front and s % 2 == 0:
				canvas.draw_rect(Rect2(sx + 2.0, sy, 1.0, 2.0), Color(0.95, 0.64, 0.42, 0.7))
			if s == n / 3 or s == (n * 2) / 3:
				var d: float = -1.0 if s == n / 3 else 1.0
				canvas.draw_rect(Rect2(sx + d * 2.0, sy - 2.0, 2.0, 2.0), stalk)
				canvas.draw_rect(Rect2(sx + d * 4.0, sy - 4.0, 2.0, 2.0), stalk)
			top_x = sx
			top_y = sy
		canvas.draw_rect(Rect2(top_x - 1.0, top_y - 8.0, 4.0, 8.0), head)
		canvas.draw_rect(Rect2(top_x + 1.0, top_y - 8.0, 2.0, 2.0), tip)
