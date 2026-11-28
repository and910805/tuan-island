extends RefCounted
## Painter for the 32px 新竹・南寮漁港 breezy coastal arrival (display only, no collision).
## Pure drawing: no draw_set_transform, so everything follows the WorldView zoom/camera and every
## position is a whole pixel on the TILE=32 grid (`at = origin + Vector2(cell) * 32`).
## Every pixel comes from existing rasters: village-preview terrain/props, tea-ceramics buildings
## (the two cottages are re-coloured once into white-wash / blue-roof sheds), life-art crop sheet,
## ui-life station sign. A missing raster simply draws nothing (ground tiles fall back to flat colour).
## `elapsed` drives only small, soft water/breeze motion (quantised to whole pixels). Pass 0.0 for
## reduced motion / photograph mode and everything holds one calm, finished pose.
##
## Geometry (nanliao_harbor.gd): BOUNDS Rect2i(14,14,47,26); terrain(p) roles water / sand / path /
## grass / field / stones / outside; open sea west of x18; sites craft(45,25) wind(33,26) field(25,27)
## station(52,27); props office Rect2i(51,22,5,4), workshop Rect2i(42,21,6,4).
## The geometry script is loaded lazily; if it (or its terrain query) is missing the same layout from
## the contract above is used, so this file never fails to parse.
##
## Contract:
##   ground(canvas,at,cell,elapsed)          one ground cell
##   draw_row(canvas,origin,y,from_x,to_x)   everything standing on row y, call once per row in y order
##                                           (breeze phase = the elapsed of the latest ground() call)
##   picture(site)->Texture2D                112x96 nearest-friendly vignette for "craft"/"wind"/"field"

const GEOMETRY_PATH:="res://scripts/nanliao_harbor.gd"
const Tide:=preload("res://scripts/nanliao_tide_fair.gd")
const TIDE_LAMP:=preload(Tide.LAMP_PATH)
const TERRAIN_PATH:="res://assets/village-preview/terrain.png"
const PROPS_PATH:="res://assets/village-preview/props.png"
const BUILDINGS_PATH:="res://assets/tea-ceramics/buildings.png"
const STATION_SIGN_PATH:="res://assets/ui-life/handcarved-home-sign.png"

const BOUNDS:=Rect2i(14,14,47,26)
const SEA_EDGE:=18                       # cells with x < 18 are open sea
const OFFICE:=Rect2i(51,22,5,4)
const WORKSHOP:=Rect2i(42,21,6,4)
const SITES:={"craft":Vector2i(45,25),"wind":Vector2i(33,26),"field":Vector2i(25,27),"station":Vector2i(52,27)}
const SITE_IDS:=["craft","wind","field"]

## Concrete sea steps going down into the water at the south-west shore (display on sand/stone cells).
const STEPS:=Rect2i(18,30,4,3)
## Wave-break rocks standing in the sea.
const WAVE_ROCKS:=[Vector2i(16,22),Vector2i(15,26),Vector2i(16,28),Vector2i(15,34),Vector2i(16,36),Vector2i(15,19)]
const NET_RACK:=Vector2i(39,23)           # two cells wide, left of the workshop
const ROWBOAT:=Vector2i(19,34)
const DRIFTWOOD:=Vector2i(20,22)
const WAYPOST:=Vector2i(53,28)
const WIND_CANDIDATES:=[Vector2i(34,24),Vector2i(32,24),Vector2i(34,28),Vector2i(32,28)]

# village-preview/terrain.png, 4x4 cells of 32px.
const T_GRASS:=0
const T_GRASS_LIGHT:=1
const T_CLAY:=4
const T_SAND:=5
const T_SOIL:=6
const T_WATER:=8
const T_SHALLOW:=9
const T_PLANK:=10
const T_COBBLE:=11
const T_GRASS_FLECK:=12
const T_GRASS_DARK:=13
const T_DRY_CLAY:=14

# village-preview/props.png, 4x4 cells of 64px.
const P_PINE:=1
const P_HYDRANGEA:=4
const P_SHRUB:=5
const P_ROCK:=6
const P_GRASS:=7
const P_CRATES:=10
const P_BENCH:=11
const P_ROWBOAT:=13
const P_DRIFTWOOD:=14
const P_WAYPOST:=15


const SHADOW:=Color(0.10,0.07,0.05,0.22)
const WOOD:=Color("8a5a3a")
const WOOD_LIGHT:=Color("c39a63")
const WOOD_DARK:=Color("5a3d28")
const WHITE_WASH:=Color("f1ede2")
const SEA_BLUE:=Color("4f86b8")
const SEA_BLUE_DARK:=Color("2f5f91")
const SOCK_COLORS:=[Color("e8735b"),Color("f4ecd8")]
const GRASS_TINT:=Color(0.86,0.94,0.64)
const PICTURE_SIZE:=Vector2i(112,96)
const ROOF_BOTTOM:=64                     # cottage sheet rows above this are roof
const WALL_BOTTOM:=118

static var _cache:Dictionary={}
static var _images:Dictionary={}
static var _building_images:Dictionary={}
static var _building_textures:Dictionary={}
static var _pictures:Dictionary={}
static var _role_cache:Dictionary={}
static var _geo_loaded:=false
static var _geo_script:Script=null
static var _geo_method:=""
static var _phase:=0.0
static var _wind_cell_cache:=Vector2i(-1,-1)
static var _wind_cell_ready:=false

# ---------------------------------------------------------------- assets

static func _tex(path:String)->Texture2D:
	if _cache.has(path):return _cache[path]
	var texture:Texture2D=null
	if ResourceLoader.exists(path):texture=load(path) as Texture2D
	_cache[path]=texture
	return texture

static func _image(path:String)->Image:
	if _images.has(path):return _images[path]
	var image:Image=null
	var texture:=_tex(path)
	if texture!=null:
		image=texture.get_image()
		if image!=null and not image.is_empty():
			if image.is_compressed():image.decompress()
			if image.get_format()!=Image.FORMAT_RGBA8:image.convert(Image.FORMAT_RGBA8)
		else:
			image=null
	_images[path]=image
	return image

