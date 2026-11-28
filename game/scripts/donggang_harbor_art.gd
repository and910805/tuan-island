@static_unload
extends RefCounted
## Donggang civilian fishing harbor + tiled-roof boat workshop, drawn in code (no raster files, no text).
##
## texture(): 768x512, built on a 384x256 canvas (8 canvas px = one 16 px cell) then nearest-upscaled 2x.
## World uses it over Rect2i(12,13,48,32): region point (x,y) appears at ((x-12)*16,(y-13)*16).
## Sites: station (15,28) guide (20,28) paint (27,27) flag (36,27) pier (49,28).
## Path band is canvas y 112..134 running west->east; south water begins at cell y34 (canvas y 168).
## model(color,flag,lit): 64x64 diorama of a small moored fishing boat. icon(): 32x32 reward.
const W:=384
const H:=256
const WATER_Y:=168
const OUT:=Color("2b1d16")
const SAND:=Color("c9bd9c")
const SAND_LT:=Color("ddd2b2")
const SAND_DK:=Color("a89c7c")
const CONC:=Color("9a9b94")
const CONC_LT:=Color("b6b7ae")
const CONC_DK:=Color("73756f")
const PATH:=Color("d6b983")
const PATH_LT:=Color("e6cf9d")
const PATH_DK:=Color("b09560")
const WOOD:=Color("8a5a30")
const WOOD_LT:=Color("b27a44")
const WOOD_DK:=Color("56351c")
const PLANK:=Color("c89a5c")
const PLANK_LT:=Color("e0b878")
const PLANK_DK:=Color("9a7040")
const WALL:=Color("e8dcc0")
const WALL_DK:=Color("c8b898")
const TILE:=Color("b8553a")
const TILE_LT:=Color("d27650")
const TILE_DK:=Color("873c2a")
const SHUT:=Color("2f7a8a")
const SHUT_LT:=Color("4a9aa8")
const SHUT_DK:=Color("1f5764")
const WATER_A:=Color("2f86a8")
const WATER_B:=Color("2a7898")
const WATER_C:=Color("56a8c4")
const WATER_D:=Color("1f6482")
const FOAM:=Color("d8f0f4")
const ROPE:=Color("d8c48a")
const SHADOW:=Color(0.1,0.1,0.15,0.28)
const RED:=Color("c4402e")
const YELLOW:=Color("e8c23a")
const BLUE:=Color("2f62b0")
const GREEN:=Color("3f9a54")
const WHITE:=Color("f2efe6")
const ORANGE:=Color("e8802a")
const LANTERN_CELLS:=[Vector2i(48,30),Vector2i(50,30),Vector2i(48,33),Vector2i(50,33)]
const HARBOR_ORIGIN:=Vector2i(12,13)
const PIXELS_PER_CELL:=8
const BACKDROP_COLUMNS:=12
const BACKDROP_FIRST_ROW:=-8
const BACKDROP_LAST_ROW:=31
const BACKDROP_REPEAT_ROWS:=8
static var cache:Dictionary={}

## The quay and sea continue through the artwork edge. The exterior paint-through
## is a single cached atlas. The island bounds still determine gameplay movement.
static func backdrop() -> Texture2D:
	if cache.has("backdrop"):return cache["backdrop"]
	var size:=Vector2i(BACKDROP_COLUMNS,BACKDROP_LAST_ROW-BACKDROP_FIRST_ROW+1)*PIXELS_PER_CELL
	var img:=Image.create_empty(size.x,size.y,false,Image.FORMAT_RGBA8)
	for x in size.x:
		var sea_top:=_wave_y(x)
		var path_top:=_path_top(x)
		for py in size.y:
			var y:=py+BACKDROP_FIRST_ROW*PIXELS_PER_CELL
			img.set_pixel(x,py,_background_pixel(x,y,sea_top,path_top))
	cache["backdrop"]=ImageTexture.create_from_image(img)
	return cache["backdrop"]

static func backdrop_tile(cell:Vector2i) -> Rect2:
	var sample:=cell-HARBOR_ORIGIN
	sample.x=posmod(sample.x,BACKDROP_COLUMNS)
	if sample.y<BACKDROP_FIRST_ROW:
		sample.y=BACKDROP_FIRST_ROW+posmod(sample.y-BACKDROP_FIRST_ROW,BACKDROP_REPEAT_ROWS)
	elif sample.y>BACKDROP_LAST_ROW:
		var repeat_from:=BACKDROP_LAST_ROW-BACKDROP_REPEAT_ROWS+1
		sample.y=repeat_from+posmod(sample.y-repeat_from,BACKDROP_REPEAT_ROWS)
	sample.y-=BACKDROP_FIRST_ROW
	return Rect2(Vector2(sample*PIXELS_PER_CELL),Vector2.ONE*PIXELS_PER_CELL)

