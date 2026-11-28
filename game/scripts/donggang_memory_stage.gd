extends Control
## A small illustrated stage for an original, fictional dock memory of Ah-Hai and a civilian model boat.
## It draws only art, no text. The page that owns this node supplies readable captions.
##
## Beats (about 6 s in total, beat_seconds each):
##   0  blank wood hull        1  blue hull, no flag        2  blue hull, wave flag, lit lantern; a small boat bobs
##
## API:  start() play or replay | skip() jump to final | is_playing() | is_finished() | beat_index()
## Signals: beat_changed(index) on every beat shown by start()/playback/skip, finished once per run.
## It never touches game state or game time. Before start() it shows a still of beat 0.
## With reduced_motion, start() and skip() show the final beat at once and nothing moves.

signal beat_changed(index:int)
signal finished

const Art:=preload("res://scripts/donggang_harbor_art.gd")

const MIN_HEIGHT:=150.0
const BEAT_COUNT:=3
const FINAL_BEAT:=2
const FADE_SECONDS:=0.5
## Region of Art.texture() (768x512) that is cover-cropped: the quay, pier and water.
const FOCUS:=Rect2(400.0,200.0,368.0,312.0)
const BEATS:=[
	{"color":"wood","flag":"","lit":false},
	{"color":"blue","flag":"","lit":false},
	{"color":"blue","flag":"wave","lit":true},
]

@export var beat_seconds:float=2.0
@export var reduced_motion:bool=false:
	set(v):
		reduced_motion=v
		if v and _playing:
			skip()
		_sync_process()
		queue_redraw()

var _beat:=0
var _prev:=-1
var _beat_time:=99.0  ## seconds since the current beat appeared; large means settled
var _elapsed:=0.0
var _bob_time:=0.0
var _playing:=false
var _finished:=false

func _init() -> void:
	clip_contents=true
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	custom_minimum_size.y=maxf(custom_minimum_size.y,MIN_HEIGHT)

func _ready() -> void:
	set_process(false)

func _get_minimum_size() -> Vector2:
	return Vector2(0.0,MIN_HEIGHT)

# ---------- public API ----------
## Play from beat 0 (or replay). Under reduced_motion it shows the final beat immediately.
func start() -> void:
	var old:=_beat
	_finished=false
	_elapsed=0.0
	if reduced_motion:
		_playing=false
		_set_beat(FINAL_BEAT,false)
		_finish()
		return
	_playing=true
	_prev=old if old!=0 else -1
	_beat=0
	_beat_time=0.0
	beat_changed.emit(0)
	_sync_process()
	queue_redraw()

## Jump to the final beat. Emits finished once if this run had not finished yet.
func skip() -> void:
	_playing=false
	if _beat!=FINAL_BEAT:
		_set_beat(FINAL_BEAT,false)
	else:
		_beat_time=99.0
	_finish()

func is_playing() -> bool:
	return _playing

func is_finished() -> bool:
	return _finished

func beat_index() -> int:
	return _beat

static func beat_count() -> int:
	return BEAT_COUNT

## Model texture shown for a beat (clamped), straight from the shared harbor art.
static func beat_texture(index:int) -> Texture2D:
	var b:Dictionary=BEATS[clampi(index,0,FINAL_BEAT)]
	return Art.model(b["color"],b["flag"],b["lit"])

# ---------- timing ----------
func _set_beat(index:int,fade:bool) -> void:
	_prev=_beat if fade else -1
	_beat=index
	_beat_time=0.0 if fade else 99.0
	beat_changed.emit(index)
	_sync_process()
	queue_redraw()

func _finish() -> void:
	if _finished:
		_sync_process()
		queue_redraw()
		return
	_finished=true
	_playing=false
	_sync_process()
	queue_redraw()
	finished.emit()

func _sync_process() -> void:
	if is_inside_tree():
		set_process(_playing)

func _process(delta:float) -> void:
	_bob_time+=delta
	_beat_time=minf(_beat_time+delta,99.0)
	if _playing:
		_elapsed+=delta
		var span:=maxf(beat_seconds,0.1)
		var idx:=mini(int(_elapsed/span),FINAL_BEAT)
		if idx!=_beat:
			_set_beat(idx,not reduced_motion)
		if _elapsed>=span*BEAT_COUNT:
			_finish()
	queue_redraw()

