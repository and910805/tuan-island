extends RefCounted
## 32-pixel wetland tiles use the village terrain atlas. The wood plaque and
## viewing scopes are drawn on the same pixel grid.

const Wetland=preload("res://scripts/qigu_wetland.gd")
const Terrain=preload("res://assets/village-preview/terrain.png")
const Props=preload("res://assets/village-preview/props.png")
const Buildings=preload("res://assets/tea-ceramics/buildings.png")
const Station=preload("res://assets/ui-life/handcarved-home-sign.png")
const SCOPE_PIXELS := [
	".....ddd..",
	"..dddggdd.",
	".dggghbgd.",
	"..dddggd..",
	"....dd....",
	"....dw....",
	"...wdw....",
	"...d.d....",
	"..wd.dw...",
	"..d...d...",
]
const WOOD_PIXELS := [
	"....dddddddd....",
	"..ddwwwwwwwwdd..",
	".dwwllllllllwwd.",
	".dwlllffflllwwd.",
	".dwllfffffflwwd.",
	".dwllffllflkwwd.",
	".dwllfllffffkkd.",
	".dwllfllfffkwwd.",
	".dwllfflffllwwd.",
	".dwllllkklwlwwd.",
	".dwllhklkhllwwd.",
	".dwwlllhhlllwwd.",
	"..ddwwwwwwwwdd..",
	"....dddddddd....",
]
const INKS := {
	"d":Color("4d3b36"),"w":Color("92643b"),"l":Color("d1a167"),
	"g":Color("4f7472"),"h":Color("8fc1b6"),"b":Color("cbe0c9"),
	"f":Color("f5ead2"),"k":Color("28313a"),
}
static var plaque_texture:Texture2D
static var scope_texture:Texture2D

static func _pixel_icon(rows:Array) -> Texture2D:
	var image:=Image.create_empty(rows[0].length(),rows.size(),false,Image.FORMAT_RGBA8)
	for y in rows.size():
		var row:String=rows[y]
		for x in row.length():
			if INKS.has(row[x]):image.set_pixel(x,y,INKS[row[x]])
	return ImageTexture.create_from_image(image)

static func plaque() -> Texture2D:
	if plaque_texture==null:plaque_texture=_pixel_icon(WOOD_PIXELS)
	return plaque_texture

static func scope() -> Texture2D:
	if scope_texture==null:scope_texture=_pixel_icon(SCOPE_PIXELS)
	return scope_texture

static func tile(canvas:CanvasItem,at:Vector2,cell:Vector2i,time:float)->void:
	var role:=Wetland.terrain(cell)
	var grain:=posmod(cell.x*17+cell.y*11,11)
	var id:=12 if grain<4 else 0
	var tint:=Color("adc3ac")
	match role:
		"water","outside":
			id=9 if grain<3 else 8
			tint=Color("8caaa6") if role=="water" else Color("849c9c")
		"mudflat":
			id=14 if grain<4 else 6
			tint=Color("b3b2ad")
		"reeds":
			id=13
			tint=Color("a3b68e")
		"deck":
			id=10
			tint=Color("e3ceb0")
		"path":
			id=11 if grain==0 else 4
			tint=Color("e6d3b4")
	var uv:=Vector2((id%4)*32,floori(float(id)/4.0)*32)
	canvas.draw_texture_rect_region(Terrain,Rect2(at,Vector2(32,32)),Rect2(uv,Vector2(32,32)),tint)
	if role=="water" and grain<2:
		var glint:=Vector2(6+grain*10,11+posmod(floori(time*1.2)+cell.x+cell.y,6))
		canvas.draw_rect(Rect2(at+glint,Vector2(8+grain*4,1)),Color(0.7,0.89,0.78,0.52))

static func prop(canvas:CanvasItem,at:Vector2,cell:Vector2i,site:String)->void:
	if cell==Wetland.STATION:
		canvas.draw_texture_rect(Station,Rect2(at+Vector2(-8,-25),Vector2(48,48)),false)
	elif cell==Wetland.BOARD_BASE.position:
		canvas.draw_texture_rect_region(Props,Rect2(at+Vector2(0,-30),Vector2(64,64)),Rect2(64,128,64,64))
	elif cell==Wetland.SHELTER_BASE.position+Vector2i(1,1):
		canvas.draw_texture_rect_region(Buildings,Rect2(at+Vector2(-42,-69),Vector2(104,88)),Rect2(0,0,104,88),Color("b3caba"))
	elif cell in Wetland.WINDBREAK:
		canvas.draw_texture_rect_region(Props,Rect2(at+Vector2(-16,-43),Vector2(64,64)),Rect2(64,0,64,64),Color("b4c2a3"))
	elif Wetland.terrain(cell)=="reeds" and posmod(cell.x*3+cell.y,5)<3:
		canvas.draw_texture_rect_region(Props,Rect2(at+Vector2(0,-10),Vector2(32,32)),Rect2(192,64,64,64),Color("d0cb91"))
	if site.begins_with("scope"):
		canvas.draw_texture_rect(scope(),Rect2(at+Vector2(-3,-18),Vector2(20,20)),false)
