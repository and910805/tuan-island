extends SceneTree
## 澎湖黃昏小攤面板的獨立 UI 測試（headless）。面板掛在極小的 stub app 上（同 test_magong_fireworks_ui.gd），
## 快照手寫成契約形狀；伺服器答覆由測試手動回灌 handle_result。
## Run: Godot --headless --path game --script res://tests/test_magong_stalls_ui.gd
const Rules = preload("res://scripts/magong_fireworks.gd")
const UI = preload("res://scripts/magong_fireworks_ui.gd")

var checks := 0
var failures := 0
var finished := false
var app

class StubSound extends Node:
	var cues: Array = []
	var sounds := {}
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
	print("MAGONG_STALLS_UI checks=%d failures=%d exit=%d" % [checks, failures, code])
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

func public_at(t: int) -> Dictionary:
	var year := int(t / (56 * 1440)) + 1
	var day := int(t / 1440) % 56
	var minute := t % 1440
	var phase := phase_at(day, minute)
	var lanterns := {}
	for site in Rules.SITES:
		lanterns[site] = {"color": "", "lit": false, "helpers": 0}
	var host_id := Rules.host_for(year)
	return {
		"year": year, "day": day, "minute": minute, "phase": phase, "festival": phase in ["prep", "show"],
		"show": phase == "show", "locked": phase == "show", "night": str(day) if day in [16, 17] else "",
		"host": {"id": host_id, "name": str(Rules.HOST_NAMES[host_id])},
		"lanterns": lanterns, "palette": [Rules.DEFAULT_COLOR, Rules.DEFAULT_COLOR, Rules.DEFAULT_COLOR], "watchers": 0,
		"nights": {}, "archive": {},
	}

func set_snapshot(t: int, coins := 500) -> void:
	app.session.snapshot = {
		"region_id": Rules.REGION, "time": float(t), UI.PUBLIC_KEY: public_at(t),
		UI.KEY: {"phase": phase_at(int(t / 1440) % 56, t % 1440), "log": {}, "keepsake": false},
		"players": {"me": {"x": 22.5, "y": 33.5, "coins": coins}},
	}
	UI.refresh_open(app)

