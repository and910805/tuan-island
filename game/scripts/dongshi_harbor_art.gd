extends RefCounted
## Rendering helpers for the 32px 嘉義・東石漁港 WorldView (display only, no collision).
## Pure drawing: no draw_set_transform, so everything follows the WorldView zoom/camera.
## `elapsed` is the animation phase: pass 0.0 for reduced motion / photograph mode and the
## breeze ripples, foam wobble and boat bob all freeze on one still pose.
## Only existing rasters are used (village-preview terrain/props, tea-ceramics buildings,
## transit achao-voyage); every texture goes through one lazy cache with a colour fallback.
## Layout contract (dongshi_harbor.gd): BOUNDS (12,14,33,21), DRY (20,15,24,18), PIER (15,23,7,3),
## west x<20 is open water, workshop base (28,18,6,4), main lane y23..25.

const Dongshi=preload("res://scripts/dongshi_harbor.gd")

const TERRAIN_PATH:="res://assets/village-preview/terrain.png"
const PROPS_PATH:="res://assets/village-preview/props.png"
const BUILDINGS_PATH:="res://assets/tea-ceramics/buildings.png"
const VOYAGE_PATH:="res://assets/transit/achao-voyage.png"
const OYSTER_RACK:=preload("res://assets/life-art/dongshi/oyster-rack.png")

# village-preview/terrain.png, 4x4 cells of 32px.
const T_GRASS:=0
const T_GRASS_DARK:=13
const T_CLAY:=4
const T_SAND:=5
const T_MUD:=6
const T_WATER:=8
const T_SHALLOW:=9
const T_PLANK:=10
const T_DRY_CLAY:=14

# village-preview/props.png, 4x4 cells of 64px.
const P_PINE:=1
const P_CRATES:=10
const P_ROWBOAT:=13
const P_DRIFTWOOD:=14

const K_WATER:=0
const K_SEA:=1
const K_PIER:=2
const K_SHOAL:=3
const K_LANE:=4
const K_APRON:=5
const K_SAND:=6
const K_MUD:=7
const K_WET:=8
const K_GRASS:=9
const K_DUNE:=10

## Prop anchors (cell the art is sorted on = the row of its feet).
const WORKSHOP_CELL:=Vector2i(28,21)   # bottom-left cell of shelter base Rect2i(28,18,6,4)
const HOUSE_CELL:=Vector2i(24,17)
const BOAT_CELL:=Vector2i(17,26)       # water cell just south of the boat site (17,24)
const ROWBOAT_CELL:=Vector2i(30,29)
const DECOR:={
	Vector2i(28,21):"workshop",
	Vector2i(24,17):"house",
	Vector2i(17,26):"boat",
	Vector2i(35,21):"racks",
	Vector2i(27,22):"shells",
	Vector2i(33,22):"crates",
	Vector2i(19,23):"pier_crate",
	Vector2i(15,23):"post",Vector2i(15,25):"post",Vector2i(19,25):"post",
	Vector2i(30,29):"rowboat",
	Vector2i(24,28):"driftwood",
	Vector2i(27,14):"pine",Vector2i(33,14):"pine",Vector2i(39,14):"pine",Vector2i(42,14):"pine",
	Vector2i(44,18):"pine",Vector2i(45,21):"pine",Vector2i(44,25):"pine",Vector2i(45,29):"pine",
	# bamboo oyster racks standing in the offshore water (x<20, clear of the pier rows 23..25)
	Vector2i(13,16):"rack",Vector2i(16,17):"rack",Vector2i(13,19):"rack",Vector2i(17,20):"rack",
	Vector2i(14,28):"rack",Vector2i(17,29):"rack",Vector2i(13,30):"rack",Vector2i(16,31):"rack",
}
## Pixels above the cell top where each site label hangs.
const LABEL_LIFT:={"boat":-12,"shed":-12,"racks":-22}

const SHELL_A:=Color("ede5d1")
const SHELL_B:=Color("c9bea4")
const SHADOW:=Color(0.10,0.07,0.05,0.22)

