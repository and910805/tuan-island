extends RefCounted
## Prop painter for the 32px 新北・平溪 old-street district (display only, no collision, no animation).
## Terrain (hill, grass, path, rail, plaza, river, cliff) is Codex's first pass; this file only draws what
## stands on top of it, once per row in y order, so WorldView calls it after the terrain pass.
## Pure drawing: no draw_set_transform, everything follows the WorldView zoom/camera.
##
## Contract:
##   draw_row(canvas,origin,y,from_x,to_x)  everything whose feet are on row y, cells x in [from_x,to_x)
##   picture(site)->Texture2D               144x112 cached vignette for "station"/"paper"/"square"/"lookout"
##
## Look: hand-shaped moss-green tiled roofs (station + paper shop + lookout canopy), brick paper shop with
## hanging paper sheets and standing lit lanterns, a stone riverside balcony with a balustrade, a railway
## row (y18) fenced off from foot traffic. Roofs/brick/balustrade are authored with rects and polygons;
## benches, signposts, crates, trees and the picture backdrop reuse repo rasters (props, terrain, buildings).
## A missing raster simply draws nothing, the authored shapes still show.

const TERRAIN_PATH:="res://assets/village-preview/terrain.png"
const PROPS_PATH:="res://assets/village-preview/props.png"
const BUILDINGS_PATH:="res://assets/tea-ceramics/buildings.png"
const Street:=preload("res://scripts/pingxi_street.gd")

# Fixed footprints (cells) and visit-site cells, from the Pingxi layout contract.
const STATION:Rect2i=Street.FOOTPRINTS.station
const PAPER:Rect2i=Street.FOOTPRINTS.paper
const SQUARE:Rect2i=Street.FOOTPRINTS.square
const LOOKOUT:Rect2i=Street.FOOTPRINTS.lookout
const SITE_CELLS:=Street.SITES
const SITE_IDS:=["station","paper","square","lookout"]

const RAIL_Y:=Street.RAIL_Y
const RAIL_X0:=Street.RAIL_X0
const RAIL_X1:=Street.RAIL_X1
const RAIL_GATE:=Vector2i(19,25)   # fence is left open in front of the station platform
const TREE_ROWS:=Vector2i(8,16)    # scenery trees only on these (hill) rows, never near a footprint

# village-preview/terrain.png 4x4 of 32px
const T_GRASS:=0
const T_GRASS_DARK:=13
const T_CLAY:=4
const T_WATER:=8
const T_COBBLE:=11
# village-preview/props.png 4x4 of 64px
const P_OAK:=0
const P_PINE:=1
const P_BIRCH:=2
const P_AUTUMN:=3
const P_HYDRANGEA:=4
const P_SHRUB:=5
const P_ROCK:=6
const P_GRASS:=7
const P_BOARD:=9
const P_CRATES:=10
const P_BENCH:=11
const P_SIGN:=15

const SHADOW:=Color(0.10,0.07,0.05,0.26)
const MOSS:=Color("5e7d4b")
const MOSS_DARK:=Color("3f5a38")
const MOSS_LIGHT:=Color("86a560")
const MOSS_YELLOW:=Color("b0bd6c")
const RIDGE:=Color("77826a")
const WOOD:=Color("6a4a32")
const WOOD_DARK:=Color("46301f")
const WOOD_LIGHT:=Color("93693f")
const PLASTER:=Color("dccdaa")
const STONE:=Color("9a9382")
const STONE_LIGHT:=Color("cfc7b4")
const STONE_DARK:=Color("6f695a")
const BRICK:=Color("a95a3e")
const MORTAR:=Color("6a3a2c")
const PAPER_CREAM:=Color("f3ead0")
const LANTERN_RED:=Color("d4502e")
const LANTERN_GLOW:=Color("ffc766")

const PICTURE_SIZE:=Vector2i(144,112)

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

## Village prop (64px frame) scaled to `size`, bottom-centre on `feet`.
static func _prop(canvas:CanvasItem,feet:Vector2,index:int,size:float=64.0,tint:=Color.WHITE)->void:
	var texture:=_tex(PROPS_PATH)
	if texture==null:return
	var pos:=(feet-Vector2(size*0.5,size-3.0)).round()
	canvas.draw_texture_rect_region(texture,Rect2(pos,Vector2(size,size)),Rect2((index%4)*64,(index>>2)*64,64,64),tint)

# ---------------------------------------------------------------- authored pieces

static func _r(canvas:CanvasItem,x:float,y:float,w:float,h:float,color:Color)->void:
	canvas.draw_rect(Rect2(x,y,w,h),color)

