extends RefCounted
## 屏東車城・海口聽風夜 美術（全部程式繪製，32px 格）。
## 地面底圖 texture() 為靜態；海浪、風旗、風鈴擺動在 draw_cell() 以時間繪製，still=true（減少動態）時為靜止姿勢。
const Rules=preload("res://scripts/haikou_wind_night.gd")
const CELL:=32
const BOUNDS:=Rules.BOUNDS
const W:=60*32
const H:=40*32
const TERRAIN:=preload("res://assets/village-preview/terrain.png")
const PROPS:=preload("res://assets/village-preview/props.png")
const GRASS_TILE:=Rect2i(0,0,CELL,CELL)
const SAND_TILE:=Rect2i(CELL,CELL,CELL,CELL)
const DIRT_TILE:=Rect2i(0,CELL,CELL,CELL)
const WATER_TILE:=Rect2i(0,CELL*2,CELL,CELL)
const OUT:=Color("3a2a1a")
const SEA_SHALLOW:=Color("8fd0d0")
const FOAM:=Color("e8f6f2")
const SAND_DK:=Color("d2bb82")
const SAND_LT:=Color("f1e3b8")
const GRASS_B:=Color("98a64e")
const GRASS_C:=Color("bcc46a")
const STONE:=Color("9c9a92")
const STONE_DK:=Color("74726c")
const STONE_LT:=Color("b9b6ac")
const ROCK:=Color("5f6366")
const ROCK_LT:=Color("858a8c")
const ASPHALT:=Color("6b6e73")
const ASPHALT_LINE:=Color("e8e0b0")
const DIRT_DK:=Color("b8955e")
const WOOD:=Color("8a5a30")
const WOOD_LT:=Color("b07a44")
const WOOD_DK:=Color("57351b")
const PLANK:=Color("c79a62")
const PLANK_LT:=Color("dcb77c")
const SHELL:=Color("f6e4e8")
const SHELL_PINK:=Color("e7a9bb")
const SHELL_DK:=Color("c98399")
const FLAG_STRONG:=Color("cf4f3a")
const FLAG_STRONG_LT:=Color("f4d9c6")
const FLAG_GENTLE:=Color("a8dad0")
const FLAG_GENTLE_DK:=Color("6fb0a6")
const LANTERN:=Color("f0a24a")
const LANTERN_GLOW:=Color(1.0,0.72,0.3,0.32)
const GLOW:=Color(1.0,0.9,0.5,0.26)
const BAR_LEN:={"short":7,"mid":12,"long":18}
static var cache:Dictionary={}

# ---------------------------------------------------------------- public API
static func texture() -> Texture2D:
	if cache.has("ground"):return cache["ground"]
	var img:=Image.create_empty(W,H+CELL,false,Image.FORMAT_RGBA8)
	var atlas:=TERRAIN.get_image()
	atlas.convert(Image.FORMAT_RGBA8)
	var tide_tiles:=_tide_tiles(atlas)
	for ly in BOUNDS.size.y:
		for lx in BOUNDS.size.x:
			_cell(img,atlas,tide_tiles,Vector2i(lx+BOUNDS.position.x,ly+BOUNDS.position.y),lx*CELL,ly*CELL)
	for i in 8:_grass(img,atlas,i*CELL,H,i,7)
	_coast_props(img)
	_workshop(img)
	_table(img)
	for site:String in Rules.SITES:_site_base(img,Rules.SITE_CELLS[site])
	_station(img)
	for key:String in Rules.SEATS:_bench(img,Rules.SEATS[key])
	cache["ground"]=ImageTexture.create_from_image(img)
	return cache["ground"]

## 世界格 p 在底圖上的來源矩形（區外用最下方預留的草地列）。
static func ground_source(p:Vector2i) -> Rect2:
	if BOUNDS.has_point(p):return Rect2(Vector2(p-BOUNDS.position)*float(CELL),Vector2(CELL,CELL))
	return Rect2(Vector2(posmod(p.x,8),40)*float(CELL),Vector2(CELL,CELL))

