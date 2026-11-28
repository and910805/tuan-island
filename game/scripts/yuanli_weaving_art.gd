@static_unload
extends RefCounted
## 苑裡編席庄（苗栗）藺草編席美術，全部用程式繪製（原創，無文字）。
##
## texture(): 1536x1024，一格 32 px。世界以 Rect2i(12,13,48,32) 取用：region 格 (x,y) 對應圖上 ((x-12)*32,(y-13)*32)。
## 版面（格座標）：曬草場 24..34 x 17..25（藺草排、分草架在 (28..30,24)）、備料架 (35..37,26..27)、
## 工寮 WORKSHOP 41..50 x 23..31（北／東／南為實牆，西側整排開口；織架 (44..46,24..26)，座位在 (45,27)）、
## 巷口掛席架 (52..55,24..27)、站牌 (15,26..28)、導覽牌 (20,26..27)。
## 動態層（皆為 32 px/格，與底圖對齊）：stack_overlay(n)、loom_overlay(moves,done,pattern_id)、hanging_mat_frame(progress,pattern_id)。
const CELL:=32
const W:=1536
const H:=1024
const ORIGIN:=Vector2i(12,13)
const STACK_RECT:=Rect2i(35,26,3,2)
const LOOM_RECT:=Rect2i(44,24,3,3)
const RACK_RECT:=Rect2i(52,24,4,4)
## 師傅站位（腳底，格座標）：1 位站織架左側、2 位時第二位站右側。
const MASTER_SPOTS:=[Vector2(43.5,27.4),Vector2(47.5,27.4)]
const MASTER_NAMES:=["阿蘭師","秀枝姨"]
const TERRAIN:=preload("res://assets/village-preview/terrain.png")
const GRASS_TILE:=Rect2i(0,0,CELL,CELL)
const DIRT_TILE:=Rect2i(0,CELL,CELL,CELL)
const OUT:=Color("3a2a1a")
const GRASS_A:=Color("a8b45c")
const GRASS_B:=Color("98a64e")
const GRASS_C:=Color("bcc46a")
const GRASS_D:=Color("7f8d3e")
const SOIL:=Color("cfae78")
const SOIL_LT:=Color("dfc28e")
const SOIL_DK:=Color("a98450")
const EARTH:=Color("d9bc86")
const EARTH_LT:=Color("e9d29e")
const EARTH_DK:=Color("b99762")
const WOOD:=Color("8a5a30")
const WOOD_LT:=Color("b07a44")
const WOOD_DK:=Color("57351b")
const PLANK:=Color("c79a62")
const PLANK_LT:=Color("dcb77c")
const PLANK_DK:=Color("a07844")
const RUSH:=Color("e2c46a")
const RUSH_LT:=Color("f3dd96")
const RUSH_DK:=Color("b8944a")
const RUSH_GREEN:=Color("7fa24a")
const RUSH_GREEN_LT:=Color("a3c466")
const RUSH_GREEN_DK:=Color("56782f")
const TILE:=Color("b4553a")
const TILE_LT:=Color("cd6e4c")
const TILE_DK:=Color("8a3f2c")
const PLASTER:=Color("ece2c8")
const PLASTER_DK:=Color("cdbf9d")
const WATER:=Color("7fb6b0")
const WATER_LT:=Color("b3dad2")
const CLOTH:=Color("f4ecd4")
const TEAL:=Color("3f8f86")
const RUST:=Color("b4553a")
const SHADOW:=Color(0.2,0.14,0.08,0.28)
static var cache:Dictionary={}

# ---------- public API ----------
static func texture() -> Texture2D:
	if cache.has("ground"):return cache["ground"]
	var img:=Image.create_empty(W,H,false,Image.FORMAT_RGBA8)
	var tiles:=TERRAIN.get_image()
	tiles.convert(Image.FORMAT_RGBA8)
	_grass(img,tiles)
	_paddies(img)
	_trail(img,tiles)
	_field(img)
	_house(img)
	_trees(img)
	_workshop(img)
	_stack_rack(img)
	_hanging_rack(img)
	_signs(img)
	_verge_row(img,tiles)
	cache["ground"]=ImageTexture.create_from_image(img)
	return cache["ground"]

## 取世界格 p 在底圖上的來源矩形（區外用最下方一列純草地）。
static func ground_source(p:Vector2i,bounds:Rect2i) -> Rect2:
	if bounds.has_point(p):return Rect2(Vector2(p-bounds.position)*float(CELL),Vector2(CELL,CELL))
	return Rect2(Vector2(posmod(p.x,8),bounds.size.y-1)*float(CELL),Vector2(CELL,CELL))

## 備料架上的藺草束（0..4 束）：96x64，對齊 STACK_RECT。
static func stack_overlay(prepared:int) -> Texture2D:
	var n:int=clampi(prepared,0,4)
	var key:="stack%d"%n
	if cache.has(key):return cache[key]
	var img:=_blank(96,64)
	for i in n:_bundle(img,6+i*21,12+(i%2)*2,18,40)
	cache[key]=ImageTexture.create_from_image(img)
	return cache[key]

## 織架上已編好的列：96x96，對齊 LOOM_RECT。moves 是該片樣式 6 個 "over"/"under"，done 是已編列數（0..6）。
static func loom_overlay(moves:Array,done:int,pattern_id:String="") -> Texture2D:
	var n:int=clampi(done,0,6)
	var key:="loom%d_%s_%s"%[n,pattern_id,"".join(PackedStringArray(moves.map(func(m):return str(m).substr(0,1))))]
	if cache.has(key):return cache[key]
	var img:=_blank(96,96)
	var palette:=_palette(pattern_id)
	for r in n:
		var move:String=str(moves[r]) if r<moves.size() else ("over" if r%2==0 else "under")
		_weave_row(img,20,76-(r+1)*10+2,56,10,move,palette,r,pattern_id)
	cache[key]=ImageTexture.create_from_image(img)
	return cache[key]

