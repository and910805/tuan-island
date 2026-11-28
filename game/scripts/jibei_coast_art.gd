extends RefCounted

const Shore = preload("res://scripts/jibei_shore.gd")
const Ground = preload("res://scripts/flower_world_art.gd")
const Tide = preload("res://scripts/wangan_coast.gd")
const Pennant = preload("res://scripts/beach_treasure_art.gd")
const WaterArt:Texture2D=preload("res://assets/life-art/festival-scenes/yilan-race-river.png")
const WeirPath:="res://assets/life-art/festival-scenes/jibei-live-weir.png"
const PropsPath:="res://assets/life-art/festival-scenes/jibei-shore-props.png"
const WeirPoints := [Vector2(21.5,30.7),Vector2(29.3,30.8),Vector2(37.4,30.7)]
const ScatteredProps := {
	Vector2i(15,21):1,Vector2i(21,24):0,Vector2i(29,25):1,Vector2i(35,25):0,
	Vector2i(40,26):1,Vector2i(20,25):1,Vector2i(11,28):0,Vector2i(26,26):0,
}
static var _props:Texture2D
static var _weir:Texture2D

static func ground(canvas:CanvasItem,at:Vector2,p:Vector2i)->void:
	var hash_value:=absi(p.x*13+p.y*43)
	if Shore.pier(p):
		Ground.terrain(canvas,at,10,Color("f0d2a4"))
		return
	if Shore.land(p):
		if Shore.sand(p):
			Ground.terrain(canvas,at,5,Color("ead5a6") if hash_value%4==0 else Color("f5dfb0"))
		elif p.y==25 and p.x<=17:
			Ground.terrain(canvas,at,4,Color("e0ca9d"))
		else:
			Ground.terrain(canvas,at,0 if hash_value%4==0 else 1,Color("bbcb92"))
		return
	var shallow:=false
	for step:Vector2i in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
		if Shore.land(p+step) or Shore.land(p+step*2):
			shallow=true
			break
	var sample:=Rect2(16+(hash_value%18)*32,146+(hash_value%2)*32,32,32)
	var tint:=Color("9bdcd0") if shallow else Color("6ca9b9")
	canvas.draw_texture_rect_region(WaterArt,Rect2(at,Vector2(32,32)),sample,tint)
	if shallow and hash_value%4==0:
		canvas.draw_line(at+Vector2(4,18),at+Vector2(13+hash_value%8,18),Color("cbf1cd60"),1.0)

static func draw_prop(canvas:CanvasItem,at:Vector2,index:int,extent:=32)->void:
	if _props==null and ResourceLoader.exists(PropsPath):_props=load(PropsPath) as Texture2D
	if _props==null:return
	var frame:=Rect2((index%2)*48,(index>>1)*48,48,48)
	canvas.draw_texture_rect_region(_props,Rect2(at+Vector2((32.0-extent)/2.0,30.0-extent),Vector2(extent,extent)),frame)

static func draw_weir(canvas:CanvasItem,at:Vector2,now:float,elapsed:float,reduced:bool,index:int)->void:
	if _weir==null and ResourceLoader.exists(WeirPath):_weir=load(WeirPath) as Texture2D
	if _weir==null:return
	var level:=Tide.tide_height(now)
	var size:=Vector2(120.0,80.0)*(1.0-0.045*index)
	var rect:=Rect2(at,size)
	canvas.draw_texture_rect(_weir,rect,false,Color.WHITE.lerp(Color("7499a4aa"),level*0.72))
	for n in 5:
		var offset:=0.0 if reduced else sin(elapsed*(0.8+n*0.07)+n*1.8)
		var point:=at+Vector2(14.0+n*18.0,37.0+n%2*16.0).round()
		var alpha:=0.12+level*0.23+offset*0.05
		canvas.draw_line(point,point+Vector2(11.0+offset*2.0,0),Color(0.81,0.96,0.87,alpha),1.0)

static func draw_flags(canvas:CanvasItem,at:Vector2,elapsed:float,reduced:bool)->void:
	var left:=at+Vector2(3,20)
	var right:=at+Vector2(65,20)
	Pennant.draw_pennant(canvas,left,30,elapsed,reduced,0)
	Pennant.draw_pennant(canvas,right,30,elapsed,reduced,3)
	var colors:=[Color("d58e58"),Color("f1d391"),Color("80b9ad")]
	for x in range(0,63,3):
		var sag:=roundf(sin(float(x)/62.0*PI)*5.0)
		var p:=left+Vector2(x,-25+sag)
		canvas.draw_rect(Rect2(p,Vector2(3,1)),Color("543a31"))
		if x%9!=3:continue
		var wind:=0.0 if reduced else roundf(sin(elapsed*2.4+x)*1.2)
		var color:Color=colors[int(x/9.0)%3]
		canvas.draw_rect(Rect2(p+Vector2(0,1),Vector2(5,2)),color)
		canvas.draw_rect(Rect2(p+Vector2(1,3),Vector2(3,2)),color)
		canvas.draw_rect(Rect2(p+Vector2(2+wind,5),Vector2(2,1)),color)