static func _hash(p:Vector2i,salt:int=0)->int:
	return int(((p.x*73856093) ^ (p.y*19349663) ^ (salt*83492791)) & 0x7fffffff)

static func _noise(x:float,y:float,salt:int)->float:
	var x0:=floori(x)
	var y0:=floori(y)
	var fx:=x-float(x0)
	var fy:=y-float(y0)
	fx=fx*fx*(3.0-2.0*fx)
	fy=fy*fy*(3.0-2.0*fy)
	var a:=float(_hash(Vector2i(x0,y0),salt)%1000)/1000.0
	var b:=float(_hash(Vector2i(x0+1,y0),salt)%1000)/1000.0
	var c:=float(_hash(Vector2i(x0,y0+1),salt)%1000)/1000.0
	var d:=float(_hash(Vector2i(x0+1,y0+1),salt)%1000)/1000.0
	return lerpf(lerpf(a,b,fx),lerpf(c,d,fx),fy)

static func _fallback(index:int)->Color:
	match index:
		T_CLAY,T_SAND,T_DRY_CLAY:return Color("d8c08f")
		T_SOIL:return Color("8a7660")
		T_WATER,T_SHALLOW:return Color("6fb0b6")
		T_PLANK:return Color("a07a4b")
		T_COBBLE:return Color("a89f90")
	return Color("a9b97c")

## Terrain tile (32px) or a sub-rectangle of it, `local` in tile pixels.
static func _tile(canvas:CanvasItem,at:Vector2,index:int,tint:=Color.WHITE,local:=Rect2(0,0,32,32))->void:
	var texture:=_tex(TERRAIN_PATH)
	if texture==null:
		canvas.draw_rect(Rect2(at+local.position,local.size),_fallback(index)*tint)
		return
	var source:=Rect2(Vector2((index%4)*32,(index>>2)*32)+local.position,local.size)
	canvas.draw_texture_rect_region(texture,Rect2(at+local.position,local.size),source,tint)

## Village prop (64px frame) scaled to `size`, bottom-centre on the cell feet (frame bottom 3px under the cell bottom).
static func _prop(canvas:CanvasItem,at:Vector2,index:int,size:float=64.0,tint:=Color.WHITE,dx:float=0.0,dy:float=0.0)->void:
	var texture:=_tex(PROPS_PATH)
	if texture==null:return
	var pos:=(at+Vector2(16.0-size*0.5+dx,29.0-size+dy)).round()
	canvas.draw_texture_rect_region(texture,Rect2(pos,Vector2(size,size)),Rect2((index%4)*64,(index>>2)*64,64,64),tint)

static func _soft_shadow(canvas:CanvasItem,rect:Rect2)->void:
	canvas.draw_rect(Rect2(rect.position.round(),rect.size.round()),SHADOW)

static func draw_watch_seat(canvas:CanvasItem,at:Vector2)->void:
	_prop(canvas,at,P_BENCH,44.0,Color("eed9b8"),0.0,-3.0)

# ---------------------------------------------------------------- geometry / roles

static func _load_geometry()->void:
	if _geo_loaded:return
	_geo_loaded=true
	if not ResourceLoader.exists(GEOMETRY_PATH):return
	var script:=load(GEOMETRY_PATH) as Script
	if script==null:return
	var names:Array=[]
	for info:Dictionary in script.get_script_method_list():
		names.append(String(info.get("name","")))
	for candidate:String in ["terrain","terrain_at","role"]:
		if candidate in names:
			_geo_script=script
			_geo_method=candidate
			return

## Layout from the contract, used when nanliao_harbor.gd is not available.
static func _fallback_role(p:Vector2i)->String:
	if not BOUNDS.has_point(p):return "outside"
	if p.x<SEA_EDGE:return "water"
	if STEPS.has_point(p):return "stones"
	if p.x<22:return "sand"
	if p.y>=25 and p.y<=26:return "path"
	if Rect2i(22,27,7,4).has_point(p):return "field"
	return "grass"

static func _raw_role(p:Vector2i)->String:
	_load_geometry()
	var role:=""
	if _geo_script!=null:
		role=String(_geo_script.call(_geo_method,p))
	else:
		role=_fallback_role(p)
	match role:
		"water","sand","path","grass","field","stones","pier","outside":return role
	return "grass"

## Normalised role. Outside the district: open sea west of x18, then dune/windbreak.
static func _role(p:Vector2i)->String:
	if not BOUNDS.has_point(p):return "outside"
	if _role_cache.has(p):return _role_cache[p]
	var role:=_raw_role(p)
	if role=="outside":role="grass"
	_role_cache[p]=role
	return role

static func _is_water(p:Vector2i)->bool:
	var role:=_role(p)
	return role=="water" or (role=="outside" and p.x<SEA_EDGE)

static func _footprint_near(p:Vector2i,margin:int)->bool:
	return OFFICE.grow(margin).has_point(p) or WORKSHOP.grow(margin).has_point(p)

## Distance in cells outside the district rectangle (0 inside).
static func _depth(p:Vector2i)->int:
	var dx:=maxi(maxi(BOUNDS.position.x-p.x,p.x-(BOUNDS.end.x-1)),0)
	var dy:=maxi(maxi(BOUNDS.position.y-p.y,p.y-(BOUNDS.end.y-1)),0)
	return maxi(dx,dy)

## Cells in from the district border (0 = border row/column); negative outside.
static func _edge(p:Vector2i)->int:
	if not BOUNDS.has_point(p):return -_depth(p)
	return mini(mini(p.x-BOUNDS.position.x,BOUNDS.end.x-1-p.x),mini(p.y-BOUNDS.position.y,BOUNDS.end.y-1-p.y))

## True where small decor may stand without touching a walkway, a site or a building.
static func _clear(p:Vector2i)->bool:
	if _footprint_near(p,2) or STEPS.grow(1).has_point(p):return false
	for site:Vector2i in SITES.values():
		if absi(site.x-p.x)<=2 and absi(site.y-p.y)<=2:return false
	var role:=_role(p)
	return role=="grass" or role=="sand" or role=="outside"

