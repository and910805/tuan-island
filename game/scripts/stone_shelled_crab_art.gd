extends RefCounted
## 石殼蟹 (B5 east cave) drawing helpers: the crab, its little side cart, and the adventure
## "wait for the soft shell" telegraph (ground ring + pips + tap marker).
##
## Static, stateless apart from a texture cache. Every draw* call must run inside the canvas
## item's _draw. `foot` is the pixel where the sprite foot point lands (crab (16,38) of a 32x40
## frame, cart (24,38) of a 48x40 frame); with world_view's `at=screen(Vector2(cell))` the crab
## foot is `at+Vector2(16,30)`, the same convention as the shy mushroom.
##
## Atlases are loaded dynamically (no preload) so a missing or not-yet-imported file never
## breaks the script: drawing falls back to code-drawn geometry instead.
## Nothing here signals by colour alone: the wind-up is a ring that closes in plus three pips
## that grow when filled; the soft-shell window is a thicker closed ring, five ticks that shrink
## as the window runs out, a visible gap under the raised stone shell and a sparkle marker.
## Draw order for the host: draw_ground_cue -> draw_crab -> draw_marker.

const Crab=preload("res://scripts/stone_shelled_crab.gd")
const INK:=Color("2b2028")
const GLOW:=Color("fff4d2")
const TRACK:=Color("6b5a58")
const STONE:=Color("4a5a5c")
const STONE_DARK:=Color("343c44")
const GEM:=Color("6fb39a")
const RIM:=Color("c99a62")
const CLAW:=Color("c9623a")
const CLAW_DARK:=Color("8f3f2a")
const BELLY:=Color("e8b98a")
const SOFT:=Color("f8e2c8")
const SOFT_DARK:=Color("eab99a")
const WOOD:=Color("b5562d")
const WOOD_DARK:=Color("7c3a24")
const WOOD_PALE:=Color("d98a4e")
const IRON:=Color("5a5560")
const SHADOW:=Color(0,0,0,0.28)

const PHASE_WINDUP:="windup"
const PHASE_OPEN:="open"
## Ground ellipse centre, relative to the foot pixel.
const CUE_OFFSET:=Vector2(0,-3)
## The closing ring starts on the track and ends hugging the crab.
const RING_OUTER:=Vector2(30,13)
const RING_INNER:=Vector2(17,7)
## One pip per world-second of Crab.SHELL_WINDUP, on the front of the track (left, middle, right).
const PIPS:=3
const PIP_ANGLES:=[150.0,90.0,30.0]
## Soft-shell window ticks: one per half world-second of Crab.SHELL_WINDOW, around the front.
const TICKS:=5
const TICK_RADIUS:=Vector2(25,11)
const TICK_ANGLES:=[162.0,126.0,90.0,54.0,18.0]
## How far the stone shell rises at lift 1, and the frame row where shell and body separate.
const LIFT_PIXELS:=4
const SHELL_SPLIT:=28
## "Tap now" sparkle above the shell.
const MARKER_OFFSET:=Vector2(0,-46)
const MARKER_RADIUS:=5.0

## Test seam: when true texture()/cart_texture() return null, forcing the code-drawn path.
static var force_fallback:=false
static var _cache:Dictionary={}

static func reset_cache() -> void:
	_cache.clear()

## Cached; a miss is cached too so a missing file costs one attempt, not one per frame.
static func _load(path:String,size:Vector2i) -> Texture2D:
	if force_fallback:return null
	if _cache.has(path):return _cache[path]
	var loaded:Texture2D=null
	if ResourceLoader.exists(path):
		loaded=load(path) as Texture2D
	if loaded!=null and Vector2i(loaded.get_width(),loaded.get_height())!=size:loaded=null
	_cache[path]=loaded
	return loaded

static func texture() -> Texture2D:
	return _load(Crab.ATLAS_PATH,Crab.ATLAS_SIZE)

static func cart_texture() -> Texture2D:
	return _load(Crab.CART_ATLAS_PATH,Crab.CART_ATLAS_SIZE)

## Screen rect of the 32x40 crab sprite for a foot position.
static func sprite_rect(foot:Vector2) -> Rect2:
	return Rect2(foot.round()-Vector2(Crab.FOOT),Vector2(Crab.FRAME_SIZE))

