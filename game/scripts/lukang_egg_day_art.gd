extends RefCounted
## 彰化・鹿港老街午時立蛋的程式繪製美術（原創縮編老街；紅磚主街、曲巷、合院廣場，不描摹真實街屋或店家）。
## 靜態底圖一次畫成 Image 並快取；動態疊圖（銅鑼擺動、鑼聲光圈、桌面蛋數）由 draw_cell 逐格疊畫。
## still=true（減少動態／拍照）時完全靜態。32px 格、32x48 人物、32px 圖示。

const Rules=preload("res://scripts/lukang_egg_day.gd")
const TEA_SHOP:=preload("res://assets/life-art/lukang-brick-shop.png")
const CELL:=32
const BOUNDS:=Rules.BOUNDS
const W:=60*32
const H:=40*32
const OUT:=Color("3a2a1a")
const BRICK:=[Color("b4573d"),Color("a14b35"),Color("c56a4a"),Color("ad5239")]
const MORTAR:=Color("7e4636")
const LANE_BRICK:=[Color("a85039"),Color("964532"),Color("b85f45"),Color("a04b36")]
const FLAG:=[Color("d4c6a6"),Color("cbbd9c"),Color("dccfb2"),Color("c4b694")]
const FLAG_JOINT:=Color("a89a7c")
const EARTH:=Color("c9a877")
const EARTH_DK:=Color("b08e5e")
const GRASS_C:=Color("8fa24f")
const CURB:=Color("9c8f78")
const CURB_LT:=Color("c2b69a")
const ROOF:=Color("a8432f")
const ROOF_LT:=Color("c46346")
const ROOF_DK:=Color("78301f")
const WALL:=Color("9c4733")
const WALL_DK:=Color("6e2f22")
const TRIM:=Color("e8d8b4")
const PLASTER:=Color("e6d3ad")
const WOOD:=Color("8a5a30")
const WOOD_LT:=Color("b07a44")
const WOOD_DK:=Color("57351b")
const PLANK:=Color("c79a62")
const PLANK_LT:=Color("dcb77c")
const LACQUER:=Color("9a2f25")
const LACQUER_LT:=Color("c4483a")
const BRONZE:=Color("c8923a")
const BRONZE_LT:=Color("ebc474")
const BRONZE_DK:=Color("8a5e22")
const EGG:=Color("f3e6c8")
const EGG_SHADE:=Color("d6c196")
const EGG_LIGHT:=Color("fff8e6")
const ALLEY:=Rect2i(12,20,16,4)             # 西側小巷（磚地，連到曲巷）
const GATE:=Rect2i(34,28,2,2)               # 合院側門
const WALL_RECTS:=[5,6,7]                   # BUILDINGS 中的合院低牆序號
const PHASES_FESTIVAL:=["open","makeup"]
static var cache:Dictionary={}

# ---------------------------------------------------------------- public API
static func texture() -> Texture2D:
	if cache.has("ground"):return cache["ground"]
	var img:=Image.create_empty(W,H+CELL,false,Image.FORMAT_RGBA8)
	for ly in BOUNDS.size.y:
		for lx in BOUNDS.size.x:
			_cell(img,Vector2i(lx+BOUNDS.position.x,ly+BOUNDS.position.y),lx*CELL,ly*CELL)
	for i in 8:_grass_tile(img,i*CELL,H,i)
	for i in Rules.BUILDINGS.size():
		if i in WALL_RECTS:_low_wall(img,Rules.BUILDINGS[i])
		else:_house(img,Rules.BUILDINGS[i])
	_station(img)
	_shuttle(img)
	_board(img)
	_table(img,Rules.SITE_CELLS["west"],0)
	_table(img,Rules.SITE_CELLS["east"],1)
	_stall(img)
	_plinth(img,Rules.SITE_CELLS["gong"])
	cache["ground"]=ImageTexture.create_from_image(img)
	return cache["ground"]

## 世界格 p 在底圖上的來源矩形（區外用最下方預留的草地列）。
static func ground_source(p:Vector2i) -> Rect2:
	if BOUNDS.has_point(p):return Rect2(Vector2(p-BOUNDS.position)*float(CELL),Vector2(CELL,CELL))
	return Rect2(Vector2(posmod(p.x,8),40)*float(CELL),Vector2(CELL,CELL))

