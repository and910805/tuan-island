extends RefCounted
## 嘉義東石「蚵殼串日」事件頁。規則與進度全在伺服器；這裡只讀快照 own_dongshi_oyster_day，
## 並用 session.perform("dongshi_oyster_day", 格子, 動詞[:參數]) 送動作。
##
## 兩個站點共用同一頁，只顯示該站能做的事：
##   shed 工作棚：圖樣提示、四個串位、四顆蚵殼按鈕。prepare 備繩 → put:<id> 依序放入（點已放的串位 undo:<0..3> 取下重放）
##                → finish 完成 → claim 領紀念吊飾。任何人都能往同一條蚵繩加殼，不必同時在線。
##   boat 觀景船：watch 看漁船返航（可選；動畫由戶外場景畫，這裡只有進度）。下雨或活動時段外不能新開始，已出發的返航照跑。
## 結構只建一次；refresh() 只改文字與可見性，焦點留在同一顆按鈕（該鈕變灰才改到下一步）。
## 縮減動態時，返航只顯示靜態進度，不做計時動畫。
const Day = preload("res://scripts/dongshi_oyster_day.gd")
const Pixel = preload("res://scripts/inventory_pixel_theme.gd")

const LAYOUT := "dongshi_oyster_day"
const TITLE := "東石・蚵棚日"
const SITES := ["shed", "boat"]
const PHASES := ["upcoming", "invite", "waiting", "open", "closed", "replay"]
const STAGES := ["idle", "threading", "finished"]
const SITE_META := "oyster_site"
const PENDING := "oyster_pending"
const PENDING_AT := "oyster_pending_at"
const PAYLOAD := "oyster_payload"
const SIG := "oyster_sig"
const PENDING_TIMEOUT_MS := 6000
const ICON_PATH := "res://assets/life-art/dongshi/material-%s.png"
const MATERIAL_IDS := ["fan", "long", "round", "knot"]
const MATERIALS := {"fan": "扇形蚵殼", "long": "細長蚵殼", "round": "圓形蚵殼", "knot": "收尾繩結"}
const SHORT_NAMES := {"fan": "扇形殼", "long": "細長殼", "round": "圓形殼", "knot": "繩結"}
const INK := Color("303e32")
const WARN := Color("9c4b32")
const GOOD := Color("3e664b")
const MUTED := Color("7a6f58")
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"

# ------------------------------------------------------------ pure helpers --

static func state(s: Dictionary) -> Dictionary:
	var v: Variant = s.get(Day.VIEW_KEY, {})
	return v if v is Dictionary else {}

static func norm_site(site: String) -> String:
	return site if site in SITES else "shed"

static func phase_of(s: Dictionary) -> String:
	var v := str(state(s).get("phase", "upcoming"))
	return v if v in PHASES else "upcoming"

## 開場或補辦時段才能新開始工作。
static func active(s: Dictionary) -> bool:
	return phase_of(s) in ["open", "replay"]

static func stage_of(s: Dictionary) -> String:
	var v := str(state(s).get("stage", "idle"))
	return v if v in STAGES else "idle"

static func flag(s: Dictionary, key: String) -> bool:
	var v: Variant = state(s).get(key, false)
	return v is bool and v

## 恰好四格；不認得的值當空格。
static func slots(s: Dictionary) -> Array:
	var out: Array = ["", "", "", ""]
	var v: Variant = state(s).get("slots", [])
	if v is Array:
		for i in mini(4, (v as Array).size()):
			var id := str(v[i])
			out[i] = id if MATERIALS.has(id) else ""
	return out

## 圖樣四個編號；資料不完整回空陣列（不顯示提示）。
static func pattern(s: Dictionary) -> Array:
	var v: Variant = state(s).get("pattern", [])
	var out: Array = []
	if v is Array and (v as Array).size() == 4:
		for id in v:
			if not MATERIALS.has(str(id)):
				return []
			out.append(str(id))
	return out

static func boat_progress(s: Dictionary) -> float:
	var v: Variant = state(s).get("boat_progress", -1.0)
	if v is float or v is int:
		var f := float(v)
		return clampf(f, 0.0, 1.0) if f >= 0.0 else -1.0
	return -1.0

