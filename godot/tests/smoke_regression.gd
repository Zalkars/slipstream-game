extends Node

var failures := 0


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _ready() -> void:
	call_deferred("run")


func prepare(game: Game, wet := 0.0, speed := 1100.0) -> void:
	game.challenge_config = {"type": "daily", "seed": 99, "car_index": 2, "tod": 0.2, "weather": 0}
	game.start_run()
	game.t = 80.0
	game.speed = speed
	game.wetness = wet
	game.weather_timer = 9999.0
	game.puddles.clear()
	game.cars.clear()
	game.items.clear()
	game.spawn_t = 9999.0
	game.item_t = 9999.0
	game.road_event_t = 9999.0
	game.set_braking(true)
	game._rear_spawn_t = 9999.0


func step(game: Game, dt: float) -> void:
	game._advance_simulation(dt)
	game.brake_heat = 0.0
	game.contact_fx._update_smoke(dt)


func run() -> void:
	var game := Game.new()
	game.use_session_audio = false
	add_child(game)
	game.set_process(false)
	game.set_graphics(GfxPresets.ULTRA, 60)
	var counts: Array[int] = []
	for fps in [30, 60, 120, 144]:
		prepare(game)
		var fx: ContactFx = game.contact_fx
		for i in range(int(fps * 0.6)):
			step(game, 1.0 / fps)
		counts.append(fx.smoke.size())
		check(fx.smoke.size() >= 40, "A hard stop produces a dense cloud, not a few puffs")
		var after := game.run_rng.state
		fx._update_smoke(0.0)
		check(game.run_rng.state == after, "Smoke never consumes the simulation RNG")
		var grown := 0
		for puff: Dictionary in fx.smoke:
			if float(puff.r) > float(puff.size) * 1.5:
				grown += 1
		check(grown > fx.smoke.size() / 3, "Particles expand into a rolling cloud")
		# Once the car has shed its speed the tyres roll again.
		for i in range(int(fps * 2.0)):
			step(game, 1.0 / fps)
		var fresh := 0
		for puff: Dictionary in fx.smoke:
			if float(puff.age) < 0.4:
				fresh += 1
		check(fresh == 0, "Holding the brake at the settled speed stops producing smoke")
		check(not fx.smoke.is_empty(), "The cloud lingers for seconds after the stop")
		var frozen := fx.smoke.duplicate(true)
		game.paused = true
		fx._update_smoke(0.1)
		check(fx.smoke == frozen, "Pause freezes the smoke simulation")
		game.paused = false
		game.set_braking(false)
		for i in range(fps * 8):
			step(game, 1.0 / fps)
		check(fx.smoke.is_empty() and not fx.smoke_renderer.visible, "The cloud fully disperses and stops drawing")
	print("[smoke] particles after 0.6 s at 30/60/120/144 FPS: ", counts)
	for count in counts:
		check(absf(count - counts[1]) <= maxf(4.0, counts[1] * 0.08), "Emission density stays consistent across display rates")
	for wet in [0.4, 1.0]:
		prepare(game, wet)
		game.rain_amount = 0.5
		for i in range(30):
			step(game, 1.0 / 60.0)
		check(game.contact_fx.smoke.is_empty(), "Falling rain suppresses rubber smoke")
	check_after_rain(game)
	prepare(game, 0.0, 180.0)
	for i in range(30):
		step(game, 1.0 / 60.0)
	check(game.contact_fx.smoke.is_empty(), "Gentle braking does not smoke")
	prepare(game)
	for i in range(12):
		step(game, 1.0 / 60.0)
	game.rewinding = true
	game.contact_fx._update_smoke(1.0 / 60.0)
	check(game.contact_fx.smoke.is_empty(), "Rewind clears smoke from the abandoned future")
	game.rewinding = false
	check_flow(game)
	for level in range(4):
		game.set_graphics(level, 60)
		var renderer = game.contact_fx.smoke_renderer
		var p := GfxPresets.params(level)
		check(int(p.smoke_shadow_steps) <= 6 and int(p.smoke_particles) <= 400, "Preset fits the shader loop and particle budgets")
		check(renderer.splats.multimesh.instance_count == int(p.smoke_particles)
			and renderer.smoke_material.get_shader_parameter("shadow_steps") == p.smoke_shadow_steps,
			"Smoke quality follows the live preset")
	if "--render" in OS.get_cmdline_user_args():
		await check_volume_lighting(game)
	game.queue_free()
	await get_tree().process_frame
	print("[smoke] emission, lifetime, flow, pause, wet/gentle braking, rewind, RNG, presets and lighting: ", "PASS" if failures == 0 else "FAIL")
	get_tree().quit(1 if failures else 0)


