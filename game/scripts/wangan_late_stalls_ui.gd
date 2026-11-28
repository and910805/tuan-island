extends RefCounted
## 望安晚班小攤的玩家面板：點心攤／修物攤／舊物攤三站，加上日曆的唯讀入口與手帳裡的永久印章頁。
## 規則在 wangan_late_stalls.gd（World.WANGAN_LATE_STALLS）；這裡只讀自己的快照 "own_wangan_late_stalls"：
##   year, phase, stage(0..3), stamps(新到舊的年份), item/owner/story, stages(三站說明), snack, curios。
## 動作只有一種：站在修物攤旁、營業中，送 session.perform(ACTION, sites.repair, str(stage))，
## 成功與否只看伺服器答覆（沒有背包需求、不發物品）。本機只做一小段修理動作預覽，答覆回來才算數。
## open(app, station, from_calendar)：station ∈ snack / repair / curios / journal。
## 減少動態（app.view.reduced_motion）時動作預覽與印章落下都直接到位。
const Rules = preload("res://scripts/wangan_late_stalls.gd")
const ItemArt := preload("res://scripts/inventory_item_art.gd")
const CANOPY := preload("res://assets/life-art/festival-scenes/wangan-seed-fair-stall.png")

const LAYOUT := "wangan_late_stalls"
const STATION_META := "wls_station"
const BACK_META := "wls_back"
const CALENDAR_META := "wls_calendar"
const STAMPS_META := "wls_stamp_count"
const PENDING := "wls_pending"          # 掛在 app 上：面板關掉再開，也不會讓答覆對不上
const PAYLOAD := "wls_payload"
const RESULT_META := "wls_result"
const RESULT_OK_META := "wls_result_ok"
const PENDING_TIMEOUT := 8.0
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"
const NO_VIEW := "晚班小攤的資訊要回到望安家園才看得到。"
const STATIONS := ["snack", "repair", "curios"]
const LABEL_FALLBACK := {"snack": "點心攤", "repair": "修物攤", "curios": "舊物攤"}
const STEP_CUES := ["wangan_rope_set", "wangan_sign_tap", "wangan_vane"]
const PRESS_SECONDS := 0.7
const STAMP_SECONDS := 0.3
const INK := Color("5a3a22")
const GOOD := Color("3e664b")
const BAD := Color("9c4b32")
const STAMP_RED := Color("b5533c")
const TONES := {"snack": Color("e8b36a"), "repair": Color("9bb7c4"), "curios": Color("c9a0b8")}
const PROPS := {
	"snack": ["ginger_tea", "roasted_sweet_potato"],
	"curios": ["festival_memorial_bell", "egg_basket"],
}
const REPAIR_ITEMS := ["paper_tea_lamp", "festival_memorial_bell", "egg_basket"]

# ------------------------------------------------------------------ canvas --