## 世界格 p 的動態疊圖。at 是該格左上角的螢幕座標；still 為 true 時完全靜態。
static func draw_cell(canvas:CanvasItem,at:Vector2,p:Vector2i,public:Dictionary,time:float,still:bool) -> void:
	var t:=0.0 if still else time
	var show:bool=public.get("show",false)==true
	if p.x<=Rules.SEAWALL.position.x and p.x>=Rules.SEA.position.x:_waves(canvas,at,p,t)
	if Rules.SEATS.has("%d,%d"%[p.x,p.y]) and show:_post_lantern(canvas,at+Vector2(26,2),t)
	if p==Rules.SITE_CELLS["guide"] and show:_post_lantern(canvas,at+Vector2(26,0),t+1.0)
	for site:String in Rules.SITES:
		if p==Rules.SITE_CELLS[site]:_site(canvas,at,site,public,t,show)

## 這一站目前的風勢（缺資料時用和緩海風）。
static func wind_of(public:Dictionary,site:String) -> Dictionary:
	var wind:Variant=public.get("wind",{})
	var entry:Variant=wind.get(site,{}) if wind is Dictionary else {}
	if not entry is Dictionary:entry={}
	return {"dir":str(entry.get("dir","東")),"strength":str(entry.get("strength","gentle"))}

static func spot_icon(spot:String) -> Texture2D:
	return _icon("spot_"+spot,_paint_spot.bind(spot))

static func material_icon(material:String) -> Texture2D:
	return _icon("material_"+material,_paint_material.bind(material))

static func length_icon(length:String) -> Texture2D:
	if not BAR_LEN.has(length):return null
	return _icon("length_"+length,_paint_length.bind(length))

static func flag_icon(strength:String) -> Texture2D:
	return _icon("flag_"+strength,_paint_flag.bind(strength))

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

# ---------------------------------------------------------------- ground
static func _grass(img:Image,atlas:Image,x:int,y:int,a:int,b:int) -> void:
	img.blit_rect(atlas,GRASS_TILE,Vector2i(x,y))
	for k in 5:
		var hh:=_h(a+k,b,11)
		_r(img,x+hh%28,y+(hh/28)%28,2,3,GRASS_C if k%2==0 else GRASS_B)

static func _sand(img:Image,atlas:Image,x:int,y:int,p:Vector2i) -> void:
	img.blit_rect(atlas,SAND_TILE,Vector2i(x,y))
	for k in 6:
		var hh:=_h(p.x*7+k,p.y,13)
		_r(img,x+hh%29,y+(hh/29)%29,2,1,SAND_DK)

static func _beach_edge(img:Image,atlas:Image,p:Vector2i,x:int,y:int) -> void:
	for row in CELL:
		var coast_y:=p.y*CELL+row
		var edge:=39*CELL+roundi(sin(coast_y*0.029)*21.0+sin(coast_y*0.087)*7.0)
		var span:=clampi(edge-p.x*CELL,0,CELL)
		if span>0:
			img.blit_rect(atlas,Rect2i(SAND_TILE.position+Vector2i(0,row),Vector2i(span,1)),Vector2i(x,y+row))

static func _coast_props(img:Image) -> void:
	var atlas:=PROPS.get_image()
	atlas.convert(Image.FORMAT_RGBA8)
	for prop:Array in [
		[Vector2i(39,16),Vector2i(3,1)],[Vector2i(40,19),Vector2i(2,1)],
		[Vector2i(39,24),Vector2i(1,1)],[Vector2i(41,35),Vector2i(3,1)],
		[Vector2i(38,42),Vector2i(2,1)],[Vector2i(42,45),Vector2i(1,1)],
		[Vector2i(54,24),Vector2i(2,2)],[Vector2i(57,34),Vector2i(3,1)]]:
		var cell:Vector2i=prop[0]
		var tile:Vector2i=prop[1]
		var at:Vector2i=(cell-BOUNDS.position)*CELL-Vector2i(16,24)
		img.blend_rect(atlas,Rect2i(tile*64,Vector2i(64,64)),at)

