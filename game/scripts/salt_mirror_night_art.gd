extends Control
## 北門「鹽田鏡夜」事件畫面：夜空、三座鹽池（水位格、◆目標標記）、對準後池面映出柔和燈光。
## 純繪製；狀態由 salt_mirror_night_ui.gd 用 present() 送進來。
## 預覽圖 res://assets/life-art/festival-scenes/beimen-mirror-night.webp 由主程式產生；
## 檔案還沒有時改畫純色夜空（不會報錯）。原圖只讀取、不在這裡重新編碼或寫檔。
## 縮減動態：燈光不呼吸，直接畫出目前階段的最終亮度。
const PREVIEW_PATH := "res://assets/life-art/festival-scenes/beimen-mirror-night.webp"
const SIZE := Vector2(640, 132)
const LEVEL_MAX := 4
const SKY := Color("1d2a3a")
const SKY_LOW := Color("33485a")
const BANK := Color("6b5f48")
const WATER := Color("4f7f95")
const WATER_DEEP := Color("2f5568")
const EMPTY := Color("22384a")
const TARGET := Color("f3d47a")
const LAMP := Color("ffd98a")
const MARK_OFF := Color("b9c6cc")

static var _preview: Texture2D
static var _preview_checked := false

var reduced_motion := false
var levels: Array = [0, 0, 0]
var targets: Array = [0, 0, 0]
var stage := "idle"
var joined := false
var model := false
var focus := -1          ## 戶外站位：只高亮那一座池（-1 = 全部）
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

## state: levels, targets, stage, joined, focus.
func present(state: Dictionary) -> void:
	levels = _three(state.get("levels", []))
	targets = _three(state.get("targets", []))
	stage = str(state.get("stage", "idle"))
	joined = bool(state.get("joined", false))
	model = bool(state.get("model", false))
	focus = int(state.get("focus", -1))
	set_process(not reduced_motion and joined and stage in ["ready", "watched"])
	queue_redraw()

static func _three(value: Variant) -> Array:
	var out: Array = [0, 0, 0]
	if value is Array:
		for i in mini(3, (value as Array).size()):
			out[i] = clampi(int(value[i]), 0, LEVEL_MAX)
	return out

func aligned(i: int) -> bool:
	return joined and int(levels[i]) == int(targets[i])

func _process(delta: float) -> void:
	if reduced_motion:
		set_process(false)
		return
	_beat += delta
	queue_redraw()

func _glow_strength() -> float:
	var base := 0.55 if stage in ["ready", "watched"] else 0.22
	if reduced_motion or stage not in ["ready", "watched"]:
		return base
	return base + 0.12 * sin(_beat * 1.6)

func _draw() -> void:
	var w := size.x
	var h := size.y
	var art := preview()
	if art != null and not model and stage == "watched":
		var art_size := art.get_size()
		var view_height := minf(art_size.y, art_size.x * h / maxf(w, 1.0))
		var crop := Rect2(0.0, (art_size.y - view_height) * 0.7, art_size.x, view_height)
		var brightness := 1.0 if reduced_motion else 0.96 + 0.04 * sin(_beat * 1.1)
		draw_texture_rect_region(art, Rect2(Vector2.ZERO, size), crop, Color(brightness, brightness, 1.0))
		var bank_y := h * (114.0 - crop.position.y) / crop.size.y
		for fraction in [0.048,0.506,0.957]:
			var x := roundf(w * float(fraction))
			for ripple in 7:
				var y := roundf(bank_y + 6.0 + ripple * 4.0)
				if y >= h - 2.0:break
				var sway := 0.0 if reduced_motion else sin(_beat * 2.2 + ripple)
				var half_width := roundf(2.0 + ripple * 0.85 + sway)
				var alpha := 0.54 - ripple * 0.06
				draw_line(Vector2(x-half_width,y),Vector2(x+half_width,y),Color(LAMP,alpha),2.0)
		return
	if art != null and not model:
		draw_texture_rect(art, Rect2(Vector2.ZERO, size), false, Color(0.7, 0.75, 0.85, 1.0))
	else:
		draw_rect(Rect2(0, 0, w, h * 0.5), SKY)
		draw_rect(Rect2(0, h * 0.5, w, h * 0.5), SKY_LOW)
	draw_rect(Rect2(0, h - 10, w, 10), BANK)
	var pool_w := minf(150.0, (w - 80.0) / 3.0)
	var pool_h := h - 34.0
	var gap := (w - pool_w * 3.0) / 4.0
	for i in 3:
		var x := gap + i * (pool_w + gap)
		var rect := Rect2(x, 14, pool_w, pool_h)
		var dim := focus >= 0 and focus != i
		_draw_pool(i, rect, dim)

func _draw_pool(i: int, rect: Rect2, dim: bool) -> void:
	var fade := 0.45 if dim else 1.0
	draw_rect(rect.grow(3), BANK)
	draw_rect(rect, EMPTY)
	var cell_h := rect.size.y / float(LEVEL_MAX)
	var level := int(levels[i])
	for k in level:
		var r := Rect2(rect.position.x, rect.end.y - cell_h * (k + 1), rect.size.x, cell_h)
		var c := WATER if k == level - 1 else WATER_DEEP
		draw_rect(r.grow(-1), Color(c.r, c.g, c.b, fade))
	# 水位格線
	for k in range(1, LEVEL_MAX):
		var y := rect.end.y - cell_h * k
		draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), Color(1, 1, 1, 0.12 * fade), 1.0)
	# ◆ 目標標記（左右各一枚，不靠顏色也看得出位置）
	if joined:
		var ty := clampf(rect.end.y - cell_h * int(targets[i]), rect.position.y + 4.0, rect.end.y - 4.0)
		var col := Color(TARGET.r, TARGET.g, TARGET.b, fade)
		for side in [-1.0, 1.0]:
			var px: float = rect.position.x - 6.0 if side < 0.0 else rect.end.x + 6.0
			draw_colored_polygon(PackedVector2Array([
				Vector2(px, ty - 5), Vector2(px + 5, ty), Vector2(px, ty + 5), Vector2(px - 5, ty)]), col)
		draw_dashed_line(Vector2(rect.position.x, ty), Vector2(rect.end.x, ty), col, 1.0, 5.0)
	# 對準後：池面映出燈光（柔和暈光＋燈影，夜裡看鏡夜時更亮）
	if aligned(i):
		var a := _glow_strength() * fade
		var center := Vector2(rect.get_center().x, rect.position.y + rect.size.y * 0.35)
		for ring in 4:
			var radius := 10.0 + ring * 9.0
			draw_circle(center, radius, Color(LAMP.r, LAMP.g, LAMP.b, a * 0.16))
		draw_circle(center, 5.0, Color(LAMP.r, LAMP.g, LAMP.b, minf(1.0, a + 0.3)))
		draw_rect(Rect2(center.x - 1.0, center.y + 6.0, 2.0, rect.size.y * 0.3), Color(LAMP.r, LAMP.g, LAMP.b, a * 0.5))
	# 池號
	draw_string(ThemeDB.fallback_font, Vector2(rect.position.x + 4, rect.position.y - 3 + 0), str(i + 1),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(MARK_OFF.r, MARK_OFF.g, MARK_OFF.b, fade))
