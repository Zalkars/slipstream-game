extends Control

# The launcher, menu and opening animation all use the same approved artwork.
const BODY := preload("res://art/brand/logo_body.png")
const TRAIL := preload("res://art/brand/logo_trail.png")
const CAR := preload("res://art/brand/logo_car.png")
const SHINE := preload("res://scripts/startup/logo_shine.gdshader")
const SOURCE_SIZE := 1254.0
const CAR_SIZE := Vector2(225, 105)
const PARKED := Vector2(962.5, 212.5)
const DRIVE_START := 0.48
const DRIVE_END := 1.78
const SETTLED_TIME := 2.05

var animated := false
var elapsed := 0.0
var _body: TextureRect
var _finish := ShaderMaterial.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Android Canvas uses bilinear sampling for the moving sprite too.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_finish.shader = SHINE
	_body = TextureRect.new()
	_body.texture = BODY
	_body.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_body.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_body.stretch_mode = TextureRect.STRETCH_SCALE
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.material = _finish
	_body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_body)
	set_process(animated)
	_refresh()


func _process(delta: float) -> void:
	elapsed += delta
	_refresh()


func _refresh() -> void:
	var appeared := smoothstep(0.05, 0.65, elapsed) if animated else 1.0
	_finish.set_shader_parameter("reveal", appeared)
	_finish.set_shader_parameter("sweep", lerpf(-0.3, 1.7, clampf((elapsed - 0.55) / 1.45, 0.0, 1.0)) if animated else -1.0)
	queue_redraw()


static func car_position(seconds: float) -> Vector2:
	var t := clampf((seconds - DRIVE_START) / (DRIVE_END - DRIVE_START), 0.0, 1.0)
	t = 1.0 - pow(1.0 - t, 2.3)
	return Vector2(-360, 620).bezier_interpolate(Vector2(120, 230), Vector2(570, 195), PARKED, t)


func _draw() -> void:
	var unit := size / SOURCE_SIZE
	var visible_car := smoothstep(DRIVE_START, DRIVE_START + 0.13, elapsed) if animated else 1.0
	var position_on_path := car_position(elapsed) if animated else PARKED
	var reveal_x := clampf(position_on_path.x - 90.0, 0.0, SOURCE_SIZE) if animated else SOURCE_SIZE
	if not animated or elapsed >= DRIVE_END:
		reveal_x = SOURCE_SIZE
	if reveal_x > 0.0:
		draw_texture_rect_region(TRAIL, Rect2(Vector2.ZERO, Vector2(reveal_x * unit.x, size.y)),
			Rect2(0, 0, reveal_x, SOURCE_SIZE), Color(1, 1, 1, visible_car))
	if animated and elapsed > DRIVE_START and elapsed < DRIVE_END:
		# Brief motion streak follows the actual route and fades before parking.
		var streak := PackedVector2Array()
		for i in range(18):
			var moment := maxf(DRIVE_START, elapsed - 0.20 + float(i) / 17.0 * 0.18)
			streak.append(car_position(moment) * unit)
		var energy := visible_car * (1.0 - smoothstep(1.2, DRIVE_END, elapsed))
		draw_polyline(streak, Color(0.89, 0.12, 0.07, energy * 0.14), 22.0 * unit.x, true)
		draw_polyline(streak, Color(1.0, 0.20, 0.10, energy * 0.65), 5.0 * unit.x, true)
	if visible_car <= 0.0:
		return
	var heading := 0.0
	if animated and elapsed < DRIVE_END:
		heading = (car_position(elapsed + 0.01) - position_on_path).angle()
		heading *= 1.0 - smoothstep(1.35, DRIVE_END, elapsed)
	draw_set_transform(position_on_path * unit, heading, unit)
	draw_texture_rect(CAR, Rect2(-CAR_SIZE * 0.5, CAR_SIZE), false, Color(1, 1, 1, visible_car))
	draw_set_transform(Vector2.ZERO)