## 攤位小畫面：攤棚（沿用秋種市集的攤棚圖）、桌上小物、三格進度、修理動作與年度印章。
class StallView extends Control:
	var station := "repair"
	var stage := 0
	var year := 1
	var moving_stage := 0
	var steps := 3
	var stamped := false
	var reduced := false
	var press_t := -1.0       # < 0：沒有動作在跑
	var stamp_t := -1.0

	func _init() -> void:
		name = "LateStallsView"
		custom_minimum_size = Vector2(0, 128)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		clip_contents = true
		set_process(false)

	func configure(new_station: String, new_stage: int, new_steps: int, is_stamped: bool, is_reduced: bool) -> void:
		station = new_station
		stage = new_stage
		steps = maxi(1, new_steps)
		stamped = is_stamped
		reduced = is_reduced
		if reduced:
			press_t = -1.0
			stamp_t = -1.0
			set_process(false)
		queue_redraw()

	func press() -> void:
		if reduced:
			return
		moving_stage = stage
		press_t = 0.0
		set_process(true)
		queue_redraw()

	func end_press() -> void:
		press_t = -1.0
		set_process(stamp_t >= 0.0)
		queue_redraw()

	func drop_stamp() -> void:
		if reduced:
			queue_redraw()
			return
		stamp_t = 0.0
		set_process(true)
		queue_redraw()

	func _process(delta: float) -> void:
		advance(delta)

	func advance(dt: float) -> void:
		if press_t >= 0.0:
			press_t += dt
			if press_t >= PRESS_SECONDS:
				press_t = -1.0
		if stamp_t >= 0.0:
			stamp_t += dt
			if stamp_t >= STAMP_SECONDS:
				stamp_t = -1.0
		if press_t < 0.0 and stamp_t < 0.0:
			set_process(false)
		queue_redraw()

	func bob() -> float:
		if press_t < 0.0:
			return 0.0
		return -3.0 * sin(clampf(press_t / PRESS_SECONDS, 0.0, 1.0) * PI * 3.0)

	func stamp_scale() -> float:
		if stamp_t < 0.0:
			return 1.0
		return lerpf(1.7, 1.0, clampf(stamp_t / STAMP_SECONDS, 0.0, 1.0))

	func _draw() -> void:
		if size.x < 8.0:
			return
		var cx := floorf(size.x / 2.0)
		draw_rect(Rect2(0, size.y - 10.0, size.x, 10), Color("e8cfa2"))
		var tone: Color = TONES.get(station, Color.WHITE)
		var cw := float(CANOPY.get_width()) * 2.0
		var ch := float(CANOPY.get_height()) * 2.0
		draw_texture_rect(CANOPY, Rect2(cx - cw - 14.0, size.y - ch - 12.0 + bob(), cw, ch), false, tone.lerp(Color.WHITE, 0.45))
		var props: Array = [REPAIR_ITEMS[posmod(year - 1, REPAIR_ITEMS.size())]] if station == "repair" else PROPS[station]
		for i in props.size():
			var texture := ItemArt.icon(props[i])
			if texture == null:continue
			var origin := Vector2(cx + 22.0 + i * 67.0, 48.0)
			if station == "repair" and press_t >= 0.0:
				origin += Vector2(bob() * (2.0 if moving_stage==1 else 0.4), bob() * (1.7 if moving_stage==2 else 0.55))
			draw_texture_rect(texture, Rect2(origin.round(), Vector2(64,64)), false, Color("fff1ba") if stamped else Color.WHITE)
		if station != "repair":return
		# 三格進度：已完成／目前這一站
		var pip := 12.0
		var gap := 8.0
		var total := float(steps) * pip + float(steps - 1) * gap
		var px := cx + 120.0 if size.x >= 520.0 else cx + 90.0
		var py := 20.0
		for i in steps:
			var r := Rect2(px + float(i) * (pip + gap) - total / 2.0, py, pip, pip)
			if stamped or i < stage:
				draw_rect(r, Color("3e664b"))
			elif i == stage:
				draw_rect(r, Color("efdfb9"))
				draw_rect(r, Color("5a3a22"), false, 2.0)
			else:
				draw_rect(r, Color("d8c7a0"))
		# 年度印章
		if stamped:
			var c := Vector2(px, 66.0)
			var k := stamp_scale()
			draw_circle(c, 22.0 * k, STAMP_RED)
			draw_circle(c, 17.0 * k, Color("efdfb9"))
			draw_circle(c, 12.0 * k, STAMP_RED)
			draw_rect(Rect2(c.x - 3.0 * k, c.y - 8.0 * k, 6.0 * k, 16.0 * k), Color("efdfb9"))
			draw_rect(Rect2(c.x - 8.0 * k, c.y - 3.0 * k, 16.0 * k, 6.0 * k), Color("efdfb9"))

# ------------------------------------------------------------ pure helpers --

static func _dict(v: Variant) -> Dictionary:
	return v if v is Dictionary else {}

static func _arr(v: Variant) -> Array:
	return v if v is Array else []

static func view_of(s: Dictionary) -> Dictionary:
	return _dict(s.get(Rules.VIEW_KEY, {}))

