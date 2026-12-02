extends RefCounted
## 東港「造船工坊」事件頁（原創民間模型船工藝）。規則與進度在 session／World，這裡只讀快照
## "own_donggang_shipwright"（view {year,phase,color,flag,watching,can_paint,can_flag,can_claim,cards,claimed}）
## 與 "donggang_shipwright_public"，並對模組 SITE_CELLS[site] 的「權威站位格」送 ACTION 動作：
##   "paint:<color>" 上色　"flag:<design>" 掛旗樣　"claim" 領取今年的收藏卡。
## 不使用玩家目前座標。site：guide 導覽／paint 彩繪／flags 旗樣／pier 碼頭。
## 碼頭夜燈是本機演出，可略過、重播或減少動態。
const Ship := preload("res://scripts/donggang_shipwright.gd")
const Transit := preload("res://scripts/transit.gd")
const Art := preload("res://scripts/donggang_harbor_art.gd")
const Memory := preload("res://scripts/donggang_memory.gd")
const LAYOUT := "donggang_shipwright"
const KEY := "own_donggang_shipwright"
const PUBLIC_KEY := "donggang_shipwright_public"
const TITLE := "東港・港邊船匠夜"
const SITE_META := "dg_site"
const PENDING := "dg_pending"
const LIGHTS_META := "dg_lights"      # "", "playing", "done"
const OVERVIEW_META := "dg_overview"
const PENDING_TIMEOUT := 8.0
const LIGHTS_SECONDS := 6.0
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"
const SITES := ["guide", "paint", "flags", "pier"]
const SOURCES := Memory.SOURCES
const STORY := Memory.TITLE+"\n"+Memory.NARRATION
const NOTE := Memory.HEADING+"｜"+Memory.FACT
const SWATCHES := {"red": Art.RED, "blue": Art.BLUE, "green": Art.GREEN, "yellow": Art.YELLOW, "white": Art.WHITE}
const INK := Color("303e32")
const WARN := Color("9c4b32")
const GOOD := Color("3e664b")
const NIGHT_TINT := Color("8e9ac5")

# ------------------------------------------------------------ pure helpers --

static func action_name() -> String:
	return Ship.ACTION

static func site_cell(site: String) -> Variant:
	return Ship.SITE_CELLS.get(site)

static func state(s: Dictionary) -> Dictionary:
	var page: Variant = s.get(KEY, {})
	return page if page is Dictionary else {}

static func walking_site(snapshot: Dictionary) -> Dictionary:
	if snapshot.get("region_id", "") != Ship.REGION:return {}
	var page := state(snapshot)
	var site := ""
	var action := ""
	if page.get("can_claim", false):
		site = "pier"
		action = "領取船匠夜卡"
	elif page.get("watching", false):
		site = "pier"
		action = "看碼頭點燈"
	elif page.get("can_paint", false) and str(page.get("color", "")).is_empty():
		site = "paint"
		action = "替小船上漆"
	elif page.get("can_flag", false):
		site = "flags"
		action = "替小船掛旗"
	elif page.get("phase") == "invite":
		site = "guide"
		action = "查看開場資訊"
	if site.is_empty():return {}
	var target: Vector2i = Ship.SITE_CELLS[site]
	var label: String = Transit.DONGGANG_LABELS[site]
	# 阿榮在南側步道。從工作台的其他方向靠近，可直接操作工作台。
	return {"activity":Ship.ACTION, "region":Ship.REGION, "cell":target, "label":label, "reach":2.0, "task":action,
		"approaches":[target, target+Vector2i.LEFT, target+Vector2i.RIGHT, target+Vector2i.UP],
		"arrived":"已到%s・收起地圖後可%s"%[label, action]}

static func preset_ids(name: String) -> Array:
	return (Ship.COLORS if name == "COLORS" else Ship.FLAGS).keys()

static func preset_name(name: String, id: String) -> String:
	return str((Ship.COLORS if name == "COLORS" else Ship.FLAGS).get(id, id))

static func swatch_icon(id: String) -> Texture2D:
	var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	img.fill(SWATCHES[id])
	return ImageTexture.create_from_image(img)

