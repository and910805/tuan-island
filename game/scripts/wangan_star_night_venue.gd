extends RefCounted

const Weather = preload("res://scripts/weather.gd")
const Event = preload("res://scripts/wangan_star_night.gd")
const POINT := "wangan_star_night"
const NONE := Vector2i(-1, -1)
const REACH := 3.2
const LOOKOUT := [Vector2i(48, 56), Vector2i(47, 57), Vector2i(48, 57)]
const SHELTER := [Vector2i(48, 55), Vector2i(49, 55), Vector2i(50, 55)]
const PALETTE := {
	"o": Color("38263b"), "b": Color("603e35"), "c": Color("b67d52"),
	"p": Color("f2d5a3"), "s": Color("263c62"), "a": Color("51798c"), "g": Color("ffe082"),
}
const CHART := [
	"................",
	"..ooo......ooo..",
	".ocbboooooobco..",
	".obpssssssspbo..",
	".obsaasgasssbo..",
	".obsssgggsssbo..",
	".obssasgasssbo..",
	".obagssaasssbo..",
	".obgggssssgsbo..",
	".obsgsaasgggbo..",
	".obsssssssgsbo..",
	".obpsssassspbo..",
	".ocbboooooobco..",
	"..ooo......ooo..",
	"................",
	"................",
]
static var _chart_texture: ImageTexture

static func raining(snapshot: Dictionary) -> bool:
	var day := int(Weather.day_index(float(snapshot.get("time", 0.0))))
	if day % Event.YEAR_DAYS < Event.OPEN_FIRST:
		day += Event.OPEN_FIRST - day % Event.YEAR_DAYS
	# The island's weekly forecast and 56-day year repeat at the same offset.
	# Give the south-coast event an occasional local shower of its own.
	var coastal_shower := day % Event.YEAR_DAYS == Event.OPEN_FIRST and floori(float(day) / Event.YEAR_DAYS) % 3 == 1
	return coastal_shower or Weather.rains(day, "home")

static func indoors(snapshot: Dictionary) -> bool:
	return raining(snapshot) or Event.calendar(snapshot.get("time", 0.0)).phase == "replay"

static func cell_for(snapshot: Dictionary) -> Vector2i:
	var candidates: Array = SHELTER + LOOKOUT if indoors(snapshot) else LOOKOUT + SHELTER
	for cell: Vector2i in candidates:
		var key := "%d,%d" % [cell.x, cell.y]
		var occupied := false
		for layer: String in ["objects", "crops", "forest", "roofs"]:
			if snapshot.get(layer, {}).has(key):
				occupied = true
				break
		if not occupied:
			return cell
	return NONE

static func route_target(snapshot: Dictionary) -> Dictionary:
	var cell := cell_for(snapshot)
	if cell == NONE:
		return {}
	return {"cell": cell, "name": "南岸觀星棚" if indoors(snapshot) else "南岸觀景台"}

static func points(snapshot: Dictionary) -> Dictionary:
	if snapshot.get("region_id", "home") != "home" or not snapshot.get("picnic", false):
		return {}
	var phase: String = Event.calendar(snapshot.get("time", 0.0)).phase
	if phase not in ["open", "replay"] and not snapshot.get(Event.VIEW_KEY, {}).get("can_claim", false):
		return {}
	var cell := cell_for(snapshot)
	if cell == NONE:
		return {}
	return {POINT: Vector2(cell) + Vector2(0.5, 0.5)}

static func chart_texture() -> Texture2D:
	if _chart_texture == null:
		var art := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
		for y in CHART.size():
			for x in 16:
				var pixel: String = CHART[y][x]
				if PALETTE.has(pixel):
					art.set_pixel(x, y, PALETTE[pixel])
		_chart_texture = ImageTexture.create_from_image(art)
	return _chart_texture
