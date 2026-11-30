class_name VehicleShadows
extends Node2D

# Live ground projection of lightweight vehicle volumes. The dimensions come
# from the same metre-based specifications as the visible models. Each pooled
# canvas item draws ONE quad: the shader unions the projected parts before
# blending, so overlapping roof/body/wheel silhouettes never form dark seams.
const SHADER := preload("res://scripts/render/vehicle_shadow.gdshader")
const MAX_PARTS := 10
const MAX_EDGES := 80
var game
var params: Dictionary = {}
var casters: Array[Polygon2D] = []
var _profiles: Dictionary = {}


func setup(p_game) -> void:
	game = p_game
	name = "VehicleShadows"
	z_index = -3
	light_mask = 0


func apply_params(p: Dictionary) -> void:
	params = p


func frame(_delta: float) -> void:
	var used := 0
	for car: Dictionary in game.cars:
		# Cull the projected bounds below, not the source car: a tall vehicle
		# just outside the screen can still cast a long dawn shadow onto it.
		used = _submit(car, Vector2(car.x, car.y), Vector2(car.w, car.h),
			float(car.get("yaw", 0.0)) + float(car.get("ram_rot", 0.0)), used)
	if game.running and not game.demo:
		used = _submit(game._player_art, game.player_visual_position(),
			Vector2(game.car_w, game.car_h), game.player_visual_rotation(), used)
	for i in range(used, casters.size()):
		casters[i].hide()


func _caster(index: int) -> Polygon2D:
	if index == casters.size():
		var item := Polygon2D.new()
		var mat := ShaderMaterial.new()
		mat.shader = SHADER
		item.material = mat
		item.light_mask = 0
		add_child(item)
		casters.append(item)
	return casters[index]


# centre x/y, half width/length (fractions of the visible box), bottom/top
# heights and edge radius (metres). Rounded, tapered convex volumes retain
# the cabin slopes instead of projecting a displaced copy of the sprite.
func profile(silhouette: String) -> Array:
	if _profiles.has(silhouette):
		return _profiles[silhouette]
	var spec: Dictionary = CarModel3D._BASE.duplicate()
	spec.merge(CarModel3D.SPECS.get(silhouette, {}), true)
	var width := float(spec.W) + float(spec.ww)
	var belt := float(spec.belt)
	var roof := float(spec.roof)
	var cab0 := float(spec.cab0)
	var cab1 := float(spec.cab1)
	var roof0 := lerpf(cab0, cab1, float(spec.roof0))
	var roof1 := lerpf(cab0, cab1, float(spec.roof1))
	var parts: Array = []
	parts.append([Vector4(0, 0, 0.445, 0.465), Vector4(float(spec.clr), belt, 0.18, 0.96)])
	if silhouette == "truck":
		parts[0] = [Vector4(0, -0.29, 0.435, 0.155), Vector4(0.48, 2.65, 0.07, 0.94)]
		parts.append([Vector4(0, 0.145, 0.45, 0.30), Vector4(1.02, roof, 0.045, 1.0)])
	elif silhouette == "bus":
		parts[0] = [Vector4(0, 0, 0.45, 0.465), Vector4(0.37, roof, 0.12, 0.97)]
	else:
		parts.append([Vector4(0, (0.5 - (cab0 + cab1) * 0.5) * 0.94,
			0.445 * float(spec.cabw), (cab1 - cab0) * 0.47),
			Vector4(belt, roof, 0.075, 0.88),
			Vector2((0.5 - (roof0 + roof1) * 0.5) * 0.94,
				(roof1 - roof0) * 0.47)])
	# Tyres meet the road; their shadow roots cannot detach at low sun angles.
	var axles := [-float(spec.wb) * 0.47, float(spec.wb) * 0.47]
	if silhouette == "truck":
		axles = [-0.313, 0.225, 0.363]
	# The wheel face sits inside the body width (CarModel3D._wheel).
	# Putting its centre at the outer face produced six false tabs.
	var tyre_x := (float(spec.W) * 0.5 - 0.020 - float(spec.ww) * 0.5) / width * 0.94
	for axle: float in axles:
		for side in [-1.0, 1.0]:
			parts.append([Vector4(side * tyre_x, axle, float(spec.ww) / width * 0.47,
				float(spec.wr) / float(spec.L) * 0.94), Vector4(0.0, float(spec.wr) * 1.8, 0.035, 1.0)])
	for side in [-1.0, 1.0]:
		parts.append([Vector4(side * 0.482, -0.20, 0.045, 0.018), Vector4(belt * 0.92, belt * 1.10, 0.025, 1.0)])
	if float(spec.wing) > 0.0:
		parts.append([Vector4(0, 0.385, 0.44, 0.028), Vector4(belt + float(spec.wing), belt + float(spec.wing) + 0.045, 0.025, 1.0)])
	_profiles[silhouette] = parts
	return parts


