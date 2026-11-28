extends SceneTree
## 屏東車城・海口聽風夜的主場景（headless）測試。
## Run: Godot --headless --path game --script res://tests/test_haikou_wind_scene.gd
##
## PRESET (disclosed fixtures): isolated host save in user://; picnic/board/chapter_one flags + the salt letter gate
##   (SaltFixture.seed_salt_access) so the Donggang->Haikou bus route is open; the player is written into Donggang at its
##   bus gate; the world clock is written directly (year 1 / year 2, 冬 2 日 10:00); the player is moved next to each site
##   by writing x/y (walking is covered by test_haikou_route.gd). The third station is built by a second simulated actor
##   (Rules.apply with another token on world.state) because only one real client exists in this scene.
## REAL: Donggang station UI (TravelUI.open_toward -> TravelDepart) travels to Haikou; app._interact() opens every site from
##   the real interaction points; read/spot/material/hang/sit/stand go through the real panel buttons -> Session.perform ->
##   World rules; wrong picks show the forgiving hint; medley play/skip/replay/reduced motion; panels measured at
##   1024x640 (reduced motion, 125% text) and 1280x800.
const World = preload("res://scripts/world.gd")
const Rules = preload("res://scripts/haikou_wind_night.gd")
const UI = preload("res://scripts/haikou_wind_ui.gd")
const TravelUI = preload("res://scripts/travel_ui.gd")
const Score = preload("res://scripts/scene_music.gd")
const SaltFixture = preload("res://tests/test_dongshi_harbor_session.gd")

var checks := 0
var failures := 0
var app
var world
var pid := ""
var path := ""
var settings := ""
var finished := false