static func _background_pixel(x:int,y:int,sea_top:int,path_top:int) -> Color:
	var noise:=_h(x/2,y/2)
	if y>=sea_top:
		if posmod(x,6)==0 and y==sea_top+1 or posmod(x,6)==3 and y==sea_top+2:return FOAM
		var water:=WATER_A if (y/4)%2==0 else WATER_B
		if y>sea_top+40:water=water.darkened(0.12)
		if noise>0.90:return WATER_C
		if noise<0.05:return WATER_D
		return water
	if y>=sea_top-8:
		if y==sea_top-1 or (posmod(x,12)==0 and y>=sea_top-5):return CONC_DK
		return CONC_LT if y<sea_top-5 else CONC
	if y>=136:
		if posmod(x,24)==0 or y==147:return CONC_DK
		var concrete_noise:=_h(x,y)
		if concrete_noise>0.93:return CONC_LT
		return CONC_DK if concrete_noise<0.05 else CONC
	if y>=path_top and y<=path_top+20:
		if y==path_top or y==path_top+20:return PATH_DK
		var path_noise:=_h(x,y)
		if path_noise>0.90:return PATH_LT
		return PATH_DK if path_noise<0.05 else PATH
	if noise>0.92:return SAND_LT
	return SAND_DK if noise<0.06 else SAND

static func _path_top(x:int) -> int:
	return 114+roundi(sin(float(x)*0.04)*1.5)

static func lantern(lit:bool) -> Texture2D:
	var key:="pier_lantern_%s"%str(lit)
	if cache.has(key):return cache[key]
	var img:=Image.create_empty(16,28,false,Image.FORMAT_RGBA8)
	_r(img,6,9,4,17,OUT)
	_r(img,7,10,2,15,WOOD)
	_r(img,5,24,6,3,WOOD_DK)
	_r(img,2,3,12,9,OUT)
	_r(img,4,1,8,2,WOOD_DK)
	_r(img,5,0,6,1,PLANK)
	_r(img,4,5,8,5,Color("edaa53") if lit else Color("6c634d"))
	_r(img,6,5,4,3,Color("fff6bf") if lit else Color("837457"))
	_r(img,3,11,10,2,WOOD_DK)
	cache[key]=ImageTexture.create_from_image(img)
	return cache[key]

static func portrait() -> Texture2D:
	if cache.has("portrait"):return cache["portrait"]
	var img:=Image.create_empty(32,32,false,Image.FORMAT_RGBA8)
	var skin:=Color("e6ac7a")
	_ellipse(img,16,16,15,15,WOOD_DK)
	_ellipse(img,16,16,14,14,Color("aaceb1"))
	_r(img,4,15,24,2,Color("94bba3"))
	_r(img,7,18,18,1,Color("bedabc"))
	_ellipse(img,16,27,11,4,OUT)
	_ellipse(img,16,26,10,4,SHUT_DK)
	_r(img,8,24,3,4,SHUT_LT)
	_r(img,21,24,3,4,SHUT_LT)
	_r(img,12,22,8,5,WOOD_LT)
	_ellipse(img,16,16,9,9,OUT)
	_ellipse(img,16,17,7,7,skin)
	_r(img,10,14,3,3,WOOD)
	_r(img,19,14,3,3,WOOD)
	_r(img,10,19,3,2,Color("d88968"))
	_r(img,19,19,3,2,Color("d88968"))
	_r(img,12,17,2,2,OUT)
	_r(img,18,17,2,2,OUT)
	_r(img,15,21,3,1,WOOD_DK)
	_ellipse(img,16,12,12,3,WOOD_DK)
	_r(img,10,7,12,5,WOOD_LT)
	_r(img,12,5,8,3,PLANK)
	_r(img,10,9,12,2,SHUT_DK)
	_r(img,6,11,20,2,PLANK_LT)
	cache["portrait"]=ImageTexture.create_from_image(img)
	return cache["portrait"]

