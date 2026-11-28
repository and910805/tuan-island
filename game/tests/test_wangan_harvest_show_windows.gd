extends "res://tests/test_festival_calendar_scene.gd"
## Native route from the calendar to a submitted display. Dates and sample goods are seeded.
const Show = preload("res://scripts/wangan_harvest_show.gd")
const Music = preload("res://scripts/scene_music.gd")

func click_exhibit_button(id: String) -> bool:
	var target := button(id)
	if not check(target != null and not target.disabled and target.is_visible_in_tree(), "Available control " + id): return false
	var scroll := app.modal.find_child("ModalScroll", true, false) as Control
	if not check(scroll != null and scroll.get_global_rect().grow(1.0).encloses(target.get_global_rect()), "Control fits without scrolling " + id): return false
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = target.get_global_rect().get_center()
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event)
	await settle()
	return true

func exercise_show(index: int) -> void:
	set_time(Show.OPEN_FIRST + index * Show.YEAR_DAYS + index, 600.0)
	var inventory: Dictionary = world.state.players[player_id].inventory
	inventory.radish = 3
	inventory.wheat = 2
	inventory.strawberry_jam = 1
	var picks := ["radish", "wheat", "strawberry_jam"]
	if index == 0:
		for item: String in ["lettuce", "pumpkin", "ginger"]:
			inventory[item] = 1
			picks.append(item)
	var before := inventory.duplicate(true)
	refresh()
	if index == 0:
		await close_all()
		var shortcut := app.hud.get_node_or_null("FestivalTodayButton") as Button
		if not check(shortcut != null and shortcut.is_visible_in_tree(), "Festival day shortcut is visible"): return
		await mouse_click(shortcut)
		if not check(CalendarUI.is_open(app) and selected_id() == Show.KEY, "Shortcut opens the autumn show"): return
	elif not await open_calendar(): return
	if str(app.modal.get_meta("fc_sel")) != Show.KEY:
		if not await press("CalendarTab2"): return
		if not await press("CalendarRow_" + Show.KEY): return
	await shot("01-calendar")
	if not await press("CalendarRoute"): return
	if not check(is_instance_valid(app.map_view) and app.map_view.festival_pin == Show.CELL, "Calendar points to the actual display table"): return
	await shot("02-route")
	await close_all()
	if not await walk_to(Show.CELL + Vector2i.DOWN): return
	await shot("03-plaza")
	await key(KEY_E)
	if not check(is_instance_valid(app.modal), "Interact with the display table"): return
	var early_ceremony := button("HarvestCeremonyEnter")
	check(early_ceremony == null or early_ceremony.disabled, "The show stays optional and unavailable before dusk or during replay")
	for item: String in picks:
		if not await click_exhibit_button("HarvestPick_" + item): return
	await shot("04-display")
	if not await click_exhibit_button("HarvestSubmit"): return
	refresh()
	await settle()
	var result: Dictionary = app.session.snapshot.get(Show.VIEW_KEY, {})
	if not check(bool(result.get("arranged", false)) and int(result.get("score", 0)) == picks.size(), "Each category receives a recorded assessment"): return
	var entries: Array = app.session.snapshot.get(Show.EXHIBIT_KEY, {}).get("entries", [])
	check(entries == [picks] if index == 0 else entries.is_empty(), "The map receives the complete official assortment and no replay goods")
	var record: Dictionary = world.state[Show.KEY].players[player_id]
	check(record.official == (index == 0), "Regular exhibition and catch-up entry are correctly distinguished")
	check(world.state.players[player_id].inventory == before, "The display keeps all goods in the backpack")
	check(root.get_visible_rect().encloses(app.modal.get_global_rect()), "Result window fits")
	await shot("05-assessment")
	if index == 0:
		if not await click_exhibit_button("HarvestPublicBrowse"): return
		var author := ctl("HarvestPublicAuthor") as Label
		var exhibit := ctl("HarvestPublicGoods") as Control
		check(author != null and author.text == "小糰", "Public card shows the game's nickname")
		check(exhibit != null and exhibit.find_children("*", "TextureRect", true, false).size() == 6, "Public card shows all the exhibited goods")
		check(ctl("HarvestAlbumFromShow") == null, "Public viewing has no private album shortcut")
		await shot("17-public-exhibit")
		if not await click_exhibit_button("HarvestPublicBack"): return
		var neighbor := "exhibit-preview-neighbor"
		world.add_player(neighbor, "測試農友")
		var shared_record: Dictionary = world.state[Show.KEY]
		check(bool(Show.apply(shared_record, neighbor, "arrange", float(world.state.time), "carrot,pumpkin").get("ok")), "Seed a second exhibit for the paging scenario")
		refresh()
		await settle()
		if not await click_exhibit_button("HarvestPublicBrowse"): return
		var first_author := (ctl("HarvestPublicAuthor") as Label).text
		if not await click_exhibit_button("HarvestPublicNext"): return
		var next_author := (ctl("HarvestPublicAuthor") as Label).text
		check(first_author != next_author and first_author in ["小糰", "測試農友"] and next_author in ["小糰", "測試農友"], "Next exhibit shows the other player")
		if not await click_exhibit_button("HarvestPublicBack"): return
		shared_record.players.erase(neighbor)
		shared_record.memories.erase(neighbor)
		world.state.players.erase(neighbor)
		world.active_tokens.erase(neighbor)
		refresh()
		await settle()
		if not await click_exhibit_button("HarvestAlbumFromShow"): return
		if not check_album_card(1, 6): return
		if not await click_exhibit_button("HarvestAlbumBack"): return
		check(button("HarvestAlbumFromShow") != null, "The result shortcut returns to the exhibition, not the journal")
	else:
		check(button("HarvestPublicBrowse") == null, "Replay does not reveal the player's nickname or exhibit")
	await close_all()
	if not await walk_to(Show.CELL + Vector2i(1, 1)): return
	await shot("06-plaza-after-submission")

