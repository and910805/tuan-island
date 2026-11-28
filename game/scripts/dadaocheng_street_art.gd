extends RefCounted
## Rendering helpers for the 32px Dadaocheng street WorldView.
## Pure drawing: no transforms are applied, so everything scales with the WorldView zoom.
## Layout contract (see dadaocheng_street.gd): BOUNDS Rect2i(13,14,32,20), west river x<=18,
## dock y25..27, STATION (19,26), shop base anchors (25,21),(31,21),(37,21).

const TERRAIN:=preload("res://assets/village-preview/terrain.png")
const Street:=preload("res://scripts/dadaocheng_street.gd")
const HOUSE:=preload("res://assets/life-art/dadaocheng/street-house.png")
const CRATES:=preload("res://assets/life-art/dadaocheng/shop-crates.png")
const VOYAGE:=preload("res://assets/transit/achao-voyage.png")
const HOUSE_SIZE:=Vector2(150,134)
const CRATES_SIZE:=Vector2(44,31)

# Terrain atlas cells (village-preview/terrain.png, 4x4 of 32px).
const T_WATER:=8
const T_PLANK:=10
const T_COBBLE:=11
const T_SAND:=4

const K_WATER:=0
const K_DOCK:=1
const K_ROAD:=2
const K_WALK:=3
const K_DIRT:=4
const K_GRASS:=5

const DOCK_Y0:=25
const DOCK_Y1:=27
const SHOPS:={Vector2i(25,21):0,Vector2i(31,21):1,Vector2i(37,21):2}
# Per shop: body tint (subtle), flip, cloth stripe A/B, flag colour.
const VARIANTS:=[
	{"tint":Color(1.0,0.97,0.92),"flip":false,"a":Color("5f8a63"),"b":Color("e8dcc0"),"flag":Color("c9473b"),"slope":-1.0},
	{"tint":Color(0.98,0.97,1.0),"flip":true,"a":Color("b8483c"),"b":Color("efe3c8"),"flag":Color("e0a93a"),"slope":1.0},
	{"tint":Color(0.96,0.98,1.0),"flip":false,"a":Color("3f5f8e"),"b":Color("e6dfcf"),"flag":Color("3e8a8f"),"slope":-1.0},
]
const BUNTING:=[Color("c9473b"),Color("e0a93a"),Color("f0e4c4"),Color("4f8b6a")]
const LAMPS:=[Vector2i(22,23),Vector2i(28,23),Vector2i(34,23),Vector2i(40,23)]
const BASKETS:={Vector2i(23,22):Color("d98c3c"),Vector2i(34,22):Color("8bb04a"),Vector2i(41,22):Color("c9573f")}

static func _hash(p:Vector2i,salt:int=0) -> int:
	return int(((p.x*73856093) ^ (p.y*19349663) ^ (salt*83492791)) & 0x7fffffff)

static func tile_kind(p:Vector2i) -> int:
	if p.x<=18:
		return K_DOCK if Street.pier(p) else K_WATER
	if not Street.land(p):return K_GRASS
	if p.x==19:
		return K_DOCK if p.y>=DOCK_Y0 and p.y<=DOCK_Y1 else K_DIRT
	if p.y>=24 and p.y<=27:
		return K_ROAD
	if p.y>=22 and p.y<=23 and p.x>=22 and p.x<=42:
		return K_WALK
	if p.y==28 or p.y==21 or p.y==22 or p.y==23:
		return K_DIRT
	return K_GRASS

