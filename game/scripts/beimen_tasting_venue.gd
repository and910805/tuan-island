extends RefCounted

const Event := preload("res://scripts/beimen_tasting.gd")
const Salt := preload("res://scripts/salt_pan.gd")
const PREFIX := "beimen_tasting:"
const REACH := 3.2
const SHOW_MINUTE := 1050
const TASTING_PACK := "beimen_tasting_pack"
const TASTING_PACK_NAME := "北門鹹甜試吃包"
const ALBUM_KEY := "own_beimen_tasting_cards"
const HOST_POINT := PREFIX + "host"
const HOST_KEY := "beimen_tasting_host"
const LABELS := {"flag": "鹹甜交換桌路標", "craft": "北門試吃桌", "exchange": "北門交換長桌"}
const OPEN_SITES := {"flag": Vector2i(46, 26), "craft": Vector2i(45, 18), "exchange": Vector2i(39, 35)}
const SHELTER_SITES := {"flag": Vector2i(46, 26), "craft": Vector2i(45, 18), "exchange": Vector2i(43, 18)}

static func sites(now: float) -> Dictionary:
	var phase: String = Event.calendar(now).phase
	if phase == "open" and not Salt.raining(now):
		return OPEN_SITES
	if phase in ["open", "replay"]:
		return SHELTER_SITES
	return {}

static func points(snapshot: Dictionary) -> Dictionary:
	if snapshot.get("region_id") != Salt.REGION:
		return {}
	var view: Dictionary = snapshot.get(Event.VIEW_KEY, {})
	if not view.get("available", false):
		return {}
	var result := {}
	var locations := sites(float(snapshot.get("time", 0.0)))
	for site: String in locations:
		result[PREFIX + site] = Vector2(locations[site]) + Vector2(0.5, 0.5)
	var host: Dictionary = snapshot.get(HOST_KEY, {})
	if host.get("position") is Vector2:
		result[HOST_POINT] = host.position
	return result

static func worker_away(snapshot: Dictionary) -> bool:
	return snapshot.get(HOST_KEY, {}).get("name", "") == "阿曬"
