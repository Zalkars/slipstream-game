class_name ContactFx
extends RefCounted

# Contact with the road and between cars (0.8.0 Stage 6). Visual only: own
# RNG, reads Game state, never writes simulation state.
#
# Sparks: physical particles thrown along the tangent of an impact, sliding on
#   the asphalt with friction, bouncing off the guard rails, cooling from
#   white-yellow to orange to dark red; long continuous streams while a body
#   scrapes along another car; one or two pooled lights per burst (preset);
#   on a wet road they die faster. Each spark that comes to rest scorches the
#   road buffer.
# Tyre marks: per wheel, intensity from the brief hard brake bite. Dry: dark
#   rubber with longitudinal grooves; wet: lighter tracks squeezing water
#   away; after a puddle, wet footprints on dry asphalt. All baked once into
#   the road buffer.
# Brake smoke: hard braking sheds rubber smoke from each tyre while the
#   car sheds speed. The cloud is carried by the wakes of the cars, parts
#   around their sides and rides over their roofs, rolls in a divergence-free swirl and lingers for
#   several seconds; TyreSmoke renders it as one lit density field. After
#   rain the damp tyres give a 20% density cloud, recovering as they dry.

var game  # Game
var stack  # RenderStack
var params: Dictionary = {}
var rng := RandomNumberGenerator.new()

var sparks: Array = []   # {p, v, temp, life, wet}
var smoke: Array = []    # road-space puffs, integrated by TyreSmoke
var smoke_renderer
var _smoke_rng := RandomNumberGenerator.new()
var _smoke_credit := [0.0, 0.0, 0.0, 0.0]
var _smoke_time := -1.0
var _smoke_scroll := 0.0
var _smoke_speed := 0.0
var _smoke_level := 0.0
var _smoke_clock := 0.0
const SMOKE_RATE := 72.0       # particles per second per tyre at full slip, Ultra
const SMOKE_TAIL := 0.65       # s, hot tyres keep smoking after the hardest bite
const SMOKE_FOLLOW := 2.2      # 1/s, how quickly smoke takes up the ambient air speed
const SMOKE_BODY_FOLLOW := 8.0  # 1/s, air displaced by a car settles this fast once it passes
const SMOKE_CONTACT_FOLLOW := 30.0  # 1/s extra right at a body, where the air is forced
const SMOKE_ROOF := 0.6        # height (0 road .. 1 well above) at which smoke clears the roofs
const SMOKE_LIFE := Vector2(5.0, 7.5)
var _bursts: Array = []  # {p, life, energy}
var _prev_wheels: Array = []
var _prev_scroll := 0.0
var _have_prev := false
var _was_crashed := false
var _wet_feet := 0.0
var _scrape_t := 0.0
var _prev_slips := [0.0, 0.0, 0.0, 0.0]

static var _tread_tex: ImageTexture


func setup(p_game, p_stack) -> void:
	game = p_game
	stack = p_stack
	rng.seed = 5150
	_make_tread()
	stack.emissive_painters.append(paint_sparks)
	stack.bloom_painters.append(paint_spark_bloom)
	smoke_renderer = preload("res://scripts/render/tyre_smoke.gd").new()
	stack.add_child(smoke_renderer)
	smoke_renderer.setup(game)
	_smoke_rng.seed = 73571


func apply_params(p: Dictionary) -> void:
	params = p
	smoke_renderer.apply_params(p)


func reset() -> void:
	sparks.clear()
	smoke.clear()
	_smoke_credit = [0.0, 0.0, 0.0, 0.0]
	_smoke_time = -1.0
	_smoke_scroll = 0.0
	_smoke_speed = 0.0
	_smoke_level = 0.0
	_smoke_clock = 0.0
	_smoke_rng.seed = 73571
	if smoke_renderer != null:
		smoke_renderer.sync(smoke)
	_bursts.clear()
	_prev_wheels.clear()
	_have_prev = false
	_was_crashed = false
	_wet_feet = 0.0
	_scrape_t = 0.0
	_prev_slips = [0.0, 0.0, 0.0, 0.0]
	rng.seed = 5150


