extends TestCase
## Simulation tests: collision accuracy, tunnelling, paddle rebounds, multiball, power-ups,
## level completion, anti-loop protection, orientation changes and save/restore.

func _def(kinds: Array, colors: Array = []) -> LevelDef:
	var d := LevelDef.new()
	var ks: Array[String] = []
	var cs: Array[String] = []
	for i in kinds.size():
		ks.append(kinds[i])
		cs.append(colors[i] if i < colors.size() else "0".repeat(12))
	d.kinds = ks
	d.colors = cs
	d.ball_speed = 500.0
	d.drop_rate = 0.0
	return d

func _sim(kinds: Array, portrait := true) -> BreakerSim:
	var s := BreakerSim.new()
	var f := FieldSpec.portrait() if portrait else FieldSpec.landscape_field()
	s.start_level(_def(kinds), f, 7)
	return s

func _run(s: BreakerSim, seconds: float, target := -1.0) -> void:
	var t := 0.0
	while t < seconds:
		s.step(1.0 / 60.0, s.paddle_x if target < 0.0 else target)
		t += 1.0 / 60.0

func _free_ball(s: BreakerSim, pos: Vector2, vel: Vector2) -> BreakerSim.Ball:
	s.balls.clear()
	var b := BreakerSim.Ball.new()
	b.pos = pos
	b.vel = vel
	s.balls.append(b)
	s.phase = BreakerSim.Phase.PLAYING
	return b

func test_launch_and_wall_bounce() -> void:
	var s := _sim(["111111111111"])
	ok(s.has_stuck_ball(), "starts with a stuck ball")
	ok(s.launch(), "launch works")
	eq(s.phase, BreakerSim.Phase.PLAYING, "playing")
	_run(s, 0.5)
	for b in s.balls:
		ok(b.pos.x >= s.f.ball_r - 0.01 and b.pos.x <= s.f.w - s.f.ball_r + 0.01, "inside walls")

func test_ball_hits_brick_and_reflects() -> void:
	var s := _sim(["111111111111"])
	var b := _free_ball(s, Vector2(150, 200), Vector2(0, -500))
	_run(s, 0.6)
	ok(b.vel.y > 0.0, "reflected downward")
	ok(s.remaining == 11, "exactly one brick destroyed (%d)" % s.remaining)
	eq(s.b_kind[2], BreakerSim.EMPTY, "the brick above the ball is gone")

func test_collision_position_accuracy() -> void:
	# The ball must touch a brick's lower face (y = top + cell_h) within one ball radius fraction.
	var s := _sim(["111111111111"])
	var b := _free_ball(s, Vector2(185.0, 300.0), Vector2(0, -600))
	var hit_y := -1.0
	for i in 200:
		s.step(1.0 / 60.0, s.paddle_x)
		for e in s.drain_events():
			if e["t"] == &"brick_break" and hit_y < 0.0:
				hit_y = b.pos.y
		if hit_y > 0.0:
			break
	var face := s.f.top + s.f.cell_h
	ok(hit_y > 0.0, "brick was hit")
	ok(absf(hit_y - (face + s.f.ball_r)) < 3.0, "ball centre %.2f is within 3px of face+radius %.2f" % [hit_y, face + s.f.ball_r])

