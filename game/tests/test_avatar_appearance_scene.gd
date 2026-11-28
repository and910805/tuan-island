extends "res://tests/test_spring_garden_scene.gd"
## Native title and wardrobe journey. Every UI choice uses real mouse input.

const Avatar := World.AVATAR
const Art := preload("res://scripts/character_sprite_art.gd")

func click(control: Control) -> bool:
	if not check(is_instance_valid(control) and control.is_visible_in_tree(), "Visible control"):
		return false
	var position := control.get_global_rect().get_center()
	check(root.get_visible_rect().has_point(position), "Mouse target fits the window")
	var motion:=InputEventMouseMotion.new()
	motion.position=position
	motion.global_position=position
	root.push_input(motion)
	for pressed: bool in [true,false]:
		var input := InputEventMouseButton.new()
		input.position=position
		input.global_position=position
		input.button_index=MOUSE_BUTTON_LEFT
		input.pressed=pressed
		root.push_input(input)
	await settle()
	return true

func option(name: String) -> Button:
	return app.modal.find_child(name,true,false) as Button if is_instance_valid(app.modal) else null

func save_visible() -> bool:
	var scroll := app.modal.find_child("ModalScroll",true,false) as Control
	return check(scroll.get_global_rect().encloses(option("AvatarSave").get_global_rect()),"Save stays visible without scrolling")

func check_art() -> void:
	var art := Art.new()
	if not check(art.setup(),"Load the game's direction atlas"):return
	var original := art.atlas.get_image()
	check(art.customizable_atlas(Avatar.normalized({}))==art.atlas,"Legacy sprites retain their atlas")
	for field: String in Avatar.KEYS:
		var look := Avatar.normalized({})
		look[field]=1
		var changed := art.customizable_atlas(look).get_image()
		for row in 4:
			var player := Rect2i(0,row*48,144,48)
			var residents := Rect2i(144,row*48,144,48)
			check(original.get_region(player).get_data()!=changed.get_region(player).get_data(),"%s changes player direction %d" % [field,row])
			check(original.get_region(residents).get_data()==changed.get_region(residents).get_data(),"%s preserves resident direction %d" % [field,row])

func run() -> void:
	create_timer(85.0).timeout.connect(func():check(false,"Native test watchdog");finish())
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if output.is_empty():output=ProjectSettings.globalize_path("res://../work/verification-current/avatar-appearance/gallery")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","Use the Windows renderer"):finish();return
	check_art()
	for size: Vector2i in [Vector2i(1024,640),Vector2i(1280,800)]:
		root.size=size
		size_tag="%dx%d" % [size.x,size.y]
		await travel_and_change()
	finish()

func travel_and_change() -> void:
	var stem := OS.get_environment("TEMP").path_join("avatar-native-%d-%s" % [OS.get_process_id(),size_tag])
	path=stem+".json"
	app=preload("res://main.tscn").instantiate()
	app.village_art_preview=true
	app.settings_path=stem+".cfg"
	root.add_child(app)
	app.sound.preferred_text_scale=3 if root.size.x<1280 else 1
	app._apply_font_scale_tree()
	await settle()
	var title := app.find_child("TitleAvatar",true,false) as Button
	if not await click(title):return
	var field := app.modal.find_child("AvatarName",true,false) as LineEdit
	if not await click(field):return
	field.text="島民阿芽"
	for id: String in ["Avatar_skin_1","Avatar_hair_2","Avatar_shirt_1","Avatar_pants_2"]:
		if not check(option(id)!=null,"Title modal has "+id) or not await click(option(id)):return
	var look := {"skin":1,"hair":2,"shirt":1,"pants":2}
	check(root.get_visible_rect().encloses(app.modal.get_global_rect()),"Creation panel fits")
	await capture("01-create")
	if not save_visible():return
	if not await click(option("AvatarSave")):return
	check(app.avatar_draft()==look,"Title saves the displayed choices")
	check(app.name_input.text=="島民阿芽" and app.avatar_draft_name()=="島民阿芽","Title and saved draft show the new name")
	if not check(app.session.host(0,app.name_input.text,path)==OK,"Create isolated island"):return
	await settle()
	world=app.session.world
	player_id=app.session.profile.token
	if not check(world.state.players.has(player_id),"Enter island as the established player"):return
	check(world.state.players[player_id].get(Avatar.FIELD,{})==look,"Island applies appearance at entry")
	check(world.state.players[player_id].name=="島民阿芽","Island uses the name entered in creation")
	if app.WanganUI.card_open(app):await key(KEY_E)
	if is_instance_valid(app.modal):await key(KEY_ESCAPE)
	var person: Dictionary = world.state.players[player_id]
	var original_inventory: Dictionary = person.inventory.duplicate(true)
	var player_cell := Vector2i(Vector2(person.x,person.y).floor())
	var site := Vector2i.ZERO
	for d: Vector2i in OFFSETS:
		if world.can_stand(Vector2(player_cell+d)+HALF):
			site=player_cell+d
			break
	if not check(site!=Vector2i.ZERO,"There is a nearby empty tile"):return
	world.state.objects[World.key(site)]={"type":World.RESIDENT_GOALS.WARDROBE_KIND,"owner":player_id,"items":{}}
	refresh()
	await settle()
	await key(KEY_E)
	if not await click(option("WardrobeAvatar")):return
	if not await click(option("Avatar_shirt_2")):return
	check(root.get_visible_rect().encloses(app.modal.get_global_rect()),"Wardrobe panel fits")
	await capture("02-wardrobe")
	if not save_visible():return
	var wardrobe_key:=World.key(site)
	var wardrobe:Dictionary=world.state.objects[wardrobe_key]
	world.state.objects.erase(wardrobe_key)
	if not await click(option("AvatarSave")):return
	check(is_instance_valid(app.modal) and option("Avatar_shirt_2").button_pressed,"Refused change leaves the choice available for retry")
	check(world.state.players[player_id].get(Avatar.FIELD,{})==look,"Refused change leaves saved appearance alone")
	world.state.objects[wardrobe_key]=wardrobe
	if not await click(option("AvatarSave")):return
	look.shirt=2
	check(world.state.players[player_id].get(Avatar.FIELD,{})==look,"Wardrobe updates the established appearance")
	check(world.state.players[player_id].inventory==original_inventory,"The change is free")
	check(app.session.snapshot.players[app.session.own_id].get(Avatar.FIELD,{})==look,"Changed appearance reaches the main world view")
	await capture("03-on-island")
	app.session.shutdown()
	app.queue_free()
	await settle()
	var reopened := World.new()
	check(reopened.load_world(path) and reopened.state.players[player_id].get(Avatar.FIELD,{})==look,"Choice survives reopening the island")
	for suffix: String in [".json",".json.bak",".json.writer-lock",".cfg","-avatar.cfg"]:
		if FileAccess.file_exists(stem+suffix):DirAccess.remove_absolute(stem+suffix)
	app=null

func finish() -> void:
	if finished:return
	finished=true
	if is_instance_valid(app):app.session.shutdown()
	print("AVATAR_APPEARANCE_SCENE checks=%d failures=%d" % [checks,failures])
	quit(1 if failures>0 else 0)
