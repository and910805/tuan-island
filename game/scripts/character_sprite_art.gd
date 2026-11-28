extends RefCounted

const APRON_ATLAS=preload("res://assets/life-art/milu-apron.png")
const ATLAS_PATH:="res://assets/life-art/characters.png"
const FRAME_SIZE:=Vector2i(48,48)
const ATLAS_SIZE:=Vector2i(288,192)
const FOOT:=Vector2i(24,44)
const SEATED_FOOT:=Vector2i(24,39)
const LOW_SEATED_FOOT:=Vector2i(24,34)
# These strips place the four facings in columns instead of atlas rows.
const RESIDENT_ATLASES:={
	"achao":preload("res://assets/life-art/residents/achao.png"),
	"mianmian":preload("res://assets/life-art/residents/mianmian.png"),
	"nuannuan":preload("res://assets/life-art/residents/nuannuan.png"),
	"luoluo":preload("res://assets/life-art/residents/luoluo.png"),
	"lingpopo":preload("res://assets/life-art/residents/lingpopo.png"),
	"diandian":preload("res://assets/life-art/residents/diandian.png"),
}
var atlas:Texture2D
var blue_atlas:Texture2D
var stroll_guide_atlas:Texture2D
var animals:Texture2D

func setup() -> bool:
	if not ResourceLoader.exists(ATLAS_PATH):return false
	atlas=load(ATLAS_PATH) as Texture2D
	if atlas==null or Vector2i(atlas.get_size())!=ATLAS_SIZE:
		atlas=null
		return false
	if ResourceLoader.exists("res://assets/life-art/animals.png"):
		animals=load("res://assets/life-art/animals.png") as Texture2D
	return true

func draw_chicken(canvas:CanvasItem,foot:Vector2,reduced_motion:bool,elapsed:float) -> bool:
	if animals==null:return false
	var index:=1 if not reduced_motion and cos(elapsed*0.5)<0.0 else 0
	canvas.draw_texture_rect_region(animals,Rect2(foot.round()-Vector2(16,28),Vector2(32,32)),Rect2(index*32,0,32,32))
	return true

func draw_egg(canvas:CanvasItem,foot:Vector2) -> bool:
	if animals==null:return false
	canvas.draw_texture_rect_region(animals,Rect2(foot.round()-Vector2(16,28),Vector2(32,32)),Rect2(32,32,32,32))
	return true

static func frame_selection(style:String,facing:Vector2i,phase:float,walking:bool,reduced_motion:bool) -> Vector2i:
	var row:=0
	match facing:
		Vector2i.LEFT:row=1
		Vector2i.RIGHT:row=2
		Vector2i.UP:row=3
	var column:=0
	match style:
		"aru","achao","luoluo":column=3
		"milu","mianmian","lingpopo":column=4
		"xiaoli","nuannuan","diandian":column=5
		_:
			if walking:
				var stride:=sin(phase)
				var threshold:=0.45 if reduced_motion else 0.15
				if absf(stride)>threshold:column=1 if stride>0 else 2
	return Vector2i(column,row)

## T071 市集客人：玩家圖格加染色（透明度由 tint 帶入），不畫腳下色標。
func draw_tinted(canvas:CanvasItem,foot:Vector2,facing:Vector2i,phase:float,walking:bool,reduced_motion:bool,tint:Color) -> void:
	if atlas==null:return
	var frame:=frame_selection("",facing,phase,walking,reduced_motion)
	canvas.draw_texture_rect_region(atlas,Rect2(foot.round()-Vector2(FOOT),Vector2(FRAME_SIZE)),Rect2(Vector2(frame*FRAME_SIZE),Vector2(FRAME_SIZE)),tint)

func blue_workwear_atlas()->Texture2D:
	if blue_atlas!=null:return blue_atlas
	var pixels:=atlas.get_image()
	for row in 4:
		for column in 3:
			# Only replace the farmer's rust-coloured fabric around the torso.
			for y in range(26,37):
				for x in range(12,36):
					var p:=Vector2i(column*48+x,row*48+y)
					var c:=pixels.get_pixelv(p)
					if c.a>0.0 and c.r>c.g*1.45 and c.g>c.b*1.2 and c.h<0.09 and c.v>0.36:
						pixels.set_pixelv(p,Color.from_hsv(0.58,0.48,c.v,c.a))
	blue_atlas=ImageTexture.create_from_image(pixels)
	return blue_atlas

