@static_unload
extends RefCounted

const CHARM := "nanliao_kite_charm"
const CHARM_NAME := "南寮魚風箏掛飾"
const PALETTE := {
	"o":Color("3c3135"),"p":Color("f08675"),"r":Color("b7504f"),"y":Color("ffdb94"),
	"b":Color("6ec7ce"),"s":Color("469399"),"w":Color("fff3d3"),"v":Color("a9a0dc"),
}
const ART := {
	"fish":[
		"...........oo.....",".........oopp o....","oo....oooppppop...",".oro o ppyrpywpoo..",
		"..orr oppyppppypo.","...oropryppypppro.","..orropyrpypp oyo.",".oro.o opyprpooo..",
		"oo.....ooooo......","........opr o......",".........oo.......",
	],
	"bird":[
		"o.................","ooo..............o","obsoo..........ooo",".obbs oo.......osbo",
		"..obbbsooo..oobbo.","...oowbbss oobbyo.",".....oowbbwooywo..","......ooowwooo....",
		"........oswo......",".......oswwo......","......oo..oo......",
	],
	"airship":[
		"......oooooo......","...ooovvvvvvooo...","..ovvwwwwvvvvvvo..",".ovwwvvvvwwvwwvvo.",
		"ovvvvvvvvwwvwwvvvo","ovssssssssssssssvo",".oooooyyoooyyoooo.",
		".....oywooywo.....",".....oooooooo.....",".......obbo.......",".......oooo.......",
	],
}
static var _icons: Dictionary = {}

static func icon(pattern: String) -> Texture2D:
	if pattern==CHARM:pattern="fish"
	if _icons.has(pattern):return _icons[pattern]
	var rows: Array = ART.get(pattern,ART.fish)
	var image := Image.create_empty(20,14,false,Image.FORMAT_RGBA8)
	for y in rows.size():
		var row:=str(rows[y]).replace(" ","")
		for x in mini(row.length(), image.get_width() - 1):
			var paint: Color = PALETTE.get(row.substr(x,1), Color.TRANSPARENT)
			image.set_pixel(x+1,y+1,paint)
	var texture := ImageTexture.create_from_image(image)
	_icons[pattern]=texture
	return texture

static func draw_flight(canvas:CanvasItem, feet:Vector2, pattern:String, phase:float, still:bool) -> void:
	var progress := 0.65 if still else clampf(phase,0.0,1.0)
	var rise := smoothstep(0.0,1.0,progress)
	var kite_at := feet + Vector2(11+34*rise+sin(rise*8.0)*4.0,-11-96*rise)
	var middle := (feet+kite_at)*0.5+Vector2(-5.0,7.0)
	canvas.draw_polyline(PackedVector2Array([feet,middle,kite_at]),Color("f6e5b1"),1.0)
	canvas.draw_texture_rect(icon(pattern), Rect2(kite_at-Vector2(15,17),Vector2(32,22)),false)

static func draw_charm(canvas:CanvasItem, at:Vector2, sway:=0.0, tint:=Color.WHITE) -> void:
	var peg:=at+Vector2(16,4)
	var end:=peg+Vector2(sway,9)
	canvas.draw_rect(Rect2(peg-Vector2(1,1),Vector2(3,2)),Color("73533c")*tint)
	canvas.draw_line(peg,end,Color("af8763")*tint,1.0)
	canvas.draw_texture_rect(icon("fish"),Rect2(end-Vector2(13,0),Vector2(26,18)),false,tint)
