extends RefCounted
## 澎湖・港灣花火夜的程式繪製美術（原創縮編港灣；取材地區意象，不描摹真實碼頭或街區）。
## 靜態底圖一次畫成 Image 並快取；動態疊圖（海面波紋、燈串、光暈、花火夜倒影）由 draw_cell 逐格疊畫。
## still=true（減少動態／拍照）時完全靜態。32px 格、32x48 人物、32px 圖示。

const Rules=preload("res://scripts/magong_fireworks.gd")
const CELL:=32
const BOUNDS:=Rules.BOUNDS
const W:=60*32
const H:=40*32
const TERRAIN:=preload("res://assets/village-preview/terrain.png")
const CHARACTERS:=preload("res://assets/life-art/characters.png")
const FERRY_SPRITE:=preload("res://assets/life-art/magong-ferry.png")
const GRASS_TILE:=Rect2i(0,0,CELL,CELL)
const SAND_TILE:=Rect2i(CELL,CELL,CELL,CELL)
const DIRT_TILE:=Rect2i(0,CELL,CELL,CELL)
const WATER_TILE:=Rect2i(0,CELL*2,CELL,CELL)
const OUT:=Color("3a2a1a")
const DEEP:=Color("2f6f97")
const FOAM:=Color("e8f6f2")
const GRASS_B:=Color("98a64e")
const GRASS_C:=Color("bcc46a")
const STONE:=Color("9c9a92")
const STONE_DK:=Color("74726c")
const STONE_LT:=Color("c9c5b8")
const PAVE:=Color("d8cfb6")
const PAVE_DK:=Color("bfb497")
const BASALT:=Color("5b5f63")
const BASALT_LT:=Color("7c8286")
const ROOF:=Color("b8553f")
const ROOF_LT:=Color("d77a56")
const ROOF_DK:=Color("8d3f31")
const WALL:=Color("e9dcc0")
const WOOD:=Color("8a5a30")
const WOOD_LT:=Color("b07a44")
const WOOD_DK:=Color("57351b")
const PLANK:=Color("c79a62")
const PLANK_LT:=Color("dcb77c")
const HULL_LT:=Color("f2efe2")
const LANTERN_OFF:=Color("8c8472")
const AWNINGS:=[Color("d9574a"),Color("3f87b8"),Color("e6b043")]
const SHOW_SHIMMER_STRENGTH:=0.16
const VENDOR_COLUMN:=3
const VENDOR_CROP:=21
static var cache:Dictionary={}

# ---------------------------------------------------------------- public API
static func texture() -> Texture2D:
	if cache.has("ground"):return cache["ground"]
	var img:=Image.create_empty(W,H+CELL,false,Image.FORMAT_RGBA8)
	var atlas:=TERRAIN.get_image()
	atlas.convert(Image.FORMAT_RGBA8)
	for ly in BOUNDS.size.y:
		for lx in BOUNDS.size.x:
			_cell(img,atlas,Vector2i(lx+BOUNDS.position.x,ly+BOUNDS.position.y),lx*CELL,ly*CELL)
	for i in 8:_grass(img,atlas,i*CELL,H,i,7)
	for building:Rect2i in Rules.BUILDINGS:_house(img,building)
	_boat(img)
	_station(img)
	for i in Rules.STALLS.size():_stall(img,Rules.STALLS[i],i)
	_board(img)
	for site:String in Rules.SITES:_rack_frame(img,Rules.SITE_CELLS[site])
	for key:String in Rules.WATCH_SPOTS:_watch_mark(img,Rules.WATCH_SPOTS[key])
	cache["ground"]=ImageTexture.create_from_image(img)
	return cache["ground"]

## 世界格 p 在底圖上的來源矩形（區外用最下方預留的草地列）。
static func ground_source(p:Vector2i) -> Rect2:
	if BOUNDS.has_point(p):return Rect2(Vector2(p-BOUNDS.position)*float(CELL),Vector2(CELL,CELL))
	return Rect2(Vector2(posmod(p.x,8),40)*float(CELL),Vector2(CELL,CELL))

## 一個燈架目前的公開狀態（缺資料＝未掛：lit=false、預設暖金）。
static func lantern_of(public:Dictionary,site:String) -> Dictionary:
	var lanterns:Variant=public.get("lanterns",{})
	var entry:Variant=lanterns.get(site,{}) if lanterns is Dictionary else {}
	if not entry is Dictionary:entry={}
	var color:String=str(entry.get("color",""))
	if not Rules.COLORS.has(color):color=""
	return {"color":color if color!="" else Rules.DEFAULT_COLOR,"lit":entry.get("lit",false)==true and color!="","helpers":int(entry.get("helpers",0))}

