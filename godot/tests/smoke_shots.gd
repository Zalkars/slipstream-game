extends Node

# Visual QA for brake smoke (graphical run, writes godot/shots/smoke_*.png):
#   godot --path godot --fixed-fps 60 res://tests/SmokeShots.tscn -- --preset=3 --tod=0.2
# A hard stop from top speed while a faster car in the next lane drives
# through the cloud, then the plume lingers after the pedal is released.
# --through=1: the player steps aside and two cars behind drive straight
# through the plume (flow around the sides and over the roof).

var game: Game


func arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.get_slice("=", 1)
	return fallback


func _ready() -> void:
	call_deferred("run")


func tick() -> void:
	game._advance_simulation(1.0 / 60.0)
	game.update_sun()
	game.render_stack.frame(1.0 / 60.0)
	game.queue_redraw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw


func run() -> void:
	DisplayServer.window_set_size(Vector2i(720, 1560))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	var preset := int(arg("preset", "3"))
	var tod := float(arg("tod", "0.2"))
	var tag := arg("tag", "p%d" % preset)
	game = Game.new()
	game.use_session_audio = false
	add_child(game)
	game.set_process(false)
	game.challenge_config = {"type": "daily", "seed": 99, "car_index": 2, "tod": tod, "weather": 0}
	game.start_run()
	game.set_graphics(preset, 60)
	game.t = 80.0
	game.speed = game.top_speed
	game._rewind_invuln = 9999.0
	game.player_y = game.H * 0.42
	game.weather_timer = 9999.0
	game.wetness = 0.0
	game.puddles.clear()
	game.cars.clear()
	game.items.clear()
	game.spawn_t = 9999.0
	game.item_t = 9999.0
	game._rear_spawn_t = 9999.0
	game.road_event_t = 9999.0
	for i in range(30):
		await tick()
	var side_lane := game.lane + 1 if game.lane < 3 else game.lane - 1
	game.cars.assign([{"x": game._lane_x(side_lane), "y": game.player_y + 900.0, "w": game.car_w, "h": game.car_h,
		"lane": side_lane, "kind": 0, "silhouette": "sedan", "color": Color(0.15, 0.35, 0.75),
		"rel": 0.98, "cur_speed": game.top_speed * 0.9, "braking": false}])
	game.set_braking(true)
	game._rear_spawn_t = 9999.0
	var shots := {12: "0_bite", 45: "1_brake", 90: "2_pass", 150: "3_hold", 240: "4_release", 360: "5_linger", 480: "6_late"}
	var through := arg("through", "0") == "1"
	if through:
		# Traffic behind the player drives straight through the plume: two
		# cars in the lanes the cloud covers, after the player moves aside.
		game.cars.clear()
		shots = {100: "t0_cloud", 150: "t1_enter", 165: "t2_nose", 180: "t3_mid", 195: "t4_roof", 215: "t5_exit", 240: "t6_wake", 280: "t7_after"}
	var t0 := Time.get_ticks_usec()
	for frame in range(481):
		if frame == 170:
			game.set_braking(false)
		if through and frame == 110:
			game.move_lane(1 if game.lane < 2 else -1)
		if through and frame == 120:
			# Aim each car at one of the two plumes so the cloud hits the nose
			# head-on (the worst case for a puff being shoved ahead).
			var mid := 0.0
			for m: Dictionary in game.contact_fx.smoke:
				mid += Vector2(m.p).x / game.contact_fx.smoke.size()
			var plumes := [Vector2.ZERO, Vector2.ZERO]
			for m: Dictionary in game.contact_fx.smoke:
				plumes[0 if Vector2(m.p).x > mid else 1] += Vector2(Vector2(m.p).x, 1.0)
			for k in range(2):
				var px: float = plumes[k].x / maxf(1.0, plumes[k].y)
				var l := 0
				for lane_index in range(4):
					if absf(game._lane_x(lane_index) - px) < absf(game._lane_x(l) - px):
						l = lane_index
				game.cars.append({"x": px, "y": game.player_y + 760.0 + k * 170.0,
					"w": game.car_w, "h": game.car_h, "lane": l, "kind": 0, "silhouette": "sedan" if k == 0 else "suv",
					"color": Color(0.08, 0.08, 0.09) if k == 0 else Color(0.92, 0.89, 0.82),
					"rel": 0.9, "cur_speed": game.top_speed * 0.9, "braking": false})
		game.brake_heat = 0.0
		game.spawn_t = 9999.0
		game._rear_spawn_t = 9999.0
		await tick()
		if shots.has(frame):
			var img := get_viewport().get_texture().get_image()
			img.save_png(ProjectSettings.globalize_path("res://shots/smoke_%s_%s.png" % [tag, shots[frame]]))
			img.get_region(Rect2i(90, 420, 540, 960)).save_png(ProjectSettings.globalize_path("res://shots/smoke_%s_%s_crop.png" % [tag, shots[frame]]))
			print("[smoke shots] frame %d: %d particles, cpu %.2f ms" % [frame, game.contact_fx.smoke.size(),
				float(game.render_stack.system_ms.get("ContactFx", 0.0))])
		if frame == 150 and "--perf" in OS.get_cmdline_user_args():
			await measure_gpu()
	print("[smoke shots] %.1f s wall" % (float(Time.get_ticks_usec() - t0) / 1e6))
	game.queue_free()
	await get_tree().process_frame
	get_tree().quit(0)


# Desktop GPU time of the whole frame with and without the smoke pass, with
# the simulation frozen on the densest plume. Not an Android promise.
func measure_gpu() -> void:
	var rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var renderer = game.contact_fx.smoke_renderer
	var sums := []
	for shown in [true, false, true, false]:
		renderer.visible = shown
		renderer.density_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if shown else SubViewport.UPDATE_DISABLED
		var gpu := 0.0
		for i in range(40):
			game.render_stack.frame(0.0)
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			if i >= 10:
				gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid) + RenderingServer.viewport_get_measured_render_time_gpu(renderer.density_view.get_viewport_rid())
		sums.append(gpu / 30.0)
	print("[smoke perf] frame GPU with smoke %.3f ms, without %.3f ms (cloud %s px)" % [(sums[0] + sums[2]) * 0.5, (sums[1] + sums[3]) * 0.5, renderer.bounds.size])
	renderer.visible = true
	RenderingServer.viewport_set_measure_render_time(rid, false)
