extends RefCounted

const Market := preload("res://scripts/xinshe_market.gd")
const Fair := preload("res://scripts/xinshe_flower_market.gd")
const PREFIX := "xinshe_fair:"
const BASKET := Vector2i(41, 33)
const REACH := 3.2

static func cell_for(site: String) -> Vector2i:
	if site == "basket":
		return BASKET
	return Market.SITES.get(site, Vector2i(-1, -1))

static func active(snapshot: Dictionary) -> bool:
	return snapshot.get("region_id", "") == Market.REGION and snapshot.get(Fair.VIEW_KEY, {}).get("phase", "") in ["open", "replay"]

static func points(snapshot: Dictionary) -> Dictionary:
	return {PREFIX + "basket": BASKET} if active(snapshot) else {}
