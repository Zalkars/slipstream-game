extends Node

var failures := 0


class ShareSheet extends RefCounted:
	var filename := ""
	var document := ""
	var invitation := ""

	func shareReplay(name: String, content: String, text: String) -> bool:
		filename = name
		document = content
		invitation = text
		return true


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _ready() -> void:
	call_deferred("run")

func run() -> void:
	var game := Game.new()
	game.use_3d_cars = false
	add_child(game)
	game.set_process(false)

	check_slingshot(game)
	check_chrono_shield(game)
	check_all_car_perks(game)
	check_traffic_signals_and_events(game)
	check_challenge_codec_and_determinism(game)
	check_day_night(game)
	await check_main_duel_and_daily_rewards()

	print("[features] slingshot, chrono-shield, 9 car perks, road events, signals, ghost codec & duel/daily rewards: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	get_tree().quit(1 if failures else 0)


func check_slingshot(game: Game) -> void:
	game.challenge_config = {}
	game.car_index = 0
	game.start_run()
	game.cars = [{"lane": game.lane, "x": game.player_x, "y": game.player_y - game.car_h * 2.0, "w": game.car_w, "h": game.car_h, "cur_speed": game.speed}]
	var ready_hits := [0]
	var fired_hits := [0]
	var cb_r := func(): ready_hits[0] += 1
	var cb_f := func(_c: int, _p: int): fired_hits[0] += 1
	game.slingshot_ready.connect(cb_r)
	game.slingshot_fired.connect(cb_f)
	for _i in range(75):
		game._update_slipstream(1.0 / 60.0)
	check(game.slingshot_charge >= 0.99 and ready_hits[0] == 1, "Slipstream must charge Slingshot to ready once")
	# Grace buffer holds briefly after leaving draft
	game.cars.clear()
	game._update_slipstream(0.20)
	check(game.slingshot_charge >= 0.99, "Slingshot grace must survive brief gap before lane snap")
	var nitro_before := game.nitro
	var bonus_before := game.bonus
	game.move_lane(1)
	check(fired_hits[0] == 1 and game.slingshot_t > 0.5 and game.slingshot_charge == 0.0, "Lane change must fire Slingshot Snap")
	check(game.nitro > nitro_before + 0.15 and game.bonus > bonus_before, "Slingshot Snap must award nitro and bonus points")
	game.slingshot_ready.disconnect(cb_r)
	game.slingshot_fired.disconnect(cb_f)


func check_chrono_shield(game: Game) -> void:
	game.challenge_config = {}
	game.car_index = 0
	game.start_run()
	game.nitro = 1.0
	game.rewind_frames = [game._snapshot_state()]
	var shield_hits := [0]
	var cb := func(): shield_hits[0] += 1
	game.chrono_shield_triggered.connect(cb)
	game._crash(true)
	check(shield_hits[0] == 1 and game.rewinding and not game.running, "Full 3 nitros must trigger Chrono-Shield instead of game over")
	game._tick_rewind(0.05)
	check(not game.rewinding and game.running and not game.crashed, "Chrono-Shield rewind must restore active driving state")
	check(game.nitro < 0.01, "Chrono-Shield must consume 3 nitro charges and not restore old nitro from snapshot")
	check(game._rewind_invuln > 1.0, "Chrono-Shield must grant brief post-rewind invulnerability")
	game.chrono_shield_triggered.disconnect(cb)

	# Without 3 full charges, crash ends the run
	game.start_run()
	game.nitro = 0.85
	game.rewind_frames = [game._snapshot_state()]
	game._crash(true)
	check(game.crashed and not game.rewinding, "Partial nitro must not trigger Chrono-Shield")


func check_all_car_perks(game: Game) -> void:
	# 0: HATCH compact hitbox
	game.challenge_config = {}
	game.car_index = 0
	game.start_run()
	check(is_equal_approx(game.hitbox_w_mult, 0.88), "HATCH must have 0.88 hitbox width multiplier")

	# 1: VAN magnet + 35% coin bonus
	game.car_index = 1
	game.start_run()
	game.distance = 100.0
	game.pickup_coins = 0
	game.near = 0
	check(game._coins_total() == 14, "VAN must apply +35% coin multiplier")
	var coin_x := game._lane_x(game.lane + 1)
	game.items = [{"lane": game.lane + 1, "x": coin_x, "y": game.player_y, "kind": 0, "phase": 0.0}]
	game._move_items(0.05)
	check(game.items.is_empty() or float(game.items[0].x) < coin_x, "VAN magnet must pull coins from adjacent lane")

	# 2: SEDAN GT wide cutin
	game.car_index = 2
	game.start_run()
	game.speed = 900.0
	game.nitro = 0.0
	game.move_lane(1)
	check(game._cutin_window > Game.CUTIN_WINDOW, "SEDAN GT must extend cutin window")

	# 3: OFF-ROAD puddles & lightbar signal
	game.car_index = 3
	game.start_run()
	game.wetness = 0.8
	game.puddles = [{"x": 0.5, "y": 0.0, "rx": 120.0, "ry": 120.0, "rot": 0.0, "phase": 0.0}]
	game.scroll = game.player_y
	game.player_x = game.road_x + game.road_w * 0.5
	var n0 := game.nitro
	game._check_offroad_puddles()
	check(game.nitro > n0 and game.bonus >= 85.0, "OFF-ROAD puddle crossing must award points and nitro")

	# 4: MUSCLE nitro ramming
	game.car_index = 4
	game.start_run()
	game.nitro = 1.0
	check(game.tap_nitro() and game.ram_charges == 1, "MUSCLE nitro must grant 1 ram charge")
	var target := {"lane": game.lane, "x": game.player_x, "y": game.player_y - 10.0, "w": game.car_w, "h": game.car_h, "kind": 0, "rel": 0.7, "cur_speed": 400.0, "braking": false, "near": false, "cutin": false}
	game.cars = [target]
	game._move_traffic(1.0 / 60.0, game.speed, game.base_speed, false)
	check(not game.crashed and game.ram_charges == 0 and bool(target.get("rammed", false)), "MUSCLE under nitro must ram passenger car without crashing")

	# 5: PICKUP 4th nitro tank
	game.car_index = 5
	game.start_run()
	check(is_equal_approx(game.nitro, Game.NITRO_SEG * 2.0) and game.max_nitro > 1.3, "PICKUP must start with 2 charges and hold 4 segments")
	game.nitro = game.max_nitro
	game.rewind_frames = [game._snapshot_state()]
	game._crash(true)
	game._tick_rewind(0.05)
	check(absf(game.nitro - Game.NITRO_SEG) < 0.02, "PICKUP Chrono-Shield consumes 3 charges and leaves 4th charge")

	# 6: SPORT carbon brakes
	game.car_index = 6
	game.start_run()
	check(game.brake_heat_mult < 0.6 and game.slingshot_rate_mult > 1.3, "SPORT must heat brakes slower and charge slingshot faster")

	# 7: VOLT EV regen brake
	game.car_index = 7
	game.start_run()
	game.nitro = 0.0
	game.braking = true
	game.speed = 600.0
	game._tick(0.5)
	check(game.nitro > 0.10, "VOLT EV braking must regenerate nitro")

	# 8: HYPER hyperdrive
	game.car_index = 8
	game.start_run()
	game.boosting = true
	game.boost_t = 1.0
	game.speed = 1350.0
	game._tick(0.016)
	check(game.hyperdrive_active and game._effective_score_mult() >= 2, "HYPER above 310 km/h must activate Hyperdrive 2x score")


func check_traffic_signals_and_events(game: Game) -> void:
	game.challenge_config = {}
	game.car_index = 0
	game.start_run()
	var c := {"lane": 1, "x": game._lane_x(1), "y": 400.0, "w": game.car_w, "h": game.car_h, "kind": 0, "rel": 0.7, "cur_speed": 400.0, "braking": false}
	game.cars = [c]
	check(game._try_start_lane_change(c, false), "Car with open neighbors must start signaling lane change")
	var sig := int(c.get("signal_dir", 0))
	check(sig != 0 and float(c.get("signal_t", 0.0)) > 1.0, "Turn signal must telegraph before moving")
	for _i in range(85):
		game._update_traffic_signals(1.0 / 60.0)
	check(int(c.lane) == 1 + sig, "Car must move into signaled lane after telegraph finishes")

	# Wall safety check: 3 other lanes blocked at same Y -> 4th must refuse lane change
	game.cars = [
		{"lane": 0, "x": game._lane_x(0), "y": 400.0, "w": game.car_w, "h": game.car_h},
		{"lane": 2, "x": game._lane_x(2), "y": 400.0, "w": game.car_w, "h": game.car_h},
		{"lane": 3, "x": game._lane_x(3), "y": 400.0, "w": game.car_w, "h": game.car_h},
	]
	check(not game._lane_wall_safe(400.0, 1), "Lane safety guard must reject changes that block all 4 lanes")

	# Radar fast check
	game.start_run()
	game.road_event_type = Game.EVENT_RADAR
	game.road_event = {"type": Game.EVENT_RADAR, "mode": "fast", "target_kmh": 200, "y": game.player_y - 10.0, "warned": true, "resolved": false}
	game.speed = 980.0
	var c_before := game.pickup_coins
	game._update_road_events(0.05, 50.0)
	check(game.pickup_coins == c_before + 25, "Passing speed radar above target km/h must award 25 coins")

	# Roadworks barrier crash
	game.start_run()
	game.closed_lane = 0
	game.lane = 0
	game.player_x = game._lane_x(0)
	game.road_event_type = Game.EVENT_ROADWORKS
	game.road_event = Game.roadworks_layout(0, game.speed)
	game.road_event["warned"] = true
	game.road_event["y"] = game.player_y + float(game.road_event.lead) + 200.0
	game._update_road_events(0.016, 10.0)
	check(game.crashed, "Hitting solid roadworks barrier must crash player")


func check_challenge_codec_and_determinism(game: Game) -> void:
	# Determinism across two identical seeded runs
	var cfg := {"type": "duel", "seed": 987654, "car_index": 4, "tod": 0.68, "weather": Game.WEATHER_STORM, "name": "АЛЕКС", "score": 12000, "distance": 900, "end_scroll": 12000.0, "samples": [{"scroll": 0.0, "x_norm": 0.375, "flags": 0}]}
	var snapshots := []
	for run_i in range(2):
		game.challenge_config = cfg.duplicate(true)
		game.start_run()
		for _step in range(180):
			game._tick(1.0 / 30.0)
		var car_sig: Array = []
		for c in game.cars:
			car_sig.append([int(c.lane), snapped(float(c.y), 0.01), str(c.silhouette)])
		snapshots.append([game.weather_state, game.free_lane, car_sig, game.items.size()])
	check(snapshots[0] == snapshots[1], "Identical challenge seeds must produce identical traffic & road state")

	# Codec roundtrip + telegram text wrapping + marathon downsampling + corruption check
	var samples: Array = []
	for i in range(1400):
		samples.append({"scroll": float(i * 120), "x_norm": 0.375 if i % 2 == 0 else 0.625, "flags": i % 4})
	var payload := {
		"seed": 445566,
		"car_index": 6,
		"score": 54321,
		"distance": 4210,
		"near": 19,
		"tod": 0.68,
		"weather": 3,
		"step_ms": 200,
		"end_time": 280.0,
		"name": "Максим",
		"samples": samples,
	}
	var code := ChallengeCodec.encode(payload)
	check(code.begins_with(ChallengeCodec.PREFIX) and code.length() < 900, "Encoded marathon ghost must stay compact: len=%d" % code.length())
	var msg := ChallengeCodec.format_share_message(payload, code, false)
	check(msg.ends_with("\n\nСкачать SLIPSTREAM в RuStore\n" + ChallengeCodec.RUSTORE_URL),
		"The share message ends with a separated RuStore link")
	var short := ChallengeFiles.short_code(code)
	var short_msg := ChallengeCodec.format_share_message(payload, short, true)
	check(short.length() == 8 and not short_msg.contains(code)
		and ChallengeFiles.extract_code(short_msg) == short
		and ChallengeFiles.extract_code(short_msg.replace("\n", " ")) == short
		and ChallengeFiles.normalize_code(short.to_lower()) == short,
		"A short invite parses from both a multiline message and a single-line paste")
	var decoded := ChallengeCodec.decode(msg)
	check(bool(decoded.get("ok", false)), "Codec must extract and decode code from Telegram message")
	check(int(decoded.seed) == 445566 and int(decoded.car_index) == 6 and int(decoded.score) == 54321, "Decoded metadata must match")
	check(str(decoded.name) == "Максим", "Decoded UTF-8 rival name must match")
	var gs := ChallengeCodec.sample_ghost(decoded, 10.0)
	check(not bool(gs.finished) and float(gs.scroll) > 0.0, "Ghost sampler must interpolate active trace")
	var gs_end := ChallengeCodec.sample_ghost(decoded, 300.0)
	check(bool(gs_end.finished), "Ghost sampler must report finished past end_time")
	check(int(decoded.get("physics", 0)) == ChallengeCodec.VERSION, "New codes carry the current simulation version")
	var legacy_payload := payload.duplicate()
	legacy_payload["physics"] = 2
	var slip2 := ChallengeCodec.encode(legacy_payload)
	var slip2_decoded := ChallengeCodec.decode(slip2)
	check(slip2.begins_with("SLIP2-") and bool(slip2_decoded.get("ok", false)) and int(slip2_decoded.get("physics", 0)) == 2,
		"SLIP2 codes retain the previous simulation version")
	legacy_payload["physics"] = 1
	var legacy := ChallengeCodec.encode(legacy_payload)
	check(legacy.begins_with("SLIP1-"), "Legacy physics must encode as SLIP1")
	var legacy_dec := ChallengeCodec.decode("Challenge: " + legacy)
	check(bool(legacy_dec.get("ok", false)) and int(legacy_dec.get("physics", 0)) == 1, "SLIP1 code must decode with physics 1")
	var forged := ChallengeCodec.decode("SLIP2-" + legacy.substr(6))
	check(not bool(forged.get("ok", false)), "Prefix must match the payload version")
	var bad := ChallengeCodec.decode("SLIP1-abc123invalid")
	check(not bool(bad.get("ok", false)), "Invalid challenge payload must be rejected")
	var missing := ChallengeCodec.decode("hello world without code")
	check(not bool(missing.get("ok", false)), "Message without SLIP1 code must be rejected")
	var rewind := ChallengeCodec.decode(ChallengeCodec.encode({
		"name": "🏁🏁🏁🏁🏁🏁🏁🏁🏁🏁🏁🏁",
		"end_time": 0.5,
		"samples": [
			{"scroll": 0, "x_norm": 0.3, "flags": 0},
			{"scroll": 240, "x_norm": 0.35, "flags": 8},
			{"scroll": 90, "x_norm": 0.35, "flags": 8},
			{"scroll": 132, "x_norm": 0.4, "flags": 0},
		],
	}))
	check(bool(rewind.ok) and str(rewind.name).length() == 12 and float(rewind.samples[2].scroll) == 90,
		"SLIP5 preserves rewinds and a full Unicode nickname")
	check(float(ChallengeCodec.sample_ghost(rewind, 0.45).scroll) > 105.0,
		"The final segment interpolates to the actual end time")
	legacy_payload["physics"] = 4
	check(bool(ChallengeCodec.decode(ChallengeCodec.encode(legacy_payload)).ok), "SLIP4 remains playable")

	var d1 := ChallengeCodec.daily_challenge({"year": 2026, "month": 11, "day": 19})
	var d2 := ChallengeCodec.daily_challenge({"year": 2026, "month": 11, "day": 20})
	check(int(d1.seed) != int(d2.seed), "Daily challenge seed must vary across dates")


func check_day_night(game: Game) -> void:
	game.challenge_config = {}
	game.start_demo()
	game.time_of_day = 0.70
	game.start_run()
	check(is_equal_approx(game.time_of_day, 0.70), "A new run continues the menu's time of day")
	game.start_demo()
	check(is_equal_approx(game.time_of_day, 0.70), "Returning to the menu keeps the time of day")
	# Darkness never changes faster than 1% per second of real time.
	var steepest := 0.0
	var step := 1.0 / game.DAY_LENGTH
	var tod := 0.0
	while tod < 1.0:
		game.time_of_day = tod
		var a := game.get_night_factor()
		game.time_of_day = tod + step
		steepest = maxf(steepest, absf(game.get_night_factor() - a))
		tod += step
	check(steepest < 0.01, "Dusk and dawn are gradual (max %.4f per second)" % steepest)
	var night_s := 0.0
	tod = 0.0
	while tod < 1.0:
		game.time_of_day = tod
		if game.get_night_factor() > 0.85:
			night_s += 1.0
		tod += step
	check(night_s >= 180.0, "A night lasts minutes, not seconds (%d s)" % int(night_s))
	check(game.DAY_LENGTH <= 1200.0 and night_s >= 240.0, "Night comes round within 20 minutes and lasts at least 4")
	# Training and challenges run at their own hour; the session clock goes on.
	game.challenge_config = {}
	game.start_demo()
	game.time_of_day = 0.70
	game.start_run(true)
	check(is_equal_approx(game.time_of_day, 0.15), "Driver training runs at its own morning hour")
	game._update_weather(60.0)
	game.start_demo()
	check(is_equal_approx(game.time_of_day, 0.70 + 60.0 / game.DAY_LENGTH), "A training crash does not rewind the session clock")
	game.challenge_config = {"type": "daily", "seed": 5, "car_index": 0, "tod": 0.2, "weather": 0}
	game.start_run()
	game.challenge_config = {}
	game.start_run()
	check(game.time_of_day > 0.69 and game.get_night_factor() > 0.9, "The next free run is back at the session's hour")
	# The sun swings the shadows across the day and the moon takes over.
	var dawn := Game.sun_state(0.02)
	var noon := Game.sun_state(0.26)
	var dusk := Game.sun_state(0.50)
	var midnight := Game.sun_state(0.70)
	check(Vector2(dawn.offset).x < -0.3 and Vector2(dusk.offset).x > 0.3, "Shadows point away from a rising and a setting sun")
	check(Vector2(noon.offset).length() < Vector2(dawn.offset).length() and float(noon.strength) > 0.8, "Noon shadows are short and strong")
	check(bool(midnight.moon) and float(midnight.strength) < 0.35, "Night shadows are faint moon shadows")
	var bounds := Rect2(Vector2.ZERO, Vector2.ONE)
	for i in range(129):
		var fraction := float(i) / 128.0
		var state := Game.sun_state(lerpf(Game.SUNRISE_TOD, Game.SUNSET_TOD, fraction))
		check(not bounds.has_point(state.screen), "The sun stays outside the road viewport at every hour")
	game.time_of_day = 0.26
	game._snap_challenge_weather(0.26, Game.WEATHER_STORM)
	game.update_sun()
	var storm_a := Art.sun_alpha
	game._snap_challenge_weather(0.26, Game.WEATHER_CLEAR)
	game.update_sun()
	check(storm_a < Art.sun_alpha * 0.5, "Overcast skies soften the shadows")


func check_main_duel_and_daily_rewards() -> void:
	Sfx.set_music_enabled(false)
	var main = load("res://tests/main_without_persistence.gd").new()
	main.cars_3d = false
	main.music_on = false
	main.tutorial_done = true
	add_child(main)
	main.game.set_process(false)

	main.start_game()
	main._show_event_banner("ПЕРВОЕ", "СОБЫТИЕ", Color.WHITE)
	main._show_event_banner("ВТОРОЕ", "СОБЫТИЕ", Color.WHITE)
	main._show_event_banner("ВТОРОЕ", "СОБЫТИЕ", Color.WHITE)
	check(main.event_banner_title.text == "ПЕРВОЕ" and main._event_banner_queue.size() == 1,
		"An active notification is preserved and duplicate pending notifications are merged")
	main._update_event_banner(main.EVENT_BANNER_TIME)
	check(not main.event_banner.visible and main._event_banner_queue.size() == 1,
		"Notifications pause between each other")
	main._update_event_banner(main.EVENT_BANNER_GAP)
	check(main.event_banner_title.text == "ВТОРОЕ" and main.event_banner.visible,
		"Pending notification appears after the pause")
	main._show_event_banner("ОЧЕНЬ ДЛИННЫЙ ЗАГОЛОВОК УВЕДОМЛЕНИЯ О СОБЫТИИ НА ТРАССЕ", "И ДЛИННАЯ ПОДПИСЬ, КОТОРАЯ НЕ ВЛЕЗАЕТ В ОДНУ СТРОКУ", Color.WHITE)
	main._update_event_banner(main.EVENT_BANNER_TIME)
	main._update_event_banner(main.EVENT_BANNER_GAP)
	check(main.event_banner.size.y <= 60.0 and main.event_banner.position.y < 400.0,
		"A long notification stays one compact line under the score")
	main.start_game()
	check(not main.event_banner.visible and main._event_banner_queue.is_empty(),
		"A new race clears active and pending notifications")

	main.control_mode = "buttons"
	main.start_game()
	main.pad_left._update_touch(1, true)
	main.zones_pad._process(0.035)
	main.pad_right._update_touch(2, true)
	check(main.game.braking and main.game.lane == 1, "Both dedicated steering buttons brake without turning")
	main.brake_btn._update_touch(3, true)
	main.pad_left._update_touch(1, false)
	main.pad_right._update_touch(2, false)
	check(main.game.braking, "The brake pedal remains held when a chord is released")
	main.brake_btn._update_touch(3, false)
	check(not main.game.braking and main.game.lane == 1, "Releasing both brake sources leaves steering unchanged")

	main.show_garage()
	main._select_garage_slot(1)
	check(main.g_race.disabled and main.g_stage.car.id == 1, "Garage previews the selected locked model")
	main._garage_action()
	check(not main.g_race.disabled and main.owned.has(1) and main.selected == 1, "Buying a car unlocks its race action")

	# Daily challenge grants bronze/silver/gold once per day
	main._sync_daily_date()
	var daily := ChallengeCodec.daily_challenge()
	main.active_challenge = daily
	main.start_game()
	var coins_before: int = main.coins
	main.game.score = float(int(daily.silver) + 100)
	main.game.distance = 0.0
	main.game.pickup_coins = 0
	main.game.near = 0
	main.game.finish_run()
	# Record bonus (+25 since best was 0) + bronze (100) + silver (200) = 325
	check(main.daily_tier == 2 and main.coins == coins_before + 325, "Daily challenge must award Bronze+Silver once")
	# Second attempt hitting Silver again must NOT double-pay Bronze/Silver
	var coins_after_first: int = main.coins
	main.active_challenge = daily
	main.start_game()
	main.game.score = float(int(daily.silver) + 50)
	main.game.distance = 0.0
	main.game.finish_run()
	check(main.coins == coins_after_first, "Daily challenge must not double-pay claimed tiers")
	main._sync_daily_date("2000-01-01")
	main._sync_daily_date(str(daily.date_key))
	check(main.daily_tier == 2 and main.daily_best == int(daily.silver) + 100,
		"Returning to a previously played day restores its record and claimed rewards")

	# Duel victory awards +150 once per code_id
	var duel := {"type": "duel", "id": "testduel123", "seed": 12345, "car_index": 0, "score": 1000, "distance": 500, "tod": 0.15, "weather": 0, "name": "БОБ", "end_scroll": 6000.0, "samples": [{"scroll": 0.0, "x_norm": 0.375, "flags": 0}]}
	main.active_challenge = duel
	main.start_game()
	var cb: int = main.coins
	main.game.score = 1500
	main.game.distance = 0.0
	main.game.finish_run()
	check(main.coins == cb + 150 and main.beaten_duels.has("testduel123"), "First duel win must award +150 coins")
	main.active_challenge = duel
	main.start_game()
	var cb2: int = main.coins
	main.game.score = 1600
	main.game.distance = 0.0
	main.game.finish_run()
	check(main.coins == cb2, "Repeating already-beaten duel must not double-pay +150")
	main.show_challenges()
	main._select_challenge_tab(1)
	check(not main.ch_tabs[0].button_pressed and main.ch_tabs[1].button_pressed,
		"Exactly the selected challenge tab is active")
	var imported := ChallengeCodec.encode(duel)
	var short := ChallengeFiles.short_code(imported)
	var replay_path := "res://tests/.offline-replay-%d.slipstream" % Time.get_ticks_usec()
	check(ChallengeFiles.write(replay_path, imported) == OK, "Challenge writes a portable replay file")
	main._on_challenge_code_edited("A2CD6X90" if short != "A2CD6X90" else "ABCD1234")
	main._import_challenge_file(replay_path)
	check(main.ch_accept_btn.disabled and main.incoming_challenge_code.is_empty(), "An unrelated attachment cannot load the requested challenge")
	main._on_challenge_code_edited(ChallengeCodec.format_share_message(duel, short))
	check(main.ch_accept_btn.disabled, "A short invite waits for its replay file")
	main._import_challenge_file(replay_path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(replay_path))
	check(not main.ch_accept_btn.disabled and main.incoming_challenge_code == imported and main.ch_code_input.text == short,
		"Opening an attachment loads its 3D replay without a network")
	main._on_challenge_code_edited(ChallengeCodec.format_share_message(duel, imported))
	check(not main.ch_accept_btn.disabled and main.incoming_challenge_code == imported, "Full codes continue to import offline")
	main._start_duel_challenge()
	# Duels force the baked 3D cars even in a 2D session, and that session now
	# decodes the atlases lazily: give the background load its frames instead
	# of blocking the race start.
	var art_frames := 0
	while not main.game.race_art.is_enabled() and art_frames < 900:
		main.game.refresh_car_art()
		await get_tree().process_frame
		art_frames += 1
	var expected: Dictionary = main.game.race_art.take(Cars.get_car(0))
	check(main.game.use_3d_cars and not expected.is_empty(), "Duels use baked 3D even with the normal 2D preference")
	for replay in range(3):
		main.start_game()
		check(main.game._race_sprite(main.game._ghost_art) == expected and not expected.is_empty(),
			"Restarting a duel must retain the shared model on attempt %d" % replay)
	main.game.score = 1500
	main.game.finish_run()
	var outgoing: String = main.last_challenge_code
	check(bool(ChallengeCodec.decode(outgoing).ok), "A finished duel provides a valid rematch code")
	main.show_challenges()
	var share := ShareSheet.new()
	main._native_challenges = share
	main._share_challenge(main.ch_share_btn)
	var outgoing_short := ChallengeFiles.short_code(outgoing)
	check(share.filename == ChallengeFiles.filename(outgoing_short)
		and share.document == ChallengeFiles.contents(outgoing)
		and ChallengeFiles.extract_code(share.invitation) == outgoing_short
		and share.invitation.ends_with(ChallengeCodec.RUSTORE_URL)
		and not share.invitation.contains(outgoing),
		"The Android sharesheet receives the short invite and a separate full replay attachment")
	main._on_challenge_code_edited("повреждённый текст")
	check(main.ch_accept_btn.disabled and main.incoming_challenge_code == imported and main.last_challenge_code == outgoing,
		"Invalid input cannot launch a race or overwrite a saved challenge")
	main._on_challenge_code_edited("")
	check(main.incoming_challenge_code.is_empty() and not main.game.use_3d_cars,
		"Clearing an import keeps the regular 2D preference outside the duel")

	main.free()