## ---- Modular player appearance (look keys "skin","hair","shirt","pants", each 0..2; 0 = original art) ----
const CUSTOM_CACHE_LIMIT:=12
const SKIN_BASE:=Color("eab88c")
const HAIR_TONES:=[
	[Color("4a3326"),Color("6b4a36"),Color("2f2019")],
	[Color("7a4a2c"),Color("9c6640"),Color("55321e")],
]
var _custom_cache:Dictionary={}
var _custom_order:Array[String]=[]

static func normalized_look(look:Dictionary) -> Dictionary:
	var result:={}
	for key in ["skin","hair","shirt","pants"]:
		result[key]=clampi(int(look.get(key,0)),0,2)
	return result

static func look_is_default(look:Dictionary) -> bool:
	for key in ["skin","hair","shirt","pants"]:
		if clampi(int(look.get(key,0)),0,2)!=0:return false
	return true

static func skin_color(color:Color,level:int) -> Color:
	match level:
		1:
			return Color(color.r*0.84,color.g*0.72,color.b*0.60,color.a)
		2:
			return Color(color.r*0.64,color.g*0.53,color.b*0.48,color.a)
	return color

static func _is_skin(c:Color,y:int) -> bool:
	if c.a<0.5 or c.h<0.02 or c.h>0.095 or c.s<0.15 or c.s>0.55 or c.v<0.6:return false
	# Rust shirt pixels share the hue family; only the torso rows can hold them.
	if y>=26 and y<=37 and c.r>c.g*1.45 and c.g>c.b*1.2:return false
	return true

static func _is_straw(c:Color) -> bool:
	return c.a>0.5 and c.h>=0.085 and c.h<=0.2 and c.s>=0.3 and c.v>=0.5

static func _paint_hair_frame(pixels:Image,orig:Image,ox:int,oy:int,row:int,style:int,skin_level:int) -> void:
	var min_x:=999
	var max_x:=-1
	var max_y:=-1
	for y in 24:
		for x in 48:
			if _is_straw(orig.get_pixel(ox+x,oy+y)):
				min_x=mini(min_x,x)
				max_x=maxi(max_x,x)
				max_y=maxi(max_y,y)
	if max_x<0 or (max_x-min_x)<8:return
	var cx:=(min_x+max_x)/2
	var hb:=max_y
	var ty:=hb-8
	var tones:Array=HAIR_TONES[style-1]
	# Clear the whole hat silhouette, retaining the face immediately under its brim.
	for y in range(hb+1):
		for x in 48:
			var c:=orig.get_pixel(ox+x,oy+y)
			var face:=row!=3 and y>=hb-3 and absi(x-cx)<=8 and _is_skin(c,y)
			if c.a>0.0 and not face:pixels.set_pixel(ox+x,oy+y,Color.TRANSPARENT)
	var back:=0
	if row==1:back=1
	elif row==2:back=-1
	var skin:=skin_color(SKIN_BASE,skin_level)
	for dy in 9:
		var w:=int(7.2*sqrt(maxf(0.0,1.0-pow((8.0-dy)/8.6,2.0))))
		for dx in range(-w,w+1):
			var hair:=true
			if row!=3 and dy>=7:
				if row==0:
					hair=absi(dx)>=(4 if dy==7 else 6) or (style==1 and dy==7 and dx<=-1) or (style==2 and dy==7 and dx>=2)
				else:
					hair=dx*back>=(0 if dy==7 else 4)
			var px:=cx+dx
			var py:=ty+dy
			if px<0 or px>47 or py<0 or py>47:continue
			var existing:=pixels.get_pixel(ox+px,oy+py)
			var was_skin:=_is_skin(existing,py)
			if not hair:
				if existing.a<0.5:pixels.set_pixel(ox+px,oy+py,skin)
				continue
			var tone:Color=tones[0]
			if dy<=2 and dx*(1 if style==1 else -1)>=0:tone=tones[1]
			elif dy>=6 or (style==2 and (px+py)%3==0):tone=tones[2] if (px+py)%2==0 else tones[0]
			elif style==1 and dy==3 and dx>=2:tone=tones[1]
			if was_skin and dy>=7 and row!=3:continue
			pixels.set_pixel(ox+px,oy+py,tone)
	# Distinct silhouette parts: swept tuft or tied clump.
	if style==1:
		for t:Vector2i in [Vector2i(-6,-1),Vector2i(-5,-2),Vector2i(5,0)]:
			var tx:=cx+t.x
			var tyy:=ty+t.y+3
			if tx>=0 and tx<48 and tyy>=0 and pixels.get_pixel(ox+tx,oy+tyy).a<0.5:pixels.set_pixel(ox+tx,oy+tyy,tones[0])
		for dx in range(-2,5):
			var py:=ty-1
			if py>=0 and pixels.get_pixel(ox+cx+dx,oy+py).a<0.5:pixels.set_pixel(ox+cx+dx,oy+py,tones[1] if dx>1 else tones[0])
	else:
		var bun_x:=cx+back*3
		for part:Vector2i in [Vector2i(-2,-1),Vector2i(-1,-1),Vector2i(0,-1),Vector2i(1,-1),Vector2i(2,-1),Vector2i(-1,-2),Vector2i(0,-2),Vector2i(1,-2),Vector2i(0,-3),Vector2i(1,-3)]:
			var bx:=bun_x+part.x
			var by:=ty+part.y
			if bx<0 or bx>47 or by<0:continue
			pixels.set_pixel(ox+bx,oy+by,tones[1] if part.y==-3 or (part.y==-2 and part.x<0) else tones[0])