## 東石蚵殼日 (dongshi_oyster_day.gd) art. Rasters come from the parent's generator; every one is
## loaded lazily with a drawn fallback so a missing/unimported file can never break the scene.
const OYSTER_DIR:="res://assets/life-art/dongshi/"
const PENDANT_PATH:=OYSTER_DIR+"shell-pendant.png"
const MATERIAL_PATHS:={
	"fan":OYSTER_DIR+"material-fan.png","long":OYSTER_DIR+"material-long.png",
	"round":OYSTER_DIR+"material-round.png","knot":OYSTER_DIR+"material-knot.png",
}
const LIVE_PHASES:=["invite","waiting","open","replay"]
## Cell whose row-sorted pass draws the work table (aisle cell directly north of the shed site (30,23)).
const TABLE_CELL:=Vector2i(30,22)
## Bunting hangs under the workshop eave (frame y55 of the 128px sprite at 1.5x -> 104px above the base).
const BUNTING_COLORS:=[Color("e8735b"),Color("f2c75c"),Color("4fa7a8"),Color("f4ecd8")]
## Returning boat path in cell units: starts in open water at x13.4, ends on BOAT_CELL's mooring (17,26).
const BOAT_START:=Vector2(13.4,26.6)
const BOAT_END:=Vector2(17.0,26.0)

static var _cache:Dictionary={}
static var _pendant_fallback:Texture2D=null

# ---------------------------------------------------------------- assets

static func _tex(path:String)->Texture2D:
	if _cache.has(path):return _cache[path]
	var texture:Texture2D=null
	if ResourceLoader.exists(path):texture=load(path) as Texture2D
	_cache[path]=texture
	return texture

static func _hash(p:Vector2i,salt:int=0)->int:
	return int(((p.x*73856093) ^ (p.y*19349663) ^ (salt*83492791)) & 0x7fffffff)

static func _fallback(index:int)->Color:
	match index:
		T_GRASS,1,2,3,12,T_GRASS_DARK:return Color("a9b97c")
		T_CLAY,T_SAND,T_DRY_CLAY,15:return Color("d8c08f")
		T_MUD,7:return Color("8a7660")
		T_WATER,T_SHALLOW:return Color("6fb0b6")
		T_PLANK:return Color("a07a4b")
	return Color("b8a77c")

static func _tile(canvas:CanvasItem,at:Vector2,index:int,tint:=Color.WHITE)->void:
	var texture:=_tex(TERRAIN_PATH)
	if texture==null:
		canvas.draw_rect(Rect2(at,Vector2(32,32)),_fallback(index)*tint)
		return
	canvas.draw_texture_rect_region(texture,Rect2(at,Vector2(32,32)),Rect2((index%4)*32,(index>>2)*32,32,32),tint)

## village-preview prop (64px frame) with its bottom-centre on the cell feet.
static func _prop(canvas:CanvasItem,at:Vector2,index:int,size:float=64.0,tint:=Color.WHITE,lift:float=0.0)->void:
	var texture:=_tex(PROPS_PATH)
	if texture==null:return
	var pos:=(at+Vector2(16.0-size*0.5,29.0-size+lift)).round()
	canvas.draw_texture_rect_region(texture,Rect2(pos,Vector2(size,size)),Rect2((index%4)*64,(index>>2)*64,64,64),tint)

# ---------------------------------------------------------------- terrain shape

## First mud row at column x (sand above, tidal flat below); curved.
static func mud_line(x:int)->int:
	return 28+roundi(1.4*sin(float(x)*0.42+1.0))

static func kind(p:Vector2i)->int:
	var dry:Rect2i=Dongshi.DRY
	if Dongshi.pier(p):return K_PIER
	if not dry.has_point(p):
		if p.x<dry.position.x:return K_WATER
		if Dongshi.water(p):return K_SEA
		return K_DUNE
	if p.y>=23 and p.y<=25:return K_LANE
	if p.x<dry.position.x+Dongshi.shoal_depth(p.y):return K_SHOAL
	if p.y>=Dongshi.tide_line(p.x):return K_WET
	if p.y>=mud_line(p.x):return K_MUD
	if p.y>=26:return K_SAND
	if p.y==22 and p.x>=26 and p.x<=35:return K_APRON
	return K_GRASS

# ---------------------------------------------------------------- ground