static func station_id(raw: String) -> String:
	if raw in STATIONS or raw == "journal":
		return raw
	return "repair"

static func label_of(station: String) -> String:
	return str(Rules.LABELS.get(station, LABEL_FALLBACK.get(station, station)))

static func stamps_of(v: Dictionary) -> Array:
	var out: Array = []
	for raw in _arr(v.get("stamps", [])):
		if raw is int or raw is float:
			out.append(int(raw))
	return out

static func stamped_this_year(v: Dictionary) -> bool:
	return stamps_of(v).has(int(v.get("year", 0))) or int(v.get("stage", 0)) >= Rules.MAX_STAGE

static func stage_of(v: Dictionary) -> int:
	return clampi(int(v.get("stage", 0)), 0, Rules.MAX_STAGE)

static func steps_of(v: Dictionary) -> Array:
	var out: Array = []
	for raw in _arr(v.get("stages", [])):
		out.append(str(raw))
	return out

## 玩家（自己）離修物攤中心是否在可互動距離內；只在家園、營業中才有站點。
static func near_repair(s: Dictionary, viewer: String) -> bool:
	if str(s.get("region_id", "home")) != "home":
		return false
	var cell: Variant = _dict(s.get(Rules.SITES_KEY,{})).get("repair")
	if not cell is Vector2i:
		return false
	var player: Dictionary = _dict(_dict(s.get("players", {})).get(viewer, {}))
	if player.is_empty():
		return false
	var at := Vector2(float(player.get("x", -999)), float(player.get("y", -999)))
	return at.distance_to(Vector2(cell as Vector2i) + Vector2(0.5, 0.5)) <= Rules.REACH

static func phase_line(v: Dictionary) -> String:
	match str(v.get("phase", "")):
		"open": return "營業中 · 21:00 收攤"
		"invite": return "冬 9 日傍晚 16:30，渡口會擺出晚班小攤。"
		"closed": return "第二晚 16:30 再開攤，修到一半的可以接著做。" if v.get("reopens",false) else "今年的晚班小攤收攤了，明年冬天再來。"
		"upcoming": return "晚班小攤在冬 9–10 日傍晚擺攤。"
	return NO_VIEW

## 這個動作現在為什麼按不了；空字串 = 可按。
static func reason(s: Dictionary, viewer: String) -> String:
	var v := view_of(s)
	if v.is_empty():
		return NO_VIEW
	if str(v.get("phase", "")) != "open":
		return phase_line(v)
	if stamped_this_year(v):
		return "今年的印章已經蓋好了，可以到手帳翻翻看。"
	if not near_repair(s, viewer):
		return "走到修物攤旁邊才能動手；這裡先看看就好。"
	return ""

static func journal_line(year: int) -> String:
	return "遊戲年 %d　晚班小攤印章" % year

static func step_cue(stage: int) -> String:
	return STEP_CUES[clampi(stage, 0, STEP_CUES.size() - 1)]

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout", "") == LAYOUT

static func _station(app) -> String:
	return str(app.modal.get_meta(STATION_META, "repair")) if is_open(app) else "repair"

static func _static_mode(app) -> bool:
	return bool(app.view.reduced_motion)

static func _node(app, id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_instance_valid(app.modal) else null

static func _text(app, id: String, value: String) -> void:
	var l := _node(app, id) as Label
	if l != null:
		if l.text != value:
			l.text = value
		l.visible = value != ""

static func _vis(app, id: String, visible: bool, disabled: bool = false) -> void:
	var b := _node(app, id) as Control
	if b == null:
		return
	b.visible = visible
	if b is Button:
		(b as Button).disabled = disabled

static func _flow(parent: Node, id: String) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.name = id
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 6)
	parent.add_child(f)
	return f

static func _label(app, parent: Node, id: String, size: int, dim: bool) -> Label:
	var l: Label = app.label("", size)
	l.name = id
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if dim:
		l.add_theme_color_override("font_color", INK)
	parent.add_child(l)
	return l

