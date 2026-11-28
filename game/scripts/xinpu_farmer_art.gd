@static_unload
extends RefCounted
## 新埔曬場農夫的本地像素美術（全程式繪製，無外部圖檔）。
## 阿慧：靛藍圍裙、點點頭巾（奇數年）。阿明：鏽紅背心、編織斗笠（偶數年）。
## 與 xinpu_persimmon_day.farmer(year) 同一規則：posmod(year-1,2)==0 → 阿慧。
##   sprite(year,facing="down",step=0) -> 32x32 透明 Texture2D，腳底中心約 (16,30)
##     facing: "down"/"up"/"left"/"right"；step: 0/1 兩個腳步姿勢（其餘值取 posmod 2）
##   portrait(year) -> 48x48 透明半身像

const SPRITE_SIZE:=Vector2i(32,32)
const PORTRAIT_SIZE:=Vector2i(48,48)
const FOOT:=Vector2i(16,30)
const FACINGS:=["down","up","left","right"]
const NAMES:=["阿慧","阿明"]

const OUT:=Color("2b1d1c")
const SKIN:=Color("e3ae80")
const SKIN_D:=Color("b9805a")
const SKIN_L:=Color("f1c79c")
const BLUSH:=Color("d9826b")
const EYE:=Color("2a1b1a")
const EYE_W:=Color("f4ecda")
const MOUTH:=Color("8e3f3a")
const TONGUE:=Color("d9707a")
const HAIR:=Color("3a2927")
const HAIR_L:=Color("5a443c")
const SHOE:=Color("3d2e29")
const CREAM:=Color("ebe0c4")
const CREAM_D:=Color("c4b38d")
const SAND:=Color("d9c9a0")
const SAND_D:=Color("b3a07a")
const INDIGO:=Color("2f4c8c")
const INDIGO_D:=Color("21386b")
const INDIGO_L:=Color("5176b8")
const SCARF:=Color("f3ead2")
const SCARF_D:=Color("cdbf9a")
const TROU_H:=Color("6a6f86")
const TROU_M:=Color("5a4d42")
const RUST:=Color("b4532e")
const RUST_D:=Color("8a3b20")
const RUST_L:=Color("cf6c3f")
const HAT:=Color("dcb95f")
const HAT_D:=Color("a8843c")
const HAT_L:=Color("efd58a")
const HAT_BAND:=Color("7a3a22")
const PERSIMMON:=Color("e8802a")
const LEAF:=Color("5e8a3a")
const GOLD:=Color("e8c04a")

static var _sprites:Dictionary={}
static var _portraits:Dictionary={}

static func clear_cache()->void:
	_sprites.clear()
	_portraits.clear()

static func is_ahui(year:int)->bool:
	return posmod(year-1,2)==0

static func farmer_name(year:int)->String:
	return NAMES[posmod(year-1,2)]

static func sprite(year:int,facing:String="down",step:int=0)->Texture2D:
	var face:=facing if FACINGS.has(facing) else "down"
	var s:=posmod(step,2)
	var hui:=is_ahui(year)
	var key:="%d_%s_%d"%[1 if hui else 0,face,s]
	if _sprites.has(key):return _sprites[key]
	var im:=_blank(SPRITE_SIZE)
	var flip:=face=="right"
	var f:="left" if flip else face
	match f:
		"up":_draw_back(im,hui,s)
		"left":_draw_side(im,hui,s)
		_:_draw_front(im,hui,s)
	if flip:im.flip_x()
	_outline(im)
	_shadow(im)
	var tex:=ImageTexture.create_from_image(im)
	_sprites[key]=tex
	return tex

static func portrait(year:int)->Texture2D:
	var hui:=is_ahui(year)
	var key:=1 if hui else 0
	if _portraits.has(key):return _portraits[key]
	var im:=_blank(PORTRAIT_SIZE)
	if hui:_portrait_ahui(im)
	else:_portrait_aming(im)
	_outline(im)
	var tex:=ImageTexture.create_from_image(im)
	_portraits[key]=tex
	return tex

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

## 橢圓；shade.a>0 時，右側邊緣(dx>edge)改用 shade。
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

