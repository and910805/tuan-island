extends RefCounted

const SaltPan = preload("res://scripts/salt_pan.gd")

const SHED := SaltPan.SALT_WORKER
const POOLS := [Vector2i(12,17), Vector2i(22,17), Vector2i(32,17)]
const PREFIX := "salt_mirror:"
const REACH := 3.2

static func enough_experience(state:Dictionary, actor:String) -> bool:
	return int(SaltPan.own_record(state,actor).get("raked",0)) > 0

static func points(snapshot:Dictionary) -> Dictionary:
	var mirror:Dictionary = snapshot.get("own_salt_mirror_night",{})
	if snapshot.get("region_id","") != SaltPan.REGION or not mirror.get("joined",false) or mirror.get("model",false):
		return {}
	var out:Dictionary = {}
	for index in POOLS.size():
		out[PREFIX+str(index)] = Vector2(POOLS[index])+Vector2(0.5,0.5)
	return out