static func host_id_of(public:Dictionary) -> String:
	var host:Variant=public.get("host",{})
	var id:String=str(host.get("id","")) if host is Dictionary else ""
	if Rules.HOST_NAMES.has(id):return id
	return Rules.host_for(maxi(int(public.get("year",1)),1))

static func is_festival(public:Dictionary) -> bool:
	return str(public.get("phase","")) in ["prep","show"]

## 世界格 p 的動態疊圖。at 是該格左上角的螢幕座標；still 為 true 時完全靜態。
static func draw_cell(canvas:CanvasItem,at:Vector2,p:Vector2i,public:Dictionary,time:float,still:bool) -> void:
	var t:=0.0 if still else time
	var festival:=is_festival(public)
	var show:bool=public.get("show",false)==true or str(public.get("phase",""))=="show"
	if _is_water(p):
		_ripples(canvas,at,p,t)
		if show:_shimmer(canvas,at,p,public,t)
	for site:String in Rules.SITES:
		if p==Rules.SITE_CELLS[site]:_rack(canvas,at,lantern_of(public,site),festival,t)
	var stall_index:=vendor_at(public,p)
	if stall_index>=0:draw_vendor(canvas,at,stall_index,t)
	if p==Rules.BOAT.position and festival:
		var flick:=0.85+0.15*sin(t*4.0)
		canvas.draw_circle(at+Vector2(86,30),9.0,Color(1.0,0.8,0.4,0.28*flick))
		canvas.draw_rect(Rect2(at+Vector2(84,26),Vector2(4,6)),Color("f0a24a"))

## 主持人：站在 HOST_CELL；呼叫端決定要不要畫（區域內固定在場）。
static func draw_host(canvas:CanvasItem,at:Vector2,public:Dictionary,time:float,still:bool) -> void:
	var bob:=0.0 if still else roundf(0.8*sin(time*1.6))
	canvas.draw_rect(Rect2(at+Vector2(7,26),Vector2(18,5)),Color(0,0,0,0.18))
	canvas.draw_texture(host_sprite(host_id_of(public),Vector2i.LEFT,0),at+Vector2(0,-16+bob))

## 這一格有沒有攤主：只有花火夜（prep/show）且是三座小攤之一才有，回傳攤位序號，否則 -1。
static func vendor_at(public:Dictionary,p:Vector2i) -> int:
	return Rules.STALLS.find(p) if is_festival(public) else -1

## 黃昏小攤的攤主：只在花火夜（prep/show）由 draw_cell 呼叫。沿用角色圖集（characters.png）的第 3 欄人物，
## 只露出桌後的頭肩（32x21），頭巾色對應布棚；不在場時整個不畫。
static func draw_vendor(canvas:CanvasItem,at:Vector2,index:int,time:float) -> void:
	var bob:=0.0 if time==0.0 else roundf(0.7*sin(time*1.4+float(index)*2.0))
	canvas.draw_texture_rect_region(CHARACTERS,Rect2(at+Vector2(0,-4+bob),Vector2(32,VENDOR_CROP)),Rect2(VENDOR_COLUMN*48+8,0,32,VENDOR_CROP))
	var band:Color=AWNINGS[index%AWNINGS.size()]
	canvas.draw_rect(Rect2(at+Vector2(9,bob+1),Vector2(14,2)),band)

static func stall_portrait(id:String) -> Texture2D:
	var index:=Rules.STALL_IDS.find(id)
	if index<0:return null
	var key:="stall_portrait_"+id
	if cache.has(key):return cache[key]
	var swatch:Color=AWNINGS[index]
	var portrait:=Image.create_empty(32,32,false,Image.FORMAT_RGBA8)
	portrait.fill(swatch.darkened(0.22))
	portrait.fill_rect(Rect2i(2,2,28,28),swatch.lerp(Color("efe0b9"),0.62))
	var sheet:=CHARACTERS.get_image()
	sheet.convert(Image.FORMAT_RGBA8)
	portrait.blend_rect(sheet,Rect2i(VENDOR_COLUMN*48+8,0,32,VENDOR_CROP),Vector2i(0,6))
	portrait.fill_rect(Rect2i(9,10,14,2),swatch)
	cache[key]=ImageTexture.create_from_image(portrait)
	return cache[key]

