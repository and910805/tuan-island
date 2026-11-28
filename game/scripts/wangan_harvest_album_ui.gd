extends RefCounted
## 秋收展個人相簿。唯讀：只讀 Show.VIEW_KEY 快照的 log，不送任何動作。
## open(app, back) 開啟一頁式 modal，每次顯示一個年份的展示卡，
## 預設顯示最新年份，前後各翻一年，到底停止。
## 也可由展示結果頁呼叫，back 傳回正確上層即可。

const Show := preload("res://scripts/wangan_harvest_show.gd")
const ItemArt := preload("res://scripts/inventory_item_art.gd")
const Pixel := preload("res://scripts/inventory_pixel_theme.gd")
const World := preload("res://scripts/world.gd")

const LAYOUT := "wangan_harvest_album"
const INK := Color("303e32")
const DIM := Color("5a6042")
const GOLD := Color("694416")

# ─── data helpers ───────────────────────────────────────────────────────────

static func _log(app) -> Array:
	var v: Variant = app.session.snapshot.get(Show.VIEW_KEY, {})
	var view: Dictionary = v if v is Dictionary else {}
	var raw: Variant = view.get("log", [])
	return raw if raw is Array else []

# ─── modal identity ──────────────────────────────────────────────────────────

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.get_meta("life_modal_layout", "") == LAYOUT

static func _node(app, id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_open(app) else null

# ─── open ────────────────────────────────────────────────────────────────────

static func open(app, back: Callable) -> void:
	var log := _log(app)
	var body: VBoxContainer = app._open_modal("望安秋收手帳", false, true)
	body.name = "HarvestAlbumBody"
	app.modal.name = "HarvestAlbum"
	app.modal.theme = Pixel.make(app.hud.theme)
	app.modal.add_theme_stylebox_override("panel", Pixel.frame_style())
	app.modal.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta("harvest_album_index", maxi(log.size() - 1, 0))
	body.add_theme_constant_override("separation", 10)

	# Year navigation row
	var nav := HBoxContainer.new()
	nav.name = "HarvestAlbumNav"
	nav.alignment = BoxContainer.ALIGNMENT_CENTER
	nav.add_theme_constant_override("separation", 12)
	body.add_child(nav)

	var prev_btn: Button = app.button("◀ 上一年", _prev.bind(app))
	prev_btn.name = "HarvestAlbumPrevious"
	prev_btn.focus_mode = Control.FOCUS_ALL
	nav.add_child(prev_btn)

	var year_label: Label = app.label("", 18)
	year_label.name = "HarvestAlbumYear"
	year_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	year_label.custom_minimum_size.x = 100
	year_label.add_theme_color_override("font_color", INK)
	nav.add_child(year_label)

	var next_btn: Button = app.button("下一年 ▶", _next.bind(app))
	next_btn.name = "HarvestAlbumNext"
	next_btn.focus_mode = Control.FOCUS_ALL
	nav.add_child(next_btn)

	# Card panel
	var card := PanelContainer.new()
	card.name = "HarvestAlbumCard"
	card.add_theme_stylebox_override("panel", Pixel.paper_style())
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(card)
	var card_body := VBoxContainer.new()
	card_body.add_theme_constant_override("separation", 8)
	card.add_child(card_body)

	# Program header: icon + title
	var prog_row := HBoxContainer.new()
	prog_row.name = "HarvestAlbumProgRow"
	prog_row.alignment = BoxContainer.ALIGNMENT_CENTER
	prog_row.add_theme_constant_override("separation", 8)
	card_body.add_child(prog_row)

	var prog_icon := TextureRect.new()
	prog_icon.name = "HarvestAlbumProgIcon"
	prog_icon.custom_minimum_size = Vector2(28, 28)
	prog_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	prog_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	prog_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	prog_row.add_child(prog_icon)

	var prog_title: Label = app.label("", 18)
	prog_title.name = "HarvestAlbumTitle"
	prog_title.add_theme_color_override("font_color", GOLD)
	prog_row.add_child(prog_title)

	# Score + categories
	var score_label: Label = app.label("", 16)
	score_label.name = "HarvestAlbumScore"
	score_label.add_theme_color_override("font_color", INK)
	score_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_body.add_child(score_label)

	# Official / replay badge
	var badge_label: Label = app.label("", 15)
	badge_label.name = "HarvestAlbumBadge"
	badge_label.add_theme_color_override("font_color", DIM)
	card_body.add_child(badge_label)

	# Up to six item slots
	var goods := HFlowContainer.new()
	goods.name = "HarvestAlbumGoods"
	goods.alignment = FlowContainer.ALIGNMENT_CENTER
	goods.add_theme_constant_override("h_separation", 8)
	goods.add_theme_constant_override("v_separation", 6)
	card_body.add_child(goods)
	for i in Show.MAX_ITEMS:
		goods.add_child(_make_slot(app, i))

	# Empty-log placeholder (shown when log is empty)
	var empty_label: Label = app.label("這裡還沒有秋收展的紀錄。", 16)
	empty_label.name = "HarvestAlbumEmpty"
	empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_label.add_theme_color_override("font_color", DIM)
	body.add_child(empty_label)

	# Footer with back button
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 8)
	body.add_child(footer)
	var back_btn: Button = app.button("返回", back)
	back_btn.name = "HarvestAlbumBack"
	back_btn.focus_mode = Control.FOCUS_ALL
	footer.add_child(back_btn)

	_refresh(app)
	app._layout_preview.call_deferred()
	_focus.call_deferred(app)