func exercise_ceremony(index: int) -> void:
	var year := index + 1
	set_time(Show.OPEN_FIRST + index * Show.YEAR_DAYS, Show.CEREMONY_MINUTE)
	app.sound.reduced_motion = index == 1
	app.view.reduced_motion = index == 1
	refresh()
	if not await walk_to(Show.CELL + Vector2i.DOWN): return
	var before: Dictionary = world.state.get(Show.KEY, {}).duplicate(true)
	var bag: Dictionary = world.state.players[player_id].inventory.duplicate(true)
	var has_entered := bool(app.session.snapshot.get(Show.VIEW_KEY, {}).get("arranged", false))
	if not check(has_entered == (index == 0), "Second-year spectator has not registered or submitted exhibit goods"): return
	if not check(not is_instance_valid(app.modal), "The evening never opens the ceremony by itself"): return
	await key(KEY_E)
	if not await click_exhibit_button("HarvestCeremonyEnter"): return
	var plaque := ctl("HarvestCeremonyPlaque")
	if not check(plaque != null, "Plaque control exists immediately after choosing to watch"): return
	check((float(plaque.progress) == 1.0) == (index == 1), "Reduced motion reveals immediately and standard mode animates")
	await create_timer(1.15).timeout
	await settle()
	if not check(ctl("HarvestCeremonyPlaque") != null, "The plaque is present in the local ceremony"): return
	var theme := str(Show.program(year).title)
	var title := ctl("HarvestCeremonyTitle") as Label
	check(title != null and title.text == theme, "Ceremony displays the year's theme")
	check(title != null and absf(title.get_global_rect().get_center().y - plaque.get_global_rect().position.y - 51.0) < 1.0, "Theme lettering stays centered on the plaque")
	check(float(plaque.progress) == 1.0 and app.sound.cue_kind == "harvest_plaque", "Revealed plaque plays its sound cue")
	check(root.get_visible_rect().encloses(app.modal.get_global_rect()), "Ceremony window fits the viewport")
	await shot("07-ceremony")
	if not await click_exhibit_button("HarvestCeremonyBack"): return
	check(ctl("HarvestCeremonyPlaque") == null, "Return dismisses the ceremony")
	if index == 0:
		if not await click_exhibit_button("HarvestCeremonyEnter"): return
		if not await click_exhibit_button("HarvestCeremonySkip"): return
		check(float(ctl("HarvestCeremonyPlaque").progress) == 1.0, "Skip reveals the same static plaque before playback finishes")
		if not await click_exhibit_button("HarvestCeremonyBack"): return
	check(world.state.get(Show.KEY, {}) == before and world.state.players[player_id].inventory == bag, "Watching or returning never changes results or the backpack")
	await close_all()

