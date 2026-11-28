@static_unload
extends RefCounted
## 東港造船匠 阿榮的本地像素美術（全程式繪製，無外部圖檔）。
## 海軍藍背心、沙色帽與圍裙、曬黑的臉與工具口袋。
##   sprite(facing:Vector2i, step:int) -> 32x32 透明 Texture2D，腳底中心 (16,30)（同新埔農夫）
##     facing：x/y 取主要軸向；(0,0) 視為朝下。右向為左向水平翻轉。
##     step：posmod 4 → 0 左腳前、1 過渡、2 右腳前、3 過渡（過渡幀身體微抬）
##   portrait() -> 48x48 透明半身像

const SPRITE_SIZE:=Vector2i(32,32)
const PORTRAIT_SIZE:=Vector2i(48,48)
const FOOT:=Vector2i(16,30)
const STEP_FRAMES:=4

const OUT:=Color("2b1d1c")
const SKIN:=Color("d9a070")
const SKIN_D:=Color("b0724c")
const SKIN_L:=Color("ebbb8c")
const BLUSH:=Color("cf7a5e")
const EYE:=Color("2a1b1a")
const EYE_W:=Color("f4ecda")
const MOUTH:=Color("8e3f3a")
const HAIR:=Color("34282a")
const HAIR_L:=Color("5a4a48")
const SHOE:=Color("3d2e29")
const SHOE_L:=Color("5a463f")
const CREAM:=Color("ebe0c4")
const CREAM_D:=Color("c4b38d")
const SAND:=Color("d9c9a0")
const SAND_D:=Color("b3a07a")
const SAND_L:=Color("ece0bb")
const NAVY:=Color("26406e")
const NAVY_D:=Color("1a2b4f")
const NAVY_L:=Color("46649f")
const TROU:=Color("6b5a49")
const TROU_D:=Color("52443a")
const GOLD:=Color("e8c04a")
const STEEL:=Color("9aa3ad")
const STEEL_D:=Color("6d7580")
const WOOD:=Color("8a5a34")

static var _sprites:Dictionary={}
static var _portrait:Texture2D=null

static func clear_cache()->void:
	_sprites.clear()
	_portrait=null

static func sprite(facing:Vector2i=Vector2i(0,1),step:int=0)->Texture2D:
	var dir:=_dir(facing)
	var ph:=posmod(step,STEP_FRAMES)
	var key:=dir*STEP_FRAMES+ph  # 最多 16 個 key，快取天然有界
	if _sprites.has(key):return _sprites[key]
	var im:=_blank(SPRITE_SIZE)
	var flip:=dir==3
	var d:=2 if flip else dir  # 0 下 1 上 2 左 3 右(翻轉)
	var up:=_blank(SPRITE_SIZE)
	if d==2:_legs_side(im,ph)
	else:_legs_front(im,ph)
	match d:
		1:_upper_back(up,ph)
		2:_upper_side(up,ph)
		_:_upper_front(up,ph)
	var bob:=-1 if ph%2==1 else 0
	im.blend_rect(up,Rect2i(0,0,32,27),Vector2i(0,bob))
	im.blend_rect(up,Rect2i(0,27,32,5),Vector2i(0,27))
	if flip:im.flip_x()
	_outline(im)
	_shadow(im)
	var tex:=ImageTexture.create_from_image(im)
	_sprites[key]=tex
	return tex

static func portrait()->Texture2D:
	if _portrait!=null:return _portrait
	var im:=_blank(PORTRAIT_SIZE)
	_draw_portrait(im)
	_outline(im)
	_portrait=ImageTexture.create_from_image(im)
	return _portrait

## 0 下、1 上、2 左、3 右
static func _dir(f:Vector2i)->int:
	if absi(f.x)>absi(f.y):return 2 if f.x<0 else 3
	if f.y<0:return 1
	return 0

## ---------------------------------------------------------------- primitives

static func _blank(size:Vector2i)->Image:
	return Image.create_empty(size.x,size.y,false,Image.FORMAT_RGBA8)

static func _px(im:Image,x:int,y:int,c:Color)->void:
	if x>=0 and y>=0 and x<im.get_width() and y<im.get_height():im.set_pixel(x,y,c)

static func _rect(im:Image,x0:int,y0:int,x1:int,y1:int,c:Color)->void:
	for y in range(y0,y1+1):
		for x in range(x0,x1+1):_px(im,x,y,c)