## Screen rect of the 48x40 cart sprite for a foot position.
static func cart_rect(foot:Vector2) -> Rect2:
	return Rect2(foot.round()-Vector2(Crab.CART_FOOT),Vector2(Crab.CART_FRAME_SIZE))

## Everything draw_ground_cue + draw_crab(soft) + draw_marker may touch: label obstacle rect.
## x: track radius 30 + 2px stroke (+1 spare). Top: marker reach 7 + 1px bob above offset -46
## (+2 spare). Bottom: front pip centre at -3+13, half size 4 (+1 spare).
static func cue_rect(foot:Vector2) -> Rect2:
	return Rect2(foot.round()+Vector2(-33,-56),Vector2(66,71))

static func _unit(value:float) -> float:
	return clampf(value,0.0,1.0) if is_finite(value) else 0.0

## 0..3 filled pips, one per world-second of Crab.SHELL_WINDUP.
static func windup_pips(progress:float) -> int:
	if not is_finite(progress):return 0
	return clampi(int(floor(progress*PIPS+0.0001)),0,PIPS)

## 5..0 ticks left of the soft-shell window (`progress` = fraction already used up).
static func window_ticks(progress:float) -> int:
	if not is_finite(progress):return 0
	return clampi(TICKS-int(floor(progress*TICKS+0.0001)),0,TICKS)

## Ellipse radii (x,y) of the bright ring. Wind-up: closes from RING_OUTER to RING_INNER in whole
## pixels (stays at RING_OUTER with reduced motion). Open: RING_INNER. Other phases: ZERO.
static func ring_radius(phase:String,progress:float,reduced_motion:bool) -> Vector2:
	if phase==PHASE_OPEN:return RING_INNER
	if phase!=PHASE_WINDUP:return Vector2.ZERO
	if reduced_motion:return RING_OUTER
	return RING_OUTER.lerp(RING_INNER,_unit(progress)).round()

static func _on_ellipse(centre:Vector2,radii:Vector2,degrees:float) -> Vector2:
	var angle:float=deg_to_rad(degrees)
	return (centre+Vector2(cos(angle)*radii.x,sin(angle)*radii.y)).round()

static func _ellipse(canvas:CanvasItem,centre:Vector2,radii:Vector2,color:Color,width:float) -> void:
	var points:=PackedVector2Array()
	for step in 33:
		points.append(_on_ellipse(centre,radii,360.0*float(step)/32.0))
	canvas.draw_polyline(points,color,width)

static func _dashes(canvas:CanvasItem,centre:Vector2,radii:Vector2,color:Color,width:float) -> void:
	for dash in 16:
		var from:float=360.0*float(dash)/16.0
		canvas.draw_line(_on_ellipse(centre,radii,from),_on_ellipse(centre,radii,from+11.25),color,width)

## A square mark that is larger and pale when `lit`, smaller and dark otherwise.
static func _pip(canvas:CanvasItem,at:Vector2,lit:bool,big:float) -> void:
	if lit:
		canvas.draw_rect(Rect2(at-Vector2(big,big),Vector2(big,big)*2.0),INK)
		canvas.draw_rect(Rect2(at-Vector2(big-1.0,big-1.0),Vector2(big-1.0,big-1.0)*2.0),GLOW)
	else:
		canvas.draw_rect(Rect2(at-Vector2(big-1.0,big-1.0),Vector2(big-1.0,big-1.0)*2.0),INK)
		canvas.draw_rect(Rect2(at-Vector2(big-2.0,big-2.0),Vector2(big-2.0,big-2.0)*2.0),TRACK)