static func host_sprite(id:String,facing:Vector2i,step:int) -> Texture2D:
	var face:=_face_key(facing)
	var foot:=posmod(step,2)
	var key:="host_%s_%s_%d"%[id,face,foot]
	if cache.has(key):return cache[key]
	var img:Image
	if id=="xiaoli":img=_xiaoli_frame(face)
	else:img=_captain_frame(face,foot)
	cache[key]=ImageTexture.create_from_image(img)
	return cache[key]

static func host_portrait(id:String) -> Texture2D:
	var key:="portrait_"+id
	if cache.has(key):return cache[key]
	var img:Image=host_sprite(id,Vector2i.DOWN,0).get_image()
	var head:=img.get_region(Rect2i(0,0,32,32))
	head.resize(64,64,Image.INTERPOLATE_NEAREST)
	cache[key]=ImageTexture.create_from_image(head)
	return cache[key]

static func lamp_icon() -> Texture2D:
	return _icon("lamp_icon",_paint_lamp.bind(false))

static func lamp_placed() -> Texture2D:
	return _icon("lamp_placed",_paint_lamp.bind(true))

static func lantern_icon(color:String) -> Texture2D:
	var use:String=color if Rules.COLORS.has(color) else Rules.DEFAULT_COLOR
	return _icon("lantern_"+use,_paint_lantern.bind(use))

# ---------------------------------------------------------------- helpers
static func _h(a:int,b:int,s:int) -> int:
	return absi(((a*73856093) ^ (b*19349663) ^ (s*83492791)) % 1000)

static func _icon(id:String,painter:Callable) -> Texture2D:
	if cache.has(id):return cache[id]
	var img:=Image.create_empty(32,32,false,Image.FORMAT_RGBA8)
	painter.call(img)
	cache[id]=ImageTexture.create_from_image(img)
	return cache[id]

static func _r(img:Image,x:int,y:int,w:int,h:int,c:Color) -> void:
	var rect:=Rect2i(x,y,w,h).intersection(Rect2i(0,0,img.get_width(),img.get_height()))
	if rect.size.x>0 and rect.size.y>0:img.fill_rect(rect,c)

static func _ellipse(img:Image,cx:int,cy:int,rx:int,ry:int,c:Color) -> void:
	for y in range(cy-ry,cy+ry+1):
		for x in range(cx-rx,cx+rx+1):
			var dx:=float(x-cx)/float(maxi(rx,1))
			var dy:=float(y-cy)/float(maxi(ry,1))
			if dx*dx+dy*dy<=1.0 and x>=0 and y>=0 and x<img.get_width() and y<img.get_height():img.set_pixel(x,y,c)

static func _px(p:Vector2i) -> Vector2i:
	return (p-BOUNDS.position)*CELL

static func _is_pier(p:Vector2i) -> bool:
	for pier:Rect2i in Rules.PIERS:
		if pier.has_point(p):return true
	return false

static func _is_water(p:Vector2i) -> bool:
	return Rules.BAY.has_point(p) and not _is_pier(p) and not Rules.BOAT.has_point(p)

static func _face_key(facing:Vector2i) -> String:
	match facing:
		Vector2i.UP:return "up"
		Vector2i.LEFT:return "left"
		Vector2i.RIGHT:return "right"
	return "down"

# ---------------------------------------------------------------- ground
static func _grass(img:Image,atlas:Image,x:int,y:int,a:int,b:int) -> void:
	img.blit_rect(atlas,GRASS_TILE,Vector2i(x,y))
	for k in 5:
		var hh:=_h(a+k,b,11)
		_r(img,x+hh%28,y+(hh/28)%28,2,3,GRASS_C if k%2==0 else GRASS_B)

static func _paving(img:Image,x:int,y:int,p:Vector2i,light:bool) -> void:
	_r(img,x,y,CELL,CELL,PAVE if light else Color("cfc5a8"))
	var shift:=(p.y%2)*8
	_r(img,x,y+15,CELL,1,PAVE_DK if light else STONE)
	_r(img,x+10+shift,y,1,15,PAVE_DK if light else STONE)
	_r(img,x+22-shift,y+16,1,16,PAVE_DK if light else STONE)

