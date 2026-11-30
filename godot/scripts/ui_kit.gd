class_name UiKit
extends RefCounted

# Shared menu widgets: tactile press feedback, procedural glyphs and the
# idle shine on the main call to action. Everything is drawn with antialiased
# primitives so it stays sharp at every screen density.

const PRESS_SCALE_LARGE := 0.955
const PRESS_SCALE_SMALL := 0.91


static func press_fx(button: Button, corner := 18.0) -> PressFx:
	var fx := PressFx.new(button, corner)
	button.add_child(fx)
	button.set_meta("press_fx", fx)
	return fx


# Carousel tiles ignore the mouse, so their parent replays the press by hand.
static func pulse(button: Control) -> void:
	if button != null and button.has_meta("press_fx"):
		(button.get_meta("press_fx") as PressFx).pulse()


static func rounded_rect(rect: Rect2, radius: float, steps := 6) -> PackedVector2Array:
	var r := minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
	var points := PackedVector2Array()
	var corners := [
		[rect.position + Vector2(rect.size.x - r, r), -PI * 0.5],
		[rect.position + Vector2(rect.size.x - r, rect.size.y - r), 0.0],
		[rect.position + Vector2(r, rect.size.y - r), PI * 0.5],
		[rect.position + Vector2(r, r), PI],
	]
	for corner in corners:
		for i in range(steps + 1):
			var angle: float = corner[1] + PI * 0.5 * float(i) / float(steps)
			points.append(corner[0] + Vector2(cos(angle), sin(angle)) * r)
	return points


static func circle(center: Vector2, radius: float, steps := 36) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(steps):
		var angle := TAU * float(i) / float(steps)
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	return points


class PressFx extends Control:
	var button: Button
	var corner := 18.0
	var ripple_color := Color(1, 1, 1, 0.20)
	var _ripple := 1.0
	var _origin := Vector2.ZERO
	var _held := false
	var _glow := 0.0
	var _scale: Tween

	func _init(owner_button: Button, corner_radius: float) -> void:
		button = owner_button
		corner = corner_radius
		name = "PressFx"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)
		set_process(false)

	func _ready() -> void:
		button.button_down.connect(_down)
		button.button_up.connect(_up)
		button.resized.connect(_center_pivot)
		_center_pivot()

	func _center_pivot() -> void:
		button.pivot_offset = button.size * 0.5

	func _down() -> void:
		if button.disabled:
			return
		var point := get_local_mouse_position()
		_origin = point if Rect2(Vector2.ZERO, size).has_point(point) else size * 0.5
		_ripple = 0.0
		_held = true
		_glow = 1.0
		set_process(true)
		var target := UiKit.PRESS_SCALE_LARGE if button.size.x > 260.0 else UiKit.PRESS_SCALE_SMALL
		_tween_scale(target, 0.07, Tween.TRANS_QUAD)

	func _up() -> void:
		if not _held:
			return
		_held = false
		_tween_scale(1.0, 0.34, Tween.TRANS_BACK)

	func pulse() -> void:
		_down()
		_origin = size * 0.5
		get_tree().create_timer(0.08).timeout.connect(_up)

	func _tween_scale(value: float, seconds: float, transition: Tween.TransitionType) -> void:
		if _scale != null:
			_scale.kill()
		_scale = button.create_tween()
		_scale.tween_property(button, "scale", Vector2.ONE * value, seconds) \
			.set_trans(transition).set_ease(Tween.EASE_OUT)

	func _process(delta: float) -> void:
		_ripple = minf(1.0, _ripple + delta / 0.48)
		if not _held:
			_glow = maxf(0.0, _glow - delta * 3.5)
		queue_redraw()
		if _ripple >= 1.0 and _glow <= 0.0 and not _held:
			set_process(false)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
			_held = false
			_ripple = 1.0
			_glow = 0.0
			set_process(false)
			if _scale != null:
				_scale.kill()
			if button != null:
				button.scale = Vector2.ONE

	func _draw() -> void:
		var shape := UiKit.rounded_rect(Rect2(Vector2.ZERO, size), corner)
		if _glow > 0.0:
			draw_colored_polygon(shape, Color(1, 1, 1, 0.07 * _glow))
		if _ripple >= 1.0:
			return
		var reach := 0.0
		for point in [Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]:
			reach = maxf(reach, _origin.distance_to(point))
		var t := 1.0 - pow(1.0 - _ripple, 3.0)
		var wave := UiKit.circle(_origin, maxf(2.0, reach * t), 40)
		var tint := Color(ripple_color, ripple_color.a * (1.0 - _ripple))
		for piece in Geometry2D.intersect_polygons(wave, shape):
			draw_colored_polygon(piece, tint)


