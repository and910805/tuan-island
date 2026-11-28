extends SceneTree

const Course = preload("res://scripts/dragon_boat_course.gd")
var checks := 0
var failures := 0
var output := ""

func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			output = arg.trim_prefix("--capture-dir=")
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var course := Course.new()
	root.add_child(course)
	check(Course.BOAT.get_size() == Vector2(160, 32), "The boat keeps its native pixel grid")
	check(Course.BOAT.get_image().detect_alpha() != Image.ALPHA_NONE, "Water is visible through the boat silhouette")
	check(Course.RIVER.get_size() == Vector2(672, 228), "The bank and river use the intended panorama ratio")
	course.set_crew(3, true)
	course.show_drumbeat()
	course.present(0.24, 1.0, "left")
	await create_timer(0.54).timeout
	check(is_equal_approx(course._progress, 0.24) and is_zero_approx(course._wake), "The outbound stroke animates, then settles")
	check(course._far_oars and course._paddlers == 3 and course._drummer and is_zero_approx(course._drum_lift),
		"The paddlers and drummer settle on the boat")
	course.present(0.65, 0.85)
	for n: int in range(6):
		await create_timer(0.09).timeout
		course.present(0.65)
	check(is_equal_approx(course._progress, 0.65), "Repeated snapshots let the same stroke finish animating")
	course.reduced_motion = true
	course.show_drumbeat()
	course.present(0.76, 1.0, "right")
	check(is_equal_approx(course._progress, 0.76) and is_zero_approx(course._wake), "Reduced motion shows the target without the wake animation")
	check(not course._far_oars and is_zero_approx(course._drum_lift), "Reduced motion changes the side without animating the drummer")

	if not output.is_empty() and DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(output)
		for extent: Vector2i in [Vector2i(1024, 640), Vector2i(1280, 800)]:
			root.size = extent
			for frame: int in range(4):
				await process_frame
			var width := minf(float(extent.x) - 180, 960)
			course.size = Vector2(width, width * 228.0 / 672.0)
			course.position = ((Vector2(extent) - course.size) * 0.5).floor()
			for sample: float in [0.29, 0.76]:
				course.present(sample)
				await process_frame
				await RenderingServer.frame_post_draw
				var frame := root.get_texture().get_image()
				check(frame.get_size() == extent, "The native viewport settled at this window size")
				var view := frame.get_region(Rect2i(Vector2i(course.position), Vector2i(course.size)))
				check(view.get_pixel(view.get_width() - 3, view.get_height() - 3).b > 0.4,
					"The river fills the bottom-right of the view")
				check(view.save_png(output.path_join("%d-%02d.png" % [extent.x, roundi(sample * 100)])) == OK,
					"The river scene can be captured on this window")
	print("DRAGON_COURSE_ART checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))