static func _cell(img:Image,atlas:Image,p:Vector2i,x:int,y:int) -> void:
	if Rules.BAY.has_point(p) and not _is_pier(p):
		img.blit_rect(atlas,WATER_TILE,Vector2i(x,y))
		var depth:=float(p.y-Rules.BAY.position.y)/float(Rules.BAY.size.y)
		for yy in CELL:
			for xx in CELL:
				img.set_pixel(x+xx,y+yy,img.get_pixel(x+xx,y+yy).lerp(DEEP,0.12+0.5*depth))
		for k in 2:
			var hh:=_h(p.x*5+k,p.y,17)
			_r(img,x+hh%24,y+(hh/24)%28,6,1,FOAM if depth<0.4 else Color("5fa0c4"))
		return
	if _is_pier(p):
		_r(img,x,y,CELL,CELL,OUT)
		var pier:Rect2i=Rules.FERRY_PIER if Rules.FERRY_PIER.has_point(p) else Rules.VIEW_PIER
		var left:=p.x==pier.position.x
		var right:=p.x==pier.end.x-1
		for k in 4:_r(img,x+(1 if left else 0),y+k*8+1,CELL-(1 if left else 0)-(1 if right else 0),6,PLANK if (k+p.y)%2==0 else PLANK_LT)
		if left:_r(img,x,y,3,CELL,WOOD_DK);_r(img,x+3,y,1,CELL,WOOD)
		if right:_r(img,x+CELL-3,y,3,CELL,WOOD_DK);_r(img,x+CELL-4,y,1,CELL,WOOD)
		if p.y==pier.end.y-1:_r(img,x,y+CELL-4,CELL,4,WOOD_DK)
		return
	if Rules.PROMENADE.has_point(p):
		_paving(img,x,y,p,true)
		if p.y==Rules.PROMENADE.end.y-1 and not (p.x in [18,19,20] or p.x in [44,45,46,47]):
			# 海堤：靠海一側的石砌堤面
			_r(img,x,y+22,CELL,10,STONE)
			_r(img,x,y+22,CELL,2,STONE_LT)
			_r(img,x,y+30,CELL,2,STONE_DK)
			_r(img,x+8+(p.x%2)*8,y+24,1,6,STONE_DK)
		elif p.y==Rules.PROMENADE.position.y:
			_r(img,x,y,CELL,2,STONE_LT)
		return
	if p.y<=21:
		_grass(img,atlas,x,y,p.x,p.y)
		return
	if p.y<=24:
		img.blit_rect(atlas,DIRT_TILE,Vector2i(x,y))
		for k in 3:
			var hh:=_h(p.x+k,p.y,43)
			_r(img,x+hh%28,y+(hh/28)%28,3,2,Color("b8955e"))
		return
	_paving(img,x,y,p,(p.x+p.y)%2==0)

# 街屋：北面是紅瓦屋頂，南面是白牆（咾咕石風格的基座），原創縮編，不描摹特定建築。
static func _house(img:Image,rect:Rect2i) -> void:
	var x:=_px(rect.position).x
	var y:=_px(rect.position).y
	var w:=rect.size.x*CELL
	var h:=rect.size.y*CELL
	var wall_h:=40
	_r(img,x,y,w,h,OUT)
	_r(img,x+2,y+2,w-4,h-wall_h-2,ROOF)
	for row in range(0,h-wall_h-2,8):
		_r(img,x+2,y+2+row,w-4,2,ROOF_LT if (row/8)%2==0 else ROOF_DK)
		for col in range(0,w-4,12):_r(img,x+2+col+((row/8)%2)*6,y+2+row,1,8,ROOF_DK)
	_r(img,x+2,y+h-wall_h,w-4,wall_h-2,WALL)
	_r(img,x+2,y+h-wall_h,w-4,3,ROOF_DK)
	_r(img,x+2,y+h-12,w-4,10,BASALT)
	for k in range(0,w-4,10):_r(img,x+2+k,y+h-12+(k/10%2)*4,1,6,BASALT_LT)
	var doors:=maxi(1,rect.size.x/3)
	for i in doors:
		var dx:=x+int(float(w)*float(i+1)/float(doors+1))-6
		_r(img,dx,y+h-wall_h+10,12,wall_h-12-10+8,WOOD_DK)
		_r(img,dx+1,y+h-wall_h+11,10,wall_h-14-10+8,WOOD)
		_r(img,dx-14,y+h-wall_h+10,9,9,OUT)
		_r(img,dx-13,y+h-wall_h+11,7,7,Color("8fc3d8"))