static func host_id_of(public:Dictionary) -> String:
	var host:Variant=public.get("host",{})
	var id:String=str(host.get("id","")) if host is Dictionary else ""
	if Rules.HOST_NAMES.has(id):return id
	return Rules.host_for(maxi(int(public.get("year",1)),1))

static func is_festival(public:Dictionary) -> bool:
	return str(public.get("phase","")) in PHASES_FESTIVAL

static func gong_active(public:Dictionary) -> bool:
	var flag:Variant=public.get("gong",false)
	return flag is bool and flag

## 一張桌子目前的公開蛋數（缺資料＝0）；只有數字，沒有任何玩家資訊。
static func table_count(public:Dictionary,table:String) -> int:
	var tables:Variant=public.get("tables",{})
	var entry:Variant=tables.get(table,{}) if tables is Dictionary else {}
	if not entry is Dictionary:return 0
	return clampi(int(entry.get("balanced",0)),0,999)

## 世界格 p 的動態疊圖。at 是該格左上角的螢幕座標；still 為 true 時完全靜態。
static func draw_cell(canvas:CanvasItem,at:Vector2,p:Vector2i,public:Dictionary,time:float,still:bool) -> void:
	var t:=0.0 if still else time
	var ringing:=gong_active(public)
	if p==Rules.SITE_CELLS["gong"]:
		var frame:=0
		if ringing and not still:frame=[0,1,2,3][int(t*5.0)%4]
		if ringing:_gong_rings(canvas,at,t,still)
		canvas.draw_texture(gong_frame(frame),at+Vector2(0,-16))
	for table:String in Rules.TABLES:
		if p==Rules.SITE_CELLS[table]:_table_eggs(canvas,at,table_count(public,table))

## 主持人：站在 HOST_CELL；呼叫端決定要不要畫（區域內固定在場）。
static func draw_host(canvas:CanvasItem,at:Vector2,public:Dictionary,time:float,still:bool) -> void:
	var bob:=0.0 if still else roundf(0.8*sin(time*1.6))
	canvas.draw_rect(Rect2(at+Vector2(7,26),Vector2(18,5)),Color(0,0,0,0.18))
	canvas.draw_texture(host_sprite(host_id_of(public),Vector2i.LEFT,0),at+Vector2(0,-16+bob))

## 午時暖光：呼叫端可疊在畫面上；still 時用 t=0 即固定值。
static func noon_overlay(t:float) -> Color:
	return Color(1.0,0.84,0.5,0.10+0.03*sin(t*1.8))

static func host_sprite(id:String,facing:Vector2i,step:int) -> Texture2D:
	var face:=_face_key(facing)
	var foot:=posmod(step,2)
	var use:String=id if Rules.HOST_NAMES.has(id) else "xiuzhi"
	var key:="host_%s_%s_%d"%[use,face,foot]
	if cache.has(key):return cache[key]
	cache[key]=ImageTexture.create_from_image(_person(use,face,foot))
	return cache[key]

static func host_portrait(id:String) -> Texture2D:
	var use:String=id if Rules.HOST_NAMES.has(id) else "xiuzhi"
	var key:="portrait_"+use
	if cache.has(key):return cache[key]
	var head:=host_sprite(use,Vector2i.DOWN,0).get_image().get_region(Rect2i(0,0,32,32))
	head.resize(64,64,Image.INTERPOLATE_NEAREST)
	cache[key]=ImageTexture.create_from_image(head)
	return cache[key]

## 銅鑼：32x48，木架加銅鑼；i（0..3）是擺動格，0 為靜止。
static func gong_frame(i:int) -> Texture2D:
	var f:=posmod(i,4)
	var key:="gong_%d"%f
	if cache.has(key):return cache[key]
	var img:=Image.create_empty(32,48,false,Image.FORMAT_RGBA8)
	var sway:int=[0,-2,0,2][f]
	# 底座陰影與兩根朱漆柱
	_ellipse(img,16,44,13,3,Color(0,0,0,0.22))
	for x in [4,24]:
		_r(img,x,8,5,37,OUT)
		_r(img,x+1,9,3,35,LACQUER)
		_r(img,x+1,9,1,35,LACQUER_LT)
		_r(img,x-1,42,7,3,OUT)
		_r(img,x,42,5,2,WOOD_LT)
	# 橫樑與瓦頂
	_r(img,2,5,28,6,OUT)
	_r(img,3,6,26,4,LACQUER)
	_r(img,3,6,26,1,LACQUER_LT)
	_r(img,1,2,30,4,OUT)
	_r(img,2,3,28,2,ROOF)
	_r(img,2,3,28,1,ROOF_LT)
	# 吊繩與鑼面
	_r(img,15+sway/2,10,2,6,OUT)
	var cx:=16+sway
	_ellipse(img,cx,26,10,10,OUT)
	_ellipse(img,cx,26,9,9,BRONZE)
	_ellipse(img,cx-2,23,6,6,BRONZE_LT)
	_ring(img,cx,26,7,BRONZE_DK)
	_ellipse(img,cx,26,3,3,BRONZE_DK)
	_ellipse(img,cx-1,25,2,2,BRONZE_LT)
	if f==1 or f==3:
		_r(img,cx-12 if f==1 else cx+10,24,2,4,BRONZE_LT)
	cache[key]=ImageTexture.create_from_image(img)
	return cache[key]