static func _stone_block(img:Image,x:int,y:int,w:int,h:int,base:Color) -> void:
	_r(img,x,y,w,h,base)
	_r(img,x,y,w,1,STONE_LT)
	_r(img,x,y+h-1,w,1,STONE_DK)
	_r(img,x+w-1,y,1,h,STONE_DK)

static func _boulder(img:Image,cx:int,cy:int,r:int) -> void:
	_ellipse(img,cx,cy+1,r+1,r,OUT)
	_ellipse(img,cx,cy,r,r-1,ROCK)
	_ellipse(img,cx-1,cy-1,maxi(r-3,1),maxi(r-4,1),ROCK_LT)

static func _tide_tiles(atlas:Image) -> Array[Image]:
	var tiles:Array[Image]=[]
	for column in Rules.SEA.size.x:
		var tile:=atlas.get_region(WATER_TILE)
		for y in CELL:
			for x in CELL:
				var shore:=smoothstep(0.35,1.0,float(column*CELL+x)/float(Rules.SEA.size.x*CELL))
				var color:=tile.get_pixel(x,y)
				tile.set_pixel(x,y,color.lerp(SEA_SHALLOW,shore*0.62))
		tiles.append(tile)
	return tiles

static func _cell(img:Image,atlas:Image,tide_tiles:Array[Image],p:Vector2i,x:int,y:int) -> void:
	if Rules.SEA.has_point(p):
		img.blit_rect(tide_tiles[p.x-Rules.SEA.position.x],Rect2i(0,0,CELL,CELL),Vector2i(x,y))
		for k in 3:
			var hh:=_h(p.x*5+k,p.y,17)
			_r(img,x+hh%24,y+(hh/24)%28,6,1,SEA_SHALLOW if p.x<=19 else FOAM)
		# 北堤的消波塊（靠海面，只是背景）與南側礁岩。
		if p.y<=11 and p.x>=16 and _h(p.x,p.y,19)%3!=0:_boulder(img,x+16,y+16,9)
		if p.y>=44 and p.x>=17 and _h(p.x,p.y,23)%3==0:_boulder(img,x+12+_h(p.x,p.y,29)%8,y+12+_h(p.y,p.x,31)%8,6+_h(p.x,p.y,37)%4)
		return
	if Rules.SEAWALL.has_point(p):
		if p.x==Rules.SEAWALL.position.x:
			_r(img,x,y,CELL,CELL,STONE_DK)
			for row in 2:_stone_block(img,x+(row*7)%12,y+row*16,CELL-(row*7)%12,15,STONE)
		else:
			_r(img,x,y,CELL,CELL,STONE_LT)
			_r(img,x,y+15,CELL,1,STONE)
			_r(img,x+10+(p.y%2)*8,y,1,15,STONE)
			_r(img,x+20-(p.y%2)*8,y+16,1,16,STONE)
			_r(img,x+CELL-2,y,2,CELL,STONE_DK)
		return
	if p.x>=61 and p.x<=66:
		_r(img,x,y,CELL,CELL,ASPHALT)
		if p.x==63:_r(img,x+14,y+4,4,10,ASPHALT_LINE)
		if p.x==61:_r(img,x,y,3,CELL,STONE_LT)
		if p.x==66:_r(img,x+CELL-3,y,3,CELL,STONE_LT)
		return
	if p.x<=37:
		_sand(img,atlas,x,y,p)
	else:
		_grass(img,atlas,x,y,p.x,p.y)
		if p.x<=40:_beach_edge(img,atlas,p,x,y)
	# 步道：由海堤、經工坊開口到站牌。
	if (p.y==29 or p.y==30) and ((p.x>=25 and p.x<=42) or (p.x>=52 and p.x<=60)):
		img.blit_rect(atlas,DIRT_TILE,Vector2i(x,y))
		for k in 3:
			var hh:=_h(p.x+k,p.y,43)
			_r(img,x+hh%28,y+(hh/28)%28,3,2,DIRT_DK)
	# 南緣礁岩與北緣碎石（低矮背景，仍可走過）。
	if p.y>=47 and p.x<=46 and _h(p.x,p.y,47)%3==0:_boulder(img,x+10+_h(p.x,p.y,53)%12,y+12+_h(p.y,p.x,59)%10,6+_h(p.x,p.y,61)%4)
	if p.y<=11 and p.x>=25 and p.x<=44 and _h(p.x,p.y,67)%4==0:_boulder(img,x+16,y+16,7)
	# 漁寮：翻扣的小船與漁網堆，放在不擋路的地方。
	if (p.x==41 and p.y==16) or (p.x==42 and p.y==16):_upturned_boat(img,x,y,p.x==41)
	if (p.x==41 and p.y==40) or (p.x==42 and p.y==40):_upturned_boat(img,x,y,p.x==41)
	if p.x==36 and (p.y==22 or p.y==38):_net_pile(img,x,y)