static func texture() -> Texture2D:
	if cache.has("harbor"):return cache["harbor"]
	var img:=Image.create_empty(W,H,false,Image.FORMAT_RGBA8)
	img.fill(SAND)
	_ground(img)
	_water(img)
	_quay(img)
	_path(img)
	_north(img)
	_booths(img)
	_pier(img)
	_boats(img)
	_props(img)
	img.resize(W*2,H*2,Image.INTERPOLATE_NEAREST)
	cache["harbor"]=ImageTexture.create_from_image(img)
	return cache["harbor"]

static func icon() -> Texture2D:
	if cache.has("icon"):return cache["icon"]
	var img:=Image.create_empty(32,32,false,Image.FORMAT_RGBA8)
	img.fill(Color(0,0,0,0))
	_r(img,3,27,26,2,SHADOW)
	# Mast with pennant.
	_r(img,15,3,2,16,OUT)
	_r(img,15,3,1,16,WOOD_LT)
	_r(img,17,4,8,5,OUT)
	_r(img,17,5,7,3,RED)
	# Hull.
	_hull(img,3,17,26,9,WOOD,WOOD_LT,WOOD_DK,Color("f2efe6"))
	# Fish crate on deck.
	_r(img,19,14,7,4,OUT)
	_r(img,20,15,5,2,PLANK)
	_px(img,21,15,Color("9fc4d0"))
	_px(img,23,16,Color("9fc4d0"))
	# Water ripples.
	_r(img,2,26,6,1,WATER_C)
	_r(img,22,27,7,1,WATER_C)
	cache["icon"]=ImageTexture.create_from_image(img)
	return cache["icon"]

static func model(color:String="wood",flag:String="",lit:bool=false) -> Texture2D:
	var key:="model_%s_%s_%s"%[color,flag,str(lit)]
	if cache.has(key):return cache[key]
	var hull:=_color_for(color,WOOD)
	var hull_lt:=hull.lightened(0.25)
	var hull_dk:=hull.darkened(0.3)
	var img:=Image.create_empty(64,64,false,Image.FORMAT_RGBA8)
	img.fill(Color(0,0,0,0))
	# Diorama base: quay slab with water inset.
	_r(img,2,40,60,20,OUT)
	_r(img,3,41,58,18,CONC)
	_r(img,3,41,58,2,CONC_LT)
	_r(img,3,57,58,2,CONC_DK)
	_r(img,6,44,52,12,WATER_D)
	_r(img,7,45,50,10,WATER_A)
	for i in 6:
		_r(img,9+i*8,47+(i%3)*3,4,1,WATER_C)
	# Planks on the left quay edge and bollard.
	for i in 3:
		_r(img,3,41+i*2,4,1,PLANK_DK)
	_r(img,56,43,4,5,OUT)
	_r(img,57,44,2,3,WOOD_LT)
	# Mast, boom, lantern/flag.
	_r(img,30,8,2,32,OUT)
	_r(img,30,8,1,32,WOOD_LT)
	_r(img,31,8,1,32,WOOD_DK)
	_r(img,22,18,18,1,OUT)
	_r(img,18,12,12,1,ROPE)
	# Awning over the stern.
	_r(img,38,26,16,3,OUT)
	_r(img,39,26,14,2,hull_lt)
	for i in 4:
		_r(img,40+i*4,26,2,2,WHITE)
	_r(img,39,29,1,9,WOOD_DK)
	_r(img,52,29,1,9,WOOD_DK)
	# Hull.
	_hull(img,8,34,48,12,hull,hull_lt,hull_dk,WHITE)
	# Cabin windows (shutters).
	_r(img,40,31,10,6,OUT)
	_r(img,41,32,4,4,SHUT)
	_r(img,46,32,3,4,SHUT_LT)
	# Net coil and fish crates on bow.
	_r(img,12,31,8,4,OUT)
	_r(img,13,32,6,2,ROPE)
	_px(img,15,32,WOOD_DK)
	_px(img,17,33,WOOD_DK)
	_r(img,22,32,7,3,OUT)
	_r(img,23,33,5,1,PLANK)
	# Mooring rope to bollard.
	for i in 8:
		_px(img,48+i,41-int(sin(float(i)*0.4)*2.0)-i/3,ROPE)
	# Flag pennant.
	if flag!="":
		var fc:Color={"fish":SHUT_DK,"wave":BLUE,"sun":TILE,"lantern":RED}.get(flag,RED)
		_r(img,32,8,13,8,OUT)
		_r(img,32,9,12,6,fc)
		_r(img,32,9,12,1,fc.lightened(0.3))
		_r(img,44,10,1,4,fc)
		match flag:
			"fish":
				_r(img,36,11,5,2,FOAM)
				_r(img,41,10,1,4,FOAM)
				_px(img,37,11,SHUT_DK)
			"wave":
				_r(img,34,13,7,1,FOAM)
				_r(img,36,11,3,2,FOAM)
			"sun":
				_r(img,36,13,6,1,FOAM)
				_r(img,37,11,4,2,YELLOW)
			"lantern":
				_r(img,37,11,4,3,YELLOW)
				_px(img,38,10,FOAM)
				_px(img,39,14,FOAM)
	# Lantern.
	var lc:=Color("ffd870") if lit else Color("6a5a40")
	_r(img,28,20,6,7,OUT)
	_r(img,29,21,4,5,lc)
	if lit:
		_r(img,26,19,10,9,Color(1.0,0.85,0.4,0.28))
		_r(img,29,21,4,2,Color("fff2b0"))
	_px(img,30,19,WOOD_LT)
	cache[key]=ImageTexture.create_from_image(img)
	return cache[key]

