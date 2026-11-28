extends "res://scripts/world_view.gd"
## Test-only view: draws one placed furniture kind through the SAME live entry point the
## world uses for its draw pass, on a 128x112 nominal cell (tile top-left at 16,72):
##   object  -> object_sprite()   (placed objects pass)
##   ground  -> ground_tile() / BRAIDED_RUG_ART texture (ground pass draws rugs directly)
##   roof    -> roof_sprite()     (roof pass)
## CANDIDATE: also routes the shared C01 floor / C09 stone_floor to ground and the C05 plain
## "roof" to roof (they previously fell into the object pass). Existing routing is unchanged.

var kind := ""
var probe_object := {"owner": "furniture_probe"}

static func pass_for(id: String) -> String:
	if id in ["xinghe_greenhouse_roof", "greenhouse_roof", "roof"]:
		return "roof"
	if id in [Industry.LEAF_MAT, "spring_pebble_path", Industry.BRAIDED_RUG, "floor", "stone_floor"]:
		return "ground"
	return "object"

func _ready() -> void:
	set_process(false)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	data = {"objects": {}, "players": {}, "time": 0.0, "ground": {}}
	village_art = preload("res://scripts/pixel_build_thumbnail.gd").shared_art()

func _draw() -> void:
	var origin := Vector2(16, 72)
	camera = Vector2(40, 30) * TILE - origin
	match pass_for(kind):
		"roof":
			roof_sprite(origin, 1.0, kind)
		"ground":
			if kind == Industry.LEAF_MAT:
				var tile := draw_cell(origin + Vector2(16, 16))
				data.ground[World.key(tile)] = {"type": kind, Industry.square_part_field(kind): 0, "leaf_mat_shade": "light"}
			if kind == Industry.BRAIDED_RUG:
				draw_texture(BRAIDED_RUG_ART, origin)
			else:
				ground_tile(origin, kind)
		_:
			# Real placed objects always carry their type (square_part()/is_vertical() read it).
			probe_object["type"] = kind
			object_sprite(origin, kind, probe_object)