static func _ell_weave(im:Image,cx:float,cy:float,rx:float,ry:float,a:Color,b:Color)->void:
	for y in range(floori(cy-ry),ceili(cy+ry)+1):
		for x in range(floori(cx-rx),ceili(cx+rx)+1):
			var dx:=(float(x)-cx)/rx
			var dy:=(float(y)-cy)/ry
			if dx*dx+dy*dy<=1.0:_px(im,x,y,a if ((x>>1)+y)%2==0 else b)

static func _recolor(im:Image,x:int,y:int,from:Color,to:Color)->void:
	if x<0 or y<0 or x>=im.get_width() or y>=im.get_height():return
	if im.get_pixel(x,y).is_equal_approx(from):im.set_pixel(x,y,to)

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
	var cx:=15.5
	var cy:=30.5
	for y in range(28,32):
		for x in range(6,26):
			var dx:=(float(x)-cx)/8.5
			var dy:=(float(y)-cy)/1.9
			if dx*dx+dy*dy<=1.0 and im.get_pixel(x,y).a<=0.0:im.set_pixel(x,y,Color(0.1,0.07,0.06,0.28))

## ---------------------------------------------------------------- shared sprite parts

static func _hat(im:Image,cx:float)->void:
	_ell_weave(im,cx,8.0,9.6,2.7,HAT_D,HAT_D)
	_ell_weave(im,cx,7.0,9.6,2.7,HAT,HAT_L)
	_ell_weave(im,cx,4.0,5.6,3.4,HAT,HAT_L)
	_ell_band(im,cx,4.0,5.7,3.5,6,7,HAT_BAND)
	_pts(im,[[int(cx)+3,3],[int(cx)+4,4]],HAT_D)

static func _dots(im:Image,cx:float,cy:float,rx:float,ry:float,max_y:int)->void:
	for y in range(floori(cy-ry),max_y):
		for x in range(floori(cx-rx),ceili(cx+rx)+1):
			var dx:=(float(x)-cx)/rx
			var dy:=(float(y)-cy)/ry
			if dx*dx+dy*dy<=0.85 and (x+2*y)%5==0:_px(im,x,y,INDIGO)

static func _scarf_front(im:Image,side:bool)->void:
	for y in range(2,13):
		for x in range(8,25):
			var dx:=(float(x)-15.5)/6.6
			var dy:=(float(y)-7.5)/5.0
			if dx*dx+dy*dy>1.0:continue
			var edge:=8+(2 if (x>=17 and side) else (1 if absf(float(x)-15.5)>4.5 else 0))
			if y<edge:_px(im,x,y,SCARF)
			elif y==edge:_px(im,x,y,SCARF_D)
	_dots(im,15.5,7.5,6.6,5.0,8)
	var kx:=20 if side else 21
	_rect(im,kx,8,kx+2,10,SCARF_D)
	_rect(im,kx+1,11,kx+2,13,SCARF)
	_px(im,kx+1,12,INDIGO)

static func _legs_front(im:Image,trou:Color,step:int)->void:
	var lb:=30 if step==0 else 29
	var rb:=29 if step==0 else 30
	_rect(im,12,26,14,lb,trou)
	_rect(im,17,26,19,rb,trou)
	_rect(im,11,lb-1,14,lb,SHOE)
	_rect(im,17,rb-1,20,rb,SHOE)
	_px(im,12,lb-1,Color("5a463f"))
	_px(im,18,rb-1,Color("5a463f"))

static func _arms_front(im:Image,sleeve:Color,sleeve_d:Color,step:int)->void:
	var al:=step
	var ar:=1-step
	_rect(im,9,17+al,10,21+al,sleeve)
	_rect(im,9,17+al,9,21+al,sleeve_d)
	_rect(im,9,22+al,10,22+al,sleeve_d)
	_rect(im,9,23+al,10,24+al,SKIN)
	_rect(im,21,17+ar,22,21+ar,sleeve)
	_rect(im,22,17+ar,22,21+ar,sleeve_d)
	_rect(im,21,22+ar,22,22+ar,sleeve_d)
	_rect(im,21,23+ar,22,24+ar,SKIN)

## ---------------------------------------------------------------- front (down)