# ---------- primitives ----------
static func _color_for(n:String,fallback:Color) -> Color:
	match n.to_lower():
		"wood","brown":return Color("8a5a30")
		"red":return RED
		"yellow","gold":return YELLOW
		"blue":return BLUE
		"green":return GREEN
		"white":return Color("e8e4d8")
		"orange":return ORANGE
		"teal","cyan":return SHUT
		"black":return Color("3a3a40")
		"purple":return Color("7a4aa0")
		"pink":return Color("e07a9a")
	if n.is_valid_html_color():return Color(n)
	return fallback

static func _r(img:Image,x:int,y:int,w:int,h:int,c:Color) -> void:
	var box:=Rect2i(x,y,w,h).intersection(Rect2i(0,0,img.get_width(),img.get_height()))
	if box.size.x>0 and box.size.y>0:
		if c.a<1.0:
			for yy in range(box.position.y,box.end.y):
				for xx in range(box.position.x,box.end.x):
					img.set_pixel(xx,yy,img.get_pixel(xx,yy).blend(c))
		else:img.fill_rect(box,c)

static func _px(img:Image,x:int,y:int,c:Color) -> void:
	if x>=0 and y>=0 and x<img.get_width() and y<img.get_height():img.set_pixel(x,y,c)

static func _h(x:int,y:int) -> float:
	var n:int=(x*374761393+y*668265263)&0x7fffffff
	n=((n^(n>>13))*1274126177)&0x7fffffff
	return float((n^(n>>16))&1023)/1023.0

static func _ellipse(img:Image,cx:int,cy:int,rx:int,ry:int,c:Color) -> void:
	for y in range(-ry,ry+1):
		for x in range(-rx,rx+1):
			if float(x*x)/float(rx*rx)+float(y*y)/float(ry*ry)<=1.0:_px(img,cx+x,cy+y,c)

static func _hull(img:Image,x:int,y:int,w:int,h:int,c:Color,lt:Color,dk:Color,stripe:Color) -> void:
	# Side view hull: raised bow on the left, tapering keel.
	for row in h:
		var inset:=int(float(row)*float(row)/float(h)*0.9)
		var left:=x+inset
		var right:=x+w-inset
		_r(img,left-1,y+row,right-left+2,1,OUT)
	for row in h:
		var inset:=int(float(row)*float(row)/float(h)*0.9)
		var left:=x+inset
		var right:=x+w-inset
		var col:=c
		if row==0:col=lt
		elif row>=h-2:col=dk
		elif row==2:col=stripe
		_r(img,left,y+row,right-left,1,col)
	# Plank seams.
	for row in range(4,h-2,2):
		for sx in range(x+3,x+w-3,6):
			_px(img,sx+(row%4),y+row,dk)
	# Bow upturn.
	_r(img,x-2,y-3,3,4,OUT)
	_r(img,x-1,y-2,2,3,lt)

static func _plank_row(img:Image,x:int,y:int,w:int,h:int) -> void:
	_r(img,x,y,w,h,PLANK)
	for yy in range(0,h,3):
		_r(img,x,y+yy,w,1,PLANK_DK)
		if yy+1<h:_r(img,x,y+yy+1,w,1,PLANK_LT)
	for yy in range(0,h,3):
		var off:=int(_h(x+yy,y)*float(maxi(w-2,1)))
		_px(img,x+off,y+yy+1,WOOD_DK)