static func _make_tread() -> void:
	if _tread_tex != null:
		return
	# Sliding rubber is smeared, with fine longitudinal striations and soft
	# edges. A stamped chevron tread made braking look like caterpillar tracks.
	var img := Image.create(32, 64, false, Image.FORMAT_RGBA8)
	for y in range(64):
		for x in range(32):
			var cx := absf(float(x) - 15.5) / 15.5
			var edge := 1.0 - smoothstep(0.78, 1.0, cx)
			var grooves := 0.55 if x in [6, 12, 19, 25] else 1.0
			var abrasion := 0.94 + 0.06 * sin(float(y) * TAU / 64.0 + float(x) * 0.43)
			var a := edge * grooves * abrasion
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_tread_tex = ImageTexture.create_from_image(img)


# --- public hooks (called by Game at impacts) ---------------------------------

# pos: contact point, dir: main direction of the debris, strength 0..1+.
func spark_burst(pos: Vector2, dir: Vector2, strength: float) -> void:
	var cap := int(params.get("max_sparks", 120))
	var wet: float = game.wetness
	var n := int(lerpf(10.0, 46.0, clampf(strength, 0.0, 1.5) / 1.5))
	var d := dir.normalized() if dir.length_squared() > 0.001 else Vector2.UP
	for i in range(n):
		if sparks.size() >= cap:
			sparks.pop_front()
		var ang := rng.randf_range(-0.9, 0.9)
		var spd := rng.randf_range(220.0, 760.0) * (0.6 + strength * 0.5)
		sparks.append({"p": pos + Vector2(rng.randf_range(-6, 6), rng.randf_range(-6, 6)),
			"v": d.rotated(ang) * spd + Vector2(0.0, rng.randf_range(-80.0, 80.0)),
			"temp": rng.randf_range(0.85, 1.0), "life": rng.randf_range(0.35, 0.9), "wet": wet})
	if int(params.get("spark_lights", 1)) > 0:
		_bursts.append({"p": pos, "life": 0.28, "energy": clampf(0.6 + strength * 0.6, 0.4, 1.3)})
		while _bursts.size() > int(params.get("spark_lights", 1)):
			_bursts.pop_front()


# --- per frame --------------------------------------------------------------

func frame(dt: float) -> void:
	var g = game
	if g.crashed and not _was_crashed:
		spark_burst(Vector2(g.player_x, g.player_y - g.car_h * 0.3), Vector2(rng.randf_range(-1, 1), -1), 1.4)
	_was_crashed = g.crashed
	_update_scrape(dt)
	_update_sparks(dt)
	_update_marks(dt)
	_update_smoke(dt)
	var lit = g.lighting_fx
	for i in range(_bursts.size() - 1, -1, -1):
		var b: Dictionary = _bursts[i]
		b.life -= dt
		if b.life <= 0.0:
			_bursts.remove_at(i)
			continue
		if lit != null:
			# Weak, flickering light on the asphalt and the bodywork; no flash.
			var e: float = float(b.energy) * (float(b.life) / 0.28) * (0.7 + 0.3 * rng.randf())
			lit.add_spark_light(b.p, Color(1.0, 0.72, 0.36), e, 150.0)


# Bodies brushing past: the sprites overlap although the (smaller) hitboxes do
# not. Visual only - a continuous stream of sparks along the contact line.
func _update_scrape(dt: float) -> void:
	var g = game
	if not g.running or g.crashed:
		return
	for c in g.cars:
		var dx := float(c.x) - float(g.player_x)
		var dy := float(c.y) - float(g.player_y)
		var reach_x := (float(c.w) + float(g.car_w)) * 0.5 * 0.94
		var reach_y := (float(c.h) + float(g.car_h)) * 0.5 * 0.85
		if absf(dx) < reach_x and absf(dx) > reach_x * 0.80 and absf(dy) < reach_y:
			_scrape_t += dt
			if _scrape_t > 1.0 / 45.0:
				_scrape_t = 0.0
				var side := signf(dx)
				var p := Vector2(g.player_x + side * g.car_w * 0.47, g.player_y + clampf(dy, -g.car_h * 0.4, g.car_h * 0.4))
				spark_burst(p, Vector2(-side * 0.3, 1.0), 0.25)
			return