# --- ground ---
static func draw_ground(canvas:CanvasItem,at:Vector2,p:Vector2i,elapsed:float) -> void:
	var h:=_hash(p)
	var kind:=tile_kind(p)
	var index:=T_SAND
	var tint:=Color.WHITE
	match kind:
		K_WATER:
			index=T_WATER
			tint=Color(0.90,0.98,1.0).lerp(Color(0.80,0.93,0.97),0.5+0.5*sin(elapsed*0.7+p.y*0.9))
		K_DOCK:
			index=T_PLANK
			tint=Color(0.95,0.92,0.88) if (p.x+p.y)%2==0 else Color(1.0,0.96,0.92)
		K_ROAD:
			index=T_COBBLE
			tint=Color(0.90,0.84,0.76) if p.y==24 or p.y==27 else Color(0.95,0.89,0.80)
		K_WALK:
			index=T_COBBLE
			tint=Color(1.0,0.93,0.84)
		K_DIRT:
			index=T_SAND
			tint=Color(0.94,0.88,0.80).darkened(float(h%4)*0.015)
		_:
			index=3 if h%13==0 else 0
			tint=Color(0.95,0.97,0.9).darkened(float(h%5)*0.012)
	canvas.draw_texture_rect_region(TERRAIN,Rect2(at,Vector2(32,32)),Rect2((index%4)*32,(index/4)*32,32,32),tint)
	match kind:
		K_WATER:
			_draw_water_detail(canvas,at,p,elapsed)
		K_DOCK:
			_draw_dock_detail(canvas,at,p)
		K_ROAD:
			if p.y==24 or p.y==27: # worn kerb shadow toward the verge
				var y:=0.0 if p.y==24 else 29.0
				canvas.draw_rect(Rect2(at+Vector2(0,y),Vector2(32,3)),Color(0.25,0.18,0.12,0.18))

static func _draw_water_detail(canvas:CanvasItem,at:Vector2,p:Vector2i,elapsed:float) -> void:
	if p.x==18: # shoreline foam against the dry bank
		var wob:=sin(elapsed*1.6+p.y*1.3)*2.0
		canvas.draw_rect(Rect2(at+Vector2(27.0+wob,0),Vector2(5.0-wob,32)),Color(0.88,0.97,0.93,0.40))
		canvas.draw_rect(Rect2(at+Vector2(24.0+wob,0),Vector2(3.0,32)),Color(0.85,0.96,0.94,0.15))
	var shimmer:=0.5+0.5*sin(elapsed*1.4+float(_hash(p)%13))
	if shimmer>0.75:
		var x:=float(_hash(p,3)%18)+4.0
		var y:=float(_hash(p,5)%22)+4.0
		canvas.draw_line(at+Vector2(x,y),at+Vector2(x+7,y),Color(0.9,1.0,1.0,0.35*shimmer),1.0)

static func _draw_dock_detail(canvas:CanvasItem,at:Vector2,p:Vector2i) -> void:
	if p.y==DOCK_Y0: # shaded edge facing the water
		canvas.draw_rect(Rect2(at,Vector2(32,2)),Color(0.12,0.08,0.05,0.35))
	if p.y==DOCK_Y1:
		canvas.draw_rect(Rect2(at+Vector2(0,30),Vector2(32,2)),Color(0.12,0.08,0.05,0.35))
	if p.x==15: # outer end
		canvas.draw_rect(Rect2(at,Vector2(2,32)),Color(0.12,0.08,0.05,0.35))

# --- props ---
static func draw_props(canvas:CanvasItem,at:Vector2,p:Vector2i,elapsed:float) -> void:
	if SHOPS.has(p):
		_draw_shop(canvas,at,SHOPS[p],elapsed)
		return
	if p in LAMPS:
		_draw_lamp(canvas,at)
		return
	if BASKETS.has(p):
		_draw_basket(canvas,at,BASKETS[p])
		return
	if p.x>=15 and p.x<=19 and p.y>=DOCK_Y0 and p.y<=DOCK_Y1:
		_draw_dock_prop(canvas,at,p)
		return
	if p==Vector2i(14,28):
		_draw_boat(canvas,at,elapsed)
		return
	var kind:=tile_kind(p)
	var h:=_hash(p,11)
	if kind==K_GRASS and h%6==0:
		_draw_tuft(canvas,at,h)
	elif kind==K_WATER and p.x==18 and h%3==0:
		_draw_reeds(canvas,at,h,elapsed)

static func _draw_shop(canvas:CanvasItem,at:Vector2,idx:int,elapsed:float) -> void:
	var v:Dictionary=VARIANTS[idx]
	var origin:=at+Vector2(16.0-HOUSE_SIZE.x*0.5,34.0-HOUSE_SIZE.y)
	canvas.draw_rect(Rect2(origin+Vector2(6,HOUSE_SIZE.y-6),Vector2(HOUSE_SIZE.x-8,8)),Color(0.1,0.07,0.05,0.22))
	var rect:=Rect2(origin,HOUSE_SIZE)
	if v["flip"]:
		rect.size.x=-rect.size.x
	canvas.draw_texture_rect(HOUSE,rect,false,v["tint"])
	_draw_side_stall(canvas,at,v)
	_draw_flag(canvas,origin+Vector2(HOUSE_SIZE.x-10 if not v["flip"] else 10,8),v["flag"],idx,elapsed)
	if idx<SHOPS.size()-1:
		_draw_bunting(canvas,origin+Vector2(HOUSE_SIZE.x-6,18),idx,elapsed)
	var cx:=at.x+(48.0 if idx!=1 else -64.0)
	var cr:=Rect2(Vector2(cx,at.y+4.0),CRATES_SIZE)
	if idx==2:
		cr.size.x=-cr.size.x
	canvas.draw_texture_rect(CRATES,cr,false,Color(1,1,1).lerp(v["tint"],0.6))