## Hip roof of moss-green clay tiles: trapezoid, staggered tile courses, mossy patches, ridge cap, scalloped eave.
## `tl` is the footprint top-left, top/bot are local y, inset is how far the ridge is pulled in on each side.
static func _roof(canvas:CanvasItem,tl:Vector2,x0:float,w:float,top:float,bot:float,inset:float,salt:int,tone:=Color.WHITE)->void:
	var l:=tl.x+x0
	var r:=l+w
	var y0:=tl.y+top
	var y1:=tl.y+bot
	var base:=MOSS*tone
	var dark:=MOSS_DARK*tone
	_r(canvas,l+3.0,y1,w-6.0,6.0,SHADOW)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(l+inset,y0),Vector2(r-inset,y0),Vector2(r,y1),Vector2(l,y1)]),base)
	var row:=0
	var yy:=y0+5.0
	while yy<y1-1.0:
		var t:=(yy-y0)/(y1-y0)
		var xl:=l+inset*(1.0-t)
		var xr:=r-inset*(1.0-t)
		canvas.draw_line(Vector2(xl,yy),Vector2(xr,yy),dark,1.0)
		canvas.draw_line(Vector2(xl+1.0,yy-4.0),Vector2(xr-1.0,yy-4.0),Color(MOSS_LIGHT.r,MOSS_LIGHT.g,MOSS_LIGHT.b,0.22),1.0)
		var xx:=xl+float(row%2)*3.5+3.0
		while xx<xr-1.0:
			_r(canvas,xx,yy-5.0,1.0,5.0,Color(dark.r,dark.g,dark.b,0.55))
			xx+=7.0
		row+=1
		yy+=5.0
	# mossy blotches, hashed so each roof reads differently
	for k in 9:
		var h:=_hash(Vector2i(k,salt),71)
		var t2:=0.12+float(h%80)/100.0
		var py:=y0+(y1-y0)*t2
		var span:=w-2.0*inset*(1.0-t2)
		var px:=l+inset*(1.0-t2)+float((h>>5)%100)/100.0*(span-8.0)
		_r(canvas,px,py,float(3+h%5),2.0,Color(MOSS_YELLOW.r,MOSS_YELLOW.g,MOSS_YELLOW.b,0.62))
		_r(canvas,px+1.0,py+2.0,float(2+h%3),1.0,Color(MOSS_LIGHT.r,MOSS_LIGHT.g,MOSS_LIGHT.b,0.55))
	# hip edges, ridge cap, eave
	canvas.draw_line(Vector2(l+inset,y0),Vector2(l,y1),dark.darkened(0.25),2.0)
	canvas.draw_line(Vector2(r-inset,y0),Vector2(r,y1),dark.darkened(0.25),2.0)
	_r(canvas,l+inset-3.0,y0-3.0,w-2.0*inset+6.0,5.0,RIDGE)
	_r(canvas,l+inset-3.0,y0-3.0,w-2.0*inset+6.0,1.0,Color(1,1,1,0.28))
	_r(canvas,l+inset-3.0,y0+2.0,w-2.0*inset+6.0,1.0,Color(0,0,0,0.30))
	_r(canvas,l-3.0,y1-2.0,w+6.0,4.0,dark.darkened(0.2))
	var sx:=l-3.0
	while sx<r+3.0:
		_r(canvas,sx,y1+2.0,5.0,2.0,dark)
		sx+=6.0

## Old red brick wall with mortar joints, staggered courses and per-brick shade.
static func _bricks(canvas:CanvasItem,rect:Rect2,salt:int)->void:
	canvas.draw_rect(rect,MORTAR)
	var rows:=int(rect.size.y/6.0)
	for row in rows:
		var y:=rect.position.y+float(row)*6.0
		var off:=-float(row%2)*6.0
		var bx:=off
		while bx<rect.size.x:
			var xs:=maxf(rect.position.x+bx,rect.position.x)
			var xe:=minf(rect.position.x+bx+12.0,rect.end.x)
			if xe-xs>1.0:
				var h:=_hash(Vector2i(row,int(bx)),salt)
				var shade:=0.90+float(h%20)/100.0
				_r(canvas,xs,y,xe-xs-1.0,5.0,Color(BRICK.r*shade,BRICK.g*shade,BRICK.b*shade))
				if h%7==0:_r(canvas,xs+1.0,y+1.0,3.0,1.0,Color(1,0.8,0.6,0.25))
			bx+=12.0