func test_no_tunnelling_at_extreme_speed() -> void:
	for speed in [900.0, 1800.0, 3500.0, 7000.0]:
		var s := _sim(["111111111111", "111111111111", "111111111111"])
		var b := _free_ball(s, Vector2(200, 700), Vector2(0, -speed))
		s.def.ball_speed = speed          # prevent speed re-normalisation from slowing the ball
		var broke_row0 := false
		for i in 120:
			s.step(1.0 / 60.0, s.paddle_x)
			if s.b_kind[0 * 12 + 3] == BreakerSim.EMPTY and s.b_kind[2 * 12 + 3] != BreakerSim.EMPTY:
				broke_row0 = true
		ok(s.b_kind[2 * 12 + 3] == BreakerSim.EMPTY or s.remaining < 36, "speed %.0f: hit bricks" % speed)
		# the ball must never end up above the brick block's first row beyond the walls
		ok(b.pos.y > -50.0 and b.pos.y < s.f.h + 400.0, "ball sane at speed %.0f" % speed)
		# a solid wall of armor must hold: ball never passes through to the ceiling
	var s2 := _sim(["444444444444", "444444444444"])
	var b2 := _free_ball(s2, Vector2(200, 700), Vector2(30, -6000))
	s2.def.ball_speed = 6000.0
	var min_y := 1e9
	for i in 180:
		s2.step(1.0 / 60.0, s2.paddle_x)
		for bb in s2.balls:
			min_y = minf(min_y, bb.pos.y)
	ok(min_y > s2.f.top + 2.0 * s2.f.cell_h - 2.0, "ball never penetrates the armor wall (min y %.1f)" % min_y)

func test_no_tunnelling_through_paddle() -> void:
	var s := _sim(["111111111111"])
	var b := _free_ball(s, Vector2(360, s.f.paddle_y - 200), Vector2(0, 3000))
	s.def.ball_speed = 3000.0
	s.paddle_x = 360.0
	var bounced := false
	for i in 60:
		s.step(1.0 / 60.0, 360.0)
		if b.vel.y < 0.0:
			bounced = true
			break
	ok(bounced, "fast ball rebounds from paddle instead of tunnelling")

func test_paddle_angle_depends_on_impact_position() -> void:
	var angles := []
	for off in [-0.9, 0.0, 0.9]:
		var s := _sim(["111111111111"])
		s.paddle_x = 360.0
		var b := _free_ball(s, Vector2(360.0 + off * (s.paddle_w * 0.5), s.f.paddle_y - 30), Vector2(0, 500))
		for i in 30:
			s.step(1.0 / 60.0, 360.0)
			if b.vel.y < 0.0:
				break
		angles.append(b.vel.x / maxf(b.vel.length(), 1.0))
	ok(angles[0] < -0.4, "left impact sends ball left (%f)" % angles[0])
	ok(absf(angles[1]) < 0.15, "centre impact is near vertical (%f)" % angles[1])
	ok(angles[2] > 0.4, "right impact sends ball right (%f)" % angles[2])

func test_paddle_motion_influence_is_bounded() -> void:
	var s := _sim(["111111111111"])
	var b := _free_ball(s, Vector2(360, s.f.paddle_y - 40), Vector2(0, 500))
	s.paddle_x = 300.0
	for i in 40:
		s.step(1.0 / 60.0, 300.0 + i * 3.0)
		if b.vel.y < 0.0:
			break
	ok(b.vel.y < 0.0, "rebounded")
	ok(absf(b.vel.y) / b.vel.length() >= 0.24, "never flatter than the minimum angle")

func test_tough_brick_needs_multiple_hits() -> void:
	var s := _sim(["333333333333"])
	var b := _free_ball(s, Vector2(150, 200), Vector2(0, -400))
	_run(s, 0.4)
	eq(s.b_hp[2], 2, "steel brick lost one hit point")
	eq(s.remaining, 12, "still standing")

func test_unbreakable_never_breaks() -> void:
	var s := _sim(["###111111111"])
	var b := _free_ball(s, Vector2(60, 200), Vector2(0, -400))
	_run(s, 3.0)
	eq(s.b_kind[0], BreakerSim.UNBREAK, "unbreakable survives")

func test_glass_lets_ball_pass() -> void:
	var s := _sim(["gggggggggggg", "111111111111"])
	var b := _free_ball(s, Vector2(150, 260), Vector2(0, -400))
	var seen_y := 1e9
	for i in 60:
		s.step(1.0 / 60.0, s.paddle_x)
		seen_y = minf(seen_y, b.pos.y)
	ok(s.b_kind[1 * 12 + 2] == BreakerSim.EMPTY or s.b_kind[2] == BreakerSim.EMPTY, "glass shatters")

