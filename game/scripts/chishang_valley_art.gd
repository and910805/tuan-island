extends RefCounted
## Painter for 臺東・池上 (Chishang) rice valley: display only, no collision, no World dependency.
##
## Every pixel comes from existing rasters (village-preview terrain/props, tea-ceramics buildings)
## plus small original pixel shapes drawn in code (rice tufts, concrete irrigation lips, sluice,
## scarecrow, egret, hay dome, threshing machine, rice sacks, bento table). A missing raster
## degrades to flat colour; nothing here throws.
##
## Contract (mirrors meinong_farm_art.gd):
##   ground(canvas,at,cell,elapsed)                one ground cell (elapsed 0.0 = reduced motion)
##   draw_row(canvas,origin,y,from_x,to_x,feast)   everything standing on row y (breeze = last ground() elapsed)
##   draw_map_ground(canvas,target)                static colour picture of BOUNDS for the island map
##   tile_color(kind,cell)->Color                  colour used by draw_map_ground
##   draw_feast_row(canvas,origin,y,from_x,to_x,year,serving,elapsed)
##                                                 festival-only overlay for row y, call right after draw_row
## Layout comes from res://scripts/chishang_valley.gd (tile(), PADDIES, IRRIGATION, WAREHOUSE, BRIDGES, SITES, STATION).

const VALLEY=preload("res://scripts/chishang_valley.gd")

const TERRAIN_PATH:="res://assets/village-preview/terrain.png"
const PROPS_PATH:="res://assets/village-preview/props.png"
const BUILDINGS_PATH:="res://assets/tea-ceramics/buildings.png"
const FEAST_TABLE:=preload("res://assets/ui-life/rounded-wood-table-wide.png")
const FEAST_BOWL:=preload("res://assets/ui-inventory/seafood-rice.png")
const FEAST_RICE:=preload("res://assets/ui-inventory/star-rice-ball.png")

const BOUNDS:Rect2i=VALLEY.BOUNDS
const STATION:Vector2i=VALLEY.STATION

# village-preview/terrain.png, 4x4 cells of 32px.
const T_GRASS:=0
const T_GRASS_LIGHT:=1
const T_CLAY:=4
const T_SAND:=5
const T_WATER:=8
const T_SHALLOW:=9
const T_PLANK:=10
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
const P_STALL:=8
const P_BOARD:=9
const P_CRATES:=10
const P_BENCH:=11
const P_SIGN:=15

const OUT:=Color("3b2c14")
const SHADOW:=Color(0.10,0.07,0.05,0.22)
const WOOD:=Color("8a5a3a")
const WOOD_LIGHT:=Color("c39a63")
const WOOD_DARK:=Color("5a3d28")
const CONCRETE:=Color("bdb8a8")
const CONCRETE_DARK:=Color("726d62")
const CANAL_SHADE:=Color("3f7f86")
const BANK:=Color("b79a68")
const BANK_LIGHT:=Color("d1b983")
const BANK_DARK:=Color("7c6440")
const STRAW:=Color("dcc27a")
const STRAW_LIGHT:=Color("f0dc96")
const STRAW_DARK:=Color("a98a42")
const SACK:=Color("e9dcb8")
const SACK_DARK:=Color("a99968")
const FAR_RIDGE:=Color("8fa9b8")
const FAR_RIDGE_LIGHT:=Color("a9c0cb")
const NEAR_RIDGE:=Color("6f8f77")
const OUT_TINT:=Color(0.74,0.88,0.68)
const GRASS_TINT:=Color(0.95,0.98,0.72)
## Four rice growth looks, cycled over PADDIES so neighbouring fields differ (patchwork).
## Each: [tint of the wet base, leaf dark, leaf mid, leaf light, head colour or transparent]
const STAGES:=[
	[Color("b9dcc0"),Color("3f8a3a"),Color("6bb04a"),Color("a9d66a"),Color(0,0,0,0)],
	[Color("a9d0a8"),Color("2f7a35"),Color("55a047"),Color("8cc860"),Color(0,0,0,0)],
	[Color("d4d98f"),Color("6f8f2e"),Color("a3b845"),Color("cfd36a"),Color("e6d27a")],
	[Color("e6d8a0"),Color("a8872e"),Color("d6b240"),Color("f0d36a"),Color("f6e08c")],
]
## Two restrained annual festival palettes (year parity): vermilion + gold, and teal + persimmon.
const FEAST_PALETTES:=[
	{"cloth":Color("b4553a"),"trim":Color("e8b040"),"light":Color("f4ecd4"),"deep":Color("8a3f2c")},
	{"cloth":Color("3f8f86"),"trim":Color("e8943a"),"light":Color("f4ecd4"),"deep":Color("2f6f68")},
]
const FEAST_BOWL_X:=[-60.0,-42.0,-24.0,24.0,42.0,60.0]
const MAP_COLORS:={
	"out":Color("4a6b44"),"water":Color("5fa8b2"),"bridge":Color("a3763f"),
	"warehouse":Color("b8553d"),"path":Color("d2b27a"),"grass":Color("9fb864"),
}

static var _cache:Dictionary={}
static var _images:Dictionary={}
static var _kinds:Dictionary={}
static var _paddy_index:Dictionary={}
static var _bridge_index:Dictionary={}
static var _textures:Dictionary={}
static var _phase:=0.0

# ---------------------------------------------------------------- assets

static func _tex(path:String)->Texture2D:
	if _cache.has(path):return _cache[path]
	var texture:Texture2D=null
	if ResourceLoader.exists(path):texture=load(path) as Texture2D
	_cache[path]=texture
	return texture

static func _sheet()->Image:
	if _images.has("sheet"):return _images["sheet"]
	var image:Image=null
	var texture:=_tex(TERRAIN_PATH)
	if texture!=null:
		image=texture.get_image()
		if image!=null and not image.is_empty():
			if image.is_compressed():image.decompress()
			if image.get_format()!=Image.FORMAT_RGBA8:image.convert(Image.FORMAT_RGBA8)
		else:
			image=null
	_images["sheet"]=image
	return image

static func _hash(p:Vector2i,salt:int=0)->int:
	return int(((p.x*73856093) ^ (p.y*19349663) ^ (salt*83492791)) & 0x7fffffff)

static func _fallback(index:int)->Color:
	match index:
		T_CLAY,T_SAND,T_DRY_CLAY:return Color("d8c08f")
		T_WATER,T_SHALLOW:return Color("6fb0b6")
		T_COBBLE:return Color("a89f90")
		T_PLANK:return Color("a3763f")
	return Color("a9b97c")

## Terrain tile (32px) or a sub-rectangle, `local` in tile pixels.
static func _tile(canvas:CanvasItem,at:Vector2,index:int,tint:=Color.WHITE,local:=Rect2(0,0,32,32))->void:
	var rect:=Rect2((at+local.position).round(),local.size)
	var texture:=_tex(TERRAIN_PATH)
	if texture==null:
		canvas.draw_rect(rect,_fallback(index)*tint)
		return
	canvas.draw_texture_rect_region(texture,rect,Rect2(Vector2((index%4)*32,(index>>2)*32)+local.position,local.size),tint)

