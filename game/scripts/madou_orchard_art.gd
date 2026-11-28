extends RefCounted
## Painter for the 32px 臺南・麻豆柚園 pomelo orchard (display only, no collision, no World dependency).
##
## Pixels come from existing licensed rasters (village-preview terrain/props, tea-ceramics buildings,
## ui-life station sign) plus original pixel shapes drawn in code (citrus canopies with pickable
## green and yellow-orange fruit, harvest crates, signposts, dock planks, icons).
## No characters are painted: WorldView adds the existing residents itself.
## Pure drawing, no draw_set_transform: every position is a whole pixel on the TILE=32 grid.
##
## Contract:
##   ground(canvas,at,cell,elapsed)                                   one ground cell (elapsed 0.0 = reduced motion)
##   draw_row(canvas,origin,y,from_x,to_x)                            everything standing on row y
##   draw_crates(canvas,origin,picked,packed,dispatched,elapsed,still) the shared shipment crates at the pack site
##   icon(id)->Texture2D                                              ripe / unripe / crate / shipped
##   picture(site)->Texture2D                                         112x96 vignette per site

const FARM=preload("res://scripts/madou_orchard.gd")

const TERRAIN_PATH:="res://assets/village-preview/terrain.png"
const PROPS_PATH:="res://assets/village-preview/props.png"
const BUILDINGS_PATH:="res://assets/tea-ceramics/buildings.png"
const STATION_SIGN_PATH:="res://assets/ui-life/handcarved-home-sign.png"

const BOUNDS:=FARM.BOUNDS
const STATION:=FARM.STATION
const SITES:=FARM.SITES
const SITE_IDS:=["guide","tree_a","tree_b","tree_c","pack","dock"]
const TREE_IDS:=["tree_a","tree_b","tree_c"]
const RIDGE_ROW:=12
const GROVE_ROWS:=[16,19,31,34]

# village-preview/terrain.png, 4x4 cells of 32px.
const T_GRASS:=0
const T_GRASS_LIGHT:=1
const T_CLAY:=4
const T_SOIL:=6
const T_WATER:=8
const T_SHALLOW:=9
const T_COBBLE:=11
const T_GRASS_FLECK:=12
const T_GRASS_DARK:=13
const T_DRY_CLAY:=14
# village-preview/props.png, 4x4 cells of 64px.
const P_OAK:=0
const P_BIRCH:=2
const P_SHRUB:=5
const P_GRASS:=7
const P_BOARD:=9
const P_CRATES:=10
const P_BENCH:=11

const SHADOW:=Color(0.10,0.07,0.05,0.22)
const WOOD:=Color("8a5a3a")
const WOOD_LIGHT:=Color("c39a63")
const WOOD_DARK:=Color("5a3d28")
const STRAW:=Color("dcc27a")
const STONE:=Color("a39b8c")
const STONE_DARK:=Color("6f685c")
const CLOTH_RED:=Color("b8323f")
const CLOTH_CREAM:=Color("f3e6c8")
const INDIGO:=Color("2d4f8c")
const FAR_RIDGE:=Color("8fa9b8")
const FAR_RIDGE_LIGHT:=Color("a9c0cb")
const NEAR_RIDGE:=Color("6f8f77")
const OUT:=Color("3b2c14")
const LEAF_DARK:=[Color("3d7a38"),Color("4f9140"),Color("386d32")]
const LEAF_LIGHT:=[Color("86b84e"),Color("9ccb5a"),Color("78ad48")]
const ORANGE:=Color("b8bd60")
const ORANGE_DARK:=Color("707c3e")
const ORANGE_LIGHT:=Color("e7df97")
const GREEN:=Color("7b9e50")
const GREEN_DARK:=Color("3c6440")
const GREEN_LIGHT:=Color("a5c77b")
const GRASS_TINT:=Color(0.92,0.95,0.66)
const PICTURE_SIZE:=Vector2i(112,96)

const TREE_SIZE:=Vector2i(96,104)
const TREE_FEET:=Vector2i(48,100)
## Pickable fruit hanging in the canopy (tree image pixels).
const FRUIT_SPOTS:=[
	Vector2i(25,42),Vector2i(35,31),Vector2i(48,25),Vector2i(61,31),Vector2i(71,42),Vector2i(31,54),
	Vector2i(44,46),Vector2i(57,51),Vector2i(68,58),Vector2i(21,54),Vector2i(50,62),Vector2i(39,63),
]
static var _cache:Dictionary={}
static var _images:Dictionary={}
static var _built:Dictionary={}
static var _textures:Dictionary={}
static var _pictures:Dictionary={}
static var _icons:Dictionary={}
static var _role_cache:Dictionary={}
static var _phase:=0.0

# ---------------------------------------------------------------- layout (derived from SITES)

static func _site(id:String)->Vector2i:
	var s:Vector2i=SITES[id]
	return s

## Footprints of the two roofed buildings (guide hut, packing shed) and the dock planks.
static func _hut_rect()->Rect2i:
	var g:=_site("guide")
	return Rect2i(g.x-3,g.y-6,6,4)

static func _shed_rect()->Rect2i:
	var p:=_site("pack")
	return Rect2i(p.x,p.y-5,6,4)

static func _planks_rect()->Rect2i:
	var d:=_site("dock")
	return Rect2i(d.x-2,d.y-1,5,3)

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

static func _wob(elapsed:float,speed:float,phase:float,amount:float)->float:
	return roundf(sin(elapsed*speed+phase)*amount)

static func _fallback(index:int)->Color:
	match index:
		T_CLAY,T_DRY_CLAY:return Color("d8c08f")
		T_SOIL:return Color("8a7660")
		T_WATER,T_SHALLOW:return Color("6fb0b6")
		T_COBBLE:return Color("a89f90")
	return Color("a9b97c")

# ---------------------------------------------------------------- dual-target primitives (CanvasItem or Image)

