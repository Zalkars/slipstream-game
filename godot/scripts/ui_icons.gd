class_name UiIcons
extends RefCounted

# Menu icons as small vector drawings, rasterised once per size at the
# screen's real pixel density and drawn pixel-aligned. Canvas primitives left
# polygon edges jagged and thin strokes smeared across pixels on phones,
# where one UI unit spans 1.5 device pixels or more.
#
# Monochrome icons are drawn white and tinted with modulate; "coin" keeps its
# own colours. Shapes live on a 32-unit grid with one stroke weight.


static var _cache: Dictionary = {}
static var _failed := false


static func has(kind: String) -> bool:
	return not _body(kind).is_empty()


# Draws `kind` fitted into `rect` (centred square) on `ci`. False when the
# icon cannot be rasterised, so the caller can fall back to its own drawing.
static func draw(ci: CanvasItem, kind: String, rect: Rect2, tint := Color.WHITE) -> bool:
	var side := minf(rect.size.x, rect.size.y)
	if side <= 0.0:
		return true
	var square := Rect2(rect.position + (rect.size - Vector2(side, side)) * 0.5, Vector2(side, side))
	var density := pixel_density(ci)
	var pixels := maxi(8, roundi(side * density))
	var texture := texture_for(kind, pixels)
	if texture == null:
		return false
	# Land the texture on whole device pixels so it is not resampled.
	var device := ci.get_viewport().get_final_transform() * ci.get_global_transform_with_canvas()
	var scale := absf(device.get_scale().x)
	if scale > 0.0:
		var origin := device * square.position
		square.position += (origin.round() - origin) / scale
	square.size = Vector2(pixels, pixels) / maxf(density, 0.001)
	ci.draw_texture_rect(texture, square, false, tint)
	return true


# Device pixels per UI unit, without the item's own (animated) scale.
static func pixel_density(ci: CanvasItem) -> float:
	if not ci.is_inside_tree():
		return 1.0
	var transform := ci.get_viewport().get_final_transform() * ci.get_canvas_transform()
	return maxf(0.25, absf(transform.get_scale().x))


static func texture_for(kind: String, pixels: int) -> Texture2D:
	var key := "%s@%d" % [kind, pixels]
	if _cache.has(key):
		return _cache[key]
	var body := _body(kind)
	if body.is_empty() or _failed:
		return null
	var svg := "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"32\" height=\"32\" viewBox=\"0 0 32 32\">%s</svg>" % body
	var image := Image.new()
	if image.load_svg_from_string(svg, float(pixels) / 32.0) != OK:
		_failed = true
		push_warning("UiIcons: SVG rasteriser unavailable, icons are hidden")
		return null
	var texture := ImageTexture.create_from_image(image)
	_cache[key] = texture
	return texture