static func _wave_y(x:int) -> int:
	return WATER_Y+int(round(sin(float(x)*0.05)*1.5))

# ---------- ground / water ----------
static func _ground(img:Image) -> void:
	for y in WATER_Y:
		for x in W:
			var v:=_h(x/2,y/2)
			if v>0.92:img.set_pixel(x,y,SAND_LT)
			elif v<0.06:img.set_pixel(x,y,SAND_DK)
	# Concrete apron strips along the work area.
	for x in W:
		for y in range(136,160):
			var v:=_h(x,y)
			var c:=CONC
			if v>0.93:c=CONC_LT
			elif v<0.05:c=CONC_DK
			img.set_pixel(x,y,c)
	for x in range(0,W,24):
		_r(img,x,136,1,24,CONC_DK)
	for y in [147]:
		_r(img,0,y,W,1,CONC_DK)

static func _water(img:Image) -> void:
	for x in W:
		var top:=_wave_y(x)
		for y in range(top,H):
			var v:=_h(x/2,y/2)
			var c:=WATER_A if ((y/4)%2==0) else WATER_B
			if y>top+40:c=c.darkened(0.12)
			if v>0.9:c=WATER_C
			elif v<0.05:c=WATER_D
			img.set_pixel(x,y,c)
	for i in 90:
		var x:=int(_h(i,41)*W)
		var y:=WATER_Y+12+int(_h(i,42)*float(H-WATER_Y-14))
		_r(img,x,y,4+i%4,1,WATER_C)
		_r(img,x+2,y+1,3,1,WATER_D)

static func _quay(img:Image) -> void:
	# Stone quay edge with a dark face above the water and bollards.
	for x in W:
		var top:=_wave_y(x)
		_r(img,x,top-8,1,3,CONC_LT)
		_r(img,x,top-5,1,4,CONC)
		_r(img,x,top-1,1,1,CONC_DK)
	for x in range(0,W,12):
		for y in range(_wave_y(x)-5,_wave_y(x)):
			_px(img,x,y,CONC_DK)
	for x in range(0,W,6):
		_px(img,x,_wave_y(x)+1,FOAM)
		_px(img,x+3,_wave_y(x)+2,FOAM)
	for bx in [24,88,152,216,264,344]:
		_r(img,bx,WATER_Y-14,5,6,OUT)
		_r(img,bx+1,WATER_Y-13,3,4,CONC_DK)
		_r(img,bx+1,WATER_Y-13,1,4,CONC_LT)

# ---------- path ----------
static func _path(img:Image) -> void:
	for x in W:
		var top:=_path_top(x)
		var bot:=top+20
		for y in range(top,bot+1):
			var c:=PATH
			var v:=_h(x,y)
			if y<=top or y>=bot:c=PATH_DK
			elif v>0.9:c=PATH_LT
			elif v<0.05:c=PATH_DK
			img.set_pixel(x,y,c)
	# Edging planks every few tiles so the route reads as a boardwalk link.
	for x in range(0,W,16):
		var wob:=int(round(sin(float(x)*0.04)*1.5))
		_r(img,x+2,121+wob,10,1,PATH_DK)
		_r(img,x+4,127+wob,10,1,PATH_DK)
	# Site pads: plank platforms exactly on the five locations.
	for s:Vector2i in [Vector2i(15,28),Vector2i(20,28),Vector2i(27,27),Vector2i(36,27),Vector2i(49,28)]:
		var cx:=(s.x-12)*8+4
		var cy:=(s.y-13)*8+4
		_plank_row(img,cx-10,cy-6,20,12)
		_r(img,cx-11,cy-7,22,1,OUT)
		_r(img,cx-11,cy+6,22,1,OUT)
		_r(img,cx-11,cy-7,1,14,OUT)
		_r(img,cx+10,cy-7,1,14,OUT)

# ---------- north: workshop ----------
static func _tile_roof(img:Image,x:int,y:int,w:int,h:int) -> void:
	_r(img,x,y,w,h,TILE)
	for ry in range(0,h,4):
		_r(img,x,y+ry,w,1,TILE_DK)
		for cx in range(ry%8/2,w,4):
			_px(img,x+cx,y+ry+1,TILE_LT)
			_px(img,x+cx+1,y+ry+2,TILE_DK)
	_r(img,x-2,y-3,w+4,3,TILE_DK)
	_r(img,x-2,y-3,w+4,1,TILE_LT)
	_r(img,x-2,y+h,w+4,2,WOOD_DK)
	_r(img,x,y+h+2,w,3,SHADOW)

