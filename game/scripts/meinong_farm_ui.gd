extends RefCounted
## 美濃「冬季白玉蘿蔔季」事件頁。規則與進度在 World／session，這裡只讀快照 World.MEINONG_DAY.VIEW_KEY
## {year, phase, plots[6], carry[], sorted{}, delivered, eligible, claimed, meal}，
## 並對 World.MEINONG_FARM.SITES[site] 的格子送 World.MEINONG_DAY.ACTION 動作：
##   "pull:0".."pull:5"（patch_a 0-2、patch_b 3-5）　"sort:<small|medium|large>"（sort）
##   "deliver:soup"（soup）／"deliver:dry"（dry）　"claim"（soup／dry，送達後領取）。
## phase open/replay 才有互動；未開放與 guide 只顯示圖、說明與地圖按鈕。
## 結構只建一次，refresh() 依快照改內容；送出後以 sequence 記 pending，回覆或逾時才解除。
const World = preload("res://scripts/world.gd")

const Art := preload("res://scripts/meinong_farm_art.gd")
const LAYOUT := "meinong_farm"
const KEY := World.MEINONG_DAY.VIEW_KEY
const TITLE := "美濃・冬田白玉日"
const SITE_META := "mei_site"
const PENDING := "mei_pending"
const PENDING_CUE := "mei_pending_cue"
const PENDING_TIMEOUT := 8.0
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"
const INK := Color("3a3a30")
const WARN := Color("9c4b32")
const GOOD := Color("3e664b")
const DIM := Color("8a877a")
const SIZES := ["small", "medium", "large"]
const SIZE_NAMES := {"small": "小", "medium": "中", "large": "大"}
const SIZE_HINT := {"small": "葉短", "medium": "葉中", "large": "葉茂"}
const DISH_NAMES := {"soup": "蘿蔔湯", "dry": "蘿蔔乾"}
const STAGES := ["拔", "分", "送", "領"]

# ------------------------------------------------------------ pure helpers --

static func state(s: Dictionary) -> Dictionary:
	var v: Variant = s.get(KEY, {})
	return v if v is Dictionary else {}

static func is_live(s: Dictionary) -> bool:
	return str(state(s).get("phase", "")) in ["open", "replay"]

static func kind_of(site: String) -> String:
	return site if World.MEINONG_FARM.SITES.has(site) else "guide"

static func plots(s: Dictionary) -> Array:
	var v: Variant = state(s).get("plots", [])
	return v if v is Array else []

static func carry(s: Dictionary) -> Array:
	var v: Variant = state(s).get("carry", [])
	return v if v is Array else []

static func sorted_count(s: Dictionary, size: String = "") -> int:
	var v: Variant = state(s).get("sorted", {})
	if not v is Dictionary:
		return 0
	if not size.is_empty():
		return int((v as Dictionary).get(size, 0))
	var total := 0
	for k in (v as Dictionary):
		total += int((v as Dictionary)[k])
	return total

static func plot_size(s: Dictionary, index: int) -> String:
	var p := plots(s)
	return str(p[index]) if index >= 0 and index < p.size() else ""

static func pulled_count(s: Dictionary) -> int:
	var n := 0
	for i in range(6):
		if plot_size(s, i).is_empty() and plots(s).size() > i:
			n += 1
	return n

static func delivered(s: Dictionary) -> String:
	return str(state(s).get("delivered", ""))

static func pull_range(site: String) -> Array:
	if site == "patch_a":return [0, 1, 2]
	if site == "patch_b":return [3, 4, 5]
	return []

static func shared(s: Dictionary) -> Array:
	return state(s).get("shared",[])

