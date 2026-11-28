@static_unload
extends RefCounted
## World-space public mural gallery near the bulletin board (world point 41.7, 29.8).
##
## draw(canvas, at, exhibit):
##   at = world-point screen vector minus half WIDTH (top-left corner of the 56×64 sprite).
##   exhibit is the public projection with subjects and guest names.
##
## Public helpers:
##   WIDTH  = 56   (px)
##   HEIGHT = 64   (px)
##   ANCHOR = Vector2(WIDTH/2, HEIGHT)   offset from top-left to world-foot
##
## Rendering is pure: no state mutated, no nodes created.  Textures are cached by
## texture ID per process lifetime (static var, freed with @static_unload).

const Bobo = preload("res://scripts/bobo_art.gd")
const Xinghe = preload("res://scripts/lanyang_life_art.gd")
const Tea = preload("res://scripts/tea_resident_art.gd")
const People = preload("res://scripts/character_sprite_art.gd")
const ThemeArt = preload("res://scripts/life_ui_theme.gd")

const WIDTH  := 56
const HEIGHT := 64
## World-foot offset from top-left; pass (screen_world_pos - ANCHOR) as `at`.
const ANCHOR := Vector2(WIDTH * 0.5, HEIGHT)

# Palette — matching the town wood/warm-cream vocabulary.
const _SHADOW     := Color(0.18, 0.13, 0.08, 0.28)
const _WOOD_DARK  := Color("4a3020")
const _WOOD       := Color("8a6a3e")
const _WOOD_LIGHT := Color("c79a5e")
const _POST       := Color("5a3d24")
const _POST_LIGHT := Color("8a6a3e")
const _CANVAS_BG  := Color("f5edd4")   # stretched linen
const _CANVAS_RIM := Color("b89b6a")   # wooden stretcher bar edge
const _FRAME_DARK := Color("3d2510")
const _PAINT_LINE := Color("c8b88a")   # subtle horizontal grain on blank area
const _STAMP_INK  := Color("3d5a2a")   # green ink stamp
const _STAMP_RIM  := Color("2a3d1a")
const _LABEL_BG   := Color("2b1f10")
const _LABEL_FG   := Color("f0d890")
const _NAIL       := Color("9a8464")

static var _portrait_cache: Dictionary = {}

# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

## Render the mural at top-left `at`.  Pure; no side-effects beyond the cache.
static func draw(canvas: CanvasItem, at: Vector2, exhibit: Dictionary) -> void:
	var subjects: Array = exhibit.get("subjects", [])
	var contributions: int = mini(exhibit.get("names", []).size(), 6)
	_draw_mural(canvas, at.round(), subjects, contributions)

# ---------------------------------------------------------------------------
# Internal drawing — all coordinates relative to the sprite's top-left (0,0).
# ---------------------------------------------------------------------------

static func _px(canvas: CanvasItem, at:Vector2, x: int, y: int, w: int, h: int, c: Color) -> void:
	canvas.draw_rect(Rect2(at+Vector2(x,y),Vector2(w,h)), c)

