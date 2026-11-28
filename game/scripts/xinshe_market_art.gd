extends RefCounted
## Painter for the 32px 臺中・新社山城 mountain garden district (display only, no collision, no animation).
## Pure drawing: no draw_set_transform, so everything follows the WorldView zoom/camera.
## Every pixel comes from existing rasters: village-preview terrain/props, tea-ceramics buildings (the dark
## mushroom shed), flowers/flower-market + flower-growth (flower stand and ribbons), life-art crop sheets
## (tea / sweet potato / rice / cabbage / star-mushroom field patches and the fruit stall produce) and
## ui-life mushroom-cap items. A missing raster draws nothing (flat colour only for ground tiles).
## Geometry always comes from xinshe_market.gd (terrain(p), land/blocked, SHED, FRUIT_STALL, FLOWER_STALL, BOUNDS).
##
## Contract (see xinshe-region.txt):
##   ground(canvas,at,cell)                    one ground cell; `at` = origin+Vector2(cell)*32
##   draw_row(canvas,origin,y,from_x,to_x)     everything standing on row y, call once per row in y order
##   picture(site)->Texture2D                  112x96 nearest-scaled vignette for "mushrooms"/"fruit"/"flowers"

const Xinshe=preload("res://scripts/xinshe_market.gd")
const FlowerArt=preload("res://scripts/flower_art.gd")
const SceneArt=preload("res://scripts/flower_scene_art.gd")

const TERRAIN_PATH:="res://assets/village-preview/terrain.png"
const PROPS_PATH:="res://assets/village-preview/props.png"
const BUILDINGS_PATH:="res://assets/tea-ceramics/buildings.png"
const REGIONAL_PATH:="res://assets/life-art/crops-regional.png"
const HARVEST_PATH:="res://assets/life-art/crops-harvest.png"
const KITCHEN_PATH:="res://assets/life-art/crops-kitchen-garden.png"
const CAP_STOOL_PATH:="res://assets/ui-life/mushroom-cap-stool.png"
const FRUIT_BASKET_PATH:="res://assets/life-art/festival-scenes/xinshe-fruit-basket.png"
const FRUIT_BASKET_REGION:=Rect2i(33,150,1320,950)

# village-preview/terrain.png, 4x4 cells of 32px.
const T_GRASS:=0
const T_GRASS_LIGHT:=1
const T_GRASS_FLECK:=12
const T_GRASS_DARK:=13
const T_CLAY:=4
const T_SAND:=5
const T_MUD:=6
const T_SOIL:=7
const T_COBBLE:=11
const T_DRY_CLAY:=14

# village-preview/props.png, 4x4 cells of 64px.
const P_OAK:=0
const P_PINE:=1
const P_BIRCH:=2
const P_AUTUMN:=3
const P_HYDRANGEA:=4
const P_SHRUB:=5
const P_ROCK:=6
const P_GRASS:=7
const P_STALL:=8
const P_CRATES:=10

# life-art crop sheets: 32px cells, column = growth stage 0..3, row = crop.
const ROW_RICE:=0
const ROW_TEA:=1
const ROW_MUSHROOM:=2
const ROW_SWEET_POTATO:=3
const HARVEST_CABBAGE:=0
const HARVEST_WATERMELON:=4
const KITCHEN_STRAWBERRY:=2

const FLOWER_IDS:=["bluebell","orange_blossom","chime_herb"]
const SITE_IDS:=["mushrooms","fruit","flowers"]

const SHADOW:=Color(0.10,0.07,0.05,0.24)
const GRASS_TINT:=Color(0.86,0.93,0.62)
const SHED_TINT:=Color(0.58,0.60,0.62)
const PICTURE_SIZE:=Vector2i(112,96)

static var _cache:Dictionary={}
static var _images:Dictionary={}
static var _pictures:Dictionary={}

# ---------------------------------------------------------------- assets

static func _tex(path:String)->Texture2D:
	if _cache.has(path):return _cache[path]
	var texture:Texture2D=null
	if ResourceLoader.exists(path):texture=load(path) as Texture2D
	_cache[path]=texture
	return texture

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
		T_MUD,T_SOIL:return Color("8a7660")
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

