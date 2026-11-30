extends Node

# The nitro button reports the real charge instantly, but draws it as a ring
# that burns down over a fraction of a second. A single tap spends one charge,
# a double tap burns the rest, and both must read as fuel leaving the tank.

var failures := 0


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func step(button: NitroButton, seconds: float, fps := 60) -> void:
	for i in range(int(round(seconds * float(fps)))):
		button._process(1.0 / float(fps))


func settle(button: NitroButton, fps := 60) -> void:
	step(button, 0.6, fps)


func drain_sample(fps: int, seconds: float) -> float:
	var button := NitroButton.new()
	add_child(button)
	button.set_process(false)
	button.set_charge(1.0)
	settle(button, fps)
	button.set_charge(0.0)
	step(button, seconds, fps)
	var shown := button.shown_charge
	button.free()
	return shown


func _ready() -> void:
	call_deferred("run")


func run() -> void:
	var button := NitroButton.new()
	add_child(button)
	button.size = Vector2(148, 148)
	button.set_process(false)

	button.set_charge(1.0)
	settle(button)
	check(is_equal_approx(button.shown_charge, 1.0), "A settled ring shows the real charge")

	# One tap: the ring has visibly started to drain right after the press but
	# has not snapped to the new value yet.
	button.set_charge(2.0 / 3.0)
	button._process(1.0 / 60.0)
	check(button.shown_charge < 1.0 and button.shown_charge > 2.0 / 3.0 + 0.05,
		"A single tap starts a visible drain instead of snapping")
	var last := button.shown_charge
	var monotonic := true
	for i in range(40):
		button._process(1.0 / 60.0)
		if button.shown_charge > last + 0.0001:
			monotonic = false
		last = button.shown_charge
	check(monotonic, "The ring drains without bouncing back")
	check(absf(button.shown_charge - 2.0 / 3.0) < 0.002, "One tap settles on one charge")

	# Double tap: the whole tank is spent at once, so the ring burns down from
	# full to empty through the intermediate values rather than jumping.
	button.set_charge(1.0)
	settle(button)
	button.set_charge(0.0)
	button._process(1.0 / 60.0)
	check(button.shown_charge > 0.7 and button.shown_charge < 1.0,
		"A double tap starts burning the whole tank")
	step(button, 0.15)
	check(button.shown_charge > 0.2 and button.shown_charge < 0.8,
		"The full-tank drain passes through intermediate fuel levels")
	step(button, 0.4)
	check(button.shown_charge == 0.0, "A full boost empties the ring within half a second")

	# A second tap landing while the first charge is still burning continues
	# from the current ring position instead of jumping.
	button.set_charge(1.0)
	settle(button)
	button.set_charge(2.0 / 3.0)
	step(button, 0.05)
	var mid := button.shown_charge
	check(mid > 0.7 and mid < 1.0, "The first tap is still burning when the second lands")
	button.set_charge(0.0)
	button._process(1.0 / 60.0)
	check(button.shown_charge < mid and button.shown_charge > 0.4,
		"A mid-drain second tap continues from the ring position")

	# Pickups fill the ring the same way, only faster.
	button.set_charge(0.0)
	settle(button)
	button.set_charge(1.0 / 3.0)
	button._process(1.0 / 60.0)
	check(button.shown_charge > 0.0 and button.shown_charge < 1.0 / 3.0,
		"A pickup fills the ring smoothly")
	step(button, 0.3)
	check(absf(button.shown_charge - 1.0 / 3.0) < 0.002, "The ring reaches the picked-up charge")

	# Hiding the button snaps the ring: a new run starts from the real value.
	button.set_charge(1.0)
	settle(button)
	button.set_charge(2.0 / 3.0)
	button.reset()
	check(button.shown_charge == 2.0 / 3.0, "Hiding the button snaps the ring to the real charge")

	# The burn follows wall-clock time, so 30, 60 and 144 FPS look the same.
	var at_30 := drain_sample(30, 0.2)
	var at_60 := drain_sample(60, 0.2)
	var at_144 := drain_sample(144, 0.2)
	check(absf(at_30 - at_60) < 0.02 and absf(at_60 - at_144) < 0.02,
		"The drain speed does not depend on the frame rate")

	button.queue_free()
	await get_tree().process_frame
	print("[nitro] single and double tap drain smoothly, gains fill, frame-rate independent: ",
		"PASS" if failures == 0 else "FAIL (%d)" % failures)
	get_tree().quit(1 if failures else 0)
