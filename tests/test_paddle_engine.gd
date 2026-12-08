extends TestCase
## Touch Paddle Engine tests: positioning, sensitivity, re-engagement, rapid reversals,
## screen boundaries, orientation changes, multi-finger handling and interruptions.

const W := 1080.0
const TMIN := 60.0
const TMAX := 660.0

func _mk(mode: int) -> TPEMapper:
	var m := TPEMapper.new()
	m.mode = mode
	m.set_layout(Rect2(0, 1500, W, 420), 0.0, W, TMIN, TMAX)
	m.set_paddle(360.0)
	return m

func test_absolute_follows_finger_exactly() -> void:
	var m := _mk(TPEMapper.Mode.ABSOLUTE)
	m.touch_down(1, Vector2(W * 0.5, 1700), 0)
	near(m.paddle_x, 360.0, 0.01, "centre finger -> centre paddle")
	m.touch_move(1, Vector2(W * 0.25, 1700))
	var expect := m.absolute_from_screen(W * 0.25)
	near(m.paddle_x, expect, 0.001, "quarter")
	ok(m.paddle_x < 360.0 and m.paddle_x > TMIN, "inside travel")

func test_absolute_edge_to_edge_reach() -> void:
	var m := _mk(TPEMapper.Mode.ABSOLUTE)
	m.touch_down(1, Vector2(W * 0.5, 1700), 0)
	# The finger does not need to touch the very bezel: 5% in from each side is enough.
	m.touch_move(1, Vector2(W * 0.96, 1700))
	near(m.paddle_x, TMAX, 0.001, "right edge reachable inside the screen")
	m.touch_move(1, Vector2(W * 0.04, 1700))
	near(m.paddle_x, TMIN, 0.001, "left edge reachable inside the screen")
	m.touch_move(1, Vector2(-500, 1700))
	near(m.paddle_x, TMIN, 0.001, "far outside clamps (left)")
	m.touch_move(1, Vector2(W + 500, 1700))
	near(m.paddle_x, TMAX, 0.001, "far outside clamps (right)")

func test_relative_no_jump_on_touch() -> void:
	var m := _mk(TPEMapper.Mode.RELATIVE)
	m.set_paddle(200.0)
	m.touch_down(1, Vector2(900, 1700), 0)
	near(m.paddle_x, 200.0, 0.0001, "no jump on initial touch")
	m.touch_move(1, Vector2(900 + 100, 1700))
	near(m.paddle_x, 200.0 + 100.0 * m.units_per_px(), 0.001, "moves by displacement")

func test_relative_reengage_without_jump() -> void:
	var m := _mk(TPEMapper.Mode.RELATIVE)
	m.touch_down(1, Vector2(300, 1700), 0)
	m.touch_move(1, Vector2(500, 1700))
	var held := m.paddle_x
	m.touch_up(1, Vector2(500, 1700), 600)
	m.touch_down(2, Vector2(100, 1650), 900)
	near(m.paddle_x, held, 0.0001, "re-engage elsewhere keeps paddle in place")
	m.touch_move(2, Vector2(150, 1650))
	near(m.paddle_x, held + 50.0 * m.units_per_px(), 0.001, "continues relatively")

func test_relative_clutch_at_edge() -> void:
	var m := _mk(TPEMapper.Mode.RELATIVE)
	m.touch_down(1, Vector2(500, 1700), 0)
	m.touch_move(1, Vector2(1070, 1700))            # far past the right edge
	near(m.paddle_x, TMAX, 0.001, "pinned at edge")
	m.touch_move(1, Vector2(1060, 1700))            # 10 px back
	ok(m.paddle_x < TMAX, "reversal responds immediately (no dead zone)")
	near(m.paddle_x, TMAX - 10.0 * m.units_per_px(), 0.01, "exactly 10 px of travel")

