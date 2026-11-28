extends RefCounted
## 第 21 章「望安道路專案」一頁檔案。規則與進度在 World.ROAD_PROJECT（快照 road_project
## {ready, connected:[站點 id], complete}），這裡只讀快照，不送動作、不扣費用：路要用一般建造鋪。
## 野餐與河灣橋都完成後才解鎖資訊。重點是「真的接起來的路線」：四站一列、每站一顆標籤，
## 再告訴玩家下一段要接到哪裡。結構只建一次，refresh() 只改文字與按鈕狀態。
const Roads = preload("res://scripts/road_project.gd")
const BuildThumbnail = preload("res://scripts/pixel_build_thumbnail.gd")
const LAYOUT := "road_project"
const TITLE := "望安道路專案"
const INK := Color("303e32")
const MUTED := Color("7a6f58")
const GOOD := Color("3e664b")
const CHIP_ON := Color("d7e8c9")
const CHIP_OFF := Color("efe4c8")
const CHIP_EDGE := Color("8a7a52")
const CHIP_NAMES := {"grove":"資源林","board":"公告板","dock":"棧橋","south":"南岸"}

# ------------------------------------------------------------ pure helpers --

static func state(s: Dictionary) -> Dictionary:
	return s.get(Roads.VIEW_KEY, {})

static func stop_name(id: String) -> String:
	return str(Roads.STOPS.get(id,{}).get("name",""))

static func connected_ids(s: Dictionary) -> Array:
	return state(s).get("connected", [])

static func is_complete(s: Dictionary) -> bool:
	return state(s).get("complete", false) == true

static func unlocked(s: Dictionary) -> bool:
	return state(s).get("ready",false)==true

static func first_unconnected(s: Dictionary) -> String:
	var done := connected_ids(s)
	for id:String in Roads.STOPS:
		if id not in done:
			return id
	return ""

# ------------------------------------------------------------------ board --

static func add_board_link(app, column: VBoxContainer) -> void:
	var entry: Button = app.button(TITLE, open.bind(app))
	entry.name = "RoadProjectLink"
	column.add_child(entry)

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout", "") == LAYOUT

static func open(app) -> void:
	var body: VBoxContainer = app._open_modal(TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	body.add_theme_constant_override("separation", 6)
	var head := HBoxContainer.new()
	head.name = "RoadProjectHeader"
	head.add_theme_constant_override("separation", 8)
	body.add_child(head)
	for kind in ["path", "spring_pebble_path"]:
		_thumb(head, kind)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 0)
	head.add_child(texts)
	_label(app, texts, "RoadProjectStage", 19, INK)
	_label(app, texts, "RoadProjectCount", 14, MUTED)
	_label(app, body, "RoadProjectHow", 15, INK)
	var row := HFlowContainer.new()
	row.name = "RoadProjectRoute"
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 4)
	body.add_child(row)
	for id:String in Roads.STOPS:
		_chip(app, row, id)
	_label(app, body, "RoadProjectNext", 16, INK)
	var bar := HFlowContainer.new()
	bar.name = "RoadProjectActions"
	bar.add_theme_constant_override("h_separation", 8)
	bar.add_theme_constant_override("v_separation", 6)
	body.add_child(bar)
	var map_button: Button = app.button("在地圖查看路線", _route.bind(app))
	map_button.name = "RoadProjectMap"
	map_button.focus_mode = Control.FOCUS_ALL
	map_button.custom_minimum_size = Vector2(0, 34)
	map_button.add_theme_font_size_override("font_size", 16)
	bar.add_child(map_button)
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.call_deferred(app)

## 一格 32×48 的現有建造縮圖（石板路／泉邊卵石路），原樣顯示、不新增圖檔。
static func _thumb(parent: Node, kind: String) -> void:
	var frame := Control.new()
	frame.name = "RoadProjectIcon_" + kind
	frame.custom_minimum_size = Vector2(32, 48)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	parent.add_child(frame)
	var picture := BuildThumbnail.new()
	picture.kind = kind
	frame.add_child(picture)

static func _label(app, parent: Node, id: String, size: int, color: Color) -> Label:
	var l: Label = app.label("", size)
	l.name = id
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", color)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(l)
	return l

static func _chip(app, parent: Node, id: String) -> void:
	var panel := PanelContainer.new()
	panel.name = "RoadProjectChip_" + id
	panel.custom_minimum_size = Vector2(104, 30)
	parent.add_child(panel)
	var l: Label = app.label("", 14)
	l.name = "Text"
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", INK)
	panel.add_child(l)

