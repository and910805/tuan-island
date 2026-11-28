extends RefCounted
## Painter for 臺南・五條港小街 (Fucheng red-brick alley): display only, no collision, no World dependency.
##
## Every raster is an existing, already-shipped sheet (village-preview terrain/props, the tea-ceramics
## red-brick building sheet, the rounded wood table). The brick paving joints, paper sheets, tea set,
## small wooden stage, red lanterns, street lamps and canal edge are small original pixel shapes drawn
## in code. A missing raster degrades to flat colour; nothing throws.
##
## Contract (mirrors sanyi_workshop_art.gd):
##   ground(canvas,at,cell)                              one ground cell
##   draw_row(canvas,origin,y,from_x,to_x,elapsed)       everything standing on row y (elapsed 0.0 = reduced motion)
##   draw_map_ground(canvas,target)                      static colour picture of BOUNDS for the island map
##   tile_color(kind)->Color                             colour used by draw_map_ground
## Layout comes from res://scripts/fucheng_blessing_street.gd (tile(), BUILDINGS, SITES, PROPS, STATION).

const STREET_RULES=preload("res://scripts/fucheng_blessing_street.gd")
const BLESSING=preload("res://assets/fucheng/blessing.png")

const TERRAIN_PATH:="res://assets/village-preview/terrain.png"
const PROPS_PATH:="res://assets/village-preview/props.png"
const BUILDINGS_PATH:="res://assets/tea-ceramics/buildings.png"
const TABLE_PATH:="res://assets/ui-life/rounded-wood-table-wide.png"

const BOUNDS:Rect2i=STREET_RULES.BOUNDS
const STATION:Vector2i=STREET_RULES.STATION
const FESTIVAL_STRINGS:=[Vector2i(22,28),Vector2i(32,28),Vector2i(41,31)]
const FESTIVAL_PENNANTS:=[Color("de7759"),Color("edbc65"),Color("73987d"),Color("d78b91")]

# village-preview/terrain.png, 4x4 cells of 32px.
const T_GRASS:=0
const T_GRASS_LIGHT:=1
const T_CLAY:=4
const T_WATER:=8
const T_WATER_LIGHT:=9
const T_COBBLE:=11
const T_GRASS_FLECK:=12
const T_GRASS_DARK:=13
const T_DRY_CLAY:=14
# village-preview/props.png, 4x4 cells of 64px.
const P_OAK:=0
const P_FLOWERS:=4
const P_SHRUB:=5
const P_GRASS:=7
const P_STALL:=8
const P_BOARD:=9
const P_BENCH:=11
const P_BOAT:=13
const P_SIGN:=15
# tea-ceramics/buildings.png, 128px cells.
const B_SHOP:=0
const B_BRICK:=1

