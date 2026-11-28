extends RefCounted
## 南寮漁港「風箏日」事件頁。規則與進度在 World／session，這裡只讀快照 "own_nanliao_kite_day"
## （phase/year/pattern/wind/indoor/launched/can_choose/can_launch/history），
## 並對 World.NANLIAO_HARBOR.SITES[site] 的格子送 World.NANLIAO_KITE.ACTION 動作：
##   "choose:<fish|bird|airship>" 選風箏　"indoor" 完成室內彩繪　"launch" 放線。
## open(app, site)：craft 選圖樣（室內時多一顆完成彩繪）／wind 看風況／field 放線。
## phase open/replay 才有互動；其他（未開放、已結束）只顯示圖、案例短記與地圖按鈕。
## 結構只建一次，refresh() 依快照改文字；送出後以 sequence 記 pending，回覆或逾時才解除。
const World = preload("res://scripts/world.gd")

const Art := preload("res://scripts/nanliao_harbor_art.gd")
const LAYOUT := "nanliao_harbor"
const KEY := World.NANLIAO_KITE.VIEW_KEY
const TITLE := "南寮漁港・風箏日"
const SITE_META := "nl_site"
const PENDING := "nl_pending"
const PENDING_TIMEOUT := 8.0
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"
const INK := Color("303e32")
const WARN := Color("9c4b32")
const GOOD := Color("3e664b")
const CRAFT_NAMES := {"fish": "魚風箏", "bird": "海鳥風箏", "airship": "飛船風箏"}

# ------------------------------------------------------------ pure helpers --

static func state(s: Dictionary) -> Dictionary:
	var v: Variant = s.get(KEY, {})
	return v if v is Dictionary else {}

static func is_live(s: Dictionary) -> bool:
	return str(state(s).get("phase", "")) in ["open", "replay"]

## "craft" / "wind" / "field"（site 名稱含關鍵字即可，其他當 craft）。
static func kind_of(site: String) -> String:
	if site.contains("wind"):return "wind"
	if site.contains("field"):return "field"
	return "craft"

static func craft_name(id: String) -> String:
	return str(CRAFT_NAMES.get(id, id))

static func pattern_of(s: Dictionary) -> String:
	var v: Variant = state(s).get("pattern", "")
	if v is Dictionary:v = (v as Dictionary).get("id", "")
	return str(v)

static func wind_label(s: Dictionary) -> String:
	return {"lull": "風弱", "steady": "順風", "gust": "風急"}.get(state(s).get("wind", ""), "")

static func case_note(site: String) -> String:
	return str(World.NANLIAO_HARBOR.CASE[World.NANLIAO_HARBOR.ORDER.find(kind_of(site))].text)

static func _outdoors(s: Dictionary) -> bool:
	return not bool(state(s).get("indoor", false))

static func allowed(s: Dictionary, extra: String, site: String) -> bool:
	var page := state(s)
	if not is_live(s) or bool(page.get("launched", false)):return false
	var kind := kind_of(site)
	if extra == "launch":
		return kind == "field" and _outdoors(s) and bool(page.get("can_launch", false))
	if kind != "craft":return false
	if extra == "indoor":
		return bool(page.get("indoor", false)) and not pattern_of(s).is_empty()
	if extra.begins_with("choose:"):
		return bool(page.get("can_choose", false)) and extra.substr(7) in World.NANLIAO_KITE.PATTERNS
	return false

static func status_text(s: Dictionary, site: String) -> Array:
	var page := state(s)
	var kind := kind_of(site)
	var pattern := pattern_of(s)
	if not is_live(s):
		return ["今天不是風箏日。風箏日的樣子，可以看看這張案例小記。", INK]
	if bool(page.get("launched", false)):
		return ["今年的風箏日已留下紀錄。", GOOD]
	match kind:
		"wind":
			var w := wind_label(s)
			var line := "現在的風：%s" % w if not w.is_empty() else "風還在變，再看一會兒。"
			if not bool(page.get("can_launch", false)):
				line += "\n先挑好風箏，等順風再到草地放線。"
			return [line, INK if bool(page.get("can_launch", false)) else WARN]
		"field":
			var head := "已選：%s" % craft_name(pattern) if not pattern.is_empty() else "還沒選風箏，先到工作棚選圖樣。"
			if not _outdoors(s):
				return [head + "\n今天風雨較強，到工作棚完成彩繪即可。", WARN]
			var w2 := wind_label(s)
			if not w2.is_empty():head += "　現在：%s" % w2
			return [head, GOOD if bool(page.get("can_launch", false)) else INK]
	if pattern.is_empty():
		return ["選一種風箏圖樣。", INK]
	if bool(page.get("indoor", false)):
		return ["已選：%s。在工作棚完成彩繪，就能留下今年的節日紀錄。" % craft_name(pattern), INK]
	return ["已選：%s。順風時到草地放線。傍晚五點有風箏接力。" % craft_name(pattern), INK]

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta(SITE_META)

static func _site(app) -> String:
	return str(app.modal.get_meta(SITE_META, "craft")) if is_open(app) else "craft"

static func _scene(parent: Node, site: String) -> void:
	var rect := TextureRect.new()
	rect.name = "NanoScene"
	rect.texture = Art.picture(site)
	rect.custom_minimum_size = Vector2(0, 130)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)

static func _button(app, parent: Node, id: String, caption: String, callback: Callable) -> Button:
	var b: Button = app.button(caption, callback)
	b.name = id
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 32)
	b.add_theme_font_size_override("font_size", 16)
	parent.add_child(b)
	return b

static func _label(app, parent: Node, id: String, size: int) -> Label:
	var l: Label = app.label("", size)
	l.name = id
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(l)
	return l

