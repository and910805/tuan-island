extends RefCounted
## 望安七夕星光夜的純繪製：深色海岸 + 海面星光；白天與室內各有不同畫面。
## 全部沿用既有素材（wangan-arrival-harbor、暖燈紙燈），不新增圖檔。
const HARBOR := preload("res://assets/ui-life/wangan-arrival-harbor.png")
const Lantern := preload("res://scripts/warm_lantern_night_art.gd")

const NIGHT_TOP := Color("111a33")
const NIGHT_LOW := Color("2d3f6b")
const DAY_TOP := Color("8fc4e6")
const DAY_LOW := Color("e8dcae")
const PAPER := Color("e9dcb8")
const PAPER_INK := Color("5a4a33")
const STAR := Color("fff4c8")
const PX := 4.0  # 約 32px 像素格感：星點與色帶都貼齊 4px 格

## mode: "night"（星光）、"day"（白天彩排）、"chart"（室內／雨天紙星圖）
static func mode_for(minute: int, indoor: bool) -> String:
	if indoor:
		return "chart"
	return "night" if minute >= 19 * 60 and minute < 23 * 60 + 30 else "day"

static func _hash(i: int) -> int:
	return int(absi(int(sin(float(i) * 12.9898) * 43758.5453) % 100000))

static func draw(canvas: CanvasItem, size: Vector2, mode: String, marks: Array, t: float, reduced: bool, selected: int) -> void:
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if mode == "chart":
		_chart(canvas, size, marks, selected)
		return
	var horizon := floorf(size.y * 0.62 / PX) * PX
	var top := NIGHT_TOP if mode == "night" else DAY_TOP
	var low := NIGHT_LOW if mode == "night" else DAY_LOW
	var bands := int(horizon / PX)
	for b in bands:
		var k := float(b) / float(maxi(bands - 1, 1))
		canvas.draw_rect(Rect2(0, b * PX, size.x, PX + 1.0), top.lerp(low, k * k))
	var tint := Color("5b6f9c") if mode == "night" else Color("c9d8d2")
	canvas.draw_texture_rect(HARBOR, Rect2(0, horizon, size.x, size.y - horizon), false, tint)
	if mode == "day":
		canvas.draw_rect(Rect2(size.x * 0.72, 12, 16, 16), Color("fff1b8"))  # 白天只有太陽，沒有星
		return
	var cols := maxi(1, int(size.x / PX))
	for i in 46:
		var x := float(_hash(i * 2) % cols) * PX
		var y := float(_hash(i * 2 + 1) % maxi(int(horizon / PX) - 2, 1)) * PX
		var a := 0.55 + 0.45 * float(i % 3) / 2.0
		if not reduced and (i + int(t * 1.5)) % 7 == 0:
			a *= 0.45
		var big := i % 9 == 0
		canvas.draw_rect(Rect2(x, y, PX, PX), Color(STAR, a))
		if big:
			canvas.draw_rect(Rect2(x - PX, y, PX, PX), Color(STAR, a * 0.5))
			canvas.draw_rect(Rect2(x + PX, y, PX, PX), Color(STAR, a * 0.5))
			canvas.draw_rect(Rect2(x, y - PX, PX, PX), Color(STAR, a * 0.5))
	# 海面星光：每顆已記下的星在海面留一條會碎開的亮痕
	for i in 3:
		var lit: bool = i < marks.size() and bool(marks[i])
		var cx := floorf(lerpf(size.x * 0.25, size.x * 0.75, float(i) / 2.0) / PX) * PX
		var point := Vector2(cx, 16.0 if i == 2 else 32.0 + i * 12.0)
		_marker(canvas, point, i == selected, lit, false)
		var rows := 5
		for r in rows:
			var wob := 0.0 if reduced else snappedf(sin(t * 1.6 + float(r + i)), 1.0) * PX
			var w := PX * float(4 - r % 3 * 1) * (2.0 if lit else 1.0)
			canvas.draw_rect(Rect2(cx - w * 0.5 + wob, horizon + 6.0 + float(r) * 8.0, w, PX),
				Color(STAR, maxf(0.05, (0.7 if lit else 0.25) - float(r) * 0.08)))

static func _chart(canvas: CanvasItem, size: Vector2, marks: Array, selected: int) -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, size), Color("7a5a3a"))  # 桌面
	var sheet := Rect2(10, 8, size.x - 20, size.y - 16)
	canvas.draw_rect(sheet, PAPER)
	canvas.draw_rect(sheet, PAPER_INK, false, 2.0)
	var pts := [Vector2(0.25, 0.4), Vector2(0.5, 0.72), Vector2(0.75, 0.28)]
	for i in pts.size():
		var a: Vector2 = sheet.position + sheet.size * pts[i]
		var b: Vector2 = sheet.position + sheet.size * pts[(i + 1) % pts.size()]
		canvas.draw_line(a.round(), b.round(), Color(PAPER_INK, 0.45), 2.0)
	for i in pts.size():
		var p: Vector2 = (sheet.position + sheet.size * pts[i]).round()
		_marker(canvas, p, i == selected, i < marks.size() and bool(marks[i]), true)
	canvas.draw_texture_rect(Lantern.LAMP, Rect2(sheet.end - Vector2(34, 40), Vector2(20, 27)), false, Lantern.UNLIT_PAPER)

static func _marker(canvas: CanvasItem, at: Vector2, selected: bool, marked: bool, paper: bool) -> void:
	var color := PAPER_INK if paper else STAR
	if marked:color = Color("ba691e") if paper else Color("ffc95e")
	if selected:canvas.draw_rect(Rect2(at - Vector2(10, 10), Vector2(20, 20)), color, false, 2.0)
	canvas.draw_rect(Rect2(at - Vector2(2,6),Vector2(4,12)),color)
	canvas.draw_rect(Rect2(at - Vector2(6,2),Vector2(12,4)),color)