static func draw_ground(canvas:CanvasItem,at:Vector2,p:Vector2i,elapsed:float)->void:
	var h:=_hash(p)
	match kind(p):
		K_WATER:
			var near:=clampf(float(p.x-12)/7.0,0.0,1.0)
			_tile(canvas,at,T_SHALLOW if p.x>=16 else T_WATER,Color(0.62,0.80,0.90).lerp(Color(0.76,0.95,0.92),near))
			_water_detail(canvas,at,p,h,elapsed)
		K_SEA:
			var depth:=clampf(float(p.y-Dongshi.DRY.end.y)/3.0,0.0,1.0)
			_tile(canvas,at,T_SHALLOW if depth<0.5 else T_WATER,Color(0.78,0.95,0.90).lerp(Color(0.62,0.80,0.90),depth))
			_water_detail(canvas,at,p,h,elapsed)
		K_PIER:
			_tile(canvas,at,T_PLANK,Color(0.95,0.91,0.86) if (p.x+p.y)%2==0 else Color(1.0,0.96,0.91))
			if p.y==23:canvas.draw_rect(Rect2(at,Vector2(32,2)),Color(0.12,0.08,0.05,0.35))
			if p.y==25:canvas.draw_rect(Rect2(at+Vector2(0,30),Vector2(32,2)),Color(0.12,0.08,0.05,0.35))
			if p.x==15:canvas.draw_rect(Rect2(at,Vector2(2,32)),Color(0.12,0.08,0.05,0.35))
		K_SHOAL:
			_tile(canvas,at,T_SHALLOW,Color(0.80,0.93,0.86))
			_tile(canvas,at,T_MUD,Color(0.82,0.72,0.58,0.32))
			_streaks(canvas,at,h,Color(0.86,0.97,0.93,0.40),elapsed)
			if p.x==Dongshi.DRY.position.x+Dongshi.shoal_depth(p.y)-1:
				_foam(canvas,at+Vector2(26,0),Vector2(6,32),p.y,elapsed,true)
		K_LANE:
			_lane(canvas,at,p)
			if h%6==0:_shell_specks(canvas,at,h)
		K_APRON:
			_tile(canvas,at,T_CLAY,Color(0.96,0.88,0.74))
			if h%4==0:_shell_specks(canvas,at,h)
		K_SAND:
			_tile(canvas,at,T_SAND,Color(0.97,0.90,0.76).darkened(float(h%4)*0.015))
			if h%3==0:_shell_specks(canvas,at,h)
		K_MUD:
			_tile(canvas,at,T_MUD,Color(0.84,0.76,0.68).darkened(float(h%3)*0.03))
			_mud_detail(canvas,at,h,p)
		K_WET:
			_tile(canvas,at,T_SHALLOW,Color(0.80,0.92,0.86))
			_tile(canvas,at,T_MUD,Color(0.80,0.72,0.60,0.30))
			_streaks(canvas,at,h,Color(0.88,0.98,0.94,0.42),elapsed)
			if p.y==Dongshi.tide_line(p.x):_foam(canvas,at,Vector2(32,3),p.x,elapsed,false)
		K_DUNE:
			_tile(canvas,at,T_GRASS_DARK,Color(0.86,0.88,0.68).darkened(float(h%4)*0.02))
		_:
			var index:=3 if h%13==0 else (1 if h%5==0 else T_GRASS)
			_tile(canvas,at,index,Color(0.88,0.90,0.66).darkened(float(h%5)*0.012))