static func _draw_front(im:Image,hui:bool,step:int)->void:
	_legs_front(im,TROU_H if hui else TROU_M,step)
	if hui:
		_rect(im,11,16,20,25,SAND)
		_rect(im,20,16,20,25,SAND_D)
		_rect(im,12,18,19,20,INDIGO)
		_rect(im,13,18,13,20,INDIGO_L)
		_rect(im,19,18,19,20,INDIGO_D)
		_rect(im,12,16,13,17,INDIGO_D)
		_rect(im,18,16,19,17,INDIGO_D)
		_rect(im,11,21,20,21,INDIGO_D)
		_pts(im,[[15,21],[16,21]],INDIGO_L)
		_rect(im,11,22,20,27,INDIGO)
		_rect(im,19,22,20,27,INDIGO_D)
		_rect(im,11,22,11,26,INDIGO_L)
		_rect(im,11,27,20,27,INDIGO_D)
		_rect(im,13,23,18,25,INDIGO_D)
		_rect(im,14,24,17,25,INDIGO_L)
		_arms_front(im,SAND,SAND_D,step)
	else:
		_rect(im,11,16,20,25,CREAM)
		_rect(im,11,16,13,25,RUST)
		_rect(im,18,16,20,25,RUST)
		_rect(im,14,17,14,25,RUST_D)
		_rect(im,17,17,17,25,RUST_D)
		_rect(im,11,17,11,24,RUST_L)
		_rect(im,20,17,20,25,RUST_D)
		_rect(im,11,25,14,25,RUST_D)
		_rect(im,17,25,20,25,RUST_D)
		_pts(im,[[15,19],[16,22]],HAT_BAND)
		_arms_front(im,CREAM,CREAM_D,step)
	_rect(im,14,15,17,16,SKIN_D)
	_ell(im,15.5,9.5,6.0,5.6,HAIR)
	_ell(im,15.5,11.0,4.9,4.6,SKIN,SKIN_D,0.72)
	_pts(im,[[13,11],[13,12],[18,11],[18,12]],EYE)
	_pts(im,[[12,13],[19,13]],BLUSH)
	_pts(im,[[15,14],[16,14]],MOUTH)
	_px(im,15,13,SKIN_D)
	if hui:
		_scarf_front(im,false)
		_pts(im,[[14,11],[19,11]],EYE_W)
	else:
		_hat(im,15.5)

## ---------------------------------------------------------------- back (up)

static func _draw_back(im:Image,hui:bool,step:int)->void:
	_legs_front(im,TROU_H if hui else TROU_M,step)
	if hui:
		_rect(im,11,16,20,25,SAND)
		_rect(im,20,16,20,25,SAND_D)
		_pts(im,[[12,16],[13,17],[14,18],[15,19],[16,19],[17,18],[18,17],[19,16]],INDIGO_D)
		_pts(im,[[12,17],[13,18],[14,19],[17,19],[18,18],[19,17]],INDIGO)
		_rect(im,11,20,20,27,INDIGO)
		_rect(im,11,20,20,20,INDIGO_D)
		_rect(im,19,21,20,27,INDIGO_D)
		_rect(im,11,27,20,27,INDIGO_D)
		_rect(im,13,21,18,22,INDIGO_L)
		_rect(im,15,21,16,22,INDIGO_D)
		_rect(im,12,23,13,26,INDIGO_L)
		_rect(im,18,23,19,26,INDIGO_L)
		_arms_front(im,SAND,SAND_D,step)
	else:
		_rect(im,11,16,20,25,RUST)
		_rect(im,11,16,11,24,RUST_L)
		_rect(im,20,16,20,25,RUST_D)
		_rect(im,15,16,15,25,RUST_D)
		_rect(im,11,25,20,25,RUST_D)
		_rect(im,11,22,20,22,RUST_D)
		_pts(im,[[15,22],[16,22]],GOLD)
		_arms_front(im,CREAM,CREAM_D,step)
	_rect(im,14,15,17,16,SKIN_D)
	_ell(im,15.5,10.0,6.0,5.8,HAIR)
	_rect(im,12,12,19,15,HAIR)
	_pts(im,[[13,13],[14,13],[17,14]],HAIR_L)
	if hui:
		for y in range(2,13):
			for x in range(8,24):
				var dx:=(float(x)-15.5)/6.6
				var dy:=(float(y)-8.0)/5.4
				if dx*dx+dy*dy>1.0:continue
				if y<11:_px(im,x,y,SCARF)
				elif y==11:_px(im,x,y,SCARF_D)
		_dots(im,15.5,8.0,6.6,5.4,11)
		_rect(im,14,10,17,12,SCARF_D)
		_rect(im,12,12,13,15,SCARF)
		_rect(im,18,12,19,15,SCARF)
		_pts(im,[[12,14],[19,13]],INDIGO)
	else:
		_hat(im,15.5)

