extends RefCounted
## 第 20 章「渡口小幫手」日常委託頁。規則與進度在 World.PORT_ERRAND（快照
## snapshot[VIEW_KEY].step），這裡只讀快照、送 ACTION，不扣任何費用。
## 流程：0 接下 → 1 到渡口站點查看 → 2 回公告板領取 → 3 已領（酬勞 PAY 鈴幣）。
## 一頁小面板：標題圖示 → 目前階段 → 下一步 → 酬勞 → 三顆按鈕。結構只建一次，refresh() 只改文字與按鈕狀態。
const Errand = preload("res://scripts/port_errand.gd")
const CropCatalog = preload("res://scripts/crop_catalog.gd")
const ICON = preload("res://assets/ui-inventory/rope.png")
const LAYOUT := "port_errand"
const TITLE := "渡口小幫手"
const INK := Color("303e32")
const MUTED := Color("7a6f58")
const GOOD := Color("3e664b")
const PENDING := "port_errand_pending"
const SHOP_LINK := "port_errand_shop_link"

enum Step { ACCEPT, INSPECT, CLAIM, PAID }

## 階段文字：[階段, 下一步]
const STAGES := {
	Step.ACCEPT: ["棧橋繫船索巡查", "查好後回公告板報到。"],
	Step.INSPECT: ["前往棧橋巡查點", "走近繫船索，按 {interact} 查看。"],
	Step.CLAIM: ["巡查完成", "回渡口公告板領工錢。"],
	Step.PAID: ["今天的委託完成了", "明天可再接委託。"],
}

static func step_of(s: Dictionary) -> int:
	return clampi(int(s.get(Errand.VIEW_KEY,{}).get("step",0)),Step.ACCEPT,Step.PAID)

static func _at_board(app) -> bool:
	var data:Dictionary=app.session.snapshot
	var guest:Dictionary=data.get("players",{}).get(app.session.own_id,{})
	return data.get("region_id","home")=="home" and not guest.is_empty() and Vector2(guest.x,guest.y).distance_to(Vector2(Errand.BOARD)+Vector2(0.5,0.5))<=Errand.BOARD_REACH

# ------------------------------------------------------------------ board --

static func add_board_link(app, column: VBoxContainer) -> void:
	var entry: Button = app.button(TITLE, open.bind(app))
	entry.name = "PortErrandBoardLink"
	column.add_child(entry)
	if needs_help(app):column.move_child(entry,0)

static func needs_help(app) -> bool:
	var s:Dictionary=app.session.snapshot
	var guest:Dictionary=s.get("players",{}).get(app.session.own_id,{})
	return s.has(Errand.VIEW_KEY) and not guest.is_empty() and int(guest.coins)<int(CropCatalog.CROPS.radish.seed_price) and step_of(s)!=Step.PAID

static func add_shop_link(app, column: VBoxContainer) -> void:
	var link:Button=app.button("鈴幣不足？找渡口小幫手",func():
		app._map_menu(app._shop,"返回種子攤")
		if is_instance_valid(app.map_view):app.map_view.select_home_route(Errand.ACTION))
	link.name="PortErrandShopRoute"
	link.visible=needs_help(app)
	column.add_child(link)
	column.move_child(link,0)
	app.modal.set_meta(SHOP_LINK,link)

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout", "") == LAYOUT

static func open(app) -> void:
	var body: VBoxContainer = app._open_modal(TITLE,false,true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	body.add_theme_constant_override("separation", 8)
	var head := HBoxContainer.new()
	head.name = "PortErrandHeader"
	head.add_theme_constant_override("separation", 10)
	body.add_child(head)
	var icon := TextureRect.new()
	icon.name = "PortErrandIcon"
	icon.texture = ICON
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(40, 40)
	head.add_child(icon)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 2)
	head.add_child(texts)
	_label(app, texts, "PortErrandStage", 20, INK)
	_label(app, texts, "PortErrandPay", 15, MUTED)
	_label(app, body, "PortErrandNext", 17, INK)
	var bar := HFlowContainer.new()
	bar.name = "PortErrandActions"
	bar.add_theme_constant_override("h_separation", 8)
	bar.add_theme_constant_override("v_separation", 6)
	body.add_child(bar)
	_button(app, bar, "PortErrandAccept", "接下委託", _send.bind(app, "accept"))
	_button(app, bar, "PortErrandRoute", "在地圖找路", _route.bind(app))
	_button(app, bar, "PortErrandClaim", "領工錢", _send.bind(app, "claim"))
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.call_deferred(app)

