extends SceneTree
## 望安・風停後的修繕小日的主場景（headless）測試：真的 main.tscn、一個乾淨的隔離存檔、一位玩家。
## Run: Godot --headless --path game --script res://tests/test_wangan_repair_day_scene.gd -- --village-art-preview
##
## PRESET (disclosed fixtures, nothing else is written): isolated host save in user://; world.state.picnic = true (the festival's
##   gate, 渡口野餐完成) plus the board/chapter flags the other scene suites set; world.state.time is written to the contract
##   fixtures (year 1: doy 21 gust day, doy 22 waiting, doy 24 open day, 13:59 / 14:00, 18:00 closing). The 1024x640 pass puts the
##   player next to a site by writing x/y (walking is exercised in the 1280x800 pass).
## REAL: the player walks from the spawn cell with the held movement key (Input.parse_input_event -> main._process ->
##   Session.input_direction; the engine physics tick is replaced by explicit Session._physics_process(dt) calls, four per cell),
##   presses the interact key (root.push_input) next to each site, presses the real panel buttons (扶正招牌, 撿起繩具, 把繩具掛上架,
##   轉動風向標, 在棚下看大家修, 吃點心, 手帳), carries a coil from its ground cell to the shed on foot, and every result goes
##   Session.perform -> World._wangan_repair_day -> WanganRepairDay.apply -> snapshot -> UI. Scene music is read from the real
##   snapshot with SceneMusic.local_track.
const World = preload("res://scripts/world.gd")
const Rules = preload("res://scripts/wangan_repair_day.gd")
const UI = preload("res://scripts/wangan_repair_day_ui.gd")
const Score = preload("res://scripts/scene_music.gd")
const STEP_DT := 0.25 / 3.6
const NEIGHBORS := [Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1)]

var checks := 0
var failures := 0
var app
var world
var pid := ""
var me := ""
var path := ""
var settings := ""
var finished := false
var held_key := KEY_NONE
var cells_walked := 0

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
	release()
	for suffix in ["", ".bak", ".tmp", ".bak.staged"]:
		if path != "" and FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	if settings != "" and FileAccess.file_exists(settings):
		DirAccess.remove_absolute(settings)
	var code := 0 if failures == 0 and checks > 0 else 1
	print("WANGAN_REPAIR_SCENE checks=%d failures=%d cells_walked=%d exit=%d" % [checks, failures, cells_walked, code])
	quit(code)

# ------------------------------------------------------------------ helpers --

func frames(n: int = 2) -> void:
	for i in n:
		await process_frame

func stamp(year: int, doy: int, minute: int) -> float:
	return float(((year - 1) * 56 + doy) * 1440 + minute)

func person() -> Dictionary:
	return world.state.players[pid]

func pos() -> Vector2:
	return Vector2(float(person().x), float(person().y))

func refresh() -> void:
	app.session._send_snapshot(1)
	await frames()

func clock(year: int, doy: int, minute: int) -> void:
	world.state.time = stamp(year, doy, minute)
	await refresh()

func pub() -> Dictionary:
	var v: Variant = app.session.snapshot.get(Rules.PUBLIC_KEY, {})
	return v if v is Dictionary else {}

func own() -> Dictionary:
	var v: Variant = app.session.snapshot.get(Rules.VIEW_KEY, {})
	return v if v is Dictionary else {}

func site_cell(site: String) -> Vector2i:
	return UI.site_cell_or_none(app.session.snapshot, site)