static func _make_slot(app, index: int) -> PanelContainer:
	var slot := PanelContainer.new()
	slot.name = "HarvestAlbumSlot_%d" % index
	slot.custom_minimum_size = Vector2(88, 84)
	slot.add_theme_stylebox_override("panel", Pixel.paper_style())
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	slot.add_child(vb)
	var icon_rect := TextureRect.new()
	icon_rect.name = "HarvestAlbumSlotIcon_%d" % index
	icon_rect.custom_minimum_size = Vector2(40, 40)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(icon_rect)
	var name_label: Label = app.label("", 13)
	name_label.name = "HarvestAlbumSlotName_%d" % index
	name_label.add_theme_color_override("font_color", INK)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	vb.add_child(name_label)
	return slot

# ─── navigation ──────────────────────────────────────────────────────────────

static func _prev(app) -> void:
	if not is_open(app):
		return
	var idx := int(app.modal.get_meta("harvest_album_index", 0))
	app.modal.set_meta("harvest_album_index", maxi(idx - 1, 0))
	_refresh(app)
	_focus.call_deferred(app)

static func _next(app) -> void:
	if not is_open(app):
		return
	var log := _log(app)
	var idx := int(app.modal.get_meta("harvest_album_index", 0))
	app.modal.set_meta("harvest_album_index", mini(idx + 1, maxi(log.size() - 1, 0)))
	_refresh(app)
	_focus.call_deferred(app)

# ─── refresh ─────────────────────────────────────────────────────────────────

