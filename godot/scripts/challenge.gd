class_name ChallengeCodec
extends RefCounted

# Compact ghost + deterministic seed codec for asynchronous Friend Duels
# and deterministic Daily Challenges (no backend required).

const MAGIC_0 := 0x53  # 'S'
const MAGIC_1 := 0x4C  # 'L'
# The version also selects simulation rules. SLIP1 uses dry grip, SLIP2
# adds wet grip, SLIP3 introduces separate seeded weather scheduling and
# SLIP4 a livelier forecast-based weather schedule and quicker steering.
# SLIP5 adds measured throttle recovery, full nitro, and signed ghost movement.
# SLIP6 runs the simulation at a fixed rate instead of using render frames.
# SLIP7 keeps lateral momentum between turns and supports full nitro by swipe.
const VERSION := 7
const SMOOTH_STEERING_VERSION := 7
const FIXED_STEP_VERSION := 6
const SIGNED_TRACE_VERSION := 5
const WEATHER_VERSION := 3
const LEGACY_VERSION := 1
const PREFIX := "SLIP7-"
const PREFIXES := [PREFIX, "SLIP6-", "SLIP5-", "SLIP4-", "SLIP3-", "SLIP2-", "SLIP1-"]
const WEATHER := preload("res://scripts/weather_schedule.gd")
const BASE_STEP_MS := 200
const MAX_SAMPLES := 900
const MAX_DECOMPRESSED := 65536
const MAX_CODE_LENGTH := 16384
const MAX_INPUT_LENGTH := MAX_CODE_LENGTH + 512
const DAILY_REWARDS := [100, 200, 350]
const DUEL_WIN_REWARD := 150
const HYPERDRIVE_CRUISE_DISTANCE := 4250.0
const HYPERDRIVE_DAILY_UPTIME := 0.75
const RUSTORE_URL := "https://www.rustore.ru/catalog/app/com.slipstream.game"


static func _crc16(bytes: PackedByteArray, length: int) -> int:
	var h := 0x9E37
	for i in range(length):
		h = ((h * 33) ^ int(bytes[i])) & 0xFFFF
	return h


static func _b64url_encode(raw: PackedByteArray) -> String:
	var s := Marshalls.raw_to_base64(raw)
	s = s.replace("+", "-").replace("/", "_")
	while s.ends_with("="):
		s = s.left(s.length() - 1)
	return s


static func _b64url_decode(s: String) -> PackedByteArray:
	var clean := s.strip_edges().replace("-", "+").replace("_", "/")
	var rem := clean.length() % 4
	if rem == 2:
		clean += "=="
	elif rem == 3:
		clean += "="
	elif rem == 1:
		return PackedByteArray()
	return Marshalls.base64_to_raw(clean)


static func _encode_u16(buf: PackedByteArray, off: int, v: int) -> void:
	buf[off] = v & 0xFF
	buf[off + 1] = (v >> 8) & 0xFF


static func _decode_u16(buf: PackedByteArray, off: int) -> int:
	return int(buf[off]) | (int(buf[off + 1]) << 8)


static func _encode_u32(buf: PackedByteArray, off: int, v: int) -> void:
	buf[off] = v & 0xFF
	buf[off + 1] = (v >> 8) & 0xFF
	buf[off + 2] = (v >> 16) & 0xFF
	buf[off + 3] = (v >> 24) & 0xFF


static func _decode_u32(buf: PackedByteArray, off: int) -> int:
	return int(buf[off]) | (int(buf[off + 1]) << 8) | (int(buf[off + 2]) << 16) | (int(buf[off + 3]) << 24)


static func sanitize_name(name_str: String) -> String:
	var cleaned := name_str.replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges()
	if cleaned.is_empty():
		return "ГОНЩИК"
	return cleaned.left(12)