func _update_sparks(dt: float) -> void:
	var g = game
	var rail_l: float = g.road_x - 39.0
	var rail_r: float = g.road_x + g.road_w + 33.0
	var travel: float = (g.speed if g.running else 0.0) * dt
	var scroll: float = g.scroll
	for i in range(sparks.size() - 1, -1, -1):
		var s: Dictionary = sparks[i]
		var wet := float(s.wet)
		s.life -= dt * (1.0 + wet * 1.4)
		# Cooling: radiates fast while white-hot, slower once dull red.
		s.temp = float(s.temp) - dt * (1.1 + wet * 2.2) * (0.5 + float(s.temp))
		if s.life <= 0.0 or s.temp <= 0.02:
			if rng.randf() < 0.35:
				stack.road_buffer.dot(s.p, rng.randf_range(0.8, 1.8), Color(0.10, 0.09, 0.08, 0.35), scroll)
			sparks.remove_at(i)
			continue
		var v: Vector2 = s.v
		# Sliding friction on the asphalt, plus the road carrying it away.
		v *= exp(-dt * 2.6)
		s.p += v * dt + Vector2(0.0, travel)
		if s.p.x < rail_l or s.p.x > rail_r:
			s.p.x = clampf(s.p.x, rail_l, rail_r)
			v.x = -v.x * 0.45
			v.y *= 0.7
		s.v = v


func _spark_color(temp: float) -> Color:
	# Black-body-ish ramp: white-yellow -> orange -> dark red.
	if temp > 0.7:
		return Color(1.0, 0.95, 0.70).lerp(Color(1.0, 1.0, 0.95), (temp - 0.7) / 0.3)
	if temp > 0.35:
		return Color(1.0, 0.55, 0.15).lerp(Color(1.0, 0.95, 0.70), (temp - 0.35) / 0.35)
	return Color(0.45, 0.06, 0.02).lerp(Color(1.0, 0.55, 0.15), temp / 0.35)


func paint_sparks(ci: CanvasItem) -> void:
	for s in sparks:
		var t := float(s.temp)
		var c := _spark_color(t)
		var e := clampf(t * 1.4, 0.0, 1.0)
		var v: Vector2 = s.v
		var tail: Vector2 = v * 0.022
		ci.draw_line(s.p - tail, s.p, Color(c.r * e, c.g * e, c.b * e, 1.0), 1.6 + t * 1.2, true)


func paint_spark_bloom(ci: CanvasItem) -> void:
	for s in sparks:
		var t := float(s.temp)
		if t < 0.45:
			continue
		var c := _spark_color(t)
		ci.draw_circle(s.p, 3.0 + t * 3.0, Color(c.r * t, c.g * t, c.b * t, 1.0))


# --- tyre marks -------------------------------------------------------------

func _wheel_pos(i: int) -> Vector2:
	var g = game
	var sprite: Dictionary = g._race_sprite(g._player_art)
	var box := CarLamps.draw_box(sprite, g.car_w, g.car_h)
	var spec: Dictionary = CarModel3D.SPECS.get(g.player_silhouette, CarModel3D.SPECS.sedan)
	var axle := float(spec.get("wb", 0.6)) * 0.47
	var track := 0.443 if not sprite.is_empty() else 0.475
	var local := Vector2((-track if i % 2 == 0 else track) * box.x,
		(-axle if i < 2 else axle) * box.y).rotated(g.player_visual_rotation())
	return g.player_visual_position() + local


