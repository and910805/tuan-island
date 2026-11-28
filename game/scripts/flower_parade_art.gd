extends Control
## 田尾・花車散步日 事件畫面：原創 720x240 背景、48px 小花車、開花進度。
## 純繪製；狀態由 flower_parade_ui.gd 用 present() 送進來。
## 縮減動態：不做補間與搖擺，直接畫出目前進度；素材缺少時以程式繪製底圖。
const BG_PATH := "res://assets/life-art/festival-scenes/tianwei-flower-parade.webp"
const InventoryArt=preload("res://scripts/inventory_item_art.gd")
const CART_PATH := "res://assets/life-art/festival-scenes/tianwei-flower-cart.png"
const SIZE := Vector2(640, 176)
const FLOWER_COLORS := {
	"bluebell": Color("5b7fd1"),
	"orange_blossom": Color("f2a23a"),
	"chime_herb": Color("a58ad6"),
}

var reduced_motion := false
var stage := "idle"
var progress := 0.0
var flowers: Dictionary = {}
var needs: Dictionary = {}
var chosen := ""
var line := ""
var _shown := 0.0
var _beat := 0.0
var _bg: Texture2D
var _cart: Texture2D

func _init() -> void:
	custom_minimum_size = Vector2(0, SIZE.y)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if ResourceLoader.exists(BG_PATH):
		_bg = load(BG_PATH) as Texture2D
	if ResourceLoader.exists(CART_PATH):
		_cart = load(CART_PATH) as Texture2D
	set_process(false)

## state: stage, progress, flowers, needs, chosen, line.
func present(state: Dictionary) -> void:
	stage = str(state.get("stage", "idle"))
	var f: Variant = state.get("flowers", {})
	flowers = f if f is Dictionary else {}
	var n: Variant = state.get("needs", {})
	needs = n if n is Dictionary else {}
	chosen = str(state.get("chosen", ""))
	line = str(state.get("line", ""))
	var target := clampf(float(state.get("progress", 0.0)), 0.0, 1.0)
	if stage in ["arrived", "celebrated"]:
		target = 1.0
	if reduced_motion or target < _shown:
		_shown = target
	progress = target
	set_process(not reduced_motion and (stage == "rolling" or not is_equal_approx(_shown, progress)))
	queue_redraw()

func _process(delta: float) -> void:
	if reduced_motion:
		set_process(false)
		return
	_beat += delta
	_shown = move_toward(_shown, progress, delta * 0.25)
	if stage != "rolling" and is_equal_approx(_shown, progress):
		set_process(false)
	queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := SIZE.y
	if _bg != null:
		draw_texture_rect(_bg, Rect2(0, 0, w, h), false)
	else:
		_fallback(w, h)
	var x := w*lerpf(0.36,0.72,_shown)
	var bob := 0.0 if reduced_motion or stage != "rolling" else sin(_beat * 5.0) * 1.5
	_cart_draw(Vector2(x, h - 86.0 + bob))
	if stage == "rolling":
		_bloom_row(Vector2(24.0, h - 18.0), w - 48.0)
		_bar(Rect2(24.0, h - 6.0, w - 48.0, 3.0))

func _fallback(w: float, h: float) -> void:
	draw_rect(Rect2(0, 0, w, h), Color("dbeccb"))
	draw_rect(Rect2(0, h * 0.55, w, h * 0.45), Color("a9cf86"))
	draw_rect(Rect2(0, h - 44.0, w, 12.0), Color("d8c08b"))
	for i in 9:
		var fx := 30.0 + i * (w - 60.0) / 8.0
		var key: String = FLOWER_COLORS.keys()[i % 3]
		draw_circle(Vector2(fx, h * 0.62 + (i % 2) * 8.0), 5.0, FLOWER_COLORS[key])

func _cart_draw(at: Vector2) -> void:
	if _cart != null:
		draw_texture_rect(_cart, Rect2(at, Vector2(80, 80)), false)
	else:
		draw_rect(Rect2(at + Vector2(4, 22), Vector2(40, 16)), Color("8a5a36"))
		draw_circle(at + Vector2(12, 42), 6.0, Color("4b4231"))
		draw_circle(at + Vector2(36, 42), 6.0, Color("4b4231"))
	# 花車上的花：每種花依已放入的數量長出
	var index := 0
	for id: String in FLOWER_COLORS:
		var have := int(flowers.get(id, 0))
		if have <= 0:continue
		var bloom:=InventoryArt.icon(id)
		if bloom!=null:
			draw_texture_rect(bloom,Rect2(at+Vector2(22.0+index*15.0,29.0),Vector2(23,23)),false)
		index+=1

func _bloom_row(origin: Vector2, width: float) -> void:
	## 路邊的花隨進度一朵朵開。
	var count := 12
	var open := int(floor(_shown * count + 0.001))
	for i in count:
		var px := origin.x + width * (float(i) + 0.5) / count
		var key: String = FLOWER_COLORS.keys()[i % 3]
		draw_line(Vector2(px, origin.y + 8.0), Vector2(px, origin.y), Color("4f7f49"), 2.0)
		if i < open:
			var sway := 0.0 if reduced_motion else sin(_beat * 2.0 + i) * 1.0
			var flower:=InventoryArt.icon(key)
			if flower!=null:draw_texture_rect(flower,Rect2(Vector2(px+sway-6.0,origin.y-9.0),Vector2(12,12)),false)
		else:
			draw_circle(Vector2(px, origin.y - 1.0), 2.4, Color("86a875"))

func _bar(rect: Rect2) -> void:
	draw_rect(rect, Color(0.3, 0.26, 0.19, 0.35))
	draw_rect(Rect2(rect.position, Vector2(rect.size.x * _shown, rect.size.y)), Color("e48fa6"))