static func _shutter_window(img:Image,x:int,y:int,open:bool) -> void:
	_r(img,x-1,y-1,16,14,OUT)
	_r(img,x,y,14,12,Color("e8d890") if open else WALL_DK)
	_r(img,x,y,4,12,SHUT)
	_r(img,x+10,y,4,12,SHUT)
	for i in range(1,12,2):
		_r(img,x,y+i,4,1,SHUT_DK)
		_r(img,x+10,y+i,4,1,SHUT_DK)
	_r(img,x+4,y,6,12,Color("a8d0d8") if open else SHUT_LT)
	_r(img,x+6,y,1,12,WOOD_DK)
	_r(img,x-1,y+12,16,2,WOOD)

static func _north(img:Image) -> void:
	# Boat workshop: wall, shutters, double-leaf slipway door, tile roof (x 78..206, y 28..100).
	_r(img,76,92,134,6,SHADOW)
	_r(img,80,52,124,44,WALL)
	for y in range(52,96,4):_r(img,80,y,124,1,WALL_DK)
	_r(img,80,92,124,4,CONC_DK)
	_r(img,80,92,124,1,CONC_LT)
	_tile_roof(img,76,30,132,22)
	# Gable dormer vent made of slats.
	_r(img,134,36,20,12,OUT)
	for i in 5:_r(img,135,37+i*2,18,1,WOOD_LT)
	_shutter_window(img,92,62,true)
	_shutter_window(img,114,62,false)
	_shutter_window(img,164,62,true)
	_shutter_window(img,186,62,false)
	# Big plank door.
	_r(img,134,58,24,36,OUT)
	for i in 6:
		_r(img,135+i*4,59,3,34,PLANK if i%2==0 else PLANK_DK)
		_r(img,135+i*4,59,1,34,PLANK_LT)
	_r(img,135,70,22,2,WOOD_DK)
	_r(img,135,82,22,2,WOOD_DK)
	_r(img,146,59,1,34,OUT)
	# Lean-to plank storage on the west side (x 14..70).
	_r(img,12,86,60,6,SHADOW)
	for i in 5:
		_plank_row(img,16,52+i*8,52,6)
		_r(img,16,57+i*8,52,1,OUT)
	_r(img,12,50,4,44,WOOD_DK)
	_r(img,68,50,4,44,WOOD_DK)
	_r(img,12,46,60,4,WOOD)
	_r(img,12,46,60,1,WOOD_LT)
	# Boat jig / ribbed hull frame east of workshop (x 218..300).
	_r(img,218,92,82,5,SHADOW)
	_r(img,222,84,74,5,WOOD_DK)
	_r(img,222,84,74,1,WOOD_LT)
	for i in 7:
		var rx:=228+i*10
		var hgt:=22-absi(i-3)*3
		_r(img,rx,84-hgt,2,hgt,WOOD)
		_r(img,rx,84-hgt,1,hgt,WOOD_LT)
		_r(img,rx-2,84-hgt,6,1,WOOD_DK)
	_r(img,226,62,70,2,WOOD_DK)
	_r(img,220,64,6,18,WOOD_DK)
	_r(img,294,64,6,18,WOOD_DK)
	# Keel plank laid along jig.
	_plank_row(img,226,76,66,4)
	# Crane beam at far east of workshop yard.
	_r(img,326,40,4,54,WOOD_DK)
	_r(img,326,40,1,54,WOOD_LT)
	_r(img,308,38,34,4,WOOD)
	_r(img,308,38,34,1,WOOD_LT)
	_r(img,312,42,1,18,ROPE)
	_r(img,310,60,5,4,OUT)
	_r(img,311,61,3,2,CONC_LT)

# ---------- booths ----------
static func _canopy(img:Image,x:int,y:int,w:int,c1:Color,c2:Color) -> void:
	# Open-sided civilian market canopy with scalloped awning.
	_r(img,x,y+14,w,3,SHADOW)
	_r(img,x+1,y+6,2,12,WOOD_DK)
	_r(img,x+w-3,y+6,2,12,WOOD_DK)
	_r(img,x-1,y,w+2,7,OUT)
	for i in range(0,w,4):
		_r(img,x+i,y+1,4,5,c1 if (i/4)%2==0 else c2)
		_r(img,x+i,y+6,4,2,c1 if (i/4)%2==0 else c2)
		_px(img,x+i,y+8,OUT)
	_r(img,x,y+1,w,1,Color(1,1,1,0.25))
	# Counter with crates.
	_r(img,x+3,y+11,w-6,5,OUT)
	_plank_row(img,x+4,y+12,w-8,3)

