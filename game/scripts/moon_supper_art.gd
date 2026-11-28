extends Control
## 第 19 章「中秋柚香月宴」事件畫面：夜空、升起的月亮、一排桌燈、長桌、大型居民像素圖。
## 純繪製；狀態由 moon_supper_ui.gd 用 present() 送進來。
## 縮減動態：不做補間與閃爍，直接畫出最終的月位與亮燈數。
## 之後的原創素材（存在才讀，沒有就用下方程式畫的版本）：
##   res://assets/life-art/festival-scenes/moon-supper.webp  事件背景（取代程式畫的夜空與海）
##   res://assets/life-art/festival-scenes/pomelo-platter.png  透明果盤（取代程式畫的果盤）
const Portraits = preload("res://scripts/life_ui_theme.gd")
const BACKDROP_PATH := "res://assets/life-art/festival-scenes/moon-supper.webp"
const PLATTER_PATH := "res://assets/life-art/festival-scenes/pomelo-platter.png"
const SIZE := Vector2(640, 188)
const LAMPS := 6
const SKY_TOP := Color("1b2447")
const SKY_LOW := Color("5a4f7a")
const SEA := Color("27406a")
const MOON := Color("fff1b8")
const MOON_SHADE := Color("e8cf86")
const WOOD := Color("8a5a36")
const WOOD_DARK := Color("5e3b25")
const CLOTH := Color("f1e6c8")
const LAMP_ON := Color("ffc761")
const LAMP_OFF := Color("6b5a52")
const POMELO := {
	"green": [Color("6fa04a"), Color("4c7a35")],
	"yellow": [Color("d8d46a"), Color("a9a845")],
	"gold": [Color("f2b640"), Color("c4862c")],
}
const GUEST_ORDER := ["xiaoli", "milu", "aru"]

static var _backdrop: Texture2D
static var _platter: Texture2D
static var _checked := false

var reduced_motion := false
var moon := 0.22          ## 0 = 剛貼海面，1 = 高掛
var _moon_target := 0.22
var lamps_lit := 1
var picked := ""
var plated := false
var guest := ""
var joined := false
var plates := 0           ## 公共席間盤數（0 = 不顯示）
var _beat := 0.0

## Existing optional art, loaded once at runtime and only if present.
static func optional_art() -> void:
	if _checked:
		return
	_checked = true
	if ResourceLoader.exists(BACKDROP_PATH):
		_backdrop = load(BACKDROP_PATH) as Texture2D
	if ResourceLoader.exists(PLATTER_PATH):
		_platter = load(PLATTER_PATH) as Texture2D

func _init() -> void:
	custom_minimum_size = Vector2(0, SIZE.y)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	optional_art()
	set_process(false)

## state: moon 0..1 target, lamps, picked, plated, guest, joined, plates.
func present(state: Dictionary) -> void:
	picked = str(state.get("picked", ""))
	plated = bool(state.get("plated", false))
	guest = str(state.get("guest", ""))
	joined = bool(state.get("joined", false))
	plates = int(state.get("plates", 0))
	lamps_lit = clampi(int(state.get("lamps", 1)), 0, LAMPS)
	_moon_target = clampf(float(state.get("moon", 0.22)), 0.0, 1.0)
	if reduced_motion:
		moon = _moon_target
	set_process(not reduced_motion and not is_equal_approx(moon, _moon_target))
	queue_redraw()

func _process(delta: float) -> void:
	if reduced_motion:
		set_process(false)
		return
	_beat += delta
	moon = move_toward(moon, _moon_target, delta * 0.2)
	if is_equal_approx(moon, _moon_target):
		moon = _moon_target
		set_process(false)
	queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := SIZE.y
	var horizon := h * (0.52 if _backdrop != null else 0.62)
	if _backdrop != null:
		draw_texture_rect(_backdrop, Rect2(Vector2.ZERO, Vector2(w, h)), false)
	else:
		for band in 12:
			var t := float(band) / 11.0
			draw_rect(Rect2(0, band * horizon / 12.0, w, horizon / 12.0 + 1), SKY_TOP.lerp(SKY_LOW, t))
		draw_rect(Rect2(0, horizon, w, h - horizon), SEA)
		_stars(w, horizon)
	_moon(w, horizon)
	if _backdrop != null:
		_light_harbor(w, h)
	else:
		_lamp_string(w)
	_table(w, h)
	_residents(w, h)