static func _button(app, parent: Node, id: String, caption: String, callback: Callable) -> Button:
	var b: Button = app.button(caption, callback)
	b.name = id
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 36)
	b.add_theme_font_size_override("font_size", 16)
	b.expand_icon = false
	parent.add_child(b)
	return b

static func open(app, station: String = "repair", from_calendar: bool = false) -> void:
	var sid := station_id(station)
	var back := ""
	if sid == "journal" and is_open(app):
		var here := _station(app)
		back = here if here != "journal" else str(app.modal.get_meta(BACK_META, ""))
	var body: VBoxContainer = app._open_modal(Rules.TITLE, false, true)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.hide()
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(STATION_META, sid)
	app.modal.set_meta(BACK_META, back)
	app.modal.set_meta(CALENDAR_META, from_calendar)
	app.modal.set_meta(STAMPS_META, stamps_of(view_of(app.session.snapshot)).size())
	body.add_theme_constant_override("separation", 6)
	if sid == "journal":
		_build_journal(app, body)
	else:
		_build_station(app, body, sid)
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.bind(app, true).call_deferred()

static func _build_station(app, body: VBoxContainer, sid: String) -> void:
	body.add_child(StallView.new())
	_label(app, body, "LateStallsStatus", 17, false)
	_label(app, body, "LateStallsInfo", 16, true)
	if sid == "repair":
		_label(app, body, "LateStallsStory", 15, true)
	_label(app, body, "LateStallsSteps", 15, true)
	_label(app, body, "LateStallsReason", 14, true)
	if sid == "repair":
		var acts := _flow(body, "LateStallsActions")
		_button(app, acts, "LateStallsRepair", "動手修一修", _queue_repair.bind(app, app.modal))
	_label(app, body, "LateStallsResult", 16, false)
	var nav := _flow(body, "LateStallsNav")
	for id: String in STATIONS:
		_button(app, nav, "LateStallsGo_" + id, label_of(id), open.bind(app, id, bool(app.modal.get_meta(CALENDAR_META, false))))
	_button(app, nav, "LateStallsJournalButton", "晚班手帳", open.bind(app, "journal", bool(app.modal.get_meta(CALENDAR_META, false))))

static func _build_journal(app, body: VBoxContainer) -> void:
	_label(app, body, "LateStallsJournalStatus", 17, false)
	var rows := VBoxContainer.new()
	rows.name = "LateStallsJournalRows"
	rows.add_theme_constant_override("separation", 3)
	body.add_child(rows)
	var nav := _flow(body, "LateStallsNav")
	_button(app, nav, "LateStallsJournalBack", "回到攤位", _back.bind(app))
	if app.has_method("_journal"):
		_button(app, nav, "LateStallsHandbook", "回到島民手冊", _to_handbook.bind(app))

static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var height := 580.0 if _station(app) == "repair" else 430.0
	var panel_size := Vector2(minf(620.0, bounds.x - 24.0), minf(height, bounds.y - 16.0))
	modal.size = panel_size
	modal.position = ((bounds - panel_size) / 2.0).floor()

# ------------------------------------------------------------------ actions --

static func _play(app, cue: String) -> void:
	if is_instance_valid(app) and app.sound != null and cue != "":
		app.sound.play_cue(cue)

static func _queue_repair(app, panel: Control) -> void:
	_press.bind(app, panel).call_deferred()

static func _press(app, panel: Control) -> void:
	if not is_instance_valid(app) or not is_instance_valid(panel) or app.modal != panel or app.has_meta(PENDING):
		return                      # 同一頁一次只送一個，連按不重送
	var s: Dictionary = app.session.snapshot
	if reason(s, app.session.own_id) != "":
		refresh_open(app)
		return
	var v := view_of(s)
	var stage := stage_of(v)
	var cell: Vector2i = s[Rules.SITES_KEY]["repair"]
	var sequence: int = app.session.counter + 1
	app.set_meta(PENDING, sequence)           # 先掛旗再送：答覆可能在 perform 回傳前就同步到
	app.set_meta(PAYLOAD, str(stage))
	_set_result(app, "", true)
	var sv := _view(app)
	if sv != null:
		sv.reduced = _static_mode(app)
		sv.press()
	if int(app.session.perform(Rules.ACTION, cell, str(stage))) == 0:
		_clear_pending(app, sequence)   # 連線正在關閉：什麼都沒送出
		_end_motion(app)
	elif app.has_meta(PENDING) and app.is_inside_tree():
		app.get_tree().create_timer(PENDING_TIMEOUT).timeout.connect(_expire.bind(app, sequence))
	refresh_open(app)