## 巷口掛席：128x128，對齊 RACK_RECT。progress 0..1（約 6 秒的垂掛動畫），1.0 是靜態完成圖。
static func hanging_mat_frame(progress:float,pattern_id:String="") -> Texture2D:
	var step:int=clampi(roundi(clampf(progress,0.0,1.0)*24.0),0,24)
	var key:="hang%d_%s"%[step,pattern_id]
	if cache.has(key):return cache[key]
	var img:=_blank(128,128)
	var t:=float(step)/24.0
	var eased:=1.0-pow(1.0-t,2.0)
	var mat_h:int=maxi(int(round(92.0*eased)),4)
	var palette:=_palette(pattern_id)
	var rows:Array=rows_for(pattern_id)
	var x0:=16
	var y0:=22
	# 垂掛時微微左右擺，最後停穩。
	var sway:int=int(round(sin(t*TAU*2.0)*(1.0-t)*3.0))
	_r(img,x0-2+sway,y0-2,100,mat_h+4,OUT)
	var line_count:int=12
	var row_h:float=92.0/float(line_count)
	for r in line_count:
		var ry:int=int(round(float(r)*row_h))
		if ry>=mat_h:break
		var rh:int=mini(int(round(row_h)),mat_h-ry)
		_weave_row(img,x0+sway,y0+ry,96,rh,str(rows[r%rows.size()]),palette,r,pattern_id)
	# 邊條與流蘇。
	_r(img,x0+sway,y0,96,2,palette.edge)
	_r(img,x0+sway,y0+mat_h-2,96,2,palette.edge)
	_r(img,x0+sway,y0,2,mat_h,palette.edge)
	_r(img,x0+94+sway,y0,2,mat_h,palette.edge)
	if t>0.5:
		for i in range(0,96,6):
			var tassel:int=mini(8,int((t-0.5)*16.0))
			_r(img,x0+i+1+sway,y0+mat_h,2,tassel,RUSH_DK)
	# 掛繩圈。
	for i in range(8,96,28):
		_r(img,x0+i+sway,y0-8,2,10,CLOTH)
		_r(img,x0+i-1+sway,y0-9,4,2,CLOTH)
	cache[key]=ImageTexture.create_from_image(img)
	return cache[key]

## 一片樣式的 6 個動作對應的 12 列掛席動作（重複兩次）。
static func rows_for(pattern_id:String) -> Array:
	var id:=pattern_id.to_lower()
	if id.find("herring")>=0 or id.find("zigzag")>=0 or pattern_id.find("人字")>=0 or id.find("renzi")>=0:
		return ["over","over","under","under","over","over"]
	if id=="return" or id.find("hui")>=0 or id.find("square")>=0 or id.find("check")>=0 or pattern_id.find("回")>=0:
		return ["over","under","under","over","under","over"]
	return ["over","under","over","under","over","under"]

## 以樣式動作列畫出的小方塊（UI 用）。rows 是 "over"/"under" 陣列，size 是輸出像素。
static func pattern_swatch(rows:Array,size:Vector2i,pattern_id:String="") -> Texture2D:
	var sz:=Vector2i(maxi(size.x,8),maxi(size.y,8))
	var key:="swatch%dx%d_%s_%s"%[sz.x,sz.y,pattern_id,"".join(PackedStringArray(rows.map(func(m):return str(m).substr(0,1))))]
	if cache.has(key):return cache[key]
	var img:=Image.create_empty(sz.x,sz.y,false,Image.FORMAT_RGBA8)
	img.fill(OUT)
	var palette:=_palette(pattern_id)
	var count:int=maxi(rows.size(),1)
	var inner:=Rect2i(1,1,sz.x-2,sz.y-2)
	for r in count:
		var y0:int=inner.position.y+int(floor(float(r)*float(inner.size.y)/float(count)))
		var y1:int=inner.position.y+int(floor(float(r+1)*float(inner.size.y)/float(count)))
		_weave_row(img,inner.position.x,y0,inner.size.x,maxi(y1-y0,1),str(rows[r]) if r<rows.size() else "over",palette,r,pattern_id,maxi(int(inner.size.x/8),2))
	cache[key]=ImageTexture.create_from_image(img)
	return cache[key]

## 師傅 32x48 立繪。pose 0 站立、1 編席（手向前）。未知名字回傳阿蘭師。
static func master_sprite(master_name:String,pose:int=0) -> Texture2D:
	var who:String="秀枝姨" if master_name.begins_with("秀枝") else "阿蘭師"
	var key:="master_%s_%d"%[who,clampi(pose,0,1)]
	if cache.has(key):return cache[key]
	var img:=_blank(32,48)
	if who=="阿蘭師":_alan(img,pose)
	else:_xiuzhi(img,pose)
	cache[key]=ImageTexture.create_from_image(img)
	return cache[key]

## 師傅頭像 64x64（UI 用）。
static func master_portrait(master_name:String) -> Texture2D:
	var who:String="秀枝姨" if master_name.begins_with("秀枝") else "阿蘭師"
	var key:="portrait_"+who
	if cache.has(key):return cache[key]
	var src:Image=master_sprite(who,0).get_image()
	var crop:=src.get_region(Rect2i(4,3,24,26))
	crop.resize(48,52,Image.INTERPOLATE_NEAREST)
	var img:=Image.create_empty(64,64,false,Image.FORMAT_RGBA8)
	img.fill(OUT)
	_r(img,1,1,62,62,Color("e9d9ad") if who=="阿蘭師" else Color("cfe3d6"))
	_r(img,1,44,62,19,RUSH_DK)
	img.blend_rect(crop,Rect2i(0,0,48,52),Vector2i(8,10))
	cache[key]=ImageTexture.create_from_image(img)
	return cache[key]

