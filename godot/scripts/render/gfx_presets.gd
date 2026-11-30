class_name GfxPresets
extends RefCounted

# Graphics quality presets (0.8.0). Every visual system reads its budget from
# the dictionary returned by params(); nothing else in the renderer hard-codes
# a quality decision. "Auto" is resolved once by a short benchmark and stored
# as a concrete level, so the choice is stable between launches.

const LOW := 0
const MEDIUM := 1
const HIGH := 2
const ULTRA := 3
const AUTO := -1

const NAMES := ["НИЗКО", "СРЕДНЕ", "ВЫСОКО", "УЛЬТРА"]
const KEYS := ["low", "medium", "high", "ultra"]

# Post-effect buffer scales the dynamic resolution may step through.
const DYN_STEPS := [1.0, 0.75, 0.5, 0.35, 0.25]


static func params(level: int) -> Dictionary:
	match clampi(level, LOW, ULTRA):
		LOW:
			return {
				"level": LOW,
				"lights": 4,            # PointLight2D pool size
				"shadow_lights": 0,     # nearest N lights cast shadows
				"shadow_filter": 0,     # Light2D.SHADOW_FILTER_*
				"normal_maps": false,
				"post_scale": 0.25,     # fog / bloom buffer resolution
				"bloom": false,
				"rain_density": 0.35,
				"rain_layers": 2,
				"splashes": 40,
				"screen_drops": 0,      # 0 off, 1 lens sprites, 2 refraction
				"fog_octaves": 1,
				"fog_lights": 2,        # lights scattered by the fog shader
				"road_buffer_scale": 0.5,
				"trails": false,
				"max_sparks": 60,
				"smoke_particles": 90,  # brake smoke particles splatted into a density buffer
				"smoke_buffer_scale": 0.25,
				"smoke_shadow_steps": 2,
				"smoke_detail": 2,      # noise octaves eroding the cloud edges
				"smoke_ao": false,
				"smoke_lights": 2,
				"spark_lights": 0,
				"puddle_ripples": false,
				"asphalt_detail": 0,    # 0 albedo only, 1 + variety, 2 + wet map
			}
		MEDIUM:
			return {
				"level": MEDIUM,
				"lights": 8,
				"shadow_lights": 2,
				"shadow_filter": 0,
				"normal_maps": true,
				"post_scale": 0.5,
				"bloom": true,
				"rain_density": 0.6,
				"rain_layers": 3,
				"splashes": 90,
				"screen_drops": 1,
				"fog_octaves": 2,
				"fog_lights": 4,
				"road_buffer_scale": 0.5,
				"trails": true,
				"max_sparks": 120,
				"smoke_particles": 170,
				"smoke_buffer_scale": 0.33,
				"smoke_shadow_steps": 3,
				"smoke_detail": 2,
				"smoke_ao": true,
				"smoke_lights": 4,
				"spark_lights": 1,
				"puddle_ripples": true,
				"asphalt_detail": 1,
			}
		HIGH:
			return {
				"level": HIGH,
				"lights": 12,
				"shadow_lights": 4,
				"shadow_filter": 1,
				"normal_maps": true,
				"post_scale": 0.5,
				"bloom": true,
				"rain_density": 0.85,
				"rain_layers": 3,
				"splashes": 150,
				"screen_drops": 2,
				"fog_octaves": 3,
				"fog_lights": 6,
				"road_buffer_scale": 1.0,
				"trails": true,
				"max_sparks": 200,
				"smoke_particles": 280,
				"smoke_buffer_scale": 0.5,
				"smoke_shadow_steps": 4,
				"smoke_detail": 3,
				"smoke_ao": true,
				"smoke_lights": 6,
				"spark_lights": 2,
				"puddle_ripples": true,
				"asphalt_detail": 2,
			}
	return {
		"level": ULTRA,
		"lights": 16,
		"shadow_lights": 8,
		"shadow_filter": 2,
		"normal_maps": true,
		"post_scale": 1.0,
		"bloom": true,
		"rain_density": 1.0,
		"rain_layers": 3,
		"splashes": 220,
		"screen_drops": 2,
		"fog_octaves": 4,
		"fog_lights": 8,
		"road_buffer_scale": 1.0,
		"trails": true,
		"max_sparks": 320,
		"smoke_particles": 400,
		"smoke_buffer_scale": 0.5,
		"smoke_shadow_steps": 5,
		"smoke_detail": 3,
		"smoke_ao": true,
		"smoke_lights": 6,
		"spark_lights": 2,
		"puddle_ripples": true,
		"asphalt_detail": 2,
	}