func ok(value: bool, text: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		push_error("FAIL " + text)
		print("FAIL " + text)
	return value

func _initialize() -> void:
	call_deferred("run")

func finish() -> void:
	if finished:
		return
	finished = true
	for suffix in ["", ".bak", ".tmp", ".bak.staged"]:
		if path != "" and FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	if settings != "" and FileAccess.file_exists(settings):
		DirAccess.remove_absolute(settings)
	var code := 0 if failures == 0 and checks > 0 else 1
	print("HAIKOU_SCENE checks=%d exit=%d" % [checks, code])
	quit(code)

# ------------------------------------------------------------------ helpers --

func frames(n: int = 2) -> void:
	for i in n:
		await process_frame

func stamp(year: int, day: int, minute: float) -> float:
	return float((year - 1) * 56 * 1440 + day * 1440) + minute

func person() -> Dictionary:
	return world.state.players[pid]

func refresh() -> void:
	app.session._send_snapshot(1)
	await frames()

func clock(year: int, day: int, minute: float) -> void:
	world.state.time = stamp(year, day, minute)
	await refresh()

func pub() -> Dictionary:
	return app.session.snapshot.get(Rules.PUBLIC_KEY, {})

func own() -> Dictionary:
	return app.session.snapshot.get(Rules.VIEW_KEY, {})

func node(id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_instance_valid(app.modal) else null

func shown(id: String) -> bool:
	var c := node(id)
	return c != null and c.is_visible_in_tree()

func tap(id: String) -> bool:
	await create_timer(0.14).timeout
	var b := node(id) as Button
	if not ok(b != null and b.is_visible_in_tree() and not b.disabled, "button %s is visible and enabled" % id):
		return false
	b.pressed.emit()
	await frames()
	await refresh()
	return true

func result_text() -> String:
	var l := node("HaikouResult") as Label
	return l.text if l != null and l.visible else ""

func close() -> void:
	if is_instance_valid(app.modal):
		app._close_modal()
	await frames()

func stand_near(cell: Vector2i) -> void:
	var p := person()
	p.x = float(cell.x) + 1.5
	p.y = float(cell.y) + 0.5
	await refresh()

func go(site: String) -> bool:
	if is_instance_valid(app.modal):
		app._close_modal()
	await stand_near(Rules.SITE_CELLS[site])
	app._interact()
	await frames(3)
	if not ok(UI.is_open(app), "E opens the %s panel" % site):
		return false
	ok(str(app.modal.get_meta(UI.SITE_META, "")) == site, "the opened panel is the %s site" % site)
	return true

func go_seat(key: String) -> bool:
	if is_instance_valid(app.modal):
		app._close_modal()
	var cell: Vector2i = Rules.SEATS[key]
	var p := person()
	p.x = float(cell.x) + 0.5
	p.y = float(cell.y) + 0.5
	await refresh()
	app._interact()
	await frames(3)
	if not ok(UI.is_open(app) and str(app.modal.get_meta(UI.SITE_META, "")) == "seat", "E opens the seat panel at %s" % key):
		return false
	return true

func fit(label: String) -> void:
	await frames(3)
	var view := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var rect: Rect2 = app.modal.get_global_rect()
	ok(view.encloses(rect.grow(-0.5)), "%s modal fits the %s window (%s in %s)" % [label, str(view.size), str(rect), str(view)])
	var outer := app.modal.find_child("ModalScroll", true, false) as Control
	var content := app.modal.find_child("ModalContent", true, false) as Control
	if outer != null and content != null:
		ok(content.get_combined_minimum_size().y <= outer.size.y + 2.0, "%s needs no scrolling (content %.0f in %.0f)" % [label, content.get_combined_minimum_size().y, outer.size.y])
	for b in app.modal.find_children("Haikou*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree():
			ok(rect.grow(1.0).encloses(button.get_global_rect()), "%s button %s is inside the panel" % [label, button.name])

func travel_to_haikou() -> bool:
	if is_instance_valid(app.modal):
		app._close_modal()
	var p := person()
	p.region = "donggang"
	for stop in ["home", "meinong", "donggang"]:
		p.travel_book.visited[stop] = true
	var gate: Vector2i = preload("res://scripts/transit.gd").points("donggang")["bus"].cell
	p.x = float(gate.x) + 0.5
	p.y = float(gate.y) + 0.5
	world.switch_region("donggang")
	await refresh()
	if not ok(str(app.session.snapshot.get("region_id", "")) == "donggang", "the view shows Donggang before the ride"):
		return false
	TravelUI.open_toward(app, Rules.REGION)
	await frames(3)
	if not ok(is_instance_valid(app.modal) and app.modal.has_meta("travel_body"), "the Donggang station UI opens"):
		return false
	if not await tap("SelectRoute_" + Rules.REGION):
		return false
	if not await tap("TravelDepart"):
		return false
	await refresh()
	if not ok(world.player_region(pid) == Rules.REGION, "the real bus ride carries the actor to Haikou (now %s)" % world.player_region(pid)):
		return false
	world.switch_region(Rules.REGION)
	await refresh()
	await close()
	return ok(str(app.session.snapshot.get("region_id", "")) == Rules.REGION, "the view shows the Haikou region")

func second_actor_builds(site: String, year: int, material: String) -> void:
	var record: Dictionary = world.state.get(Rules.KEY, {})
	var t: float = float(world.state.time)
	var steps: Array = [["read", ""], ["spot", Rules.correct_spot(year, site)], ["material", material]]
	var phrase: Array = Rules.phrase(year, site)
	for slot in Rules.SLOTS:
		steps.append(["hang", "%d:%s" % [slot, phrase[slot]]])
	for step: Array in steps:
		var res: Dictionary = Rules.apply(record, "second-actor", step[0], site, step[1], t)
		if res.ok:
			record = res.state
	world.state[Rules.KEY] = record
	await refresh()

# --------------------------------------------------------------------- flow --

func build_station(site: String, year: int, material: String) -> bool:
	if not await go(site):
		return false
	ok(shown("HaikouRead") and not shown("HaikouSpots"), "%s starts with the flag only" % site)
	if not await tap("HaikouRead"):
		return false
	ok(bool(pub().sites[site].read) and result_text() != "", "reading the flag is recorded and answered (%s)" % result_text())
	ok(shown("HaikouFlagIcon") and (node("HaikouWind") as Label).text.contains("風"), "wind readout is shown")
	var good: String = Rules.correct_spot(year, site)
	var bad := "open" if good == "lee" else "lee"
	if not await tap("HaikouSpot_" + bad):
		return false
	ok(result_text() != "" and str(pub().sites[site].spot) == "", "wrong spot -> inline hint and nothing recorded (%s)" % result_text())
	if not await tap("HaikouSpot_" + good):
		return false
	ok(str(pub().sites[site].spot) == good, "right spot recorded")
	await fit("%s spot page" % site)
	if not await tap("HaikouMat_shell" if material != "shell" else "HaikouMat_wood"):
		return false
	if not await tap("HaikouMat_" + material):
		return false
	ok(str(pub().sites[site].material) == material, "material choice recorded (and switchable before hanging)")
	await fit("%s build page" % site)
	var phrase: Array = Rules.phrase(year, site)
	for slot in Rules.SLOTS:
		if slot == 0:
			var wrong := "short" if phrase[0] != "short" else "long"
			if not await tap("HaikouLen_" + wrong):
				return false
			ok(result_text() != "" and (pub().sites[site].hung as Array).is_empty(), "wrong length -> pitch hint, nothing hung (%s)" % result_text())
		if not await tap("HaikouLen_" + str(phrase[slot])):
			return false
	ok(bool(pub().sites[site].done), "%s station is done" % site)
	ok(not shown("HaikouLens"), "done station hides the length buttons")
	await close()
	return true

func medley_checks(reduced: bool) -> bool:
	if not await go("guide"):
		return false
	if not await tap("HaikouMedley"):
		return false
	ok(str(app.modal.get_meta(UI.SITE_META, "")) == "medley" and UI.medley_state(app) == "playing", "the medley plays after pressing 聽合奏")
	for i in 3:
		ok(shown("HaikouMedleyText%d" % i), "medley lists station %d" % i)
	if reduced:
		for i in 3:
			ok(node("HaikouMedleyRow%d" % i).modulate.a >= 0.99, "reduced motion: static final frame, row %d fully shown" % i)
	await fit("medley")
	if not await tap("HaikouMedleySkip"):
		return false
	ok(UI.medley_state(app) == "ended", "skip ends the medley")
	if not await tap("HaikouMedleyReplay"):
		return false
	ok(UI.medley_state(app) == "playing", "replay restarts it (audio still plays under reduced motion=%s)" % str(reduced))
	await create_timer(Rules.MEDLEY_PHRASE_SECONDS * 3.0 + 0.8).timeout
	ok(UI.medley_state(app) == "ended", "the medley ends by itself")
	if not await tap("HaikouMedleyBack"):
		return false
	ok(str(app.modal.get_meta(UI.SITE_META, "")) == "guide", "back from the medley returns to the guide")
	await close()
	return true

func play(year: int, reduced: bool) -> bool:
	# daily (before the festival)
	await clock(year, 10, 600.0)
	ok(str(pub().get("phase", "")) != "open", "day 10 is not festival time")
	ok(Score.local_track(app.session.snapshot, Rules.REGION, person()) == Rules.TRACK_DAILY, "the daily region uses the daily track")
	if not await go("north"):
		return false
	ok(shown("HaikouRead") and not shown("HaikouSpots"), "daily station only reads the flag")
	if not await tap("HaikouRead"):
		return false
	ok(result_text() != "", "daily read answers with the wind (%s)" % result_text())
	await fit("daily station")
	await close()
	# festival day
	await clock(year, Rules.OPEN_FIRST, 600.0)
	ok(str(pub().get("phase", "")) == "open" and int(pub().get("year", 0)) == year, "year %d open day (%s)" % [year, str(pub().get("phase"))])
	ok(Score.local_track(app.session.snapshot, Rules.REGION, person()) == Rules.TRACK_FESTIVAL, "the open day uses the festival track")
	if not await go("guide"):
		return false
	var first: Control = app.modal.find_children("Haikou*", "Button", true, false)[0]
	ok(first.name.begins_with("Haikou"), "first focusable button is Haikou*")
	ok(shown("HaikouMedley") and shown("HaikouSource") and shown("HaikouStory") and shown("HaikouNote"), "guide offers medley, source, story and note")
	ok((node("HaikouTheme") as Label).text.contains(str(pub().theme_name)), "guide names this year's theme")
	await fit("guide")
	var story := node("HaikouStory") as Button
	if UI.story_available():
		if not await tap("HaikouStory"):
			return false
		ok(node("HaikouWindStory") != null, "the story opens")
		if not await tap("HaikouWindStoryBack"):
			return false
		ok(UI.is_open(app) and str(app.modal.get_meta(UI.SITE_META)) == "guide", "story back returns to the guide")
	else:
		ok(story.disabled, "story disabled while the script is missing")
	await close()
	# stations: me builds north + mid; a second actor builds south
	if not await build_station("north", year, "wood"):
		return false
	if not await build_station("mid", year, "shell"):
		return false
	ok(not bool(pub().get("complete", false)), "two stations are not the finale yet")
	await second_actor_builds("south", year, "mixed")
	ok(bool(pub().get("complete", false)) and int(pub().get("done_count", 0)) == 3, "the third (other actor's) station completes the board")
	ok(int(pub().sites.south.helpers) == 1, "the south station shows one helper")
	ok((own().get("memories", []) as Array).has(year), "the contributor's memory is recorded for year %d (%s)" % [year, str(own().get("memories"))])
	if not await go("south"):
		return false
	ok(not shown("HaikouLens") and (node("HaikouSlotLine") as Label).text.contains("3"), "a station built by someone else shows done")
	await close()
	# guide memory list
	if not await go("guide"):
		return false
	var archive := node("HaikouArchive") as Label
	ok(archive != null and archive.visible and archive.text.contains("遊戲年 %d" % year), "guide archive lists this year's arrangement")
	await fit("guide with memory")
	await close()
	# seats
	await clock(year, Rules.OPEN_FIRST, 1100.0)
	ok(bool(pub().get("show", false)), "17:30 turns the evening on")
	if not await go_seat("24,26"):
		return false
	ok(shown("HaikouSit") and not shown("HaikouStand"), "seat panel offers sitting")
	await fit("seat")
	if not await tap("HaikouSit"):
		return false
	ok(str(person().get("master_bench_seat", {}).get("cell", "")) == "24,26", "sit claims the seat in the world")
	ok(shown("HaikouStand") and shown("HaikouMedley"), "seated: stand and medley are offered")
	if not await tap("HaikouStand"):
		return false
	ok(not person().has("master_bench_seat"), "stand clears the seat")
	if not await tap("HaikouSit"):
		return false
	await close()
	app._interact()
	await frames(2)
	await refresh()
	ok(not person().has("master_bench_seat"), "E while seated stands up")
	await close()
	# medley (local) with real timers
	if not await medley_checks(reduced):
		return false
	# replay day / closed
	await clock(year, Rules.REPLAY_FIRST, 700.0)
	ok(str(pub().get("phase", "")) == "replay", "replay day phase")
	if not await go("mid"):
		return false
	ok(not shown("HaikouLens") and not shown("HaikouSpots") and (node("HaikouSlotLine") as Label).text.contains("3"), "a done station on replay day stays done")
	await close()
	await clock(year, Rules.REPLAY_LAST + 3, 700.0)
	ok(str(pub().get("phase", "")) == "closed", "after the festival the phase is closed")
	ok(Score.local_track(app.session.snapshot, Rules.REGION, person()) == Rules.TRACK_DAILY, "closed phase falls back to the daily track")
	if not await go_seat("24,26"):
		return false
	var sit := node("HaikouSit") as Button
	ok(sit != null and sit.disabled, "sit is disabled when the festival is over")
	await close()
	return true

func run() -> void:
	create_timer(250.0).timeout.connect(func():
		ok(false, "scene test watchdog")
		finish())
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	app = load("res://main.tscn").instantiate()
	path = "user://haikou-scene-%d.json" % Time.get_ticks_usec()
	settings = "user://haikou-scene-%d.cfg" % Time.get_ticks_usec()
	app.settings_path = settings
	app.village_art_preview = true
	root.add_child(app)
	await frames()
	app.set_process(false)
	app.session.set_physics_process(false)
	if not ok(app.session.host(0, "聽風旅人", path) == OK, "host an isolated island"):
		finish()
		return
	world = app.session.world
	pid = app.session.profile.token
	world.state.picnic = true
	world.state.board = true
	world.state.chapter_one.shipped = true
	world.state.chapter_one.watered = true
	SaltFixture.seed_salt_access(world, [pid])
	app.playing = true
	app.menu.hide()
	app.hud.show()
	preload("res://scripts/wangan_opening_ui.gd").dismiss(app)
	world.state.time = stamp(1, 10, 600.0)
	var year := 0
	for extent: Vector2i in [Vector2i(1024, 640), Vector2i(1280, 800)]:
		year += 1
		root.size = extent
		app.sound.preferred_text_scale = 3 if extent.x == 1024 else 1
		app._apply_font_scale_tree()
		app.view.reduced_motion = extent.x == 1024
		app.sound.reduced_motion = extent.x == 1024
		await frames()
		world.state.time = stamp(year, 10, 600.0)
		if not await travel_to_haikou():
			break
		if not await play(year, extent.x == 1024):
			break
	finish()
