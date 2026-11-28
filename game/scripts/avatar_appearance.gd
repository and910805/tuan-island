extends RefCounted

const FIELD := "appearance"
const SETUP := "avatar_setup"
const WARDROBE := "avatar_wardrobe"
const KEYS := ["skin","hair","shirt","pants"]
const OPTIONS := {
	"skin":["暖麥","蜜棕","深棕"],
	"hair":["草帽","短髮","束髮"],
	"shirt":["原色","苔綠","珊瑚"],
	"pants":["原色","咖棕","炭灰"],
}

static func valid(look: Variant) -> bool:
	if not look is Dictionary or look.size() != KEYS.size():
		return false
	for key: String in KEYS:
		var value: Variant = look.get(key)
		if not (value is int or value is float) or not is_finite(float(value)) or value != floorf(float(value)) or value < 0 or value >= OPTIONS[key].size():
			return false
	return true

static func normalized(raw: Variant) -> Dictionary:
	var look := {"skin":0,"hair":0,"shirt":0,"pants":0}
	if valid(raw):
		for key: String in KEYS:
			look[key] = int(raw[key])
	return look

static func encode(raw: Dictionary) -> String:
	var look := normalized(raw)
	return "%d,%d,%d,%d" % [look.skin,look.hair,look.shirt,look.pants]

static func decode(text: String) -> Dictionary:
	var parts := text.split(",")
	if parts.size() != KEYS.size():
		return {}
	var look := {}
	for i in parts.size():
		var option := parts[i]
		if option not in ["0","1","2"]:
			return {}
		look[KEYS[i]] = option.to_int()
	return look

static func clean_name(raw: String) -> String:
	var name := raw.strip_edges()
	for i in name.length():
		var code := name.unicode_at(i)
		var hidden_control := code == 0x061c or (code >= 0x200b and code <= 0x200f) or (code >= 0x2028 and code <= 0x202e) or (code >= 0x2060 and code <= 0x206f)
		if code < 32 or (code >= 127 and code < 160) or hidden_control or name[i] in ["[","]","{","}"]:
			return "島民"
	return "島民" if name.is_empty() else name.left(12)
