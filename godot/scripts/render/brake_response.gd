class_name BrakeResponse
extends RefCounted

# Cosmetic load transfer, driven by measured deceleration in simulation time.
# No random impulses, camera shake or changes to the steering/collision path.
const MARK_TIME := 0.26
const REARM_TIME := 0.22
var age := 10.0
var bite := 0.0
var mark_level := 0.0
var yaw := 0.0
var offset := Vector2.ZERO # fractions of the drawn car dimensions
var _was_braking := false
var _released := REARM_TIME
var _side := 1.0
var _load := 0.0


func reset() -> void:
	age = 10.0
	bite = 0.0
	mark_level = 0.0
	yaw = 0.0
	offset = Vector2.ZERO
	_was_braking = false
	_released = REARM_TIME
	_side = 1.0
	_load = 0.0


func advance(dt: float, active: bool, speed: float, deceleration: float, grip: float, steering: float) -> void:
	if dt <= 0.0:
		return
	if active and not _was_braking and _released >= REARM_TIME:
		age = 0.0
		bite = 0.0
		_side = signf(steering) if absf(steering) > 0.015 else -_side
	# Read the first few simulation steps, not just the button's first step:
	# a nitro handover or an input between ticks can briefly report zero load.
	if active and age < 0.055:
		bite = maxf(bite, smoothstep(220.0, 520.0, speed) * smoothstep(350.0, 1400.0, deceleration))
	if active:
		_released = 0.0
	else:
		_released = minf(REARM_TIME, _released + dt)
	_was_braking = active
	age += dt
	var envelope := smoothstep(0.0, 0.025, age) * (1.0 - smoothstep(0.055, MARK_TIME, age))
	mark_level = bite * envelope if active else 0.0
	# A single subdued, damped settling motion; wet grip adds a little yaw,
	# while the dive follows actual load and relaxes smoothly on release.
	var settle := bite * exp(-age * 5.5) * sin(age * 17.0)
	yaw = clampf(_side * settle * lerpf(0.014, 0.018, 1.0 - grip), -0.012, 0.012)
	var load_target := clampf(deceleration / 2600.0, 0.0, 1.0) if active else 0.0
	_load = lerpf(_load, load_target, 1.0 - exp(-dt * 16.0))
	offset = Vector2(_side * settle * 0.010, -_load * 0.014 - settle * 0.004)


func snapshot() -> Dictionary:
	return {"age": age, "bite": bite, "mark": mark_level, "yaw": yaw, "offset": offset,
		"braking": _was_braking, "released": _released, "side": _side, "load": _load}


func restore(state: Dictionary) -> void:
	reset()
	if state.is_empty():
		return
	age = state.age
	bite = state.bite
	mark_level = state.mark
	yaw = state.yaw
	offset = state.offset
	_was_braking = state.braking
	_released = state.released
	_side = state.side
	_load = state.load
