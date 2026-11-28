extends SceneTree
## 苗栗苑裡・灣麗編席日的主場景（headless）測試。
## Run: Godot --headless --path game --script res://tests/test_yuanli_weaving_day_scene.gd
##
## PRESET (disclosed fixtures, nobody plays chapter one or rides the bus): isolated host save in user://; picnic=true,
##   board=true, chapter_one {shipped,watered}=true so TRANSIT.tea_unlocked reads "complete"; the player is written
##   straight into region "yuanli" at ARRIVAL; the world clock is written directly (year 1 秋 2 日 10:00, year 2 likewise);
##   the player is moved next to each site by writing x/y (walking/route is covered by test_yuanli_route.gd).
## REAL: app._interact() opens each site from the real interaction points, every sort/warp/weave/claim/show goes through
##   the real UI buttons -> Session.perform -> World rules; reward checked in inventory/collection; panels measured at
##   1024x640 (reduced motion, 125% text) and 1280x800.
## Wrong actions use the real forgiving server answers shown inline (a wrong bin, a wrong weave move).
const World = preload("res://scripts/world.gd")
const Day = World.YUANLI_DAY
const UI = preload("res://scripts/yuanli_weaving_ui.gd")
const Score = preload("res://scripts/scene_music.gd")
const Collect = preload("res://scripts/collections.gd")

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
	print("YUANLI_SCENE checks=%d exit=%d" % [checks, code])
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
	return app.session.snapshot.get(Day.PUBLIC_KEY, {})

func own() -> Dictionary:
	return app.session.snapshot.get(Day.VIEW_KEY, {})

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
	return true

func result_text() -> String:
	var l := node("YuanliResult") as Label
	return l.text if l != null else ""

func close() -> void:
	if is_instance_valid(app.modal):
		app._close_modal()
	await frames()