## Village prop (64px frame) scaled to `size`, bottom-centre on the cell feet (frame bottom 3px over the cell bottom).
static func _prop(canvas:CanvasItem,at:Vector2,index:int,size:float=64.0,tint:=Color.WHITE,dx:float=0.0)->void:
	var texture:=_tex(PROPS_PATH)
	if texture==null:return
	var pos:=(at+Vector2(16.0-size*0.5+dx,29.0-size)).round()
	canvas.draw_texture_rect_region(texture,Rect2(pos,Vector2(size,size)),Rect2((index%4)*64,(index>>2)*64,64,64),tint)

## One 32px crop cell from a life-art sheet.
static func _crop(canvas:CanvasItem,at:Vector2,path:String,row:int,stage:int,tint:=Color.WHITE)->void:
	var texture:=_tex(path)
	if texture==null:return
	canvas.draw_texture_rect_region(texture,Rect2(at.round(),Vector2(32,32)),Rect2(stage*32,row*32,32,32),tint)

static func _flower(canvas:CanvasItem,at:Vector2,id:String,stage:int)->void:
	var texture:Texture2D=FlowerArt.crop_texture(id,stage)
	if texture!=null:canvas.draw_texture_rect(texture,Rect2(at.round(),Vector2(32,32)),false)

# ---------------------------------------------------------------- layout helpers

static func _footprints()->Array:
	return [Xinshe.SHED,Xinshe.FRUIT_STALL,Xinshe.FLOWER_STALL]

static func _in_footprint(p:Vector2i,margin:int=0)->bool:
	for rect:Rect2i in _footprints():
		if rect.grow(margin).has_point(p):return true
	return false

static func _terrain(p:Vector2i)->String:
	return String(Xinshe.terrain(p))

static func _is_open(kind:String)->bool:
	return kind=="path" or kind=="yard"

## Distance in cells outside the district rectangle (0 inside).
static func _depth(p:Vector2i)->int:
	var bounds:Rect2i=Xinshe.BOUNDS
	var dx:=maxi(maxi(bounds.position.x-p.x,p.x-(bounds.end.x-1)),0)
	var dy:=maxi(maxi(bounds.position.y-p.y,p.y-(bounds.end.y-1)),0)
	return maxi(dx,dy)

## Field patch id (0..8) on a brick-offset 4x3 block grid, so neighbouring fields never line up in a grid.
static func _patch(p:Vector2i)->int:
	var bx:=floori(float(p.x+((p.y/3)%2)*2)/4.0)
	return _hash(Vector2i(bx,p.y/3),31)%9

# ---------------------------------------------------------------- ground

static func ground(canvas:CanvasItem,at:Vector2,cell:Vector2i)->void:
	if not Xinshe.BOUNDS.has_point(cell):
		var n:=_noise(float(cell.x)*0.19,float(cell.y)*0.19,17)
		_tile(canvas,at,T_GRASS_DARK,Color(0.66,0.80,0.53).lerp(Color(0.52,0.68,0.49),n))
		return
	match _terrain(cell):
		"hill":_hill(canvas,at,cell)
		"path":_path(canvas,at,cell)
		"yard":_yard(canvas,at,cell)
		"cliff":_cliff(canvas,at,cell)
		"flowers":_flowers(canvas,at,cell)
		_:_grass(canvas,at,cell)