func check_after_rain(game: Game) -> void:
	var fx := game.contact_fx
	# Identical wheel slip isolates the visual density from wet-road physics.
	for fps in [30, 60, 120, 144]:
		var masses: Array[float] = []
		for wet in [0.0, 0.4, 1.0]:
			prepare(game, wet)
			for i in range(roundi(fps * 0.3)):
				fx._emit_brake_smoke(1.0 / fps, 1100.0, 3200.0)
			var mass := 0.0
			for puff: Dictionary in fx.smoke:
				mass += float(puff.mass)
			check(mass > 0.0, "Hard braking produces visible smoke after rain")
			masses.append(mass)
		for mass in masses.slice(1):
			check(is_equal_approx(mass / masses[0], 0.20), "Damp-road cloud has 20% of dry smoke mass at every FPS")
	prepare(game, 0.6)
	for i in range(36):
		step(game, 1.0 / 60.0)
	check(not fx.smoke.is_empty(), "A real stop on drying asphalt emits a light cloud")
	prepare(game, 0.6)
	game.puddle_depth = 0.5
	fx._emit_brake_smoke(1.0 / 60.0, 1100.0, 3200.0)
	check(fx.smoke.is_empty(), "Standing water keeps tyre smoke suppressed")
	var previous := 0.0
	for wet in [1.0, 0.6, 0.3, 0.2, 0.1, 0.0]:
		var density := ContactFx.brake_smoke_density(wet, 0.0, 0.0)
		check(density >= previous and density >= 0.20 and density <= 1.0,
			"Smoke density recovers smoothly as the road dries")
		previous = density


func particle(at: Vector2, scroll: float, v := Vector2.ZERO) -> Dictionary:
	return {"road_p": at - Vector2(0.0, scroll), "p": at, "v": v, "age": 1.0, "max": 6.0,
		"size": 12.0, "grow": 70.0, "mass": 2.5, "r": 30.0, "d": 1.0, "youth": 0.3,
		"seed": 0.4, "spin": 0.0, "rot": 0.0, "wheel": 0}


func check_flow(game: Game) -> void:
	var fx := game.contact_fx
	var renderer = fx.smoke_renderer
	var scroll: float = game.scroll
	var body := {"p": Vector2(300, 500), "half": Vector2(35, 75), "angle": 0.3,
		"v": Vector2(0.0, -600.0).rotated(0.3), "speed": 600.0}
	# A particle inside the body is pushed out and does not keep moving in.
	renderer.obstacles = [body]
	fx.smoke = [particle(Vector2(300, 500), scroll, Vector2(100, 0))]
	fx._advance_smoke(1.0 / 60.0, scroll)
	var local := (Vector2(fx.smoke[0].road_p) + Vector2(0.0, scroll) - Vector2(300, 500)).rotated(-0.3)
	check(absf(local.x) > 35.0 or absf(local.y) > 75.0, "Smoke is pushed out of the vehicle volume")
	# Smoke right behind a moving car is dragged along in its wake.
	renderer.obstacles = [{"p": Vector2(300, 500), "half": Vector2(35, 75), "angle": 0.0,
		"v": Vector2(0.0, -600.0), "speed": 600.0}]
	fx.smoke = [particle(Vector2(300, 600), scroll)]
	for i in range(10):
		fx._advance_smoke(1.0 / 60.0, scroll)
	check(float(fx.smoke[0].v.y) < -150.0, "The wake carries smoke along behind a car")
	# The nose of an approaching car shoves smoke aside instead of driving through it.
	fx.smoke = [particle(Vector2(320, 380), scroll)]
	for i in range(10):
		fx._advance_smoke(1.0 / 60.0, scroll)
	check(float(fx.smoke[0].v.x) > 25.0 and float(fx.smoke[0].v.x) > -float(fx.smoke[0].v.y),
		"A car parts the cloud sideways ahead of its nose")
	check_pass_through(fx, renderer, scroll)
	fx.smoke.clear()
	renderer.obstacles.clear()


