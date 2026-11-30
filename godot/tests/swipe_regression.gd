extends Node

var failures := 0


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func contact(game: Game, down: bool, pos: Vector2, id := 1, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.pressed = down
	event.position = pos
	event.canceled = canceled
	game._unhandled_input(event)


func drag(game: Game, pos: Vector2, id := 1) -> void:
	var event := InputEventScreenDrag.new()
	event.index = id
	event.position = pos
	game._unhandled_input(event)


func hold(game: Game, seconds: float, fps := 60) -> void:
	for frame in roundi(seconds * fps):
		game._update_swipe_hold(1.0 / fps)


func _ready() -> void:
	var game := Game.new()
	game.use_3d_cars = false
	game.use_session_audio = false
	add_child(game)
	game.set_process(false)
	game.control_mode = "swipe"
	for fps in [30, 60, 120, 144]:
		game.start_run()
		game.lane = 0
		contact(game, true, Vector2(200, 900))
		drag(game, Vector2(233, 900))
		check(game.lane == 1, "Side swipe turns immediately")
		hold(game, 0.2, fps)
		check(game.lane == 1, "A short hold stays in the next lane")
		hold(game, 0.15, fps)
		check(game.lane == 2, "Holding repeats without further drag events")
		hold(game, 0.2, fps)
		check(game.lane == 3, "Holding carries the target through multiple lanes")
		hold(game, 0.5, fps)
		check(game.lane == 3, "Held swipe stays within the road")
		contact(game, false, Vector2(233, 900))
		game.lane = 1
		hold(game, 0.5, fps)
		check(game.lane == 1, "Release stops repeat")

	game.start_run()
	contact(game, true, Vector2(200, 900))
	drag(game, Vector2(210, 1000))
	check(game.braking, "Downward swipe engages braking")
	# Horizontal travel is relative to the brake point, not the first touch.
	drag(game, Vector2(243, 1000))
	check(game.braking and game.lane == 2, "L-shaped gesture steers while still braking")
	drag(game, Vector2(243, 1001))
	check(game.lane == 2, "Drag jitter does not add extra turns")
	hold(game, 0.35)
	check(game.braking and game.lane == 3, "Side hold repeats while braking")
	drag(game, Vector2(210, 1000))
	hold(game, 0.5)
	check(game.braking and game.lane == 3, "Returning to centre stops steering and keeps the brake")
	drag(game, Vector2(177, 1000))
	check(game.braking and game.lane == 2, "Direction can reverse without releasing the brake")
	contact(game, false, Vector2(177, 1000), 2)
	drag(game, Vector2(500, 1000), 2)
	check(game.braking and game.lane == 2, "Another finger cannot steer or release the gesture")
	contact(game, false, Vector2(177, 1000), 1, true)
	hold(game, 0.5)
	check(not game.braking and game.lane == 2 and game._swipe_side == 0, "Cancellation clears brake and held direction")

	for reset in ["pause", "mode", "stop", "crash"]:
		game.start_run()
		game.control_mode = "swipe"
		contact(game, true, Vector2(200, 900))
		drag(game, Vector2(200, 1000))
		drag(game, Vector2(240, 1000))
		var lane := game.lane
		match reset:
			"pause": game.paused = true
			"mode": game.control_mode = "buttons"
			"stop": game.stop_run()
			"crash": game.crashed = true
		hold(game, 0.5)
		check(game.lane == lane and not game.braking and game._swipe_side == 0, "Lifecycle resets swipe: " + reset)
		game.paused = false
		game.crashed = false

	game.start_run()
	game.control_mode = "swipe"
	contact(game, true, Vector2(200, 900))
	drag(game, Vector2(240, 900))
	drag(game, Vector2(200, 900))
	hold(game, 0.5)
	check(game.lane == 2, "Neutral stops a horizontal hold")
	drag(game, Vector2(160, 900))
	check(game.lane == 1, "Horizontal swipe can rearm after neutral")
	game.reset_swipe()
	game.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	print("[swipe] brake/steer, hold, reverse, ownership, lifecycle, FPS: ", "PASS" if failures == 0 else "FAIL")
	get_tree().quit(1 if failures else 0)