static func gong_texture() -> Texture2D:
	return gong_frame(0)

## 立蛋小遊戲用的蛋：24x32，底部中央為樞軸（旋轉點），輪廓清楚。
static func egg_texture() -> Texture2D:
	if cache.has("egg"):return cache["egg"]
	var img:=Image.create_empty(24,32,false,Image.FORMAT_RGBA8)
	var body:=PackedInt32Array()
	body.resize(24*32)
	for y in 32:
		var u:=(float(y)+0.5)/32.0
		var hw:=11.5*pow(sin(PI*pow(u,1.3)),0.6)
		for x in 24:
			if absf(float(x)+0.5-12.0)<=hw:body[y*24+x]=1
	for y in 32:
		for x in 24:
			if body[y*24+x]==0:continue
			var edge:=false
			for d in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
				var nx:int=x+d.x
				var ny:int=y+d.y
				if nx<0 or ny<0 or nx>=24 or ny>=32 or body[ny*24+nx]==0:edge=true
			var c:=EGG
			if edge:c=OUT
			elif float(x)-11.5>3.5 or (y>26 and float(x)-11.5>0.0):c=EGG_SHADE
			img.set_pixel(x,y,c)
	_r(img,7,9,3,5,EGG_LIGHT)
	_r(img,8,8,2,1,EGG_LIGHT)
	cache["egg"]=ImageTexture.create_from_image(img)
	return cache["egg"]

## 桌面：約 160x24，中央導引線（立蛋要對準的位置）。
static func table_top_texture() -> Texture2D:
	if cache.has("table_top"):return cache["table_top"]
	var img:=Image.create_empty(160,24,false,Image.FORMAT_RGBA8)
	_r(img,0,2,160,17,OUT)
	_r(img,1,3,158,10,PLANK)
	_r(img,1,3,158,2,PLANK_LT)
	for x in range(6,158,23):_r(img,x,6,12,1,WOOD_LT)
	for x in range(15,158,31):_r(img,x,9,9,1,WOOD_LT)
	_r(img,1,13,158,5,WOOD)
	_r(img,1,13,158,1,WOOD_DK)
	_r(img,6,19,8,4,OUT)
	_r(img,7,19,6,3,WOOD_DK)
	_r(img,146,19,8,4,OUT)
	_r(img,147,19,6,3,WOOD_DK)
	# 中央導引線與頂端小三角
	_r(img,79,3,2,10,LACQUER)
	_r(img,78,3,4,1,LACQUER_LT)
	_r(img,77,13,6,1,LACQUER_LT)
	cache["table_top"]=ImageTexture.create_from_image(img)
	return cache["table_top"]

## 老街手章：32px 紅印，奶白蛋與格子邊。
static func stamp_icon() -> Texture2D:
	if cache.has("stamp"):return cache["stamp"]
	var img:=Image.create_empty(32,32,false,Image.FORMAT_RGBA8)
	_r(img,2,2,28,28,OUT)
	_r(img,3,3,26,26,LACQUER)
	_r(img,5,5,22,22,LACQUER_LT)
	_r(img,6,6,20,20,LACQUER)
	for i in 5:
		_r(img,7+i*4,7,2,1,TRIM)
		_r(img,7+i*4,24,2,1,TRIM)
	_ellipse(img,16,17,6,8,OUT)
	_ellipse(img,16,17,5,7,EGG)
	_ellipse(img,18,19,3,5,EGG_SHADE)
	_r(img,13,13,2,3,EGG_LIGHT)
	_r(img,9,25,14,1,OUT)
	cache["stamp"]=ImageTexture.create_from_image(img)
	return cache["stamp"]

