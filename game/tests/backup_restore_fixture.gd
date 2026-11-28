extends SceneTree
## Builds an isolated authenticated island using the same roster and world rules as the game.
const World=preload("res://scripts/world.gd")
const Roster=preload("res://scripts/world_membership.gd")

func _initialize()->void:
	var settings:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var roster:=Roster.new()
	if not roster.initialize(settings.members,"備份測試島",settings.founder,"創島人","archive-original-character"):
		quit(1);return
	var normal:=roster.rotate(settings.founder)
	if not normal.ok or not roster.admit(settings.successor,"新島主",normal.code):
		quit(1);return
	var successor:String=roster.read(settings.successor).character
	if not roster.transfer_owner(settings.founder,Roster.management_id(successor)):
		quit(1);return
	var visitor_invite:=roster.rotate(settings.successor,3600,true)
	if not visitor_invite.ok or not roster.admit(settings.visitor,"訪客",visitor_invite.code):
		quit(1);return
	var visitor:String=roster.read(settings.visitor).character
	if not roster.revoke(settings.successor):
		quit(1);return
	var world:=World.new()
	world.save_path=settings.world
	var founder:String=roster.read(settings.founder).character
	var chars:=[founder,successor,visitor]
	for index in chars.size():
		world.add_player(chars[index],["創島人","新島主","訪客"][index])
		world.state.players[chars[index]].coins=[271,431,153][index]
	world.state.players[founder].inventory.wood=100
	world.state.players[founder].inventory.stone=50
	world.state.players[founder].inventory.wheat=3
	world.state.objects["40,40"]={"type":"private_chest","owner":founder,"items":{"wood":7}}
	for command in [["build",Vector2i(38,33),"stove"],["cook",Vector2i(38,33),"bread"],
			["hoe",Vector2i(37,34),""],["seed",Vector2i(37,34),"radish"]]:
		var result:=world.act(founder,command[0]+"-backup",command[0],command[1],command[2])
		if not result.ok:
			printerr("Backup fixture action ",command[0],": ",result.message)
			quit(1);return
	if not world.save():
		quit(1);return
	print("AUTHENTICATED_BACKUP_FIXTURE_OK")
	quit()