static func _body(kind: String) -> String:
	match kind:
		"play":
			return "<path d=\"M10.6 7.4 24.6 16 10.6 24.6Z\" fill=\"#fff\" %s/>" % _soft(3)
		"play_ring":
			return "<circle cx=\"16\" cy=\"16\" r=\"14.5\" %s stroke-opacity=\".56\"/>" % _line(2) \
				+ "<path d=\"M13 10.6 21.4 16 13 21.4Z\" fill=\"#fff\" %s/>" % _soft(2.2)
		"pause":
			return "<rect x=\"9.5\" y=\"8\" width=\"4.6\" height=\"16\" rx=\"1.8\" fill=\"#fff\"/>" \
				+ "<rect x=\"17.9\" y=\"8\" width=\"4.6\" height=\"16\" rx=\"1.8\" fill=\"#fff\"/>"
		"back":
			return "<path d=\"M25 16H7.5M14.5 8.5 7 16l7.5 7.5\" %s/>" % _line(2.8)
		"previous":
			return "<path d=\"M19.5 7.5 11 16l8.5 8.5\" %s/>" % _line(3)
		"next", "chevron":
			return "<path d=\"M12.5 7.5 21 16l-8.5 8.5\" %s/>" % _line(3)
		"swipe":
			return "<path d=\"M5 16h22M10 11l-5 5 5 5M22 11l5 5-5 5\" %s/>" % _line(2.6)
		"grid", "catalog":
			var cells := ""
			for at in [Vector2(5, 5), Vector2(17.5, 5), Vector2(5, 17.5), Vector2(17.5, 17.5)]:
				cells += "<rect x=\"%s\" y=\"%s\" width=\"9.5\" height=\"9.5\" rx=\"2.6\" fill=\"#fff\"/>" % [at.x, at.y]
			return cells
		"trophy":
			return "<path d=\"M10 5.5h12v6.5a6 6 0 0 1-12 0Z\" fill=\"#fff\" %s/>" % _soft(1.4) \
				+ "<path d=\"M10 8H7.2a3.4 3.4 0 0 0 3.6 6.2M22 8h2.8a3.4 3.4 0 0 1-3.6 6.2\" %s/>" % _line(2.2) \
				+ "<path d=\"M16 18v4.5\" %s/>" % _line(3) \
				+ "<rect x=\"10.5\" y=\"22.5\" width=\"11\" height=\"4\" rx=\"1.6\" fill=\"#fff\"/>"
		"garage":
			return "<path d=\"M4.5 14 16 5.5 27.5 14\" %s/>" % _line(2.6) \
				+ "<path d=\"M8 11.6V26.5M24 11.6V26.5\" %s/>" % _line(2.6) \
				+ "<path d=\"M11 15.4h10V26.5H11ZM12.6 18.4h6.8v1.5h-6.8ZM12.6 21.9h6.8v1.5h-6.8Z\" fill=\"#fff\" fill-rule=\"evenodd\"/>"
		"gear":
			return "<path d=\"%s\" fill=\"#fff\" fill-rule=\"evenodd\" %s/>" % [_gear_path(), _soft(1.2)]
		"info":
			return "<circle cx=\"16\" cy=\"16\" r=\"12.4\" %s/>" % _line(2.6) \
				+ "<circle cx=\"16\" cy=\"10.4\" r=\"1.9\" fill=\"#fff\"/>" \
				+ "<path d=\"M16 15v7.6\" %s/>" % _line(2.8)
		"help":
			return "<circle cx=\"16\" cy=\"16\" r=\"12.4\" %s/>" % _line(2.6) \
				+ "<path d=\"M12.4 12.6a3.7 3.7 0 1 1 5.4 3.3c-1.2.6-1.8 1.3-1.8 2.6v.4\" %s/>" % _line(2.6) \
				+ "<circle cx=\"16\" cy=\"22.6\" r=\"1.8\" fill=\"#fff\"/>"
		"flag":
			var cloth := "M9.5 6.6c2.9-1.7 5.6-1.7 7.9 0s4.9 1.7 7.6 0v10.8c-2.7 1.7-5.3 1.7-7.6 0s-5-1.7-7.9 0Z"
			var squares := ""
			for row in range(3):
				for col in range(4):
					if (row + col) % 2 == 0:
						squares += "<rect x=\"%s\" y=\"%s\" width=\"3.9\" height=\"3.9\"/>" % [9.5 + col * 3.9, 4.6 + row * 3.9]
			return "<defs><clipPath id=\"c\"><path d=\"%s\"/></clipPath></defs>" % cloth \
				+ "<path d=\"%s\" fill=\"#fff\" fill-opacity=\".32\"/>" % cloth \
				+ "<g clip-path=\"url(#c)\" fill=\"#fff\">%s</g>" % squares \
				+ "<path d=\"M8.4 5.2v22\" %s/>" % _line(2.6)
		"bolt":
			return "<path d=\"M18.6 4 8 18.2h7.2L13.6 28 24.2 13.4H17Z\" fill=\"#fff\" %s/>" % _soft(1.4)
		"badge":
			return "<circle cx=\"16\" cy=\"16\" r=\"15.45\" fill=\"#fff\" fill-opacity=\".15\" stroke=\"#fff\" stroke-opacity=\".38\" stroke-width=\"1.1\"/>"
		"coin":
			return "<circle cx=\"16\" cy=\"17\" r=\"14.6\" fill=\"#000\" fill-opacity=\".32\"/>" \
				+ "<circle cx=\"16\" cy=\"16\" r=\"14.6\" fill=\"#7a4a06\"/>" \
				+ "<circle cx=\"16\" cy=\"16\" r=\"13.3\" fill=\"#f4be3c\"/>" \
				+ "<path d=\"M5.4 13.2A11 11 0 0 1 13 5.3\" fill=\"none\" stroke=\"#ffe792\" stroke-width=\"2\" stroke-linecap=\"round\"/>" \
				+ "<circle cx=\"16\" cy=\"16\" r=\"9.6\" fill=\"#e5a01f\"/>" \
				+ "<path d=\"M6.6 16a9.4 9.4 0 0 1 18.8 0\" fill=\"none\" stroke=\"#a8680a\" stroke-width=\"1.4\"/>" \
				+ "<path d=\"M24.9 17.4a9 9 0 0 1-17.8 0\" fill=\"none\" stroke=\"#ffe792\" stroke-opacity=\".8\" stroke-width=\"1\"/>" \
				+ "<path d=\"%s\" fill=\"#a8680a\" transform=\"translate(0 1)\"/>" % _star_path(Vector2(16, 16.2), 6.7, 2.9) \
				+ "<path d=\"%s\" fill=\"#fff1b0\" stroke=\"#fff1b0\" stroke-width=\".6\" stroke-linejoin=\"round\"/>" % _star_path(Vector2(16, 16.2), 6.7, 2.9)
	return ""


static func _line(width: float) -> String:
	return "fill=\"none\" stroke=\"#fff\" stroke-width=\"%s\" stroke-linecap=\"round\" stroke-linejoin=\"round\"" % width


# Filled shapes get a thin stroke in the same colour to round their corners.
static func _soft(width: float) -> String:
	return "stroke=\"#fff\" stroke-width=\"%s\" stroke-linejoin=\"round\"" % width


static func _gear_path() -> String:
	var d := ""
	var teeth := 8
	for i in range(teeth):
		var angle := TAU * float(i) / float(teeth)
		for corner in [[-0.36, 10.4], [-0.2, 13.4], [0.2, 13.4], [0.36, 10.4]]:
			var p := Vector2(16, 16) + Vector2.from_angle(angle + float(corner[0])) * float(corner[1])
			d += ("M" if d.is_empty() else "L") + "%.2f %.2f" % [p.x, p.y]
		var valley := Vector2(16, 16) + Vector2.from_angle(angle + PI / float(teeth)) * 10.4
		d += "L%.2f %.2f" % [valley.x, valley.y]
	d += "Z"
	# Hub hole, cut out by the even-odd rule.
	d += "M20.4 16a4.4 4.4 0 1 0-8.8 0a4.4 4.4 0 1 0 8.8 0Z"
	return d


static func _star_path(center: Vector2, outer: float, inner: float) -> String:
	var d := ""
	for i in range(10):
		var p := center + Vector2.from_angle(-PI * 0.5 + PI * float(i) / 5.0) * (outer if i % 2 == 0 else inner)
		d += ("M" if i == 0 else "L") + "%.2f %.2f" % [p.x, p.y]
	return d + "Z"