## Standing lit lantern: stone foot, wooden pole, red paper lantern with a soft warm halo.
static func _lantern(canvas:CanvasItem,foot:Vector2,height:float=30.0)->void:
	_r(canvas,foot.x-6.0,foot.y-4.0,12.0,4.0,STONE)
	_r(canvas,foot.x-6.0,foot.y-4.0,12.0,1.0,STONE_LIGHT)
	_r(canvas,foot.x-1.0,foot.y-height,2.0,height-4.0,WOOD)
	var c:=Vector2(foot.x,foot.y-height-3.0)
	canvas.draw_circle(c,21.0,Color(1.0,0.72,0.30,0.09))
	canvas.draw_circle(c,14.0,Color(1.0,0.74,0.32,0.15))
	_r(canvas,c.x-7.0,c.y-10.0,14.0,3.0,WOOD_DARK)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(c.x-5,c.y-7),Vector2(c.x+5,c.y-7),Vector2(c.x+6,c.y),Vector2(c.x+5,c.y+7),Vector2(c.x-5,c.y+7),Vector2(c.x-6,c.y)]),LANTERN_RED)
	_r(canvas,c.x-3.0,c.y-5.0,6.0,10.0,LANTERN_GLOW)
	_r(canvas,c.x-1.0,c.y-5.0,2.0,10.0,Color(1.0,0.95,0.7))
	_r(canvas,c.x-4.0,c.y+7.0,8.0,2.0,WOOD_DARK)
	_r(canvas,c.x-0.5,c.y+9.0,1.0,4.0,LANTERN_RED)

## Small hanging lantern (from a beam/eave) at `top` (the hook).
static func _hanging_lantern(canvas:CanvasItem,top:Vector2)->void:
	_r(canvas,top.x-0.5,top.y,1.0,5.0,WOOD_DARK)
	var c:=top+Vector2(0,11)
	canvas.draw_circle(c,11.0,Color(1.0,0.74,0.32,0.14))
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(c.x-4,c.y-6),Vector2(c.x+4,c.y-6),Vector2(c.x+5,c.y),Vector2(c.x+4,c.y+6),Vector2(c.x-4,c.y+6),Vector2(c.x-5,c.y)]),LANTERN_RED)
	_r(canvas,c.x-2.0,c.y-4.0,4.0,8.0,LANTERN_GLOW)

static func _window(canvas:CanvasItem,x:float,y:float,w:float,h:float,lit:bool)->void:
	_r(canvas,x-2.0,y-2.0,w+4.0,h+4.0,WOOD_DARK)
	_r(canvas,x,y,w,h,Color("f0c070") if lit else Color("9fc4c4"))
	if lit:_r(canvas,x+2.0,y+2.0,w-4.0,h-4.0,Color("ffe2a0"))
	_r(canvas,x+w*0.5-0.5,y,1.0,h,WOOD_DARK)
	_r(canvas,x,y+h*0.5-0.5,w,1.0,WOOD_DARK)
	_r(canvas,x-3.0,y+h+2.0,w+6.0,2.0,STONE_LIGHT)

static func _moss_drip(canvas:CanvasItem,x:float,y:float,w:float,salt:int)->void:
	var xx:=x
	while xx<x+w:
		var h:=_hash(Vector2i(int(xx),salt),19)
		if h%3!=0:_r(canvas,xx,y,3.0,float(2+h%4),Color(MOSS.r,MOSS.g,MOSS.b,0.85))
		xx+=3.0

# ---------------------------------------------------------------- structures

static func _station(canvas:CanvasItem,origin:Vector2)->void:
	var tl:=origin+Vector2(STATION.position)*32.0
	_r(canvas,tl.x+6.0,tl.y+110.0,212.0,16.0,SHADOW)
	# wall: plaster between timber posts on a stone plinth
	_r(canvas,tl.x+14.0,tl.y+44.0,196.0,68.0,PLASTER)
	_r(canvas,tl.x+14.0,tl.y+44.0,196.0,6.0,Color(0,0,0,0.12))
	for i in 44:
		var wear:=_hash(Vector2i(i,5),29)
		var dust:=Color("a89c74") if wear%3==0 else Color("ddd7b3")
		_r(canvas,tl.x+16.0+float(wear%190),tl.y+51.0+float((wear>>5)%46),float(1+wear%4),1.0,dust)
	for px in [14.0,54.0,92.0,130.0,170.0,206.0]:
		_r(canvas,tl.x+px,tl.y+44.0,4.0,68.0,WOOD)
		_r(canvas,tl.x+px,tl.y+44.0,1.0,68.0,WOOD_LIGHT)
	_r(canvas,tl.x+14.0,tl.y+98.0,196.0,14.0,STONE)
	_r(canvas,tl.x+14.0,tl.y+98.0,196.0,2.0,STONE_LIGHT)
	for jx in range(18,210,22):
		_r(canvas,tl.x+float(jx),tl.y+100.0,1.0,12.0,STONE_DARK)
	_window(canvas,tl.x+24.0,tl.y+58.0,24.0,24.0,false)
	_window(canvas,tl.x+62.0,tl.y+58.0,24.0,24.0,true)
	_window(canvas,tl.x+142.0,tl.y+58.0,24.0,24.0,true)
	_window(canvas,tl.x+180.0,tl.y+58.0,24.0,24.0,false)
	# entrance: arched door with warm light
	_r(canvas,tl.x+97.0,tl.y+62.0,30.0,50.0,WOOD_DARK)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(tl.x+97,tl.y+66),Vector2(tl.x+105,tl.y+58),Vector2(tl.x+119,tl.y+58),Vector2(tl.x+127,tl.y+66)]),WOOD_DARK)
	_r(canvas,tl.x+101.0,tl.y+66.0,22.0,46.0,Color("f0bf6c"))
	_r(canvas,tl.x+111.0,tl.y+66.0,2.0,46.0,WOOD_DARK)
	_r(canvas,tl.x+101.0,tl.y+84.0,22.0,2.0,WOOD_DARK)
	_r(canvas,tl.x+93.0,tl.y+110.0,38.0,3.0,STONE_LIGHT)
	_moss_drip(canvas,tl.x+14.0,tl.y+96.0,196.0,5)
	_roof(canvas,tl,0.0,224.0,-4.0,50.0,44.0,1)
	# front gable over the entrance with a round vent
	_roof(canvas,tl,70.0,84.0,-26.0,22.0,24.0,2,Color(1.03,1.0,0.96))
	_r(canvas,tl.x+104.0,tl.y-6.0,16.0,10.0,WOOD_DARK)
	canvas.draw_circle(tl+Vector2(112,-1),4.0,Color("f0d79a"))
	# hanging name board (carved dots, no text dependence) + lanterns on the eave
	_r(canvas,tl.x+78.0,tl.y+50.0,68.0,14.0,WOOD_DARK)
	_r(canvas,tl.x+80.0,tl.y+52.0,64.0,10.0,Color("efdfb0"))
	for k in 5:
		_r(canvas,tl.x+86.0+float(k)*10.0,tl.y+55.0,6.0,4.0,WOOD)
	_hanging_lantern(canvas,tl+Vector2(66,50))
	_hanging_lantern(canvas,tl+Vector2(158,50))
	# platform furniture
	_prop(canvas,tl+Vector2(30,124),P_BENCH,44.0)
	_prop(canvas,tl+Vector2(196,124),P_CRATES,38.0,Color(0.96,0.92,0.86))
	_prop(canvas,tl+Vector2(4,122),P_SHRUB,34.0,Color(0.88,0.96,0.80))
	_prop(canvas,tl+Vector2(218,124),P_HYDRANGEA,34.0)