static func level_name(level: int) -> String:
	if level == AUTO:
		return "АВТО"
	return NAMES[clampi(level, LOW, ULTRA)]


static func level_from_key(key: String) -> int:
	if key == "auto":
		return AUTO
	var i := KEYS.find(key)
	return i if i >= 0 else AUTO


static func key_from_level(level: int) -> String:
	if level == AUTO:
		return "auto"
	return KEYS[clampi(level, LOW, ULTRA)]


# --- frame budget -----------------------------------------------------------
# Relative cost of each preset against HIGH's night-rain measurement: Medium
# runs at about 60% of High, Low at 35%, Ultra at 128%. A level is only chosen
# when its estimated frame time fits the player's budget with headroom, because
# a preset that lands right at the budget has nothing left for a road event, a
# smoke burst or a phone that got warm.
const COST := [0.35, 0.60, 1.00, 1.28]
const AUTO_HEADROOM := 0.80
# Bumped when the renderer changes enough that an old Auto measurement is not
# comparable any more (shader set, effect list, atlas format).
const AUTO_STAMP_VERSION := 2


# Budget of the frame the player asked for: 16.7 ms at 60 FPS, 8.33 at 120.
static func budget_ms(target_fps: int) -> float:
	return 1000.0 / float(clampi(target_fps, 10, 240))


# Auto choice from the HIGH measurement. p95 is scored, not the mean: a scene
# that averages 12 ms but spikes to 25 drops frames anyway.
static func pick_for_budget(p95_ms: float, target_fps: int, tier: int, vsync_bound: bool) -> int:
	if p95_ms <= 0.0:
		# No usable measurement: the GPU hint alone, Medium when it is unknown.
		return clampi(tier, LOW, HIGH) if tier >= 0 else MEDIUM
	var budget := budget_ms(target_fps) * AUTO_HEADROOM
	var bench := LOW
	for lv in range(ULTRA, LOW - 1, -1):
		if p95_ms * float(COST[lv]) / float(COST[HIGH]) <= budget:
			bench = lv
			break
	if tier < 0:
		# Vsync-bound frames sat at the refresh interval, so the scene is proven
		# to hold that rate on HIGH: the headroom rule must not hide it, or a
		# flagship pinned at 60 Hz would be scored as "16.7 ms = Medium".
		if vsync_bound and p95_ms <= budget_ms(target_fps) * 1.05:
			return maxi(bench, HIGH)
		return bench
	if vsync_bound:
		return maxi(maxi(bench, tier), HIGH)
	return maxi(bench, tier - 1)


# The 60 FPS mapping of the first 0.8.0 build, kept for the tests and for any
# caller that has no frame target at hand.
static func pick_from_benchmark(avg_ms: float) -> int:
	return pick_for_budget(avg_ms, 60, -1, false)


# GPU / device tier from RenderingServer.get_video_adapter_name(): a floor for
# Auto so a flagship is never left on Medium because the benchmark could not
# see past vsync. -1 = unknown GPU (no hint, the benchmark alone decides).
static func gpu_tier(adapter: String) -> int:
	var a := adapter.to_lower()
	var n := _first_number(a)
	if a.contains("adreno"):
		if n >= 740:
			return ULTRA          # 8 Gen 2 / 8 Gen 3 / 8 Elite (740, 750, 830)
		if n >= 700:
			return HIGH           # 7xx: 8 Gen 1, 7+ Gen 2 ...
		if n >= 640:
			return MEDIUM         # 640-660: 8xx flagships of 2019-2020
		if n > 0:
			return LOW
		return -1
	if a.contains("immortalis"):
		return ULTRA              # Immortalis-G715/G720/G925
	if a.contains("xclipse"):
		return ULTRA if n >= 940 else HIGH
	if a.contains("mali"):
		# Mali-G710/G715/G720 = HIGH, G77/G78/G610/G615 = MEDIUM, G57/G52 = LOW.
		if a.contains("-g7") or a.contains(" g7"):
			return HIGH if n >= 700 else MEDIUM
		if n >= 610 and n < 700:
			return MEDIUM
		if n > 0:
			return LOW
		return -1
	if a.contains("apple"):
		return HIGH
	return -1


