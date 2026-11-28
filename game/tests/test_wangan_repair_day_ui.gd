extends SceneTree
## 望安・風停後的修繕小日面板的獨立 UI 測試（headless）。面板掛在極小的 stub app（modal / hud / label / button /
## session / sound / view）上，快照是「手寫的契約形狀」（不呼叫規則函式）：
## upcoming / gust / waiting / open / 完成但 14:00 前 / 14:00 點心 / closing / closed / 第 2 年。
## stub sound 記錄每個 play_cue；每顆按鈕都真的按下去，伺服器答覆由測試手動回灌 handle_result。
## Run: Godot --headless --path game --script res://tests/test_wangan_repair_day_ui.gd -- --village-art-preview
const Rules = preload("res://scripts/wangan_repair_day.gd")
const UI = preload("res://scripts/wangan_repair_day_ui.gd")

var checks := 0
var failures := 0
var finished := false
var app

class StubSound extends Node:
	var cues: Array = []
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
	var hud := Control.new()
	func _init() -> void:
		add_child(sound)
		add_child(hud)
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
	print("WANGAN_REPAIR_UI checks=%d failures=%d exit=%d" % [checks, failures, code])
	quit(code)

# ------------------------------------------------------------------ fixtures --

const SITES := {"sign": [36, 41], "vane": [40, 43], "shed": [35, 45], "rope0": [33, 39], "rope1": [39, 47], "rope2": [42, 41]}

func frames(n: int = 2) -> void:
	for i in n:
		await process_frame

## 契約 public_view 形狀（無人名）。o 覆寫頂層欄位。
func pub_fx(phase: String, o := {}) -> Dictionary:
	var working: bool = phase in ["open", "closing"]
	var p := {
		"year": 1, "phase": phase, "minute": 600 if phase == "open" else 1090, "gust": phase == "gust", "announced": phase != "upcoming",
		"open_label": "夏 11 日", "wind_doy": 21, "open_doy": 24, "wind_day": 21, "open_day": 24, "open_minute": 540, "close_minute": 1080,
		"snack_minute": 840, "snack_close_minute": 1110, "sites": SITES.duplicate(true),
		"sign": {"done": false, "tilted": phase in ["gust", "waiting", "open", "closing"], "color": "faded"},
		"ropes": ["ground", "ground", "ground"] if phase in ["gust", "waiting", "open", "closing"] else ["none", "none", "none"],
		"vane": {"done": false, "spins": 0}, "complete": false, "snack": false, "snack_count": 0, "helpers": 0, "pennants": working, "history": [],
	}
	p.merge(o, true)
	return p

func own_fx(phase: String, o := {}) -> Dictionary:
	var v := {"year": 1, "phase": phase, "carrying": -1, "this_year": {}, "journal": [], "unlocked": false,
		"can": {"sign": phase == "open", "rope_take": phase == "open", "rope_set": false, "vane": phase == "open", "snack": false, "watch": phase in ["open", "closing"]}}
	v.merge(o, true)
	return v

func complete_pub(phase: String, minute: int, snack_open: bool) -> Dictionary:
	return pub_fx(phase, {"minute": minute, "sign": {"done": true, "tilted": false, "color": "sea_blue"}, "ropes": ["stowed", "stowed", "stowed"],
		"vane": {"done": true, "spins": 3}, "complete": true, "snack": snack_open, "helpers": 2, "snack_count": 1 if snack_open else 0})

func set_snapshot(pub: Dictionary, own: Dictionary) -> void:
	app.session.snapshot = {"region_id": "home", "picnic": true, Rules.PUBLIC_KEY: pub, Rules.VIEW_KEY: own, "players": {"me": {"x": 36.5, "y": 42.5}}}
	UI.refresh_open(app)