const OUT:=Color("3b2c14")
const SHADOW:=Color(0.10,0.07,0.05,0.22)
const BRICK:=Color("b4553e")
const BRICK_LIGHT:=Color("d37a5c")
const BRICK_JOINT:=Color(0.36,0.18,0.12,0.30)
const WOOD:=Color("8e5d3b")
const WOOD_LIGHT:=Color("c9955f")
const WOOD_DARK:=Color("5a3a24")
const LANTERN:=Color("c8402f")
const LANTERN_LIGHT:=Color("f3a45a")
const GOLD:=Color("e2b54a")
const PAPER:=Color("f4ead0")
const PAPER_COLORS:=[Color("eda1a6"),Color("8fc2a2"),Color("e8c35e"),Color("5d6fa8")]
const TEA_POT:=Color("e8e4d6")
const TEA_BLUE:=Color("4f6f9a")
const IRON:=Color("39413f")
const LAMP_GLOW:=Color("f6d58c")
const STONE_EDGE:=Color("8d8476")
const LANE_TINT:=Color(1.0,0.96,0.90)
const BRICK_TINT:=Color(1.0,0.72,0.62)
const ALLEY_TINT:=Color(0.92,0.66,0.58)
const GRASS_TINT:=Color(0.92,1.0,0.80)
const OUT_TINT:=Color(0.72,0.84,0.66)
const CANAL_TINT:=Color(0.82,0.94,0.96)
## Building sheet per footprint index (same order as STREET_RULES.BUILDINGS); mostly the red-brick shophouse.
const BUILDING_KINDS:=[B_BRICK,B_SHOP,B_BRICK,B_BRICK,B_SHOP,B_BRICK,B_BRICK]
## Shop-sign text strips (colour only, no lettering) per footprint.
const SIGN_COLORS:=[Color("7d2a22"),Color("2f4e3c"),Color("7d2a22"),Color("3a3f6a"),Color("7d2a22"),Color("2f4e3c"),Color("7d2a22")]
## Two small boats moored along the old harbour channel (cells on CANAL's top row).
const BOATS:=[Vector2i(29,38),Vector2i(43,38)]
const MAP_COLORS:={
	"out":Color("4f6e48"),"grass":Color("9fb864"),"lane":Color("bdb3a2"),
	"brick":Color("c9765c"),"alley":Color("a95a45"),"building":Color("7e3d2c"),
	"canal":Color("6f9fb0"),"site":Color("4a2a1c"),"prop":Color("5f7f45"),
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
		T_WATER,T_WATER_LIGHT:return Color("6fa8b8")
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
		"lane":
			var shade:=1.0-float(h%4)*0.025
			_tile(canvas,pos,T_COBBLE,Color(LANE_TINT.r*shade,LANE_TINT.g*shade,LANE_TINT.b*shade))
			_curb(canvas,pos,cell)
		"brick":
			_tile(canvas,pos,T_CLAY,BRICK_TINT)
			_brick_joints(canvas,pos,cell,false)
			_curb(canvas,pos,cell)
		"alley":
			_tile(canvas,pos,T_CLAY,ALLEY_TINT)
			_brick_joints(canvas,pos,cell,true)
		"canal":
			_tile(canvas,pos,T_WATER_LIGHT if h%3==0 else T_WATER,CANAL_TINT)
			# Stone coping where the channel meets the bank.
			if _kind(cell+Vector2i.UP)!="canal":
				canvas.draw_rect(Rect2(pos,Vector2(32,5)),STONE_EDGE)
				canvas.draw_rect(Rect2(pos+Vector2(0,5),Vector2(32,1)),Color(0.2,0.25,0.28,0.35))
		"building":
			_tile(canvas,pos,T_DRY_CLAY,Color(0.88,0.74,0.66))
		"out":
			_tile(canvas,pos,T_GRASS_DARK if h%3==0 else T_GRASS,OUT_TINT)
		_:
			var index:=T_GRASS
			match h%7:
				0,1:index=T_GRASS_LIGHT
				2:index=T_GRASS_FLECK
			_tile(canvas,pos,index,GRASS_TINT)

## Running-bond brick joints (the alley runs north-south, so its courses turn 90°).
static func _brick_joints(canvas:CanvasItem,at:Vector2,cell:Vector2i,vertical:bool)->void:
	for course in 4:
		var offset:=8.0 if (course+cell.y+cell.x)%2==0 else 0.0
		if vertical:
			canvas.draw_rect(Rect2(at+Vector2(float(course*8),0),Vector2(1,32)),BRICK_JOINT)
			for k in 3:canvas.draw_rect(Rect2(at+Vector2(float(course*8),offset+float(k*16)),Vector2(8,1)),BRICK_JOINT)
		else:
			canvas.draw_rect(Rect2(at+Vector2(0,float(course*8)),Vector2(32,1)),BRICK_JOINT)
			for k in 3:canvas.draw_rect(Rect2(at+Vector2(offset+float(k*16),float(course*8)),Vector2(1,8)),BRICK_JOINT)

## A thin stone kerb where paving meets grass, so the safe paved route reads at a glance.
static func _curb(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	for side in 4:
		var dir:Vector2i=[Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT][side]
		var other:=_kind(p+dir)
		if other in ["lane","brick","alley","building","canal"]:continue
		var strip:Rect2
		match side:
			0:strip=Rect2(at,Vector2(32,3))
			1:strip=Rect2(at+Vector2(29,0),Vector2(3,32))
			2:strip=Rect2(at+Vector2(0,29),Vector2(32,3))
			_:strip=Rect2(at,Vector2(3,32))
		canvas.draw_rect(strip,STONE_EDGE)

# ---------------------------------------------------------------- standing scenery

static func draw_row(canvas:CanvasItem,origin:Vector2,y:int,from_x:int,to_x:int,elapsed:float=0.0,festival:Dictionary={})->void:
	var base:=origin.round()
	for x in range(from_x-2,to_x+2):
		_decor(canvas,base+Vector2(x,y)*32.0,Vector2i(x,y))
	for boat:Vector2i in BOATS:
		if boat.y==y and boat.x>=from_x-3 and boat.x<=to_x+3:
			var bob:=roundf(sin(elapsed*1.2+float(boat.x))*1.0) if elapsed>0.0 else 0.0
			_prop(canvas,base+Vector2(boat.x*32+16,boat.y*32+40+bob),P_BOAT,56.0,Color(1.0,0.95,0.9))
	for index in STREET_RULES.BUILDINGS.size():
		var footprint:Rect2i=STREET_RULES.BUILDINGS[index]
		if footprint.end.y-1!=y or footprint.end.x<from_x-2 or footprint.position.x>to_x+2:continue
		_building(canvas,base,footprint,int(BUILDING_KINDS[index%BUILDING_KINDS.size()]),index,elapsed)
	for cell:Vector2i in STREET_RULES.PROPS:
		if cell.y!=y or cell.x<from_x-3 or cell.x>to_x+3:continue
		_street_prop(canvas,base+Vector2(cell.x*32+16,cell.y*32+30),str(STREET_RULES.PROPS[cell]),elapsed)
	if STATION.y==y and STATION.x>=from_x-2 and STATION.x<=to_x+2:
		_station(canvas,base+Vector2(STATION.x*32+16,STATION.y*32+30))
	if festival.get("phase","")=="open":
		for cell:Vector2i in FESTIVAL_STRINGS:
			if cell.y==y and cell.x>=from_x-5 and cell.x<=to_x:
				_festival_string(canvas,base+Vector2(cell*32)+Vector2(0,8),elapsed)
	for site:String in STREET_RULES.SITE_ORDER:
		var cell:Vector2i=STREET_RULES.SITES[site]
		if cell.y!=y or cell.x<from_x-3 or cell.x>to_x+3:continue
		var feet:=base+Vector2(cell.x*32+16,cell.y*32+30)
		match site:
			"guide":_guide(canvas,feet)
			"paper":
				_paper_stall(canvas,feet,elapsed)
				if festival.get("phase","")=="open":
					for i in mini(4,int(festival.get("papers",0))):
						canvas.draw_texture_rect(BLESSING,Rect2(feet+Vector2(-19+11*i,-20),Vector2(13,13)),false)
			"tea":_tea_stall(canvas,feet,elapsed)
			"stage":_stage(canvas,feet,elapsed,bool(festival.get("show",false)))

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
		if roll<30:
			canvas.draw_rect(Rect2(feet+Vector2(-16,-6),Vector2(32,8)),SHADOW)
			_prop(canvas,feet+Vector2(float((h>>14)%9)-4.0,2),P_OAK,float(80+(h>>12)%20),Color(0.9,1.0,0.86))
		return
	if roll<12:_prop(canvas,feet+Vector2(float((h>>10)%11)-5.0,0),P_GRASS,24.0+float((h>>16)%8),Color(1.0,0.96,0.82))
	elif roll<16:
		# A few fallen bougainvillea petals against the brick walls.
		for i in 3:
			var s:=_hash(p,60+i)
			canvas.draw_rect(Rect2(at+Vector2(float(6+s%20),float(10+(s>>6)%16)),Vector2(2,2)),[Color("e46f9a"),Color("f2d36b"),Color("ffffff")][i])

## One building per footprint, bottom on the footprint's south edge, centred, scaled to the footprint width.
static func _building(canvas:CanvasItem,base:Vector2,footprint:Rect2i,kind:int,index:int,elapsed:float)->void:
	var span:=float(footprint.size.x*32)
	var feet:=base+Vector2(float(footprint.position.x*32)+span*0.5,float(footprint.end.y*32)-2.0)
	canvas.draw_rect(Rect2(feet+Vector2(-span*0.5+8.0,-8),Vector2(span-16.0,10)),SHADOW)
	var texture:=_tex(BUILDINGS_PATH)
	if texture!=null:
		# The green-roof shop is warmed toward brick so the whole row reads as one red-brick street.
		var tint:=Color(1.0,0.86,0.8) if kind==B_SHOP else Color.WHITE
		canvas.draw_texture_rect_region(texture,Rect2((feet+Vector2(-span*0.5,-span+6.0)).round(),Vector2(span,span)),Rect2(128*kind,0,128,128),tint)
	else:
		canvas.draw_rect(Rect2(feet+Vector2(-span*0.5,-float(footprint.size.y*32)),Vector2(span,float(footprint.size.y*32))),BRICK)
	# Lane-facing (north row) shophouses get a sign strip and paired red lanterns under the eaves.
	if footprint.position.y<STREET_RULES.LANE.position.y:
		_signboard(canvas,feet+Vector2(0,-span*0.42),SIGN_COLORS[index%SIGN_COLORS.size()])
		for side:float in [-1.0,1.0]:
			_lantern(canvas,feet+Vector2(side*(span*0.5-18.0),-span*0.34),elapsed,index)

static func _signboard(canvas:CanvasItem,at:Vector2,color:Color)->void:
	_rect(canvas,at,-21,-11,42,16,OUT)
	_rect(canvas,at,-20,-10,40,14,color)
	_rect(canvas,at,-20,-10,40,1,color.lightened(0.3))
	# Three gold "characters" as blocks (no real lettering).
	for i in 3:_rect(canvas,at,-14+i*11,-7,6,8,GOLD)

static func _lantern(canvas:CanvasItem,at:Vector2,elapsed:float,salt:int)->void:
	var sway:=int(roundf(sin(elapsed*1.6+float(salt)))) if elapsed>0.0 else 0
	_rect(canvas,at,0,-6,1,6,OUT)
	_rect(canvas,at,-4+sway,0,9,11,OUT)
	_rect(canvas,at,-3+sway,1,7,9,LANTERN)
	_rect(canvas,at,-3+sway,1,7,1,LANTERN_LIGHT)
	_rect(canvas,at,-1+sway,4,3,3,LANTERN_LIGHT)
	_rect(canvas,at,0+sway,11,1,3,GOLD)

static func _festival_string(canvas:CanvasItem,feet:Vector2,elapsed:float)->void:
	# Cloth pennants hang between two wooden poles on the edge of the street.
	var cable:=PackedVector2Array()
	for i in 9:
		cable.append(feet+Vector2(i*14,-54+mini(i,8-i)*2))
	canvas.draw_polyline(cable,OUT,2.0)
	for x in [0,112]:
		_rect(canvas,feet,x-2,-56,4,58,OUT)
		_rect(canvas,feet,x-1,-55,2,55,WOOD_LIGHT)
		_rect(canvas,feet,x-3,-55,6,3,GOLD)
	for i in range(1,8):
		var at:=cable[i]
		if i%3==0:
			_lantern(canvas,at+Vector2(0,6),elapsed,i)
			continue
		var sway:=roundf(sin(elapsed*1.3+i)) if elapsed>0.0 else 0.0
		var points:=PackedVector2Array([at+Vector2(-4,0),at+Vector2(5,1),at+Vector2(sway,9)])
		canvas.draw_colored_polygon(points,FESTIVAL_PENNANTS[i%FESTIVAL_PENNANTS.size()])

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
	# Pinned alley plan: a cream sheet, a grey lane line and four red dots (guide, paper, tea, stage).
	_rect(canvas,feet,-11,-36,22,12,PAPER)
	_rect(canvas,feet,-10,-31,20,2,Color("9a9286"))
	for i in 4:_rect(canvas,feet,-9+i*5,-34,2,2,LANTERN)

## 紙藝攤: the shipped market-stall sprite with stacks of coloured paper and a few folded charms hanging.
static func _paper_stall(canvas:CanvasItem,feet:Vector2,elapsed:float)->void:
	canvas.draw_rect(Rect2(feet+Vector2(-26,-6),Vector2(52,10)),SHADOW)
	_prop(canvas,feet,P_STALL,60.0,Color(1.0,0.9,0.86))
	for i in PAPER_COLORS.size():
		var x:=-18.0+float(i)*9.0
		_rect(canvas,feet,x,-21,8,5,OUT)
		_rect(canvas,feet,x+1,-20,6,3,PAPER_COLORS[i])
	# Folded charms on a string under the awning.
	_rect(canvas,feet,-20,-40,40,1,OUT)
	for i in 4:
		var swing:=int(roundf(sin(elapsed*1.5+float(i)*1.3))) if elapsed>0.0 else 0
		var at:=feet+Vector2(-16.0+float(i)*10.0+float(swing),-39)
		_rect(canvas,at,0,0,1,3,OUT)
		_rect(canvas,at,-2,3,5,5,PAPER_COLORS[i])
		_rect(canvas,at,0,4,1,3,PAPER)

## 街角茶攤: the shipped wood table under a small cloth awning, a teapot and three cups.
static func _tea_stall(canvas:CanvasItem,feet:Vector2,elapsed:float)->void:
	canvas.draw_rect(Rect2(feet+Vector2(-28,-6),Vector2(56,10)),SHADOW)
	# Awning on two posts.
	for side:float in [-1.0,1.0]:
		_rect(canvas,feet,side*24.0-1.0,-50,3,50,OUT)
		_rect(canvas,feet,side*24.0,-49,1,49,WOOD)
	_rect(canvas,feet,-28,-54,56,8,OUT)
	for i in 7:_rect(canvas,feet,-27+i*8,-53,8,6,PAPER if i%2==0 else Color("6f8f6a"))
	var table:=_tex(TABLE_PATH)
	if table!=null:canvas.draw_texture_rect(table,Rect2((feet+Vector2(-24,-27)).round(),Vector2(48,27)),false)
	else:_rect(canvas,feet,-24,-18,48,12,WOOD)
	# Teapot.
	_rect(canvas,feet,-15,-34,14,11,OUT)
	_rect(canvas,feet,-14,-33,12,9,TEA_POT)
	_rect(canvas,feet,-12,-30,8,2,TEA_BLUE)
	_rect(canvas,feet,-2,-31,4,2,OUT)
	_rect(canvas,feet,-10,-36,4,2,OUT)
	# Cups with a wisp of steam.
	for i in 3:
		var x:=4.0+float(i)*6.0
		_rect(canvas,feet,x,-28,5,5,OUT)
		_rect(canvas,feet,x+1,-27,3,3,TEA_POT)
	var rise:=fposmod(elapsed*0.8,1.0) if elapsed>0.0 else 0.5
	_rect(canvas,feet,-8,-40-rise*6.0,1,3,Color(1,1,1,0.6*(1.0-rise)))
	_rect(canvas,feet,-6,-43-rise*6.0,1,3,Color(1,1,1,0.5*(1.0-rise)))

## 巷口小舞台: a low plank platform, a gathered red curtain to one side and two lanterns.
static func _stage(canvas:CanvasItem,feet:Vector2,elapsed:float,show:bool)->void:
	canvas.draw_rect(Rect2(feet+Vector2(-34,-6),Vector2(68,10)),SHADOW)
	# Back frame.
	for side:float in [-1.0,1.0]:
		_rect(canvas,feet,side*30.0-2.0,-56,4,48,OUT)
		_rect(canvas,feet,side*30.0-1.0,-55,2,47,WOOD_DARK)
	_rect(canvas,feet,-33,-60,66,6,OUT)
	_rect(canvas,feet,-32,-59,64,4,LANTERN)
	_rect(canvas,feet,-32,-59,64,1,LANTERN_LIGHT)
	# Curtain gathered to the left, plain back cloth behind.
	_rect(canvas,feet,-28,-54,56,40,Color("ffdda1") if show else Color("e9dcc0"))
	if show:
		for i in 3:
			canvas.draw_texture_rect(BLESSING,Rect2(feet+Vector2(-12+14*i,-49+3*absi(i-1)),Vector2(15,15)),false)
	_rect(canvas,feet,-28,-54,12,40,Color("a53a2c"))
	for i in 3:_rect(canvas,feet,-26+i*4,-54,1,40,Color("7e2a20"))
	# Platform deck.
	_rect(canvas,feet,-34,-16,68,14,OUT)
	_rect(canvas,feet,-33,-15,66,12,WOOD)
	for i in 4:_rect(canvas,feet,-33,-15+i*3,66,1,WOOD_LIGHT if i==0 else WOOD_DARK)
	for side:float in [-1.0,1.0]:
		_lantern(canvas,feet+Vector2(side*30.0,-54),elapsed,int(side+3.0))

static func _street_prop(canvas:CanvasItem,feet:Vector2,kind:String,elapsed:float)->void:
	match kind:
		"tree":
			canvas.draw_rect(Rect2(feet+Vector2(-20,-6),Vector2(40,9)),SHADOW)
			_prop(canvas,feet,P_OAK,96.0)
		"bench":
			_prop(canvas,feet+Vector2(0,4),P_BENCH,42.0)
		"planter":
			# Brick planter box with flowers.
			_prop(canvas,feet+Vector2(0,-6),P_FLOWERS,40.0)
			_rect(canvas,feet,-13,-10,26,10,OUT)
			_rect(canvas,feet,-12,-9,24,8,BRICK)
			_rect(canvas,feet,-12,-9,24,1,BRICK_LIGHT)
			for i in 3:_rect(canvas,feet,-12+i*8,-5,1,4,BRICK_JOINT)
		_:
			_lamp(canvas,feet,elapsed)

## Old iron street lamp (original pixel shape); the glass glows softly at dusk via elapsed shimmer only.
static func _lamp(canvas:CanvasItem,feet:Vector2,elapsed:float)->void:
	canvas.draw_rect(Rect2(feet+Vector2(-8,-4),Vector2(16,6)),SHADOW)
	_rect(canvas,feet,-4,-6,8,6,OUT)
	_rect(canvas,feet,-1,-56,3,52,IRON)
	_rect(canvas,feet,-7,-66,15,11,OUT)
	var glow:=0.85+0.15*sin(elapsed*2.0) if elapsed>0.0 else 1.0
	_rect(canvas,feet,-6,-65,13,9,LAMP_GLOW*Color(glow,glow,glow,1.0))
	_rect(canvas,feet,-8,-68,17,3,IRON)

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
