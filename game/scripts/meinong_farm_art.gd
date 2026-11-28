extends RefCounted
## Painter for the 32px 高雄・美濃 winter white radish festival farm (display only, no collision, no World dependency).
##
## Every pixel comes from existing rasters (village-preview terrain/props, tea-ceramics buildings,
## life-art bamboo clump, ui-life station sign) plus original pixel shapes drawn in code (radish plants,
## tobacco-curing barns, oil-paper parasols, drying racks, stove and pot, villagers, lanterns, icons).
## A missing raster simply draws nothing (ground tiles fall back to flat colour).
## Pure drawing, no draw_set_transform: every position is a whole pixel on the TILE=32 grid.
##
## Geometry: BOUNDS Rect2i(12,13,51,29); STATION(15,28) west; farm centre; open kitchen and drying east.
## meinong_farm.gd is asked for a one-argument terrain query (terrain/terrain_at/role) when it offers one;
## otherwise the layout below is used, so ground and props never fail to draw.
##
## Contract:
##   ground(canvas,at,cell,elapsed)                      one ground cell (elapsed 0.0 = reduced motion)
##   draw_row(canvas,origin,y,from_x,to_x)               everything standing on row y (breeze = last ground() elapsed)
##   draw_activity(canvas,origin,plots,elapsed,still,meal) radishes, steam, workers, shared meal (still = reduced motion)
##   picture(site)->Texture2D                            112x96 vignette for the six sites
##   icon(id)->Texture2D                                 32x32 radish / basket / soup / dried radish

const FARM=preload("res://scripts/meinong_farm.gd")

const TERRAIN_PATH:="res://assets/village-preview/terrain.png"
const PROPS_PATH:="res://assets/village-preview/props.png"
const BUILDINGS_PATH:="res://assets/tea-ceramics/buildings.png"
const BAMBOO_PATH:="res://assets/life-art/bamboo-clump.png"
const STATION_SIGN_PATH:="res://assets/ui-life/handcarved-home-sign.png"

const BOUNDS:=FARM.BOUNDS
const STATION:=FARM.STATION
const SITE_IDS:=FARM.ORDER
const SITES:=FARM.SITES
const CROPS:=FARM.RADISHES

const FIELD_A:=FARM.FIELD_A
const FIELD_B:=FARM.FIELD_B
const BUILDINGS:=[{"rect":Rect2i(17,21,6,4),"kind":0},{"rect":Rect2i(40,21,6,4),"kind":1},{"rect":Rect2i(46,21,6,4),"kind":2}]
const BARNS:=[Rect2i(23,17,3,3),Rect2i(58,18,3,3)]
const RACKS:=[Rect2i(53,23,6,2),Rect2i(53,25,6,2)]
const STOVE:=Vector2i(49,25)
const TABLE_CELLS:=FARM.MEAL_TABLE
const RIDGE_ROW:=12

# village-preview/terrain.png, 4x4 cells of 32px.
const T_GRASS:=0
const T_GRASS_LIGHT:=1
const T_CLAY:=4
const T_SAND:=5
const T_SOIL:=6
const T_SOIL_ROWS:=7
const T_WATER:=8
const T_SHALLOW:=9
const T_COBBLE:=11
const T_GRASS_FLECK:=12
const T_GRASS_DARK:=13
const T_DRY_CLAY:=14
# village-preview/props.png, 4x4 cells of 64px.
const P_OAK:=0
const P_PINE:=1
const P_BIRCH:=2
const P_AUTUMN:=3
const P_SHRUB:=5
const P_ROCK:=6
const P_GRASS:=7
const P_BOARD:=9
const P_CRATES:=10
const P_BENCH:=11

const SHADOW:=Color(0.10,0.07,0.05,0.22)
const WOOD:=Color("8a5a3a")
const WOOD_LIGHT:=Color("c39a63")
const WOOD_DARK:=Color("5a3d28")
const BAMBOO_COL:=Color("c9b46a")
const BAMBOO_DARK:=Color("8e7a3c")
const STRAW:=Color("dcc27a")
const STONE:=Color("a39b8c")
const STONE_DARK:=Color("6f685c")
const BRICK:=Color("a9533a")
const BRICK_DARK:=Color("7a3a2a")
const ROOF:=Color("4a4d55")
const ROOF_LIGHT:=Color("6a6e78")
const POT_DARK:=Color("3a3a40")
const POT_LIGHT:=Color("6b6d75")
const CLOTH_RED:=Color("b8323f")
const CLOTH_CREAM:=Color("f3e6c8")
const INDIGO:=Color("2d4f8c")
const FAR_RIDGE:=Color("8fa9b8")
const FAR_RIDGE_LIGHT:=Color("a9c0cb")
const NEAR_RIDGE:=Color("6f8f77")
const OUT:=Color("3b2c14")
const ROOT_WHITE:=Color("f2f4ec")
const ROOT_SHADE:=Color("cdd9dd")
const ROOT_DEEP:=Color("a9bcc4")
const ROOT_OUTLINE:=Color("5d6f62")
const GREEN_TINT:=Color("a9c98a")
const LEAF_DARK:=[Color("3d7a38"),Color("4f9140"),Color("386d32")]
const LEAF_LIGHT:=[Color("86b84e"),Color("9ccb5a"),Color("78ad48")]
const GRASS_TINT:=Color(0.92,0.95,0.66)
const PICTURE_SIZE:=Vector2i(112,96)
static var _cache:Dictionary={}
static var _images:Dictionary={}
static var _built:Dictionary={}
static var _textures:Dictionary={}
static var _pictures:Dictionary={}
static var _icons:Dictionary={}
static var _role_cache:Dictionary={}
static var _phase:=0.0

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
		T_CLAY,T_SAND,T_DRY_CLAY:return Color("d8c08f")
		T_SOIL,T_SOIL_ROWS:return Color("8a7660")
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

static func _bamboo(t:Object,feet:Vector2,height:float,tint:=Color.WHITE)->void:
	var texture:=_tex(BAMBOO_PATH)
	if texture==null:return
	var size:=texture.get_size()
	var w:=roundf(height*size.x/maxf(1.0,size.y))
	_sprite(t,BAMBOO_PATH,Rect2(Vector2.ZERO,size),Rect2((feet+Vector2(-w*0.5,-height)).round(),Vector2(w,height)),tint)