## ---------------------------------------------------------------- side (left; right = mirrored)

static func _leg_side(im:Image,foot_x:int,col:Color)->void:
	var lift:=0 if foot_x<13 else 1
	var bottom:=30-lift
	var fx:=foot_x
	for y in range(26,bottom+1):
		var t:=float(y-26)/float(maxi(bottom-26,1))
		fx=roundi(lerpf(14.0,float(foot_x),t))
		_rect(im,fx,y,fx+2,y,col)
	_rect(im,fx-1,bottom-1,fx+2,bottom,SHOE)
	_px(im,fx,bottom-1,Color("5a463f"))

static func _arm_side(im:Image,hand_x:int,sleeve:Color,cuff:Color)->void:
	var x0:=14
	for y in range(17,23):
		var t:=float(y-17)/5.0
		x0=roundi(lerpf(14.0,float(hand_x),t))
		_rect(im,x0,y,x0+2,y,sleeve)
	_rect(im,x0,22,x0+2,22,cuff)
	_rect(im,x0,23,x0+1,24,SKIN)
	_px(im,x0+1,24,SKIN_D)

static func _draw_side(im:Image,hui:bool,step:int)->void:
	var trou:=TROU_H if hui else TROU_M
	var near_foot:=10 if step==0 else 16
	var far_foot:=16 if step==0 else 10
	var sleeve:=SAND if hui else CREAM
	var cuff:=SAND_D if hui else CREAM_D
	_leg_side(im,far_foot,trou.darkened(0.25))
	_leg_side(im,near_foot,trou)
	_arm_side(im,11 if step==0 else 17,sleeve.darkened(0.2),cuff.darkened(0.2))
	if hui:
		_rect(im,12,16,19,25,SAND)
		_rect(im,19,16,19,25,SAND_D)
		_rect(im,12,18,16,27,INDIGO)
		_rect(im,12,18,12,26,INDIGO_L)
		_rect(im,14,16,16,17,INDIGO_D)
		_rect(im,17,23,19,27,INDIGO)
		_rect(im,18,23,19,27,INDIGO_D)
		_rect(im,12,27,19,27,INDIGO_D)
		_rect(im,12,22,16,22,INDIGO_D)
		_rect(im,20,21,22,23,INDIGO_L)
		_rect(im,21,24,22,26,INDIGO_D)
	else:
		_rect(im,12,16,19,25,RUST)
		_rect(im,12,17,12,24,RUST_L)
		_rect(im,19,16,19,25,RUST_D)
		_rect(im,12,25,19,25,RUST_D)
		_rect(im,18,17,18,24,RUST_D)
		_pts(im,[[13,16],[13,17]],CREAM)
		_pts(im,[[13,20]],HAT_BAND)
	_arm_side(im,17 if step==0 else 11,sleeve,cuff)
	_rect(im,14,15,16,16,SKIN_D)
	_ell(im,16.0,9.5,5.8,5.6,HAIR)
	_ell(im,14.5,11.0,4.6,4.5,SKIN,SKIN_D,0.8)
	for y in range(4,16):
		for x in range(17,23):
			var dx:=(float(x)-16.0)/5.8
			var dy:=(float(y)-9.5)/5.6
			if dx*dx+dy*dy<=1.0 and y<=13:_px(im,x,y,HAIR)
	_pts(im,[[19,11],[19,12],[20,12]],HAIR_L)
	_pts(im,[[16,12],[16,13]],SKIN_D)
	_pts(im,[[12,11],[12,12]],EYE)
	_pts(im,[[9,12],[9,13]],SKIN)
	_px(im,10,13,SKIN)
	_px(im,11,13,BLUSH)
	_pts(im,[[11,14],[12,14]],MOUTH)
	if hui:
		_scarf_front(im,true)
		_px(im,13,11,EYE_W)
	else:
		_hat(im,15.0)