static func _paper_shop(canvas:CanvasItem,origin:Vector2)->void:
	var tl:=origin+Vector2(PAPER.position)*32.0
	_r(canvas,tl.x+4.0,tl.y+110.0,184.0,16.0,SHADOW)
	_bricks(canvas,Rect2(tl.x+10.0,tl.y+40.0,172.0,76.0),3)
	_r(canvas,tl.x+10.0,tl.y+104.0,172.0,12.0,STONE_DARK)
	_r(canvas,tl.x+10.0,tl.y+104.0,172.0,2.0,STONE)
	# corner quoins in lighter stone
	for qy in range(44,100,12):
		_r(canvas,tl.x+10.0,tl.y+float(qy),8.0,6.0,STONE_LIGHT)
		_r(canvas,tl.x+174.0,tl.y+float(qy+6),8.0,6.0,STONE_LIGHT)
	# doorway on the left, warm paper-lit interior
	_r(canvas,tl.x+26.0,tl.y+60.0,38.0,56.0,WOOD_DARK)
	_r(canvas,tl.x+30.0,tl.y+64.0,30.0,52.0,Color("f0bd68"))
	for sy in [74.0,88.0,102.0]:
		_r(canvas,tl.x+30.0,tl.y+sy,30.0,2.0,WOOD)
	for k in 4:
		_r(canvas,tl.x+33.0+float(k)*7.0,tl.y+67.0,5.0,7.0,PAPER_CREAM)
		_r(canvas,tl.x+34.0+float(k)*7.0,tl.y+80.0,6.0,8.0,Color("e6d9b4"))
	# shop window with hanging paper sheets on a line
	_r(canvas,tl.x+78.0,tl.y+56.0,76.0,44.0,WOOD_DARK)
	_r(canvas,tl.x+81.0,tl.y+59.0,70.0,38.0,Color("f3c97a"))
	_r(canvas,tl.x+81.0,tl.y+62.0,70.0,1.0,WOOD)
	for k in 7:
		var sheet_h:=20.0+float(_hash(Vector2i(k,1),9)%12)
		var sx:=tl.x+84.0+float(k)*9.5
		_r(canvas,sx,tl.y+63.0,7.0,sheet_h,PAPER_CREAM)
		_r(canvas,sx+5.0,tl.y+63.0,2.0,sheet_h,Color(0.75,0.62,0.42,0.28))
		_r(canvas,sx,tl.y+63.0,7.0,1.0,WOOD)
	_r(canvas,tl.x+74.0,tl.y+100.0,84.0,4.0,STONE_LIGHT)
	# striped cloth awning over window and door (scalloped lower edge)
	for k in 14:
		var ax:=tl.x+22.0+float(k)*10.0
		var col:=LANTERN_RED if k%2==0 else PAPER_CREAM
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(ax,tl.y+46),Vector2(ax+10,tl.y+46),Vector2(ax+10,tl.y+57),Vector2(ax+5,tl.y+61),Vector2(ax,tl.y+57)]),col)
	_r(canvas,tl.x+22.0,tl.y+44.0,140.0,3.0,WOOD_DARK)
	_moss_drip(canvas,tl.x+10.0,tl.y+101.0,172.0,8)
	_roof(canvas,tl,0.0,192.0,-10.0,44.0,54.0,3,Color(1.06,1.0,0.88))
	# vertical hanging shop board on the right gable end
	_r(canvas,tl.x+168.0,tl.y+50.0,2.0,12.0,WOOD_DARK)
	_r(canvas,tl.x+162.0,tl.y+60.0,14.0,30.0,WOOD_DARK)
	_r(canvas,tl.x+164.0,tl.y+62.0,10.0,26.0,PAPER_CREAM)
	for k in 3:
		_r(canvas,tl.x+167.0,tl.y+66.0+float(k)*7.0,4.0,4.0,LANTERN_RED)
	# stock, noticeboard and standing lit lanterns along the shopfront
	_prop(canvas,tl+Vector2(172,124),P_CRATES,36.0,Color(1.0,0.96,0.88))
	for k in 3:
		_r(canvas,tl.x+142.0,tl.y+114.0-float(k)*4.0,20.0,4.0,PAPER_CREAM if k%2==0 else Color("e2d4ac"))
	_prop(canvas,tl+Vector2(70,124),P_BOARD,40.0)
	_lantern(canvas,tl+Vector2(-2,126),32.0)
	_lantern(canvas,tl+Vector2(98,128),30.0)
	_lantern(canvas,tl+Vector2(194,126),32.0)