static func _boat(img:Image) -> void:
	var origin:=_px(Rules.BOAT.position)
	var sprite:=FERRY_SPRITE.get_image()
	sprite.convert(Image.FORMAT_RGBA8)
	var footprint:=Rules.BOAT.size*CELL
	var offset:=Vector2i((footprint.x-sprite.get_width())/2,(footprint.y-sprite.get_height())/2)
	_r(img,origin.x-4,origin.y+31,14,2,WOOD_LT)
	img.blend_rect(sprite,Rect2i(Vector2i.ZERO,sprite.get_size()),origin+offset)

static func _station(img:Image) -> void:
	var c:=_px(Rules.STATION)
	_r(img,c.x+14,c.y+8,4,22,STONE_DK)
	_r(img,c.x+4,c.y+2,24,14,OUT)
	_r(img,c.x+5,c.y+3,22,12,Color("2f7aa8"))
	_r(img,c.x+9,c.y+6,14,6,Color("f6f1de"))
	_r(img,c.x+10,c.y+11,3,2,OUT)
	_r(img,c.x+19,c.y+11,3,2,OUT)
	_r(img,c.x+11,c.y+8,10,1,OUT)

static func _stall(img:Image,cell:Vector2i,index:int) -> void:
	var o:=_px(cell)
	var awning:Color=AWNINGS[index%AWNINGS.size()]
	# 桌面與貨品
	_r(img,o.x+2,o.y+16,28,12,OUT)
	_r(img,o.x+3,o.y+17,26,10,WOOD)
	_r(img,o.x+3,o.y+17,26,2,WOOD_LT)
	for k in 4:_r(img,o.x+5+k*6,o.y+13,4,4,AWNINGS[(index+k)%AWNINGS.size()])
	# 柱與布棚（直條紋）
	_r(img,o.x+1,o.y-8,3,26,WOOD_DK)
	_r(img,o.x+28,o.y-8,3,26,WOOD_DK)
	_r(img,o.x-6,o.y-14,44,3,OUT)
	for k in 11:_r(img,o.x-6+k*4,o.y-11,4,12,awning if k%2==0 else HULL_LT)
	_r(img,o.x-6,o.y+1,44,2,OUT)
	for k in 11:_r(img,o.x-6+k*4,o.y+1,3,2,awning if k%2==0 else HULL_LT)

static func _board(img:Image) -> void:
	var o:=_px(Rules.SITE_CELLS["board"])
	_r(img,o.x+5,o.y+14,3,16,WOOD_DK)
	_r(img,o.x+24,o.y+14,3,16,WOOD_DK)
	_r(img,o.x+2,o.y+2,28,18,OUT)
	_r(img,o.x+3,o.y+3,26,16,WOOD)
	_r(img,o.x+5,o.y+5,22,12,Color("e8dcb8"))
	# 小地圖：海（藍）、街屋（紅）、碼頭（棕）
	_r(img,o.x+5,o.y+11,22,6,Color("8fc3d8"))
	_r(img,o.x+7,o.y+6,5,4,ROOF)
	_r(img,o.x+14,o.y+6,6,4,ROOF)
	_r(img,o.x+8,o.y+10,3,6,PLANK)
	_r(img,o.x+21,o.y+9,4,3,PLANK)
	_r(img,o.x+23,o.y+5,3,3,Color("d9574a"))

static func _rack_frame(img:Image,cell:Vector2i) -> void:
	var o:=_px(cell)
	for px in [o.x-8,o.x+38]:
		_r(img,px,o.y-14,4,42,OUT)
		_r(img,px+1,o.y-14,2,42,WOOD_LT)
		_r(img,px-2,o.y+26,8,4,STONE_DK)
	_r(img,o.x-8,o.y-16,50,4,OUT)
	_r(img,o.x-7,o.y-15,48,2,WOOD)
	for i in 5:_r(img,o.x+2+i*8,o.y-12,1,4,OUT)

static func _watch_mark(img:Image,cell:Vector2i) -> void:
	var o:=_px(cell)
	_ellipse(img,o.x+16,o.y+18,12,6,Color(0.2,0.35,0.5,0.35))
	_ellipse(img,o.x+16,o.y+17,11,5,Color("f4ecd2"))
	_ellipse(img,o.x+16,o.y+17,7,3,Color("8fc3d8"))
	_r(img,o.x+15,o.y+4,2,12,WOOD_DK)
	_r(img,o.x+11,o.y+3,10,4,OUT)
	_r(img,o.x+12,o.y+4,8,2,Color("d9574a"))