static func _upturned_boat(img:Image,x:int,y:int,left:bool) -> void:
	_r(img,x+(8 if left else 0),y+10,24 if left else 24,12,OUT)
	_r(img,x+(9 if left else 0),y+11,22 if left else 23,10,WOOD)
	_r(img,x+(9 if left else 0),y+13,22 if left else 23,2,WOOD_LT)
	_r(img,x+(9 if left else 0),y+19,22 if left else 23,2,WOOD_DK)
	if left:_r(img,x+6,y+13,3,6,WOOD_DK)

static func _net_pile(img:Image,x:int,y:int) -> void:
	_ellipse(img,x+16,y+18,12,8,OUT)
	_ellipse(img,x+16,y+17,11,7,Color("5f8f86"))
	for k in 4:_r(img,x+7+k*5,y+12,1,10,Color("8fb9ae"))
	_r(img,x+6,y+17,20,1,Color("8fb9ae"))

# 工坊：北、東、南三面是實牆（無法走入），西側整排開口；地板為木板。
static func _workshop(img:Image) -> void:
	var shop:Rect2i=Rules.WORKSHOP
	for sy in range(shop.position.y,shop.end.y):
		for sx in range(shop.position.x,shop.end.x):
			var x:=(sx-BOUNDS.position.x)*CELL
			var y:=(sy-BOUNDS.position.y)*CELL
			var wall:=sy==shop.position.y or sy==shop.end.y-1 or sx==shop.end.x-1
			if wall:
				_r(img,x,y,CELL,CELL,WOOD_DK)
				_r(img,x+1,y+1,CELL-2,CELL-2,WOOD)
				for k in 4:_r(img,x+3+k*8,y+1,1,CELL-2,WOOD_DK)
				_r(img,x+1,y+1,CELL-2,3,WOOD_LT)
				if (sx+sy)%3==0:
					_r(img,x+9,y+9,14,10,OUT)
					_r(img,x+10,y+10,12,8,Color("a9d4d6"))
			else:
				_r(img,x,y,CELL,CELL,PLANK)
				for k in 4:_r(img,x,y+k*8+7,CELL,1,WOOD_LT if k%2==0 else Color("a07844"))
				_r(img,x+10+(sy%2)*9,y,1,CELL,Color("a07844"))
	# 西側開口門檻
	for sy in range(shop.position.y+1,shop.end.y-1):
		var x:=(shop.position.x-BOUNDS.position.x)*CELL
		_r(img,x,(sy-BOUNDS.position.y)*CELL,6,CELL,PLANK_LT)