func _submit(car: Dictionary, center: Vector2, box: Vector2, angle: float, index: int) -> int:
	# Match RaceArt.draw's aspect fit. Using the collision box here makes
	# short/wide models leave an oversized rectangular shade behind them.
	box = CarLamps.draw_box(game._race_sprite(car), box.x, box.y)
	var sil := str(car.get("silhouette", "sedan"))
	var spec: Dictionary = CarModel3D.SPECS.get(sil, CarModel3D.SPECS.sedan)
	var scale_z := box.x * 0.94 / (float(spec.get("W", 1.8)) + float(spec.get("ww", 0.225)))
	var sun := Art.sun.rotated(-angle)
	var softness := Art.sun_softness
	var planes := PackedVector3Array()
	planes.resize(MAX_EDGES)
	var vertices := PackedVector2Array()
	vertices.resize(MAX_EDGES)
	var spans := PackedVector4Array()
	spans.resize(MAX_PARTS)
	var bounds := Rect2(-box * 0.55, box * 1.1)
	var edge_count := 0
	var part_count := 0
	var parts := profile(sil)
	if Art.sun_alpha > 0.003:
		for part: Array in parts:
			# Low retains body, cabin and tyre contacts, omitting tiny hardware.
			var main_parts := 8 if sil == "truck" else (5 if sil == "bus" else 6)
			if int(params.get("level", 1)) == GfxPresets.LOW and part_count >= main_parts:
				break
			var footprint: Vector4 = part[0]
			var heights: Vector4 = part[1]
			var radius := heights.z * scale_z
			var low := heights.x * scale_z
			var high := heights.y * scale_z
			var lower := Vector2(footprint.x * box.x, footprint.y * box.y)
			var upper := lower
			var half_size := Vector2(footprint.z * box.x, footprint.w * box.y)
			var top_size := half_size * Vector2(heights.w, 1.0)
			if part.size() > 2:
				upper.y = part[2].x * box.y
				top_size.y = part[2].y * box.y
			var corners := PackedVector2Array()
			for y in [-1.0, 1.0]:
				for x in [-1.0, 1.0]:
					var sign_xy := Vector2(x, y)
					corners.append(lower + sign_xy * (half_size - Vector2.ONE * radius).max(Vector2.ONE * 0.1) + sun * low)
					corners.append(upper + sign_xy * (top_size - Vector2.ONE * radius).max(Vector2.ONE * 0.1) + sun * high)
			var hull := Geometry2D.convex_hull(corners)
			var n := hull.size() - 1 # Godot closes the convex hull.
			var feather := 0.85 + high * (0.040 + softness * 0.13) * (1.0 + sun.length() * 0.18)
			var centroid := Vector2.ZERO
			for j in range(n):
				centroid += hull[j]
			centroid /= float(n)
			for j in range(n):
				var a := hull[j]
				var normal := (hull[(j + 1) % n] - a).orthogonal().normalized()
				if normal.dot(centroid - a) > 0.0:
					normal = -normal
				planes[edge_count + j] = Vector3(normal.x, normal.y, normal.dot(a))
				vertices[edge_count + j] = a
				bounds = bounds.expand(a - Vector2.ONE * (radius + feather * 2.0))
				bounds = bounds.expand(a + Vector2.ONE * (radius + feather * 2.0))
			spans[part_count] = Vector4(edge_count, n, radius, feather)
			edge_count += n
			part_count += 1
	var world_bounds := Transform2D(angle, center) * bounds
	if not world_bounds.intersects(Rect2(-40, -40, game.W + 80, game.H + 80)):
		return index
	var item := _caster(index)
	item.show()
	item.position = center
	item.rotation = angle
	item.polygon = PackedVector2Array([bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(bounds.position.x, bounds.end.y)])
	var mat := item.material as ShaderMaterial
	mat.set_shader_parameter("planes", planes)
	mat.set_shader_parameter("vertices", vertices)
	mat.set_shader_parameter("parts", spans)
	mat.set_shader_parameter("part_count", part_count)
	mat.set_shader_parameter("box", box)
	var tyre: Vector4 = parts[1 if sil == "bus" else 2][0]
	mat.set_shader_parameter("tyre_contact", Vector3(absf(tyre.x) * box.x, tyre.z * box.x, tyre.w * box.y))
	mat.set_shader_parameter("axles", Vector3(-float(spec.get("wb", 0.6)) * box.y * 0.47,
		float(spec.get("wb", 0.6)) * box.y * 0.47, 0.0) if sil != "truck" else Vector3(-0.313, 0.225, 0.363) * box.y)
	mat.set_shader_parameter("third_axle", sil == "truck")
	mat.set_shader_parameter("sun_strength", Art.sun_alpha * 0.57)
	mat.set_shader_parameter("contact_strength", lerpf(0.44, 0.30, game.get_night_factor()))
	return index + 1
