extends RefCounted
## 望安手繪星圖（已擺放的展示品）檢視頁：純本機、唯讀，沒有存檔、網路或 session 動作。
## 一張原創羊皮紙星圖：織女星 Vega、牛郎星 Altair、天津四 Deneb 連成夏季大三角，
## 星禾留一句話；三個星名分頁只切換本機的細節文字。Esc 由既有的 modal 關閉。
## 介面：open(app)、layout(app, bounds)、is_open(app)。
const Art = preload("res://scripts/wangan_star_night_art.gd")
const Xinghe = preload("res://scripts/lanyang_life_art.gd")

const LAYOUT := "wangan_star_chart"
const OPEN_META := "wsc_open"
const SELECTED := "wsc_selected"
const TITLE := "望安手繪星圖"
const CLUE := "星禾　「那晚在南岸找的三顆星，連起來就像一座小帳篷。我把它們畫下來了。」"
const INK := Color("4a3b27")
const GOLD := Color("ba691e")

## 順序：織女、牛郎、天津四（與星夜事件的 NAMES 相同）。pos 是在圖面上的相對位置。
const STARS := [
	{"id": "Vega", "zh": "織女星", "en": "Vega", "pos": Vector2(0.27, 0.30),
		"note": "天琴座最亮的星。望安的夏夜，常能在靠近頭頂的地方看到這顆藍白色的星。"},
	{"id": "Altair", "zh": "牛郎星", "en": "Altair", "pos": Vector2(0.56, 0.76),
		"note": "天鷹座最亮的星。兩側各有一顆小星，像扁擔挑著兩個孩子。"},
	{"id": "Deneb", "zh": "天津四", "en": "Deneb", "pos": Vector2(0.80, 0.24),
		"note": "位在天鵝座的尾部，是夏季大三角中離我們最遠的一顆。"},
]

# ---------------------------------------------------------------- structure --

static func is_open(app) -> bool:
	return is_instance_valid(app.modal) and app.modal.has_meta(OPEN_META)

static func open(app) -> void:
	var body: VBoxContainer = app._open_modal(TITLE, false, true)
	app.modal.set_meta("life_modal_layout", LAYOUT)
	app.modal.set_meta(OPEN_META, true)
	app.modal.set_meta(SELECTED, 0)
	body.add_theme_constant_override("separation", 8)
	var chart := Chart.new()
	chart.name = "WanganStarChartMap"
	body.add_child(chart)
	var heading: Label = app.label("夏季大三角",18)
	heading.position = Vector2(30,22)
	heading.autowrap_mode = TextServer.AUTOWRAP_OFF
	heading.add_theme_color_override("font_color",INK)
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chart.add_child(heading)
	for i in STARS.size():
		var l: Label = app.label("%s %s" % [STARS[i].zh, STARS[i].en], 17)
		l.name = "WanganStarChartLabel%s" % STARS[i].id
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.add_theme_color_override("font_color", INK)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chart.add_child(l)
		l.minimum_size_changed.connect(chart._place_labels)
	var host_row := HBoxContainer.new()
	host_row.name = "WanganStarChartHost"
	host_row.add_theme_constant_override("separation", 8)
	body.add_child(host_row)
	var portrait := TextureRect.new()
	portrait.texture = Xinghe.portrait()
	portrait.custom_minimum_size = Vector2(42, 42)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	host_row.add_child(portrait)
	var clue: Label = app.label(CLUE, 16)
	clue.name = "WanganStarChartClue"
	clue.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	clue.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_row.add_child(clue)
	var tabs := HBoxContainer.new()
	tabs.name = "WanganStarChartTabs"
	tabs.add_theme_constant_override("separation", 8)
	body.add_child(tabs)
	for i in STARS.size():
		var b: Button = app.button(STARS[i].zh, _select.bind(app, i))
		b.name = "WanganStarChartTab%s" % STARS[i].id
		b.focus_mode = Control.FOCUS_ALL
		b.custom_minimum_size = Vector2(0, 32)
		b.add_theme_font_size_override("font_size", 16)
		tabs.add_child(b)
	var detail: Label = app.label("", 16)
	detail.name = "WanganStarChartDetail"
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(detail)
	refresh(app)
	chart._place_labels.call_deferred()
	app._layout_preview.call_deferred()
	var first := tabs.get_child(0) as Button
	if first != null:
		first.grab_focus.call_deferred()

## 置中、高度跟內容；1024×640 @125% 時外框內可捲動，不會溢出。
static func layout(app, bounds: Vector2) -> void:
	var modal: Control = app.modal
	var width := minf(700.0, bounds.x - 24.0)
	var cap := bounds.y - 16.0
	var height := minf(cap, 520.0)
	modal.size.x = width
	var outer := modal.find_child("ModalScroll", true, false) as Control
	var content := modal.find_child("ModalContent", true, false) as Control
	if outer != null and content != null:
		var chrome: float = modal.get_combined_minimum_size().y - outer.get_combined_minimum_size().y
		height = minf(cap, chrome + content.get_combined_minimum_size().y + 2.0)
	modal.size = Vector2(width, height)
	modal.position = Vector2(floorf((bounds.x - width) / 2.0), floorf((bounds.y - height) / 2.0))

# ------------------------------------------------------------------ updates --

static func _select(app, index: int) -> void:
	if is_open(app):
		app.modal.set_meta(SELECTED, index)
		refresh(app)