static func _label(app, parent: Node, id: String, size: int, color: Color) -> Label:
	var l: Label = app.label("", size)
	l.name = id
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", color)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(l)
	return l

static func _button(app, parent: Node, id: String, caption: String, callback: Callable) -> Button:
	var b: Button = app.button(caption, callback)
	b.name = id
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 36)
	b.add_theme_font_size_override("font_size", 17)
	parent.add_child(b)
	return b

## main._layout_preview：置中、高度隨內容，1024×640 在 125% 也放得下。
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(480.0, bounds.x - 24.0)
	var cap := bounds.y - 16.0
	var height := minf(cap, 300.0)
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
	app._map_menu(open.bind(app), "返回渡口小幫手")
	if is_instance_valid(app.map_view):app.map_view.select_home_route(Errand.ACTION)

static func _send(app, payload: String) -> void:
	if not is_open(app) or app.modal.has_meta(PENDING) or not _at_board(app):
		return
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = ""
	app.modal.set_meta(PENDING,app.session.counter+1)
	app.modal.set_meta("port_errand_payload",payload)
	app.session.perform(Errand.ACTION,Errand.BOARD,payload)
	refresh(app)

## 在站點按互動鍵：直接送出查看，不開視窗。結果由 handle_result 以提示顯示。
static func inspect(app) -> void:
	if step_of(app.session.snapshot)==Step.INSPECT:app.session.perform(Errand.ACTION,Errand.SITE,"inspect")

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action!=Errand.ACTION or not is_open(app) or int(app.modal.get_meta(PENDING,0))!=sequence:
		return
	var payload:String=app.modal.get_meta("port_errand_payload","")
	app.modal.remove_meta(PENDING)
	app.modal.remove_meta("port_errand_payload")
	var ok: bool = bool(result.get("ok", false))
	var message := str(result.get("message", "" if ok else "這一步沒有完成，請再試一次。"))
	if is_instance_valid(app.modal_feedback):app.modal_feedback.text = message
	if ok and app.sound and payload == "claim":
		app.sound.play_cue("reward")
	refresh(app)

static func refresh_open(app) -> void:
	if is_open(app):
		refresh(app)
	elif is_instance_valid(app.modal) and app.modal.has_meta(SHOP_LINK):
		var link:Button=app.modal.get_meta(SHOP_LINK)
		link.visible=needs_help(app)

# ---------------------------------------------------------------- refresh --

static func _node(app, id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_open(app) else null

static func _set_button(app, id: String, shown: bool, enabled: bool) -> void:
	var b := _node(app, id) as Button
	if b == null:
		return
	b.visible = shown
	b.disabled = not enabled
	b.focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE

static func refresh(app) -> void:
	if not is_open(app):
		return
	var stage := _node(app, "PortErrandStage") as Label
	var next := _node(app, "PortErrandNext") as Label
	var money := _node(app, "PortErrandPay") as Label
	var step := step_of(app.session.snapshot)
	var busy:bool=app.modal.has_meta(PENDING)
	var near:=_at_board(app)
	stage.text = STAGES[step][0]
	stage.add_theme_color_override("font_color", GOOD if step == Step.PAID else INK)
	next.text = app.binding_text(STAGES[step][1])
	money.text = ("已領 %d 鈴幣" if step==Step.PAID else "工錢 %d 鈴幣・每日一次") % Errand.PAY
	_set_button(app, "PortErrandAccept", step==Step.ACCEPT and near, not busy)
	_set_button(app, "PortErrandRoute", step==Step.INSPECT or (step!=Step.PAID and not near), not busy)
	var route:=_node(app,"PortErrandRoute") as Button
	route.text="在地圖找棧橋" if step==Step.INSPECT else "在地圖找公告板"
	_set_button(app, "PortErrandClaim", step==Step.CLAIM and near, not busy)
	_focus(app)

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
		return
	for b in app.modal.find_children("PortErrand*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return