## 麵茶小茶杯：24x24。
static func cup_texture() -> Texture2D:
	if cache.has("cup"):return cache["cup"]
	var img:=Image.create_empty(24,24,false,Image.FORMAT_RGBA8)
	_ellipse(img,12,20,10,3,OUT)
	_ellipse(img,12,20,9,2,Color("cbbd9c"))
	_r(img,4,8,16,11,OUT)
	_r(img,5,9,14,9,Color("f0ecdf"))
	_r(img,5,9,14,2,Color("3f6f9c"))
	_r(img,5,12,3,6,Color("dcd6c4"))
	_r(img,8,12,10,1,Color("9cc2d8"))
	_r(img,18,10,4,2,OUT)
	_r(img,21,10,2,6,OUT)
	_r(img,18,15,4,2,OUT)
	_r(img,19,11,2,1,Color("f0ecdf"))
	_r(img,5,18,14,1,Color("b9b39f"))
	for x in [8,12,16]:_r(img,x,3+(x%3),2,3,Color(0.9,0.95,1.0,0.7))
	cache["cup"]=ImageTexture.create_from_image(img)
	return cache["cup"]

# ---------------------------------------------------------------- helpers
static func _h(a:int,b:int,s:int) -> int:
	return absi(((a*73856093) ^ (b*19349663) ^ (s*83492791)) % 1000)

static func _r(img:Image,x:int,y:int,w:int,h:int,c:Color) -> void:
	var rect:=Rect2i(x,y,w,h).intersection(Rect2i(0,0,img.get_width(),img.get_height()))
	if rect.size.x>0 and rect.size.y>0:img.fill_rect(rect,c)

static func _rc(img:Image,clip:Rect2i,x:int,y:int,w:int,h:int,c:Color) -> void:
	var rect:=Rect2i(x,y,w,h).intersection(clip).intersection(Rect2i(0,0,img.get_width(),img.get_height()))
	if rect.size.x>0 and rect.size.y>0:img.fill_rect(rect,c)

static func _ellipse(img:Image,cx:int,cy:int,rx:int,ry:int,c:Color) -> void:
	for y in range(cy-ry,cy+ry+1):
		for x in range(cx-rx,cx+rx+1):
			var dx:=float(x-cx)/float(maxi(rx,1))
			var dy:=float(y-cy)/float(maxi(ry,1))
			if dx*dx+dy*dy<=1.0 and x>=0 and y>=0 and x<img.get_width() and y<img.get_height():img.set_pixel(x,y,c if c.a>=1.0 else img.get_pixel(x,y).blend(c))

static func _ring(img:Image,cx:int,cy:int,r:int,c:Color) -> void:
	for y in range(cy-r,cy+r+1):
		for x in range(cx-r,cx+r+1):
			var d:=Vector2(x-cx,y-cy).length()
			if d>=float(r)-0.6 and d<=float(r)+0.6 and x>=0 and y>=0 and x<img.get_width() and y<img.get_height():img.set_pixel(x,y,c)

static func _px(p:Vector2i) -> Vector2i:
	return (p-BOUNDS.position)*CELL

static func _face_key(facing:Vector2i) -> String:
	match facing:
		Vector2i.UP:return "up"
		Vector2i.LEFT:return "left"
		Vector2i.RIGHT:return "right"
	return "down"

# ---------------------------------------------------------------- ground
## 0 主街、1 曲巷／小巷／側門、2 合院廣場、3 邊地、5 建築。
static func _kind(p:Vector2i) -> int:
	for b:Rect2i in Rules.BUILDINGS:
		if b.has_point(p):return 5
	if Rules.COURTYARD.has_point(p):return 2
	if Rules.CURVED_LANE.has_point(p) or ALLEY.has_point(p) or GATE.has_point(p):return 1
	if Rules.MAIN_LANE.has_point(p):return 0
	return 3

static func _grass_tile(img:Image,x:int,y:int,seed:int) -> void:
	_r(img,x,y,CELL,CELL,GRASS_C)
	for i in 14:
		var gx:=_h(i,seed,3)%30
		var gy:=_h(i,seed,5)%28
		_r(img,x+gx,y+gy,1,3,Color("a9bc62") if i%2==0 else Color("789040"))