static func _flag_string(img:Image,x1:int,x2:int,y:int) -> void:
	var cols:=[RED,YELLOW,BLUE,GREEN,ORANGE,WHITE]
	for x in range(x1,x2+1):
		var sag:=int(sin(float(x-x1)/float(maxi(x2-x1,1))*PI)*3.0)
		_px(img,x,y+sag,ROPE)
	var n:=0
	for x in range(x1+3,x2-2,5):
		var sag:=int(sin(float(x-x1)/float(maxi(x2-x1,1))*PI)*3.0)
		var c:Color=cols[n%cols.size()]
		_r(img,x,y+sag+1,3,1,OUT)
		_r(img,x,y+sag+2,3,3,c)
		_px(img,x+1,y+sag+5,c)
		n+=1

static func _booths(img:Image) -> void:
	# Booths sit just above/below each site, adjacent to the path.
	_canopy(img,14,100,30,RED,WHITE)       # station (cx 28)
	_canopy(img,52,100,32,BLUE,WHITE)      # guide (cx 68)
	_canopy(img,110,134,32,YELLOW,WHITE)   # paint (cx 124), south side beside the workshop door
	_canopy(img,180,134,34,GREEN,WHITE)    # flag (cx 196)
	_canopy(img,284,100,34,ORANGE,WHITE)   # pier (cx 300)
	# Flag bunting between poles over the flag site.
	_r(img,172,104,3,30,WOOD_DK)
	_r(img,222,104,3,30,WOOD_DK)
	_flag_string(img,173,223,106)
	_r(img,196,96,2,18,OUT)
	_r(img,196,96,1,18,WOOD_LT)
	_r(img,198,96,12,7,OUT)
	_r(img,198,97,11,5,RED)
	_r(img,198,97,11,1,Color("e87a6a"))

# ---------- pier ----------
static func _pier(img:Image) -> void:
	# Plank pier from the pier site down across the quay and out over the water.
	var px:=290
	var pw:=20
	_r(img,px-2,134,pw+4,H-134-24,SHADOW)
	for y in range(134,236,3):
		var c:=PLANK if (y/3)%2==0 else PLANK_LT
		_r(img,px,y,pw,3,c)
		_r(img,px,y+2,pw,1,PLANK_DK)
		_px(img,px+2,y+1,WOOD_DK)
		_px(img,px+pw-3,y+1,WOOD_DK)
	_r(img,px-2,134,2,102,OUT)
	_r(img,px+pw,134,2,102,OUT)
	_r(img,px-1,134,1,102,WOOD)
	_r(img,px+pw,134,1,102,WOOD)
	# Pilings and mooring posts.
	for y in range(WATER_Y+4,236,18):
		_r(img,px-5,y,4,6,OUT)
		_r(img,px-4,y,2,5,WOOD)
		_r(img,px+pw+1,y,4,6,OUT)
		_r(img,px+pw+2,y,2,5,WOOD)
		_r(img,px-5,y+6,4,1,FOAM)
		_r(img,px+pw+1,y+6,4,1,FOAM)
	# Lantern post at the pier head.
	_r(img,px+2,224,2,10,OUT)
	_r(img,px+pw-4,224,2,10,OUT)
	_r(img,px,222,4,4,OUT)
	_px(img,px+1,223,Color("ffd870"))
	_r(img,px+pw-5,222,4,4,OUT)
	_px(img,px+pw-4,223,Color("ffd870"))

