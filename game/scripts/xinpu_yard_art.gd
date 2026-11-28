@static_unload
extends RefCounted
## Xinpu (Hsinchu) Hakka persimmon drying yard, drawn in code (no raster files, no text on art).
##
## texture(): 768x512 Texture2D, built once on a 384x256 canvas (8 canvas px = one 16 px cell) and
## nearest-upscaled 2x so every art pixel is a crisp 2x2 block. World uses it over Rect2i(12,13,48,32):
## region point (x,y) appears at ((x-12)*16,(y-13)*16).
## Layout (canvas px, y): north props y<=72 (brick house, bamboo drying frames, tile-roof shed),
## walkable strip y 72..104, trail band y 108..132 (uninterrupted west->east through all six sites),
## walkable strip y 136..168, south props y>=170 (trays on trestles, baskets, tiles, trees).
## basket_icon(): 32x32 woven bamboo tray heaped with dried persimmons.
const W:=384
const H:=256
const OUT:=Color("3a2417")
const ORANGE:=Color("e8801e")
const ORANGE_LT:=Color("f6a93a")
const ORANGE_DK:=Color("b8541a")
const OCHRE:=Color("d9a441")
const CALYX:=Color("5f7a2e")
const CALYX_DK:=Color("3f5a22")
const GRASS_A:=Color("a9b04c")
const GRASS_B:=Color("98a043")
const GRASS_C:=Color("bcbd58")
const GRASS_D:=Color("857f38")
const EARTH:=Color("d2b27a")
const EARTH_LT:=Color("e2c78e")
const EARTH_DK:=Color("b08f5a")
const BRICK:=Color("b4553a")
const BRICK_LT:=Color("c96d4a")
const BRICK_DK:=Color("8e3f2e")
const MORTAR:=Color("d9c3a0")
const TILE:=Color("4a5560")
const TILE_LT:=Color("66737e")
const TILE_DK:=Color("2f3841")
const WOOD:=Color("7a4a26")
const WOOD_LT:=Color("a36a38")
const WOOD_DK:=Color("4f2f18")
const BAMBOO:=Color("d8bd6c")
const BAMBOO_LT:=Color("ecd88c")
const BAMBOO_DK:=Color("a88a3e")
const LEAF_G:=Color("8c9a34")
const LEAF_O:=Color("d4742a")
const LEAF_Y:=Color("e0b43a")
const LEAF_R:=Color("b9482a")
const SHADOW:=Color(0.2,0.14,0.08,0.28)
const SITES:=[Vector2i(15,28),Vector2i(20,28),Vector2i(29,27),Vector2i(39,27),Vector2i(47,27),Vector2i(54,28)]
static var cache:Dictionary={}

static func texture() -> Texture2D:
	if cache.has("yard"):return cache["yard"]
	var img:=Image.create_empty(W,H,false,Image.FORMAT_RGBA8)
	img.fill(GRASS_A)
	_ground(img)
	_trail(img)
	_north(img)
	_south(img)
	_trees(img)
	_leaves(img)
	_trail_stations(img)
	img.resize(W*2,H*2,Image.INTERPOLATE_NEAREST)
	cache["yard"]=ImageTexture.create_from_image(img)
	return cache["yard"]

static func basket_icon() -> Texture2D:
	if cache.has("icon"):return cache["icon"]
	var img:=Image.create_empty(32,32,false,Image.FORMAT_RGBA8)
	img.fill(Color(0,0,0,0))
	_r(img,4,27,24,2,SHADOW)
	# Round woven tray seen from a slight angle.
	_ellipse(img,16,20,14,8,OUT)
	_ellipse(img,16,19,13,7,BAMBOO_DK)
	_ellipse(img,16,18,12,6,BAMBOO)
	for i in range(0,24,3):
		_px(img,5+i,18+(i%2),BAMBOO_LT)
		_px(img,6+i,21,BAMBOO_DK)
	# Heap of persimmons (3 rows).
	for p:Vector2i in [Vector2i(9,17),Vector2i(15,18),Vector2i(21,17),Vector2i(12,13),Vector2i(18,13),Vector2i(15,9)]:
		_persimmon(img,p.x,p.y,3)
	# Front rim of the tray.
	_r(img,5,23,22,2,OUT)
	_r(img,6,23,20,1,BAMBOO_LT)
	_r(img,7,24,18,1,BAMBOO_DK)
	cache["icon"]=ImageTexture.create_from_image(img)
	return cache["icon"]