## Adventure telegraph drawn ON THE GROUND, before the crab sprite.
## "windup": dark dashed track + a bright ring closing in as progress 0..1 runs + three pips.
## "open": closed thick ring + five ticks that shrink as progress 0..1 of the window is used.
## Any other phase draws nothing. Output depends only on (phase, progress, reduced_motion):
## nothing pulses, so `_elapsed` is accepted for call-site symmetry and ignored.
static func draw_ground_cue(canvas:CanvasItem,foot:Vector2,phase:String,progress:float,reduced_motion:bool,_elapsed:float=-1.0) -> void:
	if phase!=PHASE_WINDUP and phase!=PHASE_OPEN:return
	var centre:Vector2=foot.round()+CUE_OFFSET
	var radii:Vector2=ring_radius(phase,progress,reduced_motion)
	if phase==PHASE_WINDUP:
		_dashes(canvas,centre,RING_OUTER,Color(INK,0.7),2.0)
		_ellipse(canvas,centre,radii,INK,4.0)
		_ellipse(canvas,centre,radii,GLOW,2.0)
		var filled:int=windup_pips(progress)
		for pip in PIPS:
			_pip(canvas,_on_ellipse(centre,RING_OUTER,float(PIP_ANGLES[pip])),pip<filled,4.0)
		return
	_ellipse(canvas,centre,radii,INK,6.0)
	_ellipse(canvas,centre,radii,GLOW,4.0)
	# Ticks run out from the left to the right, like the pips filled.
	var left:int=window_ticks(progress)
	for tick in TICKS:
		_pip(canvas,_on_ellipse(centre,TICK_RADIUS,float(TICK_ANGLES[tick])),tick>=TICKS-left,3.0)

## Marker above the crab while phase=="open" ("tap now"), drawn after the sprite.
## 1px bob unless reduced_motion; when `elapsed` is omitted the engine clock is used.
static func draw_marker(canvas:CanvasItem,foot:Vector2,phase:String,reduced_motion:bool,elapsed:float=-1.0) -> void:
	if phase!=PHASE_OPEN:return
	var beat:float=0.0
	if not reduced_motion:
		var clock:float=elapsed if elapsed>=0.0 else Time.get_ticks_msec()/1000.0
		beat=absf(sin(clock*6.0))
	var marker:Vector2=foot.round()+MARKER_OFFSET+Vector2(0,-roundf(beat))
	_spark(canvas,marker,MARKER_RADIUS+2.0,3.5,INK)
	_spark(canvas,marker,MARKER_RADIUS,1.5,GLOW)

## Four-point sparkle: two thin diamonds crossed (both convex).
static func _spark(canvas:CanvasItem,c:Vector2,reach:float,waist:float,color:Color) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([c+Vector2(0,-reach),c+Vector2(waist,0),c+Vector2(0,reach),c+Vector2(-waist,0)]),color)
	canvas.draw_colored_polygon(PackedVector2Array([c+Vector2(-reach,0),c+Vector2(0,-waist),c+Vector2(reach,0),c+Vector2(0,waist)]),color)

## Whole pixels the stone shell is raised for a lift of 0..1.
static func lift_pixels(lift:float) -> int:
	return int(round(_unit(lift)*LIFT_PIXELS))

static func draw_cart(canvas:CanvasItem,foot:Vector2,frame:int) -> void:
	var o:Vector2=foot.round()
	var index:int=clampi(frame,0,1)
	var atlas:Texture2D=cart_texture()
	if atlas!=null:
		canvas.draw_texture_rect_region(atlas,Rect2(o-Vector2(Crab.CART_FOOT),Vector2(Crab.CART_FRAME_SIZE)),Rect2(Crab.cart_rect(index)))
	else:
		_fallback_cart(canvas,o,index)

## `lift` 0..1 = how far the stone shell is raised (0 normal, 1 soft shell fully showing).
## The shell part of the frame moves up and a pale soft-shell band with two eye dots fills the
## gap, so the state reads from the shape. With reduced_motion nothing moves on its own; the
## caller passes lift 0 or 1. Otherwise frames 0/1/3 breathe 1px while the shell is down.
static func draw_crab(canvas:CanvasItem,foot:Vector2,frame:int,elapsed:float=0.0,reduced_motion:bool=false,lift:float=0.0) -> void:
	var o:Vector2=foot.round()
	var index:int=clampi(frame,0,3)
	var shift:int=lift_pixels(lift)
	if not reduced_motion and shift==0 and index!=Crab.FRAME_SIDESTEP and sin(elapsed*1.8)>0.55:o+=Vector2(0,-1)
	var atlas:Texture2D=texture()
	if atlas==null:
		_fallback_body(canvas,o,index)
		if shift>0:_soft_band(canvas,o,shift)
		_fallback_shell(canvas,o+Vector2(0,-shift),index,shift>0)
		return
	var corner:Vector2=o-Vector2(Crab.FOOT)
	var source:=Rect2(Crab.frame_rect(index))
	if shift==0:
		canvas.draw_texture_rect_region(atlas,Rect2(corner,source.size),source)
		return
	var low:=Vector2(source.size.x,source.size.y-SHELL_SPLIT)
	var high:=Vector2(source.size.x,SHELL_SPLIT)
	canvas.draw_texture_rect_region(atlas,Rect2(corner+Vector2(0,SHELL_SPLIT),low),Rect2(source.position+Vector2(0,SHELL_SPLIT),low))
	_soft_band(canvas,o,shift)
	canvas.draw_texture_rect_region(atlas,Rect2(corner+Vector2(0,-shift),high),Rect2(source.position,high))