static func _stand_ok(p:Vector2i)->bool:
	var role:=_role(p)
	return (role=="grass" or role=="sand" or role=="stones") and not OFFICE.has_point(p) and not WORKSHOP.has_point(p)

static func _wind_cell()->Vector2i:
	if _wind_cell_ready:return _wind_cell_cache
	_wind_cell_ready=true
	_wind_cell_cache=Vector2i(-1,-1)
	for candidate:Vector2i in WIND_CANDIDATES:
		if _stand_ok(candidate):
			_wind_cell_cache=candidate
			break
	return _wind_cell_cache

# ---------------------------------------------------------------- ground

static func ground(canvas:CanvasItem,at:Vector2,cell:Vector2i,elapsed:float)->void:
	_phase=elapsed
	var origin:=at.round()
	var role:=_role(cell)
	if _is_water(cell):
		_water(canvas,origin,cell,elapsed)
	else:
		match role:
			"sand":_sand(canvas,origin,cell,elapsed)
			"path":_path(canvas,origin,cell)
			"field":_field(canvas,origin,cell)
			"stones":_stones(canvas,origin,cell,elapsed)
			"pier":_tile(canvas,origin,T_PLANK)
			"outside":_outside(canvas,origin,cell,elapsed)
			_:_grass(canvas,origin,cell)
		if STEPS.has_point(cell) and role!="pier":_step(canvas,origin,cell,elapsed)
	if cell in WAVE_ROCKS:_rock_wash(canvas,origin,cell,elapsed)

## Whole-pixel wobble in [-amount, amount], a pure function of the breeze phase.
static func _wob(elapsed:float,speed:float,phase:float,amount:float)->float:
	return roundf(sin(elapsed*speed+phase)*amount)

static func _water(canvas:CanvasItem,at:Vector2,p:Vector2i,elapsed:float)->void:
	var h:=_hash(p)
	var depth:=clampf(float(SEA_EDGE-1-p.x)/5.0,0.0,1.0)
	_tile(canvas,at,T_SHALLOW if depth<0.34 else T_WATER,Color(0.82,0.97,0.93).lerp(Color(0.60,0.80,0.92),depth))
	var drift:=_wob(elapsed,0.8,float(h%11),2.0)
	var line:=Color(0.93,1.0,1.0,0.20+0.12*depth)
	canvas.draw_rect(Rect2(at+Vector2(4+h%8+drift,6+(h>>3)%6),Vector2(10+h%8,1)),line)
	if h%2==0:canvas.draw_rect(Rect2(at+Vector2(8+(h>>5)%9-drift,19+(h>>4)%7),Vector2(8+(h>>6)%9,1)),line)
	var twinkle:=0.5+0.5*sin(elapsed*1.3+float(h%13))
	if twinkle>0.72:
		var x:=float(_hash(p,3)%20)+4.0
		var y:=float(_hash(p,5)%22)+4.0
		canvas.draw_rect(Rect2(at+Vector2(x,y),Vector2(3,1)),Color(0.95,1.0,1.0,0.42*twinkle))
	if not _is_water(p+Vector2i.RIGHT):_foam(canvas,at,p,elapsed)

static func _foam(canvas:CanvasItem,at:Vector2,p:Vector2i,elapsed:float)->void:
	var wob:=_wob(elapsed,1.3,float(p.y)*0.9,2.0)
	for seg in 4:
		var gap:=_hash(p,seg+20)%3
		canvas.draw_rect(Rect2(at+Vector2(22+wob-gap,seg*8+1),Vector2(10-wob+gap,5+seg%2)),Color(0.94,1.0,0.97,0.52))
	canvas.draw_rect(Rect2(at+Vector2(12+wob,4+_hash(p,9)%20),Vector2(7,1)),Color(0.94,1.0,0.97,0.26))
	canvas.draw_rect(Rect2(at+Vector2(8-wob,14+_hash(p,10)%14),Vector2(6,1)),Color(0.94,1.0,0.97,0.18))

static func _sand(canvas:CanvasItem,at:Vector2,p:Vector2i,elapsed:float)->void:
	var h:=_hash(p)
	_tile(canvas,at,T_SAND,Color(0.98,0.93,0.80).darkened(float(h%4)*0.012))
	if h%3==0:
		canvas.draw_rect(Rect2(at+Vector2(4+h%22,6+(h>>3)%20),Vector2(2,1)),Color(0.97,0.94,0.85,0.85))
		if h%2==0:canvas.draw_rect(Rect2(at+Vector2(10+(h>>5)%16,12+(h>>7)%16),Vector2(1,1)),Color(0.62,0.55,0.45,0.7))
	if h%5==0: # wind ripples
		canvas.draw_rect(Rect2(at+Vector2(3+h%6,9+(h>>2)%6),Vector2(13+h%8,1)),Color(0.80,0.70,0.52,0.30))
		canvas.draw_rect(Rect2(at+Vector2(11+(h>>3)%7,22-(h>>4)%5),Vector2(9+h%7,1)),Color(1.0,0.97,0.88,0.34))
	if _is_water(p+Vector2i.LEFT): # wet sand where the wash reaches
		var wob:=_wob(elapsed,1.3,float(p.y)*0.9,2.0)
		canvas.draw_rect(Rect2(at,Vector2(7+wob,32)),Color(0.45,0.40,0.30,0.16))
		canvas.draw_rect(Rect2(at+Vector2(7+wob,0),Vector2(1,32)),Color(0.98,1.0,0.96,0.22))
	_lip(canvas,at,p,T_GRASS,Color(0.84,0.93,0.62),["grass"])

