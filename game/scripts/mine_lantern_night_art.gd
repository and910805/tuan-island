extends Control
## 金瓜石「礦燈之夜」事件畫面：夜景底圖＋軌道、三盞會長大的燈、兩個岔路標記、會前進的小推車。
## 純繪製；狀態由 mine_lantern_night_ui.gd 用 present() 送進來。
## 夜景 res://assets/life-art/festival-scenes/jinguashi-rail-night.webp 由主程式產生；
## 檔案還沒有時改畫純色夜空（不會報錯），只讀取、不重新編碼或寫檔。
## 縮減動態：燈直接是最終大小、推車直接在目前進度、不呼吸。
const PREVIEW_PATH := "res://assets/life-art/festival-scenes/jinguashi-rail-night.webp"
const SIZE := Vector2(640, 140)
const SKY := Color("1b2430")
const SKY_LOW := Color("34414a")
const HILL := Color("2b3a36")
const RAIL := Color("b9a98a")
const SLEEPER := Color("6b5a43")
const LAMP := Color("ffd98a")
const LAMP_OFF := Color("6f7b82")
const CART := Color("8a5a3a")
const CART_DARK := Color("4b3324")
const MARK := Color("f3d47a")
const PLATFORM := Color("7b6d56")
const LAMP_X := [0.2, 0.5, 0.8]
const SWITCH_X := [0.35, 0.65]
const TRACK_L := 36.0
const TRACK_R_MARGIN := 64.0

static var _preview: Texture2D
static var _preview_checked := false

var reduced_motion := false
var lamps: Array = [false, false, false]
var switches: Array = ["", ""]
var targets: Array = ["left", "right"]
var stage := "idle"
var joined := false
var progress := 0.0
var focus := "board"
var _shown := 0.0
var _grow: Array = [0.0, 0.0, 0.0]
var _beat := 0.0

static func preview() -> Texture2D:
	if not _preview_checked:
		_preview_checked = true
		if ResourceLoader.exists(PREVIEW_PATH):
			_preview = load(PREVIEW_PATH) as Texture2D
	return _preview

func _init() -> void:
	custom_minimum_size = Vector2(0, SIZE.y)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	set_process(false)

## state: lamps, switches, targets, stage, joined, progress, focus.
func present(state: Dictionary) -> void:
	lamps = _bools(state.get("lamps", []), 3)
	switches = _sides(state.get("switches", []))
	targets = _sides(state.get("targets", []))
	stage = str(state.get("stage", "idle"))
	joined = bool(state.get("joined", false))
	progress = clampf(float(state.get("progress", 0.0)), 0.0, 1.0)
	focus = str(state.get("focus", "board"))
	if stage in ["idle", "preparing", "ready"]:
		progress = 0.0
	elif stage in ["arrived", "unloaded"]:
		progress = 1.0
	if reduced_motion:
		_shown = progress
		for i in 3:
			_grow[i] = 1.0 if lamps[i] else 0.0
	_update_processing()
	queue_redraw()

static func _bools(value: Variant, n: int) -> Array:
	var out: Array = []
	for i in n:
		out.append(value is Array and i < (value as Array).size() and bool(value[i]))
	return out

static func _sides(value: Variant) -> Array:
	var out: Array = ["", ""]
	if value is Array:
		for i in mini(2, (value as Array).size()):
			var v := str(value[i])
			out[i] = v if v in ["left", "right"] else ""
	return out

func _busy() -> bool:
	if absf(_shown - progress) > 0.002:
		return true
	for i in 3:
		if absf(float(_grow[i]) - (1.0 if lamps[i] else 0.0)) > 0.01:
			return true
	return joined and stage in ["ready", "rolling", "arrived"]

func _update_processing() -> void:
	set_process(not reduced_motion and _busy())

func _process(delta: float) -> void:
	if reduced_motion:
		set_process(false)
		return
	_beat += delta
	_shown = move_toward(_shown, progress, delta * 0.35)
	for i in 3:
		_grow[i] = move_toward(float(_grow[i]), 1.0 if lamps[i] else 0.0, delta * 2.5)
	queue_redraw()
	_update_processing()

func _track_y() -> float:
	return size.y - 30.0

func _draw() -> void:
	var w := size.x
	var h := size.y
	var art := preview()
	if art != null:
		if stage == "unloaded":
			var source:=Vector2(art.get_size())
			var crop_h:=minf(source.y,source.x*h/maxf(w,1.0))
			var crop:=Rect2(0.0,(source.y-crop_h)*0.6,source.x,crop_h)
			draw_texture_rect_region(art,Rect2(Vector2.ZERO,size),crop)
			return
		draw_texture_rect(art, Rect2(Vector2.ZERO, size), false, Color(0.85, 0.88, 0.95))
	else:
		draw_rect(Rect2(0, 0, w, h * 0.55), SKY)
		draw_rect(Rect2(0, h * 0.55, w, h * 0.45), SKY_LOW)
		draw_colored_polygon(PackedVector2Array([Vector2(0, h * 0.7), Vector2(w * 0.25, h * 0.4),
			Vector2(w * 0.55, h * 0.65), Vector2(w * 0.8, h * 0.35), Vector2(w, h * 0.6), Vector2(w, h), Vector2(0, h)]), HILL)
	_draw_track(w)
	for i in 3:
		_draw_lamp(i, w)
	for i in 2:
		_draw_switch(i, w)
	_draw_cart(w)

