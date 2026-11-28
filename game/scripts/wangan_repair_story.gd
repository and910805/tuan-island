extends RefCounted
## Four frames for the repair-day memory. The caller owns journal access.

const ATLAS := preload("res://assets/life-art/wangan-repair-story.png")
const TITLE := "風停以後，門再打開"
const SCENES := [
	["收攤", "風還沒到，店家先收起藍布旗，把繩具搬進棚。"],
	["等風停", "木窗輕輕響。大家待在屋裡，等海面平靜下來。"],
	["重新開門", "晴了。鄰居扶正招牌，掛回藍布旗，再轉一圈風向標。"],
	["棚下歇一下", "點心分到最後一塊。大家說好，明天照常開門。"],
]
const SECONDS_PER_SCENE := 3.3

static func open(app, return_to: Callable = Callable()) -> void:
	var body: VBoxContainer = app._open_modal(TITLE, false, true)
	app.modal.set_meta("life_modal_layout", "wangan_repair_story")
	var scene := StoryPage.new()
	scene.name = "WanganRepairStory"
	body.add_child(scene)
	scene.setup(app, return_to)
	app._layout_preview.call_deferred()

static func layout(app, bounds: Vector2) -> void:
	app.modal.size = Vector2(minf(696.0, bounds.x - 40.0), minf(554.0, bounds.y - 40.0))
	app.modal.position = (bounds - app.modal.size) * 0.5
	var picture := app.modal.find_child("WanganRepairStoryArt", true, false) as TextureRect
	if picture != null:
		picture.custom_minimum_size.y = clampf(bounds.y - 422.0, 152.0, 248.0)

class StoryPage extends VBoxContainer:
	var frames: Array[AtlasTexture] = []
	var frame_index := 0
	var reduced := false
	var picture := TextureRect.new()
	var heading: Label
	var caption: Label
	var previous: Button
	var following: Button
	var playback: Button
	var clock := Timer.new()
	var transition: Tween

	func setup(app, return_to: Callable) -> void:
		reduced = bool(app.sound.reduced_motion)
		texture_filter = TEXTURE_FILTER_NEAREST
		add_theme_constant_override("separation", 8)
		var half := Vector2(Vector2i(ATLAS.get_size()) / 2)
		for index in SCENES.size():
			var crop := AtlasTexture.new()
			crop.atlas = ATLAS
			crop.region = Rect2(Vector2(index % 2, floori(index / 2.0)) * half, half)
			crop.filter_clip = true
			frames.append(crop)
		picture.name = "WanganRepairStoryArt"
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.custom_minimum_size.y = 184
		picture.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(picture)
		heading = app.label("", 19)
		heading.name = "WanganRepairStoryHeading"
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(heading)
		caption = app.label("", 16)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.custom_minimum_size.y = 48
		add_child(caption)

		var controls := HFlowContainer.new()
		controls.alignment = FlowContainer.ALIGNMENT_CENTER
		add_child(controls)
		previous = app.button("上一幕", _step.bind(-1))
		previous.name = "WanganRepairStoryPrev"
		controls.add_child(previous)
		following = app.button("下一幕", _step.bind(1))
		following.name = "WanganRepairStoryNext"
		controls.add_child(following)
		playback = app.button("播放", _toggle_playback)
		playback.name = "WanganRepairStoryPlay"
		playback.visible = not reduced
		controls.add_child(playback)
		controls.add_child(app.button("返回", return_to if return_to.is_valid() else app._close_modal))
		clock.wait_time = SECONDS_PER_SCENE
		clock.timeout.connect(_advance)
		add_child(clock)
		_show_frame(false)

	func _show_frame(animated: bool) -> void:
		picture.texture = frames[frame_index]
		heading.text = "%d／%d　%s" % [frame_index + 1, SCENES.size(), SCENES[frame_index][0]]
		caption.text = SCENES[frame_index][1]
		previous.disabled = frame_index == 0
		following.disabled = frame_index == SCENES.size() - 1
		if not clock.is_stopped():
			playback.text = "暫停"
		else:
			playback.text = "重播" if following.disabled else "播放"
		if transition != null and transition.is_valid():
			transition.kill()
		picture.modulate.a = 1.0
		if animated and not reduced:
			picture.modulate.a = 0.28
			transition = picture.create_tween()
			transition.tween_property(picture, "modulate:a", 1.0, 0.28)

	func _step(direction: int) -> void:
		clock.stop()
		frame_index = clampi(frame_index + direction, 0, SCENES.size() - 1)
		var focus := get_viewport().gui_get_focus_owner()
		_show_frame(false)
		if focus == previous and previous.disabled:
			following.grab_focus()
		elif focus == following and following.disabled:
			previous.grab_focus()

	func _toggle_playback() -> void:
		if reduced:
			return
		if clock.is_stopped():
			if following.disabled:
				frame_index = 0
			clock.start()
		else:
			clock.stop()
		_show_frame(false)

	func _advance() -> void:
		frame_index = mini(frame_index + 1, SCENES.size() - 1)
		if frame_index == SCENES.size() - 1:
			clock.stop()
		_show_frame(true)
