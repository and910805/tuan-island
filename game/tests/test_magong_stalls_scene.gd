extends SceneTree
## 澎湖黃昏小攤的主場景（headless）測試。
## Run: Godot --headless --path game --script res://tests/test_magong_stalls_scene.gd -- --village-art-preview
##
## PRESET (disclosed fixtures): isolated host save and settings file in user://; picnic/board/chapter_one flags; the actor is
##   placed directly in the magong region (the ferry trip is covered by test_magong_fireworks_scene.gd); the world clock is written
##   directly; the player is moved next to each stall by writing x/y.
## REAL: app._interact() (the E / controller A path) opens each stall panel from the real interaction points; the buy button goes
##   through Session.perform -> World (whatever the host answers is shown as the single result line; this suite does not assert
##   on host purchase rules, test_magong_stalls*.gd does); the stall label registers with the world view; the vendor art
##   exists only in prep/show.
const World = preload("res://scripts/world.gd")
const Rules = preload("res://scripts/magong_fireworks.gd")
const UI = preload("res://scripts/magong_fireworks_ui.gd")
const Art = preload("res://scripts/magong_fireworks_art.gd")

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
	print("MAGONG_STALLS_SCENE checks=%d failures=%d exit=%d" % [checks, failures, code])
	quit(code)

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

func node(id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_instance_valid(app.modal) else null

func close() -> void:
	if is_instance_valid(app.modal):
		app._close_modal()
	await frames()

func stand_near(cell: Vector2i) -> void:
	var p := person()
	p.x = float(cell.x) + 0.5
	p.y = float(cell.y) + 1.5
	await refresh()

func has_label(id: String) -> bool:
	for entry in app.view.world_labels:
		if str(entry.id) == id:
			return true
	return false

func fit(label: String) -> void:
	await frames(3)
	var view := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var rect: Rect2 = app.modal.get_global_rect()
	ok(view.encloses(rect.grow(-0.5)), "%s modal fits the %s window (%s)" % [label, str(view.size), str(rect)])
	var outer := app.modal.find_child("ModalScroll", true, false) as Control
	var content := app.modal.find_child("ModalContent", true, false) as Control
	if outer != null and content != null:
		ok(content.get_combined_minimum_size().y <= outer.size.y + 2.0, "%s needs no scrolling" % label)

func play(year: int) -> void:
	for id in Rules.STALL_IDS:
		var cell := Rules.stall_cell(id)
		var point: String = Rules.POINT_PREFIX + "stall:" + id
		# 營業時間：攤主在場、標籤出現、E 開面板
		await clock(year, 16, 1020)
		var public: Dictionary = app.session.snapshot.get(Rules.PUBLIC_KEY, {})
		ok(str(public.get("phase", "")) == "prep", "%s prep fixture" % id)
		ok(Art.vendor_at(public, cell) == Rules.STALL_IDS.find(id), "%s vendor is drawn in prep" % id)
		await stand_near(cell)
		await frames(3)
		ok(has_label(point), "%s nearby label is registered with the world view" % id)
		await close()
		app._interact()
		await frames(3)
		ok(UI.is_open(app) and str(app.modal.get_meta(UI.SITE_META, "")) == "stall" and str(app.modal.get_meta(UI.SPOT_META, "")) == id, "E opens the %s stall panel" % id)
		ok((node("MagongStatus") as Label).text.contains(str(Rules.stall_offer(id, year).name)), "%s panel names the stall" % id)
		ok((node("MagongStallBuy") as Button).is_visible_in_tree() and not (node("MagongStallBuy") as Button).disabled, "%s buy is available during prep" % id)
		await fit("%s stall panel" % id)
		# 真的送出一次：主機怎麼答就顯示在唯一的結果行（購買規則由 test_magong_stalls*.gd 驗證）
		var coins_before := int(person().coins)
		(node("MagongStallBuy") as Button).pressed.emit()
		await create_timer(0.2).timeout
		await refresh()
		var result := node("MagongResult") as Label
		ok(result != null and result.visible and result.text != "", "%s the host answer shows as the result line (%s)" % [id, result.text if result != null else ""])
		ok(int(person().coins) <= coins_before, "%s coins never go up from a purchase attempt" % id)
		await close()
		# 打烊後：不畫攤主，面板顯示打烊
		await clock(year, 16, 1320)
		public = app.session.snapshot.get(Rules.PUBLIC_KEY, {})
		ok(Art.vendor_at(public, cell) == -1, "%s no vendor after 22:00" % id)
		await stand_near(cell)
		app._interact()
		await frames(3)
		ok(UI.is_open(app) and str((node("MagongStallClosed") as Label).text) == Rules.STALL_CLOSED and not (node("MagongStallBuy") as Button).is_visible_in_tree(), "%s opens closed after 22:00" % id)
		await close()
		await clock(year, 10, 720)
		public = app.session.snapshot.get(Rules.PUBLIC_KEY, {})
		ok(Art.vendor_at(public, cell) == -1, "%s no vendor off-season" % id)
	ok(Art.vendor_at({"phase": "show"}, Rules.STALLS[0]) == 0 and Art.vendor_at({"phase": "show"}, Vector2i(1, 1)) == -1, "vendor_at only matches stall cells during the show")

func run() -> void:
	create_timer(250.0).timeout.connect(func():
		ok(false, "stalls scene watchdog")
		finish())
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	app = load("res://main.tscn").instantiate()
	path = "user://magong-stalls-scene-%d.json" % Time.get_ticks_usec()
	settings = "user://magong-stalls-scene-%d.cfg" % Time.get_ticks_usec()
	app.settings_path = settings
	app.village_art_preview = true
	root.add_child(app)
	await frames()
	app.set_process(false)
	app.session.set_physics_process(false)
	if not ok(app.session.host(0, "小攤旅人", path) == OK, "host an isolated island"):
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
	p.region = Rules.REGION
	p.travel_book.visited[Rules.REGION] = true
	world.switch_region(Rules.REGION)
	p.coins = 500
	var year := 0
	for extent: Vector2i in [Vector2i(1024, 640), Vector2i(1280, 800)]:
		year += 1
		root.size = extent
		app.sound.preferred_text_scale = 3 if extent.x == 1024 else 1
		app._apply_font_scale_tree()
		await frames()
		await play(year)
	finish()