## Lean-to side stall with a slanted striped cloth roof.
static func _draw_side_stall(canvas:CanvasItem,at:Vector2,v:Dictionary) -> void:
	var left:=at.x-104.0
	var width:=52.0
	var ground:=at.y+30.0
	var low:=ground-26.0
	var high:=ground-40.0
	var slope:float=v["slope"]
	var yl:=high if slope<0.0 else low
	var yr:=low if slope<0.0 else high
	var post:=Color("5a3d28")
	canvas.draw_rect(Rect2(left+2,ground-3,width-4,5),Color(0.1,0.07,0.05,0.22))
	canvas.draw_rect(Rect2(left+4,yl,3,ground-yl),post)
	canvas.draw_rect(Rect2(left+width-7,yr,3,ground-yr),post)
	# counter with goods
	canvas.draw_rect(Rect2(left+6,ground-12,width-12,10),Color("8a5f3a"))
	canvas.draw_rect(Rect2(left+6,ground-12,width-12,3),Color("b98a58"))
	for i in 5:
		var c:Color=v["a"] if i%2==0 else v["b"]
		canvas.draw_circle(Vector2(left+12+i*7.0,ground-15),3.0,c.darkened(0.05))
	# slanted cloth roof, 6 stripes, overhanging both sides
	var strips:=6
	var x0:=left-4.0
	var span:=width+8.0
	var depth:=7.0
	for i in strips:
		var t0:=float(i)/strips
		var t1:=float(i+1)/strips
		var ya0:=lerpf(yl,yr,t0)
		var ya1:=lerpf(yl,yr,t1)
		var col:Color=v["a"] if i%2==0 else v["b"]
		canvas.draw_colored_polygon(PackedVector2Array([
			Vector2(x0+span*t0,ya0),Vector2(x0+span*t1,ya1),
			Vector2(x0+span*t1,ya1+depth),Vector2(x0+span*t0,ya0+depth)]),col)
	canvas.draw_line(Vector2(x0,yl),Vector2(x0+span,yr),Color(0.12,0.08,0.06,0.5),1.0)
	# scalloped valance
	for i in strips*2:
		var t:=(float(i)+0.5)/(strips*2)
		var col2:Color=v["a"] if (i/2)%2==0 else v["b"]
		canvas.draw_circle(Vector2(x0+span*t,lerpf(yl,yr,t)+depth),span/(strips*4.0),col2.darkened(0.12))

static func _draw_flag(canvas:CanvasItem,top:Vector2,col:Color,idx:int,t:float) -> void:
	canvas.draw_line(top,top+Vector2(0,-26),Color("4a3524"),2.0)
	var pts:=PackedVector2Array()
	for i in 5:
		var f:=float(i)/4.0
		pts.append(top+Vector2(2+f*16.0,-26+sin(t*3.0+f*3.0+idx)*2.0*f))
	for i in 4:
		var f:=float(i)/3.0
		pts.append(top+Vector2(2+(1.0-f)*16.0,-14+sin(t*3.0+(1.0-f)*3.0+idx)*2.0*(1.0-f)))
	canvas.draw_colored_polygon(pts,col)
	canvas.draw_circle(top+Vector2(0,-27),2.0,Color("e8c46a"))

static func _draw_bunting(canvas:CanvasItem,from:Vector2,idx:int,t:float) -> void:
	var length:=192.0-HOUSE_SIZE.x+6.0 # span the gap to the next shop (6-tile spacing)
	var segs:=14
	var prev:=from
	for i in range(1,segs+1):
		var f:=float(i)/segs
		var pt:=from+Vector2(length*f-0.0,sin(f*PI)*14.0)
		canvas.draw_line(prev,pt,Color(0.25,0.18,0.12,0.8),1.0)
		if i%2==1:
			var col:Color=BUNTING[(i+idx)%BUNTING.size()]
			var sway:=sin(t*2.4+i)*1.0
			canvas.draw_colored_polygon(PackedVector2Array([pt+Vector2(-3,0),pt+Vector2(3,0),pt+Vector2(sway,8)]),col)
		prev=pt