static func allowed(s: Dictionary, extra: String, site: String) -> bool:
	var page := state(s)
	if extra == "claim":
		return site in ["soup","dry"] and bool(page.get("eligible",false))
	if not is_live(s):return false
	if extra == "taste":return site=="soup" and page.get("meal",false) and not page.get("tasted",false)
	if not delivered(s).is_empty():return false
	if extra.begins_with("pull:"):
		var i := extra.substr(5).to_int()
		var size := plot_size(s,i)
		return i in pull_range(site) and not size.is_empty() and sorted_count(s,size)==0 and size not in carry(s)
	if extra.begins_with("sort:") or extra.begins_with("sort_shared:"):
		var size := extra.get_slice(":",1)
		return site=="sort" and size in shared(s) and sorted_count(s,size)==0
	if extra.begins_with("deliver:"):
		return site==extra.substr(8) and site in DISH_NAMES and sorted_count(s)==3
	return false

## [文字, 顏色]
static func status_text(s: Dictionary, site: String) -> Array:
	var page := state(s)
	var kind := kind_of(site)
	if not is_live(s):
		return ["蘿蔔季還沒開張。冬季第四天，早上九點到晚上八點。", INK]
	if bool(page.get("claimed", false)):
		return ["已學會美濃蘿蔔乾。回家可用小石灶做。", GOOD]
	match kind:
		"patch_a", "patch_b":
			var left := 0
			for i in pull_range(kind):
				if not plot_size(s, i).is_empty():left += 1
			if left == 0:
				return ["這畦已經拔完了。", GOOD]
			return ["看葉子大小，輕輕拔起白玉蘿蔔。還剩 %d 株。" % left, INK]
		"sort":
			if sorted_count(s)==3:return ["三種大小都分好了，送去湯灶或曬棚吧。",GOOD]
			if shared(s).is_empty():return ["田裡採來的蘿蔔會送到分籃桌。先到田裡拔幾株。",WARN]
			return ["小、中、大各放一根。你也可以幫忙分朋友採來的蘿蔔。",INK]
		"soup", "dry":
			var dish := delivered(s)
			if not dish.is_empty():
				if bool(page.get("eligible", false)):
					return ["已送去做%s。桂姨可以教你做蘿蔔乾。" % DISH_NAMES.get(dish, ""), GOOD]
				return ["已送去%s，謝謝！" % DISH_NAMES.get(dish, ""), GOOD]
			if sorted_count(s)<3:
				return ["還沒有分好的蘿蔔。", WARN]
			return ["把分好的蘿蔔送去做%s。" % DISH_NAMES.get(kind, ""), INK]
	return ["拔小、中、大蘿蔔各一根，分好後送到湯灶或曬棚。", INK]

static func meal_hint(s: Dictionary) -> String:
	if not is_live(s):
		return ""
	return "共食開始了，大家在灶台旁一起吃。" if bool(state(s).get("meal", false)) \
		else "傍晚六點有共食，蘿蔔湯會一起端出來。"

static func progress(s: Dictionary) -> Array:
	var page := state(s)
	var sorted_n := sorted_count(s)
	var gathered := sorted_n
	for size:String in shared(s):
		if sorted_count(s,size)==0:gathered+=1
	return [
		["採收 %d/3" % gathered, gathered == 3],
		["分籃 %d/3" % sorted_n, sorted_n==3],
		["送籃" if delivered(s).is_empty() else str(DISH_NAMES.get(delivered(s), "")), not delivered(s).is_empty()],
		["學食譜", bool(page.get("claimed", false))],
	]

static func _icon(id: String) -> Texture2D:
	return Art.icon(id) if id in SIZES or id in DISH_NAMES else null

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta(SITE_META)

static func _site(app) -> String:
	return str(app.modal.get_meta(SITE_META, "guide")) if is_open(app) else "guide"

static func _scene(parent: Node, site: String) -> void:
	var rect := TextureRect.new()
	rect.name = "MeiScene"
	rect.texture = Art.picture(site)
	rect.custom_minimum_size = Vector2(0, 112)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)

static func _button(app, parent: Node, id: String, caption: String, callback: Callable) -> Button:
	var b: Button = app.button(caption, callback)
	b.name = id
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 36)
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

