class_name Art
extends RefCounted

# Procedural art helpers. Everything is drawn from primitives, no image assets.

static var _cache: Dictionary = {}

# Overhead props (lamp arms, gantries) are drawn in two passes: the ground
# shadow under the cars, the structure itself above them.
const PART_ALL := 0
const PART_SHADOW := 1
const PART_BODY := 2

# Sun (or moon) for cast shadows, set by the game every frame: the ground
# offset of a point one unit above the road, and the shadow strength 0..1.
static var sun := Vector2(0.34, 0.52)
static var sun_alpha := 1.0
static var sun_softness := 0.0


static func sun_offset(height: float) -> Vector2:
	return sun * height


# Ground shadow of a thin vertical post of the given height.
static func post_shadow(ci: CanvasItem, base: Vector2, height: float, width: float, strength := 0.22) -> void:
	shadow_line(ci, base, base + sun_offset(height), width, strength)


static func shadow_line(ci: CanvasItem, from: Vector2, to: Vector2, width: float, strength: float) -> void:
	if sun_alpha <= 0.01:
		return
	var alpha := strength * sun_alpha
	ci.draw_line(from, to, Color(0.01, 0.025, 0.045, alpha * 0.34), width + 2.0 + sun_softness * 5.0, true)
	ci.draw_line(from, to, Color(0.01, 0.025, 0.045, alpha * 0.68), maxf(1.0, width - sun_softness * 1.4), true)


# Ground shadow of a flat shape held at the given height above the road.
static func lifted_shadow(ci: CanvasItem, poly: PackedVector2Array, height: float, strength := 0.22) -> void:
	if sun_alpha <= 0.01:
		return
	var off := sun * height
	var moved := PackedVector2Array()
	moved.resize(poly.size())
	for i in range(poly.size()):
		moved[i] = poly[i] + off
	shadow_shape(ci, moved, strength, 1.0 + height * 0.08)


static func rect_shadow(ci: CanvasItem, rect: Rect2, height: float, strength := 0.22) -> void:
	lifted_shadow(ci, PackedVector2Array([
		rect.position, Vector2(rect.end.x, rect.position.y),
		rect.end, Vector2(rect.position.x, rect.end.y),
	]), height, strength)


# Feather a convex silhouette on the ground without a blur pass.
static func shadow_shape(ci: CanvasItem, points: PackedVector2Array, strength: float, softness: float) -> void:
	if sun_alpha <= 0.01:
		return
	var center := Vector2.ZERO
	for p: Vector2 in points:
		center += p
	center /= float(points.size())
	var feather := 1.0 + softness * (0.35 + sun_softness)
	var first_edge_normal := (points[1] - points[0]).orthogonal()
	var outward := -1.0 if first_edge_normal.dot(center - points[0]) > 0.0 else 1.0
	var outer := PackedVector2Array()
	for i in range(points.size()):
		var prev := points[posmod(i - 1, points.size())]
		var p := points[i]
		var next := points[(i + 1) % points.size()]
		var a := (p - prev).normalized().orthogonal() * outward
		var b := (next - p).normalized().orthogonal() * outward
		var miter := (a + b).normalized()
		outer.append(p + miter * (feather / maxf(0.3, miter.dot(a))))
	var color := Color(0.01, 0.025, 0.045, sun_alpha * strength)
	var clear := Color(color, 0.0)
	var colors := PackedColorArray([color, color, clear, clear])
	ci.draw_colored_polygon(points, color)
	for i in range(points.size()):
		var next := (i + 1) % points.size()
		ci.draw_polygon(PackedVector2Array([points[i], points[next], outer[next], outer[i]]), colors)


static func _sb(color: Color, radius: int, border_color: Color, border_w: int) -> StyleBoxFlat:
	var key := color.to_html(true) + "|" + str(radius) + "|" + border_color.to_html(true) + "|" + str(border_w)
	var hit: StyleBoxFlat = _cache.get(key)
	if hit != null:
		return hit
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.corner_radius_top_left = radius
	s.corner_radius_top_right = radius
	s.corner_radius_bottom_left = radius
	s.corner_radius_bottom_right = radius
	if border_w > 0:
		s.border_width_left = border_w
		s.border_width_right = border_w
		s.border_width_top = border_w
		s.border_width_bottom = border_w
		s.border_color = border_color
	s.anti_aliasing = true
	s.anti_aliasing_size = 0.7
	_cache[key] = s
	return s


static func rr(ci, rect: Rect2, color: Color, radius := 0.0, border_color := Color(0, 0, 0, 0), border_w := 0) -> void:
	if rect.size.x <= 0.5 or rect.size.y <= 0.5:
		return
	ci.draw_style_box(_sb(color, int(max(0.0, radius)), border_color, border_w), rect)


static func soft_shadow(ci, rect: Rect2, radius: float, strength := 0.22) -> void:
	var o := Vector2(rect.size.x * 0.05, rect.size.y * 0.035)
	rr(ci, Rect2(rect.position + o, rect.size), Color(0, 0, 0, strength * 0.45), radius)
	rr(ci, Rect2(rect.position + o * 0.6, rect.size * Vector2(0.98, 0.985)), Color(0, 0, 0, strength * 0.55), radius)


# Per-class wheel face. A top-down tyre only shows a narrow outer strip, so the
# classes differ in dish colour, spoke count, hub and brake caliper instead of
# pretending to show a full wheel.
static func _rim(ci, rim_x: float, wy: float, ww: float, wh: float,
		left: bool, kind: String, caliper: Color) -> void:
	var rw := ww * 0.30
	var rh := wh * 0.46
	var ry := wy + wh * 0.27
	var base := Color(0.50, 0.53, 0.57, 0.92)
	match kind:
		"steel":
			base = Color(0.34, 0.36, 0.39, 0.95)
		"mag":
			base = Color(0.58, 0.61, 0.65, 0.95)
		"offroad":
			base = Color(0.30, 0.32, 0.35, 0.96)
		"sport":
			base = Color(0.42, 0.44, 0.48, 0.96)
		"aero":
			base = Color(0.64, 0.67, 0.71, 0.94)
	rr(ci, Rect2(rim_x, ry, rw, rh), base, rw * 0.36)
	if caliper.a > 0.0:
		rr(ci, Rect2(rim_x + rw * 0.26, ry + rh * 0.10, rw * 0.48, rh * 0.20),
			caliper, rw * 0.16)
	var hub := Vector2(rim_x + rw * 0.50, ry + rh * 0.50)
	match kind:
		"steel":
			for k in [0.36, 0.64]:
				ci.draw_line(Vector2(rim_x + rw * 0.18, ry + rh * float(k)),
					Vector2(rim_x + rw * 0.82, ry + rh * float(k)),
					Color(0, 0, 0, 0.28), maxf(1.0, rw * 0.16))
			ci.draw_circle(hub, rw * 0.22, Color(0.60, 0.63, 0.67))
			ci.draw_circle(hub, rw * 0.09, Color(0.20, 0.21, 0.23))
		"offroad":
			for k in [0.30, 0.52, 0.74]:
				ci.draw_line(Vector2(rim_x + rw * 0.14, ry + rh * float(k)),
					Vector2(rim_x + rw * 0.86, ry + rh * float(k)),
					Color(0.62, 0.65, 0.69, 0.85), maxf(1.0, rw * 0.20))
			for i in range(6):
				var a := -PI * 0.5 + TAU * float(i) / 6.0
				ci.draw_circle(hub + Vector2(cos(a) * rw * 0.26, sin(a) * rh * 0.28),
					maxf(1.0, rw * 0.08), Color(0.74, 0.77, 0.81, 0.9))
			ci.draw_circle(hub, rw * 0.20, Color(0.16, 0.17, 0.19))
		"sport":
			for i in range(5):
				var k := 0.24 + float(i) * 0.13
				ci.draw_line(Vector2(rim_x + rw * 0.12, ry + rh * k),
					Vector2(rim_x + rw * 0.88, ry + rh * k),
					Color(0.86, 0.89, 0.93, 0.80), maxf(1.0, rw * 0.10))
			ci.draw_circle(hub, rw * 0.20, Color(0.12, 0.13, 0.15))
			ci.draw_circle(hub, rw * 0.08, Color(0.86, 0.89, 0.93))
		"aero":
			ci.draw_line(Vector2(rim_x + rw * 0.12, ry + rh * 0.50),
				Vector2(rim_x + rw * 0.88, ry + rh * 0.50),
				Color(0.10, 0.12, 0.14, 0.35), maxf(1.0, rw * 0.10))
			ci.draw_circle(hub, rw * 0.22, Color(0.84, 0.87, 0.91))
			ci.draw_circle(hub, rw * 0.09, Color(0.22, 0.24, 0.27))
		_:
			for k in range(4):
				var vy := ry + rh * (0.26 + float(k) * 0.16)
				ci.draw_line(Vector2(rim_x + rw * 0.12, vy), Vector2(rim_x + rw * 0.88, vy),
					Color(0, 0, 0, 0.22), maxf(1.0, rw * 0.16))
			ci.draw_circle(hub, rw * 0.24, Color(0.15, 0.16, 0.18))
			ci.draw_circle(hub, rw * 0.10, Color(0.82, 0.85, 0.89))
	var ox: float = (rim_x + rw * 0.04) if left else (rim_x + rw * 0.84)
	ci.draw_line(Vector2(ox, ry + rh * 0.10), Vector2(ox, ry + rh * 0.90),
		Color(1, 1, 1, 0.26), maxf(1.0, ww * 0.016))


# --- cars -------------------------------------------------------------------

static func traffic(ci, center: Vector2, w: float, h: float, kind: int, body: Color, opts := {}) -> void:
	match kind:
		2:
			truck(ci, center, w, h, body, opts.get("trailer", Color(0.78, 0.79, 0.79)), opts)
		3:
			van(ci, center, w, h, body, opts)
		4:
			bus(ci, center, w, h, body, opts)
		6:
			pickup(ci, center, w, h, body, opts)
		_:
			car(ci, center, w, h, body, opts)