func _update_marks(dt: float) -> void:
	var g = game
	if not g.running or g.crashed or g.demo:
		_have_prev = false
		_prev_slips = [0.0, 0.0, 0.0, 0.0]
		return
	var scroll: float = g.scroll
	var travel := scroll - _prev_scroll
	if travel < 0.0 or travel > 500.0:
		_have_prev = false
		_prev_slips = [0.0, 0.0, 0.0, 0.0]
	var wet: float = g.wetness
	if g.puddle_depth > 0.2:
		_wet_feet = 1.6
	_wet_feet = maxf(0.0, _wet_feet - dt)
	var braking: bool = g.braking and not g.overheated and g.speed > 130.0
	# Load rises briefly at pedal application, then the tyres roll again.
	# Holding the brake never continually renews this envelope.
	var brake_slip: float = g.brake_response.mark_level if braking else 0.0
	# Ordinary acceleration and lane changes do not imply locked tyres.
	var sprite: Dictionary = g._race_sprite(g._player_art)
	var box := CarLamps.draw_box(sprite, g.car_w, g.car_h)
	var wheel_spec: Dictionary = CarModel3D.SPECS.get(g.player_silhouette, CarModel3D.SPECS.sedan)
	# Allow for the feathered rubber edges: the opaque centre should read as
	# a car tyre, not a thin line. Broad off-road/sport tyres leave more rubber.
	var tyre_width := box.x * clampf(float(wheel_spec.get("ww", 0.225)) / float(wheel_spec.get("W", 1.8)) * 1.45, 0.16, 0.21)
	if _have_prev and travel > 0.5:
		for i in range(4):
			var rear := i >= 2
			var slip_amt := brake_slip * (0.65 if rear else 1.0)
			var a: Vector2 = _prev_wheels[i] + Vector2(0.0, travel)
			var b := _wheel_pos(i)
			var previous := float(_prev_slips[i])
			if maxf(slip_amt, previous) > 0.015:
				if wet > 0.35:
					# Locked rubber still leaves a dark trace on a wet surface;
					# pale water-only ribbons vanished under wet reflections.
					var opacity := lerpf(0.76, 0.50, wet)
					stack.road_buffer.ribbon(a, b, tyre_width,
						Color(0.025, 0.030, 0.038, opacity * previous), _tread_tex, scroll,
						Color(0.025, 0.030, 0.038, opacity * slip_amt))
				else:
					stack.road_buffer.ribbon(a, b, tyre_width,
						Color(0.022, 0.020, 0.019, 0.76 * previous), _tread_tex, scroll,
						Color(0.022, 0.020, 0.019, 0.76 * slip_amt))
			elif _wet_feet > 0.0 and wet < 0.6:
				# Wet footprints after a puddle, fading as the tyres dry.
				stack.road_buffer.line(a, b, tyre_width * 0.9, Color(0.05, 0.07, 0.09, 0.22 * (_wet_feet / 1.6)), scroll)
			_prev_slips[i] = slip_amt
	for i in range(4):
		if _prev_wheels.size() < 4:
			_prev_wheels.append(Vector2.ZERO)
		_prev_wheels[i] = _wheel_pos(i)
	_prev_scroll = scroll
	_have_prev = true