func test_sensitivity_scales_relative() -> void:
	var m := _mk(TPEMapper.Mode.RELATIVE)
	m.sensitivity = 2.0
	m.touch_down(1, Vector2(500, 1700), 0)
	m.touch_move(1, Vector2(550, 1700))
	near(m.paddle_x, 360.0 + 50.0 * m.units_per_px() * 2.0, 0.01, "2x sensitivity doubles travel")
	m.sensitivity = 0.5
	var m2 := _mk(TPEMapper.Mode.RELATIVE)
	m2.sensitivity = 0.5
	m2.touch_down(1, Vector2(500, 1700), 0)
	m2.touch_move(1, Vector2(600, 1700))
	near(m2.paddle_x, 360.0 + 100.0 * m2.units_per_px() * 0.5, 0.01, "0.5x halves travel")

func test_absolute_sensitivity_never_loses_edges() -> void:
	var m := _mk(TPEMapper.Mode.ABSOLUTE)
	m.sensitivity = 0.3
	m.touch_down(1, Vector2(W * 0.96, 1700), 0)
	near(m.paddle_x, TMAX, 0.001, "low sensitivity must not break edge reach in absolute mode")

func test_hybrid_no_jump_then_converges() -> void:
	var m := _mk(TPEMapper.Mode.HYBRID)
	m.set_paddle(150.0)
	m.touch_down(1, Vector2(W * 0.8, 1700), 0)
	near(m.paddle_x, 150.0, 0.0001, "no jump on engage")
	var x := W * 0.8
	for i in 90:
		x -= 4.0
		m.touch_move(1, Vector2(x, 1700))
	var err0 := absf(m.tracking_error())
	for i in 200:
		x -= 1.0
		m.touch_move(1, Vector2(x, 1700))
	ok(absf(m.tracking_error()) < err0 or err0 < 0.01, "offset shrinks as finger travels")
	# eventually fully aligned
	for i in 600:
		x = clampf(x + sin(i * 0.05) * 6.0, 100.0, 900.0)
		m.touch_move(1, Vector2(x, 1700))
	ok(absf(m.tracking_error()) < 1.0, "converged to absolute (%f)" % m.tracking_error())

func test_hybrid_edge_reach() -> void:
	var m := _mk(TPEMapper.Mode.HYBRID)
	m.set_paddle(100.0)
	m.touch_down(1, Vector2(W * 0.5, 1700), 0)
	var x := W * 0.5
	while x < W * 0.96:
		x += 5.0
		m.touch_move(1, Vector2(x, 1700))
	near(m.paddle_x, TMAX, 0.5, "hybrid reaches right edge")
	while x > W * 0.04:
		x -= 5.0
		m.touch_move(1, Vector2(x, 1700))
	near(m.paddle_x, TMIN, 0.5, "hybrid reaches left edge")

func test_hybrid_reengage_no_unintended_motion() -> void:
	var m := _mk(TPEMapper.Mode.HYBRID)
	m.touch_down(1, Vector2(200, 1700), 0)
	m.touch_move(1, Vector2(400, 1700))
	var held := m.paddle_x
	m.touch_up(1, Vector2(400, 1700), 700)
	m.touch_down(2, Vector2(1000, 1700), 1000)
	near(m.paddle_x, held, 0.0001, "re-engage far away does not move paddle")
	m.touch_move(2, Vector2(1000, 1700))
	near(m.paddle_x, held, 0.0001, "zero-motion move does not move paddle")

func test_rapid_direction_changes_are_exact() -> void:
	for mode in [TPEMapper.Mode.RELATIVE, TPEMapper.Mode.ABSOLUTE]:
		var m := _mk(mode)
		m.touch_down(1, Vector2(540, 1700), 0)
		var p0 := m.paddle_x
		var maxdev := 0.0
		for i in 2000:
			var fx := 540.0 + 200.0 * (1.0 if (i / 3) % 2 == 0 else -1.0) * ((i % 3) / 2.0)
			m.touch_move(1, Vector2(fx, 1700))
			var expect := m.absolute_from_screen(fx) if mode == TPEMapper.Mode.ABSOLUTE else clampf(p0 + (fx - 540.0) * m.units_per_px(), TMIN, TMAX)
			maxdev = maxf(maxdev, absf(m.paddle_x - expect))
		ok(maxdev < 0.001, "mode %d deviation %f" % [mode, maxdev])

