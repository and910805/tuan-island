extends RefCounted
## 新埔曬柿餅日。規則在 World／session（xinpu_persimmon_day.gd），這裡只讀快照 "own_xinpu_persimmon_day"，
## 並對目前站點的格子送動作 "xinpu_persimmon_day"：
##   "prep:<i>"　"dry:<i>:<dir>"　"shelter:<i>"　"claim"（i 從 0 起算）
## open(app, site="guide", overview=false)：site ∈ guide/prep/racks/shelter/table；
## overview=true 是日曆說明頁（只有時間與步驟，沒有遠端動作）。
const Day = preload("res://scripts/xinpu_persimmon_day.gd")
const Art = preload("res://scripts/xinpu_yard_art.gd")
const FarmerDialog = preload("res://scripts/xinpu_farmer_dialog.gd")
const ACTION := Day.ACTION
const KEY := Day.VIEW_KEY
const LAYOUT := "xinpu_persimmon_day"
const SITES := ["guide", "prep", "racks", "shelter", "table"]
const SITE_META := "xpd_site"
const OVERVIEW_META := "xpd_overview"
const PENDING := "xpd_pending"
const PAYLOAD := "xpd_payload"
const SELECTED := "xpd_selected"
const TASTED := "xpd_tasted"
const PENDING_TIMEOUT := 8.0
const DEFAULT_FAIL := "這一步沒有完成，請再試一次。"
const SCENE := "XinpuPersimmonScene"
const SLOTS := Day.TRAYS
const INK := Color("5a3a22")
const SITE_NAMES := {"guide": "柿餅導覽", "prep": "削皮備柿", "racks": "曬柿架", "shelter": "避雨棚", "table": "品嚐桌"}

# ------------------------------------------------------------ pure helpers --

static func title() -> String:
	return Day.TITLE

static func state(s: Dictionary) -> Dictionary:
	var v: Variant = s.get(KEY, {})
	return v if v is Dictionary else {}

static func kind_of(site: String) -> String:
	return site if site in SITES else "guide"

static func _arr(page: Dictionary, key: String) -> Array:
	var v: Variant = page.get(key, [])
	return v if v is Array else []

static func extra_for(site: String, i: int, dir: String = "") -> String:
	match site:
		"prep": return "prep:%d" % i
		"shelter": return "shelter:%d" % i
		"racks": return "dry:%d:%s" % [i, dir] if dir != "" else ""
	return ""

static func allowed(s: Dictionary, extra: String, site: String) -> bool:
	var page := state(s)
	if page.is_empty() or extra == "":
		return false
	if extra == "claim":
		return site == "table" and bool(page.get("can_claim", false))
	var verb:=extra.get_slice(":",0)
	var tray:=extra.get_slice(":",1).to_int()
	var actions:=_arr(page,"actions")
	return Day.site_of(verb)==site and tray>=0 and tray<actions.size() and verb in actions[tray]

static func status_text(s: Dictionary, site: String) -> String:
	var page := state(s)
	if page.is_empty():
		return "柿子正在準備中，稍後再來。"
	if site == "table" and bool(page.get("card", false)):
		return "已收藏今年的曬秋卡。已收藏 %d 屆。" % int(page.get("cards",0))
	if bool(page.get("can_claim", false)):
		return "可以領今年的曬秋卡。" if site == "table" else "三盤備好了，去品嚐桌領卡。"
	if not page.get("can_write",false):return str(page.get("line",""))
	if page.get("rainy",false) and site in ["guide","racks","shelter"]:
		return "下雨了，把備好的果盤搬進棚。"
	match site:
		"prep": return "挑好果子、削皮，再搬到曬架。"
		"racks": return "先選曬架，再點風向相符的果盤。"
		"shelter": return "雨來了就把柿子收進棚。"
		"table": return "柿餅還沒好，先看看大家的成果。"
	return "削、曬、收、嚐。走近各站就能動手。"

static func steps_text() -> String:
	return "① 削皮備柿　② 上架曬　③ 下雨收棚　④ 品嚐桌領柿餅"

