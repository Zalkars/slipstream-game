class_name CarBuild
extends RefCounted

# One garage silhouette is around 250 ms of procedural geometry, which is far
# more than a frame. The build therefore runs on the worker pool while the
# stage keeps showing the previous car, and the finished root is adopted from
# the main thread when it lands.
#
# Only the silhouette is built here. Paint, stripes, cargo and accent are
# applied by CarModel when the root is adopted, so one build serves every car
# of that silhouette.
#
# The builder script is passed in by the caller: this file must not reference
# car_model.gd directly, or the two scripts form a load cycle.

# Finished builds nobody has claimed yet. Three covers the car on screen plus
# its neighbours in the carousel; the oldest is dropped beyond that.
const KEEP_READY := 3

static var _mutex := Mutex.new()
static var _running: Dictionary = {}  # silhouette -> started usec
static var _ready: Dictionary = {}    # silhouette -> variant dictionary
static var _order: Array = []         # silhouettes in _ready, oldest first
static var _tasks: Array = []         # worker pool task ids still queued
static var _interest := ""            # silhouette the stage is waiting for
static var _stopping := false


# The silhouette on screen (or on its way there) is never dropped: a prefetch
# that finished earlier must not throw away the build the user is waiting for.
static func set_interest(sil: String) -> void:
	_mutex.lock()
	_interest = sil
	_mutex.unlock()


static func request(script: Script, sil: String, paint: Color, stripe_on: bool,
		stripe: Color) -> void:
	if sil.is_empty() or _stopping:
		return
	_mutex.lock()
	var busy := _ready.has(sil) or _running.has(sil)
	if not busy:
		_running[sil] = Time.get_ticks_usec()
	_mutex.unlock()
	if busy:
		return
	var job := func() -> void: _build(script, sil, paint, stripe_on, stripe)
	var id := WorkerThreadPool.add_task(job, false, "garage car " + sil)
	_mutex.lock()
	_tasks.append(id)
	_mutex.unlock()


static func is_pending(sil: String) -> bool:
	_mutex.lock()
	var busy := _running.has(sil)
	_mutex.unlock()
	return busy


# How long the silhouette has been building, in seconds. A stuck worker is
# caught with this instead of leaving the stage empty forever.
static func wait_seconds(sil: String) -> float:
	_mutex.lock()
	var since: int = int(_running.get(sil, 0))
	_mutex.unlock()
	if since == 0:
		return 0.0
	return float(Time.get_ticks_usec() - since) / 1000000.0


# Main thread: the finished build for a silhouette, or an empty dictionary.
static func take(sil: String) -> Dictionary:
	_mutex.lock()
	var v: Dictionary = _ready.get(sil, {})
	if not v.is_empty():
		_ready.erase(sil)
		_order.erase(sil)
	_mutex.unlock()
	return v


# Main thread: drops builds nobody asked for. Freeing nodes happens here so the
# worker threads never free a root a frame might be drawing.
static func pump() -> void:
	var drop: Array = []
	var keep: Array = []
	_mutex.lock()
	while _order.size() > KEEP_READY:
		var sil: String = _order.pop_front()
		if sil == _interest:
			keep.append(sil)
			continue
		if _ready.has(sil):
			drop.append(_ready[sil])
			_ready.erase(sil)
	for sil: String in keep:
		_order.push_front(sil)
	_mutex.unlock()
	for v: Dictionary in drop:
		var root: Node = v.get("root", null)
		if root != null and is_instance_valid(root):
			root.free()


# Called when the game is closing: the engine waits for pool tasks before it
# tears the scene down, so every task has to return promptly. Workers stop
# between build steps; anything they produced and nobody claimed is dropped.
static func shutdown() -> void:
	_mutex.lock()
	_stopping = true
	var ids := _tasks.duplicate()
	var drop: Array = _ready.values()
	_tasks.clear()
	_ready.clear()
	_order.clear()
	_running.clear()
	_mutex.unlock()
	for id: int in ids:
		WorkerThreadPool.wait_for_task_completion(id)
	for v: Dictionary in drop:
		var root: Node = v.get("root", null)
		if root != null and is_instance_valid(root):
			root.free()


static func _build(script: Script, sil: String, paint: Color, stripe_on: bool,
		stripe: Color) -> void:
	var model: Node = script.new()
	var root := Node3D.new()
	root.name = "Car_" + sil
	var steps: Array = model.build_steps(sil, paint, stripe_on, stripe, root)
	for step: Callable in steps:
		if _stopping:
			# Closing: drop the half-built root here, where nothing else can be
			# looking at it, and let the model go.
			root.free()
			model.free()
			_mutex.lock()
			_running.erase(sil)
			_mutex.unlock()
			return
		step.call()
	var v: Dictionary = model.variant_data(root)
	model.free()
	_mutex.lock()
	_running.erase(sil)
	_ready[sil] = v
	_order.append(sil)
	_mutex.unlock()