static func allowed(s: Dictionary, extra: String, site: String) -> bool:
	var page := state(s)
	if page.is_empty():
		return false
	if extra == "claim":
		return site == "pier" and bool(page.get("can_claim", false))
	if extra.begins_with("paint:"):
		return site == "paint" and bool(page.get("can_paint", false)) and extra.substr(6) in preset_ids("COLORS")
	if extra.begins_with("flag:"):
		return site == "flags" and bool(page.get("can_flag", false)) and extra.substr(5) in preset_ids("FLAGS")
	return false

static func status_text(s: Dictionary, site: String) -> Array:
	var page := state(s)
	if page.is_empty():
		return ["工坊還在整理木料，晚點再來。", WARN]
	if not bool(page.get("festival", false)):
		return ["下次船匠夜是第 %d 年秋季第 7 日。先到港邊走走，或聽阿海聊聊船塢。" % int(page["next_year"]), INK]
	var color := str(page.get("color", ""))
	var flag := str(page.get("flag", ""))
	var mine := "船身：%s　旗樣：%s" % [
		preset_name("COLORS", color) if not color.is_empty() else "未上色",
		preset_name("FLAGS", flag) if not flag.is_empty() else "未掛旗"]
	match site:
		"paint":
			if bool(page.get("can_paint", false)):
				return ["挑一個顏色，替模型船上漆。\n" + mine, INK]
			return ["現在不能上漆。\n" + mine, WARN]
		"flags":
			if bool(page.get("can_flag", false)):
				return ["選一個旗樣掛上桅桿。\n" + mine, INK]
			return ["現在不能換旗樣。\n" + mine, WARN]
		"pier":
			if bool(page.get("card", false)):
				return ["今年的收藏卡已領取。\n" + mine, GOOD]
			if bool(page.get("can_claim", false)):
				return ["模型完成了，可以領取今年的收藏卡。\n" + mine, GOOD]
			if bool(page.get("watching", false)):
				return [str(page.get("show_line", "碼頭已經亮燈。")), GOOD]
			return ["先上漆、掛旗，再回碼頭領卡。\n" + mine, INK]
	return [str(page.get("line", "")), INK]

static func card_line(page: Dictionary) -> String:
	var cards: Variant = page.get("cards", [])
	var n := 0
	if cards is Array or cards is Dictionary:
		n = cards.size()
	elif cards is int:
		n = int(cards)
	return "收藏卡：%d 張" % n

## One short line per public entry ("港邊的其他模型"); tolerant of Array or Dictionary payloads.
static func public_entries(s: Dictionary) -> Array:
	var raw: Variant = s.get(PUBLIC_KEY, [])
	var items: Array = []
	if raw is Dictionary:
		var inner: Variant = (raw as Dictionary).get("models", (raw as Dictionary).get("entries", null))
		items = (inner as Array) if inner is Array else (raw as Dictionary).values()
	elif raw is Array:
		items = raw
	var out: Array = []
	for item: Variant in items:
		if item is Dictionary and (item as Dictionary).has("color"):
			out.append(item)
		if out.size() >= 6:
			break
	return out

static func model_texture(color: String, flag: String, lit: bool) -> Texture2D:
	return Art.model(color, flag, lit)

static func scene_texture() -> Texture2D:
	return Art.texture()

static func icon_texture() -> Texture2D:
	return Art.icon()

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta(SITE_META)

static func _site(app) -> String:
	return str(app.modal.get_meta(SITE_META, "guide")) if is_open(app) else "guide"

static func _label(app, parent: Node, id: String, size: int) -> Label:
	var l: Label = app.label("", size)
	l.name = id
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(l)
	return l

static func _button(app, parent: Node, id: String, caption: String, callback: Callable) -> Button:
	var b: Button = app.button(caption, callback)
	b.name = id
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 32)
	b.add_theme_font_size_override("font_size", 16)
	parent.add_child(b)
	return b

static func _flow(parent: Node, id: String) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.name = id
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 6)
	parent.add_child(f)
	return f

