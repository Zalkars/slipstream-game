extends Node

# 0.8.0 lifecycle checks from the optimization audit:
#   O03 - creating and freeing a Game must not leave nodes behind (FogFx used
#         to be an unparented Node and leaked one instance per Game).
#   O08 - an empty moving road must not keep re-rendering its decal viewport;
#         the first tyre mark after that must still reach the buffer.
#   O01 - a 2D session must not keep the preloaded 3D atlases (256 MiB), and
#         switching to 3D must not block the frame while they decode.

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _ready() -> void:
	call_deferred("run")


func run() -> void:
	await check_game_cycles()
	await check_empty_road_buffer()
	await check_atlas_ownership()
	print("[lifecycle] %d Game create/free cycles, empty road buffer, atlas ownership: %s" % [
		CYCLES, "PASS" if failures == 0 else "FAIL (%d)" % failures])
	get_tree().quit(1 if failures else 0)


const CYCLES := 8


func _orphans() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func check_game_cycles() -> void:
	# One warm-up Game, so lazily created shared resources are not counted as
	# growth of the cycles under test.
	await _cycle()
	var base := _orphans()
	for i in range(CYCLES):
		await _cycle()
	await get_tree().process_frame
	var after := _orphans()
	check(after == base, "Game create/free leaked %d orphan nodes over %d cycles" % [after - base, CYCLES])


func _cycle() -> void:
	var game := Game.new()
	game.name = "LifecycleGame"
	game.use_3d_cars = false
	game.use_session_audio = false
	add_child(game)
	await get_tree().process_frame
	game.set_process(false)
	game.free()
	await get_tree().process_frame


func check_empty_road_buffer() -> void:
	var rb := RoadBuffer.new()
	add_child(rb)
	rb.setup(0.0, 600.0, 1560.0, 0.5)
	var scroll := 0.0
	rb.update(scroll)
	_painted(rb)
	var idle := rb.update_passes
	for i in range(60):
		scroll += 40.0
		rb.update(scroll)
		_painted(rb)
	check(rb.update_passes == idle, "An empty moving road must not re-render the decal viewport")
	check(not rb.has_visible_marks(scroll, 1560.0), "An empty road must not show the decal quad")

	# A fresh mark still reaches the buffer, once.
	scroll += 40.0
	rb.line(Vector2(100.0, 1500.0), Vector2(100.0, 1400.0), 6.0, Color(0.2, 0.1, 0.0, 0.4), scroll)
	rb.update(scroll)
	_painted(rb)
	check(rb.update_passes == idle + 1, "A new tyre mark must render the buffer exactly once")
	check(rb.has_visible_marks(scroll, 1560.0), "A new tyre mark must be visible")

	# After a full ring of road has scrolled past, the buffer is empty again
	# and the viewport goes back to sleep.
	for i in range(40):
		scroll += 100.0
		rb.update(scroll)
		_painted(rb)
	var after_scroll := rb.update_passes
	check(after_scroll > idle + 1, "Marks must keep the buffer alive while they can be seen")
	for i in range(20):
		scroll += 100.0
		rb.update(scroll)
		_painted(rb)
	check(rb.update_passes == after_scroll, "The buffer must idle once every mark has been wiped")
	check(not rb.has_visible_marks(scroll, 1560.0), "Wiped marks must not leave the decal quad visible")
	rb.free()


# Headless runs never draw the layers, so the painter bookkeeping that normally
# happens inside the viewport is done here: both queues are emptied after the
# pass, exactly as _paint_clears() and _paint_strokes() do.
func _painted(rb: RoadBuffer) -> void:
	rb._clears.clear()
	rb._strokes.clear()


# O01: an unclaimed preload used to hold every atlas page (256 MiB) for the
# whole session, and enabling 3D blocked while the pages decoded.
func check_atlas_ownership() -> void:
	RaceArt.preload_pages()
	var guard := 0
	while not RaceArt.pages_ready() and guard < 2400:
		await get_tree().process_frame
		guard += 1
	check(RaceArt.pages_ready(), "The splash preload finishes")
	check(RaceArt.pending_count() > 0, "An unclaimed preload is tracked, not lost")
	var left := RaceArt.release_finished()
	while left > 0 and guard < 4800:
		await get_tree().process_frame
		left = RaceArt.release_finished()
		guard += 1
	check(left == 0, "A finished preload is released instead of staying resident")
	check(not RaceArt.pages_ready(), "Released pages are not kept by the loader")

	var art := RaceArt.new()
	add_child(art)
	RaceArt.preload_pages()
	var t0 := Time.get_ticks_usec()
	var ready_now := art.set_enabled(true)
	var took := (Time.get_ticks_usec() - t0) / 1000.0
	check(not ready_now, "Requesting 3D starts a background load instead of blocking")
	check(took < 16.0, "Requesting 3D must not block the frame (%.1f ms)" % took)
	var waited := 0
	while not art.is_enabled() and waited < 2400:
		art.set_enabled(true)
		await get_tree().process_frame
		waited += 1
	check(art.is_enabled(), "3D turns on once the pages are decoded")
	check(art._pages.size() == RaceArt.PAGE_COUNT, "Every colour page is taken")
	art.set_enabled(false)
	check(not art.is_enabled(), "Switching to 2D releases the pages")
	art.free()