static func _refresh(app) -> void:
	if not is_open(app):
		return
	var log := _log(app)
	var has_log := not log.is_empty()
	var idx := clampi(int(app.modal.get_meta("harvest_album_index", 0)), 0, maxi(log.size() - 1, 0))
	app.modal.set_meta("harvest_album_index", idx)

	var card_node := _node(app, "HarvestAlbumCard")
	if card_node != null:
		card_node.visible = has_log
	var empty_node := _node(app, "HarvestAlbumEmpty")
	if empty_node != null:
		empty_node.visible = not has_log
	var nav_node := _node(app, "HarvestAlbumNav")
	if nav_node != null:
		nav_node.visible = has_log

	var prev_btn := _node(app, "HarvestAlbumPrevious") as Button
	if prev_btn != null:
		prev_btn.disabled = idx <= 0
	var next_btn := _node(app, "HarvestAlbumNext") as Button
	if next_btn != null:
		next_btn.disabled = idx >= log.size() - 1

	var year_lbl := _node(app, "HarvestAlbumYear") as Label
	if year_lbl != null:
		year_lbl.text = ""

	if not has_log:
		return

	var entry: Dictionary = log[idx]
	var year := int(entry.get("year", 1))
	var score := int(entry.get("score", 0))
	var items_raw: Variant = entry.get("items")
	var has_items := items_raw is Array and not (items_raw as Array).is_empty()
	var official_raw: Variant = entry.get("official")
	var prog := Show.program(year)

	if year_lbl != null:
		year_lbl.text = "第 %d 年" % year

	var prog_icon_node := _node(app, "HarvestAlbumProgIcon") as TextureRect
	if prog_icon_node != null:
		var icon_id: String = str(prog.get("icon", ""))
		prog_icon_node.texture = ItemArt.icon(icon_id) if not icon_id.is_empty() else null

	var prog_title_node := _node(app, "HarvestAlbumTitle") as Label
	if prog_title_node != null:
		prog_title_node.text = str(prog.get("title", ""))

	var score_node := _node(app, "HarvestAlbumScore") as Label
	if score_node != null:
		if has_items:
			var cats: Array = []
			for it: Variant in (items_raw as Array):
				var cat := Show.category_of(str(it))
				if not cat.is_empty() and not cats.has(cat):
					cats.append(cat)
			var cat_names: PackedStringArray
			for c in cats:
				cat_names.append(str(Show.CATEGORY_NAMES.get(c, c)))
			score_node.text = "展出 %d 類・%s" % [score, "、".join(cat_names)]
		else:
			score_node.text = "展出 %d 類" % score

	var badge_node := _node(app, "HarvestAlbumBadge") as Label
	if badge_node != null:
		badge_node.text = ("正式展出" if bool(official_raw) else "補展") if official_raw is bool else "舊手記只留下展出類別數。"

	var goods_node := _node(app, "HarvestAlbumGoods")
	if goods_node != null:
		goods_node.visible = has_items
		var items: Array = items_raw as Array if has_items else []
		for i in Show.MAX_ITEMS:
			var slot := _node(app, "HarvestAlbumSlot_%d" % i)
			if slot == null:
				continue
			if i < items.size():
				slot.visible = true
				var item_id := str(items[i])
				var display_id := item_id.trim_prefix(Show.QUALITY_PREFIX)
				var icon_rect := _node(app, "HarvestAlbumSlotIcon_%d" % i) as TextureRect
				if icon_rect != null:
					icon_rect.texture = ItemArt.icon(item_id)
				var name_lbl := _node(app, "HarvestAlbumSlotName_%d" % i) as Label
				if name_lbl != null:
					name_lbl.text = str(World.NAMES.get(display_id, display_id))
			else:
				slot.visible = false
				var unused := _node(app, "HarvestAlbumSlotIcon_%d" % i) as TextureRect
				if unused != null:
					unused.texture = null

# ─── focus ───────────────────────────────────────────────────────────────────

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() \
			and not (owner is Button and (owner as Button).disabled):
		return
	for id in ["HarvestAlbumPrevious", "HarvestAlbumNext", "HarvestAlbumBack"]:
		var btn := _node(app, id) as Button
		if btn != null and btn.is_visible_in_tree() and not btn.disabled \
				and btn.focus_mode == Control.FOCUS_ALL:
			btn.grab_focus()
			return

# ─── layout ──────────────────────────────────────────────────────────────────

static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(640.0, bounds.x - 24.0)
	var cap := bounds.y - 16.0
	var height := minf(cap, 520.0)
	modal.size.x = width
	var outer := modal.find_child("ModalScroll", true, false) as Control
	var content := modal.find_child("HarvestAlbumBody", true, false) as Control
	if outer != null and content != null:
		var chrome: float = modal.get_combined_minimum_size().y - outer.get_combined_minimum_size().y
		height = minf(cap, chrome + content.get_combined_minimum_size().y + 2.0)
	modal.size = Vector2(width, height)
	modal.position = Vector2(floorf((bounds.x - width) / 2.0), floorf((bounds.y - height) / 2.0))