static func encode(data: Dictionary) -> String:
	var samples_in: Array = data.get("samples", [])
	var step_ms := int(data.get("step_ms", BASE_STEP_MS))
	var stride := 1
	while samples_in.size() - 1 > (MAX_SAMPLES - 1) * stride and step_ms < 32000:
		stride *= 2
		step_ms *= 2
	var packed_samples: Array = []
	for i in range(0, samples_in.size() - 1, stride):
		packed_samples.append(samples_in[i])
	if not samples_in.is_empty():
		packed_samples.append(samples_in.back())

	var name_bytes := sanitize_name(str(data.get("name", "ГОНЩИК"))).to_utf8_buffer()
	var header_len := 25 + name_bytes.size()
	var ver := clampi(int(data.get("physics", VERSION)), LEGACY_VERSION, VERSION)
	var signed_trace := ver >= SIGNED_TRACE_VERSION
	var sample_size := 6 if signed_trace else 4
	var total_len := header_len + packed_samples.size() * sample_size + 2
	var raw := PackedByteArray()
	raw.resize(total_len)

	raw[0] = MAGIC_0
	raw[1] = MAGIC_1
	raw[2] = ver
	_encode_u32(raw, 3, int(data.get("seed", 1)) & 0x7FFFFFFF)
	raw[7] = clampi(int(data.get("car_index", 0)), 0, 255)
	_encode_u32(raw, 8, maxi(0, int(data.get("score", 0))))
	_encode_u32(raw, 12, maxi(0, int(data.get("distance", 0))))
	_encode_u16(raw, 16, clampi(int(data.get("near", 0)), 0, 65535))
	raw[18] = clampi(int(round(fposmod(float(data.get("tod", 0.15)), 1.0) * 255.0)), 0, 255)
	raw[19] = clampi(int(data.get("weather", 0)), 0, 4)
	_encode_u16(raw, 20, clampi(step_ms, 50, 65535))
	_encode_u16(raw, 22, clampi(int(round(maxf(0.0, float(data.get("end_time", 0.0))) * 10.0)), 0, 65535))
	raw[24] = name_bytes.size()
	for i in range(name_bytes.size()):
		raw[25 + i] = name_bytes[i]

	var prev_scroll := 0
	for i in range(packed_samples.size()):
		var s: Dictionary = packed_samples[i]
		var sc := maxi(0, int(round(float(s.get("scroll", 0.0)))))
		var x_byte := clampi(int(round(clampf(float(s.get("x_norm", 0.5)), 0.0, 1.0) * 255.0)), 0, 255)
		var flags := int(s.get("flags", 0)) & 0xFF
		var off := header_len + i * sample_size
		if signed_trace:
			_encode_u32(raw, off, sc - prev_scroll)
			prev_scroll = sc
		else:
			var delta := clampi(sc - prev_scroll, 0, 65535)
			_encode_u16(raw, off, delta)
			prev_scroll += delta
		raw[off + sample_size - 2] = x_byte
		raw[off + sample_size - 1] = flags

	var crc := _crc16(raw, total_len - 2)
	_encode_u16(raw, total_len - 2, crc)

	var compressed := raw.compress(FileAccess.COMPRESSION_DEFLATE)
	return PREFIXES[VERSION - ver] + _b64url_encode(compressed)


static func extract_code(text: String) -> String:
	if text.length() > MAX_INPUT_LENGTH:
		return ""
	var idx := -1
	var prefix := ""
	for pf: String in PREFIXES:
		var found := text.find(pf)
		if found >= 0 and (idx < 0 or found < idx):
			idx = found
			prefix = pf
	if idx < 0:
		return ""
	var end := idx + prefix.length()
	for i in range(end, mini(text.length(), idx + MAX_CODE_LENGTH + 1)):
		var ch := text[i]
		var code_pt := ch.unicode_at(0)
		var ok := (
			(code_pt >= 48 and code_pt <= 57) or
			(code_pt >= 65 and code_pt <= 90) or
			(code_pt >= 97 and code_pt <= 122) or
			ch == "-" or ch == "_"
		)
		if not ok:
			break
		end = i + 1
	var length := end - idx
	return text.substr(idx, length) if length > prefix.length() + 8 and length <= MAX_CODE_LENGTH else ""


