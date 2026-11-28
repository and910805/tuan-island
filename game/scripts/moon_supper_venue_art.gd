extends Control
## 中秋柚香月宴的世界站點小畫面：柚農攤（stall）與月餅烤爐（oven）。純繪製，由 moon_supper_ui.gd 用 present() 送狀態。
## 優先讀（存在才讀）透明像素圖，沒有就用下方程式畫的像素版本（邏輯 160×44 像素，整數倍放大、最近鄰）：
##   res://assets/life-art/festival-scenes/moon-supper-stall.png
##   res://assets/life-art/festival-scenes/moon-supper-oven.png
##   res://assets/life-art/festival-scenes/moon-supper-cakes.png
const DIR := "res://assets/life-art/festival-scenes/"
const HARBOR=preload("res://assets/life-art/festival-scenes/moon-supper.webp")
const PATHS := {"stall": DIR + "moon-supper-stall.png", "oven": DIR + "moon-supper-oven.png", "cakes": DIR + "moon-supper-cakes.png"}
const LOGICAL := Vector2i(160, 44)
const SCALE := 3
const WOOD := Color("8a5a36")
const WOOD_DARK := Color("5e3b25")
const BRICK := Color("b4623f")
const BRICK_DARK := Color("86452d")
const FIRE := Color("ffc761")
const FIRE_HOT := Color("ff8a3d")
const CAKE := Color("e2a85a")
const CAKE_DARK := Color("b9803a")
const AWNING_A := Color("f1e6c8")
const AWNING_B := Color("c9573f")
const POMELO := {"green": Color("6fa04a"), "yellow": Color("d8d46a"), "gold": Color("f2b640")}

static var _tex: Dictionary = {}
static var _checked := false

var kind := "stall"          ## stall | oven
var stage := "idle"          ## oven: idle | baking | ready
var flavor := ""
var joined := false
var picked := false
var served := 0
var reduced_motion := false
var _heat_time := 0.0

static func optional_art() -> void:
	if _checked:
		return
	_checked = true
	for k: String in PATHS:
		if ResourceLoader.exists(PATHS[k]):
			var t := load(PATHS[k]) as Texture2D
			if t != null:
				_tex[k] = t

func _init() -> void:
	custom_minimum_size = Vector2(0, LOGICAL.y * SCALE)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	optional_art()
	set_process(false)

func present(state: Dictionary) -> void:
	kind = str(state.get("kind", kind))
	stage = str(state.get("stage", "idle"))
	flavor = str(state.get("flavor", ""))
	joined = bool(state.get("joined", false))
	picked = bool(state.get("picked", false))
	served = int(state.get("served", 0))
	set_process(kind == "oven" and stage == "baking" and not reduced_motion)
	queue_redraw()

func _process(delta: float) -> void:
	_heat_time = fposmod(_heat_time + delta, 2.4)
	queue_redraw()

func _px(origin: Vector2, r: Rect2i, c: Color) -> void:
	draw_rect(Rect2(origin + Vector2(r.position * SCALE), Vector2(r.size * SCALE)), c)

func _draw() -> void:
	var o := Vector2(floorf((size.x - LOGICAL.x * SCALE) / 2.0), 0.0)
	var extent:=Vector2(LOGICAL * SCALE)
	draw_texture_rect_region(HARBOR,Rect2(o,extent),Rect2(0,45,768,211),Color("aaa5b3"))
	var body := _tex.get(kind) as Texture2D
	var box := Rect2(o + Vector2(40, 2) * SCALE, Vector2(80, 40) * SCALE)
	if body != null:
		var sc := minf(box.size.x / body.get_width(), box.size.y / body.get_height())
		var sz := Vector2(body.get_width(), body.get_height()) * sc
		var sprite_at:=box.position + Vector2((box.size.x - sz.x) / 2.0, box.size.y - sz.y)
		draw_rect(Rect2(sprite_at+Vector2(4,sz.y-6),Vector2(sz.x-8,6)),Color(0.08,0.06,0.08,0.48))
		draw_texture_rect(body, Rect2(sprite_at,sz), false)
	elif kind == "oven":
		_oven(o)
	else:
		_stall(o)
	if kind == "oven" and stage == "baking":
		var step := 2 if reduced_motion else int(_heat_time * 8.0)
		for i in 3:
			var rise := (step + 5 * i) % 18
			var x := 69 + mini(18, rise + i * 3)
			_px(o, Rect2i(x, 19 - rise, 3, 2), Color("ffe4b2", 0.40 - rise * 0.018))
	if kind == "oven" and stage == "ready":
		_cakes(o, body != null)

func _stall(o: Vector2) -> void:
	_px(o, Rect2i(52, 14, 3, 24), WOOD_DARK)
	_px(o, Rect2i(105, 14, 3, 24), WOOD_DARK)
	for i in 8:
		_px(o, Rect2i(48 + i * 8, 6, 8, 8), AWNING_A if i % 2 == 0 else AWNING_B)
	_px(o, Rect2i(48, 14, 64, 2), WOOD_DARK)
	_px(o, Rect2i(50, 28, 60, 10), WOOD)
	_px(o, Rect2i(50, 28, 60, 2), WOOD_DARK)
	var i := 0
	for id: String in POMELO:
		for j in 3:
			var x := 56 + i * 20 + j * 5
			_px(o, Rect2i(x, 22 + (j % 2) * 2, 5, 6), POMELO[id])
			_px(o, Rect2i(x + 2, 21 + (j % 2) * 2, 1, 1), Color("4f7a35"))
		i += 1

func _oven(o: Vector2) -> void:
	_px(o, Rect2i(58, 20, 44, 18), BRICK)
	_px(o, Rect2i(62, 14, 36, 6), BRICK)
	_px(o, Rect2i(68, 10, 24, 4), BRICK_DARK)
	_px(o, Rect2i(74, 4, 6, 6), BRICK_DARK)  # 煙囪
	for y in [24, 30, 36]:
		_px(o, Rect2i(58, y, 44, 1), BRICK_DARK)
	var glow := FIRE if (stage != "baking" or reduced_motion or _heat_time < 1.2) else FIRE_HOT
	_px(o, Rect2i(70, 24, 20, 12), Color("2c1c18"))
	if stage != "idle":
		_px(o, Rect2i(74, 28, 12, 8), glow)
		_px(o, Rect2i(77, 25, 6, 5), FIRE_HOT)
	else:
		_px(o, Rect2i(78, 33, 4, 3), Color("5a3a2e"))

func _cakes(o: Vector2, _textured: bool) -> void:
	var t := _tex.get("cakes") as Texture2D
	if t != null:
		draw_texture_rect(t, Rect2(o + Vector2(104, 22) * SCALE, Vector2(24, 16) * SCALE), false)
		return
	for n in 3:
		_px(o, Rect2i(106 + n * 8, 30, 7, 5), CAKE)
		_px(o, Rect2i(106 + n * 8, 34, 7, 1), CAKE_DARK)
		_px(o, Rect2i(108 + n * 8, 31, 3, 1), Color("f6dc9c") if flavor == "sesame" else Color("7a4a3a"))