static func _pts(im:Image,points:Array,c:Color)->void:
	for p in points:_px(im,int(p[0]),int(p[1]),c)

## 橢圓；shade.a>0 時右側邊緣(dx>edge)改用 shade。
static func _ell(im:Image,cx:float,cy:float,rx:float,ry:float,c:Color,shade:Color=Color.TRANSPARENT,edge:float=2.0)->void:
	for y in range(floori(cy-ry),ceili(cy+ry)+1):
		for x in range(floori(cx-rx),ceili(cx+rx)+1):
			var dx:=(float(x)-cx)/rx
			var dy:=(float(y)-cy)/ry
			if dx*dx+dy*dy<=1.0:_px(im,x,y,shade if shade.a>0.0 and dx>edge else c)

static func _ell_band(im:Image,cx:float,cy:float,rx:float,ry:float,y0:int,y1:int,c:Color)->void:
	for y in range(y0,y1+1):
		for x in range(floori(cx-rx),ceili(cx+rx)+1):
			var dx:=(float(x)-cx)/rx
			var dy:=(float(y)-cy)/ry
			if dx*dx+dy*dy<=1.0:_px(im,x,y,c)

## 帽子縫線質感：以棋盤式暗點點綴
static func _ell_stitch(im:Image,cx:float,cy:float,rx:float,ry:float,y1:int,a:Color,b:Color)->void:
	for y in range(floori(cy-ry),y1+1):
		for x in range(floori(cx-rx),ceili(cx+rx)+1):
			var dx:=(float(x)-cx)/rx
			var dy:=(float(y)-cy)/ry
			if dx*dx+dy*dy<=1.0:_px(im,x,y,a if (x+y*2)%5!=0 else b)

static func _solid(im:Image,x:int,y:int)->bool:
	return x>=0 and y>=0 and x<im.get_width() and y<im.get_height() and im.get_pixel(x,y).a>0.5

static func _outline(im:Image)->void:
	var src:=im.duplicate() as Image
	for y in im.get_height():
		for x in im.get_width():
			if src.get_pixel(x,y).a>0.0:continue
			if _solid(src,x+1,y) or _solid(src,x-1,y) or _solid(src,x,y+1) or _solid(src,x,y-1):
				im.set_pixel(x,y,OUT)

static func _shadow(im:Image)->void:
	for y in range(28,32):
		for x in range(6,26):
			var dx:=(float(x)-15.5)/8.5
			var dy:=(float(y)-30.5)/1.9
			if dx*dx+dy*dy<=1.0 and im.get_pixel(x,y).a<=0.0:im.set_pixel(x,y,Color(0.1,0.07,0.06,0.28))

## ---------------------------------------------------------------- legs

static func _legs_front(im:Image,ph:int)->void:
	var lb:=30 if ph==0 else 29
	var rb:=30 if ph==2 else 29
	if ph==1 or ph==3:
		lb=30
		rb=30
	if ph==0:rb=29
	if ph==2:lb=29
	_rect(im,12,26,14,lb,TROU)
	_rect(im,17,26,19,rb,TROU)
	_rect(im,14,26,14,lb,TROU_D)
	_rect(im,19,26,19,rb,TROU_D)
	_rect(im,11,lb-1,14,lb,SHOE)
	_rect(im,17,rb-1,20,rb,SHOE)
	_px(im,12,lb-1,SHOE_L)
	_px(im,18,rb-1,SHOE_L)

static func _leg_side(im:Image,foot_x:int,lift:int,col:Color)->void:
	var bottom:=30-lift
	var fx:=foot_x
	for y in range(26,bottom+1):
		var t:=float(y-26)/float(maxi(bottom-26,1))
		fx=roundi(lerpf(14.0,float(foot_x),t))
		_rect(im,fx,y,fx+2,y,col)
	_rect(im,fx-2,bottom-1,fx+2,bottom,SHOE)
	_px(im,fx-1,bottom-1,SHOE_L)

static func _legs_side(im:Image,ph:int)->void:
	var near_x:=13
	var far_x:=13
	var nl:=0
	var fl:=0
	if ph==0:
		near_x=10
		far_x=16
		fl=1
	elif ph==2:
		near_x=16
		far_x=10
		nl=1
	_leg_side(im,far_x,fl,TROU_D)
	_leg_side(im,near_x,nl,TROU)

## ---------------------------------------------------------------- upper body: front