static func decode(raw_text: String) -> Dictionary:
	var code := extract_code(raw_text)
	if code.is_empty():
		return {"ok": false, "error": "Код вызова SLIP… не найден"}
	var payload := code.substr(PREFIX.length())
	var compressed := _b64url_decode(payload)
	if compressed.is_empty():
		return {"ok": false, "error": "Повреждённый код вызова"}
	code = code.left(PREFIX.length()) + _b64url_encode(compressed)
	var raw := compressed.decompress_dynamic(MAX_DECOMPRESSED, FileAccess.COMPRESSION_DEFLATE)
	if raw.size() < 27:
		return {"ok": false, "error": "Неверный формат кода"}
	var ver := int(raw[2])
	if raw[0] != MAGIC_0 or raw[1] != MAGIC_1 or ver < LEGACY_VERSION or ver > VERSION or code.substr(0, 6) != PREFIXES[VERSION - ver]:
		return {"ok": false, "error": "Неподдерживаемая версия кода"}
	var body_len := raw.size() - 2
	var expected_crc := _decode_u16(raw, body_len)
	if _crc16(raw, body_len) != expected_crc:
		return {"ok": false, "error": "Ошибка контрольной суммы кода"}

	var name_len := int(raw[24])
	var header_len := 25 + name_len
	var signed_trace := ver >= SIGNED_TRACE_VERSION
	var sample_size := 6 if signed_trace else 4
	if name_len > 48 or header_len > body_len or (body_len - header_len) % sample_size != 0:
		return {"ok": false, "error": "Повреждённые данные траектории"}
	if raw[7] >= Cars.LIST.size() or raw[19] > 4:
		return {"ok": false, "error": "В коде неизвестная машина или погода"}

	var name_str := "ГОНЩИК"
	if name_len > 0:
		name_str = sanitize_name(raw.slice(25, header_len).get_string_from_utf8())

	var step_ms := _decode_u16(raw, 20)
	var step_sec := maxf(0.05, float(step_ms) / 1000.0)
	var sample_count := int((body_len - header_len) / sample_size)
	if sample_count == 0:
		return {"ok": false, "error": "В коде нет записи заезда"}
	var samples: Array = []
	var cur_scroll := 0.0
	for i in range(sample_count):
		var off := header_len + i * sample_size
		if signed_trace:
			var delta := _decode_u32(raw, off)
			cur_scroll += float(delta if delta < 0x80000000 else delta - 0x100000000)
			if cur_scroll < 0.0:
				return {"ok": false, "error": "Повреждённые данные траектории"}
		else:
			cur_scroll += float(_decode_u16(raw, off))
		var x_norm := float(raw[off + sample_size - 2]) / 255.0
		var flags := int(raw[off + sample_size - 1])
		samples.append({
			"scroll": cur_scroll,
			"x_norm": x_norm,
			"flags": flags,
		})

	var end_scroll := cur_scroll
	var end_time := float(_decode_u16(raw, 22)) / 10.0
	if end_time <= 0.0 and sample_count > 0:
		end_time = float(maxi(0, sample_count - 1)) * step_sec

	return {
		"ok": true,
		"type": "duel",
		"code": code,
		"id": code_id(_b64url_encode(raw)) if signed_trace else code_id(code),
		"seed": _decode_u32(raw, 3),
		"physics": ver,
		"car_index": clampi(int(raw[7]), 0, Cars.LIST.size() - 1),
		"score": _decode_u32(raw, 8),
		"distance": _decode_u32(raw, 12),
		"near": _decode_u16(raw, 16),
		"tod": float(raw[18]) / 255.0,
		"weather": clampi(int(raw[19]), 0, 4),
		"step_ms": step_ms,
		"step_sec": step_sec,
		"end_time": end_time,
		"end_scroll": end_scroll,
		"name": name_str,
		"samples": samples,
	}


static func code_id(code: String) -> String:
	var h1 := 0x811C9DC5
	var h2 := 0x1000193
	var bytes := code.to_utf8_buffer()
	for b in bytes:
		h1 = ((h1 ^ int(b)) * 16777619) & 0xFFFFFFFF
		h2 = ((h2 * 31) + int(b)) & 0xFFFFFFFF
	return "%08x%08x" % [h1, h2]


static func sample_ghost(data: Dictionary, duel_time: float) -> Dictionary:
	var samples: Array = data.get("samples", [])
	if samples.is_empty():
		return {"scroll": 0.0, "x_norm": 0.5, "braking": false, "boosting": false, "slingshot": false, "rewinding": false, "finished": true}
	var step_sec := maxf(0.05, float(data.get("step_sec", 0.2)))
	var end_time := float(data.get("end_time", float(samples.size() - 1) * step_sec))
	if duel_time >= end_time:
		var last: Dictionary = samples.back()
		return {
			"scroll": float(last.scroll),
			"x_norm": float(last.x_norm),
			"braking": false,
			"boosting": false,
			"slingshot": false,
			"rewinding": false,
			"finished": true,
		}
	var f_idx := clampf(duel_time / step_sec, 0.0, float(samples.size() - 1))
	var i0 := int(floor(f_idx))
	var i1 := mini(i0 + 1, samples.size() - 1)
	var frac := f_idx - float(i0)
	if int(data.get("physics", LEGACY_VERSION)) >= SIGNED_TRACE_VERSION and samples.size() > 1:
		var final_start := float(samples.size() - 2) * step_sec
		if duel_time >= final_start:
			i0 = samples.size() - 2
			i1 = samples.size() - 1
			frac = clampf((duel_time - final_start) / maxf(0.01, end_time - final_start), 0.0, 1.0)
	var s0: Dictionary = samples[i0]
	var s1: Dictionary = samples[i1]
	var flags := int(s0.flags)
	return {
		"scroll": lerpf(float(s0.scroll), float(s1.scroll), frac),
		"x_norm": lerpf(float(s0.x_norm), float(s1.x_norm), frac),
		"steer": float(s1.x_norm) - float(s0.x_norm),
		"braking": (flags & 1) != 0,
		"boosting": (flags & 2) != 0,
		"full_nitro": (flags & 16) != 0,
		"slingshot": (flags & 4) != 0,
		"rewinding": (flags & 8) != 0,
		"finished": false,
	}