func exercise_host() -> void:
	var host_key := World.WANGAN_HARVEST_HOST_POINT
	var moving := Vector2.INF
	for offset in range(25):
		set_time(Show.OPEN_FIRST, Show.CEREMONY_MINUTE + float(offset))
		refresh()
		if bool(app.session.snapshot.get(host_key, {}).get("walking", false)):
			moving = World.wangan_harvest_host_position(app.session.snapshot)
			break
	if not check(moving.is_finite(), "Mao Shu walks into the live evening venue"): return
	await shot("11-host-patrol")
	set_time(Show.OPEN_FIRST, Show.CLOSE_MINUTE - 5.0)
	refresh()
	var attending := World.wangan_harvest_host_position(app.session.snapshot)
	if not check(attending.is_finite() and attending.distance_to(Vector2(Show.CELL) + Vector2(0.5, 0.5)) < 3.0, "Mao Shu ends at the exhibit table"): return
	if not await walk_to(Show.CELL + Vector2i.DOWN): return
	await shot("12-host-at-table")
	if not await walk_to(Vector2i(attending.floor())): return
	if not check(app.view.interaction_focus() == host_key, "On-screen interaction actually targets Mao Shu"): return
	var record: Dictionary = world.state[Show.KEY].duplicate(true)
	await key(KEY_E)
	if not check(is_instance_valid(app.modal) and app.modal.get_meta("harvest_from_host", false), "Talking to Mao Shu opens his exhibit conversation"): return
	check(button("HarvestCeremonyEnter") != null and world.state[Show.KEY] == record, "The host offers the existing show and does not change any exhibit record")
	var scroll := ctl("ModalScroll") as Control
	var card := button("HarvestAlbumFromShow")
	check(scroll != null and card != null and scroll.get_global_rect().grow(1.0).encloses(card.get_global_rect()), "The host's results and album shortcut fit without scrolling")
	await shot("13-host-conversation")
	await close_all()
	set_time(Show.OPEN_FIRST, Show.CLOSE_MINUTE)
	refresh()
	check(not app.session.snapshot.has(host_key), "Mao Shu leaves when the festival closes")

