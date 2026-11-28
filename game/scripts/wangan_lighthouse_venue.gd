extends RefCounted

const Event := preload("res://scripts/wangan_lighthouse.gd")
const PREFIX := "wangan_lighthouse:"
const PUBLIC_KEY := "wangan_lighthouse_public"
const ALBUM_KEY := "own_lighthouse_memory_cards"
const REACH := 3.2
const NONE := Vector2i(-1, -1)
const TITLES := {"lamp0": "沙灣舊燈", "lamp1": "棧道潮燈", "lamp2": "岬角引航燈", "dock": "守夜集合處"}
const CANDIDATES := {
	"lamp0": [Vector2i(46, 55), Vector2i(47, 55), Vector2i(48, 55)],
	"lamp1": [Vector2i(52, 54), Vector2i(53, 54), Vector2i(54, 55)],
	"lamp2": [Vector2i(53, 56), Vector2i(53, 55), Vector2i(51, 57)],
	"dock": [Vector2i(49, 58), Vector2i(50, 58), Vector2i(49, 57)],
}

static func safe_cells(snapshot: Dictionary) -> Dictionary:
	var cells := {}
	for site: String in CANDIDATES:
		for cell: Vector2i in CANDIDATES[site]:
			var key := "%d,%d" % [cell.x, cell.y]
			if snapshot.get("objects", {}).has(key) or snapshot.get("crops", {}).has(key) or snapshot.get("roofs", {}).has(key) or snapshot.get("forest", {}).has(key):
				continue
			cells[site] = cell
			break
	return cells

static func cell_for(snapshot: Dictionary, site: String) -> Vector2i:
	return safe_cells(snapshot).get(site, NONE)

static func route_target(snapshot: Dictionary) -> Dictionary:
	var safe := safe_cells(snapshot)
	var own: Dictionary = snapshot.get(Event.VIEW_KEY, {})
	if own.get("phase") in ["open", "replay"]:
		var checked: Array = own.get("points", [])
		for index in range(3):
			var site := "lamp%d" % index
			if (index >= checked.size() or not checked[index]) and safe.has(site):
				return {"cell": safe[site], "name": TITLES[site]}
	return {"cell": safe.dock, "name": TITLES.dock} if safe.has("dock") else {}

static func points(snapshot: Dictionary) -> Dictionary:
	if snapshot.get("region_id", "home") != "home" or not snapshot.get("picnic", false):
		return {}
	var own: Dictionary = snapshot.get(Event.VIEW_KEY, {})
	var live: Dictionary = snapshot.get(PUBLIC_KEY, {})
	var phase: String = own.get("phase", "")
	if phase not in ["open", "replay"] and not live.get("launched", false) and not own.get("can_remember", false):
		return {}
	var out := {}
	var cells := safe_cells(snapshot)
	for site: String in cells:
		if site != "dock" and phase not in ["open", "replay"]:
			continue
		out[PREFIX + site] = Vector2(cells[site]) + Vector2(0.5, 0.5)
	return out