static func boat_moving(s: Dictionary) -> bool:
	return boat_progress(s) >= 0.0

static func first_empty(s: Dictionary) -> int:
	return slots(s).find("")

static func filled_count(s: Dictionary) -> int:
	var n := 0
	for id in slots(s):
		if str(id) != "":
			n += 1
	return n

## 已放但和圖樣不同的串位。
static func wrong_slots(s: Dictionary) -> Array:
	var out: Array = []
	var want := pattern(s)
	if want.is_empty():
		return out
	var have := slots(s)
	for i in 4:
		if str(have[i]) != "" and str(have[i]) != str(want[i]):
			out.append(i)
	return out

## main._dongshi_visit 用：開場／補辦時段、船正在返航（觀景船）、或有吊飾可領（工作棚）才開本頁，
## 其餘維持原本的漁港說明頁。
static func wants_page(s: Dictionary, site: String) -> bool:
	if not SITES.has(site) or state(s).is_empty():
		return false
	if active(s):
		return true
	return boat_moving(s) if site == "boat" else flag(s, "can_claim")

static func put_extra(id: String) -> String:
	return "put:%s" % id

static func undo_extra(i: int) -> String:
	return "undo:%d" % i

static func cell_for(site: String) -> Vector2i:
	return Day.SITE_CELLS[norm_site(site)]

## 這一步在這個站現在能不能送。
static func allowed(s: Dictionary, extra: String, site: String) -> bool:
	site = norm_site(site)
	match extra:
		"prepare":
			return site == "shed" and flag(s, "can_prepare")
		"finish":
			return site == "shed" and flag(s, "can_finish")
		"claim":
			return site == "shed" and flag(s, "can_claim")
		"watch":
			return site == "boat" and flag(s, "can_watch")
	var parts := extra.split(":")
	if parts.size() != 2 or site != "shed" or stage_of(s) != "threading" or not active(s):
		return false
	var have := slots(s)
	if parts[0] == "put":
		return MATERIALS.has(parts[1]) and not have.has(parts[1]) and have.has("")
	if parts[0] == "undo":
		return parts[1].is_valid_int() and int(parts[1]) >= 0 and int(parts[1]) < 4 and str(have[int(parts[1])]) != ""
	return false

static func _hm(minute: int) -> String:
	return "%02d:%02d" % [floori(float(minute) / 60.0), minute % 60]

static func _window_text() -> String:
	return "%s–%s" % [_hm(int(Day.OPEN_MINUTE)), _hm(int(Day.CLOSE_MINUTE))]

## 一行提示與顏色：[文字, Color]。
static func status_text(s: Dictionary, site: String) -> Array:
	site = norm_site(site)
	var m := state(s)
	if m.is_empty():
		return ["東石的蚵殼串日還沒有消息。", MUTED]
	if site == "boat":
		return _boat_status(s)
	var keep: String = str(Day.KEEPSAKE_NAME)
	if flag(s, "claimed") and stage_of(s) != "threading":
		return ["「%s」已經收進背包了。想再串一批，讓晚來的朋友也能參加。" % keep if flag(s, "can_prepare") else "「%s」已經收進背包了。" % keep, GOOD]
	if flag(s, "can_claim"):
		return ["蚵繩串好了！你也串過，領一個「%s」。" % keep, GOOD]
	match stage_of(s):
		"threading":
			var wrong := wrong_slots(s)
			var want := pattern(s)
			if not wrong.is_empty():
				var i: int = wrong[0]
				return ["第 %d 格和圖樣不同。點它取下，再放對的殼。" % (i + 1), WARN]
			var next := first_empty(s)
			if next < 0:
				return ["四格都和圖樣一樣，按「完成蚵繩」。", GOOD]
			if not want.is_empty():
				return ["蚵繩已備好，大家都能一起串。下一格放：%s。" % MATERIALS[str(want[next])], INK]
			return ["蚵繩已備好，大家都能一起串。", INK]
		"finished":
			if flag(s, "can_prepare"):
				return ["這一批串好了。可以再備一條，讓還沒串過的朋友也能來。", GOOD]
			return ["這一批串好了。", GOOD]
	if flag(s, "can_prepare"):
		return ["工作棚有屋簷，下雨也能串。先備好一條蚵繩。", INK]
	return _phase_line(s)