# ---------------------------------------------------------------- animated layers
static func _ripples(canvas:CanvasItem,at:Vector2,p:Vector2i,t:float) -> void:
	for k in 2:
		var phase:=t*(1.0+0.3*float(k))+float(p.x)*0.9+float(p.y)*0.5+float(k)*2.1
		var yy:=at.y+9.0+float(k)*13.0+2.0*sin(phase)
		var xx:=at.x+3.0+float(k)*6.0+3.0*sin(phase*0.7)
		canvas.draw_line(Vector2(xx,yy),Vector2(xx+16.0,yy),Color(1,1,1,0.4),2.0)
	if p.y==Rules.BAY.position.y:
		var a:=0.35+0.2*sin(t*1.6+float(p.x)*0.8)
		canvas.draw_rect(Rect2(at,Vector2(32,3+roundf(1.5*sin(t*1.6+float(p.x))))),Color(FOAM,a))

# 花火夜：海面上依三個燈架顏色的淡淡倒影，只是氛圍。
static func _shimmer(canvas:CanvasItem,at:Vector2,p:Vector2i,public:Dictionary,t:float) -> void:
	var third:=clampi((p.x-BOUNDS.position.x)*3/BOUNDS.size.x,0,2)
	var color:Color=Rules.COLOR_RGB[lantern_of(public,Rules.SITES[third]).color]
	var a:=SHOW_SHIMMER_STRENGTH*(0.65+0.35*sin(t*2.0+float(p.x)*1.7+float(p.y)*0.9))
	canvas.draw_rect(Rect2(at+Vector2(6,4),Vector2(20,24)),Color(color.r,color.g,color.b,a*0.7))
	canvas.draw_rect(Rect2(at+Vector2(12,0),Vector2(8,32)),Color(color.r,color.g,color.b,a))

static func _rack(canvas:CanvasItem,at:Vector2,state:Dictionary,festival:bool,t:float) -> void:
	var color:Color=Rules.COLOR_RGB[state.color]
	var lit:bool=state.lit
	for i in 5:
		var top:=at+Vector2(2+i*8,-8)
		var sway:=0.0 if t==0.0 else 1.0*sin(t*1.8+float(i)*1.1)
		var body:Color=color if lit else LANTERN_OFF
		if lit and festival:
			var flick:=1.0 if t==0.0 else 0.85+0.15*sin(t*4.6+float(i)*2.0)
			canvas.draw_circle(top+Vector2(sway,8),11.0,Color(color.r,color.g,color.b,0.2*flick))
			canvas.draw_circle(top+Vector2(sway,8),6.0,Color(color.r,color.g,color.b,0.3*flick))
		canvas.draw_rect(Rect2(top+Vector2(sway,0),Vector2(1,3)),OUT)
		canvas.draw_rect(Rect2(top+Vector2(sway-3,3),Vector2(7,9)),OUT)
		canvas.draw_rect(Rect2(top+Vector2(sway-2,4),Vector2(5,7)),body)
		if lit:canvas.draw_rect(Rect2(top+Vector2(sway-1,5),Vector2(2,3)),color.lightened(0.55))
		else:canvas.draw_rect(Rect2(top+Vector2(sway-2,4),Vector2(5,1)),LANTERN_OFF.lightened(0.25))

# ---------------------------------------------------------------- icons
static func _paint_lamp(img:Image,placed:bool) -> void:
	if not placed:_ellipse(img,16,10,13,10,Color(1.0,0.85,0.45,0.18))
	if placed:
		_ellipse(img,16,28,10,3,Color(0,0,0,0.2))
		_r(img,10,26,12,3,STONE_DK)
		_r(img,11,25,10,2,STONE)
	else:
		_r(img,9,27,14,3,STONE_DK)
		_r(img,10,26,12,2,STONE)
	_r(img,15,13,3,13,OUT)
	_r(img,16,13,1,13,WOOD_LT)
	# 燈籠室
	_r(img,10,2,12,3,OUT)
	_r(img,11,3,10,1,ROOF_LT)
	_r(img,9,4,14,11,OUT)
	_r(img,11,6,10,7,Color("f6d27a"))
	_r(img,13,7,4,4,Color("fff1c0"))
	_r(img,10,14,12,2,OUT)
	_r(img,15,4,2,11,OUT)
	_r(img,11,6,2,7,Color("f0b94e"))