static func _lane(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	var road:=Color("e5d3ab")
	var tiles:=_tex(TERRAIN_PATH)
	if tiles==null or p.y==24 or p.x==22:
		_tile(canvas,at,T_DRY_CLAY,road)
		return
	var north:=p.y==23
	if north and (p.x<26 or p.x>35):
		_tile(canvas,at,T_GRASS,Color(0.88,0.90,0.66))
	else:
		_tile(canvas,at,T_CLAY if north else T_SAND,Color(0.96,0.88,0.74))
	for strip in 4:
		var inset:=6+roundi(4.0*sin(float(p.x*4+strip)*0.51))
		var start:=inset if north else 0
		var size:=Vector2(8,32-inset)
		var corner:=Vector2(strip*8,start)
		canvas.draw_texture_rect_region(tiles,Rect2(at+corner,size),Rect2(Vector2(64,96)+corner,size),road)

static func _water_detail(canvas:CanvasItem,at:Vector2,p:Vector2i,h:int,elapsed:float)->void:
	if Dongshi.pier(p+Vector2i.UP):
		canvas.draw_rect(Rect2(at,Vector2(32,6)),Color(0.05,0.18,0.22,0.24)) # pier shade on water
	if p.x>=16 and h%3==0 and p.y!=26:
		var sx:=float(h%9)+4.0
		canvas.draw_rect(Rect2(at+Vector2(sx,10+(h>>3)%12),Vector2(10+h%9,1)),Color(0.93,0.88,0.72,0.30)) # shallow sand streak
	var shimmer:=0.5+0.5*sin(elapsed*1.4+float(h%13))
	if shimmer>0.72:
		var x:=float(_hash(p,3)%18)+4.0
		var y:=float(_hash(p,5)%22)+4.0
		canvas.draw_rect(Rect2((at+Vector2(x,y)).round(),Vector2(7,1)),Color(0.92,1.0,1.0,0.40*shimmer))
	if p.x==Dongshi.DRY.position.x-1 and kind(Vector2i(p.x+1,p.y))!=K_PIER and kind(Vector2i(p.x+1,p.y))!=K_SHOAL:
		_foam(canvas,at+Vector2(26,0),Vector2(6,32),p.y,elapsed,true)

static func _foam(canvas:CanvasItem,at:Vector2,size:Vector2,phase_key:int,elapsed:float,vertical:bool)->void:
	var wob:=roundf(sin(elapsed*1.6+float(phase_key)*1.3)*1.5)
	if vertical:
		canvas.draw_rect(Rect2(at+Vector2(wob,0),Vector2(size.x-wob,size.y)),Color(0.90,0.98,0.94,0.38))
		canvas.draw_rect(Rect2(at+Vector2(-3.0+wob,0),Vector2(3,size.y)),Color(0.88,0.97,0.94,0.14))
	else:
		canvas.draw_rect(Rect2(at+Vector2(0,wob),Vector2(size.x,size.y)),Color(0.90,0.98,0.94,0.36))

static func _streaks(canvas:CanvasItem,at:Vector2,h:int,color:Color,elapsed:float)->void:
	var drift:=roundf(sin(elapsed*0.9+float(h%7))*1.0)
	canvas.draw_rect(Rect2(at+Vector2(3+h%6+drift,8+(h>>2)%5),Vector2(12+h%9,1)),color)
	if h%2==0:canvas.draw_rect(Rect2(at+Vector2(10+(h>>3)%8-drift,21+(h>>4)%6),Vector2(9+h%7,1)),color)

static func _mud_detail(canvas:CanvasItem,at:Vector2,h:int,p:Vector2i)->void:
	var ridge:=Color(0.33,0.25,0.19,0.32)
	canvas.draw_rect(Rect2(at+Vector2(2+h%7,6+(h>>2)%6),Vector2(9+h%8,1)),ridge)
	canvas.draw_rect(Rect2(at+Vector2(8+(h>>3)%9,19+(h>>5)%7),Vector2(8+(h>>6)%9,1)),ridge)
	if h%9==0: # little tide pool glint
		var o:=at+Vector2(7+h%10,12+(h>>3)%9)
		canvas.draw_rect(Rect2(o+Vector2(2,0),Vector2(10,1)),Color(0.70,0.88,0.86,0.55))
		canvas.draw_rect(Rect2(o,Vector2(14,2)),Color(0.62,0.82,0.82,0.50))
		canvas.draw_rect(Rect2(o+Vector2(2,2),Vector2(10,1)),Color(0.55,0.75,0.75,0.45))
	if h%11==0: # fiddler-crab burrow
		canvas.draw_rect(Rect2(at+Vector2(10+h%12,8+(h>>4)%14),Vector2(2,2)),Color(0.20,0.14,0.11,0.65))

static func _shell_specks(canvas:CanvasItem,at:Vector2,h:int)->void:
	canvas.draw_rect(Rect2(at+Vector2(4+h%22,6+(h>>3)%20),Vector2(2,1)),Color(0.96,0.93,0.84,0.8))
	if h%2==0:canvas.draw_rect(Rect2(at+Vector2(10+(h>>5)%16,12+(h>>7)%16),Vector2(1,1)),Color(0.62,0.55,0.45,0.7))

# ---------------------------------------------------------------- props

## Tall props for cell `p` (call once per cell inside the row-sorted pass).
## `activity` is the own_dongshi_oyster_day snapshot ({} outside the event/old saves) and `still`
## is reduced motion / photograph mode: the boat is then always the moored final view.
static func draw_props(canvas:CanvasItem,at:Vector2,p:Vector2i,elapsed:float,activity:Dictionary={},still:bool=false)->void:
	if p==TABLE_CELL:draw_oyster_table(canvas,at,activity,elapsed,still)
	if DECOR.has(p):
		match String(DECOR[p]):
			"workshop":
				_workshop(canvas,at)
				draw_bunting(canvas,at,activity,elapsed,still)
			"house":_house(canvas,at)
			"boat":_boat(canvas,at,elapsed,boat_progress(activity,still))
			"racks":_land_racks(canvas,at)
			"shells":_shell_mound(canvas,at)
			"crates":_prop(canvas,at,P_CRATES,48.0,Color(1.0,0.97,0.92))
			"pier_crate":_prop(canvas,at,P_CRATES,32.0,Color(0.96,0.93,0.88),-3.0)
			"post":_post(canvas,at)
			"rowboat":_rowboat(canvas,at)
			"driftwood":_prop(canvas,at,P_DRIFTWOOD,32.0)
			"pine":_prop(canvas,at,P_PINE,64.0,Color(0.92,0.98,0.92))
			"rack":_offshore_rack(canvas,at,p,elapsed)
		return
	var k:=kind(p)
	var h:=_hash(p,11)
	if k==K_GRASS and h%7==0:_tuft(canvas,at,h)
	elif k==K_SAND and h%9==0:_tuft(canvas,at,h)

static func _workshop(canvas:CanvasItem,at:Vector2)->void:
	# Brick-roof workshop from the tea-ceramics sheet, 1.5x, centred on the 6-wide base.
	var texture:=_tex(BUILDINGS_PATH)
	var bottom:=at.y+32.0
	canvas.draw_rect(Rect2(at+Vector2(6,26),Vector2(180,9)),SHADOW)
	if texture==null:
		canvas.draw_rect(Rect2(at+Vector2(4,-92),Vector2(184,118)),Color("b5774f"))
		return
	canvas.draw_texture_rect_region(texture,Rect2(Vector2(at.x,bottom-186.0).round(),Vector2(192,192)),Rect2(128,0,128,128),Color(1.0,0.98,0.94))

static func _house(canvas:CanvasItem,at:Vector2)->void:
	# Small green-roof house standing beside the main workshop (decor only).
	var texture:=_tex(BUILDINGS_PATH)
	var bottom:=at.y+32.0
	canvas.draw_rect(Rect2(at+Vector2(-40,26),Vector2(112,8)),SHADOW)
	if texture==null:return
	canvas.draw_texture_rect_region(texture,Rect2(Vector2(at.x-48.0,bottom-124.0).round(),Vector2(128,128)),Rect2(0,0,128,128),Color(1.0,0.98,0.94))

## Server `boat_progress` (-1 idle, 0..1 return trip) -> the value to draw. Anything non-finite,
## idle, finished (>=1) or any still/reduced-motion view is the plain moored boat (-1).
static func boat_progress(activity:Dictionary,still:bool)->float:
	if still:return -1.0
	var raw:Variant=activity.get("boat_progress",-1.0)
	if not (raw is float or raw is int):return -1.0
	var value:=float(raw)
	return value if is_finite(value) and value>=0.0 and value<1.0 else -1.0

## Cell-unit boat position for progress 0..1: eased glide with a gentle S-curve into the mooring.
static func boat_position(progress:float)->Vector2:
	var t:=clampf(progress,0.0,1.0)
	var e:=1.0-(1.0-t)*(1.0-t)
	return Vector2(lerpf(BOAT_START.x,BOAT_END.x,e),BOAT_END.y+(BOAT_START.y-BOAT_END.y)*(1.0-e)+0.25*sin(PI*e))

static func _boat(canvas:CanvasItem,at:Vector2,elapsed:float,progress:float=-1.0)->void:
	var bob:=roundf(sin(elapsed*1.5))
	var sailing:=progress>=0.0
	var base:=at
	if sailing:base=at+((boat_position(progress)-BOAT_END)*32.0).round()
	var texture:=_tex(VOYAGE_PATH)
	canvas.draw_rect(Rect2(base+Vector2(-6,22),Vector2(44,4)),Color(0.04,0.18,0.22,0.22))
	if texture!=null:
		canvas.draw_texture_rect_region(texture,Rect2((base+Vector2(-8,-18+bob)).round(),Vector2(48,48)),Rect2(48,0,48,48))
	else:
		canvas.draw_rect(Rect2(base+Vector2(-4,8+bob),Vector2(40,12)),Color("a77a4b"))
	if sailing:
		# bow wake trailing behind the glide (toward the start)
		for i in 3:
			var fade:=0.34-0.09*float(i)
			canvas.draw_rect(Rect2(base+Vector2(-14.0-float(i)*9.0,24+(i%2)*2),Vector2(8,1)),Color(0.92,1.0,1.0,fade))
		return
	# mooring line to the pier post at (16,25)/(19,25)
	canvas.draw_line((at+Vector2(2,-4)).round(),(at+Vector2(-8,-30)).round(),Color("d7c79a"),1.0)
	var ripple:=0.18+0.10*sin(elapsed*1.8)
	canvas.draw_rect(Rect2(at+Vector2(-6,24),Vector2(10,1)),Color(0.92,1.0,1.0,ripple))
	canvas.draw_rect(Rect2(at+Vector2(24,26),Vector2(10,1)),Color(0.92,1.0,1.0,ripple))

static func _post(canvas:CanvasItem,at:Vector2)->void:
	var c:=at+Vector2(16,16)
	canvas.draw_rect(Rect2(c+Vector2(-4,-8),Vector2(8,14)),Color("5a3d28"))
	canvas.draw_rect(Rect2(c+Vector2(-5,-10),Vector2(10,4)),Color("7a5636"))
	canvas.draw_rect(Rect2(c+Vector2(-4,-1),Vector2(8,1)),Color("cbb98a"))

static func _shell_mound(canvas:CanvasItem,at:Vector2)->void:
	var o:=at+Vector2(4,17)
	canvas.draw_rect(Rect2(o+Vector2(0,10),Vector2(26,3)),SHADOW)
	canvas.draw_rect(Rect2(o+Vector2(1,6),Vector2(24,6)),SHELL_B)
	canvas.draw_rect(Rect2(o+Vector2(4,2),Vector2(18,6)),SHELL_A)
	canvas.draw_rect(Rect2(o+Vector2(8,0),Vector2(10,4)),SHELL_A)
	for i in 6:
		canvas.draw_rect(Rect2(o+Vector2(3+i*4,3+(i*5)%7),Vector2(2,1)),Color("8f8670"))
	canvas.draw_rect(Rect2(o+Vector2(11,1),Vector2(3,1)),Color.WHITE)

static func _rowboat(canvas:CanvasItem,at:Vector2)->void:
	# Wooden rowboat beached on the mudflat, with a wet tide-line shadow.
	canvas.draw_rect(Rect2(at+Vector2(-12,24),Vector2(56,4)),Color(0.20,0.15,0.11,0.26))
	_prop(canvas,at,P_ROWBOAT,64.0,Color(1.0,0.97,0.92),4.0)

static func _tuft(canvas:CanvasItem,at:Vector2,h:int)->void:
	var c:=at+Vector2(6+h%20,12+(h/7)%14)
	var col:=Color("7d8c4a") if h%2==0 else Color("93a05a")
	canvas.draw_line(c,c+Vector2(-2,-5),col,1.0)
	canvas.draw_line(c,c+Vector2(0,-7),col,1.0)
	canvas.draw_line(c,c+Vector2(2,-4),col,1.0)

# ---- bamboo oyster racks -------------------------------------------------

static func _offshore_rack(canvas:CanvasItem,at:Vector2,p:Vector2i,elapsed:float)->void:
	var scale_factor:=0.75 if p.x<=14 else 0.875
	var size:=Vector2(OYSTER_RACK.get_size())*scale_factor
	var center:=at+Vector2(22,30)
	var wake:=0.20+0.10*sin(elapsed*1.5+float(_hash(p,7)%9))
	canvas.draw_rect(Rect2(center+Vector2(-27,1),Vector2(56,3)),Color(0.05,0.20,0.23,0.30))
	canvas.draw_rect(Rect2(center+Vector2(-23,6),Vector2(21,1)),Color(0.92,1.0,1.0,wake))
	canvas.draw_texture_rect(OYSTER_RACK,Rect2((center-Vector2(size.x*0.5,size.y)).round(),size),false,Color(0.86,0.91,0.91) if p.x<=14 else Color.WHITE)

static func _land_racks(canvas:CanvasItem,at:Vector2)->void:
	var feet:=at.y+30.0
	canvas.draw_rect(Rect2(at.x-28.0,feet-3.0,88,7),Color(0.36,0.27,0.20,0.40))
	canvas.draw_texture(OYSTER_RACK,Vector2(at.x-32.0,feet-64.0).round())

# ---- 東石蚵殼日: keepsake, material tokens, bunting, work table ------------------

## Keepsake raster (32px, rope mount top-centre) or a drawn fallback of the same layout.
static func pendant_icon()->Texture2D:
	var texture:=_tex(PENDANT_PATH)
	if texture!=null:return texture
	if _pendant_fallback==null:
		var img:=Image.create(32,32,false,Image.FORMAT_RGBA8)
		var rope:=Color("8a5a3a")
		for y in range(0,12):
			img.set_pixel(15,y,rope)
			img.set_pixel(16,y,rope)
		_fill_ellipse(img,Vector2(16,16),Vector2(9,5),Color("efe6d2"))
		_fill_ellipse(img,Vector2(16,16),Vector2(5,2),Color("d8c9a8"))
		_fill_ellipse(img,Vector2(16,23),Vector2(6,4),Color("d8c9a8"))
		_fill_ellipse(img,Vector2(16,29),Vector2(2.5,2.5),Color("b5533a"))
		_pendant_fallback=ImageTexture.create_from_image(img)
	return _pendant_fallback

static func _fill_ellipse(img:Image,center:Vector2,radius:Vector2,color:Color)->void:
	for y in range(maxi(0,floori(center.y-radius.y)),mini(img.get_height(),ceili(center.y+radius.y)+1)):
		for x in range(maxi(0,floori(center.x-radius.x)),mini(img.get_width(),ceili(center.x+radius.x)+1)):
			var d:=Vector2((float(x)-center.x)/radius.x,(float(y)-center.y)/radius.y)
			if d.length_squared()<=1.0:img.set_pixel(x,y,color)

## Draw the keepsake in the 32px cell `at` (no animation: world_view adds the sway).
static func draw_pendant(canvas:CanvasItem,at:Vector2,tint:=Color.WHITE)->void:
	canvas.draw_rect(Rect2(at+Vector2(8,29),Vector2(16,3)),Color(0.15,0.10,0.07,0.18*tint.a))
	canvas.draw_texture_rect(pendant_icon(),Rect2(at,Vector2(32,32)),false,tint)

## One material token (id fan/long/round/knot) in `rect`; unknown ids draw nothing.
static func draw_material(canvas:CanvasItem,rect:Rect2,id:String,tint:=Color.WHITE)->void:
	if not MATERIAL_PATHS.has(id):return
	var texture:=_tex(String(MATERIAL_PATHS[id]))
	if texture!=null:
		canvas.draw_texture_rect(texture,rect,false,tint)
		return
	var c:=rect.get_center()
	var s:=minf(rect.size.x,rect.size.y)*0.5
	match id:
		"fan":
			canvas.draw_colored_polygon(PackedVector2Array([c+Vector2(0,s),c+Vector2(-s,-s*0.2),c+Vector2(-s*0.55,-s*0.8),c+Vector2(s*0.55,-s*0.8),c+Vector2(s,-s*0.2)]),SHELL_A*tint)
			canvas.draw_line(c+Vector2(0,s),c+Vector2(0,-s*0.7),SHELL_B*tint,1.0)
		"long":
			canvas.draw_rect(Rect2(c+Vector2(-s*0.4,-s),Vector2(s*0.8,s*2.0)),SHELL_B*tint)
			canvas.draw_rect(Rect2(c+Vector2(-s*0.2,-s*0.8),Vector2(maxf(1.0,s*0.2),s*1.4)),SHELL_A*tint)
		"round":
			canvas.draw_circle(c,s*0.85,SHELL_A*tint)
			canvas.draw_arc(c,s*0.85,0.0,TAU,16,SHELL_B*tint,1.0)
		"knot":
			canvas.draw_circle(c+Vector2(-s*0.35,0),s*0.45,Color("b5533a")*tint)
			canvas.draw_circle(c+Vector2(s*0.35,0),s*0.45,Color("b5533a")*tint)
			canvas.draw_circle(c,s*0.3,Color("7d2f22")*tint)

static func _live(activity:Dictionary)->bool:
	return str(activity.get("phase","")) in LIVE_PHASES

## Seasonal bunting strung under the workshop eave. `at` is the WORKSHOP_CELL top-left.
## Flutter is a 1px flag offset; `still` freezes it on one pose.
static func draw_bunting(canvas:CanvasItem,at:Vector2,activity:Dictionary,elapsed:float,still:bool)->void:
	if not _live(activity):return
	var left:=Vector2(at.x+14.0,at.y+32.0-104.0)
	var width:=162.0
	var count:=12
	var step:=width/float(count)
	var previous:=left
	for i in count+1:
		var x:=float(i)*step
		var point:=left+Vector2(x,6.0*sin(PI*x/width))
		if i>0:canvas.draw_line(previous.round(),point.round(),Color("5a3d28"),1.0)
		previous=point
		if i==count:break
		var mid:=left+Vector2(x+step*0.5,6.0*sin(PI*(x+step*0.5)/width))
		var flutter:=0.0 if still else roundf(sin(elapsed*2.2+float(i)*0.9))
		var color:Color=BUNTING_COLORS[i%BUNTING_COLORS.size()]
		var tip:=mid+Vector2(flutter,9.0)
		canvas.draw_colored_polygon(PackedVector2Array([(mid+Vector2(-step*0.38,0)).round(),(mid+Vector2(step*0.38,0)).round(),tip.round()]),color)
	# a shell-string garland hanging from each end
	for end_x in [14.0,176.0]:
		var top:=Vector2(at.x+end_x,left.y)
		canvas.draw_line(top.round(),(top+Vector2(0,13)).round(),Color("8a5a3a"),1.0)
		canvas.draw_rect(Rect2(top+Vector2(-2,8),Vector2(5,4)),SHELL_A)
		canvas.draw_rect(Rect2(top+Vector2(-1,13),Vector2(3,3)),SHELL_B)

## Work table in front of the shed showing the shared thread. `at` is TABLE_CELL's top-left;
## it is display only (the aisle stays walkable). Slots/stage come straight from the snapshot.
static func draw_oyster_table(canvas:CanvasItem,at:Vector2,activity:Dictionary,elapsed:float,still:bool)->void:
	if not _live(activity):return
	var left:=at+Vector2(-18,0)
	canvas.draw_rect(Rect2(left+Vector2(0,28),Vector2(68,4)),SHADOW)
	for leg_x in [3,61]:
		canvas.draw_rect(Rect2(left+Vector2(leg_x,19),Vector2(4,10)),Color("5a3d28"))
	canvas.draw_rect(Rect2(left+Vector2(0,13),Vector2(68,8)),Color("a77a4b"))
	canvas.draw_rect(Rect2(left+Vector2(0,13),Vector2(68,2)),Color("c39a63"))
	canvas.draw_rect(Rect2(left+Vector2(0,20),Vector2(68,1)),Color("6b4a2e"))
	var phase:=str(activity.get("phase",""))
	var stage:=str(activity.get("stage","idle"))
	var raw:Variant=activity.get("slots",[])
	var slots:Array=raw if raw is Array else []
	var open:=phase=="open" or phase=="replay"
	if not open:
		# before the doors open the four materials just sit out, faded
		for i in 4:
			draw_material(canvas,Rect2(left+Vector2(4+i*16,0),Vector2(14,14)),["fan","long","round","knot"][i],Color(1,1,1,0.6))
		return
	if stage=="threading" or stage=="finished":
		var cord:=PackedVector2Array()
		for i in 4:cord.append((left+Vector2(11+i*16,9.0+1.5*sin(PI*float(i)/3.0))).round())
		canvas.draw_polyline(cord,Color("d7c79a"),1.0)
	for i in 4:
		var rect:=Rect2(left+Vector2(4+i*16,0),Vector2(14,14))
		var id:=str(slots[i]) if i<slots.size() else ""
		if id=="":
			canvas.draw_rect(rect.grow(-1.0),Color(0.96,0.93,0.84,0.34),false,1.0)
		else:
			draw_material(canvas,rect,id)
	if stage=="finished":
		var lift:=0.0 if still else roundf(sin(elapsed*1.6))
		canvas.draw_texture_rect(pendant_icon(),Rect2(left+Vector2(21,-30+lift),Vector2(26,26)),false)
		if bool(activity.get("can_claim",false)) and not bool(activity.get("claimed",false)):
			for i in 3:
				var glow:=0.85 if still else 0.5+0.5*sin(elapsed*3.0+float(i)*2.1)
				canvas.draw_rect(Rect2(left+Vector2(16+i*18,-34+(i%2)*8),Vector2(2,2)),Color(1.0,0.96,0.78,glow))