# ---------- primitives ----------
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

static func _persimmon(img:Image,x:int,y:int,s:int=2) -> void:
	# x,y = top-left; s=2 → 4x4 ish fruit, s=3 → 6x5.
	var w:=s*2
	var h:=s*2-1
	_r(img,x,y+1,w,h-1,OUT)
	_r(img,x+1,y,w-2,h+1,OUT)
	_r(img,x+1,y+1,w-2,h-1,ORANGE)
	_px(img,x+1,y+1,ORANGE_LT)
	if s>=3:_px(img,x+2,y+1,ORANGE_LT)
	_px(img,x+w-2,y+h-1,ORANGE_DK)
	_px(img,x+w/2,y,CALYX)
	if s>=3:_px(img,x+w/2-1,y+1,CALYX_DK)

# ---------- ground ----------
static func _ground(img:Image) -> void:
	for y in H:
		for x in W:
			var v:=_h(x/2,y/2)
			if v>0.93:img.set_pixel(x,y,GRASS_C)
			elif v>0.80 and (x+y)%2==0:img.set_pixel(x,y,GRASS_B)
			elif v<0.04:img.set_pixel(x,y,GRASS_D)
	# Fallen-leaf drifts and grass tufts, kept clear of the two walkable strips' centres.
	for i in 150:
		var x:=int(_h(i,1)*W)
		var y:=int(_h(i,2)*H)
		if y>108 and y<132:continue
		_px(img,x,y,GRASS_D)
		_px(img,x,y-1,GRASS_D)
		_px(img,x+1,y-2,GRASS_B)
	for i in 36:
		var x:=int(_h(i,7)*W)
		var y:=int(_h(i,8)*H)
		if y>100 and y<140:
			continue
		_px(img,x,y,OCHRE if i%3!=0 else Color("e8c24a"))
		_px(img,x+1,y+1,Color("f3e6b0"))

static func _trail(img:Image) -> void:
	# Packed-earth band running the full width, gently wavy, always at least 18 px tall.
	for x in W:
		var wob:=int(round(sin(float(x)*0.045)*2.0+sin(float(x)*0.13)*1.0))
		var top:=110+wob-int(_h(x/3,50)*2.0)
		var bot:=130+wob+int(_h(x/3,51)*2.0)
		for y in range(top,bot+1):
			var c:=EARTH
			var v:=_h(x,y)
			if y<=top+1 or y>=bot-1:c=EARTH_DK
			elif v>0.9:c=EARTH_LT
			elif v<0.05:c=EARTH_DK
			img.set_pixel(x,y,c)
	# Wheel ruts + pebbles.
	for x in range(0,W,2):
		var wob:=int(round(sin(float(x)*0.045)*2.0+sin(float(x)*0.13)*1.0))
		_px(img,x,116+wob,EARTH_DK)
		_px(img,x,125+wob,EARTH_DK)
	for i in 70:
		var x:=int(_h(i,21)*W)
		_px(img,x,114+int(_h(i,22)*14.0),Color("efe0b8") if i%2==0 else Color("9c8456"))
	# Brick-paved pads under each site.
	for s:Vector2i in SITES:
		var px:int=(s.x-12)*8-8
		var py:int=(s.y-13)*8-4
		_r(img,px-1,py-1,26,18,BRICK_DK)
		for row in 4:
			for col in 6:
				var ox:=(row%2)*2
				var bx:=px+col*4-ox
				var c:=BRICK if _h(bx,py+row)>0.35 else BRICK_LT
				if bx>=px-1:_r(img,bx,py+row*4,3,3,c)
		# Pad sits inside the trail wobble so the path stays continuous.
		_r(img,px-2,py+16,28,1,EARTH_DK)

# ---------- building blocks ----------
static func _brick(img:Image,x:int,y:int,w:int,h:int) -> void:
	_r(img,x,y,w,h,MORTAR)
	for row in range(0,h,3):
		var off:=(row/3%2)*3
		for bx in range(-off,w,6):
			var x0:=maxi(0,bx)
			var x1:=mini(w,bx+5)
			if x1<=x0:continue
			var v:=_h(bx+x,row+y)
			_r(img,x+x0,y+row,x1-x0,2,BRICK if v>0.3 else (BRICK_LT if v>0.12 else BRICK_DK))