## 背包／收藏用的 32x32 藺草杯墊圖示。
static func coaster_icon() -> Texture2D:
	if cache.has("coaster"):return cache["coaster"]
	var img:=_blank(32,32)
	_r(img,4,27,24,2,SHADOW)
	_coaster(img,16,16,13)
	cache["coaster"]=ImageTexture.create_from_image(img)
	return cache["coaster"]

static func bundle_icon(kind:String) -> Texture2D:
	if kind not in ["long","short","broken"]:return null
	var key:="bundle_"+kind
	if not cache.has(key):
		var img:=_blank(48,48)
		_ellipse(img,24,40,15,3,SHADOW)
		match kind:
			"long":_bundle(img,15,5,18,34)
			"short":_bundle(img,13,15,22,23)
			"broken":
				_bundle(img,11,14,11,17)
				_bundle(img,25,23,10,13)
				for spot:Vector2i in [Vector2i(15,17),Vector2i(18,28),Vector2i(30,26),Vector2i(32,33)]:
					_r(img,spot.x,spot.y,2,2,WOOD_DK)
		cache[key]=ImageTexture.create_from_image(img)
	return cache[key]

## 家園擺放用：杯墊放在小木墊上（32x32）。
static func placed_sprite() -> Texture2D:
	if cache.has("placed"):return cache["placed"]
	var img:=_blank(32,32)
	_r(img,3,26,26,3,SHADOW)
	_r(img,6,21,20,6,OUT)
	_r(img,7,22,18,4,WOOD_LT)
	_r(img,7,22,18,1,PLANK_LT)
	_r(img,7,25,18,1,WOOD)
	_coaster(img,16,16,11)
	cache["placed"]=ImageTexture.create_from_image(img)
	return cache["placed"]

# ---------- palette & weaving ----------
static func _palette(pattern_id:String) -> Dictionary:
	var id:=pattern_id.to_lower()
	if id.find("herring")>=0 or id.find("zigzag")>=0 or pattern_id.find("人字")>=0 or id.find("renzi")>=0:
		return {"hi":RUSH_LT,"lo":RUSH_DK,"accent":RUSH_GREEN_DK,"edge":Color("5f7a2e")}
	if id=="return" or id.find("hui")>=0 or id.find("square")>=0 or id.find("check")>=0 or pattern_id.find("回")>=0:
		return {"hi":RUSH_LT,"lo":RUSH_DK,"accent":RUST,"edge":Color("8a3f2c")}
	return {"hi":RUSH_LT,"lo":RUSH,"accent":RUSH_DK,"edge":WOOD}

static func _weave_row(img:Image,x:int,y:int,w:int,h:int,move:String,palette:Dictionary,row:int,pattern_id:String,cell:int=7) -> void:
	var over:bool=move=="over"
	var count:int=maxi(int(ceil(float(w)/float(cell))),1)
	var id:=pattern_id.to_lower()
	var herring:bool=id.find("herring")>=0 or pattern_id.find("人字")>=0 or id.find("renzi")>=0 or id.find("zigzag")>=0
	var hui:bool=id=="return" or id.find("hui")>=0 or pattern_id.find("回")>=0 or id.find("square")>=0 or id.find("check")>=0
	for c in count:
		var on:bool=(c%2==0)==over
		var col:Color=palette.hi if on else palette.lo
		if herring and on and (c+row)%4==0:col=palette.accent
		if hui and (c==0 or c==count-1) and on:col=palette.accent
		var cw:int=mini(cell,w-c*cell)
		_r(img,x+c*cell,y,cw,h,col)
		# 每格一條細縫，看得出一束一束的草。
		if h>=3 and cw>=3:_r(img,x+c*cell+cw-1,y,1,h,Color(0,0,0,0.16))
	if h>=4:_r(img,x,y+h-1,w,1,Color(0,0,0,0.14))

static func _coaster(img:Image,cx:int,cy:int,r:int) -> void:
	_ellipse(img,cx,cy+1,r+1,r,OUT)
	_ellipse(img,cx,cy,r,r-1,RUSH_DK)
	_ellipse(img,cx,cy,r-1,r-2,RUSH)
	# 同心編紋：四個環交替。
	for ring in 4:
		var rr:int=r-3-ring*3
		if rr<2:break
		var col:Color=RUSH_LT if ring%2==0 else RUSH_DK
		for a in 72:
			var ang:=float(a)/72.0*TAU
			_px(img,cx+int(round(cos(ang)*float(rr))),cy+int(round(sin(ang)*float(rr)*0.92)),col)
	_ellipse(img,cx,cy,2,2,RUSH_GREEN_DK)
	_px(img,cx-1,cy-1,RUSH_GREEN_LT)
	for a in 12:
		var ang:=float(a)/12.0*TAU
		_px(img,cx+int(round(cos(ang)*float(r-1))),cy+int(round(sin(ang)*float(r-2))),RUSH_LT if a%2==0 else RUSH_DK)

# ---------- primitives ----------
static func _blank(w:int,h:int) -> Image:
	var img:=Image.create_empty(w,h,false,Image.FORMAT_RGBA8)
	img.fill(Color(0,0,0,0))
	return img

static func _r(img:Image,x:int,y:int,w:int,h:int,c:Color) -> void:
	if w<=0 or h<=0:return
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
			if float(x*x)/float(maxi(rx*rx,1))+float(y*y)/float(maxi(ry*ry,1))<=1.0:_px(img,cx+x,cy+y,c)

## 有外框的方塊：fill 為底色，lt 為上緣亮邊，dk 為下緣暗邊。
static func _box(img:Image,x:int,y:int,w:int,h:int,fill:Color,lt:Color,dk:Color) -> void:
	_r(img,x-1,y-1,w+2,h+2,OUT)
	_r(img,x,y,w,h,fill)
	_r(img,x,y,w,1,lt)
	_r(img,x,y+h-1,w,1,dk)