static func _phase_line(s: Dictionary) -> Array:
	match phase_of(s):
		"invite":
			return ["明天開辦蚵殼串日，到時候工作棚見。", INK]
		"upcoming":
			return ["蚵殼串日還沒到。", MUTED]
		"waiting":
			return ["今天 %s 開場，再等一下。" % _hm(int(Day.OPEN_MINUTE)), MUTED]
		"closed":
			return ["今天的蚵殼串日收攤了。", MUTED]
	return ["現在可以串蚵殼。", INK]

static func _boat_status(s: Dictionary) -> Array:
	if boat_moving(s):
		var p := boat_progress(s)
		if p >= 1.0:
			return ["漁船已經靠回棧橋了。", GOOD]
		return ["漁船正在返航，已走 %d%%。" % roundi(p * 100.0), GOOD]
	if flag(s, "can_watch"):
		return ["想看漁船載蚵串返航，可以按下去。看不看都行。", INK]
	if flag(s, "rain"):
		return ["下雨了，漁船先不出港。工作棚有屋簷，照常能串。", WARN]
	if not active(s):
		return ["觀景船只在蚵殼串日（每天 %s）出航。" % _window_text(), MUTED]
	return ["漁船在棧橋邊歇著。", INK]

static func keepsake_text() -> String:
	return "紀念：%s（每位只領一次）" % str(Day.KEEPSAKE_NAME)

static func icon_of(id: String) -> Texture2D:
	if not MATERIALS.has(id):
		return null
	var path := ICON_PATH % id
	return load(path) as Texture2D if ResourceLoader.exists(path) else null

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout", "") == LAYOUT

static func _site(app) -> String:
	return str(app.modal.get_meta(SITE_META, "shed")) if is_open(app) else "shed"

static func _name(node: Control, text: String) -> void:
	node.tooltip_text = text
	if "accessibility_name" in node:
		node.set("accessibility_name", text)

static func open(app, site: String = "shed") -> void:
	site = norm_site(site)
	var body: VBoxContainer = app._open_modal(TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(SITE_META, site)
	body.add_theme_constant_override("separation", 6)
	var status: Label = app.label("", 17)
	status.name = "OysterStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(status)
	_build_shed(app, body)
	_build_boat(app, body)
	app.modal.set_meta(SIG, 0)
	refresh(app)
	app._layout_preview.call_deferred()
	_focus_start.call_deferred(app)

static func _build_shed(app, body: VBoxContainer) -> void:
	var shed := VBoxContainer.new()
	shed.name = "OysterShed"
	shed.add_theme_constant_override("separation", 6)
	body.add_child(shed)
	var hint_title: Label = app.label("圖樣（照這個順序串）", 15)
	hint_title.name = "OysterHintTitle"
	hint_title.add_theme_color_override("font_color", MUTED)
	shed.add_child(hint_title)
	var guide := PanelContainer.new()
	var paper := Pixel.paper_style()
	paper.set_content_margin(SIDE_TOP, 4)
	paper.set_content_margin(SIDE_BOTTOM, 6)
	guide.add_theme_stylebox_override("panel", paper)
	shed.add_child(guide)
	var hints := HBoxContainer.new()
	hints.name = "OysterHints"
	hints.add_theme_constant_override("separation", 8)
	guide.add_child(hints)
	for i in 4:
		var cell := VBoxContainer.new()
		cell.name = "OysterHint%d" % i
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 0)
		hints.add_child(cell)
		var picture := TextureRect.new()
		picture.name = "Picture"
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		picture.custom_minimum_size = Vector2(0, 36)
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(picture)
		var caption: Label = app.label("", 13)
		caption.name = "Caption"
		caption.autowrap_mode = TextServer.AUTOWRAP_OFF
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.add_theme_color_override("font_color", MUTED)
		cell.add_child(caption)
	var slot_title: Label = app.label("蚵繩（點已放的殼可取下）", 15)
	slot_title.name = "OysterSlotTitle"
	slot_title.add_theme_color_override("font_color", MUTED)
	shed.add_child(slot_title)
	var slot_row := HBoxContainer.new()
	slot_row.name = "OysterSlots"
	slot_row.add_theme_constant_override("separation", 8)
	shed.add_child(slot_row)
	for i in 4:
		var slot := _button(app, slot_row, "OysterSlot%d" % i, "", undo_extra(i))
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.expand_icon = true
		slot.add_theme_constant_override("icon_max_width", 28)
		slot.custom_minimum_size = Vector2(0, 44)
	var put_title: Label = app.label("材料籃", 15)
	put_title.name = "OysterPutTitle"
	put_title.add_theme_color_override("font_color", MUTED)
	shed.add_child(put_title)
	var put_row := HFlowContainer.new()
	put_row.name = "OysterPuts"
	put_row.add_theme_constant_override("h_separation", 8)
	put_row.add_theme_constant_override("v_separation", 6)
	shed.add_child(put_row)
	for id in MATERIAL_IDS:
		var put := _button(app, put_row, "OysterPut_%s" % id, str(SHORT_NAMES[id]), put_extra(id))
		put.icon = icon_of(id)
		put.expand_icon = true
		put.custom_minimum_size.x = 134
		put.custom_minimum_size.y = 42
		put.add_theme_constant_override("icon_max_width", 30)
		_name(put, "放入%s" % MATERIALS[id])
	var actions := HFlowContainer.new()
	actions.name = "OysterActions"
	actions.add_theme_constant_override("h_separation", 8)
	actions.add_theme_constant_override("v_separation", 6)
	shed.add_child(actions)
	_button(app, actions, "OysterPrepare", "備好蚵繩", "prepare")
	_button(app, actions, "OysterFinish", "完成蚵繩", "finish")
	_button(app, actions, "OysterClaim", "領取吊飾", "claim")
	var keep: Label = app.label(keepsake_text(), 14)
	keep.name = "OysterKeepsake"
	keep.add_theme_color_override("font_color", MUTED)
	shed.add_child(keep)

