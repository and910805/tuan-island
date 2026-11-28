extends RefCounted
## Painter for 苗栗・三義木雕街 (Sanyi carving street): display only, no collision, no World dependency.
##
## Every raster is an existing, already-shipped sheet (village-preview terrain/props, tea-ceramics
## buildings, the rounded wood table); the carvings, window-plaque rack, shop signboards and lanterns
## are small original pixel shapes drawn in code. A missing raster degrades to flat colour; nothing throws.
##
## Contract (mirrors chishang_valley_art.gd):
##   ground(canvas,at,cell)                              one ground cell
##   draw_row(canvas,origin,y,from_x,to_x,elapsed)       everything standing on row y (elapsed 0.0 = reduced motion)
##   draw_map_ground(canvas,target)                      static colour picture of BOUNDS for the island map
##   tile_color(kind)->Color                             colour used by draw_map_ground
## Layout comes from res://scripts/sanyi_workshop.gd (tile(), BUILDINGS, WORKSHOP, SITES, PROPS, STATION).

const STREET_RULES=preload("res://scripts/sanyi_workshop.gd")

const TERRAIN_PATH:="res://assets/village-preview/terrain.png"
const PROPS_PATH:="res://assets/village-preview/props.png"
const BUILDINGS_PATH:="res://assets/tea-ceramics/buildings.png"
const TABLE_PATH:="res://assets/ui-life/rounded-wood-table-wide.png"
const WINDOW_PLAQUE:=preload("res://assets/sanyi/window-plaque.png")
const PLAQUE_TINTS:={"scrap_brown":Color("bc946f"),"board_ink":Color("a18d83")}

const BOUNDS:Rect2i=STREET_RULES.BOUNDS
const STATION:Vector2i=STREET_RULES.STATION

# village-preview/terrain.png, 4x4 cells of 32px.
const T_GRASS:=0
const T_GRASS_LIGHT:=1
const T_CLAY:=4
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
const P_GRASS:=7
const P_BOARD:=9
const P_CRATES:=10
const P_BENCH:=11
const P_SIGN:=15
# tea-ceramics/buildings.png, 128px cells.
const B_SHOP:=0
const B_WORKSHOP:=1
const B_SHED:=2

const OUT:=Color("3b2c14")
const SHADOW:=Color(0.10,0.07,0.05,0.22)
const WOOD:=Color("9a6a42")
const WOOD_LIGHT:=Color("d2a86e")
const WOOD_DARK:=Color("5e3f27")
const CAMPHOR:=Color("c48a52")
const CAMPHOR_LIGHT:=Color("e6bb80")
const LANTERN:=Color("c2503a")
const LANTERN_LIGHT:=Color("f1a35c")
const PAPER:=Color("f2e6c8")
const STREET_TINT:=Color(1.0,0.95,0.86)
const PLAZA_TINT:=Color(1.0,0.98,0.92)
const GRASS_TINT:=Color(0.92,1.0,0.78)
const OUT_TINT:=Color(0.70,0.84,0.64)
const FAR_HILL:=Color("7f9e86")
const NEAR_HILL:=Color("5f8466")
## Building sheet per footprint index (same order as STREET_RULES.BUILDINGS); the workshop uses the brick workshop.
const BUILDING_KINDS:=[B_SHOP,B_WORKSHOP,B_SHOP,B_SHED,B_SHED,B_SHOP,B_SHED]
const MAP_COLORS:={
	"out":Color("4f6e48"),"grass":Color("9fb864"),"street":Color("b9ab92"),
	"plaza":Color("d8c9a8"),"lane":Color("b68a58"),"building":Color("8c5a3c"),
	"site":Color("6b3f22"),"prop":Color("5f7f45"),
}

static var _cache:Dictionary={}
static var _kinds:Dictionary={}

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
		T_CLAY,T_DRY_CLAY:return Color("d8c08f")
		T_COBBLE:return Color("a89f90")
		T_PLANK:return Color("a3763f")
	return Color("a9b97c")