static func _view(app) -> StallView:
	return _node(app, "LateStallsView") as StallView if is_open(app) else null

static func _end_motion(app) -> void:
	var sv := _view(app)
	if sv != null:
		sv.end_press()

static func _set_result(app, text: String, ok: bool) -> void:
	app.set_meta(RESULT_META, text)
	app.set_meta(RESULT_OK_META, ok)

static func _clear_pending(app, sequence: int) -> void:
	if is_instance_valid(app) and int(app.get_meta(PENDING, 0)) == sequence:
		app.remove_meta(PENDING)
		app.remove_meta(PAYLOAD)

## 連線中斷時主連線永遠不會回答：到時間就放開按鈕，不讓頁面卡住。
static func _expire(app, sequence: int) -> void:
	if not is_instance_valid(app) or int(app.get_meta(PENDING, 0)) != sequence:
		return
	_clear_pending(app, sequence)
	_set_result(app, DEFAULT_FAIL, false)
	_end_motion(app)
	refresh_open(app)

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != Rules.ACTION or int(app.get_meta(PENDING, 0)) != sequence:
		return
	var payload := str(app.get_meta(PAYLOAD, "0"))
	_clear_pending(app, sequence)
	var ok := bool(result.get("ok", false))
	var message := str(result.get("message", ""))
	if message == "":
		message = "這一步完成了。" if ok else DEFAULT_FAIL
	_set_result(app, message, ok)
	if ok:
		_play(app, step_cue(int(payload)))
	else:
		_end_motion(app)
	refresh_open(app)

static func _to_handbook(app) -> void:
	if is_instance_valid(app) and app.has_method("_journal"):
		app.call("_journal")

static func _back(app) -> void:
	if not is_open(app):
		return
	var back := str(app.modal.get_meta(BACK_META, ""))
	open(app, back if back in STATIONS else "repair", bool(app.modal.get_meta(CALENDAR_META, false)))

# ------------------------------------------------------------------ updates --

static func refresh_open(app) -> void:
	if is_instance_valid(app) and is_open(app):
		refresh(app)

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var v := view_of(s)
	var station := _station(app)
	var stamps := stamps_of(v)
	# 蓋章時只動一次：快照的印章多了一枚，就落下印章並補一聲獎勵音
	var known := int(app.modal.get_meta(STAMPS_META, 0))
	var grew := stamps.size() > known
	app.modal.set_meta(STAMPS_META, stamps.size())
	if station == "journal":
		_refresh_journal(app, v, stamps)
	else:
		_refresh_station(app, s, v, station, grew)
	if grew:
		_play_later(app, "reward")
	_focus(app)

static func _play_later(app, cue: String) -> void:
	if app.is_inside_tree():
		app.get_tree().create_timer(0.25).timeout.connect(_play.bind(app, cue))
	else:
		_play(app, cue)

