extends Node

# 0.8.0 render pipeline: preset table, Auto benchmark mapping, dynamic
# resolution and preset application on a live Game.

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _ready() -> void:
	call_deferred("run")

func run() -> void:
	check_preset_table()
	check_benchmark_mapping()
	check_auto_budget()
	check_car_geometry()
	check_dynamic_resolution()
	check_preset_application()
	check_lamp_table()
	await check_staged_startup()
	await check_followup_render()
	print("[gfx] presets, auto benchmark, dynamic resolution, preset application, lamp anchors, drops, beams, surfaces, drawn car geometry, staged startup: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	get_tree().quit(1 if failures else 0)


func check_preset_table() -> void:
	var prev := {}
	for lv in [GfxPresets.LOW, GfxPresets.MEDIUM, GfxPresets.HIGH, GfxPresets.ULTRA]:
		var p := GfxPresets.params(lv)
		check(int(p.level) == lv, "Preset must report its level")
		if not prev.is_empty():
			for key in ["lights", "shadow_lights", "rain_density", "fog_octaves", "max_sparks", "post_scale"]:
				check(float(p[key]) >= float(prev[key]), "Higher preset must not lower " + key)
		prev = p
	check(int(GfxPresets.params(GfxPresets.LOW).shadow_lights) == 0, "Low has no shadow casters")
	check(int(GfxPresets.params(GfxPresets.MEDIUM).shadow_lights) == 2, "Medium: 2 shadow casters")
	check(int(GfxPresets.params(GfxPresets.HIGH).shadow_lights) == 4, "High: 4 shadow casters")
	check(int(GfxPresets.params(GfxPresets.ULTRA).shadow_lights) == 8, "Ultra: 8 shadow casters")
	check(not bool(GfxPresets.params(GfxPresets.LOW).bloom), "Low has no bloom")
	check(int(GfxPresets.params(GfxPresets.LOW).screen_drops) == 0, "Screen drops start at Medium")
	check(int(GfxPresets.params(GfxPresets.MEDIUM).screen_drops) > 0, "Medium has screen drops")
	check(is_equal_approx(float(GfxPresets.params(GfxPresets.LOW).post_scale), 0.25), "Low post buffers at 1/4")
	check(is_equal_approx(float(GfxPresets.params(GfxPresets.MEDIUM).post_scale), 0.5), "Medium post buffers at 1/2")
	check(is_equal_approx(float(GfxPresets.params(GfxPresets.ULTRA).post_scale), 1.0), "Ultra post buffers at full")
	for key in ["auto", "low", "medium", "high", "ultra"]:
		check(GfxPresets.key_from_level(GfxPresets.level_from_key(key)) == key, "Preset key round trip: " + key)
	check(GfxPresets.level_from_key("garbage") == GfxPresets.AUTO, "Unknown key falls back to Auto")


func check_benchmark_mapping() -> void:
	check(GfxPresets.pick_from_benchmark(5.0) == GfxPresets.ULTRA, "Fast device -> Ultra")
	check(GfxPresets.pick_from_benchmark(11.0) == GfxPresets.HIGH, "11 ms -> High")
	check(GfxPresets.pick_from_benchmark(18.0) == GfxPresets.MEDIUM, "18 ms -> Medium")
	check(GfxPresets.pick_from_benchmark(30.0) == GfxPresets.LOW, "Slow device -> Low")
	check(GfxPresets.pick_from_benchmark(0.0) == GfxPresets.MEDIUM, "No measurement -> Medium")


# O06: Auto scores the player's frame budget (p95 with headroom), not a fixed
# 60 FPS average, and a saved result is only reused for the same context.
func check_auto_budget() -> void:
	check(absf(GfxPresets.budget_ms(120) - 8.333) < 0.01, "120 FPS budget is 8.33 ms")
	check(GfxPresets.pick_for_budget(11.0, 60, -1, false) == GfxPresets.HIGH, "11 ms fits 60 FPS on High")
	check(GfxPresets.pick_for_budget(11.0, 120, -1, false) == GfxPresets.MEDIUM, "11 ms does not fit 120 FPS on High")
	check(GfxPresets.pick_for_budget(7.0, 120, -1, false) == GfxPresets.MEDIUM, "7 ms fits a 120 FPS budget on Medium only")
	check(GfxPresets.pick_for_budget(16.0, 60, -1, false) == GfxPresets.MEDIUM, "A frame at the limit leaves no headroom for High")
	check(GfxPresets.pick_for_budget(0.0, 60, GfxPresets.ULTRA, false) == GfxPresets.HIGH, "No measurement: one step under the GPU tier")
	check(GfxPresets.pick_for_budget(0.0, 60, -1, false) == GfxPresets.MEDIUM, "No measurement and no GPU hint: Medium")
	# A leading burst of huge frames is the scene switch, not the steady state.
	var spiky := PackedFloat32Array()
	for i in range(200):
		spiky.append(0.25 if i < 12 else 0.006)
	check(GfxBenchmark.percentile_ms(spiky, 0.95) > 100.0, "p95 of the raw window sees the burst")
	check(GfxBenchmark.percentile_ms(GfxBenchmark.trim_start(spiky), 0.95) < 10.0, "The burst is trimmed before scoring")
	# p95 is where a hitch shows up: ten slow frames out of a hundred.
	var tail := PackedFloat32Array()
	for i in range(100):
		tail.append(0.040 if i >= 90 else 0.010)
	check(GfxBenchmark.percentile_ms(tail, 0.95) > 30.0, "p95 sees ten slow frames in a hundred")
	check(GfxBenchmark.median_ms(tail) < 12.0, "The median does not")
	# The confirmation pass ships the level and may step it down once.
	check(GfxBenchmark.confirm_level(GfxPresets.MEDIUM, 15.0, 60) == GfxPresets.MEDIUM, "A confirmed preset inside the budget stays")
	check(GfxBenchmark.confirm_level(GfxPresets.MEDIUM, 20.0, 60) == GfxPresets.LOW, "Missing the budget on its own measurement steps one level down")
	check(GfxBenchmark.confirm_level(GfxPresets.LOW, 40.0, 60) == GfxPresets.LOW, "Low cannot step further down")
	check(GfxBenchmark.confirm_level(GfxPresets.ULTRA, 9.0, 120) == GfxPresets.HIGH, "120 FPS: 9 ms misses the 8.33 ms budget")
	# An Auto result is only reused for the context it was measured in.
	var stamp := GfxPresets.auto_stamp("Adreno (TM) 740", Vector2i(720, 1560), 60, true, 120.0)
	var entry := GfxPresets.auto_entry(GfxPresets.HIGH, stamp)
	check(GfxPresets.auto_valid(entry, stamp), "The same context keeps the Auto level")
	check(GfxPresets.auto_level(entry) == GfxPresets.HIGH, "Stored Auto level is readable")
	check(not GfxPresets.auto_valid(entry, GfxPresets.auto_stamp("Adreno (TM) 740", Vector2i(720, 1560), 120, true, 120.0)), "Another FPS target re-measures")
	check(not GfxPresets.auto_valid(entry, GfxPresets.auto_stamp("Mali-G57 MC2", Vector2i(720, 1560), 60, true, 120.0)), "Another GPU re-measures")
	check(not GfxPresets.auto_valid(entry, GfxPresets.auto_stamp("Adreno (TM) 740", Vector2i(720, 1560), 60, false, 120.0)), "Another car mode re-measures")
	check(not GfxPresets.auto_valid({}, stamp), "An empty result is not valid")
	check(not GfxPresets.auto_valid({"level": GfxPresets.HIGH}, stamp), "A result without a stamp is not valid")
	check(GfxPresets.auto_level({"level": 9}) == GfxPresets.AUTO, "An out-of-range level is not usable")
	check(GfxBenchmark.budget_fps(120, 60.0) == 60, "A 60 Hz display cannot be scored at 120 FPS")
	check(GfxBenchmark.budget_fps(120, 0.0) == 120, "An unknown refresh keeps the request")


func check_dynamic_resolution() -> void:
	var d := GfxPresets.DynamicRes.new()
	d.reset(0.5, 60)
	check(is_equal_approx(d.scale(), 0.5), "Dynamic res starts at the preset scale")
	for i in range(240):
		d.feed(1.0 / 30.0)
	check(d.scale() < 0.5, "Sustained slow frames must reduce the post buffers")
	var low := d.scale()
	for i in range(60 * 70):
		d.feed(1.0 / 60.0)
	check(d.scale() > low, "Calm frames must probe the resolution back up")
	check(d.scale() <= 0.5 + 0.001, "Never above the preset scale")
	d.reset(0.5, 60)
	d.feed(1.0)  # a hitch says nothing about load
	check(is_equal_approx(d.scale(), 0.5), "Single hitch must be ignored")


func check_preset_application() -> void:
	var game := Game.new()
	game.use_3d_cars = false
	add_child(game)
	game.set_process(false)
	for lv in [GfxPresets.LOW, GfxPresets.MEDIUM, GfxPresets.HIGH, GfxPresets.ULTRA]:
		game.set_graphics(lv, 60)
		var rs: RenderStack = game.render_stack
		check(rs.level == lv, "Render stack must take the new level")
		check(int(rs.params.level) == lv, "Render stack params follow the level")
		check(rs.bloom.enabled == bool(GfxPresets.params(lv).bloom), "Bloom toggles with the preset")
		check(is_equal_approx(rs.road_buffer.scale, float(GfxPresets.params(lv).road_buffer_scale)), "Road buffer scale follows the preset")
		for s in rs.systems:
			if "params" in s:
				check(int(s.params.get("level", -9)) == lv, "Every system receives the preset: " + str(s))
	# The render stack must survive simulated frames on every preset.
	game.start_run()
	for lv in [GfxPresets.LOW, GfxPresets.ULTRA]:
		game.set_graphics(lv, 60)
		for i in range(30):
			game._tick(1.0 / 60.0)
			game.render_stack.frame(1.0 / 60.0)
	check(game.running or game.crashed, "Run must survive preset switches")
	game.queue_free()


# Lamp anchors (bake_race_lamps.gd): every class in both art modes, lamps on
# the right ends of the body and in left/right order.
func check_lamp_table() -> void:
	var sils: Array = []
	for c: Dictionary in Cars.LIST:
		sils.append(str(c.silhouette))
	sils.append_array(["van", "pickup", "truck", "bus", "offroad", "sport", "hatch", "sedan", "ev", "muscle", "hyper"])
	for sil in sils:
		check(CarLamps.LAMPS.LAMPS_3D.has(sil), "3D lamp anchors for " + sil)
		check(CarLamps.LAMPS.LAMPS_2D.has("player|" + sil) or not Cars.LIST.any(func(c): return str(c.silhouette) == sil),
			"2D player lamp anchors for " + sil)
	for table in [CarLamps.LAMPS.LAMPS_3D, CarLamps.LAMPS.LAMPS_2D]:
		for key in table:
			var a: Dictionary = table[key]
			for cat in ["head", "tail", "ind_f", "ind_r"]:
				check(a.has(cat), "%s has %s" % [key, cat])
			if not (a.has("head") and a.has("tail")):
				continue
			check(float(a.head[0]) < float(a.head[2]) and float(a.tail[0]) < float(a.tail[2]), "Left lamp left of right lamp: " + key)
			check(float(a.head[1]) < 0.3 and float(a.tail[1]) > 0.7, "Headlights at the nose, tail lights at the back: " + key)
			check(float(a.ind_f[0]) <= float(a.head[0]) + 0.02 and float(a.ind_f[2]) >= float(a.head[2]) - 0.02, "Indicators outboard of headlights: " + key)
	# Placement follows the drawn box (2D) or the fitted sprite (3D).
	var out := {}
	CarLamps.points({"head": [0.25, 0.0, 0.75, 0.0]}, Vector2(100, 200), Vector2(80, 160), 0.0, out)
	check(out.head[0].is_equal_approx(Vector2(80, 120)) and out.head[1].is_equal_approx(Vector2(120, 120)), "Anchor maps to screen")
	var truck: Dictionary = CarLamps.LAMPS.LAMPS_3D["truck"]
	check(float(truck.head[1]) < 0.025 and float(truck.head[3]) < 0.025,
		"Truck beams emerge ahead of the cab silhouette")
	check(is_equal_approx(float(truck.ind_r[0]), float(truck.tail[0])),
		"Truck rear indicators use the bumper cluster")


# The splash builds the game one render-stack step per frame (Game._start_render_steps)
# and Main waits for startup_render_ready before it builds the menu. The staged
# game must stay silent until then and end up with the exact same stack.
func check_staged_startup() -> void:
	var game := Game.new()
	game.use_3d_cars = false
	game.gfx_level = GfxPresets.LOW
	game.staged_startup = true
	add_child(game)
	check(not game.is_processing(), "A staged game does not simulate while it builds")
	check(game.render_stack != null and game.render_stack.road_buffer == null, "The first frame of a staged game has the layers only")
	await get_tree().process_frame
	await get_tree().process_frame
	check(game.render_stack != null, "The staged build creates the stack")
	check(game.cars.is_empty(), "The demo traffic does not spawn while the stack is still building")
	var frames := 0
	while not game.is_processing() and frames < 120:
		await get_tree().process_frame
		frames += 1
	check(game.is_processing(), "The staged build finishes and enables processing in %d frames" % frames)
	check(game.lighting_fx != null, "Lights exist after the staged build")
	check(game.fog_fx != null and game.weather_fx != null and game.contact_fx != null,
		"Fog, weather and contact systems exist after the staged build")
	check(game.render_stack.road_buffer != null and game.render_stack.bloom != null,
		"Render targets exist after the staged build")
	check(game.render_stack.overlay_layer != null, "The effect overlay exists after the staged build")
	var spawned := 0
	while game.cars.is_empty() and spawned < 180:
		await get_tree().process_frame
		spawned += 1
	check(not game.cars.is_empty(), "The demo traffic spawns after the staged build (%d frames)" % spawned)
	game.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


func check_followup_render() -> void:
	var game := Game.new()
	game.use_3d_cars = false
	add_child(game)
	game.set_process(false)
	game.set_graphics(GfxPresets.MEDIUM, 60)
	check(Asphalt.SEG_LEN >= 6000.0 and Asphalt.SEG_BLEND >= 1200.0, "Road surfaces change slowly and blend gradually")
	check(game.render_stack.road_strips.size() == RenderStack.ROAD_STRIPS, "Road drawn in light-culling strips")
	# Screen drops: only ever run down, and gather at the edges.
	game.challenge_config = {"type": "daily", "seed": 5, "car_index": 0, "tod": 0.7, "weather": Game.WEATHER_STORM}
	game.start_run()
	game._rewind_invuln = 9999.0
	var wx: WeatherFx = game.weather_fx
	var edge := 0
	var total := 0
	for i in range(600):
		game.speed = game.top_speed if i > 300 else game.base_speed
		wx.frame(1.0 / 60.0)
		for d in wx.drops:
			check(float(d.v.y) >= -0.001, "Screen drops must never move up")
			check(absf(float(d.v.x)) <= float(d.v.y) * WeatherFx.DROP_MAX_DRIFT + 0.001,
				"Screen drops must fall faster than they drift in a crosswind")
			total += 1
			if float(d.p.x) < game.W * 0.25 or float(d.p.x) > game.W * 0.75:
				edge += 1
	check(total > 100, "Storm produces screen drops")
	check(float(edge) / maxf(1.0, float(total)) > 0.6, "Drops gather near the screen edges: %d/%d" % [edge, total])
	game.lightning_next = 0.0
	game._update_weather(0.05)
	var bolt := game.lightning_bolt
	check(game.lightning == 1.0 and game.lightning_scroll == game.scroll and bolt.size() >= 2,
		"A strike starts at full brightness and records its road position")
	if not bolt.is_empty():
		var ground := bolt[-1]
		check(ground.x < game.road_x or ground.x > game.road_x + game.road_w, "The strike lands off the carriageway")
		for branch in game.lightning_branches:
			check(bolt.has(branch[0]) and branch[-1].y < ground.y, "Forks start on the main bolt and end above the ground strike")
	game._update_weather(0.09)
	check(game.lightning < 0.1, "The first stroke fades quickly")
	game._update_weather(0.025)
	check(game.lightning > 0.25 and game.lightning < 0.4 and game.lightning_bolt == bolt,
		"The softer return stroke reuses the same bolt")
	game._update_weather(0.15)
	check(game.lightning == 0.0, "The bolt fades completely")
	# Headlights: every traffic car on screen (and just above it) has a beam,
	# whether it got a PointLight2D or the matching fallback.
	game._snap_challenge_weather(0.70, Game.WEATHER_CLEAR)
	game.cars.clear()
	for k in range(10):
		game.cars.append({"lane": k % 4, "x": game._lane_x(k % 4), "y": -150.0 + k * 150.0, "w": game.car_w, "h": game.car_h,
			"kind": 0, "color": Color(0.5, 0.5, 0.5), "rel": 0.7, "cur_speed": 500.0, "braking": false, "silhouette": "sedan"})
	game.lighting_fx.frame(1.0 / 60.0)
	var lighting := game.lighting_fx
	var player_lamp: PointLight2D = lighting._lights[0]
	var ground_lamp: PointLight2D = lighting._road_shadow_lights[0]
	check(player_lamp.enabled and not player_lamp.shadow_enabled
		and player_lamp.range_item_cull_mask == (RenderStack.MASK_OBJECTS | RenderStack.MASK_AIR),
		"Vehicle bodies receive the beam without the footprint shadow")
	check(ground_lamp.enabled and ground_lamp.shadow_enabled and ground_lamp.range_item_cull_mask == RenderStack.MASK_ROAD
		and ground_lamp.texture == player_lamp.texture and ground_lamp.position == player_lamp.position
		and ground_lamp.energy == player_lamp.energy,
		"The matching beam still projects the shadow once on the asphalt")
	var player_request: Dictionary = lighting._requests[lighting._order[0]]
	var player_heads: Array = lighting._lp.head.duplicate()
	var player_sprite := game._race_sprite(game._player_art)
	var anchors := {"head": player_heads}
	CarLamps.points(CarLamps.anchors(game._player_art, player_sprite, true), Vector2(game.player_x, game.player_y),
		CarLamps.draw_box(player_sprite, game.car_w, game.car_h), game.player_tilt, anchors)
	check((Vector2(player_request.pos) - Vector2(player_request.lamp_offset)).is_equal_approx(anchors.head[0])
		and (Vector2(player_request.pos) + Vector2(player_request.lamp_offset)).is_equal_approx(anchors.head[1]),
		"Each fog beam originates at its measured headlight lens")
	var beam: Image = player_lamp.texture.get_image()
	var lens_x := roundi(63.5 * (1.0 - float(player_request.spread)))
	check(beam.get_pixel(lens_x, 243).r > beam.get_pixel(64, 243).r * 2.0,
		"Road light starts in two separate beams without a centre fill")
	for c in game.cars:
		var found := false
		for ri in range(game.lighting_fx._req_count):
			var r: Dictionary = game.lighting_fx._requests[ri]
			if int(r.kind) == 0 and absf(float(r.pos.x) - float(c.x)) < 4.0 and absf(float(r.pos.y) - (float(c.y) - game.car_h * 0.5)) < game.car_h * 0.2:
				found = true
		check(found, "Traffic car at y=%.0f must have its headlight beam" % float(c.y))
	game.cars.clear()
	lighting.frame(1.0 / 60.0)
	var distant_lamp := false
	for i in range(lighting.count):
		var source: Dictionary = lighting.sources[i]
		if int(source.kind) == Lighting.STREET and float(source.pos.y) < game.player_y - 450.0 and float(source.pos.y) >= 0.0:
			distant_lamp = distant_lamp or float(source.energy) > 0.0
	check(distant_lamp, "Intact street lights ahead of the player already emit light")
	for light in lighting._lights:
		if light.enabled and light.texture == lighting._overhead_tex:
			check((light.range_item_cull_mask & RenderStack.MASK_ROAD) == 0,
				"The pooled street light never replaces its persistent road lighting")
	game._snap_challenge_weather(0.15, Game.WEATHER_CLEAR)
	game.lighting_fx.frame(1.0 / 60.0)
	check(not ground_lamp.enabled, "Pooled headlight shadows turn off after sunrise")
	game.set_graphics(GfxPresets.LOW)
	check(lighting._road_shadow_lights.is_empty(), "Low preset does not allocate shadow lights")
	game.queue_free()
	await get_tree().process_frame


# O04: a drawn 2D car is one cached triangle array per appearance instead of
# ~50 canvas commands per car per frame. The soup must cover every class, stay
# finite, be reused for the same appearance and never be shared between two
# different ones.
func check_car_geometry() -> void:
	CarGeo.clear_cache()
	var silhouettes := ["hatch", "van", "sedan", "offroad", "muscle", "pickup", "sport", "ev", "hyper"]
	var median_tris := 0
	for sil in silhouettes:
		var build := func(g: CarGeo) -> void:
			Art.car(g, Vector2.ZERO, 64.0, 128.0, Color(0.8, 0.2, 0.2),
				{"silhouette": sil, "stripe": true, "exact": true})
		var geo := CarGeo.get_geo("test|" + sil, build)
		var tris := geo.triangle_count()
		median_tris = maxi(median_tris, tris)
		check(tris > 100, "Cached geometry covers the %s body (%d triangles)" % [sil, tris])
		check(geo.indices.size() % 3 == 0, "Whole triangles only (%s)" % sil)
		check(geo.points.size() == geo.colors.size(), "One colour per vertex (%s)" % sil)
		var finite := true
		for p in geo.points:
			if not (is_finite(p.x) and is_finite(p.y)):
				finite = false
		check(finite, "No NaN or infinite vertices (%s)" % sil)
	var repeat := CarGeo.get_geo("test|sedan", func(g: CarGeo) -> void:
		Art.car(g, Vector2.ZERO, 64.0, 128.0, Color(0.8, 0.2, 0.2),
			{"silhouette": "sedan", "stripe": true, "exact": true}))
	check(repeat.triangle_count() > 100, "A repeated appearance returns geometry")
	var stats := CarGeo.stats()
	check(int(stats.entries) == 9, "Nine silhouettes cached, got %d" % int(stats.entries))
	check(int(stats.built) == 9, "Each silhouette tessellated once, built %d" % int(stats.built))
	check(int(stats.hits) == 1, "The repeat was a cache hit")
	var other := CarGeo.get_geo("test|sedan|blue", func(g: CarGeo) -> void:
		Art.car(g, Vector2.ZERO, 64.0, 128.0, Color(0.2, 0.3, 0.9),
			{"silhouette": "sedan", "stripe": true, "exact": true}))
	check(not other.is_empty(), "Another paint builds its own geometry")
	check(int(CarGeo.stats().entries) == 10, "Another paint is a separate entry")
	# Hot brake discs are an overlay, so the body soup never carries them.
	var hot := CarGeo.new()
	Art.wheel_heat(hot, Vector2.ZERO, 64.0, 128.0, 0.9, {"silhouette": "sedan", "exact": true})
	check(hot.triangle_count() > 0, "Hot brakes draw their glow")
	var cold := CarGeo.new()
	Art.wheel_heat(cold, Vector2.ZERO, 64.0, 128.0, 0.2, {"silhouette": "sedan", "exact": true})
	check(cold.is_empty(), "Cold brakes add nothing")
	CarGeo.clear_cache()
	check(int(CarGeo.stats().entries) == 0, "The cache clears")