static func _cell_px(cell:Vector2i) -> Vector2i:
	return (cell-ORIGIN)*CELL

static func _rect_px(cells:Rect2i) -> Rect2i:
	return Rect2i((cells.position-ORIGIN)*CELL,cells.size*CELL)

static func _bundle(img:Image,x:int,y:int,w:int,h:int) -> void:
	_r(img,x-1,y-1,w+2,h+2,OUT)
	_r(img,x,y,w,h,RUSH)
	for i in range(1,w-1,3):_r(img,x+i,y+1,1,h-2,RUSH_LT)
	for i in range(2,w-1,4):_r(img,x+i,y+3,1,h-5,RUSH_DK)
	_r(img,x,y+h/2-2,w,3,OUT)
	_r(img,x,y+h/2-1,w,1,RUSH_GREEN_DK)

# ---------- ground ----------
static func _grass(img:Image,tiles:Image) -> void:
	for cy in H/CELL:
		for cx in W/CELL:
			var ox:=cx*CELL
			var oy:=cy*CELL
			img.blit_rect(tiles,GRASS_TILE,Vector2i(ox,oy))
			for i in 9:
				var x:=ox+int(_h(cx*13+i,cy+5)*float(CELL))
				var y:=oy+int(_h(cx+7,cy*11+i)*float(CELL))
				var v:=_h(x,y)
				if v>0.66:
					_px(img,x,y,GRASS_D)
					_px(img,x,y-1,GRASS_D)
					_px(img,x+1,y-2,GRASS_B)
				elif v>0.33:_px(img,x,y,GRASS_C);_px(img,x+1,y,GRASS_C)
				else:_px(img,x,y,GRASS_B);_px(img,x,y+1,GRASS_B)
			if _h(cx,cy*3)>0.86:
				var fx:=ox+int(_h(cx,cy)*26.0)+3
				var fy:=oy+int(_h(cy,cx)*26.0)+3
				_px(img,fx,fy,Color("f3e6b0"))
				_px(img,fx+1,fy,Color("e8c24a"))

static func _verge_row(img:Image,tiles:Image) -> void:
	# 最下一列（區外邊緣取樣用）：乾淨的草地。
	var y0:int=H-CELL
	for cx in W/CELL:
		img.blit_rect(tiles,GRASS_TILE,Vector2i(cx*CELL,y0))
		for i in 7:
			var x:=cx*CELL+int(_h(cx+i,91)*30.0)
			var y:=y0+int(_h(i,cx+3)*30.0)
			_px(img,x,y,GRASS_D if i%2==0 else GRASS_C)
			_px(img,x,y-1,GRASS_B)

static func _paddies(img:Image) -> void:
	# 南側的青藺草田（有水光），只是風景。
	for rect:Rect2i in [Rect2i(14,33,22,5),Rect2i(39,34,19,4)]:
		var px:=_rect_px(rect)
		_r(img,px.position.x-2,px.position.y-2,px.size.x+4,px.size.y+4,WOOD_DK)
		_r(img,px.position.x,px.position.y,px.size.x,px.size.y,WATER)
		for i in 60:
			var x:=px.position.x+int(_h(i,rect.position.x)*float(px.size.x-6))
			var y:=px.position.y+int(_h(rect.position.y,i)*float(px.size.y-3))
			_r(img,x,y,6,1,WATER_LT)
		for tx in range(px.position.x+4,px.position.x+px.size.x-6,9):
			for ty in range(px.position.y+6,px.position.y+px.size.y-8,18):
				var jit:=int(_h(tx,ty)*4.0)
				_tuft(img,tx+jit,ty+int(_h(ty,tx)*5.0))

static func _tuft(img:Image,x:int,y:int) -> void:
	# 一叢直立的青藺草。
	for i in 5:
		var lean:=i-2
		for j in 14:
			var xx:=x+i*2+int(float(lean)*float(j)/10.0)
			var col:Color=RUSH_GREEN_DK if (i+j)%5==0 else (RUSH_GREEN if j>3 else RUSH_GREEN_LT)
			_px(img,xx,y-j,col)
	_r(img,x-1,y+1,12,2,Color(0,0,0,0.18))

static func _trail(img:Image,tiles:Image) -> void:
	var shop:Rect2i=Rect2i(41,23,10,9)
	for cx in range(13,59):
		if cx>=shop.position.x and cx<shop.end.x:continue
		for cy in range(27,30):
			var o:=_cell_px(Vector2i(cx,cy))
			img.blit_rect(tiles,DIRT_TILE,o)
			for i in 14:
				var x:=o.x+int(_h(cx*5+i,cy)*30.0)
				var y:=o.y+int(_h(cx,cy*7+i)*30.0)
				var v:=_h(x,y+9)
				_px(img,x,y,EARTH_DK if v>0.5 else EARTH_LT)
				if v>0.82:_r(img,x,y,2,1,EARTH_DK)
	# 不規則的路緣：上下兩排草邊侵入。
	var x_start:=(13-ORIGIN.x)*CELL
	var x_end:=(59-ORIGIN.x)*CELL
	var top:=(27-ORIGIN.y)*CELL
	var bottom:=(30-ORIGIN.y)*CELL
	for x in range(x_start,x_end):
		if x>=(41-ORIGIN.x)*CELL and x<(51-ORIGIN.x)*CELL:continue
		var wob:int=2+int(round(sin(float(x)*0.05)*2.0))+int(_h(x/3,5)*3.0)
		var wob2:int=2+int(round(sin(float(x)*0.07+2.0)*2.0))+int(_h(x/3,6)*3.0)
		var column:=posmod(x,CELL)
		img.blit_rect(tiles,Rect2i(column,0,1,wob),Vector2i(x,top))
		img.blit_rect(tiles,Rect2i(column,CELL-wob2,1,wob2),Vector2i(x,bottom-wob2))
	# 分草架到主路的小徑。
	for cy in range(25,27):
		var o:=_cell_px(Vector2i(29,cy))
		img.blit_rect(tiles,Rect2i(4,CELL,CELL-8,CELL),o+Vector2i(4,0))
		for i in 8:_px(img,o.x+5+int(_h(i,cy)*(CELL-10)),o.y+int(_h(cy,i)*CELL),EARTH_DK)