# 回收料桌（guide）與兩堆回收料：木片與貝殼。
static func _table(img:Image) -> void:
	var g:Vector2i=Rules.SITE_CELLS["guide"]
	var x:=(g.x-1-BOUNDS.position.x)*CELL
	var y:=(g.y-BOUNDS.position.y)*CELL
	_r(img,x+1,y+4,CELL*3-2,26,OUT)
	_r(img,x+3,y+6,CELL*3-6,22,WOOD)
	_r(img,x+3,y+6,CELL*3-6,3,WOOD_LT)
	for k in 5:_r(img,x+6+k*18,y+9,1,17,WOOD_DK)
	# 桌上的木片、貝殼
	for k in 3:
		_r(img,x+8+k*7,y+11,5,11,PLANK)
		_r(img,x+8+k*7,y+11,5,2,PLANK_LT)
	for k in 3:
		_ellipse(img,x+58+k*10,y+17,4,3,SHELL)
		_r(img,x+55+k*10,y+17,6,1,SHELL_PINK)
	# 左右兩側的料堆（木板堆／貝殼堆）
	var wx:=(g.x-3-BOUNDS.position.x)*CELL
	var wy:=(g.y-2-BOUNDS.position.y)*CELL
	for k in 4:
		_r(img,wx+4,wy+8+k*5,26,4,OUT)
		_r(img,wx+5,wy+9+k*5,24,2,PLANK if k%2==0 else PLANK_LT)
	var sx:=(g.x+2-BOUNDS.position.x)*CELL
	_ellipse(img,sx+16,wy+20,13,9,OUT)
	_ellipse(img,sx+16,wy+19,12,8,SHELL)
	for k in 4:
		_ellipse(img,sx+8+k*5,wy+18+(k%2)*3,3,2,SHELL_PINK)
		_r(img,sx+6+k*5,wy+16+(k%2)*3,1,4,SHELL_DK)

# 每站的固定底座：小石臺，風旗桿與風鈴架在動態層畫。
static func _site_base(img:Image,cell:Vector2i) -> void:
	var x:=(cell.x-BOUNDS.position.x)*CELL
	var y:=(cell.y-BOUNDS.position.y)*CELL
	_ellipse(img,x+16,y+27,15,5,SAND_DK)
	_ellipse(img,x+16,y+26,14,4,SAND_LT)
	_r(img,x+27,y+27,5,3,STONE)
	_r(img,x+27,y+27,5,1,STONE_LT)

static func _station(img:Image) -> void:
	var c:=Rules.STATION
	var x:=(c.x-BOUNDS.position.x)*CELL
	var y:=(c.y-BOUNDS.position.y)*CELL
	_r(img,x+14,y+8,4,22,STONE_DK)
	_r(img,x+4,y+2,24,14,OUT)
	_r(img,x+5,y+3,22,12,Color("3f7fb0"))
	_r(img,x+9,y+6,14,6,Color("f6f1de"))
	_r(img,x+10,y+11,3,2,OUT)
	_r(img,x+19,y+11,3,2,OUT)

static func _bench(img:Image,cell:Vector2i) -> void:
	var x:=(cell.x-BOUNDS.position.x)*CELL
	var y:=(cell.y-BOUNDS.position.y)*CELL
	_r(img,x+6,y+6,22,22,OUT)
	_r(img,x+22,y+7,5,20,WOOD_DK)
	for k in 3:_r(img,x+7,y+7+k*7,15,6,PLANK if k%2==0 else PLANK_LT)
	_r(img,x+7,y+26,3,2,WOOD_DK)
	_r(img,x+7,y+6,3,2,WOOD_DK)