static func _upper_front(im:Image,ph:int)->void:
	var al:=1 if ph==0 else 0
	var ar:=1 if ph==2 else 0
	# 手臂（米白襯衫袖）
	_rect(im,9,17+al,10,21+al,CREAM)
	_rect(im,9,17+al,9,21+al,CREAM_D)
	_rect(im,9,22+al,10,22+al,CREAM_D)
	_rect(im,9,23+al,10,24+al,SKIN)
	_rect(im,21,17+ar,22,21+ar,CREAM)
	_rect(im,22,17+ar,22,21+ar,CREAM_D)
	_rect(im,21,22+ar,22,22+ar,CREAM_D)
	_rect(im,21,23+ar,22,24+ar,SKIN)
	_px(im,10,24+al,SKIN_D)
	# 襯衫與海軍藍背心
	_rect(im,11,16,20,26,CREAM)
	_rect(im,11,16,14,25,NAVY)
	_rect(im,17,16,20,25,NAVY)
	_rect(im,11,16,11,24,NAVY_L)
	_rect(im,20,17,20,25,NAVY_D)
	_rect(im,14,20,14,25,NAVY_D)
	_rect(im,17,20,17,25,NAVY_D)
	_rect(im,11,25,14,25,NAVY_D)
	_rect(im,17,25,20,25,NAVY_D)
	_pts(im,[[14,17],[17,17],[14,18],[17,18]],NAVY_D)
	_pts(im,[[14,16],[17,16]],CREAM)
	# 沙色圍裙：肩帶、胸片、口袋與錘子
	_pts(im,[[13,16],[13,17],[13,18],[18,16],[18,17],[18,18]],SAND)
	_rect(im,12,19,19,26,SAND)
	_rect(im,19,19,19,26,SAND_D)
	_rect(im,12,19,19,19,SAND_L)
	_rect(im,12,26,19,26,SAND_D)
	_rect(im,13,22,17,25,SAND_D)
	_rect(im,14,23,16,25,SAND)
	_pts(im,[[15,20],[15,21]],WOOD)
	_rect(im,14,19,16,19,STEEL)
	_px(im,16,19,STEEL_D)
	_pts(im,[[18,21],[18,22]],GOLD)
	_head_front(im)

static func _head_front(im:Image)->void:
	_rect(im,14,15,17,16,SKIN_D)
	_ell(im,15.5,10.0,6.0,5.4,HAIR)
	_ell(im,15.5,11.0,4.9,4.6,SKIN,SKIN_D,0.72)
	_pts(im,[[10,10],[10,11],[10,12],[21,10],[21,11],[21,12]],HAIR)
	_pts(im,[[13,11],[18,11]],EYE)
	_pts(im,[[13,10],[14,10],[17,10],[18,10]],HAIR_L)
	_pts(im,[[12,13],[19,13]],BLUSH)
	_pts(im,[[15,14],[16,14]],MOUTH)
	_pts(im,[[13,14],[18,14],[14,15],[17,15]],SKIN_D)
	_px(im,15,12,SKIN_D)
	_cap_front(im)

static func _cap_front(im:Image)->void:
	_ell_stitch(im,15.5,5.0,7.2,3.8,8,SAND,SAND_D)
	_pts(im,[[11,3],[12,3],[13,3],[12,4]],SAND_L)
	_pts(im,[[15,1],[16,1]],NAVY)
	_ell_band(im,15.5,5.0,7.4,3.9,7,7,NAVY)
	_rect(im,9,8,22,8,SAND_D)
	_rect(im,11,9,20,9,SAND_D)
	_rect(im,12,10,19,10,SKIN_D)

## ---------------------------------------------------------------- upper body: back

