extends SceneTree
## 澎湖・港灣花火夜面板的獨立 UI 測試（headless）。面板掛在極小的 stub app 上（modal / label / button / session / sound），
## 以「手寫的契約快照」（不依賴規則函式）餵進去：upcoming / invite / prep / show / interval / closed / 第 2 年。
## stub sound 記錄每個 play_cue 的 id；每顆按鈕都真的按下去，伺服器答覆由測試手動回灌 handle_result。
## Run: Godot --headless --path game --script res://tests/test_magong_fireworks_ui.gd
const Rules = preload("res://scripts/magong_fireworks.gd")
const UI = preload("res://scripts/magong_fireworks_ui.gd")
const Host = preload("res://scripts/magong_fireworks_host.gd")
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
	print("MAGONG_UI checks=%d failures=%d exit=%d" % [checks, failures, code])
	quit(code)

# ------------------------------------------------------------------ fixtures --

func frames(n: int = 2) -> void:
	for i in n:
		await process_frame

func stamp(year: int, day: int, minute: int) -> int:
	return ((year - 1) * 56 + day) * 1440 + minute

func phase_at(day: int, minute: int) -> String:
	if day < 15:
		return "upcoming"
	if day == 15 or (day == 16 and minute < 960):
		return "invite"
	if day in [16, 17] and minute >= 960 and minute < 1140:
		return "prep"
	if day in [16, 17] and minute >= 1140 and minute < 1320:
		return "show"
	if (day == 16 and minute >= 1320) or (day == 17 and minute < 960):
		return "interval"
	return "closed"

## 契約 public_view 形狀；colors = {site: color}（沒有的燈架 lit=false）。
func public_at(t: int, colors := {}, watchers := 0) -> Dictionary:
	var year := int(t / (56 * 1440)) + 1
	var day := int(t / 1440) % 56
	var minute := t % 1440
	var phase := phase_at(day, minute)
	var palette := []
	var lanterns := {}
	var lit := 0
	for site in Rules.SITES:
		var c := str(colors.get(site, ""))
		palette.append(c if c != "" else Rules.DEFAULT_COLOR)
		lanterns[site] = {"color": c, "lit": c != "", "helpers": 1 if c != "" else 0}
		if c != "":
			lit += 1
	var night := str(day) if day in [16, 17] else ""
	var host_id := Rules.host_for(year)
	return {
		"year": year, "day": day, "minute": minute, "phase": phase, "festival": phase in ["prep", "show"],
		"show": phase == "show", "locked": phase == "show", "night": night,
		"host": {"id": host_id, "name": str(Rules.HOST_NAMES[host_id])},
		"lanterns": lanterns, "palette": palette, "watchers": watchers,
		"nights": {"16": {"palette": palette, "lit": lit, "watchers": watchers, "finished": phase in ["interval", "closed"]}},
		"archive": {},
	}

func own_at(t: int, watched := false, keepsake := false) -> Dictionary:
	var year := int(t / (56 * 1440)) + 1
	var log := {}
	if watched:
		log[str(year)] = {"night": "16", "palette": ["warm", "coral", "ocean"]}
	return {"phase": phase_at(int(t / 1440) % 56, t % 1440), "watched_this_year": watched, "lit_tonight": [], "years": [year] if watched else [], "log": log, "keepsake": keepsake}

func set_snapshot(t: int, colors := {}, watched := false, keepsake := false) -> void:
	app.session.snapshot = {"region_id": Rules.REGION, UI.PUBLIC_KEY: public_at(t, colors, 1 if watched else 0), UI.KEY: own_at(t, watched, keepsake), "players": {"me": {"x": 30.0, "y": 31.0}}}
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