# ---------------------------------------------------------------- animated layers
static func _waves(canvas:CanvasItem,at:Vector2,p:Vector2i,t:float) -> void:
	if p.x==Rules.SEAWALL.position.x:
		# 堤腳浪花：靠海的一側呼吸
		var a:=0.35+0.25*sin(t*1.6+float(p.y)*0.8)
		canvas.draw_rect(Rect2(at+Vector2(0,0),Vector2(4+roundf(2.0*sin(t*1.6+float(p.y))),32)),Color(FOAM,a))
		return
	for k in 2:
		var phase:=t*(1.1+0.3*float(k))+float(p.x)*0.9+float(p.y)*0.5+float(k)*2.1
		var yy:=at.y+9.0+float(k)*13.0+2.0*sin(phase)
		var xx:=at.x+3.0+float(k)*6.0+3.0*sin(phase*0.7)
		canvas.draw_line(Vector2(xx,yy),Vector2(xx+16.0,yy),Color(1,1,1,0.45),2.0)
	if p.x==Rules.SEA.end.x-1:
		var a:=0.4+0.3*sin(t*1.6+float(p.y)*0.8+1.2)
		canvas.draw_line(at+Vector2(22.0+2.0*sin(t*1.6+float(p.y)),0),at+Vector2(22.0+2.0*sin(t*1.6+float(p.y)),32),Color(FOAM,a),3.0)

static func _post_lantern(canvas:CanvasItem,at:Vector2,t:float) -> void:
	var flick:=0.85+0.15*sin(t*5.0+at.x*0.1)
	canvas.draw_circle(at+Vector2(2,6),9.0,Color(LANTERN_GLOW,0.3*flick))
	canvas.draw_rect(Rect2(at+Vector2(1,10),Vector2(2,12)),WOOD_DK)
	canvas.draw_rect(Rect2(at+Vector2(-1,2),Vector2(6,8)),OUT)
	canvas.draw_rect(Rect2(at+Vector2(0,3),Vector2(4,6)),LANTERN)

static func _site(canvas:CanvasItem,at:Vector2,site:String,public:Dictionary,t:float,show:bool) -> void:
	var wind:=wind_of(public,site)
	var strong:bool=wind.strength=="strong"
	var rec:Dictionary={}
	var sites:Variant=public.get("sites",{})
	if sites is Dictionary and sites.get(site,{}) is Dictionary:rec=sites[site]
	var spot:String=str(rec.get("spot",""))
	var material:String=str(rec.get("material",""))
	var hung:Array=rec.get("hung",[]) if rec.get("hung",[]) is Array else []
	var done:bool=rec.get("done",false)==true
	if done:
		var pulse:=0.0 if t==0.0 else 0.06*sin(t*2.0)
		canvas.draw_circle(at+Vector2(14,12),24.0,Color(GLOW.r,GLOW.g,GLOW.b,GLOW.a+pulse))
		canvas.draw_circle(at+Vector2(14,12),15.0,Color(GLOW.r,GLOW.g,GLOW.b,GLOW.a+pulse))
	# 位置標記（地面帶）
	_spot_band(canvas,at,spot)
	# 風旗桿與旗
	canvas.draw_rect(Rect2(at+Vector2(27,-33),Vector2(4,64)),OUT)
	canvas.draw_rect(Rect2(at+Vector2(28,-32),Vector2(2,62)),WOOD_LT)
	canvas.draw_circle(at+Vector2(29,-34),3.0,Color("f0c860"))
	_flag(canvas,at+Vector2(27,-30),strong,str(wind.dir),t)
	# 風鈴架
	canvas.draw_rect(Rect2(at+Vector2(2,-1),Vector2(3,26)),WOOD_DK)
	canvas.draw_rect(Rect2(at+Vector2(23,-1),Vector2(3,26)),WOOD_DK)
	canvas.draw_rect(Rect2(at+Vector2(1,-2),Vector2(26,4)),WOOD)
	canvas.draw_rect(Rect2(at+Vector2(1,-2),Vector2(26,1)),WOOD_LT)
	var amp:=2.0 if strong else 1.0
	for slot in Rules.SLOTS:
		var top:=at+Vector2(8+slot*6,2)
		if slot>=hung.size():
			if material!="":canvas.draw_circle(top+Vector2(0,2),1.5,WOOD_DK)
			continue
		var length:String=_length_name(hung[slot])
		var h:float=float(BAR_LEN.get(length,12))
		var use:String=material if material!="mixed" else ("wood" if slot%2==0 else "shell")
		var sway:=amp*sin(t*(3.4 if strong else 1.7)+float(slot)*1.3)
		_bar(canvas,top,h,sway,use)
	if show:_post_lantern(canvas,at+Vector2(-6,-4),t+float(site.length()))