static func _square_balcony(canvas:CanvasItem,origin:Vector2)->void:
	var tl:=origin+Vector2(SQUARE.position)*32.0
	var w:=float(SQUARE.size.x)*32.0
	_prop(canvas,tl+Vector2(w*0.5,38),P_BENCH,48.0)
	_prop(canvas,tl+Vector2(22,32),P_SHRUB,30.0,Color(0.9,0.98,0.84))
	# stone face dropping to the river
	_r(canvas,tl.x,tl.y+54.0,w,10.0,STONE_DARK)
	for k in 8:
		_r(canvas,tl.x+float(k)*16.0+float(_hash(Vector2i(k,2),4)%6),tl.y+55.0,1.0,8.0,Color(0.15,0.12,0.09,0.4))
	_r(canvas,tl.x,tl.y+58.0,w,1.0,Color(0.15,0.12,0.09,0.35))
	_moss_drip(canvas,tl.x,tl.y+54.0,w,11)
	# balustrade: coping, turned balusters, plinth rail
	_r(canvas,tl.x,tl.y+34.0,w,5.0,STONE_LIGHT)
	_r(canvas,tl.x,tl.y+34.0,w,1.0,Color(1,1,1,0.35))
	_r(canvas,tl.x,tl.y+38.0,w,1.0,Color(0,0,0,0.22))
	var bx:=4.0
	while bx<w-4.0:
		_r(canvas,tl.x+bx,tl.y+39.0,4.0,14.0,Color("b8b09c"))
		_r(canvas,tl.x+bx-1.0,tl.y+44.0,6.0,3.0,Color("c8c0ac"))
		_r(canvas,tl.x+bx+3.0,tl.y+39.0,1.0,14.0,STONE_DARK)
		bx+=8.0
	_r(canvas,tl.x,tl.y+52.0,w,5.0,STONE)
	_r(canvas,tl.x,tl.y+52.0,w,1.0,STONE_LIGHT)
	# end pillars; a lit lamp on the right, a flowering pot on the left
	for px in [-3.0,w-9.0]:
		_r(canvas,tl.x+px,tl.y+24.0,12.0,34.0,STONE)
		_r(canvas,tl.x+px,tl.y+24.0,3.0,34.0,STONE_LIGHT)
		_r(canvas,tl.x+px-2.0,tl.y+21.0,16.0,4.0,STONE_LIGHT)
	_lantern(canvas,tl+Vector2(w-3.0,24.0),14.0)
	_prop(canvas,tl+Vector2(3,22),P_HYDRANGEA,30.0)