# ---------- drawing ----------
func _draw() -> void:
	if size.x<2.0 or size.y<2.0:
		return
	_draw_harbor()
	var k:=_unit()
	var model_pos:=_model_origin(k)
	var water_top:=model_pos.y+44.0*k
	# Water band tying the cropped quay to the diorama's water inset and the boat.
	draw_rect(Rect2(0.0,water_top,size.x,size.y-water_top),Color(Art.WATER_A,0.55))
	_draw_model(model_pos,k)
	if _beat==FINAL_BEAT:
		_draw_boat(model_pos,k,water_top)

## Cover crop: the focus region fills the control, cropped (never stretched), then dimmed slightly.
func _draw_harbor() -> void:
	var tex:=Art.texture()
	var s:=maxf(size.x/FOCUS.size.x,size.y/FOCUS.size.y)
	var vis:=size/s
	var src:=Rect2(FOCUS.get_center()-vis*0.5,vis)
	draw_texture_rect_region(tex,Rect2(Vector2.ZERO,size),src)
	draw_rect(Rect2(Vector2.ZERO,size),Color(0.06,0.09,0.14,0.30))

## Whole-pixel scale of the 64x64 model so its pixels stay crisp.
func _unit() -> float:
	return maxf(1.0,floorf(minf(size.x*0.5,size.y*0.92)/64.0))

func _model_origin(k:float) -> Vector2:
	var w:=64.0*k
	var x:=clampf(size.x*0.36-w*0.5,4.0,maxf(4.0,size.x-w-4.0))
	var y:=size.y-w-maxf(4.0,floorf(size.y*0.04))
	return Vector2(floorf(x),floorf(y))

func _draw_model(pos:Vector2,k:float) -> void:
	var rect:=Rect2(pos,Vector2(64.0,64.0)*k)
	var fading:=_prev>=0 and _prev!=_beat and _beat_time<FADE_SECONDS
	if fading:
		draw_texture_rect(beat_texture(_prev),rect,false)
		var a:=clampf(_beat_time/FADE_SECONDS,0.0,1.0)
		draw_texture_rect(beat_texture(_beat),rect,false,Color(1.0,1.0,1.0,a))
	else:
		draw_texture_rect(beat_texture(_beat),rect,false)

## Small original boat in the water beside the model. It fades in and bobs gently (still when reduced).
func _draw_boat(model_pos:Vector2,k:float,water_top:float) -> void:
	var boat_w:=24.0*k
	var left:=model_pos.x+64.0*k+4.0*k
	if left+boat_w>size.x-2.0:
		return  # no room: skip rather than overlap the model
	var alpha:=1.0 if reduced_motion else clampf(_beat_time/(FADE_SECONDS+0.3),0.0,1.0)
	var bob:=0.0 if reduced_motion else roundf(sin(_bob_time*1.8)*k*0.6)
	var origin:=Vector2(floorf(left),floorf(water_top+3.0*k+bob))
	var hull:=Art.BLUE
	# Mast and pennant.
	_u(origin,k,10,0,1,10,Art.WOOD_DK,alpha)
	_u(origin,k,11,0,6,3,Art.OUT,alpha)
	_u(origin,k,11,1,5,1,Art.RED,alpha)
	# Cabin with a tiled roof.
	_u(origin,k,12,5,8,5,Art.OUT,alpha)
	_u(origin,k,13,6,6,3,Art.WALL,alpha)
	_u(origin,k,14,7,2,2,Art.SHUT,alpha)
	_u(origin,k,12,4,8,2,Art.TILE,alpha)
	# Hull in rows, each outlined, tapering toward the keel.
	for row in 5:
		var x:=row
		var w:=22-row*2
		_u(origin,k,x-1,10+row,w+2,1,Art.OUT,alpha)
		var c:=hull.lightened(0.25) if row==0 else (Art.WHITE if row==1 else hull)
		_u(origin,k,x,10+row,w,1,c,alpha)
	# Water laps over the lower hull and stays put while the boat bobs.
	var lap:=Rect2(Vector2(floorf(left)-k,floorf(water_top+3.0*k+11.0*k)),Vector2(26.0*k,3.0*k))
	draw_rect(lap,Color(Art.WATER_A,0.85*alpha))
	draw_rect(Rect2(lap.position.x+2.0*k,lap.position.y,18.0*k,k),Color(Art.FOAM,0.8*alpha))

func _u(origin:Vector2,k:float,x:float,y:float,w:float,h:float,c:Color,alpha:float) -> void:
	draw_rect(Rect2(origin+Vector2(x,y)*k,Vector2(w,h)*k),Color(c,c.a*alpha))
