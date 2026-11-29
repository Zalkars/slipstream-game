extends Node

const LogoMark = preload("res://scripts/startup/logo_mark.gd")
const StartupVisual = preload("res://scripts/startup/startup_visual.gd")
var failures := 0


func _ready() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _run() -> void:
	for edge in [192, 432]:
		var texture := load("res://icons/icon_%d.png" % edge) as Texture2D
		check(texture != null and texture.get_size() == Vector2(edge, edge), "Launcher export dimensions")
	var foreground := (load("res://icons/icon_fg_432.png") as Texture2D).get_image()
	var clipped := 0
	var visible := 0
	for y in range(432):
		for x in range(432):
			if foreground.get_pixel(x, y).a > 0.1:
				visible += 1
				if Vector2(x + 0.5, y + 0.5).distance_to(Vector2(216, 216)) > 132.0:
					clipped += 1
	check(visible > 10000, "Adaptive mark must contain visible artwork")
	check(clipped == 0, "All adaptive artwork must fit the Android safe circle: %d pixels outside" % clipped)
	var car := (load("res://art/brand/logo_car.png") as Texture2D).get_image()
	check(car.get_pixel(75, 50).a > 0.95, "Car windows must remain opaque during animation")
	check(car.get_pixel(0, 0).a == 0.0, "Car sprite must have transparent corners")
	var body := (load("res://art/brand/logo_body.png") as Texture2D).get_image()
	var trail := (load("res://art/brand/logo_trail.png") as Texture2D).get_image()
	for point in [Vector2i(45, 980), Vector2i(70, 940), Vector2i(55, 1020)]:
		check(body.get_pixelv(point).a > 0.99, "Dark lower ribbon shading must stay opaque: " + str(point))
	for point in [Vector2i(95, 960), Vector2i(130, 860)]:
		check(body.get_pixelv(point).a < 0.01, "The gap beside the lower ribbons must stay transparent: " + str(point))
	var ghost_pixels := 0
	for y in range(160, 261):
		for x in range(865, 1075):
			if body.get_pixel(x, y).a > 0.0 or trail.get_pixel(x, y).a > 0.0:
				ghost_pixels += 1
	check(ghost_pixels == 0, "Fixed layers must contain no parked car fragments: %d" % ghost_pixels)
	for point in [Vector2i(700, 320), Vector2i(450, 550), Vector2i(600, 800)]:
		var white := body.get_pixelv(point)
		check(white.a > 0.95 and absf(white.r - white.b) < 0.035 and absf(white.g - white.b) < 0.035,
			"S must be neutral white/gray without a yellow tint")
	var previous := LogoMark.car_position(LogoMark.DRIVE_START)
	check(previous.x < 0.0, "Car must enter from outside the logo")
	for i in range(1, 121):
		var moment := LogoMark.DRIVE_START + float(i) / 120.0 * (LogoMark.DRIVE_END - LogoMark.DRIVE_START)
		var point := LogoMark.car_position(moment)
		check(point.x >= previous.x and is_finite(point.y), "Car route must be continuous and move forward")
		previous = point
	check(LogoMark.car_position(LogoMark.DRIVE_END).is_equal_approx(LogoMark.PARKED), "Car must finish in its logo position")
	check(LogoMark.car_position(30.0).is_equal_approx(LogoMark.PARKED), "Slow loading must keep the completed logo still")
	var mark := LogoMark.new()
	mark.size = Vector2(270, 270)
	add_child(mark)
	check(not mark.is_processing(), "Static menu logo must not run an animation every frame")
	mark.queue_free()
	print("[brand] launcher exports, safe circle, opaque shading/windows, no ghost car, route, static menu: ", "PASS" if failures == 0 else "FAIL")
	if "--shots" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await _record()
	get_tree().quit(1 if failures else 0)


func _record() -> void:
	var visual := StartupVisual.new()
	visual.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(visual)
	visual.set_process(false)
	var output := ProjectSettings.globalize_path("res://shots/brand/frames")
	DirAccess.make_dir_recursive_absolute(output)
	var before_arrival: Image
	for i in range(53):
		visual.elapsed = float(i) / 20.0
		visual.target_progress = minf(1.0, float(i) / 40.0)
		visual._process(0.05)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var frame := get_viewport().get_texture().get_image()
		frame.resize(360, 780, Image.INTERPOLATE_LANCZOS)
		if i == 34:
			before_arrival = frame
		elif i == 35:
			# At 1.75/1.80 s the car is effectively parked. Revealing the final
			# trail must not suddenly add a second silhouette or change its skin.
			var difference := 0.0
			for y in range(221, 247):
				for x in range(233, 291):
					var a := before_arrival.get_pixel(x, y)
					var b := frame.get_pixel(x, y)
					difference += absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)
			difference /= 58.0 * 26.0 * 3.0
			check(difference < 0.006, "Car appearance must stay continuous at arrival: %f" % difference)
			print("[brand-render] car arrival mean RGB difference: ", difference)
		check(frame.save_png(output.path_join("%03d.png" % i)) == OK, "Save opening preview frame")
	visual.queue_free()