static func weather_label(w: int) -> String:
	match w:
		1:
			return "ОБЛАЧНО"
		2:
			return "ДОЖДЬ"
		3:
			return "ГРОЗА"
		4:
			return "ТУМАН"
		_:
			return "ЯСНО"


static func time_label(tod: float) -> String:
	var h := int(fposmod(tod * 24.0 + 6.0, 24.0))
	if h >= 6 and h < 17:
		return "ДЕНЬ"
	if h >= 17 and h < 21:
		return "ЗАКАТ"
	if h >= 21 or h < 5:
		return "НОЧЬ"
	return "РАССВЕТ"


static func daily_challenge(date_dict: Dictionary = {}) -> Dictionary:
	var d := date_dict if not date_dict.is_empty() else Time.get_date_dict_from_system()
	var y := int(d.get("year", 2026))
	var m := int(d.get("month", 1))
	var day := int(d.get("day", 1))
	var date_key := "%04d-%02d-%02d" % [y, m, day]
	var raw_key := y * 10000 + m * 100 + day
	var rng := RandomNumberGenerator.new()
	rng.seed = (raw_key * 2654435761) & 0x7FFFFFFF
	if rng.seed == 0:
		rng.seed = 20261119
	var seed_val := rng.randi() & 0x7FFFFFFF
	if seed_val == 0:
		seed_val = 777123
	var car_idx := rng.randi_range(0, Cars.LIST.size() - 1)
	var tod_choices := [0.15, 0.42, 0.68, 0.90]
	var tod := float(tod_choices[rng.randi_range(0, tod_choices.size() - 1)])
	var weather := WEATHER.pick(rng.randi_range(0, 99))
	var car := Cars.get_car(car_idx)
	return {
		"ok": true,
		"type": "daily",
		"date_key": date_key,
		"seed": seed_val,
		"car_index": car_idx,
		"tod": tod,
		"weather": weather,
		"weather_label": weather_label(weather),
		"time_label": time_label(tod),
		"bronze": _daily_target(car, 6500.0),
		"silver": _daily_target(car, 14500.0),
		"gold": _daily_target(car, 26000.0),
	}


static func _daily_target(car: Dictionary, base: float) -> int:
	var target := base * float(car.top) / 1150.0
	if car.perk_id == "hyperdrive":
		# At cruising speed Hyperdrive starts around 4.25 km. Leave room for
		# slowing down in traffic while accounting for its extra points.
		target += maxf(0.0, target - HYPERDRIVE_CRUISE_DISTANCE) * HYPERDRIVE_DAILY_UPTIME
	return roundi(target / 500.0) * 500


static func format_share_message(data: Dictionary, code: String, is_rematch := false) -> String:
	var car := Cars.get_car(int(data.get("car_index", 0)))
	var score := int(data.get("score", 0))
	var dist := int(data.get("distance", 0))
	var w_lbl := weather_label(int(data.get("weather", 0))).to_lower()
	var t_lbl := time_label(float(data.get("tod", 0.15))).to_lower()
	var head := "Реванш в SLIPSTREAM 🏁" if is_rematch else "Вызов в SLIPSTREAM 🏁"
	var action := "Сохрани вложение и выбери «Открыть файл заезда» в разделе «Вызовы → Дуэли с друзьями»."
	if code.begins_with("SLIP"):
		action = "Вставь этот текст в «Вызовы → Дуэли с друзьями»."
	return "%s\n\n%s очк. · %s м · %s\n%s, %s\n\nКод вызова\n%s\n\n%s\n\nСкачать SLIPSTREAM в RuStore\n%s" % [
		head, _format_number(score), _format_number(dist), str(car.name), t_lbl.capitalize(), w_lbl, code, action, RUSTORE_URL,
	]


static func _format_number(value: int) -> String:
	var digits := str(value)
	for i in range(digits.length() - 3, 0, -3):
		digits = digits.insert(i, " ")
	return digits