static func _field(img:Image) -> void:
	var rect:=Rect2i(24,17,11,9)
	var px:=_rect_px(rect)
	_r(img,px.position.x-3,px.position.y-3,px.size.x+6,px.size.y+6,WOOD_DK)
	_r(img,px.position.x,px.position.y,px.size.x,px.size.y,SOIL)
	for i in 220:
		var x:=px.position.x+int(_h(i,3)*float(px.size.x-2))
		var y:=px.position.y+int(_h(5,i)*float(px.size.y-2))
		_px(img,x,y,SOIL_DK if i%2==0 else SOIL_LT)
	# 六排平攤曬乾的藺草，每排兩條草墊帶。
	for row in 6:
		var ry:=px.position.y+row*CELL
		for band in 2:
			var by:=ry+3+band*15
			_r(img,px.position.x+4,by-1,px.size.x-8,13,OUT)
			_r(img,px.position.x+5,by,px.size.x-10,11,RUSH)
			for k in range(px.position.x+6,px.position.x+px.size.x-8,3):
				var tone:=_h(k,by)
				if tone>0.5:_r(img,k,by+1,1,9,RUSH_LT)
				elif tone>0.18:_r(img,k,by+2,1,8,RUSH_DK)
			_r(img,px.position.x+5,by+10,px.size.x-10,1,RUSH_DK)
			# 草墊帶中段一道捆繩，表示成束。
			for k in range(px.position.x+40,px.position.x+px.size.x-20,70):
				_r(img,k,by,2,11,RUSH_GREEN_DK)
	# 第 7 排是還沒割下的青藺草，立在田埂。
	var gy:=px.position.y+6*CELL
	for k in range(px.position.x+8,px.position.x+px.size.x-12,11):
		_tuft(img,k,gy+CELL-8-int(_h(k,gy)*4.0))
	# 木樁與圍繩（南側留開口）。
	for k in range(px.position.x-3,px.position.x+px.size.x+3,32):
		_post(img,k,px.position.y-12)
	for yy in range(px.position.y,px.position.y+px.size.y-CELL,CELL):
		_post(img,px.position.x-6,yy+8)
		_post(img,px.position.x+px.size.x+1,yy+8)
	# 分草架（(28..30,24)）：木桌上三個籃子（編織／填芯／回田）。
	var t:=_rect_px(Rect2i(28,24,3,1))
	_r(img,t.position.x+4,t.position.y+24,t.size.x-8,5,SHADOW)
	_box(img,t.position.x+4,t.position.y+9,t.size.x-8,13,PLANK,PLANK_LT,PLANK_DK)
	for lx in [t.position.x+8,t.position.x+t.size.x-14]:
		_box(img,lx,t.position.y+22,5,9,WOOD,WOOD_LT,WOOD_DK)
	var bins:=[RUSH,RUSH_LT,RUSH_DK]
	for i in 3:
		var bx:=t.position.x+10+i*26
		_r(img,bx-1,t.position.y+1,22,13,OUT)
		_r(img,bx,t.position.y+2,20,11,bins[i])
		_r(img,bx,t.position.y+2,20,3,Color(1,1,1,0.18))
		for k in range(2,19,4):_r(img,bx+k,t.position.y+5,1,8,RUSH_DK)
		# 籃內露出的草：長、短、斷。
		if i==0:
			for k in 5:_r(img,bx+3+k*3,t.position.y-5,1,9,RUSH_LT)
		elif i==1:
			for k in 5:_r(img,bx+3+k*3,t.position.y-1,1,5,RUSH_LT)
		else:
			for k in 4:_r(img,bx+3+k*4,t.position.y,2,2,RUST)
	# 曬草 A 字架。
	var a:=_rect_px(Rect2i(25,24,2,2))
	_r(img,a.position.x+6,a.position.y+52,50,5,SHADOW)
	for k in [8,44]:
		_r(img,a.position.x+k-1,a.position.y+8,6,46,OUT)
		_r(img,a.position.x+k,a.position.y+8,4,45,WOOD)
	_r(img,a.position.x+6,a.position.y+14,44,4,OUT)
	_r(img,a.position.x+7,a.position.y+15,42,2,WOOD_LT)
	for k in range(10,44,5):
		_r(img,a.position.x+k,a.position.y+17,3,26-int(_h(k,2)*8.0),RUSH)
		_r(img,a.position.x+k,a.position.y+17,1,20,RUSH_LT)
	# 草堆。
	var s:=_rect_px(Rect2i(32,24,2,2))
	for i in 3:
		_ellipse(img,s.position.x+16+i*13,s.position.y+40-i*3,15,9,OUT)
		_ellipse(img,s.position.x+16+i*13,s.position.y+39-i*3,14,8,RUSH)
		_r(img,s.position.x+6+i*13,s.position.y+35-i*3,18,1,RUSH_LT)
		_r(img,s.position.x+8+i*13,s.position.y+41-i*3,18,1,RUSH_DK)

static func _post(img:Image,x:int,y:int) -> void:
	_r(img,x-1,y-1,6,22,OUT)
	_r(img,x,y,4,20,WOOD)
	_r(img,x,y,1,20,WOOD_LT)
	_r(img,x,y,4,2,WOOD_LT)