## Cottage sheet (128px cells: 0 green-roof shop, 1 brick workshop, 2 kiln shed) at span px, bottom on `feet`.
static func _building(t:Object,kind:int,feet:Vector2,span:float)->void:
	_fill(t,Rect2(feet+Vector2(-span*0.5+10.0,-10),Vector2(span-20.0,11)),SHADOW)
	_sprite(t,BUILDINGS_PATH,Rect2(128*kind,0,128,128),Rect2((feet+Vector2(-span*0.5,-span+6.0)).round(),Vector2(span,span)))

static func _img_tex(key:String,image:Image)->Texture2D:
	if not _textures.has(key):_textures[key]=ImageTexture.create_from_image(image)
	return _textures[key]

static func _blit(t:Object,key:String,image:Image,pos:Vector2)->void:
	if image==null:return
	if t is Image:
		(t as Image).blend_rect(image,Rect2i(Vector2i.ZERO,image.get_size()),Vector2i(pos.round()))
	else:
		(t as CanvasItem).draw_texture(_img_tex(key,image),pos.round())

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
	for b:Dictionary in BUILDINGS:
		var r:Rect2i=b["rect"]
		if r.grow(margin).has_point(p):return true
	for r:Rect2i in BARNS:
		if r.grow(margin).has_point(p):return true
	for r:Rect2i in RACKS:
		if r.grow(margin).has_point(p):return true
	if FIELD_A.grow(1).has_point(p) or FIELD_B.grow(1).has_point(p):return true
	if Rect2i(44,24,10,5).has_point(p):return true
	if absi(STATION.x-p.x)<=3 and absi(STATION.y-p.y)<=3:return true
	for id:String in SITE_IDS:
		var s:Vector2i=SITES[id]
		if absi(s.x-p.x)<=2 and absi(s.y-p.y)<=2:return true
	return false

static func _clear(p:Vector2i)->bool:
	if _reserved(p,2):return false
	var role:=_role(p)
	return role=="grass" or role=="outside"

# ---------------------------------------------------------------- ground

static func ground(canvas:CanvasItem,at:Vector2,cell:Vector2i,elapsed:float)->void:
	_phase=elapsed
	var origin:=at.round()
	match _role(cell):
		"water":_water(canvas,origin,cell,elapsed)
		"path":_path(canvas,origin,cell)
		"field":_field(canvas,origin,cell)
		"yard":_yard(canvas,origin,cell)
		"stones":_stones(canvas,origin,cell)
		"outside":_outside(canvas,origin,cell)
		_:_grass(canvas,origin,cell)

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
	_lip(t,at,p,T_GRASS,Color(0.86,0.93,0.62),["grass"])

static func _yard(t:Object,at:Vector2,p:Vector2i)->void:
	var h:=_hash(p)
	_tile(t,at,T_CLAY if h%3 else T_DRY_CLAY,Color(0.99,0.93,0.80).darkened(float(h%4)*0.015))
	if h%4==0:_tile(t,at,T_COBBLE,Color(0.97,0.94,0.88,0.85),Rect2(2+h%10,3+(h>>3)%12,16,12))
	if h%5==0:_fill(t,Rect2(at+Vector2(4+h%20,8+(h>>4)%18),Vector2(3,1)),Color(0.98,0.95,0.84,0.8))
	_lip(t,at,p,T_GRASS,Color(0.86,0.93,0.62),["grass"])

static func _stones(t:Object,at:Vector2,p:Vector2i)->void:
	var h:=_hash(p)
	_tile(t,at,T_COBBLE,Color(0.96,0.95,0.92).darkened(float(h%4)*0.02))
	if h%4==0:_fill(t,Rect2(at+Vector2(3+h%20,4+(h>>3)%22),Vector2(5,2)),Color(0.46,0.58,0.36,0.5))

static func _field(t:Object,at:Vector2,p:Vector2i)->void:
	var h:=_hash(p)
	var top:=p.y==FIELD_A.position.y
	_tile(t,at,T_SOIL_ROWS if top else T_SOIL,Color(0.96,0.88,0.80).darkened(float(h%4)*0.015))
	_fill(t,Rect2(at+Vector2(0,5),Vector2(32,2)),Color(0.20,0.12,0.07,0.26))
	_fill(t,Rect2(at+Vector2(0,7),Vector2(32,1)),Color(1.0,0.92,0.78,0.18))
	_fill(t,Rect2(at+Vector2(0,21),Vector2(32,2)),Color(0.20,0.12,0.07,0.26))
	_fill(t,Rect2(at+Vector2(0,23),Vector2(32,1)),Color(1.0,0.92,0.78,0.18))
	if h%3==0:_fill(t,Rect2(at+Vector2(3+h%22,11+(h>>3)%7),Vector2(4,1)),Color(STRAW,0.8))
	if p in CROPS:
		_fill(t,Rect2(at+Vector2(7,22),Vector2(18,7)),Color("4d3524"))
		_fill(t,Rect2(at+Vector2(9,21),Vector2(14,3)),Color("6b4a33"))
		_fill(t,Rect2(at+Vector2(11,21),Vector2(5,1)),Color("8a6446"))
	_lip(t,at,p,T_GRASS,Color(0.86,0.93,0.62),["grass"])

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

static func draw_row(canvas:CanvasItem,origin:Vector2,y:int,from_x:int,to_x:int)->void:
	var base:=origin.round()
	if y==RIDGE_ROW:_ridge(canvas,base,from_x,to_x)
	for x in range(from_x-2,to_x+2):
		_cell_decor(canvas,base+Vector2(x,y)*32.0,Vector2i(x,y))
	for b:Dictionary in BUILDINGS:
		var r:Rect2i=b["rect"]
		if r.end.y-1==y and r.end.x+1>=from_x and r.position.x-1<=to_x:
			_building(canvas,int(b["kind"]),base+Vector2((float(r.position.x)+float(r.size.x)*0.5)*32.0,float(r.end.y)*32.0),192.0)
			_building_dressing(canvas,base,r,int(b["kind"]))
	for r:Rect2i in BARNS:
		if r.end.y-1==y and r.end.x+2>=from_x and r.position.x-2<=to_x:
			_barn(canvas,base+Vector2((float(r.position.x)+float(r.size.x)*0.5)*32.0,float(r.end.y)*32.0-2.0))
	for r:Rect2i in RACKS:
		if r.end.y-1==y and r.end.x+1>=from_x and r.position.x-1<=to_x:
			_rack(canvas,base+Vector2(float(r.position.x)*32.0+2.0,float(r.end.y)*32.0-2.0),r.size.x*32-4,_phase)