# A diagonal glint that crosses the button every few seconds.
class Shine extends Control:
	var corner := 20.0
	var period := 3.6
	var _t := 0.0

	func _init(corner_radius: float) -> void:
		corner = corner_radius
		name = "Shine"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func _ready() -> void:
		set_process(is_visible_in_tree())

	func _notification(what: int) -> void:
		if what == NOTIFICATION_VISIBILITY_CHANGED:
			set_process(is_visible_in_tree())

	func _process(delta: float) -> void:
		_t = fmod(_t + delta, period)
		queue_redraw()

	func _draw() -> void:
		var shape := UiKit.rounded_rect(Rect2(Vector2.ZERO, size), corner)
		draw_colored_polygon(UiKit.rounded_rect(Rect2(3, 3, size.x - 6, size.y * 0.46), corner - 3.0),
			Color(1, 1, 1, 0.07))
		var travel := clampf(_t / 0.9, 0.0, 1.0)
		if travel >= 1.0:
			return
		var x := lerpf(-size.y, size.x + size.y, travel)
		var band := PackedVector2Array([Vector2(x, 0), Vector2(x + 46, 0),
			Vector2(x + 46 - size.y * 0.55, size.y), Vector2(x - size.y * 0.55, size.y)])
		var alpha := sin(travel * PI) * 0.22
		for piece in Geometry2D.intersect_polygons(band, shape):
			# Slivers where the band clips the rounded corners have no area and
			# make the renderer log a triangulation error.
			var area := 0.0
			for i in range(piece.size()):
				var a := piece[i]
				var b := piece[(i + 1) % piece.size()]
				area += a.x * b.y - b.x * a.y
			if absf(area) < 1.0:
				continue
			draw_colored_polygon(piece, Color(1, 1, 1, alpha))


# Round tinted plate with a glyph, drawn as one vector icon so the ring
# stays an even circle (a fully rounded StyleBoxFlat shows seams).
class Badge extends Control:
	var kind: String
	var tint: Color

	func _init(glyph_kind: String, color: Color, dimension: float) -> void:
		kind = glyph_kind
		tint = color
		custom_minimum_size = Vector2.ONE * dimension
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var side := minf(size.x, size.y)
		var plate := Rect2((size - Vector2(side, side)) * 0.5, Vector2(side, side))
		if not UiIcons.draw(self, "badge", plate, tint):
			draw_circle(size * 0.5, side * 0.5, Color(tint, 0.15), true, -1.0, true)
			draw_arc(size * 0.5, side * 0.5 - 1.0, 0.0, TAU, 64, Color(tint, 0.38), 2.0, true)
		UiIcons.draw(self, kind, plate.grow(-side * 0.22), tint)