# --- car styles -------------------------------------------------------------
#
# The roster keeps the clean 0.4 body the garage was built around. Each class
# only nudges it: a little longer, a little wider, the cabin moved forward or
# back, plus the details that fit its character. No tapered "silhouette"
# experiments: the paint, glass and lights stay exactly where they belong.
static var _styles: Dictionary = {}


static func car_style(name: String) -> Dictionary:
	if _styles.is_empty():
		_styles = {
			# City hatch: compact, cabin forward, no spoiler drama.
			"hatch": {
				"len": 0.94, "wid": 0.99, "cabin": -0.020, "roof": 0.020,
				"scoop": false, "vents": false, "splitter": false, "diffuser": false,
				"exhaust": 1, "dark_roof": false, "stripe_w": 0.058, "hl": "bar",
				"rim": "steel", "doors": 2,
			},
			# Box van: tall glasshouse, wide headlights, sliding-door look.
			"van": {
				"len": 1.00, "wid": 0.985, "cabin": 0.040, "roof": 0.055,
				"scoop": false, "vents": false, "splitter": false, "diffuser": false,
				"exhaust": 1, "dark_roof": false, "stripe_w": 0.060, "hl": "wide",
				"van": true, "rim": "steel", "doors": 1,
			},
			# Three-box GT: the baseline every other car is measured against.
			"sedan": {
				"len": 1.00, "wid": 1.00, "cabin": 0.000, "roof": 0.000,
				"scoop": false, "vents": false, "splitter": false, "diffuser": false,
				"exhaust": 2, "dark_roof": false, "stripe_w": 0.055, "hl": "slim",
				"rim": "alloy", "doors": 2,
			},
			# Off-roader: rails, roof rack, spare wheel, bull bar, round lights.
			"offroad": {
				"len": 0.97, "wid": 1.02, "cabin": 0.010, "roof": 0.035,
				"scoop": false, "vents": false, "splitter": false, "diffuser": false,
				"exhaust": 1, "dark_roof": false, "stripe_w": 0.055, "hl": "round",
				"rails": true, "rack": true, "spare": true, "nudge": true, "tire": 1.12,
				"rim": "offroad", "caliper": "#c26a22", "doors": 2,
			},
			# Muscle: wider body, cabin set back, hood scoop, round lamps.
			"muscle": {
				"len": 1.02, "wid": 1.05, "cabin": 0.025, "roof": -0.020,
				"scoop": true, "vents": false, "splitter": false, "diffuser": false,
				"exhaust": 2, "dark_roof": true, "stripe_w": 0.070, "hl": "round",
				"tl": "round", "tire": 1.06, "rim": "mag", "caliper": "#bf3a22", "doors": 1,
			},
			# Pickup: open cargo bed behind the cab, chunky tyres.
			"pickup": {
				"len": 1.045, "wid": 1.03, "cabin": 0.020, "roof": -0.025,
				"scoop": false, "vents": false, "splitter": false, "diffuser": false,
				"exhaust": 1, "dark_roof": false, "stripe_w": 0.055, "hl": "bar",
				"bed": true, "tire": 1.06, "rim": "steel", "doors": 1,
			},
			# Track coupe: forward cabin, vents, splitter and diffuser.
			"sport": {
				"len": 1.035, "wid": 1.035, "cabin": -0.025, "roof": -0.015,
				"scoop": false, "vents": true, "splitter": true, "diffuser": true,
				"exhaust": 2, "dark_roof": false, "stripe_w": 0.058, "hl": "led",
				"rim": "sport", "caliper": "#d8342a", "doors": 1,
			},
			# Electric: closed nose, full-width light strips, dark glass roof.
			"ev": {
				"len": 1.02, "wid": 1.02, "cabin": -0.015, "roof": 0.010,
				"scoop": false, "vents": true, "splitter": false, "diffuser": true,
				"exhaust": 0, "dark_roof": true, "stripe_w": 0.050, "hl": "strip",
				"tl": "bar", "ev": true, "tire": 0.98, "rim": "aero", "doors": 2,
			},
			# Hypercar: widest, longest, dark roof, aero all round, light bars.
			"hyper": {
				"len": 1.05, "wid": 1.065, "cabin": -0.010, "roof": -0.030,
				"scoop": false, "vents": true, "splitter": true, "diffuser": true,
				"exhaust": 2, "dark_roof": true, "stripe_w": 0.050, "hl": "led",
				"tl": "bar", "tire": 0.97, "rim": "sport", "caliper": "#e3b43c", "doors": 1,
			},
		}
	return _styles.get(name, _styles["sedan"])


