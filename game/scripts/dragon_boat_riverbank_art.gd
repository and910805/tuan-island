extends RefCounted

const DECOR:=preload("res://assets/life-art/festival-scenes/dragon-bank-decor.png")
const ITEMS:=preload("res://assets/life-art/festival-scenes/dragon-bank-items.png")
const VISITORS:=preload("res://assets/life-art/festival-scenes/dragon-bank-visitors.png")
const ITEM_IDS:=["festival_rice_dumpling","river_sachet","river_woven_sachet"]
const SITE_IDS:=["snacks","crafts","host"]
static var icons:Dictionary={}
static var stands:Dictionary={}

static func stand_icon(site:String)->Texture2D:
	var index:=SITE_IDS.find(site)
	if index<0:return null
	if not stands.has(site):
		var texture:=AtlasTexture.new()
		texture.atlas=DECOR
		texture.region=Rect2(index*64,0,64,64)
		texture.filter_clip=true
		stands[site]=texture
	return stands[site]

static func icon(id:String)->Texture2D:
	var index:=ITEM_IDS.find(id)
	if index<0:return null
	if not icons.has(id):
		var texture:=AtlasTexture.new()
		texture.atlas=ITEMS
		texture.region=Rect2(index*32,0,32,32)
		texture.filter_clip=true
		icons[id]=texture
	return icons[id]

static func draw_stand(canvas:CanvasItem,at:Vector2,site:String,elapsed:float,still:bool)->void:
	var index:=SITE_IDS.find(site)
	if index<0:return
	var rect:=Rect2(at+Vector2(-16,-32),Vector2(64,64))
	canvas.draw_texture_rect_region(DECOR,rect,Rect2(index*64,0,64,64))
	if site!="snacks" or still:return
	# The bamboo steamer gives off small wisps while the stall is open.
	for i in 3:
		var rise:=fposmod(elapsed*5.0+i*3.0,10.0)
		var dx:=roundf(sin(rise*0.5+i)*2.0)
		var position:=at+Vector2(3.0+i*3.0+dx,2.0-roundf(rise))
		canvas.draw_rect(Rect2(position,Vector2(2,2)),Color(1,0.96,0.81,(1.0-rise/10.0)*0.6))


static func draw_visitor(canvas:CanvasItem,foot:Vector2,index:int,elapsed:float,still:bool)->void:
	var body:=foot.round()
	if not still and fposmod(elapsed+index*0.37,2.2)<0.45:body.y-=1
	canvas.draw_texture_rect_region(VISITORS,Rect2(body-Vector2(16,39),Vector2(32,40)),Rect2(index*32,0,32,40))