static func _fill(t:Object,r:Rect2,c:Color)->void:
	if t is Image:
		var img:=t as Image
		var box:=Rect2i(roundi(r.position.x),roundi(r.position.y),maxi(1,roundi(r.size.x)),maxi(1,roundi(r.size.y))).intersection(Rect2i(0,0,img.get_width(),img.get_height()))
		if box.size.x<=0 or box.size.y<=0:return
		if c.a>=0.999:
			img.fill_rect(box,c)
		else:
			for yy in range(box.position.y,box.end.y):
				for xx in range(box.position.x,box.end.x):
					img.set_pixel(xx,yy,img.get_pixel(xx,yy).blend(c))
	else:
		(t as CanvasItem).draw_rect(r,c)

static func _rf(t:Object,feet:Vector2,dx:float,dy:float,w:float,h:float,c:Color)->void:
	_fill(t,Rect2(feet.x+dx,feet.y+dy,w,h),c)

## Filled ellipse built from whole-pixel row strips (works on Image and CanvasItem alike).
static func _oval(t:Object,cx:float,cy:float,rx:float,ry:float,c:Color)->void:
	for y in range(floori(cy-ry),ceili(cy+ry)+1):
		var dy:=(float(y)+0.5-cy)/ry
		if absf(dy)>1.0:continue
		var half:=rx*sqrt(1.0-dy*dy)
		var x0:=roundi(cx-half)
		var x1:=roundi(cx+half)
		if x1>x0:_fill(t,Rect2(x0,y,x1-x0,1),c)

static func _tint(image:Image,tint:Color)->void:
	if tint==Color.WHITE:return
	for y in image.get_height():
		for x in image.get_width():
			var c:=image.get_pixel(x,y)
			image.set_pixel(x,y,Color(c.r*tint.r,c.g*tint.g,c.b*tint.b,c.a*tint.a))

## Terrain tile (32px) or a sub-rectangle of it, `local` in tile pixels.
static func _tile(t:Object,at:Vector2,index:int,tint:=Color.WHITE,local:=Rect2(0,0,32,32))->void:
	var rect:=Rect2((at+local.position).round(),local.size)
	var source:=Rect2(Vector2((index%4)*32,(index>>2)*32)+local.position,local.size)
	if t is Image:
		var sheet:=_image(TERRAIN_PATH)
		if sheet==null:
			_fill(t,rect,_fallback(index)*tint)
			return
		var part:=sheet.get_region(Rect2i(source))
		_tint(part,tint)
		(t as Image).blend_rect(part,Rect2i(Vector2i.ZERO,part.get_size()),Vector2i(rect.position))
		return
	var texture:=_tex(TERRAIN_PATH)
	if texture==null:
		_fill(t,rect,_fallback(index)*tint)
		return
	(t as CanvasItem).draw_texture_rect_region(texture,rect,source,tint)

static func _sprite(t:Object,path:String,source:Rect2,dst:Rect2,tint:=Color.WHITE)->void:
	if t is Image:
		var sheet:=_image(path)
		if sheet==null:return
		var box:=Rect2i(source).intersection(Rect2i(Vector2i.ZERO,sheet.get_size()))
		if box.size.x<=0 or box.size.y<=0:return
		var part:=sheet.get_region(box)
		if part.get_size()!=Vector2i(dst.size):part.resize(maxi(1,int(dst.size.x)),maxi(1,int(dst.size.y)),Image.INTERPOLATE_NEAREST)
		_tint(part,tint)
		(t as Image).blend_rect(part,Rect2i(Vector2i.ZERO,part.get_size()),Vector2i(dst.position))
		return
	var texture:=_tex(path)
	if texture==null:return
	(t as CanvasItem).draw_texture_rect_region(texture,dst,source,tint)

## Village prop (64px frame) scaled to `size`, bottom-centre on `feet`.
static func _prop(t:Object,feet:Vector2,index:int,size:float=64.0,tint:=Color.WHITE)->void:
	var dst:=Rect2((feet+Vector2(-size*0.5,-size)).round(),Vector2(size,size))
	_sprite(t,PROPS_PATH,Rect2((index%4)*64,(index>>2)*64,64,64),dst,tint)

## Cottage sheet (128px cells: 0 green-roof shop, 1 brick workshop, 2 kiln shed) at span px, bottom on `feet`.
static func _building(t:Object,kind:int,feet:Vector2,span:float)->void:
	_fill(t,Rect2(feet+Vector2(-span*0.5+10.0,-10),Vector2(span-20.0,11)),SHADOW)
	_sprite(t,BUILDINGS_PATH,Rect2(128*kind,0,128,128),Rect2((feet+Vector2(-span*0.5,-span+6.0)).round(),Vector2(span,span)))

static func _img_tex(key:String,image:Image)->Texture2D:
	if not _textures.has(key):_textures[key]=ImageTexture.create_from_image(image)
	return _textures[key]

static func _blit(t:Object,key:String,image:Image,pos:Vector2,tint:=Color.WHITE)->void:
	if image==null:return
	if t is Image:
		(t as Image).blend_rect(image,Rect2i(Vector2i.ZERO,image.get_size()),Vector2i(pos.round()))
	else:
		(t as CanvasItem).draw_texture(_img_tex(key,image),pos.round(),tint)

static func _blank(w:int=32,h:int=32)->Image:
	var img:=Image.create_empty(w,h,false,Image.FORMAT_RGBA8)
	img.fill(Color(0,0,0,0))
	return img

static func _ipx(img:Image,x:int,y:int,c:Color)->void:
	if x>=0 and y>=0 and x<img.get_width() and y<img.get_height():img.set_pixel(x,y,c)

static func _cell_feet(at:Vector2)->Vector2:
	return at+Vector2(16,33)

# ---------------------------------------------------------------- geometry / roles

static func _role(p:Vector2i)->String:
	if not BOUNDS.has_point(p):return "outside"
	if _role_cache.has(p):return _role_cache[p]
	var role:= "stones" if p==STATION else FARM.terrain(p)
	_role_cache[p]=role
	return role

static func _depth(p:Vector2i)->int:
	var dx:=maxi(maxi(BOUNDS.position.x-p.x,p.x-(BOUNDS.end.x-1)),0)
	var dy:=maxi(maxi(BOUNDS.position.y-p.y,p.y-(BOUNDS.end.y-1)),0)
	return maxi(dx,dy)

static func _edge(p:Vector2i)->int:
	if not BOUNDS.has_point(p):return -_depth(p)
	return mini(mini(p.x-BOUNDS.position.x,BOUNDS.end.x-1-p.x),mini(p.y-BOUNDS.position.y,BOUNDS.end.y-1-p.y))