func _stars(w: float, horizon: float) -> void:
	for i in 14:
		var p := Vector2(fposmod(i * 97.0 + 23.0, w), fposmod(i * 41.0 + 9.0, horizon * 0.6))
		draw_rect(Rect2(p.floor(), Vector2(2, 2)), Color(1, 1, 1, 0.75))

func _disc(center: Vector2, radius: float, color: Color, step := 4.0) -> void:
	var y := -radius
	while y <= radius:
		var half := floorf(sqrt(maxf(radius * radius - y * y, 0.0)) / step) * step
		draw_rect(Rect2(center.x - half, center.y + y, half * 2.0, step), color)
		y += step

func _moon(w: float, horizon: float) -> void:
	var x := w * (0.53 if _backdrop != null else 0.2)
	var y := lerpf(horizon + 6.0, 34.0, moon)
	var glow := Color(MOON, 0.14)
	_disc(Vector2(x, y), 32.0, glow)
	_disc(Vector2(x, y), 23.0, MOON_SHADE)
	_disc(Vector2(x - 1, y - 1), 20.0, MOON)
	# 海面只留一條短倒影，不做波紋動畫。
	var reflect_y := horizon + 4.0
	for i in 4:
		draw_rect(Rect2(x - 18 + i * 3, reflect_y + i * 8, 36 - i * 6, 3), Color(MOON, 0.35 - i * 0.07))

func _light_harbor(w: float, h: float) -> void:
	# Normalized locations of the paper lanterns in moon-supper.webp.
	const ANCHORS := [Vector2(0.205, 0.397), Vector2(0.251, 0.448), Vector2(0.295, 0.461),
		Vector2(0.335, 0.456), Vector2(0.872, 0.45), Vector2(0.913, 0.444)]
	var visible_lamps := lamps_lit
	if lamps_lit == LAMPS and not reduced_motion:
		visible_lamps = clampi(ceili(moon * LAMPS), 1, LAMPS)
	for i in visible_lamps:
		var at: Vector2 = (ANCHORS[i] * Vector2(w, h)).round()
		_disc(at, 11.0, Color(LAMP_ON, 0.19), 2.0)
		_disc(at, 6.0, Color(LAMP_ON, 0.63), 2.0)
		draw_rect(Rect2(at - Vector2(1, 2), Vector2(2, 5)), Color(MOON, 0.82))

func _lamp_string(w: float) -> void:
	var left := 36.0
	var right := w - 36.0
	for i in LAMPS:
		var t := float(i) / float(LAMPS - 1)
		var x := lerpf(left, right, t)
		var y := 20.0 + sin(t * PI) * 12.0
		draw_rect(Rect2(x - 1, 8.0 + sin(t * PI) * 12.0 * 0.4, 2, y - 8.0 - sin(t * PI) * 4.8), WOOD_DARK)
		var on := i < lamps_lit
		var flick := 0.0 if reduced_motion or not on else sin(_beat * 3.0 + i) * 0.04
		if on:
			_disc(Vector2(x, y + 8), 14.0, Color(LAMP_ON, 0.18 + flick))
		draw_rect(Rect2(x - 6, y, 12, 4), WOOD_DARK)
		draw_rect(Rect2(x - 8, y + 4, 16, 12), LAMP_ON if on else LAMP_OFF)
		draw_rect(Rect2(x - 4, y + 6, 4, 8), Color(1, 1, 1, 0.35) if on else Color(0, 0, 0, 0.2))
		draw_rect(Rect2(x - 6, y + 16, 12, 3), WOOD_DARK)

