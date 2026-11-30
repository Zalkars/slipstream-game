extends Node

const MainFixture = preload("res://tests/main_without_persistence.gd")
var failures := 0


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func frames() -> void:
	for i in 12:
		await get_tree().process_frame


func _ready() -> void:
	call_deferred("run")


func run() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1080, 2340)
	vp.size_2d_override = Vector2i(720, 1560)
	vp.size_2d_override_stretch = true
	add_child(vp)
	var main := MainFixture.new()
	vp.add_child(main)
	await frames()
	# A narrow intermediate layout makes wrapped-label minimums very tall.
	# Restore the screen while the garage is hidden, as during startup/ads.
	main.garage.offset_right = -400
	await frames()
	main.garage.offset_right = 0
	main.garage.offset_top = 98
	main.show_garage()
	for banner in [98.0, 0.0, 130.0, 98.0]:
		main.garage.offset_top = banner
		for index in Cars.LIST.size():
			main._select_garage_slot(index)
			await frames()
			var stage: Control = main.g_stage
			var content: Control = stage.get_parent()
			var actions: Control = main.g_action.get_parent().get_parent()
			check(stage.size.y >= 240 and stage.size.y <= main.GARAGE_STAGE_HEIGHT,
				"Preview stays bounded after wrapping/banner changes")
			check(content.get_global_rect().end.y <= main.garage.get_global_rect().end.y,
				"Garage content fits the screen")
			check(actions.get_global_rect().end.y <= main.garage.get_global_rect().end.y,
				"Purchase and drive actions stay visible for every car")
	vp.queue_free()
	await get_tree().process_frame
	print("[garage] narrow startup, wrapped labels, banners, all cars: ", "PASS" if failures == 0 else "FAIL")
	get_tree().quit(1 if failures else 0)