func _x_end(w: float) -> float:
	return w - TRACK_R_MARGIN

func _draw_track(w: float) -> void:
	var y := _track_y()
	var x2 := _x_end(w)
	var x := TRACK_L
	while x < x2:
		draw_rect(Rect2(x, y + 3, 4, 6), SLEEPER)
		x += 12.0
	draw_line(Vector2(TRACK_L, y), Vector2(x2, y), RAIL, 2.0)
	draw_line(Vector2(TRACK_L, y + 4), Vector2(x2, y + 4), RAIL, 2.0)
	# 起點告示板與終點月台
	draw_rect(Rect2(TRACK_L - 22, y - 16, 14, 18), Color(PLATFORM, 0.95))
	draw_rect(Rect2(TRACK_L - 19, y - 12, 8, 5), Color(MARK, 0.9))
	draw_rect(Rect2(x2 + 6, y - 4, 48, 14), PLATFORM)
	draw_rect(Rect2(x2 + 6, y - 6, 48, 3), Color(MARK, 0.7))
	if focus == "platform":
		draw_rect(Rect2(x2 + 3, y - 9, 54, 22), Color(MARK, 0.8), false, 1.5)
	if focus == "board":
		draw_rect(Rect2(TRACK_L - 26, y - 20, 22, 26), Color(MARK, 0.8), false, 1.5)

func _draw_lamp(i: int, w: float) -> void:
	var x := roundf(w * float(LAMP_X[i]))
	var top := 16.0
	var base := _track_y() - 22.0
	var g: float = float(_grow[i])
	draw_line(Vector2(x, top), Vector2(x, base - 8.0), Color(RAIL, 0.6), 1.0)
	var center := Vector2(x, base - 8.0)
	var pulse := 0.0 if reduced_motion else 0.06 * sin(_beat * 2.0 + i)
	var radius := 4.0 + 6.0 * g
	if g > 0.0:
		for ring in 3:
			draw_circle(center, radius + 5.0 + ring * 7.0 * g, Color(LAMP.r, LAMP.g, LAMP.b, (0.16 + pulse) * g))
	draw_circle(center, radius, Color(LAMP_OFF.lerp(LAMP, g), 1.0))
	draw_arc(center, radius + 1.0, 0.0, TAU, 20, Color(0, 0, 0, 0.4), 1.0)
	if focus == "lamp%d" % i:
		draw_rect(Rect2(x - 18, center.y - 18, 36, 36), Color(MARK, 0.8), false, 1.5)
	draw_string(ThemeDB.fallback_font, Vector2(x - 3, top - 4), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.8))

## 岔路：目標箭頭（空心）在上，目前設定（實心）在下；形狀本身就分得出左右。
func _draw_switch(i: int, w: float) -> void:
	var x := roundf(w * float(SWITCH_X[i]))
	var y := _track_y() - 40.0
	if focus == "switch%d" % i:
		draw_rect(Rect2(x - 22, y - 12, 44, 62), Color(MARK, 0.8), false, 1.5)
	if joined:
		_arrow(Vector2(x, y), str(targets[i]), Color(MARK, 0.9), false)
	var cur := str(switches[i])
	if cur != "":
		var ok := cur == str(targets[i])
		_arrow(Vector2(x, y + 22.0), cur, Color("8fd19e") if ok else Color("e0e0e0"), true)
	else:
		draw_circle(Vector2(x, y + 22.0), 3.0, Color(LAMP_OFF, 0.8))
	draw_line(Vector2(x, y + 32.0), Vector2(x, _track_y() - 2.0), Color(RAIL, 0.6), 1.0)

func _arrow(c: Vector2, side: String, col: Color, filled: bool) -> void:
	var d := -1.0 if side == "left" else 1.0
	var pts := PackedVector2Array([c + Vector2(9.0 * d, 0), c + Vector2(-5.0 * d, -7), c + Vector2(-5.0 * d, 7)])
	if filled:
		draw_colored_polygon(pts, col)
	else:
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]), col, 1.5)

func _draw_cart(w: float) -> void:
	var x := lerpf(TRACK_L + 8.0, _x_end(w) - 22.0, _shown)
	var y := _track_y() - 12.0
	var bob := 0.0 if reduced_motion or stage != "rolling" else sin(_beat * 14.0)
	draw_rect(Rect2(x, y + bob, 22, 9), CART)
	draw_rect(Rect2(x, y + bob, 22, 2), CART_DARK)
	draw_rect(Rect2(x + 3, y - 3 + bob, 6, 3), Color(LAMP, 0.9))
	draw_circle(Vector2(x + 5, y + 11), 3.0, CART_DARK)
	draw_circle(Vector2(x + 17, y + 11), 3.0, CART_DARK)