func exercise_resident_exhibits(index: int) -> void:
	if index == 1:
		set_time(Show.OPEN_FIRST + Show.YEAR_DAYS, 510.0)
		refresh()
		var arrivals: Array = app.session.snapshot.get(World.WANGAN_HARVEST_RESIDENTS_KEY, [])
		check(arrivals.size() == 2 and arrivals[0].get("guest", {}).get("walking", false) and not arrivals[1].has("guest"), "Chacha starts walking before Alei arrives")
		await settle()
		await shot("18-guest-arrival")
	set_time(Show.OPEN_FIRST + index * Show.YEAR_DAYS, 600.0)
	refresh()
	var rows: Array = app.session.snapshot.get(World.WANGAN_HARVEST_RESIDENTS_KEY, [])
	if not check(rows.size() == 2 and rows.all(func(row): return row.has("x")), "Two decorated tables open before any player submits"): return
	var expected_names := ["小栗", "米露"] if index == 0 else ["茶茶", "阿蕾"]
	check(rows.map(func(row): return str(row.name)) == expected_names, "Resident exhibit year shows %s and %s" % expected_names)
	var records: Dictionary = world.state.get(Show.KEY, {}).duplicate(true)
	var bag: Dictionary = world.state.players[player_id].inventory.duplicate(true)
	for row: Dictionary in rows:
		var site := Vector2i(int(row.x), int(row.y))
		if not await walk_to(site + Vector2i.UP): return
		if app.view.interaction_focus() != str(row.id):
			if not await walk_to(site): return
		if not check(app.view.interaction_focus() == str(row.id), "On-screen focus recognizes %s's exhibit" % row.name): return
		await shot("14-resident-table-%s" % str(row.id).get_slice(":",1))
		await key(KEY_E)
		var heading := ctl("HarvestResidentTitle") as Label
		var goods := ctl("HarvestResidentGoods") as Control
		if not check(heading != null and heading.text == str(row.title) and goods != null, "Reading the table shows the resident's exhibit title"): return
		var icons := goods.find_children("*", "TextureRect", true, false)
		check(icons.size() == row.items.size() and icons.all(func(icon): return icon.texture != null), "All listed dishes have visible game art")
		var portrait := ctl("HarvestResidentPortrait") as TextureRect
		var speaker := ctl("HarvestResidentSpeaker") as Label
		var line := ctl("HarvestResidentLine") as Label
		check(portrait != null and portrait.texture != null and portrait.is_visible_in_tree() and portrait.size.x >= 56.0 and portrait.size.y >= 56.0, "%s's table shows a visible pixel portrait" % row.name)
		check(speaker != null and speaker.text == str(row.name) and heading.text != speaker.text, "Speaker name and table title are separate")
		check(line != null and line.text == "「%s」" % row.line and not line.text.contains(str(row.name)), "Dialogue line is separate from the speaker name")
		check(portrait != null and speaker != null and portrait.get_global_rect().end.x <= speaker.get_global_rect().position.x + 1.0, "Portrait sits beside the speaker hierarchy")
		check(speaker != null and heading.get_global_rect().position.y >= speaker.get_global_rect().end.y - 1.0, "Title reads below the speaker name")
		check(line != null and line.get_global_rect().position.y >= goods.get_global_rect().end.y - 1.0, "Dialogue reads below the exhibited goods")
		check(root.get_visible_rect().encloses(app.modal.get_global_rect()), "Resident card fits the window")
		await shot("15-resident-details-%s" % str(row.id).get_slice(":",1))
		await close_all()
		if index == 1:
			if not check(row.has("guest") and not row.guest.walking, "The visitor is at their display"): return
			var arrival_id := "harvest_guest:" + str(row.id).get_slice(":",1)
			if not await walk_to(Vector2i(floori(row.guest.x), floori(row.guest.y))): return
			if not check(app.view.interaction_focus() == arrival_id and app.view.harvest_guest_poses.has(arrival_id), "Visible visitor responds directly to E"): return
			await shot("19-guest-at-table-%s" % str(row.id).get_slice(":",1))
			await key(KEY_E)
			check(ctl("HarvestResidentTitle") != null, "Talking to the visitor opens their own table")
			await close_all()
	check(world.state.get(Show.KEY, {}) == records and world.state.players[player_id].inventory == bag, "Browsing resident exhibits leaves all game data alone")
	if index != 0: return
	var originals := {}
	for site: Vector2i in World.WANGAN_HARVEST_RESIDENT_SITES[0]:
		var site_key := World.key(site)
		originals[site_key] = world.state.objects.get(site_key)
		world.state.objects[site_key] = {"type":"chest", "owner":player_id, "items":{}}
	var inventory: Dictionary = world.state.players[player_id].inventory
	inventory.radish = 1
	refresh()
	if await walk_to(Show.CELL):
		await key(KEY_E)
		await click_exhibit_button("HarvestPick_radish")
		if await click_exhibit_button("HarvestResidentBrowse"):
			check(ctl("HarvestResidentExhibits") != null, "Old-save blocked tents remain browsable from the exhibit area")
			await shot("16-resident-fallback")
			if await click_exhibit_button("HarvestResidentBack"):
				check(app.modal.get_meta("harvest_picks") == PackedStringArray(["radish"]), "Returning preserves the player's unfinished exhibit selection")
	await close_all()
	for site_key: String in originals:
		if originals[site_key] == null: world.state.objects.erase(site_key)
		else: world.state.objects[site_key] = originals[site_key]
	if bag.has("radish"): inventory.radish = bag.radish
	else: inventory.erase("radish")
	refresh()

func await_track(mixer: Music, track: String) -> bool:
	var deadline := Time.get_ticks_msec() + 4800
	while mixer.scene_id != track and Time.get_ticks_msec() < deadline:
		await process_frame
	return check(mixer.scene_id == track and mixer.current.playing, "Music begins playing: " + track)

func regular_music() -> String:
	var snapshot: Dictionary = app.session.snapshot
	var resident: Dictionary = snapshot.players[app.session.own_id]
	var local := Music.local_track(snapshot, "home", resident)
	return Music.track_for("home", float(snapshot.time)) if local.is_empty() else local

