extends "res://tests/test_identity_entry_ui.gd"
## Uses the game's real room screen with a fixture response from the directory.
class DirectoryProbe extends "res://scripts/identity_entry.gd":
	var records: Array = []
	func request(route: String, _body: Dictionary, _bearer := "") -> Dictionary:
		return {"worlds": records} if route == "/v1/worlds" else {}

const LONG_NAME := "望安渡口每天檢查海邊風鈴也帶木板回來的島民"
var output := ""
var size_tag := ""
var baseline := false

func settle() -> void:
	for _index in 7: await process_frame

func capture(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.get_size() == root.size and image.save_png(output.path_join(size_tag + "_" + tag + ".png")) == OK, "Save native screenshot " + tag)

func click(node: Control) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = node.get_global_rect().get_center()
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event)
	await settle()

func row_labels(row: Node) -> String:
	var names := PackedStringArray()
	for child in row.find_children("*", "Label", true, false):
		names.append((child as Label).text)
	return " ".join(names)

func show_listed_room(entry: DirectoryProbe) -> void:
	entry.show_world_tab(false)
	await entry.load_worlds()
	await settle()
	entry.entry_scroll.scroll_vertical = 0
	await settle()
	var postcard := entry.world_cards.get_child(0).get_child(0) as Button
	await click(postcard)

func exercise(entry: DirectoryProbe, room: Dictionary) -> void:
	entry.records = [room]
	await show_listed_room(entry)
	check(entry.chosen_world.get("world_id") == room.world_id, "Clicking a postcard opens its detail")
	if baseline:
		await capture("00-before")
		return
	var roster := entry.world_detail.find_child("WorldRoster", true, false) as Control
	check(roster != null, "Complete roster section exists")
	if roster == null: return
	var online_limit := entry.world_detail.find_child("WorldRosterCapacity", true, false) as Label
	check(online_limit != null and online_limit.text.contains("8"), "Room capacity is visible")
	var last := entry.world_detail.find_child("WorldActivity", true, false) as Label
	check(last != null and last.text.contains("活動") and not last.text.contains("UTC"), "Recent activity is legible and explained")
	var expected: Array = room.members
	for index in expected.size():
		var row := roster.find_child("WorldSeat%d" % index, true, false)
		check(row != null, "Visible roster contains member %d" % (index + 1))
		if row == null: continue
		var labels := row_labels(row)
		check(labels.contains(expected[index].name), "Member name appears in full for row %d" % index)
		var expected_role := "島主" if index == 0 else ("管理員" if index == 1 else "成員")
		check(labels.contains(expected_role), "Role is named for row %d" % index)
		check(labels.contains("在線" if expected[index].online else "離線"), "Presence correct for row %d" % index)
		for child in row.find_children("*", "Label", true, false):
			var item := child as Label
			check(item.get_visible_line_count() >= item.get_line_count(), "Name or status fits in its own row")
	var join := entry.world_detail.find_child("JoinSelectedWorld", true, false) as Button
	check(join != null and not join.disabled, "Existing member can join a full roster with online slots left")
	var detail := entry.world_detail.get_child(0) as Control
	entry.entry_scroll.ensure_control_visible(roster.find_child("WorldSeat0", true, false) as Control)
	await settle()
	check(entry.entry_scroll.get_global_rect().intersects(roster.get_global_rect()), "Roster appears in the visible scroll area")
	check(entry.entry_scroll.get_global_rect().grow(1.0).encloses(roster.get_global_rect()), "All eight member rows are visible together")
	check(entry.entry_scroll.get_global_rect().grow(1.0).encloses(Rect2(Vector2(detail.global_position.x, entry.entry_scroll.global_position.y), Vector2(detail.size.x, 1))), "Room detail fits horizontally")
	await capture("01-roster")
	if join != null:
		entry.entry_scroll.ensure_control_visible(join)
		await settle()
		check(entry.entry_scroll.get_global_rect().grow(1.0).encloses(join.get_global_rect()), "Join button can be reached")
		await capture("02-enter")
	var present := room.duplicate(true)
	present.online = 8
	for member: Dictionary in present.members: member.online = true
	entry.show_world(present, "")
	await settle()
	join = entry.world_detail.find_child("JoinSelectedWorld", true, false) as Button
	check(join != null and join.disabled, "Eight online players disable Join")
	present.status = "offline"
	entry.show_world(present, "")
	await settle()
	var row := entry.world_detail.find_child("WorldSeat0", true, false)
	join = entry.world_detail.find_child("JoinSelectedWorld", true, false) as Button
	check(row != null and row_labels(row).contains("離線") and join != null and join.disabled, "Stale presence does not show an online owner or permit joining")
	var invitation := room.duplicate(true)
	invitation.members = room.members.slice(0, 1)
	invitation.members_count = 1
	invitation.online = 1
	invitation.role = "guest"
	invitation.last_activity = 0
	entry.show_world(invitation, "fixture")
	await settle()
	roster = entry.world_detail.find_child("WorldRoster", true, false)
	var vacancy := entry.world_detail.find_child("WorldRosterCapacity", true, false) as Label
	last = entry.world_detail.find_child("WorldActivity", true, false) as Label
	check(roster != null and roster.get_child_count() == 1, "Invitation preview shows the actual people rather than fake slots")
	check(vacancy != null and vacancy.text.contains("7 個名額"), "Invitation preview shows the remaining membership places")
	check(last != null and last.text.contains("受邀") and last.text.contains("尚無活動紀錄"), "Invitation preview describes current role and missing activity")

func run() -> void:
	create_timer(80.0).timeout.connect(func(): check(false, "Native world roster watchdog"); quit(1))
	for arg in OS.get_cmdline_user_args():
		if arg == "--baseline": baseline = true
		if arg.begins_with("--capture-dir="): output = arg.trim_prefix("--capture-dir=")
	if output.is_empty(): output = ProjectSettings.globalize_path("res://../work/verification-current/world-roster-eight/native")
	DirAccess.make_dir_recursive_absolute(output)
	check(DisplayServer.get_name() != "headless", "Native renderer")
	var app := Main.new()
	app.village_art_preview = true
	root.add_child(app)
	var entry := DirectoryProbe.new()
	app.identity_entry = entry
	app.menu.add_child(entry)
	entry.setup(app)
	app._open_identity()
	entry.login_page.hide()
	entry.world_page.show()
	entry.token = "roster-fixture"
	entry.greeting.text = "小糰，歡迎回來"
	var names := ["小糰", "米露", "漁人阿珠", "北門阿榆", "星禾", "橘小川", "灣邊阿凱", LONG_NAME]
	var members: Array[Dictionary] = []
	for index in names.size():
		members.append({"name": names[index], "role": "owner" if index == 0 else ("admin" if index == 1 else "member"), "online": index < 3})
	var card := {"world_id":"roster-fixture","name":"澎湖・望安","status":"online","protocol":Session.PROTOCOL,
		"mode":"生活","online":3,"capacity":8,"members_count":8,"role":"owner","members":members,
		"last_activity":floori(Time.get_unix_time_from_system()) - 300}
	var screens := [Vector2i(1024,640), Vector2i(1280,800)]
	for index in screens.size():
		root.size = screens[index]
		size_tag = "%dx%d" % [root.size.x, root.size.y]
		app.sound.preferred_text_scale = 3 if index == 0 else 1
		app._apply_font_scale_tree()
		await settle()
		await exercise(entry, card)
	app.queue_free()
	await settle()
	print("WORLD_ROSTER_SCENE checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