static func _build_boat(app, body: VBoxContainer) -> void:
	var boat := VBoxContainer.new()
	boat.name = "OysterBoat"
	boat.add_theme_constant_override("separation", 6)
	body.add_child(boat)
	var bar := ProgressBar.new()
	bar.name = "OysterBoatProgress"
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.step = 0.01
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)
	boat.add_child(bar)
	var note: Label = app.label("", 15)
	note.name = "OysterBoatNote"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	boat.add_child(note)
	var actions := HFlowContainer.new()
	actions.name = "OysterBoatActions"
	actions.add_theme_constant_override("h_separation", 8)
	actions.add_theme_constant_override("v_separation", 6)
	boat.add_child(actions)
	_button(app, actions, "OysterWatch", "看漁船返航", "watch")
	var back: Button = app.button("到港邊看船", func(): app._close_modal())
	back.name = "OysterOutdoors"
	back.focus_mode = Control.FOCUS_ALL
	back.custom_minimum_size = Vector2(0, 36)
	back.add_theme_font_size_override("font_size", 16)
	actions.add_child(back)

static func _button(app, parent: Node, id: String, caption: String, extra: String) -> Button:
	var b: Button = app.button(caption, _send.bind(app, extra))
	b.name = id
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 36)
	b.add_theme_font_size_override("font_size", 16)
	parent.add_child(b)
	return b

## main._layout_preview：置中、高度跟著內容；1024×640 放大字也塞得進。
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(640.0, bounds.x - 24.0)
	var cap := bounds.y - 16.0
	var height := minf(cap, 460.0)
	modal.size.x = width
	var outer := modal.find_child("ModalScroll", true, false) as Control
	var content := modal.find_child("ModalContent", true, false) as Control
	if outer != null and content != null:
		var chrome: float = modal.get_combined_minimum_size().y - outer.get_combined_minimum_size().y
		height = minf(cap, chrome + content.get_combined_minimum_size().y + 2.0)
	modal.size = Vector2(width, height)
	modal.position = Vector2(floorf((bounds.x - width) / 2.0), floorf((bounds.y - height) / 2.0))

# ------------------------------------------------------------------ actions --