static func _recolor_pants(c:Color,level:int) -> Color:
	if level==1:return Color.from_hsv(0.08,0.46,minf(c.v*0.95+0.09,1.0),c.a)
	return Color.from_hsv(0.6,0.07,c.v*0.72,c.a)

static func _is_pants(c:Color) -> bool:
	return c.a>0.5 and c.s<=0.16 and c.v>=0.23 and c.v<=0.57

func _shirt_fabric(c:Color) -> bool:
	return c.a>0.0 and c.r>c.g*1.45 and c.g>c.b*1.2 and c.h<0.09 and c.v>0.36

func customizable_atlas(look:Dictionary,blue_workwear:bool=false) -> Texture2D:
	if atlas==null:return null
	var n:=normalized_look(look)
	if look_is_default(n):return blue_workwear_atlas() if blue_workwear else atlas
	var key:="%d%d%d%d%d"%[n.skin,n.hair,n.shirt,n.pants,1 if blue_workwear else 0]
	if _custom_cache.has(key):return _custom_cache[key]
	var orig:=atlas.get_image()
	if orig.get_format()!=Image.FORMAT_RGBA8:orig.convert(Image.FORMAT_RGBA8)
	var pixels:=orig.duplicate() as Image
	for row in 4:
		for column in 3:
			var ox:=column*48
			var oy:=row*48
			if n.hair>0:_paint_hair_frame(pixels,orig,ox,oy,row,n.hair,n.skin)
			for y in 48:
				for x in 48:
					var p:=Vector2i(ox+x,oy+y)
					var c:=orig.get_pixelv(p)
					if c.a<=0.0:continue
					if n.skin>0 and _is_skin(c,y):
						# Hair-cleared pixels stay as painted; only untouched skin is recolored.
						if pixels.get_pixelv(p).is_equal_approx(c):pixels.set_pixelv(p,skin_color(c,n.skin))
					elif n.pants>0 and y>=31 and y<=37 and _is_pants(c):
						pixels.set_pixelv(p,_recolor_pants(c,n.pants))
					elif y>=26 and y<37 and x>=12 and x<36 and _shirt_fabric(c):
						if blue_workwear:pixels.set_pixelv(p,Color.from_hsv(0.58,0.48,c.v,c.a))
						elif n.shirt==1:pixels.set_pixelv(p,Color.from_hsv(0.27,0.30,minf(c.v*1.02,1.0),c.a))
						elif n.shirt==2:pixels.set_pixelv(p,Color.from_hsv(0.96,0.52,minf(c.v*1.08,1.0),c.a))
	var texture:=ImageTexture.create_from_image(pixels)
	_custom_cache[key]=texture
	_custom_order.append(key)
	while _custom_order.size()>CUSTOM_CACHE_LIMIT:
		_custom_cache.erase(_custom_order.pop_front())
	return texture