static func _hill(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	var h:=_hash(p)
	var far:=clampf(float(_depth(p))/9.0,0.0,1.0)
	var n:=_noise(float(p.x)*0.28,float(p.y)*0.28,5)
	var tint:=Color(0.82,0.90,0.62).lerp(Color(0.56,0.72,0.54),far)
	tint=tint.darkened((n-0.5)*0.14)
	_tile(canvas,at,T_GRASS_FLECK if h%17==0 else T_GRASS_DARK,tint)
	if h%11==0:_tile(canvas,at,T_GRASS,Color(0.74,0.86,0.58,0.5),Rect2(4+h%12,6+(h>>3)%14,12,9))

static func _grass(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	var h:=_hash(p)
	var kind:=_patch(p)
	var bare:=h%10==0 or _in_footprint(p,1)
	match kind:
		0:_tile(canvas,at,T_GRASS,GRASS_TINT)
		1:_tile(canvas,at,T_GRASS_LIGHT,Color(0.94,0.96,0.70))
		2:_tile(canvas,at,T_GRASS_DARK,Color(0.82,0.92,0.62))
		3:_tile(canvas,at,T_GRASS_FLECK,Color(0.92,0.95,0.68))
		8:_tile(canvas,at,T_GRASS_DARK,Color(0.70,0.85,0.56))
		_:
			if bare:
				_tile(canvas,at,T_GRASS,GRASS_TINT)
			else:
				_tile(canvas,at,T_SOIL,Color(0.84,0.72,0.60))
				match kind:
					4:_crop(canvas,at,REGIONAL_PATH,ROW_TEA,3 if h%3 else 2)
					5:_crop(canvas,at,REGIONAL_PATH,ROW_SWEET_POTATO,3 if h%4 else 2)
					6:_crop(canvas,at,REGIONAL_PATH,ROW_RICE,3 if h%3 else 2)
					_:_crop(canvas,at,HARVEST_PATH,HARVEST_CABBAGE,3)
			return
	if h%13==0:_tile(canvas,at,T_GRASS_LIGHT,Color(1.0,1.0,0.78,0.55),Rect2(3+h%14,5+(h>>3)%16,14,8))

static func _flowers(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	var h:=_hash(p)
	_tile(canvas,at,T_GRASS_LIGHT,Color(0.90,0.95,0.66))
	# Diagonal ribbons: one bloom colour per band, a little younger on the band edges.
	var band:=floori(float(p.x+p.y)/3.0)
	var id:String=FLOWER_IDS[posmod(band,FLOWER_IDS.size())]
	_flower(canvas,at,id,FlowerArt.MATURE if h%4 else FlowerArt.MATURE-1)

static func _yard(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	var h:=_hash(p)
	if Xinshe.SHED.has_point(p):
		_tile(canvas,at,T_MUD,Color(0.72,0.64,0.56))
		return
	if Xinshe.FRUIT_STALL.has_point(p) or Xinshe.FLOWER_STALL.has_point(p):
		_tile(canvas,at,T_COBBLE,Color(0.98,0.92,0.82))
		return
	var n:=_noise(float(p.x)*0.5,float(p.y)*0.5,9)
	_tile(canvas,at,T_DRY_CLAY if n<0.5 else T_CLAY,Color(0.95,0.86,0.70).darkened(float(h%4)*0.015))
	if h%5==0:_tile(canvas,at,T_COBBLE,Color(0.96,0.90,0.80,0.9),Rect2(2+h%10,3+(h>>3)%10,18,14))
	_fringe(canvas,at,p)

static func _path(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	var h:=_hash(p)
	var n:=_noise(float(p.x)*0.55,float(p.y)*0.55,3)
	_tile(canvas,at,T_CLAY,Color(0.98,0.89,0.74).lerp(Color(0.91,0.85,0.70),n))
	# Cart ruts follow the lane direction.
	var west:=_is_open(_terrain(p+Vector2i.LEFT))
	var east:=_is_open(_terrain(p+Vector2i.RIGHT))
	var north:=_is_open(_terrain(p+Vector2i.UP))
	var south:=_is_open(_terrain(p+Vector2i.DOWN))
	var rut:=Color(0.42,0.28,0.17,0.26)
	if west and east and not (north and south):
		var y:=10+h%2
		canvas.draw_rect(Rect2(at+Vector2(0,y),Vector2(32 if h%7 else 22,1)),rut)
		canvas.draw_rect(Rect2(at+Vector2(0,y+11),Vector2(32 if h%5 else 26,1)),rut)
	elif north and south and not (west and east):
		var x:=10+h%2
		canvas.draw_rect(Rect2(at+Vector2(x,0),Vector2(1,32 if h%7 else 22)),rut)
		canvas.draw_rect(Rect2(at+Vector2(x+11,0),Vector2(1,32 if h%5 else 26)),rut)
	_pebbles(canvas,at,h)
	_fringe(canvas,at,p)

static func _pebbles(canvas:CanvasItem,at:Vector2,h:int)->void:
	if h%3!=0:return
	canvas.draw_rect(Rect2(at+Vector2(3+h%24,5+(h>>3)%22),Vector2(2,1)),Color(0.96,0.92,0.82,0.85))
	canvas.draw_rect(Rect2(at+Vector2(8+(h>>5)%20,14+(h>>7)%14),Vector2(1,1)),Color(0.46,0.34,0.24,0.75))
	if h%2==0:canvas.draw_rect(Rect2(at+Vector2(14+(h>>9)%14,24-(h>>4)%8),Vector2(2,2)),Color(0.70,0.64,0.54,0.8))

## Ragged grass lip where a path/yard meets the green, so lanes do not read as hard tile edges.
static func _fringe(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	for side in 4:
		var offset:=Vector2i.ZERO
		match side:
			0:offset=Vector2i.UP
			1:offset=Vector2i.DOWN
			2:offset=Vector2i.LEFT
			_:offset=Vector2i.RIGHT
		var kind:=_terrain(p+offset)
		if kind=="path" or kind=="yard" or kind=="cliff":continue
		for seg in 8:
			var depth:=2+_hash(p,side*8+seg+40)%4
			var local:Rect2
			match side:
				0:local=Rect2(seg*4,0,4,depth)
				1:local=Rect2(seg*4,32-depth,4,depth)
				2:local=Rect2(0,seg*4,depth,4)
				_:local=Rect2(32-depth,seg*4,depth,4)
			_tile(canvas,at,T_GRASS_DARK if kind=="hill" else T_GRASS,Color(0.80,0.90,0.60),local)

## Low dry-stone terrace wall: grass lip, pale coping stones, cobble face with courses, dark foot shadow.
static func _cliff(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	var h:=_hash(p)
	_tile(canvas,at,T_GRASS_DARK,Color(0.78,0.89,0.60))
	if not Xinshe.land(p+Vector2i.DOWN) and not Xinshe.land(p+Vector2i.UP):return
	var face_tint:=Color(0.80,0.76,0.70)
	for half in 2:
		var shade:=0.045*float(_hash(p,half+3)%3)
		_tile(canvas,at,T_COBBLE,face_tint.darkened(shade),Rect2(half*16,9,16,21))
	_tile(canvas,at,T_COBBLE,Color(0.97,0.94,0.86),Rect2(0,9,32,3))
	canvas.draw_rect(Rect2(at+Vector2(0,12),Vector2(32,1)),Color(0.22,0.18,0.14,0.38))
	canvas.draw_rect(Rect2(at+Vector2(0,28),Vector2(32,2)),Color(0.16,0.12,0.09,0.42))
	canvas.draw_rect(Rect2(at+Vector2(0,30),Vector2(32,2)),Color(0.12,0.09,0.06,0.30))
	# staggered vertical joints between stones
	var joint:=Color(0.24,0.20,0.15,0.34)
	canvas.draw_rect(Rect2(at+Vector2(5+h%6,13),Vector2(1,7)),joint)
	canvas.draw_rect(Rect2(at+Vector2(18+(h>>3)%6,20),Vector2(1,8)),joint)
	# grass hanging over the coping
	for seg in 8:
		var drop:=_hash(p,seg+90)%4
		if drop>1:_tile(canvas,at,T_GRASS_DARK,Color(0.76,0.88,0.58),Rect2(seg*4,9,4,drop-1+(seg+h)%2))
	if _terrain(p+Vector2i.LEFT)!="cliff":canvas.draw_rect(Rect2(at+Vector2(0,10),Vector2(2,19)),Color(0.20,0.15,0.10,0.35))
	if _terrain(p+Vector2i.RIGHT)!="cliff":canvas.draw_rect(Rect2(at+Vector2(30,10),Vector2(2,19)),Color(0.20,0.15,0.10,0.35))

# ---------------------------------------------------------------- rows

## Everything whose feet are on row `y`, for cells x in [from_x,to_x) (wide sprites are culled by extent).
static func draw_row(canvas:CanvasItem,origin:Vector2,y:int,from_x:int,to_x:int)->void:
	for x in range(from_x-2,to_x+2):
		_cell_decor(canvas,origin+Vector2(x,y)*32,Vector2i(x,y))
	_structures(canvas,origin,y,from_x,to_x)

## Trees, rocks and shrubs only ever stand on cells the region already blocks, never in a footprint.
static func _cell_decor(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	if p==Xinshe.STATION:
		var sign:=preload("res://assets/ui-life/handcarved-home-sign.png")
		canvas.draw_texture_rect(sign,Rect2(at+Vector2(0,-4),Vector2(32,24)),false)
		return
	if p in Xinshe.TREES:
		var h:=_hash(p,7)
		var tree:int=[P_OAK,P_PINE,P_BIRCH,P_AUTUMN][h%4]
		_prop(canvas,at,tree,64.0+float((h>>8)%3)*8.0)
	elif not Xinshe.BOUNDS.has_point(p) and _hash(p,27)%16==0:
		_prop(canvas,at,P_PINE if _hash(p)%2==0 else P_OAK,72.0,Color(0.80,0.89,0.75))

static func _overlaps(rect:Rect2i,from_x:int,to_x:int)->bool:
	return rect.end.x+2>=from_x and rect.position.x-2<=to_x

static func _structures(canvas:CanvasItem,origin:Vector2,y:int,from_x:int,to_x:int)->void:
	var shed:Rect2i=Xinshe.SHED
	if shed.end.y-1==y and _overlaps(shed,from_x,to_x):_shed(canvas,origin,shed)
	var fruit:Rect2i=Xinshe.FRUIT_STALL
	if fruit.end.y-1==y and _overlaps(fruit,from_x,to_x):_fruit_stall(canvas,origin,fruit)
	var bloom:Rect2i=Xinshe.FLOWER_STALL
	if bloom.end.y-1==y and _overlaps(bloom,from_x,to_x):_flower_stall(canvas,origin,bloom)

## Bottom edge (feet line) and horizontal centre of a footprint in canvas pixels.
static func _feet(origin:Vector2,rect:Rect2i)->Vector2:
	return origin+Vector2((float(rect.position.x)+float(rect.size.x)*0.5)*32.0,float(rect.end.y)*32.0)

static func _stall_size(rect:Rect2i)->float:
	if rect.size.x<=2:return 64.0
	return 96.0 if rect.size.x==3 else 128.0

static func _shed(canvas:CanvasItem,origin:Vector2,rect:Rect2i)->void:
	var feet:=_feet(origin,rect)
	var span:=maxf(float(rect.size.x)*32.0+24.0,96.0)
	canvas.draw_rect(Rect2(feet+Vector2(-span*0.5,-9),Vector2(span,10)),SHADOW)
	var texture:=_tex(BUILDINGS_PATH)
	if texture!=null:
		var pos:=(feet+Vector2(-span*0.5,-span+span*6.0/128.0)).round()
		canvas.draw_texture_rect_region(texture,Rect2(pos,Vector2(span,span)),Rect2(0,0,128,128),SHED_TINT)
	# mushroom log bed and crates on the shed's porch corners
	var row_left:=origin+Vector2(rect.position.x,rect.end.y-1)*32
	_crop(canvas,row_left+Vector2(-6,4),REGIONAL_PATH,ROW_MUSHROOM,3,Color(0.92,0.84,0.78))
	var right:=origin+Vector2(rect.end.x-1,rect.end.y-1)*32
	_prop(canvas,right+Vector2(2,2),P_CRATES,40.0,Color(0.84,0.80,0.76))
	var stool:=_tex(CAP_STOOL_PATH)
	if stool!=null:canvas.draw_texture(stool,(right+Vector2(-14,31.0-float(stool.get_height()))).round())

static func _fruit_stall(canvas:CanvasItem,origin:Vector2,rect:Rect2i)->void:
	var feet:=_feet(origin,rect)
	var size:=_stall_size(rect)
	canvas.draw_rect(Rect2(feet+Vector2(-size*0.5-4,-7),Vector2(size+8,8)),SHADOW)
	var cell_left:=origin+Vector2(rect.position.x,rect.end.y-1)*32
	_prop(canvas,feet-Vector2(16,32),P_STALL,size)
	_prop(canvas,cell_left+Vector2(-12,0),P_CRATES,36.0,Color(1.0,0.96,0.88))
	var basket:=_tex(FRUIT_BASKET_PATH)
	if basket:canvas.draw_texture_rect_region(basket,Rect2(feet+Vector2(26,-25),Vector2(43,31)),Rect2(FRUIT_BASKET_REGION))

static func _flower_stall(canvas:CanvasItem,origin:Vector2,rect:Rect2i)->void:
	var feet:=_feet(origin,rect)
	var size:=_stall_size(rect)
	canvas.draw_rect(Rect2(feet+Vector2(-size*0.5-4,-7),Vector2(size+8,8)),SHADOW)
	var texture:Texture2D=SceneArt.market_texture(true)
	if texture!=null:
		var scale_factor:=size/64.0
		var pos:=(feet+Vector2(-32.0*scale_factor,-64.0*scale_factor-2.0)).round()
		canvas.draw_texture_rect(texture,Rect2(pos,Vector2(64,64)*scale_factor),false)
	var cell_left:=origin+Vector2(rect.position.x,rect.end.y-1)*32
	var cell_right:=origin+Vector2(rect.end.x-1,rect.end.y-1)*32
	_flower(canvas,cell_left+Vector2(-16,2),"bluebell",FlowerArt.MATURE)
	_flower(canvas,cell_left+Vector2(-8,-4),"orange_blossom",FlowerArt.MATURE)
	_flower(canvas,cell_right+Vector2(16,2),"chime_herb",FlowerArt.MATURE)
	_prop(canvas,cell_right+Vector2(14,-4),P_HYDRANGEA,36.0)

# ---------------------------------------------------------------- visit panel picture

## Small vignette of a site for the visit panel (null for unknown ids). Cached; nearest-scaled by the UI.
static func picture(site:String)->Texture2D:
	if site not in SITE_IDS:return null
	if _pictures.has(site):return _pictures[site]
	var canvas:=Image.create(PICTURE_SIZE.x,PICTURE_SIZE.y,false,Image.FORMAT_RGBA8)
	var terrain:=_image(TERRAIN_PATH)
	if terrain==null:
		canvas.fill(Color("a9b97c"))
	else:
		for ty in 3:
			for tx in 4:
				var h:=_hash(Vector2i(tx,ty),site.length())
				var index:int=T_DRY_CLAY if ty==2 else ([T_GRASS,T_GRASS_LIGHT,T_GRASS_DARK][h%3])
				var tint:=Color(0.96,0.86,0.70) if ty==2 else GRASS_TINT
				_blit(canvas,_shaded(terrain.get_region(Rect2i((index%4)*32,(index>>2)*32,32,32)),tint),Vector2i(tx*32,ty*32))
	var props:=_image(PROPS_PATH)
	match site:
		"mushrooms":
			var buildings:=_image(BUILDINGS_PATH)
			if buildings!=null:
				_blit(canvas,_scaled(buildings,Rect2i(0,0,128,128),Vector2i(92,92),SHED_TINT),Vector2i(10,0))
			_blit_crop(canvas,REGIONAL_PATH,ROW_MUSHROOM,3,Vector2i(-2,56),Color(0.92,0.84,0.78))
			_blit_crop(canvas,REGIONAL_PATH,ROW_MUSHROOM,2,Vector2i(84,60),Color(0.92,0.84,0.78))
		"fruit":
			if props!=null:
				_blit(canvas,_scaled(props,Rect2i(0,128,64,64),Vector2i(80,80),Color.WHITE),Vector2i(16,8))
			var basket_img:=_image(FRUIT_BASKET_PATH)
			if basket_img:_blit(canvas,_scaled(basket_img,FRUIT_BASKET_REGION,Vector2i(64,46),Color.WHITE),Vector2i(24,48))
		"flowers":
			var market:Texture2D=SceneArt.market_texture(true)
			if market!=null:
				var source:=market.get_image()
				if source!=null:
					if source.is_compressed():source.decompress()
					source.convert(Image.FORMAT_RGBA8)
					source.resize(80,80,Image.INTERPOLATE_NEAREST)
					_blit(canvas,source,Vector2i(16,8))
			for entry in [["bluebell",Vector2i(-2,60)],["orange_blossom",Vector2i(86,60)],["chime_herb",Vector2i(8,64)]]:
				var bloom:Texture2D=FlowerArt.crop_texture(String(entry[0]),FlowerArt.MATURE)
				if bloom!=null and bloom.get_image()!=null:
					var image:=bloom.get_image()
					if image.is_compressed():image.decompress()
					image.convert(Image.FORMAT_RGBA8)
					_blit(canvas,image,entry[1])
	var texture:=ImageTexture.create_from_image(canvas)
	_pictures[site]=texture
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

static func _shaded(image:Image,tint:Color)->Image:
	if tint==Color.WHITE:return image
	for y in image.get_height():
		for x in image.get_width():
			var c:=image.get_pixel(x,y)
			image.set_pixel(x,y,Color(c.r*tint.r,c.g*tint.g,c.b*tint.b,c.a))
	return image

static func _scaled(source:Image,region:Rect2i,size:Vector2i,tint:Color)->Image:
	var part:=source.get_region(region)
	if size!=part.get_size():part.resize(size.x,size.y,Image.INTERPOLATE_NEAREST)
	return _shaded(part,tint)

static func _blit(canvas:Image,source:Image,at:Vector2i)->void:
	canvas.blend_rect(source,Rect2i(Vector2i.ZERO,source.get_size()),at)

static func _blit_crop(canvas:Image,path:String,row:int,stage:int,at:Vector2i,tint:=Color.WHITE)->void:
	var sheet:=_image(path)
	if sheet==null:return
	_blit(canvas,_scaled(sheet,Rect2i(stage*32,row*32,32,32),Vector2i(32,32),tint),at)