func _table(w: float, h: float) -> void:
	if _backdrop != null:
		var cloth_y := h * 0.754
		if plated:
			_platter_at(Vector2(w * 0.52, cloth_y))
		elif joined and not picked.is_empty():
			_pomelo(Vector2(w * 0.52, cloth_y - 5), 11.0, picked)
		for i in mini(plates, 8):
			_pomelo(Vector2(w * 0.28 + i * w * 0.053, cloth_y + 3), 5.0, "yellow")
		return
	var top := h - 64.0
	var x0 := maxf(12.0, w * 0.5 - 230.0)
	var tw := 270.0
	draw_rect(Rect2(x0 + 8, top + 36, 12, 28), WOOD_DARK)
	draw_rect(Rect2(x0 + tw - 20, top + 36, 12, 28), WOOD_DARK)
	draw_rect(Rect2(x0, top + 10, tw, 28), WOOD)
	draw_rect(Rect2(x0, top + 10, tw, 6), Color("a9754a"))
	draw_rect(Rect2(x0, top + 32, tw, 6), WOOD_DARK)
	draw_rect(Rect2(x0 + 16, top + 6, tw - 32, 8), CLOTH)
	if plated:
		_platter_at(Vector2(x0 + tw * 0.5, top + 2))
	elif joined and not picked.is_empty():
		_pomelo(Vector2(x0 + tw * 0.5, top - 12), 20.0, picked)
	# 公共席間：每盤一個小果，不放文字。
	for i in mini(plates, 8):
		_pomelo(Vector2(x0 + 22 + i * 32.0, top - 4), 7.0, "yellow")

func _platter_at(at: Vector2) -> void:
	if _platter != null:
		var s := _platter.get_size() * minf(1.0, 64.0 / _platter.get_size().y)
		draw_texture_rect(_platter, Rect2(at - Vector2(s.x * 0.5, s.y - 6.0), s), false)
		return
	draw_rect(Rect2(at.x - 42, at.y - 4, 84, 8), Color("d9d2bd"))
	draw_rect(Rect2(at.x - 34, at.y + 3, 68, 4), Color("a39d88"))
	var kind := picked if POMELO.has(picked) else "yellow"
	_pomelo(at + Vector2(-20, -12), 14.0, kind)
	_pomelo(at + Vector2(6, -14), 16.0, kind)
	_pomelo(at + Vector2(28, -10), 12.0, kind)

func _pomelo(center: Vector2, radius: float, kind: String) -> void:
	var cols: Array = POMELO.get(kind, POMELO.yellow)
	_disc(center + Vector2(0, 2), radius, cols[1], 2.0)
	_disc(center, radius - 2.0, cols[0], 2.0)
	draw_rect(Rect2(center.x - 4, center.y - radius - 2, 5, 3), Color("4f7a35"))
	draw_rect(Rect2(center.x - radius * 0.5, center.y - radius * 0.5, 4, 4), Color(1, 1, 1, 0.35))

func _residents(w: float, h: float) -> void:
	# 只有一位（主人或收到點心的人）畫大一點；挑人送餐時三位並排。
	var who: Array = [guest] if GUEST_ORDER.has(guest) else (GUEST_ORDER if plated else ["xiaoli"])
	var factor := 3.0 if who.size() == 1 else 2.0
	var count := who.size()
	var cursor := w - 14.0
	for i in range(count - 1, -1, -1):
		var tex := Portraits.icon(str(who[i]))
		if tex == null:
			continue
		var s := tex.get_size() * factor
		cursor -= s.x
		var base := Vector2(cursor, h - 12.0)
		draw_rect(Rect2(base.x + 6, base.y - 3, s.x - 12, 6), Color(0, 0, 0, 0.28))
		draw_texture_rect(tex, Rect2(Vector2(base.x, base.y - s.y), s), false)
		cursor -= 4.0
