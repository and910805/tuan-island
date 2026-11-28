@static_unload
extends RefCounted
## 新社工坊（香菇）的手繪像素圖，全部 32×32、透明底、整數像素、靜態：
##
##  * 背包圖示
##      xinshe_fresh_shiitake   鮮香菇：兩朵圓胖的褐色菇傘，長在一小段本地菇床（段木＋青苔）上；
##      xinshe_dried_shiitake   香菇乾：淺竹盤裡幾朵皺縮的深色菇傘，傘面有淺色裂紋；
##      xinshe_braised_shiitake 滷香菇：褐色／奶油色小陶碟，盛著油亮的滷菇與一點蔥花，上方一縷熱氣。
##  * 世界物件（佔 1 格寬）
##      cultivated_log  段木：橫臥的椴木段，左端露出年輪，樹皮上有接種孔，長出數朵香菇；
##      drying_rack     曬菇架：兩層竹架，每層一只竹匾，匾上排著香菇。
##  * 全部以固定座標的色塊手工堆出；只有菇傘與碟緣用到一個小小的橢圓填色函式。
##  * icon(id) 對上述五個 id 回傳快取過的 Texture2D，其他 id 回傳 null。
const IDS:=["xinshe_fresh_shiitake","xinshe_dried_shiitake","xinshe_braised_shiitake","cultivated_log","drying_rack"]
const CLEAR:=Color(0,0,0,0)
const SHADOW:=Color(0.18,0.13,0.08,0.3)
const CAP:=Color("9a6234")
const CAP_LIGHT:=Color("c68a52")
const CAP_DARK:=Color("5e3519")
const CAP_SPOT:=Color("e8cfa0")
const STEM:=Color("efe0bd")
const STEM_DARK:=Color("c9b182")
const BARK:=Color("6b4a2f")
const BARK_LIGHT:=Color("8d6a41")
const BARK_DARK:=Color("43301e")
const WOOD_CUT:=Color("d9b27a")
const WOOD_RING:=Color("a97a47")
const MOSS:=Color("5f8f3e")
const MOSS_LIGHT:=Color("8fbf5a")
const BAMBOO:=Color("d8b866")
const BAMBOO_LIGHT:=Color("f0d98c")
const BAMBOO_DARK:=Color("94703a")
const BAMBOO_DEEP:=Color("6a4d28")
const DRIED:=Color("5a3a22")
const DRIED_LIGHT:=Color("8a5f3a")
const DRIED_DARK:=Color("33200f")
const CERAMIC:=Color("f1e4c8")
const CERAMIC_SHADE:=Color("cdb78e")
const GLAZE:=Color("9a5f33")
const GLAZE_DARK:=Color("6a3b1d")
const SAUCE:=Color("7a4420")
const SAUCE_LIGHT:=Color("b87a42")
const SCALLION:=Color("6fb04a")
const STEAM:=Color(1,1,1,0.55)
static var cache:Dictionary={}

static func has_item(id:String) -> bool:
	return id in IDS

## Cached 32×32 texture for one of IDS; null for anything else.
static func icon(id:String) -> Texture2D:
	if not id in IDS:return null
	if cache.has(id):return cache[id]
	var img:=_blank()
	match id:
		"xinshe_fresh_shiitake":_fresh(img)
		"xinshe_dried_shiitake":_dried(img)
		"xinshe_braised_shiitake":_braised(img)
		"cultivated_log":_log(img)
		"drying_rack":_rack(img)
	cache[id]=ImageTexture.create_from_image(img)
	return cache[id]

## World props share the same textures (one tile wide).
static func prop(id:String) -> Texture2D:
	return icon(id) if id in ["cultivated_log","drying_rack"] else null

static func draw_prop(canvas:CanvasItem,at:Vector2,id:String) -> void:
	var tex:=prop(id)
	if tex!=null:canvas.draw_texture(tex,at)

# ----------------------------------------------------------------- helpers --

static func _blank() -> Image:
	var img:=Image.create_empty(32,32,false,Image.FORMAT_RGBA8)
	img.fill(CLEAR)
	return img

