class_name Bot
extends RefCounted
## Imperfect, speed-limited autopilot used for automated gameplay simulations (tests, balance and
## progression checks). It mimics a decent human: predicts the landing point, aims rebounds
## toward remaining bricks / the boss and moves the paddle at a limited finger speed.

var sim: BreakerSim
var rng := RandomNumberGenerator.new()
var max_speed_fields_per_s := 3.2     # paddle travel limit in field widths per second
var error_px := 6.0                   # landing prediction noise (std-dev-ish, in field units)
var launch_delay := 0.35
var _ready_t := 0.0
var _aim_x := -1.0
var _aim_cd := 0.0
var pos := 360.0

func _init(p_sim: BreakerSim, p_seed: int = 1) -> void:
	sim = p_sim
	rng.seed = p_seed
	pos = sim.paddle_x

func _pick_aim() -> float:
	if sim.boss_on and sim.boss_hp > 0.0:
		return sim.boss_pos.x
	var best := Vector2(sim.f.w * 0.5, 0.0)
	var cands: Array[Vector2] = []
	for idx in sim.b_kind.size():
		var k := sim.b_kind[idx]
		if k >= 0 and k != BreakerSim.UNBREAK:
			cands.append(sim.brick_center(idx))
	if cands.is_empty():
		return best.x
	# prefer lower bricks (closer) but keep it varied
	var a := cands[rng.randi_range(0, cands.size() - 1)]
	var b := cands[rng.randi_range(0, cands.size() - 1)]
	return (a if a.y > b.y else b).x

func _landing(b: BreakerSim.Ball) -> float:
	var f := sim.f
	var dy := f.paddle_y - f.ball_r - b.pos.y
	if b.vel.y <= 1.0 or dy < 0.0:
		return b.pos.x
	var t := dy / b.vel.y
	var x := b.pos.x + b.vel.x * t
	var lo := f.ball_r
	var hi := f.w - f.ball_r
	var span := hi - lo
	var u := fmod(x - lo, span * 2.0)
	if u < 0.0:
		u += span * 2.0
	if u > span:
		u = span * 2.0 - u
	return lo + u

## Returns the commanded paddle position for this frame. May call sim.launch().
func decide(dt: float) -> float:
	var f := sim.f
	if sim.phase == BreakerSim.Phase.READY or sim.has_stuck_ball():
		_ready_t += dt
		if _ready_t >= launch_delay:
			_ready_t = 0.0
			sim.launch()
		return _move_to(pos, dt)
	_ready_t = 0.0
	# find the most urgent descending ball
	var threat: BreakerSim.Ball = null
	var best_t := INF
	for b in sim.balls:
		if b.stuck:
			continue
		if b.vel.y > 0.0:
			var t := (f.paddle_y - b.pos.y) / b.vel.y
			if t < best_t:
				best_t = t
				threat = b
	var goal := pos
	if threat != null:
		_aim_cd -= dt
		if _aim_x < 0.0 or _aim_cd <= 0.0:
			_aim_x = _pick_aim()
			_aim_cd = 0.6
		var land := _landing(threat) + rng.randf_range(-error_px, error_px)
		var dy := maxf(f.paddle_y - sim.lowest_target_y(), 120.0)
		var want_angle := atan2(_aim_x - land, dy)
		var off := clampf(want_angle / BreakerSim.MAX_BOUNCE_ANGLE, -0.85, 0.85)
		goal = land - off * (sim.paddle_w * 0.5 + f.ball_r * 0.6)
	else:
		# all balls rising: drift toward the highest ball's x
		var hb: BreakerSim.Ball = null
		for b in sim.balls:
			if hb == null or b.pos.y < hb.pos.y:
				hb = b
		if hb != null:
			goal = hb.pos.x
	# catch good power-ups when no ball is in danger
	if threat == null or best_t > 1.4:
		for p in sim.pickups:
			if BreakerSim.PU_GOOD[p.kind]:
				goal = p.pos.x
				break
	return _move_to(goal, dt)

func _move_to(goal: float, dt: float) -> float:
	var maxd := max_speed_fields_per_s * sim.f.w * dt
	pos = clampf(pos + clampf(goal - pos, -maxd, maxd), sim.paddle_w * 0.5, sim.f.w - sim.paddle_w * 0.5)
	return pos
