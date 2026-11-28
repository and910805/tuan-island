extends SceneTree
## 彰化鹿港・午時立蛋面板的獨立 UI 測試（headless）。面板掛在極小的 stub app 上（modal / label / button / session / sound），
## 以「手寫的契約快照」（不依賴規則函式）餵進去：upcoming / invite / open / gong / interval / makeup / closed / 第 2 年。
## stub sound 記錄每個 play_cue 的 id；每顆按鈕都真的按下去，伺服器答覆由測試手動回灌 handle_result。
## Run: Godot --headless --path game --script res://tests/test_lukang_egg_day_ui.gd
const Rules = preload("res://scripts/lukang_egg_day.gd")
const UI = preload("res://scripts/lukang_egg_day_ui.gd")
const Host = preload("res://scripts/lukang_egg_day_host.gd")
const Score = preload("res://scripts/scene_music.gd")

var checks := 0
var failures := 0
var finished := false
var app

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
	print("LUKANG_UI checks=%d failures=%d exit=%d" % [checks, failures, code])
	quit(code)

# ------------------------------------------------------------------ fixtures --

func frames(n: int = 2) -> void:
	for i in n:
		await process_frame

func stamp(year: int, day: int, minute: int) -> int:
	return ((year - 1) * 56 + day) * 1440 + minute

func phase_at(day: int, minute: int) -> String:
	if day < 17:
		return "upcoming"
	if day == 17 or (day == 18 and minute < 600):
		return "invite"
	if day == 18 and minute < 960:
		return "open"
	if day == 18 or (day == 19 and minute < 600):
		return "interval"
	if day == 19 and minute < 960:
		return "makeup"
	return "closed"

## 契約 public_view 形狀（無人名）。
func public_at(t: int) -> Dictionary:
	var year := int(t / (56 * 1440)) + 1
	var day := int(t / 1440) % 56
	var minute := t % 1440
	var phase := phase_at(day, minute)
	var host_id := Rules.host_for(year)
	return {
		"year": year, "day": day, "minute": minute, "phase": phase, "festival": phase in ["open", "makeup"],
		"gong": day == 18 and minute >= 720 and minute < 750,
		"host": {"id": host_id, "name": str(Rules.HOST_NAMES[host_id])},
		"tables": {"west": {"balanced": 2, "playing": 1}, "east": {"balanced": 0, "playing": 0}},
		"tasted": 3, "archive": {},
	}

## 契約 view 形狀。
func own_at(t: int, attempt := {}, log := {}, balanced := false, tasted := false) -> Dictionary:
	var year := int(t / (56 * 1440)) + 1
	var years := []
	for y in log.keys():
		years.append(int(str(y)))
	years.sort()
	return {"phase": phase_at(int(t / 1440) % 56, t % 1440), "stamp_this_year": balanced or tasted, "balanced_this_year": balanced,
		"tasted_this_year": tasted, "years": years, "log": log, "attempt": attempt, "year": year}

func attempt_of(table: String, mode: String, target: int, tilt: int, nudges := 0, remaining := -1) -> Dictionary:
	var standard := mode == "standard"
	return {"table": table, "mode": mode, "target": target, "tilt": tilt, "nudges": nudges, "tolerance": 0 if standard else 1,
		"elapsed_ms": 0, "limit_ms": 90000 if standard else 0, "remaining_ms": (remaining if remaining >= 0 else 90000) if standard else -1}

func set_snapshot(t: int, attempt := {}, log := {}, balanced := false, tasted := false) -> void:
	app.session.snapshot = {"region_id": Rules.REGION, UI.PUBLIC_KEY: public_at(t), UI.KEY: own_at(t, attempt, log, balanced, tasted), "players": {"me": {"x": 30.0, "y": 31.0}}}
	UI.refresh_open(app)

