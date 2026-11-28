extends RefCounted
## 蘭陽試作田插畫配合可讀的水閘進度圖。
## 水路由左（渠頭）到右（渠尾）經過三座水門；水位進度 = 已完成的水門數。

const BACKDROP := preload("res://assets/ui-life/lanyang-memory-canal.png")
const Venue := preload("res://scripts/lanyang_canal_day_venue.gd")
const Lantern := preload("res://scripts/warm_lantern_night_art.gd")
const WATER := Color("4f9fc0")
const WATER_LIGHT := Color("a6dcea")
const BANK := Color("7a6a48")
const INK := Color("303e32")
const LANTERN := Color("ffcf6a")

static func mode_for(minute: int, phase: String) -> String:
	if phase == "replay":
		return "day"
	return "night" if minute >= 19 * 60 else "day"

static func gate_x(i: int, w: float) -> float:
	return w * (0.2 + 0.3 * float(i))

## progress: 0..3 已通過的水門數；t 為時間（縮減動態時傳 0）。
static func draw(c: CanvasItem, size: Vector2, mode: String, progress: int, next_gate: int, t: float, reduced: bool, show_reflections: bool) -> void:
	var w := size.x
	var h := size.y
	var night := mode == "night"
	c.draw_texture_rect_region(BACKDROP,Rect2(0,0,w,h),Rect2(0,20,240,65),Color("697da6") if night else Color.WHITE)
	var by := h * 0.62
	c.draw_rect(Rect2(0,by-16,w,h-by+16),Color("284738a8") if night else Color("3d6336aa"))
	# 渠岸與水路
	c.draw_rect(Rect2(8, by - 12, w - 16, 28), BANK)
	c.draw_rect(Rect2(10, by - 7, w - 20, 18), Color("32506a") if night else Color("7fc0d6"))
	var fill := clampf(float(progress) / 3.0, 0.0, 1.0)
	var end_x := 10.0 + (w - 20.0) * fill
	if progress >= 3:
		end_x = w - 10.0
	c.draw_rect(Rect2(10, by - 7, maxf(end_x - 10.0, 0.0), 18), WATER)
	if not reduced and end_x > 14.0:
		for k in 8:
			var wx := fposmod(float(k) * 48.0 + t * 30.0, maxf(end_x - 14.0, 1.0)) + 10.0
			c.draw_line(Vector2(wx, by + 1), Vector2(wx + 12, by + 1), WATER_LIGHT, 2.0)
	elif end_x > 14.0:
		for k in 8:
			var sx := 10.0 + float(k) * 48.0
			if sx < end_x - 14.0:
				c.draw_line(Vector2(sx, by + 1), Vector2(sx + 12, by + 1), WATER_LIGHT, 2.0)
	# 水門
	for i in 3:
		var gx := gate_x(i, w)
		var done := i < progress
		var cur := i == next_gate
		c.draw_texture_rect(Venue.model_icon(),Rect2(gx-16,by-25,32,32),false,Color("c3f7e7") if done else Color.WHITE)
		var lamp := Color("5fd08a") if done else (LANTERN if cur else Color("b8b8b8"))
		c.draw_circle(Vector2(gx, by - 38), 6.0, lamp)
		c.draw_arc(Vector2(gx, by - 38), 9.0 if cur else 6.5, 0, TAU, 20, INK, 2.0 if cur else 1.0)
	# 燈影倒映
	if show_reflections:
		for i in 3:
			var gx := gate_x(i, w)
			c.draw_texture_rect(Lantern.LAMP,Rect2(gx-10,by-63,20,27),false)
			for k in 3:
				var sway := 0.0 if reduced else sin(t * 1.6 + float(i + k)) * 3.0
				var col := LANTERN
				col.a = 0.55 - 0.12 * float(k)
				c.draw_rect(Rect2(gx - 5 + sway, by - 2 + float(k) * 5, 10, 3), col)
	elif night:
		c.draw_circle(Vector2(w * 0.9, h * 0.15), 10, Color("f0ecc8"))