## Soft shell showing in the gap under the raised stone: INK outline, cream body, two eye dots.
## The gap is the `shift` rows directly above frame row SHELL_SPLIT (foot.y-10).
static func _soft_band(canvas:CanvasItem,o:Vector2,shift:int) -> void:
	var base:float=float(SHELL_SPLIT-Crab.FOOT.y)
	canvas.draw_rect(Rect2(o+Vector2(-11,base-shift-1),Vector2(22,shift+2)),INK)
	canvas.draw_rect(Rect2(o+Vector2(-10,base-shift),Vector2(20,shift)),SOFT)
	if shift>=3:
		canvas.draw_rect(Rect2(o+Vector2(-10,base-1),Vector2(20,1)),SOFT_DARK)
		canvas.draw_rect(Rect2(o+Vector2(-5,base-shift+1),Vector2(2,2)),INK)
		canvas.draw_rect(Rect2(o+Vector2(3,base-shift+1),Vector2(2,2)),INK)

static func _claw(canvas:CanvasItem,o:Vector2,x:float,top:float) -> void:
	canvas.draw_rect(Rect2(o+Vector2(x,top),Vector2(8,-top)),INK)
	canvas.draw_rect(Rect2(o+Vector2(x+1,top+1),Vector2(6,-top-2)),CLAW)
	canvas.draw_rect(Rect2(o+Vector2(x+1,-3),Vector2(6,2)),CLAW_DARK)

## Legs, belly and (by frame) eyes: everything that stays on the ground when the shell lifts.
static func _fallback_body(canvas:CanvasItem,o:Vector2,frame:int) -> void:
	canvas.draw_rect(Rect2(o+Vector2(-13,-2),Vector2(26,3)),SHADOW)
	# Sidestep leans the legs to the left, toward the cart.
	var lean:float=-2.0 if frame==Crab.FRAME_SIDESTEP else 0.0
	var top:float=-6.0 if frame==Crab.FRAME_TUCKED else -8.0
	_claw(canvas,o,-14.0+lean,top)
	_claw(canvas,o,6.0+lean,top)
	canvas.draw_rect(Rect2(o+Vector2(-6+lean,-9),Vector2(12,8)),INK)
	canvas.draw_rect(Rect2(o+Vector2(-5+lean,-8),Vector2(10,6)),BELLY)
	match frame:
		Crab.FRAME_TUCKED:
			pass
		Crab.FRAME_RELAXED:
			# Closed, contented eyes: two short flat lines.
			canvas.draw_rect(Rect2(o+Vector2(-4,-7),Vector2(3,1)),INK)
			canvas.draw_rect(Rect2(o+Vector2(2,-7),Vector2(3,1)),INK)
		_:
			# Open eyes on short stalks peeking from under the stone.
			canvas.draw_rect(Rect2(o+Vector2(-5+lean,-13),Vector2(4,6)),INK)
			canvas.draw_rect(Rect2(o+Vector2(2+lean,-13),Vector2(4,6)),INK)
			canvas.draw_rect(Rect2(o+Vector2(-4+lean,-12),Vector2(2,2)),GLOW)
			canvas.draw_rect(Rect2(o+Vector2(3+lean,-12),Vector2(2,2)),GLOW)