func test_explosive_chain_reaction() -> void:
	var rows := ["111111111111", "xxxxxxxxxxxx"]
	var s := _sim(rows)
	var b := _free_ball(s, Vector2(30, 200), Vector2(0, -400))
	_run(s, 2.0)
	ok(s.remaining < 12, "chain reaction destroyed many bricks (%d left)" % s.remaining)
	var gone := 0
	for c in 12:
		if s.b_kind[0 * 12 + c] == BreakerSim.EMPTY:
			gone += 1
	ok(gone >= 6, "second row caught in the blasts (%d)" % gone)

func test_multiball_power_up() -> void:
	var s := _sim(["111111111111"])
	_free_ball(s, Vector2(360, 600), Vector2(100, -400))
	s.apply_powerup(BreakerSim.Pu.MULTI)
	eq(s.balls.size(), 3, "one ball became three")
	for i in 4:
		s.apply_powerup(BreakerSim.Pu.MULTI)
	ok(s.balls.size() <= BreakerSim.MAX_BALLS, "capped")
	_run(s, 2.0)
	for b in s.balls:
		ok(is_finite(b.pos.x) and is_finite(b.pos.y), "finite positions")

func test_multiball_loss_keeps_life_until_last_ball() -> void:
	var s := _sim(["111111111111"])
	_free_ball(s, Vector2(100, 600), Vector2(0, 400))
	var b2 := BreakerSim.Ball.new()
	b2.pos = Vector2(400, 300)
	b2.vel = Vector2(0, -400)
	s.balls.append(b2)
	s.paddle_x = 600.0
	_run(s, 1.2, 600.0)
	eq(s.lives, 3, "still 3 lives while one ball remains")
	ok(s.balls.size() >= 1, "one ball left")

func test_life_lost_and_respawn() -> void:
	var s := _sim(["111111111111"])
	_free_ball(s, Vector2(100, 800), Vector2(0, 400))
	s.paddle_x = 600.0
	_run(s, 2.0, 600.0)
	eq(s.lives, 2, "life lost")
	ok(s.has_stuck_ball(), "new stuck ball")
	eq(s.phase, BreakerSim.Phase.READY, "ready again")

func test_game_over_after_last_life() -> void:
	var s := _sim(["111111111111"])
	s.lives = 1
	_free_ball(s, Vector2(100, 800), Vector2(0, 400))
	s.paddle_x = 600.0
	_run(s, 2.0, 600.0)
	eq(s.phase, BreakerSim.Phase.FAILED, "failed")

func test_expand_and_shrink_paddle() -> void:
	var s := _sim(["111111111111"])
	var base := s.paddle_w
	s.apply_powerup(BreakerSim.Pu.EXPAND)
	_run(s, 1.0)
	ok(s.paddle_w > base * 1.3, "expanded (%f)" % s.paddle_w)
	s.apply_powerup(BreakerSim.Pu.SHRINK)
	s.apply_powerup(BreakerSim.Pu.SHRINK)
	_run(s, 1.5)
	ok(s.paddle_w < base * 0.7, "contracted (%f)" % s.paddle_w)
	s.width_timer = 0.1
	_run(s, 1.5)
	near(s.paddle_w, base, 1.0, "returns to normal after expiry")

func test_laser_destroys_bricks() -> void:
	var s := _sim(["111111111111", "111111111111"])
	_free_ball(s, Vector2(600, 500), Vector2(0, 300))
	s.paddle_x = 360.0
	s.apply_powerup(BreakerSim.Pu.LASER)
	_run(s, 1.5, 360.0)
	ok(s.remaining < 24, "laser bolts broke bricks (%d left)" % s.remaining)

func test_magnet_catches_and_releases() -> void:
	var s := _sim(["111111111111"])
	var b := _free_ball(s, Vector2(360, s.f.paddle_y - 60), Vector2(0, 500))
	s.paddle_x = 360.0
	s.apply_powerup(BreakerSim.Pu.MAGNET)
	_run(s, 0.5, 360.0)
	ok(b.stuck, "ball captured by magnet")
	ok(s.launch(), "launch releases it")
	ok(not b.stuck, "released")
	ok(b.vel.y < 0.0, "goes up")

