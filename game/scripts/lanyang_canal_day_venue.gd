extends RefCounted

const Event := preload("res://scripts/lanyang_canal_day.gd")
const REGION := "lanyang"
const PREFIX := "lanyang_canal_day:"
const NONE := Vector2i(-1,-1)
const REACH := 3.2
const TITLES := {"board":"春圳集合處","gate0":"圳頭閘","gate1":"分水閘","gate2":"田尾閘"}
const CANDIDATES := {
	"board":[Vector2i(32,27),Vector2i(31,27),Vector2i(30,27)],
	"gate0":[Vector2i(32,22),Vector2i(31,22),Vector2i(32,23)],
	"gate1":[Vector2i(32,25),Vector2i(30,25),Vector2i(31,26)],
	"gate2":[Vector2i(32,32),Vector2i(31,32),Vector2i(32,31)],
}
const MODEL := [
	"................",
	"......ooo.......",
	"......oco.......",
	"..oooooooooooo..",
	".occcccccccccco.",
	".ocobobobobocoo.",
	"..ocoobcboccdo..",
	"..ocobbbboccdo..",
	"..ocoaaasoccdo..",
	"..ocoaassoccdo..",
	"..ocossaaoccdo..",
	".ooocccocccoooo.",
	"oobcccccccccbboo",
	".obbssaaaassbbo.",
	"..oooooooooooo..",
	"................",
]
const PALETTE := {
	"o":Color("382d29"),"b":Color("72503b"),"c":Color("c28b56"),"d":Color("8e613b"),
	"a":Color("7cc4c4"),"s":Color("407a89"),
}
static var _model: ImageTexture

static func unlocked(snapshot: Dictionary) -> bool:
	return bool(snapshot.get("lanyang_life",{}).get("repaired",false)) and bool(snapshot.get("history_memory",{}).get("plaque",false))

static func cell_for(snapshot: Dictionary, site: String) -> Vector2i:
	for cell: Vector2i in CANDIDATES.get(site,[]):
		var key := "%d,%d" % [cell.x,cell.y]
		var occupied := false
		for layer: String in ["objects","roofs","crops","forest"]:
			if snapshot.get(layer,{}).has(key):
				occupied = true
				break
		if not occupied:
			return cell
	# The canal is protected. If the bank is fully furnished, operate from
	# its edge within normal reach of the permanent in-channel gate.
	if site.begins_with("gate") and CANDIDATES.has(site):
		return Vector2i(33,CANDIDATES[site][0].y)
	return Vector2i(34,29) if site == "board" else NONE

static func route_target(snapshot: Dictionary) -> Dictionary:
	var own: Dictionary = snapshot.get(Event.VIEW_KEY,{})
	var next := int(own.get("next_gate",3))
	var site := "gate%d" % next if next in range(3) and own.get("phase") in ["open","replay"] else "board"
	return {"cell":cell_for(snapshot,site),"name":TITLES[site]}

static func points(snapshot: Dictionary) -> Dictionary:
	if snapshot.get("region_id") != REGION or not unlocked(snapshot):
		return {}
	var phase: String = Event.calendar(snapshot.get("time",0.0)).phase
	var active := phase in ["open","replay"]
	if not active and not snapshot.get(Event.VIEW_KEY,{}).get("can_claim",false):
		return {}
	var result := {}
	for site: String in CANDIDATES:
		if not active and site != "board":continue
		result[PREFIX+site] = Vector2(cell_for(snapshot,site)) + Vector2(0.5,0.5)
	return result

static func model_icon() -> Texture2D:
	if _model == null:
		var pixels := Image.create_empty(16,16,false,Image.FORMAT_RGBA8)
		for y in MODEL.size():
			for x in MODEL[y].length():
				var pixel: String = MODEL[y][x]
				if PALETTE.has(pixel):
					pixels.set_pixel(x,y,PALETTE[pixel])
		_model = ImageTexture.create_from_image(pixels)
	return _model
