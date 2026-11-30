extends Node

var failures := 0


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _ready() -> void:
	call_deferred("run")


func prepare(game: Game, speed := 1100.0, wet := 0.0) -> void:
	game.challenge_config = {"type": "daily", "seed": 99, "car_index": 2, "tod": 0.2, "weather": 0}
	game.start_run()
	game.t = 80.0
	game.speed = speed
	game.wetness = wet
	game.weather_timer = 9999.0
	game._rewind_invuln = 9999.0
	game.puddles.clear()
	game.cars.clear()
	game.items.clear()
	game.spawn_t = 9999.0
	game.item_t = 9999.0
	game._rear_spawn_t = 9999.0
	game.road_event_t = 9999.0
	game.contact_fx._update_marks(0.0)


func run() -> void:
	if "--shots" in OS.get_cmdline_user_args():
		DisplayServer.window_set_size(Vector2i(720, 1560))
	var game := Game.new()
	game.use_session_audio = false
	add_child(game)
	game.set_process(false)
	game.set_graphics(GfxPresets.HIGH, 60)
	var integrals: Array[float] = []
	for fps in [30, 60, 120, 144]:
		prepare(game)
		game.set_braking(true)
		var dt := 1.0 / float(fps)
		var deposited := 0.0
		var peak_yaw := 0.0
		var peak_motion := 0.0
		var last_mark := 0.0
		for frame in range(fps):
			game._advance_simulation(dt)
			game.contact_fx._update_marks(dt)
			var elapsed := float(frame + 1) / float(fps)
			for stroke: Array in game.render_stack.road_buffer._strokes:
				check(int(stroke[0]) == 2, "Brake deposits are soft ribbons")
				var length := Vector2(stroke[1]).distance_to(stroke[2])
				deposited += length * (float(stroke[4].a) + float(stroke[6].a)) * 0.5
				last_mark = elapsed
				check(float(stroke[3]) >= game.car_w * 0.15 and float(stroke[3]) <= game.car_w * 0.22,
					"Rubber has a readable car-tyre width, including the feathered edges")
			game.render_stack.road_buffer._strokes.clear()
			peak_yaw = maxf(peak_yaw, absf(game.brake_response.yaw))
			peak_motion = maxf(peak_motion, game.brake_response.offset.length())
			check(is_equal_approx(game.player_x, game._lane_x(game.lane)), "Brake settling never steers the collision path")
			check(game.shake == 0.0, "Braking adds no camera shake")
		check(deposited > 5.0, "A hard bite leaves a visible short mark")
		check(last_mark > 0.26 and last_mark < 0.40, "The longer initial trace still ends while the pedal remains held")
		check(peak_yaw > 0.002 and peak_yaw <= 0.012, "Brake yaw is visible but less than 0.7 degrees")
		check(peak_motion > 0.001 and peak_motion < 0.019, "Load transfer stays below two percent of the car size")
		check(absf(game.brake_response.yaw) < 0.0001, "Body yaw settles while the brake remains held")
		integrals.append(deposited)
	print("[brakes] rubber deposition at 30/60/120/144 FPS: ", integrals)
	for amount in integrals:
		check(absf(amount - integrals[1]) < integrals[1] * 0.12, "Short rubber traces have consistent density across display rates")
	# Low speed/gentle deceleration cannot create a tyre lockup effect.
	prepare(game, 180.0)
	game.set_braking(true)
	for i in range(30):
		game._advance_simulation(1.0 / 60.0)
		game.contact_fx._update_marks(1.0 / 60.0)
	check(game.render_stack.road_buffer._strokes.is_empty(), "Gentle low-speed braking leaves no skid marks")
	check(game.contact_fx.smoke.is_empty(), "Gentle braking makes no smoke")
	# Release and rewind restore the visual load rather than replaying a bite.
	prepare(game)
	game.set_braking(true)
	for i in range(8):
		game._advance_simulation(1.0 / 120.0)
	var state := game._snapshot_state()
	var saved_response: Dictionary = game.brake_response.snapshot()
	game.set_braking(false)
	for i in range(120):
		game._advance_simulation(1.0 / 120.0)
	check(game.brake_response.mark_level == 0.0 and game.brake_response.offset.length() < 0.0001,
		"Brake release removes tyre slip immediately and lets the body settle")
	game._apply_snapshot(state)
	check(game.brake_response.snapshot() == saved_response, "Rewind restores brake pose and onset timing")
	for i in range(60):
		game._advance_simulation(1.0 / 120.0)
	check(game.brake_response.mark_level == 0.0, "Rewinding a held brake does not restart the marks")
	# Both lighting and cast shadows use the same small body motion.
	game.cars.clear()
	game._snap_challenge_weather(0.7, Game.WEATHER_CLEAR)
	game.brake_response.offset = Vector2(0.004, -0.012)
	game.brake_response.yaw = 0.007
	game.lighting_fx.frame(0.0)
	game.render_stack.vehicle_shadow_layer.frame(0.0)
	var caster: Polygon2D = game.render_stack.vehicle_shadow_layer.casters[0]
	check(caster.position.is_equal_approx(game.player_visual_position())
		and is_equal_approx(caster.rotation, game.player_visual_rotation()), "The solar shadow follows body settling")
	check(game.lighting_fx._occluders[0].position.is_equal_approx(game.player_visual_position()), "Headlight occlusion follows body settling")
	if "--shots" in OS.get_cmdline_user_args():
		await shots(game)
	game.queue_free()
	await get_tree().process_frame
	print("[brakes] short marks, gentle braking, restrained motion, release, rewind and lamp/shadow alignment: ", "PASS" if failures == 0 else "FAIL")
	get_tree().quit(1 if failures else 0)


func shots(game: Game) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	for wet in [0.0, 0.6, 1.0]:
		for mode in [true, false]:
			game.use_3d_cars = mode
			prepare(game, 1100.0, wet)
			# Extra road behind the subject makes the whole short trace visible.
			game.player_y = game.H * 0.52
			game.contact_fx.reset()
			game.contact_fx._update_marks(0.0)
			game.set_braking(true)
			game._rear_spawn_t = 9999.0
			for frame in range(60):
				game._advance_simulation(1.0 / 60.0)
				game.update_sun()
				game.render_stack.frame(1.0 / 60.0)
				game.queue_redraw()
				await get_tree().process_frame
				await RenderingServer.frame_post_draw
				if frame in [5, 18, 45]:
					var surface := "wet" if wet == 1.0 else ("after_rain" if wet > 0.0 else "dry")
					var path := "res://shots/braking_%s_%s_%02d.png" % ["3d" if mode else "2d", surface, frame]
					get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(path))
					print("[brakes] ", path)
					if frame == 45 and wet == 0.0 and mode:
						var marks := game.render_stack.road_buffer.vp.get_texture().get_image()
						check(marks.get_used_rect().size.y > 20, "The graphical road buffer contains the short rubber traces")
						marks.save_png(ProjectSettings.globalize_path("res://shots/braking_rubber_buffer.png"))