static func car(ci, center: Vector2, w: float, h: float, body: Color, opts := {}) -> void:
	var is_player: bool = opts.get("player", false)
	var stripes: bool = opts.get("stripe", is_player)
	var wing: bool = opts.get("wing", is_player)
	var braking: bool = opts.get("brake", false)
	var roof_sign: bool = opts.get("roof_sign", false)
	var details: bool = opts.get("details", true)
	var with_glass: bool = opts.get("glass", true)
	var st: Dictionary = car_style(str(opts.get("silhouette", "sedan")))
	var rails: bool = bool(st.get("rails", opts.get("rails", false)))
	# Traffic passes exact=true: its box is the collision box, so the class
	# styling must not resize the car away from what the player can hit.
	var w_in := w
	var h_in := h
	if not bool(opts.get("exact", false)):
		w *= float(st.wid)
		h *= float(st.len)
	var r := Rect2(center.x - w * 0.5, center.y - h * 0.5, w, h)
	var dark := Color(0.075, 0.082, 0.09)
	# Dark paints need a stronger rim light, otherwise a black car turns into a
	# featureless blob against the garage backdrop.
	var edge := body.lightened(0.34) if body.v < 0.3 else body.darkened(0.38)
	var glass := Color(0.105, 0.145, 0.185)
	var cx := r.get_center().x
	# One place for every vertical landmark, so a moved cabin cannot tear the
	# bonnet, roof, side windows and boot apart.
	var cs := float(st.cabin)
	var wind_y := 0.235 + cs
	var wind_h := 0.135 + (0.030 if bool(st.get("van", false)) else 0.0)
	var roof_y := 0.385 + cs
	var roof_h := 0.245 + float(st.roof)
	var rear_y := roof_y + roof_h + 0.025
	var boot_y := rear_y + 0.130
	var tire := float(st.get("tire", 1.0))
	# Micro-detail is only worth its draw calls in the garage/QA sheet; at
	# gameplay size (~55 px wide) the same lines turn into noise. The stage
	# asks for them explicitly because its preview car is smaller than the
	# gameplay threshold yet sits front and centre.
	var fine: bool = details and (w > 140.0 or bool(opts.get("fine", false)))
	var rim_kind := str(st.get("rim", "alloy"))
	var caliper := Color(0, 0, 0, 0)
	var cal_str := str(st.get("caliper", ""))
	if cal_str != "":
		caliper = Color(cal_str)

	if details and bool(opts.get("ground_shadow", true)):
		soft_shadow(ci, r, w * 0.22, 0.30)

	# wheels (behind the body), each with a fender socket and a readable rim
	var heat: float = float(opts.get("heat", 0.0))
	var ww := w * 0.158 * tire
	var wh := h * 0.148
	for wy in [r.position.y + h * 0.145, r.position.y + h * 0.665]:
		for side in [-1.0, 1.0]:
			var left: bool = side < 0.0
			var wx: float = (r.position.x - ww * 0.34) if left else (r.end.x - ww * 0.66)
			var wc := Vector2(wx + ww * 0.5, wy + wh * 0.5)
			ci.draw_circle(wc, ww * 0.46, Color(0.02, 0.025, 0.03, 0.10))
			rr(ci, Rect2(wx, wy, ww, wh), Color(0.055, 0.060, 0.070), ww * 0.36)
			if details:
				for k in [0.22, 0.50, 0.78]:
					var ty: float = wy + wh * float(k)
					ci.draw_line(Vector2(wx + ww * 0.16, ty), Vector2(wx + ww * 0.84, ty),
						Color(1, 1, 1, 0.055), maxf(1.0, wh * 0.03))
				# per-class wheel face: dish, spokes, hub and optional caliper
				var rim_x: float = (wx + ww * 0.06) if left else (wx + ww * 0.66)
				_rim(ci, rim_x, wy, ww, wh, left, rim_kind, caliper)
			if heat <= 0.35 and details:
				ci.draw_circle(wc, ww * 0.18, Color(0.42, 0.44, 0.47, 0.5))

	# Glowing brake discs are drawn on top instead of inside the wheels, so a
	# cached car geometry never has to be rebuilt as the brakes heat up (O04).
	if heat > 0.35:
		wheel_heat(ci, center, w_in, h_in, heat, opts)

	# body
	rr(ci, r, body, w * 0.21, edge, max(2, int(w * 0.018)))

	# soft cylinder: a lighter centre band and the familiar left-hand light
	rr(ci, Rect2(r.position.x + w * 0.10, r.position.y + h * 0.025,
		w * 0.80, h * 0.950), body.lightened(0.045), w * 0.14)
	var hx := r.position.x + w * 0.06
	ci.draw_polygon(
		PackedVector2Array([
			Vector2(hx, r.position.y + h * 0.10),
			Vector2(hx + w * 0.11, r.position.y + h * 0.12),
			Vector2(hx + w * 0.11, r.end.y - h * 0.12),
			Vector2(hx, r.end.y - h * 0.10),
		]),
		PackedColorArray([Color(1, 1, 1, 0.10), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.06)])
	)

	if fine:
		# lower-body shading, so the paint sits on the road instead of floating
		rr(ci, Rect2(r.position.x + w * 0.035, r.end.y - h * 0.060,
			w * 0.930, h * 0.048), Color(0, 0, 0, 0.10), w * 0.07)

	# bonnet, centre crease and cowl line
	rr(ci, Rect2(r.position.x + w * 0.10, r.position.y + h * 0.045,
		w * 0.80, h * (wind_y - 0.075)), body.lightened(0.05), w * 0.12)
	ci.draw_line(Vector2(cx - w * 0.020, r.position.y + h * 0.060),
		Vector2(cx - w * 0.020, r.position.y + h * (wind_y - 0.020)),
		Color(1, 1, 1, 0.065), maxf(1.0, w * 0.006))
	ci.draw_line(Vector2(r.position.x + w * 0.070, r.position.y + h * wind_y),
		Vector2(r.end.x - w * 0.070, r.position.y + h * wind_y),
		Color(0, 0, 0, 0.18), maxf(1.0, h * 0.004))

	if bool(st.scoop):
		rr(ci, Rect2(cx - w * 0.10, r.position.y + h * (wind_y - 0.105),
			w * 0.20, h * 0.045), dark, w * 0.03, Color(0, 0, 0, 0.4), 1)
	if bool(st.vents):
		for side in [-1.0, 1.0]:
			for i in range(2):
				rr(ci, Rect2(cx + float(side) * w * 0.115 - w * 0.045,
					r.position.y + h * (wind_y - 0.088 + float(i) * 0.024),
					w * 0.090, h * 0.011), dark, w * 0.005)

	if with_glass:
		# windshield: glass gradient, dark at the cowl, sky at the roof
		rr(ci, Rect2(r.position.x + w * 0.13, r.position.y + h * wind_y,
			w * 0.74, h * wind_h), glass, w * 0.07, Color(0.3, 0.35, 0.4, 0.5), 1)
		rr(ci, Rect2(r.position.x + w * 0.16, r.position.y + h * (wind_y + 0.014),
			w * 0.68, h * 0.030), Color(0.55, 0.64, 0.72, 0.38), w * 0.02)
		rr(ci, Rect2(r.position.x + w * 0.16, r.position.y + h * (wind_y + wind_h - 0.034),
			w * 0.68, h * 0.022), Color(0.02, 0.03, 0.04, 0.22), w * 0.02)

	# roof panel
	var roof_col := body.darkened(0.26) if bool(st.dark_roof) else body.darkened(0.10)
	rr(ci, Rect2(r.position.x + w * 0.11, r.position.y + h * roof_y,
		w * 0.78, h * roof_h), roof_col, w * 0.08)
	rr(ci, Rect2(r.position.x + w * 0.20, r.position.y + h * (roof_y + 0.020),
		w * 0.60, h * 0.018), Color(1, 1, 1, 0.07), w * 0.01)

	var van_box := bool(st.get("van", false))
	var cargo := bool(st.get("bed", false))
	if bool(st.get("ev", false)):
		# glass roof: cooler tint with a diagonal reflection sweep
		rr(ci, Rect2(r.position.x + w * 0.14, r.position.y + h * (roof_y + 0.010),
			w * 0.72, h * (roof_h - 0.020)), Color(0.10, 0.16, 0.20, 0.38), w * 0.05)
		ci.draw_line(Vector2(r.position.x + w * 0.15, r.position.y + h * (roof_y + roof_h * 0.42)),
			Vector2(r.position.x + w * 0.30, r.position.y + h * (roof_y + 0.015)),
			Color(1, 1, 1, 0.12), maxf(1.0, w * 0.008))

	if fine:
		if van_box:
			# roof vent, a familiar box-van detail: dark housing with two ribs
			rr(ci, Rect2(cx - w * 0.055, r.position.y + h * (roof_y + 0.055),
				w * 0.110, h * 0.040), Color(0.14, 0.15, 0.17, 0.72), w * 0.012)
			for k in [0.30, 0.60]:
				ci.draw_line(Vector2(cx - w * 0.045, r.position.y + h * (roof_y + 0.055 + 0.040 * float(k))),
					Vector2(cx + w * 0.045, r.position.y + h * (roof_y + 0.055 + 0.040 * float(k))),
					Color(0, 0, 0, 0.18), maxf(1.0, h * 0.002))
		elif not bool(st.get("spare", false)):
			# shark-fin aerial: a slim rounded pod on the centreline, so it
			# reads as a fin instead of an arrow lying on the roof
			var fin_y := r.position.y + h * (roof_y + roof_h - 0.060)
			rr(ci, Rect2(cx - w * 0.024, fin_y, w * 0.048, h * 0.060),
				Color(0.11, 0.12, 0.14, 0.90), w * 0.018)
			ci.draw_line(Vector2(cx - w * 0.019, fin_y + h * 0.012),
				Vector2(cx - w * 0.019, fin_y + h * 0.048),
				Color(1, 1, 1, 0.13), maxf(1.0, h * 0.002))

	if rails:
		# roof rails make an ordinary body read as a crossover / SUV
		rr(ci, Rect2(r.position.x + w * 0.155, r.position.y + h * (roof_y + 0.020),
			w * 0.042, h * (roof_h - 0.040)), dark, w * 0.02)
		rr(ci, Rect2(r.end.x - w * 0.197, r.position.y + h * (roof_y + 0.020),
			w * 0.042, h * (roof_h - 0.040)), dark, w * 0.02)
		if bool(st.get("rack", false)):
			for i in range(3):
				var ry := roof_y + 0.055 + float(i) * 0.070
				rr(ci, Rect2(r.position.x + w * 0.17, r.position.y + h * ry,
					w * 0.66, h * 0.011), Color(0.06, 0.065, 0.075), 1)
	if bool(st.get("spare", false)):
		# roof-mounted spare wheel: dark tyre, alloy disc, cross lugs
		var rs := w * 0.058
		var sp := Vector2(cx, r.position.y + h * (roof_y + roof_h * 0.52))
		rr(ci, Rect2(sp.x - rs, sp.y - rs, rs * 2.0, rs * 2.0), Color(0.10, 0.11, 0.13), rs)
		rr(ci, Rect2(sp.x - rs * 0.44, sp.y - rs * 0.44, rs * 0.88, rs * 0.88),
			Color(0.52, 0.55, 0.59), rs * 0.30)
		ci.draw_line(Vector2(sp.x, sp.y - rs * 0.06), Vector2(sp.x, sp.y + rs * 0.06),
			Color(0.05, 0.05, 0.06), maxf(1.0, w * 0.004))
		ci.draw_line(Vector2(sp.x - rs * 0.06, sp.y), Vector2(sp.x + rs * 0.06, sp.y),
			Color(0.05, 0.05, 0.06), maxf(1.0, w * 0.004))
	if roof_sign:
		# taxi-style roof sign
		rr(ci, Rect2(r.position.x + w * 0.335, r.position.y + h * (roof_y + 0.067),
			w * 0.33, h * 0.088), Color(0.96, 0.84, 0.34), w * 0.03, Color(0.22, 0.19, 0.12, 0.65), 1)
		rr(ci, Rect2(r.position.x + w * 0.355, r.position.y + h * (roof_y + 0.083),
			w * 0.29, h * 0.032), Color(0.20, 0.18, 0.13, 0.55), w * 0.01)

	# side windows (with a thin chrome edge, so they read as glass, not holes);
	# the van gets a taller glasshouse and a sliding-door seam.
	var sw_y := r.position.y + h * (roof_y + 0.015)
	var sw_h := h * ((roof_h - 0.050) + (0.035 if van_box else 0.0))
	var sw_w := w * (0.088 if van_box else 0.075)
	var sw_left := r.position.x + w * (0.040 if van_box else 0.045)
	var sw_right := r.end.x - sw_w - w * 0.045
	var chrome := Color(0.55, 0.62, 0.70, 0.45)
	rr(ci, Rect2(sw_left, sw_y, sw_w, sw_h), glass, w * 0.03, chrome, 1)
	rr(ci, Rect2(sw_right, sw_y, sw_w, sw_h), glass, w * 0.03, chrome, 1)
	for wx0 in [sw_left, sw_right]:
		ci.draw_line(Vector2(wx0 + sw_w * 0.20, sw_y + sw_h * 0.12),
			Vector2(wx0 + sw_w * 0.20, sw_y + sw_h * 0.88),
			Color(1, 1, 1, 0.10), maxf(1.0, w * 0.004))
	if van_box:
		ci.draw_line(Vector2(sw_right + sw_w * 0.5, sw_y + sw_h * 0.12),
			Vector2(sw_right + sw_w * 0.5, sw_y + sw_h * 0.88),
			Color(0.90, 0.93, 0.96, 0.40), maxf(1.0, w * 0.006))

	if fine:
		# chrome window sills and door handles on the body edge
		var sill_y := sw_y + sw_h + h * 0.006
		for side in [-1.0, 1.0]:
			var sill_x: float = (r.position.x + w * 0.035) if side < 0.0 else (r.end.x - w * 0.145)
			rr(ci, Rect2(sill_x, sill_y, w * 0.110, h * 0.006),
				Color(0.78, 0.82, 0.86, 0.30), w * 0.003)
		var doors := int(st.get("doors", 2))
		for side in [-1.0, 1.0]:
			var hx0: float = (r.position.x + w * 0.020) if side < 0.0 else (r.end.x - w * 0.037)
			for d in range(doors):
				var hy := sw_y + sw_h + h * (0.024 + 0.042 * float(d))
				rr(ci, Rect2(hx0, hy, w * 0.017, h * 0.024),
					Color(0.11, 0.12, 0.14, 0.92), w * 0.006)
				ci.draw_line(Vector2(hx0, hy - h * 0.003), Vector2(hx0 + w * 0.017, hy - h * 0.003),
					Color(1, 1, 1, 0.14), maxf(1.0, h * 0.002))
		# fuel filler, or an EV charge port on the front fender
		if bool(st.get("ev", false)):
			rr(ci, Rect2(r.position.x + w * 0.028, r.position.y + h * (wind_y + 0.045),
				w * 0.020, h * 0.020), body.darkened(0.25), w * 0.006,
				Color(0.55, 0.85, 0.95, 0.55), 1)
		elif not cargo:
			var cap := Vector2(r.position.x + w * 0.030, r.position.y + h * (boot_y - 0.050))
			ci.draw_circle(cap, w * 0.018, body.darkened(0.20))
			ci.draw_circle(cap, w * 0.009, body.darkened(0.34))

	# mirrors
	var my := r.position.y + h * (wind_y + 0.100)
	rr(ci, Rect2(r.position.x - w * 0.045, my, w * 0.075, h * 0.032), dark, w * 0.02)
	rr(ci, Rect2(r.end.x - w * 0.030, my, w * 0.075, h * 0.032), dark, w * 0.02)
	if fine:
		rr(ci, Rect2(r.position.x - w * 0.040, my + h * 0.009, w * 0.030, h * 0.013),
			Color(0.55, 0.66, 0.76, 0.45), w * 0.004)
		rr(ci, Rect2(r.end.x + w * 0.010, my + h * 0.009, w * 0.030, h * 0.013),
			Color(0.55, 0.66, 0.76, 0.45), w * 0.004)

	if with_glass and not cargo:
		# rear window
		rr(ci, Rect2(r.position.x + w * 0.145, r.position.y + h * rear_y,
			w * 0.71, h * 0.100), glass, w * 0.06, Color(0.3, 0.35, 0.4, 0.5), 1)
		rr(ci, Rect2(r.position.x + w * 0.170, r.position.y + h * (rear_y + 0.012),
			w * 0.66, h * 0.022), Color(0.48, 0.57, 0.66, 0.26), w * 0.01)

	if cargo:
		# open cargo bed: dark floor, nearest-wall highlight, ribs and tailgate
		var btop := rear_y + 0.022
		rr(ci, Rect2(r.position.x + w * 0.075, r.position.y + h * btop,
			w * 0.85, h * (0.965 - btop)), body.darkened(0.30), w * 0.03)
		rr(ci, Rect2(r.position.x + w * 0.130, r.position.y + h * (btop + 0.014),
			w * 0.74, h * (0.950 - btop)), body.darkened(0.42), w * 0.02)
		for i in range(3):
			rr(ci, Rect2(r.position.x + w * (0.190 + float(i) * 0.210),
				r.position.y + h * (btop + 0.010), w * 0.020, h * (0.945 - btop)),
				Color(0, 0, 0, 0.12), 1)
		rr(ci, Rect2(r.position.x + w * 0.085, r.position.y + h * 0.948,
			w * 0.83, h * 0.012), body.lightened(0.12), w * 0.01)
		rr(ci, Rect2(r.position.x + w * 0.360, r.position.y + h * 0.946,
			w * 0.28, h * 0.013), dark, w * 0.01)
	elif with_glass:
		# boot lid shading
		rr(ci, Rect2(r.position.x + w * 0.11, r.position.y + h * boot_y,
			w * 0.78, h * 0.100), body.darkened(0.05), w * 0.06)

	# side skirts on the aero cars
	if bool(st.diffuser):
		rr(ci, Rect2(r.position.x + w * 0.012, r.position.y + h * (roof_y + 0.020),
			w * 0.020, h * (boot_y - roof_y)), Color(0, 0, 0, 0.18), w * 0.008)
		rr(ci, Rect2(r.end.x - w * 0.032, r.position.y + h * (roof_y + 0.020),
			w * 0.020, h * (boot_y - roof_y)), Color(0, 0, 0, 0.18), w * 0.008)

	if stripes:
		# racing stripes run bonnet -> roof -> boot
		var stc: Color = opts.get("stripe_color", Color(0.94, 0.93, 0.90, 0.92))
		var sw := w * float(st.stripe_w)
		for sx in [cx - w * 0.200, cx + w * 0.145]:
			rr(ci, Rect2(sx, r.position.y + h * 0.020, sw, h * (wind_y - 0.035)),
				stc, sw * 0.35)
			if roof_h > 0.12:
				rr(ci, Rect2(sx, r.position.y + h * (roof_y + 0.025), sw, h * (roof_h - 0.050)),
					stc, sw * 0.35)
			if not cargo:
				rr(ci, Rect2(sx, r.position.y + h * (boot_y + 0.012), sw, h * (0.940 - boot_y - 0.012)),
					stc, sw * 0.35)

	if wing:
		# Carbon wing: neutral, with only a hint of the body colour. Darkening
		# the paint itself turned warm cars into a brown plank stuck on the
		# boot.
		var carbon := Color(0.150, 0.158, 0.172).lerp(body, 0.16)
		rr(ci, Rect2(r.position.x + w * 0.03, r.position.y + h * 0.885, w * 0.94, h * 0.055),
			carbon, w * 0.03, Color(0, 0, 0, 0.42), 1)
		rr(ci, Rect2(r.position.x + w * 0.06, r.position.y + h * 0.895, w * 0.88, h * 0.018),
			Color(1, 1, 1, 0.13), w * 0.01)
		if fine:
			for sx in [r.position.x + w * 0.028, r.end.x - w * 0.048]:
				rr(ci, Rect2(float(sx), r.position.y + h * 0.878, w * 0.020, h * 0.070),
					carbon.darkened(0.35), w * 0.006, Color(0, 0, 0, 0.48), 1)
	else:
		if not cargo:
			rr(ci, Rect2(r.position.x + w * 0.09, r.position.y + h * 0.895, w * 0.82, h * 0.028),
				body.darkened(0.35), w * 0.02)

	# headlights: a different lamp per class, so the garage reads at a glance
	var lamp := Color(0.97, 0.95, 0.86)
	var hl_kind := str(st.get("hl", "bar"))
	match hl_kind:
		"round":
			for side in [-1.0, 1.0]:
				var hc := Vector2(cx + float(side) * w * 0.145, r.position.y + h * 0.038)
				if details:
					ci.draw_circle(hc, w * 0.072, Color(1.0, 0.93, 0.70, 0.13))
				ci.draw_circle(hc, w * 0.052, lamp)
				ci.draw_circle(hc, w * 0.024, Color(1.0, 1.0, 0.94))
		"led":
			if fine:
				rr(ci, Rect2(r.position.x + w * 0.025, r.position.y + h * 0.006, w * 0.200, h * 0.038),
					Color(1.0, 0.94, 0.76, 0.09), w * 0.02)
				rr(ci, Rect2(r.end.x - w * 0.225, r.position.y + h * 0.006, w * 0.200, h * 0.038),
					Color(1.0, 0.94, 0.76, 0.09), w * 0.02)
			rr(ci, Rect2(r.position.x + w * 0.040, r.position.y + h * 0.016, w * 0.170, h * 0.015), lamp, w * 0.01)
			rr(ci, Rect2(r.end.x - w * 0.210, r.position.y + h * 0.016, w * 0.170, h * 0.015), lamp, w * 0.01)
			rr(ci, Rect2(r.position.x + w * 0.230, r.position.y + h * 0.032, w * 0.060, h * 0.009),
				Color(0.95, 0.93, 0.85, 0.5), w * 0.004)
			rr(ci, Rect2(r.end.x - w * 0.290, r.position.y + h * 0.032, w * 0.060, h * 0.009),
				Color(0.95, 0.93, 0.85, 0.5), w * 0.004)
		"strip":
			# full-width EV light bar across the nose
			if fine:
				rr(ci, Rect2(r.position.x + w * 0.075, r.position.y + h * 0.006, w * 0.850, h * 0.046),
					Color(1.0, 0.94, 0.76, 0.10), w * 0.04)
			rr(ci, Rect2(r.position.x + w * 0.10, r.position.y + h * 0.018, w * 0.80, h * 0.026), lamp, w * 0.030)
			rr(ci, Rect2(r.position.x + w * 0.14, r.position.y + h * 0.052, w * 0.72, h * 0.006),
				Color(0.95, 0.92, 0.80, 0.45), 1)
		"wide":
			if fine:
				rr(ci, Rect2(r.position.x + w * 0.030, r.position.y + h * 0.006, w * 0.400, h * 0.040),
					Color(1.0, 0.94, 0.76, 0.10), w * 0.025)
				rr(ci, Rect2(r.end.x - w * 0.430, r.position.y + h * 0.006, w * 0.400, h * 0.040),
					Color(1.0, 0.94, 0.76, 0.10), w * 0.025)
			rr(ci, Rect2(r.position.x + w * 0.055, r.position.y + h * 0.016, w * 0.350, h * 0.021), lamp, w * 0.02)
			rr(ci, Rect2(r.end.x - w * 0.405, r.position.y + h * 0.016, w * 0.350, h * 0.021), lamp, w * 0.02)
		"slim":
			if fine:
				rr(ci, Rect2(r.position.x + w * 0.070, r.position.y + h * 0.007, w * 0.215, h * 0.038),
					Color(1.0, 0.94, 0.76, 0.09), w * 0.02)
				rr(ci, Rect2(r.end.x - w * 0.285, r.position.y + h * 0.007, w * 0.215, h * 0.038),
					Color(1.0, 0.94, 0.76, 0.09), w * 0.02)
			rr(ci, Rect2(r.position.x + w * 0.095, r.position.y + h * 0.018, w * 0.165, h * 0.016), lamp, w * 0.01)
			rr(ci, Rect2(r.end.x - w * 0.260, r.position.y + h * 0.018, w * 0.165, h * 0.016), lamp, w * 0.01)
		_:
			# two rounded lamps (hatch, pickup)
			for side in [-1.0, 1.0]:
				var bx := (r.position.x + w * 0.10) if side < 0.0 else (r.end.x - w * 0.310)
				if details:
					ci.draw_circle(Vector2(bx + w * 0.12, r.position.y + h * 0.032), w * 0.085,
						Color(1.0, 0.93, 0.70, 0.10))
				rr(ci, Rect2(bx, r.position.y + h * 0.014, w * 0.235, h * 0.028), lamp, w * 0.02)

	# aero lips
	if bool(st.splitter):
		rr(ci, Rect2(r.position.x + w * 0.10, r.position.y + h * 0.003, w * 0.80, h * 0.011),
			dark, w * 0.005)
	if bool(st.diffuser):
		rr(ci, Rect2(cx - w * 0.30, r.end.y - h * 0.026, w * 0.60, h * 0.018),
			dark, w * 0.005)
		for i in range(5):
			var fx := cx - w * 0.24 + w * 0.12 * float(i)
			ci.draw_line(Vector2(fx, r.end.y - h * 0.026), Vector2(fx, r.end.y - h * 0.008),
				Color(1, 1, 1, 0.08), maxf(1.0, w * 0.004))

	# exhaust tips (EVs have no tailpipe): a chrome pipe with the bore on its
	# rear edge, the way a top-down pipe actually reads
	var ex := int(st.exhaust)
	var tip := Color(0.60, 0.62, 0.65)
	if ex > 0:
		var tips: Array = []
		if ex == 1:
			tips.append(cx)
		else:
			# keep twin pipes clear of the round lamps on the muscle car
			var tip_dx := w * (0.066 if str(st.get("tl", "block")) == "round" else 0.105)
			tips.append(cx - tip_dx)
			tips.append(cx + tip_dx)
		for tx in tips:
			var tr := Rect2(float(tx) - w * 0.050, r.end.y - h * 0.030, w * 0.100, h * 0.023)
			rr(ci, tr, tip, w * 0.010)
			rr(ci, Rect2(tr.position.x + w * 0.010, tr.end.y - h * 0.009,
				tr.size.x - w * 0.020, h * 0.007),
				Color(0.09, 0.10, 0.12), w * 0.005)
			rr(ci, Rect2(tr.position.x + w * 0.012, tr.position.y + h * 0.002,
				tr.size.x - w * 0.024, h * 0.004),
				Color(1, 1, 1, 0.18), 1)

	# taillights: two blocks, a full-width bar, or round lamps
	var tail := Color(0.78, 0.11, 0.11) if not is_player else Color(0.86, 0.13, 0.12)
	var bright := Color(1.0, 0.30, 0.18)
	var tl_kind := str(st.get("tl", "block"))
	if braking and details:
		ci.draw_circle(Vector2(r.position.x + w * 0.205, r.position.y + h * 0.960), w * 0.22,
			Color(1.0, 0.16, 0.10, 0.18))
		ci.draw_circle(Vector2(r.end.x - w * 0.205, r.position.y + h * 0.960), w * 0.22,
			Color(1.0, 0.16, 0.10, 0.18))
	match tl_kind:
		"bar":
			# full-width strip (hyper, EV): one clean line of light
			rr(ci, Rect2(r.position.x + w * 0.10, r.position.y + h * 0.950, w * 0.80, h * 0.024),
				bright if braking else tail, w * 0.02)
			rr(ci, Rect2(cx - w * 0.14, r.position.y + h * 0.952, w * 0.28, h * 0.008),
				Color(1, 1, 1, 0.14), 1)
		"round":
			# classic twin lamps (muscle)
			for side in [-1.0, 1.0]:
				var tc := Vector2(cx + float(side) * w * 0.155, r.position.y + h * 0.966)
				ci.draw_circle(tc, w * 0.042, bright if braking else tail)
				ci.draw_circle(tc, w * 0.018, Color(1.0, 0.62, 0.42, 0.85))
				if braking:
					ci.draw_circle(tc, w * 0.068, Color(1.0, 0.16, 0.10, 0.22))
			rr(ci, Rect2(cx - w * 0.045, r.position.y + h * 0.952, w * 0.09, h * 0.016),
				Color(0.95, 0.94, 0.90), w * 0.01)
		_:
			# two blocks (default)
			var btc := bright if braking else tail
			rr(ci, Rect2(r.position.x + w * 0.085, r.position.y + h * 0.952, w * 0.245, h * 0.024),
				btc, w * 0.02)
			rr(ci, Rect2(r.end.x - w * 0.330, r.position.y + h * 0.952, w * 0.245, h * 0.024),
				btc, w * 0.02)
			rr(ci, Rect2(r.position.x + w * 0.100, r.position.y + h * 0.955, w * 0.215, h * 0.004),
				Color(1, 1, 1, 0.14), 1)
			rr(ci, Rect2(r.end.x - w * 0.315, r.position.y + h * 0.955, w * 0.215, h * 0.004),
				Color(1, 1, 1, 0.14), 1)

	# front grill / bumper line
	if bool(st.get("ev", false)):
		# closed nose: smooth bumper band with a seam, no radiator mouth.
		# Kept below the light bar (which ends at 0.044) so it cannot cover it.
		rr(ci, Rect2(r.position.x + w * 0.12, r.position.y + h * 0.050, w * 0.76, h * 0.018),
			body.lightened(0.03), w * 0.010)
		ci.draw_line(Vector2(cx - w * 0.16, r.position.y + h * 0.059), Vector2(cx + w * 0.16, r.position.y + h * 0.059),
			Color(0, 0, 0, 0.22), maxf(1.0, h * 0.004))
	else:
		rr(ci, Rect2(r.position.x + w * 0.34, r.position.y + h * 0.012, w * 0.32, h * 0.018),
			dark, w * 0.01)
		if not bool(st.get("scoop", false)):
			# a couple of chrome slats in the radiator mouth
			rr(ci, Rect2(r.position.x + w * 0.36, r.position.y + h * 0.016, w * 0.28, h * 0.004),
				Color(1, 1, 1, 0.10), 1)
			rr(ci, Rect2(r.position.x + w * 0.36, r.position.y + h * 0.023, w * 0.28, h * 0.004),
				Color(1, 1, 1, 0.10), 1)
	if bool(st.get("nudge", false)):
		# off-road bull bar across the nose with two upright stubs
		rr(ci, Rect2(r.position.x + w * 0.14, r.position.y + h * 0.002, w * 0.72, h * 0.014),
			Color(0.10, 0.11, 0.13), w * 0.008)
		rr(ci, Rect2(r.position.x + w * 0.035, r.position.y + h * 0.004, w * 0.10, h * 0.022),
			Color(0.10, 0.11, 0.13), w * 0.012)
		rr(ci, Rect2(r.end.x - w * 0.135, r.position.y + h * 0.004, w * 0.10, h * 0.022),
			Color(0.10, 0.11, 0.13), w * 0.012)

	if fine and van_box:
		# black plastic bumpers, the way a city van actually looks
		rr(ci, Rect2(r.position.x + w * 0.02, r.position.y + h * 0.001,
			w * 0.96, h * 0.011), Color(0.09, 0.10, 0.11, 0.95), w * 0.006)
		rr(ci, Rect2(r.position.x + w * 0.02, r.end.y - h * 0.009,
			w * 0.96, h * 0.008), Color(0.09, 0.10, 0.11, 0.95), w * 0.006)
	if fine and cargo:
		# chrome step bumper on the pickup
		rr(ci, Rect2(r.position.x + w * 0.04, r.end.y - h * 0.008,
			w * 0.92, h * 0.007), Color(0.62, 0.65, 0.68), w * 0.004)
		ci.draw_line(Vector2(r.position.x + w * 0.06, r.end.y - h * 0.0075),
			Vector2(r.end.x - w * 0.06, r.end.y - h * 0.0075),
			Color(1, 1, 1, 0.30), maxf(1.0, h * 0.002))