static func _prop(canvas:CanvasItem,feet:Vector2,index:int,size:float=64.0,tint:=Color.WHITE)->void:
	var texture:=_tex(PROPS_PATH)
	if texture==null:return
	var dst:=Rect2((feet+Vector2(-size*0.5,-size)).round(),Vector2(size,size))
	canvas.draw_texture_rect_region(texture,dst,Rect2((index%4)*64,(index>>2)*64,64,64),tint)

## Cottage sheet (128px cells: 0 green-roof shop, 1 brick workshop, 2 kiln shed) at span px, bottom on `feet`.
static func _building(canvas:CanvasItem,kind:int,feet:Vector2,span:float)->void:
	canvas.draw_rect(Rect2(feet+Vector2(-span*0.5+10.0,-10),Vector2(span-20.0,11)),SHADOW)
	var texture:=_tex(BUILDINGS_PATH)
	if texture==null:return
	canvas.draw_texture_rect_region(texture,Rect2((feet+Vector2(-span*0.5,-span+6.0)).round(),Vector2(span,span)),Rect2(128*kind,0,128,128))

static func _rect(canvas:CanvasItem,feet:Vector2,dx:float,dy:float,w:float,h:float,c:Color)->void:
	canvas.draw_rect(Rect2((feet+Vector2(dx,dy)).round(),Vector2(w,h)),c)

# ---------------------------------------------------------------- layout queries

static func _kind(p:Vector2i)->String:
	if _kinds.has(p):return _kinds[p]
	var kind:String=VALLEY.tile(p)
	_kinds[p]=kind
	return kind

static func _paddy_of(p:Vector2i)->int:
	if _paddy_index.has(p):return _paddy_index[p]
	var found:=-1
	var fields:Array=VALLEY.PADDIES
	for i in fields.size():
		if (fields[i] as Rect2i).has_point(p):
			found=i
			break
	_paddy_index[p]=found
	return found

static func _bridge_of(p:Vector2i)->int:
	if _bridge_index.has(p):return _bridge_index[p]
	var found:=-1
	var spans:Array=VALLEY.BRIDGES
	for i in spans.size():
		if (spans[i] as Rect2i).has_point(p):
			found=i
			break
	_bridge_index[p]=found
	return found

static func _stage(index:int)->int:
	return posmod(index*3+1,STAGES.size())

static func _site(id:String)->Vector2i:
	return VALLEY.SITES.get(id,Vector2i(-100,-100))

static func _yard()->Rect2i:
	var c:=_site("thresh")
	return Rect2i(c.x-2,c.y-1,5,3)

static func _all(rect:Rect2i,kind:String)->bool:
	for y in range(rect.position.y,rect.end.y):
		for x in range(rect.position.x,rect.end.x):
			if _kind(Vector2i(x,y))!=kind:return false
	return true

## Cells where tall scenery must not be dropped (sites, station, yard, road margin).
static func _reserved(p:Vector2i)->bool:
	if absi(p.x-STATION.x)<=3 and absi(p.y-STATION.y)<=5:return true
	for id:String in VALLEY.SITES:
		var c:Vector2i=VALLEY.SITES[id]
		if absi(p.x-c.x)<=3 and absi(p.y-c.y)<=2:return true
	if _yard().grow(2).has_point(p):return true
	return false

static func _horizontal_flow()->bool:
	var r:Rect2i=VALLEY.IRRIGATION
	return r.size.x>=r.size.y

## Sluice rows (or columns) along the canal; bridges keep their own planks.
static func _gate_lines()->Array:
	var r:Rect2i=VALLEY.IRRIGATION
	if _horizontal_flow():return [r.position.x+int(float(r.size.x)*0.15),r.position.x+int(float(r.size.x)*0.75)]
	return [r.position.y+int(float(r.size.y)*0.15),r.position.y+int(float(r.size.y)*0.75)]

static func _gate_cell(p:Vector2i)->bool:
	var r:Rect2i=VALLEY.IRRIGATION
	if not r.has_point(p):return false
	return (p.x if _horizontal_flow() else p.y) in _gate_lines()

# ---------------------------------------------------------------- ground

static func ground(canvas:CanvasItem,at:Vector2,cell:Vector2i,elapsed:float)->void:
	_phase=elapsed
	var kind:=_kind(cell)
	var pos:=at.round()
	match kind:
		"water":_water(canvas,pos,cell,elapsed)
		"bridge":_bridge(canvas,pos,cell,elapsed)
		"paddy":_paddy(canvas,pos,cell,elapsed)
		"warehouse":_warehouse_floor(canvas,pos,cell)
		"path":_path(canvas,pos,cell)
		_:
			_grass(canvas,pos,cell,kind=="out")
	if kind=="grass" or kind=="path":
		if _yard().has_point(cell):_mat(canvas,pos,cell)

static func _grass(canvas:CanvasItem,at:Vector2,p:Vector2i,outside:bool)->void:
	var h:=_hash(p,3)
	var index:=T_GRASS
	match h%8:
		0,1:index=T_GRASS_LIGHT
		2:index=T_GRASS_FLECK
		3:index=T_GRASS_DARK if outside else T_GRASS
	var tint:=OUT_TINT if outside else GRASS_TINT
	var shade:=1.0-float((h>>4)%5)*0.018
	_tile(canvas,at,index,Color(tint.r*shade,tint.g*shade,tint.b*shade))

