extends Control
## 岸景插畫與岸上石滬模型。潮位由活動狀態驅動。
const PREVIEW_PATH := "res://assets/life-art/festival-scenes/jibei-weir-shore.webp"
const SIZE := Vector2(640, 140)
const HIGH_PATH := "res://assets/life-art/festival-scenes/jibei-weir-high-tide.webp"
const MODEL := preload("res://assets/life-art/festival-scenes/jibei-weir-study-model.png")
const INK := Color("303e32")
const RAIN := Color("e8f1f4")
const LOW_TIDE := 0.12
const HIGH_TIDE := 0.9
const RISE_SECONDS := 5.0

static var _preview: Texture2D
static var _preview_checked := false
static var _high_preview: Texture2D

var reduced_motion := false
var stations: Array = ["", "", ""]
var stage := "idle"
var joined := false
var high := false
var raining := false
var model := false
var focus := ""          ## 目前站（"field0".."field2" 只亮那一條路線）
var _prev_stage := ""
var _rise := 1.0         ## 0..1：看潮動畫進度

static func preview() -> Texture2D:
	if not _preview_checked:
		_preview_checked = true
		if ResourceLoader.exists(PREVIEW_PATH):
			_preview = load(PREVIEW_PATH) as Texture2D
		if ResourceLoader.exists(HIGH_PATH):
			_high_preview = load(HIGH_PATH) as Texture2D
	return _preview

func _init() -> void:
	custom_minimum_size = Vector2(0, SIZE.y)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	set_process(false)

## state: stations, stage, joined, high, raining, model, focus.
func present(state: Dictionary) -> void:
	stations = _three(state.get("stations", []))
	stage = str(state.get("stage", "idle"))
	joined = bool(state.get("joined", false))
	high = bool(state.get("high", false))
	raining = bool(state.get("raining", false))
	model = bool(state.get("model", false))
	focus = str(state.get("focus", ""))
	if stage == "watched" and _prev_stage != "watched":
		_rise = 1.0 if reduced_motion else 0.0
	elif stage != "watched":
		_rise = 1.0
	_prev_stage = stage
	set_process(not reduced_motion and stage == "watched" and _rise < 1.0)
	queue_redraw()

static func _three(value: Variant) -> Array:
	var out: Array = ["", "", ""]
	if value is Array:
		for i in mini(3, (value as Array).size()):
			var t := str(value[i])
			out[i] = t if t in ["field", "model"] else ""
	return out

func _process(delta: float) -> void:
	if reduced_motion:
		_rise = 1.0
		set_process(false)
		queue_redraw()
		return
	_rise = minf(1.0, _rise + delta / RISE_SECONDS)
	if _rise >= 1.0:
		set_process(false)
	queue_redraw()

## 0..1 的潮位：看完潮後從低升到高，其餘時候照現在的潮況。
func tide_level() -> float:
	if stage == "watched":
		return lerpf(LOW_TIDE, HIGH_TIDE, _rise)
	return HIGH_TIDE if high else LOW_TIDE

func _draw() -> void:
	if size.x <= 1.0 or size.y <= 1.0:
		return
	var frame := Rect2(Vector2.ZERO, size)
	var art := preview()
	if art != null:
		var source := art.get_size()
		var scale_to_fill := maxf(size.x / source.x, size.y / source.y)
		var visible_size := size / scale_to_fill
		var crop := Rect2((source - visible_size) * 0.5, visible_size)
		draw_texture_rect_region(art, frame, crop)
		var blend := inverse_lerp(LOW_TIDE, HIGH_TIDE, tide_level())
		if _high_preview != null and blend > 0.0:
			draw_texture_rect_region(_high_preview, frame, crop, Color(1.0, 1.0, 1.0, blend))
	if raining and stage != "watched":
		for k in 18:
			var x := 5.0 + fmod(31.0 + k * 37.0, size.x - 5.0) if size.x > 5.0 else size.x
			var y := fmod(7.0 + k * 23.0, size.y - 9.0) if size.y > 9.0 else 0.0
			draw_line(Vector2(x, y), Vector2(x - 4.0, y + 8.0), Color(RAIN, 0.42), 1.0)
	if focus == "model" and stage != "watched":
		var edge := minf(size.y - 16.0, 128.0)
		if edge > 0.0:
			var card := Rect2(size.x - edge - 8.0, 8.0, edge, edge)
			draw_rect(card, Color(INK, 0.89))
			draw_texture_rect(MODEL, card.grow(-4.0), false)
	draw_rect(frame.grow(-0.5), Color(INK, 0.8), false, 1.0)
