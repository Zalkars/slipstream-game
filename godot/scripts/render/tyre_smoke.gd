class_name TyreSmoke
extends Node2D

# Brake smoke renderer. Particles from ContactFx are splatted as lumpy soft
# blobs into a low-resolution density buffer (one MultiMesh draw), then one
# composite pass over the cloud's bounding box turns the summed field into
# lit volume: billow detail anchored to the road, sun self-shadowing, gradient
# shading, ambient occlusion, lamp scattering, a cast shadow, and occlusion by
# the car bodies, except for smoke riding over their roofs. Nothing renders
# while there is no smoke.
const COMPOSITE_SHADER := preload("res://scripts/render/tyre_smoke.gdshader")
const SPLAT_SHADER := preload("res://scripts/render/tyre_smoke_splat.gdshader")
const DENSITY_RANGE := 8.0
const MAX_CARS := 12
const NOISE_SIZE := 128
static var _noise: ImageTexture
var game
var params: Dictionary = {}
var smoke_material: ShaderMaterial
var splat_material: ShaderMaterial
var density_view: SubViewport
var splats: MultiMeshInstance2D
var obstacles: Array = []
var bounds := Rect2()
var _scale := 0.33
var _capacity := 0
var _screen := Vector2.ZERO
var _positions := PackedVector4Array()
var _colours := PackedVector4Array()
var _lamps := PackedVector2Array()
var _boxes := PackedVector4Array()
var _angles := PackedFloat32Array()


func setup(p_game) -> void:
	game = p_game
	name = "TyreSmoke"
	z_index = 5
	light_mask = 0
	_make_noise()
	density_view = SubViewport.new()
	density_view.name = "SmokeDensity"
	density_view.transparent_bg = true
	density_view.disable_3d = true
	density_view.gui_disable_input = true
	density_view.use_hdr_2d = true
	density_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(density_view)
	splat_material = ShaderMaterial.new()
	splat_material.shader = SPLAT_SHADER
	splat_material.set_shader_parameter("billow_noise", _noise)
	splat_material.set_shader_parameter("density_scale", 1.0 / DENSITY_RANGE)
	splats = MultiMeshInstance2D.new()
	splats.material = splat_material
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	splats.multimesh = MultiMesh.new()
	splats.multimesh.transform_format = MultiMesh.TRANSFORM_2D
	splats.multimesh.use_custom_data = true
	splats.multimesh.mesh = quad
	density_view.add_child(splats)
	smoke_material = ShaderMaterial.new()
	smoke_material.shader = COMPOSITE_SHADER
	smoke_material.set_shader_parameter("detail_noise", _noise)
	smoke_material.set_shader_parameter("density_tex", density_view.get_texture())
	smoke_material.set_shader_parameter("density_range", DENSITY_RANGE)
	material = smoke_material
	_positions.resize(6)
	_colours.resize(6)
	_lamps.resize(6)
	_boxes.resize(MAX_CARS)
	_angles.resize(MAX_CARS)
	hide()


func _exit_tree() -> void:
	if density_view != null:
		density_view.render_target_update_mode = SubViewport.UPDATE_DISABLED


func apply_params(p: Dictionary) -> void:
	params = p
	_scale = clampf(float(p.get("smoke_buffer_scale", 0.33)), 0.15, 1.0)
	_capacity = int(p.get("smoke_particles", 170))
	splats.multimesh.instance_count = _capacity
	splats.multimesh.visible_instance_count = 0
	smoke_material.set_shader_parameter("shadow_steps", int(p.get("smoke_shadow_steps", 3)))
	smoke_material.set_shader_parameter("detail_octaves", int(p.get("smoke_detail", 2)))
	smoke_material.set_shader_parameter("use_ao", bool(p.get("smoke_ao", true)))
	_screen = Vector2.ZERO


func _resize() -> void:
	var screen := Vector2(game.W, game.H)
	if screen == _screen:
		return
	_screen = screen
	density_view.size = Vector2i(maxi(16, int(screen.x * _scale)), maxi(16, int(screen.y * _scale)))
	density_view.canvas_transform = Transform2D.IDENTITY.scaled(Vector2(density_view.size) / screen)
	smoke_material.set_shader_parameter("screen_size", screen)


# particles: {p (screen), r, d, youth, seed, rot, h (height, optional)}
func sync(particles: Array, time := 0.0) -> void:
	var count := mini(particles.size(), _capacity)
	visible = count > 0
	density_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if count > 0 else SubViewport.UPDATE_DISABLED
	splats.multimesh.visible_instance_count = count
	if count == 0:
		return
	_resize()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in range(count):
		var m: Dictionary = particles[i]
		var radius := float(m.r)
		var pos: Vector2 = m.p
		splats.multimesh.set_instance_transform_2d(i, Transform2D(float(m.rot), Vector2(radius, radius), 0.0, pos))
		splats.multimesh.set_instance_custom_data(i, Color(float(m.seed), float(m.d), float(m.youth), float(m.get("h", 0.0))))
		lo = lo.min(pos - Vector2(radius, radius))
		hi = hi.max(pos + Vector2(radius, radius))
	var cast := Vector2(Art.sun.x, Art.sun.y) * 30.0
	lo = lo.min(lo + cast) - Vector2(6.0, 6.0)
	hi = hi.max(hi + cast) + Vector2(6.0, 6.0)
	lo = lo.max(Vector2(-20.0, -20.0))
	hi = hi.min(_screen + Vector2(20.0, 20.0))
	bounds = Rect2(lo, (hi - lo).max(Vector2.ZERO))
	queue_redraw()
	smoke_material.set_shader_parameter("scroll", float(game.scroll))
	smoke_material.set_shader_parameter("time", time)
	smoke_material.set_shader_parameter("cast_offset", cast)
	var sun := Vector3(-Art.sun.x, -Art.sun.y, 1.0).normalized()
	smoke_material.set_shader_parameter("sun_direction", sun)
	smoke_material.set_shader_parameter("sun_strength", Art.sun_alpha)
	var ambient: Color = game.lighting_fx.ambient if game.lighting_fx != null else game.get_sky_ambient()
	smoke_material.set_shader_parameter("ambient_colour", Vector3(ambient.r, ambient.g, ambient.b))
	var sky: Color = game.get_sky_ambient()
	smoke_material.set_shader_parameter("sun_colour", Vector3(sky.r, sky.g, sky.b))
	_sync_lights()
	_sync_cars()