## The ore-studded stone. Its base sits lower when tucked, a little higher otherwise.
## `lifting` puts the base on the soft band's top edge whatever the frame, so the gap always shows.
static func _fallback_shell(canvas:CanvasItem,o:Vector2,frame:int,lifting:bool=false) -> void:
	var base:float=-5.0 if frame==Crab.FRAME_TUCKED else (-10.0 if frame==Crab.FRAME_RELAXED else -11.0)
	if lifting:base=-11.0
	var c:Vector2=o+Vector2(0,base)
	var rock:=PackedVector2Array([c+Vector2(-13,0),c+Vector2(-14,-8),c+Vector2(-8,-18),c+Vector2(3,-21),c+Vector2(11,-15),c+Vector2(14,-6),c+Vector2(12,0)])
	canvas.draw_colored_polygon(rock,STONE)
	canvas.draw_colored_polygon(PackedVector2Array([c+Vector2(-12,-1),c+Vector2(-12,-6),c+Vector2(12,-6),c+Vector2(11,-1)]),STONE_DARK)
	# Two green ore facets and a warm rim light on the upper left edge.
	canvas.draw_colored_polygon(PackedVector2Array([c+Vector2(-8,-11),c+Vector2(-4,-16),c+Vector2(-1,-15),c+Vector2(-5,-10)]),GEM)
	canvas.draw_rect(Rect2(c+Vector2(5,-11),Vector2(4,2)),GEM)
	canvas.draw_line(c+Vector2(-13,-8),c+Vector2(-8,-17),RIM,1.0)
	rock.append(rock[0])
	canvas.draw_polyline(rock,INK,2.0)

static func _wheel(canvas:CanvasItem,at:Vector2,size:Vector2) -> void:
	canvas.draw_rect(Rect2(at,size),INK)
	canvas.draw_rect(Rect2(at+Vector2(1,1),size-Vector2(2,2)),IRON)
	canvas.draw_rect(Rect2(at+Vector2(2,2),size-Vector2(4,4)),WOOD_DARK)
	canvas.draw_rect(Rect2(at+(size*0.5).floor()-Vector2(1,1),Vector2(2,2)),GLOW)

## Broken: cracked side board, left wheel lying detached beside the cart.
## Mended: two wheels and a pale patch board with two nails.
static func _fallback_cart(canvas:CanvasItem,o:Vector2,frame:int) -> void:
	canvas.draw_rect(Rect2(o+Vector2(-19,-2),Vector2(38,3)),SHADOW)
	# Box with iron corner posts and a rim.
	canvas.draw_rect(Rect2(o+Vector2(-16,-31),Vector2(32,25)),INK)
	canvas.draw_rect(Rect2(o+Vector2(-15,-30),Vector2(30,23)),WOOD)
	canvas.draw_rect(Rect2(o+Vector2(-15,-30),Vector2(30,5)),WOOD_DARK)
	canvas.draw_rect(Rect2(o+Vector2(-15,-19),Vector2(30,1)),WOOD_DARK)
	canvas.draw_rect(Rect2(o+Vector2(-17,-32),Vector2(5,26)),INK)
	canvas.draw_rect(Rect2(o+Vector2(12,-32),Vector2(5,26)),INK)
	canvas.draw_rect(Rect2(o+Vector2(-16,-31),Vector2(3,24)),IRON)
	canvas.draw_rect(Rect2(o+Vector2(13,-31),Vector2(3,24)),IRON)
	# Axle beam.
	canvas.draw_rect(Rect2(o+Vector2(-15,-7),Vector2(30,3)),INK)
	canvas.draw_rect(Rect2(o+Vector2(-14,-6),Vector2(28,1)),IRON)
	_wheel(canvas,o+Vector2(8,-10),Vector2(9,9))
	if frame==Crab.CART_MENDED:
		_wheel(canvas,o+Vector2(-17,-10),Vector2(9,9))
		canvas.draw_rect(Rect2(o+Vector2(-9,-18),Vector2(18,8)),INK)
		canvas.draw_rect(Rect2(o+Vector2(-8,-17),Vector2(16,6)),WOOD_PALE)
		canvas.draw_rect(Rect2(o+Vector2(-7,-15),Vector2(1,1)),INK)
		canvas.draw_rect(Rect2(o+Vector2(6,-15),Vector2(1,1)),INK)
	else:
		# Fallen wheel: seen edge-on (narrow), away from its axle.
		_wheel(canvas,o+Vector2(-24,-11),Vector2(6,10))
		canvas.draw_polyline(PackedVector2Array([o+Vector2(2,-18),o+Vector2(-1,-14),o+Vector2(1,-12),o+Vector2(-3,-8)]),INK,1.0)
		canvas.draw_line(o+Vector2(-1,-14),o+Vector2(-7,-15),INK,1.0)