static func _reserved(p:Vector2i,margin:int)->bool:
	if _hut_rect().grow(margin).has_point(p):return true
	if _shed_rect().grow(margin).has_point(p):return true
	if _planks_rect().grow(margin).has_point(p):return true
	if absi(STATION.x-p.x)<=3 and absi(STATION.y-p.y)<=3:return true
	for id:String in SITE_IDS:
		var s:=_site(id)
		if absi(s.x-p.x)<=2 and absi(s.y-p.y)<=2:return true
	# the three picking rows: tree canopies and the walk in front of them
	var a:=_site("tree_a")
	var c:=_site("tree_c")
	if p.x>=a.x-3 and p.x<=c.x+3 and p.y>=a.y-5 and p.y<=a.y+2:return true
	return false

static func _clear(p:Vector2i)->bool:
	if _reserved(p,2):return false
	var role:=_role(p)
	return role=="grass" or role=="field" or role=="outside"

# ---------------------------------------------------------------- ground

static func ground(canvas:CanvasItem,at:Vector2,cell:Vector2i,elapsed:float)->void:
	_phase=elapsed
	var origin:=at.round()
	match _role(cell):
		"water":_water(canvas,origin,cell,elapsed)
		"path":_path(canvas,origin,cell)
		"yard":_yard(canvas,origin,cell)
		"stones":_stones(canvas,origin,cell)
		"outside":_outside(canvas,origin,cell)
		"field":_orchard_floor(canvas,origin,cell)
		_:_grass(canvas,origin,cell)
	if _planks_rect().has_point(cell):_planks(canvas,origin,cell)
	for id:String in TREE_IDS:
		var s:=_site(id)
		if cell==Vector2i(s.x,s.y-1):_mulch(canvas,origin)

static func _grass(t:Object,at:Vector2,p:Vector2i)->void:
	var h:=_hash(p)
	var n:=_noise(float(p.x)*0.31,float(p.y)*0.31,5)
	var tint:=GRASS_TINT.lerp(Color(0.84,0.92,0.62),n).darkened(float(h%5)*0.012)
	var index:=T_GRASS
	if h%23==0:index=T_GRASS_FLECK
	elif h%7==0:index=T_GRASS_LIGHT
	elif h%11==0:index=T_GRASS_DARK
	_tile(t,at,index,tint)
	if h%13==0:_tile(t,at,T_GRASS_LIGHT,Color(1.0,1.0,0.80,0.5),Rect2(3+h%14,5+(h>>3)%16,14,8))
	_lip(t,at,p,T_CLAY,Color(0.96,0.88,0.74),["path","yard"])

## Orchard turf: mown stripes along the tree rows, a few fallen petals and leaves.
static func _orchard_floor(t:Object,at:Vector2,p:Vector2i)->void:
	var h:=_hash(p,9)
	var n:=_noise(float(p.x)*0.27,float(p.y)*0.27,11)
	_tile(t,at,T_GRASS_DARK if h%4==0 else T_GRASS,Color(0.86,0.93,0.60).lerp(Color(0.80,0.90,0.58),n))
	if p.y%2==0:_fill(t,Rect2(at,Vector2(32,32)),Color(1.0,1.0,0.78,0.07))
	if h%5==0:_fill(t,Rect2(at+Vector2(3+h%24,6+(h>>3)%20),Vector2(2,1)),Color(0.98,0.97,0.88,0.85))
	if h%9==0:_fill(t,Rect2(at+Vector2(6+(h>>4)%20,12+(h>>6)%14),Vector2(3,1)),Color(0.42,0.56,0.26,0.6))
	_lip(t,at,p,T_CLAY,Color(0.96,0.88,0.74),["path","yard"])

static func _mulch(t:Object,at:Vector2)->void:
	_oval(t,at.x+16.0,at.y+27.0,17.0,6.0,Color("6b4a33"))
	_oval(t,at.x+16.0,at.y+26.0,14.0,4.0,Color("8a6446"))
	_fill(t,Rect2(at+Vector2(8,26),Vector2(4,1)),Color("a98258"))
	_fill(t,Rect2(at+Vector2(19,27),Vector2(3,1)),Color("a98258"))

static func _outside(t:Object,at:Vector2,p:Vector2i)->void:
	var n:=_noise(float(p.x)*0.19,float(p.y)*0.19,17)
	var h:=_hash(p)
	_tile(t,at,T_GRASS_DARK if h%5 else T_GRASS,Color(0.72,0.84,0.56).lerp(Color(0.60,0.76,0.52),n))

static func _path(t:Object,at:Vector2,p:Vector2i)->void:
	var h:=_hash(p)
	var n:=_noise(float(p.x)*0.55,float(p.y)*0.55,3)
	_tile(t,at,T_CLAY if n>0.35 else T_DRY_CLAY,Color(0.98,0.90,0.76).lerp(Color(0.92,0.86,0.72),n))
	var west:=_role(p+Vector2i.LEFT)=="path"
	var east:=_role(p+Vector2i.RIGHT)=="path"
	var north:=_role(p+Vector2i.UP)=="path"
	var south:=_role(p+Vector2i.DOWN)=="path"
	var rut:=Color(0.42,0.28,0.17,0.20)
	if west and east and not (north and south):
		_fill(t,Rect2(at+Vector2(0,10+h%2),Vector2(32 if h%7 else 22,1)),rut)
		_fill(t,Rect2(at+Vector2(0,21+h%2),Vector2(32 if h%5 else 26,1)),rut)
	elif north and south and not (west and east):
		_fill(t,Rect2(at+Vector2(10+h%2,0),Vector2(1,32 if h%7 else 22)),rut)
		_fill(t,Rect2(at+Vector2(21+h%2,0),Vector2(1,32 if h%5 else 26)),rut)
	if h%3==0:
		_fill(t,Rect2(at+Vector2(3+h%24,5+(h>>3)%22),Vector2(2,1)),Color(0.98,0.95,0.84,0.85))
		_fill(t,Rect2(at+Vector2(8+(h>>5)%20,14+(h>>7)%14),Vector2(1,1)),Color(0.46,0.34,0.24,0.7))
	_lip(t,at,p,T_GRASS,Color(0.86,0.93,0.62),["grass","field"])