static func _roof(img:Image,x:int,y:int,w:int,h:int) -> void:
	_r(img,x,y,w,h,TILE)
	for cx in range(0,w,3):
		_r(img,x+cx,y,1,h,TILE_LT)
		_r(img,x+cx+2,y,1,h,TILE_DK)
	for ry in range(4,h,5):
		_r(img,x,y+ry,w,1,TILE_DK)
	# Ridge cap with upturned ends (Hakka swallow-tail ridge).
	_r(img,x-2,y-3,w+4,3,TILE_DK)
	_r(img,x-1,y-3,w+2,1,TILE_LT)
	_r(img,x-4,y-5,3,3,TILE_DK)
	_r(img,x+w+1,y-5,3,3,TILE_DK)
	# Eave line and shadow.
	_r(img,x-2,y+h,w+4,2,WOOD_DK)
	_r(img,x,y+h+2,w,2,SHADOW)

static func _string(img:Image,x:int,y:int,n:int) -> void:
	# Hanging string of dried persimmons.
	_r(img,x+1,y,1,n*5+2,WOOD_DK)
	for i in n:
		_persimmon(img,x-1,y+2+i*5,2)

static func _post(img:Image,x:int,y:int,h:int) -> void:
	_r(img,x,y,3,h,WOOD)
	_r(img,x,y,1,h,WOOD_LT)
	_r(img,x+2,y,1,h,WOOD_DK)

# ---------- north ----------
static func _north(img:Image) -> void:
	# Brick house with tile roof (x 12..116, bottom y 70).
	_r(img,10,66,110,5,SHADOW)
	_brick(img,14,40,100,29)
	_roof(img,10,22,108,18)
	# Door, windows, lintel, stone base.
	_r(img,56,48,18,21,OUT)
	_r(img,57,49,16,20,WOOD)
	_r(img,64,49,1,20,WOOD_DK)
	_r(img,55,46,20,3,Color("a03a2a"))
	_r(img,28,50,10,9,OUT)
	_r(img,29,51,8,7,Color("e9c46a"))
	_r(img,33,51,1,7,WOOD_DK)
	_r(img,92,50,10,9,OUT)
	_r(img,93,51,8,7,Color("e9c46a"))
	_r(img,97,51,1,7,WOOD_DK)
	_r(img,14,66,100,3,Color("8c8a80"))
	_r(img,14,66,100,1,Color("b4b2a6"))
	# Persimmon strings hung under the eave.
	for sx in [20,42,84,106]:_string(img,sx,42,3)
	# Bamboo drying frame (two bays) with hanging strings.
	_post(img,144,36,34)
	_post(img,200,36,34)
	_post(img,256,36,34)
	_r(img,142,38,118,3,WOOD)
	_r(img,142,38,118,1,WOOD_LT)
	_r(img,142,54,118,2,WOOD)
	for sx in range(150,254,8):
		_string(img,sx,41,2 if sx%16==0 else 3)
	_r(img,142,68,118,3,SHADOW)
	# Tile-roof drying shed on the far right (x 276..372).
	_r(img,276,62,96,8,SHADOW)
	_brick(img,280,44,88,24)
	_roof(img,274,26,100,18)
	_post(img,278,44,26)
	_post(img,364,44,26)
	_r(img,300,50,44,18,OUT)
	for i in 4:
		_r(img,302+i*10,52,8,6,BAMBOO)
		_r(img,302+i*10,52,8,1,BAMBOO_LT)
		_persimmon(img,304+i*10,53,2)
		_r(img,302+i*10,60,8,6,BAMBOO)
		_persimmon(img,304+i*10,61,2)
	_r(img,280,66,88,2,Color("8c8a80"))
	# Low courtyard wall pieces at the far north edge (never in the walkable strip).
	for wx in [0,128,264]:
		var ww:=10 if wx==128 else 12
		_brick(img,wx,4,ww,8)
		_r(img,wx,2,ww,2,TILE)

# ---------- south ----------
static func _tray_stand(img:Image,x:int,y:int,w:int) -> void:
	_r(img,x+2,y+12,w-2,3,SHADOW)
	_r(img,x+2,y+8,2,8,WOOD_DK)
	_r(img,x+w-4,y+8,2,8,WOOD_DK)
	_r(img,x,y,w,10,OUT)
	_r(img,x+1,y+1,w-2,8,BAMBOO)
	_r(img,x+1,y+1,w-2,1,BAMBOO_LT)
	_r(img,x+1,y+8,w-2,1,BAMBOO_DK)
	var n:=(w-4)/5
	for i in n:
		_persimmon(img,x+2+i*5,y+2,2)
		if i%2==0:_px(img,x+3+i*5,y+7,OCHRE)

