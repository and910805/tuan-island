extends RefCounted

const ART := preload("res://assets/life-art/haikou-history/seawall-workshop.png")
const SOURCE_URL := "https://media.taiwan.net.tw/en-us/portal/travel/details/event_a15010000h_081870"
const SCENES := [
	["清晨・試風", "阿岸沿海堤摸過每一面風旗，找出風最穩的三處。"],
	["午後・綁鈴", "鄰居把曬乾的舊木片和貝殼送來。敲一下木，再聽一聲貝。"],
	["日落・上架", "天色轉暖。兩人把串好的鈴搬到堤邊，再把鬆掉的線結紮緊。"],
	["入夜・聽海", "最後一盞燈亮了。大家坐下來，聽風把三處的聲音接在一起。"],
]
const SECONDS_PER_SCENE := 1.85

static func open(app, return_to: Callable = Callable(), back_text := "返回聽風夜") -> void:
	var body: VBoxContainer = app._open_modal("海口工坊的準備日", false, true)
	var page := StoryPage.new()
	page.name = "HaikouWindStory"
	page.setup(app, return_to, back_text)
	body.add_child(page)
	app._layout_preview.call_deferred()

class StoryPage extends VBoxContainer:
	var app
	var picture: TextureRect
	var heading: Label
	var caption: Label
	var previous: Button
	var following: Button
	var play: Button
	var skip: Button
	var clock: Timer
	var fade: Tween
	var index := 0
	var reduced := false
	var playing := false

	func setup(main, return_to: Callable, back_text: String) -> void:
		app = main
		reduced = bool(app.sound.reduced_motion)
		add_theme_constant_override("separation", 7)
		picture = TextureRect.new()
		picture.name = "HaikouWindStoryArt"
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		picture.custom_minimum_size.y = 170
		add_child(picture)
		heading = app.label("", 19)
		heading.name = "HaikouWindStoryHeading"
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(heading)
		caption = app.label("", 16)
		caption.name = "HaikouWindStoryCaption"
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		caption.custom_minimum_size.y = 52
		add_child(caption)

		var controls := HFlowContainer.new()
		controls.alignment = FlowContainer.ALIGNMENT_CENTER
		controls.add_theme_constant_override("h_separation", 7)
		add_child(controls)
		previous = _button(controls, "HaikouWindStoryPrev", "上一幕", _seek.bind(-1))
		following = _button(controls, "HaikouWindStoryNext", "下一幕", _seek.bind(1))
		play = _button(controls, "HaikouWindStoryPlay", "播放短片", _start)
		skip = _button(controls, "HaikouWindStorySkip", "略過", _finish)
		_button(controls, "HaikouWindStoryBack", back_text, return_to if return_to.is_valid() else app._close_modal)
		var link := LinkButton.new()
		link.text = "地方資料・車城海口港落山風藝術季"
		link.uri = SOURCE_URL
		link.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		link.add_theme_color_override("font_color", Color("315840"))
		link.add_theme_color_override("font_hover_color", Color("784d2b"))
		link.add_theme_color_override("font_pressed_color", Color("784d2b"))
		add_child(link)
		clock = Timer.new()
		clock.wait_time = SECONDS_PER_SCENE
		clock.timeout.connect(_tick)
		add_child(clock)
		_show(false)

	func _button(parent: Node, node_name: String, text: String, callback: Callable) -> Button:
		var button: Button = app.button(text, callback)
		button.name = node_name
		parent.add_child(button)
		return button

	func _show(animate: bool) -> void:
		var half := Vector2i(ART.get_size()) / 2
		var frame := AtlasTexture.new()
		frame.atlas = ART
		frame.region = Rect2(Vector2(Vector2i(index % 2, index / 2) * half), Vector2(half))
		frame.filter_clip = true
		picture.texture = frame
		heading.text = "%d／%d　%s" % [index + 1, SCENES.size(), SCENES[index][0]]
		caption.text = SCENES[index][1]
		previous.disabled = playing or index == 0
		following.disabled = playing or index == SCENES.size() - 1
		play.visible = not reduced and not playing
		play.text = "重播短片" if index == SCENES.size() - 1 else "播放短片"
		skip.visible = playing
		if fade != null and fade.is_valid():
			fade.kill()
		picture.modulate.a = 1.0
		if animate and not reduced:
			picture.modulate.a = 0.5
			fade = picture.create_tween()
			fade.tween_property(picture, "modulate:a", 1.0, 0.22)

	func _seek(step: int) -> void:
		var focus := get_viewport().gui_get_focus_owner()
		index = clampi(index + step, 0, SCENES.size() - 1)
		_show(false)
		if focus == previous and previous.disabled:
			following.grab_focus()
		elif focus == following and following.disabled:
			previous.grab_focus()

	func _start() -> void:
		var focus := get_viewport().gui_get_focus_owner()
		playing = true
		index = 0
		_show(false)
		clock.start()
		if focus == play or app.controller_navigation:
			skip.grab_focus()

	func _tick() -> void:
		if index == SCENES.size() - 1:
			_finish()
		else:
			index += 1
			_show(true)

	func _finish() -> void:
		var focus := get_viewport().gui_get_focus_owner()
		clock.stop()
		playing = false
		index = SCENES.size() - 1
		_show(false)
		if focus == skip or app.controller_navigation:
			play.grab_focus()