static func _house(img:Image) -> void:
	# 巷口的兩層磚屋：北側遠景（不擋路）。
	var o:=_rect_px(Rect2i(47,14,9,4))
	_r(img,o.position.x+4,o.position.y+o.size.y-4,o.size.x,6,SHADOW)
	_r(img,o.position.x-1,o.position.y+31,o.size.x+2,o.size.y-30,OUT)
	_r(img,o.position.x,o.position.y+32,o.size.x,o.size.y-32,PLASTER)
	for i in range(0,o.size.x,32):_r(img,o.position.x+i,o.position.y+32,2,o.size.y-32,PLASTER_DK)
	for wx in [18,98,178,238]:
		_box(img,o.position.x+wx,o.position.y+56,28,34,Color("3c5560"),Color("5a7885"),Color("27393f"))
		_r(img,o.position.x+wx+13,o.position.y+56,2,34,OUT)
	_box(img,o.position.x+130,o.position.y+60,34,o.size.y-60,WOOD,WOOD_LT,WOOD_DK)
	# 屋瓦。
	_r(img,o.position.x-9,o.position.y,o.size.x+18,34,OUT)
	for ty in range(0,32,6):
		var col:Color=TILE if (ty/6)%2==0 else TILE_LT
		_r(img,o.position.x-8,o.position.y+1+ty,o.size.x+16,5,col)
		for tx in range(-8,o.size.x+8,8):_r(img,o.position.x+tx,o.position.y+1+ty,1,5,TILE_DK)
	_r(img,o.position.x-8,o.position.y+31,o.size.x+16,2,TILE_DK)

static func _trees(img:Image) -> void:
	var spots:Array[Vector2i]=[Vector2i(13,14),Vector2i(16,16),Vector2i(20,14),Vector2i(44,15),Vector2i(58,16),Vector2i(58,22),Vector2i(13,36),Vector2i(14,41),Vector2i(26,41),Vector2i(38,42),Vector2i(52,42),Vector2i(58,41),Vector2i(57,31),Vector2i(13,21)]
	for cell in spots:
		var o:=_cell_px(cell)+Vector2i(16,22)
		_r(img,o.x-12,o.y+10,26,6,SHADOW)
		_r(img,o.x-3,o.y-4,7,18,OUT)
		_r(img,o.x-2,o.y-4,5,17,WOOD)
		_ellipse(img,o.x,o.y-14,19,15,OUT)
		_ellipse(img,o.x,o.y-15,18,14,Color("5f8a3e"))
		_ellipse(img,o.x-5,o.y-19,10,7,Color("7aa64e"))
		_ellipse(img,o.x+8,o.y-9,7,5,Color("4a7332"))
		for i in 10:_px(img,o.x-14+int(_h(i,cell.x)*28.0),o.y-24+int(_h(cell.y,i)*18.0),Color("a3c466"))