# A car drives straight through resting smoke: the cloud must open around its
# flanks and stream over its roof, never be shoved ahead of the nose as a puff.
func check_pass_through(fx: ContactFx, renderer, scroll: float) -> void:
	var half := Vector2(35, 75)
	var speed := 1000.0
	var starts: Array[Vector2] = []
	fx.smoke = []
	for row in range(6):
		for col in range(5):
			var at := Vector2(300.0 + (col - 2) * 14.0, 300.0 - row * 30.0)
			starts.append(at)
			fx.smoke.append(particle(at, scroll))
	var body := {"p": Vector2(300, 600), "half": half, "angle": 0.0, "v": Vector2(0.0, -speed), "speed": speed}
	renderer.obstacles = [body]
	var max_lift := 0.0
	var max_shove := 0.0
	var over_roof := 0
	for i in range(60):
		body.p = Vector2(body.p) + Vector2(body.v) / 60.0
		fx._advance_smoke(1.0 / 60.0, scroll)
		for k in range(fx.smoke.size()):
			var m: Dictionary = fx.smoke[k]
			var at := Vector2(m.road_p) + Vector2(0.0, scroll)
			var local := at - Vector2(body.p)
			max_lift = maxf(max_lift, float(m.h))
			if float(m.h) >= ContactFx.SMOKE_ROOF and absf(local.x) < half.x and absf(local.y) < half.y:
				over_roof += 1
			if local.y < -half.y:
				max_shove = maxf(max_shove, starts[k].y - at.y)
	check(over_roof > 0 and max_lift >= ContactFx.SMOKE_ROOF, "Centre-line smoke rides over the roof")
	check(max_shove < 70.0, "No puff is shoved ahead of the nose (%.0f px)" % max_shove)
	var spread_left := 0
	var spread_right := 0
	var landed := true
	for k in range(fx.smoke.size()):
		var m: Dictionary = fx.smoke[k]
		var at := Vector2(m.road_p) + Vector2(0.0, scroll)
		if starts[k].x < 285.0 and at.x < starts[k].x - 10.0:
			spread_left += 1
		if starts[k].x > 315.0 and at.x > starts[k].x + 10.0:
			spread_right += 1
		landed = landed and float(m.h) < ContactFx.SMOKE_ROOF
		# The car covers 1000 px; its wake may drag smoke a fifth of that.
		check(absf(at.y - starts[k].y) < 200.0, "Smoke is not carried along with the passing car (%s -> %s)" % [starts[k], at])
	check(spread_left >= 3 and spread_right >= 3, "The cloud opens around both flanks")
	for i in range(30):
		fx._advance_smoke(1.0 / 60.0, scroll)
	landed = true
	for m: Dictionary in fx.smoke:
		landed = landed and float(m.h) <= 0.0
	check(landed, "Smoke settles back to the road once the car has passed")


func luminance(image: Image) -> float:
	var total := 0.0
	for y in range(image.get_height()):
		for x in range(image.get_width()):
			var pixel := image.get_pixel(x, y)
			total += pixel.r + pixel.g + pixel.b
	return total


