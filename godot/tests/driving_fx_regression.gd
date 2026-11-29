extends Node

var failures := 0
var game: Game
var capture: AudioEffectCapture
var pcm := PackedVector2Array()
var tyre_capture: AudioEffectCapture
var tyre_pcm := PackedVector2Array()
var rendered := false


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _ready() -> void:
	call_deferred("run")


func tick() -> void:
	game._advance_simulation(1.0 / 60.0)
	game.update_sun()
	Sfx._process(1.0 / 60.0)
	game.render_stack.frame(1.0 / 60.0)
	game.queue_redraw()
	if rendered:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
	if capture != null:
		var available := capture.get_frames_available()
		if available > 0:
			pcm.append_array(capture.get_buffer(available))
		var tyre_available := tyre_capture.get_frames_available()
		if tyre_available > 0:
			tyre_pcm.append_array(tyre_capture.get_buffer(tyre_available))


func run() -> void:
	rendered = "--render" in OS.get_cmdline_user_args()
	if rendered:
		DisplayServer.window_set_size(Vector2i(720, 1560))
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	if "--capture" in OS.get_cmdline_user_args():
		Engine.max_fps = 60
		capture = AudioEffectCapture.new()
		capture.buffer_length = 10.0
		AudioServer.add_bus_effect(AudioServer.get_bus_index("Master"), capture)
		tyre_capture = AudioEffectCapture.new()
		tyre_capture.buffer_length = 10.0
		AudioServer.add_bus_effect(AudioServer.get_bus_index("Tyres"), tyre_capture)
	game = Game.new()
	add_child(game)
	game.set_process(false)
	Sfx.set_process(false)
	game.challenge_config = {"type": "daily", "seed": 99, "car_index": 2, "tod": 0.2, "weather": 0}
	game.start_run()
	game.set_graphics(GfxPresets.ULTRA, 60)
	game.t = 80.0
	game.speed = game.top_speed
	game._rewind_invuln = 9999.0
	game.player_y = game.H * 0.42
	game.weather_timer = 9999.0
	game.puddles.clear()
	game.cars.clear()
	game.spawn_t = 9999.0
	game.item_t = 9999.0
	game._rear_spawn_t = 9999.0
	game.road_event_t = 9999.0
	Sfx.play_engine()
	for dampness in [0.0, 0.2]:
		game.wetness = dampness
		game.cars.assign([{"x": game._lane_x(3), "y": 150.0, "w": game.car_w, "h": game.car_h,
			"lane": 3, "kind": 0, "silhouette": "sedan", "color": Color.GRAY,
			"rel": 0.7, "cur_speed": 650.0, "braking": false}])
		for i in range(60):
			await tick()
		check(game.contact_fx.smoke.is_empty() and game.weather_fx.mist.is_empty(),
			"Normal dry/damp driving makes neither rubber smoke nor a grey spray plume")
		check(not game.render_stack.road_buffer.has_visible_marks(game.scroll, game.H),
			"Normal acceleration and lane keeping do not leave skid marks")
	game.cars.clear()
	if capture != null:
		var cruise_power := 0.0
		for sample in pcm:
			cruise_power += sample.length_squared()
		check(cruise_power / maxf(1, pcm.size()) > 0.00001, "Actual cruise audio is audible before any one-shot/nitro sound")
		print("[driving fx] cruise RMS %.1f dB" % linear_to_db(sqrt(cruise_power / maxf(1, pcm.size()) * 0.5)))
	print("[driving fx] engine loop playing=%s paused=%s gain=%.1f" % [Sfx.engine_audio._eng[1][0].playing,
		Sfx.engine_audio._eng[1][0].stream_paused, Sfx.engine_audio._eng[1][0].volume_db])
	# A detached droplet follows the road and falls behind traffic, not ahead.
	game.weather_fx._spawn_mist(Vector2(400, 500), Vector2(0, -130), 0.5, 8)
	for i in range(6):
		await tick()
	check(float(game.weather_fx.mist[0].p.y) > 500.0 + (game.speed - 650.0) * 0.1,
		"Detached traffic spray falls behind the car in road space")
	game.weather_fx.reset_road_spray()
	game.wetness = 0.0
	game.nitro = 1.0
	check(game.tap_nitro(), "Nitro starts in the reproduction")
	for i in range(60):
		await tick()
	game.set_braking(true)
	game._rear_spawn_t = 9999.0
	var peak_slip := 0.0
	var peak_squeal := -80.0
	for i in range(48):
		await tick()
		peak_slip = maxf(peak_slip, game.brake_response.mark_level)
		peak_squeal = maxf(peak_squeal, Sfx.engine_audio._squeal.volume_db)
		if rendered and i in [5, 17, 35]:
			get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/driving_brake_%02d.png" % i))
	check(peak_slip > 0.7, "Braking during/after nitro produces the initial tyre bite")
	check(peak_squeal > -8.0, "The real audio director makes the tyre chirp audible")
	check(Sfx.engine_audio._squeal.bus == &"Tyres", "Brake squeal has an independent unfiltered bus")
	check(game.contact_fx.smoke.size() > 0, "The rubber cloud remains after the short emission stops")
	print("[driving fx] after nitro: peak slip %.2f, squeal %.1f dB, %d live puffs" % [peak_slip, peak_squeal, game.contact_fx.smoke.size()])
	if rendered:
		await check_visible_marks()
		# Repeat the visibility check on wet asphalt, where additive light
		# reflections previously overwhelmed the pale water-only traces.
		game.contact_fx.reset()
		game.render_stack.road_buffer.clear_all()
		game.brake_response.reset()
		game.set_braking(false)
		game.brake_heat = 0.0
		game.overheated = false
		game.speed = game.top_speed
		game.set_braking(true)
		game._rear_spawn_t = 9999.0
		for i in range(48):
			game.wetness = 0.85
			await tick()
		check(game.contact_fx.smoke.is_empty(), "Wet braking makes traces without dry rubber smoke")
		await check_visible_marks("wet")
	# Passing the boundary no longer allocates one-shot voices every 190 px.
	game.set_braking(false)
	game.lane = 0
	for i in range(90):
		await tick()
	for voice in Sfx.world_pool._players:
		check(voice.stream != load("res://audio/road/rail_puff.ogg"), "No repetitive rail-post one-shots")
	check(Sfx.rail_player.volume_db < -28.0, "Boundary texture remains subordinate to the car")
	Sfx.set_paused(true)
	check(not Sfx.rail_player.playing, "Boundary rush stops on pause")
	Sfx.set_paused(false)
	if capture != null:
		var bytes := PackedByteArray()
		bytes.resize(pcm.size() * 4)
		var power := 0.0
		for i in range(pcm.size()):
			bytes.encode_s16(i * 4, int(clampf(pcm[i].x, -1, 1) * 32767.0))
			bytes.encode_s16(i * 4 + 2, int(clampf(pcm[i].y, -1, 1) * 32767.0))
			power += pcm[i].length_squared()
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.stereo = true
		wav.mix_rate = int(AudioServer.get_mix_rate())
		wav.data = bytes
		wav.save_to_wav(ProjectSettings.globalize_path("res://shots/driving_audio_mix.wav"))
		check(pcm.size() > 10000 and power > 0.01, "Captured actual mixed audio, not just player volume properties")
		var tyre_power := 0.0
		for sample in tyre_pcm:
			tyre_power += sample.length_squared()
		check(tyre_power > 0.1, "Tyre/brake PCM is present in the recorded mix")
		print("[driving fx] captured %.2f s of mixed audio" % (float(pcm.size()) / wav.mix_rate))
		print("[driving fx] tyre PCM energy %.3f" % tyre_power)
		AudioServer.remove_bus_effect(AudioServer.get_bus_index("Master"), AudioServer.get_bus_effect_count(0) - 1)
		AudioServer.remove_bus_effect(AudioServer.get_bus_index("Tyres"), 0)
	Sfx.stop_engine()
	game.queue_free()
	await get_tree().process_frame
	print("[driving fx] cruise, road-space spray, nitro-to-brake marks/audio/smoke, rail mix: ", "PASS" if failures == 0 else "FAIL")
	get_tree().quit(1 if failures else 0)


func check_visible_marks(tag := "dry") -> void:
	# Measure the actual final frame with/without the decal layer, keeping
	# every other effect and the simulation frozen between the two renders.
	game.contact_fx.smoke_renderer.hide()
	await RenderingServer.frame_post_draw
	var with_marks := get_viewport().get_texture().get_image()
	game.render_stack.decal_layer.hide()
	await RenderingServer.frame_post_draw
	var without_marks := get_viewport().get_texture().get_image()
	var count := 0
	var peak := 0.0
	for y in range(with_marks.get_height()):
		for x in range(with_marks.get_width()):
			var delta := without_marks.get_pixel(x, y).r - with_marks.get_pixel(x, y).r
			if delta > 0.035:
				count += 1
			peak = maxf(peak, delta)
	check(count > 200 and peak > 0.08, "Short braking traces visibly darken the final asphalt frame")
	with_marks.save_png(ProjectSettings.globalize_path("res://shots/driving_marks_%s.png" % tag))
	print("[driving fx] %s visible mark pixels %d, peak contrast %.3f" % [tag, count, peak])
	game.render_stack.decal_layer.show()
	game.contact_fx.smoke_renderer.show()
