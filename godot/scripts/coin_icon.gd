class_name CoinIcon
extends Control

# Gold coin with a raised rim, a recessed face and an embossed star, drawn
# by UiIcons at the screen's pixel density (canvas drawing as a fallback).

const RIM_DARK := Color("#7a4a06")
const RIM := Color("#f4be3c")
const RIM_LIGHT := Color("#ffe792")
const FACE := Color("#e5a01f")
const FACE_SHADE := Color("#a8680a")
const STAR := Color("#fff1b0")


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(30, 30)


func _draw() -> void:
	if UiIcons.draw(self, "coin", Rect2(Vector2.ZERO, size)):
		return
	var c := (size * 0.5).round()
	var r := floorf(minf(size.x, size.y) * 0.5) - 0.5
	if r <= 2.0:
		return
	draw_circle(c + Vector2(0.0, maxf(1.0, r * 0.10)), r, Color(0, 0, 0, 0.32), true, -1.0, true)
	draw_circle(c, r, RIM_DARK, true, -1.0, true)
	draw_circle(c, r - maxf(1.0, r * 0.09), RIM, true, -1.0, true)
	# Light from the top left catches the upper rim.
	draw_arc(c, r * 0.83, PI * 1.05, PI * 1.75, 20, RIM_LIGHT, maxf(1.0, r * 0.14), true)
	var face := r * 0.66
	draw_circle(c, face, FACE, true, -1.0, true)
	draw_arc(c, face, PI * 1.0, PI * 2.0, 24, FACE_SHADE, maxf(1.0, r * 0.10), true)
	draw_arc(c, face, 0.15, PI - 0.15, 24, Color(RIM_LIGHT, 0.8), maxf(1.0, r * 0.07), true)
	var star := _star(c + Vector2(0, r * 0.02), face * 0.70, face * 0.30)
	var shadow := star.duplicate()
	for i in shadow.size():
		shadow[i] += Vector2(0, maxf(1.0, r * 0.07))
	draw_colored_polygon(shadow, FACE_SHADE)
	draw_colored_polygon(star, STAR)
	draw_polyline(star + PackedVector2Array([star[0]]), STAR, 1.0, true)


func _star(center: Vector2, outer: float, inner: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(10):
		var angle := -PI * 0.5 + PI * float(i) / 5.0
		points.append(center + Vector2(cos(angle), sin(angle)) * (outer if i % 2 == 0 else inner))
	return points