static func _flow(parent: Node, id: String) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.name = id
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 6)
	parent.add_child(f)
	return f

static func open(app, site: String = "guide") -> void:
	site = kind_of(site)
	var body: VBoxContainer = app._open_modal(TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(SITE_META, site)
	body.add_theme_constant_override("separation", 6)
	_scene(body, site)
	var stages := HBoxContainer.new()
	stages.name = "MeiStages"
	stages.add_theme_constant_override("separation", 6)
	body.add_child(stages)
	for i in range(STAGES.size()):
		var chip := _label(app, stages, "MeiStage_%d" % i, 14)
		chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chip.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label(app, body, "MeiStatus", 17)
	var carried := _flow(body, "MeiCarry")
	carried.alignment = FlowContainer.ALIGNMENT_CENTER
	_label(app, body, "MeiNote", 14).add_theme_color_override("font_color", INK)
	var acts := _flow(body, "MeiActions")
	for i in range(6):
		_button(app, acts, "MeiPull_%d" % i, "", _send.bind(app, "pull:%d" % i))
	for id in SIZES:
		var sb := _button(app, acts, "MeiSort_%s" % id, "", _sort.bind(app, id))
		sb.icon = _icon(id)
	_button(app, acts, "MeiDeliver", "", _send.bind(app, "deliver:%s" % site))
	_button(app, acts, "MeiClaim", "學蘿蔔乾做法", _send.bind(app, "claim"))
	_button(app, acts, "MeiTaste", "喝一碗熱湯", _send.bind(app, "taste")).icon=Art.icon("soup")
	_button(app, acts, "MeiMap", "查看地圖", _map.bind(app))
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.call_deferred(app)

## main._layout_preview: centred, as tall as its content; fits 1024×640 at 125% and 1280.
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(590.0, bounds.x - 24.0)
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

static func _map(app) -> void:
	if is_open(app) and app.has_method("_map_menu"):
		app._map_menu()

static func _sort(app,size:String)->void:
	var own := size in carry(app.session.snapshot)
	_send(app,("sort:" if own else "sort_shared:")+size)

static func _send(app, extra: String) -> void:
	if not is_open(app) or app.modal.has_meta(PENDING):
		return
	var site := _site(app)
	if not allowed(app.session.snapshot, extra, site):
		refresh(app)
		return
	var sequence: int = app.session.counter + 1
	app.modal.set_meta(PENDING, sequence)
	var verb:=extra.get_slice(":",0)
	app.modal.set_meta(PENDING_CUE,{"pull":"crop_pick","sort":"basket","sort_shared":"basket","deliver":"meal_serve","claim":"reward","taste":"meal_claim"}.get(verb,""))
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = ""
	if int(app.session.perform(World.MEINONG_DAY.ACTION, World.MEINONG_FARM.SITES[site], extra)) == 0:
		_clear_pending(app, sequence)  # session shutting down: nothing was sent
	else:
		app.get_tree().create_timer(PENDING_TIMEOUT).timeout.connect(_expire.bind(app, sequence))
	refresh(app)

static func _clear_pending(app, sequence: int) -> void:
	if is_open(app) and int(app.modal.get_meta(PENDING, 0)) == sequence:
		app.modal.remove_meta(PENDING)
		app.modal.remove_meta(PENDING_CUE)

## Lost link: release the page instead of leaving it stuck.
static func _expire(app, sequence: int) -> void:
	if not is_instance_valid(app) or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	_clear_pending(app, sequence)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = DEFAULT_FAIL
	refresh(app)

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != World.MEINONG_DAY.ACTION or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	var cue:=str(app.modal.get_meta(PENDING_CUE,""))
	_clear_pending(app, sequence)
	var ok := bool(result.get("ok", false))
	if ok and not cue.is_empty() and app.sound!=null:
		app.sound.play_cue(cue)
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

static func _refresh_carry(app, s: Dictionary, shown: bool) -> void:
	var box := _node(app, "MeiCarry")
	if box == null:
		return
	var items := carry(s) if shown else []
	box.visible = not items.is_empty()
	if box.get_meta("displayed_items",[])==items:return
	box.set_meta("displayed_items",items.duplicate())
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	for i in range(items.size()):
		var t := TextureRect.new()
		t.texture = _icon(str(items[i]))
		t.custom_minimum_size = Vector2(40, 40) if i == 0 else Vector2(28, 28)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.tooltip_text = "%s蘿蔔" % SIZE_NAMES.get(str(items[i]), "")
		box.add_child(t)

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var site := _site(app)
	var kind := kind_of(site)
	var page := state(s)
	var live := is_live(s)
	var claimed := bool(page.get("claimed", false))
	var open_play := live and not claimed
	var pending: bool = app.modal.has_meta(PENDING)
	var line := status_text(s, site)
	var status := _node(app, "MeiStatus") as Label
	if status != null:
		status.text = str(line[0])
		status.add_theme_color_override("font_color", line[1])
	var stages := _node(app, "MeiStages")
	if stages != null:
		stages.visible = live
		var prog := progress(s)
		for i in range(STAGES.size()):
			var chip := _node(app, "MeiStage_%d" % i) as Label
			if chip != null:
				chip.text = ("✓ " if prog[i][1] else "") + str(prog[i][0])
				chip.add_theme_color_override("font_color", GOOD if prog[i][1] else DIM)
	var note := _node(app, "MeiNote") as Label
	if note != null:
		if not live:
			note.text = str(World.MEINONG_FARM.CASE[World.MEINONG_FARM.ORDER.find(kind)].text)
		else:
			note.text = meal_hint(s) if kind in ["guide","soup","dry"] else ""
		note.visible = not note.text.is_empty()
	_refresh_carry(app, s, open_play and kind in ["sort", "soup", "dry"])
	# pulling
	for i in range(6):
		var size := plot_size(s, i)
		var b := _node(app, "MeiPull_%d" % i) as Button
		if b != null:
			b.text = "第%d株・%s" % [i % 3 + 1, "%s" % SIZE_NAMES.get(size, "")] if not size.is_empty() \
				else "第%d株・已拔" % [i % 3 + 1]
			b.icon = _icon(size)
			b.tooltip_text = "%s蘿蔔（%s）" % [SIZE_NAMES.get(size, ""), SIZE_HINT.get(size, "")] if not size.is_empty() else ""
		_set_button(app, "MeiPull_%d" % i, open_play and i in pull_range(kind),
			not pending and allowed(s, "pull:%d" % i, site))
	# sorting
	for id in SIZES:
		var sb := _node(app, "MeiSort_%s" % id) as Button
		if sb != null:
			sb.text = "%s籃　%d/1" % [SIZE_NAMES[id],sorted_count(s,id)]
		_set_button(app, "MeiSort_%s" % id, open_play and kind == "sort",
			not pending and allowed(s, "sort_shared:%s" % id, site))
	# deliver / claim
	var db := _node(app, "MeiDeliver") as Button
	if db != null:
		db.text = "送去%s" % DISH_NAMES.get(kind, "")
		db.icon = _icon(kind)
	_set_button(app, "MeiDeliver", open_play and kind in ["soup", "dry"] and delivered(s).is_empty(),
		not pending and allowed(s, "deliver:%s" % kind, site))
	_set_button(app, "MeiClaim", allowed(s,"claim",site), not pending)
	var taste := _node(app,"MeiTaste") as Button
	taste.text = "今年已喝過熱湯" if page.get("tasted",false) else "喝一碗熱湯"
	_set_button(app,"MeiTaste",kind=="soup" and page.get("meal",false),not pending and allowed(s,"taste",site))
	_set_button(app, "MeiMap", not live or kind == "guide", true)
	var acts := _node(app, "MeiActions")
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
	for b in app.modal.find_children("Mei*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return