static func _brick_block(img:Image,x:int,y:int,horizontal:bool,palette:Array,seed:int) -> void:
	var clip:=Rect2i(x,y,16,16)
	_r(img,x,y,16,16,MORTAR)
	for r in 4:
		for k in range(-1,3):
			if horizontal:
				var bx:=x+k*8+(r%2)*4
				var tone:Color=palette[_h(bx,y+r,seed)%palette.size()]
				_rc(img,clip,bx,y+r*4,7,3,tone)
			else:
				var by:=y+k*8+(r%2)*4
				var tone2:Color=palette[_h(x+r,by,seed)%palette.size()]
				_rc(img,clip,x+r*4,by,3,7,tone2)

static func _cell(img:Image,p:Vector2i,x:int,y:int) -> void:
	var k:=_kind(p)
	match k:
		0,1,5:
			var palette:Array=BRICK if k==0 else LANE_BRICK
			for by in 2:
				for bx in 2:
					_brick_block(img,x+bx*16,y+by*16,(p.x*2+bx+p.y*2+by)%2==0,palette,k)
		2:
			_r(img,x,y,CELL,CELL,FLAG_JOINT)
			for by in 2:
				for bx in 2:
					var tone:Color=FLAG[_h(p.x*2+bx,p.y*2+by,11)%FLAG.size()]
					_r(img,x+bx*16+1,y+by*16+1,14,14,tone)
					if _h(p.x*2+bx,p.y*2+by,17)%5==0:_r(img,x+bx*16+4,y+by*16+5,5,1,FLAG_JOINT)
		_:
			_r(img,x,y,CELL,CELL,EARTH)
			for i in 10:
				_r(img,x+_h(p.x,p.y,i)%30,y+_h(p.y,p.x,i+7)%30,2,1,EARTH_DK)
			if _h(p.x,p.y,23)%4==0:
				var gx:=x+4+_h(p.x,p.y,29)%22
				var gy:=y+4+_h(p.y,p.x,31)%20
				_r(img,gx,gy,1,3,GRASS_C)
				_r(img,gx+2,gy+1,1,2,Color("a9bc62"))
	# 路緣：磚地與邊地、磚地與廣場交界
	if k in [0,1,2]:
		for d in [Vector2i(0,-1),Vector2i(0,1),Vector2i(-1,0),Vector2i(1,0)]:
			var other:=_kind(p+d)
			var rim:=other==3 or (k==2 and other in [0,1]) or (k in [0,1] and other==2)
			if k==1 and other==2 and GATE.has_point(p):rim=false
			if not rim:continue
			if d==Vector2i(0,-1):_r(img,x,y,CELL,2,CURB)
			elif d==Vector2i(0,1):_r(img,x,y+30,CELL,2,CURB)
			elif d==Vector2i(-1,0):_r(img,x,y,2,CELL,CURB)
			else:_r(img,x+30,y,2,CELL,CURB)
	if p==Rules.SITE_CELLS["gong"]:
		_r(img,x+1,y+1,30,30,FLAG_JOINT)

