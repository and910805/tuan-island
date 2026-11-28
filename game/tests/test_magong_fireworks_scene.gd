extends SceneTree
## 澎湖・港灣花火夜的主場景（headless）測試。
## Run: Godot --headless --path game --script res://tests/test_magong_fireworks_scene.gd -- --village-art-preview
##
## PRESET (disclosed fixtures): isolated host save in user://; picnic/board/chapter_one flags (the home ferry needs picnic only);
##   the actor is written at the home ferry gate; the world clock is written directly (year 1 / year 2 stamps from the contract);
##   the player is moved onto each interaction cell by writing x/y (walking is covered by test_magong_route.gd).
## REAL: home ferry station UI (TravelUI.open_toward -> SelectRoute_magong -> TravelDepart) travels to 澎湖・馬公港邊;
##   app._interact() opens board / host / rack / watch panels from the real interaction points; colour and watch buttons go through
##   Session.perform -> World rules (lantern colours, watch log, one-time keepsake item); scene_music daily vs festival tracks;
##   show play/skip/replay/static; panels measured at 1024x640 (reduced motion, 125% text) and 1280x800.
const World = preload("res://scripts/world.gd")
const Rules = preload("res://scripts/magong_fireworks.gd")
const UI = preload("res://scripts/magong_fireworks_ui.gd")
const TravelUI = preload("res://scripts/travel_ui.gd")
const Score = preload("res://scripts/scene_music.gd")
const Transit = preload("res://scripts/transit.gd")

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
	print("MAGONG_SCENE checks=%d failures=%d exit=%d" % [checks, failures, code])
	quit(code)

# ------------------------------------------------------------------ helpers --

func frames(n: int = 2) -> void:
	for i in n:
		await process_frame

func stamp(year: int, day: int, minute: int) -> float:
	return float(((year - 1) * 56 + day) * 1440 + minute)

func person() -> Dictionary:
	return world.state.players[pid]

func refresh() -> void:
	app.session._send_snapshot(1)
	await frames()

func clock(year: int, day: int, minute: int) -> void:
	world.state.time = stamp(year, day, minute)
	await refresh()

func pub() -> Dictionary:
	return app.session.snapshot.get(Rules.PUBLIC_KEY, {})

func own() -> Dictionary:
	return app.session.snapshot.get(Rules.VIEW_KEY, {})

func lamps() -> int:
	return int(person().inventory.get(Rules.REWARD, 0))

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
	var l := node("MagongResult") as Label
	return l.text if l != null and l.visible else ""

func close() -> void:
	if is_instance_valid(app.modal):
		app._close_modal()
	await frames()

func stand_on(cell: Vector2i) -> void:
	var p := person()
	p.x = float(cell.x) + 0.5
	p.y = float(cell.y) + 0.5
	await refresh()