static func refresh(app) -> void:
	if not is_open(app):
		return
	var index := clampi(int(app.modal.get_meta(SELECTED, 0)), 0, STARS.size() - 1)
	var star: Dictionary = STARS[index]
	var detail := app.modal.find_child("WanganStarChartDetail", true, false) as Label
	if detail != null:
		detail.text = "%s（%s）：%s" % [star.zh, star.en, star.note]
	for i in STARS.size():
		var tab := app.modal.find_child("WanganStarChartTab%s" % STARS[i].id, true, false) as Button
		if tab != null:
			tab.text = ("▸ " if i == index else "") + str(STARS[i].zh)
	var chart := app.modal.find_child("WanganStarChartMap", true, false) as Chart
	if chart != null:
		chart.selected = index
		chart.set("accessibility_description", "夏季大三角：織女星 Vega、牛郎星 Altair、天津四 Deneb。")
		chart.queue_redraw()

# -------------------------------------------------------------------- chart --

class Chart extends Control:
	const HEIGHT := 232.0
	var selected := 0

	func _init() -> void:
		custom_minimum_size = Vector2(0, HEIGHT)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			_place_labels()

	func _point(i: int) -> Vector2:
		var sheet := Rect2(14, 14, size.x - 28, size.y - 28)
		return (sheet.position + sheet.size * STARS[i].pos).round()

	## 星名放在星的下方；靠右的星往左收，避免超出紙面。
	func _place_labels() -> void:
		for i in STARS.size():
			var l := get_node_or_null("WanganStarChartLabel%s" % STARS[i].id) as Label
			if l == null:
				continue
			var s := l.get_minimum_size()
			l.size = s
			var p := _point(i)
			var x := clampf(p.x - s.x * 0.5, 22.0, maxf(22.0, size.x - 22.0 - s.x))
			var y := p.y + 16.0
			if y + s.y > size.y - 18.0:
				y = p.y - 16.0 - s.y
			l.position = Vector2(x, y).round()

	func _draw() -> void:
		var paper := Art.PAPER
		draw_rect(Rect2(Vector2.ZERO, size), Color("7a5a3a"))          # 桌面
		var sheet := Rect2(8, 6, size.x - 16, size.y - 12)
		draw_rect(sheet, paper)
		# 紙面淡色纖維與暈邊
		for i in 14:
			var y := sheet.position.y + 10.0 + float(i) * (sheet.size.y - 20.0) / 13.0
			draw_line(Vector2(sheet.position.x + 6, y), Vector2(sheet.end.x - 6, y), Color(1, 1, 1, 0.07), 1.0)
		draw_rect(sheet.grow(-3), Color(Art.PAPER_INK, 0.35), false, 1.0)
		draw_rect(sheet, Art.PAPER_INK, false, 2.0)
		draw_rect(sheet.grow(-10), Color(GOLD, 0.55), false, 1.0)
		for c in [sheet.position + Vector2(10, 10), Vector2(sheet.end.x - 10, sheet.position.y + 10),
				Vector2(sheet.position.x + 10, sheet.end.y - 10), sheet.end - Vector2(10, 10)]:
			draw_rect(Rect2(c - Vector2(3, 3), Vector2(6, 6)), GOLD)
		# 銀河：斜向的淡色星帶與碎星點
		var band := PackedVector2Array([
			Vector2(sheet.position.x + sheet.size.x * 0.40, sheet.position.y + 10),
			Vector2(sheet.position.x + sheet.size.x * 0.56, sheet.position.y + 10),
			Vector2(sheet.position.x + sheet.size.x * 0.34, sheet.end.y - 10),
			Vector2(sheet.position.x + sheet.size.x * 0.18, sheet.end.y - 10)])
		draw_colored_polygon(band, Color("8aa0c8", 0.16))
		for i in 26:
			var h := Art._hash(i * 3 + 7)
			var p := Vector2(sheet.position.x + 24 + float(h % int(maxf(sheet.size.x - 48, 1))),
				sheet.position.y + 24 + float(Art._hash(i * 3 + 8) % int(maxf(sheet.size.y - 48, 1))))
			draw_rect(Rect2(p.round(), Vector2(2, 2)), Color(INK, 0.35))
		# 夏季大三角：墨線 + 金色細線
		var pts: Array[Vector2] = []
		for i in STARS.size():
			pts.append(_point(i))
		for i in pts.size():
			var a := pts[i]
			var b := pts[(i + 1) % pts.size()]
			draw_line(a, b, Color(INK, 0.8), 3.0, true)
			draw_line(a, b, Color(GOLD, 0.9), 1.0, true)
		for i in pts.size():
			_star(pts[i], 13.0 if i == selected else 10.0, i == selected)

	func _star(at: Vector2, r: float, picked: bool) -> void:
		var k := r * 0.32
		var shape := PackedVector2Array([
			at + Vector2(0, -r), at + Vector2(k, -k), at + Vector2(r, 0), at + Vector2(k, k),
			at + Vector2(0, r), at + Vector2(-k, k), at + Vector2(-r, 0), at + Vector2(-k, -k)])
		draw_circle(at, r * 1.5, Color("ffc95e", 0.22))
		draw_colored_polygon(shape, GOLD if picked else INK)
		draw_circle(at, 2.5, Art.STAR)
		if picked:
			draw_arc(at, r + 6.0, 0.0, TAU, 28, GOLD, 2.0, true)
