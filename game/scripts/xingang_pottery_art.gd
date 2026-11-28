extends RefCounted
## Painter for the 32px 嘉義・新港陶坊 (display only, no collision). Ground tiles come from the village
## terrain atlas, props from the village props atlas, the kiln house and old workshop from the existing
## tea-ceramics buildings sheet. Only the small ceramic plaque icon is drawn from pixel rows.
##
## Contract:
##   tile(canvas,at,cell,time)          one ground cell (time 0.0 = reduced motion)
##   prop(canvas,at,cell,site,time)     everything standing on one cell
##   icon()->Texture2D                  xingang_ceramic_plaque inventory / world icon (16x14)

const Xingang=preload("res://scripts/xingang_pottery.gd")
const Terrain=preload("res://assets/village-preview/terrain.png")
const Props=preload("res://assets/village-preview/props.png")
const Buildings=preload("res://assets/tea-ceramics/buildings.png")
const Station=preload("res://assets/ui-life/handcarved-home-sign.png")

## Blue-and-white glazed plaque with a cream leaf.
const PLAQUE_PIXELS := [
	"....dddddddd....",
	"..ddbbbbbbbbdd..",
	".dbbwwwwwwwwbbd.",
	".dbwwwwwlwwwwbd.",
	".dbwwwwllwwwwbd.",
	".dbwwwlllbwwwbd.",
	".dbwwllllbbwwbd.",
	".dbwwwllbwwwwbd.",
	".dbwwwwlbwwwwbd.",
	".dbwwwwwbwwwwbd.",
	".dbwwbbbbbbwwbd.",
	".dbbwwwwwwwwbbd.",
	"..ddbbbbbbbbdd..",
	"....dddddddd....",
]
const INKS := {
	"d":Color("27384f"),"b":Color("3f6fa8"),"w":Color("f1efe4"),"l":Color("8fb4d6"),
}
static var plaque_texture:Texture2D

static func icon() -> Texture2D:
	if plaque_texture==null:
		var rows:Array=PLAQUE_PIXELS
		var image:=Image.create_empty(rows[0].length(),rows.size(),false,Image.FORMAT_RGBA8)
		for y in rows.size():
			var row:String=rows[y]
			for x in row.length():
				if INKS.has(row[x]):image.set_pixel(x,y,INKS[row[x]])
		plaque_texture=ImageTexture.create_from_image(image)
	return plaque_texture

static func tile(canvas:CanvasItem,at:Vector2,cell:Vector2i,time:float)->void:
	var role:=Xingang.terrain(cell)
	var grain:=posmod(cell.x*17+cell.y*11,11)
	var id:=12 if grain<4 else 0
	var tint:=Color("adc3ac")
	match role:
		"water","outside":
			id=9 if grain<3 else 8
			tint=Color("8caaa6") if role=="water" else Color("849c9c")
		"yard":
			id=14 if grain<6 else 4
			tint=Color("e0c3a2")
		"path":
			id=11 if grain==0 else 4
			tint=Color("e6d3b4")
	var uv:=Vector2((id%4)*32,floori(float(id)/4.0)*32)
	canvas.draw_texture_rect_region(Terrain,Rect2(at,Vector2(32,32)),Rect2(uv,Vector2(32,32)),tint)
	if role=="water" and grain<2:
		var glint:=Vector2(6+grain*10,11+posmod(floori(time*1.2)+cell.x+cell.y,6))
		canvas.draw_rect(Rect2(at+glint,Vector2(8+grain*4,1)),Color(0.7,0.89,0.78,0.52))

## at = screen position of the cell's top-left corner.
static func prop(canvas:CanvasItem,at:Vector2,cell:Vector2i,site:String,time:float=0.0)->void:
	if cell==Xingang.STATION:
		canvas.draw_texture_rect(Station,Rect2(at+Vector2(-8,-25),Vector2(48,48)),false)
	elif cell==Xingang.BOARD_BASE.position:
		canvas.draw_texture_rect_region(Props,Rect2(at+Vector2(0,-30),Vector2(64,64)),Rect2(64,128,64,64))
	elif cell==Xingang.BENCH_BASE.position:
		canvas.draw_texture_rect_region(Props,Rect2(at+Vector2(0,-30),Vector2(64,64)),Rect2(192,128,64,64))
	elif cell==Xingang.KILN_BASE.position+Vector2i(0,Xingang.KILN_BASE.size.y-1):
		canvas.draw_texture_rect_region(Buildings,Rect2(at+Vector2(0,-100),Vector2(128,128)),Rect2(256,0,128,128))
		_glow(canvas,at+Vector2(42,-20),time)
	elif cell==Xingang.WORKSHOP_BASE.position+Vector2i(0,Xingang.WORKSHOP_BASE.size.y-1):
		canvas.draw_texture_rect_region(Buildings,Rect2(at+Vector2(0,-100),Vector2(128,128)),Rect2(128,0,128,128))
	elif cell in Xingang.TREES:
		var variant:=64 if posmod(cell.x+cell.y,2)==0 else 0
		canvas.draw_texture_rect_region(Props,Rect2(at+Vector2(-16,-43),Vector2(64,64)),Rect2(variant,0,64,64),Color("b4c2a3"))
	if site=="memory":
		canvas.draw_texture_rect(icon(),Rect2(at+Vector2(0,-22),Vector2(32,28)),false)

## Soft flicker at the kiln mouth; time 0.0 keeps it still.
static func _glow(canvas:CanvasItem,at:Vector2,time:float)->void:
	var pulse:=0.5+0.2*sin(time*3.6)
	canvas.draw_rect(Rect2(at,Vector2(8,5)),Color(1.0,0.62,0.25,pulse))
	canvas.draw_rect(Rect2(at+Vector2(2,1),Vector2(4,3)),Color(1.0,0.86,0.5,pulse))