static func _length_name(value:Variant) -> String:
	if value is String or value is StringName:
		return str(value) if Rules.LENGTHS.has(str(value)) else "mid"
	if value is int or value is float:
		return Rules.LENGTHS[clampi(int(value),0,Rules.LENGTHS.size()-1)]
	return "mid"

static func _bar(canvas:CanvasItem,top:Vector2,h:float,sway:float,kind:String) -> void:
	var bottom:=top+Vector2(sway,h+1.0)
	canvas.draw_line(top,bottom,OUT,5.0)
	if kind=="shell":
		canvas.draw_line(top,bottom,SHELL,3.0)
		canvas.draw_line(top+Vector2(0.5,1),bottom+Vector2(0.5,-1),SHELL_PINK,1.0)
		canvas.draw_circle(bottom,2.4,SHELL_PINK)
	else:
		canvas.draw_line(top,bottom,PLANK,3.0)
		canvas.draw_line(top+Vector2(-1,0),bottom+Vector2(-1,0),PLANK_LT,1.0)
		canvas.draw_line(top+Vector2(1,0),bottom+Vector2(1,0),WOOD,1.0)

static func _spot_band(canvas:CanvasItem,at:Vector2,spot:String) -> void:
	var y:=at.y+23.0
	if spot=="lee":
		# 背風：矮石堤擋在風來的一側。
		for k in 3:
			canvas.draw_rect(Rect2(Vector2(at.x+1+k*8,y),Vector2(9,8)),OUT)
			canvas.draw_rect(Rect2(Vector2(at.x+2+k*8,y+1),Vector2(7,6)),STONE if k%2==0 else STONE_LT)
		canvas.draw_rect(Rect2(Vector2(at.x+1,y+8),Vector2(25,2)),Color(0.2,0.3,0.4,0.25))
	elif spot=="open":
		# 迎風：旗下空曠處，向外的箭頭。
		canvas.draw_arc(Vector2(at.x+14,y+4),9.0,0.0,TAU,20,Color("e8b23c"),2.0)
		for d:Vector2 in [Vector2(-1,0),Vector2(1,0),Vector2(0,1)]:
			var c:=Vector2(at.x+14,y+4)+d*11.0
			canvas.draw_line(c,c+d*4.0,Color("e8b23c"),2.0)
	else:
		canvas.draw_arc(Vector2(at.x+14,y+4),9.0,0.0,TAU,14,Color(0.5,0.4,0.25,0.5),1.0)

static func _flag(canvas:CanvasItem,top:Vector2,strong:bool,dir:String,t:float) -> void:
	var length:=30.0 if strong else 16.0
	var height:=9.0 if strong else 7.0
	var slope:=(0.45 if dir.begins_with("東北") else 0.08) + (0.0 if strong else 0.75)
	var amp:=3.0 if strong else 1.0
	var speed:=10.0 if strong else 2.4
	var n:=6
	var base:=FLAG_STRONG if strong else FLAG_GENTLE
	for i in n:
		var a:=length*float(i)/float(n)
		var b:=length*float(i+1)/float(n)
		var ya:=top.y+slope*a+amp*sin(t*speed-float(i)*1.1)*float(i)/float(n)
		var yb:=top.y+slope*b+amp*sin(t*speed-float(i+1)*1.1)*float(i+1)/float(n)
		var col:=base
		if strong and i%2==1:col=FLAG_STRONG_LT
		elif not strong and i==n-1:col=FLAG_GENTLE_DK
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(top.x-a,ya),Vector2(top.x-b,yb),Vector2(top.x-b,yb+height),Vector2(top.x-a,ya+height)]),col)
	if strong:
		# 順風的風痕：強陣風才有。
		for k in 3:
			var off:=0.0 if t==0.0 else fmod(t*24.0+float(k)*7.0,10.0)
			var yy:=top.y+2.0+float(k)*6.0
			canvas.draw_line(Vector2(top.x+6.0+off,yy),Vector2(top.x+12.0+off,yy),Color(1,1,1,0.7-0.05*off),1.5)