func fit(label: String) -> void:
	await frames(3)
	var view := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var rect: Rect2 = app.modal.get_global_rect()
	ok(view.encloses(rect.grow(-0.5)), "%s modal fits %s (%s)" % [label, str(view.size), str(rect)])
	var outer := app.modal.find_child("ModalScroll", true, false) as Control
	var content := app.modal.find_child("ModalContent", true, false) as Control
	ok(content.get_combined_minimum_size().y <= outer.size.y + 2.0, "%s needs no scrolling (%.0f in %.0f)" % [label, content.get_combined_minimum_size().y, outer.size.y])
	for b in app.modal.find_children("Magong*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree():
			ok(rect.grow(1.0).encloses(button.get_global_rect()), "%s button %s inside the panel" % [label, button.name])

# -------------------------------------------------------------------- tests --

func test_pure() -> void:
	for ev in Rules.CUE_EVENTS:
		ok(UI.cue_for(ev) == str(Rules.EVENT_CUES.get(ev, "action")), "cue_for(%s) = existing cue (%s)" % [ev, UI.cue_for(ev)])
	app.sound.sounds = {"magong_lantern": true, "magong_burst": true, "magong_watch": true}
	for ev in Rules.FUTURE_CUES:
		ok(UI.cue_for(ev, app) == str(Rules.FUTURE_CUES[ev]), "cue_for(%s) prefers the registered future cue" % ev)
	ok(UI.cue_for("hint", app) == "notice", "events without a future cue keep the existing cue")
	app.sound.sounds = {}
	ok(UI.cue_for("burst", app) == "action", "unregistered future cue falls back")
	# 主持人台詞
	var seen := {}
	for year in [1, 2]:
		for phase in Host.PHASES:
			var lines := Host.lines(year, phase)
			ok(lines.size() >= 2 and not "".join(lines).is_empty(), "host lines exist for year %d %s" % [year, phase])
			var key := "\n".join(lines)
			ok(not seen.has(key), "year %d %s lines are distinct from every other set" % [year, phase])
			seen[key] = true
	ok(Host.lines(1, "show") != Host.lines(2, "show"), "year 1 and year 2 host lines differ")
	ok("\n".join(Host.lines(1, "upcoming")).contains("紅") and "\n".join(Host.lines(1, "upcoming")).contains("綠"), "odd years: the captain teaches the entry lights")
	ok("\n".join(Host.lines(2, "invite")).contains("明信片"), "even years: Xiaoli shows postcards")
	ok(Host.visit(public_at(stamp(1, 16, 1060))).id == "captain" and Host.visit(public_at(stamp(1, 16, 1060))).name == "老船長", "visit year 1 -> captain")
	var v2 := Host.visit(public_at(stamp(2, 16, 1060)))
	ok(v2.id == "xiaoli" and v2.name == "小栗" and v2.cell == Rules.HOST_CELL and not (v2.lines as Array).is_empty(), "visit year 2 -> Xiaoli at the host cell")
	ok(Host.visit({}).id == "captain", "visit tolerates an empty public view")
	# 音樂
	ok(Score.ZONE_TRACKS.has(Rules.TRACK_FESTIVAL), "festival track is a zone track")
	for entry in [["prep", Rules.TRACK_FESTIVAL], ["show", Rules.TRACK_FESTIVAL], ["invite", Rules.TRACK_DAILY], ["interval", Rules.TRACK_DAILY], ["closed", Rules.TRACK_DAILY], ["upcoming", Rules.TRACK_DAILY]]:
		var snap := {Rules.VIEW_KEY: {"phase": entry[0]}}
		ok(Score.local_track(snap, Rules.REGION, {"x": 30.0, "y": 30.0}) == entry[1], "scene music own %s -> %s" % [entry[0], entry[1]])
		var snap2 := {Rules.PUBLIC_KEY: {"phase": entry[0]}}
		ok(Score.local_track(snap2, Rules.REGION, {"x": 30.0, "y": 30.0}) == entry[1], "scene music public %s -> %s" % [entry[0], entry[1]])
	ok(Score.local_track({Rules.VIEW_KEY: {"phase": "show"}}, "yuanli", {"x": 1.0, "y": 1.0}) != Rules.TRACK_FESTIVAL, "other regions do not take the fireworks track")
	# allowed()
	var prep := {UI.PUBLIC_KEY: public_at(stamp(1, 16, 1020))}
	var show := {UI.PUBLIC_KEY: public_at(stamp(1, 16, 1200))}
	ok(UI.allowed(prep, "light:west:coral", "west") and not UI.allowed(show, "light:west:coral", "west"), "light only in prep")
	ok(UI.allowed(show, "watch:pier", "watch", "pier") and not UI.allowed(prep, "watch:pier", "watch", "pier"), "watch only in show")
	ok(not UI.allowed({}, "light:west:warm", "west") and not UI.allowed(prep, "light:west:purple", "west") and not UI.allowed(prep, "light:east:warm", "west"), "no view / bad colour / wrong site refused")
	ok(UI.kind_of("host") == ["board", ""] and UI.kind_of("watch:east") == ["watch", "east"] and UI.kind_of("watch:zzz")[1] in Rules.WATCH_SPOTS and UI.kind_of("center") == ["center", ""], "kind_of maps host/watch/rack")

func test_racks(year: int) -> void:
	var cases := [
		["upcoming", stamp(year, 10, 720), false], ["invite", stamp(year, 15, 600), false], ["invite", stamp(year, 16, 959), false],
		["prep", stamp(year, 16, 960), true], ["prep", stamp(year, 17, 1050), true], ["show", stamp(year, 16, 1140), false],
		["interval", stamp(year, 16, 1320), false], ["interval", stamp(year, 17, 540), false], ["closed", stamp(year, 17, 1320), false], ["closed", stamp(year, 18, 720), false],
	]
	for entry in cases:
		var t: int = entry[1]
		set_snapshot(t)
		for site in Rules.SITES:
			await open_site(site)
			ok(UI.phase_of(app.session.snapshot) == entry[0], "fixture phase %s at %d" % [entry[0], t])
			for c in Rules.COLORS:
				ok(node("MagongColor_%s" % c) != null and enabled("MagongColor_%s" % c) == bool(entry[2]), "%s %s %s enabled=%s" % [entry[0], site, c, str(entry[2])])
			var hint := label_text("MagongRackHint")
			ok((hint == "") == bool(entry[2]), "%s %s hint text %s" % [entry[0], site, "hidden while hanging is open" if entry[2] else "explains the lock (%s)" % hint])
			if entry[0] == "show":
				ok(hint == "花火已經開演，燈色就照現在的樣子。", "show hint matches the rules message")
	# 掛燈流程（prep）
	set_snapshot(stamp(year, 16, 1020))
	await open_site("west")
	var first: Control = app.modal.find_children("Magong*", "Button", true, false)[0]
	ok(first.name.begins_with("Magong"), "first focusable button is Magong*")
	ok(app.get_viewport().gui_get_focus_owner() != null and app.modal.is_ancestor_of(app.get_viewport().gui_get_focus_owner()) and app.get_viewport().gui_get_focus_owner().name.begins_with("Magong"), "initial focus is forced onto a Magong button")
	app.sound.sounds = {"magong_lantern": true}
	cues().clear()
	var extra := await press("MagongColor_coral", {"ok": true, "message": "你把西堤燈架掛上了珊瑚紅。"})
	ok(extra == "light:west:coral", "colour button sends light:west:coral (%s)" % extra)
	ok(app.session.calls[-1][0] == Rules.ACTION and app.session.calls[-1][1] == Rules.SITE_CELLS.west, "request targets the rack cell with the festival action")
	ok(cues() == ["magong_lantern"], "first light plays the registered lantern cue (%s)" % str(cues()))
	ok(label_text("MagongResult").contains("珊瑚紅"), "result message is shown")
	set_snapshot(stamp(year, 16, 1020), {"west": "coral"})
	ok(label_text("MagongRackLine").contains("珊瑚紅") and label_text("MagongRackLine").contains("1"), "rack line shows the colour and helper count (%s)" % label_text("MagongRackLine"))
	cues().clear()
	extra = await press("MagongColor_ocean", {"ok": true, "message": "你把西堤燈架換成了海藍。"})
	ok(extra == "light:west:ocean" and cues() == ["action"], "changing colour plays the existing cue (%s)" % str(cues()))
	cues().clear()
	extra = await press("MagongColor_coral", {"ok": false, "message": "這串燈已經是這個顏色了。"})
	ok(cues() == ["notice"] and label_text("MagongResult").contains("已經是"), "refusal plays notice with the soft message")
	# pending 時第二次按鈕不重送
	var before: int = app.session.calls.size()
	(node("MagongColor_warm") as Button).pressed.emit()
	await frames()
	(node("MagongColor_ocean") as Button).pressed.emit()
	await frames()
	ok(app.session.calls.size() == before + 1, "a pending request blocks a second press")
	UI.handle_result(app, int(app.modal.get_meta(UI.PENDING, 0)), UI.ACTION, {"ok": true, "message": "ok"})
	app.sound.sounds = {}
	# 鎖定後同一個面板自動停用
	set_snapshot(stamp(year, 16, 1140))
	await frames()
	ok(not enabled("MagongColor_warm") and not enabled("MagongColor_coral") and not enabled("MagongColor_ocean"), "open rack panel locks at 19:00")
	set_snapshot(stamp(year, 16, 1020))
	await fit("rack prep")
	set_snapshot(stamp(year, 16, 1020), {"west": "coral"})
	await open_site("center")
	set_snapshot(stamp(year, 17, 1050), {"center": "ocean", "east": "warm"}, true, true)
	await fit("rack with state")

func test_board(year: int) -> void:
	var host_name := "老船長" if year % 2 == 1 else "小栗"
	for entry in [["upcoming", stamp(year, 10, 720)], ["invite", stamp(year, 15, 600)], ["prep", stamp(year, 16, 1020)], ["show", stamp(year, 16, 1200)], ["interval", stamp(year, 16, 1320)], ["closed", stamp(year, 18, 720)]]:
		set_snapshot(entry[1], {"west": "coral", "center": "ocean"}, false, false)
		await open_site("board", entry[0] == "prep")
		ok(label_text("MagongStatus") == str(UI.PHASE_LINES[entry[0]]), "board %s phase line" % entry[0])
		ok(label_text("MagongHostName").contains(host_name), "board %s names the host %s (%s)" % [entry[0], host_name, label_text("MagongHostName")])
		ok(label_text("MagongHostLine").contains(Host.lines(year, entry[0])[0]), "board %s shows the %s line for that phase" % [entry[0], host_name])
		ok(label_text("MagongSchedule").contains("19:00") and shown("MagongSource") and shown("MagongHostPortrait"), "board %s has schedule, source link and portrait" % entry[0])
		for i in 3:
			ok(node("MagongSwatch%d" % i) != null and (node("MagongSwatch%d" % i) as TextureRect).texture != null, "board %s swatch %d has a texture" % [entry[0], i])
		ok(label_text("MagongPaletteLine").contains("珊瑚紅") and label_text("MagongPaletteLine").contains("海藍"), "board %s lists the palette (%s)" % [entry[0], label_text("MagongPaletteLine")])
		ok(label_text("MagongNights").contains("夏 3 日晚") and label_text("MagongNights").contains("夏 4 日晚"), "board %s lists both nights" % entry[0])
		ok(label_text("MagongKeepsake").contains("第一次"), "board %s keepsake pending" % entry[0])
	set_snapshot(stamp(year, 17, 1000), {"west": "warm", "center": "coral", "east": "ocean"}, true, true)
	await open_site("host", true)
	ok(label_text("MagongLog").contains("遊戲年 %d" % year) and label_text("MagongLog").contains("暖金") and label_text("MagongKeepsake").contains("已收下"), "board shows own log and keepsake (%s)" % label_text("MagongLog"))
	await fit("board with log")
	cues().clear()
	await open_site("host")
	ok(cues() == ["action"], "host opening plays the host cue")
	cues().clear()
	await open_site("board")
	ok(cues() == ["journal_page"], "board opening plays the board cue")

func test_watch(year: int) -> void:
	for entry in [["upcoming", stamp(year, 10, 720)], ["invite", stamp(year, 15, 600)], ["prep", stamp(year, 16, 1060)], ["interval", stamp(year, 16, 1330)], ["closed", stamp(year, 17, 1400)]]:
		set_snapshot(entry[1])
		await open_site("watch:pier")
		ok(shown("MagongWatch") and not enabled("MagongWatch") and not shown("MagongShowBox"), "watch disabled in %s with no show box" % entry[0])
		ok(label_text("MagongWatchLine").length() > 6, "watch %s explains why (%s)" % [entry[0], label_text("MagongWatchLine")])
	var show_t := stamp(year, 17, 1230)
	set_snapshot(show_t, {"west": "coral", "center": "ocean", "east": "warm"})
	for spot in Rules.WATCH_SPOTS:
		await open_site("watch:%s" % spot)
		ok(enabled("MagongWatch"), "watch enabled in show at %s" % spot)
	await open_site("watch:pier")
	await fit("watch idle")
	app.sound.sounds = {"magong_burst": true, "magong_watch": true}
	cues().clear()
	var extra := await press("MagongWatch")
	ok(extra == "watch:pier" and app.session.calls[-1][1] == Rules.WATCH_SPOTS.pier, "watch button sends watch:pier from the watch spot cell (%s)" % extra)
	var view := node("MagongShowView") as UI.ShowView
	ok(view != null and shown("MagongShowView") and UI.show_state(app) == "playing" and view.playing and not view.static_frame, "pressing watch opens the animated show")
	ok(view.palette == ["coral", "ocean", "warm"], "the show uses the public palette (%s)" % str(view.palette))
	ok(shown("MagongShowSkip") and not shown("MagongShowReplay") and shown("MagongShowBack") and not shown("MagongWatch"), "playing shows skip/back only")
	await fit("show playing")
	# 伺服器答覆：第一次，收到紀念品
	UI.handle_result(app, int(app.modal.get_meta(UI.PENDING, 0)), UI.ACTION, {"ok": true, "message": "已記進手帳。老船長送你一盞港灣小燈。"})
	ok(cues().has("reward"), "keepsake result plays the reward cue (%s)" % str(cues()))
	ok(UI.show_state(app) == "playing", "the server answer does not interrupt the show")
	# 決定性播放：改手動推進並從 0 重新開始
	view.manual = true
	view.start()
	cues().clear()
	view.advance(0.6)
	ok(cues() == ["magong_burst"], "first burst is audible with the registered cue (%s)" % str(cues()))
	view.advance(3.0)
	view.advance(0.0)
	ok(cues().size() == 2, "bursts 0 and 3 also audible by t=3.6 (%s)" % str(cues()))
	view.advance(10.0)
	ok(UI.show_state(app) == "ended" and not view.playing and view.t == Rules.SHOW_SECONDS, "the show ends at SHOW_SECONDS")
	ok(cues().filter(func(c): return c == "magong_burst").size() == 4, "exactly four audible bursts in a whole show (%s)" % str(cues()))
	ok(shown("MagongShowReplay") and not shown("MagongShowSkip"), "ended shows replay, not skip")
	cues().clear()
	await press("MagongShowReplay")
	ok(cues() == ["journal_page"] and UI.show_state(app) == "playing" and view.playing, "replay restarts with the replay cue (%s)" % str(cues()))
	view.advance(1.0)
	cues().clear()
	await press("MagongShowSkip")
	ok(UI.show_state(app) == "ended" and cues() == ["action"] and not view.playing, "skip ends the show with the skip cue (%s)" % str(cues()))
	var count: int = cues().size()
	view.advance(5.0)
	ok(cues().size() == count and view.t < Rules.SHOW_SECONDS, "nothing advances after skip")
	# 靜態切換
	await press("MagongShowReplay")
	ok(shown("MagongShowStatic"), "static toggle is offered when motion is allowed")
	await press("MagongShowStatic")
	ok(UI.show_state(app) == "ended" and view.static_frame and not view.playing, "static toggle freezes into the static frame")
	ok((node("MagongShowStatic") as Button).text == "播放動畫", "toggle caption flips")
	await press("MagongShowReplay")
	ok(view.static_frame and not view.playing and UI.show_state(app) == "ended", "replay while static stays a static frame")
	await press("MagongShowStatic")
	await press("MagongShowReplay")
	ok(view.playing and not view.static_frame, "toggling back plays the animation again")
	# 返回
	await press("MagongShowBack")
	ok(UI.show_state(app) == "idle" and shown("MagongWatch") and not shown("MagongShowBox") and not view.playing, "back returns to the watch panel")
	# 重複觀看被伺服器婉拒仍可播放
	cues().clear()
	await press("MagongWatch", {"ok": false, "message": "今年的岸邊觀景已經記在手帳裡了。"})
	ok(UI.show_state(app) == "playing" and label_text("MagongResult").contains("已經記在手帳") and cues().has("notice"), "a refused duplicate still plays the show and shows the soft message (%s)" % str(cues()))
	# 一般看完 → watch cue（未收到紀念品）
	await press("MagongShowBack")
	cues().clear()
	await press("MagongWatch", {"ok": true, "message": "今年的花火記進手帳了。"})
	ok(cues().has("magong_watch"), "plain watch result plays the registered watch cue (%s)" % str(cues()))
	# 實時播放自己結束（驗證 _process 路線）
	app.sound.sounds = {}
	view.manual = false
	await press("MagongShowBack")
	await press("MagongWatch", {"ok": true, "message": "ok"})
	var real_view := node("MagongShowView") as UI.ShowView
	await create_timer(Rules.SHOW_SECONDS + 0.8).timeout
	ok(UI.show_state(app) == "ended" and not real_view.playing, "the show ends by itself in real time")
	# 關閉面板後不再有任何聲音
	await press("MagongShowReplay")
	await create_timer(0.7).timeout
	app._close_modal()
	await frames(2)
	ok(not is_instance_valid(real_view) or not real_view.is_inside_tree(), "closing the panel removes the show view")
	count = cues().size()
	await create_timer(1.5).timeout
	ok(cues().size() == count, "closing the panel stops the show audio")
	# 減少動態：靜態夜景
	app.view.reduced_motion = true
	set_snapshot(show_t, {"west": "coral", "center": "ocean", "east": "warm"})
	await open_site("watch:west")
	cues().clear()
	await press("MagongWatch")
	var rview := node("MagongShowView") as UI.ShowView
	ok(UI.show_state(app) == "ended" and rview.static_frame and not rview.playing and rview.t == 0.0, "reduced motion: static night frame, no animation")
	ok(not shown("MagongShowStatic") and shown("MagongShowReplay") and not shown("MagongShowSkip"), "reduced motion: no static toggle, replay offered")
	ok(cues().size() == 1, "reduced motion still plays a single burst cue (%s)" % str(cues()))
	await create_timer(0.5).timeout
	ok(rview.t == 0.0 and not rview.playing, "reduced motion frame does not advance")
	await press("MagongShowReplay")
	ok(rview.static_frame and not rview.playing and UI.show_state(app) == "ended", "reduced motion replay stays static")
	await fit("show static")
	app.view.reduced_motion = false
	app._close_modal()
	await frames()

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
	# 沒有快照也不當機
	await open_site("board")
	ok(label_text("MagongStatus") == UI.NO_VIEW, "no snapshot -> gentle placeholder")
	await open_site("west")
	ok(not enabled("MagongColor_warm"), "no snapshot -> colours disabled")
	app._close_modal()
	for extent: Vector2i in [Vector2i(1024, 640), Vector2i(1280, 800)]:
		root.size = extent
		var year := 1 if extent.x == 1024 else 2
		await frames()
		await test_racks(year)
		await test_board(year)
		if extent.x == 1024:
			await test_watch(year)
		else:
			set_snapshot(stamp(year, 16, 1200), {"west": "coral"})
			await open_site("watch:east")
			await press("MagongWatch")
			await fit("show playing 1280")
			app._close_modal()
	finish()