func node(id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_instance_valid(app.modal) else null

func shown(id: String) -> bool:
	var c := node(id)
	return c != null and c.is_visible_in_tree()

func enabled(id: String) -> bool:
	var b := node(id) as Button
	return b != null and b.is_visible_in_tree() and not b.disabled

func cues() -> Array:
	return app.sound.cues

func label_text(id: String) -> String:
	var l := node(id) as Label
	return l.text if l != null and l.visible else ""

func open_site(site: String, calendar := false) -> void:
	UI.open(app, site, calendar)
	await frames(3)

func last_call() -> Array:
	return app.session.calls[app.session.calls.size() - 1] if not app.session.calls.is_empty() else []

## 真的按下去；answer 非空就回灌伺服器答覆。回傳最近送出的 extra（沒送出則 ""）。
func press(id: String, answer := {}) -> String:
	var b := node(id) as Button
	if not ok(b != null and b.is_visible_in_tree() and not b.disabled, "button %s is visible and enabled" % id):
		return ""
	var before: int = app.session.calls.size()
	b.pressed.emit()
	await frames()
	if app.session.calls.size() == before:
		return ""
	var extra: String = app.session.calls[app.session.calls.size() - 1][2]
	if not answer.is_empty():
		UI.handle_result(app, int(app.modal.get_meta(UI.PENDING, 0)), UI.ACTION, answer)
		await frames()
	return extra

func answer(reply: Dictionary) -> void:
	UI.handle_result(app, int(app.modal.get_meta(UI.PENDING, 0)), UI.ACTION, reply)
	await frames()

func fit(label: String) -> void:
	await frames(3)
	var view := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var rect: Rect2 = app.modal.get_global_rect()
	ok(view.encloses(rect.grow(-0.5)), "%s modal fits %s (%s)" % [label, str(view.size), str(rect)])
	var outer := app.modal.find_child("ModalScroll", true, false) as Control
	var content := app.modal.find_child("ModalContent", true, false) as Control
	ok(content.get_combined_minimum_size().y <= outer.size.y + 2.0, "%s needs no scrolling (%.0f in %.0f)" % [label, content.get_combined_minimum_size().y, outer.size.y])
	for b in app.modal.find_children("Lukang*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree():
			ok(rect.grow(1.0).encloses(button.get_global_rect()), "%s button %s inside the panel" % [label, button.name])

func key_event(action: String, shift := false) -> InputEvent:
	var ev := InputEventKey.new()
	ev.keycode = KEY_LEFT if action == "ui_left" else KEY_RIGHT
	ev.physical_keycode = ev.keycode
	ev.pressed = true
	ev.shift_pressed = shift
	return ev

func send_key(ev: InputEvent) -> bool:
	var catcher: Node = app.modal.find_child("LukangKeys", true, false)
	if catcher == null:
		return false
	var before: int = app.session.calls.size()
	catcher._input(ev)
	return app.session.calls.size() > before

# -------------------------------------------------------------------- tests --

func test_pure() -> void:
	for ev in Rules.CUE_EVENTS:
		ok(UI.cue_for(ev) == str(Rules.EVENT_CUES.get(ev, "action")), "cue_for(%s) = rules cue (%s)" % [ev, UI.cue_for(ev)])
	ok(UI.cue_for("balanced") == "lukang_woodfish" and UI.cue_for("stamp") == "lukang_woodfish", "balanced and stamp use the woodfish cue")
	ok(UI.cue_for("nonsense") == "action", "unknown event falls back to action")
	var seen := {}
	for year in [1, 2]:
		for phase in Host.PHASES:
			var lines := Host.lines(year, phase)
			ok(lines.size() >= 2 and not "".join(lines).is_empty(), "host lines exist for year %d %s" % [year, phase])
			var key := "\n".join(lines)
			ok(not seen.has(key), "year %d %s lines are distinct from every other set" % [year, phase])
			seen[key] = true
	ok(Host.lines(1, "open") != Host.lines(2, "open"), "year 1 and year 2 host lines differ")
	ok(Host.visit(public_at(stamp(1, 18, 660))).id == "xiuzhi" and Host.visit(public_at(stamp(1, 18, 660))).name == "秀枝姨", "visit year 1 -> Xiuzhi")
	var v2 := Host.visit(public_at(stamp(2, 18, 660)))
	ok(v2.id == "azhe" and v2.name == "阿哲" and v2.cell == Rules.HOST_CELL and not (v2.lines as Array).is_empty(), "visit year 2 -> Azhe at the host cell")
	ok(Host.visit({}).id == "xiuzhi", "visit tolerates an empty public view")
	var s1 := Host.taste_story(1)
	var s2 := Host.taste_story(2)
	ok(s1.size() >= 2 and s1.size() <= 4 and s2.size() >= 2 and s2.size() <= 4, "taste story has 2-4 lines (%d / %d)" % [s1.size(), s2.size()])
	ok(s1 != s2 and Host.taste_story(3) == s1 and Host.taste_story(4) == s2, "taste story rotates every two years")
	ok("\n".join(s1).contains("民俗") and "\n".join(s2).contains("民俗") and "\n".join(s1).contains("虛構") and "\n".join(s2).contains("虛構"), "taste stories are marked fictional folk custom")
	ok(Score.ZONE_TRACKS.has(Rules.TRACK_FESTIVAL), "festival track is a zone track")
	for entry in [["open", Rules.TRACK_FESTIVAL], ["makeup", Rules.TRACK_FESTIVAL], ["invite", Rules.TRACK_DAILY], ["interval", Rules.TRACK_DAILY], ["closed", Rules.TRACK_DAILY], ["upcoming", Rules.TRACK_DAILY]]:
		ok(Score.local_track({Rules.VIEW_KEY: {"phase": entry[0]}}, Rules.REGION, {"x": 30.0, "y": 30.0}) == entry[1], "scene music own %s -> %s" % [entry[0], entry[1]])
		ok(Score.local_track({Rules.PUBLIC_KEY: {"phase": entry[0]}}, Rules.REGION, {"x": 30.0, "y": 30.0}) == entry[1], "scene music public %s -> %s" % [entry[0], entry[1]])
	ok(Score.local_track({Rules.VIEW_KEY: {"phase": "open"}}, "yuanli", {"x": 1.0, "y": 1.0}) != Rules.TRACK_FESTIVAL, "other regions do not take the egg-day track")
	var open_s := {UI.PUBLIC_KEY: public_at(stamp(1, 18, 660)), UI.KEY: own_at(stamp(1, 18, 660))}
	var shut_s := {UI.PUBLIC_KEY: public_at(stamp(1, 20, 660)), UI.KEY: own_at(stamp(1, 20, 660))}
	var live_s := {UI.PUBLIC_KEY: public_at(stamp(1, 18, 660)), UI.KEY: own_at(stamp(1, 18, 660), attempt_of("west", "standard", 1, 6))}
	ok(UI.allowed(open_s, "start:west:standard", "west") and UI.allowed(open_s, "start:east:assisted", "east"), "start allowed in the festival at its own table")
	ok(not UI.allowed(shut_s, "start:west:standard", "west") and not UI.allowed(open_s, "start:west:standard", "east") and not UI.allowed(open_s, "start:west:turbo", "west"), "start refused when closed / wrong table / bad mode")
	ok(not UI.allowed(open_s, "nudge:1", "west") and UI.allowed(live_s, "nudge:-2", "west") and UI.allowed(live_s, "nudge:+1", "west") and not UI.allowed(live_s, "nudge:3", "west"), "nudge needs an attempt and a legal step")
	ok(UI.allowed(live_s, "settle", "west") and UI.allowed(live_s, "cancel", "west") and not UI.allowed(open_s, "settle", "west"), "settle/cancel need an attempt")
	ok(UI.allowed(open_s, "taste", "taste") and not UI.allowed(shut_s, "taste", "taste") and not UI.allowed({}, "taste", "taste"), "taste only in the festival and with a view")
	ok(UI.kind_of("host") == ["board", ""] and UI.kind_of("gong") == ["board", ""] and UI.kind_of("west") == ["table", "west"] and UI.kind_of("taste") == ["taste", ""] and UI.kind_of("zzz") == ["board", ""], "kind_of maps sites")
	ok(UI.assist_text(3, -2, 1).contains("往左") and UI.assist_text(3, -2, 1).contains("差 5 格") and UI.assist_text(-1, -2, 1).contains("差 1 格") and UI.assist_text(-2, -2, 1).contains("對準"), "assist text names direction and distance")
	var lines := UI.log_lines({"log": {"1": {"balanced": true, "tasted": true, "mode": "standard", "elapsed_ms": 12300, "table": "west"}, "2": {"balanced": true, "tasted": false, "mode": "assisted", "elapsed_ms": -1, "table": "east"}, "3": {"balanced": false, "tasted": true, "mode": "", "elapsed_ms": -1, "table": ""}}})
	ok(lines.size() == 3 and lines[0].contains("遊戲年 3") and lines[0].contains("喝過了") and not lines[0].contains("立好了"), "log newest first, taste-only year (%s)" % str(lines))
	ok(lines[1].contains("慢慢來") and not lines[1].contains("秒") and lines[1].contains("東立蛋桌"), "assisted log has no seconds (%s)" % lines[1])
	ok(lines[2].contains("12.3 秒") and lines[2].contains("標準挑戰") and lines[2].contains("立好了") and lines[2].contains("喝過了"), "standard log shows 1-decimal seconds (%s)" % lines[2])

func test_board(year: int) -> void:
	var host_name := "秀枝姨" if year % 2 == 1 else "阿哲"
	for entry in [["upcoming", stamp(year, 10, 720)], ["invite", stamp(year, 17, 600)], ["open", stamp(year, 18, 660)], ["interval", stamp(year, 18, 1000)], ["makeup", stamp(year, 19, 700)], ["closed", stamp(year, 21, 720)]]:
		set_snapshot(entry[1])
		await open_site("board", entry[0] == "open")
		ok(UI.phase_of(app.session.snapshot) == entry[0], "fixture phase %s" % entry[0])
		ok(label_text("LukangStatus") == str(UI.PHASE_LINES[entry[0]]), "board %s phase line" % entry[0])
		ok(label_text("LukangHostName").contains(host_name), "board %s names the host %s (%s)" % [entry[0], host_name, label_text("LukangHostName")])
		ok(label_text("LukangHostLine").contains(Host.lines(year, entry[0])[0]), "board %s shows the host line for that phase" % entry[0])
		ok(label_text("LukangSchedule").contains("10:00") and label_text("LukangSchedule").contains("12:00") and shown("LukangSource") and shown("LukangHostPortrait"), "board %s has schedule, source button and portrait" % entry[0])
		ok((node("LukangHostPortrait") as TextureRect).texture != null and (node("LukangStampIcon") as TextureRect).texture != null, "board %s portrait and stamp icon have textures" % entry[0])
		ok(label_text("LukangStampLine").contains("還沒有"), "board %s: no stamp yet" % entry[0])
		ok(label_text("LukangCounts").contains("西桌立好 2") and label_text("LukangCounts").contains("喝過麵茶 3"), "board %s shows public counts (%s)" % [entry[0], label_text("LukangCounts")])
		ok(label_text("LukangNote").contains("民俗遊戲") and label_text("LukangNote").contains("縮編"), "board %s carries the folk-custom disclaimer" % entry[0])
	# 資料來源：按鈕切換文字，不開瀏覽器
	set_snapshot(stamp(year, 18, 660))
	await open_site("board")
	ok(not shown("LukangSourceText"), "source text starts hidden")
	await press("LukangSource")
	ok(shown("LukangSourceText") and label_text("LukangSourceText").contains("chcg.gov.tw") and label_text("LukangSourceText").contains(Rules.SOURCE_NOTE), "source button lists the URLs and the note")
	await press("LukangSource")
	ok(not shown("LukangSourceText"), "source button toggles back")
	# 鑼聲提示與手帳
	var log := {"1": {"balanced": true, "tasted": true, "mode": "standard", "elapsed_ms": 12300, "table": "west"}, "2": {"balanced": true, "tasted": false, "mode": "assisted", "elapsed_ms": -1, "table": "east"}}
	set_snapshot(stamp(year, 18, 725), {}, log, true, true)
	await open_site("host", true)
	ok(label_text("LukangGongNote").contains("鑼聲正響"), "gong window shows the live gong note")
	ok(label_text("LukangStampLine").contains("已蓋") and label_text("LukangLog").contains("12.3 秒") and label_text("LukangLog").contains("喝過了"), "board shows stamp and own log (%s)" % label_text("LukangLog"))
	await fit("board with log")
	cues().clear()
	await open_site("host")
	ok(cues() == ["action"], "host opening plays the host cue (%s)" % str(cues()))
	cues().clear()
	await open_site("board")
	ok(cues() == ["journal_page"], "board opening plays the board cue")
	cues().clear()
	await open_site("gong")
	ok(UI.phase_of(app.session.snapshot) == "open" and shown("LukangHostName"), "gong opens the board")

func test_closed_tables(year: int) -> void:
	for entry in [["upcoming", stamp(year, 10, 720), false], ["invite", stamp(year, 17, 600), false], ["open", stamp(year, 18, 600), true], ["open", stamp(year, 18, 959), true], ["interval", stamp(year, 18, 960), false], ["makeup", stamp(year, 19, 600), true], ["closed", stamp(year, 19, 960), false]]:
		set_snapshot(entry[1])
		for table in Rules.TABLES:
			await open_site(table)
			ok(UI.phase_of(app.session.snapshot) == entry[0], "fixture phase %s" % entry[0])
			ok(enabled("LukangStartStandard") == bool(entry[2]) and enabled("LukangStartAssisted") == bool(entry[2]), "%s %s start buttons enabled=%s" % [entry[0], table, str(entry[2])])
			ok((label_text("LukangClosed") == "") == bool(entry[2]), "%s %s explanation %s (%s)" % [entry[0], table, "hidden" if entry[2] else "shown", label_text("LukangClosed")])
			ok(not shown("LukangPlay"), "%s %s: no egg without an attempt" % [entry[0], table])
	set_snapshot(stamp(year, 10, 720))
	await open_site("west")
	ok(label_text("LukangClosed").contains("夏 5 日"), "closed explanation names the real dates")
	await fit("closed table")

func test_table(year: int) -> void:
	var t := stamp(year, 18, 660)
	set_snapshot(t)
	await open_site("west")
	ok(app.get_viewport().gui_get_focus_owner() != null and app.modal.is_ancestor_of(app.get_viewport().gui_get_focus_owner()) and app.get_viewport().gui_get_focus_owner().name == "LukangStartStandard", "initial focus is forced onto the first start button")
	await fit("table choice")
	var egg := node("LukangEggView") as UI.EggView
	ok(egg != null, "egg canvas exists")
	egg.manual = true
	ok(shown("LukangStartStandard") and shown("LukangStartAssisted") and label_text("LukangModeNote").contains("90 秒"), "mode choice and note shown")
	# 開始（標準）
	var extra := await press("LukangStartStandard", {"ok": true, "message": "蛋放上西立蛋桌。"})
	ok(extra == "start:west:standard" and last_call()[0] == Rules.ACTION and last_call()[1] == Rules.SITE_CELLS.west, "standard start sends start:west:standard at the west cell (%s)" % extra)
	ok(cues().has("action"), "start plays the action cue")
	cues().clear()
	# 快照給出一顆蛋：目標 +1（6°），傾斜 +6（36°）
	app.modal.set_meta(UI.CLOCK_META, 1000)
	set_snapshot(t, attempt_of("west", "standard", 1, 6, 0, 90000))
	await frames()
	ok(shown("LukangPlay") and not shown("LukangStartStandard") and not shown("LukangStartAssisted"), "attempt shows the egg panel and hides the mode choice")
	ok(egg.has_egg and absf(egg.goal - 36.0) < 0.01 and absf(egg.target_deg - 6.0) < 0.01, "egg goal = tilt * STEP_DEGREES, marker = target * STEP (%.1f/%.1f)" % [egg.goal, egg.target_deg])
	ok(egg.angle < egg.goal, "the egg has not snapped (smooth rotation)")
	egg.advance(0.05)
	var mid := egg.angle
	ok(mid > 0.0 and mid < 36.0, "after one short step the egg is part-way (%.2f)" % mid)
	for i in 10:
		egg.advance(0.2)
	ok(absf(egg.angle - 36.0) < 0.01, "the egg settles on the goal angle (%.2f)" % egg.angle)
	ok(shown("LukangNudgeL2") and shown("LukangNudgeL1") and shown("LukangNudgeR1") and shown("LukangNudgeR2") and shown("LukangSettle") and shown("LukangCancel") and shown("LukangHint"), "all play buttons exist")
	ok(app.get_viewport().gui_get_focus_owner() != null and app.get_viewport().gui_get_focus_owner().name == "LukangSettle" or app.get_viewport().gui_get_focus_owner() != null and app.modal.is_ancestor_of(app.get_viewport().gui_get_focus_owner()), "focus stays inside the panel once play starts")
	await fit("table standard play")
	# 倒數（本機時鐘注入）
	ok(label_text("LukangClock").contains("標準挑戰") and label_text("LukangClock").contains("90"), "clock shows the standard countdown (%s)" % label_text("LukangClock"))
	app.modal.set_meta(UI.CLOCK_META, 1000 + 30000)
	egg.advance(0.0)
	ok(label_text("LukangClock").contains("60") and label_text("LukangTimeUp") == "", "countdown ticks locally (%s)" % label_text("LukangClock"))
	ok(label_text("LukangAssist").contains("綠線"), "standard shows a neutral instruction, not a distance")
	# 輕推：每個按鈕送出精確 extra，傾斜立即變，之後跟快照
	var pressed := {"LukangNudgeL2": -2, "LukangNudgeL1": -1, "LukangNudgeR1": 1, "LukangNudgeR2": 2}
	var tilt := 6
	var nudges := 0
	for id in ["LukangNudgeL2", "LukangNudgeL1", "LukangNudgeR1", "LukangNudgeR2"]:
		var n: int = pressed[id]
		var e := await press(id)
		ok(e == "nudge:%d" % n and last_call()[1] == Rules.SITE_CELLS.west, "%s sends nudge:%d at the table cell (%s)" % [id, n, e])
		tilt = clampi(tilt + n, Rules.TILT_MIN, Rules.TILT_MAX)
		ok(absf(egg.goal - float(tilt) * Rules.STEP_DEGREES) < 0.01, "%s: local tilt applies immediately (goal %.1f)" % [id, egg.goal])
		await answer({"ok": true, "message": ""})
		nudges += 1
		set_snapshot(t, attempt_of("west", "standard", 1, tilt, nudges, 60000))
		ok(not app.modal.has_meta(UI.LOCAL_META) and absf(egg.goal - float(tilt) * Rules.STEP_DEGREES) < 0.01, "%s: snapshot takes over (goal %.1f)" % [id, egg.goal])
	# 伺服器不同意時以快照為準
	await press("LukangNudgeR2")
	ok(absf(egg.goal - float(clampi(tilt + 2, -12, 12)) * Rules.STEP_DEGREES) < 0.01, "optimistic tilt before the answer")
	await answer({"ok": false, "message": "蛋被推太多次了，按「重來」換一顆。"})
	ok(absf(egg.goal - float(tilt) * Rules.STEP_DEGREES) < 0.01 and label_text("LukangResult").contains("重來") and cues().has("notice"), "a refused nudge snaps back to the authoritative tilt with the message")
	# 一次一個請求，排隊
	var before: int = app.session.calls.size()
	(node("LukangNudgeR1") as Button).pressed.emit()
	await frames()
	(node("LukangNudgeR2") as Button).pressed.emit()
	await frames()
	ok(app.session.calls.size() == before + 1 and absf(egg.goal - float(tilt + 3) * Rules.STEP_DEGREES) < 0.01, "a second press while pending is queued, local tilt shows both (%d calls)" % (app.session.calls.size() - before))
	await answer({"ok": true, "message": ""})
	ok(app.session.calls.size() == before + 2 and last_call()[2] == "nudge:2", "the queued nudge goes out after the first answer (%s)" % last_call()[2])
	await answer({"ok": true, "message": ""})
	set_snapshot(t, attempt_of("west", "standard", 1, tilt + 3, nudges + 2, 60000))
	ok(not app.modal.has_meta(UI.LOCAL_META), "local preview dropped once the snapshot catches up")
	tilt += 3
	# 鍵盤與手把
	ok(send_key(key_event("ui_left")) and last_call()[2] == "nudge:-1", "ui_left sends nudge:-1 (%s)" % last_call()[2])
	await answer({"ok": true, "message": ""})
	ok(send_key(key_event("ui_right", true)) and last_call()[2] == "nudge:2", "shift+ui_right sends nudge:2 (%s)" % last_call()[2])
	await answer({"ok": true, "message": ""})
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_LEFT_SHOULDER
	pad.pressed = true
	ok(send_key(pad) and last_call()[2] == "nudge:-2", "left shoulder sends nudge:-2 (%s)" % last_call()[2])
	await answer({"ok": true, "message": ""})
	pad.button_index = JOY_BUTTON_RIGHT_SHOULDER
	ok(send_key(pad) and last_call()[2] == "nudge:2", "right shoulder sends nudge:2")
	await answer({"ok": true, "message": ""})
	var stray := InputEventKey.new()
	stray.keycode = KEY_A
	stray.pressed = true
	ok(not send_key(stray), "other keys are ignored")
	set_snapshot(t, attempt_of("west", "standard", 1, 8, 8, 60000))
	# 提示
	ok(not shown("LukangHintText"), "hint text starts hidden")
	await press("LukangHint")
	ok(shown("LukangHintText") and label_text("LukangHintText").contains("放手"), "hint button explains the controls")
	await press("LukangHint")
	ok(not shown("LukangHintText"), "hint button toggles off")
	# 放手：沒打中 → 溫和提示，蛋仍在；不是盲目成功
	cues().clear()
	extra = await press("LukangSettle", {"ok": false, "message": "差一點，往左一點。"})
	ok(extra == "settle" and last_call()[1] == Rules.SITE_CELLS.west, "settle sends settle at the table cell")
	ok(cues() == ["notice"] and label_text("LukangResult").contains("往左一點") and shown("LukangPlay"), "a miss plays notice, shows the hint and keeps the egg (%s)" % str(cues()))
	# 放手：成功 → 木魚 cue；蛋要等快照才消失
	cues().clear()
	extra = await press("LukangSettle", {"ok": true, "message": "西立蛋桌立好了！標準挑戰 14.2 秒。"})
	ok(cues() == ["lukang_woodfish"] and label_text("LukangResult").contains("14.2"), "first success (stamp) plays the woodfish cue (%s)" % str(cues()))
	ok(shown("LukangPlay"), "no blind success: the egg stays until the authoritative snapshot")
	set_snapshot(t, {}, {str(year): {"balanced": true, "tasted": false, "mode": "standard", "elapsed_ms": 14200, "table": "west"}}, true, false)
	ok(not shown("LukangPlay") and shown("LukangStartStandard"), "snapshot without an attempt returns to the mode choice")
	# 第二次成功（已有章）→ balanced 事件，仍是木魚
	set_snapshot(t, attempt_of("west", "assisted", 0, 1, 0), {str(year): {"balanced": true, "tasted": false, "mode": "standard", "elapsed_ms": 14200, "table": "west"}}, true, false)
	cues().clear()
	await press("LukangSettle", {"ok": true, "message": "西立蛋桌立好了！"})
	ok(cues() == ["lukang_woodfish"], "balanced after a stamp also plays woodfish (%s)" % str(cues()))
	# 慢慢來：箭頭與差幾格
	set_snapshot(t, attempt_of("east", "assisted", -2, 3, 0))
	await open_site("east")
	set_snapshot(t, attempt_of("east", "assisted", -2, 3, 0))
	ok(label_text("LukangClock").contains("不計時") and label_text("LukangAssist").contains("往左") and label_text("LukangAssist").contains("差 5 格"), "assisted shows direction and distance (%s)" % label_text("LukangAssist"))
	var east := node("LukangEggView") as UI.EggView
	east.manual = true
	ok(absf(east.target_deg + 12.0) < 0.01 and label_text("LukangTimeUp") == "", "assisted marker at target, no time-up")
	set_snapshot(t, attempt_of("east", "assisted", -2, -1, 4))
	ok(label_text("LukangAssist").contains("差 1 格"), "assist follows the snapshot (%s)" % label_text("LukangAssist"))
	await fit("table assisted play")
	# 另一張桌子上的蛋不顯示在這張桌
	set_snapshot(t, attempt_of("west", "assisted", 0, 3, 0))
	ok(not shown("LukangPlay") and label_text("LukangClosed").contains("西立蛋桌"), "an egg on another table is explained, not shown here")
	# 重來
	set_snapshot(t, attempt_of("east", "assisted", -2, 3, 0))
	extra = await press("LukangCancel", {"ok": true, "message": "蛋收回籃子。"})
	ok(extra == "cancel" and last_call()[1] == Rules.SITE_CELLS.east and cues().has("action"), "cancel button sends cancel (%s)" % extra)
	# 時間到
	await open_site("west")
	app.modal.set_meta(UI.CLOCK_META, 5000)
	set_snapshot(t, attempt_of("west", "standard", 0, 4, 2, 3000))
	var wegg := node("LukangEggView") as UI.EggView
	wegg.manual = true
	ok(label_text("LukangTimeUp") == "", "no time-up while time remains")
	app.modal.set_meta(UI.CLOCK_META, 5000 + 3500)
	wegg.advance(0.0)
	ok(shown("LukangTimeUp") and label_text("LukangTimeUp").contains("時間到") and label_text("LukangClock").contains("時間到"), "local zero shows a clear time-up message")
	ok(enabled("LukangSettle"), "the server decides: settle stays pressable at local zero")
	cues().clear()
	await press("LukangSettle", {"ok": false, "message": "時間到了，蛋先收回籃子；可以再試一次，也可以改用慢慢來。"})
	ok(cues() == ["notice"] and label_text("LukangResult").contains("時間到"), "server timeout plays notice and shows its text")
	set_snapshot(t)
	ok(shown("LukangTimeUp") and label_text("LukangTimeUp").contains("時間到") and shown("LukangStartAssisted") and enabled("LukangStartAssisted"), "time-up stays visible and assisted mode is offered for retry")
	await press("LukangStartStandard", {"ok": true, "message": "ok"})
	ok(label_text("LukangTimeUp") == "", "starting again clears the time-up text")
	# 寬限：16:00 之後有蛋仍可放手
	var grace := stamp(year, 18, 975)
	set_snapshot(grace, attempt_of("west", "assisted", 0, 1, 0))
	await open_site("west")
	set_snapshot(grace, attempt_of("west", "assisted", 0, 1, 0))
	ok(UI.phase_of(app.session.snapshot) == "interval" and shown("LukangPlay") and enabled("LukangSettle"), "an open attempt can still be settled in the grace window")
	# 關閉面板：有蛋就送 cancel
	var count: int = app.session.calls.size()
	app._close_modal()
	await frames()
	ok(app.session.calls.size() == count + 1 and last_call()[2] == "cancel" and last_call()[1] == Rules.SITE_CELLS.west, "closing the panel with an attempt sends cancel (%s)" % str(last_call()))
	set_snapshot(t)
	await open_site("west")
	count = app.session.calls.size()
	app._close_modal()
	await frames()
	ok(app.session.calls.size() == count, "closing without an attempt sends nothing")

func test_taste(year: int) -> void:
	set_snapshot(stamp(year, 18, 700))
	await open_site("taste")
	ok(enabled("LukangTaste") and label_text("LukangTasteStory") == "\n".join(Host.taste_story(year)), "taste shows the year's story (year %d)" % year)
	ok(label_text("LukangTasteStory").contains("民俗") and label_text("LukangTasteClosed") == "", "story carries the folk-custom note")
	var sip := node("LukangSip") as UI.SipView
	ok(sip != null and not shown("LukangSip"), "sip view is hidden before tasting")
	sip.manual = true
	cues().clear()
	var extra := await press("LukangTaste", {"ok": true, "message": "麵茶喝了一口。"})
	ok(extra == "taste" and last_call()[1] == Rules.SITE_CELLS.taste, "taste sends taste at the stall cell (%s)" % extra)
	ok(shown("LukangSip") and sip.playing and not sip.snap, "sip animation plays")
	ok(cues() == ["lukang_sip", "lukang_woodfish"], "first taste plays the sip and stamp cues (%s)" % str(cues()))
	sip.advance(5.0)
	ok(not sip.playing and absf(sip.t - UI.SIP_SECONDS) < 0.001, "sip animation ends by itself")
	set_snapshot(stamp(year, 18, 700), {}, {str(year): {"balanced": false, "tasted": true, "mode": "", "elapsed_ms": -1, "table": ""}}, false, true)
	cues().clear()
	await press("LukangTaste", {"ok": true, "message": "今年已經喝過一口麵茶了，再坐一下也好。"})
	ok(cues() == ["lukang_sip"] and label_text("LukangResult").contains("再坐一下"), "repeat taste plays the taste cue (%s)" % str(cues()))
	# 減少動態
	app.view.reduced_motion = true
	await open_site("taste")
	var rsip := node("LukangSip") as UI.SipView
	rsip.manual = true
	await press("LukangTaste", {"ok": true, "event": "taste"})
	ok(rsip.snap and not rsip.playing and absf(rsip.t - UI.SIP_SECONDS) < 0.001, "reduced motion: static sip frame")
	app.view.reduced_motion = false
	# 打烊時
	set_snapshot(stamp(year, 20, 700))
	await open_site("taste")
	ok(not enabled("LukangTaste") and label_text("LukangTasteClosed").contains("夏 5 日"), "taste disabled with a reason when closed")
	set_snapshot(stamp(year, 18, 700))
	await open_site("taste")
	await fit("taste")

func test_reduced_motion() -> void:
	app.view.reduced_motion = true
	var t := stamp(1, 18, 660)
	set_snapshot(t)
	await open_site("west")
	var egg := node("LukangEggView") as UI.EggView
	egg.manual = true
	set_snapshot(t, attempt_of("west", "standard", 2, 9, 0))
	ok(egg.snap and absf(egg.angle - 9.0 * Rules.STEP_DEGREES) < 0.01, "reduced motion: the egg snaps to the tilt at once (%.1f)" % egg.angle)
	await press("LukangNudgeL1")
	ok(absf(egg.angle - 8.0 * Rules.STEP_DEGREES) < 0.01, "reduced motion: nudge snaps immediately (%.1f)" % egg.angle)
	app.view.reduced_motion = false
	app._close_modal()
	await frames()

func test_gong() -> void:
	for node_ in app.get_children():
		if node_.name == "LukangGongBanner":
			node_.free()
	if app.has_meta(UI.GONG_SEEN_META):
		app.remove_meta(UI.GONG_SEEN_META)
	app._close_modal()
	cues().clear()
	app.view.reduced_motion = false
	set_snapshot(stamp(1, 18, 700))
	ok(app.get_node_or_null("LukangGongBanner") == null, "no banner before the gong window")
	set_snapshot(stamp(1, 18, 725))
	await frames()
	var banner := app.get_node_or_null("LukangGongBanner") as Label
	ok(banner != null and banner.visible and banner.text.contains("午時"), "gong banner appears in the gong window")
	ok(banner.modulate.a < 1.0, "animated banner fades in (alpha %.2f)" % banner.modulate.a)
	ok(cues() == ["lukang_noon"], "gong plays the noon cue once (%s)" % str(cues()))
	set_snapshot(stamp(1, 18, 726))
	set_snapshot(stamp(1, 18, 727))
	ok(cues() == ["lukang_noon"], "the banner shows once per day")
	set_snapshot(stamp(1, 18, 760))
	banner.visible = false
	set_snapshot(stamp(1, 18, 725))
	ok(not banner.visible and cues() == ["lukang_noon"], "same day does not repeat after it was dismissed")
	set_snapshot(stamp(2, 18, 725))
	ok(banner.visible and cues() == ["lukang_noon", "lukang_noon"], "next year's gong day shows it again")
	# 減少動態：靜態橫幅
	banner.free()
	app.remove_meta(UI.GONG_SEEN_META)
	app.view.reduced_motion = true
	set_snapshot(stamp(1, 18, 730))
	var rb := app.get_node_or_null("LukangGongBanner") as Label
	ok(rb != null and rb.visible and is_equal_approx(rb.modulate.a, 1.0), "reduced motion: static banner at full alpha")
	app.view.reduced_motion = false
	# 不在鹿港就不顯示
	rb.free()
	app.remove_meta(UI.GONG_SEEN_META)
	app.session.snapshot = {"region_id": "home", UI.PUBLIC_KEY: public_at(stamp(1, 18, 725))}
	UI.refresh_open(app)
	ok(app.get_node_or_null("LukangGongBanner") == null, "no banner outside lukang")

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
	await open_site("board")
	ok(label_text("LukangStatus") == UI.NO_VIEW, "no snapshot -> gentle placeholder")
	await open_site("west")
	ok(not enabled("LukangStartStandard") and not enabled("LukangStartAssisted"), "no snapshot -> start disabled")
	await open_site("taste")
	ok(not enabled("LukangTaste"), "no snapshot -> taste disabled")
	app._close_modal()
	for extent: Vector2i in [Vector2i(1024, 640), Vector2i(1280, 800)]:
		root.size = extent
		var year := 1 if extent.x == 1024 else 2
		await frames()
		await test_board(year)
		await test_closed_tables(year)
		await test_table(year)
		await test_taste(year)
		app._close_modal()
		await frames()
	await test_reduced_motion()
	await test_gong()
	finish()