static func _workshop(img:Image) -> void:
	var shop:=Rect2i(41,23,10,9)
	var px:=_rect_px(shop)
	# 地面陰影。
	_r(img,px.position.x+6,px.position.y+px.size.y-2,px.size.x,10,SHADOW)
	# 室內木地板（x42..49, y24..30）＋西側門檻（x41）。
	var floor_px:=_rect_px(Rect2i(42,24,8,7))
	_r(img,floor_px.position.x,floor_px.position.y,floor_px.size.x,floor_px.size.y,PLANK)
	for y in range(0,floor_px.size.y,16):
		_r(img,floor_px.position.x,floor_px.position.y+y,floor_px.size.x,1,PLANK_DK)
		for k in range(0,floor_px.size.x,44):
			_r(img,floor_px.position.x+(k+(y*3)%44),floor_px.position.y+y,1,16,PLANK_DK)
	for i in 70:
		_px(img,floor_px.position.x+int(_h(i,41)*float(floor_px.size.x)),floor_px.position.y+int(_h(41,i)*float(floor_px.size.y)),PLANK_LT)
	var sill:=_rect_px(Rect2i(41,24,1,7))
	_r(img,sill.position.x,sill.position.y,CELL,sill.size.y,EARTH)
	_r(img,sill.position.x+8,sill.position.y,3,sill.size.y,EARTH_DK)
	for i in 16:_px(img,sill.position.x+int(_h(i,2)*30.0),sill.position.y+int(_h(2,i)*float(sill.size.y)),EARTH_LT)
	# 北牆（屋頂瓦片帶）。
	var north:=_rect_px(Rect2i(41,23,10,1))
	_r(img,north.position.x-4,north.position.y-3,north.size.x+8,CELL+3,OUT)
	for ty in range(0,CELL,8):
		var col:Color=TILE if (ty/8)%2==0 else TILE_LT
		_r(img,north.position.x-3,north.position.y+ty-1,north.size.x+6,8,col)
		for tx in range(-3,north.size.x+3,10):_r(img,north.position.x+tx+(ty%16)/2,north.position.y+ty-1,1,8,TILE_DK)
	_r(img,north.position.x-3,north.position.y+CELL-4,north.size.x+6,3,TILE_DK)
	# 東牆與南牆：竹篾與木板牆。
	var east:=_rect_px(Rect2i(50,24,1,7))
	_r(img,east.position.x-1,east.position.y,CELL+1,east.size.y,OUT)
	_r(img,east.position.x,east.position.y,CELL,east.size.y,WOOD)
	for k in range(0,CELL,6):_r(img,east.position.x+k,east.position.y,1,east.size.y,WOOD_DK)
	_r(img,east.position.x,east.position.y,3,east.size.y,WOOD_LT)
	var south:=_rect_px(Rect2i(41,31,10,1))
	_r(img,south.position.x-1,south.position.y-1,south.size.x+2,CELL+2,OUT)
	_r(img,south.position.x,south.position.y,south.size.x,CELL,WOOD)
	for k in range(0,south.size.x,16):_r(img,south.position.x+k,south.position.y,1,CELL,WOOD_DK)
	_r(img,south.position.x,south.position.y,south.size.x,3,WOOD_LT)
	_r(img,south.position.x,south.position.y+CELL-3,south.size.x,3,WOOD_DK)
	# 門柱與簷下橫梁（西側開口）。
	for y in [north.position.y+CELL-6,south.position.y-4]:
		_box(img,px.position.x-3,y,12,14,WOOD_LT,PLANK_LT,WOOD)
	# 織架（44..46, 24..26）。
	var loom:=_rect_px(LOOM_RECT)
	_r(img,loom.position.x+4,loom.position.y+loom.size.y-6,loom.size.x-6,8,SHADOW)
	for x in [4,84]:
		_r(img,loom.position.x+x-1,loom.position.y+2,10,loom.size.y-4,OUT)
		_r(img,loom.position.x+x,loom.position.y+3,8,loom.size.y-6,WOOD)
		_r(img,loom.position.x+x,loom.position.y+3,2,loom.size.y-6,WOOD_LT)
	_box(img,loom.position.x+2,loom.position.y+3,92,9,WOOD_LT,PLANK_LT,WOOD)
	_box(img,loom.position.x+2,loom.position.y+loom.size.y-14,92,9,WOOD_LT,PLANK_LT,WOOD)
	# 經線（直的淺色線）。
	_r(img,loom.position.x+18,loom.position.y+12,60,loom.size.y-26,Color("c9b98e"))
	for k in range(19,78,3):_r(img,loom.position.x+k,loom.position.y+12,1,loom.size.y-26,CLOTH)
	for k in range(20,78,6):_r(img,loom.position.x+k,loom.position.y+12,1,loom.size.y-26,PLANK_DK)
	# 打緯梳與已卷起的席面（織架上端）。
	_box(img,loom.position.x+16,loom.position.y+13,64,5,RUSH_DK,RUSH,WOOD)
	# 小凳（織者座位 (45,27)）。
	var stool:=_cell_px(Vector2i(45,27))
	_r(img,stool.x+6,stool.y+22,22,5,SHADOW)
	_box(img,stool.x+8,stool.y+10,16,5,WOOD_LT,PLANK_LT,WOOD)
	_box(img,stool.x+9,stool.y+15,3,10,WOOD,WOOD_LT,WOOD_DK)
	_box(img,stool.x+20,stool.y+15,3,10,WOOD,WOOD_LT,WOOD_DK)
	# 西南角的藺草捆與斜靠的成品席。
	var corner:=_rect_px(Rect2i(42,29,2,2))
	for i in 3:_bundle(img,corner.position.x+6+i*17,corner.position.y+10+(i%2)*3,13,34)
	var mats:=_rect_px(Rect2i(48,28,2,3))
	for i in 3:
		_r(img,mats.position.x+4+i*7,mats.position.y+6,7,78,OUT)
		_r(img,mats.position.x+5+i*7,mats.position.y+7,5,76,RUSH if i%2==0 else RUSH_LT)
		for k in range(10,80,6):_r(img,mats.position.x+5+i*7,mats.position.y+k,5,1,RUSH_DK)
	# 北牆下的置物架：線軸與籃子。
	var rack:=_rect_px(Rect2i(42,24,2,1))
	_box(img,rack.position.x+2,rack.position.y+4,58,6,PLANK,PLANK_LT,PLANK_DK)
	for i in 4:
		_r(img,rack.position.x+5+i*14,rack.position.y-8,10,12,OUT)
		_r(img,rack.position.x+6+i*14,rack.position.y-7,8,10,[RUSH_LT,TEAL,RUST,RUSH_GREEN][i])

static func _stack_rack(img:Image) -> void:
	var o:=_rect_px(STACK_RECT)
	_r(img,o.position.x+4,o.position.y+o.size.y-4,o.size.x-4,6,SHADOW)
	for x in [2,o.size.x-9]:
		_box(img,o.position.x+x,o.position.y+4,7,o.size.y-6,WOOD,WOOD_LT,WOOD_DK)
	_box(img,o.position.x+2,o.position.y+4,o.size.x-4,6,WOOD_LT,PLANK_LT,WOOD)
	_box(img,o.position.x+2,o.position.y+o.size.y-12,o.size.x-4,8,PLANK,PLANK_LT,PLANK_DK)
	# 四個格位的背板。
	for i in 4:
		_r(img,o.position.x+10+i*21,o.position.y+10,19,o.size.y-24,Color("6f4a2a"))

static func _hanging_rack(img:Image) -> void:
	var o:=_rect_px(RACK_RECT)
	_r(img,o.position.x+6,o.position.y+o.size.y-4,o.size.x-6,7,SHADOW)
	for x in [4,o.size.x-14]:
		_box(img,o.position.x+x,o.position.y+6,10,o.size.y-8,WOOD,WOOD_LT,WOOD_DK)
		_box(img,o.position.x+x-3,o.position.y+o.size.y-8,16,6,WOOD_LT,PLANK_LT,WOOD)
	_box(img,o.position.x+2,o.position.y+14,o.size.x-4,8,WOOD_LT,PLANK_LT,WOOD)
	# 橫梁上的小旗與繩。
	for i in 5:
		var fx:=o.position.x+20+i*20
		_r(img,fx,o.position.y+22,8,12,OUT)
		_r(img,fx+1,o.position.y+23,6,10,[TEAL,RUST,RUSH_LT,RUSH_GREEN,TEAL][i])
	# 架下石板路面。
	for i in 4:_r(img,o.position.x+20+i*24,o.position.y+o.size.y-2,14,2,EARTH_DK)