func go(site: String) -> bool:
	if is_instance_valid(app.modal):
		app._close_modal()
	var cell: Vector2i = Day.SITE_CELLS[site]
	var p := person()
	p.x = float(cell.x) + 1.5
	p.y = float(cell.y) + 0.5
	await refresh()
	app._interact()
	await frames(3)
	if not ok(UI.is_open(app), "E opens the %s panel" % site):
		return false
	ok(str(app.modal.get_meta(UI.SITE_META, "")) == site, "the opened panel is the %s site" % site)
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
	for b in app.modal.find_children("Yuanli*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree():
			ok(rect.grow(1.0).encloses(button.get_global_rect()), "%s button %s is inside the panel" % [label, button.name])

func right_bin() -> String:
	var bundle: Dictionary = pub().get("bundle", {})
	var kind := Day.bundle_kind(int(pub().get("year", 1)), int(pub().get("stack_no", 0)), int(bundle.get("index", 0)))
	return Day.bin_for(kind)

func bin_button(bin: String) -> String:
	var choices: Array = pub().get("bundle", {}).get("choices", Day.BINS)
	return "YuanliBin%d" % choices.find(bin)

# --------------------------------------------------------------------- flow --

func play(year: int, reduced: bool) -> bool:
	await clock(year, Day.OPEN_FIRST, 600.0)
	var view: Dictionary = pub()
	ok(str(view.get("phase", "")) == "open" and int(view.get("year", 0)) == year, "year %d open day public view (%s)" % [year, str(view.get("phase"))])
	ok(not (view.get("masters", []) as Array).is_empty() and (view.get("masters", []) as Array).size() == (1 if year % 2 == 1 else 2), "masters differ by year parity")
	ok(Score.local_track(app.session.snapshot, Day.REGION, person()) != "", "the open day selects a festival track")
	# guide
	if not await go("guide"):
		return false
	var masters := node("YuanliMasters") as Label
	ok(masters != null and masters.text.contains(str((view.masters as Array)[0])) and masters.text.contains(str(view.pattern.name)), "guide names this year's master and pattern")
	ok(shown("YuanliSource") and shown("YuanliStory") and shown("YuanliNote"), "guide offers source link, story hook and the originality note")
	ok(not shown("YuanliShowGuide"), "no hanging-mat button before 17:00")
	var archive := node("YuanliArchive") as Label
	ok(archive != null and archive.visible == (year > 1), "guide shows earlier cards only after year 1")
	await fit("guide")
	if not await tap("YuanliStory"):
		return false
	ok(node("YuanliRushgrassBack") != null, "the four-panel story opens")
	if not await tap("YuanliRushgrassBack"):
		return false
	ok(UI.is_open(app) and str(app.modal.get_meta(UI.SITE_META)) == "guide", "back from the story returns to the guide")
	await close()
	# sort: one wrong, then right, three bundles
	if not await go("sort"):
		return false
	await fit("sort")
	var wrong_done := false
	var sorted_before := 0
	var prepared_before := int(pub().get("prepared", 0))
	for n in Day.STACK_BUNDLES:
		var good := right_bin()
		if n == 0:
			var bad: String = "core" if good != "core" else "weave"
			if not await tap(bin_button(bad)):
				return false
			ok(result_text() != "", "a wrong bin shows a forgiving hint inline (%s)" % result_text())
			ok(int(pub().get("bundle", {}).get("index", -1)) == 0, "a wrong bin leaves the bundle in place")
			wrong_done = true
		if not await tap(bin_button(good)):
			return false
		sorted_before += 1
	ok(wrong_done and int(pub().get("prepared", 0)) == prepared_before + 1, "three right bins make one prepared stack (%s)" % str(pub().get("prepared")))
	ok((node("YuanliPrepared") as Label).text.contains(str(pub().get("prepared"))), "sort page shows the prepared count")
	await close()
	if not await go("stack"):
		return false
	ok((node("YuanliPrepared") as Label).text.contains("%d" % int(pub().get("prepared"))), "stack page shows prepared stacks")
	await fit("stack")
	await close()
	# loom
	if not await go("loom"):
		return false
	ok(node("YuanliPattern") != null, "loom shows the pattern grid")
	await fit("loom idle")
	if not await tap("YuanliWarp"):
		return false
	ok(bool(pub().get("loom", {}).get("active", false)), "warp puts a mat on the loom")
	ok(shown("YuanliOver") and shown("YuanliUnder"), "over/under buttons appear")
	ok(shown("YuanliBeat") == not reduced, "rhythm cue toggle is hidden under reduced motion and offered otherwise")
	if not reduced:
		if not await tap("YuanliBeat"):
			return false
		ok(bool(app.modal.get_meta(UI.BEAT_META, false)), "rhythm cue toggles on (visual only)")
		var seq_before: int = app.session.counter
		await create_timer(0.5).timeout
		ok(app.session.counter == seq_before, "the rhythm cue sends nothing")
	await fit("loom active")
	var rows: Array = pub().pattern.rows
	for r in Day.ROWS:
		var want := str(rows[r])
		if r == 2:
			var other := "under" if want == "over" else "over"
			if not await tap("YuanliOver" if other == "over" else "YuanliUnder"):
				return false
			ok(result_text() != "" and int(pub().loom.row) == 2, "a wrong move shows a hint and keeps the row (%s)" % result_text())
		if not await tap("YuanliOver" if want == "over" else "YuanliUnder"):
			return false
	ok(not bool(pub().loom.active) and int(pub().finished) >= 1, "six right rows finish a mat")
	ok(result_text().contains("杯墊編好了"), "finish message is shown (%s)" % result_text())
	await close()
	# claim
	if not await go("rack"):
		return false
	var had := int(person().inventory.get(Day.REWARD, 0))
	ok(bool(own().get("earned", false)), "own view says a card is earned")
	await fit("rack")
	if not await tap("YuanliClaim"):
		return false
	ok(bool(own().get("card_this_year", false)), "claim records this year's card")
	var want_text: String = Day.GOT_FIRST if had == 0 else Day.GOT_CARD
	ok(result_text().contains(want_text), "claim message: " + result_text())
	ok(int(person().inventory.get(Day.REWARD, 0)) == 1, "exactly one lifetime coaster in the inventory")
	ok(bool(person().get("collection_acquired", {}).get(Day.REWARD, false)), "collection records the coaster")
	ok(not shown("YuanliClaim"), "claim button disappears after claiming")
	ok(not shown("YuanliShow"), "mat is not offered before 17:00 on the open day")
	await close()
	# 17:00 show
	await clock(year, Day.OPEN_FIRST, float(Day.SHOW_MINUTE) + 5.0)
	ok(bool(pub().get("show", false)), "17:00 turns the show on")
	if not await go("rack"):
		return false
	if not await tap("YuanliShow"):
		return false
	if reduced:
		ok(UI.mat_state(app) == "ended" and shown("YuanliMat"), "reduced motion shows the static final frame directly")
		ok(not shown("YuanliSkip") and not shown("YuanliReplay"), "no skip/replay under reduced motion")
		var mat := node("YuanliMat")
		ok(mat != null and absf(float(mat.get("t")) - UI.MAT_SECONDS) < 0.01, "static frame is the final one")
	else:
		ok(UI.mat_state(app) == "playing", "the show plays")
		await create_timer(1.0).timeout
		ok(UI.mat_state(app) == "playing", "the show is still playing after 1 s")
		await fit("show")
		if not await tap("YuanliSkip"):
			return false
		ok(UI.mat_state(app) == "ended", "skip jumps to the finished mat")
		if not await tap("YuanliReplay"):
			return false
		ok(UI.mat_state(app) == "playing", "replay restarts the show")
		await create_timer(UI.MAT_SECONDS + 1.0).timeout
		ok(UI.mat_state(app) == "ended", "the show ends by itself in about six seconds")
	ok((node("YuanliShowLine") as Label).text == str(pub().show_line), "the year's show line is displayed")
	await close()
	# a visitor with nothing and no participation
	var kept_record: Dictionary = (world.state.get(Day.KEY, {}) as Dictionary).duplicate(true)
	var kept_item := int(person().inventory.get(Day.REWARD, 0))
	world.state.erase(Day.KEY)
	person().inventory.erase(Day.REWARD)
	await refresh()
	ok(not bool(own().get("participated", true)) and (own().get("cards", [1]) as Array).is_empty(), "visitor view is empty")
	if not await go("rack"):
		return false
	ok(shown("YuanliShow"), "an empty-handed visitor can open the show after 17:00")
	if not await tap("YuanliShow"):
		return false
	ok(UI.mat_state(app) != "idle", "the visitor sees the hanging mat")
	await close()
	world.state[Day.KEY] = kept_record
	if kept_item > 0:
		person().inventory[Day.REWARD] = kept_item
	# replay day and after the festival
	await clock(year, Day.REPLAY_FIRST, 700.0)
	ok(str(pub().get("phase", "")) == "replay", "replay day phase")
	if not await go("rack"):
		return false
	ok(shown("YuanliShow"), "the replay day offers the hanging mat")
	await close()
	await clock(year, Day.REPLAY_LAST + 2, 700.0)
	ok(str(pub().get("phase", "")) == "closed", "after the festival phase is closed")
	if not await go("rack"):
		return false
	ok(shown("YuanliShow") and not shown("YuanliClaim"), "late visitors can still replay the mat but not claim")
	await close()
	return true

func run() -> void:
	create_timer(170.0).timeout.connect(func():
		ok(false, "scene test watchdog")
		finish())
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	app = load("res://main.tscn").instantiate()
	path = "user://yuanli-scene-%d.json" % Time.get_ticks_usec()
	settings = "user://yuanli-scene-%d.cfg" % Time.get_ticks_usec()
	app.settings_path = settings
	app.village_art_preview = true
	root.add_child(app)
	await frames()
	app.set_process(false)
	app.session.set_physics_process(false)
	if not ok(app.session.host(0, "編席旅人", path) == OK, "host an isolated island"):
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
	var p := person()
	for stop in ["home", "yingge", "nanliao"]:
		p.travel_book.visited[stop] = true
	p.travel_book.visited[Day.REGION] = true
	p.region = Day.REGION
	p.x = Day.ARRIVAL.x
	p.y = Day.ARRIVAL.y
	world.state.time = stamp(1, Day.OPEN_FIRST, 600.0)
	world.switch_region(Day.REGION)
	await refresh()
	if not ok(str(app.session.snapshot.get("region_id", "")) == Day.REGION, "the view shows the Yuanli region"):
		finish()
		return
	var year := 0
	for extent: Vector2i in [Vector2i(1024, 640), Vector2i(1280, 800)]:
		year += 1
		root.size = extent
		app.sound.preferred_text_scale = 3 if extent.x == 1024 else 1
		app._apply_font_scale_tree()
		app.view.reduced_motion = extent.x == 1024
		await frames()
		if not await play(year, extent.x == 1024):
			break
	var cards: Array = (world.state.get(Day.KEY, {}) as Dictionary).get("cards", {}).get(pid, [])
	ok(cards.size() == 2, "both yearly cards were collected (%s)" % str(cards))
	finish()