static func _yard(t:Object,at:Vector2,p:Vector2i)->void:
	var h:=_hash(p)
	_tile(t,at,T_CLAY if h%3 else T_DRY_CLAY,Color(0.99,0.93,0.80).darkened(float(h%4)*0.015))
	if h%4==0:_tile(t,at,T_COBBLE,Color(0.97,0.94,0.88,0.85),Rect2(2+h%10,3+(h>>3)%12,16,12))
	if h%5==0:_fill(t,Rect2(at+Vector2(4+h%20,8+(h>>4)%18),Vector2(3,1)),Color(0.98,0.95,0.84,0.8))
	_lip(t,at,p,T_GRASS,Color(0.86,0.93,0.62),["grass","field"])

static func _stones(t:Object,at:Vector2,p:Vector2i)->void:
	var h:=_hash(p)
	_tile(t,at,T_COBBLE,Color(0.96,0.95,0.92).darkened(float(h%4)*0.02))
	if h%4==0:_fill(t,Rect2(at+Vector2(3+h%20,4+(h>>3)%22),Vector2(5,2)),Color(0.46,0.58,0.36,0.5))

static func _water(t:Object,at:Vector2,p:Vector2i,elapsed:float)->void:
	var h:=_hash(p)
	_tile(t,at,T_SHALLOW if (h%3)==0 else T_WATER,Color(0.78,0.94,0.90))
	var drift:=_wob(elapsed,0.9,float(h%7),3.0)
	var line:=Color(0.95,1.0,1.0,0.30)
	_fill(t,Rect2(at+Vector2(4+h%8+drift,8+(h>>3)%4),Vector2(10+h%8,1)),line)
	_fill(t,Rect2(at+Vector2(8+(h>>5)%9-drift,20+(h>>4)%5),Vector2(8+(h>>6)%9,1)),line)
	if _role(p+Vector2i.UP)!="water":
		_tile(t,at,T_COBBLE,Color(0.92,0.92,0.88),Rect2(0,0,32,7))
		_fill(t,Rect2(at+Vector2(0,7),Vector2(32,2)),Color(0.12,0.18,0.20,0.30))

## Wooden loading planks of the dock (walkable ground overlay).
static func _planks(t:Object,at:Vector2,p:Vector2i)->void:
	var h:=_hash(p,23)
	_fill(t,Rect2(at,Vector2(32,32)),Color("a8794a"))
	for i in 4:
		var y:=float(i*8)
		_fill(t,Rect2(at+Vector2(0,y),Vector2(32,1)),Color("c9a064"))
		_fill(t,Rect2(at+Vector2(0,y+7.0),Vector2(32,1)),WOOD_DARK)
		_fill(t,Rect2(at+Vector2(float(4+((h>>i)%3)*9),y+3.0),Vector2(6,1)),Color("93663c"))
	_fill(t,Rect2(at+Vector2(2,2),Vector2(2,2)),WOOD_DARK)
	_fill(t,Rect2(at+Vector2(28,2),Vector2(2,2)),WOOD_DARK)
	_fill(t,Rect2(at+Vector2(2,28),Vector2(2,2)),WOOD_DARK)
	_fill(t,Rect2(at+Vector2(28,28),Vector2(2,2)),WOOD_DARK)

## Ragged strip of tile `index` along each side whose neighbour role is in `roles`.
static func _lip(t:Object,at:Vector2,p:Vector2i,index:int,tint:Color,roles:Array)->void:
	for side in 4:
		var offset:=Vector2i.ZERO
		match side:
			0:offset=Vector2i.UP
			1:offset=Vector2i.DOWN
			2:offset=Vector2i.LEFT
			_:offset=Vector2i.RIGHT
		if not (_role(p+offset) in roles):continue
		for seg in 8:
			var depth:=2+_hash(p,side*8+seg+40)%3
			var local:Rect2
			match side:
				0:local=Rect2(seg*4,0,4,depth)
				1:local=Rect2(seg*4,32-depth,4,depth)
				2:local=Rect2(0,seg*4,depth,4)
				_:local=Rect2(32-depth,seg*4,depth,4)
			_tile(t,at,index,tint,local)

# ---------------------------------------------------------------- rows

static func draw_row(canvas:CanvasItem,origin:Vector2,y:int,from_x:int,to_x:int,ripe:Array,picked:Array)->void:
	var base:=origin.round()
	if y==RIDGE_ROW:_ridge(canvas,base,from_x,to_x)
	for x in range(from_x-3,to_x+3):
		_cell_decor(canvas,base+Vector2(x,y)*32.0,Vector2i(x,y))
	var hut:=_hut_rect()
	if hut.end.y-1==y and hut.end.x+1>=from_x and hut.position.x-1<=to_x:
		var feet:=base+Vector2((float(hut.position.x)+float(hut.size.x)*0.5)*32.0,float(hut.end.y)*32.0)
		_building(canvas,0,feet,192.0)
		_banner(canvas,feet+Vector2(-86,-70))
		_prop(canvas,feet+Vector2(76,2),P_SHRUB,34.0,Color(0.90,0.96,0.80))
	var shed:=_shed_rect()
	if shed.end.y-1==y and shed.end.x+1>=from_x and shed.position.x-1<=to_x:
		var feet:=base+Vector2((float(shed.position.x)+float(shed.size.x)*0.5)*32.0,float(shed.end.y)*32.0)
		_building(canvas,1,feet,192.0)
		_prop(canvas,feet+Vector2(-76,2),P_CRATES,34.0)
		_banner(canvas,feet+Vector2(86,-70))
	for id:String in TREE_IDS:
		var s:=_site(id)
		if s.y-1==y and s.x+3>=from_x and s.x-3<=to_x:
			var feet:=base+Vector2(float(s.x)*32.0+16.0,float(s.y)*32.0-2.0)
			_blit(canvas,"tree_"+id,_tree_image(id),feet-Vector2(TREE_FEET))
			_ladder(canvas,feet+Vector2(32,-4))
			var row:=TREE_IDS.find(id)
			if ripe.size()==3:
				for side in 2:
					var candidate:=row*2+side
					if candidate in picked:continue
					var tint_kind: String = "orange" if int(ripe[row])==candidate else "green"
					_fruit(canvas,feet.x-22.0+float(side)*44.0,feet.y-50.0,5.5,tint_kind)

