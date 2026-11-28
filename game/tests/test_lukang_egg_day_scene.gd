extends SceneTree
## 彰化鹿港・午時立蛋的主場景（headless）測試。
## Run: Godot --headless --path game --script res://tests/test_lukang_egg_day_scene.gd -- --village-art-preview
##
## PRESET (disclosed fixtures): isolated host save in user://; picnic/board/chapter_one flags; the flower-nursery letter is written
##   so the 田尾 -> 鹿港 shuttle is offered (flower_open); the actor is written at the 田尾 transfer stop; the world clock is written
##   directly (year 1 / year 2 stamps from the contract); the player is moved onto each interaction cell by writing x/y (walking is
##   covered by test_lukang_route.gd); world.lukang_ms_override injects the host monotonic clock for the 90 s timeout.
## REAL: TravelUI.open_toward -> SelectRoute_lukang -> TravelDepart carries the actor to 鹿港老街; app._interact() opens the board /
##   host / table / taste panels from the real interaction points; mode, nudge, settle, cancel and taste buttons go through
##   Session.perform -> World rules (puzzle, record, stamp); scene_music daily vs festival; noon gong banner; panels measured at
##   1024x640 (reduced motion, 125% text) and 1280x800.
const World = preload("res://scripts/world.gd")
const Rules = preload("res://scripts/lukang_egg_day.gd")
const UI = preload("res://scripts/lukang_egg_day_ui.gd")
const Host = preload("res://scripts/lukang_egg_day_host.gd")
const TravelUI = preload("res://scripts/travel_ui.gd")
const Score = preload("res://scripts/scene_music.gd")
const Transit = preload("res://scripts/transit.gd")
const Flower = preload("res://scripts/flower_nursery.gd")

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
	if world != null:
		world.lukang_ms_override = -1
	for suffix in ["", ".bak", ".tmp", ".bak.staged"]:
		if path != "" and FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	if settings != "" and FileAccess.file_exists(settings):
		DirAccess.remove_absolute(settings)
	var code := 0 if failures == 0 and checks > 0 else 1
	print("LUKANG_SCENE checks=%d failures=%d exit=%d" % [checks, failures, code])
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

func attempt() -> Dictionary:
	var a: Variant = own().get("attempt", {})
	return a if a is Dictionary else {}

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

func text_of(id: String) -> String:
	var l := node(id) as Label
	return l.text if l != null and l.visible else ""

func result_text() -> String:
	return text_of("LukangResult")

func close() -> void:
	if is_instance_valid(app.modal):
		app._close_modal()
	await frames()
	await refresh()

func stand_on(cell: Vector2i) -> void:
	var p := person()
	p.x = float(cell.x) + 0.5
	p.y = float(cell.y) + 0.5
	await refresh()