## ---------------------------------------------------------------- portraits (48x48)

static func _portrait_ahui(im:Image)->void:
	_ell(im,23.5,45.0,17.5,11.0,SAND,SAND_D,0.72)
	_rect(im,20,30,27,36,SKIN)
	_rect(im,26,30,27,36,SKIN_D)
	# 圍裙：肩帶、胸片、口袋與口袋裡的柿子
	_rect(im,17,35,19,38,INDIGO_D)
	_rect(im,28,35,30,38,INDIGO_D)
	_rect(im,18,35,18,38,INDIGO_L)
	_rect(im,17,38,30,47,INDIGO)
	_rect(im,17,38,17,47,INDIGO_L)
	_rect(im,28,38,30,47,INDIGO_D)
	_rect(im,17,38,30,38,INDIGO_L)
	_rect(im,20,42,27,46,INDIGO_D)
	_rect(im,21,43,26,45,INDIGO_L)
	_ell(im,23.5,42.0,2.9,2.3,PERSIMMON)
	_pts(im,[[22,41],[23,40]],Color("f4a24a"))
	_rect(im,22,39,25,39,LEAF)
	_px(im,23,38,LEAF)
	# 頭
	_ell(im,23.5,18.5,12.6,12.4,HAIR)
	_ell(im,23.5,21.0,10.6,10.8,SKIN,SKIN_D,0.8)
	_rect(im,20,33,27,34,SKIN_D)
	_ell_face_fix(im,23.5,21.0,10.6,10.8)
	# 頭巾
	for y in range(3,21):
		for x in range(8,41):
			var dx:=(float(x)-23.5)/14.0
			var dy:=(float(y)-13.5)/9.5
			if dx*dx+dy*dy>1.0:continue
			var edge:=14+int(absf(float(x)-23.5)*0.3)
			if y<edge:_px(im,x,y,SCARF)
			elif y==edge:_px(im,x,y,SCARF_D)
	for y in range(4,18):
		for x in range(10,38):
			if (x+(y>>2)*2)%4==1 and y%4==2 and im.get_pixel(x,y).is_equal_approx(SCARF):_px(im,x,y,INDIGO)
	_ell(im,35.5,15.0,2.8,2.6,SCARF_D)
	_rect(im,34,17,36,24,SCARF)
	_rect(im,36,18,38,22,SCARF_D)
	_pts(im,[[35,20],[35,23],[37,20]],INDIGO)
	# 表情：笑瞇的眼、微揚的眉、腮紅、開口笑
	_pts(im,[[17,22],[18,21],[19,21],[20,21],[21,22],[30,22],[29,21],[28,21],[27,21],[26,22]],EYE)
	_pts(im,[[17,23],[30,23]],SKIN_D)
	_pts(im,[[17,19],[18,18],[19,18],[20,18],[21,18],[26,18],[27,18],[28,18],[29,18],[30,19]],HAIR_L)
	_ell(im,16.0,26.0,2.6,1.6,BLUSH)
	_ell(im,31.0,26.0,2.6,1.6,BLUSH)
	_pts(im,[[23,25],[24,25],[24,26]],SKIN_D)
	_ell_lower(im,23.5,28.0,3.6,2.4,28,MOUTH)
	_rect(im,21,28,26,28,EYE_W)
	_pts(im,[[23,30],[24,30]],TONGUE)
	_pts(im,[[13,26],[34,26]],GOLD)
	_pts(im,[[13,27],[34,27]],Color("b8902c"))