static func open(app, site: String = "guide", overview: bool = false) -> void:
	if site not in SITES:
		site = "guide"
	var body: VBoxContainer = app._open_modal(TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(SITE_META, site)
	app.modal.set_meta(OVERVIEW_META, overview)
	app.modal.set_meta(LIGHTS_META, "")
	body.add_theme_constant_override("separation", 6)

	var scene := TextureRect.new()
	scene.name = "DonggangScene"
	var harbor_crop := AtlasTexture.new()
	harbor_crop.atlas = scene_texture()
	harbor_crop.region = Rect2(60, 162, 648, 216)
	harbor_crop.filter_clip = true
	scene.texture = harbor_crop
	scene.custom_minimum_size = Vector2(0, 116)
	scene.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scene.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	scene.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	scene.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(scene)

	_label(app, body, "DonggangStatus", 17)
	_label(app, body, "DonggangNote", 14).add_theme_color_override("font_color", INK)

	# Model preview (paint / flags / pier) with a local evening-dim overlay.
	var stage := Control.new()
	stage.name = "DonggangStage"
	stage.custom_minimum_size = Vector2(0, 88)
	body.add_child(stage)
	var preview := TextureRect.new()
	preview.name = "DonggangPreview"
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(preview)
	var dusk := ColorRect.new()
	dusk.name = "DonggangDusk"
	dusk.color = Color(0.08, 0.10, 0.22, 0.0)
	dusk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dusk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(dusk)
	stage.move_child(dusk, 0)

	# Guide: short illustrated story, community acknowledgement, primary sources.
	var guide := VBoxContainer.new()
	guide.name = "DonggangGuide"
	guide.add_theme_constant_override("separation", 4)
	body.add_child(guide)
	var illustrated := HBoxContainer.new()
	illustrated.add_theme_constant_override("separation", 12)
	guide.add_child(illustrated)
	var portrait := TextureRect.new()
	portrait.name = "DonggangPortrait"
	portrait.texture = Art.portrait()
	portrait.custom_minimum_size = Vector2(64, 64)
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	illustrated.add_child(portrait)
	var story := _label(app, illustrated, "DonggangStory", 16)
	story.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	story.text = STORY
	var credit := _label(app, guide, "DonggangCommunityNote", 13)
	credit.text = NOTE
	credit.add_theme_color_override("font_color", INK)
	var links := _flow(guide, "DonggangSources")
	for i in SOURCES.size():
		var link := LinkButton.new()
		link.name = "DonggangSource%d" % (i + 1)
		link.text = str(SOURCES[i][0])
		link.uri = str(SOURCES[i][1])
		link.tooltip_text = str(SOURCES[i][1])
		link.add_theme_font_size_override("font_size", 14)
		link.add_theme_color_override("font_color", GOOD)
		link.add_theme_color_override("font_hover_color", INK)
		links.add_child(link)

	_label(app, body, "DonggangCards", 14).add_theme_color_override("font_color", INK)
	_label(app, body, "DonggangPublic", 13).add_theme_color_override("font_color", INK)

	var colors := _flow(body, "DonggangColors")
	for id: String in preset_ids("COLORS"):
		var cb := _button(app, colors, "DonggangColor_%s" % id, preset_name("COLORS", id), _send.bind(app, "paint:%s" % id))
		cb.icon = swatch_icon(id)
	var flags := _flow(body, "DonggangFlags")
	for id: String in preset_ids("FLAGS"):
		_button(app, flags, "DonggangFlag_%s" % id, preset_name("FLAGS", id), _send.bind(app, "flag:%s" % id))

	var acts := _flow(body, "DonggangActions")
	_button(app, acts, "DonggangClaim", "領取收藏卡", _send.bind(app, "claim"))
	_button(app, acts, "DonggangLights", "點亮碼頭小燈", _lights.bind(app))
	_button(app, acts, "DonggangLightsSkip", "略過", _lights_skip.bind(app))
	_button(app, acts, "DonggangOverview", "看工坊故事", _toggle_overview.bind(app))
	_button(app, acts, "DonggangMap", "查看地圖", _map.bind(app))
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.call_deferred(app)

## main._layout_preview: centred, content-height, capped to the window (fits 1024×640 large and 1280×800).
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(640.0, bounds.x - 24.0)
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

static func _toggle_overview(app) -> void:
	if not is_open(app):
		return
	app.modal.set_meta(OVERVIEW_META, not bool(app.modal.get_meta(OVERVIEW_META, false)))
	refresh(app)

static func _send(app, extra: String) -> void:
	if not is_open(app) or app.modal.has_meta(PENDING):
		return
	var site := _site(app)
	var cell: Variant = site_cell(site)
	if cell == null or not allowed(app.session.snapshot, extra, site):
		refresh(app)
		return
	var sequence: int = app.session.counter + 1
	app.modal.set_meta(PENDING, sequence)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = ""
	if int(app.session.perform(action_name(), cell, extra)) == 0:
		_clear_pending(app, sequence)  # session shutting down: nothing was sent
	else:
		app.get_tree().create_timer(PENDING_TIMEOUT).timeout.connect(_expire.bind(app, sequence))
	refresh(app)

static func _clear_pending(app, sequence: int) -> void:
	if is_open(app) and int(app.modal.get_meta(PENDING, 0)) == sequence:
		app.modal.remove_meta(PENDING)

static func _expire(app, sequence: int) -> void:
	if not is_instance_valid(app) or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	_clear_pending(app, sequence)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = DEFAULT_FAIL
	refresh(app)

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != action_name() or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	_clear_pending(app, sequence)
	var ok := bool(result.get("ok", false))
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = str(result.get("message", "" if ok else DEFAULT_FAIL))
	refresh(app)

static func refresh_open(app) -> void:
	if is_open(app):
		refresh(app)

# ------------------------------------------------- local evening light show --

## Purely visual: tweens a dusk overlay on the modal itself; no session call, no world time.
static func _lights(app) -> void:
	if not is_open(app) or str(app.modal.get_meta(LIGHTS_META, "")) == "playing":
		return
	var dusk := _node(app, "DonggangDusk") as ColorRect
	var reduced: bool = app.view != null and bool(app.view.reduced_motion)
	if app.modal.has_meta("dg_tween"):
		var old: Variant = app.modal.get_meta("dg_tween")
		if old is Tween and (old as Tween).is_valid():
			(old as Tween).kill()
		app.modal.remove_meta("dg_tween")
	if reduced or dusk == null:
		_lights_finish(app)
		return
	app.modal.set_meta(LIGHTS_META, "playing")
	dusk.color.a = 0.0
	var tween: Tween = app.modal.create_tween()
	app.modal.set_meta("dg_tween", tween)
	tween.tween_property(dusk, "color:a", 0.45, LIGHTS_SECONDS * 0.6)
	var harbor := _node(app, "DonggangScene")
	harbor.modulate = Color.WHITE
	tween.parallel().tween_property(harbor, "modulate", NIGHT_TINT, LIGHTS_SECONDS * 0.6)
	tween.tween_interval(LIGHTS_SECONDS * 0.4)
	tween.tween_callback(_lights_finish.bind(app))
	refresh(app)

static func _lights_skip(app) -> void:
	if is_open(app) and str(app.modal.get_meta(LIGHTS_META, "")) == "playing":
		if app.modal.has_meta("dg_tween"):
			var t: Variant = app.modal.get_meta("dg_tween")
			if t is Tween and (t as Tween).is_valid():
				(t as Tween).kill()
			app.modal.remove_meta("dg_tween")
		_lights_finish(app)

static func _lights_finish(app) -> void:
	if not is_open(app):
		return
	app.modal.remove_meta("dg_tween")
	app.modal.set_meta(LIGHTS_META, "done")
	var dusk := _node(app, "DonggangDusk") as ColorRect
	if dusk != null:
		dusk.color.a = 0.45
	var harbor := _node(app, "DonggangScene")
	harbor.modulate = NIGHT_TINT
	refresh(app)

# ------------------------------------------------------------------ updates --

static func _node(app, id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_open(app) else null

static func _set_button(app, id: String, shown: bool, enabled: bool) -> void:
	var b := _node(app, id) as Button
	if b != null:
		b.visible = shown
		b.disabled = not enabled

static func _show(app, id: String, shown: bool) -> void:
	var n := _node(app, id)
	if n != null:
		n.visible = shown

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var site := _site(app)
	var page := state(s)
	var pending: bool = app.modal.has_meta(PENDING)
	var lights := str(app.modal.get_meta(LIGHTS_META, ""))
	var lit := lights == "done"
	var line := status_text(s, site)
	var status := _node(app, "DonggangStatus") as Label
	if status != null:
		status.text = str(line[0])
		status.add_theme_color_override("font_color", line[1])
	var is_guide := site == "guide"
	var show_story := is_guide and (bool(app.modal.get_meta(OVERVIEW_META, false)) or page.is_empty())
	var note := _node(app, "DonggangNote") as Label
	if note != null:
		note.text = "東港的模型船工坊：" + "、".join(["彩繪", "旗樣", "碼頭"]) + "。到各處站位上漆、掛旗、領卡。" if is_guide and not show_story else ""
		note.visible = not note.text.is_empty()
	_show(app, "DonggangGuide", show_story)
	var overview := _node(app, "DonggangOverview") as Button
	if overview != null:
		overview.text = "收起工坊故事" if show_story else "看工坊故事"
	_set_button(app, "DonggangOverview", is_guide, true)

	# Preview model from the authoritative view state.
	var color := str(page.get("color", ""))
	var flag := str(page.get("flag", ""))
	var preview := _node(app, "DonggangPreview") as TextureRect
	var watching := bool(page.get("watching", false))
	var can_watch := watching or str(page.get("phase", "")) == "replay"
	var tex: Texture2D = null if is_guide else model_texture(
		("blue" if can_watch else "wood") if color.is_empty() else color,
		"wave" if flag.is_empty() and can_watch else flag, lit)
	if preview != null:
		preview.texture = tex
	_show(app, "DonggangStage", not is_guide and (tex != null or site == "pier"))
	var dusk := _node(app, "DonggangDusk") as ColorRect
	if dusk != null:
		dusk.visible = site == "pier"
		if lights == "":
			dusk.color.a = 0.0

	var cards := _node(app, "DonggangCards") as Label
	if cards != null:
		cards.text = card_line(page) + ("　（今年已領取）" if bool(page.get("card", false)) else "")
		cards.visible = site == "pier" and not page.is_empty()
	var pub := _node(app, "DonggangPublic") as Label
	if pub != null:
		var entries := public_entries(s)
		var bits: Array = []
		for e: Dictionary in entries:
			bits.append("%s／%s" % [preset_name("COLORS", str(e.get("color", ""))), preset_name("FLAGS", str(e.get("flag", "")))])
		pub.text = "碼頭展出的模型船：" + "、".join(bits) if not bits.is_empty() else ""
		pub.visible = site == "pier" and not bits.is_empty()

	var paint := site == "paint"
	var flags := site == "flags"
	_show(app, "DonggangColors", paint)
	_show(app, "DonggangFlags", flags)
	for id: String in preset_ids("COLORS"):
		var b := _node(app, "DonggangColor_%s" % id) as Button
		if b != null:
			b.text = preset_name("COLORS", id) + ("　✓" if color == id else "")
			b.disabled = pending or not allowed(s, "paint:%s" % id, site)
	for id: String in preset_ids("FLAGS"):
		var b2 := _node(app, "DonggangFlag_%s" % id) as Button
		if b2 != null:
			b2.text = preset_name("FLAGS", id) + ("　✓" if flag == id else "")
			b2.disabled = pending or not allowed(s, "flag:%s" % id, site)
	var pier := site == "pier"
	_set_button(app, "DonggangClaim", pier and not bool(page.get("card", false)), not pending and allowed(s, "claim", site))
	var playing := lights == "playing"
	var lights_button := _node(app, "DonggangLights") as Button
	if lights_button != null:
		lights_button.text = "重播夜燈" if lights == "done" else "點亮碼頭小燈"
	_set_button(app, "DonggangLights", pier and can_watch, not playing)
	_set_button(app, "DonggangLightsSkip", pier and playing, true)
	_set_button(app, "DonggangMap", true, true)
	var acts := _node(app, "DonggangActions")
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
	for b in app.modal.find_children("Donggang*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return
