extends Control
## A small illustrated stage for the end of the 望安・雨後換苗市: baskets are passed to the exchange
## table, set down, and the stall settles into dusk. It draws only art, no text; the page that owns
## this node supplies the captions.
##
## Beats (beat_seconds each):  0 baskets carried toward the table   1 baskets set down   2 dusk, tidy, lantern lit
## API:  start() play or replay | skip() jump to final | is_playing() | is_finished() | beat_index()
## Signals: beat_changed(index) on every beat shown by start()/playback/skip, finished once per run.
## It never touches game state or game time. Before start() it shows a still of beat 0.
## With reduced_motion, start() and skip() show the final composition at once and nothing moves.

signal beat_changed(index:int)
signal finished

const Fair:=preload("res://scripts/wangan_seed_fair.gd")
const Art:=preload("res://scripts/inventory_item_art.gd")
const CharacterArt:=preload("res://scripts/character_sprite_art.gd")
const LanyangArt:=preload("res://scripts/lanyang_life_art.gd")
const TeaArt:=preload("res://scripts/tea_resident_art.gd")
const CANOPY:=preload("res://assets/life-art/festival-scenes/wangan-seed-fair-stall.png")
const CHARACTERS:=preload("res://assets/life-art/characters.png")
const GROUND:=preload("res://assets/village-preview/terrain-chunks/2-1.png")
const PENNANTS:=preload("res://assets/life-art/festival-scenes/wangan-harvest-pennants.png")
const EXCHANGE_TABLE:=preload("res://assets/ui-life/rounded-wood-table-wide.png")

const MIN_HEIGHT:=148.0
const BEAT_COUNT:=3
const FINAL_BEAT:=2
const FRAME:=48.0
const NPC_COLUMN:={"aru":3,"milu":4,"xiaoli":5}

@export var beat_seconds:float=2.2
@export var reduced_motion:bool=false:
	set(v):
		reduced_motion=v
		if v and _playing:
			skip()
		_sync_process()
		queue_redraw()
var year:=1:
	set(v):
		year=v
		queue_redraw()

var _beat:=0
var _elapsed:=0.0
var _flicker:=0.0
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
func start() -> void:
	_finished=false
	_elapsed=0.0
	if reduced_motion:
		_playing=false
		_beat=FINAL_BEAT
		beat_changed.emit(_beat)
		_finish()
		return
	_playing=true
	_beat=0
	beat_changed.emit(0)
	_sync_process()
	queue_redraw()

func skip() -> void:
	_playing=false
	if _beat!=FINAL_BEAT:
		_beat=FINAL_BEAT
		beat_changed.emit(_beat)
	_finish()

func is_playing() -> bool:
	return _playing

func is_finished() -> bool:
	return _finished

func beat_index() -> int:
	return _beat

static func beat_count() -> int:
	return BEAT_COUNT

# ---------- timing ----------
func _finish() -> void:
	var first:=not _finished
	_finished=true
	_playing=false
	_sync_process()
	queue_redraw()
	if first:
		finished.emit()

func _sync_process() -> void:
	if is_inside_tree():
		set_process(_playing and not reduced_motion)

func _process(delta:float) -> void:
	_flicker+=delta
	if _playing:
		_elapsed+=delta
		var span:=maxf(beat_seconds,0.1)
		var idx:=mini(int(_elapsed/span),FINAL_BEAT)
		if idx!=_beat:
			_beat=idx
			beat_changed.emit(idx)
		if _elapsed>=span*BEAT_COUNT:
			_finish()
	queue_redraw()

## Timeline position 0..3: 0-1 carry, 1-2 set down, 2-3 dusk. Finished runs rest at 3.
func _timeline() -> float:
	if _finished:
		return 3.0
	if _playing:
		return clampf(_elapsed/maxf(beat_seconds,0.1),0.0,2.999)
	return 0.0