func test_touch_outside_zone_is_ignored() -> void:
	var m := _mk(TPEMapper.Mode.HYBRID)
	var consumed := m.touch_down(1, Vector2(500, 300), 0)
	ok(not consumed, "touch above zone ignored")
	ok(not m.is_engaged(), "not engaged")

func test_second_finger_is_action_and_does_not_steer() -> void:
	var m := _mk(TPEMapper.Mode.ABSOLUTE)
	var fired := [0]
	m.action.connect(func(_p, src): if src == &"second_finger": fired[0] += 1)
	m.touch_down(1, Vector2(300, 1700), 0)
	var before := m.paddle_x
	m.touch_down(2, Vector2(900, 1700), 50)
	near(m.paddle_x, before, 0.0001, "second finger does not move the paddle")
	m.touch_move(2, Vector2(950, 1700))
	near(m.paddle_x, before, 0.0001, "second finger drag ignored")
	eq(fired[0], 1, "action emitted once")
	m.touch_move(1, Vector2(310, 1700))
	ok(m.paddle_x != before, "primary still steers")

func test_primary_release_promotes_other_finger_without_jump() -> void:
	var m := _mk(TPEMapper.Mode.RELATIVE)
	m.touch_down(1, Vector2(300, 1700), 0)
	m.touch_down(2, Vector2(900, 1700), 10)
	m.touch_move(1, Vector2(400, 1700))
	var held := m.paddle_x
	m.touch_up(1, Vector2(400, 1700), 500)
	ok(m.is_engaged() and m.primary == 2, "finger 2 promoted")
	near(m.paddle_x, held, 0.0001, "no jump on promotion")
	m.touch_move(2, Vector2(910, 1700))
	near(m.paddle_x, held + 10.0 * m.units_per_px(), 0.01, "steers relatively from promotion point")

func test_tap_detection() -> void:
	var m := _mk(TPEMapper.Mode.HYBRID)
	var taps := [0]
	m.action.connect(func(_p, src): if src == &"tap": taps[0] += 1)
	m.touch_down(1, Vector2(500, 1700), 1000)
	m.touch_up(1, Vector2(500, 1700), 1120)
	eq(taps[0], 1, "quick stationary touch is a tap")
	m.touch_down(1, Vector2(500, 1700), 2000)
	m.touch_move(1, Vector2(600, 1700))
	m.touch_up(1, Vector2(600, 1700), 2100)
	eq(taps[0], 1, "drag is not a tap")
	m.touch_down(1, Vector2(500, 1700), 3000)
	m.touch_up(1, Vector2(500, 1700), 3600)
	eq(taps[0], 1, "long press is not a tap")

func test_interruption_cancel_keeps_paddle_and_no_tap() -> void:
	var m := _mk(TPEMapper.Mode.HYBRID)
	var taps := [0]
	m.action.connect(func(_p, _s): taps[0] += 1)
	m.touch_down(1, Vector2(500, 1700), 0)
	m.touch_move(1, Vector2(520, 1700))
	var held := m.paddle_x
	m.cancel_all()
	ok(not m.is_engaged(), "released")
	near(m.paddle_x, held, 0.0001, "paddle stays")
	m.touch_up(1, Vector2(520, 1700), 40)   # stray up after cancel is harmless
	eq(taps[0], 0, "no tap from cancel")
	m.touch_down(3, Vector2(100, 1700), 2000)
	near(m.paddle_x, held, 0.0001, "re-engage after cancel does not jump (hybrid)")

func test_smoothing_converges_and_default_is_off() -> void:
	var m := _mk(TPEMapper.Mode.ABSOLUTE)
	eq(m.smoothing_ms, 0.0, "smoothing off by default")
	m.touch_down(1, Vector2(540, 1700), 0)
	m.touch_move(1, Vector2(800, 1700))
	near(m.paddle_x, m.target_x, 0.0001, "instant without smoothing")
	m.smoothing_ms = 60.0
	m.touch_move(1, Vector2(200, 1700))
	ok(m.paddle_x != m.target_x, "lags with smoothing")
	for i in 60:
		m.update(1.0 / 60.0)
	near(m.paddle_x, m.target_x, 0.5, "converges")

