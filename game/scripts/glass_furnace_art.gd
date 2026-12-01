extends RefCounted
## Dedicated 32×48 glass furnace shared by the world, build preview and queue.
const FURNACE:=preload("res://assets/ui-inventory/glass-furnace.png")
const MELT:=Rect2(11,35,11,5)
const IndustryArt=preload("res://scripts/industry_art.gd")

static func texture() -> Texture2D:
	return FURNACE

static func draw(canvas:CanvasItem,at:Vector2,obj:Dictionary,world_time:float,clock:float,still:bool,wide:=false) -> void:
	var art:=texture()
	var scale_factor:=2.0 if wide else 1.0
	var origin:=at+Vector2(0,-16)*scale_factor
	canvas.draw_texture_rect(art,Rect2(origin,art.get_size()*scale_factor),false)
	if not IndustryArt.processing_active(obj,world_time):return
	IndustryArt.draw_processing_heat(canvas,art,origin,MELT,clock,still,scale_factor)