# ---------- drawing ----------
func _draw() -> void:
	if size.x<2.0 or size.y<2.0:
		return
	var t:=_timeline()
	var programme:=Fair.program(year)
	_draw_backdrop()
	var table:=Rect2(roundf(size.x*0.5-64.0),roundf(size.y-42.0),128.0,42.0)
	var hosts:Array=[programme.hosts.root,programme.hosts.leaf,programme.hosts.bloom]
	var host_x:=[roundf(size.x*0.19),roundf(size.x*0.32),roundf(size.x*0.82)]
	var foot_y:=table.position.y+21.0
	for i in 3:
		_draw_figure(str(hosts[i]),Vector2(host_x[i],foot_y))
	_draw_figure("xiaoli",Vector2(roundf(size.x*0.5+84.0),foot_y))
	draw_texture_rect(EXCHANGE_TABLE,table,false)
	var items:Array=[programme.wanted[0],programme.wanted[1],programme.seed]
	var slots:=[table.position.x+24.0,table.position.x+64.0,table.position.x+104.0]
	for i in 3:
		var from:=Vector2(host_x[i]+14.0,foot_y-15.0)
		var hover:=Vector2(slots[i],table.position.y-34.0)
		var rest:=Vector2(slots[i],table.position.y+12.0)
		_draw_basket(str(items[i]),_basket_pos(t,from,hover,rest))
	_draw_dusk(t,Vector2(roundf(size.x*0.5+64.0),40.0))

func _basket_pos(t:float,from:Vector2,hover:Vector2,rest:Vector2) -> Vector2:
	if t>=3.0:
		return rest.round()
	if t<1.0:
		var p:=smoothstep(0.0,1.0,t)
		var arc:=0.0 if reduced_motion else sin(PI*p)*8.0
		return from.lerp(hover,p).round()-Vector2(0.0,roundf(arc))
	if t<2.0:
		var q:=t-1.0
		var drop:=smoothstep(0.0,0.6,q)
		var settle:=0.0 if reduced_motion else sin(clampf((q-0.6)/0.4,0.0,1.0)*PI)*2.0
		return hover.lerp(rest,drop).round()-Vector2(0.0,roundf(settle))
	return rest.round()

func _draw_backdrop() -> void:
	draw_texture_rect_region(GROUND,Rect2(Vector2.ZERO,size),Rect2(64,389,408,123),Color("e7e5cb"))
	var center:=roundf(size.x*0.5)
	draw_texture_rect(PENNANTS,Rect2(center-190.0,-10.0,380.0,72.0),false)
	draw_texture_rect(CANOPY,Rect2(center-64.0,14.0,128.0,96.0),false)

func _draw_basket(item:String,pos:Vector2) -> void:
	var basket:=Art.icon("egg_basket")
	if basket!=null:
		draw_texture_rect(basket,Rect2(pos-Vector2(14,26),Vector2(28,28)),false)
	var tex:=Art.icon(item)
	if tex!=null:
		draw_texture_rect(tex,Rect2(pos-Vector2(8,22),Vector2(16,16)),false)

func _draw_figure(id:String,foot:Vector2) -> void:
	var sprite:=_sprite(id)
	if sprite.is_empty():
		return
	var tex:Texture2D=sprite[0]
	var src:Rect2=sprite[1]
	var extent:Vector2=(src.size*1.5).round()
	var dest:=Rect2((foot-Vector2(extent.x*0.5,extent.y-4.0)).round(),extent)
	draw_texture_rect_region(tex,dest,src)

## Use the same full-body sprites as the festival visitors on the map.
func _sprite(id:String) -> Array:
	if NPC_COLUMN.has(id):
		return [CHARACTERS,Rect2(NPC_COLUMN[id]*FRAME,0.0,FRAME,FRAME)]
	if id=="xinghe":
		return [LanyangArt.atlas(),LanyangArt.PERSON]
	if id=="chacha":
		return [TeaArt.RESIDENTS,Rect2(Vector2.ZERO,TeaArt.RESIDENT_SIZE)]
	if CharacterArt.RESIDENT_ATLASES.has(id):
		var atlas:Texture2D=CharacterArt.RESIDENT_ATLASES[id]
		return [atlas,Rect2(0.0,0.0,minf(FRAME,atlas.get_width()),minf(FRAME,atlas.get_height()))]
	return []

func _draw_dusk(t:float,lantern:Vector2) -> void:
	var dusk:=clampf(t-1.5,0.0,1.0)
	if dusk<=0.0:
		return
	draw_rect(Rect2(Vector2.ZERO,size),Color(0.16,0.1,0.3,0.34*dusk))
	var glow:=1.0
	if not reduced_motion and _playing:
		glow=0.9+0.1*sin(_flicker*5.0)
	for ring in 3:
		var r:=roundf((26.0-ring*8.0)*glow)
		draw_circle(lantern.round(),r,Color(1.0,0.78,0.36,0.10*dusk))
	var tex:=Art.icon("huazhai_wave_lantern")
	if tex!=null:
		draw_texture_rect(tex,Rect2(lantern-Vector2(16,16),Vector2(32,32)),false,Color(1.0,1.0,1.0,dusk))