# Glowing brake discs of the four wheels, drawn over the finished car. Kept out
# of Art.car's wheel loop so the cached car geometry (render/car_geo.gd) does
# not have to be rebuilt while the brakes heat up; the shapes are unchanged.
static func wheel_heat(ci, center: Vector2, w: float, h: float, heat: float, opts := {}) -> void:
	if heat <= 0.35:
		return
	var st: Dictionary = car_style(str(opts.get("silhouette", "sedan")))
	if not bool(opts.get("exact", false)):
		w *= float(st.wid)
		h *= float(st.len)
	var r := Rect2(center.x - w * 0.5, center.y - h * 0.5, w, h)
	var tire := float(st.get("tire", 1.0))
	var ww := w * 0.158 * tire
	var wh := h * 0.148
	var ht := clampf((heat - 0.35) / 0.65, 0.0, 1.0)
	var glow_col := Color(1.0, 0.22 + ht * 0.45, 0.06, 0.55 + ht * 0.35)
	for wy in [r.position.y + h * 0.145, r.position.y + h * 0.665]:
		for side in [-1.0, 1.0]:
			var left: bool = side < 0.0
			var wx: float = (r.position.x - ww * 0.34) if left else (r.end.x - ww * 0.66)
			var wc := Vector2(wx + ww * 0.5, wy + wh * 0.5)
			ci.draw_circle(wc, ww * 0.42, Color(1.0, 0.35, 0.05, 0.20 * ht))
			ci.draw_circle(wc, ww * 0.22, glow_col)
			if ht > 0.65:
				ci.draw_circle(wc, ww * 0.11, Color(1.0, 0.95, 0.75, 0.65 * (ht - 0.65) / 0.35))