func appearance_preview(look:Dictionary) -> Texture2D:
	if atlas==null:return null
	var preview:=AtlasTexture.new()
	preview.atlas=customizable_atlas(look,false)
	preview.region=Rect2(Vector2.ZERO,Vector2(FRAME_SIZE))
	preview.filter_clip=true
	return preview

func guide_outfit_atlas() -> Texture2D:
	if stroll_guide_atlas!=null:return stroll_guide_atlas
	var pixels:=blue_workwear_atlas().get_image()
	for row in 4:
		for column in 3:
			for y in range(4,20):
				for x in range(6,42):
					var point:=Vector2i(column*48+x,row*48+y)
					var color:=pixels.get_pixelv(point)
					if color.a>0.0 and color.h<0.17 and color.s>0.27:
						var brightness:=minf(color.v*0.87+0.04,1.0)
						pixels.set_pixelv(point,Color.from_hsv(0.43,0.44,brightness,color.a))
	stroll_guide_atlas=ImageTexture.create_from_image(pixels)
	return stroll_guide_atlas

func workwear_preview(blue:bool) -> Texture2D:
	if atlas==null:return null
	var preview:=AtlasTexture.new()
	preview.atlas=blue_workwear_atlas() if blue else atlas
	preview.region=Rect2(Vector2.ZERO,Vector2(FRAME_SIZE))
	preview.filter_clip=true
	return preview

func draw_seated(canvas:CanvasItem,foot:Vector2,blue_workwear:bool,style:="",direction:=Vector2i.DOWN,nod:=0.0,milu_apron:=false,look:Dictionary={}) -> void:
	if atlas==null:return
	var texture:=customizable_atlas(look,blue_workwear) if not look.is_empty() and not RESIDENT_ATLASES.has(style) else (blue_workwear_atlas() if blue_workwear else atlas)
	var top:=foot.round()-Vector2(SEATED_FOOT)
	var frame:=frame_selection(style,direction,0.0,false,false)
	if RESIDENT_ATLASES.has(style):
		texture=RESIDENT_ATLASES[style]
		frame=Vector2i(frame.y,0)
	var source:=frame*FRAME_SIZE
	var torso:=Rect2(top+Vector2(0,nod),Vector2(48,35-nod))
	var torso_source:=Rect2(source.x,source.y,48,35)
	canvas.draw_texture_rect_region(texture,torso,torso_source)
	if milu_apron and style in ["","farmer","guest"]:canvas.draw_texture_rect_region(APRON_ATLAS,torso,torso_source)
	canvas.draw_texture_rect_region(texture,Rect2(top+Vector2(0,34),Vector2(48,9)),Rect2(source.x,source.y+38,48,9))

func draw_low_seated(canvas:CanvasItem,foot:Vector2,blue_workwear:bool,milu_apron:=false,look:Dictionary={},direction:=Vector2i.DOWN) -> void:
	if atlas==null:return
	var texture:=customizable_atlas(look,blue_workwear) if not look.is_empty() else (blue_workwear_atlas() if blue_workwear else atlas)
	var top:=foot.round()-Vector2(LOW_SEATED_FOOT)
	var source:=Vector2(frame_selection("",direction,0.0,false,false)*FRAME_SIZE)
	# Keep the head at its native size. Compress the lap and draw the boots over the stool.
	canvas.draw_texture_rect_region(texture,Rect2(top,Vector2(48,25)),Rect2(source,Vector2(48,25)))
	var lap:=Rect2(top+Vector2(0,25),Vector2(48,8))
	var lap_source:=Rect2(source+Vector2(0,25),Vector2(48,11))
	canvas.draw_texture_rect_region(texture,lap,lap_source)
	if milu_apron:canvas.draw_texture_rect_region(APRON_ATLAS,lap,lap_source)
	var leg_shift:=-4.0 if direction==Vector2i.LEFT else (4.0 if direction==Vector2i.RIGHT else 0.0)
	canvas.draw_texture_rect_region(texture,Rect2(top+Vector2(16+leg_shift,31),Vector2(6,8)),Rect2(source+Vector2(18,36),Vector2(6,8)))
	canvas.draw_texture_rect_region(texture,Rect2(top+Vector2(26+leg_shift,31),Vector2(6,8)),Rect2(source+Vector2(24,36),Vector2(6,8)))

