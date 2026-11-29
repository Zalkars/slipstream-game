extends Control

const LogoMark = preload("res://scripts/startup/logo_mark.gd")
const DISPLAY_FONT := preload("res://fonts/Orbitron.ttf")
const UI_FONT := preload("res://fonts/Rajdhani-SemiBold.ttf")
const CENTER := Vector2(360, 780)
const CRIMSON := Color("#e23b30")
const TITLE := "SLIPSTREAM"
const TITLE_SIZE := 63
const TITLE_TRACKING := 2.0

var elapsed := 0.0
var target_progress := 0.0
var failed := false
var _progress := 0.0
var _font := FontVariation.new()
var _halo := GradientTexture2D.new()
var _glyph_widths := PackedFloat32Array()
var _title_left := 0.0
var _logo: Control


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_font.base_font = DISPLAY_FONT
	_font.variation_opentype = {"wght": 850.0}
	var title_width := 0.0
	for ch in TITLE:
		var width := _font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_SIZE).x + TITLE_TRACKING
		_glyph_widths.append(width)
		title_width += width
	_title_left = (720.0 - title_width + TITLE_TRACKING) * 0.5
	_logo = LogoMark.new()
	_logo.animated = true
	_logo.elapsed = elapsed
	add_child(_logo)
	_logo.set_process(false)
	var light := Gradient.new()
	light.offsets = PackedFloat32Array([0.0, 0.28, 0.65, 1.0])
	light.colors = PackedColorArray([Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.44), Color(1, 1, 1, 0.10), Color(1, 1, 1, 0)])
	_halo.gradient = light
	_halo.width = 128
	_halo.height = 128
	_halo.fill = GradientTexture2D.FILL_RADIAL
	_halo.fill_from = Vector2(0.5, 0.5)
	_halo.fill_to = Vector2(1.0, 0.5)


func _process(delta: float) -> void:
	elapsed += delta
	# Use a single clock even when the native Android cover was visible first.
	_logo.elapsed = elapsed
	_logo._refresh()
	_progress = move_toward(_progress, target_progress, delta * 2.7)
	queue_redraw()


func _draw() -> void:
	var scale_factor := minf(size.x / 720.0, size.y / 1560.0)
	draw_rect(Rect2(Vector2.ZERO, size), Color("#0a0c10"))
	draw_set_transform(size * 0.5 - CENTER * scale_factor, 0, Vector2.ONE * scale_factor)
	_logo.position = size * 0.5 + Vector2(-300, -412) * scale_factor
	_logo.size = Vector2(600, 600) * scale_factor
	_paint_metal()
	_paint_wordmark()
	_paint_progress()


func _paint_metal() -> void:
	var canvas := Rect2(0, 0, 720, 1560)
	_gradient(canvas, Color("#141b29"), Color("#0a0c10"))
	for i in range(6):
		var shift := float(i) * 172.0 - 260.0
		var exposure := 0.024 + 0.012 * sin(elapsed * 0.9 + i * 1.13)
		_strip(shift, 107.0, Color(0.42, 0.51, 0.66, exposure))
		_strip(shift + 108.0, 1.8, Color(0.53, 0.64, 0.80, exposure * 1.8))
	var sweep := fposmod(elapsed * 770.0 + 270.0, 1720.0) - 570.0
	var power := smoothstep(0.04, 0.30, elapsed)
	for i in range(9):
		var width := 16.0 + float(i) * 12.0
		_strip(sweep - width * 0.5, width, Color(0.80, 0.15, 0.10, power * 0.024))
	_strip(sweep, 2.0, Color(1.0, 0.38, 0.28, power * 0.54))
	var spark := Vector2(sweep + 334.0, 645.0)
	draw_texture_rect(_halo, Rect2(spark - Vector2(260, 104), Vector2(520, 208)), false, Color(1.0, 0.20, 0.12, 0.16 * power))
	for i in range(15):
		var travel := fposmod(elapsed * (260.0 + float(i % 4) * 75.0) + float(i) * 103.0, 1740.0)
		var p := Vector2(float((i * 137 + 16) % 1020) - 140.0 + travel * 0.34, 1440.0 - travel)
		var direction := Vector2(0.34, -1.0)
		var a := power * (0.06 + float(i % 3) * 0.05)
		draw_line(p, p - direction * (25.0 + float(i % 5) * 28.0), Color(0.74, 0.83, 1.0, a), 1.5, true)
	_gradient(Rect2(0, 1070, 720, 490), Color(0.04, 0.045, 0.055, 0), Color("#0a0c10"))


func _paint_wordmark() -> void:
	var x := _title_left
	for i in range(TITLE.length()):
		var reveal := smoothstep(0.85 + i * 0.035, 1.23 + i * 0.035, elapsed)
		var y := 997.0 + (1.0 - reveal) * 18.0
		var tint := Color("#f1f3f6").lerp(CRIMSON, (1.0 - reveal) * 0.9)
		draw_string(_font, Vector2(x, y), TITLE[i], HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_SIZE, Color(tint, reveal))
		x += _glyph_widths[i]


func _paint_progress() -> void:
	var fade := smoothstep(0.45, 0.90, elapsed)
	var line := Rect2(249, 1300, 222, 2)
	draw_rect(line, Color(0.47, 0.53, 0.62, 0.25 * fade))
	draw_rect(Rect2(line.position, Vector2(line.size.x * _progress, line.size.y)), Color(CRIMSON, fade))
	var glint := line.position.x + line.size.x * _progress
	if not failed and fade > 0.0:
		draw_line(Vector2(glint - 11.0, 1301), Vector2(glint + 3.0, 1301), Color(1.0, 0.68, 0.52, fade * 0.72), 2.0, true)
	var label := "НЕ УДАЛОСЬ ЗАГРУЗИТЬ ИГРУ" if failed else "З А Г Р У З К А"
	draw_string(UI_FONT, Vector2(0, 1280), label, HORIZONTAL_ALIGNMENT_CENTER, 720, 19, Color(0.72, 0.77, 0.84, fade))


func _gradient(rect: Rect2, top: Color, bottom: Color) -> void:
	draw_polygon(PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
		Vector2(rect.position.x, rect.end.y)]), PackedColorArray([top, top, bottom, bottom]))


func _strip(x: float, width: float, tint: Color) -> void:
	var clear := Color(tint, 0.0)
	draw_polygon(PackedVector2Array([Vector2(x + 570.0, 0), Vector2(x + 570.0 + width, 0),
		Vector2(x + width, 1560), Vector2(x, 1560)]), PackedColorArray([clear, clear, tint, tint]))
