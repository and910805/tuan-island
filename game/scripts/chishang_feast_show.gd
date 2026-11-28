extends RefCounted
## 池上共餐「開蓋秀」：約 6.5 秒的原創短動畫（掀鍋蓋、蒸氣、白米、長桌開飯）。
## 全部畫面取自現有像素素材：公共灶台、小碾米坊、圓角木桌、木椅、稻田與料理圖示。
## 蒸氣是動畫中即時產生的小像素雲（最近鄰縮放），沒有外部圖檔。
##
## 呼叫：app.ChishangShow.open(app, view)，view 全部選填：
##   year:int（偶數年會帶小碾米坊；也可用 mill:bool 直接指定）、stove:String（預設 "wood"，首季柴燒灶）、
##   host:String（居民名）、headline:String、dialogue:String、reduced_motion:bool（預設讀 app.sound）、
##   done:Callable（預設 app.ChishangFeastUI.open(app, "table")）。
## 測試：按鈕 ChishangShowSkip（跳過／回長桌）、ChishangShowReplay（播畢後重播）、
##   Label ChishangShowCaption（固定說明）、ChishangShowHeadline、ChishangShowDialogue、
##   Control ChishangShowStage（meta "progress" 0..1，"static" 是否靜態）。
## 靜態模式（減少動態）：直接顯示完成畫面，不跑 _process，也沒有重播鈕。

const Pixel := preload("res://scripts/inventory_pixel_theme.gd")
const Items := preload("res://scripts/inventory_item_art.gd")
const LAYOUT := "chishang_show"
const DURATION := 6.5
const CANVAS := Vector2(256, 128)
const TABLE_TARGET := "table"
const HOST_DEFAULT := "池上農友"

const STOVE := preload("res://assets/ui-life/public-kitchen-stove.png")
const MILL := preload("res://assets/bakery/village-mill-south.png")
const TABLE_WIDE := preload("res://assets/ui-life/rounded-wood-table-wide.png")
const CHAIR := preload("res://assets/ui-life/low-back-wood-chair.png")

const DISHES := ["star_rice_ball", "eggplant_rice", "roasted_sweet_potato", "cucumber_salad", "star_rice_ball", "soup"]

static func plan(view: Dictionary) -> Dictionary:
	var year := int(view.get("year", 0))
	var mill: bool = bool(view["mill"]) if view.get("mill") is bool else year % 2 == 1
	var host := str(view.get("host_name", HOST_DEFAULT))
	var dialogue := str(view.get("dialogue", ""))
	if dialogue == "":
		dialogue = "新米剛從小碾米坊出來，柴火也旺了。蓋子一掀，大家就開飯！" if mill \
			else "第一季先用柴燒灶煮飯，蓋子一掀，米香就跑出來了。"
	var caption := "柴燒灶 · 小碾米坊 · 長桌開飯" if mill else "柴燒灶 · 稻米 · 長桌開飯"
	return {"mill": mill, "host": host, "dialogue": dialogue, "caption": caption,
		"headline": str(view.get("headline", "柴燒開蓋，白米開飯")), "stove": str(view.get("stove", "wood"))}

static func open(app, view: Dictionary = {}) -> void:
	var info := plan(view)
	var still: bool = bool(view["reduced_motion"]) if view.get("reduced_motion") is bool else bool(app.sound.reduced_motion if app.get("sound") else false)
	var body: VBoxContainer = app._open_modal("池上開蓋秀")
	app.modal.name = "ChishangShow"
	app.modal.theme = Pixel.make(app.hud.theme)
	app.modal.add_theme_stylebox_override("panel", Pixel.frame_style())
	app.modal.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	app.modal.set_meta("life_modal_layout", LAYOUT)
	body.add_theme_constant_override("separation", 6)

	var head: Label = app.heading_label(info.headline, 22)
	head.name = "ChishangShowHeadline"
	body.add_child(head)

	var stage := Stage.new()
	stage.name = "ChishangShowStage"
	stage.mill = info.mill
	stage.still = still
	stage.custom_minimum_size = Vector2(384, 256)
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(stage)
	stage.reset()

	var talk: Label = app.label("%s：「%s」" % [info.host, info.dialogue], 16)
	talk.name = "ChishangShowDialogue"
	talk.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(talk)

	var caption: Label = app.label(info.caption, 14)
	caption.name = "ChishangShowCaption"
	caption.add_theme_color_override("font_color", Color("5a6042"))
	body.add_child(caption)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 8)
	body.add_child(actions)
	var done: Callable = view["done"] if view.get("done") is Callable else Callable()
	var return_label := str(view.get("return_label", "回到長桌"))
	var replay: Button = app.button("重播", func() -> void: open(app, view))
	replay.name = "ChishangShowReplay"
	replay.visible = false
	actions.add_child(replay)
	var skip: Button = app.button("跳過", func() -> void: _leave(app, done))
	skip.name = "ChishangShowSkip"
	actions.add_child(skip)

	var settle := func() -> void:
		skip.text = return_label
		replay.visible = not still
	if still:
		settle.call()
	else:
		stage.finished.connect(settle)
	skip.grab_focus.call_deferred()
	app._layout_preview.call_deferred()

