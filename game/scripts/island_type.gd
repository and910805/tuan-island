extends RefCounted

const SOURCE := preload("res://assets/fonts/NotoSansTC-VF.ttf")

static var body_face:FontVariation
static var heading_face:FontVariation

static func regular() -> FontVariation:
	if body_face==null:body_face=_make_face(520.0,0)
	return body_face

static func heading() -> FontVariation:
	if heading_face==null:heading_face=_make_face(680.0,1)
	return heading_face

static func _make_face(weight:float,tracking:int) -> FontVariation:
	var source:FontFile=SOURCE
	source.hinting=TextServer.HINTING_NORMAL
	var face:=FontVariation.new()
	face.base_font=source
	var weight_axis:=TextServerManager.get_primary_interface().name_to_tag("wght")
	face.variation_opentype={weight_axis:weight}
	face.spacing_glyph=tracking
	return face