static func _lookout(canvas:CanvasItem,origin:Vector2)->void:
	var tl:=origin+Vector2(LOOKOUT.position)*32.0
	var w:=float(LOOKOUT.size.x)*32.0
	_r(canvas,tl.x+4.0,tl.y+54.0,w-8.0,8.0,SHADOW)
	# plank deck edge and railing
	_r(canvas,tl.x+2.0,tl.y+50.0,w-4.0,10.0,WOOD_LIGHT)
	for k in 6:
		_r(canvas,tl.x+2.0+float(k)*16.0,tl.y+50.0,1.0,10.0,WOOD_DARK)
	_r(canvas,tl.x+2.0,tl.y+58.0,w-4.0,2.0,WOOD_DARK)
	# telescope on a tripod (behind posts)
	var tx:=tl.x+w*0.5
	canvas.draw_line(Vector2(tx,tl.y+34),Vector2(tx-7,tl.y+50),WOOD_DARK,2.0)
	canvas.draw_line(Vector2(tx,tl.y+34),Vector2(tx+7,tl.y+50),WOOD_DARK,2.0)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(tx-9,tl.y+34),Vector2(tx+9,tl.y+26),Vector2(tx+10,tl.y+30),Vector2(tx-8,tl.y+38)]),Color("b08a4c"))
	_r(canvas,tx+8.0,tl.y+26.0,3.0,5.0,STONE_DARK)
	# posts and rails
	for px in [6.0,w-12.0]:
		_r(canvas,tl.x+px,tl.y+6.0,6.0,48.0,WOOD)
		_r(canvas,tl.x+px,tl.y+6.0,2.0,48.0,WOOD_LIGHT)
	_r(canvas,tl.x+4.0,tl.y+30.0,w-8.0,3.0,WOOD)
	_r(canvas,tl.x+4.0,tl.y+40.0,w-8.0,2.0,WOOD_DARK)
	for k in 5:
		_r(canvas,tl.x+14.0+float(k)*14.0,tl.y+32.0,3.0,19.0,WOOD)
	_r(canvas,tl.x+2.0,tl.y+4.0,w-4.0,4.0,WOOD_DARK)
	_hanging_lantern(canvas,tl+Vector2(w*0.5-26.0,8.0))
	_hanging_lantern(canvas,tl+Vector2(w*0.5+26.0,8.0))
	# small moss-tiled canopy
	_roof(canvas,tl,-8.0,w+16.0,-24.0,6.0,26.0,5,Color(0.98,1.04,0.94))
	_prop(canvas,tl+Vector2(-6,60),P_SIGN,40.0)
	_prop(canvas,tl+Vector2(w+4.0,60),P_ROCK,30.0)

static func _rail_cell(canvas:CanvasItem,origin:Vector2,x:int)->void:
	var at:=origin+Vector2(x,RAIL_Y)*32.0
	var h:=_hash(Vector2i(x,RAIL_Y),3)
	# gravel shoulders either side of the track
	for k in 4:
		var g:=_hash(Vector2i(x,k),13)
		_r(canvas,at.x+float(g%28),at.y+float(g%3),float(2+g%2),2.0,Color(0.64,0.60,0.54,0.8))
		_r(canvas,at.x+float((g>>4)%28),at.y+29.0+float(g%3),2.0,1.0,Color(0.48,0.44,0.38,0.8))
	for tie_x in [4.0,20.0]:
		_r(canvas,at.x+tie_x,at.y+4.0,7.0,23.0,Color("634936"))
		_r(canvas,at.x+tie_x,at.y+4.0,1.0,23.0,Color("9f7751"))
	for rail_y in [8.0,21.0]:
		_r(canvas,at.x,at.y+rail_y,32.0,4.0,Color("4b4b48"))
		_r(canvas,at.x,at.y+rail_y,32.0,1.0,Color("c9cdc1"))
	# low timber fence on the north edge keeps walkers off the line (open at the platform gate)
	if x<RAIL_GATE.x or x>RAIL_GATE.y:
		_r(canvas,at.x,at.y-5.0,32.0,2.0,WOOD)
		_r(canvas,at.x,at.y,32.0,2.0,WOOD_DARK)
		if x%2==0:
			_r(canvas,at.x+14.0,at.y-9.0,4.0,14.0,WOOD)
			_r(canvas,at.x+14.0,at.y-9.0,4.0,2.0,WOOD_LIGHT)
	if h%6==0:_prop(canvas,at+Vector2(8.0+float(h%16),0.0),P_GRASS,22.0)
	if x==RAIL_X0:_signal(canvas,at+Vector2(24,0))
	if x==27:_marker(canvas,at+Vector2(16,4))

static func _signal(canvas:CanvasItem,foot:Vector2)->void:
	_r(canvas,foot.x-2.0,foot.y-30.0,4.0,32.0,STONE_DARK)
	_r(canvas,foot.x-8.0,foot.y-33.0,16.0,3.0,WOOD_DARK)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(foot.x+2,foot.y-26),Vector2(foot.x+16,foot.y-31),Vector2(foot.x+16,foot.y-26),Vector2(foot.x+2,foot.y-22)]),LANTERN_RED)
	_r(canvas,foot.x+10.0,foot.y-29.0,3.0,3.0,Color("fff0c0"))

static func _marker(canvas:CanvasItem,foot:Vector2)->void:
	_r(canvas,foot.x-5.0,foot.y-14.0,10.0,14.0,STONE_LIGHT)
	_r(canvas,foot.x-5.0,foot.y-14.0,10.0,2.0,STONE)
	_r(canvas,foot.x-5.0,foot.y-8.0,10.0,3.0,LANTERN_RED)
	_r(canvas,foot.x-5.0,foot.y-1.0,10.0,1.0,SHADOW)