# ---------- boats in water ----------
static func _boat(img:Image,x:int,y:int,w:int,hull:Color,trim:Color,flag:Color,mast:bool) -> void:
	_r(img,x-2,y+8,w+6,3,Color(0.05,0.2,0.3,0.35))
	_hull(img,x,y,w,9,hull,hull.lightened(0.25),hull.darkened(0.3),trim)
	# Cabin and shutters.
	var cx:=x+w-18
	_r(img,cx,y-9,12,9,OUT)
	_r(img,cx+1,y-8,10,7,WALL)
	_r(img,cx+2,y-6,3,4,SHUT)
	_r(img,cx+7,y-6,3,4,SHUT)
	_r(img,cx-1,y-11,14,3,OUT)
	_r(img,cx,y-10,12,2,TILE)
	# Mast and flag.
	if mast:
		var mx:=x+w/3
		_r(img,mx,y-24,2,24,OUT)
		_r(img,mx,y-24,1,24,WOOD_LT)
		_r(img,mx+2,y-23,9,5,OUT)
		_r(img,mx+2,y-22,8,3,flag)
	# Waterline foam.
	for i in range(0,w+2,3):
		_px(img,x+i,y+9,FOAM)
		_px(img,x+i+1,y+10,WATER_C)

static func _boats(img:Image) -> void:
	_boat(img,16,184,56,Color("2f62b0"),WHITE,YELLOW,true)
	_boat(img,92,200,48,RED,WHITE,WHITE,true)
	_boat(img,150,182,60,Color("3f9a54"),YELLOW,RED,true)
	_boat(img,34,222,50,Color("e8c23a"),Color("2f62b0"),BLUE,true)
	_boat(img,114,230,44,Color("e8802a"),WHITE,GREEN,false)
	_boat(img,196,214,54,Color("8a5a30"),WHITE,ORANGE,true)
	_boat(img,328,190,44,Color("2f62b0"),WHITE,RED,true)
	_boat(img,326,224,50,RED,YELLOW,YELLOW,true)
	# Mooring lines from boats to quay bollards.
	for l:Array in [[26,194,26,WATER_Y-9],[112,200,90,WATER_Y-9],[176,190,154,WATER_Y-9],[344,192,346,WATER_Y-9]]:
		var x0:int=l[0]
		var y0:int=l[1]
		var x1:int=l[2]
		var y1:int=l[3]
		for i in 13:
			var t:=float(i)/12.0
			_px(img,int(lerpf(x0,x1,t)),int(lerpf(y0,y1,t))+int(sin(t*PI)*2.0),ROPE)

# ---------- props ----------
static func _crate(img:Image,x:int,y:int) -> void:
	_r(img,x,y,10,8,OUT)
	_r(img,x+1,y+1,8,6,PLANK)
	_r(img,x+1,y+3,8,1,PLANK_DK)
	_r(img,x+1,y+1,8,1,PLANK_LT)
	_px(img,x+3,y+5,Color("9fc4d0"))

static func _props(img:Image) -> void:
	# Fish crates and net piles on the concrete apron, clear of the path band.
	for p:Vector2i in [Vector2i(20,140),Vector2i(31,142),Vector2i(26,148),Vector2i(96,142),Vector2i(250,140),Vector2i(262,146),Vector2i(340,142)]:
		_crate(img,p.x,p.y)
	# Net piles.
	for n:Vector2i in [Vector2i(60,142),Vector2i(160,146),Vector2i(232,144)]:
		_ellipse(img,n.x,n.y,9,5,OUT)
		_ellipse(img,n.x,n.y,8,4,Color("5a8a6a"))
		for i in 6:
			_px(img,n.x-6+i*2,n.y-2+(i%3),ROPE)
		_px(img,n.x+2,n.y,ORANGE)
	# Floats and barrels.
	for b:Vector2i in [Vector2i(44,150),Vector2i(216,150),Vector2i(318,148)]:
		_ellipse(img,b.x,b.y,4,5,OUT)
		_ellipse(img,b.x,b.y,3,4,BLUE)
		_r(img,b.x-3,b.y-1,7,1,WHITE)
	# Drying fish rack on the north-east sand.
	_r(img,348,64,3,24,WOOD_DK)
	_r(img,372,64,3,24,WOOD_DK)
	_r(img,346,66,32,2,WOOD)
	for i in 5:
		_r(img,351+i*5,68,2,8,Color("b8c8cc"))
		_px(img,351+i*5,69,WHITE)
	# Stacked planks in the north-west.
	for i in 4:
		_plank_row(img,4,16+i*5,34,4)
	# Sand-tuft shrubs with no motifs, just salt grass.
	for i in 28:
		var x:=int(_h(i,61)*W)
		var y:=int(_h(i,62)*float(WATER_Y-30))
		if (y>96 and y<160) or (x>76 and x<212 and y<100):continue
		_px(img,x,y,Color("7a9a4a"))
		_px(img,x+1,y-1,Color("8aaa5a"))
		_px(img,x-1,y-1,Color("7a9a4a"))
