class_name CarGeo
extends RefCounted

# Static geometry of a drawn car (the 2D art mode). Art.car/traffic paint a car
# with ~50 canvas commands — rounded panels via StyleBoxFlat, wheels, glass,
# rims, stripes — so six cars were most of the ~620 draw calls of a race frame
# (O04). Every one of those shapes is fixed for a given appearance, so they are
# tessellated once into a vertex/index soup and submitted as a single triangle
# array: the same shapes in the same order with the same colours, one command
# per car instead of ~50.
#
# Nothing is rasterised ahead of time: the soup keeps the vector shapes, so the
# car stays sharp at any screen density and no texture memory or GPU readback
# is involved (unlike an atlas bake, which would have to be re-rendered per
# appearance and blurred when scaled).
#
# The cache key is the appearance only. Size is left out on purpose: every
# offset in Art.car is linear in w and h, so one build drawn with a scale
# transform reproduces the exact same shapes at any size.

const CACHE_LIMIT := 40
const CORNER_SEGMENTS := 8

static var _cache: Dictionary = {}
static var _fifo: Array = []
static var built_count := 0
static var hit_count := 0

var points := PackedVector2Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()


# --- cache -------------------------------------------------------------------

# The soup for `key`, built by `factory` (a Callable that draws into a fresh
# CarGeo) the first time the appearance is seen.
static func get_geo(key: String, factory: Callable) -> CarGeo:
	if _cache.has(key):
		hit_count += 1
		return _cache[key]
	var geo := CarGeo.new()
	factory.call(geo)
	built_count += 1
	if _fifo.size() >= CACHE_LIMIT:
		_cache.erase(_fifo.pop_front())
	_cache[key] = geo
	_fifo.append(key)
	return geo


static func clear_cache() -> void:
	_cache.clear()
	_fifo.clear()


static func stats() -> Dictionary:
	var tris := 0
	var bytes := 0
	for k in _cache:
		var geo: CarGeo = _cache[k]
		tris += geo.indices.size() / 3
		bytes += geo.indices.size() * 4 + geo.points.size() * 8 + geo.colors.size() * 16
	return {"entries": _cache.size(), "built": built_count, "hits": hit_count,
		"triangles": tris, "kb": bytes / 1024}


# --- drawing surface ---------------------------------------------------------
# The subset of CanvasItem that Art.car and its helpers use. Untyped on the Art
# side, so the same code draws to a CanvasItem or to this recorder.

func is_empty() -> bool:
	return indices.is_empty()


func triangle_count() -> int:
	return indices.size() / 3


func submit(ci: CanvasItem) -> void:
	if indices.is_empty():
		return
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), indices, points, colors)


func draw_circle(pos: Vector2, radius: float, color: Color) -> void:
	if radius <= 0.0:
		return
	var segments := clampi(int(radius * 1.7), 14, 44)
	var base := points.size()
	points.append(pos)
	colors.append(color)
	for i in range(segments):
		var a := TAU * float(i) / float(segments)
		points.append(pos + Vector2(cos(a), sin(a)) * radius)
		colors.append(color)
	for i in range(segments):
		var n := (i + 1) % segments
		indices.append(base)
		indices.append(base + 1 + i)
		indices.append(base + 1 + n)


func draw_line(from: Vector2, to: Vector2, color: Color, width := 1.0, _antialiased := false) -> void:
	var dir := to - from
	if dir.length_squared() < 0.000001:
		return
	var half := maxf(0.5, width * 0.5)
	var n := Vector2(-dir.y, dir.x).normalized() * half
	_quad(from + n, from - n, to - n, to + n, color, color, color, color)


func draw_polygon(pts: PackedVector2Array, cols: PackedColorArray) -> void:
	if pts.size() < 3:
		return
	# Convex fans, which is what the car art draws; the first point is the hub.
	var hub_color: Color = cols[0]
	for i in range(1, pts.size() - 1):
		var c1: Color = cols[i] if i < cols.size() else hub_color
		var c2: Color = cols[i + 1] if i + 1 < cols.size() else hub_color
		_tri(pts[0], hub_color, pts[i], c1, pts[i + 1], c2)


