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
	game.use_3d_cars = false
	game.use_session_audio = false
	add_child(game)
	game.set_process(false)
	game.challenge_config = {"type": "daily", "seed": 7, "car_index": 0, "tod": 0.7, "weather": Game.WEATHER_FOG}
	game.start_run()
	game.t = 80.0
	game.cars.clear()
	var lighting := game.lighting_fx
	var fog := game.fog_fx
	for level in range(4):
		game.set_graphics(level, 60)
		for scroll in [0.0, 150.0, 400.0, 800.0, 1500.0]:
			game.scroll = scroll
			lighting.frame(0.0)
			fog.frame(0.0)
			var lamps := 0
			for i in range(lighting.count):
				var source: Dictionary = lighting.sources[i]
				if int(source.kind) == Lighting.STREET:
					lamps += 1
					check(fog._street_sources.has(source), "Every live street lamp scatters, even beyond the dynamic-light budget")
			check(fog._street_sources.size() == lamps, "No street lamp is omitted or duplicated")
			check(int(fog.mat.get_shader_parameter("light_count")) <= GfxPresets.params(level).fog_lights,
				"Headlight scattering keeps its existing quality budget")
	# Keep a top-of-screen lamp at the very lowest request priority. Nearby
	# headlights and light-pool hysteresis must never hide its fog halo.
	lighting.count = 1
	lighting.sources[0] = {"kind": Lighting.STREET, "pos": Vector2(150, 30), "radius": 320.0,
		"col": Color(1.0, 0.7, 0.34), "energy": 1.0}
	lighting._request(2, Vector2(150, 30), 0, Color.WHITE, 1.45, 320, -10000, false)
	lighting._assign_lights()
	game.set_graphics(GfxPresets.LOW, 60)
	fog.frame(0.0)
	check(fog._street_sources.size() == 1 and fog._street_sources[0].pos.y == 30,
		"A distant street halo does not wait to reach the centre of the screen")
	if "--shots" in OS.get_cmdline_user_args():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
		for y in [-80.0, 30.0, 300.0, 780.0]:
			lighting.sources[0].pos.y = y
			fog.frame(0.0)
			fog._street_halos.show()
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var with_halo := fog.vp.get_texture().get_image()
			with_halo.save_png("res://shots/fog_street_%d.png" % int(y))
			fog._street_halos.hide()
			await RenderingServer.frame_post_draw
			var without := fog.vp.get_texture().get_image()
			var at := Vector2i(Vector2(150, maxf(y, 0)) * Vector2(fog.vp.size) / Vector2(game.W, game.H))
			check(with_halo.get_pixelv(at).r > without.get_pixelv(at).r + 0.02,
				"The graphical halo is visible before and after reaching the screen, with no nearby-light slot")
		fog._street_halos.show()
	game.queue_free()
	await get_tree().process_frame
	print("[fog street] all lamps, all presets, priority competition, distant entry: ", "PASS" if failures == 0 else "FAIL")
	get_tree().quit(1 if failures else 0)
