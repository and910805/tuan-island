extends RefCounted
## The two digits preserve the same glaze and motif used in the festival.
const TileArt=preload("res://scripts/xingang_tile_show_art.gd")
const FIELD := "xingang_plaque_design"
static var cached:Dictionary={}
static var mounted_cached:Dictionary={}

static func valid(design:Variant)->bool:
	return design is String and design.length()==2 and design[0] in ["0","1","2"] and design[1] in ["0","1","2"]

static func icon(design:Variant="00")->Texture2D:
	var key:String=design if valid(design) else "00"
	if cached.has(key):return cached[key]
	var inset:=TileArt.tile_texture(int(key[0]),int(key[1])).get_image()
	var px:=Image.create_empty(32,32,false,Image.FORMAT_RGBA8)
	px.fill_rect(Rect2i(5,7,22,22),Color("503b36"))
	px.fill_rect(Rect2i(7,5,18,2),Color("503b36"))
	px.fill_rect(Rect2i(7,7,18,19),Color("b58a62"))
	px.fill_rect(Rect2i(8,8,16,17),Color("e0bc87"))
	px.blit_rect(inset,Rect2i(Vector2i.ZERO,inset.get_size()),Vector2i(10,10))
	px.fill_rect(Rect2i(8,24,16,1),Color("906448"))
	px.set_pixel(15,6,Color("d8bc82"))
	px.set_pixel(16,6,Color("e5cb8e"))
	cached[key]=ImageTexture.create_from_image(px)
	return cached[key]

static func mounted_icon(design:Variant="00")->Texture2D:
	var key:String=design if valid(design) else "00"
	if mounted_cached.has(key):return mounted_cached[key]
	var tile:=TileArt.tile_texture(int(key[0]),int(key[1])).get_image()
	var frame:=Image.create_empty(16,16,false,Image.FORMAT_RGBA8)
	frame.fill(Color("503b36"))
	frame.fill_rect(Rect2i(1,1,14,14),Color("d6a66a"))
	frame.blit_rect(tile,Rect2i(0,0,12,12),Vector2i(2,2))
	mounted_cached[key]=ImageTexture.create_from_image(frame)
	return mounted_cached[key]
