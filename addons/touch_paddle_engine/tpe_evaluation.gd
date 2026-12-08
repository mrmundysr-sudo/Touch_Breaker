class_name TPEEvaluation
extends RefCounted
## Scripted, deterministic evaluation of the three control modes.
##
## IMPORTANT: this is a *synthetic* model of finger behaviour run on a desktop. It
## quantifies design properties (jumps on engagement, edge reach, convergence,
## fidelity under rapid reversals). It is NOT a substitute for testing on a real
## touchscreen with real hands.

const SCREEN_W := 1080.0
const TRAVEL_MIN := 60.0
const TRAVEL_MAX := 660.0      # 720-wide field, 60 px paddle half-width

static func _make(mode: int, sens: float = 1.0) -> TPEMapper:
	var m := TPEMapper.new()
	m.mode = mode
	m.sensitivity = sens
	m.set_layout(Rect2(0, 1500, SCREEN_W, 420), 0.0, SCREEN_W, TRAVEL_MIN, TRAVEL_MAX)
	m.set_paddle(lerpf(TRAVEL_MIN, TRAVEL_MAX, 0.2))
	return m

static func _norm(m: TPEMapper, x: float) -> float:
	return (x - m.travel_min) / (m.travel_max - m.travel_min)

## Returns { "metrics": {...}, "score": float } for one mode.
static func evaluate_mode(mode: int) -> Dictionary:
	var out := {}
	# 1) Engagement jump: paddle at 0.2, finger lands at 0.8 of the screen.
	var m := _make(mode)
	var before := m.paddle_x
	m.touch_down(1, Vector2(SCREEN_W * 0.8, 1700), 0)
	out["engage_jump"] = absf(m.paddle_x - before) / (TRAVEL_MAX - TRAVEL_MIN)
	m.touch_up(1, Vector2.ZERO, 1000)

	# 2) Convergence: after engaging far away, drag right by 40% of the screen. How far is the
	#    paddle from the pure absolute intent of the finger?
	m = _make(mode)
	m.touch_down(1, Vector2(SCREEN_W * 0.8, 1700), 0)
	var x := SCREEN_W * 0.8
	for i in 60:
		x -= SCREEN_W * 0.4 / 60.0
		m.touch_move(1, Vector2(x, 1700))
	out["settled_error"] = absf(m.tracking_error()) / (TRAVEL_MAX - TRAVEL_MIN)
	m.touch_up(1, Vector2.ZERO, 2000)

	# 3) Edge reach with one natural thumb sweep (finger covers the middle 70% of the screen).
	m = _make(mode)
	m.touch_down(1, Vector2(SCREEN_W * 0.5, 1700), 0)
	x = SCREEN_W * 0.5
	for i in 80:
		x += SCREEN_W * 0.35 / 80.0
		m.touch_move(1, Vector2(x, 1700))
	var right_reach := _norm(m, m.paddle_x)
	# sweep back through the full left edge region
	for i in 160:
		x -= SCREEN_W * 0.80 / 160.0
		m.touch_move(1, Vector2(maxf(x, 4.0), 1700))
	var left_reach := _norm(m, m.paddle_x)
	out["edge_reach"] = (clampf(right_reach, 0, 1) + clampf(1.0 - left_reach, 0, 1)) * 0.5
	m.touch_up(1, Vector2.ZERO, 3000)

	# 4) Fidelity under rapid reversals: +-180 px zig-zag at 1 event per ~2 ms. The paddle must
	#    track the finger path 1:1 with no lag, overshoot or accumulation.
	m = _make(mode)
	m.set_paddle(lerpf(TRAVEL_MIN, TRAVEL_MAX, 0.5))
	m.touch_down(1, Vector2(SCREEN_W * 0.5, 1700), 0)
	var max_dev := 0.0
	var start_x := SCREEN_W * 0.5
	var p0 := m.paddle_x
	var k := m.units_per_px()
	for i in 400:
		var fx := start_x + 180.0 * sin(float(i) * 0.9) * (1.0 if (i / 7) % 2 == 0 else -1.0)
		m.touch_move(1, Vector2(fx, 1700))
		var expected := p0 + (fx - start_x) * k
		max_dev = maxf(max_dev, absf(m.paddle_x - expected))
	# For ABSOLUTE the expected value is the absolute mapping; compare accordingly.
	if mode == TPEMapper.Mode.ABSOLUTE:
		max_dev = absf(m.paddle_x - m.absolute_from_screen(m.finger_pos.x))
	out["rapid_dev_units"] = max_dev
	m.touch_up(1, Vector2.ZERO, 4000)

	# 5) Re-engagement: lift, touch somewhere else, then do NOT move: no unintended motion.
	m = _make(mode)
	m.set_paddle(300.0)
	m.touch_down(1, Vector2(200, 1700), 0)
	m.touch_move(1, Vector2(260, 1700))
	var held := m.paddle_x
	m.touch_up(1, Vector2.ZERO, 500)
	m.touch_down(2, Vector2(900, 1700), 800)
	out["reengage_jump"] = absf(m.paddle_x - held) / (TRAVEL_MAX - TRAVEL_MIN) if mode != TPEMapper.Mode.ABSOLUTE else absf(m.paddle_x - held) / (TRAVEL_MAX - TRAVEL_MIN)

	# Scores (0..1, higher is better).
	var s_jump := 1.0 - clampf(maxf(float(out["engage_jump"]), float(out["reengage_jump"])) * 2.0, 0.0, 1.0)
	var s_settle := 1.0 - clampf(float(out["settled_error"]) * 2.5, 0.0, 1.0)
	var s_edge := float(out["edge_reach"])
	var s_fid := 1.0 - clampf(float(out["rapid_dev_units"]) / 4.0, 0.0, 1.0)
	var score := 0.34 * s_jump + 0.26 * s_settle + 0.24 * s_edge + 0.16 * s_fid
	return {"metrics": out, "score": score,
		"parts": {"no_jump": s_jump, "settle": s_settle, "edge": s_edge, "fidelity": s_fid}}

static func evaluate_all() -> Dictionary:
	var res := {}
	for mode in [TPEMapper.Mode.ABSOLUTE, TPEMapper.Mode.RELATIVE, TPEMapper.Mode.HYBRID]:
		res[mode] = evaluate_mode(mode)
	return res

static func best_mode() -> int:
	var r := evaluate_all()
	var best := TPEMapper.Mode.HYBRID
	var bs := -1.0
	for mode in r:
		if float(r[mode]["score"]) > bs:
			bs = float(r[mode]["score"])
			best = mode
	return best