static func _paint_lantern(img:Image,id:String) -> void:
	var base:Color=Rules.COLOR_RGB[id]
	_r(img,15,2,2,5,OUT)
	_r(img,9,6,14,3,OUT)
	_ellipse(img,16,17,10,10,OUT)
	_ellipse(img,16,17,9,9,base.darkened(0.2))
	_ellipse(img,15,16,7,7,base)
	_ellipse(img,13,13,3,3,base.lightened(0.5))
	for k in 3:_r(img,8+k*0,12+k*5,16,1,base.darkened(0.3))
	_r(img,9,25,14,3,OUT)
	_r(img,11,25,10,2,Color("e6b043"))
	_r(img,15,28,2,3,Color("e6b043"))

# ---------------------------------------------------------------- hosts
## 小栗：沿用角色圖集（characters.png）的既有 小栗 圖格，裁成 32x48。
static func _xiaoli_frame(face:String) -> Image:
	var atlas:=CHARACTERS.get_image()
	atlas.convert(Image.FORMAT_RGBA8)
	var row:=0
	match face:
		"left":row=1
		"right":row=2
		"up":row=3
	return atlas.get_region(Rect2i(5*48+8,row*48,32,48))

## 老船長：原創，白鬍子、藍色船長帽與深藍外套；step 交替雙腳。
static func _captain_frame(face:String,step:int) -> Image:
	var img:=Image.create_empty(32,48,false,Image.FORMAT_RGBA8)
	var skin:=Color("e8b48c")
	var beard:=Color("f1efe8")
	var coat:=Color("2c4a6b")
	var coat_lt:=Color("46709a")
	var cap:=Color("22364f")
	var legs:=Color("3b3b44")
	var shift:=1 if step==1 else 0
	# 腳與長褲
	_r(img,11,36,10,9,OUT)
	_r(img,12,36,4,8+shift,legs)
	_r(img,17,36,4,8+(1-shift),legs)
	_r(img,11,44+shift,6,3,OUT)
	_r(img,16,44+(1-shift),6,3,OUT)
	# 外套
	_r(img,8,21,16,17,OUT)
	_r(img,9,22,14,15,coat)
	_r(img,9,22,14,2,coat_lt)
	if face=="down":
		_r(img,15,23,2,13,coat_lt)
		for k in 3:_r(img,13,26+k*3,1,1,Color("e6b043"))
		for k in 3:_r(img,18,26+k*3,1,1,Color("e6b043"))
	if face=="up":_r(img,9,28,14,1,cap)
	# 手臂與手
	_r(img,6,23,4,12,OUT)
	_r(img,7,24,2,10,coat)
	_r(img,22,23,4,12,OUT)
	_r(img,23,24,2,10,coat)
	_r(img,7,34,2,2,skin)
	_r(img,23,34,2,2,skin)
	# 頭
	_ellipse(img,16,15,7,7,OUT)
	var head_x:=16
	if face=="left":head_x=15
	if face=="right":head_x=17
	_ellipse(img,head_x,15,6,6,skin if face!="up" else Color("d9d5cc"))
	if face!="up":
		_r(img,head_x-3 if face=="down" else head_x+(-3 if face=="left" else 1),13,2,2,OUT)
		if face=="down":_r(img,head_x+2,13,2,2,OUT)
		# 白鬍子
		_r(img,head_x-5 if face=="down" else head_x-4,17,10 if face=="down" else 8,6,OUT)
		_r(img,head_x-4 if face=="down" else head_x-3,17,8 if face=="down" else 6,5,beard)
		_r(img,head_x-2 if face=="down" else head_x-1,16,4 if face=="down" else 3,1,beard)
		_r(img,head_x-1,22,3,1,Color("d4d0c4"))
	else:
		_r(img,10,12,12,6,Color("d9d5cc"))
	# 船長帽
	_r(img,9,5,14,7,OUT)
	_r(img,10,6,12,5,cap)
	_r(img,10,9,12,2,Color("e6b043"))
	_r(img,7 if face!="right" else 9,10,18 if face=="down" or face=="up" else 16,3,OUT)
	_r(img,8 if face!="right" else 10,10,16 if face=="down" or face=="up" else 14,2,cap)
	_r(img,15,7,3,2,Color("f1efe8"))
	return img