func _draw() -> void:
	if bounds.size.x > 0.0 and bounds.size.y > 0.0:
		draw_rect(bounds, Color.WHITE)


func update_obstacles() -> void:
	obstacles.clear()
	if game.running and not game.demo and not game.crashed:
		_add_obstacle(game._player_art, game.player_visual_position(),
			Vector2(game.car_w, game.car_h), game.player_visual_rotation(), float(game.speed))
	for car: Dictionary in game.cars:
		if float(car.y) < -300.0 or float(car.y) > game.H + 300.0:
			continue
		_add_obstacle(car, Vector2(car.x, car.y), Vector2(car.w, car.h),
			float(car.get("yaw", 0.0)) + float(car.get("ram_rot", 0.0)),
			float(car.get("cur_speed", game.speed)))


func _add_obstacle(car: Dictionary, centre: Vector2, size: Vector2, angle: float, speed: float) -> void:
	var box := CarLamps.draw_box(game._race_sprite(car), size.x, size.y)
	var half_size := box * Vector2(0.425, 0.445)
	# Road-frame velocity: every vehicle drives up the screen.
	obstacles.append({"p": centre, "half": half_size, "angle": angle,
		"v": Vector2(0.0, -speed).rotated(angle), "speed": speed})


func _sync_cars() -> void:
	var count := 0
	var area := bounds.grow(4.0)
	for body: Dictionary in obstacles:
		if count >= MAX_CARS:
			break
		var half: Vector2 = body.half
		var reach := half.length()
		var centre: Vector2 = body.p
		if not area.intersects(Rect2(centre - Vector2(reach, reach), Vector2(reach, reach) * 2.0)):
			continue
		_boxes[count] = Vector4(centre.x, centre.y, half.x, half.y)
		_angles[count] = float(body.angle)
		count += 1
	smoke_material.set_shader_parameter("car_count", count)
	smoke_material.set_shader_parameter("car_boxes", _boxes)
	smoke_material.set_shader_parameter("car_angles", _angles)


func _sync_lights() -> void:
	var lighting = game.lighting_fx
	var count := 0
	var budget := int(params.get("smoke_lights", 4))
	if lighting != null:
		for oi in range(lighting._req_count):
			if count >= budget:
				break
			var request: Dictionary = lighting._requests[lighting._order[oi]] if oi < lighting._order.size() else lighting._requests[oi]
			var position: Vector2 = request.pos
			if position.y < bounds.position.y - 400.0 or position.y > bounds.end.y + 250.0:
				continue
			var colour: Color = request.col
			var energy := float(request.energy)
			_positions[count] = Vector4(position.x, position.y, float(request.rot), float(request.size))
			_colours[count] = Vector4(colour.r * energy, colour.g * energy, colour.b * energy, float(request.kind))
			_lamps[count] = request.lamp_offset
			count += 1
	smoke_material.set_shader_parameter("light_count", count)
	smoke_material.set_shader_parameter("light_positions", _positions)
	smoke_material.set_shader_parameter("light_colours", _colours)
	smoke_material.set_shader_parameter("light_lamps", _lamps)


static func _make_noise() -> void:
	if _noise != null:
		return
	# R/B: smooth simplex at two scales; G/A: inverted cellular distance, the
	# rounded cauliflower lobes of rolling smoke. All channels tile.
	var layers := [
		[FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.018, false],
		[FastNoiseLite.TYPE_CELLULAR, 0.030, true],
		[FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.060, false],
		[FastNoiseLite.TYPE_CELLULAR, 0.075, true],
	]
	var channels: Array = []
	for i in range(4):
		var noise := FastNoiseLite.new()
		noise.seed = 7357 + i * 131
		noise.noise_type = layers[i][0]
		noise.frequency = layers[i][1]
		noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves = 2
		if bool(layers[i][2]):
			noise.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
			noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
		var img := noise.get_seamless_image(NOISE_SIZE, NOISE_SIZE, false, false, 0.15, true)
		img.convert(Image.FORMAT_L8)
		var bytes := img.get_data()
		if bool(layers[i][2]):
			for k in range(bytes.size()):
				bytes[k] = 255 - bytes[k]
		channels.append(bytes)
	var data := PackedByteArray()
	data.resize(NOISE_SIZE * NOISE_SIZE * 4)
	for k in range(NOISE_SIZE * NOISE_SIZE):
		for c in range(4):
			data[k * 4 + c] = channels[c][k]
	var image := Image.create_from_data(NOISE_SIZE, NOISE_SIZE, false, Image.FORMAT_RGBA8, data)
	image.generate_mipmaps()
	_noise = ImageTexture.create_from_image(image)