static func _refresh_station(app, s: Dictionary, v: Dictionary, station: String, grew: bool) -> void:
	var viewer: String = app.session.own_id
	var have := not v.is_empty()
	var pending: bool = app.has_meta(PENDING)
	var stage := stage_of(v)
	var stamped := have and stamped_this_year(v)
	var steps := steps_of(v)
	_text(app, "LateStallsStatus", "%s　%s" % [label_of(station), phase_line(v)])
	var info := ""
	match station:
		"snack": info = str(v.get("snack", ""))
		"curios": info = str(v.get("curios", ""))
		"repair": info = "今晚的修物：%s（%s的東西）" % [str(v.get("item", "")), str(v.get("owner", ""))] if have else ""
	_text(app, "LateStallsInfo", info)
	if station == "repair":
		_text(app, "LateStallsStory", str(v.get("story", "")))
	var lines := PackedStringArray()
	if station == "repair" and have and (str(v.get("phase", "")) == "open" or stamped):
		for i in steps.size():
			var mark := "□"
			if stamped or i < stage:
				mark = "✓"
			elif i == stage:
				mark = "→"
			lines.append("%s %s" % [mark, steps[i]])
	_text(app, "LateStallsSteps", "\n".join(lines))
	var why := reason(s, viewer)
	_text(app, "LateStallsReason", why if station == "repair" else _other_reason(v, stamped))
	var btn := _node(app, "LateStallsRepair") as Button
	if btn != null:
		btn.visible = not stamped
		btn.disabled = pending or why != ""
		var action := str(steps[stage]) if stage < steps.size() else "動手修一修"
		btn.text = "修理中…" if pending else action
	var res := _node(app, "LateStallsResult") as Label
	if res != null:
		res.text = str(app.get_meta(RESULT_META, ""))
		res.visible = res.text != "" and not stamped
		res.add_theme_color_override("font_color", GOOD if bool(app.get_meta(RESULT_OK_META, true)) else BAD)
	for id: String in STATIONS:
		_vis(app, "LateStallsGo_" + id, true, id == station)
	_vis(app, "LateStallsJournalButton", true, false)
	var sv := _view(app)
	if sv != null:
		sv.year = int(v.get("year",1))
		sv.configure(station, stage, maxi(steps.size(), Rules.MAX_STAGE), stamped, _static_mode(app))
		if grew and station == "repair":
			sv.drop_stamp()

static func _other_reason(v: Dictionary, stamped: bool) -> String:
	if v.is_empty():
		return ""
	if stamped:
		return "今年的印章已經蓋好了。"
	if str(v.get("phase", "")) == "open":
		return "想試手作，可以走到修物攤。"
	return ""

static func _refresh_journal(app, _v: Dictionary, stamps: Array) -> void:
	_text(app, "LateStallsJournalStatus", ("我的晚班手帳 · %d 枚印章" % stamps.size()) if not stamps.is_empty() else "到修物攤修好一件舊物，就能留下一枚印章。")
	var rows := _node(app, "LateStallsJournalRows")
	var signature := ",".join(PackedStringArray(stamps.map(func(y): return str(y))))
	if rows != null and str(rows.get_meta("sig", "none")) != signature:
		rows.set_meta("sig", signature)
		for c in rows.get_children():
			rows.remove_child(c)
			c.queue_free()
		var shown := 0
		for year in stamps:
			var row := HBoxContainer.new()
			row.name = "LateStallsJournalRow%d" % shown
			row.add_theme_constant_override("separation", 8)
			var sw := TextureRect.new()
			sw.name = "LateStallsStamp%d" % shown
			sw.custom_minimum_size = Vector2(32, 32)
			sw.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			sw.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			sw.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			sw.texture = ItemArt.icon(REPAIR_ITEMS[posmod(int(year)-1, REPAIR_ITEMS.size())])
			row.add_child(sw)
			var old_story := Rules.story_for(int(year))
			var l: Label = app.label("%s　%s\n%s" % [journal_line(int(year)),old_story.item,old_story.story], 15)
			l.name = "LateStallsJournalLine%d" % shown
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.add_theme_color_override("font_color", INK)
			row.add_child(l)
			rows.add_child(row)
			shown += 1
	_vis(app, "LateStallsJournalBack", true, false)

static func _focus(app, force: bool = false) -> void:
	if not is_open(app):
		return
	if not force:
		var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
		if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
			return
	for b in app.modal.find_children("LateStalls*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return
	for b in app.modal.find_children("*", "Button", true, false):
		var close := b as Button
		if close.text.begins_with("關閉") and close.is_visible_in_tree() and not close.disabled and close.focus_mode == Control.FOCUS_ALL:
			close.grab_focus()
			return