func draw_colored_polygon(pts: PackedVector2Array, color: Color) -> void:
	if pts.size() < 3:
		return
	for i in range(1, pts.size() - 1):
		_tri(pts[0], color, pts[i], color, pts[i + 1], color)


func draw_rect(rect: Rect2, color: Color, _filled := true, _width := -1.0) -> void:
	_quad(rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
		Vector2(rect.position.x, rect.end.y), color, color, color, color)


# StyleBoxFlat only: the car art builds its panels with Art.rr(), which is a
# rounded box with an optional border. Godot paints the background over the
# whole box and the border as a ring along the inside edge, so the same is done
# here to keep translucent borders identical.
func draw_style_box(sb: StyleBox, rect: Rect2) -> void:
	var flat := sb as StyleBoxFlat
	if flat == null or rect.size.x <= 0.5 or rect.size.y <= 0.5:
		return
	var radius := float(flat.corner_radius_top_left)
	if flat.draw_center:
		_round_rect(rect, radius, flat.bg_color)
	var border := float(flat.border_width_left)
	if border > 0.0 and flat.border_color.a > 0.0:
		_round_rect_ring(rect, radius, border, flat.border_color)


# --- shapes ------------------------------------------------------------------

func _tri(a: Vector2, ca: Color, b: Vector2, cb: Color, c: Vector2, cc: Color) -> void:
	if ca.a <= 0.0 and cb.a <= 0.0 and cc.a <= 0.0:
		return
	var base := points.size()
	points.append(a)
	points.append(b)
	points.append(c)
	colors.append(ca)
	colors.append(cb)
	colors.append(cc)
	indices.append(base)
	indices.append(base + 1)
	indices.append(base + 2)


func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2,
		ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	var base := points.size()
	points.append(a)
	points.append(b)
	points.append(c)
	points.append(d)
	colors.append(ca)
	colors.append(cb)
	colors.append(cc)
	colors.append(cd)
	indices.append(base)
	indices.append(base + 1)
	indices.append(base + 2)
	indices.append(base)
	indices.append(base + 2)
	indices.append(base + 3)


# Outline of a rounded rect, counter-clockwise from the top-left corner arc.
func _outline(rect: Rect2, radius: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var r := clampf(radius, 0.0, minf(rect.size.x, rect.size.y) * 0.5)
	var corners := [
		[rect.position + Vector2(r, r), PI, PI * 1.5],                                    # top-left
		[Vector2(rect.position.x + rect.size.x - r, rect.position.y + r), PI * 1.5, TAU],  # top-right
		[rect.end - Vector2(r, r), 0.0, PI * 0.5],                                         # bottom-right
		[Vector2(rect.position.x + r, rect.end.y - r), PI * 0.5, PI],                      # bottom-left
	]
	for corner in corners:
		var centre: Vector2 = corner[0]
		var a0: float = corner[1]
		for i in range(CORNER_SEGMENTS + 1):
			var a := a0 + (PI * 0.5) * float(i) / float(CORNER_SEGMENTS)
			out.append(centre + Vector2(cos(a), sin(a)) * r)
	return out


func _round_rect(rect: Rect2, radius: float, color: Color) -> void:
	if color.a <= 0.0:
		return
	var out := _outline(rect, radius)
	var hub := rect.get_center()
	var base := points.size()
	points.append(hub)
	colors.append(color)
	for p in out:
		points.append(p)
		colors.append(color)
	for i in range(out.size()):
		var n := (i + 1) % out.size()
		indices.append(base)
		indices.append(base + 1 + i)
		indices.append(base + 1 + n)


func _round_rect_ring(rect: Rect2, radius: float, width: float, color: Color) -> void:
	if color.a <= 0.0:
		return
	var outer := _outline(rect, radius)
	var inner := _outline(rect.grow(-width), maxf(0.0, radius - width))
	var base := points.size()
	for p in outer:
		points.append(p)
		colors.append(color)
	for p in inner:
		points.append(p)
		colors.append(color)
	var n := outer.size()
	for i in range(n):
		var j := (i + 1) % n
		indices.append(base + i)
		indices.append(base + n + i)
		indices.append(base + n + j)
		indices.append(base + i)
		indices.append(base + n + j)
		indices.append(base + j)