static func _draw_mural(canvas: CanvasItem, at:Vector2, subjects: Array, contributions: int) -> void:
	# --- ground shadow ---
	_px(canvas, at, 4, 60, 48, 4, _SHADOW)

	# --- two vertical wooden support posts ---
	for px: int in [5, 46]:
		_px(canvas, at, px,     12, 3, 50, _POST)
		_px(canvas, at, px + 1, 12, 1, 50, _POST_LIGHT)

	# --- horizontal cross-brace behind canvas ---
	_px(canvas, at, 4, 46, 48, 4, _WOOD_DARK)
	_px(canvas, at, 4, 47, 48, 2, _WOOD)
	_px(canvas, at, 4, 47, 48, 1, _WOOD_LIGHT)

	# --- lower support ledge ---
	_px(canvas, at, 4, 50, 48, 3, _WOOD_DARK)
	_px(canvas, at, 5, 51, 46, 1, _WOOD_LIGHT)
	# peg details
	for px: int in [12, 28, 44]:
		_px(canvas, at, px, 51, 1, 2, _POST)

	# --- stretched canvas surface (linen) ---
	# Outer stretcher bar frame
	_px(canvas, at, 7, 10, 42, 38, _FRAME_DARK)
	_px(canvas, at, 8, 11, 40, 36, _CANVAS_RIM)
	# Inner linen
	_px(canvas, at, 9, 12, 38, 34, _CANVAS_BG)
	# Subtle horizontal grain stripes
	for gy: int in [16, 20, 24, 28, 32, 36, 40]:
		_px(canvas, at, 9, gy, 38, 1, _PAINT_LINE)
	# Two nails at the top corners holding canvas to wall
	_px(canvas, at, 9, 11, 2, 2, _NAIL)
	_px(canvas, at, 46, 11, 2, 2, _NAIL)

	# --- divider line between portrait area and visitor/blank area ---
	# Left 3/4 = three resident portraits, right 1/4 = visitor blank canvas
	var divider_x: int = 9 + 28   # 28 px wide portrait section, 10 px blank section
	_px(canvas, at, divider_x, 13, 1, 31, _CANVAS_RIM)

	# --- title label strip at top of canvas ---
	_px(canvas, at, 9, 12, 38, 5, _LABEL_BG)
	_px(canvas, at, 10, 13, 36, 3, Color("1e1510"))
	# Small decorative glyphs — three abstract strokes suggesting 公告壁畫
	for gi: int in 3:
		var gx: int = 13 + gi * 10
		_px(canvas, at, gx,     13, 5, 1, _LABEL_FG)
		_px(canvas, at, gx + 2, 13, 1, 3, _LABEL_FG)
		_px(canvas, at, gx,     15, 5, 1, _LABEL_FG)

	# --- three resident portrait slots (left 28 px of canvas body, y 17..43) ---
	var portrait_ids: Array = []
	for s in subjects:
		if typeof(s) == TYPE_STRING:
			portrait_ids.append(s)
		if portrait_ids.size() >= 3:
			break
	# Fill empty slots with ""
	while portrait_ids.size() < 3:
		portrait_ids.append("")

	for idx: int in 3:
		var slot_x: int = 10 + idx * 9
		var slot_y: int = 18
		var slot_w: int = 8
		var slot_h: int = 24
		var id: String = portrait_ids[idx]
		if id.is_empty():
			# Ghost placeholder
			_px(canvas, at, slot_x, slot_y, slot_w, slot_h, Color("e8dfc4"))
			_px(canvas, at, slot_x, slot_y, slot_w, 1, _CANVAS_RIM)
			_px(canvas, at, slot_x, slot_y + slot_h - 1, slot_w, 1, _CANVAS_RIM)
		else:
			var portrait := _get_portrait(id)
			if portrait != null:
				var dimensions:=portrait.get_size()
				var extent:=(dimensions*minf(float(slot_w)/dimensions.x,float(slot_h)/dimensions.y)).round()
				canvas.draw_texture_rect(portrait,Rect2(at+Vector2(slot_x,slot_y)+(Vector2(slot_w,slot_h)-extent)*0.5,extent),false)
			else:
				# Procedural fallback silhouette
				_draw_silhouette(canvas, at, slot_x, slot_y, slot_w, slot_h)
		# Tiny label bar beneath portrait
		_px(canvas, at, slot_x, slot_y + slot_h, slot_w, 2, _LABEL_BG)
		# One highlight pixel per slot (simulates name tag)
		_px(canvas, at, slot_x + 2, slot_y + slot_h + 1, 4, 1, _LABEL_FG)

	# --- visitor / blank canvas panel (right 10 px of canvas, x 37..46, y 17..43) ---
	var bp_x: int = 38
	var bp_y: int = 18
	var bp_w: int = 8
	var bp_h: int = 24
	# Off-white blank canvas area
	_px(canvas, at, bp_x, bp_y, bp_w, bp_h, Color("fffef8"))
	_px(canvas, at, bp_x, bp_y, bp_w, 1, _CANVAS_RIM)
	_px(canvas, at, bp_x, bp_y + bp_h - 1, bp_w, 1, _CANVAS_RIM)
	_px(canvas, at, bp_x, bp_y, 1, bp_h, _CANVAS_RIM)
	_px(canvas, at, bp_x + bp_w - 1, bp_y, 1, bp_h, _CANVAS_RIM)

	# Up to 6 visitor contribution stamps in a 2×3 grid
	for si: int in contributions:
		var col: int = si % 2
		@warning_ignore("integer_division")
		var row: int = si / 2
		var sx: int = bp_x + 1 + col * 3
		var sy: int = bp_y + 2 + row * 7
		_px(canvas, at,sx,sy,2,2,_STAMP_INK)
		_px(canvas, at,sx+1,sy+1,2,1,_STAMP_RIM)

	# "Visitor" label bar beneath blank panel
	_px(canvas, at, bp_x, bp_y + bp_h, bp_w, 2, _LABEL_BG)
	_px(canvas, at, bp_x + 1, bp_y + bp_h + 1, 6, 1, Color("7ab870"))

	# --- bottom: contribution count indicator dots ---
	# Small row of amber dots in the lower canvas strip (y 44..45)
	_px(canvas, at, 10, 44, 36, 1, Color("2a1e10"))
	for di: int in contributions:
		_px(canvas, at, 11 + di * 5, 44, 3, 1, Color("d9a441"))

# ---------------------------------------------------------------------------
# Silhouette fallback — a minimal 8×24 person-shaped block.
# ---------------------------------------------------------------------------
static func _draw_silhouette(canvas: CanvasItem, at:Vector2, x: int, y: int, w: int, h: int) -> void:
	var body := Color("ccc0a8")
	var head := Color("b8a890")
	@warning_ignore("integer_division")
	var head_h: int = h / 4
	_px(canvas, at, x + 1, y, w - 2, head_h + 1, head)
	_px(canvas, at, x, y + head_h + 1, w, h - head_h - 1, body)

# ---------------------------------------------------------------------------
# Portrait texture lookup (cached per resident ID).
# ---------------------------------------------------------------------------
static func _get_portrait(id: String) -> Texture2D:
	if _portrait_cache.has(id):
		return _portrait_cache[id]
	var tex: Texture2D = null
	match id:
		"bobo":
			tex = Bobo.icon("portrait")
		"xinghe":
			tex = Xinghe.portrait()
		"chacha":
			tex = Tea.portrait("host")
		"potter":
			tex = Tea.portrait("potter")
		_:
			if People.RESIDENT_ATLASES.has(id):
				var portrait:=AtlasTexture.new()
				portrait.atlas=People.RESIDENT_ATLASES[id]
				portrait.region=Rect2(9,2,30,39)
				portrait.filter_clip=true
				tex=portrait
			else:
				tex=ThemeArt.icon(id)
	_portrait_cache[id] = tex
	return tex