static func _grass(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	var h:=_hash(p)
	var n:=_noise(float(p.x)*0.31,float(p.y)*0.31,5)
	var salt_burn:=clampf(1.0-float(p.x-SEA_EDGE)/14.0,0.0,1.0) # wind-bleached nearer the sea
	var tint:=Color(0.86,0.94,0.64).lerp(Color(0.76,0.90,0.62),n).lerp(Color(0.92,0.92,0.64),salt_burn*0.45)
	tint=tint.darkened(float(h%5)*0.012)
	var index:=T_GRASS
	if h%23==0:index=T_GRASS_FLECK
	elif h%7==0:index=T_GRASS_LIGHT
	elif h%11==0:index=T_GRASS_DARK
	_tile(canvas,at,index,tint)
	if h%13==0:_tile(canvas,at,T_GRASS_LIGHT,Color(1.0,1.0,0.80,0.5),Rect2(3+h%14,5+(h>>3)%16,14,8))
	_lip(canvas,at,p,T_SAND,Color(0.97,0.91,0.76),["sand"])

static func _outside(canvas:CanvasItem,at:Vector2,p:Vector2i,elapsed:float)->void:
	if p.x<SEA_EDGE:
		_water(canvas,at,p,elapsed)
	elif p.x<SEA_EDGE+2:
		_sand(canvas,at,p,elapsed)
	else:
		var n:=_noise(float(p.x)*0.19,float(p.y)*0.19,17)
		var h:=_hash(p)
		_tile(canvas,at,T_GRASS_DARK if h%5 else T_GRASS,Color(0.70,0.84,0.56).lerp(Color(0.58,0.74,0.52),n))

static func _path(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	var h:=_hash(p)
	var n:=_noise(float(p.x)*0.55,float(p.y)*0.55,3)
	_tile(canvas,at,T_CLAY if n>0.35 else T_DRY_CLAY,Color(0.98,0.90,0.76).lerp(Color(0.92,0.86,0.72),n))
	var west:=_role(p+Vector2i.LEFT)=="path"
	var east:=_role(p+Vector2i.RIGHT)=="path"
	var north:=_role(p+Vector2i.UP)=="path"
	var south:=_role(p+Vector2i.DOWN)=="path"
	var rut:=Color(0.42,0.28,0.17,0.22)
	if west and east and not (north and south):
		canvas.draw_rect(Rect2(at+Vector2(0,10+h%2),Vector2(32 if h%7 else 22,1)),rut)
		canvas.draw_rect(Rect2(at+Vector2(0,21+h%2),Vector2(32 if h%5 else 26,1)),rut)
	elif north and south and not (west and east):
		canvas.draw_rect(Rect2(at+Vector2(10+h%2,0),Vector2(1,32 if h%7 else 22)),rut)
		canvas.draw_rect(Rect2(at+Vector2(21+h%2,0),Vector2(1,32 if h%5 else 26)),rut)
	if h%3==0: # sand blown across the lane, pebbles
		canvas.draw_rect(Rect2(at+Vector2(3+h%24,5+(h>>3)%22),Vector2(2,1)),Color(0.98,0.95,0.84,0.85))
		canvas.draw_rect(Rect2(at+Vector2(8+(h>>5)%20,14+(h>>7)%14),Vector2(1,1)),Color(0.46,0.34,0.24,0.7))
	_lip(canvas,at,p,T_GRASS,Color(0.82,0.92,0.60),["grass"])
	_lip(canvas,at,p,T_SAND,Color(0.97,0.91,0.76),["sand"])

static func _stones(canvas:CanvasItem,at:Vector2,p:Vector2i,elapsed:float)->void:
	var h:=_hash(p)
	_tile(canvas,at,T_COBBLE,Color(0.93,0.95,0.97).darkened(float(h%4)*0.02))
	if h%4==0:canvas.draw_rect(Rect2(at+Vector2(3+h%20,4+(h>>3)%22),Vector2(5,2)),Color(0.46,0.58,0.36,0.55)) # moss
	if _is_water(p+Vector2i.LEFT):
		var wob:=_wob(elapsed,1.3,float(p.y)*0.9,2.0)
		canvas.draw_rect(Rect2(at,Vector2(6+wob,32)),Color(0.20,0.30,0.38,0.22))
		canvas.draw_rect(Rect2(at+Vector2(6+wob,0),Vector2(2,32)),Color(0.96,1.0,0.98,0.42))

## Open lawn rinsed with salt spray, kept clear for the festival.
static func _field(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	var h:=_hash(p)
	_tile(canvas,at,T_GRASS,Color(0.91,1.0,0.76).darkened(float(h%5)*0.012))
	if h%19==0:
		_tile(canvas,at,T_GRASS_FLECK,Color(0.92,1.0,0.79),Rect2(8+h%10,6+(h>>3)%10,12,8))
	_lip(canvas,at,p,T_GRASS,Color(0.83,0.95,0.69),["grass"])

## Ragged strip of tile `index` along each side whose neighbour role is in `roles`.
static func _lip(canvas:CanvasItem,at:Vector2,p:Vector2i,index:int,tint:Color,roles:Array)->void:
	for side in 4:
		var offset:=Vector2i.ZERO
		match side:
			0:offset=Vector2i.UP
			1:offset=Vector2i.DOWN
			2:offset=Vector2i.LEFT
			_:offset=Vector2i.RIGHT
		if _is_water(p+offset) or not (_role(p+offset) in roles):continue
		for seg in 8:
			var depth:=2+_hash(p,side*8+seg+40)%4
			var local:Rect2
			match side:
				0:local=Rect2(seg*4,0,4,depth)
				1:local=Rect2(seg*4,32-depth,4,depth)
				2:local=Rect2(0,seg*4,depth,4)
				_:local=Rect2(32-depth,seg*4,depth,4)
			_tile(canvas,at,index,tint,local)

## One tread of the sea steps: pale concrete stepping down to the west, the lowest tread awash.
static func _step(canvas:CanvasItem,at:Vector2,p:Vector2i,elapsed:float)->void:
	var level:=p.x-STEPS.position.x                      # 0 = lowest (west), 3 = top
	var shade:=0.06*float(STEPS.size.x-1-level)
	_tile(canvas,at,T_COBBLE,Color(0.97,0.97,0.94).darkened(shade))
	canvas.draw_rect(Rect2(at+Vector2(26,0),Vector2(6,32)),Color(1.0,1.0,0.96,0.55))    # tread lip catches the light
	canvas.draw_rect(Rect2(at+Vector2(0,0),Vector2(3,32)),Color(0.16,0.20,0.24,0.40))    # riser shadow
	canvas.draw_rect(Rect2(at+Vector2(3,0),Vector2(2,32)),Color(0.16,0.20,0.24,0.18))
	if level==0:
		var wob:=_wob(elapsed,1.3,float(p.y)*0.9,2.0)
		canvas.draw_rect(Rect2(at,Vector2(9+wob,32)),Color(0.62,0.82,0.90,0.40))
		canvas.draw_rect(Rect2(at+Vector2(9+wob,0),Vector2(2,32)),Color(0.96,1.0,0.98,0.50))

## White wash ring around a wave-break rock (the rock itself is a row-sorted sprite).
static func _rock_wash(canvas:CanvasItem,at:Vector2,p:Vector2i,elapsed:float)->void:
	var wob:=_wob(elapsed,1.1,float(_hash(p,4)%9),1.0)
	canvas.draw_rect(Rect2(at+Vector2(2-wob,22),Vector2(28+2*wob,3)),Color(0.95,1.0,0.98,0.40))
	canvas.draw_rect(Rect2(at+Vector2(-2,26+wob),Vector2(36,1)),Color(0.95,1.0,0.98,0.26))

# ---------------------------------------------------------------- rows

## Everything whose feet are on row `y`, for cells x in [from_x,to_x) (wide sprites are culled by extent).
static func draw_row(canvas:CanvasItem,origin:Vector2,y:int,from_x:int,to_x:int,wind:float)->void:
	var base:=origin.round()
	for x in range(from_x-2,to_x+2):
		_cell_decor(canvas,base+Vector2(x,y)*32.0,Vector2i(x,y),wind)
	if OFFICE.end.y-1==y and _overlaps(OFFICE,from_x,to_x):_office(canvas,base)
	if WORKSHOP.end.y-1==y and _overlaps(WORKSHOP,from_x,to_x):_workshop(canvas,base)

static func _overlaps(rect:Rect2i,from_x:int,to_x:int)->bool:
	return rect.end.x+2>=from_x and rect.position.x-2<=to_x

static func _cell_decor(canvas:CanvasItem,at:Vector2,p:Vector2i,wind:float)->void:
	if p==SITES["station"]:
		var board:=_tex(STATION_SIGN_PATH)
		if board!=null:canvas.draw_texture_rect(board,Rect2(at+Vector2(0,-4),Vector2(32,24)),false)
		return
	if p==_wind_cell():
		_windsock(canvas,at,wind)
		return
	if p==WAYPOST and _stand_ok(p):
		_prop(canvas,at,P_WAYPOST,48.0,Color(0.90,0.95,1.0))
		return
	if p==NET_RACK and _stand_ok(p) and _stand_ok(p+Vector2i.RIGHT):
		_net_rack(canvas,at)
		return
	if p==ROWBOAT and _stand_ok(p):
		_soft_shadow(canvas,Rect2(at+Vector2(-10,22),Vector2(52,5)))
		_prop(canvas,at,P_ROWBOAT,56.0,Color(0.92,0.97,1.0),0.0,3.0)
		return
	if p==DRIFTWOOD and _stand_ok(p):
		_prop(canvas,at,P_DRIFTWOOD,34.0)
		return
	if p in WAVE_ROCKS and _is_water(p):
		_prop(canvas,at,P_ROCK,46.0,Color(0.84,0.91,0.95),0.0,7.0)
		return
	if STEPS.has_point(p) and (p.y==STEPS.position.y or p.y==STEPS.end.y-1):
		_rail(canvas,at,p)
		return
	_plants(canvas,at,p)

## Small coastal plants only at the district edges and never on a walkway, site or building.
static func _plants(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	var edge:=_edge(p)
	if edge>3 or not _clear(p):return
	var h:=_hash(p,41)
	var role:=_role(p)
	if role=="outside":
		if p.x<SEA_EDGE:return
		# 木麻黃 windbreak behind the dunes, sparse
		if _depth(p)>=2 and h%11==0:
			_prop(canvas,at,P_PINE,64.0+float((h>>8)%3)*8.0,Color(0.80,0.92,0.84))
			return
	var rate:=9 if edge<0 else (4 if edge==0 else (7 if edge==1 else 12))
	if h%rate!=0:return
	var pick:=(h>>4)%6
	if role=="sand" or (role=="outside" and p.x<SEA_EDGE+2):
		match pick:
			0,1:_prop(canvas,at,P_GRASS,36.0,Color(1.0,0.96,0.78),float((h>>9)%9)-4.0)
			2:_prop(canvas,at,P_DRIFTWOOD,30.0,Color.WHITE,float((h>>9)%9)-4.0)
			3:_prop(canvas,at,P_ROCK,26.0,Color(0.92,0.94,0.96),float((h>>9)%9)-4.0)
			_:_tuft(canvas,at,h,Color("b7b26a"))
		return
	match pick:
		0:_prop(canvas,at,P_SHRUB,38.0,Color(0.86,0.96,0.82),float((h>>9)%7)-3.0)
		1:_prop(canvas,at,P_HYDRANGEA,30.0,Color(0.80,0.88,1.0),float((h>>9)%7)-3.0)
		2:_prop(canvas,at,P_GRASS,36.0,Color(0.92,1.0,0.86),float((h>>9)%9)-4.0)
		3:_prop(canvas,at,P_ROCK,24.0,Color(0.90,0.94,0.92),float((h>>9)%9)-4.0)
		_:_tuft(canvas,at,h,Color("7d8c4a"))

## Grass tuft leaning with the breeze (1px tip sway).
static func _tuft(canvas:CanvasItem,at:Vector2,h:int,color:Color)->void:
	var c:=at+Vector2(6+h%20,18+(h/7)%10)
	var sway:=_wob(_phase,1.6,float(h%7),1.0)
	var light:=color.lightened(0.18)
	canvas.draw_line(c,c+Vector2(-2+sway,-5),color,1.0)
	canvas.draw_line(c,c+Vector2(0+sway,-7),light,1.0)
	canvas.draw_line(c,c+Vector2(2+sway,-4),color,1.0)

# ---- wind sock -----------------------------------------------------------

## Cloth rings of the sock relative to the pole top; `gust` 0..1 lifts it out of its droop.
static func _sock_parts(gust:float)->Array:
	var parts:Array=[[Rect2i(2,0,2,10),WOOD_DARK]]
	for i in 4:
		var tall:=10-i*2
		var droop:=roundi((1.0-gust)*float(2+i*3))
		parts.append([Rect2i(4+i*7,5-tall/2+droop,7,tall),SOCK_COLORS[i%2]])
	return parts

static func _windsock(canvas:CanvasItem,at:Vector2,wind:float)->void:
	var foot:=at+Vector2(15,30)
	var top:=foot+Vector2(0,-60)
	var gust:=clampf(wind+0.05*sin(_phase*1.3),0.0,1.0)
	_soft_shadow(canvas,Rect2(foot+Vector2(-9,-2),Vector2(20,4)))
	canvas.draw_rect(Rect2(foot+Vector2(-5,-5),Vector2(10,5)),Color("b9b3a4"))
	canvas.draw_rect(Rect2(foot+Vector2(-5,-5),Vector2(10,1)),Color("e7e2d4"))
	canvas.draw_rect(Rect2(top+Vector2(-1,0),Vector2(3,56)),WHITE_WASH)
	canvas.draw_rect(Rect2(top+Vector2(1,0),Vector2(1,56)),Color("b9c4cc"))
	for band in 3:
		canvas.draw_rect(Rect2(top+Vector2(-1,14+band*14),Vector2(3,4)),SEA_BLUE)
	for part:Array in _sock_parts(gust):
		var rect:Rect2i=part[0]
		canvas.draw_rect(Rect2(top+Vector2(rect.position),Vector2(rect.size)),part[1])

# ---- sea rail ------------------------------------------------------------

## White pipe rail along both long sides of the sea steps; one post per cell.
static func _rail(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	var north:=p.y==STEPS.position.y
	var foot_y:=at.y+(5.0 if north else 30.0)
	var pipe_y:=foot_y-13.0
	canvas.draw_rect(Rect2(Vector2(at.x,pipe_y),Vector2(32,2)),WHITE_WASH)
	canvas.draw_rect(Rect2(Vector2(at.x,pipe_y+2.0),Vector2(32,1)),SEA_BLUE_DARK)
	canvas.draw_rect(Rect2(Vector2(at.x,pipe_y+7.0),Vector2(32,1)),Color(0.93,0.93,0.88,0.75))
	var post_x:=at.x+(3.0 if p.x==STEPS.position.x else 14.0)
	canvas.draw_rect(Rect2(Vector2(post_x+1.0,foot_y-1.0),Vector2(5,2)),SHADOW)
	canvas.draw_rect(Rect2(Vector2(post_x,pipe_y-1.0),Vector2(3,15)),WHITE_WASH)
	canvas.draw_rect(Rect2(Vector2(post_x+2.0,pipe_y-1.0),Vector2(1,15)),Color("a9b8c2"))
	canvas.draw_rect(Rect2(Vector2(post_x,pipe_y-2.0),Vector2(3,2)),SEA_BLUE)

# ---- fishing net rack -----------------------------------------------------

static func _net_rack(canvas:CanvasItem,at:Vector2)->void:
	var foot:=at+Vector2(0,30)
	var sway:=_wob(_phase,1.1,0.4,1.0)
	_soft_shadow(canvas,Rect2(foot+Vector2(2,-2),Vector2(60,4)))
	for post_x in [3,57]:
		canvas.draw_rect(Rect2(foot+Vector2(post_x,-36),Vector2(4,36)),WOOD)
		canvas.draw_rect(Rect2(foot+Vector2(post_x,-36),Vector2(1,36)),WOOD_LIGHT)
	canvas.draw_rect(Rect2(foot+Vector2(2,-37),Vector2(60,3)),WOOD_LIGHT)
	canvas.draw_rect(Rect2(foot+Vector2(2,-35),Vector2(60,1)),WOOD_DARK)
	var mesh:=Color(0.80,0.88,0.92,0.78)
	for i in 11:
		var x:=9.0+float(i)*4.6
		var drop:=22.0+4.0*sin(float(i)*0.9)
		var bend:=float(sway)*float(i%2)
		canvas.draw_line((foot+Vector2(x,-33)).round(),(foot+Vector2(x+bend,-33.0+drop)).round(),mesh,1.0)
	for row in 3:
		var y:=-29.0+float(row)*7.0
		canvas.draw_line((foot+Vector2(9,y)).round(),(foot+Vector2(58+sway,y+2.0)).round(),mesh,1.0)
	for i in 5:
		var fx:=12.0+float(i)*10.5
		canvas.draw_rect(Rect2((foot+Vector2(fx,-13.0+float(i%2)*3.0)).round(),Vector2(3,3)),Color("e8735b") if i%2==0 else WHITE_WASH)

# ---------------------------------------------------------------- buildings

## Bottom edge centre of a footprint in canvas pixels.
static func _feet(origin:Vector2,rect:Rect2i)->Vector2:
	return origin+Vector2((float(rect.position.x)+float(rect.size.x)*0.5)*32.0,float(rect.end.y)*32.0)

## Cottage sheet (128px cells: 0 green-roof house, 1 brick workshop, 2 kiln shed) re-coloured once:
## terracotta roof tiles become sea blue; for the office the orange brick walls become lime-wash white.
## Dark wood (doors, frames, shelves), plants and pots keep their original colour as the wood accents.
static func _building_image(kind:int)->Image:
	if _building_images.has(kind):return _building_images[kind]
	var part:Image=null
	var sheet:=_image(BUILDINGS_PATH)
	if sheet!=null:
		var region:=Rect2i(128*kind,0,128,128).intersection(Rect2i(Vector2i.ZERO,sheet.get_size()))
		if region.size.x>0 and region.size.y>0:
			part=sheet.get_region(region)
			_recolor(part,kind==1)
	_building_images[kind]=part
	return part

static func _recolor(part:Image,whitewash:bool)->void:
	for y in part.get_height():
		for x in part.get_width():
			var c:=part.get_pixel(x,y)
			if c.a<0.1:continue
			if not ((c.h<0.11 or c.h>0.96) and c.s>0.32):continue
			if y<ROOF_BOTTOM:
				part.set_pixel(x,y,Color.from_hsv(0.585,clampf(c.s*0.72,0.28,0.62),minf(1.0,c.v*0.98+0.08),c.a))
			elif whitewash and y<WALL_BOTTOM and c.v>=0.58:
				part.set_pixel(x,y,Color.from_hsv(0.11,clampf(0.05+(c.s-0.3)*0.12,0.03,0.12),minf(1.0,0.60+c.v*0.42),c.a))

static func _building_texture(kind:int)->Texture2D:
	if _building_textures.has(kind):return _building_textures[kind]
	var texture:Texture2D=null
	var image:=_building_image(kind)
	if image!=null:texture=ImageTexture.create_from_image(image)
	_building_textures[kind]=texture
	return texture

## Draws a cottage at 1.5x with its art bottom on the footprint's feet line.
static func _cottage(canvas:CanvasItem,feet:Vector2,kind:int,span:float)->void:
	_soft_shadow(canvas,Rect2(feet+Vector2(-span*0.5+10.0,-10),Vector2(span-20.0,11)))
	var texture:=_building_texture(kind)
	if texture!=null:
		canvas.draw_texture_rect(texture,Rect2((feet+Vector2(-span*0.5,-span+6.0)).round(),Vector2(span,span)),false)
		return
	# raster missing: a small blue-roofed white shed built from tile-sized parts, never a flat block
	var left:=feet+Vector2(-span*0.5+16.0,-86.0)
	canvas.draw_rect(Rect2(left+Vector2(0,34),Vector2(span-32.0,50)),WHITE_WASH)
	canvas.draw_rect(Rect2(left+Vector2(-8,10),Vector2(span-16.0,26)),SEA_BLUE)
	canvas.draw_rect(Rect2(left+Vector2(-8,34),Vector2(span-16.0,3)),SEA_BLUE_DARK)
	canvas.draw_rect(Rect2(left+Vector2(span*0.5-30.0,50),Vector2(14,34)),WOOD)

## Blue-white sign on a wood post: three wave crests.
static func _sign(canvas:CanvasItem,at:Vector2)->void:
	canvas.draw_rect(Rect2(at+Vector2(0,-6),Vector2(3,30)),WOOD)
	canvas.draw_rect(Rect2(at+Vector2(-9,-16),Vector2(22,13)),WOOD_LIGHT)
	canvas.draw_rect(Rect2(at+Vector2(-8,-15),Vector2(20,11)),SEA_BLUE)
	for i in 3:
		var x:=-6+i*6
		canvas.draw_rect(Rect2(at+Vector2(x,-11),Vector2(3,1)),WHITE_WASH)
		canvas.draw_rect(Rect2(at+Vector2(x+3,-10),Vector2(2,1)),WHITE_WASH)
		canvas.draw_rect(Rect2(at+Vector2(x+1,-8),Vector2(4,1)),Color(0.85,0.93,0.98))
	canvas.draw_rect(Rect2(at+Vector2(-9,-3),Vector2(22,1)),WOOD_DARK)

static func _office(canvas:CanvasItem,origin:Vector2)->void:
	var feet:=_feet(origin,OFFICE)
	_cottage(canvas,feet,1,192.0)
	# wood accents on the front corners, all inside the building footprint
	_prop(canvas,feet+Vector2(-80,-2),P_HYDRANGEA,34.0,Color(0.80,0.88,1.0))
	_prop(canvas,feet+Vector2(-58,2),P_BENCH,40.0,Color(0.96,0.98,1.0))
	_prop(canvas,feet+Vector2(66,-2),P_CRATES,36.0,Color(0.94,0.97,1.0))
	_sign(canvas,feet+Vector2(86,-26))

static func _workshop(canvas:CanvasItem,origin:Vector2)->void:
	var feet:=_feet(origin,WORKSHOP)
	_cottage(canvas,feet,2,192.0)
	# float buoys and crates stacked at the shed's feet, a blue lantern on the eave post
	_prop(canvas,feet+Vector2(76,0),P_CRATES,40.0,Color(0.94,0.97,1.0))
	for i in 4:
		var bx:=feet.x-88.0+float(i)*8.0
		canvas.draw_rect(Rect2(Vector2(bx,feet.y-9.0-float(i%2)*3.0).round(),Vector2(6,6)),Color("e8735b") if i%2==0 else WHITE_WASH)
		canvas.draw_rect(Rect2(Vector2(bx,feet.y-9.0-float(i%2)*3.0).round(),Vector2(6,1)),Color(1,1,1,0.55))
	var lamp:=(feet+Vector2(-84,-62)).round()
	canvas.draw_rect(Rect2(lamp,Vector2(2,10)),WOOD_DARK)
	canvas.draw_rect(Rect2(lamp+Vector2(-2,10),Vector2(6,7)),Color("f2c75c"))
	canvas.draw_rect(Rect2(lamp+Vector2(-2,9),Vector2(6,1)),WOOD_DARK)
	canvas.draw_rect(Rect2(lamp+Vector2(-2,17),Vector2(6,1)),WOOD_DARK)

# ---------------------------------------------------------------- visit panel picture

## 112x96 vignette of a site for the visit panel (null for unknown ids). Built from the real rasters
## at 1:1/0.75 nearest scale and cached; the UI scales the result with nearest filtering.
static func picture(site:String)->Texture2D:
	if site not in SITE_IDS:return null
	if _pictures.has(site):return _pictures[site]
	var canvas:=Image.create(PICTURE_SIZE.x,PICTURE_SIZE.y,false,Image.FORMAT_RGBA8)
	canvas.fill(Color("a9b97c"))
	match site:
		"craft":_picture_craft(canvas)
		"wind":_picture_wind(canvas)
		"field":_picture_field(canvas)
	var texture:=ImageTexture.create_from_image(canvas)
	_pictures[site]=texture
	return texture

static func _tile_image(index:int,tint:Color)->Image:
	var terrain:=_image(TERRAIN_PATH)
	if terrain==null:
		var flat:=Image.create(32,32,false,Image.FORMAT_RGBA8)
		flat.fill(_fallback(index)*tint)
		return flat
	return _shaded(terrain.get_region(Rect2i((index%4)*32,(index>>2)*32,32,32)),tint)

static func _shaded(image:Image,tint:Color)->Image:
	if tint==Color.WHITE:return image
	for y in image.get_height():
		for x in image.get_width():
			var c:=image.get_pixel(x,y)
			image.set_pixel(x,y,Color(c.r*tint.r,c.g*tint.g,c.b*tint.b,c.a))
	return image

static func _blit(canvas:Image,source:Image,at:Vector2i)->void:
	canvas.blend_rect(source,Rect2i(Vector2i.ZERO,source.get_size()),at)

static func _scaled(source:Image,size:Vector2i,tint:=Color.WHITE)->Image:
	var part:=source.duplicate() as Image
	if size!=part.get_size():part.resize(size.x,size.y,Image.INTERPOLATE_NEAREST)
	return _shaded(part,tint)

static func _prop_image(index:int,size:int,tint:=Color.WHITE)->Image:
	var props:=_image(PROPS_PATH)
	if props==null:return null
	return _scaled(props.get_region(Rect2i((index%4)*64,(index>>2)*64,64,64)),Vector2i(size,size),tint)

static func _blit_prop(canvas:Image,index:int,size:int,at:Vector2i,tint:=Color.WHITE)->void:
	var sprite:=_prop_image(index,size,tint)
	if sprite!=null:_blit(canvas,sprite,at)

## Alpha-blended rectangle (Image.fill_rect would overwrite).
static func _rect(canvas:Image,rect:Rect2i,color:Color)->void:
	var piece:=Image.create(rect.size.x,rect.size.y,false,Image.FORMAT_RGBA8)
	piece.fill(color)
	canvas.blend_rect(piece,Rect2i(Vector2i.ZERO,rect.size),rect.position)

static func _picture_ground(canvas:Image,columns:Array)->void:
	# columns: tile index + tint per 32px column, three rows tall
	for tx in columns.size():
		var spec:Array=columns[tx]
		for ty in 3:
			var h:=_hash(Vector2i(tx,ty),7)
			var index:int=spec[0]
			if index==T_GRASS and h%3==0:index=T_GRASS_LIGHT
			_blit(canvas,_tile_image(index,spec[1]),Vector2i(tx*32-6,ty*32))

static func _picture_craft(canvas:Image)->void:
	_picture_ground(canvas,[[T_GRASS,GRASS_TINT],[T_GRASS,GRASS_TINT],[T_GRASS,GRASS_TINT],[T_GRASS,GRASS_TINT]])
	for tx in 4:
		_blit(canvas,_tile_image(T_CLAY if tx%2==0 else T_DRY_CLAY,Color(0.98,0.90,0.76)),Vector2i(tx*32-6,64))
	var shed:=_building_image(2)
	if shed!=null:_blit(canvas,_scaled(shed,Vector2i(96,96)),Vector2i(8,-6))
	_blit_prop(canvas,P_CRATES,40,Vector2i(70,42),Color(0.94,0.97,1.0))
	_blit_prop(canvas,P_HYDRANGEA,28,Vector2i(0,52),Color(0.80,0.88,1.0))
	for i in 4: # float buoys along the shed foot
		_rect(canvas,Rect2i(14+i*7,76-(i%2)*3,6,6),Color("e8735b") if i%2==0 else WHITE_WASH)
	_rect(canvas,Rect2i(0,92,PICTURE_SIZE.x,4),Color(0.10,0.07,0.05,0.18))

static func _picture_wind(canvas:Image)->void:
	_picture_ground(canvas,[[T_WATER,Color(0.62,0.82,0.92)],[T_SAND,Color(0.98,0.93,0.80)],[T_GRASS,GRASS_TINT],[T_GRASS,GRASS_TINT]])
	for y in 6:
		_rect(canvas,Rect2i(20,y*16+3,6+(y%2)*3,5),Color(0.94,1.0,0.97,0.55))
	_rect(canvas,Rect2i(4,18,10,1),Color(0.93,1.0,1.0,0.35))
	_rect(canvas,Rect2i(2,54,12,1),Color(0.93,1.0,1.0,0.35))
	_blit_prop(canvas,P_GRASS,36,Vector2i(30,56),Color(1.0,0.96,0.78))
	_blit_prop(canvas,P_ROCK,28,Vector2i(88,64),Color(0.90,0.94,0.92))
	# pole and sock, same parts the world draws
	var top:=Vector2i(66,12)
	_rect(canvas,Rect2i(top.x-1,top.y,3,66),WHITE_WASH)
	_rect(canvas,Rect2i(top.x+1,top.y,1,66),Color("b9c4cc"))
	for band in 3:
		_rect(canvas,Rect2i(top.x-1,top.y+16+band*16,3,5),SEA_BLUE)
	_rect(canvas,Rect2i(top.x-6,top.y+64,12,5),Color("b9b3a4"))
	for part:Array in _sock_parts(0.6):
		var rect:Rect2i=part[0]
		_rect(canvas,Rect2i(top+rect.position,rect.size),part[1])

static func _picture_field(canvas:Image)->void:
	_picture_ground(canvas,[[T_GRASS,GRASS_TINT],[T_GRASS,GRASS_TINT],[T_GRASS,GRASS_TINT],[T_GRASS,GRASS_TINT]])
	var kite_art := preload("res://scripts/nanliao_kite_art.gd")
	var kite := kite_art.icon("fish").get_image()
	for step in 28:
		_rect(canvas,Rect2i(37+step/2,66-step,1,2),Color("fff0b6"))
	_blit(canvas,_scaled(kite,Vector2i(34,24),Color.WHITE),Vector2i(44,23))
	for i in 5: # low weathered fence along the north edge
		_rect(canvas,Rect2i(10+i*22,14,3,12),WOOD)
		_rect(canvas,Rect2i(10+i*22,14,1,12),WOOD_LIGHT)
	_rect(canvas,Rect2i(8,17,98,2),WOOD_LIGHT)
	_blit_prop(canvas,P_SHRUB,32,Vector2i(0,56),Color(0.86,0.96,0.82))
	_blit_prop(canvas,P_HYDRANGEA,26,Vector2i(86,2),Color(0.80,0.88,1.0))