func node(id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_instance_valid(app.modal) else null

func shown(id: String) -> bool:
	var c := node(id)
	return c != null and c.is_visible_in_tree()

func text_of(id: String) -> String:
	var l := node(id) as Label
	return l.text if l != null and l.visible else ""

func hud_node(id: String) -> Control:
	return app.hud.find_child(id, true, false) as Control

func tap(id: String) -> bool:
	await create_timer(0.18).timeout
	var b := node(id) as Button
	if not ok(b != null and b.is_visible_in_tree() and not b.disabled, "button %s is visible and enabled" % id):
		return false
	b.pressed.emit()
	await frames()
	await refresh()
	return true

func tap_hud(id: String) -> bool:
	await create_timer(0.18).timeout
	var b := hud_node(id) as Button
	if not ok(b != null and b.is_visible_in_tree() and not b.disabled, "HUD button %s is visible and enabled" % id):
		return false
	b.pressed.emit()
	await frames()
	await refresh()
	return true

func close() -> void:
	if is_instance_valid(app.modal):
		app._close_modal()
	await frames()
	await refresh()

func bound(action: String) -> int:
	return int(app.bindings.keys.get(action, KEY_NONE))

func key(code: int) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = pressed
		root.push_input(e)
	await frames(3)

func hold(code: int) -> void:
	if held_key == code:
		return
	release()
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	held_key = code

func release() -> void:
	if held_key == KEY_NONE:
		return
	var e := InputEventKey.new()
	e.keycode = held_key
	e.physical_keycode = held_key
	e.pressed = false
	Input.parse_input_event(e)
	held_key = KEY_NONE

func direction_is(d: Vector2, sent_after: int) -> bool:
	for i in 80:
		if Vector2(app.session.directions.get(1, Vector2(9, 9))) == d and int(app.session.last_movement.get(1, 0)) > sent_after:
			return true
		await create_timer(0.02).timeout
	return false

func move_key(d: Vector2i) -> int:
	if d == Vector2i(1, 0):
		return bound("move_right")
	if d == Vector2i(-1, 0):
		return bound("move_left")
	if d == Vector2i(0, 1):
		return bound("move_down")
	return bound("move_up")

func standable(c: Vector2i) -> bool:
	return world.can_stand(Vector2(c) + Vector2(0.5, 0.5))

## 乾淨的廣度優先路線：站得住的格子，到第一個可達目標格（read-only）。
func route(goals: Array) -> Array:
	var start := Vector2i(floori(pos().x), floori(pos().y))
	for goal in goals:
		var queue := [start]
		var prev := {start: start}
		var i := 0
		while i < queue.size():
			var c: Vector2i = queue[i]
			i += 1
			if c == goal:
				var out := [c]
				while c != start:
					c = prev[c]
					out.push_front(c)
				return out
			for o in NEIGHBORS:
				var n: Vector2i = c + o
				if prev.has(n) or absi(n.x - start.x) > 45 or absi(n.y - start.y) > 45 or not standable(n):
					continue
				prev[n] = c
				queue.append(n)
	return []

func walk(cells: Array, label: String) -> bool:
	for index in range(1, cells.size()):
		var d: Vector2i = cells[index] - cells[index - 1]
		var last_packet := int(app.session.last_movement.get(1, 0))
		hold(move_key(d))
		await process_frame
		if not ok(await direction_is(Vector2(d), last_packet), "%s: held key reached the session as %s" % [label, str(d)]):
			release()
			return false
		for s in 4:
			app.session._physics_process(STEP_DT)
		cells_walked += 1
		var want := Vector2(cells[index]) + Vector2(0.5, 0.5)
		if not ok(pos().distance_to(want) <= 0.001, "%s: cell %d is %s (at %s)" % [label, index, str(cells[index]), str(pos())]):
			release()
			return false
	release()
	await refresh()
	return true

## 真的走到該站點格（或相鄰格）。
func walk_to(site: String) -> bool:
	if is_instance_valid(app.modal):
		await close()
	var cell := site_cell(site)
	if not ok(cell != Rules.NONE, "the public snapshot carries the %s cell" % site):
		return false
	var cells := route([cell])
	if cells.is_empty():
		var neighbors: Array = []
		for offset in NEIGHBORS:
			neighbors.append(cell + offset)
		cells = route(neighbors)
	if not ok(not cells.is_empty(), "a walkable route exists from %s to %s %s" % [str(Vector2i(floori(pos().x), floori(pos().y))), site, str(cell)]):
		return false
	return await walk(cells, "to " + site)

## 站在站點旁按真的互動鍵，面板要開在該站點。
func interact(site: String) -> bool:
	if is_instance_valid(app.modal):
		app._close_modal()
	await frames()
	await key(bound("interact"))
	await frames(3)
	if not ok(UI.is_open(app), "E opens the panel next to %s" % site):
		return false
	return ok(str(app.modal.get_meta(UI.SITE_META, "")) == site, "the opened panel is %s (%s)" % [site, str(app.modal.get_meta(UI.SITE_META, ""))])

func stand_on(cell: Vector2i) -> void:
	var p := person()
	p.x = float(cell.x) + 0.5
	p.y = float(cell.y) + 0.5
	await refresh()

func fit(label: String) -> void:
	await frames(3)
	var view := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var rect: Rect2 = app.modal.get_global_rect()
	ok(view.encloses(rect.grow(-0.5)), "%s modal fits the %s window (%s)" % [label, str(view.size), str(rect)])
	var outer := app.modal.find_child("ModalScroll", true, false) as Control
	var content := app.modal.find_child("ModalContent", true, false) as Control
	if outer != null and content != null:
		ok(content.get_combined_minimum_size().y <= outer.size.y + 2.0, "%s needs no scrolling (%.0f in %.0f)" % [label, content.get_combined_minimum_size().y, outer.size.y])
	for b in app.modal.find_children("Repair*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree():
			ok(rect.grow(1.0).encloses(button.get_global_rect()), "%s button %s is inside the panel" % [label, button.name])

func track() -> String:
	return Score.local_track(app.session.snapshot, Rules.REGION, person())

func year_color(year: int) -> String:
	return str(Rules.YEAR_COLORS[(year - 1) % Rules.YEAR_COLORS.size()])

# --------------------------------------------------------------------- flow --

func walking_pass() -> bool:
	# --- 強風日：關門並說明原因
	await clock(1, 21, 720)
	ok(str(pub().get("phase", "")) == "gust" and bool(pub().get("gust", false)), "doy 21 12:00 is the gust day (%s)" % str(pub().get("phase")))
	ok(str(pub().get("sites", {}).get("shed", [])) != "[]" and pub().get("sites", {}).size() == 6, "the public snapshot resolves all six site cells")
	var banner := app.hud.get_node_or_null("RepairGustBanner") as Label
	ok(banner != null and banner.visible and banner.text == UI.GUST_BANNER_TEXT and banner.size.y <= 64.0,
		"the gust banner appears without covering the venue")
	ok(not JSON.stringify(app.session.snapshot.get(Rules.PUBLIC_KEY, {})).contains(pid), "the public snapshot carries no actor token")
	ok(track() != Rules.TRACK, "spawn on the gust day: no repair music (%s)" % track())
	if not await walk_to("sign"):
		return false
	if not await interact("sign"):
		return false
	ok(text_of("RepairStatus").contains("港邊正在吹強風") and text_of("RepairStatus").contains("夏 11 日"), "gust panel says why it is closed and the open date (%s)" % text_of("RepairStatus"))
	ok((node("RepairSignButton") as Button).disabled, "gust: the sign button is disabled")
	ok(is_equal_approx((node("RepairSignView") as UI.SignView).angle(), UI.TILT_DEGREES), "the sign is drawn tilted on the gust day")
	await fit("gust sign")
	await clock(1, 22, 720)
	ok(str(pub().get("phase", "")) == "waiting" and text_of("RepairStatus").contains("夏 11 日 09:00"), "doy 22 is waiting and names the open day (%s)" % text_of("RepairStatus"))
	await clock(1, 24, 539)
	ok(str(pub().get("phase", "")) == "waiting", "08:59 on the open day is still waiting")
	# --- 開張日：扶正招牌
	await clock(1, 24, 600)
	ok(str(pub().get("phase", "")) == "open" and bool(pub().get("sign", {}).get("tilted", false)), "10:00 on doy 24 is open and the sign is tilted")
	ok(not (node("RepairSignButton") as Button).disabled, "the sign button is enabled on the open day")
	var tracker := hud_node("RepairTracker") as Label
	ok(tracker != null and tracker.visible and tracker.text.contains("招牌 ✗"), "the HUD tracker shows the open-day checklist (%s)" % (tracker.text if tracker != null else ""))
	if not await tap("RepairSignButton"):
		return false
	ok(bool(pub().get("sign", {}).get("done", false)) and not bool(pub().get("sign", {}).get("tilted", true)), "the server righted the sign")
	ok(str(pub().get("sign", {}).get("color", "")) == year_color(1), "the sign takes the year's colour (%s)" % str(pub().get("sign", {}).get("color")))
	ok((node("RepairSignButton") as Button).disabled and text_of("RepairReason").contains(Rules.TEXT.sign_done), "a righted sign disables the button with the reason")
	ok(not text_of("RepairResult").is_empty(), "the server message is shown (%s)" % text_of("RepairResult"))
	ok(str(own().get("this_year", {}).get("sign", false)) == "true", "my page records the sign")
	# --- 搬 3 捆繩具到棚
	for i in 3:
		var rope := "rope%d" % i
		if not await walk_to(rope):
			return false
		ok(str(pub().get("ropes", [])[i]) == "ground", "the %s coil is on the ground" % rope)
		if not await interact(rope):
			return false
		if not await tap("RepairRopeTake"):
			return false
		ok(int(own().get("carrying", -1)) == i and str(pub().get("ropes", [])[i]) == "carried", "carrying coil %d (own %s, public %s)" % [i, str(own().get("carrying")), str(pub().get("ropes"))])
		await frames(2)
		var ind := hud_node("RepairCarryIndicator") as Control
		ok(ind != null and ind.visible and hud_node("RepairRopeDrop") != null, "the HUD carry indicator with its drop button is visible")
		ok(JSON.stringify(app.session.snapshot.get(Rules.PUBLIC_KEY, {})).find(pid) == -1, "carrying does not leak the token to the public view")
		if not await walk_to("shed"):
			return false
		ok(int(own().get("carrying", -1)) == i, "the coil is still carried after the walk")
		if not await interact("shed"):
			return false
		ok(not (node("RepairRopeSet") as Button).disabled, "the set button is enabled at the shed")
		if not await tap("RepairRopeSet"):
			return false
		ok(int(own().get("carrying", -1)) == -1 and str(pub().get("ropes", [])[i]) == "stowed", "coil %d is stowed (%s)" % [i, str(pub().get("ropes"))])
		await frames(2)
		ok(not hud_node("RepairCarryIndicator").visible, "the carry indicator hides after setting")
	ok(UI.stowed_count(pub()) == 3 and text_of("RepairShedInfo").contains("3/3"), "the rack shows 3/3 (%s)" % text_of("RepairShedInfo"))
	# --- 試轉風向標
	if not await walk_to("vane"):
		return false
	if not await interact("vane"):
		return false
	if not await tap("RepairVaneCrank"):
		return false
	ok(bool(pub().get("vane", {}).get("done", false)) and int(pub().get("vane", {}).get("spins", 0)) >= 1, "the vane is cranked (%s)" % str(pub().get("vane")))
	ok(bool(pub().get("complete", false)), "all three works are complete")
	# --- 回棚：14:00 前沒有點心；14:00 起有；音樂
	if not await walk_to("shed"):
		return false
	await clock(1, 24, 839)
	ok(track() == Rules.TRACK, "next to the shed on the open day the repair track plays (%s)" % track())
	if not await interact("shed"):
		return false
	ok((node("RepairSnack") as Button).disabled and text_of("RepairReason").contains(Rules.TEXT.snack_early), "13:59: snack waits with a reason (%s)" % text_of("RepairReason"))
	await clock(1, 24, 840)
	ok(bool(pub().get("snack", false)) and not (node("RepairSnack") as Button).disabled, "14:00 with everything done: the snack opens")
	if not await tap("RepairSnack"):
		return false
	ok(int(pub().get("snack_count", 0)) >= 1 and bool(own().get("this_year", {}).get("snack", false)), "the snack is recorded")
	ok(text_of("RepairSnackLine").contains(str(Rules.SNACK_LINES[0][0]).substr(0, 6)), "the year-1 snack lines show")
	var coda := app.hud.get_node_or_null("RepairCoda") as Label
	ok(coda != null and coda.visible and coda.text == UI.CODA_BANNER_TEXT, "the explicit coda banner shows after the own snack")
	var count_before := int(pub().get("snack_count", 0))
	if not await tap("RepairSnack"):
		return false
	ok(int(pub().get("snack_count", 0)) == count_before, "a repeated snack does not double count")
	# --- 手帳與重播
	if not await tap("RepairJournalButton"):
		return false
	ok(shown("RepairJournalPanel") and bool(own().get("unlocked", false)) and text_of("RepairJournalLine0").contains("修繕"), "the journal unlocks with this year's page (%s)" % text_of("RepairJournalLine0"))
	ok(shown("RepairStoryReplay") and shown("RepairStorySkip") and shown("RepairStoryReplayAgain"), "the replay and its buttons are visible")
	var story := node("RepairStoryReplay") as UI.StoryView
	ok(story.snap == bool(app.view.reduced_motion), "the replay honours the reduced-motion setting")
	await fit("journal")
	if not await tap("RepairJournalBack"):
		return false
	# --- 音樂：離開棚遠一點切回日常（寫入位置，已揭露）；18:00 closing 仍有音樂，18:30 closed 沒有
	await clock(1, 24, 1080)
	ok(str(pub().get("phase", "")) == "closing" and track() == Rules.TRACK, "18:00 closing still plays the repair track near the shed")
	ok((node("RepairWatch") as Button) != null and not (node("RepairWatch") as Button).disabled, "closing: the watch button stays open")
	await clock(1, 24, 1110)
	ok(str(pub().get("phase", "")) == "closed" and track() != Rules.TRACK, "18:30 closed: no repair track (%s)" % track())
	ok((node("RepairRopeSet") as Button).disabled and (node("RepairSnack") as Button).disabled, "closed: work and snack buttons are disabled")
	await close()
	return true

## 1024x640 + 減少動態：只量尺寸（站位以寫入 x/y 揭露）。
func compact_pass() -> void:
	root.size = Vector2i(1024, 640)
	app.sound.preferred_text_scale = 3
	app._apply_font_scale_tree()
	app.view.reduced_motion = true
	app.sound.reduced_motion = true
	await frames(2)
	await clock(1, 24, 900)
	for site in ["sign", "vane", "shed"]:
		var cell := site_cell(site)
		await stand_on(cell)
		if not is_instance_valid(app.modal) or str(app.modal.get_meta(UI.SITE_META, "")) != site:
			if not await interact(site):
				continue
		await fit("%s 1024x640" % site)
	# 手帳 + 靜態 2x2
	if is_instance_valid(app.modal) and not shown("RepairJournalButton"):
		await interact("shed")
	if shown("RepairJournalButton"):
		await tap("RepairJournalButton")
		var story := node("RepairStoryReplay") as UI.StoryView
		ok(story != null and story.snap and not story.playing, "reduced motion: static 2x2 replay, nothing plays")
		await fit("journal 1024x640")
	await close()

func run() -> void:
	create_timer(280.0).timeout.connect(func():
		ok(false, "scene test watchdog")
		finish())
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 800)
	app = load("res://main.tscn").instantiate()
	path = "user://repair-scene-%d.json" % Time.get_ticks_usec()
	settings = "user://repair-scene-%d.cfg" % Time.get_ticks_usec()
	app.settings_path = settings
	app.village_art_preview = true
	root.add_child(app)
	await frames()
	app.session.set_physics_process(false)
	if not ok(app.session.host(0, "修繕旅人", path) == OK, "host an isolated island"):
		finish()
		return
	await frames(6)
	world = app.session.world
	pid = str(app.session.profile.token)
	me = str(app.session.own_id)
	world.state.picnic = true
	world.state.board = true
	world.state.chapter_one.shipped = true
	world.state.chapter_one.watered = true
	app.playing = true
	app.menu.hide()
	app.hud.show()
	preload("res://scripts/wangan_opening_ui.gd").dismiss(app)
	app.view.reduced_motion = false
	app.sound.reduced_motion = false
	world.state.time = stamp(1, 20, 720)
	await refresh()
	print("spawn cell %s" % str(Vector2i(floori(pos().x), floori(pos().y))))
	ok(str(app.session.snapshot.get("region_id", "home")) == "home", "the fresh player is in the home region at spawn %s" % str(pos()))
	ok(str(pub().get("phase", "")) == "upcoming" and track() != Rules.TRACK, "doy 20 is upcoming with the daily music")
	ok(not is_instance_valid(app.modal), "no modal blocks the world keys")
	if await walking_pass():
		await compact_pass()
	finish()
