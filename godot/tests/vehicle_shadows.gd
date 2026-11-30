extends Node

var failures := 0


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _ready() -> void:
	call_deferred("run")


func run() -> void:
	var game := Game.new()
	game.use_session_audio = false
	add_child(game)
	game.set_process(false)
	game.set_graphics(GfxPresets.ULTRA, 60)
	game.start_run()
	game.demo = true # All eleven models are the subjects; hide the player.
	game.cars.clear()
	var silhouettes := CarModel3D.SPECS.keys()
	for i in range(silhouettes.size()):
		var sil: String = silhouettes[i]
		var roster: Dictionary = Cars.LIST[mini(maxi(i - 2, 0), 8)]
		var kind := 2 if sil == "truck" else (4 if sil == "bus" else 0)
		game.cars.append({"x": game._lane_x(i % 4), "y": 280.0 + (i / 4) * 370.0,
			"w": 84.0, "h": 245.0 if kind > 0 else 180.0,
			"silhouette": sil, "kind": kind, "color": Color(roster.color),
			"stripe": roster.stripe, "wing": roster.wing, "lane": i % 4,
			"rel": 0.7, "cur_speed": 500.0, "yaw": 0.0, "braking": false})
	var shadows: VehicleShadows = game.render_stack.vehicle_shadow_layer
	for art_3d in [true, false]:
		game.use_3d_cars = art_3d
		for level in [GfxPresets.LOW, GfxPresets.ULTRA]:
			game.set_graphics(level, 60)
			for tod in [0.0, 0.255, 0.51, 0.75]:
				game._snap_challenge_weather(tod, Game.WEATHER_CLEAR)
				game.update_sun()
				for angle in [0.0, 0.4, -0.6, PI]:
					for car: Dictionary in game.cars:
						car.yaw = angle
					shadows.frame(0.0)
					check(shadows.casters.size() == silhouettes.size(), "Every class casts a shadow")
					for caster: Polygon2D in shadows.casters:
						var mat := caster.material as ShaderMaterial
						var parts: PackedVector4Array = mat.get_shader_parameter("parts")
						var count: int = mat.get_shader_parameter("part_count")
						check(count <= VehicleShadows.MAX_PARTS, "Part budget fits mobile shader")
						for i in range(count):
							check(parts[i].x + parts[i].y <= VehicleShadows.MAX_EDGES, "Projected edges fit uniform budget")
						check(float(mat.get_shader_parameter("contact_strength")) > 0.0, "Tyre contact survives night and weather")
						var contact: Vector3 = mat.get_shader_parameter("tyre_contact")
						var box: Vector2 = mat.get_shader_parameter("box")
						check(contact.x + contact.y < box.x * 0.47,
							"Tyre contacts stay beneath the vehicle instead of forming side tabs")
						if bool(mat.get_shader_parameter("third_axle")):
							check(contact.z < box.y * 0.061, "Truck tyre contacts match wheel radius, not a fixed car-length fraction")
	# Sun stays in world space when the car turns; test a point inside the
	# raised body volume's ground projection for several rotations.
	game._snap_challenge_weather(0.05, Game.WEATHER_CLEAR)
	game.update_sun()
	for angle in [0.0, PI * 0.5, PI, -PI * 0.5]:
		game.cars[0].yaw = angle
		shadows.frame(0.0)
		var caster := shadows.casters[0]
		var mat := caster.material as ShaderMaterial
		var spec: Dictionary = CarModel3D.SPECS.truck
		var box: Vector2 = mat.get_shader_parameter("box")
		var scale_z := box.x * 0.94 / (float(spec.W) + float(spec.ww))
		var ground := Vector2(0, -0.29 * box.y) + Art.sun.rotated(-angle) * 1.5 * scale_z
		var planes: PackedVector3Array = mat.get_shader_parameter("planes")
		var parts: PackedVector4Array = mat.get_shader_parameter("parts")
		var inside := true
		for j in range(int(parts[0].y)):
			var p := planes[j]
			inside = inside and Vector2(p.x, p.y).dot(ground) <= p.z + parts[0].z + 0.001
		check(inside, "Turning a car never turns the sun with it")
	# Clouds weaken direct shadows; dense fog keeps only a diffuse trace.
	game._snap_challenge_weather(0.255, Game.WEATHER_CLEAR)
	game.update_sun()
	var clear := Art.sun_alpha
	game.cloud_amount = 1.0
	game.fog_amount = 1.0
	game.update_sun()
	check(Art.sun_alpha < clear * 0.15 and Art.sun_softness > 0.5, "Overcast fog diffuses sunlight")
	# An offscreen car must not lose a shadow that still reaches the road.
	var saved_cars: Array = game.cars.duplicate()
	game.cars.clear()
	game.cars.append({"x": game.W + 100.0, "y": 500.0, "w": 100.0, "h": 250.0,
		"silhouette": "truck", "kind": 2, "color": Color.WHITE})
	game._snap_challenge_weather(0.025, Game.WEATHER_CLEAR)
	game.update_sun()
	shadows.frame(0.0)
	check(shadows.casters[0].visible, "An offscreen truck can cast an onscreen dawn shadow")
	check(not shadows.casters[1].visible, "Unused pooled casters are hidden immediately")
	game.cars[0].x = game.W + 2000.0
	shadows.frame(0.0)
	check(not shadows.casters[0].visible, "Fully offscreen projections are culled")
	game.cars.assign(saved_cars)
	game.use_3d_cars = true
	game.update_sun()
	shadows.frame(0.0)
	for i in range(game.cars.size()):
		var car: Dictionary = game.cars[i]
		var mat := shadows.casters[i].material as ShaderMaterial
		var expected := CarLamps.draw_box(game._race_sprite(car), car.w, car.h)
		check(expected.is_equal_approx(mat.get_shader_parameter("box")), "Shadow footprint fits the actual sprite")
	if "--shots" in OS.get_cmdline_user_args():
		await shots(game)
	game.cars.clear()
	game.running = false
	shadows.frame(0.0)
	for caster: Polygon2D in shadows.casters:
		check(not caster.visible, "Pooled shadows disappear with their cars")
	game.queue_free()
	await get_tree().process_frame
	print("[vehicle shadows] all classes, presets, art modes, rotations, weather, pool: ", "PASS" if failures == 0 else "FAIL")
	get_tree().quit(1 if failures else 0)


func shots(game: Game) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	game.set_graphics(GfxPresets.ULTRA, 60)
	for art_3d in [true, false]:
		game.use_3d_cars = art_3d
		for scenario in ["dawn", "noon", "sunset", "fog", "night"]:
			var tod := 0.255
			match scenario:
				"dawn": tod = 0.025
				"sunset": tod = 0.49
				"night": tod = 0.75
			game._snap_challenge_weather(tod, Game.WEATHER_FOG if scenario == "fog" else Game.WEATHER_CLEAR)
			game.update_sun()
			for i in range(game.cars.size()):
				game.cars[i].yaw = [-0.22, 0.0, 0.25][i % 3]
			game.render_stack.frame(0.0)
			game.queue_redraw()
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var path := "res://shots/vehicle_shadows_%s_%s.png" % ["3d" if art_3d else "2d", scenario]
			get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(path))
			print("[shadows] ", path)