class Glyph extends Control:
	var kind: String
	var tint: Color

	func _init(glyph_kind: String, color: Color, dimension: float) -> void:
		kind = glyph_kind
		tint = color
		custom_minimum_size = Vector2.ONE * dimension
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if UiIcons.draw(self, kind, Rect2(Vector2.ZERO, size), tint):
			return
		var c := size * 0.5
		var u := minf(size.x, size.y) / 32.0
		var w := maxf(1.5, 2.6 * u)
		match kind:
			"play":
				var tri := PackedVector2Array([c + Vector2(-7, -10) * u, c + Vector2(11, 0) * u, c + Vector2(-7, 10) * u])
				draw_colored_polygon(tri, tint)
				draw_polyline(tri + PackedVector2Array([tri[0]]), tint, w * 0.9, true)
			"trophy":
				var cup := PackedVector2Array([c + Vector2(-9, -12) * u, c + Vector2(9, -12) * u,
					c + Vector2(8, -3) * u, c + Vector2(3, 3) * u, c + Vector2(-3, 3) * u, c + Vector2(-8, -3) * u])
				draw_colored_polygon(cup, tint)
				draw_arc(c + Vector2(-9, -6) * u, 5 * u, PI * 0.5, PI * 1.5, 12, tint, w, true)
				draw_arc(c + Vector2(9, -6) * u, 5 * u, -PI * 0.5, PI * 0.5, 12, tint, w, true)
				draw_rect(Rect2(c + Vector2(-1.6, 3) * u, Vector2(3.2, 6) * u), tint)
				draw_colored_polygon(UiKit.rounded_rect(Rect2(c + Vector2(-7, 9) * u, Vector2(14, 4) * u), 1.5 * u), tint)
			"garage":
				var roof := PackedVector2Array([c + Vector2(-13, -3) * u, c + Vector2(0, -12) * u, c + Vector2(13, -3) * u])
				draw_polyline(roof, tint, w, true)
				draw_line(c + Vector2(-10, -4) * u, c + Vector2(-10, 12) * u, tint, w, true)
				draw_line(c + Vector2(10, -4) * u, c + Vector2(10, 12) * u, tint, w, true)
				for y in [1.0, 5.0]:
					draw_line(c + Vector2(-6, y) * u, c + Vector2(6, y) * u, tint, w * 0.8, true)
				draw_colored_polygon(UiKit.rounded_rect(Rect2(c + Vector2(-7, 8) * u, Vector2(14, 4.5) * u), 2.0 * u), tint)
			"gear":
				var teeth := PackedVector2Array()
				for i in range(16):
					var angle := TAU * float(i) / 16.0
					var radius := (13.0 if i % 2 == 0 else 10.0) * u
					teeth.append(c + Vector2(cos(angle - 0.12), sin(angle - 0.12)) * radius)
					teeth.append(c + Vector2(cos(angle + 0.12), sin(angle + 0.12)) * radius)
				draw_colored_polygon(teeth, tint)
				draw_circle(c, 4.6 * u, Color(0.07, 0.08, 0.10), true, -1.0, true)
			"info":
				draw_arc(c, 13 * u, 0, TAU, 40, tint, w, true)
				draw_circle(c + Vector2(0, -6) * u, 1.8 * u, tint, true, -1.0, true)
				draw_line(c + Vector2(0, -0.5) * u, c + Vector2(0, 7) * u, tint, w, true)
			"help":
				draw_arc(c, 13 * u, 0, TAU, 40, tint, w, true)
				draw_arc(c + Vector2(0, -3.5) * u, 4.6 * u, PI, TAU + PI * 0.35, 16, tint, w, true)
				draw_line(c + Vector2(2.2, 0.6) * u, c + Vector2(0, 3.2) * u, tint, w, true)
				draw_circle(c + Vector2(0, 8) * u, 1.8 * u, tint, true, -1.0, true)
			"flag":
				draw_line(c + Vector2(-10, -13) * u, c + Vector2(-10, 14) * u, tint, w, true)
				for row in range(3):
					for col in range(4):
						var cell := Rect2(c + Vector2(-8.5 + col * 5.0, -12.0 + row * 5.0) * u, Vector2(5, 5) * u)
						draw_rect(cell, tint if (row + col) % 2 == 0 else Color(tint, 0.30))
			"bolt":
				var bolt := PackedVector2Array([c + Vector2(3, -14) * u, c + Vector2(-8, 2) * u, c + Vector2(-1, 2) * u,
					c + Vector2(-4, 14) * u, c + Vector2(8, -3) * u, c + Vector2(1, -3) * u])
				draw_colored_polygon(bolt, tint)
				draw_polyline(bolt + PackedVector2Array([bolt[0]]), tint, 1.2 * u, true)
			"chevron":
				draw_polyline(PackedVector2Array([c + Vector2(-4, -9) * u, c + Vector2(5, 0) * u,
					c + Vector2(-4, 9) * u]), tint, w, true)
			"grid":
				for x in [-11.0, 1.0]:
					for y in [-11.0, 1.0]:
						draw_colored_polygon(UiKit.rounded_rect(Rect2(c + Vector2(x, y) * u, Vector2(10, 10) * u), 2.5 * u), tint)