func node(id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_instance_valid(app.modal) else null

func hud_node(id: String) -> Control:
	return app.hud.find_child(id, true, false) as Control

func shown(id: String) -> bool:
	var c := node(id)
	return c != null and c.is_visible_in_tree()

func enabled(id: String) -> bool:
	var b := node(id) as Button
	return b != null and b.is_visible_in_tree() and not b.disabled

func disabled_visible(id: String) -> bool:
	var b := node(id) as Button
	return b != null and b.is_visible_in_tree() and b.disabled

func label_text(id: String) -> String:
	var l := node(id) as Label
	return l.text if l != null and l.visible else ""

func cues() -> Array:
	return app.sound.cues

func open_site(site: String) -> void:
	UI.open(app, site)
	await frames(3)

func last_call() -> Array:
	return app.session.calls[app.session.calls.size() - 1] if not app.session.calls.is_empty() else []

## 真的按下去；回傳送出的 extra（沒送出則 ""）。
func press(id: String, from_hud := false) -> String:
	var b := (hud_node(id) if from_hud else node(id)) as Button
	if not ok(b != null and b.is_visible_in_tree() and not b.disabled, "button %s is visible and enabled" % id):
		return ""
	var before: int = app.session.calls.size()
	b.pressed.emit()
	await frames()
	if app.session.calls.size() == before:
		return ""
	return str(app.session.calls[app.session.calls.size() - 1][2])

func answer(reply: Dictionary) -> void:
	UI.handle_result(app, int(app.get_meta(UI.PENDING, 0)), UI.ACTION, reply)
	await frames()

func fit(label: String) -> void:
	await frames(3)
	var view := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var rect: Rect2 = app.modal.get_global_rect()
	ok(view.encloses(rect.grow(-0.5)), "%s modal fits %s (%s)" % [label, str(view.size), str(rect)])
	var outer := app.modal.find_child("ModalScroll", true, false) as Control
	var content := app.modal.find_child("ModalContent", true, false) as Control
	ok(content.get_combined_minimum_size().y <= outer.size.y + 2.0, "%s needs no scrolling (%.0f in %.0f)" % [label, content.get_combined_minimum_size().y, outer.size.y])
	for b in app.modal.find_children("Repair*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree():
			ok(rect.grow(1.0).encloses(button.get_global_rect()), "%s button %s inside the panel" % [label, button.name])

func resize(extent: Vector2i, reduced: bool) -> void:
	root.size = extent
	app.size = Vector2(extent)
	app.hud.size = Vector2(extent)
	app.view.reduced_motion = reduced
	app.sound.reduced_motion = reduced
	await frames(2)

# --------------------------------------------------------------------- tests --

func test_phases() -> void:
	# upcoming
	set_snapshot(pub_fx("upcoming"), own_fx("upcoming"))
	await open_site("sign")
	ok(label_text("RepairStatus").contains(Rules.TEXT.upcoming), "upcoming panel explains the festival (%s)" % label_text("RepairStatus"))
	ok(disabled_visible("RepairSignButton"), "upcoming: the sign button is visible but disabled")
	ok(hud_node("RepairTracker") == null or not hud_node("RepairTracker").visible, "no tracker outside the working phases")
	# gust: why closed + open date
	set_snapshot(pub_fx("gust"), own_fx("gust"))
	ok(label_text("RepairStatus").contains("港邊正在吹強風") and label_text("RepairStatus").contains("夏 11 日"), "gust panel says why it is closed and names the open date (%s)" % label_text("RepairStatus"))
	ok(disabled_visible("RepairSignButton"), "gust: the sign button is disabled")
	await fit("gust sign")
	# waiting: summer day number from open_doy
	set_snapshot(pub_fx("waiting"), own_fx("waiting"))
	ok(label_text("RepairStatus").contains("夏 11 日 09:00"), "waiting names the open day (%s)" % label_text("RepairStatus"))
	# closed
	set_snapshot(pub_fx("closed"), own_fx("closed"))
	ok(label_text("RepairStatus").contains("今年的修繕小日結束了") and disabled_visible("RepairSignButton"), "closed panel says it is over")
	await open_site("shed")
	for id in ["RepairRopeSet", "RepairSnack", "RepairWatch"]:
		ok(disabled_visible(id), "closed shed: %s visible but disabled" % id)
	# 不能無聲：gust/waiting 的提示不重複 phase 行，但 reason 文字存在於面板
	set_snapshot(pub_fx("open"), own_fx("open"))
	ok(enabled("RepairWatch") and disabled_visible("RepairRopeSet") and disabled_visible("RepairSnack"), "open shed: watch enabled, set/snack disabled")
	ok(label_text("RepairReason").contains(Rules.TEXT.no_rope), "open shed: no-rope reason shown (%s)" % label_text("RepairReason"))
	ok(label_text("RepairReason").contains("還差 3 項"), "open shed: snack needs three works (%s)" % label_text("RepairReason"))
	ok(label_text("RepairTrackerLine").contains("招牌 ✗") and label_text("RepairTrackerLine").contains("繩具 0/3"), "panel tracker line (%s)" % label_text("RepairTrackerLine"))
	var tracker := hud_node("RepairTracker") as Label
	ok(tracker != null and tracker.visible and tracker.text.contains("風向標 ✗"), "HUD tracker appears on the open day")
	# 完成但 14:00 前
	set_snapshot(complete_pub("open", 780, false), own_fx("open", {"this_year": {"sign": true, "ropes": 3, "vane": true}}))
	ok(disabled_visible("RepairSnack") and label_text("RepairReason").contains(Rules.TEXT.snack_early), "complete before 14:00: snack waits with a reason (%s)" % label_text("RepairReason"))
	ok(label_text("RepairShedInfo").contains("3/3"), "shed info shows 3/3 coils (%s)" % label_text("RepairShedInfo"))
	# 14:00 點心
	set_snapshot(complete_pub("open", 840, true), own_fx("open", {"this_year": {"sign": true, "ropes": 3, "vane": true}}))
	ok(enabled("RepairSnack"), "complete at 14:00: snack enabled")
	ok(label_text("RepairSnackLine").contains(str(Rules.SNACK_LINES[0][0]).substr(0, 6)), "year 1 snack lines shown (%s)" % label_text("RepairSnackLine"))
	await fit("open shed snack")
	# closing：只剩點心與旁觀
	set_snapshot(complete_pub("closing", 1090, true), own_fx("closing", {"this_year": {"sign": true, "ropes": 3, "vane": true}}))
	ok(enabled("RepairSnack") and enabled("RepairWatch") and disabled_visible("RepairRopeSet"), "closing: snack and watch only")
	set_snapshot(pub_fx("closing"), own_fx("closing"))
	await open_site("sign")
	ok(disabled_visible("RepairSignButton"), "closing: sign refused in the UI")
	# year 2: different snack lines and colour
	set_snapshot(complete_pub("open", 900, true).merged({"year": 2, "sign": {"done": true, "tilted": false, "color": "coral"}}, true), own_fx("open", {"year": 2, "this_year": {"sign": true}}))
	await open_site("shed")
	ok(label_text("RepairSnackLine").contains(str(Rules.SNACK_LINES[1][0]).substr(0, 6)), "year 2 uses the second snack lines (%s)" % label_text("RepairSnackLine"))

func test_buttons() -> void:
	# sign
	set_snapshot(pub_fx("open"), own_fx("open"))
	await open_site("sign")
	var focus_owner: Control = app.modal.get_viewport().gui_get_focus_owner()
	ok(focus_owner != null and focus_owner.name == "RepairSignButton", "focus is forced onto the sign button on open (%s)" % str(focus_owner))
	var sv := node("RepairSignView") as UI.SignView
	ok(sv != null and sv.tilted and is_equal_approx(sv.angle(), UI.TILT_DEGREES), "sign starts tilted at -24 degrees (%s)" % str(sv.angle() if sv != null else 0))
	sv.manual = true
	var extra := await press("RepairSignButton")
	ok(extra == "sign" and last_call()[0] == UI.ACTION and last_call()[1] == Vector2i(36, 41), "sign sends 'sign' at the sign cell (%s)" % str(last_call()))
	ok(sv.preview and is_equal_approx(sv.angle(), UI.TILT_DEGREES), "pressing starts the local settle from -24 (%s)" % str(sv.angle()))
	sv.advance(0.3)
	ok(sv.angle() < 0.0 and sv.angle() > UI.TILT_DEGREES, "mid settle angle between tilt and upright (%s)" % str(sv.angle()))
	sv.advance(0.5)
	ok(is_equal_approx(sv.angle(), 0.0), "settle ends upright")
	await answer({"ok": true, "message": "招牌扶正了。", "event": "sign"})
	ok(cues().has("wangan_sign_tap"), "ok sign result plays wangan_sign_tap (%s)" % str(cues()))
	set_snapshot(pub_fx("open", {"sign": {"done": true, "tilted": false, "color": "sea_blue"}}), own_fx("open"))
	ok(sv.color_id == "sea_blue" and not sv.tilted, "the authoritative snapshot supplies the colour")
	ok(disabled_visible("RepairSignButton") and label_text("RepairReason").contains(Rules.TEXT.sign_done), "done sign: disabled with the reason")
	# 失敗：預覽退回傾斜
	set_snapshot(pub_fx("open"), own_fx("open"))
	var extra_f := await press("RepairSignButton")
	ok(extra_f == "sign", "second press sends again")
	await answer({"ok": false, "message": Rules.TEXT.far})
	ok(label_text("RepairResult") == Rules.TEXT.far and not sv.preview and is_equal_approx(sv.angle(), UI.TILT_DEGREES), "a refusal shows the server text and the sign tilts back")
	# rope panel: take at the right cell
	await open_site("rope1")
	ok(enabled("RepairRopeTake") and not shown("RepairRopeDrop"), "rope panel: take enabled, drop hidden when empty-handed")
	var take := await press("RepairRopeTake")
	ok(take == "rope_take:1" and last_call()[1] == Vector2i(39, 47), "rope_take:1 at the rope1 cell (%s)" % str(last_call()))
	var before := cues().size()
	await answer({"ok": true, "message": "拿起繩具。", "event": "rope_take"})
	ok(cues().size() == before + 1 and cues()[cues().size() - 1] == "action", "rope_take plays the generic cue")
	set_snapshot(pub_fx("open", {"ropes": ["ground", "carried", "ground"]}), own_fx("open", {"carrying": 1}))
	ok(disabled_visible("RepairRopeTake") and label_text("RepairReason").contains(Rules.TEXT.carrying), "carrying: take disabled with the reason")
	ok(enabled("RepairRopeDrop"), "carrying: drop visible on the panel")
	var ind := hud_node("RepairCarryIndicator") as Control
	ok(ind != null and ind.visible, "HUD carry indicator visible while carrying")
	var ind_text := ind.find_child("RepairCarryText", true, false) as Label
	ok(ind_text != null and ind_text.text == "搬著繩具 → 繩具棚", "indicator text (%s)" % (ind_text.text if ind_text != null else ""))
	var hud_drop := hud_node("RepairRopeDrop") as Button
	ok(hud_drop != null and hud_drop.visible and not hud_drop.disabled, "HUD carry indicator carries a visible drop button")
	var drop := await press("RepairRopeDrop", true)
	ok(drop == "rope_drop" and last_call()[1] == Vector2i(35, 45), "HUD drop sends rope_drop at the shed cell (%s)" % str(last_call()))
	await answer({"ok": true, "message": "放下繩具。", "event": "rope_drop"})
	set_snapshot(pub_fx("open"), own_fx("open"))
	ok(not hud_node("RepairCarryIndicator").visible, "indicator hides once the coil is dropped")
	# 另一捆被別人拿著：撿不到
	set_snapshot(pub_fx("open", {"ropes": ["ground", "carried", "ground"]}), own_fx("open"))
	ok(disabled_visible("RepairRopeTake") and label_text("RepairReason").contains(Rules.TEXT.rope_gone), "someone else carries it: rope_gone (%s)" % label_text("RepairReason"))
	# shed: set / watch
	set_snapshot(pub_fx("open", {"ropes": ["ground", "carried", "ground"]}), own_fx("open", {"carrying": 1}))
	await open_site("shed")
	ok(enabled("RepairRopeSet") and enabled("RepairRopeDrop"), "shed with a coil: set and drop enabled")
	var set_extra := await press("RepairRopeSet")
	ok(set_extra == "rope_set" and last_call()[1] == Vector2i(35, 45), "rope_set at the shed cell")
	await answer({"ok": true, "message": "繩具掛好了。", "event": "rope_set"})
	ok(cues().has("wangan_rope_set"), "rope_set plays wangan_rope_set")
	var panel_drop := await press("RepairRopeDrop")
	ok(panel_drop == "rope_drop", "the shed panel drop sends rope_drop")
	await answer({"ok": true, "message": "放下繩具。", "event": "rope_drop"})
	var watch := await press("RepairWatch")
	ok(watch == "watch" and last_call()[1] == Vector2i(35, 45), "watch at the shed cell")
	await answer({"ok": true, "message": "你在棚下看大家修。", "event": "watch"})
	# 重複按（pending 期間）不送第二次
	var n_calls: int = app.session.calls.size()
	var b := node("RepairWatch") as Button
	b.pressed.emit()
	b.pressed.emit()
	await frames()
	ok(app.session.calls.size() == n_calls + 1, "pending request blocks a double send (%d -> %d)" % [n_calls, app.session.calls.size()])
	await answer({"ok": true, "message": "ok", "event": "watch"})
	# vane
	await open_site("vane")
	var vv := node("RepairVaneView") as UI.VaneView
	vv.manual = true
	var vane := await press("RepairVaneCrank")
	ok(vane == "vane" and last_call()[1] == Vector2i(40, 43), "vane at the vane cell")
	ok(vv.crank_left > 0.0, "local crank animation starts")
	var t0 := vv.t
	vv.advance(0.5)
	ok(vv.t > t0 + 1.0 and vv.crank_left < UI.CRANK_SECONDS, "crank speeds the vane up")
	await answer({"ok": true, "message": "風向標轉了。", "event": "vane"})
	ok(cues().has("wangan_vane"), "vane plays wangan_vane")
	set_snapshot(pub_fx("open", {"vane": {"done": true, "spins": 2}}), own_fx("open"))
	ok(label_text("RepairVaneSpins").contains("2 次"), "spins count shown (%s)" % label_text("RepairVaneSpins"))
	# snack
	set_snapshot(complete_pub("open", 860, true), own_fx("open", {"this_year": {"sign": true, "ropes": 3, "vane": true}}))
	await open_site("shed")
	var snack := await press("RepairSnack")
	ok(snack == "snack" and last_call()[1] == Vector2i(35, 45), "snack at the shed cell")
	await answer({"ok": true, "message": "點心好吃。", "event": "snack"})
	ok(cues().has("wangan_snack"), "snack plays wangan_snack")
	set_snapshot(complete_pub("open", 860, true), own_fx("open", {"this_year": {"sign": true, "ropes": 3, "vane": true, "snack": true}}))
	var coda := app.hud.get_node_or_null("RepairCoda") as Label
	ok(coda != null and coda.visible and coda.text == UI.CODA_BANNER_TEXT, "the coda shows after the own snack")
	coda.visible = false
	set_snapshot(complete_pub("open", 861, true), own_fx("open", {"this_year": {"sign": true, "ropes": 3, "vane": true, "snack": true}}))
	ok(not coda.visible, "the coda shows once per year")
	ok(enabled("RepairSnack"), "a repeat snack stays pressable (server answers snack_again)")
	set_snapshot(complete_pub("open", 862, true).merged({"year": 2}, true), own_fx("open", {"year": 2, "this_year": {"snack": true}}))
	ok(coda.visible, "year 2 shows its own coda")
	# 逾時沒有答覆：pending 會自己釋放
	app.set_meta(UI.PENDING, 99)
	UI._expire(app, 99)
	ok(not app.has_meta(UI.PENDING), "an unanswered request expires")

func test_banner_and_coda_close() -> void:
	app.remove_meta(UI.GUST_SEEN_META)
	var old: Node = app.hud.get_node_or_null("RepairGustBanner")
	if old != null:
		old.queue_free()
		await frames()
	set_snapshot(pub_fx("gust"), own_fx("gust"))
	var banner := app.hud.get_node_or_null("RepairGustBanner") as Label
	ok(banner != null and banner.visible and banner.text == UI.GUST_BANNER_TEXT, "the gust banner shows on the gust day")
	banner.visible = false
	set_snapshot(pub_fx("gust"), own_fx("gust"))
	ok(not banner.visible, "the gust banner shows once per gust day per client")
	set_snapshot(pub_fx("gust", {"year": 2, "wind_day": 78}), own_fx("gust", {"year": 2}))
	ok(banner.visible, "the next year's gust day shows the banner again")
	banner.visible = false
	set_snapshot(pub_fx("waiting"), own_fx("waiting"))
	ok(not banner.visible, "no banner on other phases")
	await resize(Vector2i(1024, 640), true)
	app.remove_meta(UI.GUST_SEEN_META)
	set_snapshot(pub_fx("gust"), own_fx("gust"))
	ok(banner.visible and is_equal_approx(banner.modulate.a, 1.0), "reduced motion: a static banner (no fade)")
	await resize(Vector2i(1280, 800), false)
	# closing/closed with a journal entry also gives the coda once
	app.remove_meta(UI.CODA_SEEN_META)
	var c := app.hud.get_node_or_null("RepairCoda") as Label
	if c != null:
		c.visible = false
	set_snapshot(pub_fx("closed", {"year": 3}), own_fx("closed", {"year": 3, "this_year": {"watch": true}}))
	c = app.hud.get_node_or_null("RepairCoda") as Label
	ok(c != null and c.visible, "closed with this year's page shows the coda")
	c.visible = false
	app.remove_meta(UI.CODA_SEEN_META)
	set_snapshot(pub_fx("closed", {"year": 4}), own_fx("closed", {"year": 4}))
	ok(not c.visible, "closed without a page shows no coda")

func test_journal() -> void:
	var entries := [
		{"year": 3, "sign": true, "ropes": 2, "vane": true, "snack": true, "watch": false, "color": "kelp", "complete": true},
		{"year": 2, "sign": false, "ropes": 0, "vane": false, "snack": false, "watch": true, "color": "coral", "complete": false},
		{"year": 1, "sign": false, "ropes": 0, "vane": false, "snack": true, "watch": false, "color": "sea_blue", "complete": false},
		{"year": 0, "sign": true, "ropes": 0, "vane": false, "snack": false, "watch": false, "color": "faded", "complete": false},
	]
	# locked
	set_snapshot(pub_fx("closed"), own_fx("closed"))
	await open_site("shed")
	ok(enabled("RepairJournalButton"), "the journal button is visible on every site")
	await press("RepairJournalButton")
	ok(shown("RepairJournalPanel") and label_text("RepairJournalStatus") == UI.LOCKED_TEXT, "locked journal says why (%s)" % label_text("RepairJournalStatus"))
	ok(not shown("RepairStoryReplay") and disabled_visible("RepairStorySkip") and disabled_visible("RepairStoryReplayAgain"), "locked: replay hidden, buttons disabled")
	await fit("locked journal")
	# unlocked, animated
	set_snapshot(pub_fx("closed"), own_fx("closed", {"unlocked": true, "journal": entries}))
	var story := node("RepairStoryReplay") as UI.StoryView
	ok(story != null and story.visible and not story.snap and story.playing, "unlocked: the 4-frame replay plays")
	story.manual = true
	story.set_process(false)
	ok(story.frame_index() == 0 and label_text("RepairStoryCaption").contains(str(Rules.STORY_CAPTIONS[0])), "frame 0 caption (%s)" % label_text("RepairStoryCaption"))
	story.advance(UI.STORY_SECONDS + 0.1)
	ok(story.frame_index() == 1 and label_text("RepairStoryCaption").contains(str(Rules.STORY_CAPTIONS[1])), "frame 1 after one frame time (%s)" % label_text("RepairStoryCaption"))
	story.advance(UI.STORY_SECONDS)
	ok(story.frame_index() == 2 and label_text("RepairStoryCaption").contains(str(Rules.STORY_CAPTIONS[2])), "frame 2")
	ok(enabled("RepairStorySkip"), "skip is enabled while playing")
	await press("RepairStorySkip")
	ok(story.frame_index() == 3 and not story.playing and label_text("RepairStoryCaption").contains(str(Rules.STORY_CAPTIONS[3])), "skip jumps to the last frame and stops")
	ok(disabled_visible("RepairStorySkip"), "skip disabled once finished")
	await press("RepairStoryReplayAgain")
	ok(story.playing and story.frame_index() == 0, "replay again restarts from frame 0")
	story.advance(UI.STORY_SECONDS * 4.0 + 1.0)
	ok(story.frame_index() == 3 and not story.playing, "playback ends on the 4th frame")
	var rows_text := label_text("RepairJournalLine0") + label_text("RepairJournalLine1") + label_text("RepairJournalLine2")
	ok(label_text("RepairJournalLine0").contains("修繕") and label_text("RepairJournalLine0").contains("海藻綠"), "worker row (%s)" % label_text("RepairJournalLine0"))
	ok(label_text("RepairJournalLine1").contains("旁觀") and label_text("RepairJournalLine1").contains("珊瑚紅"), "watcher row (%s)" % label_text("RepairJournalLine1"))
	ok(label_text("RepairJournalLine2").contains("點心") and label_text("RepairJournalLine2").contains("海藍"), "snack-only row (%s)" % label_text("RepairJournalLine2"))
	ok(shown("RepairJournalSwatch0") and (node("RepairJournalSwatch0") as ColorRect).color == Rules.COLOR_VALUES.kelp, "swatch uses the year's colour")
	ok(shown("RepairJournalMore") and not rows_text.contains(pid_text()), "a fourth year folds into a count and no names appear")
	ok(label_text("RepairCoda") == "", "coda text hidden until asked")
	await press("RepairCodaButton")
	ok(label_text("RepairCoda") == Rules.CODA, "the coda can be reopened from the journal")
	await fit("journal 1280")
	var story_button := node("RepairStoryPanel") as Button
	ok(story_button != null and story_button.visible, "the large replay button is visible")
	# reduced motion: 静態 2x2
	await resize(Vector2i(1024, 640), true)
	set_snapshot(pub_fx("closed"), own_fx("closed", {"unlocked": true, "journal": entries}))
	await press("RepairStoryReplayAgain")
	story = node("RepairStoryReplay") as UI.StoryView
	ok(story.snap and not story.playing, "reduced motion: static 2x2 grid, nothing plays")
	ok(label_text("RepairStoryCaption").contains(str(Rules.STORY_CAPTIONS[0])) and label_text("RepairStoryCaption").contains(str(Rules.STORY_CAPTIONS[3])), "reduced motion: all four captions are shown")
	ok(disabled_visible("RepairStorySkip"), "reduced motion: nothing to skip")
	await fit("journal 1024 reduced")
	# back button
	await press("RepairJournalBack")
	ok(UI.is_open(app) and node("RepairJournalPanel") == null and node("RepairRopeSet") != null, "back returns to the shed panel")
	await resize(Vector2i(1280, 800), false)

func pid_text() -> String:
	return "me-token"

func test_fit_and_misc() -> void:
	for extent: Vector2i in [Vector2i(1024, 640), Vector2i(1280, 800)]:
		await resize(extent, extent.x == 1024)
		set_snapshot(pub_fx("open"), own_fx("open"))
		for site in ["sign", "rope0", "vane", "shed"]:
			await open_site(site)
			await fit("%s %s" % [site, str(extent)])
		set_snapshot(pub_fx("open", {"ropes": ["ground", "carried", "ground"]}), own_fx("open", {"carrying": 1}))
		await open_site("shed")
		await fit("carrying shed %s" % str(extent))
		set_snapshot(complete_pub("open", 900, true), own_fx("open", {"this_year": {"sign": true, "snack": true}}))
		await fit("snack shed %s" % str(extent))
		var ind := hud_node("RepairTracker") as Control
		ok(ind != null and ind.visible and Rect2(Vector2.ZERO, Vector2(extent)).encloses(ind.get_global_rect()), "tracker is inside the %s window" % str(extent))
	# 站點點位
	var pts := UI.points({"region_id": "home", "picnic": true, Rules.PUBLIC_KEY: pub_fx("open", {"ropes": ["ground", "stowed", "carried"]})})
	ok(pts.has("wangan_repair:sign") and pts.has("wangan_repair:vane") and pts.has("wangan_repair:shed") and pts.has("wangan_repair:rope0"), "interaction points: sign, vane, shed and a ground coil")
	ok(not pts.has("wangan_repair:rope1") and not pts.has("wangan_repair:rope2"), "stowed/carried coils have no interaction point")
	ok(pts["wangan_repair:shed"] == Vector2(35.5, 45.5), "points sit at the cell centres")
	ok(UI.points({"region_id": "lukang", "picnic": true, Rules.PUBLIC_KEY: pub_fx("open")}).is_empty(), "no points outside home")
	ok(UI.points({"region_id": "home", "picnic": false, Rules.PUBLIC_KEY: pub_fx("open")}).is_empty(), "no points before the picnic")
	ok(UI.site_cell({}, "shed") == Rules.SITE_FALLBACK.shed, "site_cell falls back to the protected cell when the snapshot has none")
	ok(UI.cue_for("sign") == "wangan_sign_tap" and UI.cue_for("vane") == "wangan_vane" and UI.cue_for("snack") == "wangan_snack" and UI.cue_for("rope_set") == "wangan_rope_set", "cue table follows the contract")
	ok(UI.cue_for("rope_take") == "action" and UI.cue_for("nonsense") == "", "generic cue for take/drop/watch")
	# 美術缺檔時也能開
	ok(UI.extra_for("rope_take", 2) == "rope_take:2" and UI.extra_for("nope") == "", "extra strings")

func run() -> void:
	create_timer(200.0).timeout.connect(func():
		ok(false, "ui test watchdog")
		finish())
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	app = StubApp.new()
	root.add_child(app)
	await resize(Vector2i(1280, 800), false)
	await test_phases()
	await test_buttons()
	await test_banner_and_coda_close()
	await test_journal()
	await test_fit_and_misc()
	finish()
