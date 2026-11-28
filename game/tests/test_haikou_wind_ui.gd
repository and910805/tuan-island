extends SceneTree
## 海口聽風夜面板的獨立 UI 測試（headless）。面板掛在一個極小的 stub app 上（modal / label / button / session / sound），
## 以規則算出的快照（daily / open / show / replay / closed）餵進去；stub sound 記錄每個 play_cue 的 id，
## 每顆按鈕都真的按下去，結果用規則 apply 的真實答案回灌 handle_result（伺服器只回 ok+message）。
## Run: Godot --headless --path game --script res://tests/test_haikou_wind_ui.gd
const Rules = preload("res://scripts/haikou_wind_night.gd")
const UI = preload("res://scripts/haikou_wind_ui.gd")
const Score = preload("res://scripts/scene_music.gd")

var checks := 0
var failures := 0
var finished := false
var app
var record := {}
var now := 0.0
var seat_key := ""
var seated := 0
var full_record := {}

class StubSound extends Node:
	var cues: Array = []
	var sounds := {}
	var reduced_motion := false
	func play_cue(kind: String = "action", _preview: bool = false) -> bool:
		cues.append(kind)
		return true

class StubSession extends RefCounted:
	var snapshot := {}
	var counter := 0
	var own_id := "me"
	var calls: Array = []
	func perform(action: String, cell: Vector2i, extra: String = "") -> int:
		counter += 1
		calls.append([action, cell, extra])
		return counter

class StubView extends RefCounted:
	var reduced_motion := false

class StubApp extends Control:
	var modal: PanelContainer
	var modal_feedback: Label
	var session := StubSession.new()
	var sound := StubSound.new()
	var view := StubView.new()
	func _init() -> void:
		add_child(sound)
	func _close_modal(_keep := false) -> void:
		if is_instance_valid(modal):
			remove_child(modal)
			modal.queue_free()
		modal = null
	func _open_modal(title: String, _e := false, _c := false, _t := false) -> VBoxContainer:
		_close_modal()
		modal = PanelContainer.new()
		add_child(modal)
		var shell := VBoxContainer.new()
		modal.add_child(shell)
		var head := HBoxContainer.new()
		shell.add_child(head)
		head.add_child(label(title, 26))
		head.add_child(button("關閉  Esc", _close_modal))
		var scroll := ScrollContainer.new()
		scroll.name = "ModalScroll"
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		shell.add_child(scroll)
		var body := VBoxContainer.new()
		body.name = "ModalContent"
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(body)
		modal_feedback = label("", 15)
		shell.add_child(modal_feedback)
		return body
	func label(text: String, size_value: int = 17) -> Label:
		var l := Label.new()
		l.text = text
		l.add_theme_font_size_override("font_size", size_value)
		return l
	func button(text: String, callback: Callable) -> Button:
		var b := Button.new()
		b.text = text
		b.custom_minimum_size = Vector2(0, 42)
		b.pressed.connect(callback)
		return b
	func _layout_preview() -> void:
		if is_instance_valid(modal) and modal.has_meta(UI.SITE_META):
			UI.layout(self, get_viewport().get_visible_rect().size)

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
	var code := 0 if failures == 0 and checks > 0 else 1
	print("HAIKOU_UI checks=%d exit=%d" % [checks, code])
	quit(code)

# ------------------------------------------------------------------ helpers --

func frames(n: int = 2) -> void:
	for i in n:
		await process_frame

func stamp(year: int, day: int, minute: float) -> float:
	return float((year - 1) * 56 * 1440 + day * 1440) + minute

func rebuild() -> void:
	var pub: Dictionary = Rules.public_view(record, now)
	pub["seated"] = seated
	pub["seats"] = [seat_key] if seat_key != "" else []
	var snap := {"region_id": Rules.REGION, UI.PUBLIC_KEY: pub, UI.KEY: Rules.view(record, "me", now)[Rules.VIEW_KEY], "players": {"me": {"x": 30.0, "y": 16.0}}}
	if seat_key != "":
		snap.players.me["master_bench_seat"] = {"cell": seat_key, "side": 0}
	app.session.snapshot = snap

func setup_phase(year: int, day: int, minute: float, keep_record := false) -> void:
	if not keep_record:
		record = {}
	now = stamp(year, day, minute)
	seat_key = ""
	seated = 0
	rebuild()
	UI.refresh_open(app)