static func _house(img:Image,rect:Rect2i) -> void:
	var o:=_px(rect.position)
	var w:=rect.size.x*CELL
	var h:=rect.size.y*CELL
	var top_face:=rect.position.y>=44          # 南側街屋：拱廊朝北（面向主街）
	var roof_y:=o.y+(CELL if top_face else 0)
	var roof_h:=h-CELL
	_r(img,o.x,o.y,w,h,OUT)
	# 屋頂瓦片
	_r(img,o.x+1,roof_y+1,w-2,roof_h-(0 if top_face else 1),ROOF)
	var rows:=roof_h/8
	for r in rows:
		var ry:=roof_y+1+r*8
		_r(img,o.x+1,ry+6,w-2,2,ROOF_DK)
		var shift:=(r%2)*4
		var cx:=o.x+1+shift
		while cx<o.x+w-1:
			_r(img,cx,ry,1,6,ROOF_DK)
			_r(img,cx+1,ry,3,1,ROOF_LT)
			cx+=8
	# 屋脊
	if w>=h:
		var ry:=roof_y+roof_h/2-4
		_r(img,o.x+1,ry,w-2,8,OUT)
		_r(img,o.x+1,ry+1,w-2,6,ROOF_LT)
		_r(img,o.x+1,ry+1,w-2,1,TRIM)
		_r(img,o.x+1,ry+6,w-2,1,ROOF_DK)
	else:
		var rx:=o.x+w/2-4
		_r(img,rx,roof_y+1,8,roof_h-1,OUT)
		_r(img,rx+1,roof_y+1,6,roof_h-1,ROOF_LT)
		_r(img,rx+1,roof_y+1,1,roof_h-1,TRIM)
		_r(img,rx+6,roof_y+1,1,roof_h-1,ROOF_DK)
	# 拱廊立面（一格高）
	var fy:=o.y if top_face else o.y+h-CELL
	_r(img,o.x,fy,w,CELL,OUT)
	_r(img,o.x+1,fy+1,w-2,CELL-2,WALL)
	for b in range(0,w,8):_r(img,o.x+b,fy+(10 if top_face else 1),1,1,WALL_DK)
	var eave:=fy+(CELL-4) if top_face else fy+1
	_r(img,o.x+1,eave,w-2,3,WALL_DK)
	for c in rect.size.x:
		var cx:=o.x+c*CELL
		var door:=c%3==1
		if door:
			var dy:=fy+9 if not top_face else fy+2
			_r(img,cx+6,dy-1,20,23,OUT)
			_r(img,cx+7,dy,18,21,WOOD)
			_r(img,cx+7,dy,18,2,WOOD_LT)
			_r(img,cx+15,dy,2,21,WOOD_DK)
			_r(img,cx+11,dy+10,2,2,BRONZE_LT)
			_r(img,cx+19,dy+10,2,2,BRONZE_LT)
		else:
			var ay:=fy+7 if not top_face else fy+2
			_r(img,cx+5,ay,22,23,TRIM)
			_ellipse(img,cx+16,ay+8,11,8,TRIM)
			_r(img,cx+7,ay+4,18,21,OUT)
			_ellipse(img,cx+16,ay+8,9,7,OUT)
			_r(img,cx+8,ay+8,16,16,Color("3b2a26"))
			_ellipse(img,cx+16,ay+8,8,6,Color("3b2a26"))
			_r(img,cx+8,ay+14,16,1,Color("57413a"))
			_r(img,cx+8,ay+20,16,1,Color("57413a"))
	# 外框
	_r(img,o.x,o.y,w,1,OUT)
	_r(img,o.x,o.y+h-1,w,1,OUT)

static func _low_wall(img:Image,rect:Rect2i) -> void:
	var o:=_px(rect.position)
	var w:=rect.size.x*CELL
	var h:=rect.size.y*CELL
	_r(img,o.x,o.y,w,h,OUT)
	_r(img,o.x+1,o.y+1,w-2,h-2,WALL_DK)
	# 磚面
	for yy in range(o.y+2,o.y+h-2,6):
		var off:=((yy-o.y)/6%2)*6
		for xx in range(o.x+2-off,o.x+w-2,12):
			_rc(img,Rect2i(o.x+1,o.y+1,w-2,h-2),xx,yy,11,5,WALL if _h(xx,yy,41)%3!=0 else Color("ad5239"))
	# 壓頂石
	_r(img,o.x+w/2-9,o.y+1,18,h-2,CURB)
	_r(img,o.x+w/2-8,o.y+1,16,h-2,CURB_LT)
	_r(img,o.x+w/2-8,o.y+1,2,h-2,TRIM)
	for yy in range(o.y+12,o.y+h-2,24):_r(img,o.x+w/2-8,yy,16,1,CURB)

static func _plinth(img:Image,cell:Vector2i) -> void:
	var o:=_px(cell)
	_ellipse(img,o.x+16,o.y+22,13,6,Color(0,0,0,0.22))

static func _station(img:Image) -> void:
	var o:=_px(Rules.STATION)
	_r(img,o.x+13,o.y+8,4,23,OUT)
	_r(img,o.x+14,o.y+9,2,21,WOOD_LT)
	_r(img,o.x+3,o.y+1,26,13,OUT)
	_r(img,o.x+4,o.y+2,24,11,Color("2f6f5a"))
	_r(img,o.x+4,o.y+2,24,2,Color("4a9378"))
	# 小巴士圖案
	_r(img,o.x+8,o.y+6,16,5,TRIM)
	_r(img,o.x+9,o.y+7,3,2,Color("2f6f5a"))
	_r(img,o.x+14,o.y+7,3,2,Color("2f6f5a"))
	_r(img,o.x+19,o.y+7,3,2,Color("2f6f5a"))
	_r(img,o.x+10,o.y+11,2,2,OUT)
	_r(img,o.x+20,o.y+11,2,2,OUT)
	_ellipse(img,o.x+16,o.y+30,6,2,Color(0,0,0,0.2))

