class_name GfxBenchmark
extends Node

# "Auto" graphics (0.8.0). The demo behind the menu is switched to the heaviest
# everyday scene (night + rain) on HIGH with vsync and the frame cap lifted,
# the frame times are sampled, and the level that fits the player's frame
# budget is applied and then measured again:
# - p95 decides, not the mean, and the leading burst of the scene switch is
#   dropped before scoring (percentile_ms/trim_start): a phone that runs 6 ms
#   frames is not a 250 ms phone because its first frames compiled shaders.
# - the confirmation pass runs the chosen preset on the same scene and steps
#   one level down when it misses the budget there, so a lucky warm window
#   cannot ship a preset the phone does not hold.
# - the HUD is shown while measuring and the car mode is whatever the session
#   uses, because both are part of every real frame.
# - frames pinned at the display refresh are reported as vsync-bound: the
#   number is then a lower bound and the GPU tier decides upward (a Galaxy S24
#   Ultra got "Medium" from that in the first 0.8.0 build).

signal finished(level: int, avg_ms: float)

const WARMUP := 1.0
const WINDOW := 1.7
const SETTLE := 0.3
const CONFIRM := 1.0

enum { PHASE_WARMUP, PHASE_FIRST, PHASE_SETTLE, PHASE_CONFIRM }

var game  # Game
var hud   # optional CanvasLayer: counted in the measurement when present
var _phase := PHASE_WARMUP
var _t := 0.0
var _deltas: PackedFloat32Array = PackedFloat32Array()
var _cpu: PackedFloat32Array = PackedFloat32Array()
var _saved := {}
var _vsync := DisplayServer.VSYNC_ENABLED
var _max_fps := 60
var _refresh := 60.0
var _adapter := ""
var _tier := -1
var _target_fps := 60
var _level := GfxPresets.HIGH
var _first := {}
var _hud_visible := false
var last_result := {}


func start(p_game, p_hud = null) -> void:
	game = p_game
	hud = p_hud
	_refresh = DisplayServer.screen_get_refresh_rate()
	_adapter = RenderingServer.get_video_adapter_name()
	_tier = GfxPresets.gpu_tier(_adapter)
	_target_fps = budget_fps(int(game.gfx_target_fps), _refresh)
	_saved = {
		"tod": game.time_of_day, "weather": game.weather_state, "timer": game.weather_timer,
		"rain": game.rain_amount, "fog": game.fog_amount, "cloud": game.cloud_amount,
		"storm": game.storm_amount, "wet": game.wetness, "wind": game.wind,
		"lightning": game.lightning, "lightning_next": game.lightning_next,
		"lightning_age": game._lightning_age, "thunder_wait": game._thunder_wait,
		"thunder_delay": game._thunder_delay, "level": game.gfx_level,
	}
	game._snap_challenge_weather(0.70, game.WEATHER_RAIN)
	game.set_graphics(GfxPresets.HIGH, game.gfx_target_fps)
	# The HUD is part of every race frame; the menu is covered by the splash, so
	# showing it here costs nothing but makes the measurement honest.
	if hud != null:
		_hud_visible = hud.visible
		hud.visible = true
	_max_fps = Engine.max_fps
	_vsync = DisplayServer.window_get_vsync_mode()
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_phase = PHASE_WARMUP
	_t = 0.0


func cancel() -> void:
	if game != null:
		_restore()
	game = null
	queue_free()


func _restore() -> void:
	Engine.max_fps = _max_fps
	DisplayServer.window_set_vsync_mode(_vsync)
	if hud != null:
		hud.visible = _hud_visible
	game.time_of_day = float(_saved.tod)
	game.weather_state = int(_saved.weather)
	game.weather_timer = float(_saved.timer)
	game.rain_amount = float(_saved.rain)
	game.fog_amount = float(_saved.fog)
	game.cloud_amount = float(_saved.cloud)
	game.storm_amount = float(_saved.storm)
	game.wetness = float(_saved.wet)
	game.wind = float(_saved.wind)
	game.lightning = float(_saved.lightning)
	game.lightning_next = float(_saved.lightning_next)
	game._lightning_age = float(_saved.lightning_age)
	game._thunder_wait = float(_saved.thunder_wait)
	game._thunder_delay = float(_saved.thunder_delay)
	game.set_graphics(int(_saved.level), game.gfx_target_fps)


# The frame target the budget is measured against. A phone that reports a
# 60 Hz display cannot hold 8.33 ms frames, so a 120 FPS request there is
# scored against 60; an unknown refresh keeps the request.
static func budget_fps(requested: int, refresh_hz: float) -> int:
	var fps := clampi(requested, 10, 240)
	if refresh_hz > 1.0:
		fps = mini(fps, int(round(refresh_hz)))
	return fps


# Frame time at the given quantile, in milliseconds.
static func percentile_ms(deltas: PackedFloat32Array, q: float) -> float:
	if deltas.is_empty():
		return 0.0
	var sorted := deltas.duplicate()
	sorted.sort()
	var idx := clampi(int(round(q * float(sorted.size() - 1))), 0, sorted.size() - 1)
	return float(sorted[idx]) * 1000.0


static func median_ms(deltas: PackedFloat32Array) -> float:
	return percentile_ms(deltas, 0.5)


# Drops the leading run of frames that belongs to the scene switch (shader
# compilation, texture uploads) instead of the steady state. Only a run at the
# start is trimmed, so a phone that hitches every few frames keeps its tail.
static func trim_start(deltas: PackedFloat32Array) -> PackedFloat32Array:
	if deltas.size() < 20:
		return deltas
	var med := median_ms(deltas) / 1000.0
	if med <= 0.0:
		return deltas
	var start := 0
	var limit := deltas.size() / 2
	while start < limit and float(deltas[start]) > 2.0 * med:
		start += 1
	return deltas.slice(start) if start > 0 else deltas