static func _upper_back(im:Image,ph:int)->void:
	var al:=1 if ph==0 else 0
	var ar:=1 if ph==2 else 0
	_rect(im,9,17+al,10,21+al,CREAM)
	_rect(im,9,17+al,9,21+al,CREAM_D)
	_rect(im,9,22+al,10,22+al,CREAM_D)
	_rect(im,9,23+al,10,24+al,SKIN)
	_rect(im,21,17+ar,22,21+ar,CREAM)
	_rect(im,22,17+ar,22,21+ar,CREAM_D)
	_rect(im,21,22+ar,22,22+ar,CREAM_D)
	_rect(im,21,23+ar,22,24+ar,SKIN)
	_rect(im,11,16,20,26,NAVY)
	_rect(im,11,16,11,25,NAVY_L)
	_rect(im,20,17,20,26,NAVY_D)
	_rect(im,15,17,16,25,NAVY_D)
	_rect(im,11,26,20,26,NAVY_D)
	_pts(im,[[13,18],[14,18],[17,18],[18,18]],NAVY_L)
	# 圍裙繫帶與蝴蝶結
	_rect(im,11,22,20,22,SAND)
	_rect(im,11,23,20,23,SAND_D)
	_rect(im,14,21,17,24,SAND)
	_rect(im,15,22,16,23,SAND_D)
	_pts(im,[[13,25],[14,26],[17,26],[18,25]],SAND)
	_rect(im,14,15,17,16,SKIN_D)
	_ell(im,15.5,10.0,6.0,5.8,HAIR)
	_rect(im,12,12,19,15,HAIR)
	_pts(im,[[13,13],[14,13],[17,14]],HAIR_L)
	_ell_stitch(im,15.5,5.4,7.2,4.2,9,SAND,SAND_D)
	_pts(im,[[11,3],[12,3],[13,3],[12,4]],SAND_L)
	_pts(im,[[15,1],[16,1]],NAVY)
	_rect(im,9,8,22,8,NAVY)
	_rect(im,10,9,21,9,SAND_D)

## ---------------------------------------------------------------- upper body: side (left)

static func _upper_side(im:Image,ph:int)->void:
	var sw:=0
	if ph==0:sw=2
	elif ph==2:sw=-2
	# 遠側手臂（較暗，在軀幹後）
	_rect(im,14-sw,17,16-sw,22,CREAM_D)
	_rect(im,14-sw,23,15-sw,24,SKIN_D)
	_rect(im,12,16,19,26,CREAM)
	_rect(im,12,16,19,25,NAVY)
	_rect(im,12,16,12,24,NAVY_L)
	_rect(im,19,17,19,25,NAVY_D)
	_rect(im,12,25,19,25,NAVY_D)
	_rect(im,14,16,16,17,NAVY_D)
	_pts(im,[[18,22],[19,22],[19,23]],SAND)
	# 圍裙正面（朝左）
	_rect(im,10,19,14,26,SAND)
	_rect(im,10,19,10,26,SAND_L)
	_rect(im,14,19,14,26,SAND_D)
	_rect(im,10,26,14,26,SAND_D)
	_rect(im,11,22,13,25,SAND_D)
	_rect(im,12,23,13,25,SAND)
	_pts(im,[[12,21],[12,20]],WOOD)
	_rect(im,11,19,13,19,STEEL)
	# 近側手臂
	_rect(im,14+sw,17,16+sw,22,CREAM)
	_rect(im,16+sw,17,16+sw,22,CREAM_D)
	_rect(im,14+sw,22,16+sw,22,CREAM_D)
	_rect(im,14+sw,23,15+sw,24,SKIN)
	_px(im,15+sw,24,SKIN_D)
	_rect(im,14,15,16,16,SKIN_D)
	# 頭
	_ell(im,16.0,10.0,5.8,5.5,HAIR)
	_ell(im,14.0,11.0,4.6,4.5,SKIN,SKIN_D,0.8)
	_rect(im,16,6,21,13,HAIR)
	_ell(im,17.5,10.0,4.2,4.4,HAIR)
	_pts(im,[[18,11],[19,12],[19,10]],HAIR_L)
	_pts(im,[[12,11],[12,12]],EYE)
	_pts(im,[[11,10],[12,10]],HAIR_L)
	_pts(im,[[9,12],[9,13],[10,13]],SKIN)
	_px(im,10,12,SKIN_L)
	_px(im,11,13,BLUSH)
	_pts(im,[[11,14],[12,14],[12,15],[13,15]],SKIN_D)
	_px(im,10,14,MOUTH)
	_px(im,15,12,SKIN_D)
	_pts(im,[[15,12],[15,13]],SKIN_D)
	# 帽子與帽簷
	_ell_stitch(im,15.5,5.0,7.2,3.8,8,SAND,SAND_D)
	_pts(im,[[12,3],[13,3],[14,3],[13,4]],SAND_L)
	_pts(im,[[15,1],[16,1]],NAVY)
	_ell_band(im,15.5,5.0,7.4,3.9,7,7,NAVY)
	_rect(im,6,8,20,8,SAND_D)
	_rect(im,8,7,12,7,SAND)
	_rect(im,7,9,11,9,SKIN_D)

## ---------------------------------------------------------------- portrait 48x48