func go(point: String, cell: Vector2i, site: String) -> bool:
	if is_instance_valid(app.modal):
		app._close_modal()
	await stand_on(cell)
	app._interact()
	await frames(3)
	if not ok(UI.is_open(app), "E opens the %s panel" % point):
		return false
	ok(str(app.modal.get_meta(UI.SITE_META, "")) == site, "the opened panel is the %s site (%s)" % [site, str(app.modal.get_meta(UI.SITE_META, ""))])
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
	for b in app.modal.find_children("Magong*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree():
			ok(rect.grow(1.0).encloses(button.get_global_rect()), "%s button %s is inside the panel" % [label, button.name])

func travel_to_magong() -> bool:
	if is_instance_valid(app.modal):
		app._close_modal()
	var p := person()
	p.region = "home"
	p.travel_book.visited["home"] = true
	world.switch_region("home")
	var gate: Vector2i = Transit.points("home")["ferry"].cell
	p.x = float(gate.x) + 0.5
	p.y = float(gate.y) + 0.5
	await refresh()
	if not ok(str(app.session.snapshot.get("region_id", "")) == "home", "the view shows the home island before the ferry"):
		return false
	TravelUI.open_toward(app, Rules.REGION)
	await frames(3)
	if not ok(is_instance_valid(app.modal) and app.modal.has_meta("travel_body"), "the home ferry station UI opens"):
		return false
	if not await tap("SelectRoute_" + Rules.REGION):
		return false
	if not await tap("TravelDepart"):
		return false
	await refresh()
	if not ok(world.player_region(pid) == Rules.REGION, "the real ferry carries the actor to 馬公港邊 (now %s)" % world.player_region(pid)):
		return false
	world.switch_region(Rules.REGION)
	await refresh()
	await close()
	return ok(str(app.session.snapshot.get("region_id", "")) == Rules.REGION, "the view shows the magong region")

func track() -> String:
	return Score.local_track(app.session.snapshot, Rules.REGION, person())

# --------------------------------------------------------------------- flow --

func play(year: int, reduced: bool) -> bool:
	# 日常（夏 1 日前）：看板與主持人
	await clock(year, 10, 720)
	ok(str(pub().get("phase", "")) == "upcoming" and int(pub().get("year", 0)) == year, "year %d day 10 is upcoming (%s)" % [year, str(pub().get("phase"))])
	ok(track() == Rules.TRACK_DAILY, "daily region uses the daily track (%s)" % track())
	if not await go("board", Rules.SITE_CELLS.board, "board"):
		return false
	var first: Control = app.modal.find_children("Magong*", "Button", true, false)[0]
	ok(first.name.begins_with("Magong"), "first focusable button is Magong*")
	ok((node("MagongHostName") as Label).text.contains("老船長" if year % 2 == 1 else "小栗"), "board names the year's host (%s)" % (node("MagongHostName") as Label).text)
	ok(shown("MagongSource") and shown("MagongSwatch0") and shown("MagongNights"), "board shows source, palette swatches and nights")
	await fit("board")
	if not await go("host", Rules.HOST_CELL, "board"):
		return false
	ok(app.session.snapshot.has(Rules.PUBLIC_KEY), "host panel is backed by the public view")
	await close()
	# 邀請日與掛燈前
	await clock(year, 16, 959)
	ok(str(pub().get("phase", "")) == "invite" and track() == Rules.TRACK_DAILY, "15:59 is still invite with the daily track")
	if not await go("west", Rules.SITE_CELLS.west, "west"):
		return false
	ok(shown("MagongColor_warm") and (node("MagongColor_warm") as Button).disabled, "colours are disabled before 16:00")
	await close()
	# 準備（掛燈）
	await clock(year, 16, 1020)
	ok(str(pub().get("phase", "")) == "prep" and track() == Rules.TRACK_FESTIVAL, "17:00 is prep with the festival track (%s)" % track())
	if not await go("west", Rules.SITE_CELLS.west, "west"):
		return false
	ok(not (node("MagongColor_warm") as Button).disabled, "colours are enabled during prep")
	await fit("rack prep")
	if not await tap("MagongColor_coral"):
		return false
	ok(str(pub().lanterns.west.color) == "coral" and bool(pub().lanterns.west.lit), "pressing coral lights the west rack on the server (%s)" % str(pub().lanterns.west))
	ok(result_text().contains("珊瑚紅"), "the result message names the colour (%s)" % result_text())
	ok((node("MagongRackLine") as Label).text.contains("珊瑚紅"), "rack line shows the colour")
	if not await tap("MagongColor_ocean"):
		return false
	ok(str(pub().lanterns.west.color) == "ocean", "changing the colour is allowed before 19:00")
	await close()
	if not await go("center", Rules.SITE_CELLS.center, "center"):
		return false
	if not await tap("MagongColor_warm"):
		return false
	ok(str(pub().lanterns.center.color) == "warm" and str(pub().palette[0]) == "ocean", "centre lit warm, palette follows west to east (%s)" % str(pub().palette))
	await close()
	if not await go("board", Rules.SITE_CELLS.board, "board"):
		return false
	ok((node("MagongPaletteLine") as Label).text.contains("海藍") and (node("MagongNights") as Label).text.contains("2"), "board reflects tonight's palette and lit count (%s)" % (node("MagongNights") as Label).text)
	await close()
	# 開演：燈色鎖定，看花火
	await clock(year, 16, 1200)
	ok(str(pub().get("phase", "")) == "show" and track() == Rules.TRACK_FESTIVAL, "20:00 is show with the festival track")
	if not await go("west", Rules.SITE_CELLS.west, "west"):
		return false
	ok((node("MagongColor_coral") as Button).disabled and (node("MagongRackHint") as Label).text.contains("開演"), "colours lock during the show with a reason (%s)" % (node("MagongRackHint") as Label).text)
	await close()
	var lamps_before := lamps()
	if not await go("watch", Rules.WATCH_SPOTS.pier, "watch"):
		return false
	ok(str(app.modal.get_meta(UI.SPOT_META, "")) == "pier", "the pier watch point opens the pier spot")
	await fit("watch idle")
	if not await tap("MagongWatch"):
		return false
	ok(bool(own().get("watched_this_year", false)), "the watch is logged in the player's own view")
	ok(lamps() == lamps_before + (1 if lamps_before == 0 else 0), "the first watch gives the harbour lamp exactly once (%d -> %d)" % [lamps_before, lamps()])
	ok(shown("MagongShowView"), "the show view opens")
	var view := node("MagongShowView") as UI.ShowView
	if reduced:
		ok(not view.playing and view.static_frame and UI.show_state(app) == "ended", "reduced motion: static night frame")
	else:
		ok(view.playing and not view.static_frame, "the show animates")
		await fit("show playing")
		if not await tap("MagongShowSkip"):
			return false
		ok(UI.show_state(app) == "ended", "skip ends the show")
	await fit("show ended")
	if not await tap("MagongShowReplay"):
		return false
	ok(UI.show_state(app) == ("ended" if reduced else "playing"), "replay restarts the show (reduced=%s)" % str(reduced))
	if not reduced:
		await create_timer(Rules.SHOW_SECONDS + 0.8).timeout
		ok(UI.show_state(app) == "ended", "the show ends by itself")
	if not await tap("MagongShowBack"):
		return false
	ok(UI.show_state(app) == "idle" and shown("MagongWatch"), "back returns to the watch panel")
	# 同年再看一次：伺服器婉拒但仍可播放，不會再給第二盞
	var count := lamps()
	if not await tap("MagongWatch"):
		return false
	ok(UI.show_state(app) != "idle" and lamps() == count, "a duplicate watch still plays and gives no second lamp (%d)" % lamps())
	ok(result_text() != "", "the duplicate watch answers softly (%s)" % result_text())
	await close()
	# 散場
	await clock(year, 16, 1350)
	ok(str(pub().get("phase", "")) == "interval" and track() == Rules.TRACK_DAILY, "22:30 is interval with the daily track")
	if not await go("watch", Rules.WATCH_SPOTS.east, "watch"):
		return false
	ok((node("MagongWatch") as Button).disabled, "watching is disabled after the show")
	await close()
	await clock(year, 18, 720)
	ok(str(pub().get("phase", "")) == "closed" and track() == Rules.TRACK_DAILY, "day 18 is closed with the daily track")
	return true

func run() -> void:
	create_timer(250.0).timeout.connect(func():
		ok(false, "scene test watchdog")
		finish())
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	app = load("res://main.tscn").instantiate()
	path = "user://magong-scene-%d.json" % Time.get_ticks_usec()
	settings = "user://magong-scene-%d.cfg" % Time.get_ticks_usec()
	app.settings_path = settings
	app.village_art_preview = true
	root.add_child(app)
	await frames()
	app.set_process(false)
	app.session.set_physics_process(false)
	if not ok(app.session.host(0, "花火旅人", path) == OK, "host an isolated island"):
		finish()
		return
	world = app.session.world
	pid = app.session.profile.token
	world.state.picnic = true
	world.state.board = true
	world.state.chapter_one.shipped = true
	world.state.chapter_one.watered = true
	app.playing = true
	app.menu.hide()
	app.hud.show()
	preload("res://scripts/wangan_opening_ui.gd").dismiss(app)
	world.state.time = stamp(1, 10, 720)
	var year := 0
	for extent: Vector2i in [Vector2i(1024, 640), Vector2i(1280, 800)]:
		year += 1
		root.size = extent
		app.sound.preferred_text_scale = 3 if extent.x == 1024 else 1
		app._apply_font_scale_tree()
		app.view.reduced_motion = extent.x == 1024
		app.sound.reduced_motion = extent.x == 1024
		await frames()
		world.state.time = stamp(year, 10, 720)
		if year > 1:
			world.state.players[pid].region = "home"
			world.switch_region("home")
		if not await travel_to_magong():
			break
		if not await play(year, extent.x == 1024):
			break
	finish()