static func _clear_pending(app) -> void:
	app.modal.remove_meta(PENDING)
	app.modal.remove_meta(PENDING_AT)
	app.modal.remove_meta(PAYLOAD)

static func _pending(app) -> bool:
	if not app.modal.has_meta(PENDING):
		return false
	# 結果一直沒回來（斷線或被丟掉）就放行，避免整頁卡住。
	if Time.get_ticks_msec() - int(app.modal.get_meta(PENDING_AT, 0)) > PENDING_TIMEOUT_MS:
		_clear_pending(app)
		return false
	return true

static func _send(app, extra: String) -> void:
	if not is_open(app) or _pending(app):
		return
	var s: Dictionary = app.session.snapshot
	var site := _site(app)
	if not allowed(s, extra, site):
		refresh(app)
		return
	app.modal.set_meta(PENDING, app.session.counter + 1)
	app.modal.set_meta(PENDING_AT, Time.get_ticks_msec())
	app.modal.set_meta(PAYLOAD, extra)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = ""
	app.session.perform(Day.ACTION, cell_for(site), Day.request(extra, state(s)))

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != Day.ACTION or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	var payload: String = str(app.modal.get_meta(PAYLOAD, ""))
	_clear_pending(app)
	var ok: bool = bool(result.get("ok", false))
	if is_instance_valid(app.modal_feedback):
		var message := str(result.get("message", ""))
		if not ok and message.is_empty():
			message = DEFAULT_FAIL
		app.modal_feedback.text = message
	if ok and app.sound:
		if payload == "claim" or payload == "finish":
			app.sound.play_cue("reward")
		elif payload == "watch":
			app.sound.play_cue("dragon_paddle")
		elif payload.begins_with("put:") or payload.begins_with("undo:"):
			app.sound.play_cue("shell_chime")
		else:
			app.sound.play_cue("build_set")
	refresh(app)
	# 一個動作做完，焦點接到下一步（原本的按鈕還可按就留著）。
	_focus(app)

static func refresh_open(app) -> void:
	if is_open(app):
		refresh(app)

# ------------------------------------------------------------------ updates --