static func truck(ci, center: Vector2, w: float, h: float, cab: Color, trailer: Color, opts := {}) -> void:
	var r := Rect2(center.x - w * 0.5, center.y - h * 0.5, w, h)
	var dark := Color(0.075, 0.082, 0.09)
	if bool(opts.get("ground_shadow", true)):
		soft_shadow(ci, r, w * 0.12, 0.32)

	var ww := w * 0.14
	var wh := h * 0.10
	for wy in [r.position.y + h * 0.12, r.position.y + h * 0.42, r.position.y + h * 0.80]:
		rr(ci, Rect2(r.position.x - ww * 0.28, wy, ww, wh), dark, ww * 0.3)
		rr(ci, Rect2(r.end.x - ww * 0.72, wy, ww, wh), dark, ww * 0.3)

	# trailer
	var tr := Rect2(r.position.x + w * 0.02, r.position.y + h * 0.24, w * 0.96, h * 0.72)
	rr(ci, tr, trailer, 7, trailer.darkened(0.42), 2)
	# ribs
	var ribs := 9
	for i in range(1, ribs):
		var y := tr.position.y + tr.size.y * float(i) / float(ribs)
		ci.draw_line(Vector2(tr.position.x + 4, y), Vector2(tr.end.x - 4, y), Color(1, 1, 1, 0.14), 1.0)
	# trailer top highlight
	rr(ci, Rect2(tr.position.x + 6, tr.position.y + 5, tr.size.x - 12, 6), Color(1, 1, 1, 0.16), 3)

	# cab
	var cr := Rect2(r.position.x, r.position.y, w, h * 0.235)
	rr(ci, cr, cab, 8, cab.darkened(0.4), 2)
	rr(ci, Rect2(cr.position.x + w * 0.10, cr.position.y + h * 0.045, w * 0.80, h * 0.095), Color(0.11, 0.15, 0.19), 6, Color(0.3, 0.35, 0.4, 0.5), 1)
	rr(ci, Rect2(cr.position.x + w * 0.13, cr.position.y + h * 0.052, w * 0.74, h * 0.022), Color(0.55, 0.64, 0.72, 0.32), 2)
	rr(ci, Rect2(cr.position.x + w * 0.12, cr.position.y + h * 0.005, w * 0.20, h * 0.018), Color(0.97, 0.95, 0.86), 2)
	rr(ci, Rect2(cr.end.x - w * 0.32, cr.position.y + h * 0.005, w * 0.20, h * 0.018), Color(0.97, 0.95, 0.86), 2)
	# trailer taillights
	var braking: bool = opts.get("brake", false)
	var tail := Color(0.78, 0.11, 0.11)
	if braking:
		tail = Color(1.0, 0.30, 0.18)
		ci.draw_circle(Vector2(tr.position.x + w * 0.14, tr.end.y - h * 0.027), w * 0.20, Color(1.0, 0.16, 0.10, 0.24))
		ci.draw_circle(Vector2(tr.end.x - w * 0.14, tr.end.y - h * 0.027), w * 0.20, Color(1.0, 0.16, 0.10, 0.24))
	rr(ci, Rect2(tr.position.x + w * 0.05, tr.end.y - h * 0.035, w * 0.18, h * 0.016), tail, 2)
	rr(ci, Rect2(tr.end.x - w * 0.23, tr.end.y - h * 0.035, w * 0.18, h * 0.016), tail, 2)


