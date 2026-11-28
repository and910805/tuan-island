extends RefCounted
## Painter for the 32px 新北・坪林茶街 (display only, no collision). Ground tiles come from the village
## terrain atlas, props from the village props atlas, the tea shop from the existing tea-ceramics buildings
## sheet. Only the small tea-mat icon is drawn from pixel rows.
##
## Contract:
##   tile(canvas,at,cell,time)          one ground cell (time 0.0 = reduced motion)
##   prop(canvas,at,cell,site,time)     everything standing on one cell
##   icon()->Texture2D                  pinglin_tea_mat inventory / world icon (16x14)

const Pinglin=preload("res://scripts/pinglin_tea_street.gd")
const Terrain=preload("res://assets/village-preview/terrain.png")
const Props=preload("res://assets/village-preview/props.png")
const Buildings=preload("res://assets/tea-ceramics/buildings.png")
const Station=preload("res://assets/ui-life/handcarved-home-sign.png")

## Woven bamboo mat with a small cup and a tea leaf.
const MAT_PIXELS := [
	"................",
	"..dddddddddddd..",
	".dtttttttttttyd.",
	".dtyytyytyytttd.",
	".dtttttcctttyyd.",
	".dtyytycwcytttd.",
	".dtttttcctttyyd.",
	".dtyytyytlltttd.",
	".dtttttttllyytd.",
	".dtyytyytyytttd.",
	".dtttttttttttyd.",
	"..dddddddddddd..",
	"................",
	"................",
]
const INKS := {
	"d":Color("5b4630"),"t":Color("c9a96a"),"y":Color("e2cb8e"),
	"c":Color("3f6f6a"),"w":Color("f1efe4"),"l":Color("6e9a4f"),
}
static var mat_texture:Texture2D

static func icon() -> Texture2D:
	if mat_texture==null:
		var rows:Array=MAT_PIXELS
		var image:=Image.create_empty(rows[0].length(),rows.size(),false,Image.FORMAT_RGBA8)
		for y in rows.size():
			var row:String=rows[y]
			for x in row.length():
				if INKS.has(row[x]):image.set_pixel(x,y,INKS[row[x]])
		mat_texture=ImageTexture.create_from_image(image)
	return mat_texture

static func tile(canvas:CanvasItem,at:Vector2,cell:Vector2i,time:float)->void:
	var role:=Pinglin.terrain(cell)
	var grain:=posmod(cell.x*17+cell.y*11,11)
	var id:=12 if grain<4 else 0
	var tint:=Color("adc3ac")
	match role:
		"water","outside":
			id=9 if grain<3 else 8
			tint=Color("8caaa6") if role=="water" else Color("849c9c")
		"courtyard":
			id=11
			tint=Color("d9cbb4")
		"path":
			id=11 if grain==0 else 4
			tint=Color("e6d3b4")
		"shore":
			id=14 if grain<6 else 6
			tint=Color("c4bfb2")
	var uv:=Vector2((id%4)*32,floori(float(id)/4.0)*32)
	canvas.draw_texture_rect_region(Terrain,Rect2(at,Vector2(32,32)),Rect2(uv,Vector2(32,32)),tint)
	if role=="water" and grain<4:
		var glint:=Vector2(6+grain*5,11+posmod(floori(time*1.2)+cell.x+cell.y,6))
		canvas.draw_rect(Rect2(at+glint,Vector2(8+grain*2,1)),Color(0.7,0.89,0.78,0.52))

## at = screen position of the cell's top-left corner.
static func prop(canvas:CanvasItem,at:Vector2,cell:Vector2i,site:String,_time:float=0.0)->void:
	if cell==Pinglin.STATION:
		canvas.draw_texture_rect(Station,Rect2(at+Vector2(-8,-25),Vector2(48,48)),false)
	elif cell==Pinglin.BOARD_BASE.position:
		canvas.draw_texture_rect_region(Props,Rect2(at+Vector2(0,-30),Vector2(64,64)),Rect2(64,128,64,64))
	elif cell==Pinglin.BENCH_BASE.position:
		canvas.draw_texture_rect_region(Props,Rect2(at+Vector2(0,-30),Vector2(64,64)),Rect2(192,128,64,64))
	elif cell==Pinglin.SHOP_BASE.position+Vector2i(1,1):
		canvas.draw_texture_rect_region(Buildings,Rect2(at+Vector2(-42,-69),Vector2(104,88)),Rect2(0,0,104,88))
	elif cell in Pinglin.TREES:
		var variant:=64 if posmod(cell.x+cell.y,2)==0 else 0
		canvas.draw_texture_rect_region(Props,Rect2(at+Vector2(-16,-43),Vector2(64,64)),Rect2(variant,0,64,64),Color("b4c2a3"))
	else:
		for row:Rect2i in Pinglin.TEA_ROWS:
			if row.has_point(cell):
				canvas.draw_texture_rect_region(Props,Rect2(at+Vector2(0,-6),Vector2(32,32)),Rect2(64,64,64,64),Color("a9c58f"))
				break
	if site=="memory":
		canvas.draw_texture_rect(icon(),Rect2(at+Vector2(0,-22),Vector2(32,28)),false)
