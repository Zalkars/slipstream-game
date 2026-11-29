extends SceneTree

# Production exports from the approved artwork. Run with Godot --headless --path
# godot --script ../tools/bake_brand.gd. The master is never modified.
const ROOT := "res://art/brand/"
const CAR_RECT := Rect2i(850, 160, 225, 105)
# The car ends above the S (whose top edge starts at y=263). Keep its entire
# area out of the fixed layers, including mirrors and antialiased edge pixels.
const CAR_AREA := Rect2i(865, 160, 210, 101)
var _rear_outline := PackedVector2Array([
	Vector2(877, 176), Vector2(921, 176), Vector2(921, 252), Vector2(893, 253),
	Vector2(871, 244), Vector2(865, 227), Vector2(867, 204), Vector2(872, 190),
])
var _failed := false


func _initialize() -> void:
	_bake.call_deferred()


func _bake() -> void:
	var master := Image.load_from_file(ProjectSettings.globalize_path(ROOT + "icon_master.png"))
	if master == null or master.get_size() != Vector2i(1254, 1254):
		push_error("Expected the approved 1254 x 1254 brand master")
		quit(1)
		return
	master.convert(Image.FORMAT_RGBA8)
	var logo := Image.create(1254, 1254, false, Image.FORMAT_RGBA8)
	var body := Image.create(1254, 1254, false, Image.FORMAT_RGBA8)
	var trail := Image.create(1254, 1254, false, Image.FORMAT_RGBA8)
	var car := Image.create(CAR_RECT.size.x, CAR_RECT.size.y, false, Image.FORMAT_RGBA8)
	var car_mask := _car_mask(master)
	var ribbon_mask := Image.new()
	if ribbon_mask.load_svg_from_string(FileAccess.get_file_as_string(ROOT + "lower_ribbons_mask.svg")) != OK:
		push_error("Cannot load the lower ribbon coverage mask")
		quit(1)
		return
	for y in range(1254):
		for x in range(1254):
			var pixel := master.get_pixel(x, y)
			var brightness := maxf(pixel.r, maxf(pixel.g, pixel.b))
			# Key the charcoal canvas, retaining the original colour and bevel.
			pixel.a = smoothstep(0.22, 0.52, brightness)
			if pixel.r > pixel.g * 1.6 and pixel.r > pixel.b * 1.6:
				pixel.a = smoothstep(0.42, 0.65, brightness)
				# Shading is colour, not transparency. Preserve the whole dark
				# lower corner using its silhouette, including the narrow tips.
				pixel.a = maxf(pixel.a, ribbon_mask.get_pixel(x, y).a)
				# The approved canvas has an atmospheric wake here, not a solid
				# logo stroke. Keep it in the opaque icon, out of the UI cutout.
				if y >= 395 and y < 630:
					pixel.a = 0.0
			if CAR_AREA.has_point(Vector2i(x, y)):
				pixel.a = car_mask.get_pixel(x - CAR_RECT.position.x, y - CAR_RECT.position.y).a
				if pixel.a > 0.0:
					car.set_pixel(x - CAR_RECT.position.x, y - CAR_RECT.position.y, pixel)
					logo.set_pixel(x, y, pixel)
				continue
			if pixel.a <= 0.0:
				continue
			logo.set_pixel(x, y, pixel)
			if y < 410 and pixel.r > pixel.g * 1.6 and pixel.r > pixel.b * 1.6:
				trail.set_pixel(x, y, pixel)
			else:
				body.set_pixel(x, y, pixel)
	_save(logo, ROOT + "logo.png")
	_save(body, ROOT + "logo_body.png")
	_save(trail, ROOT + "logo_trail.png")
	_save(car, ROOT + "logo_car.png")
	var boot := logo.duplicate() as Image
	boot.resize(432, 432, Image.INTERPOLATE_LANCZOS)
	_save(boot, ROOT + "boot_logo.png")
	for edge in [192, 432]:
		var icon := master.duplicate() as Image
		icon.resize(edge, edge, Image.INTERPOLATE_LANCZOS)
		_save(icon, "res://icons/icon_%d.png" % edge)
	var store_icon := master.duplicate() as Image
	store_icon.resize(512, 512, Image.INTERPOLATE_LANCZOS)
	_save(store_icon, "res://../docs/rustore/icon_512.png")
	var foreground := Image.create(432, 432, false, Image.FORMAT_RGBA8)
	var safe_mark := logo.duplicate() as Image
	# 55 dp canvas keeps even the lower-left sweep inside the 66 dp safe circle.
	safe_mark.resize(220, 220, Image.INTERPOLATE_LANCZOS)
	foreground.blit_rect(safe_mark, Rect2i(0, 0, 220, 220), Vector2i(106, 106))
	_save(foreground, "res://icons/icon_fg_432.png")
	var background := Image.create(432, 432, false, Image.FORMAT_RGBA8)
	background.fill(Color("#101216"))
	_save(background, "res://icons/icon_bg_432.png")
	print("[brand] icon, adaptive layers, store icon, logo, animation layers: exported")
	quit.call_deferred(1 if _failed else 0)


func _car_mask(master: Image) -> Image:
	var mask := Image.create(CAR_RECT.size.x, CAR_RECT.size.y, false, Image.FORMAT_RGBA8)
	var exterior := PackedByteArray()
	exterior.resize(CAR_RECT.size.x * CAR_RECT.size.y)
	for y in range(CAR_RECT.size.y):
		for x in range(CAR_RECT.size.x):
			var source := CAR_RECT.position + Vector2i(x, y)
			if not CAR_AREA.has_point(source):
				continue
			# Trim the attached upper trail off the curved rear bumper only.
			if source.x < 880 and not Geometry2D.is_point_in_polygon(Vector2(source), _rear_outline):
				continue
			var color := master.get_pixelv(source)
			var red := color.r - maxf(color.g, color.b)
			mask.set_pixel(x, y, Color(1, 1, 1, smoothstep(0.055, 0.11, red)))
	# Flood only the exterior; the black windows enclosed by the red outline
	# remain fully opaque, without guessing the car's silhouette with a polygon.
	var queue: Array[Vector2i] = [Vector2i.ZERO]
	exterior[0] = 1
	var index := 0
	while index < queue.size():
		var point := queue[index]
		index += 1
		for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = point + direction
			if not Rect2i(Vector2i.ZERO, CAR_RECT.size).has_point(next):
				continue
			var offset := next.y * CAR_RECT.size.x + next.x
			if exterior[offset] == 0 and mask.get_pixelv(next).a < 0.5:
				exterior[offset] = 1
				queue.append(next)
	for y in range(CAR_RECT.size.y):
		for x in range(CAR_RECT.size.x):
			if exterior[y * CAR_RECT.size.x + x] == 0:
				mask.set_pixel(x, y, Color.WHITE)
	return mask


func _save(image: Image, path: String) -> void:
	var error := image.save_png(ProjectSettings.globalize_path(path))
	if error != OK:
		push_error("Brand export failed: " + path)
		_failed = true