static func van(ci, center: Vector2, w: float, h: float, body: Color, _opts := {}) -> void:
	var r := Rect2(center.x - w * 0.5, center.y - h * 0.5, w, h)
	var dark := Color(0.075, 0.082, 0.09)
	var glass := Color(0.105, 0.145, 0.185)
	var edge := body.lightened(0.22) if body.v < 0.3 else body.darkened(0.38)
	if bool(_opts.get("ground_shadow", true)):
		soft_shadow(ci, r, w * 0.16, 0.30)

	var ww := w * 0.15
	var wh := h * 0.095
	for wy in [r.position.y + h * 0.24, r.position.y + h * 0.74]:
		rr(ci, Rect2(r.position.x - ww * 0.28, wy, ww, wh), dark, ww * 0.32)
		rr(ci, Rect2(r.end.x - ww * 0.72, wy, ww, wh), dark, ww * 0.32)

	# body
	rr(ci, r, body, w * 0.14, edge, max(2, int(w * 0.018)))
	# hood strip
	rr(ci, Rect2(r.position.x + w * 0.10, r.position.y + h * 0.012, w * 0.80, h * 0.040), body.lightened(0.06), w * 0.03)

	# windshield
	rr(ci, Rect2(r.position.x + w * 0.10, r.position.y + h * 0.055, w * 0.80, h * 0.075), glass, w * 0.04, Color(0.3, 0.35, 0.4, 0.5), 1)
	rr(ci, Rect2(r.position.x + w * 0.13, r.position.y + h * 0.064, w * 0.74, h * 0.022), Color(0.55, 0.64, 0.72, 0.30), w * 0.01)

	# long cargo roof
	rr(ci, Rect2(r.position.x + w * 0.085, r.position.y + h * 0.165, w * 0.83, h * 0.655), body.darkened(0.10), w * 0.06)
	for i in range(1, 4):
		var ry := r.position.y + h * (0.24 + 0.13 * float(i))
		ci.draw_line(Vector2(r.position.x + w * 0.135, ry), Vector2(r.end.x - w * 0.135, ry), Color(1, 1, 1, 0.08), maxf(1.0, h * 0.005))
	# roof rails
	rr(ci, Rect2(r.position.x + w * 0.125, r.position.y + h * 0.20, w * 0.042, h * 0.55), Color(0.20, 0.21, 0.22, 0.85), w * 0.02)
	rr(ci, Rect2(r.end.x - w * 0.167, r.position.y + h * 0.20, w * 0.042, h * 0.55), Color(0.20, 0.21, 0.22, 0.85), w * 0.02)

	# mirrors
	rr(ci, Rect2(r.position.x - w * 0.048, r.position.y + h * 0.125, w * 0.072, h * 0.026), dark, w * 0.02)
	rr(ci, Rect2(r.end.x - w * 0.024, r.position.y + h * 0.125, w * 0.072, h * 0.026), dark, w * 0.02)

	# rear doors
	var dr := Rect2(r.position.x + w * 0.10, r.position.y + h * 0.835, w * 0.80, h * 0.125)
	rr(ci, dr, body.darkened(0.06), w * 0.05, body.darkened(0.30), 1)
	ci.draw_line(
		Vector2(dr.position.x + dr.size.x * 0.5, dr.position.y + dr.size.y * 0.10),
		Vector2(dr.position.x + dr.size.x * 0.5, dr.end.y - dr.size.y * 0.10),
		Color(0, 0, 0, 0.30), maxf(1.0, w * 0.012)
	)
	rr(ci, Rect2(dr.position.x + w * 0.05, dr.position.y + h * 0.014, w * 0.33, h * 0.048), glass, w * 0.02)
	rr(ci, Rect2(dr.end.x - w * 0.38, dr.position.y + h * 0.014, w * 0.33, h * 0.048), glass, w * 0.02)

	# taillights
	var braking: bool = _opts.get("brake", false)
	var tail := Color(0.78, 0.11, 0.11)
	if braking:
		tail = Color(1.0, 0.30, 0.18)
		ci.draw_circle(Vector2(r.position.x + w * 0.13, r.position.y + h * 0.97), w * 0.20, Color(1.0, 0.16, 0.10, 0.24))
		ci.draw_circle(Vector2(r.end.x - w * 0.13, r.position.y + h * 0.97), w * 0.20, Color(1.0, 0.16, 0.10, 0.24))
	rr(ci, Rect2(r.position.x + w * 0.055, r.position.y + h * 0.962, w * 0.155, h * 0.018), tail, w * 0.015)
	rr(ci, Rect2(r.end.x - w * 0.21, r.position.y + h * 0.962, w * 0.155, h * 0.018), tail, w * 0.015)


static func bus(ci, center: Vector2, w: float, h: float, body: Color, opts := {}) -> void:
	var r := Rect2(center.x - w * 0.5, center.y - h * 0.5, w, h)
	var accent: Color = opts.get("accent", Color(0.86, 0.27, 0.22))
	var dark := Color(0.075, 0.082, 0.09)
	var glass := Color(0.105, 0.145, 0.185)
	var edge := body.lightened(0.22) if body.v < 0.3 else body.darkened(0.38)
	if bool(opts.get("ground_shadow", true)):
		soft_shadow(ci, r, w * 0.12, 0.34)

	# three axles
	var ww := w * 0.13
	var wh := h * 0.072
	for wy in [r.position.y + h * 0.12, r.position.y + h * 0.70, r.position.y + h * 0.84]:
		rr(ci, Rect2(r.position.x - ww * 0.30, wy, ww, wh), dark, ww * 0.30)
		rr(ci, Rect2(r.end.x - ww * 0.70, wy, ww, wh), dark, ww * 0.30)

	# body
	rr(ci, r, body, w * 0.10, edge, max(2, int(w * 0.016)))
	# roof
	rr(ci, Rect2(r.position.x + w * 0.08, r.position.y + h * 0.095, w * 0.84, h * 0.745), body.darkened(0.09), w * 0.06)
	# livery stripes along the sides
	rr(ci, Rect2(r.position.x + w * 0.032, r.position.y + h * 0.115, w * 0.034, h * 0.72), accent, w * 0.016)
	rr(ci, Rect2(r.end.x - w * 0.066, r.position.y + h * 0.115, w * 0.034, h * 0.72), accent, w * 0.016)
	# roof hatches
	for i in range(3):
		var hy := r.position.y + h * (0.17 + 0.21 * float(i))
		rr(ci, Rect2(r.position.x + w * 0.30, hy, w * 0.40, h * 0.075), body.darkened(0.24), w * 0.02, Color(0, 0, 0, 0.25), 1)

	# destination sign + windshield
	rr(ci, Rect2(r.position.x + w * 0.33, r.position.y + h * 0.006, w * 0.34, h * 0.020), Color(0.97, 0.84, 0.36), w * 0.01)
	rr(ci, Rect2(r.position.x + w * 0.10, r.position.y + h * 0.034, w * 0.80, h * 0.052), glass, w * 0.03, Color(0.3, 0.35, 0.4, 0.5), 1)
	rr(ci, Rect2(r.position.x + w * 0.14, r.position.y + h * 0.042, w * 0.72, h * 0.016), Color(0.55, 0.64, 0.72, 0.28), w * 0.01)

	# rear engine grille
	var gr := Rect2(r.position.x + w * 0.16, r.position.y + h * 0.855, w * 0.68, h * 0.090)
	rr(ci, gr, Color(0.10, 0.11, 0.12), w * 0.03, Color(0, 0, 0, 0.35), 1)
	for i in range(4):
		var gy := gr.position.y + gr.size.y * (0.22 + 0.19 * float(i))
		ci.draw_line(Vector2(gr.position.x + w * 0.03, gy), Vector2(gr.end.x - w * 0.03, gy), Color(1, 1, 1, 0.07), maxf(1.0, h * 0.003))

	# taillights
	var bus_braking: bool = opts.get("brake", false)
	var b_tail := Color(0.78, 0.11, 0.11)
	if bus_braking:
		b_tail = Color(1.0, 0.30, 0.18)
		ci.draw_circle(Vector2(r.position.x + w * 0.13, r.position.y + h * 0.968), w * 0.20, Color(1.0, 0.16, 0.10, 0.24))
		ci.draw_circle(Vector2(r.end.x - w * 0.13, r.position.y + h * 0.968), w * 0.20, Color(1.0, 0.16, 0.10, 0.24))
	rr(ci, Rect2(r.position.x + w * 0.055, r.position.y + h * 0.958, w * 0.145, h * 0.020), b_tail, w * 0.015)
	rr(ci, Rect2(r.end.x - w * 0.20, r.position.y + h * 0.958, w * 0.145, h * 0.020), b_tail, w * 0.015)