static func _style(on: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = CHIP_ON if on else CHIP_OFF
	box.border_color = GOOD if on else CHIP_EDGE
	box.set_border_width_all(2)
	box.set_corner_radius_all(3)
	box.content_margin_left = 6
	box.content_margin_right = 6
	box.content_margin_top = 3
	box.content_margin_bottom = 3
	return box

## main._layout_preview：置中、高度隨內容；1024×640 在 125%（約 819×512 可用）也不裁切，內容太高時由內部捲動。
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(500.0, bounds.x - 24.0)
	var cap := bounds.y - 16.0
	var height := minf(cap, 340.0)
	modal.size.x = width
	var outer := modal.find_child("ModalScroll", true, false) as Control
	var content := modal.find_child("ModalContent", true, false) as Control
	if outer != null and content != null:
		var chrome: float = modal.get_combined_minimum_size().y - outer.get_combined_minimum_size().y
		height = minf(cap, chrome + content.get_combined_minimum_size().y + 2.0)
	modal.size = Vector2(width, height)
	modal.position = Vector2(floorf((bounds.x - width) / 2.0), floorf((bounds.y - height) / 2.0))

# ---------------------------------------------------------------- actions --

static func _route(app) -> void:
	var s: Dictionary = app.session.snapshot
	if not unlocked(s):return
	var target:="board" if is_complete(s) else first_unconnected(s)
	app._map_menu(open.bind(app), "返回道路專案")
	if not is_instance_valid(app.map_view):
		return
	if target != "":
		app.map_view.highlight_festival(Roads.STOPS[target].cell)
		app.map_view.select_home_route(Roads.ROUTE_PREFIX + target)

static func refresh_open(app) -> void:
	if is_open(app):
		refresh(app)

# ---------------------------------------------------------------- refresh --

static func _node(app, id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_open(app) else null

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var open_info := unlocked(s)
	var done := connected_ids(s)
	var total := Roads.STOPS.size()
	var count := done.size()
	var complete := is_complete(s)
	var stage := _node(app, "RoadProjectStage") as Label
	var counter := _node(app, "RoadProjectCount") as Label
	var how := _node(app, "RoadProjectHow") as Label
	var next := _node(app, "RoadProjectNext") as Label
	var route := _node(app, "RoadProjectRoute") as Control
	var map_button := _node(app, "RoadProjectMap") as Button
	route.visible = open_info
	map_button.visible = open_info
	map_button.disabled = not open_info
	map_button.focus_mode = Control.FOCUS_ALL if open_info else Control.FOCUS_NONE
	if not open_info:
		stage.text = "道路專案尚未開放"
		stage.add_theme_color_override("font_color", MUTED)
		counter.text = "完成野餐、河灣橋通行後解鎖"
		how.text = "先替大家辦好野餐，並讓河灣橋開通，再回來看小島的路。"
		next.text = ""
		next.visible = false
		return
	next.visible = true
	stage.text = "道路全數接通！" if complete else "把四個地點用路接起來"
	stage.add_theme_color_override("font_color", GOOD if complete else INK)
	counter.text = "已接通 %d／%d 站" % [count, total]
	how.text = app.binding_text("按 {build_menu} 選石板路或泉邊卵石路。路鋪到各站三格內，並以相鄰的路面接起來。")
	for id:String in Roads.STOPS:
		var chip := _node(app, "RoadProjectChip_" + str(id)) as PanelContainer
		if chip == null:
			continue
		var linked: bool = id in done
		chip.add_theme_stylebox_override("panel", _style(linked))
		chip.tooltip_text=stop_name(id)
		(chip.get_node("Text") as Label).text = ("✓ " if linked else "○ ") + CHIP_NAMES[id]
	if complete:
		next.text = "四站已接通，里程章已嵌在路面上。"
		next.add_theme_color_override("font_color", GOOD)
	else:
		var target := first_unconnected(s)
		next.text = "下一站去%s，把路接上。" % stop_name(target)
		next.add_theme_color_override("font_color", INK)
	_focus(app)

static func _focus(app) -> void:
	if not is_open(app):
		return
	var holder: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	if holder != null and app.modal.is_ancestor_of(holder) and holder.is_visible_in_tree() and not (holder is Button and (holder as Button).disabled):
		return
	for b in app.modal.find_children("RoadProject*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return