# ---------------------------------------------------------------- rows

## Everything whose feet are on row y, for cells x in [from_x,to_x) (wide pieces culled by extent).
static func draw_row(canvas:CanvasItem,origin:Vector2,y:int,from_x:int,to_x:int)->void:
	if y==RAIL_Y:
		for x in range(maxi(from_x-2,RAIL_X0),mini(to_x+2,RAIL_X1+1)):
			_rail_cell(canvas,origin,x)
	if y>=TREE_ROWS.x and y<=TREE_ROWS.y:
		for x in range(from_x-2,to_x+2):
			var p:=Vector2i(x,y)
			var h:=_hash(p,7)
			if x>=RAIL_X0 and x<=RAIL_X1 and h%9==0:
				var tree:int=[P_OAK,P_PINE,P_BIRCH,P_AUTUMN,P_PINE][(h>>4)%5]
				_prop(canvas,origin+Vector2(p)*32.0+Vector2(16,32),tree,64.0+float((h>>8)%3)*8.0,Color(0.86,0.94,0.80))
	if y>=30 and y<=Street.BOUNDS.end.y-1:
		for x in range(maxi(from_x,Street.BOUNDS.position.x),mini(to_x,Street.RIVER_X)):
			var p:=Vector2i(x,y)
			var h:=_hash(p,21)
			if h%11!=0 or Street.terrain(p)!="grass" or Street.blocked(p):continue
			var herb: int = P_GRASS if h%3==0 else P_HYDRANGEA
			_prop(canvas,origin+Vector2(p)*32.0+Vector2(14,27),herb,24.0,Color(0.9,0.98,0.85))
	if STATION.end.y-1==y and _overlaps(STATION,from_x,to_x):_station(canvas,origin)
	if PAPER.end.y-1==y and _overlaps(PAPER,from_x,to_x):_paper_shop(canvas,origin)
	if SQUARE.end.y-1==y and _overlaps(SQUARE,from_x,to_x):_square_balcony(canvas,origin)
	if LOOKOUT.end.y-1==y and _overlaps(LOOKOUT,from_x,to_x):_lookout(canvas,origin)

static func _overlaps(rect:Rect2i,from_x:int,to_x:int)->bool:
	return rect.end.x+3>=from_x and rect.position.x-3<=to_x

# ---------------------------------------------------------------- visit panel picture

## 144x112 vignette composed from real repo rasters (terrain, building sheet, props) plus a few authored
## accents; cached per site. Returns null for unknown ids.
static func picture(site:String)->Texture2D:
	if site not in SITE_IDS:return null
	if _pictures.has(site):return _pictures[site]
	var img:=Image.create(PICTURE_SIZE.x,PICTURE_SIZE.y,false,Image.FORMAT_RGBA8)
	img.fill(Color("a9b97c"))
	_pic_ground(img,site)
	var buildings:=_image(BUILDINGS_PATH)
	var props:=_image(PROPS_PATH)
	match site:
		"station":
			if buildings!=null:_blit(img,_scaled(buildings,Rect2i(0,0,128,128),Vector2i(120,120),Color(1.0,1.0,0.96)),Vector2i(12,-12))
			_pic_fence(img,0,92,PICTURE_SIZE.x)
			_pic_prop(img,props,P_BENCH,Vector2i(14,64),44)
			_pic_prop(img,props,P_SIGN,Vector2i(104,60),44)
			_pic_prop(img,props,P_HYDRANGEA,Vector2i(0,76),34)
		"paper":
			if buildings!=null:_blit(img,_scaled(buildings,Rect2i(128,0,128,128),Vector2i(124,124),Color(1.0,0.96,0.92)),Vector2i(10,-14))
			for k in 6:
				_ifill(img,Rect2i(52+k*7,52,5,14+(k*5)%7),PAPER_CREAM)
			_pic_prop(img,props,P_CRATES,Vector2i(100,70),38)
			_pic_prop(img,props,P_BOARD,Vector2i(2,66),38)
			_pic_lantern(img,Vector2i(6,108))
			_pic_lantern(img,Vector2i(88,110))
			_pic_lantern(img,Vector2i(134,108))
		"square":
			_pic_prop(img,props,P_BENCH,Vector2i(48,40),52)
			_pic_prop(img,props,P_HYDRANGEA,Vector2i(6,40),40)
			_pic_prop(img,props,P_SHRUB,Vector2i(104,46),36)
			_ifill(img,Rect2i(0,64,PICTURE_SIZE.x,6),STONE_LIGHT)
			var bx:=3
			while bx<PICTURE_SIZE.x:
				_ifill(img,Rect2i(bx,70,5,18),Color("b8b09c"))
				_ifill(img,Rect2i(bx+4,70,1,18),STONE_DARK)
				bx+=10
			_ifill(img,Rect2i(0,88,PICTURE_SIZE.x,6),STONE)
			_ifill(img,Rect2i(0,94,PICTURE_SIZE.x,18),Color("4b7f8a"))
			_pic_lantern(img,Vector2i(136,68))
		"lookout":
			if buildings!=null:_blit(img,_scaled(buildings,Rect2i(256,0,128,128),Vector2i(64,64),Color(0.9,0.96,0.86)),Vector2i(78,4))
			_pic_prop(img,props,P_PINE,Vector2i(0,0),84)
			_pic_prop(img,props,P_SIGN,Vector2i(18,50),50)
			_ifill(img,Rect2i(0,86,PICTURE_SIZE.x,10),WOOD_LIGHT)
			_ifill(img,Rect2i(0,72,PICTURE_SIZE.x,3),WOOD)
			var px:=6
			while px<PICTURE_SIZE.x:
				_ifill(img,Rect2i(px,75,3,11),WOOD)
				px+=14
			_ifill(img,Rect2i(0,96,PICTURE_SIZE.x,16),Color("5d8f93"))
	var texture:=ImageTexture.create_from_image(img)
	_pictures[site]=texture
	return texture

