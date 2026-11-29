extends RefCounted

## Keep the districts that existed at the file format being exercised.
## These sets stay fixed when additional districts are added to the game.
const VERSION_2_TO_4 := ["lanyang"]
const VERSION_5 := VERSION_2_TO_4 + ["jinguashi"]
const VERSION_6_TO_8 := VERSION_5 + ["mine_1", "mine_2", "mine_3", "mine_4", "mine_5"]

static func retain_regions(save: Dictionary, regions: Array) -> void:
	for region in save.regions.keys():
		if region not in regions:
			save.regions.erase(region)
