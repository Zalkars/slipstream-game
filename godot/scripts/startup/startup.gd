extends CanvasLayer

const MAIN_SCENE := "res://scenes/Main.tscn"
const SAVE_PATH := "user://slipstream.cfg"
const StartupVisual = preload("res://scripts/startup/startup_visual.gd")
const REVEAL_TIME := 2.15
const COVER_HANDOFF_TIME := 2.05

var _visual: StartupVisual
var _retry: Button
var _mounting := false
var _android_cover_released := false


func _ready() -> void:
	set_process(false)
	if DisplayServer.get_name() == "headless":
		call_deferred("_start_headless")
		return
	_visual = StartupVisual.new()
	# Continue the native opening clock instead of replaying the car on handoff.
	if OS.has_feature("android") and Engine.has_singleton("AndroidRuntime"):
		var cover = JavaClassWrapper.wrap("com.godot.game.SlipstreamStartup")
		if cover != null:
			_visual.elapsed = maxf(0.0, float(cover.elapsedSeconds()))
	_visual.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_visual)
	await RenderingServer.frame_post_draw
	_begin_load()


func _release_android_cover() -> void:
	if _android_cover_released:
		return
	_android_cover_released = true
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime"):
		return
	var activity = Engine.get_singleton("AndroidRuntime").getActivity()
	var cover = JavaClassWrapper.wrap("com.godot.game.SlipstreamStartup")
	if activity != null and cover != null:
		cover.dismiss(activity)


# The saved car mode decides whether this session draws the baked 3D cars. A
# friend duel uses them even with the 2D preference, so its code counts as 3D:
# the challenges screen prefetches on top of this when the player opens it.
func _wants_3d_at_start() -> bool:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) != OK:
		return true
	if bool(cf.get_value("display", "cars_3d", true)):
		return true
	return str(cf.get_value("challenge", "incoming_code", "")) != ""


func _begin_load() -> void:
	if _retry != null:
		_retry.hide()
	_visual.failed = false
	# Lamp textures are pure CPU maths: build their pixels on a worker while the
	# logo animates, so the first Game only uploads them.
	Lighting.prewarm_textures_async()
	Asphalt.prewarm_textures_async()
	if ResourceLoader.load_threaded_request(MAIN_SCENE) != OK:
		_show_error()
		return
	# Overlap the expensive one-off work with the scene load: the car atlases
	# decode on the loader threads and the music loop renders on a worker, so
	# neither lands as a stall on the menu's first frames. A session that draws
	# painted 2D cars does not decode them at all: an unclaimed preload keeps
	# 256 MiB of textures resident for as long as it lives.
	var RaceArt = load("res://scripts/race_art.gd")
	if RaceArt != null and _wants_3d_at_start():
		# A preset that does not light the cars never needs the normal atlases.
		RaceArt.preload_pages(RaceArt.saved_normal_maps())
	if Sfx.has_method("prewarm_music"):
		Sfx.prewarm_music()
	set_process(true)


func _process(_delta: float) -> void:
	# Transfer after the car has settled, so two independently sampled moving
	# sprites never overlap during the native/Godot transition.
	if _visual.elapsed >= COVER_HANDOFF_TIME:
		_release_android_cover()
	var progress: Array = []
	match ResourceLoader.load_threaded_get_status(MAIN_SCENE, progress):
		ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			if not progress.is_empty():
				_visual.target_progress = 0.86 * float(progress[0])
		ResourceLoader.THREAD_LOAD_LOADED:
			_visual.target_progress = 0.88
			if _visual.elapsed >= REVEAL_TIME and not _mounting:
				_mounting = true
				set_process(false)
				_mount_game.call_deferred()
		_:
			_show_error()


func _mount_game() -> void:
	var scene := ResourceLoader.load_threaded_get(MAIN_SCENE) as PackedScene
	if scene == null:
		_show_error()
		return
	var main = scene.instantiate()
	main.stagger_startup = true
	if main.has_signal("startup_progress"):
		main.startup_progress.connect(func(value: float) -> void:
			_visual.target_progress = maxf(_visual.target_progress, value))
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	await main.startup_ready
	_visual.target_progress = 1.0
	await RenderingServer.frame_post_draw
	var reveal := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	reveal.tween_property(_visual, "modulate:a", 0.0, 0.40)
	await reveal.finished
	queue_free()


func _start_headless() -> void:
	get_tree().change_scene_to_file(MAIN_SCENE)


func _show_error() -> void:
	set_process(false)
	_mounting = false
	_release_android_cover()
	_visual.failed = true
	if _retry == null:
		_retry = Button.new()
		_retry.text = "ПОВТОРИТЬ"
		_retry.anchor_left = 0.5
		_retry.anchor_right = 0.5
		_retry.anchor_top = 0.87
		_retry.anchor_bottom = 0.87
		_retry.offset_left = -115
		_retry.offset_right = 115
		_retry.offset_bottom = 58
		_retry.pressed.connect(_begin_load)
		_visual.add_child(_retry)
	_retry.show()