func _update_smoke(dt: float) -> void:
	var clock: float = game.t
	var scroll: float = game.scroll
	# Use the simulation clock and actual road travel: pause freezes the cloud,
	# slow motion slows its evolution, and rewinding cannot leave future smoke.
	if game.rewinding or (_smoke_time >= 0.0 and (clock < _smoke_time or scroll < _smoke_scroll - 0.5)):
		smoke.clear()
		_smoke_credit = [0.0, 0.0, 0.0, 0.0]
		_smoke_level = 0.0
	var elapsed := clampf(clock - _smoke_time, 0.0, 0.1) if _smoke_time >= 0.0 else minf(dt, 0.05)
	if game.paused or game.rewinding:
		elapsed = 0.0
	var speed := float(game.speed)
	var deceleration := 0.0
	if elapsed > 0.0 and _smoke_time >= 0.0:
		deceleration = maxf(0.0, _smoke_speed - speed) / elapsed
	_smoke_time = clock
	_smoke_scroll = scroll
	if elapsed > 0.0:
		_smoke_speed = speed
		_smoke_clock += elapsed
	smoke_renderer.update_obstacles()
	if elapsed > 0.0:
		_advance_smoke(elapsed, scroll)
	_emit_brake_smoke(elapsed, speed, deceleration)
	for m: Dictionary in smoke:
		m.p = Vector2(m.road_p) + Vector2(0.0, scroll)
	smoke_renderer.sync(smoke, _smoke_clock)


static func brake_smoke_density(wet: float, rain: float, puddle: float) -> float:
	# Damp asphalt still gives feedback after rain, while falling rain and
	# standing water cool the tyres. Only the visual density changes.
	var density := lerpf(0.20, 1.0, 1.0 - smoothstep(0.10, 0.30, wet))
	return density * (1.0 - smoothstep(0.02, 0.12, rain)) \
		* (1.0 - smoothstep(0.02, 0.15, puddle))


func _emit_brake_smoke(elapsed: float, speed: float, deceleration: float) -> void:
	var density := brake_smoke_density(float(game.wetness), float(game.rain_amount), float(game.puddle_depth))
	var active: bool = game.running and not game.demo and not game.crashed and not game.paused \
		and not game.rewinding and game.braking and not game.overheated and density > 0.0
	if not active:
		# Rolling tyres stop smoking at once. Stagger the four tyres so the
		# next plume does not start as rows of paired, identical puffs.
		_smoke_level = 0.0
		_smoke_credit = [0.35, 0.05, 0.20, 0.65]
		return
	if elapsed <= 0.0:
		return
	# Smoke follows the rubber actually shed: the initial bite, then the hard
	# deceleration that follows it, with a short tail while the tyres stay hot.
	var target := maxf(float(game.brake_response.mark_level), smoothstep(700.0, 3200.0, deceleration))
	target *= smoothstep(220.0, 520.0, speed)
	_smoke_level = maxf(target, _smoke_level * exp(-elapsed / SMOKE_TAIL))
	if _smoke_level < 0.12:
		return
	var capacity := int(params.get("smoke_particles", 170))
	# Fewer, larger particles on lower presets keep the same cloud volume.
	var budget := float(capacity) / 400.0
	var room := 1.0 - pow(float(smoke.size()) / float(capacity), 4.0)
	for wheel in range(4):
		_smoke_credit[wheel] += elapsed * SMOKE_RATE * budget * _smoke_level * room * (1.0 if wheel < 2 else 0.8)
		while float(_smoke_credit[wheel]) >= 1.0:
			_smoke_credit[wheel] -= 1.0
			if smoke.size() < capacity:
				_emit_smoke(wheel, _smoke_level, budget, density)


func _emit_smoke(wheel: int, level: float, budget: float, density: float) -> void:
	var position := _wheel_pos(wheel) + Vector2(_smoke_rng.randf_range(-3.0, 3.0), _smoke_rng.randf_range(-5.0, 5.0))
	var side := -1.0 if wheel % 2 == 0 else 1.0
	var grow := pow(1.0 / budget, 0.35)
	var size: float = float(game.car_w) * 0.14 * grow
	smoke.append({"road_p": position - Vector2(0.0, game.scroll), "p": position,
		# Sliding rubber is dragged forward by the tyre and thrown outward.
		"v": Vector2(side * _smoke_rng.randf_range(40.0, 150.0), -float(game.speed) * _smoke_rng.randf_range(0.42, 0.62)),
		"age": 0.0, "max": _smoke_rng.randf_range(SMOKE_LIFE.x, SMOKE_LIFE.y),
		"size": size, "grow": float(game.car_w) * _smoke_rng.randf_range(0.85, 1.35) * grow,
		"mass": lerpf(2.2, 3.2, level) * (1.0 if wheel < 2 else 0.85) * density,
		"r": size, "d": 0.0, "youth": 1.0, "h": 0.0, "kick": Vector2.ZERO,
		"seed": _smoke_rng.randf(), "spin": _smoke_rng.randf_range(-0.3, 0.3), "rot": _smoke_rng.randf() * TAU,
		"wheel": wheel})