static func _r(img:Image,x:int,y:int,w:int,h:int,c:Color) -> void:
	var box:=Rect2i(x,y,w,h).intersection(Rect2i(0,0,img.get_width(),img.get_height()))
	if box.size.x>0 and box.size.y>0:img.fill_rect(box,c)

static func _px(img:Image,x:int,y:int,c:Color) -> void:
	if x>=0 and y>=0 and x<img.get_width() and y<img.get_height():img.set_pixel(x,y,c)

## Filled ellipse centred on (cx,cy); `half`: 0 full, -1 upper half only, 1 lower half only.
static func _ell(img:Image,cx:float,cy:float,rx:float,ry:float,c:Color,half:int=0) -> void:
	for y in range(int(floor(cy-ry)),int(ceil(cy+ry))+1):
		var py:=y+0.5
		if half<0 and py>cy:continue
		if half>0 and py<cy:continue
		for x in range(int(floor(cx-rx)),int(ceil(cx+rx))+1):
			var dx:=(x+0.5-cx)/rx
			var dy:=(py-cy)/ry
			if dx*dx+dy*dy<=1.0:_px(img,x,y,c)

## Plump mushroom cap seen from the side: dark rim, body, soft highlight, flat dark underside.
static func _dome(img:Image,cx:float,cy:float,rx:float,ry:float,base:Color,light:Color,dark:Color) -> void:
	_ell(img,cx,cy,rx,ry,dark,-1)
	_ell(img,cx,cy,rx-1,ry-1,base,-1)
	_ell(img,cx-rx*0.3,cy-ry*0.55,rx*0.38,ry*0.28,light)
	_r(img,int(round(cx-rx)),int(cy),int(round(rx*2)),1,dark)

# ------------------------------------------------------------------- fresh --

static func _fresh(img:Image) -> void:
	_r(img,3,29,26,2,SHADOW)
	# Local mushroom bed: a short bark-covered log segment with moss.
	_r(img,3,24,26,5,BARK_DARK)
	_r(img,4,23,24,5,BARK)
	_r(img,4,23,24,1,BARK_LIGHT)
	for x in [7,13,19,25]:_r(img,x,25,1,3,BARK_DARK)
	_r(img,9,26,3,1,BARK_LIGHT);_r(img,21,26,3,1,BARK_LIGHT)
	for p:Vector2i in [Vector2i(4,23),Vector2i(5,22),Vector2i(6,22),Vector2i(15,22),Vector2i(16,22),Vector2i(26,22),Vector2i(27,23)]:
		_px(img,p.x,p.y,MOSS)
	_px(img,5,22,MOSS_LIGHT);_px(img,15,22,MOSS_LIGHT)
	# Stems.
	_r(img,9,18,4,5,STEM);_r(img,9,18,1,5,STEM_DARK)
	_r(img,21,19,3,4,STEM);_r(img,21,19,1,4,STEM_DARK)
	# Two plump caps, left one bigger.
	_dome(img,11,18,8,7,CAP,CAP_LIGHT,CAP_DARK)
	_dome(img,22.5,19.5,6.5,6,CAP,CAP_LIGHT,CAP_DARK)
	# Pale cracks on the big cap (the classic flower pattern) and a few cream flecks.
	for p:Vector2i in [Vector2i(8,13),Vector2i(9,14),Vector2i(12,12),Vector2i(13,13),Vector2i(14,15),Vector2i(10,16)]:
		_px(img,p.x,p.y,CAP_SPOT)
	for p:Vector2i in [Vector2i(21,16),Vector2i(23,15),Vector2i(25,17)]:
		_px(img,p.x,p.y,CAP_SPOT)
	# Gill rim under each cap.
	_r(img,5,19,12,1,STEM_DARK)
	_r(img,18,20,9,1,STEM_DARK)

# ------------------------------------------------------------------- dried --