static func _tile(canvas:CanvasItem,at:Vector2,index:int,tint:=Color.WHITE)->void:
	var rect:=Rect2(at.round(),Vector2(32,32))
	var texture:=_tex(TERRAIN_PATH)
	if texture==null:
		canvas.draw_rect(rect,_fallback(index)*tint)
		return
	canvas.draw_texture_rect_region(texture,rect,Rect2((index%4)*32,(index>>2)*32,32,32),tint)

static func _prop(canvas:CanvasItem,feet:Vector2,index:int,size:float=64.0,tint:=Color.WHITE)->void:
	var texture:=_tex(PROPS_PATH)
	if texture==null:return
	var dst:=Rect2((feet+Vector2(-size*0.5,-size)).round(),Vector2(size,size))
	canvas.draw_texture_rect_region(texture,dst,Rect2((index%4)*64,(index>>2)*64,64,64),tint)

static func _rect(canvas:CanvasItem,feet:Vector2,dx:float,dy:float,w:float,h:float,c:Color)->void:
	canvas.draw_rect(Rect2((feet+Vector2(dx,dy)).round(),Vector2(w,h)),c)

static func _kind(p:Vector2i)->String:
	if _kinds.has(p):return _kinds[p]
	var kind:String=STREET_RULES.tile(p)
	_kinds[p]=kind
	return kind

# ---------------------------------------------------------------- ground

static func ground(canvas:CanvasItem,at:Vector2,cell:Vector2i)->void:
	var kind:=_kind(cell)
	var pos:=at.round()
	var h:=_hash(cell,3)
	match kind:
		"street":
			var shade:=1.0-float(h%4)*0.02
			_tile(canvas,pos,T_COBBLE,Color(STREET_TINT.r*shade,STREET_TINT.g*shade,STREET_TINT.b*shade))
			_curb(canvas,pos,cell)
		"plaza":
			_tile(canvas,pos,T_COBBLE,PLAZA_TINT)
			# Square paving joints read as a forecourt, not the carriageway.
			canvas.draw_rect(Rect2(pos+Vector2(0,15),Vector2(32,1)),Color(0.35,0.28,0.2,0.18))
			canvas.draw_rect(Rect2(pos+Vector2(15,0),Vector2(1,32)),Color(0.35,0.28,0.2,0.18))
			_curb(canvas,pos,cell)
		"lane":
			_tile(canvas,pos,T_PLANK,Color(1.0,0.93,0.82))
		"building":
			_tile(canvas,pos,T_DRY_CLAY,Color(0.9,0.84,0.76))
		"out":
			_tile(canvas,pos,T_GRASS_DARK if h%3==0 else T_GRASS,OUT_TINT)
		_:
			var index:=T_GRASS
			match h%7:
				0,1:index=T_GRASS_LIGHT
				2:index=T_GRASS_FLECK
			_tile(canvas,pos,index,GRASS_TINT)
			# Fallen wood shavings blow onto the verge beside the workshop.
			if absi(cell.x-STREET_RULES.SITES.workshop.x)<=4 and absi(cell.y-STREET_RULES.SITES.workshop.y)<=3 and h%4==0:
				canvas.draw_rect(Rect2(pos+Vector2(float(h%22)+4,float((h>>5)%20)+6),Vector2(4,2)),CAMPHOR_LIGHT)