static func _shuttle(img:Image) -> void:
	# 停在站牌西北側的小接駁車（純裝飾，畫在主街西端）
	var o:=_px(Vector2i(10,35))
	var w:=88
	_ellipse(img,o.x+w/2,o.y+40,w/2,4,Color(0,0,0,0.22))
	_r(img,o.x,o.y+8,w,30,OUT)
	_r(img,o.x+1,o.y+9,w-2,28,Color("f2e9d2"))
	_r(img,o.x+1,o.y+27,w-2,5,LACQUER)
	_r(img,o.x+1,o.y+9,w-2,3,Color("fffaf0"))
	for i in 4:
		_r(img,o.x+6+i*20,o.y+14,15,10,OUT)
		_r(img,o.x+7+i*20,o.y+15,13,8,Color("8fb9c9"))
		_r(img,o.x+7+i*20,o.y+15,13,2,Color("b8d8e2"))
	_r(img,o.x+w-8,o.y+16,6,8,Color("f0c75a"))
	for wx in [14,w-24]:
		_ellipse(img,o.x+wx,o.y+38,6,6,OUT)
		_ellipse(img,o.x+wx,o.y+38,3,3,Color("9c9a92"))

static func _board(img:Image) -> void:
	var o:=_px(Rules.SITE_CELLS["board"])
	_ellipse(img,o.x+16,o.y+29,13,3,Color(0,0,0,0.22))
	_r(img,o.x+4,o.y+14,4,17,OUT)
	_r(img,o.x+5,o.y+15,2,15,WOOD)
	_r(img,o.x+24,o.y+14,4,17,OUT)
	_r(img,o.x+25,o.y+15,2,15,WOOD)
	_r(img,o.x+1,o.y+1,30,18,OUT)
	_r(img,o.x+2,o.y+2,28,16,WOOD_LT)
	_r(img,o.x+3,o.y+3,26,14,Color("e8d8b4"))
	_r(img,o.x+5,o.y+5,8,6,LACQUER)
	_r(img,o.x+6,o.y+6,6,1,TRIM)
	_r(img,o.x+15,o.y+5,6,7,Color("f6efe0"))
	_r(img,o.x+22,o.y+6,5,5,Color("d9a441"))
	for i in 3:_r(img,o.x+6,o.y+13+i,18,1,WOOD)

static func _table(img:Image,cell:Vector2i,index:int) -> void:
	var o:=_px(cell)
	_ellipse(img,o.x+16,o.y+29,14,3,Color(0,0,0,0.24))
	_r(img,o.x+3,o.y+22,4,9,OUT)
	_r(img,o.x+25,o.y+22,4,9,OUT)
	_r(img,o.x+4,o.y+22,2,8,WOOD_DK)
	_r(img,o.x+26,o.y+22,2,8,WOOD_DK)
	_r(img,o.x+1,o.y+9,30,15,OUT)
	_r(img,o.x+2,o.y+10,28,9,PLANK)
	_r(img,o.x+2,o.y+10,28,2,PLANK_LT)
	_r(img,o.x+2,o.y+19,28,4,WOOD)
	# 桌巾條與桌號色帶（西＝朱紅、東＝金黃）
	_r(img,o.x+2,o.y+19,28,2,LACQUER if index==0 else Color("d9a441"))
	_r(img,o.x+14,o.y+10,4,9,LACQUER_LT if index==0 else Color("e6b043"))
	# 蛋籃
	_ellipse(img,o.x+8,o.y+8,6,4,OUT)
	_ellipse(img,o.x+8,o.y+8,5,3,WOOD_LT)
	for ex in [5,8,11]:
		_ellipse(img,o.x+ex,o.y+6,2,2,OUT)
		_ellipse(img,o.x+ex,o.y+6,1,2,EGG)
	_r(img,o.x+3,o.y+9,10,1,WOOD_DK)

static func _stall(img:Image) -> void:
	var left:=Rules.SITE_CELLS["taste"]+Vector2i(-1,0)
	var origin:=_px(left)
	var frontage:=TEA_SHOP.get_image()
	frontage.convert(Image.FORMAT_RGBA8)
	var width:=3*CELL
	var height:=roundi(float(frontage.get_height())*float(width)/float(frontage.get_width()))
	frontage.resize(width,height,Image.INTERPOLATE_NEAREST)
	img.blend_rect(frontage,Rect2i(Vector2i.ZERO,frontage.get_size()),origin+Vector2i(0,CELL-height))