static func _draw_lamp(canvas:CanvasItem,at:Vector2) -> void:
	var base:=at+Vector2(16,30)
	canvas.draw_rect(Rect2(base+Vector2(-7,-2),Vector2(14,4)),Color(0.1,0.07,0.05,0.25))
	canvas.draw_rect(Rect2(base+Vector2(-1.5,-34),Vector2(3,34)),Color("3f3a38"))
	canvas.draw_line(base+Vector2(0,-33),base+Vector2(7,-33),Color("3f3a38"),2.0)
	var lamp:=base+Vector2(7,-28)
	canvas.draw_rect(Rect2(lamp+Vector2(-3,-1),Vector2(6,8)),Color("e08a3a"))
	canvas.draw_rect(Rect2(lamp+Vector2(-4,-3),Vector2(8,3)),Color("5a3d28"))
	canvas.draw_circle(lamp+Vector2(0,3),9.0,Color(1.0,0.8,0.4,0.10))

static func _draw_basket(canvas:CanvasItem,at:Vector2,fruit:Color) -> void:
	var c:=at+Vector2(16,24)
	canvas.draw_rect(Rect2(c+Vector2(-10,4),Vector2(20,4)),Color(0.1,0.07,0.05,0.2))
	for i in 5:
		canvas.draw_circle(c+Vector2(-6+i*3.0,-2-(i%2)*2.0),3.0,fruit.darkened(0.06*(i%3)))
	canvas.draw_rect(Rect2(c+Vector2(-9,0),Vector2(18,8)),Color("a8773e"))
	canvas.draw_rect(Rect2(c+Vector2(-9,3),Vector2(18,1)),Color("7a5429"))
	canvas.draw_rect(Rect2(c+Vector2(-9,0),Vector2(18,1)),Color("c99a5c"))

static func _draw_dock_prop(canvas:CanvasItem,at:Vector2,p:Vector2i) -> void:
	# mooring posts on the water-side corners of the pier; keep (17,26) clear for the dock site
	if (p.x==16 or p.x==18) and (p.y==DOCK_Y0 or p.y==DOCK_Y1):
		var c:=at+Vector2(16,16)
		canvas.draw_rect(Rect2(c+Vector2(-4,-8),Vector2(8,14)),Color("5a3d28"))
		canvas.draw_rect(Rect2(c+Vector2(-5,-10),Vector2(10,4)),Color("7a5636"))
		canvas.draw_line(c+Vector2(-4,-1),c+Vector2(4,-1),Color("cbb98a"),1.0)
	if p==Vector2i(15,25):
		canvas.draw_texture_rect(CRATES,Rect2(at+Vector2(-2,-6),CRATES_SIZE*0.8),false,Color(0.95,0.93,0.9))

static func _draw_boat(canvas:CanvasItem,at:Vector2,t:float) -> void:
	var bob:=roundf(sin(t*1.5))
	canvas.draw_texture_rect_region(VOYAGE,Rect2(at+Vector2(-5,-14+bob),Vector2(64,64)),Rect2(48,0,48,48))

static func _draw_tuft(canvas:CanvasItem,at:Vector2,h:int) -> void:
	var c:=at+Vector2(6+h%20,10+(h/7)%16)
	var col:=Color("5e8a3c") if h%2==0 else Color("739a45")
	canvas.draw_line(c,c+Vector2(-3,-6),col,1.0)
	canvas.draw_line(c,c+Vector2(0,-8),col,1.0)
	canvas.draw_line(c,c+Vector2(3,-5),col,1.0)

static func _draw_reeds(canvas:CanvasItem,at:Vector2,h:int,t:float) -> void:
	var c:=at+Vector2(26,8+h%16)
	for i in 3:
		var sway:=sin(t*1.8+i+h%5)*1.5
		canvas.draw_line(c+Vector2(i*3.0,0),c+Vector2(i*3.0+sway,-12-i*2.0),Color("6a8a4a"),1.0)