## Distant hazy hills behind the north edge (two layers, whole 4px columns), low like the Chianan plain.
static func _ridge(canvas:CanvasItem,base:Vector2,from_x:int,to_x:int)->void:
	var bottom:=base.y+float(RIDGE_ROW+1)*32.0
	for px in range(from_x*32,to_x*32,4):
		var wx:=float(px)
		var far:=floorf((46.0+18.0*sin(wx*0.0031+0.6)+10.0*sin(wx*0.0087+2.1)+5.0*sin(wx*0.021))/4.0)*4.0
		var near:=floorf((24.0+10.0*sin(wx*0.0049+3.0)+6.0*sin(wx*0.0137+0.4))/4.0)*4.0
		canvas.draw_rect(Rect2(base.x+wx,bottom-far,4,far),FAR_RIDGE)
		canvas.draw_rect(Rect2(base.x+wx,bottom-far,4,6),FAR_RIDGE_LIGHT)
		canvas.draw_rect(Rect2(base.x+wx,bottom-near,4,near),NEAR_RIDGE)
		canvas.draw_rect(Rect2(base.x+wx,bottom-near,4,4),NEAR_RIDGE.lightened(0.14))

static func _cell_decor(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	var feet:=_cell_feet(at)
	var guide:=_site("guide")
	var pack:=_site("pack")
	var dock:=_site("dock")
	if p==STATION:
		var board:=_tex(STATION_SIGN_PATH)
		if board!=null:canvas.draw_texture_rect(board,Rect2(at+Vector2(0,-4),Vector2(32,24)),false)
		return
	if p==STATION+Vector2i(-1,0):
		_prop(canvas,feet,P_BENCH,40.0)
		return
	if p==STATION+Vector2i(1,-1):
		_lamp_post(canvas,at+Vector2(16,30))
		return
	if p==guide+Vector2i(1,0):
		_prop(canvas,feet,P_BOARD,48.0)
		return
	if p==guide+Vector2i(-2,0):
		_umbrella(canvas,at+Vector2(16,30),CLOTH_RED)
		return
	for id:String in TREE_IDS:
		var s:=_site(id)
		if p==s+Vector2i(-2,0):
			_signpost(canvas,at+Vector2(16,30),id)
			return
		if p==s+Vector2i(2,0):
			_picking_basket(canvas,at+Vector2(16,30),id)
			return
	if p==pack+Vector2i(-2,0):
		_prop(canvas,feet,P_CRATES,36.0)
		return
	if p==pack+Vector2i(-1,1):
		_scale(canvas,at+Vector2(16,30))
		return
	if p==dock+Vector2i(3,-1) or p==dock+Vector2i(-3,-1):
		_bollard_lamp(canvas,at+Vector2(16,30))
		return
	if p==dock+Vector2i(-2,1) or p==dock+Vector2i(2,1):
		_bollard(canvas,at+Vector2(16,30))
		return
	_plants(canvas,at,p)

static func _plants(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	if not _clear(p):return
	var h:=_hash(p,41)
	var feet:=_cell_feet(at)+Vector2(float((h>>9)%9)-4.0,0.0)
	# orchard grove: citrus trees on a loose grid along the far rows
	if p.y in GROVE_ROWS and (p.x+p.y/3)%4==0 and h%7!=0 and _edge(p)>=1:
		var variant:="grove_green" if (h>>6)%3==0 else "grove"
		var tint:=Color(0.96,0.98,0.88) if (h>>3)%2==0 else Color(0.90,0.96,0.84)
		_blit(canvas,"tree_"+variant,_tree_image(variant),feet-Vector2(TREE_FEET)+Vector2(0,-1),tint)
		return
	var edge:=_edge(p)
	var rate:=34
	if edge<=1:rate=5
	elif p.y<=18 or p.y>=36:rate=11
	elif edge<=3:rate=8
	if h%rate!=0:return
	var tall:=56.0+float((h>>8)%3)*8.0
	var tint2:=Color(0.96,0.98,0.86)
	match (h>>4)%8:
		0,1:_prop(canvas,feet,P_OAK,tall,tint2)
		2:_prop(canvas,feet,P_BIRCH,tall,tint2)
		3,4,5:_prop(canvas,feet,P_SHRUB,38.0,Color(0.90,0.96,0.80))
		_:_prop(canvas,feet,P_GRASS,34.0,Color(1.0,0.96,0.80))

# ---------------------------------------------------------------- procedural props

static func _lamp_post(t:Object,feet:Vector2)->void:
	_rf(t,feet,-5,-2,12,4,SHADOW)
	_rf(t,feet,-1,-48,3,48,WOOD_DARK)
	_rf(t,feet,-1,-48,1,48,WOOD)
	_rf(t,feet,-5,-50,10,12,CLOTH_RED)
	_rf(t,feet,-5,-52,10,2,Color("f2c75c"))
	_rf(t,feet,-5,-38,10,2,Color("f2c75c"))
	_rf(t,feet,-3,-47,6,6,Color("f9d98a"))

static func _umbrella(t:Object,feet:Vector2,col:Color)->void:
	_rf(t,feet,-8,-2,18,4,SHADOW)
	_rf(t,feet,-1,-42,3,42,WOOD)
	_rf(t,feet,-6,-4,13,4,WOOD_DARK)
	var widths:=[8,16,24,30,34]
	for i in 5:
		var w:float=float(widths[i])
		_rf(t,feet,-w*0.5+0.5,-54.0+float(i)*3.0,w,3,col if i%2==0 else col.lightened(0.12))
	_rf(t,feet,-17,-39,34,2,col.darkened(0.2))
	for rib in 5:
		_rf(t,feet,-14.0+float(rib)*7.0,-50.0+absf(float(rib)-2.0)*2.0,1,10,CLOTH_CREAM)
	_rf(t,feet,-2,-58,5,3,Color("f6e7b0"))

## Row sign: cream board with a fruit, tinted green/orange by row so the three rows read apart.
static func _signpost(t:Object,feet:Vector2,id:String)->void:
	_rf(t,feet,-6,-2,14,4,SHADOW)
	_rf(t,feet,-1,-30,3,30,WOOD)
	_rf(t,feet,-10,-42,20,16,WOOD_LIGHT)
	_rf(t,feet,-9,-41,18,14,CLOTH_CREAM)
	var body:=ORANGE
	var hi:=ORANGE_LIGHT
	if id=="tree_b":
		body=GREEN
		hi=GREEN_LIGHT
	_oval(t,feet.x+0.5,feet.y-34.0,5.0,5.0,OUT)
	_oval(t,feet.x+0.5,feet.y-34.0,4.0,4.0,body)
	_rf(t,feet,-3,-37,2,2,hi)
	_rf(t,feet,0,-42,3,2,Color("5c9a40"))
	_rf(t,feet,-10,-27,20,1,WOOD_DARK)
	if id=="tree_c":
		_rf(t,feet,5,-31,3,3,GREEN)
		_rf(t,feet,-8,-31,3,3,ORANGE)

static func _picking_basket(t:Object,feet:Vector2,id:String)->void:
	_rf(t,feet,-12,-2,26,4,SHADOW)
	_rf(t,feet,-10,-12,22,12,Color("a98a42"))
	_rf(t,feet,-10,-12,22,2,WOOD_LIGHT)
	_rf(t,feet,-10,-6,22,1,Color("6b4a1e"))
	for i in 3:
		var green:=(i+(1 if id=="tree_b" else 0))%2==1
		_oval(t,feet.x-5.0+float(i)*5.0,feet.y-14.0,3.0,3.0,GREEN if green else ORANGE)
		_rf(t,feet,-6.0+float(i)*5.0,-16,1,1,GREEN_LIGHT if green else ORANGE_LIGHT)

static func _ladder(t:Object,feet:Vector2)->void:
	_rf(t,feet,-4,-3,14,4,SHADOW)
	for i in 2:
		_rf(t,feet,float(i)*8.0-2.0+float(i)*-1.0,-46.0+float(i)*4.0,2,46.0-float(i)*4.0,WOOD_DARK)
	for r in 6:
		_rf(t,feet,-1,-40.0+float(r)*7.0,9,2,WOOD_LIGHT)

static func _scale(t:Object,feet:Vector2)->void:
	_rf(t,feet,-12,-2,26,4,SHADOW)
	_rf(t,feet,-11,-8,22,8,STONE_DARK)
	_rf(t,feet,-11,-8,22,2,STONE)
	_rf(t,feet,-1,-20,3,12,STONE_DARK)
	_rf(t,feet,-9,-22,18,3,WOOD_LIGHT)
	_oval(t,feet.x,feet.y-26.0,5.0,2.0,CLOTH_CREAM)
	_rf(t,feet,-3,-6,6,3,CLOTH_RED)

static func _bollard(t:Object,feet:Vector2)->void:
	_rf(t,feet,-7,-2,16,4,SHADOW)
	_rf(t,feet,-4,-14,9,14,WOOD_DARK)
	_rf(t,feet,-4,-14,3,14,WOOD)
	_rf(t,feet,-5,-16,11,3,WOOD_LIGHT)
	_rf(t,feet,-5,-8,11,2,STRAW)

static func _bollard_lamp(t:Object,feet:Vector2)->void:
	_lamp_post(t,feet)

## Festival pennant on a pole: pomelo on indigo.
static func _banner(t:Object,top:Vector2)->void:
	_rf(t,top,0,0,3,72,WOOD_DARK)
	_rf(t,top,3,2,18,26,INDIGO)
	_rf(t,top,3,2,18,2,CLOTH_CREAM)
	_rf(t,top,10,5,3,3,Color("5c9a40"))
	_oval(t,top.x+12.0,top.y+16.0,6.0,6.0,ORANGE_DARK)
	_oval(t,top.x+12.0,top.y+16.0,5.0,5.0,ORANGE)
	_rf(t,top,9,13,2,2,ORANGE_LIGHT)

# ---------------------------------------------------------------- fruit and trees

## Round pomelo/citrus fruit: dark rim, body, highlight, shaded lower right. kind "orange" or "green".
static func _fruit(t:Object,cx:float,cy:float,r:float,kind:String)->void:
	var body:=ORANGE
	var dark:=ORANGE_DARK
	var light:=ORANGE_LIGHT
	if kind=="green":
		body=GREEN
		dark=GREEN_DARK
		light=GREEN_LIGHT
	_oval(t,cx,cy,r+1.0,r+1.0,dark.darkened(0.45))
	_oval(t,cx,cy,r,r,body)
	_oval(t,cx+r*0.3,cy+r*0.35,r*0.7,r*0.6,dark)
	_oval(t,cx-r*0.15,cy-r*0.15,r*0.7,r*0.65,body)
	_fill(t,Rect2(cx-r*0.55,cy-r*0.6,maxf(1.0,roundf(r*0.45)),1),light)
	_fill(t,Rect2(cx-r*0.65,cy-r*0.3,1,maxf(1.0,roundf(r*0.3))),light)

static func _spot_kind(variant:String,i:int)->String:
	var spot:Vector2i=FRUIT_SPOTS[i]
	match variant:
		"tree_a":return "green" if spot.x<48 else "orange"
		"tree_b":return "orange" if spot.x<48 else "green"
		"tree_c":return "green" if i%2==0 else "orange"
		"grove_green":return "green"
	return "orange"

## Pixel citrus canopy with the existing village foliage, tinted and overlaid with pale fruit.
static func _tree_image(variant:String)->Image:
	var key:="treeimg_"+variant
	if _built.has(key):return _built[key]
	var img:=_blank(TREE_SIZE.x,TREE_SIZE.y)
	_oval(img,48.0,98.0,30.0,5.0,SHADOW)
	# Reuse the orchard's existing pixel foliage and bark as the source for the tinted citrus canopy.
	var atlas:=_image(PROPS_PATH)
	if atlas!=null:
		var crown:=atlas.get_region(Rect2i(0,0,64,64))
		crown.resize(92,96,Image.INTERPOLATE_NEAREST)
		var wash:=Color("b0ca83") if variant=="grove_green" else Color("c3ce84")
		for y in crown.get_height():
			for x in crown.get_width():
				var leaf:=crown.get_pixel(x,y)
				if leaf.a>0.0 and y<65:
					crown.set_pixel(x,y,leaf*wash)
		img.blend_rect(crown,Rect2i(0,0,92,96),Vector2i(2,6))
	# fruit
	var count:=FRUIT_SPOTS.size()
	for i in count:
		if variant=="grove" and i%4!=1:continue
		if variant=="grove_green" and i%3!=0:continue
		var spot:Vector2i=FRUIT_SPOTS[i]-Vector2i(0,9)
		if img.get_pixelv(spot).a<=0.0:continue
		var radius:=3.0 if variant.begins_with("tree_") else 2.5
		_fruit(img,float(spot.x),float(spot.y),radius,_spot_kind(variant,i))
		_ipx(img,spot.x,spot.y-int(radius)-2,LEAF_DARK[0])
	_built[key]=img
	return img

# ---------------------------------------------------------------- shipment crates

## The shared annual shipment: three crates by the pack site. A crate fills as each row is picked,
## gets its lid and red twine when packed, and is gone (empty pallets) once dispatched.
static func draw_crates(canvas:CanvasItem,origin:Vector2,picked:int,packed:bool,dispatched:bool,elapsed:float,still:bool)->void:
	var base:=origin.round()
	var tm:=0.0 if still else elapsed
	var pack:=_site("pack")
	var feet0:=base+Vector2(float(pack.x)*32.0+52.0,float(pack.y)*32.0+31.0)
	var n:=clampi(picked,0,3)
	for i in 3:
		var feet:=feet0+Vector2(float(i)*34.0,0.0)
		if dispatched:
			_pallet(canvas,feet)
			continue
		var hop:=0.0
		if packed and not still:hop=maxf(0.0,_wob(tm,2.2,float(i)*1.4,1.0))
		_crate(canvas,feet+Vector2(0.0,-hop),i<n,packed,i)

static func draw_wangan_crate(canvas:CanvasItem,feet:Vector2)->void:
	_crate(canvas,feet.round(),true,false,0)

static func _pallet(t:Object,feet:Vector2)->void:
	_rf(t,feet,-15,-1,30,4,SHADOW)
	_rf(t,feet,-14,-5,28,2,WOOD_LIGHT)
	_rf(t,feet,-14,-3,28,1,WOOD_DARK)
	for x in [-13.0,-2.0,10.0]:
		_rf(t,feet,x,-3,4,3,WOOD)

static func _crate(t:Object,feet:Vector2,filled:bool,closed:bool,index:int)->void:
	_rf(t,feet,-16,-2,32,5,SHADOW)
	_rf(t,feet,-14,-20,28,20,OUT)
	_rf(t,feet,-13,-19,26,18,WOOD)
	for s in 3:
		_rf(t,feet,-13,-19.0+float(s)*6.0,26,1,WOOD_LIGHT)
		_rf(t,feet,-13,-14.0+float(s)*6.0,26,1,WOOD_DARK)
	_rf(t,feet,-14,-20,28,3,WOOD_LIGHT)
	_rf(t,feet,-14,-17,28,1,WOOD_DARK)
	_rf(t,feet,-14,-20,3,20,WOOD_DARK)
	_rf(t,feet,11,-20,3,20,WOOD_DARK)
	if not closed:
		_rf(t,feet,-11,-23,22,4,Color("2b1d14"))
		if filled:
			for k in 4:
				var green:=(index+k)%2==0
				_fruit(t,feet.x-8.0+float(k)*5.4,feet.y-24.0-float(k%2),3.0,"green" if green else "orange")
		else:
			_rf(t,feet,-9,-23,18,1,STRAW)
	else:
		_rf(t,feet,-15,-24,30,5,WOOD_LIGHT)
		_rf(t,feet,-15,-20,30,1,WOOD_DARK)
		_rf(t,feet,-3,-24,4,24,CLOTH_RED)
		_rf(t,feet,-1,-24,1,24,Color("d9515c"))
		_rf(t,feet,5,-14,8,6,CLOTH_CREAM)
		_rf(t,feet,8,-12,2,2,CLOTH_RED)
		_rf(t,feet,-3,-27,4,3,CLOTH_RED)

# ---------------------------------------------------------------- icons

static func _icon_kind(id:String)->String:
	match id:
		"ripe","orange","yellow","pomelo","pomelo_ripe","ripe_fruit":return "ripe"
		"unripe","green","pomelo_green","unripe_fruit":return "unripe"
		"crate","box","pomelo_crate","madou_pomelo_crate":return "crate"
		"shipped","dispatched","sent","madou_pomelo_shipped":return "shipped"
	return ""

static func icon(id:String) -> Texture2D:
	var kind:=_icon_kind(id)
	if kind=="":return null
	if _icons.has(kind):return _icons[kind]
	_icons[kind]=ImageTexture.create_from_image(_icon_image(kind))
	return _icons[kind]

static func _icon_image(kind:String)->Image:
	var key:="icon_"+kind
	if _built.has(key):return _built[key]
	var img:=_blank()
	_fill(img,Rect2(5,29,22,2),Color(0.18,0.13,0.08,0.28))
	match kind:
		"ripe":_icon_fruit(img,"orange")
		"unripe":_icon_fruit(img,"green")
		"crate":_icon_crate(img,false)
		_:_icon_crate(img,true)
	_built[key]=img
	return img

static func _icon_fruit(img:Image,kind:String)->void:
	_fruit(img,16.0,19.0,10.0,kind)
	# stem, leaf and pore dimples
	_fill(img,Rect2(15,4,3,4),WOOD_DARK)
	_oval(img,22.0,6.0,5.0,2.5,LEAF_DARK[0].darkened(0.4))
	_oval(img,22.0,6.0,4.0,1.6,LEAF_DARK[1])
	_fill(img,Rect2(20,5,3,1),LEAF_LIGHT[1])
	var dark:=GREEN_DARK if kind=="green" else ORANGE_DARK
	for p:Vector2i in [Vector2i(12,22),Vector2i(19,24),Vector2i(21,17),Vector2i(15,26),Vector2i(10,17)]:
		_ipx(img,p.x,p.y,dark)

static func _icon_crate(img:Image,shipped:bool)->void:
	_fill(img,Rect2(3,14,26,15),OUT)
	_fill(img,Rect2(4,15,24,13),WOOD)
	for s in 2:
		_fill(img,Rect2(4,17+s*5,24,1),WOOD_LIGHT)
		_fill(img,Rect2(4,21+s*5,24,1),WOOD_DARK)
	_fill(img,Rect2(3,14,26,3),WOOD_LIGHT)
	if shipped:
		_fill(img,Rect2(2,10,28,5),WOOD_LIGHT)
		_fill(img,Rect2(2,14,28,1),WOOD_DARK)
		_fill(img,Rect2(13,8,4,21),CLOTH_RED)
		_fill(img,Rect2(14,8,1,21),Color("d9515c"))
		_fill(img,Rect2(18,18,9,8),CLOTH_CREAM)
		for p:Vector2i in [Vector2i(20,22),Vector2i(21,23),Vector2i(22,22),Vector2i(23,21),Vector2i(24,20)]:
			_ipx(img,p.x,p.y,Color("3f8a3a"))
		for y in [12,18,24]:
			_fill(img,Rect2(0,y,3,1),Color(0.45,0.38,0.28,0.8))
	else:
		_fill(img,Rect2(5,11,22,4),Color("2b1d14"))
		_fruit(img,9.0,11.0,3.5,"orange")
		_fruit(img,16.0,9.0,3.5,"green")
		_fruit(img,23.0,11.0,3.5,"orange")

# ---------------------------------------------------------------- UI pictures (112x96)

static func picture(site:String)->Texture2D:
	if site not in SITE_IDS:return null
	if _pictures.has(site):return _pictures[site]
	var img:=Image.create(PICTURE_SIZE.x,PICTURE_SIZE.y,false,Image.FORMAT_RGBA8)
	img.fill(Color("bcd9e4"))
	match site:
		"guide":_pic_guide(img)
		"tree_a","tree_b","tree_c":_pic_tree(img,site)
		"pack":_pic_pack(img)
		"dock":_pic_dock(img)
	var texture:=ImageTexture.create_from_image(img)
	_pictures[site]=texture
	return texture

static func _pic_backdrop(img:Image,top:int,index:int,tint:Color)->void:
	for x in range(0,PICTURE_SIZE.x,2):
		var far:=int(10.0+6.0*sin(float(x)*0.07+0.5)+3.0*sin(float(x)*0.19))
		_fill(img,Rect2(x,top-far,2,far),FAR_RIDGE)
		_fill(img,Rect2(x,top-far,2,2),FAR_RIDGE_LIGHT)
		var near:=int(5.0+3.0*sin(float(x)*0.11+2.0))
		_fill(img,Rect2(x,top-near,2,near),NEAR_RIDGE)
	for ty in 3:
		for tx in range(-1,4):
			var h:=_hash(Vector2i(tx,ty),7)
			_tile(img,Vector2(tx*32-6,top+ty*32),(T_GRASS_LIGHT if h%3==0 else index),tint)

static func _shade_strip(img:Image)->void:
	_fill(img,Rect2(0,92,PICTURE_SIZE.x,4),Color(0.10,0.07,0.05,0.18))

static func _pic_guide(img:Image)->void:
	_pic_backdrop(img,30,T_GRASS,GRASS_TINT)
	for tx in range(-1,4):
		_tile(img,Vector2(tx*32-6,66),T_CLAY if tx%2==0 else T_DRY_CLAY,Color(0.98,0.90,0.76))
	_blit(img,"tree_grove",_tree_image("grove"),Vector2(66,-12))
	_building(img,0,Vector2(46,72),96.0)
	_prop(img,Vector2(90,86),P_BOARD,40.0)
	_umbrella(img,Vector2(14,86),CLOTH_RED)
	_banner(img,Vector2(76,6))
	_shade_strip(img)

static func _pic_tree(img:Image,site:String)->void:
	_pic_backdrop(img,30,T_GRASS,GRASS_TINT)
	for tx in range(-1,4):
		_tile(img,Vector2(tx*32-6,70),T_GRASS_DARK,Color(0.88,0.94,0.64))
	_blit(img,"tree_grove_green",_tree_image("grove_green"),Vector2(-34,-28))
	_blit(img,"tree_grove",_tree_image("grove"),Vector2(50,-28))
	_oval(img,56.0,88.0,22.0,5.0,Color("6b4a33"))
	_blit(img,"tree_"+site,_tree_image(site),Vector2(8,-10))
	_blit(img,"icon_ripe",_icon_image("ripe"),Vector2(4,62))
	_blit(img,"icon_unripe",_icon_image("unripe"),Vector2(78,62))
	_shade_strip(img)

static func _pic_pack(img:Image)->void:
	_pic_backdrop(img,28,T_GRASS,GRASS_TINT)
	for tx in range(-1,4):
		_tile(img,Vector2(tx*32-6,58),T_CLAY if tx%2==0 else T_DRY_CLAY,Color(0.98,0.90,0.76))
		_tile(img,Vector2(tx*32-6,90),T_CLAY,Color(0.98,0.90,0.76))
	_building(img,1,Vector2(56,66),104.0)
	_crate(img,Vector2(30,90),true,false,0)
	_crate(img,Vector2(64,90),true,true,1)
	_prop(img,Vector2(100,80),P_CRATES,34.0)
	_shade_strip(img)

static func _pic_dock(img:Image)->void:
	_pic_backdrop(img,28,T_GRASS,GRASS_TINT)
	for tx in range(-1,4):
		_tile(img,Vector2(tx*32-6,52),T_SHALLOW if tx%2==0 else T_WATER,Color(0.78,0.94,0.90))
	for ty in 2:
		for tx in range(0,4):
			_planks(img,Vector2(tx*32-8,60+ty*32-16),Vector2i(tx,ty))
	for x in [8.0,96.0]:
		_bollard(img,Vector2(x,66))
	_crate(img,Vector2(38,86),true,true,0)
	_crate(img,Vector2(72,86),true,true,1)
	_banner(img,Vector2(100,0))
	_shade_strip(img)