func test_pierce_ball_passes_through_bricks() -> void:
	var s := _sim(["111111111111", "111111111111", "111111111111"])
	var b := _free_ball(s, Vector2(150, 300), Vector2(0, -500))
	s.apply_powerup(BreakerSim.Pu.PIERCE)
	_run(s, 0.45)
	ok(s.remaining <= 33, "pierce broke the whole column (%d left)" % s.remaining)
	ok(b.vel.y < 0.0, "ball keeps going up")

func test_shield_saves_a_ball() -> void:
	var s := _sim(["111111111111"])
	var b := _free_ball(s, Vector2(100, 800), Vector2(0, 400))
	s.paddle_x = 600.0
	s.apply_powerup(BreakerSim.Pu.SHIELD)
	_run(s, 1.2, 600.0)
	eq(s.lives, 3, "no life lost")
	eq(s.shield, 0, "shield consumed")

func test_powerup_pickup_by_paddle() -> void:
	var s := _sim(["111111111111"])
	_free_ball(s, Vector2(100, 300), Vector2(0, -300))
	s.paddle_x = 360.0
	s.spawn_pickup_for_test(Vector2(360, s.f.paddle_y - 100), BreakerSim.Pu.LASER)
	_run(s, 1.0, 360.0)
	ok(s.laser_t > 0.0, "laser collected")

func test_level_completion() -> void:
	var s := _sim(["1.1.........", "............"])
	var b := _free_ball(s, Vector2(30, 300), Vector2(0, -400))
	var b2 := BreakerSim.Ball.new()
	b2.pos = Vector2(150, 300)
	b2.vel = Vector2(0, -400)
	s.balls.append(b2)
	_run(s, 1.0)
	eq(s.phase, BreakerSim.Phase.COMPLETE, "complete when last brick is gone")
	eq(s.stars, 3, "three stars with no ball lost")
	ok(s.score > 0, "scored")

func test_combo_multiplier_grows_and_resets() -> void:
	var s := _sim(["111111111111", "111111111111", "111111111111"])
	s.combo = 0
	for i in 12:
		s.combo += 1
	ok(s.combo_multiplier() >= 3, "multiplier grows")
	s.paddle_x = 360.0
	var b := _free_ball(s, Vector2(360, s.f.paddle_y - 30), Vector2(0, 400))
	_run(s, 0.2, 360.0)
	eq(s.combo, 0, "paddle contact resets the combo")

func test_anti_loop_horizontal() -> void:
	var s := _sim(["1............", "............"])
	s.def.ball_speed = 500.0
	var b := _free_ball(s, Vector2(100, 500), Vector2(500, 0.5))
	s.paddle_x = 360.0
	var reached_low := false
	for i in 60 * 40:
		s.step(1.0 / 60.0, 360.0)
		if s.phase == BreakerSim.Phase.FAILED:
			break
		if not s.balls.is_empty() and (s.balls[0].pos.y > s.f.paddle_y - 40.0 or s.balls.size() == 0):
			reached_low = true
			break
	ok(reached_low or s.lives < 3, "a near-horizontal ball is forced downward within 40 s")

func test_anti_loop_vertical() -> void:
	var s := _sim(["1............", "............"])
	var b := _free_ball(s, Vector2(360, 500), Vector2(0.0, -500))
	s.paddle_x = 360.0
	var max_abs_vx := 0.0
	for i in 60 * 4:
		s.step(1.0 / 60.0, 360.0)
		for e in s.drain_events():
			pass
		if not s.balls.is_empty():
			max_abs_vx = maxf(max_abs_vx, absf(s.balls[0].vel.x))
	ok(max_abs_vx > 20.0, "a perfectly vertical ball acquires horizontal motion (%f)" % max_abs_vx)