static func _dried(img:Image) -> void:
	_r(img,3,28,26,2,SHADOW)
	# Shallow bamboo tray: outer wall, rim ring, pale woven floor.
	_ell(img,16,24,14,5,BAMBOO_DEEP)
	_ell(img,16,23,14,5,BAMBOO_DARK)
	_r(img,2,22,28,3,BAMBOO_DARK)
	for x in range(4,29,3):_r(img,x,24,1,3,BAMBOO_DEEP)
	_ell(img,16,21,14,6,BAMBOO)
	_ell(img,16,21,14,6,BAMBOO_LIGHT,-1)
	_ell(img,16,21.5,12,4.5,BAMBOO)
	# Weave marks on the floor.
	for x in range(6,27,4):_px(img,x,24,BAMBOO_DARK)
	for x in range(8,25,4):_px(img,x,19,BAMBOO_DARK)
	# Dried caps: small, dark and wrinkled.
	_dome(img,10,22,5,4,DRIED,DRIED_LIGHT,DRIED_DARK)
	_dome(img,17,19,5.5,4.5,DRIED,DRIED_LIGHT,DRIED_DARK)
	_dome(img,23.5,22,4.5,3.5,DRIED,DRIED_LIGHT,DRIED_DARK)
	for p:Vector2i in [Vector2i(8,20),Vector2i(10,19),Vector2i(12,21),Vector2i(15,16),Vector2i(17,17),Vector2i(19,16),Vector2i(14,18),Vector2i(20,18),Vector2i(22,20),Vector2i(24,19),Vector2i(25,21)]:
		_px(img,p.x,p.y,DRIED_LIGHT)
	for p:Vector2i in [Vector2i(9,21),Vector2i(11,20),Vector2i(16,18),Vector2i(18,19),Vector2i(23,21)]:
		_px(img,p.x,p.y,DRIED_DARK)

# ----------------------------------------------------------------- braised --

static func _braised(img:Image) -> void:
	_r(img,3,28,26,2,SHADOW)
	# Small ceramic dish: brown glazed rim and foot, cream body.
	_r(img,10,27,12,2,GLAZE_DARK)
	_ell(img,16,23,14,6,GLAZE_DARK)
	_ell(img,16,22,14,6,CERAMIC_SHADE,1)
	_ell(img,16,21.5,14,6,GLAZE)
	_ell(img,16,21.5,14,6,CERAMIC,-1)
	_ell(img,16,21.5,12,4.5,CERAMIC)
	_ell(img,16,22,10,3.5,SAUCE)
	_r(img,4,22,1,2,CERAMIC_SHADE);_r(img,27,22,1,2,CERAMIC_SHADE)
	# Glossy braised mushrooms.
	_dome(img,11.5,21,5,4.5,GLAZE,SAUCE_LIGHT,GLAZE_DARK)
	_dome(img,19.5,21,5.5,5,GLAZE,SAUCE_LIGHT,GLAZE_DARK)
	_dome(img,15.5,19,4.5,4,CAP,CAP_LIGHT,GLAZE_DARK)
	for p:Vector2i in [Vector2i(10,18),Vector2i(18,17),Vector2i(14,16),Vector2i(22,19)]:
		_px(img,p.x,p.y,Color("e0a868"))
	# Scallion bits and a drip of sauce.
	for p:Vector2i in [Vector2i(13,23),Vector2i(17,23),Vector2i(21,24),Vector2i(9,23),Vector2i(16,22)]:
		_px(img,p.x,p.y,SCALLION)
	_r(img,13,24,6,1,SAUCE_LIGHT)
	# Steam.
	for p:Vector2i in [Vector2i(13,9),Vector2i(14,10),Vector2i(13,11),Vector2i(13,12),Vector2i(14,13),Vector2i(19,7),Vector2i(18,8),Vector2i(19,9),Vector2i(19,10),Vector2i(18,11)]:
		_px(img,p.x,p.y,STEAM)

# --------------------------------------------------------- cultivated_log --