## Mount Yuemei style ridge silhouettes behind the north edge (two hazy layers, whole 4px columns).
static func _ridge(canvas:CanvasItem,base:Vector2,from_x:int,to_x:int)->void:
	var bottom:=base.y+float(RIDGE_ROW+1)*32.0
	for px in range(from_x*32,to_x*32,4):
		var wx:=float(px)
		var far:=floorf((96.0+34.0*sin(wx*0.0031+0.6)+20.0*sin(wx*0.0087+2.1)+10.0*sin(wx*0.021))/4.0)*4.0
		var near:=floorf((50.0+22.0*sin(wx*0.0049+3.0)+10.0*sin(wx*0.0137+0.4))/4.0)*4.0
		canvas.draw_rect(Rect2(base.x+wx,bottom-far,4,far),FAR_RIDGE)
		canvas.draw_rect(Rect2(base.x+wx,bottom-far,4,6),FAR_RIDGE_LIGHT)
		canvas.draw_rect(Rect2(base.x+wx,bottom-near,4,near),NEAR_RIDGE)
		canvas.draw_rect(Rect2(base.x+wx,bottom-near,4,4),NEAR_RIDGE.lightened(0.14))
		if (px/4)%3==0:canvas.draw_rect(Rect2(base.x+wx,bottom-near-4.0,4,4),NEAR_RIDGE.darkened(0.08))