static func _portrait_aming(im:Image)->void:
	_ell(im,23.5,45.0,17.5,11.0,CREAM,CREAM_D,0.72)
	_rect(im,20,30,27,36,SKIN)
	_rect(im,26,30,27,36,SKIN_D)
	# 鏽紅背心：中間留出襯衫 V 領
	for y in range(36,48):
		var v:=maxf(0.0,7.0-float(y-35)*0.6)
		for x in range(6,42):
			var dx:=float(x)-23.5
			var ex:=(dx/17.5)
			var ey:=(float(y)-45.0)/11.0
			if ex*ex+ey*ey>1.0 or absf(dx)>13.5:continue
			var d:=absf(dx)
			if d<=v:continue
			var col:=RUST
			if d<=v+1.0:col=RUST_D
			elif dx>8.5:col=RUST_D
			elif dx<-12.0:col=RUST_L
			_px(im,x,y,col)
	_rect(im,23,38,24,47,CREAM_D)
	_pts(im,[[23,40],[24,43]],HAT_BAND)
	_rect(im,18,35,20,36,CREAM)
	_rect(im,27,35,29,36,CREAM)
	# 耳與頭
	_ell(im,12.5,23.5,1.8,2.6,SKIN_D)
	_ell(im,34.5,23.5,1.8,2.6,SKIN_D)
	_ell(im,23.5,17.0,12.0,10.5,HAIR)
	_ell(im,23.5,21.0,10.6,10.8,SKIN,SKIN_D,0.8)
	_ell_face_fix(im,23.5,21.0,10.6,10.8)
	_rect(im,20,33,27,34,SKIN_D)
	# 斗笠
	_ell_weave(im,23.5,15.5,20.0,5.0,HAT_D,HAT_D)
	_ell_weave(im,23.5,14.0,20.0,5.0,HAT,HAT_L)
	_ell_weave(im,23.5,9.0,11.0,7.2,HAT,HAT_L)
	_ell_band(im,23.5,9.0,11.2,7.4,11,12,HAT_BAND)
	_pts(im,[[30,6],[31,7],[32,8],[16,5]],HAT_D)
	for x in range(14,34):
		_recolor(im,x,19,SKIN,SKIN_D)
		if x%2==0:_recolor(im,x,20,SKIN,SKIN_D)
	# 表情：斜睨的眼、一高一低的眉、八字鬍、咧嘴笑
	_rect(im,17,22,20,23,EYE_W)
	_rect(im,19,22,20,23,EYE)
	_rect(im,27,22,30,23,EYE_W)
	_rect(im,29,22,30,23,EYE)
	_rect(im,17,24,20,24,SKIN_D)
	_rect(im,27,24,30,24,SKIN_D)
	_pts(im,[[16,21],[17,20],[18,20],[19,20],[20,20],[21,20]],HAIR)
	_pts(im,[[27,20],[28,19],[29,19],[30,18],[31,18]],HAIR)
	_pts(im,[[23,23]],SKIN_L)
	_pts(im,[[23,24],[24,24],[24,25]],SKIN_D)
	_ell(im,21.0,27.0,3.3,1.4,HAIR_L)
	_ell(im,26.0,27.0,3.3,1.4,HAIR_L)
	_rect(im,21,29,26,29,EYE_W)
	_rect(im,20,30,27,30,MOUTH)
	_pts(im,[[19,28],[28,28],[29,27]],SKIN_D)
	_pts(im,[[15,25],[15,26],[32,25],[32,26]],SKIN_D)
	for y in range(30,32):
		for x in range(15,33):
			if (x+y)%3==0 and not (x>=20 and x<=27 and y==30):_recolor(im,x,y,SKIN,Color("8a5f48"))

## 臉部右側暗面與下巴的收尾（重畫臉的外緣以保持輪廓平滑）
static func _ell_face_fix(im:Image,cx:float,cy:float,rx:float,ry:float)->void:
	for y in range(floori(cy-ry),ceili(cy+ry)+1):
		for x in range(floori(cx-rx),ceili(cx+rx)+1):
			var dx:=(float(x)-cx)/rx
			var dy:=(float(y)-cy)/ry
			var d:=dx*dx+dy*dy
			if d<=1.0 and d>0.78 and dy>0.35 and dx>0.0:
				_recolor(im,x,y,SKIN,SKIN_D)

static func _ell_lower(im:Image,cx:float,cy:float,rx:float,ry:float,from_y:int,c:Color)->void:
	for y in range(from_y,ceili(cy+ry)+1):
		for x in range(floori(cx-rx),ceili(cx+rx)+1):
			var dx:=(float(x)-cx)/rx
			var dy:=(float(y)-cy)/ry
			if dx*dx+dy*dy<=1.0:_px(im,x,y,c)