static func pickup(ci, center: Vector2, w: float, h: float, body: Color, opts := {}) -> void:
	var r := Rect2(center.x - w * 0.5, center.y - h * 0.5, w, h)
	var dark := Color(0.075, 0.082, 0.09)
	var glass := Color(0.105, 0.145, 0.185)
	var edge := body.lightened(0.22) if body.v < 0.3 else body.darkened(0.38)
	if bool(opts.get("ground_shadow", true)):
		soft_shadow(ci, r, w * 0.20, 0.30)

	var ww := w * 0.155
	var wh := h * 0.125
	for wy in [r.position.y + h * 0.18, r.position.y + h * 0.72]:
		rr(ci, Rect2(r.position.x - ww * 0.30, wy, ww, wh), dark, ww * 0.34)
		rr(ci, Rect2(r.end.x - ww * 0.70, wy, ww, wh), dark, ww * 0.34)

	# body
	rr(ci, r, body, w * 0.17, edge, max(2, int(w * 0.018)))
	# hood
	rr(ci, Rect2(r.position.x + w * 0.10, r.position.y + h * 0.045, w * 0.80, h * 0.115), body.lightened(0.06), w * 0.07)
	# windshield
	rr(ci, Rect2(r.position.x + w * 0.115, r.position.y + h * 0.175, w * 0.77, h * 0.090), glass, w * 0.05, Color(0.3, 0.35, 0.4, 0.5), 1)
	rr(ci, Rect2(r.position.x + w * 0.145, r.position.y + h * 0.186, w * 0.71, h * 0.026), Color(0.55, 0.64, 0.72, 0.32), w * 0.01)
	# cab roof
	rr(ci, Rect2(r.position.x + w * 0.105, r.position.y + h * 0.285, w * 0.79, h * 0.185), body.darkened(0.10), w * 0.06)
	# side windows
	rr(ci, Rect2(r.position.x + w * 0.045, r.position.y + h * 0.300, w * 0.062, h * 0.150), glass, w * 0.03)
	rr(ci, Rect2(r.end.x - w * 0.107, r.position.y + h * 0.300, w * 0.062, h * 0.150), glass, w * 0.03)
	# mirrors
	rr(ci, Rect2(r.position.x - w * 0.045, r.position.y + h * 0.220, w * 0.070, h * 0.028), dark, w * 0.02)
	rr(ci, Rect2(r.end.x - w * 0.025, r.position.y + h * 0.220, w * 0.070, h * 0.028), dark, w * 0.02)

	# cargo bed
	var bed := Rect2(r.position.x + w * 0.075, r.position.y + h * 0.545, w * 0.85, h * 0.390)
	rr(ci, bed, body.darkened(0.16), w * 0.05, edge, 2)
	rr(ci, Rect2(bed.position.x + w * 0.045, bed.position.y + h * 0.022, bed.size.x - w * 0.090, bed.size.y - h * 0.045), Color(0.10, 0.11, 0.12), w * 0.03)
	if opts.get("cargo", false):
		var crate := Rect2(bed.position.x + w * 0.11, bed.position.y + h * 0.040, w * 0.40, h * 0.240)
		rr(ci, crate, Color(0.56, 0.45, 0.30), w * 0.02, Color(0.32, 0.25, 0.16, 0.8), 1)
		ci.draw_line(
			Vector2(crate.position.x + crate.size.x * 0.5, crate.position.y + 2.0),
			Vector2(crate.position.x + crate.size.x * 0.5, crate.end.y - 2.0),
			Color(0.30, 0.24, 0.15, 0.55), maxf(1.0, w * 0.010)
		)
	# tailgate
	rr(ci, Rect2(bed.position.x + w * 0.020, bed.end.y - h * 0.030, bed.size.x - w * 0.040, h * 0.028), body.lightened(0.05), w * 0.02)
	# taillights
	var p_braking: bool = opts.get("brake", false)
	var p_tail := Color(0.78, 0.11, 0.11)
	if p_braking:
		p_tail = Color(1.0, 0.30, 0.18)
		ci.draw_circle(Vector2(r.position.x + w * 0.15, r.position.y + h * 0.968), w * 0.20, Color(1.0, 0.16, 0.10, 0.24))
		ci.draw_circle(Vector2(r.end.x - w * 0.15, r.position.y + h * 0.968), w * 0.20, Color(1.0, 0.16, 0.10, 0.24))
	rr(ci, Rect2(r.position.x + w * 0.065, r.position.y + h * 0.958, w * 0.165, h * 0.020), p_tail, w * 0.015)
	rr(ci, Rect2(r.end.x - w * 0.230, r.position.y + h * 0.958, w * 0.165, h * 0.020), p_tail, w * 0.015)


# --- scenery ----------------------------------------------------------------

static func overhead_depth(variant: int) -> float:
	return [16.0, 58.0, 22.0][variant]


static func overhead_decor(ci: CanvasItem, span: Rect2, variant: int, font: Font, part := PART_ALL) -> void:
	var left := span.position.x
	var right := span.end.x
	var y := span.position.y
	var w := span.size.x
	var mid := (left + right) * 0.5
	var beam := Color("#657581")
	var height := overhead_depth(variant)
	var lift := 64.0
	if variant == 1:
		beam = Color("#8a8276")
		lift = 56.0
	elif variant == 2:
		beam = Color("#546e78")
	if part != PART_BODY:
		# Soft occlusion straight below, then the sun-cast structure.
		ci.draw_rect(Rect2(left, y - 4.0, w, height + 8.0), Color(0.04, 0.05, 0.07, 0.07))
		rect_shadow(ci, Rect2(left, y, w, height), lift, 0.30)
		for x in [left, right]:
			post_shadow(ci, Vector2(x, y + height * 0.5), lift, 18.0 if variant == 1 else 14.0, 0.24)
	if part == PART_SHADOW:
		return
	if variant == 1:
		_footbridge(ci, left, right, y, height, beam, font)
		return
	for x in [left, right]:
		ci.draw_rect(Rect2(x - 11.0, y - 10.0, 22.0, height + 22.0), beam.darkened(0.42))
		ci.draw_rect(Rect2(x - 7.0, y - 6.0, 14.0, height + 14.0), beam.lightened(0.2))
	ci.draw_rect(Rect2(left, y, w, height), beam)
	if variant == 1:
		ci.draw_rect(Rect2(left + 10.0, y + 6.0, w - 20.0, height - 12.0), Color("#385963"))
		ci.draw_line(Vector2(left + 10.0, y + 10.0), Vector2(right - 10.0, y + 10.0), Color("#77969a"), 3.0)
	elif variant == 2:
		ci.draw_line(Vector2(left, y + 8.0), Vector2(right, y + 8.0), Color("#abb6a8"), 2.0)
	ci.draw_line(Vector2(left, y + 2.0), Vector2(right, y + 2.0), beam.lightened(0.34), 2.0)
	ci.draw_line(Vector2(left, y + height - 2.0), Vector2(right, y + height - 2.0), beam.darkened(0.45), 3.0)
	for i in range(12):
		var x := left + float(i) * w / 12.0
		var end_x := x + (w / 12.0 if variant == 0 else 0.0)
		ci.draw_line(Vector2(x, y + 4.0), Vector2(end_x, y + height - 4.0), beam.darkened(0.32), 2.0)
	if font != null:
		var sign := ["М8    ↑", "ПЕШЕХОДНЫЙ ПЕРЕХОД", "СЕВЕР    ↑"][variant] as String
		var sign_color := [Color("#173950"), Color("#3d484e"), Color("#245b49")][variant] as Color
		var tw := font.get_string_size(sign, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16).x
		var face := Rect2(mid - tw * 0.5 - 12.0, y + height * 0.5 - 12.0, tw + 24.0, 24.0)
		ci.draw_rect(face.grow(2.0), Color("#abb8b9"))
		ci.draw_rect(face, sign_color)
		ci.draw_string(font, Vector2(mid - tw * 0.5, face.position.y + 17.0), sign,
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, Color("#edf0de"))