static func _pic_ground(img:Image,site:String)->void:
	var terrain:=_image(TERRAIN_PATH)
	if terrain==null:return
	for ty in 4:
		for tx in 5:
			var h:=_hash(Vector2i(tx,ty),site.length())
			var index:int=[T_GRASS,T_GRASS_DARK,T_GRASS][h%3]
			var tint:=Color(0.84,0.93,0.64)
			if ty>=3 or (site=="square" and ty>=2):
				index=T_COBBLE
				tint=Color(0.92,0.88,0.80)
			if site=="station" and ty==3:
				index=T_CLAY
				tint=Color(0.90,0.84,0.72)
			_blit(img,_shaded(terrain.get_region(Rect2i((index%4)*32,(index>>2)*32,32,32)),tint),Vector2i(tx*32,ty*32))

static func _pic_prop(img:Image,props:Image,index:int,at:Vector2i,size:int)->void:
	if props==null:return
	_blit(img,_scaled(props,Rect2i((index%4)*64,(index>>2)*64,64,64),Vector2i(size,size),Color.WHITE),at)

static func _pic_fence(img:Image,x:int,y:int,w:int)->void:
	_ifill(img,Rect2i(x,y+4,w,2),WOOD)
	_ifill(img,Rect2i(x,y+10,w,2),WOOD_DARK)
	var px:=x+3
	while px<x+w:
		_ifill(img,Rect2i(px,y,3,16),WOOD)
		px+=18

static func _pic_lantern(img:Image,foot:Vector2i)->void:
	_iglow(img,Vector2i(foot.x,foot.y-30),15,Color(1.0,0.74,0.32,0.34))
	_ifill(img,Rect2i(foot.x-4,foot.y-3,8,3),STONE)
	_ifill(img,Rect2i(foot.x-1,foot.y-26,2,24),WOOD)
	_ifill(img,Rect2i(foot.x-5,foot.y-39,10,2),WOOD_DARK)
	_ifill(img,Rect2i(foot.x-4,foot.y-37,8,12),LANTERN_RED)
	_ifill(img,Rect2i(foot.x-2,foot.y-35,4,8),LANTERN_GLOW)

# ---------------------------------------------------------------- image helpers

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

## Alpha-blend `source` onto `canvas` at `at`; negative or overflowing positions are clipped.
static func _blit(canvas:Image,source:Image,at:Vector2i)->void:
	canvas.blend_rect(source,Rect2i(Vector2i.ZERO,source.get_size()),at)

static func _ifill(img:Image,rect:Rect2i,color:Color)->void:
	var clipped:=rect.intersection(Rect2i(0,0,img.get_width(),img.get_height()))
	for y in range(clipped.position.y,clipped.end.y):
		for x in range(clipped.position.x,clipped.end.x):
			var base:=img.get_pixel(x,y)
			img.set_pixel(x,y,Color(base.r+(color.r-base.r)*color.a,base.g+(color.g-base.g)*color.a,base.b+(color.b-base.b)*color.a,1.0))

static func _iglow(img:Image,center:Vector2i,radius:int,color:Color)->void:
	for y in range(center.y-radius,center.y+radius+1):
		for x in range(center.x-radius,center.x+radius+1):
			if x<0 or y<0 or x>=img.get_width() or y>=img.get_height():continue
			var d:=Vector2(x-center.x,y-center.y).length()/float(radius)
			if d>=1.0:continue
			var a:=color.a*(1.0-d)*(1.0-d)
			var base:=img.get_pixel(x,y)
			img.set_pixel(x,y,Color(base.r+(color.r-base.r)*a,base.g+(color.g-base.g)*a,base.b+(color.b-base.b)*a,1.0))