static func _path(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	var h:=_hash(p,5)
	_tile(canvas,at,T_CLAY if h%5!=0 else T_DRY_CLAY,Color(1.0,0.96,0.88))
	# Wheel ruts of tractors and carts run along the road.
	var rut:=Color(0.35,0.24,0.12,0.30)
	var run:=18+(h>>3)%12
	canvas.draw_rect(Rect2(at+Vector2(float((h>>7)%6),10),Vector2(run,2)),rut)
	canvas.draw_rect(Rect2(at+Vector2(float((h>>9)%6),22),Vector2(run,2)),rut)
	canvas.draw_rect(Rect2(at+Vector2(float(h%24)+3,float((h>>5)%20)+6),Vector2(2,2)),Color(0.45,0.36,0.24,0.55))
	# Grass fringe where the road meets verge or field.
	for side in 2:
		var other:=_kind(p+(Vector2i.UP if side==0 else Vector2i.DOWN))
		if other=="path" or other=="bridge" or other=="warehouse":continue
		var y0:=0.0 if side==0 else 28.0
		for i in 6:
			var w:=3+((h>>i)&3)
			var th:=2+((h>>(i+2))&1)*2
			var x:=float(i*6+((h>>(i+4))&3))
			var gy:=y0 if side==0 else 32.0-float(th)
			canvas.draw_rect(Rect2(at+Vector2(x,gy),Vector2(w,th)),Color("7f9a45") if (i+side)%2==0 else Color("9db858"))

static func _warehouse_floor(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	_tile(canvas,at,T_COBBLE,Color(1.0,0.94,0.84))
	if (_hash(p,9)%4)==0:canvas.draw_rect(Rect2(at+Vector2(6,8),Vector2(10,2)),Color(0.3,0.2,0.1,0.25))

## Straw drying mat spread in the threshing yard.
static func _mat(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	_tile(canvas,at,T_DRY_CLAY,Color(1.0,0.95,0.84))
	var h:=_hash(p,11)
	canvas.draw_rect(Rect2(at+Vector2(2,2),Vector2(28,28)),Color(STRAW_DARK.r,STRAW_DARK.g,STRAW_DARK.b,0.95))
	canvas.draw_rect(Rect2(at+Vector2(3,3),Vector2(26,26)),STRAW)
	for i in 6:
		canvas.draw_rect(Rect2(at+Vector2(3,float(5+i*4)),Vector2(26,1)),STRAW_LIGHT if (i+h)%3!=0 else STRAW_DARK)
	for i in 7:
		var s:=_hash(p,20+i)
		canvas.draw_rect(Rect2(at+Vector2(float(4+s%22),float(4+(s>>6)%22)),Vector2(2,1)),Color("f6e9a8"))

static func _water(canvas:CanvasItem,at:Vector2,p:Vector2i,elapsed:float)->void:
	var h:=_hash(p,13)
	_tile(canvas,at,T_SHALLOW if h%3!=0 else T_WATER,Color(0.82,0.98,1.0))
	var flow:=_horizontal_flow()
	for i in 2:
		var s:=_hash(p,30+i)
		var t:=fposmod(float(s%32)+elapsed*14.0,36.0)-4.0
		var cross:=float(5+(s>>5)%20)
		var rect:=Rect2(at+Vector2(t,cross),Vector2(9,1)) if flow else Rect2(at+Vector2(cross,t),Vector2(1,9))
		canvas.draw_rect(rect,Color(1,1,1,0.34))
	# Concrete irrigation lining on every side that is not water or a bridge.
	for side in 4:
		var dir:Vector2i=[Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT][side]
		var other:=_kind(p+dir)
		if other=="water" or other=="bridge":continue
		_lip(canvas,at,side,p)
	if _gate_cell(p):_gate(canvas,at,flow)

static func _lip(canvas:CanvasItem,at:Vector2,side:int,p:Vector2i)->void:
	var strip:Rect2
	var shade:Rect2
	var joint:Rect2
	match side:
		0:
			strip=Rect2(at,Vector2(32,5))
			shade=Rect2(at+Vector2(0,5),Vector2(32,2))
		1:
			strip=Rect2(at+Vector2(27,0),Vector2(5,32))
			shade=Rect2(at+Vector2(25,0),Vector2(2,32))
		2:
			strip=Rect2(at+Vector2(0,27),Vector2(32,5))
			shade=Rect2(at+Vector2(0,25),Vector2(32,2))
		_:
			strip=Rect2(at,Vector2(5,32))
			shade=Rect2(at+Vector2(5,0),Vector2(2,32))
	canvas.draw_rect(shade,CANAL_SHADE)
	canvas.draw_rect(strip,CONCRETE)
	if side%2==0:
		canvas.draw_rect(Rect2(strip.position+Vector2(0,4 if side==0 else 0),Vector2(32,1)),CONCRETE_DARK)
		joint=Rect2(strip.position+Vector2(float(8+(_hash(p,1)%3)*8),0),Vector2(1,5))
	else:
		canvas.draw_rect(Rect2(strip.position+Vector2(4 if side==3 else 0,0),Vector2(1,32)),CONCRETE_DARK)
		joint=Rect2(strip.position+Vector2(0,float(8+(_hash(p,1)%3)*8)),Vector2(5,1))
	canvas.draw_rect(joint,CONCRETE_DARK)

## Wooden sluice board across the canal (wheel is drawn by draw_row).
static func _gate(canvas:CanvasItem,at:Vector2,flow_east:bool)->void:
	if flow_east:
		canvas.draw_rect(Rect2(at+Vector2(11,0),Vector2(9,32)),WOOD_DARK)
		canvas.draw_rect(Rect2(at+Vector2(12,0),Vector2(7,32)),WOOD)
		for i in 4:canvas.draw_rect(Rect2(at+Vector2(12,float(i*8+7)),Vector2(7,1)),WOOD_DARK)
		canvas.draw_rect(Rect2(at+Vector2(13,0),Vector2(2,32)),WOOD_LIGHT)
		canvas.draw_rect(Rect2(at+Vector2(20,0),Vector2(3,32)),Color(0.1,0.25,0.3,0.25))
	else:
		canvas.draw_rect(Rect2(at+Vector2(0,11),Vector2(32,9)),WOOD_DARK)
		canvas.draw_rect(Rect2(at+Vector2(0,12),Vector2(32,7)),WOOD)
		for i in 4:canvas.draw_rect(Rect2(at+Vector2(float(i*8+7),12),Vector2(1,7)),WOOD_DARK)
		canvas.draw_rect(Rect2(at+Vector2(0,13),Vector2(32,2)),WOOD_LIGHT)
		canvas.draw_rect(Rect2(at+Vector2(0,20),Vector2(32,3)),Color(0.1,0.25,0.3,0.25))

static func _bridge(canvas:CanvasItem,at:Vector2,p:Vector2i,elapsed:float)->void:
	_water(canvas,at,p,elapsed)
	_tile(canvas,at,T_PLANK,Color(1.0,0.94,0.84))
	var index:=_bridge_of(p)
	if index<0:return
	var r:Rect2i=VALLEY.BRIDGES[index]
	# A bridge crosses the canal, so it walks perpendicular to the flow; rails run on its two sides.
	var ew:=not _horizontal_flow()
	if ew:
		if p.y==r.position.y:_rail(canvas,at,Rect2(0,0,32,5),true)
		if p.y==r.end.y-1:_rail(canvas,at,Rect2(0,27,32,5),true)
	else:
		if p.x==r.position.x:_rail(canvas,at,Rect2(0,0,5,32),false)
		if p.x==r.end.x-1:_rail(canvas,at,Rect2(27,0,5,32),false)

static func _rail(canvas:CanvasItem,at:Vector2,local:Rect2,horizontal:bool)->void:
	var r:=Rect2(at+local.position,local.size)
	canvas.draw_rect(r,WOOD_DARK)
	canvas.draw_rect(Rect2(r.position+(Vector2(0,1) if horizontal else Vector2(1,0)),r.size-(Vector2(0,2) if horizontal else Vector2(2,0))),WOOD_LIGHT)
	for i in 2:
		var post:=Rect2(r.position+(Vector2(float(i*26),-1) if horizontal else Vector2(-1,float(i*26))),Vector2(6,6))
		canvas.draw_rect(post,WOOD_DARK)
		canvas.draw_rect(Rect2(post.position+Vector2(1,1),Vector2(4,4)),WOOD)

# ---- rice paddy (baked cell textures: stage x variant x sway frame x embankment mask)

static func _paddy(canvas:CanvasItem,at:Vector2,p:Vector2i,elapsed:float)->void:
	var index:=_paddy_of(p)
	var stage:=_stage(maxi(index,0))
	var h:=_hash(p,17)
	var frame:=0 if elapsed<=0.0 else int(floorf(elapsed*1.3+float(h%7)*0.4))%2
	var mask:=0
	if _paddy_of(p+Vector2i.UP)!=index:mask|=1
	if _paddy_of(p+Vector2i.RIGHT)!=index:mask|=2
	if _paddy_of(p+Vector2i.DOWN)!=index:mask|=4
	if _paddy_of(p+Vector2i.LEFT)!=index:mask|=8
	canvas.draw_texture(_paddy_texture(stage,h%4,frame,mask),at)

static func _paddy_texture(stage:int,variant:int,frame:int,mask:int)->Texture2D:
	var key:="paddy_%d_%d_%d_%d"%[stage,variant,frame,mask]
	if _textures.has(key):return _textures[key]
	var palette:Array=STAGES[stage]
	var tint:Color=palette[0]
	var img:=Image.create_empty(32,32,false,Image.FORMAT_RGBA8)
	var sheet:=_sheet()
	if sheet!=null:
		var part:=sheet.get_region(Rect2i(Vector2i(1*32,2*32),Vector2i(32,32)))
		for y in 32:
			for x in 32:
				var c:=part.get_pixel(x,y)
				part.set_pixel(x,y,Color(c.r*tint.r,c.g*tint.g,c.b*tint.b,1.0))
		img.blit_rect(part,Rect2i(0,0,32,32),Vector2i.ZERO)
	else:
		img.fill(Color(0.45,0.62,0.55)*tint)
	for row in 3:
		var y:=7+row*10
		for col in 4:
			var x:=3+col*8+(row%2)*3+((variant+row+col)%3)-1
			_tuft(img,x,y,palette,frame,variant+row*2+col)
	if mask!=0:_banks(img,mask,variant)
	_textures[key]=ImageTexture.create_from_image(img)
	return _textures[key]

static func _put(img:Image,x:int,y:int,c:Color)->void:
	if x>=0 and y>=0 and x<img.get_width() and y<img.get_height():img.set_pixel(x,y,c)

static func _px(img:Image,x:int,y:int,w:int,h:int,c:Color)->void:
	for yy in h:
		for xx in w:_put(img,x+xx,y+yy,c)

static func _tuft(img:Image,x:int,y:int,palette:Array,frame:int,salt:int)->void:
	_px(img,x-1,y+1,7,1,Color(0.10,0.28,0.30,0.35))
	var dark:Color=palette[1]
	var mid:Color=palette[2]
	var light:Color=palette[3]
	var head:Color=palette[4]
	for s in 3:
		var height:=6+((salt+s*2)%3)+(1 if s==1 else 0)
		var dx:=s*2-1
		for i in height:
			var lean:=0
			if i>=height-3:lean=frame+(1 if s==2 else 0)-(1 if s==0 else 0)
			var px:=x+dx+lean+(s)
			_put(img,px,y-i,dark)
			_put(img,px+1,y-i,light if i%3==0 else mid)
		if head.a>0.0:
			var tip_x:=x+dx+s+frame+(2 if s!=0 else -1)
			_px(img,tip_x,y-height,2,2,head)
			_put(img,tip_x+(1 if s!=0 else -1),y-height+2,head)

## Raised earth embankment (田埂) on every side of the field that borders something else.
static func _banks(img:Image,mask:int,variant:int)->void:
	var soil:=BANK
	var light:=BANK_LIGHT
	var dark:=BANK_DARK
	if mask&1:
		_px(img,0,0,32,5,soil)
		_px(img,0,0,32,2,light)
		_px(img,0,5,32,1,dark)
		_px(img,0,6,32,1,Color(0.1,0.25,0.3,0.25))
	if mask&4:
		_px(img,0,27,32,5,soil)
		_px(img,0,30,32,2,dark)
		_px(img,0,27,32,2,light)
		_px(img,0,26,32,1,Color(0.1,0.25,0.3,0.25))
	if mask&8:
		_px(img,0,0,5,32,soil)
		_px(img,0,0,2,32,light)
		_px(img,5,0,1,32,dark)
	if mask&2:
		_px(img,27,0,5,32,soil)
		_px(img,30,0,2,32,dark)
		_px(img,27,0,2,32,light)
		_px(img,26,0,1,32,dark)
	# Short grass blades growing on the bank.
	var grass:=Color("7f9a45")
	for i in 5:
		var gx:=(variant*5+i*7)%28+2
		if mask&1:_px(img,gx,0,1,3,grass)
		if mask&4:_px(img,gx,29,1,3,grass)
		if mask&8:_px(img,0,gx,3,1,grass)
		if mask&2:_px(img,29,gx,3,1,grass)

# ---------------------------------------------------------------- standing scenery

static func draw_row(canvas:CanvasItem,origin:Vector2,y:int,from_x:int,to_x:int,feast:=false)->void:
	var base:=origin.round()
	if y==BOUNDS.position.y-1:_ridge(canvas,base,y,from_x,to_x)
	for x in range(from_x-2,to_x+2):
		_decor(canvas,base+Vector2(x,y)*32.0,Vector2i(x,y))
	_landmarks(canvas,base,y,from_x,to_x,feast)
	_field_actors(canvas,base,y,from_x,to_x)
	_sluice_wheels(canvas,base,y,from_x,to_x)

## Coastal Range and Central Range silhouettes behind the north edge (hazy, whole 8px columns).
static func _ridge(canvas:CanvasItem,base:Vector2,row:int,from_x:int,to_x:int)->void:
	var bottom:=base.y+float(row+1)*32.0
	for px in range(from_x*32,to_x*32,8):
		var wx:=float(px)
		var far:=floorf((110.0+36.0*sin(wx*0.0027+0.9)+22.0*sin(wx*0.0091+2.4)+9.0*sin(wx*0.023))/4.0)*4.0
		var near:=floorf((54.0+20.0*sin(wx*0.0047+3.4)+11.0*sin(wx*0.0139+0.7))/4.0)*4.0
		canvas.draw_rect(Rect2(base.x+wx,bottom-far,8,far),FAR_RIDGE)
		canvas.draw_rect(Rect2(base.x+wx,bottom-far,8,6),FAR_RIDGE_LIGHT)
		canvas.draw_rect(Rect2(base.x+wx,bottom-near,8,near),NEAR_RIDGE)
		canvas.draw_rect(Rect2(base.x+wx,bottom-near,8,4),NEAR_RIDGE.lightened(0.14))

static func _decor(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	var kind:=_kind(p)
	if kind!="grass" and kind!="out":return
	if _reserved(p):return
	var h:=_hash(p,41)
	var feet:=at+Vector2(16,31)
	var outside:=kind=="out"
	var roll:=h%100
	var far_from_road:=p.y<=25 or p.y>=35 or outside
	if far_from_road and roll<(40 if outside else 10):
		var pick:=(h>>8)%5
		var index:=P_OAK
		match pick:
			1:index=P_BIRCH
			2:index=P_AUTUMN if outside else P_OAK
			3:index=P_PINE if outside else P_BIRCH
			4:index=P_BIRCH
		var size:=float(84+(h>>12)%20)
		var shade:=Color(0.93,1.0,0.86) if outside else Color.WHITE
		canvas.draw_rect(Rect2(feet+Vector2(-18,-6),Vector2(36,8)),SHADOW)
		_prop(canvas,feet+Vector2(float((h>>14)%9)-4.0,2),index,size,shade)
		return
	if roll<20:
		var near_water:=false
		for d:Vector2i in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
			if _kind(p+d)=="water":near_water=true
		if near_water and h%2==0:_prop(canvas,feet,P_ROCK,34.0)
		else:_prop(canvas,feet+Vector2(float((h>>10)%11)-5.0,0),P_SHRUB if h%3==0 else P_GRASS,38.0+float((h>>16)%8))
	elif roll<34:
		_prop(canvas,feet+Vector2(float((h>>10)%13)-6.0,float((h>>14)%5)-2.0),P_GRASS,26.0+float((h>>18)%8),Color(1.0,0.96,0.78))

static func _landmarks(canvas:CanvasItem,base:Vector2,y:int,from_x:int,to_x:int,feast:bool)->void:
	# Station: sign by the road, a small station hut on the north verge.
	var sign_feet:=base+Vector2(STATION.x*32+16,(STATION.y+1)*32-2)
	if STATION.y==y and STATION.x>=from_x-2 and STATION.x<=to_x+2:
		_prop(canvas,sign_feet,P_SIGN,48.0)
	var hut_row:=STATION.y-2
	if y==hut_row and _all(Rect2i(STATION.x-1,hut_row,3,1),"grass"):
		_building(canvas,0,base+Vector2(STATION.x*32+16,(hut_row+1)*32-2),160.0)
		_prop(canvas,base+Vector2((STATION.x+2)*32+16,(hut_row+1)*32-2),P_BENCH,42.0)
	# Rice warehouse (米倉): one brick shed per ~6 cells, sacks stacked at the door.
	var wh:Rect2i=VALLEY.WAREHOUSE
	if wh.end.y-1==y:
		var count:=maxi(1,int(ceilf(float(wh.size.x)/6.0)))
		var span:=float(wh.size.x*32)/float(count)
		for i in count:
			var cx:=float(wh.position.x*32)+span*(float(i)+0.5)
			_building(canvas,1 if i%2==0 else 2,base+Vector2(cx,float(wh.end.y)*32.0-2.0),minf(span,224.0))
		for i in 3:
			_sack_stack(canvas,base+Vector2(float(wh.position.x*32)+14.0+float(i)*float(wh.size.x*32-28)*0.5,float(wh.end.y)*32.0+2.0),2+i%2)
	# Guide board.
	var guide:=_site("guide")
	if guide.y==y:
		_prop(canvas,base+Vector2(guide.x*32+16,guide.y*32+30),P_BOARD,52.0)
	# Threshing yard.
	var thresh:=_site("thresh")
	if thresh.y==y:
		_thresher(canvas,base+Vector2(thresh.x*32+16,thresh.y*32+30))
	if thresh.y+2==y:
		_haystack(canvas,base+Vector2((thresh.x-4)*32+16,(thresh.y+2)*32+30))
		_sack_stack(canvas,base+Vector2((thresh.x+2)*32+16,(thresh.y+2)*32+28),3)
	# Open kitchen.
	var kitchen:=_site("kitchen")
	if kitchen.y==y:
		var kfeet:=base+Vector2(kitchen.x*32+16,kitchen.y*32+30)
		_prop(canvas,kfeet,P_STALL,72.0)
		_steam(canvas,kfeet+Vector2(-4,-28))
	if y==kitchen.y+3 and _all(Rect2i(kitchen.x+3,kitchen.y+3,3,1),"grass"):
		_building(canvas,2,base+Vector2((kitchen.x+4)*32+16,(kitchen.y+4)*32-2),128.0)
	# Shared table.
	var table:=_site("table")
	if table.y==y and not feast:
		_table(canvas,base+Vector2(table.x*32+16,table.y*32+30))

static func _field_actors(canvas:CanvasItem,base:Vector2,y:int,from_x:int,to_x:int)->void:
	var fields:Array=VALLEY.PADDIES
	var largest:=-1
	var best:=0
	for i in fields.size():
		var area:int=(fields[i] as Rect2i).get_area()
		if area>best:
			best=area
			largest=i
	for i in fields.size():
		var r:Rect2i=fields[i]
		if r.size.x<4 or r.size.y<3:continue
		if r.end.x<from_x-3 or r.position.x>to_x+3:continue
		if i==largest and r.size.x>=6 and r.size.y>=4:
			var tree:=Vector2i(r.position.x+r.size.x/2,r.position.y+r.size.y/2)
			if tree.y==y:
				var feet:=base+Vector2(tree.x*32+16,tree.y*32+28)
				canvas.draw_rect(Rect2(feet+Vector2(-22,-6),Vector2(44,10)),SHADOW)
				_prop(canvas,feet,P_OAK,128.0)
		if i%3==1:
			var cell:=Vector2i(r.position.x+(1 if i!=largest else r.size.x-2),r.end.y-1)
			if cell.y==y:_scarecrow(canvas,base+Vector2(cell.x*32+16,cell.y*32+30),i)
		if i%2==0:
			var cell:=Vector2i(r.end.x-2,r.position.y+1)
			if cell.y==y:_egret(canvas,base+Vector2(cell.x*32+16,cell.y*32+26),i)

static func _sluice_wheels(canvas:CanvasItem,base:Vector2,y:int,from_x:int,to_x:int)->void:
	var r:Rect2i=VALLEY.IRRIGATION
	if r.size.x<=0:return
	for line:int in _gate_lines():
		var cell:=Vector2i(line,r.position.y-1) if _horizontal_flow() else Vector2i(r.position.x-1,line)
		if cell.y!=y or cell.x<from_x-2 or cell.x>to_x+2:continue
		_wheel(canvas,base+Vector2(cell.x*32+(16 if _horizontal_flow() else 26),cell.y*32+24))

static func _wheel(canvas:CanvasItem,feet:Vector2)->void:
	_rect(canvas,feet,-1,-14,3,14,WOOD_DARK)
	_rect(canvas,feet,-6,-18,13,2,WOOD_DARK)
	_rect(canvas,feet,-5,-23,11,5,Color("b4553a"))
	_rect(canvas,feet,-4,-22,9,3,Color("d36f4d"))

# ---------------------------------------------------------------- pixel props

static func _sack_stack(canvas:CanvasItem,feet:Vector2,count:int)->void:
	canvas.draw_rect(Rect2(feet+Vector2(-14,-4),Vector2(28,6)),SHADOW)
	for row in count:
		var n:=count-row
		for i in n:
			var x:=-float(n*12)*0.5+float(i*12)
			_sack(canvas,feet+Vector2(x,-float(row*8)))

static func _sack(canvas:CanvasItem,feet:Vector2)->void:
	var at:=feet.round()
	canvas.draw_rect(Rect2(at+Vector2(0,-9),Vector2(12,10)),OUT)
	canvas.draw_rect(Rect2(at+Vector2(1,-8),Vector2(10,8)),SACK)
	canvas.draw_rect(Rect2(at+Vector2(1,-3),Vector2(10,2)),SACK_DARK)
	canvas.draw_rect(Rect2(at+Vector2(3,-10),Vector2(6,2)),SACK)
	canvas.draw_rect(Rect2(at+Vector2(4,-6),Vector2(4,2)),Color("b4553a"))

static func _haystack(canvas:CanvasItem,feet:Vector2)->void:
	canvas.draw_rect(Rect2(feet+Vector2(-16,-5),Vector2(32,8)),SHADOW)
	var widths:=[8,16,22,26,28,28]
	for i in widths.size():
		var w:int=widths[i]
		var top:=-30+i*5
		canvas.draw_rect(Rect2(feet+Vector2(-float(w)*0.5-1.0,float(top)),Vector2(w+2,6)),OUT)
	for i in widths.size():
		var w:int=widths[i]
		var top:=-30+i*5
		canvas.draw_rect(Rect2(feet+Vector2(-float(w)*0.5,float(top)),Vector2(w,5)),STRAW if i%2==0 else STRAW_DARK)
		canvas.draw_rect(Rect2(feet+Vector2(-float(w)*0.5+2.0,float(top)),Vector2(maxi(2,w/3),1)),STRAW_LIGHT)
	canvas.draw_rect(Rect2(feet+Vector2(-2,-34),Vector2(4,5)),STRAW_DARK)

static func _thresher(canvas:CanvasItem,feet:Vector2)->void:
	canvas.draw_rect(Rect2(feet+Vector2(-20,-6),Vector2(40,9)),SHADOW)
	var green:=Color("5f8a4e")
	# Frame and wheels.
	_rect(canvas,feet,-18,-14,36,13,OUT)
	_rect(canvas,feet,-17,-13,34,11,green)
	_rect(canvas,feet,-17,-13,34,3,Color("86b072"))
	_rect(canvas,feet,-15,-4,5,5,OUT)
	_rect(canvas,feet,8,-4,5,5,OUT)
	# Drum and hopper.
	_rect(canvas,feet,-8,-24,18,11,OUT)
	_rect(canvas,feet,-7,-23,16,9,Color("b4553a"))
	_rect(canvas,feet,-7,-23,16,2,Color("d36f4d"))
	for i in 4:_rect(canvas,feet,-5+i*4,-20,1,6,Color("8a3f2c"))
	# Sheaves fed into the hopper and straw falling out.
	_rect(canvas,feet,-18,-20,8,6,STRAW)
	_rect(canvas,feet,-18,-20,8,1,STRAW_LIGHT)
	_rect(canvas,feet,12,-9,8,9,STRAW_DARK)
	_rect(canvas,feet,13,-8,6,3,STRAW)
	var puff:=sin(_phase*5.0)
	if _phase>0.0:_rect(canvas,feet,14+puff*1.5,-14,3,2,Color(STRAW_LIGHT.r,STRAW_LIGHT.g,STRAW_LIGHT.b,0.7))

static func _steam(canvas:CanvasItem,at:Vector2)->void:
	if _phase<=0.0:
		canvas.draw_rect(Rect2(at.round()+Vector2(0,-8),Vector2(3,3)),Color(1,1,1,0.5))
		return
	for i in 3:
		var t:=fposmod(_phase*0.8+float(i)*0.33,1.0)
		var a:=(1.0-t)*0.55
		canvas.draw_rect(Rect2((at+Vector2(float(i*5-5)+sin(t*6.0+float(i))*2.0,-t*20.0)).round(),Vector2(3,3)),Color(1,1,1,a))

static func _table(canvas:CanvasItem,feet:Vector2)->void:
	canvas.draw_rect(Rect2(feet+Vector2(-30,-8),Vector2(60,12)),SHADOW)
	_prop(canvas,feet+Vector2(-18,6),P_BENCH,36.0)
	_prop(canvas,feet+Vector2(18,6),P_BENCH,36.0)
	_rect(canvas,feet,-27,-18,54,11,OUT)
	_rect(canvas,feet,-26,-17,52,8,Color("d9b57a"))
	_rect(canvas,feet,-26,-17,52,2,Color("ecd09a"))
	_rect(canvas,feet,-26,-9,52,2,WOOD)
	_rect(canvas,feet,-24,-7,3,7,WOOD_DARK)
	_rect(canvas,feet,21,-7,3,7,WOOD_DARK)
	# Bento boxes: cream rice with a red pickled plum, and a cup of tea.
	for i in 3:
		var x:=-20+i*15
		_rect(canvas,feet,x,-16,11,6,OUT)
		_rect(canvas,feet,x+1,-15,9,4,Color("f4ecd4"))
		_rect(canvas,feet,x+4,-14,2,2,Color("b4553a"))
	_rect(canvas,feet,22,-17,3,4,Color("e8e0cc"))

static func _scarecrow(canvas:CanvasItem,feet:Vector2,salt:int)->void:
	canvas.draw_rect(Rect2(feet+Vector2(-9,-3),Vector2(18,5)),SHADOW)
	var sway:=int(roundf(sin(_phase*1.7+float(salt)))) if _phase>0.0 else 0
	_rect(canvas,feet,-1,-34,3,34,WOOD_DARK)
	_rect(canvas,feet,0,-34,1,34,WOOD)
	_rect(canvas,feet,-13,-25+sway,27,3,WOOD_DARK)
	_rect(canvas,feet,-12,-25+sway,25,2,WOOD)
	# Shirt and straw cuffs.
	_rect(canvas,feet,-6,-26,13,12,OUT)
	_rect(canvas,feet,-5,-25,11,10,Color("3f8f86"))
	_rect(canvas,feet,-5,-21,11,2,Color("2f6f68"))
	_rect(canvas,feet,-15,-26+sway,4,5,STRAW)
	_rect(canvas,feet,12,-26+sway,4,5,STRAW)
	# Face and straw hat.
	_rect(canvas,feet,-4,-37,9,8,OUT)
	_rect(canvas,feet,-3,-36,7,6,Color("e8cf9a"))
	_rect(canvas,feet,-2,-34,1,1,OUT)
	_rect(canvas,feet,2,-34,1,1,OUT)
	_rect(canvas,feet,-9,-39,19,3,OUT)
	_rect(canvas,feet,-8,-39,17,2,STRAW)
	_rect(canvas,feet,-5,-43,11,5,OUT)
	_rect(canvas,feet,-4,-42,9,4,STRAW_LIGHT)

static func _egret(canvas:CanvasItem,feet:Vector2,salt:int)->void:
	canvas.draw_rect(Rect2(feet+Vector2(-6,0),Vector2(12,3)),Color(0.1,0.25,0.3,0.25))
	var feeding:=_phase>0.0 and sin(_phase*0.9+float(salt)*1.7)>0.82
	var white:=Color("f4f4ee")
	_rect(canvas,feet,-1,-8,1,9,OUT)
	_rect(canvas,feet,2,-8,1,9,OUT)
	_rect(canvas,feet,-6,-16,13,9,OUT)
	_rect(canvas,feet,-5,-15,11,7,white)
	_rect(canvas,feet,-5,-10,11,2,Color("d4d6cc"))
	_rect(canvas,feet,-8,-15,3,3,white)
	if feeding:
		_rect(canvas,feet,3,-14,3,7,white)
		_rect(canvas,feet,4,-8,5,2,white)
		_rect(canvas,feet,8,-7,5,1,Color("e8b040"))
	else:
		_rect(canvas,feet,3,-26,3,12,white)
		_rect(canvas,feet,3,-29,6,4,white)
		_rect(canvas,feet,5,-28,1,1,OUT)
		_rect(canvas,feet,9,-28,5,2,Color("e8b040"))

# ---------------------------------------------------------------- festival overlay

## Festival-only overlay for row `y` (draw right after draw_row for the same row).
## origin = screen(Vector2.ZERO) in 32px tiles; year picks one of two palettes (parity);
## serving = after 17:30 (table laid with food); elapsed 0.0 = reduced motion (static frame).
## Draws only at the thresh / kitchen / table sites and only inside from_x..to_x (+reach).
## Everything sits on the site's own row, above its feet, and leaves the centre ~12px of each
## site cell (where the player stands and labels sit) free of tall cues.
static func draw_feast_row(canvas:CanvasItem,origin:Vector2,y:int,from_x:int,to_x:int,year:int,serving:bool,elapsed:float)->void:
	var base:=origin.round()
	var pal:Dictionary=FEAST_PALETTES[posmod(year,FEAST_PALETTES.size())]
	var e:=maxf(elapsed,0.0)
	var thresh:=_site("thresh")
	if y==thresh.y and _reaches(thresh.x,from_x,to_x,2):
		_feast_thresher(canvas,base+Vector2(thresh.x*32+16,thresh.y*32+30),pal,e)
	if y==thresh.y+2:
		if _reaches(thresh.x-4,from_x,to_x,2):
			var hay:=base+Vector2((thresh.x-4)*32+16,(thresh.y+2)*32+30)
			_rect(canvas,hay,-13,-14,26,1,pal["trim"])
			_rect(canvas,hay,-13,-13,26,2,pal["cloth"])
			_rect(canvas,hay,-2,-12,4,5,pal["cloth"])
			_rect(canvas,hay,-1,-12,2,1,pal["trim"])
		if _reaches(thresh.x+2,from_x,to_x,2):
			var sacks:=base+Vector2((thresh.x+2)*32+16,(thresh.y+2)*32+28)
			_rect(canvas,sacks,-5,-19,10,1,pal["trim"])
			_rect(canvas,sacks,-5,-18,10,2,pal["cloth"])
	var kitchen:=_site("kitchen")
	if y==kitchen.y and _reaches(kitchen.x,from_x,to_x,3):
		_feast_kitchen(canvas,base+Vector2(kitchen.x*32+16,kitchen.y*32+30),pal,serving,e)
	var table:=_site("table")
	if y==table.y and _reaches(table.x,from_x,to_x,4):
		_feast_table(canvas,base+Vector2(table.x*32+16,table.y*32+30),pal,serving,e)

static func _reaches(cell_x:int,from_x:int,to_x:int,reach:int)->bool:
	return cell_x+reach>=from_x and cell_x-reach<=to_x

## Pennant string: 1px cord with a gentle sag and small cloth triangles (tips flutter unless elapsed==0).
static func _bunting(canvas:CanvasItem,feet:Vector2,a:Vector2,b:Vector2,sag:float,count:int,pal:Dictionary,e:float)->void:
	var steps:=maxi(1,int(absf(b.x-a.x)))
	for i in steps+1:
		var t:=float(i)/float(steps)
		var p:=a.lerp(b,t)+Vector2(0,sag*4.0*t*(1.0-t))
		canvas.draw_rect(Rect2((feet+p).round(),Vector2(1,1)),OUT)
	var colors:Array=[pal["cloth"],pal["trim"],pal["light"]]
	for i in count:
		var t:=(float(i)+0.5)/float(count)
		var p:=feet+a.lerp(b,t)+Vector2(0,sag*4.0*t*(1.0-t))
		var c:Color=colors[i%3]
		var flutter:=int(roundf(sin(e*3.0+float(i)*1.3))) if e>0.0 else 0
		var at:=p.round()
		canvas.draw_rect(Rect2(at+Vector2(-2,1),Vector2(5,2)),c)
		canvas.draw_rect(Rect2(at+Vector2(-1,3),Vector2(3,2)),c)
		canvas.draw_rect(Rect2(at+Vector2(float(flutter),5),Vector2(1,2)),c)

static func _feast_pole(canvas:CanvasItem,feet:Vector2,dx:float,top:float)->void:
	canvas.draw_rect(Rect2(feet+Vector2(dx-4,-2),Vector2(9,4)),SHADOW)
	_rect(canvas,feet,dx-1,top,3,-top,WOOD_DARK)
	_rect(canvas,feet,dx,top,1,-top,WOOD_LIGHT)

static func _feast_flag(canvas:CanvasItem,feet:Vector2,dx:float,top:float,sgn:float,pal:Dictionary,e:float)->void:
	var sway:=int(roundf(sin(e*2.4+dx))) if e>0.0 else 0
	var x:=dx+2.0 if sgn>0.0 else dx-8.0
	_rect(canvas,feet,x,top,6,5,pal["cloth"])
	_rect(canvas,feet,x,top,6,1,pal["trim"])
	_rect(canvas,feet,x+(6.0 if sgn>0.0 else -2.0),top+1.0+float(sway),2,3,pal["cloth"])

static func _feast_lantern(canvas:CanvasItem,feet:Vector2,dx:float,dy:float,pal:Dictionary,lit:bool,e:float)->void:
	if lit:
		var glow:=0.16+(0.04*sin(e*6.0+dx) if e>0.0 else 0.0)
		canvas.draw_rect(Rect2((feet+Vector2(dx-9,dy+1)).round(),Vector2(19,19)),Color(1.0,0.82,0.4,glow))
	_rect(canvas,feet,dx,dy,1,3,OUT)
	_rect(canvas,feet,dx-4,dy+3,9,11,OUT)
	_rect(canvas,feet,dx-3,dy+4,7,9,pal["cloth"])
	_rect(canvas,feet,dx-3,dy+4,7,1,pal["trim"])
	_rect(canvas,feet,dx-3,dy+12,7,1,pal["trim"])
	_rect(canvas,feet,dx-1,dy+7,3,3,pal["light"] if lit else pal["deep"])
	_rect(canvas,feet,dx,dy+14,1,3,pal["trim"])

## Thresh yard: pennant strings between two posts (centre cell left open) and a sash on the drum.
static func _feast_thresher(canvas:CanvasItem,feet:Vector2,pal:Dictionary,e:float)->void:
	_feast_pole(canvas,feet,-24,-36)
	_feast_pole(canvas,feet,24,-36)
	_feast_flag(canvas,feet,-24,-40,-1.0,pal,e)
	_feast_flag(canvas,feet,24,-40,1.0,pal,e)
	_bunting(canvas,feet,Vector2(-23,-35),Vector2(-10,-33),3.0,3,pal,e)
	_bunting(canvas,feet,Vector2(10,-33),Vector2(23,-35),3.0,3,pal,e)
	_rect(canvas,feet,-7,-20,16,1,pal["trim"])
	_rect(canvas,feet,-7,-19,16,2,pal["cloth"])

## Kitchen: pennants along the stall awning (centre left open), and on serving, bowls and steam.
static func _feast_kitchen(canvas:CanvasItem,feet:Vector2,pal:Dictionary,serving:bool,e:float)->void:
	_bunting(canvas,feet,Vector2(-34,-40),Vector2(-12,-40),3.0,4,pal,e)
	_bunting(canvas,feet,Vector2(12,-40),Vector2(34,-40),3.0,4,pal,e)
	if not serving:return
	for i in 2:
		var x:=-24.0 if i==0 else 24.0
		_feast_bowl(canvas,feet,x,-8.0,16.0,FEAST_BOWL)
		_feast_steam(canvas,feet,x,-20.0,i,e)

static func _feast_bowl(canvas:CanvasItem,feet:Vector2,x:float,bottom:float,size:float,texture:Texture2D)->void:
	canvas.draw_rect(Rect2((feet+Vector2(x-size*0.4,bottom-2.0)).round(),Vector2(size*0.8,2)),Color(SHADOW.r,SHADOW.g,SHADOW.b,0.3))
	canvas.draw_texture_rect(texture,Rect2((feet+Vector2(x-size*0.5,bottom-size)).round(),Vector2(size,size)),false)

static func _feast_steam(canvas:CanvasItem,feet:Vector2,x:float,y:float,salt:int,e:float)->void:
	if e<=0.0:
		canvas.draw_rect(Rect2((feet+Vector2(x-1,y-6)).round(),Vector2(3,3)),Color(1,1,1,0.5))
		return
	for k in 2:
		var t:=fposmod(e*0.7+float(salt)*0.37+float(k)*0.5,1.0)
		canvas.draw_rect(Rect2((feet+Vector2(x-1+sin(t*6.0+float(salt))*2.0,y-t*14.0)).round(),Vector2(3,3)),Color(1,1,1,(1.0-t)*0.5))

## Long table: the shared table widened to 148px, cloth runner, scalloped valance, extra benches,
## lantern posts at both ends; place settings are empty before 17:30 and bowls/dishes with steam after.
static func _feast_table(canvas:CanvasItem,feet:Vector2,pal:Dictionary,serving:bool,e:float)->void:
	canvas.draw_rect(Rect2(feet+Vector2(-76,-8),Vector2(152,12)),Color(SHADOW.r,SHADOW.g,SHADOW.b,0.14))
	_prop(canvas,feet+Vector2(-54,6),P_BENCH,36.0)
	_prop(canvas,feet+Vector2(54,6),P_BENCH,36.0)
	for x:float in [-72.0,-24.0,24.0]:
		canvas.draw_texture_rect(FEAST_TABLE,Rect2(feet+Vector2(x,-27),Vector2(48,27)),false)
	# Cloth runner along the table top, then the valance hanging over the front face.
	_rect(canvas,feet,-70,-14,140,1,pal["trim"])
	_rect(canvas,feet,-70,-13,140,2,pal["cloth"])
	_rect(canvas,feet,-68,-10,136,1,pal["trim"])
	_rect(canvas,feet,-68,-9,136,2,pal["cloth"])
	for i in 22:
		var sx:=-66.0+float(i)*6.0
		_rect(canvas,feet,sx+1,-7,4,2,pal["cloth"] if i%2==0 else pal["deep"])
		_rect(canvas,feet,sx+2,-5,2,1,pal["trim"])
	# Centre plate (flat, so the player cell stays clear).
	_rect(canvas,feet,-8,-16,16,5,OUT)
	_rect(canvas,feet,-7,-15,14,3,pal["light"])
	for i in FEAST_BOWL_X.size():
		var x:float=FEAST_BOWL_X[i]
		if serving:
			_feast_bowl(canvas,feet,x,-11.0,20.0,FEAST_BOWL if i%3!=1 else FEAST_RICE)
			_feast_steam(canvas,feet,x,-24.0,i,e)
		else:
			_rect(canvas,feet,x-6,-16,12,5,OUT)
			_rect(canvas,feet,x-5,-15,10,2,pal["light"])
			_rect(canvas,feet,x-5,-13,10,1,SACK_DARK)
			_rect(canvas,feet,x+8,-16,1,5,WOOD_DARK)
			_rect(canvas,feet,x+10,-16,1,5,WOOD_LIGHT)
	if serving:
		_rect(canvas,feet,-5,-15,10,2,Color("f0e6b8"))
		_rect(canvas,feet,-1,-15,2,2,Color("b4553a"))
		_rect(canvas,feet,3,-15,3,2,Color("6bb04a"))
	# Lantern posts at both ends; lit once the meal is served.
	for sgn:float in [-1.0,1.0]:
		var px:=sgn*78.0
		_feast_pole(canvas,feet,px,-46)
		_rect(canvas,feet,minf(px,px-sgn*9.0),-46,10,2,WOOD_DARK)
		_feast_flag(canvas,feet,px,-52,sgn,pal,e)
		_feast_lantern(canvas,feet,px-sgn*8.0,-44,pal,serving,e)

# ---------------------------------------------------------------- island map

static func tile_color(kind:String,cell:Vector2i)->Color:
	if kind=="paddy":
		var stage:Array=STAGES[_stage(maxi(_paddy_of(cell),0))]
		var c:Color=stage[2]
		return c.lerp(stage[3],0.25)
	if MAP_COLORS.has(kind):return MAP_COLORS[kind]
	return MAP_COLORS["grass"]

## Flat colour picture of BOUNDS fitted into `target` for the island map (no textures, run-merged rects).
static func draw_map_ground(canvas:CanvasItem,target:Rect2)->void:
	if target.size.x<=0.0 or target.size.y<=0.0:return
	var cols:=BOUNDS.size.x
	var rows:=BOUNDS.size.y
	var sx:=target.size.x/float(cols)
	var sy:=target.size.y/float(rows)
	canvas.draw_rect(target,MAP_COLORS["out"])
	for row in rows:
		var y:=BOUNDS.position.y+row
		var top:=target.position.y+floorf(float(row)*sy)
		var bottom:=target.position.y+floorf(float(row+1)*sy)
		var run_start:=0
		var run_color:=Color.TRANSPARENT
		for col in cols+1:
			var color:=Color.TRANSPARENT
			if col<cols:
				var cell:=Vector2i(BOUNDS.position.x+col,y)
				color=tile_color(_kind(cell),cell)
			if col==0:
				run_color=color
				continue
			if color!=run_color:
				var left:=target.position.x+floorf(float(run_start)*sx)
				var right:=target.position.x+floorf(float(col)*sx)
				canvas.draw_rect(Rect2(left,top,maxf(1.0,right-left),maxf(1.0,bottom-top)),run_color)
				run_start=col
				run_color=color
