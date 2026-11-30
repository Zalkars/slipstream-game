extends Node

# Graphical check of the asphalt material alone: no puddles or rain can make
# the damp surface appear wet on its behalf. Requires a graphical renderer.
var failures := 0


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func luminance(image: Image) -> float:
	var total := 0.0
	var count := 0
	for y in range(24, 616, 8):
		for x in range(28, 332, 4):
			# Exclude bright lane markings from the road-colour measurement.
			if absf(float(x) / 90.0 - roundf(float(x) / 90.0)) * 90.0 < 6.0:
				continue
			var pixel := image.get_pixel(x, y)
			total += pixel.get_luminance()
			count += 1
	return total / count


func _ready() -> void:
	call_deferred("run")


func run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(360, 640)
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var asphalt := Asphalt.new(null)
	var road := DrawLayer.new("Asphalt", 0, func(ci: CanvasItem): ci.draw_rect(Rect2(0, 0, 360, 640), Color.WHITE))
	road.material = asphalt.material
	viewport.add_child(road)
	var material := asphalt.material
	material.set_shader_parameter("road_x", 0.0)
	material.set_shader_parameter("road_w", 360.0)
	material.set_shader_parameter("lane_w", 90.0)
	material.set_shader_parameter("sun", 0.75)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	for level in [GfxPresets.LOW, GfxPresets.ULTRA]:
		asphalt.apply_params(GfxPresets.params(level))
		for segment in range(9):
			material.set_shader_parameter("scroll", (segment + 0.5) * Asphalt.surface_segment_length())
			var values: Array[float] = []
			for wet in [0.0, 0.4, 1.0, 0.0]:
				material.set_shader_parameter("wetness", wet)
				road.queue_redraw()
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				var image := viewport.get_texture().get_image()
				values.append(luminance(image))
				if segment == 0 and level == GfxPresets.ULTRA:
					image.save_png("res://shots/asphalt_wet_%02d.png" % roundi(wet * 100.0))
			check(values[0] > 0.05, "The asphalt shader renders a visible surface")
			check(values[1] < values[0] * 0.87, "Damp asphalt stays visibly darker without puddles on Low and Ultra")
			check(values[2] < values[1], "Fully wet asphalt darkens further")
			check(is_equal_approx(values[0], values[3]), "Drying restores the dry road without permanent wet patches")
	viewport.queue_free()
	await get_tree().process_frame
	print("[wet road] dry/damp/wet/dried, surface variants, Low/Ultra: ", "PASS" if failures == 0 else "FAIL")
	get_tree().quit(1 if failures else 0)