static func _cell_decor(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	var feet:=_cell_feet(at)
	if p==STATION:
		var board:=_tex(STATION_SIGN_PATH)
		if board!=null:canvas.draw_texture_rect(board,Rect2(at+Vector2(0,-4),Vector2(32,24)),false)
		return
	if p==Vector2i(14,27):
		_prop(canvas,feet,P_BENCH,40.0)
		return
	if p==Vector2i(16,26) or p==Vector2i(56,26):
		_lamp_post(canvas,at+Vector2(16,30))
		return
	if p==Vector2i(18,27):
		_umbrella(canvas,at+Vector2(16,30),CLOTH_RED)
		return
	if p==Vector2i(21,27):
		_prop(canvas,feet,P_BOARD,48.0)
		return
	if p==Vector2i(26,24) or p==Vector2i(33,24):
		_signpost(canvas,at+Vector2(16,30))
		return
	if p==Vector2i(32,24):
		_scarecrow(canvas,at+Vector2(16,30),_phase)
		return
	if p.y==FIELD_A.position.y-1 and ((p.x>=FIELD_A.position.x and p.x<FIELD_A.end.x) or (p.x>=FIELD_B.position.x and p.x<FIELD_B.end.x)):
		_fence(canvas,at)
		return
	if p==Vector2i(41,27):
		_prop(canvas,feet,P_CRATES,36.0)
		return
	if p==Vector2i(42,27):
		_tub(canvas,at+Vector2(16,30))
		return
	if p==Vector2i(44,27) or p==Vector2i(45,27):
		_blit(canvas,"icon_basket",_icon_image("basket"),at+Vector2(0,1))
		return
	if p==STOVE:
		_stove(canvas,at+Vector2(16,30),_phase)
		return
	if p.y==27 and (p.x==53 or p.x==54 or p.x==56 or p.x==57):
		_tray(canvas,at+Vector2(16,30),p.x)
		return
	_plants(canvas,at,p)

static func _plants(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	if not _clear(p):return
	var h:=_hash(p,41)
	var edge:=_edge(p)
	var rate:=26
	if edge<=1:rate=4
	elif p.y<=19 or p.y>=36:rate=8
	elif edge<=3:rate=6
	if h%rate!=0:return
	var feet:=_cell_feet(at)+Vector2(float((h>>9)%9)-4.0,0.0)
	var tall:=64.0+float((h>>8)%3)*8.0
	var tint:=Color(0.96,0.98,0.86)
	match (h>>4)%10:
		0,1:_prop(canvas,feet,P_OAK,tall,tint)
		2:_prop(canvas,feet,P_BIRCH,tall,tint)
		3:_prop(canvas,feet,P_AUTUMN,tall-8.0,tint)
		4:_prop(canvas,feet,P_PINE,tall,Color(0.88,0.96,0.86))
		5,6,7:
			var sway:=_wob(_phase,1.2,float(h%7),1.0)
			_bamboo(canvas,feet+Vector2(sway,0.0),56.0+float((h>>10)%3)*8.0)
		8:_prop(canvas,feet,P_SHRUB,38.0,Color(0.90,0.96,0.80))
		_:_prop(canvas,feet,P_GRASS,34.0,Color(1.0,0.96,0.80))

# ---------------------------------------------------------------- procedural props

static func _barn(t:Object,feet:Vector2)->void:
	_rf(t,feet,-52,-4,104,6,SHADOW)
	_rf(t,feet,-36,-54,72,54,BRICK)
	for r in 9:
		_rf(t,feet,-36,-54+r*6+5,72,1,BRICK_DARK)
		for c in 6:
			_rf(t,feet,-36+c*12+(r%2)*6,-54+r*6,1,5,BRICK_DARK)
	_rf(t,feet,-38,-9,76,9,STONE)
	_rf(t,feet,-38,-9,76,1,STONE.lightened(0.2))
	_rf(t,feet,-7,-24,14,24,Color("2b1d14"))
	_rf(t,feet,-5,-28,10,4,Color("2b1d14"))
	_rf(t,feet,-28,-40,3,9,Color("2b1d14"))
	_rf(t,feet,25,-40,3,9,Color("2b1d14"))
	for i in 7:
		_rf(t,feet,-48+i*3,-56-i*2,96-i*6,2,ROOF if i%2==0 else ROOF_LIGHT)
	_rf(t,feet,-25,-92,50,22,BRICK)
	for r in 4:
		_rf(t,feet,-25,-92+r*6+5,50,1,BRICK_DARK)
	_rf(t,feet,-6,-88,12,12,Color("2b1d14"))
	_rf(t,feet,-4,-91,8,3,Color("2b1d14"))
	_rf(t,feet,-3,-80,6,2,BRICK_DARK.lightened(0.1))
	for i in 11:
		_rf(t,feet,-36+i*3,-94-i*2,72-i*6,2,ROOF if i%2==0 else ROOF_LIGHT)

static func _rack(t:Object,feet:Vector2,width:int,tm:float)->void:
	_rf(t,feet,0,-2,float(width),4,SHADOW)
	for px in range(0,width,64):
		_rf(t,feet,float(px),-46,4,46,BAMBOO_DARK)
		_rf(t,feet,float(px),-46,1,46,BAMBOO_COL)
	_rf(t,feet,float(width-4),-46,4,46,BAMBOO_DARK)
	for bar in 2:
		var by:=-44.0+float(bar)*17.0
		_rf(t,feet,0,by,float(width),3,BAMBOO_COL)
		_rf(t,feet,0,by+2.0,float(width),1,BAMBOO_DARK)
		var i:=0
		for sx in range(6,width-6,6):
			var ln:=12.0+float((i*5+bar*3)%5)*1.5
			var sway:=_wob(tm,1.2,float(i)*0.7,1.0)
			var col:=Color("ecd9a8") if (i+bar)%2==0 else Color("d3a65a")
			_rf(t,feet,float(sx),by+3.0,3,ln-4.0,col)
			_rf(t,feet,float(sx)+sway,by+ln-1.0,3,4,col.darkened(0.08))
			i+=1

static func _tray(t:Object,feet:Vector2,seed_x:int)->void:
	_rf(t,feet,-14,-2,30,4,SHADOW)
	_rf(t,feet,-12,-9,26,9,BAMBOO_DARK)
	_rf(t,feet,-14,-8,30,6,BAMBOO_COL)
	_rf(t,feet,-11,-8,24,4,Color("efe0b4"))
	for i in 7:
		var o:=(seed_x*7+i*5)%5
		_rf(t,feet,-10+float(i)*3.4,-8+float(o%3),3,1,Color("c99a52"))

static func _stove(t:Object,feet:Vector2,_tm:float)->void:
	_sprite(t,"res://assets/ui-life/public-kitchen-stove.png",Rect2(0,0,64,64),
		Rect2((feet-Vector2(24,46)).round(),Vector2(48,48)))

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

static func _scarecrow(t:Object,feet:Vector2,tm:float)->void:
	var sw:=_wob(tm,1.4,0.5,1.0)
	_rf(t,feet,-7,-2,16,4,SHADOW)
	_rf(t,feet,-1,-38,3,38,WOOD)
	_rf(t,feet,-14,-28,28,3,WOOD)
	_rf(t,feet,-8,-30,16,16,INDIGO)
	_rf(t,feet,-8,-30,3,16,INDIGO.lightened(0.15))
	_rf(t,feet,-14,-28+sw,4,10,INDIGO)
	_rf(t,feet,10,-28-sw,4,10,INDIGO)
	_rf(t,feet,-5,-43,10,10,Color("efe2bd"))
	_rf(t,feet,-3,-40,2,2,OUT)
	_rf(t,feet,2,-40,2,2,OUT)
	_rf(t,feet,-13,-46,26,3,STRAW)
	_rf(t,feet,-6,-50,12,5,STRAW)
	_rf(t,feet,-13,-44,26,1,BAMBOO_DARK)

static func _lamp_post(t:Object,feet:Vector2)->void:
	_rf(t,feet,-5,-2,12,4,SHADOW)
	_rf(t,feet,-1,-48,3,48,WOOD_DARK)
	_rf(t,feet,-1,-48,1,48,WOOD)
	_rf(t,feet,-5,-50,10,12,CLOTH_RED)
	_rf(t,feet,-5,-52,10,2,Color("f2c75c"))
	_rf(t,feet,-5,-38,10,2,Color("f2c75c"))
	_rf(t,feet,-3,-47,6,6,Color("f9d98a"))

static func _signpost(t:Object,feet:Vector2)->void:
	_rf(t,feet,-6,-2,14,4,SHADOW)
	_rf(t,feet,-1,-30,3,30,WOOD)
	_rf(t,feet,-10,-42,20,16,WOOD_LIGHT)
	_rf(t,feet,-9,-41,18,14,CLOTH_CREAM)
	_rf(t,feet,-3,-40,6,3,Color("5c9a40"))
	_rf(t,feet,-3,-37,6,7,ROOT_WHITE)
	_rf(t,feet,-2,-30,4,2,ROOT_WHITE)
	_rf(t,feet,1,-37,2,7,ROOT_SHADE)
	_rf(t,feet,-10,-27,20,1,WOOD_DARK)

static func _fence(t:Object,at:Vector2)->void:
	var feet:=at+Vector2(0,30)
	_rf(t,feet,0,-10,32,2,BAMBOO_COL)
	_rf(t,feet,0,-17,32,2,BAMBOO_COL)
	_rf(t,feet,0,-9,32,1,BAMBOO_DARK)
	for px in [2.0,28.0]:
		_rf(t,feet,px,-22,3,22,BAMBOO_DARK)
		_rf(t,feet,px,-22,1,22,BAMBOO_COL)

static func _tub(t:Object,feet:Vector2)->void:
	_rf(t,feet,-16,-2,34,4,SHADOW)
	_rf(t,feet,-14,-12,28,12,WOOD)
	_rf(t,feet,-14,-12,28,2,WOOD_LIGHT)
	_rf(t,feet,-12,-11,24,4,Color("8fc3cf"))
	for i in 3:
		_rf(t,feet,-9.0+float(i)*8.0,-12.0+float(i%2),6,3,ROOT_WHITE)
	_rf(t,feet,-14,-8,28,1,WOOD_DARK)
	_rf(t,feet,-14,-3,28,1,WOOD_DARK)

static func _lantern(t:Object,top:Vector2,tm:float,glow:bool)->void:
	if glow:_fill(t,Rect2(top.x-8,top.y-2,16,18),Color(1.0,0.72,0.30,0.14))
	_fill(t,Rect2(top.x-3,top.y-3,6,3),Color("f2c75c"))
	_fill(t,Rect2(top.x-4,top.y,8,10),CLOTH_RED)
	_fill(t,Rect2(top.x-4,top.y,2,10),Color("d9515c"))
	_fill(t,Rect2(top.x-4,top.y+4,8,1),Color("8e2330"))
	_fill(t,Rect2(top.x-2,top.y+10,4,2),Color("f2c75c"))
	_fill(t,Rect2(top.x,top.y+12+_wob(tm,2.0,top.x,1.0),1,4),Color("f2c75c"))

static func _building_dressing(canvas:CanvasItem,base:Vector2,r:Rect2i,kind:int)->void:
	var feet:=base+Vector2((float(r.position.x)+float(r.size.x)*0.5)*32.0,float(r.end.y)*32.0)
	match kind:
		0:
			_banner(canvas,feet+Vector2(-86,-70))
			_prop(canvas,feet+Vector2(76,2),P_SHRUB,34.0,Color(0.90,0.96,0.80))
		1:
			_prop(canvas,feet+Vector2(-76,2),P_CRATES,34.0)
		2:
			_banner(canvas,feet+Vector2(86,-70))

## Festival pennant on a pole: white radish on indigo.
static func _banner(t:Object,top:Vector2)->void:
	_rf(t,top,0,0,3,72,WOOD_DARK)
	_rf(t,top,3,2,18,26,INDIGO)
	_rf(t,top,3,2,18,2,CLOTH_CREAM)
	_rf(t,top,9,6,6,3,Color("5c9a40"))
	_rf(t,top,9,9,6,11,ROOT_WHITE)
	_rf(t,top,11,20,2,4,ROOT_WHITE)

# ---------------------------------------------------------------- radish plants

static func _ell(img:Image,cx:float,cy:float,rx:float,ry:float,c:Color)->void:
	for y in range(floori(cy-ry),ceili(cy+ry)+1):
		for x in range(floori(cx-rx),ceili(cx+rx)+1):
			var dx:=(float(x)+0.5-cx)/rx
			var dy:=(float(y)+0.5-cy)/ry
			if dx*dx+dy*dy<=1.0 and x>=0 and y>=0 and x<img.get_width() and y<img.get_height():
				img.set_pixel(x,y,c)

static func _ipx(img:Image,x:int,y:int,c:Color)->void:
	if x>=0 and y>=0 and x<img.get_width() and y<img.get_height():img.set_pixel(x,y,c)

static func _line(img:Image,a:Vector2,b:Vector2,c:Color)->void:
	var steps:=maxi(1,roundi(maxf(absf(b.x-a.x),absf(b.y-a.y))))
	for i in steps+1:
		var p:=a.lerp(b,float(i)/float(steps))
		_ipx(img,roundi(p.x),roundi(p.y),c)

static func _blank(w:int=32,h:int=32)->Image:
	var img:=Image.create_empty(w,h,false,Image.FORMAT_RGBA8)
	img.fill(Color(0,0,0,0))
	return img

static func _leaf(img:Image,a:Vector2,ctrl:Vector2,b:Vector2,w:float,index:int)->void:
	var dark:Color=LEAF_DARK[index%3]
	var light:Color=LEAF_LIGHT[index%3]
	var pts:Array=[]
	for k in 17:
		var u:=float(k)/16.0
		pts.append([a.lerp(ctrl,u).lerp(ctrl.lerp(b,u),u),maxf(0.8,w*(0.35+0.65*sin(u*PI)))])
	for q:Array in pts:
		var p:Vector2=q[0]
		var r:float=q[1]
		_ell(img,p.x,p.y,r+0.6,r*0.85+0.6,dark.darkened(0.35))
	for q:Array in pts:
		var p:Vector2=q[0]
		var r:float=q[1]
		_ell(img,p.x,p.y,r,r*0.85,dark)
	for k in range(4,14):
		var q:Array=pts[k]
		var p:Vector2=q[0]
		var r:float=q[1]
		_ell(img,p.x-0.6,p.y-0.8,r*0.5,r*0.4,light)

static func _root(img:Image,cx:float,cy:float,rx:float,ry:float,maxy:int)->void:
	for y in range(floori(cy-ry)-1,mini(maxy,ceili(cy+ry)+1)+1):
		for x in range(floori(cx-rx)-1,ceili(cx+rx)+2):
			var dx:=(float(x)+0.5-cx)/rx
			var dy:=(float(y)+0.5-cy)/ry
			var d:=dx*dx+dy*dy
			if d>1.0:
				if d<=1.32:_ipx(img,x,y,ROOT_OUTLINE)
				continue
			var col:=ROOT_WHITE
			if dx>0.7:col=ROOT_DEEP
			elif dx>0.3:col=ROOT_SHADE
			elif dx<-0.45 and dy<0.3:col=Color.WHITE
			if dy<-0.4:col=col.lerp(GREEN_TINT,0.55)
			_ipx(img,x,y,col)

## 32x32 plant, feet at (16,28). part "root" (white shoulder) or "leaves".
static func _radish_image(size:String,part:String)->Image:
	var key:="radish_%s_%s"%[size,part]
	if _built.has(key):return _built[key]
	var img:=_blank()
	if part=="root":
		match size:
			"large":_root(img,16.0,23.0,7.5,7.5,27)
			"medium":_root(img,16.0,27.0,5.0,5.0,27)
	else:
		var tips:Array=[]
		var crown:=Vector2(16,19)
		var width:=3.0
		match size:
			"large":
				crown=Vector2(16,19)
				tips=[[3,12],[6,4],[11,1],[17,0],[22,2],[27,6],[29,13]]
			"medium":
				crown=Vector2(16,24)
				width=2.5
				tips=[[6,14],[9,8],[14,5],[19,5],[23,8],[26,14]]
			_:
				crown=Vector2(16,27)
				width=2.0
				tips=[[9,21],[13,16],[19,16],[23,21],[16,18]]
		var i:=0
		for tp:Array in tips:
			var tip:=Vector2(float(tp[0]),float(tp[1]))
			var ctrl:=crown.lerp(tip,0.5)+Vector2(0.0,-3.0)
			_leaf(img,crown,ctrl,tip,width,i)
			i+=1
	_built[key]=img
	return img

static func _radish(t:Object,size:String,feet:Vector2,sway:float)->void:
	var pos:=(feet+Vector2(-16,-28)).round()
	if size!="small":_blit(t,"radish_%s_root"%size,_radish_image(size,"root"),pos)
	_blit(t,"radish_%s_leaves"%size,_radish_image(size,"leaves"),pos+Vector2(sway,0))

# ---------------------------------------------------------------- icons

static func _icon_kind(id:String)->String:
	match id:
		"small","medium","large":return id
		"radish","basket","soup":return id
		"dry","meinong_dried_radish":return "dried"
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
		"small","medium","large":
			var width := {"small":18,"medium":24,"large":30}
			var size: int = width[kind]
			var root := _blank()
			_icon_radish(root)
			root.resize(size,size,Image.INTERPOLATE_NEAREST)
			img.blend_rect(root,Rect2i(0,0,size,size),Vector2i((32-size)/2,(31-size)/2))
		"radish":_icon_radish(img)
		"basket":_icon_basket(img)
		"soup":_icon_soup(img)
		_:_icon_dried(img)
	_built[key]=img
	return img

static func _icon_radish(img:Image)->void:
	for i in 3:
		var tips:=[Vector2(7,3),Vector2(16,1),Vector2(25,3)]
		var tip:Vector2=tips[i]
		_leaf(img,Vector2(16,12),Vector2(16,12).lerp(tip,0.5)+Vector2(0,-2),tip,3.0,i)
	for y in range(11,30):
		var u:=float(y-11)/18.0
		var hw:=7.0*pow(1.0-u,0.7)+0.8
		var x0:=roundi(16.0-hw)
		var x1:=roundi(16.0+hw)
		_ipx(img,x0-1,y,ROOT_OUTLINE)
		_ipx(img,x1+1,y,ROOT_OUTLINE)
		for x in range(x0,x1+1):
			var dx:=(float(x)-16.0)/maxf(hw,1.0)
			var col:=ROOT_WHITE
			if dx>0.65:col=ROOT_DEEP
			elif dx>0.25:col=ROOT_SHADE
			elif dx<-0.5:col=Color.WHITE
			if y<=14:col=col.lerp(GREEN_TINT,0.55)
			_ipx(img,x,y,col)
	for x in range(8,25):
		_ipx(img,x,11,ROOT_OUTLINE)
	_ipx(img,16,30,ROOT_OUTLINE)
	_ipx(img,16,31,ROOT_OUTLINE)
	_ipx(img,12,20,ROOT_DEEP)
	_ipx(img,19,24,ROOT_DEEP)
	_ipx(img,14,17,Color("e9d9b8"))

static func _icon_basket(img:Image)->void:
	var heads:=[Vector2(10,15),Vector2(16,13),Vector2(22,15)]
	var tips:=[Vector2(6,2),Vector2(16,1),Vector2(26,2)]
	for i in 3:
		var head:Vector2=heads[i]
		var tip:Vector2=tips[i]
		_leaf(img,head+Vector2(0,-3),head.lerp(tip,0.5),tip,2.5,i)
	for i in 3:
		var head:Vector2=heads[i]
		_root(img,head.x,head.y+2.0,4.0,5.5,29)
	_fill(img,Rect2(2,17,28,3),OUT)
	_fill(img,Rect2(3,17,26,2),Color("6b4a1e"))
	_fill(img,Rect2(3,17,26,1),Color("a07a3a"))
	for i in 10:
		var y:=20+i
		var inset:=i/4
		_fill(img,Rect2(3+inset-1,y,26-inset*2+2,1),OUT)
		for x in range(3+inset,29-inset):
			var light:=((x+(y/2))/2)%2==0
			_ipx(img,x,y,Color("dcc27a") if light else Color("a98a42"))
		_ipx(img,3+inset,y,Color("efdc9c"))
	_fill(img,Rect2(4,24,24,1),Color("6b4a1e"))
	_fill(img,Rect2(6,29,20,1),OUT)
	_fill(img,Rect2(1,18,2,5),OUT)
	_fill(img,Rect2(29,18,2,5),OUT)

static func _icon_soup(img:Image)->void:
	for k in 3:
		var sx:=11+k*5
		for y in 6:
			_ipx(img,sx+int(sin(float(y)*1.1+float(k))*1.5+1.0),2+y,Color(0.97,0.97,0.95,0.75))
	_ell(img,16.0,15.5,12.5,4.5,Color("e9e6dc"))
	_ell(img,16.0,15.5,11.0,3.5,Color("d9a24a"))
	_ell(img,16.0,15.0,9.0,2.5,Color("efc46a"))
	for x in [10,15,20]:
		_ell(img,float(x),15.0,2.6,1.7,Color("f4f0e0"))
	_fill(img,Rect2(18,14,5,2),Color("a55a35"))
	_ipx(img,23,14,Color("f2ead8"))
	for x in [12,17,22]:
		_ipx(img,x,16,Color("5c9a40"))
		_ipx(img,x+1,15,Color("86b84e"))
	for y in range(17,28):
		var u:=float(y-17)/10.0
		var hw:=12.5-u*u*5.0-u*3.0
		var x0:=roundi(16.0-hw)
		var x1:=roundi(16.0+hw)
		_ipx(img,x0-1,y,OUT)
		_ipx(img,x1+1,y,OUT)
		for x in range(x0,x1+1):
			var dx:=(float(x)-16.0)/hw
			_ipx(img,x,y,Color("c4cdd6") if dx>0.55 else (Color("f7f5ee") if dx<-0.4 else Color("e6e8e4")))
	_fill(img,Rect2(6,20,20,2),Color("3a6aa8"))
	for x in range(8,26,4):
		_ipx(img,x,24,Color("3a6aa8"))
		_ipx(img,x+1,23,Color("5d8ac4"))
	_fill(img,Rect2(11,28,10,2),OUT)
	_fill(img,Rect2(12,28,8,1),Color("8a5a3a"))

static func _icon_dried(img:Image)->void:
	for x in range(13,20):
		_ipx(img,x,1,Color("7a5a2a"))
	_ipx(img,13,2,Color("7a5a2a"))
	_ipx(img,19,2,Color("7a5a2a"))
	_ipx(img,16,3,Color("7a5a2a"))
	_ipx(img,15,4,Color("7a5a2a"))
	_ipx(img,17,4,Color("7a5a2a"))
	var cols:=[Color("c8934a"),Color("e3b970"),Color("b27c38")]
	for s in 5:
		var cx:=9.0+float(s)*3.5
		var length:=15+(s*7)%6
		for y in range(8,8+length):
			var wob:=int(round(sin(float(y)*0.9+float(s)*1.7)*1.2))
			var x:=int(cx)+wob
			_ipx(img,x-1,y,OUT)
			_ipx(img,x+2,y,OUT)
			_ipx(img,x,y,cols[(s+y/4)%3])
			_ipx(img,x+1,y,cols[(s+1+y/5)%3].darkened(0.08))
		_fill(img,Rect2(int(cx)-1,8+length,4,1),OUT)
	_fill(img,Rect2(6,7,20,3),CLOTH_RED)
	_fill(img,Rect2(6,7,20,1),Color("e0606c"))
	_fill(img,Rect2(15,10,2,4),CLOTH_RED)
	for p:Vector2i in [Vector2i(10,14),Vector2i(17,18),Vector2i(21,22),Vector2i(13,24)]:
		_ipx(img,p.x,p.y,Color("fff2cf"))

static func _steam(t:Object,top:Vector2,tm:float,still:bool,count:int,sc:float)->void:
	for i in count:
		var ph:=(float(i)+0.5)/float(count)*0.8
		var sway:=float((i%2)*2-1)*2.0*sc
		if not still:
			ph=fposmod(tm*0.3+float(i)/float(count),1.0)
			sway=roundf(sin(ph*6.0+float(i)*1.7)*3.0*sc)
		var s:=roundf((3.0+ph*5.0)*sc)
		var a:=(1.0-ph)*0.55
		var px:=roundf(top.x+float(i-count/2)*5.0*sc+sway)
		var py:=roundf(top.y-ph*38.0*sc)
		_fill(t,Rect2(px-s*0.5,py,s,maxf(1.0,roundf(s*0.7))),Color(0.97,0.97,0.95,a))
		_fill(t,Rect2(px-s*0.5+1.0,py-1.0,maxf(1.0,s-2.0),1),Color(0.97,0.97,0.95,a*0.7))

static func _crops(t:Object,base:Vector2,plots:Array,tm:float,still:bool)->void:
	for i in mini(plots.size(),CROPS.size()):
		var cell:Vector2i=CROPS[i]
		var feet:=base+Vector2(cell)*32.0+Vector2(16,28)
		var size:=String(plots[i])
		if size=="":
			_fill(t,Rect2(feet+Vector2(-6,-4),Vector2(12,4)),Color("2e1f14"))
			_fill(t,Rect2(feet+Vector2(-5,-5),Vector2(10,1)),Color("6b4a33"))
			_fill(t,Rect2(feet+Vector2(8,-3),Vector2(4,2)),Color("6b4a33"))
			continue
		if size!="small" and size!="medium" and size!="large":size="small"
		_radish(t,size,feet,0.0 if still else _wob(tm,1.8,float(i)*1.3,1.0))

static func draw_activity(canvas:CanvasItem,origin:Vector2,plots:Array,elapsed:float,still:bool,meal:bool,person:Callable)->void:
	var tm:=0.0 if still else elapsed
	_phase=tm
	var base:=origin.round()
	_crops(canvas,base,plots,tm,still)
	var stove_feet:=base+Vector2(STOVE)*32.0+Vector2(16,30)
	_steam(canvas,stove_feet+Vector2(0,-40),tm,still,5,1.0)
	person.call(stove_feet+Vector2(30,-1),0,"stir",tm,-1)
	_meal(canvas,base,tm,still,person,meal)
	if meal:return
	person.call(base+Vector2(43*32+16,27*32+31),1,"sort",tm,1)
	person.call(base+Vector2(55*32+16,27*32+31),3,"hang",tm,-1)
	person.call(base+Vector2(20*32+16,27*32+31),2,"wave",tm,1)

static func _meal(t:Object,base:Vector2,tm:float,still:bool,person:Callable,serving:bool)->void:
	var x0:=base.x+float(TABLE_CELLS.position.x)*32.0
	var y0:=base.y+float(TABLE_CELLS.position.y)*32.0
	var w:=float(TABLE_CELLS.size.x)*32.0
	var north:=[45,47,51] if serving else []
	var south:=[46,48,52]
	var n:=0
	for cx:int in north:
		var px:=base.x+float(cx)*32.0+16.0
		person.call(Vector2(px,y0+6.0),n+1,"eat",0.0 if still else tm+float(n),1 if n%2==0 else -1)
		n+=1
	# table: indigo-edge wood, red floral runner, legs
	_fill(t,Rect2(x0-2,y0+30,w+4,4),SHADOW)
	for lx in [6.0,w*0.5-2.0,w-10.0]:
		_fill(t,Rect2(x0+lx,y0+22,4,10),WOOD_DARK)
	_fill(t,Rect2(x0,y0+8,w,12),WOOD_LIGHT)
	_fill(t,Rect2(x0,y0+20,w,4),WOOD)
	_fill(t,Rect2(x0,y0+8,w,1),Color("e3c88f"))
	_fill(t,Rect2(x0+10,y0+10,w-20,8),CLOTH_RED)
	var k:=0
	for dx in range(14,int(w)-14,10):
		_fill(t,Rect2(x0+float(dx),y0+12.0+float(k%2)*3.0,2,2),CLOTH_CREAM)
		k+=1
	if not serving:return
	# tureens in the middle, bowls in front of every diner, plates of dried radish
	for tx:float in [w*0.25,w*0.5,w*0.75]:
		var cx:=x0+tx
		_fill(t,Rect2(cx-8,y0+3,16,8),POT_DARK)
		_fill(t,Rect2(cx-9,y0+2,18,2),POT_LIGHT)
		_fill(t,Rect2(cx-4,y0,8,3),WOOD_LIGHT)
		_steam(t,Vector2(cx,y0-2),tm+tx*0.01,still,2,0.55)
	for cx:int in north:
		var px:=base.x+float(cx)*32.0+16.0
		_fill(t,Rect2(px-3,y0+9,7,3),Color("f7f5ee"))
		_fill(t,Rect2(px-3,y0+10,7,1),Color("3a6aa8"))
	for dx in [40.0,w-48.0,w*0.62]:
		_fill(t,Rect2(x0+dx,y0+10,12,4),Color("f7f5ee"))
		_fill(t,Rect2(x0+dx+2.0,y0+10,8,2),Color("d3a65a"))
	# benches (a gap at the soup site so the player can join) and the south diners
	for seg:Array in [[45,49],[50,53]]:
		var bxs:=base.x+float(seg[0])*32.0
		var bw:=float(int(seg[1])-int(seg[0]))*32.0
		_fill(t,Rect2(bxs,y0+42,bw,5),WOOD)
		_fill(t,Rect2(bxs,y0+42,bw,1),WOOD_LIGHT)
		_fill(t,Rect2(bxs+4.0,y0+47,3,6),WOOD_DARK)
		_fill(t,Rect2(bxs+bw-7.0,y0+47,3,6),WOOD_DARK)
	n=0
	for cx:int in south:
		var px:=base.x+float(cx)*32.0+16.0
		person.call(Vector2(px,y0+46.0),n+4,"eat",0.0 if still else tm+float(n)*0.7,1 if n%2==0 else -1)
		_fill(t,Rect2(px-3,y0+22.0,7,3),Color("f7f5ee"))
		_fill(t,Rect2(px-3,y0+23.0,7,1),Color("3a6aa8"))
		n+=1
	# string of paper lanterns between two posts
	var left:=Vector2(x0-12.0,y0-62.0)
	var right:=Vector2(x0+w+12.0,y0-62.0)
	for pole:Vector2 in [left,right]:
		_fill(t,Rect2(pole.x-1,pole.y,3,66),WOOD_DARK)
		_fill(t,Rect2(pole.x-4,pole.y+62,9,4),STONE)
	for step in range(0,int(right.x-left.x),4):
		var u:=float(step)/(right.x-left.x)
		_fill(t,Rect2(left.x+float(step),left.y+roundf(8.0*sin(u*PI)),4,1),WOOD_DARK)
	var count:=10
	for i in count:
		var u:=(float(i)+0.5)/float(count)
		_lantern(t,Vector2(roundf(left.x+(right.x-left.x)*u),left.y+roundf(8.0*sin(u*PI))+1.0),tm,true)

# ---------------------------------------------------------------- UI pictures (112x96)

static func picture(site:String)->Texture2D:
	if site not in SITE_IDS:return null
	if _pictures.has(site):return _pictures[site]
	var img:=Image.create(PICTURE_SIZE.x,PICTURE_SIZE.y,false,Image.FORMAT_RGBA8)
	img.fill(Color("bcd9e4"))
	match site:
		"guide":_pic_guide(img)
		"patch_a":_pic_patch(img,"medium")
		"patch_b":_pic_patch(img,"large")
		"sort":_pic_sort(img)
		"soup":_pic_soup(img)
		"dry":_pic_dry(img)
	var texture:=ImageTexture.create_from_image(img)
	_pictures[site]=texture
	return texture

static func _pic_backdrop(img:Image,top:int,index:int,tint:Color)->void:
	for x in range(0,PICTURE_SIZE.x,2):
		var far:=int(14.0+8.0*sin(float(x)*0.07+0.5)+4.0*sin(float(x)*0.19))
		_fill(img,Rect2(x,top-far,2,far),FAR_RIDGE)
		_fill(img,Rect2(x,top-far,2,2),FAR_RIDGE_LIGHT)
		var near:=int(7.0+4.0*sin(float(x)*0.11+2.0))
		_fill(img,Rect2(x,top-near,2,near),NEAR_RIDGE)
	for ty in 3:
		for tx in range(-1,4):
			var h:=_hash(Vector2i(tx,ty),7)
			_tile(img,Vector2(tx*32-6,top+ty*32),(T_GRASS_LIGHT if h%3==0 else index),tint)

static func _pic_guide(img:Image)->void:
	_pic_backdrop(img,30,T_GRASS,GRASS_TINT)
	for tx in range(-1,4):
		_tile(img,Vector2(tx*32-6,66),T_CLAY if tx%2==0 else T_DRY_CLAY,Color(0.98,0.90,0.76))
	_prop(img,Vector2(100,40),P_OAK,40.0,Color(0.96,0.98,0.86))
	_building(img,0,Vector2(46,72),96.0)
	_prop(img,Vector2(90,84),P_BOARD,40.0)
	_umbrella(img,Vector2(14,86),CLOTH_RED)
	_banner(img,Vector2(76,6))
	_fill(img,Rect2(0,92,PICTURE_SIZE.x,4),Color(0.10,0.07,0.05,0.18))

static func _pic_patch(img:Image,size:String)->void:
	_pic_backdrop(img,28,T_GRASS,GRASS_TINT)
	for ty in 2:
		for tx in range(-1,4):
			_tile(img,Vector2(tx*32-6,44+ty*32),T_SOIL_ROWS if ty==0 else T_SOIL,Color(0.96,0.88,0.80))
	for i in 6:
		_fill(img,Rect2(6+i*18,36,3,10),BAMBOO_DARK)
	_fill(img,Rect2(4,39,104,2),BAMBOO_COL)
	_fill(img,Rect2(4,43,104,2),BAMBOO_COL)
	for i in 3:
		var fx:=float(24+i*32)
		_fill(img,Rect2(fx-9.0,74,18,6),Color("4d3524"))
		_fill(img,Rect2(fx-7.0,73,14,3),Color("6b4a33"))
		_radish(img,size,Vector2(fx,78),0.0)
	if size=="large":
		_blit(img,"icon_basket",_icon_image("basket"),Vector2(76,58))
	else:
		_signpost(img,Vector2(92,70))

static func _pic_sort(img:Image)->void:
	_pic_backdrop(img,28,T_GRASS,GRASS_TINT)
	for tx in range(-1,4):
		_tile(img,Vector2(tx*32-6,58),T_CLAY if tx%2==0 else T_DRY_CLAY,Color(0.98,0.90,0.76))
		_tile(img,Vector2(tx*32-6,90),T_CLAY,Color(0.98,0.90,0.76))
	_building(img,1,Vector2(56,66),104.0)
	_prop(img,Vector2(100,76),P_CRATES,34.0)
	_tub(img,Vector2(24,86))
	_blit(img,"icon_basket",_icon_image("basket"),Vector2(40,60))
	_blit(img,"icon_basket",_icon_image("basket"),Vector2(66,62))
	_fill(img,Rect2(0,92,PICTURE_SIZE.x,4),Color(0.10,0.07,0.05,0.18))

static func _pic_soup(img:Image)->void:
	_pic_backdrop(img,28,T_GRASS,GRASS_TINT)
	for tx in range(-1,4):
		_tile(img,Vector2(tx*32-6,56),T_CLAY,Color(0.98,0.92,0.78))
		_tile(img,Vector2(tx*32-6,88),T_COBBLE,Color(0.96,0.95,0.92))
	_building(img,2,Vector2(56,64),104.0)
	_stove(img,Vector2(56,84),0.0)
	_steam(img,Vector2(56,44),0.0,true,5,1.0)
	_lantern(img,Vector2(18,40),0.0,false)
	_lantern(img,Vector2(94,40),0.0,false)
	_fill(img,Rect2(8,86,28,4),WOOD_LIGHT)
	_fill(img,Rect2(78,86,28,4),WOOD_LIGHT)
	_fill(img,Rect2(14,83,7,3),Color("f7f5ee"))
	_fill(img,Rect2(90,83,7,3),Color("f7f5ee"))
	_fill(img,Rect2(0,92,PICTURE_SIZE.x,4),Color(0.10,0.07,0.05,0.18))

static func _pic_dry(img:Image)->void:
	_pic_backdrop(img,30,T_GRASS,GRASS_TINT)
	for tx in range(-1,4):
		_tile(img,Vector2(tx*32-6,52),T_DRY_CLAY,Color(1.0,0.95,0.82))
		_tile(img,Vector2(tx*32-6,84),T_CLAY,Color(1.0,0.95,0.82))
	_rack(img,Vector2(8,62),96,0.0)
	_rack(img,Vector2(8,86),96,0.0)
	_tray(img,Vector2(30,94),53)
	_tray(img,Vector2(82,94),57)