# ---------------------------------------------------------------- dynamic overlays
static func _gong_rings(canvas:CanvasItem,at:Vector2,t:float,still:bool) -> void:
	var center:=at+Vector2(16,16)
	for i in 3:
		var radius:=40.0+float(i)*34.0
		var alpha:=0.30-0.07*float(i)
		if not still:
			var phase:=fposmod(t*0.9+float(i)*0.33,1.0)
			radius=24.0+phase*130.0
			alpha=0.34*(1.0-phase)
		canvas.draw_arc(center,radius,0.0,TAU,48,Color(1.0,0.82,0.42,alpha),2.0)

static func _table_eggs(canvas:CanvasItem,at:Vector2,count:int) -> void:
	var shown:=mini(count,5)
	for i in shown:
		canvas.draw_texture_rect(egg_texture(),Rect2(at+Vector2(7+i*4,-1),Vector2(7,9)),false)
	if count>5:
		canvas.draw_rect(Rect2(at+Vector2(28,2),Vector2(3,3)),LACQUER_LT)

# ---------------------------------------------------------------- hosts
static func _person(id:String,face:String,step:int) -> Image:
	var img:=Image.create_empty(32,48,false,Image.FORMAT_RGBA8)
	var skin:=Color("e8b48c")
	var top:=Color("a8432f") if id=="xiuzhi" else Color("5f8a4a")
	var top_lt:=Color("c4604a") if id=="xiuzhi" else Color("7fae66")
	var inner:=Color("efe6d0")
	var legs:=Color("4a3b3a") if id=="xiuzhi" else Color("3b4a66")
	var hair:=Color("cfcac0") if id=="xiuzhi" else Color("2a2422")
	var shift:=1 if step==1 else 0
	# 腳與長褲
	_r(img,11,36,10,9,OUT)
	_r(img,12,36,4,8+shift,legs)
	_r(img,17,36,4,8+(1-shift),legs)
	_r(img,11,44+shift,6,3,OUT)
	_r(img,16,44+(1-shift),6,3,OUT)
	# 上衣
	_r(img,8,21,16,17,OUT)
	_r(img,9,22,14,15,top)
	_r(img,9,22,14,2,top_lt)
	if face=="down":
		_r(img,13,22,6,15,inner)
		if id=="xiuzhi":
			_r(img,11,27,10,10,Color("f0e4c4"))
			_r(img,11,27,10,1,Color("c4483a"))
		else:
			_r(img,15,22,2,15,top)
			_r(img,13,25,1,1,Color("e6b043"))
	if face=="up":_r(img,9,29,14,1,top_lt)
	# 手臂與手
	_r(img,6,23,4,12,OUT)
	_r(img,7,24,2,10,top)
	_r(img,22,23,4,12,OUT)
	_r(img,23,24,2,10,top)
	_r(img,7,34,2,2,skin)
	_r(img,23,34,2,2,skin)
	# 頭
	var head_x:=16
	if face=="left":head_x=15
	if face=="right":head_x=17
	_ellipse(img,16,15,7,7,OUT)
	_ellipse(img,head_x,15,6,6,skin if face!="up" else hair)
	if face!="up":
		if face=="down":
			_r(img,head_x-3,14,2,2,OUT)
			_r(img,head_x+2,14,2,2,OUT)
			_r(img,head_x-1,18,3,1,Color("b0654a"))
		else:
			_r(img,head_x+(-3 if face=="left" else 1),14,2,2,OUT)
			_r(img,head_x+(-3 if face=="left" else 1),18,3,1,Color("b0654a"))
	if id=="xiuzhi":
		# 灰髮髻與紅髮帶
		_r(img,9,8,14,6,OUT)
		_r(img,10,9,12,4,hair)
		if face=="up":_r(img,10,9,12,10,hair)
		var bun_x:=16 if face=="down" or face=="up" else (20 if face=="left" else 11)
		_ellipse(img,bun_x,5,4,3,OUT)
		_ellipse(img,bun_x,5,3,2,hair)
		_r(img,10,12,12,1,Color("c4483a"))
	else:
		# 深色短髮加紅色志工帽
		_r(img,9,7,14,6,OUT)
		_r(img,10,8,12,4,hair)
		if face=="up":_r(img,10,8,12,10,hair)
		_r(img,9,5,14,5,OUT)
		_r(img,10,6,12,3,Color("c4483a"))
		_r(img,10,6,12,1,Color("e07a66"))
		_r(img,8 if face!="right" else 11,9,16 if face=="down" or face=="up" else 13,2,OUT)
	return img