func node(id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_instance_valid(app.modal) else null

func shown(id: String) -> bool:
	var c := node(id)
	return c != null and c.is_visible_in_tree()

func cues() -> Array:
	return app.sound.cues

func result_text() -> String:
	var l := node("HaikouResult") as Label
	return l.text if l != null and l.visible else ""

func open_site(site: String, calendar := false) -> void:
	UI.open(app, site, calendar)
	await frames(3)

## 按下真的按鈕，用規則的真實答案回覆；回傳規則結果（沒有送出動作則回 {}）。
func press(id: String, answer := true) -> Dictionary:
	var b := node(id) as Button
	if not ok(b != null and b.is_visible_in_tree() and not b.disabled, "button %s is visible and enabled" % id):
		return {}
	var before: int = app.session.calls.size()
	b.pressed.emit()
	await frames()
	if app.session.calls.size() == before:
		return {}
	var call: Array = app.session.calls[app.session.calls.size() - 1]
	var extra: String = call[2]
	var out := {}
	if extra == "sit" or extra == "stand":
		out = {"ok": true, "message": "ok"}
		seat_key = "24,26" if extra == "sit" else ""
		seated = 1 if extra == "sit" else 0
	else:
		var parts := extra.split(":", true, 2)
		var res: Dictionary = Rules.apply(record, "me", parts[0], parts[1], parts[2] if parts.size() > 2 else "", now)
		if bool(res.ok) and festival_now():
			record = res.state
		out = {"ok": bool(res.ok), "message": str(res.message)}
	rebuild()
	if answer:
		UI.handle_result(app, int(app.modal.get_meta(UI.PENDING, 0)), UI.ACTION, out)
		await frames()
	return out

func festival_now() -> bool:
	return bool(app.session.snapshot[UI.PUBLIC_KEY].festival)

func fit(label: String) -> void:
	await frames(3)
	var view := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var rect: Rect2 = app.modal.get_global_rect()
	ok(view.encloses(rect.grow(-0.5)), "%s modal fits %s (%s)" % [label, str(view.size), str(rect)])
	var outer := app.modal.find_child("ModalScroll", true, false) as Control
	var content := app.modal.find_child("ModalContent", true, false) as Control
	ok(content.get_combined_minimum_size().y <= outer.size.y + 2.0, "%s needs no scrolling (%.0f in %.0f)" % [label, content.get_combined_minimum_size().y, outer.size.y])
	for b in app.modal.find_children("Haikou*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree():
			ok(rect.grow(1.0).encloses(button.get_global_rect()), "%s button %s inside the panel" % [label, button.name])

# -------------------------------------------------------------------- tests --

func test_pure() -> void:
	for ev in Rules.CUE_EVENTS:
		for mat in ["", "wood", "shell", "mixed"]:
			ok(UI.cue_for(ev, mat) == Rules.cue(ev, mat), "cue_for(%s,%s) matches the rules cue (%s)" % [ev, mat, UI.cue_for(ev, mat)])
	ok(Score.ZONE_TRACKS.has(Rules.TRACK_FESTIVAL), "festival track is a zone track (daily is the regional base score)")
	for entry in [["open", Rules.TRACK_FESTIVAL], ["replay", Rules.TRACK_FESTIVAL], ["invite", Rules.TRACK_DAILY], ["closed", Rules.TRACK_DAILY], ["upcoming", Rules.TRACK_DAILY]]:
		var snap := {Rules.VIEW_KEY: {"phase": entry[0]}}
		ok(Score.local_track(snap, Rules.REGION, {"x": 30.0, "y": 30.0}) == entry[1], "scene music %s -> %s" % [entry[0], entry[1]])
		ok(Rules.track_for(entry[0]) == entry[1], "rules track_for %s" % entry[0])
	ok(Score.local_track({Rules.VIEW_KEY: {"phase": "open"}}, "yuanli", {"x": 1.0, "y": 1.0}) != Rules.TRACK_FESTIVAL, "other regions do not take the haikou track")
	ok(UI.allowed({}, "read:north", "north") == false, "no public view -> nothing is allowed")

func test_daily_closed() -> void:
	setup_phase(1, 10, 600.0)
	await open_site("north")
	ok(shown("HaikouRead") and not shown("HaikouSpots") and not shown("HaikouMats") and not shown("HaikouLens"), "daily station only offers reading the flag")
	cues().clear()
	var res := await press("HaikouRead")
	ok(bool(res.get("ok", false)) and cues() == ["haikou_flag"], "daily read plays the flag cue (%s)" % str(cues()))
	ok(result_text() != "", "daily read shows the wind message")
	var first: Control = app.modal.find_children("Haikou*", "Button", true, false)[0]
	ok(first.name.begins_with("Haikou"), "first focusable button is Haikou*")
	await fit("daily station")
	await open_site("guide", true)
	ok(shown("HaikouMedley") and shown("HaikouSource") and shown("HaikouStory") and shown("HaikouTimes"), "guide offers medley, story, source and times")
	setup_phase(1, 50, 600.0)
	await open_site("mid")
	ok(shown("HaikouRead") and not shown("HaikouSpots"), "closed station still lets you read the flag")
	var sit_open := UI.allowed(app.session.snapshot, "sit", "seat", "")
	ok(not sit_open, "sitting is refused outside the festival")

func test_station_flow(year: int) -> void:
	setup_phase(year, Rules.OPEN_FIRST, 600.0)
	var materials := {"north": "wood", "mid": "shell", "south": "mixed"}
	var done_sites := 0
	for site: String in Rules.SITES:
		await open_site(site)
		ok(node("HaikouFlagIcon") != null and node("HaikouSlots") != null, "%s panel has flag icon and slot row" % site)
		ok(not shown("HaikouSpots") and shown("HaikouRead"), "%s: spots only after reading" % site)
		cues().clear()
		await press("HaikouRead")
		ok(cues() == ["haikou_flag"], "%s read cue" % site)
		ok(shown("HaikouSpot_open") and shown("HaikouSpot_lee") and not shown("HaikouMats"), "%s: spot buttons appear after reading" % site)
		var good: String = Rules.correct_spot(year, site)
		var bad: String = "open" if good == "lee" else "lee"
		cues().clear()
		await press("HaikouSpot_" + bad)
		ok(cues() == ["notice"] and result_text() != "", "%s wrong spot -> notice + inline hint (%s)" % [site, result_text()])
		ok(shown("HaikouSpot_open"), "%s wrong spot keeps both spot buttons" % site)
		cues().clear()
		await press("HaikouSpot_" + good)
		ok(cues() == ["haikou_flag"] and shown("HaikouMats") and not shown("HaikouLens"), "%s right spot -> flag cue, materials appear (lengths wait for a material)" % site)
		if site == "north":
			await fit("north build page")
		var mat: String = materials[site]
		if site == "north":
			cues().clear()
			await press("HaikouMat_shell")
			ok(cues() == ["haikou_shell"], "shell pick cue")
		cues().clear()
		await press("HaikouMat_" + mat)
		ok(cues() == [Rules.MATERIAL_CUES[mat]], "%s %s pick cue (%s)" % [site, mat, str(cues())])
		ok(shown("HaikouLens") and shown("HaikouLen_short") and shown("HaikouLen_mid") and shown("HaikouLen_long"), "%s three length buttons after choosing a material" % site)
		var phrase: Array = Rules.phrase(year, site)
		for slot in Rules.SLOTS:
			var right: String = phrase[slot]
			if slot == 0:
				var wrong: String = "short" if right != "short" else "long"
				cues().clear()
				await press("HaikouLen_" + wrong)
				ok(cues() == ["notice"] and result_text() != "", "%s wrong length -> notice + hint (%s)" % [site, result_text()])
			cues().clear()
			await press("HaikouLen_" + right)
			if slot < Rules.SLOTS - 1:
				ok(cues() == [Rules.MATERIAL_CUES[mat]], "%s hang %d plays the material cue" % [site, slot])
			else:
				done_sites += 1
				await create_timer(0.9).timeout
				var want: Array = [Rules.MATERIAL_CUES[mat], Rules.PHRASE_CUES[mat]]
				if done_sites == 3:
					want.append("reward")
				ok(cues() == want, "%s last hang cues %s (got %s)" % [site, str(want), str(cues())])
		ok(not shown("HaikouLens") and bool(app.session.snapshot[UI.PUBLIC_KEY].sites[site].done), "%s done hides the length buttons" % site)
	ok(bool(app.session.snapshot[UI.PUBLIC_KEY].complete), "year %d all three stations done" % year)
	full_record = record.duplicate(true)

func test_guide_memories() -> void:
	# 規則已寫入 me 的記憶與 archive
	await open_site("guide", true)
	var archive := node("HaikouArchive") as Label
	ok(archive != null and archive.visible and archive.text.contains("遊戲年"), "guide lists the memory archive (%s)" % (archive.text if archive != null else ""))
	var theme := node("HaikouTheme") as Label
	ok(theme != null and theme.text.contains(str(app.session.snapshot[UI.PUBLIC_KEY].theme_name)), "guide names the theme")
	ok(not theme.text.contains("背風") and not theme.text.contains("迎風"), "guide wind summary does not leak the answers")
	await fit("guide with memories")
	var story := node("HaikouStory") as Button
	if UI.story_available():
		ok(not story.disabled, "story button enabled when the story script exists")
		var back_before: int = cues().size()
		story.pressed.emit()
		await frames(3)
		ok(node("HaikouWindStory") != null, "story opens")
		var back := node("HaikouWindStoryBack") as Button
		if ok(back != null, "story has a back button"):
			back.pressed.emit()
			await frames(3)
			ok(UI.is_open(app) and str(app.modal.get_meta(UI.SITE_META)) == "guide", "story back returns to the guide")
		ok(cues().size() >= back_before, "story cues recorded")
	else:
		ok(story.disabled and story.text == "短片準備中", "story button disabled when the script is missing")

func test_seat() -> void:
	setup_phase(1, Rules.OPEN_FIRST, 1100.0)
	record = full_record.duplicate(true)
	rebuild()
	await open_site("seat:24,26")
	ok(shown("HaikouSit") and not shown("HaikouStand") and not shown("HaikouMedley"), "seat: sit offered, no medley before sitting")
	cues().clear()
	var res := await press("HaikouSit")
	ok(bool(res.get("ok", false)) and cues() == ["haikou_seat"], "sit plays the seat cue (%s)" % str(cues()))
	ok(shown("HaikouStand") and shown("HaikouMedley") and not shown("HaikouSit"), "seated: stand and medley offered")
	await fit("seat")
	cues().clear()
	await press("HaikouStand")
	ok(cues() == ["haikou_seat"] and shown("HaikouSit"), "stand plays the seat cue and offers sit again")
	setup_phase(1, 50, 600.0, true)
	await open_site("seat:24,26")
	var sit := node("HaikouSit") as Button
	ok(sit != null and sit.disabled, "sit is disabled outside the festival")

func test_medley() -> void:
	for reduced in [false, true]:
		app.view.reduced_motion = reduced
		app.sound.reduced_motion = reduced
		setup_phase(1, Rules.OPEN_FIRST, 1100.0)
		record = full_record.duplicate(true)
		rebuild()
		await open_site("guide")
		cues().clear()
		await press("HaikouMedley")
		ok(UI.is_open(app) and str(app.modal.get_meta(UI.SITE_META)) == "medley", "medley panel opens (reduced=%s)" % str(reduced))
		ok(UI.medley_state(app) == "playing", "medley plays")
		ok(cues().has("action") and cues().has("haikou_phrase_wood"), "opening the medley plays the first phrase (%s)" % str(cues()))
		for i in 3:
			ok(shown("HaikouMedleyText%d" % i), "medley lists station %d" % i)
		if reduced:
			for i in 3:
				ok(node("HaikouMedleyRow%d" % i).modulate.a >= 0.99, "reduced motion row %d is a static full frame" % i)
		await fit("medley")
		await create_timer(Rules.MEDLEY_PHRASE_SECONDS * 3.0 + 0.8).timeout
		var phrases := cues().filter(func(c): return str(c).begins_with("haikou_phrase_"))
		ok(phrases == ["haikou_phrase_wood", "haikou_phrase_shell", "haikou_phrase_mixed"], "three phrases in SITES order with each station's material (%s)" % str(phrases))
		ok(UI.medley_state(app) == "ended" and shown("HaikouMedleyReplay") and not shown("HaikouMedleySkip"), "medley ends by itself")
		cues().clear()
		await press("HaikouMedleyReplay")
		ok(cues().has("journal_page") and UI.medley_state(app) == "playing", "replay restarts with the journal cue")
		await create_timer(Rules.MEDLEY_PHRASE_SECONDS * 0.5 + 0.6).timeout
		cues().clear()
		await press("HaikouMedleySkip")
		ok(cues() == ["action"] and UI.medley_state(app) == "ended", "skip plays the action cue and ends")
		var count: int = cues().size()
		await create_timer(Rules.MEDLEY_PHRASE_SECONDS + 0.5).timeout
		ok(cues().size() == count, "nothing plays after skip")
		cues().clear()
		await press("HaikouMedleyReplay")
		await create_timer(0.6).timeout
		app._close_modal()
		await frames()
		count = cues().size()
		await create_timer(Rules.MEDLEY_PHRASE_SECONDS * 3.0).timeout
		ok(cues().size() == count, "closing the panel stops the sequence and timers")
		# 示範音色：尚未完成的站
		setup_phase(2, Rules.OPEN_FIRST, 1100.0)
		await open_site("medley")
		await create_timer(Rules.MEDLEY_PHRASE_SECONDS * 3.0 + 0.8).timeout
		var demo := cues().filter(func(c): return str(c).begins_with("haikou_phrase_")).slice(-3)
		ok(demo == ["haikou_phrase_wood", "haikou_phrase_wood", "haikou_phrase_wood"], "unfinished stations use the demo material (%s)" % str(demo))
		app._close_modal()
		await frames()
	app.view.reduced_motion = false

func test_ambient() -> void:
	setup_phase(1, Rules.OPEN_FIRST, 1100.0)
	# 完成 north 用規則直接建立
	for slot in Rules.SLOTS:
		pass
	var r: Dictionary = {}
	var t := now
	for verb in [["read", "north", ""], ["spot", "north", Rules.correct_spot(1, "north")], ["material", "north", "shell"]]:
		r = Rules.apply(record, "me", verb[0], verb[1], verb[2], t)
		record = r.state
	for slot in Rules.SLOTS:
		r = Rules.apply(record, "me", "hang", "north", "%d:%s" % [slot, Rules.phrase(1, "north")[slot]], t)
		record = r.state
	rebuild()
	var s: Dictionary = app.session.snapshot
	ok(UI.ambient_site(s, Vector2(28.5, 16.5)) == "north", "ambient finds the done station nearby")
	ok(UI.ambient_site(s, Vector2(60.0, 40.0)) == "", "ambient is silent far away")
	ok(UI.ambient_site(s, Vector2(34.5, 30.5)) == "", "ambient ignores unfinished stations")
	now = stamp(1, Rules.OPEN_FIRST, 700.0)
	rebuild()
	ok(UI.ambient_site(app.session.snapshot, Vector2(28.5, 16.5)) == "", "ambient is silent before the evening show")
	now = stamp(1, Rules.OPEN_FIRST, 1100.0)
	rebuild()
	s = app.session.snapshot
	s.players.me.x = 28.5
	s.players.me.y = 16.5
	app._close_modal()
	app.set_meta("hw_ambient", 0.0)
	cues().clear()
	UI.ambient(app, Rules.AMBIENT_SECONDS - 1.0)
	ok(cues().is_empty(), "ambient waits for AMBIENT_SECONDS")
	UI.ambient(app, 1.5)
	ok(cues() == ["haikou_phrase_shell"], "ambient plays the done station's phrase (%s)" % str(cues()))
	await open_site("medley")
	cues().clear()
	app.set_meta("hw_ambient", Rules.AMBIENT_SECONDS)
	UI.ambient(app, 1.0)
	ok(cues().is_empty(), "no ambient phrase while the medley is open")
	app._close_modal()

func run() -> void:
	create_timer(170.0).timeout.connect(func():
		ok(false, "ui test watchdog")
		finish())
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	app = StubApp.new()
	app.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(app)
	app.session.snapshot = {}
	await frames()
	test_pure()
	for extent: Vector2i in [Vector2i(1024, 640), Vector2i(1280, 800)]:
		root.size = extent
		await frames()
		await test_daily_closed()
		await test_station_flow(1 if extent.x == 1024 else 2)
		await test_guide_memories()
		if extent.x == 1024:
			await test_seat()
			await test_medley()
			await test_ambient()
	finish()