static func _leave(app, done: Callable) -> void:
	if done.is_valid():
		done.call()
		return
	var constants: Dictionary = app.get_script().get_script_constant_map()
	if constants.has("ChishangFeastUI"):
		app.ChishangFeastUI.open(app, TABLE_TARGET)
	else:
		app._close_modal()

static func layout(app, bounds: Vector2) -> void:
	var panel: Control = app.modal
	var extent := Vector2(minf(760.0, bounds.x - 24.0), minf(600.0, bounds.y - 24.0))
	panel.size = extent
	panel.position = ((bounds - extent) * 0.5).floor()

class Stage extends Control:
	signal finished

	static var _puffs: Dictionary = {}

	static func puff(kind: int) -> Texture2D:
		if _puffs.has(kind):
			return _puffs[kind]
		var size := 12 + kind * 2
		var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
		var c := (size - 1) * 0.5
		for y in size:
			for x in size:
				var d := Vector2(x - c, y - c).length()
				var lump := ((x * 7 + y * 13 + kind * 5) % 6) * 0.25
				if d <= c - lump * 0.4:
					var edge := d > c - 2.0
					img.set_pixel(x, y, Color(0.80, 0.87, 0.90, 0.80) if edge else Color(0.97, 0.98, 0.97, 0.88))
		var tex := ImageTexture.create_from_image(img)
		_puffs[kind] = tex
		return tex

	var mill := false
	var still := false
	var t := 0.0
	var _done := false

	func reset() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		clip_contents = true
		t = DURATION if still else 0.0
		_done = still
		set_process(not still)
		_publish()
		queue_redraw()

	func _process(delta: float) -> void:
		t = minf(t + delta, DURATION)
		_publish()
		queue_redraw()
		if t >= DURATION and not _done:
			_done = true
			set_process(false)
			finished.emit()

	func _publish() -> void:
		set_meta("progress", t / DURATION)
		set_meta("static", still)

	static func _ease(x: float) -> float:
		x = clampf(x, 0.0, 1.0)
		return x * x * (3.0 - 2.0 * x)

	static func _span(time: float, a: float, b: float) -> float:
		return clampf((time - a) / (b - a), 0.0, 1.0)

	func _draw() -> void:
		var s := maxf(1.0, floorf(minf(size.x / CANVAS.x, size.y / CANVAS.y)))
		var origin := ((size - CANVAS * s) * 0.5).floor()
		var p := t
		_rect(origin, s, Rect2(Vector2.ZERO, CANVAS), Color("bfe0c8"))
		_rect(origin, s, Rect2(0, 62, 256, 66), Color("d9bd88"))
		# 稻田：整排稻作圖示當遠景。
		var rice: Texture2D = Items.icon("rice")
		_rect(origin, s, Rect2(0, 30, 256, 36), Color("8fb870"))
		for i in 8:
			_tex(origin, s, rice, Rect2(i * 32, 28, 32, 32))
		# 左側：偶數年是小碾米坊，奇數年是柴堆。
		var stove_pos := Vector2(60, 56)
		if mill:
			_tex(origin, s, preload("res://assets/bakery/village-mill-south.png"), Rect2(2, 66, 48, 56))
			var hop := _span(p, 0.3, 1.5)
			if hop > 0.0 and hop < 1.0:
				var hp := Vector2(26, 76).lerp(stove_pos + Vector2(30, 14), _ease(hop))
				hp.y -= sin(hop * PI) * 18.0
				_tex(origin, s, rice, Rect2(hp.x - 7, hp.y - 7, 14, 14))
		else:
			var wood: Texture2D = Items.icon("wood")
			for i in 3:
				_tex(origin, s, wood, Rect2(8 + i * 11, 96 - (i % 2) * 8, 22, 22))
		# 灶台與鍋蓋。
		_tex(origin, s, preload("res://assets/ui-life/public-kitchen-stove.png"), Rect2(stove_pos, Vector2(64, 64)))
		var lift := _ease(_span(p, 1.4, 2.6))
		if lift > 0.0:
			# 掀蓋後露出空鍋（取灶台左邊的鍋口）與白飯。
			var pot := Rect2(stove_pos + Vector2(36, 17), Vector2(21, 13))
			_part(origin, s, preload("res://assets/ui-life/public-kitchen-stove.png"), Rect2(9, 18, 21, 13), pot)
			var swell := 12.0 + 6.0 * _ease(_span(p, 2.0, 3.0))
			var rice_ball: Texture2D = Items.icon("star_rice_ball")
			var rc := pot.get_center() + Vector2(0, -2.0 - 3.0 * lift)
			_tex(origin, s, rice_ball, Rect2(rc - Vector2(swell, swell) * 0.5, Vector2(swell, swell)))
			# 鍋蓋：向上翻起並淡出。
			var lid_center := stove_pos + Vector2(46.5, 23)
			var lid_at := lid_center + Vector2(10.0 * lift, -34.0 * lift)
			draw_set_transform(origin + lid_at * s, -0.9 * lift, Vector2(s, s))
			draw_texture_rect_region(preload("res://assets/ui-life/public-kitchen-stove.png"), Rect2(-9.5, -6, 19, 12), Rect2(37, 17, 19, 12), Color(1, 1, 1, 1.0 - _span(p, 2.3, 3.0)))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# 蒸氣：開蓋後陸續冒出。
		var steam_from := Vector2(stove_pos.x + 46, stove_pos.y + 14)
		if still:
			for i in 4:
				_steam(origin, s, steam_from + Vector2(sin(i * 2.1) * 6.0, -14.0 - i * 13.0), i, 0.7 - i * 0.12)
		else:
			for i in 9:
				var age := (p - (1.7 + i * 0.38)) / 1.8
				if age > 0.0 and age < 1.0:
					_steam(origin, s, steam_from + Vector2(sin(i * 2.1 + age * 2.0) * 7.0, -age * 46.0), i, sin(age * PI) * 0.85)
		# 長桌：由右側滑入。
		var slide := 1.0 - _ease(_span(p, 2.6, 3.6))
		var shift := Vector2(slide * 100.0, 0)
		var tb := Vector2(132, 78) + shift
		for i in 3:
			_tex(origin, s, preload("res://assets/ui-life/low-back-wood-chair.png"), Rect2(tb + Vector2(4 + i * 40, -22), Vector2(24, 30)))
		for i in 2:
			_tex(origin, s, preload("res://assets/ui-life/rounded-wood-table-wide.png"), Rect2(tb + Vector2(i * 62, 0), Vector2(62, 36)))
		for i in 3:
			_tex(origin, s, preload("res://assets/ui-life/low-back-wood-chair.png"), Rect2(tb + Vector2(4 + i * 40, 24), Vector2(24, 30)))
		# 飯菜一道一道上桌。
		for i in DISHES.size():
			var pop := _span(p, 3.4 + i * 0.4, 3.8 + i * 0.4)
			if pop > 0.0:
				var d := 14.0 * (0.6 + 0.4 * sin(pop * PI * 0.5) + 0.12 * sin(pop * PI))
				var pos := tb + Vector2(10 + i * 19, 11)
				_tex(origin, s, Items.icon(DISHES[i]), Rect2(pos - Vector2(d, d) * 0.5 + Vector2(7, 0), Vector2(d, d)))

	func _steam(origin: Vector2, s: float, at: Vector2, i: int, alpha: float) -> void:
		var tex := puff(i % 3)
		var d := float(tex.get_width())
		draw_texture_rect(tex, Rect2(origin + (at - Vector2(d, d) * 0.5) * s, Vector2(d, d) * s), false, Color(1, 1, 1, clampf(alpha, 0.0, 1.0)))

	func _tex(origin: Vector2, s: float, tex: Texture2D, r: Rect2) -> void:
		draw_texture_rect(tex, Rect2(origin + r.position * s, r.size * s), false)

	func _part(origin: Vector2, s: float, tex: Texture2D, src: Rect2, dst: Rect2) -> void:
		draw_texture_rect_region(tex, Rect2(origin + dst.position * s, dst.size * s), src)

	func _rect(origin: Vector2, s: float, r: Rect2, c: Color) -> void:
		draw_rect(Rect2(origin + r.position * s, r.size * s), c)
