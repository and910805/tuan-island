extends Control
## Client-side presentation of the server's progress around the race course.

const RIVER := preload("res://assets/life-art/festival-scenes/yilan-race-river.png")
const BOAT := preload("res://assets/life-art/festival-scenes/yilan-dragon-boat.png")
const CHARACTERS := preload("res://assets/life-art/characters.png")
const OAR := preload("res://assets/ui-inventory/achao-oar.png")
const CREW_COLUMNS := [0, 3, 4, 5]

var reduced_motion := false
var _progress := 0.0
var _target := 0.0
var _wake := 0.0
var _paddlers := 0
var _drummer := false
var _drum_lift := 0.0
var _far_oars := false
var _motion: Tween
var _drum_motion: Tween

func _ready() -> void:
	custom_minimum_size = Vector2(300, 154)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func set_crew(paddlers: int, drummer: bool) -> void:
	var seats := clampi(paddlers, 0, 8)
	if seats == _paddlers and drummer == _drummer:
		return
	_paddlers = seats
	_drummer = drummer
	queue_redraw()

func show_drumbeat() -> void:
	if reduced_motion or not _drummer or not is_inside_tree():
		return
	if _drum_motion != null and _drum_motion.is_valid():
		_drum_motion.kill()
	_drum_motion = create_tween()
	_drum_motion.tween_method(func(value: float) -> void:
		_drum_lift = value
		queue_redraw(), 1.0, 0.0, 0.18)

func present(fraction: float, stroke_strength: float = 0.0, side := "") -> void:
	var target := clampf(fraction, 0.0, 1.0)
	if not reduced_motion and is_equal_approx(target, _target) and stroke_strength <= 0.0:
		return
	_target = target
	if not side.is_empty():
		_far_oars = side == "left"
	if _motion != null and _motion.is_valid():
		_motion.kill()
	if reduced_motion or not is_inside_tree() or target < _progress:
		_update_frame(target, 0.0)
		return
	var from := _progress
	var splash := clampf(stroke_strength, 0.0, 1.0)
	_motion = create_tween()
	_motion.tween_method(func(blend: float) -> void:
		_update_frame(lerpf(from, target, ease(blend, 0.65)), splash * (1.0 - blend)),
		0.0, 1.0, 0.38)

func _update_frame(progress: float, wake: float) -> void:
	_progress = progress
	_wake = wake
	queue_redraw()

func _draw() -> void:
	draw_texture_rect(RIVER, Rect2(Vector2.ZERO, size), false)
	var boat_width := minf(float(BOAT.get_width()) * 1.15, size.x * 0.31)
	var boat_size := Vector2(boat_width, boat_width * float(BOAT.get_height()) / float(BOAT.get_width()))
	var across := 1.0 - absf(_progress * 2.0 - 1.0)
	var center := Vector2(
		lerpf(boat_width * 0.54, size.x - boat_width * 0.54, across),
		size.y * lerpf(0.78, 0.61, smoothstep(0.44, 0.56, _progress)))
	var direction := -1.0 if _progress >= 0.5 else 1.0
	if _wake > 0.0:
		var stern := center - Vector2(direction * boat_width * 0.40, -boat_size.y * 0.28)
		for row: int in range(3):
			var at := (stern + Vector2(-direction * float(row) * 8.0, float(row) * 3.0)).round()
			draw_line(at, at - Vector2(direction * (12.0 + _wake * 18.0), 0),
				Color(0.77, 0.96, 0.96, _wake * 0.54), 1.0)
	draw_set_transform(center.round(), 0.0, Vector2(direction, 1.0))
	if _far_oars:
		_draw_paddles(boat_size, true)
	draw_texture_rect(BOAT, Rect2(boat_size * -0.5, boat_size), false)
	_draw_people(boat_size)
	if not _far_oars:
		_draw_paddles(boat_size, false)
	draw_set_transform(Vector2.ZERO)

func _seat_x(boat_width: float, seat: int) -> float:
	var position := float(seat + 1) / float(_paddlers + 1)
	return lerpf(-boat_width * 0.37, boat_width * 0.29, position)

func _draw_people(boat_size: Vector2) -> void:
	var torso_width := clampf(boat_size.x * 0.19, 14.0, 32.0)
	var torso_size := Vector2(torso_width, torso_width * (34.0 / 48.0))
	var deck_y := boat_size.y * 0.08
	for seat: int in range(_paddlers):
		var lean := (-2.0 if _far_oars else 2.0) * _wake if not reduced_motion else 0.0
		var at := Vector2(_seat_x(boat_size.x, seat) + lean, deck_y).round()
		var column: int = CREW_COLUMNS[seat % CREW_COLUMNS.size()]
		draw_texture_rect_region(CHARACTERS, Rect2(at - Vector2(torso_width * 0.5, torso_size.y), torso_size),
			Rect2(column * 48, 96, 48, 34))
	if _drummer:
		var drum_nod := 0.0 if reduced_motion else _drum_lift * 2.0
		var at := Vector2(boat_size.x * 0.27, deck_y - drum_nod).round()
		draw_texture_rect_region(CHARACTERS, Rect2(at - Vector2(torso_width * 0.5, torso_size.y), torso_size),
			Rect2(5 * 48, 96, 48, 34))

func _draw_paddles(boat_size: Vector2, far: bool) -> void:
	var oar_size := minf(boat_size.x * 0.125, 24.0)
	var reach := boat_size.y * (0.14 + _wake * 0.28)
	var row_y := -reach if far else reach
	var tint := Color("d3c3a4") if far else Color.WHITE
	for seat: int in range(_paddlers):
		var at := Vector2(_seat_x(boat_size.x, seat) - oar_size * 0.62 - _wake * 2.0, row_y - oar_size * 0.42).round()
		draw_texture_rect(OAR, Rect2(at, Vector2.ONE * oar_size), false, tint)