# Frames that never beat the display's refresh interval: the measurement only
# says "at least refresh-rate fast" (vsync or a compositor cap held it).
static func is_vsync_bound(deltas: PackedFloat32Array, refresh_hz: float) -> bool:
	if deltas.size() < 20:
		return false
	var hz := refresh_hz if refresh_hz > 1.0 else 60.0
	var interval := 1.0 / hz
	var sorted := deltas.duplicate()
	sorted.sort()
	var fast := float(sorted[sorted.size() / 10])  # 10th percentile
	var mid := float(sorted[sorted.size() / 2])
	return fast >= interval * 0.85 and mid <= interval * 1.15


# Scores one HIGH-preset measurement. Pure, so the mapping is unit-tested:
# `target_fps` is the budget the player asked for (30/60/120), `refresh_hz` the
# display, `adapter` the GPU name used only as a hint.
static func resolve(deltas: PackedFloat32Array, refresh_hz: float, adapter: String, target_fps := 60) -> Dictionary:
	var d := trim_start(deltas)
	var p95 := percentile_ms(d, 0.95)
	var bound := is_vsync_bound(d, refresh_hz)
	var tier := GfxPresets.gpu_tier(adapter)
	var level := GfxPresets.pick_for_budget(p95, target_fps, tier, bound)
	return {"ms": p95, "p95": p95, "p99": percentile_ms(d, 0.99), "median": median_ms(d),
		"vsync_bound": bound, "tier": tier, "level": level, "frames": d.size()}


# The confirmation pass may step the chosen level down once: a preset whose own
# measurement missed the budget does not ship. 2% covers measurement noise,
# because phase 1 already required 20% headroom to pick the level at all.
static func confirm_level(candidate: int, p95_ms: float, target_fps: int) -> int:
	var lv := clampi(candidate, GfxPresets.LOW, GfxPresets.ULTRA)
	if lv <= GfxPresets.LOW:
		return GfxPresets.LOW
	if p95_ms > GfxPresets.budget_ms(target_fps) * 1.02:
		return lv - 1
	return lv


func _process(delta: float) -> void:
	if game == null:
		return
	_t += delta
	match _phase:
		PHASE_WARMUP:
			if _t >= WARMUP:
				_phase = PHASE_FIRST
				_t = 0.0
				_deltas = PackedFloat32Array()
				_cpu = PackedFloat32Array()
		PHASE_FIRST:
			_deltas.append(delta)
			_cpu.append(float(Performance.get_monitor(Performance.TIME_PROCESS)))
			if _t >= WINDOW:
				_finish_first()
		PHASE_SETTLE:
			if _t >= SETTLE:
				_phase = PHASE_CONFIRM
				_t = 0.0
				_deltas = PackedFloat32Array()
				_cpu = PackedFloat32Array()
		PHASE_CONFIRM:
			_deltas.append(delta)
			_cpu.append(float(Performance.get_monitor(Performance.TIME_PROCESS)))
			if _t >= CONFIRM:
				_finish()


func _finish_first() -> void:
	_first = resolve(_deltas, _refresh, _adapter, _target_fps)
	_level = int(_first.level)
	if _level != int(game.gfx_level):
		# Same scene, cheaper preset: the player sees the level that will ship.
		game.set_graphics(_level, game.gfx_target_fps)
	_phase = PHASE_SETTLE
	_t = 0.0
	_deltas = PackedFloat32Array()


func _finish() -> void:
	var d := trim_start(_deltas)
	var p95 := percentile_ms(d, 0.95)
	var p99 := percentile_ms(d, 0.99)
	var median := median_ms(d)
	var budget := GfxPresets.budget_ms(_target_fps)
	var level := confirm_level(_level, p95, _target_fps)
	# What the frame was waiting on. Frames pinned at the refresh interval are a
	# vsync/compositor cap, everything else is the scene's own rendering; a CPU
	# and a GPU split is not available here — Godot exposes no GPU timer, and
	# TIME_PROCESS includes the present wait (11.9 ms measured against a 6.7 ms
	# frame on the desktop), so it cannot tell the two apart. Diagnostic only.
	var cpu_ms := percentile_ms(trim_start(_cpu), 0.95)
	var limit := "vsync" if bool(_first.get("vsync_bound", false)) else "render"
	last_result = {"level": level, "p95": p95, "p99": p99, "median": median,
		"first_p95": float(_first.get("ms", 0.0)), "budget_ms": budget, "cpu_ms": cpu_ms,
		"limit": limit, "target_fps": _target_fps,
		"vsync_bound": bool(_first.get("vsync_bound", false)),
		"tier": _tier, "adapter": _adapter, "confirmed": level == _level}
	_restore()
	print("[gfx] auto: HIGH p95 %.2f ms -> %s, confirmed p95 %.2f / p99 %.2f / median %.2f ms (cpu %.2f) vs budget %.2f ms (%d FPS), limit %s, GPU \"%s\" tier %d -> %s%s" % [
		float(_first.get("ms", 0.0)), GfxPresets.level_name(_level), p95, p99, median, cpu_ms, budget,
		_target_fps, limit, _adapter, _tier, GfxPresets.level_name(level),
		"" if bool(last_result.confirmed) else " (stepped down)"])
	finished.emit(level, p95)
	queue_free()