func exercise_music() -> void:
	var mixer: Music = app.sound.music
	set_time(Show.OPEN_FIRST, 600.0)
	var distant := Show.CELL + Vector2i(-8, 0)
	if not await walk_to(distant): return
	var base_music := regular_music()
	if not await await_track(mixer, base_music): return
	await create_timer(Music.FADE_SECONDS + 0.15).timeout
	if not await walk_to(Show.CELL + Vector2i.DOWN): return
	check(mixer.scene_id == base_music and mixer.pending_track == Music.HARVEST_SHOW_TRACK, "A brief visit starts a dwell instead of restarting music")
	if not await await_track(mixer, Music.HARVEST_SHOW_TRACK): return
	check(mixer.current.stream.loop and mixer.outgoing.playing, "The festival loops and initially overlaps the prior track for a crossfade")
	await create_timer(Music.FADE_SECONDS + 0.15).timeout
	check(not mixer.outgoing.playing and mixer.blend == 1.0, "The old track retires after fading")
	if not await walk_to(distant): return
	if not await await_track(mixer, base_music): return
	if not await walk_to(Show.CELL + Vector2i.DOWN): return
	if not await await_track(mixer, Music.HARVEST_SHOW_TRACK): return
	set_time(Show.OPEN_FIRST, Show.CLOSE_MINUTE)
	refresh()
	var after_hours := regular_music()
	check(after_hours != Music.HARVEST_SHOW_TRACK and mixer.pending_track == after_hours, "Closing while still at the table queues the normal music")
	if not await await_track(mixer, after_hours): return
	await create_timer(Music.FADE_SECONDS + 0.15).timeout
	check(not mixer.outgoing.playing and mixer.blend == 1.0, "No festival voice remains after closing")

func check_album_card(year: int, item_count: int) -> bool:
	var label := ctl("HarvestAlbumYear") as Label
	var goods := ctl("HarvestAlbumGoods") as Control
	if not check(label != null and label.text.contains(str(year)) and goods != null, "Album displays year %d and its goods" % year): return false
	var icons := goods.find_children("*", "TextureRect", true, false)
	var used := icons.filter(func(icon): return icon.texture != null)
	for child: Node in goods.find_children("HarvestAlbumSlotName_*", "Label", true, false):
		var caption := child as Label
		if not caption.is_visible_in_tree(): continue
		var width := caption.get_theme_font("font").get_string_size(caption.text, HORIZONTAL_ALIGNMENT_LEFT, -1, caption.get_theme_font_size("font_size")).x
		check(caption.size.x + 1.0 >= width, "Exhibit name stays on one line: " + caption.text)
	return check(used.size() == item_count and root.get_visible_rect().encloses(app.modal.get_global_rect()), "Year %d shows %d crop icons in a fitting card" % [year, item_count])

func open_harvest_album() -> bool:
	await close_all()
	await key(KEY_J)
	var bookmark := button("HarvestAlbumLink")
	if not check(bookmark != null, "The resident journal has a harvest album bookmark"): return false
	var scroll := ctl("ModalScroll") as ScrollContainer
	if scroll != null:
		scroll.ensure_control_visible(bookmark)
		await settle()
	return await click_exhibit_button("HarvestAlbumLink")

func exercise_album(index: int) -> void:
	if not await open_harvest_album(): return
	if not check_album_card(index + 1, 6 if index == 0 else 3): return
	await shot("08-album-latest")
	if index == 1:
		if not await click_exhibit_button("HarvestAlbumPrevious"): return
		if not check_album_card(1, 6): return
		await shot("09-album-previous")
		if not await click_exhibit_button("HarvestAlbumNext"): return
		if not check_album_card(2, 3): return
	if not await click_exhibit_button("HarvestAlbumBack"): return
	check(button("HarvestAlbumLink") != null, "Returning reopens the islander journal")
	if index == 1:
		var log: Array = world.state[Show.KEY].memories[player_id].log
		var first_card: Dictionary = log[0]
		log[0] = {"year": first_card.year, "score": first_card.score}
		refresh()
		if not await open_harvest_album(): return
		if not await click_exhibit_button("HarvestAlbumPrevious"): return
		if not check_album_card(1, 0): return
		await shot("10-album-legacy")
		log[0] = first_card
	await close_all()

func origin_position(region: String, at: Vector2i) -> void:
	var resident: Dictionary = world.state.players[player_id]
	resident.region = region
	resident.x = at.x + 0.5
	resident.y = at.y + 0.5
	resident.travel_book.visited[region] = true
	refresh()

