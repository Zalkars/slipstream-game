class_name WeatherClock
extends Control

# HUD clock with the weather as an icon: the current sky, the time in large
# digits and, shortly before the weather turns, a small forecast icon.

const CLEAR := 0
const CLOUDY := 1
const RAIN := 2
const STORM := 3
const FOG := 4

static var _cloud_outline := _make_cloud_outline()

var font: Font
var weather := CLEAR
var night := false
var clock := "12:00"
var forecast := -1
var _pulse := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)


func set_state(w: int, is_night: bool, clock_text: String, next_w: int) -> void:
	if w == weather and is_night == night and clock_text == clock and next_w == forecast:
		return
	weather = w
	night = is_night
	clock = clock_text
	forecast = next_w
	queue_redraw()


func _process(delta: float) -> void:
	if forecast >= 0 and is_visible_in_tree():
		_pulse += delta
		queue_redraw()


func _draw() -> void:
	var fs := 46
	var tw := font.get_string_size(clock, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x if font != null else 110.0
	var icon := 50.0
	var gap := 10.0
	var fc_w := 50.0 if forecast >= 0 else 0.0
	var total := icon + gap + tw + 24.0 + fc_w
	var left := size.x - total
	var cy := size.y * 0.5
	Art.rr(self, Rect2(left, 2.0, total, size.y - 4.0), Color(0.02, 0.03, 0.04, 0.42), (size.y - 4.0) * 0.5)
	var x := left + 12.0
	draw_icon(self, Vector2(x + icon * 0.5, cy), icon, weather, night)
	x += icon + gap
	if font != null:
		var base := cy + font.get_ascent(fs) * 0.5 - font.get_descent(fs) * 0.35
		draw_string_outline(font, Vector2(x, base), clock, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, 4, Color(0, 0, 0, 0.45))
		draw_string(font, Vector2(x, base), clock, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, Color(0.98, 0.97, 0.94))
	x += tw + 12.0
	if forecast >= 0:
		var a := 0.65 + 0.35 * sin(_pulse * 4.0)
		var ax := x + 4.0
		draw_polyline(PackedVector2Array([Vector2(ax, cy - 7.0), Vector2(ax + 6.0, cy), Vector2(ax, cy + 7.0)]),
			Color(1, 1, 1, 0.70 * a), 2.5, true)
		var c := Vector2(x + 30.0, cy)
		var tint := Color(1, 1, 1, a)
		draw_icon(self, c, 30.0, forecast, night, tint)


static func draw_icon(ci: CanvasItem, c: Vector2, s: float, w: int, is_night: bool, tint := Color.WHITE) -> void:
	var r := s * 0.5
	match w:
		CLEAR:
			if is_night:
				_moon(ci, c + Vector2(-r * 0.10, 0), r * 0.76, tint)
				ci.draw_circle(c + Vector2(r * 0.58, -r * 0.43), r * 0.08, Color(0.83, 0.91, 1.0) * tint, true, -1.0, true)
			else:
				_sun(ci, c, r * 0.46, tint)
		CLOUDY:
			if is_night:
				_moon(ci, c + Vector2(r * 0.40, -r * 0.40), r * 0.45, tint)
				_cloud(ci, c + Vector2(-r * 0.08, r * 0.24), r * 0.80, Color(0.72, 0.81, 0.91) * tint)
			else:
				_cloud(ci, c + Vector2(r * 0.32, -r * 0.33), r * 0.66, Color(0.64, 0.75, 0.86) * tint)
				_cloud(ci, c + Vector2(-r * 0.15, r * 0.19), r * 0.86, Color(0.91, 0.95, 1.0) * tint)
		RAIN:
			_cloud(ci, c + Vector2(0, -r * 0.31), r * 0.90, Color(0.67, 0.78, 0.89) * tint)
			for i in range(3):
				var p := c + Vector2((float(i) - 1.0) * r * 0.46, r * (0.43 if i == 1 else 0.35))
				ci.draw_line(p, p + Vector2(-r * 0.14, r * 0.32), Color(0.41, 0.76, 1.0) * tint, r * 0.14, true)
		STORM:
			_cloud(ci, c + Vector2(0, -r * 0.34), r * 0.90, Color(0.54, 0.64, 0.77) * tint)
			ci.draw_colored_polygon(PackedVector2Array([
				c + Vector2(r * 0.02, 0.0), c + Vector2(-r * 0.32, r * 0.48), c + Vector2(-r * 0.02, r * 0.48),
				c + Vector2(-r * 0.15, r * 0.89), c + Vector2(r * 0.33, r * 0.31), c + Vector2(r * 0.08, r * 0.31),
			]), Color(1.0, 0.80, 0.22) * tint)
		_:
			_cloud(ci, c + Vector2(0.0, -r * 0.38), r * 0.70, Color(0.66, 0.75, 0.84) * tint)
			for i in range(3):
				var y := c.y + r * (0.19 + float(i) * 0.28)
				var inset := r * (0.19 if i == 1 else 0.0)
				ci.draw_line(Vector2(c.x - r * 0.77 + inset, y), Vector2(c.x + r * 0.77 - inset, y), Color(0.86, 0.92, 0.96) * tint, r * 0.12, true)


static func _sun(ci: CanvasItem, c: Vector2, r: float, tint: Color) -> void:
	var col := Color(1.0, 0.79, 0.28) * tint
	for i in range(8):
		var d := Vector2.from_angle(TAU * float(i) / 8.0)
		ci.draw_line(c + d * r * 1.40, c + d * r * 1.87, col, r * 0.20, true)
	ci.draw_circle(c, r, col, true, -1.0, true)


static func _moon(ci: CanvasItem, c: Vector2, r: float, tint: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(25):
		var a := lerpf(PI * 0.32, PI * 1.68, float(i) / 24.0)
		pts.append(c + Vector2.from_angle(a - 0.36) * r)
	for i in range(1, 20):
		var y := lerpf(-0.844, 0.844, float(i) / 20.0)
		var x := 0.535 - 0.79 * sqrt(1.0 - pow(y / 0.844, 2.0))
		pts.append(c + Vector2(x, y).rotated(-0.36) * r)
	ci.draw_colored_polygon(pts, Color(0.87, 0.93, 1.0) * tint)


static func _cloud(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var points := PackedVector2Array()
	for p in _cloud_outline:
		points.append(c + p * r)
	ci.draw_colored_polygon(points, col)


static func _make_cloud_outline() -> PackedVector2Array:
	var curve := Curve2D.new()
	curve.add_point(Vector2(-0.94, 0.19), Vector2.ZERO, Vector2(0, -0.24))
	curve.add_point(Vector2(-0.52, -0.20), Vector2(-0.24, 0), Vector2(0.06, -0.25))
	curve.add_point(Vector2(-0.07, -0.62), Vector2(-0.23, 0), Vector2(0.25, 0))
	curve.add_point(Vector2(0.41, -0.24), Vector2(-0.07, -0.24), Vector2(0.26, -0.05))
	curve.add_point(Vector2(0.94, 0.14), Vector2(0, -0.25), Vector2(0, 0.23))
	curve.add_point(Vector2(0.53, 0.52), Vector2(0.24, 0), Vector2(-0.22, 0))
	curve.add_point(Vector2(-0.53, 0.52), Vector2(0.22, 0), Vector2(-0.22, 0))
	curve.add_point(Vector2(-0.94, 0.19), Vector2(0, 0.22))
	var points := curve.tessellate(4, 6.0)
	points.resize(points.size() - 1)
	return points