static func _node(app, id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_open(app) else null

static func _set_text(node: Control, text: String) -> void:
	if node != null and node.get("text") != text:
		node.set("text", text)

static func _set_visible(node: Control, shown: bool) -> void:
	if node != null and node.visible != shown:
		node.visible = shown

static func _set_enabled(node: Control, enabled: bool) -> void:
	if node is Button and (node as Button).disabled == enabled:
		(node as Button).disabled = not enabled

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var site := _site(app)
	var shed := site == "shed"
	var have := slots(s)
	var want := pattern(s)
	var threading := stage_of(s) == "threading"
	var wrong := wrong_slots(s)
	var line := status_text(s, site)
	var signature := hash([site, line, state(s), have, want])
	var status := _node(app, "OysterStatus") as Label
	if status != null:
		_set_text(status, str(line[0]))
		status.add_theme_color_override("font_color", line[1])
	_set_visible(_node(app, "OysterShed"), shed)
	_set_visible(_node(app, "OysterBoat"), not shed)
	if shed:
		for part in ["OysterHintTitle", "OysterHints"]:
			_set_visible(_node(app, part), not want.is_empty())
		for i in 4:
			var cell := _node(app, "OysterHint%d" % i)
			if cell == null:
				continue
			var id := str(want[i]) if not want.is_empty() else ""
			(cell.get_node("Picture") as TextureRect).texture = icon_of(id)
			_set_text(cell.get_node("Caption") as Label, "%d %s" % [i + 1, MATERIALS.get(id, "")] if id != "" else "")
			_name(cell, "圖樣第 %d 格：%s" % [i + 1, MATERIALS.get(id, "")])
		var show_work := threading or flag(s, "can_finish")
		for part in ["OysterSlotTitle", "OysterSlots", "OysterPutTitle", "OysterPuts"]:
			_set_visible(_node(app, part), show_work)
		for i in 4:
			var slot := _node(app, "OysterSlot%d" % i) as Button
			if slot == null:
				continue
			var id2 := str(have[i])
			var caption := "%d　空" % (i + 1) if id2 == "" else "%d　%s" % [i + 1, MATERIALS[id2]]
			_set_text(slot, caption)
			slot.icon = icon_of(id2)
			var bad := wrong.has(i)
			slot.add_theme_color_override("font_color", WARN if bad else INK)
			slot.add_theme_color_override("font_disabled_color", MUTED)
			_name(slot, "第 %d 格空著" % (i + 1) if id2 == "" else "第 %d 格：%s，點一下取下" % [i + 1, MATERIALS[id2]])
			_set_enabled(slot, allowed(s, undo_extra(i), site))
		for id3 in MATERIAL_IDS:
			var put := _node(app, "OysterPut_%s" % id3) as Button
			if put != null:
				put.icon = icon_of(id3)
				_set_enabled(put, allowed(s, put_extra(id3), site))
		_show_action(app, "OysterPrepare", "prepare", s, site)
		_show_action(app, "OysterFinish", "finish", s, site)
		_show_action(app, "OysterClaim", "claim", s, site)
		var prepare := _node(app, "OysterPrepare") as Button
		_set_text(prepare, "再備一條蚵繩" if stage_of(s) == "finished" else "備好蚵繩")
		var actions := _node(app, "OysterActions")
		if actions != null:
			var any := false
			for c in actions.get_children():
				any = any or (c as Control).visible
			_set_visible(actions, any)
		_set_visible(_node(app, "OysterKeepsake"), not flag(s, "claimed"))
	else:
		var p := boat_progress(s)
		var bar := _node(app, "OysterBoatProgress") as ProgressBar
		if bar != null:
			_set_visible(bar, p >= 0.0)
			bar.value = maxf(p, 0.0)
		var reduced: bool = bool(app.view.reduced_motion)
		var note := ""
		if p >= 0.0:
			note = "返航進度 %d%%。離開這頁，到港邊就能看到船。" % roundi(p * 100.0)
			if reduced:
				note = "返航進度 %d%%（已減少動態，這裡只顯示靜態進度）。" % roundi(p * 100.0)
		_set_text(_node(app, "OysterBoatNote"), note)
		_set_visible(_node(app, "OysterBoatNote"), note != "")
		_set_visible(_node(app, "OysterWatch"), allowed(s, "watch", site) or p < 0.0)
		_set_enabled(_node(app, "OysterWatch"), allowed(s, "watch", site))
		_set_visible(_node(app, "OysterOutdoors"), p >= 0.0 and not reduced)
	if signature != int(app.modal.get_meta(SIG, 0)):
		app.modal.set_meta(SIG, signature)
		app._layout_preview.call_deferred()
	_focus(app)

static func _show_action(app, id: String, extra: String, s: Dictionary, site: String) -> void:
	var node := _node(app, id)
	var can := allowed(s, extra, site)
	_set_visible(node, can)
	_set_enabled(node, can)

# -------------------------------------------------------------------- focus --

static func _usable(control: Control) -> bool:
	return control != null and control.is_visible_in_tree() and control.focus_mode == Control.FOCUS_ALL \
		and not (control is BaseButton and (control as BaseButton).disabled)

## 這一刻最該按的下一顆。
static func _next_control(app) -> Control:
	var s: Dictionary = app.session.snapshot
	var order: Array = []
	if _site(app) == "boat":
		order = ["OysterWatch", "OysterOutdoors"]
	else:
		var want := pattern(s)
		var next := first_empty(s)
		order.append("OysterFinish")
		if next >= 0 and not want.is_empty():
			order.append("OysterPut_%s" % str(want[next]))
		order.append_array(["OysterClaim", "OysterPrepare"])
		for id in MATERIAL_IDS:
			order.append("OysterPut_%s" % id)
		for i in 4:
			order.append("OysterSlot%d" % i)
	for id in order:
		var control := _node(app, str(id))
		if _usable(control):
			return control
	return null

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	if owner != null and app.modal.is_ancestor_of(owner) and _usable(owner):
		return
	# 原控制還能按就不動；焦點不在本頁或原控制已灰掉，才接到下一步。
	var next := _next_control(app)
	if next != null:
		next.grab_focus()

static func _focus_start(app) -> void:
	if not is_open(app):
		return
	var next := _next_control(app)
	if next != null:
		next.grab_focus()
