extends Control
## 第 19 章「貓空與鶯歌・茶器旅行展」事件畫面：貓空傍晚／鶯歌工坊底圖、窯火兩盞、旅行中的茶杯、
## 倒茶時的蒸氣與蓋章。純繪製；狀態由 tea_travel_exhibit_ui.gd 用 present() 送進來，play_serve() 觸發動畫。
## 底圖 res://assets/life-art/festival-scenes/tea-travel-evening.webp／tea-travel-studio.webp 與茶杯
## res://assets/life-art/festival-scenes/tea-travel-cup.png 由主程式產生；檔案還沒有時改畫純色底與色塊（不會報錯）。
## 縮減動態：不畫蒸氣、不縮放印章，倒茶成功後直接停在蓋好章的樣子。
const EVENING_PATH := "res://assets/life-art/festival-scenes/tea-travel-evening.webp"
const STUDIO_PATH := "res://assets/life-art/festival-scenes/tea-travel-studio.webp"
const CUP_PATH := "res://assets/life-art/festival-scenes/tea-travel-cup.png"
const SIZE := Vector2(640, 140)
const ANIM := 1.8
const IslandType = preload("res://scripts/island_type.gd")
const STAMP_AT := 0.9
const SKY_MAOKONG := Color("2f3b34")
const SKY_YINGGE := Color("3b3029")
const JADE := Color("7fb59a")
const AMBER := Color("d9963a")
const FIRE_OFF := Color("5b5148")
const FIRE_ON := Color("f09a45")
const FIRE_READY := Color("9fd18a")
const STEAM := Color("f6efe0")
const STAMP := Color("b2453a")
const SHELF := Color("2a211b")

static var _textures := {}

static func texture(path: String) -> Texture2D:
	if not _textures.has(path):
		_textures[path] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _textures[path]

static func cup_color(id: String) -> Color:
	return JADE if id == "jade" else AMBER

var reduced_motion := false
var station := "start"
var joined := false
var firing := {"jade": -1, "amber": -1}
var cargo := {"jade": 0, "amber": 0}
var delivered := {"jade": 0, "amber": 0}
var served: Array = []
var _anim := -1.0
var _color := "jade"

func _init() -> void:
	custom_minimum_size = Vector2(0, SIZE.y)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	set_process(false)

## state: station, joined, firing{jade,amber}, cargo{jade,amber}, delivered{jade,amber}, served[].
func present(state: Dictionary) -> void:
	station = str(state.get("station", "start"))
	joined = bool(state.get("joined", false))
	firing = _pair(state.get("firing", {}), -1)
	cargo = _pair(state.get("cargo", {}), 0)
	delivered = _pair(state.get("delivered", {}), 0)
	var list: Variant = state.get("served", [])
	served = (list as Array).duplicate() if list is Array else []
	queue_redraw()

static func _pair(value: Variant, fallback: int) -> Dictionary:
	var out := {"jade": fallback, "amber": fallback}
	if value is Dictionary:
		for key in out:
			out[key] = int((value as Dictionary).get(key, fallback))
	return out

## 倒茶成功：蒸氣升起、印章落下；縮減動態時直接蓋好章。
func play_serve(color: String) -> void:
	_color = color if color in ["jade", "amber"] else "jade"
	if reduced_motion:
		_anim = ANIM
		set_process(false)
	else:
		_anim = 0.0
		set_process(true)
	queue_redraw()

func stamped() -> bool:
	return _anim >= 0.0 and (reduced_motion or _anim >= ANIM * STAMP_AT)

func _process(delta: float) -> void:
	_anim = minf(_anim + delta, ANIM)
	if _anim >= ANIM:
		set_process(false)
	queue_redraw()

func _draw() -> void:
	var area := Rect2(Vector2.ZERO, size)
	var yingge := station in ["kiln", "rack"]
	draw_rect(area, SKY_YINGGE if yingge else SKY_MAOKONG)
	var backdrop := texture(STUDIO_PATH if yingge else EVENING_PATH)
	if backdrop != null:
		draw_texture_rect_region(backdrop, area, _cover(backdrop.get_size(), area.size))
	if station in ["kiln","rack"] or (station=="table" and served.size()<2):
		var shelf := Rect2(0, size.y - 34.0, size.x, 34.0)
		draw_rect(shelf, Color(SHELF, 0.72))
	if station=="kiln":
		for i in 2:
			var id: String = ["jade", "amber"][i]
			var minutes: int = int(firing[id])
			var at := Vector2(34.0 + i * 46.0, size.y - 17.0)
			var glow := FIRE_OFF if minutes < 0 else (FIRE_READY if minutes == 0 else FIRE_ON)
			draw_circle(at, 11.0, Color("1c1612"))
			draw_circle(at, 8.0, glow)
			draw_arc(at, 11.0, 0.0, TAU, 20, cup_color(id), 2.0)
	elif station=="rack":
		_cups(Vector2(size.x*0.40,size.y-17.0),cargo)
	elif station=="table" and served.size()<2:
		_cups(Vector2(size.x*0.68,size.y-17.0),delivered)
	if station=="table":
		_served_marks()
	if _anim >= 0.0:
		_pour()