func draw_sleeping_head(canvas:CanvasItem,center:Vector2,look:Dictionary={}) -> void:
	if atlas==null:return
	var top:=center.round()-Vector2(14,11)
	var skin_level:=clampi(int(look.get("skin",0)),0,2)
	var texture:=customizable_atlas(look,false) if not look.is_empty() else atlas
	canvas.draw_texture_rect_region(texture,Rect2(top,Vector2(28,22)),Rect2(10,3,28,22))
	for x in [9,17]:
		canvas.draw_rect(Rect2(top+Vector2(x,12),Vector2(3,3)),skin_color(SKIN_BASE,skin_level))
		canvas.draw_rect(Rect2(top+Vector2(x,13),Vector2(3,1)),Color("6c4432"))

func draw_person(canvas:CanvasItem,foot:Vector2,shirt:Color,style:String,facing:Vector2i,phase:float,walking:bool,reduced_motion:bool,blue_workwear:=false,milu_apron:=false,cart_push:=0.0,look:Dictionary={}) -> void:
	if atlas==null:return
	var frame:=frame_selection(style,facing,phase,walking,reduced_motion)
	var at:=foot.round()
	if RESIDENT_ATLASES.has(style):
		draw_person_frame(canvas,RESIDENT_ATLASES[style],at,Vector2i(frame.y,0),Color.WHITE,facing,cart_push)
		return
	var blue:=blue_workwear and style in ["farmer","guest"]
	var texture:=blue_workwear_atlas() if blue else atlas
	if not look.is_empty() and style in ["","farmer","guest"]:texture=customizable_atlas(look,blue)
	if style=="stroll_guide":texture=guide_outfit_atlas()
	draw_person_frame(canvas,texture,at,frame,Color.WHITE,facing,cart_push)
	if milu_apron and style in ["farmer","guest"]:
		draw_person_frame(canvas,APRON_ATLAS,at,frame,Color.WHITE,facing,cart_push)
	if style=="guest":
		# Use a small ground-level color tag to identify guests without tinting sprite pixels.
		canvas.draw_rect(Rect2(at+Vector2(-4,3),Vector2(8,3)),Color("403d35"))
		canvas.draw_rect(Rect2(at+Vector2(-3,3),Vector2(6,2)),shirt)

static func head_shift(facing:Vector2i,lean:float) -> Vector2:
	var offset:=(Vector2(facing)*lean).round()
	return Vector2(offset.x,absf(offset.y))

func draw_person_frame(canvas:CanvasItem,texture:Texture2D,foot:Vector2,frame:Vector2i,tint:Color,facing:Vector2i,cart_push:float) -> void:
	var top:=foot-Vector2(FOOT)
	var source:=Vector2(frame*FRAME_SIZE)
	if is_zero_approx(cart_push):
		canvas.draw_texture_rect_region(texture,Rect2(top,Vector2(FRAME_SIZE)),Rect2(source,Vector2(FRAME_SIZE)),tint)
		return
	# Shift the torso in two steps while leaving boots on the original pixel grid.
	var shoulder_shift:=head_shift(facing,cart_push)
	var waist_shift:=(Vector2(shoulder_shift.x,0)*0.5).round()
	canvas.draw_texture_rect_region(texture,Rect2(top+shoulder_shift,Vector2(48,31)),Rect2(source,Vector2(48,31)),tint)
	canvas.draw_texture_rect_region(texture,Rect2(top+Vector2(0,31)+waist_shift,Vector2(48,7)),Rect2(source+Vector2(0,31),Vector2(48,7)),tint)
	canvas.draw_texture_rect_region(texture,Rect2(top+Vector2(0,38),Vector2(48,10)),Rect2(source+Vector2(0,38),Vector2(48,10)),tint)
