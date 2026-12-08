extends TestCase
## Procedural level validity + automated gameplay simulations (bot playthroughs).

func test_exactly_100_levels_with_expected_structure() -> void:
	eq(LevelGen.LEVEL_COUNT, 100, "count")
	var bosses := 0
	for i in 100:
		var d := LevelGen.get_level(i)
		eq(d.index, i, "index")
		eq(d.sector, i / 10, "sector")
		if d.is_boss():
			bosses += 1
			eq(d.number, 10, "boss at the end of each sector")
	eq(bosses, 10, "ten bosses")

func test_all_levels_pass_validation() -> void:
	for i in 100:
		var d := LevelGen.get_level(i)
		var problems := LevelGen.validate(d)
		ok(problems.is_empty(), "level %d (%s): %s" % [i, d.title, ", ".join(problems)])

func test_levels_are_deterministic() -> void:
	for i in [0, 17, 42, 99]:
		var a := LevelGen.generate(i)
		var b := LevelGen.generate(i)
		eq(a.kinds, b.kinds, "level %d layout" % i)
		eq(a.colors, b.colors, "level %d colours" % i)

func test_levels_are_varied() -> void:
	var seen := {}
	for i in 100:
		seen["|".join(LevelGen.get_level(i).kinds)] = true
	ok(seen.size() >= 98, "at least 98 distinct layouts (%d)" % seen.size())

func test_difficulty_curve_introduces_materials() -> void:
	var kinds_seen := {}
	for i in 100:
		for row in LevelGen.get_level(i).kinds:
			for ch in row:
				kinds_seen[ch] = true
	for ch in ["1", "2", "3", "4", "#", "g", "c", "x", "p"]:
		ok(kinds_seen.has(ch), "material '%s' is used somewhere" % ch)
	var first := LevelGen.get_level(0)
	for row in first.kinds:
		ok(not row.contains("#") and not row.contains("x") and not row.contains("4"), "level 1 is gentle")

func test_obstacles_stay_out_of_the_brick_area_in_both_orientations() -> void:
	for i in 100:
		var d := LevelGen.get_level(i)
		for fs in [FieldSpec.portrait(), FieldSpec.landscape_field()]:
			var brick_bottom: float = fs.top + d.rows() * fs.cell_h
			for o in d.obstacles:
				var y: float = fs.top + float(o["cy"]) * fs.cell_h
				var reach: float = _reach(o, fs)
				ok(y - reach > brick_bottom - 4.0, "level %d obstacle clear of bricks (%s)" % [i, "land" if fs.landscape else "port"])
				ok(y + reach < fs.paddle_y - 90.0, "level %d obstacle leaves room above paddle (%s)" % [i, "land" if fs.landscape else "port"])

func _reach(o: Dictionary, fs: FieldSpec) -> float:
	match o["kind"]:
		"sweep":
			return float(o["len"]) * fs.w + float(o["th"])
		"orbit":
			return 0.5 * float(o["ax"]) * fs.w + float(o["th"])
	return float(o["th"]) + 3.0

func test_boss_guard_rows_are_clear_of_boss() -> void:
	for sector in 10:
		var d := LevelGen.get_level(sector * 10 + 9)
		for fs in [FieldSpec.portrait(), FieldSpec.landscape_field()]:
			var s := BreakerSim.new()
			s.start_level(d, fs, 1)
			var lowest := 0.0
			for t in [0.0, 1.0, 2.0, 3.0, 5.0, 8.0, 13.0]:
				s.boss_t = t
				lowest = maxf(lowest, s._boss_pos_at(t).y + s.boss_r)
			var first_brick := 1e9
			for r in d.rows():
				if d.kinds[r].replace(".", "") != "":
					first_brick = fs.top + r * fs.cell_h
					break
			ok(lowest <= first_brick + 6.0, "sector %d boss (%.0f) clear of guard bricks (%.0f) in %s" % [sector, lowest, first_brick, "land" if fs.landscape else "port"])

## Plays a level with the bot. Returns {done, time, lost, stuck}
func _play(idx: int, fs: FieldSpec, max_time: float, seed_v: int) -> Dictionary:
	var s := BreakerSim.new()
	s.start_level(LevelGen.get_level(idx), fs, seed_v)
	var bot := Bot.new(s, seed_v)
	var dt := 1.0 / 60.0
	var t := 0.0
	var last_progress := 0.0
	var last_remaining := s.remaining
	var last_boss := s.boss_hp
	var worst_gap := 0.0
	var attempts := 0
	while t < max_time:
		var tgt := bot.decide(dt)
		s.step(dt, tgt)
		s.drain_events()
		t += dt
		if s.remaining != last_remaining or absf(s.boss_hp - last_boss) > 0.01:
			last_remaining = s.remaining
			last_boss = s.boss_hp
			last_progress = t
		worst_gap = maxf(worst_gap, t - last_progress)
		if s.phase == BreakerSim.Phase.COMPLETE:
			return {"done": true, "time": t, "lost": s.balls_lost, "gap": worst_gap, "score": s.score}
		if s.phase == BreakerSim.Phase.FAILED:
			attempts += 1
			s.start_level(LevelGen.get_level(idx), fs, seed_v + attempts * 101)
			bot = Bot.new(s, seed_v + attempts)
			if attempts >= 3:
				return {"done": false, "time": t, "lost": 9, "gap": worst_gap, "failed": true}
		for b in s.balls:
			if not (is_finite(b.pos.x) and is_finite(b.pos.y) and is_finite(b.vel.x)):
				return {"done": false, "time": t, "nan": true, "gap": worst_gap}
	return {"done": false, "time": t, "lost": s.balls_lost, "gap": worst_gap, "remaining": s.remaining, "timeout": true}

func test_bot_completes_sample_levels_portrait() -> void:
	for i in [0, 1, 5, 9, 10, 14, 19, 23, 29, 36, 45, 54, 59, 63, 72, 81, 89, 94, 98, 99]:
		var r := _play(i, FieldSpec.portrait(), 420.0, 3 + i)
		ok(r["done"], "level %d should be completable by the bot: %s" % [i, str(r)])
		if r.get("gap", 0.0) > 75.0:
			fail("level %d: %.0f s without any progress (possible physics loop)" % [i, r["gap"]])

func test_bot_completes_sample_levels_landscape() -> void:
	for i in [0, 9, 19, 33, 47, 59, 77, 99]:
		var r := _play(i, FieldSpec.landscape_field(), 420.0, 11 + i)
		ok(r["done"], "level %d (landscape) should be completable: %s" % [i, str(r)])