static func times_text() -> String:
	return "秋 11 日 09:00–21:00（18:00 試吃）\n秋 12 日 09:00–17:00 可補做"

static func _cell(app) -> Vector2i:
	return Day.SITE_CELLS[_site(app)]

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta(OVERVIEW_META)

static func _overview(app) -> bool:
	return bool(app.modal.get_meta(OVERVIEW_META, false)) if is_open(app) else false

static func _site(app) -> String:
	return str(app.modal.get_meta(SITE_META, "guide")) if is_open(app) else "guide"

static func open(app, site: String = "guide", overview: bool = false) -> void:
	site = kind_of(site)
	var body: VBoxContainer = app._open_modal(title(), false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(OVERVIEW_META, overview)
	app.modal.set_meta(SITE_META, site)
	body.add_theme_constant_override("separation", 6)
	var scene := Scene.new()
	scene.name = SCENE
	body.add_child(scene)
	_label(app, body, "XinpuStatus", 18, false)
	if site=="guide":_label(app,body,"XinpuArchive",14,true)
	if overview:
		_label(app, body, "XinpuTimes", 16, false)
		_label(app, body, "XinpuSteps", 15, true)
	else:
		var acts := HFlowContainer.new()
		acts.name = "XinpuActions"
		acts.add_theme_constant_override("h_separation", 8)
		acts.add_theme_constant_override("v_separation", 6)
		body.add_child(acts)
		for i in SLOTS:
			_button(app, acts, "XinpuSlot%d" % i, "", _send_slot.bind(app, i))
		var dirs := HFlowContainer.new()
		dirs.name = "XinpuDirs"
		dirs.add_theme_constant_override("h_separation", 8)
		body.add_child(dirs)
		for d in 3:
			_button(app, dirs, "XinpuDir%d" % d, "", _pick_dir.bind(app, d))
		_button(app, acts, "XinpuClaim", "領曬秋卡", _send_claim.bind(app))
		_button(app, acts, "XinpuTaste", "嚐一口柿餅", _taste.bind(app))
	if site=="guide":
		_button(app,body,"XinpuGuideMemory","看九降風的回憶",FarmerDialog.open_memory.bind(app,open.bind(app,site,overview)))
	refresh(app)
	app._layout_preview.call_deferred()
	_focus.call_deferred(app)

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
	b.custom_minimum_size = Vector2(0, 32)
	b.add_theme_font_size_override("font_size", 16)
	parent.add_child(b)
	return b

static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(620.0, bounds.x - 24.0)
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

static func _dirs(s: Dictionary) -> Array:
	return _arr(state(s), "racks")

static func _chosen_dir(app) -> String:
	var dirs := _dirs(app.session.snapshot)
	if dirs.is_empty():
		return ""
	var i := clampi(int(app.modal.get_meta(SELECTED, 0)), 0, dirs.size() - 1)
	return str(dirs[i])

static func _pick_dir(app, index: int) -> void:
	app.modal.set_meta(SELECTED, index)
	refresh(app)

static func _send_slot(app, i: int) -> void:
	var site := _site(app)
	_submit(app, extra_for(site, i, _chosen_dir(app) if site == "racks" else ""))

static func _send_claim(app) -> void:
	_submit(app, "claim")

static func _taste(app) -> void:
	if not is_open(app) or _site(app)!="table" or not state(app.session.snapshot).get("tasting",false):return
	app.modal.set_meta(TASTED,true)
	app.sound.play_cue("reward")
	refresh(app)

static func _submit(app, extra: String) -> void:
	if not is_open(app) or _overview(app) or app.modal.has_meta(PENDING):
		return
	if not allowed(app.session.snapshot, extra, _site(app)):
		refresh(app)
		return
	var sequence: int = app.session.counter + 1
	app.modal.set_meta(PENDING, sequence)
	app.modal.set_meta(PAYLOAD, extra)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = ""
	if int(app.session.perform(ACTION, _cell(app), extra)) == 0:
		_clear_pending(app, sequence)
	else:
		app.get_tree().create_timer(PENDING_TIMEOUT).timeout.connect(_expire.bind(app, sequence))
	refresh(app)

static func _clear_pending(app, sequence: int) -> void:
	if is_open(app) and int(app.modal.get_meta(PENDING, 0)) == sequence:
		app.modal.remove_meta(PENDING)
		app.modal.remove_meta(PAYLOAD)

static func _expire(app, sequence: int) -> void:
	if not is_instance_valid(app) or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	_clear_pending(app, sequence)
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = DEFAULT_FAIL
	refresh(app)

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != ACTION or not is_open(app) or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	var payload := str(app.modal.get_meta(PAYLOAD, ""))
	_clear_pending(app, sequence)
	var ok := bool(result.get("ok", false))
	if is_instance_valid(app.modal_feedback):
		app.modal_feedback.text = str(result.get("message", "" if ok else DEFAULT_FAIL))
	if ok and app.sound:
		app.sound.play_cue("reward" if payload == "claim" else "warm_lantern")
	refresh(app)

static func refresh_open(app) -> void:
	if is_open(app):
		refresh(app)

# ------------------------------------------------------------------ updates --

static func _node(app, id: String) -> Control:
	return app.modal.find_child(id, true, false) as Control if is_open(app) else null

static func _text(app, id: String, value: String) -> void:
	var l := _node(app, id) as Label
	if l != null:
		l.text = value

static func _done(site:String,value:int) -> bool:
	return value>=Day.PREPARED if site=="prep" else (value==Day.SHELTERED if site=="shelter" else value>=Day.RACKED)

static func refresh(app) -> void:
	if not is_open(app):
		return
	var s: Dictionary = app.session.snapshot
	var page := state(s)
	var site := _site(app)
	var overview := _overview(app)
	var line := status_text(s, site)
	var host:=str(page.get("host",""))
	if site=="guide" and not host.is_empty():line="%s　%s"%[host,line]
	if site=="table" and app.modal.get_meta(TASTED,false) and page.get("tasting",false):
		line="%s　「%s」"%[host,Day.tasting_line(int(page.get("year",1)))]
	_text(app, "XinpuStatus", "%s　%s" % [SITE_NAMES[site], line] if site != "guide" else line)
	var archive:=_node(app,"XinpuArchive") as Label
	if archive!=null:
		var years:=PackedStringArray()
		for year in _arr(page,"card_years"):years.append(str(int(year)))
		archive.visible=not years.is_empty()
		archive.text="曬秋卡　遊戲年 %s"%"、".join(years)
	var slots:=_arr(page,"own_trays") if site in ["prep","racks","shelter"] else _arr(page,"trays")
	if overview:
		_text(app, "XinpuTimes", times_text())
		_text(app, "XinpuSteps", steps_text())
	else:
		var pending: bool = app.modal.has_meta(PENDING)
		var winds:=_arr(page,"winds")
		for i in SLOTS:
			var b := _node(app, "XinpuSlot%d" % i) as Button
			if b == null:
				continue
			var has_slot := site in ["prep", "racks", "shelter"] and i < maxi(slots.size(), 0)
			var done := has_slot and _done(site,int(slots[i]))
			var tray := str(Day.TRAY_NAMES[i])
			if site=="racks" and i<winds.size():tray+="・%s風"%Day.RACK_NAMES[winds[i]]
			b.visible = has_slot
			b.text = tray+(" ✓" if done else "")
			b.disabled = pending or done or not allowed(s, extra_for(site, i, _chosen_dir(app) if site == "racks" else ""), site)
		var dirs := _dirs(s)
		var picker := _node(app, "XinpuDirs")
		picker.visible = site == "racks" and not dirs.is_empty()
		var chosen := clampi(int(app.modal.get_meta(SELECTED, 0)), 0, maxi(dirs.size() - 1, 0))
		for d in 3:
			var db := _node(app, "XinpuDir%d" % d) as Button
			db.visible = d < dirs.size()
			if d < dirs.size():
				db.text = "%s%s" % ["▸ " if d == chosen else "", {"east": "東", "west": "西", "south": "南", "north": "北"}.get(str(dirs[d]), str(dirs[d]))]
				db.disabled = pending
		var claim := _node(app, "XinpuClaim") as Button
		claim.visible = site == "table" and bool(page.get("can_claim", false))
		claim.disabled = pending
		var taste := _node(app,"XinpuTaste") as Button
		taste.visible=site=="table" and bool(page.get("tasting",false))
		taste.disabled=pending or app.modal.get_meta(TASTED,false)
		var acts := _node(app, "XinpuActions")
		acts.visible = false
		for child in acts.get_children():
			acts.visible = acts.visible or (child as Control).visible
	var scene := _node(app, SCENE) as Scene
	if scene != null:
		scene.reduced_motion = bool(app.view.reduced_motion)
		var weather := "rain" if page.get("rainy",false) else ("wind" if site=="racks" else "sun")
		var fill: Array = []
		for i in SLOTS:
			fill.append(int(slots[i]) if i<slots.size() else Day.RAW)
		scene.present(site, weather, fill, bool(page.get("tasting",false)), line)
	app._layout_preview.call_deferred()
	_focus(app)

static func _focus(app) -> void:
	if not is_open(app):
		return
	var owner: Control = (app.modal as Control).get_viewport().gui_get_focus_owner()
	if owner != null and app.modal.is_ancestor_of(owner) and owner.is_visible_in_tree() and not (owner is Button and (owner as Button).disabled):
		return
	for b in app.modal.find_children("Xinpu*", "Button", true, false):
		var button := b as Button
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			return

# -------------------------------------------------------------------- scene --

class Scene extends Control:
	const HEIGHT := 112.0
	var reduced_motion := false
	var site := "guide"
	var weather := "sun"
	var fill: Array = []
	var ready_now := false
	var _t := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(0, HEIGHT)
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		set_process(false)

	func present(new_site: String, new_weather: String, new_fill: Array, ready: bool, label: String) -> void:
		site = new_site
		weather = new_weather
		fill = new_fill
		ready_now = ready
		set("accessibility_description", label)
		tooltip_text = label
		set_process(not reduced_motion)
		queue_redraw()

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var source_width:=minf(float(Art.texture().get_width()),floorf(w/2.0))
		var center:Vector2=(Vector2(Day.SITE_CELLS[site]-Day.BOUNDS.position)+Vector2(0.5,0.0))*16.0
		var left:=clampf(center.x-source_width/2.0,0.0,Art.texture().get_width()-source_width)
		draw_texture_rect_region(Art.texture(),Rect2(0,0,w,HEIGHT),Rect2(floorf(left),center.y-76,source_width,56))
		if weather=="rain":draw_rect(Rect2(0,0,w,HEIGHT),Color(0.18,0.27,0.38,0.32))
		if site not in ["guide","table"]:
			var basket:=Art.basket_icon()
			for i in SLOTS:
				var state:int=fill[i] if i<fill.size() else Day.RAW
				var x:=floorf(w/2.0+(i-1)*50.0)-16.0
				var y:=74.0
				if not reduced_motion and weather=="wind" and state==Day.RACKED:y+=roundf(sin(_t*2.8+i)*2.0)
				var tint:=Color(1,1,1,0.35) if state==Day.RAW else (Color("fadbaa") if state==Day.PREPARED else Color.WHITE)
				draw_texture(basket,Vector2(x,y),tint)
		if weather=="rain" and not reduced_motion:
			for k in 14:
				var rx:=fposmod(k*53.0,w)
				var ry:=fposmod(_t*160.0+k*31.0,HEIGHT)
				draw_line(Vector2(rx,ry),Vector2(rx-2,ry+6),Color(0.88,0.95,1,0.52))
		if site=="table" and ready_now:
			for i in SLOTS:
				draw_texture(Art.basket_icon(),Vector2(floorf(w/2.0)+(i-1)*36.0-16.0,75))