static func _draw_portrait(im:Image)->void:
	# 襯衫肩膀
	_ell(im,23.5,45.0,17.5,11.0,CREAM,CREAM_D,0.72)
	_rect(im,20,30,27,36,SKIN)
	_rect(im,26,30,27,36,SKIN_D)
	# 海軍藍背心：兩側前襟，中間是沙色圍裙
	for y in range(36,48):
		for x in range(6,42):
			var dx:=float(x)-23.5
			var ex:=dx/17.5
			var ey:=(float(y)-45.0)/11.0
			if ex*ex+ey*ey>1.0 or absf(dx)>14.5 or absf(dx)<5.5:continue
			var col:=NAVY
			if dx<-12.5:col=NAVY_L
			elif dx>11.0:col=NAVY_D
			elif absf(dx)<6.5:col=NAVY_D
			_px(im,x,y,col)
	_pts(im,[[11,41],[36,41],[11,44],[36,44]],GOLD)
	# 圍裙
	_rect(im,17,35,19,38,SAND)
	_rect(im,28,35,30,38,SAND)
	_rect(im,18,35,18,38,SAND_L)
	_rect(im,18,38,29,47,SAND)
	_rect(im,18,38,29,38,SAND_L)
	_rect(im,28,39,29,47,SAND_D)
	_rect(im,20,43,27,47,SAND_D)
	_rect(im,21,44,26,47,SAND)
	_rect(im,23,39,24,42,WOOD)
	_rect(im,21,38,26,39,STEEL)
	_rect(im,25,38,26,39,STEEL_D)
	# 耳與頭
	_ell(im,12.5,23.5,1.8,2.6,SKIN_D)
	_ell(im,34.5,23.5,1.8,2.6,SKIN_D)
	_ell(im,23.5,17.0,12.0,10.5,HAIR)
	_ell(im,23.5,21.0,10.6,10.8,SKIN,SKIN_D,0.8)
	_rect(im,20,33,27,34,SKIN_D)
	for y in range(26,32):
		for x in range(15,33):
			var dx:=(float(x)-23.5)/10.6
			var dy:=(float(y)-21.0)/10.8
			if dx*dx+dy*dy>0.55 and dy>0.4 and dx>-0.95 and (x+y)%3==0:
				if im.get_pixel(x,y).is_equal_approx(SKIN) or im.get_pixel(x,y).is_equal_approx(SKIN_D):_px(im,x,y,Color("8a5f48"))
	# 鬢角
	_rect(im,13,18,14,23,HAIR)
	_rect(im,33,18,34,23,HAIR)
	# 沙色帽：圓頂、藍帽帶、帽簷
	_ell_stitch(im,23.5,10.0,13.0,8.0,16,SAND,SAND_D)
	_rect(im,15,5,19,6,SAND_L)
	_rect(im,12,8,13,9,SAND_L)
	_rect(im,22,1,25,2,NAVY)
	_ell_band(im,23.5,10.0,13.2,8.2,14,15,NAVY)
	_pts(im,[[18,14],[19,15],[28,14],[29,15]],NAVY_L)
	_ell(im,23.5,17.8,15.0,2.4,SAND_D)
	_ell_band(im,23.5,17.8,15.0,2.4,16,16,SAND)
	_rect(im,16,20,31,20,SKIN_D)
	# 表情：笑眼、粗眉、法令紋、開口笑
	_rect(im,17,22,20,24,EYE_W)
	_rect(im,18,22,19,24,EYE)
	_rect(im,27,22,30,24,EYE_W)
	_rect(im,28,22,29,24,EYE)
	_pts(im,[[18,22],[28,22]],EYE_W)
	_rect(im,17,21,21,21,HAIR)
	_rect(im,26,21,30,21,HAIR)
	_pts(im,[[16,22],[31,22],[16,25],[31,25]],SKIN_D)
	_pts(im,[[23,24],[24,24],[24,26]],SKIN_D)
	_pts(im,[[23,23]],SKIN_L)
	_ell(im,16.0,27.0,2.4,1.5,BLUSH)
	_ell(im,31.0,27.0,2.4,1.5,BLUSH)
	_rect(im,20,29,27,29,EYE_W)
	_rect(im,21,30,26,30,MOUTH)
	_pts(im,[[19,28],[28,28],[20,31],[27,31]],SKIN_D)
	_pts(im,[[22,31],[23,31],[24,31],[25,31]],SKIN_D)