func test_orientation_change_remaps_state() -> void:
	var s := _sim(["111111111111", "222222222222", "x1x1x1x1x1x1"])
	s.launch()
	_run(s, 0.8)
	var n_bricks := s.alive_bricks()
	s.set_field(FieldSpec.landscape_field())
	eq(s.alive_bricks(), n_bricks, "bricks preserved")
	for b in s.balls:
		ok(b.pos.x >= 0.0 and b.pos.x <= s.f.w and b.pos.y >= 0.0 and b.pos.y <= s.f.h + 50.0, "ball inside new field")
		ok(is_finite(b.vel.x) and b.vel.length() > 50.0, "velocity valid")
	_run(s, 3.0)
	s.set_field(FieldSpec.portrait(1200.0))
	_run(s, 3.0)
	for b in s.balls:
		ok(is_finite(b.pos.x) and is_finite(b.pos.y), "finite after round trip")
	near(s.paddle_w, s.f.paddle_w, 2.0, "paddle width tracks field")

func test_orientation_with_boss_and_obstacles() -> void:
	var d := LevelGen.get_level(19)
	var s := BreakerSim.new()
	s.start_level(d, FieldSpec.portrait(), 3)
	s.launch()
	for i in 120:
		s.step(1.0 / 60.0, s.paddle_x)
	s.set_field(FieldSpec.landscape_field())
	for i in 120:
		s.step(1.0 / 60.0, s.paddle_x)
	ok(s.boss_pos.x > 0.0 and s.boss_pos.x < s.f.w, "boss inside landscape field")

func test_save_and_restore_roundtrip() -> void:
	var d := LevelGen.get_level(24)
	var s := BreakerSim.new()
	s.start_level(d, FieldSpec.portrait(), 11)
	var bot := Bot.new(s, 5)
	for i in 60 * 6:
		s.step(1.0 / 60.0, bot.decide(1.0 / 60.0))
	var snap := s.to_dict()
	var json := JSON.stringify(snap)
	var parsed = JSON.parse_string(json)
	ok(parsed is Dictionary, "snapshot survives JSON")
	var s2 := BreakerSim.new()
	s2.start_level(d, FieldSpec.portrait(), 1)
	ok(s2.from_dict(parsed), "restored")
	eq(s2.score, s.score, "score")
	eq(s2.remaining, s.remaining, "remaining bricks")
	eq(s2.lives, s.lives, "lives")
	eq(s2.balls.size(), s.balls.size(), "ball count")
	for i in s.b_kind.size():
		if s.b_kind[i] != s2.b_kind[i]:
			fail("brick %d differs" % i)
			break
	if s.balls.size() > 0:
		near(s2.balls[0].pos.x, s.balls[0].pos.x, 0.01, "ball x")
	# restored game continues without errors
	for i in 120:
		s2.step(1.0 / 60.0, s2.paddle_x)
	ok(is_finite(s2.paddle_x), "continues")

func test_restore_rejects_wrong_level() -> void:
	var s := BreakerSim.new()
	s.start_level(LevelGen.get_level(3), FieldSpec.portrait(), 1)
	var snap := s.to_dict()
	var s2 := BreakerSim.new()
	s2.start_level(LevelGen.get_level(4), FieldSpec.portrait(), 1)
	ok(not s2.from_dict(snap), "different level is rejected")

func test_restore_across_orientation() -> void:
	var d := LevelGen.get_level(12)
	var s := BreakerSim.new()
	s.start_level(d, FieldSpec.portrait(), 2)
	s.launch()
	for i in 90:
		s.step(1.0 / 60.0, s.paddle_x)
	var snap := s.to_dict()
	var s2 := BreakerSim.new()
	s2.start_level(d, FieldSpec.landscape_field(), 2)
	ok(s2.from_dict(snap), "restore into the other orientation")
	for b in s2.balls:
		ok(b.pos.x >= 0.0 and b.pos.x <= s2.f.w, "ball inside landscape field")