func _advance_smoke(elapsed: float, scroll: float) -> void:
	var bodies: Array = smoke_renderer.obstacles
	var wind_velocity := Vector2(float(game.wind) * 15.0, 0.0)
	var follow := 1.0 - exp(-elapsed * SMOKE_FOLLOW)
	var contacts: Array = []
	for i in range(smoke.size() - 1, -1, -1):
		var m: Dictionary = smoke[i]
		var age := float(m.age) + elapsed
		var life := float(m.max)
		if age >= life:
			smoke.remove_at(i)
			continue
		m.age = age
		var radius := float(m.size) + float(m.grow) * (1.0 - exp(-age / 1.3)) + age * 3.0
		var road_p: Vector2 = m.road_p
		var p := road_p + Vector2(0.0, scroll)
		var v: Vector2 = m.v
		var kick: Vector2 = m.get("kick", Vector2.ZERO)
		var h := float(m.get("h", 0.0))
		var above := h >= SMOKE_ROOF
		var air := wind_velocity + _swirl(road_p, _smoke_clock, float(m.seed)) * (0.5 + minf(age, 2.0) * 0.45)
		# Air displaced by the bodies, superposed over the ambient flow.
		var flow := Vector2.ZERO
		var contact := 0.0
		var lift := 0.0
		var on_roof := false
		var pad := 4.0 + radius * 0.08
		var side_pick := 1.0 if float(m.seed) >= 0.5 else -1.0
		contacts.clear()
		for body: Dictionary in bodies:
			var half: Vector2 = body.half
			var offset := p - Vector2(body.p)
			if absf(offset.x) > half.x * 4.5 + radius * 0.5 or offset.y > half.y * 6.0 \
					or offset.y < -half.y - half.x * 4.0 - radius * 0.5:
				continue
			var angle := float(body.angle)
			var local := offset.rotated(-angle)
			var body_v: Vector2 = body.v
			var body_speed := float(body.speed)
			var nearest := local.clamp(-half, half)
			var delta := local - nearest
			var distance := delta.length()
			var normal: Vector2
			if distance > 0.0001:
				normal = delta / distance
			else:
				var gap := half - local.abs()
				normal = Vector2(signf(local.x) if local.x != 0.0 else 1.0, 0.0) if gap.x < gap.y \
					else Vector2(0.0, signf(local.y) if local.y != 0.0 else 1.0)
				distance = -minf(gap.x, gap.y)
			var reach := half.x * 1.1 + radius * 0.15
			var near := exp(-maxf(distance, 0.0) / reach)
			if above:
				if distance < pad + 4.0:
					# Smoke riding over the roof: only a thin boundary layer
					# drags it along.
					on_roof = true
					flow += body_v * 0.2 * near
					contact = maxf(contact, 0.5 * near)
			else:
				# In the body frame the air streams backwards at the body's speed.
				# Against the nose and front corners its inflow is turned along
				# the surface, spilling round the side the smoke is already on.
				var inflow := maxf(0.0, normal.y * -body_speed)
				if inflow > 0.0:
					var tangent := Vector2(-normal.y, normal.x)
					var lean := signf(local.x) if absf(local.x) > 1.5 else side_pick
					if tangent.dot(Vector2(lean * 0.6, 1.0)) < 0.0:
						tangent = -tangent
					# Near the centre line it rides up the bonnet and windscreen
					# instead; off-centre smoke trapped at the nose goes over too,
					# more slowly, so no puff is ever bulldozed ahead of a car.
					var centre := 0.0
					if normal.y < -0.5 and distance > -3.0:
						centre = 1.0 - smoothstep(0.3, 0.8, absf(local.x) / half.x)
						var climb := 1.0 - smoothstep(pad, pad + half.x * 0.9 + radius * 0.15, distance)
						lift = maxf(lift, climb * lerpf(0.35, 1.0, centre))
					flow += ((normal * 0.7 + tangent * 1.3 * (1.0 - 0.8 * centre)) * inflow * near).rotated(angle)
					contact = maxf(contact, near)
				else:
					# Flanks: a thin boundary layer, not a conveyor belt.
					flow += body_v * 0.12 * near * (1.0 - absf(normal.y))
				if distance < pad:
					contacts.append([normal.rotated(angle), distance, body_v])
			# Wake: dragged along close behind the bumper and pulled in by its
			# low pressure, then spreading sideways and slowing down, so the
			# plume opens up instead of following the car as a clump.
			if local.y > half.y:
				var behind := local.y - half.y
				var spread := half.x * (1.1 + behind / (half.y * 2.0)) + radius * 0.3
				var lateral := local.x / spread
				var w := exp(-behind / (half.y * 1.6)) * exp(-lateral * lateral)
				var close := exp(-behind / (half.y * 0.6))
				var side := signf(local.x)
				var wake := Vector2(side * body_speed * (0.10 * w * (1.0 - close) - 0.10 * close * minf(absf(lateral), 1.0)),
					-body_speed * 0.5 * w)
				flow += wake.rotated(angle)
				contact = maxf(contact, w * 0.6)
		if lift > h:
			h = lift
		elif on_roof:
			h = maxf(h, SMOKE_ROOF + 0.1)
		elif lift <= 0.0:
			h = maxf(0.0, h - elapsed * 2.5)
		# Smoke is nearly weightless: the body-driven part of its motion
		# follows the displaced air quickly and dies out once a car has
		# passed, while the ambient part keeps its slow, lazy drift.
		var base := v - kick
		base += (air - base) * follow
		kick += (flow - kick) * (1.0 - exp(-elapsed * (SMOKE_BODY_FOLLOW + SMOKE_CONTACT_FOLLOW * contact)))
		v = base + kick
		if h < SMOKE_ROOF:
			for hit: Array in contacts:
				var world_normal: Vector2 = hit[0]
				p += world_normal * (pad - float(hit[1]))
				var inward := (v - Vector2(hit[2])).dot(world_normal)
				if inward < 0.0:
					v -= world_normal * inward
					kick -= world_normal * inward
		p += v * elapsed
		m.road_p = p - Vector2(0.0, scroll)
		m.v = v
		m.kick = kick
		m.h = h
		m.r = radius
		m.rot = float(m.rot) + float(m.spin) * elapsed
		var progress := age / life
		var fade := smoothstep(0.0, 0.06, age) * (1.0 - smoothstep(0.35, 1.0, progress))
		m.d = float(m.mass) * fade * pow(float(m.size) / radius, 1.0)
		m.youth = exp(-age / 0.9)

# Divergence-free swirl from the curl of a slowly drifting stream function,
# so the cloud rolls and folds without gaining or losing area.
func _swirl(p: Vector2, clock: float, seed: float) -> Vector2:
	var phase := seed * 2.3
	var a := p.x * 0.013 + clock * 0.6 + phase
	var b := p.y * 0.011 - clock * 0.45
	var c := p.x * 0.031 - p.y * 0.009 - clock * 1.1
	var d := p.y * 0.027 + clock * 0.8 + phase
	var dx := 0.013 * cos(a) * cos(b) + 0.45 * 0.031 * cos(c) * cos(d)
	var dy := -0.011 * sin(a) * sin(b) + 0.45 * (-0.009 * cos(c) * cos(d) - 0.027 * sin(c) * sin(d))
	return Vector2(dy, -dx) * 2400.0