# Pedestrian footbridge seen from above: stair towers, a wide deck with
# paving, handrails along both edges and a sign facing the traffic.
static func _footbridge(ci: CanvasItem, left: float, right: float, y: float, height: float, beam: Color, font: Font) -> void:
	var w := right - left
	var mid := (left + right) * 0.5
	for x in [left, right]:
		var tower := Rect2(x - 22.0, y - 16.0, 44.0, height + 32.0)
		ci.draw_rect(tower, beam.darkened(0.45))
		ci.draw_rect(tower.grow(-4.0), beam.darkened(0.12))
		for s in range(6):
			var sy := tower.position.y + 6.0 + float(s) * (tower.size.y - 12.0) / 6.0
			ci.draw_line(Vector2(tower.position.x + 6.0, sy), Vector2(tower.end.x - 6.0, sy), beam.darkened(0.38), 2.0)
	var deck := Rect2(left, y, w, height)
	ci.draw_rect(deck, beam.darkened(0.30))
	var walk := deck.grow_individual(0.0, -7.0, 0.0, -7.0)
	ci.draw_rect(walk, Color("#9d978c"))
	var tile := 26.0
	var tx := left + tile
	while tx < right - 2.0:
		ci.draw_line(Vector2(tx, walk.position.y), Vector2(tx, walk.end.y), Color("#857f75"), 1.5)
		tx += tile
	ci.draw_line(Vector2(left, walk.get_center().y), Vector2(right, walk.get_center().y), Color("#8b857b"), 1.0)
	for ry in [y + 3.5, y + height - 3.5]:
		ci.draw_line(Vector2(left, ry), Vector2(right, ry), Color("#c9ced0"), 3.0)
		ci.draw_line(Vector2(left, ry + 1.5), Vector2(right, ry + 1.5), Color("#59605f"), 1.0)
	var post := left + 18.0
	while post < right - 6.0:
		for ry in [y + 3.5, y + height - 3.5]:
			ci.draw_rect(Rect2(post - 2.0, ry - 2.5, 4.0, 5.0), Color("#6f7677"))
		post += 36.0
	if font != null:
		var sign := "ПЕШЕХОДНЫЙ ПЕРЕХОД"
		var tw := font.get_string_size(sign, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 17).x
		var face := Rect2(mid - tw * 0.5 - 14.0, y + height - 14.0, tw + 28.0, 26.0)
		ci.draw_rect(face.grow(2.0), Color("#dfe4e4"))
		ci.draw_rect(face, Color("#1d5fa8"))
		ci.draw_string(font, Vector2(mid - tw * 0.5, face.position.y + 19.0), sign,
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, 17, Color("#f4f6f2"))


static var _works_barrier: ImageTexture


static func works_barrier_texture() -> ImageTexture:
	if _works_barrier == null:
		var img := Image.create_empty(256, 64, false, Image.FORMAT_RGBA8)
		var orange := Color("#ef6a26")
		var reflector := Color("#eee6cc")
		for y in range(64):
			for x in range(256):
				var p := Vector2(x, y)
				if Rect2(8, 11, 242, 50).has_point(p):
					img.set_pixel(x, y, Color(0.07, 0.04, 0.03, 0.32))
				if not Rect2(2, 3, 242, 47).has_point(p):
					continue
				var color := orange if (x + y) % 76 < 44 else reflector
				var shade := 1.06 - float(y) * 0.008
				if y < 9 or (y > 32 and y < 36):
					shade += 0.16
				if y > 43 or x < 9 or x > 235:
					shade *= 0.56
				var wear := float((x * 73 + y * 151 + x * y * 13) % 43) / 42.0
				var bolt := (p - Vector2(18, 24)).length_squared() < 17.0 or (p - Vector2(227, 24)).length_squared() < 17.0
				img.set_pixel(x, y, Color("#544d47") if bolt else Color(color * (shade - wear * 0.13), 1.0))
		img.generate_mipmaps()
		_works_barrier = ImageTexture.create_from_image(img)
	return _works_barrier


static func tree(ci: CanvasItem, p: Vector2, s: float, tint := 0.0) -> void:
	ci.draw_circle(p + Vector2(s * 0.22, s * 0.26), s * 0.72, Color(0, 0, 0, 0.16))
	ci.draw_circle(p, s * 0.22, Color(0.30, 0.23, 0.16))
	var c1 := Color(0.24, 0.35, 0.18).lerp(Color(0.29, 0.40, 0.21), tint)
	var c2 := Color(0.31, 0.44, 0.23).lerp(Color(0.36, 0.49, 0.27), tint)
	var c3 := Color(0.38, 0.52, 0.28).lerp(Color(0.43, 0.56, 0.32), tint)
	ci.draw_circle(p + Vector2(-s * 0.06, -s * 0.02), s * 0.62, c1)
	ci.draw_circle(p + Vector2(-s * 0.28, -s * 0.22), s * 0.44, c2)
	ci.draw_circle(p + Vector2(s * 0.24, -s * 0.16), s * 0.40, c2)
	ci.draw_circle(p + Vector2(s * 0.06, s * 0.22), s * 0.40, c1)
	ci.draw_circle(p + Vector2(-s * 0.18, -s * 0.30), s * 0.24, c3)


static func bush(ci: CanvasItem, p: Vector2, s: float) -> void:
	ci.draw_circle(p + Vector2(s * 0.15, s * 0.18), s * 0.62, Color(0, 0, 0, 0.14))
	ci.draw_circle(p, s * 0.46, Color(0.24, 0.35, 0.19))
	ci.draw_circle(p + Vector2(-s * 0.26, s * 0.06), s * 0.32, Color(0.28, 0.40, 0.22))
	ci.draw_circle(p + Vector2(s * 0.24, s * 0.02), s * 0.30, Color(0.30, 0.44, 0.24))
	ci.draw_circle(p + Vector2(-s * 0.08, -s * 0.12), s * 0.24, Color(0.36, 0.50, 0.28))


static func streetlight(ci: CanvasItem, base: Vector2, dir: float, s: float, arm := 92.0, part := PART_ALL) -> void:
	# top-down street lamp: base, arm reaching over the road, lamp head
	var arm_len := arm * s
	var lamp_x := base.x + arm_len * dir
	if part != PART_BODY:
		# The pole stands at base; the arm and head hang at its top.
		ci.draw_circle(base + Vector2(1, 2), 9.0 * s, Color(0, 0, 0, 0.14))
		if sun_alpha > 0.01:
			var lift := 66.0 * s
			var off := sun_offset(lift)
			post_shadow(ci, base, lift, 5.0 * s, 0.25)
			shadow_line(ci, base + off, Vector2(lamp_x, base.y) + off, 5.0 * s, 0.24)
			rect_shadow(ci, Rect2(lamp_x - 17.0 * s, base.y - 8.0 * s, 34.0 * s, 16.0 * s), lift, 0.25)
	if part == PART_SHADOW:
		return
	ci.draw_circle(base, 8.0 * s, Color(0.44, 0.45, 0.43))
	ci.draw_circle(base - Vector2(1.5, 1.5), 4.0 * s, Color(0.60, 0.61, 0.58))
	var x0 := minf(base.x, lamp_x)
	var x1 := maxf(base.x, lamp_x)
	ci.draw_rect(Rect2(x0, base.y - 3.0 * s, x1 - x0, 6.0 * s), Color(0.40, 0.41, 0.40))
	ci.draw_rect(Rect2(x0, base.y - 3.0 * s, x1 - x0, 2.0 * s), Color(0.60, 0.61, 0.59))
	# The closed housing hides the diffuser in a top-down view.
	rr(ci, Rect2(lamp_x - 17.0 * s, base.y - 8.0 * s, 34.0 * s, 16.0 * s), Color("#151b21"), 5.0 * s)
	rr(ci, Rect2(lamp_x - 15.0 * s, base.y - 6.0 * s, 30.0 * s, 12.0 * s), Color("#687985"), 4.0 * s)
	rr(ci, Rect2(lamp_x - 13.0 * s, base.y - 3.5 * s, 26.0 * s, 7.0 * s), Color("#3c4b55"), 3.0 * s)
	ci.draw_line(Vector2(lamp_x - 10.0 * s, base.y - 4.5 * s),
		Vector2(lamp_x + 10.0 * s, base.y - 4.5 * s), Color("#92a0a8"), 1.4 * s, true)


static func road_sign(ci: CanvasItem, p: Vector2, side: float) -> void:
	# small blue plate beside the road
	if sun_alpha > 0.01:
		var ground := p + Vector2(0, 26)
		post_shadow(ci, ground, 30.0, 4.0, 0.24)
		var lo := ground + sun * 30.0
		var hi := ground + sun * 54.0
		shadow_shape(ci, PackedVector2Array([
			lo + Vector2(-15, 0), lo + Vector2(15, 0), hi + Vector2(15, 0), hi + Vector2(-15, 0)
		]), 0.23, 2.0)
	ci.draw_rect(Rect2(p.x - 2, p.y, 4, 26), Color(0.35, 0.36, 0.36))
	rr(ci, Rect2(p.x - 15, p.y - 22, 30, 24), Color(0.12, 0.28, 0.48), 4, Color(0.88, 0.90, 0.92), 2)
	var dir := 1.0 if side > 0 else -1.0
	var cx := p.x
	var cy := p.y - 10
	ci.draw_polyline(
		PackedVector2Array([Vector2(cx - 6 * dir, cy - 4), Vector2(cx + 2 * dir, cy), Vector2(cx - 6 * dir, cy + 4)]),
		Color(0.92, 0.94, 0.96), 2.0, true
	)