func go(point: String, cell: Vector2i, kind: String, table := "") -> bool:
	if is_instance_valid(app.modal):
		app._close_modal()
	await stand_on(cell)
	app._interact()
	await frames(3)
	if not ok(UI.is_open(app), "E opens the %s panel" % point):
		return false
	ok(str(app.modal.get_meta(UI.SITE_META, "")) == kind and str(app.modal.get_meta(UI.TABLE_META, "")) == table, "the opened panel is %s/%s (%s/%s)" % [kind, table, str(app.modal.get_meta(UI.SITE_META, "")), str(app.modal.get_meta(UI.TABLE_META, ""))])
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
	for b in app.modal.find_children("Lukang*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree():
			ok(rect.grow(1.0).encloses(button.get_global_rect()), "%s button %s is inside the panel" % [label, button.name])

func travel_to_lukang() -> bool:
	if is_instance_valid(app.modal):
		app._close_modal()
	var p := person()
	var rec: Dictionary = Flower.own_record(world.state, pid)
	rec.letter = true
	rec.intro = true
	world.state.flower_nursery.players[pid] = rec
	p.region = "tianwei"
	p.travel_book.visited["tianwei"] = true
	world.switch_region("tianwei")
	var stop: Vector2i = Transit.points("tianwei")["transfer"].cell
	p.x = float(stop.x) + 0.5
	p.y = float(stop.y) + 0.5
	await refresh()
	if not ok(str(app.session.snapshot.get("region_id", "")) == "tianwei", "the view shows the 田尾 flower garden before the shuttle"):
		return false
	TravelUI.open_toward(app, Rules.REGION)
	await frames(3)
	if not ok(is_instance_valid(app.modal) and app.modal.has_meta("travel_body"), "the 田尾 transfer station UI opens"):
		return false
	if not await tap("SelectRoute_" + Rules.REGION):
		return false
	if not await tap("TravelDepart"):
		return false
	await refresh()
	if not ok(world.player_region(pid) == Rules.REGION, "the real shuttle carries the actor to 鹿港老街 (now %s)" % world.player_region(pid)):
		return false
	world.switch_region(Rules.REGION)
	await refresh()
	await close()
	return ok(str(app.session.snapshot.get("region_id", "")) == Rules.REGION, "the view shows the lukang region")

func track() -> String:
	return Score.local_track(app.session.snapshot, Rules.REGION, person())

## 依伺服器快照的目標與傾斜，按真的輕推鈕把蛋推到容差內。
func solve() -> bool:
	for i in 14:
		var a := attempt()
		if a.is_empty():
			return false
		var diff := int(a.get("target", 0)) - int(a.get("tilt", 0))
		if absi(diff) <= int(a.get("tolerance", 0)):
			return true
		var id := "LukangNudgeR2" if diff >= 2 else ("LukangNudgeR1" if diff == 1 else ("LukangNudgeL1" if diff == -1 else "LukangNudgeL2"))
		if not await tap(id):
			return false
	return false

# --------------------------------------------------------------------- flow --

func play(year: int, reduced: bool) -> bool:
	var host_name := "秀枝姨" if year % 2 == 1 else "阿哲"
	# 日常：每天都能到，公告板與主持人
	await clock(year, 10, 720)
	ok(str(pub().get("phase", "")) == "upcoming" and int(pub().get("year", 0)) == year, "year %d day 10 is upcoming (%s)" % [year, str(pub().get("phase"))])
	ok(track() == Rules.TRACK_DAILY, "daily region uses the daily track (%s)" % track())
	if not await go("board", Rules.SITE_CELLS.board, "board"):
		return false
	var first: Control = app.modal.find_children("Lukang*", "Button", true, false)[0]
	ok(first.name.begins_with("Lukang"), "first focusable button is Lukang*")
	ok(text_of("LukangHostName").contains(host_name), "board names the year's host (%s)" % text_of("LukangHostName"))
	ok(shown("LukangSource") and shown("LukangStampLine") and shown("LukangSchedule"), "board shows source, stamp line and schedule")
	await fit("board")
	await close()
	if not await go("host", Rules.HOST_CELL, "board"):
		return false
	ok(app.session.snapshot.has(Rules.PUBLIC_KEY), "host panel is backed by the public view")
	await close()
	if not await go("west table", Rules.SITE_CELLS.west, "table", "west"):
		return false
	ok((node("LukangStartStandard") as Button).disabled and text_of("LukangClosed").contains("夏 5 日"), "tables are closed before the festival with a reason (%s)" % text_of("LukangClosed"))
	await close()
	if not await go("taste", Rules.SITE_CELLS.taste, "taste"):
		return false
	ok((node("LukangTaste") as Button).disabled, "tasting is closed before the festival")
	await close()
	# 邀請日
	await clock(year, 17, 600)
	ok(str(pub().get("phase", "")) == "invite" and track() == Rules.TRACK_DAILY, "day 17 is invite with the daily track")
	await clock(year, 18, 599)
	ok(str(pub().get("phase", "")) == "invite" and track() == Rules.TRACK_DAILY, "09:59 on day 18 is still invite")
	# 立蛋日 10:00 開桌
	await clock(year, 18, 660)
	ok(str(pub().get("phase", "")) == "open" and track() == Rules.TRACK_FESTIVAL, "11:00 on day 18 is open with the festival track (%s)" % track())
	if not await go("west table", Rules.SITE_CELLS.west, "table", "west"):
		return false
	ok((node("LukangStartStandard") as Button).disabled == false and (node("LukangStartAssisted") as Button).disabled == false, "both mode buttons are enabled while open")
	await fit("table choice")
	var stamped_before := bool(own().get("stamp_this_year", false))
	ok(not stamped_before, "no stamp before the first success")
	var mode_button := "LukangStartStandard" if reduced else "LukangStartAssisted"
	if not await tap(mode_button):
		return false
	var a := attempt()
	ok(not a.is_empty() and str(a.table) == "west" and str(a.mode) == ("standard" if reduced else "assisted"), "the real server created a %s attempt on the west table (%s)" % ["standard" if reduced else "assisted", str(a)])
	ok(shown("LukangPlay") and shown("LukangEggView") and not shown("LukangStartStandard"), "the egg panel replaces the mode choice")
	var egg := node("LukangEggView") as UI.EggView
	ok(egg.has_egg and absf(egg.goal - float(int(a.tilt)) * Rules.STEP_DEGREES) < 0.01, "the egg is drawn at tilt * STEP_DEGREES (%.1f)" % egg.goal)
	if reduced:
		ok(egg.snap and absf(egg.angle - egg.goal) < 0.01, "reduced motion: the egg is already at its angle")
	await fit("table play")
	ok(not pub().is_empty() and int(pub().tables.west.playing) >= 1, "public view counts the playing egg (no names)")
	ok(not JSON.stringify(pub()).contains(pid), "the public view does not contain the actor token")
	# 先放手一次：差太多 → 溫和提示，蛋仍在
	var miss_a := attempt()
	if absi(int(miss_a.target) - int(miss_a.tilt)) > int(miss_a.tolerance):
		if not await tap("LukangSettle"):
			return false
		ok(not result_text().is_empty() and not attempt().is_empty(), "a miss gives a soft message and keeps the egg (%s)" % result_text())
		ok(not bool(own().get("stamp_this_year", false)), "a miss does not stamp")
	# 按真的鈕推到位，再放手
	ok(await solve(), "nudge buttons bring the egg within tolerance")
	if not await tap("LukangSettle"):
		return false
	ok(result_text().contains("立好") or result_text().contains("西"), "success message from the server (%s)" % result_text())
	ok(attempt().is_empty() and bool(own().get("balanced_this_year", false)) and bool(own().get("stamp_this_year", false)), "the server records the balance and the stamp; the attempt is gone")
	ok(int(pub().tables.west.balanced) >= 1, "the public count on the west table went up")
	ok(shown("LukangStartStandard"), "the panel returns to the mode choice")
	await close()
	# 老街手帳
	if not await go("board", Rules.SITE_CELLS.board, "board"):
		return false
	ok(text_of("LukangStampLine").contains("已蓋") and text_of("LukangLog").contains("遊戲年 %d" % year) and text_of("LukangLog").contains("立好了"), "the board shows the stamp and the log (%s)" % text_of("LukangLog"))
	if reduced:
		ok(text_of("LukangLog").contains("秒"), "a standard success shows its seconds (%s)" % text_of("LukangLog"))
	await close()
	# 試飲
	if not await go("taste", Rules.SITE_CELLS.taste, "taste"):
		return false
	ok(text_of("LukangTasteStory") == "\n".join(Host.taste_story(year)), "the taste stall tells this year's story")
	if not await tap("LukangTaste"):
		return false
	ok(bool(own().get("tasted_this_year", false)) and int(pub().get("tasted", 0)) >= 1, "tasting is recorded and counted")
	ok(shown("LukangSip"), "the sip animation shows")
	var sip := node("LukangSip") as UI.SipView
	ok(sip.snap == reduced and (not reduced or not sip.playing), "sip animation honours reduced motion (snap=%s)" % str(sip.snap))
	await fit("taste")
	await close()
	# 關閉面板會收蛋
	if not await go("east table", Rules.SITE_CELLS.east, "table", "east"):
		return false
	if not await tap("LukangStartAssisted"):
		return false
	ok(not attempt().is_empty() and str(attempt().table) == "east", "a new attempt on the east table")
	await close()
	ok(attempt().is_empty(), "closing the panel cancelled the attempt on the host")
	# 90 秒時間到（主機單調時鐘注入）
	if not reduced:
		world.lukang_ms_override = 5000
		if not await go("east table", Rules.SITE_CELLS.east, "table", "east"):
			return false
		if not await tap("LukangStartStandard"):
			return false
		ok(str(attempt().get("mode", "")) == "standard" and int(attempt().get("limit_ms", 0)) == Rules.STANDARD_LIMIT_MS, "standard attempt carries the 90 s limit")
		world.lukang_ms_override = 5000 + Rules.STANDARD_LIMIT_MS + 5000
		if not await tap("LukangSettle"):
			return false
		ok(result_text().contains("時間到") and shown("LukangTimeUp") and text_of("LukangTimeUp").contains("時間到"), "server timeout is shown as a clear 時間到 (%s)" % result_text())
		ok(attempt().is_empty() and shown("LukangStartAssisted"), "after the timeout the egg is gone and assisted mode is offered")
		world.lukang_ms_override = -1
		await close()
	# 午時鑼
	await clock(year, 18, 700)
	ok(not bool(pub().get("gong", false)), "11:40 has no gong")
	await clock(year, 18, 725)
	ok(bool(pub().get("gong", false)), "12:05 is the gong window")
	var banner := app.hud.get_node_or_null("LukangGongBanner") as Control
	ok(banner != null and banner.visible, "the gong banner shows once in the window")
	if banner != null and reduced:
		ok(is_equal_approx(banner.modulate.a, 1.0), "reduced motion: static banner")
	# 16:00 後：收桌，寬限內可結束已開始的蛋
	await clock(year, 18, 1000)
	ok(str(pub().get("phase", "")) == "interval" and track() == Rules.TRACK_DAILY, "16:40 is interval with the daily track")
	if not await go("west table", Rules.SITE_CELLS.west, "table", "west"):
		return false
	ok((node("LukangStartStandard") as Button).disabled and text_of("LukangClosed").contains("夏 6 日"), "tables are put away after 16:00 with the makeup date")
	await close()
	await clock(year, 19, 700)
	ok(str(pub().get("phase", "")) == "makeup" and track() == Rules.TRACK_FESTIVAL, "day 19 morning is makeup with the festival track")
	if not await go("west table", Rules.SITE_CELLS.west, "table", "west"):
		return false
	ok(not (node("LukangStartStandard") as Button).disabled, "the makeup day reopens the tables")
	await close()
	await clock(year, 20, 720)
	ok(str(pub().get("phase", "")) == "closed" and track() == Rules.TRACK_DAILY, "day 20 is closed with the daily track")
	return true

func run() -> void:
	create_timer(280.0).timeout.connect(func():
		ok(false, "scene test watchdog")
		finish())
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	app = load("res://main.tscn").instantiate()
	path = "user://lukang-scene-%d.json" % Time.get_ticks_usec()
	settings = "user://lukang-scene-%d.cfg" % Time.get_ticks_usec()
	app.settings_path = settings
	app.village_art_preview = true
	root.add_child(app)
	await frames()
	app.set_process(false)
	app.session.set_physics_process(false)
	if not ok(app.session.host(0, "鹿港旅人", path) == OK, "host an isolated island"):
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
			world.state.players[pid].region = "tianwei"
			world.switch_region("tianwei")
		if not await travel_to_lukang():
			break
		if not await play(year, extent.x == 1024):
			break
	finish()