static func _first_number(s: String) -> int:
	var digits := ""
	for ch in s:
		if ch >= "0" and ch <= "9":
			digits += ch
		elif digits != "":
			break
	return int(digits) if digits != "" else 0


# --- saved Auto result ------------------------------------------------------
# An Auto level is only trusted for the session it was measured in. The stamp
# covers the renderer version, the GPU, the resolution, the frame target, the
# car mode and the display refresh, so a new build, a rotated phone or a
# changed FPS setting re-measures instead of reusing a stale number.
static func auto_stamp(device: String, size: Vector2i, target_fps: int, cars_3d: bool, refresh_hz: float) -> String:
	return "v%d|%s|%dx%d|%d|%s|%d" % [AUTO_STAMP_VERSION, device, size.x, size.y,
		clampi(target_fps, 10, 240), "3d" if cars_3d else "2d", int(round(refresh_hz))]


static func auto_entry(level: int, stamp: String) -> Dictionary:
	return {"level": clampi(level, LOW, ULTRA), "stamp": stamp}


static func auto_valid(entry: Dictionary, stamp: String) -> bool:
	if entry.is_empty():
		return false
	if auto_level(entry) == AUTO:
		return false
	return str(entry.get("stamp", "")) == stamp


# Stored level, or AUTO when the entry holds nothing usable.
static func auto_level(entry: Dictionary) -> int:
	var lv := int(entry.get("level", -1))
	return lv if lv >= LOW and lv <= ULTRA else AUTO


# Dynamic resolution for post-effect buffers. Pure state machine so it can be
# unit-tested without a renderer: feed frame times, read scale().
class DynamicRes:
	extends RefCounted
	var max_step := 0          # index into DYN_STEPS allowed by the preset
	var step := 0
	var _avg := 0.0
	var _slow_t := 0.0
	var _fast_t := 0.0
	var budget := 1.0 / 60.0
	# With vsync the frame time sits at the budget even when there is headroom,
	# so recovering is a probe: step up after a calm period, and if that
	# immediately overloads again, wait twice as long before the next probe.
	var probe_wait := 8.0
	var _since_up := 99.0

	func reset(preset_scale: float, target_fps: int) -> void:
		max_step = 0
		for i in range(DYN_STEPS.size()):
			if DYN_STEPS[i] <= preset_scale + 0.001:
				max_step = i
				break
		step = max_step
		_avg = 0.0
		_slow_t = 0.0
		_fast_t = 0.0
		probe_wait = 8.0
		_since_up = 99.0
		budget = 1.0 / float(maxi(20, target_fps))

	func scale() -> float:
		return DYN_STEPS[step]

	# Returns true when the scale changed this frame.
	func feed(frame_s: float) -> bool:
		if frame_s <= 0.0 or frame_s > 0.25:
			return false  # hitches (loading, alt-tab) say nothing about load
		_since_up += frame_s
		_avg = frame_s if _avg <= 0.0 else lerpf(_avg, frame_s, 0.08)
		if _avg > budget * 1.18:
			_slow_t += frame_s
			_fast_t = 0.0
		elif _avg < budget * 1.06:
			_fast_t += frame_s
			_slow_t = 0.0
		else:
			_slow_t = 0.0
			_fast_t = 0.0
		if _slow_t > 1.5 and step < DYN_STEPS.size() - 1:
			step += 1
			_slow_t = 0.0
			_fast_t = 0.0
			if _since_up < 4.0:
				probe_wait = minf(probe_wait * 2.0, 64.0)
			return true
		if _fast_t > probe_wait and step > max_step:
			step -= 1
			_fast_t = 0.0
			_since_up = 0.0
			return true
		return false