static func open(app, site: String = "craft") -> void:
	var body: VBoxContainer = app._open_modal(TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(SITE_META, site)
	body.add_theme_constant_override("separation", 6)
	_scene(body, site)
	_label(app, body, "NanoStatus", 17)
	_label(app, body, "NanoNote", 15).add_theme_color_override("font_color", INK)
	_label(app, body, "NanoHistory", 14).add_theme_color_override("font_color", INK)
	var acts := HFlowContainer.new()
	acts.name = "NanoActions"
	acts.add_theme_constant_override("h_separation", 8)
	acts.add_theme_constant_override("v_separation", 6)
	body.add_child(acts)
	for id in World.NANLIAO_KITE.PATTERNS:
		var button := _button(app, acts, "NanoKite_%s" % id, craft_name(id), _send.bind(app, "choose:%s" % id))
		button.icon = World.NANLIAO_KITE_ART.icon(id)
	_button(app, acts, "NanoIndoor", "完成室內彩繪", _send.bind(app, "indoor"))
	_button(app, acts, "NanoLaunch", "放線", _send.bind(app, "launch"))
	_button(app, acts, "NanoMap", "查看地圖", _map.bind(app))
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.call_deferred(app)

## main._layout_preview: centred, as tall as its content; fits 1024×640 at 125% and 1280.
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(660.0, bounds.x - 24.0)
	var cap := bounds.y - 16.0
	var height := minf(cap, 440.0)
	modal.size.x = width
	var outer := modal.find_child("ModalScroll", true, false) as Control
	var content := modal.find_child("ModalContent", true, false) as Control
	if outer != null and content != null:
		var chrome: float = modal.get_combined_minimum_size().y - outer.get_combined_minimum_size().y
		height = minf(cap, chrome + content.get_combined_minimum_size().y + 2.0)
	modal.size = Vector2(width, height)
	modal.position = Vector2(floorf((bounds.x - width) / 2.0), floorf((bounds.y - height) / 2.0))

# ------------------------------------------------------------------ actions --

static func _map(app) -> void:
	if is_open(app) and app.has_method("_map_menu"):
		app._map_menu()

static func _send(app, extra: String) -> void:
	if not is_open(app) or app.modal.has_meta(PENDING):
		return
	var site := _site(app)
	if not allowed(app.session.snapshot, extra, site):
		refresh(app)
		return
	var sequence: int = app.session.counter + 1
	app.modal.set_meta(PENDING, sequence)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = ""
	if int(app.session.perform(World.NANLIAO_KITE.ACTION, World.NANLIAO_HARBOR.SITES[site], extra)) == 0:
		_clear_pending(app, sequence)  # session shutting down: nothing was sent
	else:
		app.get_tree().create_timer(PENDING_TIMEOUT).timeout.connect(_expire.bind(app, sequence))
	refresh(app)

static func _clear_pending(app, sequence: int) -> void:
	if is_open(app) and int(app.modal.get_meta(PENDING, 0)) == sequence:
		app.modal.remove_meta(PENDING)

## Lost link: release the page instead of leaving it stuck.
static func _expire(app, sequence: int) -> void:
	if not is_instance_valid(app) or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	_clear_pending(app, sequence)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = DEFAULT_FAIL
	refresh(app)

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != World.NANLIAO_KITE.ACTION or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	_clear_pending(app, sequence)
	var ok := bool(result.get("ok", false))
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = str(result.get("message", "" if ok else DEFAULT_FAIL))
	refresh(app)

static func refresh_open(app) -> void:
	if is_open(app):
		refresh(app)

# ------------------------------------------------------------------ updates --

static func _node(app, id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_open(app) else null

static func _set_button(app, id: String, shown: bool, enabled: bool) -> void:
	var b := _node(app, id) as Button
	if b != null:
		b.visible = shown
		b.disabled = not enabled

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var site := _site(app)
	var kind := kind_of(site)
	var page := state(s)
	var live := is_live(s)
	var pending: bool = app.modal.has_meta(PENDING)
	var pattern := pattern_of(s)
	var line := status_text(s, site)
	var status := _node(app, "NanoStatus") as Label
	if status != null:
		status.text = str(line[0])
		status.add_theme_color_override("font_color", line[1])
	var note := _node(app, "NanoNote") as Label
	if note != null:
		note.text = "" if live else case_note(site)
		note.visible = not note.text.is_empty()
	var history := _node(app, "NanoHistory") as Label
	if history != null:
		var past: Variant = page.get("history", [])
		var n: int = (past as Array).size() if past is Array else 0
		history.text = "已參加 %d 年" % n
		history.visible = live and n > 0
	var craft := live and kind == "craft" and not bool(page.get("launched", false))
	for id in World.NANLIAO_KITE.PATTERNS:
		var chosen := pattern == str(id)
		var b := _node(app, "NanoKite_%s" % id) as Button
		if b != null:
			b.text = craft_name(str(id)) + ("　✓" if chosen else "")
		_set_button(app, "NanoKite_%s" % id, craft, not pending and allowed(s, "choose:%s" % id, site))
	_set_button(app, "NanoIndoor", craft and bool(page.get("indoor", false)) and not pattern.is_empty(),
		not pending and allowed(s, "indoor", site))
	_set_button(app, "NanoLaunch", live and kind == "field" and not bool(page.get("launched", false)),
		not pending and allowed(s, "launch", site))
	_set_button(app, "NanoMap", not live, true)
	var acts := _node(app, "NanoActions")
	if acts != null:
		acts.visible = false
		for c in acts.get_children():
			acts.visible = acts.visible or (c as Control).visible
	app._layout_preview.call_deferred()
	_focus(app)

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
		return
	for b in app.modal.find_children("Nano*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return
