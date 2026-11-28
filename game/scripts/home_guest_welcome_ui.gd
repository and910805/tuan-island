extends RefCounted
## Compact plaque card for a registered guest room (keepsake_nuannuan_room furniture).
## main.gd calls open(app, tile) when the player interacts with the furniture.
## The room inspection supplies the visitor's visibility and the nearest available seat.

const HouseRooms = preload("res://scripts/house_rooms.gd")
const KeepsakeArt = preload("res://scripts/resident_keepsake_art.gd")
const PixelTheme = preload("res://scripts/inventory_pixel_theme.gd")
const BuildThumbnail = preload("res://scripts/pixel_build_thumbnail.gd")
const Goals = preload("res://scripts/resident_goals.gd")
const World = preload("res://scripts/world.gd")

const LAYOUT := "home_guest_welcome"
const TITLE := "客房門牌"

const WARM := Color("8b5532")
const OK := Color("4e7058")
const MUTED := Color("7a6f58")
## Thumbnail footprint matching house_ui.gd THUMB_SIZE.
const THUMB_SIZE := Vector2(32, 48)

static func open(app, tile: Vector2i) -> void:
	var body: VBoxContainer = app._open_modal(TITLE,false,true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta("guest_welcome_body", body)
	app.modal.set_meta("guest_welcome_tile", tile)
	if app.village_art_preview:
		app.modal.theme = PixelTheme.make(app.hud.theme)
		app.modal.add_theme_stylebox_override("panel", PixelTheme.frame_style())
	body.add_theme_constant_override("separation", 10)
	refresh_open(app)

## main._layout_preview: compact card, centred, height fits content.
static func layout(app, bounds: Vector2) -> void:
	if not is_instance_valid(app.modal):
		return
	var modal: Control = app.modal
	var cap := Vector2(minf(460, bounds.x - 24), minf(415, bounds.y - 20))
	var outer := modal.find_child("ModalScroll", true, false) as Control
	var content := modal.find_child("ModalContent", true, false) as Control
	if outer != null and content != null:
		var chrome: float = modal.get_combined_minimum_size().y - outer.get_combined_minimum_size().y
		cap.y = minf(cap.y, chrome + content.get_combined_minimum_size().y + 2)
	modal.size = cap
	modal.position = ((bounds - modal.size) / 2).floor()

## Called by parent on snapshot update while this modal is open.
static func refresh_open(app) -> void:
	if not is_instance_valid(app.modal) or not app.modal.has_meta("guest_welcome_body"):
		return
	var body: VBoxContainer = app.modal.get_meta("guest_welcome_body")
	var tile: Vector2i = app.modal.get_meta("guest_welcome_tile")
	var info:=HouseRooms.guest_welcome(app.session.snapshot,tile,app.session.own_id)
	if app.modal.has_meta("guest_welcome_view") and app.modal.get_meta("guest_welcome_view")==info:return
	app.modal.set_meta("guest_welcome_view",info)
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	_build(app, body, info)
	app._layout_preview.call_deferred()

# ------------------------------------------------------------------ build --

static func _build(app, body: VBoxContainer, info:Dictionary) -> void:
	if not bool(info.get("visible", false)):
		_build_private(app, body)
		return

	var ready: bool = bool(info.get("ready", false))
	var own: bool = bool(info.get("own", false))
	var can_visit: bool = bool(info.get("can_visit", false))
	var furnished: Dictionary = info.get("furnished", {})
	var seat: String = str(info.get("seat", ""))

	_build_header(app, body, ready, own)
	if furnished.is_empty():
		body.add_child(app.label("把陶牌放在有床、燈和座位的完整房間裡，就能迎接朋友。",14))
	else:
		_build_furniture(app, body, furnished,info.get("furniture_kinds",{}))
	if not seat.is_empty() and can_visit:
		_build_sit(app, body, seat)

static func _build_private(app, body: VBoxContainer) -> void:
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel", PixelTheme.paper_style())
	body.add_child(plate)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	plate.add_child(col)
	var art := _plaque_icon()
	art.name = "GuestWelcomeArt"
	var centre := CenterContainer.new()
	centre.add_child(art)
	col.add_child(centre)
	var msg: Label = app.label("私人空間", 16)
	msg.name="GuestWelcomeStage"
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.add_theme_color_override("font_color", MUTED)
	col.add_child(msg)

static func _build_header(app, body: VBoxContainer, ready: bool, own: bool) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	body.add_child(row)
	row.add_child(_plaque_icon())
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 3)
	row.add_child(col)
	var title_text := "我的客房" if own else "給朋友的客房"
	var title: Label = app.label(title_text, 20)
	title.add_theme_color_override("font_color", WARM)
	col.add_child(title)
	var sub_text: String
	if ready:
		sub_text = "客房已準備好"
	elif own:
		sub_text = "正在布置中"
	else:
		sub_text = "還在準備中"
	var sub: Label = app.label(sub_text, 14)
	sub.name="GuestWelcomeStage"
	sub.add_theme_color_override("font_color", OK if ready else MUTED)
	col.add_child(sub)

static func _build_furniture(app, body: VBoxContainer, furnished: Dictionary, kinds:Dictionary) -> void:
	var paper := PanelContainer.new()
	paper.add_theme_stylebox_override("panel", PixelTheme.paper_style())
	body.add_child(paper)
	var row := HBoxContainer.new()
	row.name = "GuestWelcomeFurniture"
	row.add_theme_constant_override("separation", 20)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	paper.add_child(row)
	var names := {"bed": "床鋪", "lamp": "照明", "chair": "座位"}
	for kind: String in ["bed", "lamp", "chair"]:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 3)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.custom_minimum_size.x=68
		row.add_child(col)
		var holder := CenterContainer.new()
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(holder)
		var frame := Control.new()
		frame.custom_minimum_size = THUMB_SIZE
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		holder.add_child(frame)
		var thumb := BuildThumbnail.new()
		thumb.kind = str(kinds.get(kind,kind))
		frame.add_child(thumb)
		var ok: bool = bool(furnished.get(kind, false))
		var lbl: Label = app.label(("✓ " if ok else "○ ") + names[kind], 14)
		lbl.autowrap_mode=TextServer.AUTOWRAP_OFF
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_color_override("font_color", OK if ok else MUTED)
		col.add_child(lbl)

static func _build_sit(app, body: VBoxContainer, seat: String) -> void:
	var sit: Button = app.button("在客房裡坐坐", func():
		app.session.perform(Goals.MASTER_BENCH_SIT, World.cell(seat))
		app._close_modal())
	sit.name = "GuestWelcomeSit"
	sit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(sit)

# ---------------------------------------------------------------- helpers --

static func _plaque_icon() -> TextureRect:
	var art := TextureRect.new()
	art.texture = KeepsakeArt.piece("keepsake_nuannuan_room")
	art.custom_minimum_size = Vector2(40, 40)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return art