# ---------------------------------------------------------------- 32px icons
static func _paint_flag(img:Image,strength:String) -> void:
	_r(img,22,3,3,27,OUT)
	_r(img,23,4,1,25,WOOD_LT)
	if strength=="strong":
		for col in 19:
			var yoff:=int(roundf(sin(float(col)*0.6)*2.0))
			_r(img,21-col,5+yoff,1,10,OUT if col==18 else FLAG_STRONG)
			if col%4>=2:_r(img,21-col,8+yoff,1,3,FLAG_STRONG_LT)
		for k in 3:_r(img,26,6+k*4,5-(k%2),1,Color("c7d8de"))
	else:
		for col in 10:
			var drop:=int(roundf(float(col)*0.7))
			_r(img,21-col,8+drop,1,7,FLAG_GENTLE if col<8 else FLAG_GENTLE_DK)
		_r(img,12,16,1,1,FLAG_GENTLE_DK)

static func _paint_spot(img:Image,spot:String) -> void:
	if spot=="lee":
		for k in 3:
			_stone_block(img,2+k*10,18,10,8,STONE if k%2==0 else STONE_LT)
		_stone_block(img,7,10,10,8,STONE_LT)
		_stone_block(img,17,10,10,8,STONE)
		_r(img,4,27,26,2,Color(0.3,0.4,0.5,0.6))
		_r(img,22,2,2,6,WOOD_DK)
		_r(img,21,8,4,6,PLANK)
	else:
		_ellipse(img,16,22,13,6,Color("f1e3b8"))
		for i in 3:_r(img,3+i*0,21,1,1,Color("e8b23c"))
		var gold:=Color("e8b23c")
		_r(img,4,21,6,2,gold)
		_r(img,3,19,2,6,gold)
		_r(img,22,21,6,2,gold)
		_r(img,27,19,2,6,gold)
		_r(img,15,6,2,8,gold)
		_r(img,12,12,8,2,gold)
		_ellipse(img,16,5,3,3,Color("f6d46a"))

static func _paint_material(img:Image,material:String) -> void:
	_r(img,2,3,28,3,WOOD_DK)
	_r(img,2,3,28,1,WOOD_LT)
	for i in 3:
		var kind:=material
		if material=="mixed":kind="wood" if i%2==0 else "shell"
		var x:=4+i*9
		_r(img,x+3,6,1,3,OUT)
		if kind=="shell":
			_ellipse(img,x+3,17,4,8,OUT)
			_ellipse(img,x+3,17,3,7,SHELL)
			_r(img,x+3,10,1,14,SHELL_PINK)
			_r(img,x+1,12,5,1,SHELL_PINK)
			_r(img,x+1,17,5,1,SHELL_PINK)
			_r(img,x+2,24,3,1,SHELL_DK)
		else:
			_r(img,x,9,7,19,OUT)
			_r(img,x+1,10,5,17,PLANK)
			_r(img,x+1,10,1,17,PLANK_LT)
			_r(img,x+4,12,1,12,WOOD)
			_r(img,x+3,20,1,5,WOOD)

static func _paint_length(img:Image,length:String) -> void:
	var h:=int(BAR_LEN[length])+4
	var shade:Color={"short":PLANK_LT,"mid":PLANK,"long":Color("a97c45")}[length]
	_r(img,4,3,24,3,WOOD_DK)
	_r(img,4,3,24,1,WOOD_LT)
	_r(img,15,6,2,2,OUT)
	_r(img,11,8,10,h+2,OUT)
	_r(img,12,9,8,h,shade)
	_r(img,12,9,2,h,PLANK_LT)
	_r(img,18,9,2,h,WOOD)
	# 長度刻度，讓三種長度一眼可分
	for k in range(0,h,4):_r(img,23,9+k,4,1,WOOD_DK)