static func _signs(img:Image) -> void:
	# 站牌 (15,26..28)：藍底公車牌。
	var s:=_cell_px(Vector2i(15,26))
	_r(img,s.x+6,s.y+CELL*2+8,22,5,SHADOW)
	_box(img,s.x+14,s.y+16,5,CELL*2-4,WOOD,WOOD_LT,WOOD_DK)
	_box(img,s.x+3,s.y+2,28,22,Color("2f6f8f"),Color("5aa0bf"),Color("1d4a61"))
	_r(img,s.x+6,s.y+7,22,10,CLOTH)
	_r(img,s.x+8,s.y+9,18,6,Color("2f6f8f"))
	_r(img,s.x+9,s.y+16,4,3,OUT)
	_r(img,s.x+21,s.y+16,4,3,OUT)
	_r(img,s.x+10,s.y+11,3,2,CLOTH)
	_r(img,s.x+15,s.y+11,3,2,CLOTH)
	_r(img,s.x+20,s.y+11,3,2,CLOTH)
	# 長椅。
	var b:=_cell_px(Vector2i(16,27))
	_box(img,b.x+4,b.y+14,26,6,PLANK,PLANK_LT,PLANK_DK)
	_box(img,b.x+6,b.y+20,3,8,WOOD,WOOD_LT,WOOD_DK)
	_box(img,b.x+25,b.y+20,3,8,WOOD,WOOD_LT,WOOD_DK)
	# 導覽牌 (20,26..27)：木板上畫藺草葉與草墊。
	var g:=_cell_px(Vector2i(19,26))
	_r(img,g.x+14,g.y+CELL*2-6,36,6,SHADOW)
	for x in [10,48]:_box(img,g.x+x,g.y+22,6,38,WOOD,WOOD_LT,WOOD_DK)
	_box(img,g.x+4,g.y+2,56,36,PLANK,PLANK_LT,PLANK_DK)
	_box(img,g.x+8,g.y+6,48,28,Color("f1e5c0"),CLOTH,Color("d5c597"))
	for i in 5:
		_r(img,g.x+14+i*3,g.y+10,2,20,RUSH_GREEN)
		_r(img,g.x+14+i*3,g.y+10,1,8,RUSH_GREEN_LT)
	for i in 4:
		_r(img,g.x+36,g.y+10+i*5,16,4,RUSH if i%2==0 else RUSH_DK)

# ---------- masters ----------
static func _alan(img:Image,pose:int) -> void:
	# 阿蘭師：灰白髮髻、深棕圍裙。
	var skin:=Color("e8bf98")
	_ellipse(img,16,45,9,2,SHADOW)
	_r(img,10,37,5,8,OUT)
	_r(img,17,37,5,8,OUT)
	_r(img,11,38,3,6,Color("4a3a2e"))
	_r(img,18,38,3,6,Color("4a3a2e"))
	_r(img,9,44,6,2,OUT)
	_r(img,17,44,6,2,OUT)
	_r(img,7,22,18,17,OUT)
	_r(img,8,23,16,15,Color("d9c8a0"))
	_r(img,10,27,12,11,Color("7b5538"))
	_r(img,10,27,12,1,Color("9c7048"))
	_r(img,15,27,2,11,Color("5d3f28"))
	var hand_y:=30+pose*2
	_r(img,4,23+pose,4,9,OUT)
	_r(img,24,23+pose,4,9,OUT)
	_r(img,5,24+pose,2,7,Color("d9c8a0"))
	_r(img,25,24+pose,2,7,Color("d9c8a0"))
	_r(img,4,hand_y,4,3,skin)
	_r(img,24,hand_y,4,3,skin)
	_ellipse(img,16,14,8,9,OUT)
	_ellipse(img,16,14,7,8,skin)
	_r(img,9,5,14,6,OUT)
	_ellipse(img,16,8,7,5,Color("dcdcd8"))
	_ellipse(img,16,3,4,3,OUT)
	_ellipse(img,16,3,3,2,Color("e8e8e4"))
	_r(img,9,9,14,2,Color("c8c8c4"))
	_r(img,12,14,2,2,OUT)
	_r(img,19,14,2,2,OUT)
	_r(img,14,19,5,1,Color("a8644c"))
	_r(img,9,16,2,2,Color("e29a86"))
	_r(img,22,16,2,2,Color("e29a86"))

static func _xiuzhi(img:Image,pose:int) -> void:
	# 秀枝姨：黑髮、橘紅頭巾、藍綠上衣。
	var skin:=Color("e2b48a")
	_ellipse(img,16,45,9,2,SHADOW)
	_r(img,10,36,5,9,OUT)
	_r(img,17,36,5,9,OUT)
	_r(img,11,37,3,7,Color("34495a"))
	_r(img,18,37,3,7,Color("34495a"))
	_r(img,9,44,6,2,OUT)
	_r(img,17,44,6,2,OUT)
	_r(img,7,22,18,16,OUT)
	_r(img,8,23,16,14,TEAL)
	_r(img,8,23,16,2,Color("63b0a6"))
	_r(img,8,34,16,3,Color("2e6f67"))
	var hand_y:=30+pose*2
	_r(img,4,23+pose,4,9,OUT)
	_r(img,24,23+pose,4,9,OUT)
	_r(img,5,24+pose,2,7,TEAL)
	_r(img,25,24+pose,2,7,TEAL)
	_r(img,4,hand_y,4,3,skin)
	_r(img,24,hand_y,4,3,skin)
	_ellipse(img,16,14,8,9,OUT)
	_ellipse(img,16,14,7,8,skin)
	_ellipse(img,16,9,8,6,OUT)
	_ellipse(img,16,9,7,5,Color("2b2420"))
	_r(img,8,3,16,6,OUT)
	_r(img,9,4,14,4,Color("d9622f"))
	_r(img,9,4,14,1,Color("f0905a"))
	_r(img,22,6,4,5,OUT)
	_r(img,22,7,3,3,Color("d9622f"))
	_r(img,12,14,2,2,OUT)
	_r(img,19,14,2,2,OUT)
	_r(img,14,19,5,1,Color("a8503e"))
	_r(img,9,16,2,2,Color("e8907c"))
	_r(img,22,16,2,2,Color("e8907c"))