func exercise_origin_notices() -> void:
	var day := Show.OPEN_FIRST + Show.YEAR_DAYS
	world.state.chapter_one.shipped = true
	world.state.chapter_one.watered = true
	var tea := World.TEA_CERAMICS.FRESH.duplicate(true)
	tea.intro = true
	world.state.tea_ceramics.players[player_id] = tea
	set_time(day, 600.0)
	origin_position("maokong", World.TEA_CERAMICS.TEA_NPC)
	check(app.session.snapshot.get(World.WANGAN_HARVEST_AWAY_KEY, false), "Maokong sees the guest away")
	await shot("20-tea-absence-map")
	await key(KEY_E)
	if not check(ctl("TeaHarvestAway") != null and ctl("TeaResidentPortrait") == null, "Maokong uses a notice in place of Chacha's portrait"): return
	await shot("21-tea-garden-note")
	if not await click_exhibit_button("TeaDiscuss"): return
	check(world.state.tea_ceramics.players[player_id].tea_discussed, "The packaging introduction works through the notice")
	set_time(day, Show.CLOSE_MINUTE)
	refresh()
	await settle()
	check(ctl("TeaHarvestAway") == null and ctl("TeaResidentPortrait") != null, "Chacha returns at 20:00 even while the page is open")
	await close_all()

	tea.potter = true
	tea.reused = true
	tea.reuse_count = 1
	tea.potter_story = true
	tea.trials = {"jar":true,"fiber":true}
	tea.comparison_complete = true
	world.state.tea_ceramics.players[player_id] = tea
	var flower := World.FLOWER_NURSERY.FRESH.duplicate(true)
	flower.letter = true
	world.state.flower_nursery.players[player_id] = flower
	root.size = Vector2i(1024, 640)
	size_tag = "1024x640"
	app.sound.preferred_text_scale = 3
	app._apply_font_scale_tree()
	await settle()
	set_time(day, 600.0)
	origin_position(World.FLOWER_NURSERY.REGION, World.FLOWER_NURSERY.FARMER)
	check(app.session.snapshot.get(World.WANGAN_HARVEST_AWAY_KEY, false), "Tianwei sees the guest away")
	await shot("22-flower-absence-map")
	await key(KEY_E)
	if not check(ctl("FlowerHarvestAway") != null and ctl("FlowerPortrait") == null, "Tianwei displays the pickup notice instead of Alei's portrait"): return
	await shot("23-flower-pickup-note")
	if not await click_exhibit_button("FlowerIntro"): return
	check(world.state.flower_nursery.players[player_id].intro and int(world.state.players[player_id].inventory.get("bluebell_seed",0)) == int(World.FLOWER_NURSERY.STARTER.bluebell_seed), "The first-time flower seed pickup remains available")
	set_time(day, Show.CLOSE_MINUTE)
	refresh()
	await settle()
	check(ctl("FlowerHarvestAway") == null and ctl("FlowerPortrait") != null, "Alei returns at closing")
	await close_all()

func run() -> void:
	create_timer(95.0).timeout.connect(func(): check(false, "Harvest show watchdog"); finish())
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			output = arg.trim_prefix("--capture-dir=")
	if output.is_empty():
		output = ProjectSettings.globalize_path("res://../work/verification-current/wangan-harvest-show/native")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name() != "headless", "Native Windows renderer"):
		finish()
		return
	var temp := OS.get_environment("TEMP")
	path = temp.path_join("harvest-show-%d.json" % OS.get_process_id())
	settings = temp.path_join("harvest-show-%d.cfg" % OS.get_process_id())
	app = preload("res://main.tscn").instantiate()
	app.village_art_preview = true
	app.settings_path = settings
	root.add_child(app)
	app.set_process(false)
	app.session.set_physics_process(false)
	if not check(app.session.host(0, "小糰", path) == OK, "Start isolated native save"):
		finish()
		return
	world = app.session.world
	player_id = app.session.profile.token
	world.state.picnic = true
	world.state.board = true
	var start := world.safe_arrival(Vector2(Festival.BOARD) + Vector2(0.5, 1.5), player_id)
	world.state.players[player_id].x = start.x
	world.state.players[player_id].y = start.y
	app.playing = true
	refresh()
	await settle()
	if app.WanganUI.card_open(app): await key(KEY_E)
	var sizes := [Vector2i(1024, 640), Vector2i(1280, 800)]
	for index in sizes.size():
		root.size = sizes[index]
		size_tag = "%dx%d" % [root.size.x, root.size.y]
		app.sound.preferred_text_scale = 3 if index == 0 else 1
		app._apply_font_scale_tree()
		await settle()
		await exercise_resident_exhibits(index)
		if index == 1:
			await exercise_ceremony(index)
		await exercise_show(index)
		if index == 0:
			await exercise_ceremony(index)
			await exercise_host()
			await exercise_music()
		await exercise_album(index)
	await exercise_origin_notices()
	finish()