func test_orientation_change_preserves_normalised_position() -> void:
	var m := _mk(TPEMapper.Mode.HYBRID)
	m.set_paddle(TMIN + (TMAX - TMIN) * 0.25)
	m.set_layout(Rect2(0, 600, 2400, 300), 0.0, 2400.0, 100.0, 860.0)
	near(m.get_normalized(), 0.25, 0.0001, "normalised position kept")
	near(m.paddle_x, 100.0 + 760.0 * 0.25, 0.01, "mapped into new travel range")

func test_orientation_change_while_touching_does_not_jump() -> void:
	for mode in [TPEMapper.Mode.RELATIVE, TPEMapper.Mode.HYBRID]:
		var m := _mk(mode)
		m.touch_down(1, Vector2(400, 1700), 0)
		m.touch_move(1, Vector2(450, 1700))
		var n := m.get_normalized()
		m.set_layout(Rect2(0, 700, 1920, 380), 0.0, 1920.0, 80.0, 880.0)
		near(m.get_normalized(), n, 0.0001, "no jump on rotate (mode %d)" % mode)
		m.touch_move(1, Vector2(450, 1700))
		near(m.get_normalized(), n, 0.002, "zero-motion move after rotate (mode %d)" % mode)

func test_layout_covers_many_aspect_ratios() -> void:
	for sz in [Vector2(720, 1280), Vector2(1080, 2400), Vector2(1440, 3200), Vector2(1600, 2560), Vector2(2400, 1080), Vector2(1280, 720), Vector2(2048, 1536)]:
		var m := TPEMapper.new()
		m.mode = TPEMapper.Mode.ABSOLUTE
		m.set_layout(Rect2(0, sz.y * 0.7, sz.x, sz.y * 0.3), 0.0, sz.x, 40.0, 680.0)
		m.touch_down(1, Vector2(sz.x * 0.5, sz.y * 0.85), 0)
		near(m.paddle_x, 360.0, 0.01, "centre %s" % str(sz))
		m.touch_move(1, Vector2(sz.x * 0.96, sz.y * 0.85))
		near(m.paddle_x, 680.0, 0.01, "right edge %s" % str(sz))
		m.touch_move(1, Vector2(sz.x * 0.04, sz.y * 0.85))
		near(m.paddle_x, 40.0, 0.01, "left edge %s" % str(sz))

func test_controller_node_routes_events() -> void:
	var c := TouchPaddleController.new()
	c.mapper.set_layout(Rect2(0, 1500, W, 420), 0.0, W, TMIN, TMAX)
	c.mapper.mode = TPEMapper.Mode.ABSOLUTE
	var d := InputEventScreenTouch.new()
	d.index = 0
	d.pressed = true
	d.position = Vector2(W * 0.5, 1700)
	c._input(d)
	near(c.paddle_x(), 360.0, 0.01, "touch routed")
	var mv := InputEventScreenDrag.new()
	mv.index = 0
	mv.position = Vector2(W * 0.96, 1700)
	c._input(mv)
	near(c.paddle_x(), TMAX, 0.01, "drag routed")
	var cancel := InputEventScreenTouch.new()
	cancel.index = 0
	cancel.canceled = true
	c._input(cancel)
	ok(not c.mapper.is_engaged(), "cancel releases")
	c.free()

func test_mode_evaluation_prefers_hybrid() -> void:
	var r := TPEEvaluation.evaluate_all()
	var h: float = r[TPEMapper.Mode.HYBRID]["score"]
	ok(h >= r[TPEMapper.Mode.ABSOLUTE]["score"], "hybrid >= absolute (%f vs %f)" % [h, r[TPEMapper.Mode.ABSOLUTE]["score"]])
	ok(h >= r[TPEMapper.Mode.RELATIVE]["score"], "hybrid >= relative (%f vs %f)" % [h, r[TPEMapper.Mode.RELATIVE]["score"]])
	eq(TPEEvaluation.best_mode(), TPEMapper.Mode.HYBRID, "best mode is hybrid")
