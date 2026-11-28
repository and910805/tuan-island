extends Control
## 第 19 章「冬至紅白湯圓」事件畫面：暖色廚房牆、長桌、湯鍋、紅白湯圓、小碗、居民像素頭像。
## 純繪製；狀態由 winter_solstice_ui.gd 用 present() 送進來。
## 縮減動態：不做補間、冒泡與蒸氣，直接畫出目前階段的最終樣子。
const Portraits = preload("res://scripts/life_ui_theme.gd")
const POT = preload("res://assets/life-art/festival-scenes/solstice-pot.png")
const BOWL = preload("res://assets/life-art/festival-scenes/solstice-bowl.png")
const KITCHEN = preload("res://assets/life-art/festival-scenes/solstice-kitchen.webp")
const SIZE := Vector2(640, 168)
const GUEST_ORDER := ["xiaoli", "milu", "aru"]
const RED := Color("d9473f")
const RED_SHADE := Color("a8302d")
const WHITE := Color("fbf5e6")
const WHITE_SHADE := Color("cfc5ac")

var reduced_motion := false
var stage := "idle"
var red := 0
var white := 0
var bowls := 0
var served: Array = []
var chosen := ""
var joined := false
var _rise := 0.0          ## 0 = 沉在鍋底，1 = 浮在水面
var _rise_target := 0.0
var _pop := 0.0           ## 搓好一顆時的小跳動（1 → 0）
var _beat := 0.0

func _init() -> void:
	custom_minimum_size = Vector2(0, SIZE.y)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	set_process(false)

## state: stage, red, white, bowls, served, chosen, joined.
func present(state: Dictionary) -> void:
	var before := red + white
	stage = str(state.get("stage", "idle"))
	red = clampi(int(state.get("red", 0)), 0, 2)
	white = clampi(int(state.get("white", 0)), 0, 2)
	bowls = clampi(int(state.get("bowls", 0)), 0, 6)
	var list: Variant = state.get("served", [])
	served = list if list is Array else []
	chosen = str(state.get("chosen", ""))
	joined = bool(state.get("joined", false))
	_rise_target = 1.0 if stage in ["floating", "serving"] else 0.0
	if reduced_motion:
		_rise = _rise_target
		_pop = 0.0
	elif red + white > before and stage in ["idle", "dough"]:
		_pop = 1.0
	set_process(not reduced_motion and (stage in ["boiling", "floating"] or _pop > 0.0 or not is_equal_approx(_rise, _rise_target)))
	queue_redraw()

func _process(delta: float) -> void:
	if reduced_motion:
		set_process(false)
		return
	_beat += delta
	_pop = move_toward(_pop, 0.0, delta * 3.0)
	_rise = move_toward(_rise, _rise_target, delta * 0.9)
	if stage not in ["boiling", "floating"] and _pop <= 0.0 and is_equal_approx(_rise, _rise_target):
		set_process(false)
	queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := SIZE.y
	var top := h - 52.0
	draw_texture_rect(KITCHEN, Rect2(0, 0, w, h), false)
	var pot_at := Vector2(w * 0.3, top + 4.0)
	_plate(Vector2(w * 0.12, top + 4.0))
	_pot_draw(pot_at)
	_bowl_row(Vector2(w * 0.46, top + 6.0))
	_residents(w, h)

func _disc(center: Vector2, radius: float, color: Color, step := 2.0) -> void:
	var y := -radius
	while y <= radius:
		var half := floorf(sqrt(maxf(radius * radius - y * y, 0.0)) / step) * step
		draw_rect(Rect2(center.x - half, center.y + y, half * 2.0, step), color)
		y += step

func _ball(center: Vector2, radius: float, is_red: bool) -> void:
	_disc(center + Vector2(0, 1), radius, RED_SHADE if is_red else WHITE_SHADE)
	_disc(center, radius - 1.0, RED if is_red else WHITE)
	draw_rect(Rect2(center.x - radius * 0.5, center.y - radius * 0.5, 2, 2), Color(1, 1, 1, 0.5))

func _plate(at: Vector2) -> void:
	# 搓好的湯圓放在盤子上；開始煮之後盤子是空的。
	draw_rect(Rect2(at.x - 40, at.y - 4, 80, 6), Color("d9d2bd"))
	draw_rect(Rect2(at.x - 32, at.y + 2, 64, 3), Color("a39d88"))
	if stage not in ["idle", "dough"]:
		return
	var hop := -4.0 * _pop
	for i in red:
		_ball(Vector2(at.x - 28 + i * 14, at.y - 9 + (hop if i == red - 1 else 0.0)), 6.0, true)
	for i in white:
		_ball(Vector2(at.x + 6 + i * 14, at.y - 9 + (hop if i == white - 1 else 0.0)), 6.0, false)

func _pot_draw(at: Vector2) -> void:
	var extent:=POT.get_size()
	draw_texture(POT,at-Vector2(extent.x*0.5,extent.y-4.0))
	var surface_y:=at.y-extent.y*0.69
	if stage not in ["boiling", "floating"]:
		return
	# 湯圓：先沉在鍋底，浮起後排在水面。
	if stage == "floating":
		var y := lerpf(surface_y + 3.0, surface_y - 2.0, _rise)
		var xs := [-12.0, -4.0, 4.0, 12.0]
		for i in 4:
			var wobble := 0.0 if reduced_motion else sin(_beat * 3.0 + i)
			_ball(Vector2(at.x + xs[i], y + wobble), 4.0, i < 2)
	if reduced_motion:
		return
	for i in 3:
		var t := fposmod(_beat * 0.8 + i * 0.33, 1.0)
		draw_rect(Rect2(at.x - 20 + i * 20, surface_y + 6 - t * 8, 2, 2), Color(1, 1, 1, 0.6 * (1.0 - t)))
		var steam := fposmod(_beat * 0.5 + i * 0.37, 1.0)
		draw_rect(Rect2(at.x - 16 + i * 16 + sin(_beat + i) * 3.0, surface_y - 8 - steam * 30, 3, 3), Color(1, 1, 1, 0.45 * (1.0 - steam)))

func _bowl_draw(at: Vector2) -> void:
	var extent:=BOWL.get_size()
	draw_texture(BOWL,at-Vector2(extent.x*0.5,extent.y))

func _bowl_row(at: Vector2) -> void:
	if stage != "serving" and bowls <= 0:
		return
	for i in bowls:
		_bowl_draw(at + Vector2(i * 32.0 + 4.0, -2.0))

func _residents(w: float, h: float) -> void:
	var factor := 2.0
	var cursor := w - 10.0
	for i in range(GUEST_ORDER.size() - 1, -1, -1):
		var id: String = GUEST_ORDER[i]
		var tex := Portraits.icon(id)
		if tex == null:
			continue
		var is_served := served.has(id)
		var big := factor * (1.25 if id == chosen else 1.0)
		var s := tex.get_size() * big
		cursor -= s.x
		var base := Vector2(cursor, h - 10.0)
		draw_rect(Rect2(base.x + 6, base.y - 3, s.x - 12, 6), Color(0, 0, 0, 0.3))
		var tint := Color.WHITE if (is_served or served.is_empty() or id == chosen) else Color(1, 1, 1, 0.7)
		draw_texture_rect(tex, Rect2(Vector2(base.x, base.y - s.y), s), false, tint)
		if is_served:
			_bowl_draw(Vector2(base.x + s.x * 0.5, base.y - 2.0))
		cursor -= 6.0