func check_volume_lighting(game: Game) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(192, 192)
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var renderer := preload("res://scripts/render/tyre_smoke.gd").new()
	viewport.add_child(renderer)
	renderer.setup(game)
	renderer.apply_params(GfxPresets.params(GfxPresets.ULTRA))
	var cloud: Array = []
	for i in range(9):
		cloud.append({"p": Vector2(70 + (i % 3) * 26, 70 + (i / 3) * 26), "r": 34.0, "d": 1.4,
			"youth": 0.5, "seed": fposmod(i * 0.317, 1.0), "rot": i * 0.7})
	renderer.sync(cloud)
	var mat: ShaderMaterial = renderer.smoke_material
	mat.set_shader_parameter("ambient_colour", Vector3(0.08, 0.08, 0.10))
	mat.set_shader_parameter("sun_strength", 0.0)
	mat.set_shader_parameter("light_count", 0)
	mat.set_shader_parameter("car_count", 0)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var unlit := viewport.get_texture().get_image()
	check(unlit.get_used_rect().size.x > 80, "The density buffer produces a continuous cloud")
	check(unlit.get_pixel(96, 96).a > 0.6, "The cloud core is optically thick")
	mat.set_shader_parameter("sun_strength", 1.0)
	await RenderingServer.frame_post_draw
	var sunlit := viewport.get_texture().get_image()
	check(luminance(sunlit) > luminance(unlit) * 2.0, "Sunlight scatters through the volume")
	mat.set_shader_parameter("sun_strength", 0.0)
	mat.set_shader_parameter("light_positions", PackedVector4Array([Vector4(96, 170, 0, 300), Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]))
	mat.set_shader_parameter("light_colours", PackedVector4Array([Vector4(1.0, 0.9, 0.7, 0.0), Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]))
	mat.set_shader_parameter("light_lamps", PackedVector2Array([Vector2(16, 0), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]))
	mat.set_shader_parameter("light_count", 1)
	await RenderingServer.frame_post_draw
	var headlights := viewport.get_texture().get_image()
	check(luminance(headlights) > luminance(unlit) * 1.5, "Twin headlights illuminate the cloud")
	mat.set_shader_parameter("light_count", 0)
	var boxes := PackedVector4Array()
	boxes.resize(12)
	boxes[0] = Vector4(96, 96, 18, 40)
	var angles := PackedFloat32Array()
	angles.resize(12)
	mat.set_shader_parameter("car_boxes", boxes)
	mat.set_shader_parameter("car_angles", angles)
	mat.set_shader_parameter("car_count", 1)
	await RenderingServer.frame_post_draw
	var occluded := viewport.get_texture().get_image()
	check(occluded.get_pixel(96, 96).a < 0.01 and occluded.get_pixel(60, 96).a > 0.3,
		"A car body hides the smoke beneath it while the cloud around it stays")
	for puff: Dictionary in cloud:
		puff["h"] = 1.0
	renderer.sync(cloud)
	mat.set_shader_parameter("ambient_colour", Vector3(0.08, 0.08, 0.10))
	mat.set_shader_parameter("sun_strength", 0.0)
	mat.set_shader_parameter("light_count", 0)
	mat.set_shader_parameter("car_boxes", boxes)
	mat.set_shader_parameter("car_angles", angles)
	mat.set_shader_parameter("car_count", 1)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var over_roof := viewport.get_texture().get_image()
	check(over_roof.get_pixel(96, 96).a > 0.25 and over_roof.get_pixel(96, 96).a < occluded.get_pixel(60, 96).a,
		"Smoke riding over a roof stays visible on top of the body, a little thinner")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	sunlit.save_png(ProjectSettings.globalize_path("res://shots/smoke_volume_sun.png"))
	headlights.save_png(ProjectSettings.globalize_path("res://shots/smoke_volume_headlights.png"))
	viewport.queue_free()