func node(id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_instance_valid(app.modal) else null

func shown(id: String) -> bool:
	var c := node(id)
	return c != null and c.is_visible_in_tree()

func enabled(id: String) -> bool:
	var b := node(id) as Button
	return b != null and b.is_visible_in_tree() and not b.disabled

func label_text(id: String) -> String:
	var l := node(id) as Label
	return l.text if l != null and l.visible else ""

func open_stall(id: String) -> void:
	UI.open(app, "stall:" + id)
	await frames(3)

func focus_name() -> String:
	var f: Control = app.get_viewport().gui_get_focus_owner()
	return "" if f == null or not app.modal.is_ancestor_of(f) else (f.name if f.name.begins_with("Magong") else (f as Button).text if f is Button else str(f.name))

func fit(label: String) -> void:
	await frames(3)
	var view := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var rect: Rect2 = app.modal.get_global_rect()
	ok(view.encloses(rect.grow(-0.5)), "%s modal fits %s (%s)" % [label, str(view.size), str(rect)])
	var outer := app.modal.find_child("ModalScroll", true, false) as Control
	var content := app.modal.find_child("ModalContent", true, false) as Control
	ok(content.get_combined_minimum_size().y <= outer.size.y + 2.0, "%s needs no scrolling (%.0f in %.0f)" % [label, content.get_combined_minimum_size().y, outer.size.y])
	for b in app.modal.find_children("*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree():
			ok(rect.grow(1.0).encloses(button.get_global_rect()), "%s button %s inside the panel" % [label, button.name])

func visible_result_labels(message: String) -> int:
	var n := 0
	for l in app.modal.find_children("*", "Label", true, false):
		var label := l as Label
		if label.is_visible_in_tree() and label.text.contains(message):
			n += 1
	if is_instance_valid(app.modal_feedback) and app.modal_feedback.visible and app.modal_feedback.text.contains(message):
		n += 1
	return n

# -------------------------------------------------------------------- tests --

func test_pure() -> void:
	ok(UI.kind_of("stall:rice") == ["stall", "rice"] and UI.kind_of("stall:craft")[1] == "craft", "kind_of maps stall:<id>")
	ok(UI.kind_of("stall:nope") == ["board", ""] and UI.kind_of("stall:") == ["board", ""], "kind_of rejects unknown stalls")
	var prep := {"time": float(stamp(1, 16, 1000)), UI.PUBLIC_KEY: public_at(stamp(1, 16, 1000))}
	var late := {"time": float(stamp(1, 16, 1320)), UI.PUBLIC_KEY: public_at(stamp(1, 16, 1320))}
	ok(UI.allowed(prep, "buy:rice", "stall", "rice") and UI.allowed(prep, "buy:craft", "stall", "craft"), "buy allowed while open")
	ok(not UI.allowed(late, "buy:rice", "stall", "rice"), "buy refused at 22:00")
	ok(not UI.allowed(prep, "buy:tea", "stall", "rice") and not UI.allowed(prep, "buy:rice", "board", "") and not UI.allowed(prep, "buy:RICE", "stall", "rice"), "buy refuses mismatched / forged shapes")
	var split := {"time": float(stamp(1, 16, 1320)), UI.PUBLIC_KEY: public_at(stamp(1, 16, 1000))}
	ok(not UI.allowed(split, "buy:rice", "stall", "rice"), "stale public phase with real clock closed refuses")
	ok(not UI.allowed({}, "buy:rice", "stall", "rice"), "no snapshot refuses")

func test_stalls(year: int) -> void:
	var cases := [
		["prep", stamp(year, 16, 960), true], ["prep", stamp(year, 17, 1139), true], ["show", stamp(year, 16, 1140), true],
		["show", stamp(year, 17, 1319), true], ["interval", stamp(year, 16, 1320), false], ["closed", stamp(year, 17, 1320), false],
		["invite", stamp(year, 16, 959), false], ["upcoming", stamp(year, 10, 700), false],
	]
	for id in Rules.STALL_IDS:
		var offer := Rules.stall_offer(id, year)
		var other := Rules.stall_offer(id, 3 - year)
		ok(offer.dialogue != other.dialogue, "%s year %d dialogue differs from the other parity" % [id, year])
		for entry in cases:
			var t: int = entry[1]
			set_snapshot(t, 500)
			app.session.calls.clear()
			app.sound.cues.clear()
			await open_stall(id)
			var tag := "%s %s year %d" % [id, entry[0], year]
			ok(UI.phase_of(app.session.snapshot) == entry[0], "fixture phase %s" % tag)
			ok(label_text("MagongStatus").contains(str(offer.name)) and label_text("MagongStatus").contains(str(offer.vendor)), "%s title names stall and vendor (%s)" % [tag, label_text("MagongStatus")])
			ok(label_text("MagongStallTalk") == "\n".join(offer.dialogue), "%s shows this year's dialogue" % tag)
			ok(UI.item_name(str(offer.item)) != str(offer.item), "%s item has a display name" % tag)
			ok(label_text("MagongStallItem").contains(UI.item_name(str(offer.item))) and label_text("MagongStallItem").contains(str(offer.price)), "%s shows item name and price (%s)" % [tag, label_text("MagongStallItem")])
			var icon := node("MagongStallIcon") as TextureRect
			ok(icon != null and icon.texture != null, "%s item icon has a texture" % tag)
			ok(label_text("MagongStallWallet").contains("500"), "%s shows the wallet (%s)" % [tag, label_text("MagongStallWallet")])
			ok(app.session.calls.is_empty(), "%s opening sends nothing" % tag)
			ok(app.sound.cues == ["action"], "%s opening plays the existing panel cue (%s)" % [tag, str(app.sound.cues)])
			ok(app.modal.find_children("MagongStallBuy", "Button", true, false).size() == 1, "%s exactly one buy button" % tag)
			ok(label_text("MagongResult") == "" and not (app.modal_feedback.visible and app.modal_feedback.text != ""), "%s starts with no result line" % tag)
			if bool(entry[2]):
				ok(enabled("MagongStallBuy") and label_text("MagongStallClosed") == "", "%s buy enabled, not closed" % tag)
				ok(focus_name() == "MagongStallBuy", "%s initial focus on buy (%s)" % [tag, focus_name()])
			else:
				ok(not shown("MagongStallBuy") and label_text("MagongStallClosed") == Rules.STALL_CLOSED, "%s buy hidden, closed notice shown" % tag)
				ok(Rules.STALL_CLOSED.contains(Rules.STALL_HOURS), "closed notice carries the hours")
				ok(label_text("MagongStallTalk") != "", "%s dialogue stays readable when closed" % tag)
				ok(focus_name().begins_with("關閉"), "%s initial focus on close (%s)" % [tag, focus_name()])
			if t == cases[0][1] or t == cases[4][1]:
				await fit("%s %s" % [tag, "open" if bool(entry[2]) else "closed"])

func test_buy(year: int) -> void:
	for id in Rules.STALL_IDS:
		var offer := Rules.stall_offer(id, year)
		set_snapshot(stamp(year, 16, 1200), 500)
		app.session.calls.clear()
		await open_stall(id)
		var before: Dictionary = app.session.snapshot.duplicate(true)
		(node("MagongStallBuy") as Button).pressed.emit()
		await frames()
		ok(app.session.calls.size() == 1, "%s one press sends one action" % id)
		ok(app.session.calls[0][0] == Rules.ACTION and app.session.calls[0][1] == Rules.stall_cell(id) and app.session.calls[0][2] == "buy:" + id, "%s sends buy:%s at the stall cell (%s)" % [id, id, str(app.session.calls[0])])
		ok(app.modal.has_meta(UI.PENDING) and not enabled("MagongStallBuy"), "%s pending disables the button" % id)
		(node("MagongStallBuy") as Button).pressed.emit()
		UI._send_buy(app)
		await frames()
		ok(app.session.calls.size() == 1, "%s pending blocks a second send" % id)
		ok(app.session.snapshot == before, "%s no optimistic coin/inventory change" % id)
		# 失敗答覆
		app.sound.cues.clear()
		var fail := "走近小攤再買。"
		UI.handle_result(app, int(app.modal.get_meta(UI.PENDING, 0)), UI.ACTION, {"ok": false, "message": fail})
		await frames()
		ok(label_text("MagongResult") == fail and visible_result_labels(fail) == 1, "%s failure shows exactly one result line" % id)
		ok(app.sound.cues == ["notice"] and not app.modal.has_meta(UI.PENDING) and enabled("MagongStallBuy"), "%s failure plays notice and re-enables" % id)
		# 成功答覆（等同伺服器已扣款：以新快照反映錢包）
		(node("MagongStallBuy") as Button).pressed.emit()
		await frames()
		ok(app.session.calls.size() == 2 and app.session.calls[1][2] == "buy:" + id, "%s second purchase sends again after the answer" % id)
		ok(label_text("MagongResult") == "", "%s a new request clears the old result" % id)
		app.sound.cues.clear()
		var good := "你向%s買了%s，花了 %d 鈴幣。" % [str(offer.vendor), UI.item_name(str(offer.item)), int(offer.price)]
		UI.handle_result(app, int(app.modal.get_meta(UI.PENDING, 0)), UI.ACTION, {"ok": true, "message": good})
		set_snapshot(stamp(year, 16, 1200), 500 - int(offer.price))
		await frames()
		ok(label_text("MagongResult") == good and visible_result_labels(good) == 1, "%s success shows exactly one result line" % id)
		ok(app.sound.cues == ["reward"], "%s success plays the reward cue (%s)" % [id, str(app.sound.cues)])
		ok(label_text("MagongStallWallet").contains(str(500 - int(offer.price))), "%s wallet follows the new snapshot (%s)" % [id, label_text("MagongStallWallet")])
		ok(not label_text("MagongResult").contains("buy:") and not label_text("MagongResult").contains("("), "%s result line prints no internals" % id)
	# 逾時
	set_snapshot(stamp(year, 16, 1200), 500)
	await open_stall("rice")
	(node("MagongStallBuy") as Button).pressed.emit()
	await frames()
	UI._expire(app, int(app.modal.get_meta(UI.PENDING, 0)))
	await frames()
	ok(label_text("MagongResult") == UI.DEFAULT_FAIL and enabled("MagongStallBuy"), "pending timeout shows the default failure and re-enables")
	# 過期答覆（序號不符）被忽略
	UI.handle_result(app, 999, UI.ACTION, {"ok": true, "message": "stale"})
	ok(label_text("MagongResult") == UI.DEFAULT_FAIL, "an unrelated sequence is ignored")

func test_stale(year: int) -> void:
	set_snapshot(stamp(year, 17, 1319), 300)
	app.session.calls.clear()
	await open_stall("tea")
	ok(enabled("MagongStallBuy") and focus_name() == "MagongStallBuy", "tea open at 21:59")
	set_snapshot(stamp(year, 17, 1320), 300)
	await frames(2)
	ok(not shown("MagongStallBuy") and label_text("MagongStallClosed") == Rules.STALL_CLOSED, "an open panel flips to closed at 22:00")
	ok(label_text("MagongStallTalk") != "" and focus_name().begins_with("關閉"), "closed panel keeps the dialogue and moves focus to close (%s)" % focus_name())
	UI._send_buy(app)
	ok(app.session.calls.is_empty(), "a stale buy sends nothing")
	# 只有本機時鐘過了 22:00、公開階段尚未更新
	set_snapshot(stamp(year, 16, 1200), 300)
	await open_stall("craft")
	app.session.snapshot["time"] = float(stamp(year, 16, 1320))
	UI.refresh_open(app)
	await frames(2)
	ok(not shown("MagongStallBuy") and label_text("MagongStallClosed") == Rules.STALL_CLOSED, "local clock past 22:00 closes the panel even with a stale public phase")
	# 在小攤開門時 pending 中被打烊：答覆仍顯示
	set_snapshot(stamp(year, 16, 1300), 300)
	app.session.calls.clear()
	await open_stall("rice")
	(node("MagongStallBuy") as Button).pressed.emit()
	await frames()
	set_snapshot(stamp(year, 16, 1320), 300)
	var closed_msg := Rules.STALL_CLOSED
	UI.handle_result(app, int(app.modal.get_meta(UI.PENDING, 0)), UI.ACTION, {"ok": false, "message": closed_msg})
	await frames()
	ok(label_text("MagongResult") == closed_msg, "server closed answer is shown as the single result line")
	ok(visible_result_labels(closed_msg) == 2, "closed notice and result line are separate labels (%d)" % visible_result_labels(closed_msg))

func run() -> void:
	create_timer(170.0).timeout.connect(func():
		ok(false, "stalls ui test watchdog")
		finish())
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	app = StubApp.new()
	app.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(app)
	app.session.snapshot = {}
	await frames()
	test_pure()
	# 沒有快照也不當機，且視為打烊
	await open_stall("rice")
	ok(not shown("MagongStallBuy") and label_text("MagongStallClosed") == Rules.STALL_CLOSED, "no snapshot -> closed, buy hidden")
	app._close_modal()
	for extent: Vector2i in [Vector2i(1024, 640), Vector2i(1280, 800)]:
		root.size = extent
		var year := 1 if extent.x == 1024 else 2
		await frames()
		await test_stalls(year)
		await test_buy(year)
		await test_stale(year)
		app._close_modal()
	finish()