static func _log(img:Image) -> void:
	_r(img,3,27,27,3,SHADOW)
	# Wedge stones holding the log off the ground.
	_r(img,7,25,4,3,Color("7d7a70"));_r(img,7,25,4,1,Color("a9a69a"))
	_r(img,22,25,4,3,Color("7d7a70"));_r(img,22,25,4,1,Color("a9a69a"))
	# Log body: bark cylinder with lighter top and darker belly.
	_r(img,6,13,22,13,BARK_DARK)
	_r(img,6,13,22,3,BARK_LIGHT)
	_r(img,6,16,22,6,BARK)
	_r(img,6,25,22,1,BARK_DARK)
	# Right end rounded, left end shows the cut face with growth rings.
	_ell(img,27.5,19.5,2.5,6.5,BARK_DARK)
	_ell(img,7,19.5,4.5,6.5,BARK_DARK)
	_ell(img,6.5,19.5,3.5,5.5,WOOD_CUT)
	_ell(img,6.5,19.5,2.5,4,WOOD_RING)
	_ell(img,6.5,19.5,1.5,2.5,WOOD_CUT)
	_px(img,6,19,WOOD_RING)
	# Bark furrows.
	for p:Vector2i in [Vector2i(11,17),Vector2i(12,18),Vector2i(12,19),Vector2i(16,16),Vector2i(17,17),Vector2i(21,18),Vector2i(21,19),Vector2i(22,20),Vector2i(14,22),Vector2i(15,23),Vector2i(24,22),Vector2i(25,16)]:
		_px(img,p.x,p.y,BARK_DARK)
	for p:Vector2i in [Vector2i(13,16),Vector2i(19,15),Vector2i(23,17),Vector2i(10,21)]:
		_px(img,p.x,p.y,BARK_LIGHT)
	# Inoculation plugs.
	for p:Vector2i in [Vector2i(14,20),Vector2i(19,22),Vector2i(24,19)]:
		_px(img,p.x,p.y,WOOD_CUT)
	# Moss on top.
	for p:Vector2i in [Vector2i(10,13),Vector2i(11,13),Vector2i(12,13),Vector2i(23,13),Vector2i(24,13),Vector2i(24,14)]:
		_px(img,p.x,p.y,MOSS)
	_px(img,11,13,MOSS_LIGHT)
	# Shiitake: two on top, one on the front.
	_r(img,15,10,2,3,STEM);_dome(img,16,11,4.5,4,CAP,CAP_LIGHT,CAP_DARK)
	_r(img,21,11,2,3,STEM);_dome(img,22,12,3.5,3,CAP,CAP_LIGHT,CAP_DARK)
	_dome(img,12,24,3.5,3,CAP,CAP_LIGHT,CAP_DARK)
	_px(img,14,9,CAP_SPOT);_px(img,17,8,CAP_SPOT);_px(img,22,10,CAP_SPOT)

# ------------------------------------------------------------- drying_rack --

static func _rack(img:Image) -> void:
	_r(img,3,29,26,2,SHADOW)
	# Posts.
	for x in [4,26]:
		_r(img,x,5,3,25,BAMBOO_DARK)
		_r(img,x,5,1,25,BAMBOO)
		for y in [10,17,24]:_r(img,x,y,3,1,BAMBOO_DEEP)
	# Cross brace at the back of the lower shelf.
	for i in 6:
		_px(img,7+i,24-i,BAMBOO_DEEP)
		_px(img,24-i,24-i,BAMBOO_DEEP)
	# Top cap beam.
	_r(img,3,4,26,2,BAMBOO_DEEP)
	_r(img,3,4,26,1,BAMBOO)
	# Two woven trays with mushrooms drying on them.
	_tray(img,13,[Vector2i(10,0),Vector2i(16,1),Vector2i(22,0)])
	_tray(img,22,[Vector2i(9,1),Vector2i(14,0),Vector2i(19,1),Vector2i(23,0)])

static func _tray(img:Image,y:int,caps:Array) -> void:
	_r(img,5,y,22,3,BAMBOO_DARK)
	_r(img,5,y,22,1,BAMBOO_LIGHT)
	_r(img,5,y+1,22,1,BAMBOO)
	for x in range(7,26,3):_px(img,x,y+2,BAMBOO_DEEP)
	_r(img,5,y+3,22,1,SHADOW)
	for c:Vector2i in caps:
		_dome(img,c.x+0.5,y-(1 if c.y==0 else 0),2.5,2.5,DRIED,DRIED_LIGHT,DRIED_DARK)