## A thin stone kerb where paving meets grass, so the safe paved route reads at a glance.
static func _curb(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	for side in 4:
		var dir:Vector2i=[Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT][side]
		var other:=_kind(p+dir)
		if other in ["street","plaza","lane","building"]:continue
		var strip:Rect2
		match side:
			0:strip=Rect2(at,Vector2(32,3))
			1:strip=Rect2(at+Vector2(29,0),Vector2(3,32))
			2:strip=Rect2(at+Vector2(0,29),Vector2(32,3))
			_:strip=Rect2(at,Vector2(3,32))
		canvas.draw_rect(strip,Color("8d8476"))

# ---------------------------------------------------------------- standing scenery

static func draw_row(canvas:CanvasItem,origin:Vector2,y:int,from_x:int,to_x:int,elapsed:float=0.0,gallery:Array=[])->void:
	var base:=origin.round()
	if y==BOUNDS.position.y-1:_hills(canvas,base,y,from_x,to_x)
	for x in range(from_x-2,to_x+2):
		_decor(canvas,base+Vector2(x,y)*32.0,Vector2i(x,y))
	for index in STREET_RULES.BUILDINGS.size():
		var footprint:Rect2i=STREET_RULES.BUILDINGS[index]
		if footprint.end.y-1!=y or footprint.end.x<from_x-2 or footprint.position.x>to_x+2:continue
		_building(canvas,base,footprint,int(BUILDING_KINDS[index%BUILDING_KINDS.size()]),index,elapsed)
	for cell:Vector2i in STREET_RULES.PROPS:
		if cell.y!=y or cell.x<from_x-3 or cell.x>to_x+3:continue
		_street_prop(canvas,base+Vector2(cell.x*32+16,cell.y*32+30),str(STREET_RULES.PROPS[cell]),cell)
	if STATION.y==y and STATION.x>=from_x-2 and STATION.x<=to_x+2:
		_station(canvas,base+Vector2(STATION.x*32+16,STATION.y*32+30))
	for site:String in STREET_RULES.SITE_ORDER:
		var cell:Vector2i=STREET_RULES.SITES[site]
		if cell.y!=y or cell.x<from_x-3 or cell.x>to_x+3:continue
		var feet:=base+Vector2(cell.x*32+16,cell.y*32+30)
		match site:
			"guide":_guide(canvas,feet)
			"workshop":_workbench(canvas,feet,elapsed)
			"rack":_window_rack(canvas,feet,elapsed,gallery)

## Hazy Miaoli hills behind the north edge (whole 8px columns).
static func _hills(canvas:CanvasItem,base:Vector2,row:int,from_x:int,to_x:int)->void:
	var bottom:=base.y+float(row+1)*32.0
	for px in range(from_x*32,to_x*32,8):
		var wx:=float(px)
		var far:=floorf((96.0+30.0*sin(wx*0.0031+1.3)+14.0*sin(wx*0.0113+0.4))/4.0)*4.0
		var near:=floorf((48.0+18.0*sin(wx*0.0057+2.1)+8.0*sin(wx*0.0171))/4.0)*4.0
		canvas.draw_rect(Rect2(base.x+wx,bottom-far,8,far),FAR_HILL)
		canvas.draw_rect(Rect2(base.x+wx,bottom-near,8,near),NEAR_HILL)
		canvas.draw_rect(Rect2(base.x+wx,bottom-near,8,4),NEAR_HILL.lightened(0.15))

## Light, non-solid dressing on grass and the outer verge only (never on paving, sites or props).
static func _decor(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	var kind:=_kind(p)
	if kind!="grass" and kind!="out":return
	if STREET_RULES.PROPS.has(p):return
	if absi(p.x-STATION.x)<=2 and absi(p.y-STATION.y)<=2:return
	var h:=_hash(p,41)
	var feet:=at+Vector2(16,31)
	var roll:=h%100
	if kind=="out":
		if roll<38:
			canvas.draw_rect(Rect2(feet+Vector2(-18,-6),Vector2(36,8)),SHADOW)
			_prop(canvas,feet+Vector2(float((h>>14)%9)-4.0,2),[P_PINE,P_OAK,P_AUTUMN,P_PINE][(h>>8)%4],float(84+(h>>12)%20),Color(0.92,1.0,0.88))
		return
	if roll<14:_prop(canvas,feet+Vector2(float((h>>10)%11)-5.0,0),P_GRASS,24.0+float((h>>16)%8),Color(1.0,0.96,0.82))
	elif roll<18:
		# A few wildflowers.
		for i in 3:
			var s:=_hash(p,60+i)
			canvas.draw_rect(Rect2(at+Vector2(float(6+s%20),float(10+(s>>6)%16)),Vector2(2,2)),[Color("f2d36b"),Color("e9a3b8"),Color("ffffff")][i])

## One building per footprint, bottom on the footprint's south edge, centred, scaled to the footprint width.
static func _building(canvas:CanvasItem,base:Vector2,footprint:Rect2i,kind:int,index:int,elapsed:float)->void:
	var span:=float(footprint.size.x*32)
	var feet:=base+Vector2(float(footprint.position.x*32)+span*0.5,float(footprint.end.y*32)-2.0)
	canvas.draw_rect(Rect2(feet+Vector2(-span*0.5+8.0,-8),Vector2(span-16.0,10)),SHADOW)
	var texture:=_tex(BUILDINGS_PATH)
	if texture!=null:
		canvas.draw_texture_rect_region(texture,Rect2((feet+Vector2(-span*0.5,-span+6.0)).round(),Vector2(span,span)),Rect2(128*kind,0,128,128))
	else:
		canvas.draw_rect(Rect2(feet+Vector2(-span*0.5,-float(footprint.size.y*32)),Vector2(span,float(footprint.size.y*32))),Color("8c5a3c"))
	# Street-facing (north row) shops get a carved signboard and paired lanterns under the eaves.
	if footprint.position.y<STREET_RULES.STREET.position.y:
		var workshop:=footprint==STREET_RULES.WORKSHOP
		_signboard(canvas,feet+Vector2(0,-span*0.42),workshop,index)
		for side:float in [-1.0,1.0]:
			_lantern(canvas,feet+Vector2(side*(span*0.5-18.0),-span*0.34),elapsed,index)

static func _signboard(canvas:CanvasItem,at:Vector2,large:bool,salt:int)->void:
	var w:=58.0 if large else 40.0
	_rect(canvas,at,-w*0.5-1.0,-11,w+2.0,16,OUT)
	_rect(canvas,at,-w*0.5,-10,w,14,CAMPHOR)
	# Wood grain: wavy lighter lines, offset per shop.
	for i in 3:
		var y:=-8.0+float(i)*4.0
		for x in int(w/4.0):
			var wave:=int(roundf(sin(float(x)*0.9+float(salt+i))*1.0))
			_rect(canvas,at,-w*0.5+float(x*4),y+float(wave),3,1,CAMPHOR_LIGHT)
	_rect(canvas,at,-w*0.5,-10,w,1,CAMPHOR_LIGHT)
	_rect(canvas,at,-w*0.5,3,w,1,WOOD_DARK)

static func _lantern(canvas:CanvasItem,at:Vector2,elapsed:float,salt:int)->void:
	var sway:=int(roundf(sin(elapsed*1.6+float(salt)))) if elapsed>0.0 else 0
	_rect(canvas,at,0,-6,1,6,OUT)
	_rect(canvas,at,-4+sway,0,9,11,OUT)
	_rect(canvas,at,-3+sway,1,7,9,LANTERN)
	_rect(canvas,at,-3+sway,1,7,1,LANTERN_LIGHT)
	_rect(canvas,at,-1+sway,4,3,3,LANTERN_LIGHT)
	_rect(canvas,at,0+sway,11,1,3,Color("e8b040"))

static func _station(canvas:CanvasItem,feet:Vector2)->void:
	canvas.draw_rect(Rect2(feet+Vector2(-10,-4),Vector2(20,6)),SHADOW)
	_prop(canvas,feet,P_SIGN,48.0)
	# Small bus plate on the pole (no route or timetable, just a bus pictogram).
	_rect(canvas,feet,8,-38,15,11,OUT)
	_rect(canvas,feet,9,-37,13,9,Color("3f7fa8"))
	_rect(canvas,feet,11,-35,9,4,PAPER)
	_rect(canvas,feet,12,-31,2,2,OUT)
	_rect(canvas,feet,17,-31,2,2,OUT)

static func _guide(canvas:CanvasItem,feet:Vector2)->void:
	canvas.draw_rect(Rect2(feet+Vector2(-18,-5),Vector2(36,8)),SHADOW)
	_prop(canvas,feet,P_BOARD,52.0)
	# Pinned street plan: a cream sheet with a brown street line and three dots.
	_rect(canvas,feet,-10,-36,20,12,PAPER)
	_rect(canvas,feet,-9,-31,18,2,WOOD)
	for i in 3:_rect(canvas,feet,-7+i*6,-34,2,2,LANTERN)

## 木紋工坊 front: a long work table (shipped wood-table sprite), a plank stack and a half-carved panel.
static func _workbench(canvas:CanvasItem,feet:Vector2,elapsed:float)->void:
	canvas.draw_rect(Rect2(feet+Vector2(-28,-6),Vector2(56,10)),SHADOW)
	var table:=_tex(TABLE_PATH)
	if table!=null:canvas.draw_texture_rect(table,Rect2((feet+Vector2(-24,-27)).round(),Vector2(48,27)),false)
	else:_rect(canvas,feet,-24,-18,48,12,WOOD)
	# Planks on the table: three camphor boards with grain.
	for i in 3:
		var y:=-24.0+float(i)*3.0
		_rect(canvas,feet,-18+i*2,y,26,3,OUT)
		_rect(canvas,feet,-17+i*2,y,24,2,CAMPHOR if i%2==0 else CAMPHOR_LIGHT)
	# Half-carved lattice panel leaning on the table end.
	_rect(canvas,feet,12,-30,11,22,OUT)
	_rect(canvas,feet,13,-29,9,20,WOOD_LIGHT)
	for i in 3:_rect(canvas,feet,14,-27+i*6,7,1,WOOD_DARK)
	_rect(canvas,feet,17,-29,1,20,WOOD_DARK)
	# Curling shavings drift off the bench.
	var drift:=fposmod(elapsed*0.6,1.0) if elapsed>0.0 else 0.4
	_rect(canvas,feet,-22-drift*6.0,-6+drift*4.0,3,2,CAMPHOR_LIGHT)
	_rect(canvas,feet,6+drift*5.0,-4,3,2,CAMPHOR_LIGHT)

## 窗牌展示架: two posts, a crossbar and three small carved window plaques that swing a little.
static func _window_rack(canvas:CanvasItem,feet:Vector2,elapsed:float,gallery:Array)->void:
	canvas.draw_rect(Rect2(feet+Vector2(-26,-5),Vector2(52,8)),SHADOW)
	for side:float in [-1.0,1.0]:
		_rect(canvas,feet,side*22.0-2.0,-44,4,44,OUT)
		_rect(canvas,feet,side*22.0-1.0,-43,2,43,WOOD)
	_rect(canvas,feet,-25,-46,50,4,OUT)
	_rect(canvas,feet,-24,-45,48,2,WOOD_LIGHT)
	var patterns:=[0,1,2]
	for i in patterns.size():
		var x:=-16.0+float(i)*13.0
		var swing:=int(roundf(sin(elapsed*1.4+float(i)*1.7))) if elapsed>0.0 else 0
		if i<gallery.size():
			var sample:Dictionary=gallery[i]
			var tint:Color=PLAQUE_TINTS.get(sample.get("stain",""),Color.WHITE)
			canvas.draw_texture_rect(WINDOW_PLAQUE,Rect2(feet+Vector2(x-2.0+swing,-43),Vector2(15,22)),false,tint)
			continue
		_rect(canvas,feet,x+4,-42,1,5,OUT)
		var at:=feet+Vector2(x+float(swing),-37)
		_rect(canvas,at,-1,0,12,15,OUT)
		_rect(canvas,at,0,1,10,13,CAMPHOR)
		match int(patterns[i]):
			0:
				_rect(canvas,at,4,1,2,13,WOOD_DARK)
				_rect(canvas,at,0,6,10,2,WOOD_DARK)
			1:
				for k in 3:_rect(canvas,at,1+k*3,2+k*4,2,2,WOOD_DARK)
				_rect(canvas,at,2,9,6,1,WOOD_DARK)
			_:
				_rect(canvas,at,2,3,6,8,WOOD_DARK)
				_rect(canvas,at,3,4,4,6,CAMPHOR_LIGHT)

static func _street_prop(canvas:CanvasItem,feet:Vector2,kind:String,cell:Vector2i)->void:
	match kind:
		"tree":
			canvas.draw_rect(Rect2(feet+Vector2(-20,-6),Vector2(40,9)),SHADOW)
			_prop(canvas,feet,P_OAK,96.0)
		"bench":
			_prop(canvas,feet+Vector2(0,4),P_BENCH,42.0)
		"planter":
			_prop(canvas,feet,P_SHRUB,44.0)
			_rect(canvas,feet,-12,-8,24,8,OUT)
			_rect(canvas,feet,-11,-7,22,6,WOOD)
		_:
			_carving(canvas,feet,_hash(cell,7)%2)

## A small carved wooden figure on a stump (owl or seated bear), original pixel shapes.
static func _carving(canvas:CanvasItem,feet:Vector2,variant:int)->void:
	canvas.draw_rect(Rect2(feet+Vector2(-14,-5),Vector2(28,8)),SHADOW)
	_rect(canvas,feet,-11,-9,22,9,OUT)
	_rect(canvas,feet,-10,-8,20,7,WOOD_DARK)
	_rect(canvas,feet,-10,-8,20,2,WOOD)
	if variant==0:
		# Owl.
		_rect(canvas,feet,-8,-34,16,26,OUT)
		_rect(canvas,feet,-7,-33,14,24,CAMPHOR)
		_rect(canvas,feet,-7,-33,3,3,OUT)
		_rect(canvas,feet,4,-33,3,3,OUT)
		_rect(canvas,feet,-5,-29,4,4,CAMPHOR_LIGHT)
		_rect(canvas,feet,1,-29,4,4,CAMPHOR_LIGHT)
		_rect(canvas,feet,-4,-28,2,2,OUT)
		_rect(canvas,feet,2,-28,2,2,OUT)
		_rect(canvas,feet,-1,-25,2,2,WOOD_DARK)
		for i in 3:_rect(canvas,feet,-5,-21+i*4,10,1,WOOD)
	else:
		# Seated bear.
		_rect(canvas,feet,-10,-30,20,22,OUT)
		_rect(canvas,feet,-9,-29,18,20,CAMPHOR)
		_rect(canvas,feet,-7,-38,14,10,OUT)
		_rect(canvas,feet,-6,-37,12,8,CAMPHOR_LIGHT)
		_rect(canvas,feet,-8,-40,4,4,OUT)
		_rect(canvas,feet,4,-40,4,4,OUT)
		_rect(canvas,feet,-3,-34,2,2,OUT)
		_rect(canvas,feet,2,-34,2,2,OUT)
		_rect(canvas,feet,-1,-31,3,2,WOOD_DARK)
		_rect(canvas,feet,-5,-22,10,8,CAMPHOR_LIGHT)

# ---------------------------------------------------------------- island map

static func tile_color(kind:String)->Color:
	return MAP_COLORS.get(kind,MAP_COLORS["grass"])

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
				var kind:=_kind(cell)
				if STREET_RULES.SITES.values().has(cell):kind="site"
				elif STREET_RULES.PROPS.has(cell):kind="prop"
				color=tile_color(kind)
			if col==0:
				run_color=color
				continue
			if color!=run_color:
				var left:=target.position.x+floorf(float(run_start)*sx)
				var right:=target.position.x+floorf(float(col)*sx)
				canvas.draw_rect(Rect2(left,top,maxf(1.0,right-left),maxf(1.0,bottom-top)),run_color)
				run_start=col
				run_color=color
