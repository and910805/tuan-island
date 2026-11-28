extends RefCounted
## Chapter 19 準備日：在花宅三處實際站點現場換上紙燈罩。
## 版面：life_modal_layout="huazhai_shades"，root 呼叫 HuazhaiShadesUI.layout(app,bounds)。
## 快照 snapshot["huazhai_shades"]：站點字串 "1".."3" -> 款式（已由規則層 view 過濾，非原始存檔）。
## 結果以 session.counter+1 關聯 ack，handle_result 只處理自己送出的 sequence。

const Festival = preload("res://scripts/huazhai_lantern_festival.gd")
const Shades = preload("res://scripts/huazhai_paper_shades.gd")
const Lamps = preload("res://scripts/warm_lantern_night_art.gd")
const LAYOUT := "huazhai_shades"
const KEY := "huazhai_shades"
const STOP_META := "huazhai_shades_stop"
const PENDING := "huazhai_shades_pending"
const PAYLOAD := "huazhai_shades_payload"
const TINTS := {
	"home": Color("ffb36b"),
	"harvest": Color("f2d45c"),
	"friends": Color("ff8fa8"),
}
const FALLBACK_TINT := Color("ffd482")
const STOP_NAMES := {1: "巷口石牆", 2: "老井邊", 3: "廟埕前"}
const FONT := 20
const SHORT_NAMES := {"home": "團圓家屋", "harvest": "米龜豐收", "friends": "好友相伴"}

static func open(app, stop: int) -> void:
	if not Festival.STATION_CELLS.has(stop):
		return
	var column: VBoxContainer = app._open_modal("紙燈罩試裝", false, true)
	app.modal.set_meta(STOP_META, stop)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	column.add_theme_constant_override("separation", 10)
	var intro: Label = app.label("%s・選一款燈罩，開場前都能換。" % STOP_NAMES.get(stop, str(stop)), FONT)
	intro.name = "HuazhaiShadeIntro"
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(intro)
	var status: Label = app.label("", FONT)
	status.name = "HuazhaiShadeStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(status)
	var art := HBoxContainer.new()
	art.name = "HuazhaiShadeArt"
	art.alignment = BoxContainer.ALIGNMENT_CENTER
	art.add_theme_constant_override("separation", 10)
	column.add_child(art)
	for style: String in Shades.STYLES:
		var preview := VBoxContainer.new()
		preview.name = "HuazhaiShadePreview_" + style
		preview.alignment = BoxContainer.ALIGNMENT_CENTER
		preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		art.add_child(preview)
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(120, 110)
		holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		preview.add_child(holder)
		var pool := TextureRect.new()
		pool.name = "Pool"
		pool.texture = Lamps.pool("")
		pool.self_modulate = Color(_tint(style), 0.9)
		pool.position = Vector2(0, 50)
		pool.size = Vector2(120, 60)
		pool.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pool.stretch_mode = TextureRect.STRETCH_SCALE
		holder.add_child(pool)
		var lamp := TextureRect.new()
		lamp.name = "Lamp"
		lamp.texture = Lamps.LAMP
		lamp.self_modulate = _tint(style)
		lamp.position = Vector2(30, 0)
		lamp.size = Vector2(60, 78)
		lamp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lamp.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		holder.add_child(lamp)
		var button: Button = app.button(SHORT_NAMES[style], _fit.bind(app, stop, style))
		button.name = "HuazhaiShade_" + style
		button.tooltip_text = _name(style)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", FONT)
		preview.add_child(button)
	refresh_open(app)

static func _name(style: String) -> String:
	return str(Shades.NAMES.get(style, style))

static func _tint(style: String) -> Color:
	return TINTS.get(style, FALLBACK_TINT)

static func _installed(app, stop: int) -> String:
	var shared: Variant = app.session.snapshot.get(KEY, {})
	if shared is Dictionary:
		var style: Variant = shared.get(str(stop), "")
		if style is String and style in Shades.STYLES:
			return style
	return ""

static func _can_fit(app, stop: int) -> bool:
	var snapshot:Dictionary=app.session.snapshot
	var sites:Variant=snapshot.get("huazhai_fit_stops")
	var open:bool=stop in sites if sites is Array else Shades.can_fit(snapshot,stop)
	if not open:return false
	var player:Dictionary=snapshot.get("players",{}).get(app.session.own_id,{})
	var center:=Vector2(Festival.STATION_CELLS[stop])+Vector2(0.5,0.5)
	var position:=Vector2(float(player.get("x",INF)),float(player.get("y",INF)))
	return position.distance_to(center)<=Festival.REACH

static func _fit(app, stop: int, style: String) -> void:
	if not is_instance_valid(app.modal) or app.modal.has_meta(PENDING):
		return
	if int(app.modal.get_meta(STOP_META, 0)) != stop or style not in Shades.STYLES:
		return
	app.modal.set_meta(PENDING, app.session.counter + 1)
	app.modal.set_meta(PAYLOAD, style)
	app.session.perform(Shades.ACTION, Festival.STATION_CELLS[stop], str(stop) + ":" + style)
	refresh_open(app)

static func refresh_open(app) -> void:
	if not is_instance_valid(app.modal) or not app.modal.has_meta(STOP_META):
		return
	var stop: int = int(app.modal.get_meta(STOP_META))
	var status := app.modal.find_child("HuazhaiShadeStatus", true, false) as Label
	if status == null:
		return
	var current := _installed(app, stop)
	var allowed := _can_fit(app, stop)
	var pending: bool = app.modal.has_meta(PENDING)
	for style: String in Shades.STYLES:
		var button := app.modal.find_child("HuazhaiShade_" + style, true, false) as Button
		if button != null:
			button.disabled = pending or not allowed or style == current
			button.text = ("✓ " if style == current else "") + str(SHORT_NAMES[style])
		var preview := app.modal.find_child("HuazhaiShadePreview_" + style, true, false) as Control
		if preview != null:
			preview.modulate = Color.WHITE if (current == "" or style == current) else Color(1, 1, 1, 0.55)
	if pending:
		status.text = "正在現場安裝…"
	elif not allowed:
		status.text = "現在不能換燈罩：要完成渡口野餐，並在春 9 日至開場前走近燈架。" if current == "" \
			else "目前現場裝著「%s」。備燈日已過，燈罩不能再換。" % _name(current)
	elif current == "":
		status.text = "這盞燈還沒裝上紙罩。"
	else:
		status.text = "已裝上%s。" % _name(current)

static func refresh(app) -> void:
	refresh_open(app)

static func handle_result(app, sequence: int, action: String, result: Dictionary) -> void:
	if action != Shades.ACTION or not is_instance_valid(app.modal) \
			or int(app.modal.get_meta(PENDING, 0)) != sequence:
		return
	app.modal.remove_meta(PENDING)
	app.modal.remove_meta(PAYLOAD)
	if result.get("ok", false) and app.sound:
		app.sound.play_cue("warm_lantern")
	refresh_open(app)
	if not result.get("ok", false):
		var status := app.modal.find_child("HuazhaiShadeStatus", true, false) as Label
		if status != null:
			var message := str(result.get("message", ""))
			status.text = message if message != "" else "這次沒能裝上，請靠近燈架再試一次。"

static func layout(app, bounds: Vector2) -> void:
	app.modal.size = Vector2(minf(680.0, bounds.x - 48.0), minf(448.0, bounds.y - 48.0))
	app.modal.position = (bounds - app.modal.size) * 0.5
	app.modal.position.y = bounds.y - app.modal.size.y - 24.0