func _cups(origin: Vector2, counts: Dictionary) -> void:
	var x := origin.x
	for id in ["jade", "amber"]:
		for _n in mini(int(counts.get(id, 0)), 3):
			_cup(Vector2(x, origin.y), cup_color(id), 26.0)
			x += 22.0

func _cup(center: Vector2, tint: Color, extent: float) -> void:
	var cup := texture(CUP_PATH)
	if cup != null:
		draw_texture_rect(cup, Rect2(center - Vector2(extent, extent) * 0.5, Vector2(extent, extent)), false, tint)
		return
	var body := Rect2(center + Vector2(-extent * 0.4, -extent * 0.3), Vector2(extent * 0.8, extent * 0.6))
	draw_rect(body, tint)
	draw_rect(body, Color("1c1612"), false, 1.5)
	draw_arc(center + Vector2(extent * 0.4, 0.0), extent * 0.18, -PI / 2.0, PI / 2.0, 8, Color("1c1612"), 1.5)

## 已招待的來客：右下角一枚小印。
func _served_marks() -> void:
	for i in served.size():
		var at := Vector2(size.x - 24.0 - i * 24.0, size.y - 17.0)
		draw_circle(at, 9.0, Color(STAMP, 0.85))
		draw_circle(at, 5.0, Color("f6efe0"))

func _pour() -> void:
	var tint := cup_color(_color)
	var center := Vector2(size.x * 0.38, size.y * 0.78)
	if not reduced_motion and _anim < ANIM:
		var t := _anim / ANIM
		if t < 0.42:
			var length := minf(1.0,t*6.0)
			var tail := Vector2(center.x + 11.0, center.y - 43.0)
			var lip := Vector2(center.x,center.y - 8.0)
			var edge := tail.lerp(lip,length)
			draw_line(tail,edge,Color("ad6135"),4.0)
			draw_line(tail-Vector2(1,0),edge-Vector2(1,0),Color("efad62"),1.0)
			if length>=1.0:
				draw_line(lip-Vector2(6,0),lip+Vector2(6,0),Color("efad62"),1.0)
		for w in 3:
			var points := PackedVector2Array()
			var fade := clampf(1.0 - t, 0.0, 1.0) * 0.7
			for k in 9:
				var rise := float(k) / 8.0
				var y := center.y - 8.0 - rise * 52.0 * minf(1.0, t * 2.0 + 0.2)
				var x := center.x + (w - 1) * 16.0 + sin(rise * 5.0 + t * 7.0 + w * 1.7) * (3.0 + rise * 5.0)
				points.append(Vector2(x, y))
			draw_polyline(points, Color(STEAM, fade), 3.0, true)
	_cup(center + Vector2(0.0, 6.0), tint, 34.0)
	if stamped():
		var grow := 1.0
		if not reduced_motion:
			var p := clampf((_anim / ANIM - STAMP_AT) / (1.0 - STAMP_AT), 0.0, 1.0)
			grow = lerpf(1.7, 1.0, p)
		var spot := Vector2(size.x * 0.5 + 54.0, size.y * 0.42)
		draw_set_transform(spot, -0.2, Vector2.ONE * grow)
		draw_rect(Rect2(Vector2(-17, -17), Vector2(34, 34)), STAMP, false, 3.0)
		draw_rect(Rect2(Vector2(-12, -12), Vector2(24, 24)), STAMP, false, 1.5)
		draw_string(IslandType.heading(),Vector2(-13,5),"鶯歌",HORIZONTAL_ALIGNMENT_CENTER,26.0,13,STAMP)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## 把底圖裁成與畫面同比例（置中、cover）。
static func _cover(source: Vector2, target: Vector2) -> Rect2:
	if source.x <= 0.0 or source.y <= 0.0 or target.x <= 0.0 or target.y <= 0.0:
		return Rect2(Vector2.ZERO, source)
	var want := target.x / target.y
	var have := source.x / source.y
	if have > want:
		var w := source.y * want
		return Rect2((source.x - w) * 0.5, 0.0, w, source.y)
	var h := source.x / want
	return Rect2(0.0, (source.y - h) * 0.5, source.x, h)