static func _trail_stations(img:Image) -> void:
	var y:=92
	for x in [26,66]:
		_post(img,x-6,y,16)
		_post(img,x+6,y,16)
		_r(img,x-10,y-2,20,11,OUT)
		_r(img,x-9,y-1,18,9,WOOD_LT)
		_r(img,x-7,y+1,14,5,EARTH_LT)
	_tray_stand(img,118,95,38)
	_post(img,194,86,24)
	_post(img,244,86,24)
	_r(img,194,87,52,4,WOOD)
	_r(img,195,87,49,1,WOOD_LT)
	for x in range(199,244,7):_string(img,x,91,2)
	_post(img,258,88,22)
	_post(img,306,88,22)
	_roof(img,255,79,56,12)
	_tray_stand(img,263,98,40)
	_tray_stand(img,320,94,37)

static func _south(img:Image) -> void:
	for t:Array in [[22,178,42],[80,192,36],[136,176,46],[200,198,38],[262,180,40],[318,196,44]]:
		_tray_stand(img,t[0],t[1],t[2])
	# Stacked spare trays.
	for i in 3:
		_r(img,100,216-i*3,16,3,OUT)
		_r(img,101,216-i*3,14,2,BAMBOO)
	# Baskets of fruit.
	for b:Vector2i in [Vector2i(62,214),Vector2i(176,222),Vector2i(298,224)]:
		_r(img,b.x+1,b.y+9,12,2,SHADOW)
		_r(img,b.x,b.y+3,12,8,OUT)
		_r(img,b.x+1,b.y+4,10,6,BAMBOO)
		for i in 5:_px(img,b.x+2+i*2,b.y+5+(i%2)*2,BAMBOO_DK)
		_persimmon(img,b.x+1,b.y,2)
		_persimmon(img,b.x+5,b.y-1,2)
		_persimmon(img,b.x+8,b.y+1,2)
	# Roof-tile pile and a few loose bricks.
	_r(img,226,222,22,4,SHADOW)
	for i in 4:
		_r(img,226+i,214+i*2,18,2,TILE)
		_r(img,226+i,214+i*2,18,1,TILE_LT)
	for i in 3:
		_r(img,336+i*3,230-i*3,10,3,BRICK)
		_r(img,336+i*3,230-i*3,10,1,BRICK_LT)
	# Clay jar with a bamboo lid.
	_ellipse(img,138,224,6,6,OUT)
	_ellipse(img,138,224,5,5,Color("a8603a"))
	_r(img,134,220,3,2,Color("c98255"))
	_r(img,134,217,9,2,BAMBOO)

# ---------- trees & leaves ----------
static func _trees(img:Image) -> void:
	# [centre x, base y]: persimmon trees on the map edges, away from every walkable strip.
	for t:Array in [[8,62],[128,70],[20,246],[356,246],[188,248]]:
		var cx:int=t[0]
		var by:int=t[1]
		_r(img,cx-10,by-1,20,4,SHADOW)
		_r(img,cx-2,by-14,5,14,OUT)
		_r(img,cx-1,by-14,3,14,WOOD)
		_px(img,cx-1,by-8,WOOD_LT)
		var blobs:=[Vector2i(-9,-22),Vector2i(9,-22),Vector2i(0,-28),Vector2i(-6,-16),Vector2i(7,-15),Vector2i(0,-21)]
		for b:Vector2i in blobs:_ellipse(img,cx+b.x,by+b.y,9,7,OUT)
		for i in blobs.size():
			var b:Vector2i=blobs[i]
			var lc:Color=[LEAF_O,LEAF_Y,LEAF_G,LEAF_R,LEAF_O,LEAF_Y][i]
			_ellipse(img,cx+b.x,by+b.y,8,6,lc)
			_ellipse(img,cx+b.x-2,by+b.y-2,4,3,lc.lightened(0.18))
		for i in 11:
			var fx:=cx-14+int(_h(cx+i,3)*28.0)
			var fy:=by-34+int(_h(cx+i,4)*24.0)
			_persimmon(img,fx,fy,2)

static func _leaves(img:Image) -> void:
	for i in 60:
		var x:=int(_h(i,31)*W)
		var y:=int(_h(i,32)*H)
		if y>112 and y<128:continue
		var c:Color=[LEAF_O,LEAF_Y,LEAF_R][i%3]
		_r(img,x,y,2,1,c)
		_px(img,x+1,y+1,c.darkened(0.2))
