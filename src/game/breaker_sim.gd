class_name BreakerSim
extends RefCounted
## Deterministic, scene-free brick-breaker simulation.
##
## Everything gameplay related lives here (physics, bricks, power-ups, obstacles, bosses,
## scoring). The view only renders `BreakerSim` state and drains `events` for FX / audio.
## Because it has no engine-node dependencies it runs headless for automated tests and
## bot-driven playthrough simulations.

# ---- brick kinds -----------------------------------------------------------------------------------
const EMPTY := -1
const NORMAL := 0
const TOUGH := 1
const STEEL := 2
const ARMOR := 3
const UNBREAK := 4
const GLASS := 5
const CRYSTAL := 6
const EXPLOSIVE := 7
const GIFT := 8
const KIND_HP: Array[int] = [1, 2, 3, 4, 0, 1, 2, 1, 1]
const KIND_SCORE: Array[int] = [50, 90, 140, 220, 0, 70, 130, 110, 160]
const KIND_CHARS := {"1": NORMAL, "2": TOUGH, "3": STEEL, "4": ARMOR, "#": UNBREAK, "g": GLASS, "c": CRYSTAL, "x": EXPLOSIVE, "p": GIFT}

enum Phase { READY, PLAYING, COMPLETE, FAILED }
enum Pu { EXPAND, SHRINK, MULTI, LASER, MAGNET, PIERCE, SLOW, SHIELD, LIFE, FAST }
const PU_GOOD := [true, false, true, true, true, true, true, true, true, false]
const PU_WEIGHTS: Array[float] = [14, 7, 12, 11, 9, 7, 9, 7, 2.5, 5]
const MAX_BALLS := 12
const WIDTH_FACTORS: Array[float] = [0.62, 1.0, 1.4, 1.8]   # level -1..2
const MAX_BOUNCE_ANGLE := 1.08    # radians from vertical (~62 deg)

class Ball:
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var stuck := false
	var stuck_off := 0.0
	var inside := {}            # brick idx -> true (pass-through overlap set)
	var idle := 0.0
	var id := 0

class Pickup:
	var pos := Vector2.ZERO
	var kind := 0
	var t := 0.0

class Bolt:
	var pos := Vector2.ZERO
	var vy := -1500.0

class Bullet:
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var r := 8.0

# ---- state --------------------------------------------------------------------------------------------------
var def: LevelDef
var f: FieldSpec
var rng := RandomNumberGenerator.new()
var phase: int = Phase.READY
var time: float = 0.0
var events: Array = []

# bricks (struct of arrays)
var cols: int = 12
var rows: int = 0
var b_kind := PackedInt32Array()
var b_hp := PackedInt32Array()
var b_color := PackedInt32Array()
var b_flash := PackedFloat32Array()
var remaining: int = 0               # destroyable bricks left

var balls: Array[Ball] = []
var pickups: Array[Pickup] = []
var bolts: Array[Bolt] = []
var bullets: Array[Bullet] = []
var fuses: Array = []                # [time_left, idx, type]
var obstacles: Array = []            # dictionaries incl. live geometry a/b/r
var next_ball_id := 1

# paddle
var paddle_x: float = 360.0
var paddle_w: float = 118.0
var paddle_vx: float = 0.0
var width_level: int = 0
var width_timer: float = 0.0
var stun_t: float = 0.0
var hit_flash: float = 0.0

# power-up timers
var laser_t := 0.0
var magnet_t := 0.0
var pierce_t := 0.0
var slow_t := 0.0
var fast_t := 0.0
var shield: int = 0
var laser_cd := 0.0

# scoring / progress
var score: int = 0
var combo: int = 0
var best_combo: int = 0
var lives: int = 3
var start_lives: int = 3
var balls_lost: int = 0
var level_hits: int = 0              # paddle hits (speed ramp)
var bricks_broken: int = 0
var stars: int = 0
var complete_time: float = 0.0
var since_progress: float = 0.0     # seconds since a brick broke / boss was hit (drives gentle aim assist)

# boss
var boss_on := false
var boss_hp := 0.0
var boss_max := 1.0
var boss_pos := Vector2.ZERO
var boss_r := 60.0
var boss_t := 0.0
var boss_attack_cd := 2.0
var boss_flash := 0.0
var boss_inv := 0.0                  # invulnerable timer (phase change)
var boss_hit_cd := 0.0
var boss_phase := 0
var boss_cfg := {}

# options (set by the game from settings)
var paddle_influence := 0.18         # how much paddle motion steers the rebound

# ---- setup ------------------------------------------------------------------------------------------------------
func start_level(p_def: LevelDef, p_field: FieldSpec, p_seed: int = 1, p_lives: int = 3) -> void:
	def = p_def
	f = p_field
	rng.seed = p_seed
	cols = FieldSpec.COLS
	rows = def.rows()
	b_kind = PackedInt32Array()
	b_hp = PackedInt32Array()
	b_color = PackedInt32Array()
	b_flash = PackedFloat32Array()
	b_kind.resize(rows * cols)
	b_hp.resize(rows * cols)
	b_color.resize(rows * cols)
	b_flash.resize(rows * cols)
	remaining = 0
	for r in rows:
		var kr: String = def.kinds[r]
		var cr: String = def.colors[r] if r < def.colors.size() else ""
		for c in cols:
			var idx := r * cols + c
			var ch := kr[c] if c < kr.length() else "."
			var k: int = KIND_CHARS.get(ch, EMPTY)
			b_kind[idx] = k
			b_hp[idx] = KIND_HP[k] if k >= 0 else 0
			var col_ch := cr[c] if c < cr.length() else "0"
			b_color[idx] = clampi(int(col_ch), 0, 7)
			if k >= 0 and k != UNBREAK:
				remaining += 1
	balls.clear()
	pickups.clear()
	bolts.clear()
	bullets.clear()
	fuses.clear()
	events.clear()
	obstacles = []
	for o in def.obstacles:
		obstacles.append(o.duplicate())
	score = 0
	combo = 0
	best_combo = 0
	lives = p_lives
	start_lives = p_lives
	balls_lost = 0
	level_hits = 0
	bricks_broken = 0
	stars = 0
	since_progress = 0.0
	time = 0.0
	complete_time = 0.0
	_clear_powerups()
	paddle_w = f.paddle_w
	paddle_x = f.w * 0.5
	boss_on = false
	if def.is_boss():
		_start_boss()
	_update_obstacles()
	_spawn_stuck_ball()
	phase = Phase.READY

func _clear_powerups() -> void:
	width_level = 0
	width_timer = 0.0
	laser_t = 0.0
	magnet_t = 0.0
	pierce_t = 0.0
	slow_t = 0.0
	fast_t = 0.0
	shield = 0
	stun_t = 0.0

func _start_boss() -> void:
	boss_cfg = def.boss
	boss_on = true
	boss_max = float(boss_cfg.get("hp", 20))
	boss_hp = boss_max
	boss_r = float(boss_cfg.get("radius", 0.09)) * f.w
	boss_t = 0.0
	boss_attack_cd = 2.2
	boss_flash = 0.0
	boss_inv = 0.0
	boss_phase = 0
	boss_pos = _boss_pos_at(0.0)

func target_speed() -> float:
	var s: float = def.ball_speed * f.speed_scale()
	s *= clampf(1.0 + 0.008 * level_hits, 1.0, 1.28)
	if slow_t > 0.0:
		s *= 0.72
	if fast_t > 0.0:
		s *= 1.25
	return s

func paddle_rect() -> Rect2:
	return Rect2(paddle_x - paddle_w * 0.5, f.paddle_y, paddle_w, f.paddle_h)

func target_paddle_width() -> float:
	return f.paddle_w * WIDTH_FACTORS[clampi(width_level + 1, 0, 3)]

func min_paddle_width() -> float:
	return f.paddle_w * WIDTH_FACTORS[0]

func _spawn_stuck_ball() -> void:
	var b := Ball.new()
	b.id = next_ball_id
	next_ball_id += 1
	b.stuck = true
	b.stuck_off = 0.0
	b.pos = Vector2(paddle_x, f.paddle_y - f.ball_r)
	balls.append(b)

# ---- control ---------------------------------------------------------------------------------------------------------
## Launch stuck balls (tap / second finger). Also releases magnet-held balls.
func launch() -> bool:
	if phase == Phase.COMPLETE or phase == Phase.FAILED:
		return false
	var any := false
	for b in balls:
		if b.stuck:
			var off := clampf(b.stuck_off / (paddle_w * 0.5 + f.ball_r), -1.0, 1.0)
			var ang := off * 0.55 + rng.randf_range(-0.05, 0.05)
			b.vel = Vector2(sin(ang), -cos(ang)) * target_speed()
			b.stuck = false
			b.idle = 0.0
			any = true
	if any:
		phase = Phase.PLAYING
		_emit(&"launch", {"pos": paddle_rect().get_center()})
	return any

func has_stuck_ball() -> bool:
	for b in balls:
		if b.stuck:
			return true
	return false

func _emit(kind: StringName, data: Dictionary = {}) -> void:
	data["t"] = kind
	events.append(data)

func drain_events() -> Array:
	var e := events
	events = []
	return e

# ---- layout change (rotation / resize) -----------------------------------------------------------------------------------
## Remaps all positions to a new field size without changing game state.
func set_field(nf: FieldSpec) -> void:
	if f == null:
		f = nf
		return
	var sx := nf.w / f.w
	var sy := nf.h / f.h
	for b in balls:
		var sp := b.vel.length()
		b.pos = Vector2(b.pos.x * sx, b.pos.y * sy)
		if sp > 0.0:
			var nv := Vector2(b.vel.x * sx, b.vel.y * sy)
			b.vel = nv.normalized() * sp
		b.inside.clear()
	for p in pickups:
		p.pos = Vector2(p.pos.x * sx, p.pos.y * sy)
	for bo in bolts:
		bo.pos = Vector2(bo.pos.x * sx, bo.pos.y * sy)
	for bu in bullets:
		bu.pos = Vector2(bu.pos.x * sx, bu.pos.y * sy)
	paddle_x *= sx
	var old_base := f.paddle_w
	f = nf
	paddle_w = paddle_w / old_base * f.paddle_w
	paddle_x = clampf(paddle_x, paddle_w * 0.5, f.w - paddle_w * 0.5)
	boss_r = float(boss_cfg.get("radius", 0.09)) * f.w if boss_on else boss_r
	if boss_on:
		boss_pos = _boss_pos_at(boss_t)
	_update_obstacles()
	for b in balls:
		b.pos.x = clampf(b.pos.x, f.ball_r, f.w - f.ball_r)
		b.pos.y = clampf(b.pos.y, f.ball_r, f.h + f.ball_r * 4.0)
		if b.stuck:
			b.pos = Vector2(paddle_x + b.stuck_off, f.paddle_y - f.ball_r)
	_resolve_all_overlaps()

func _resolve_all_overlaps() -> void:
	for b in balls:
		if not b.stuck:
			_collide_bricks(b)
			_collide_obstacles(b)

# ---- main step ---------------------------------------------------------------------------------------------------------------
## Advance the simulation. `target_paddle` is the commanded paddle centre in field units.
func step(dt: float, target_paddle: float) -> void:
	dt = minf(dt, 0.05)
	if dt <= 0.0:
		return
	if phase == Phase.COMPLETE or phase == Phase.FAILED:
		complete_time += dt
		_update_flashes(dt)
		_update_world(dt, false)
		return
	time += dt
	since_progress += dt
	var half := paddle_w * 0.5
	var lo := half
	var hi := f.w - half
	var tgt := clampf(target_paddle, lo, hi)
	var old_px := paddle_x
	_update_obstacles()
	var vmax := 0.0
	for b in balls:
		if not b.stuck:
			vmax = maxf(vmax, b.vel.length())
	var n := clampi(int(ceil(vmax * dt / (f.ball_r * 0.45))), 1, 28)
	var sdt := dt / n
	for i in n:
		paddle_x = lerpf(old_px, tgt, float(i + 1) / n)
		_substep(sdt)
		if phase == Phase.FAILED or phase == Phase.COMPLETE:
			break
	paddle_vx = (paddle_x - old_px) / dt if dt > 0.0 else 0.0
	_update_world(dt, true)
	_update_flashes(dt)

func _update_flashes(dt: float) -> void:
	for i in b_flash.size():
		if b_flash[i] > 0.0:
			b_flash[i] = maxf(0.0, b_flash[i] - dt)
	hit_flash = maxf(0.0, hit_flash - dt)
	boss_flash = maxf(0.0, boss_flash - dt)

func _substep(dt: float) -> void:
	var i := balls.size() - 1
	while i >= 0:
		var b := balls[i]
		if b.stuck:
			b.pos = Vector2(clampf(paddle_x + b.stuck_off, f.ball_r, f.w - f.ball_r), f.paddle_y - f.ball_r)
			i -= 1
			continue
		b.pos += b.vel * dt
		b.idle += dt
		_collide_walls(b)
		_collide_paddle(b)
		_collide_obstacles(b)
		if boss_on:
			_collide_boss(b)
		_collide_bricks(b)
		_collide_walls(b)
		# shield / loss
		if b.vel.y > 0.0 and b.pos.y + f.ball_r >= f.h - 10.0 and shield > 0 and b.pos.y < f.h:
			shield -= 1
			b.vel.y = -absf(b.vel.y)
			b.pos.y = f.h - 10.0 - f.ball_r
			_emit(&"shield", {"pos": Vector2(b.pos.x, f.h - 10.0)})
			combo = 0
		elif b.pos.y - f.ball_r > f.h:
			balls.remove_at(i)
			_emit(&"ball_lost", {"pos": Vector2(b.pos.x, f.h)})
		i -= 1
	if balls.is_empty() and phase == Phase.PLAYING:
		_on_all_balls_lost()
	_process_fuses(dt)
	_check_complete()

func _on_all_balls_lost() -> void:
	balls_lost += 1
	lives -= 1
	combo = 0
	_emit(&"life_lost", {"lives": lives})
	if lives <= 0:
		phase = Phase.FAILED
		complete_time = 0.0
		_emit(&"level_failed", {})
		return
	_clear_powerups()
	pickups.clear()
	bolts.clear()
	bullets.clear()
	paddle_w = f.paddle_w
	level_hits = int(level_hits * 0.5)
	_spawn_stuck_ball()
	phase = Phase.READY

func _check_complete() -> void:
	if phase != Phase.PLAYING and phase != Phase.READY:
		return
	var done := false
	if boss_on:
		done = boss_hp <= 0.0
	else:
		done = remaining <= 0
	if done:
		phase = Phase.COMPLETE
		complete_time = 0.0
		stars = 3 if balls_lost == 0 else (2 if balls_lost == 1 else 1)
		score += lives * 500
		_emit(&"level_complete", {"stars": stars})

# ---- collisions ------------------------------------------------------------------------------------------------------------------
func _collide_walls(b: Ball) -> void:
	var r := f.ball_r
	var hit := false
	if b.pos.x < r:
		b.pos.x = r
		if b.vel.x < 0.0:
			b.vel.x = -b.vel.x
			hit = true
	elif b.pos.x > f.w - r:
		b.pos.x = f.w - r
		if b.vel.x > 0.0:
			b.vel.x = -b.vel.x
			hit = true
	if b.pos.y < r:
		b.pos.y = r
		if b.vel.y < 0.0:
			b.vel.y = -b.vel.y
			hit = true
	if hit:
		_after_bounce(b)
		_emit(&"wall", {"pos": b.pos})

func _after_bounce(b: Ball) -> void:
	var sp := b.vel.length()
	if sp < 0.001:
		b.vel = Vector2(0.3, -0.95) * target_speed()
		return
	var d := b.vel / sp
	# prevent endless horizontal / vertical loops
	if absf(d.y) < 0.27:
		d.y = 0.27 * (signf(d.y) if d.y != 0.0 else -1.0)
		d.x = signf(d.x if d.x != 0.0 else 1.0) * sqrt(1.0 - d.y * d.y)
	if absf(d.x) < 0.09:
		var sgn := signf(d.x) if d.x != 0.0 else (1.0 if rng.randf() < 0.5 else -1.0)
		d.x = 0.09 * sgn
		d.y = signf(d.y) * sqrt(1.0 - d.x * d.x)
	# stagnation breaker: random nudges that grow the longer the ball has done nothing useful
	var stall := maxf(b.idle - 7.0, since_progress - 12.0)
	if stall > 0.0:
		var amt := minf(0.07 + stall * 0.02, 0.5)
		d = d.rotated(rng.randf_range(-amt, amt))
	b.vel = d.normalized() * sp

func _collide_paddle(b: Ball) -> void:
	if b.vel.y <= 0.0 and b.pos.y < f.paddle_y:
		return
	var r := f.ball_r
	var rect := paddle_rect()
	var cp := Vector2(clampf(b.pos.x, rect.position.x, rect.end.x), clampf(b.pos.y, rect.position.y, rect.end.y))
	var d := b.pos - cp
	if d.length_squared() >= r * r:
		return
	if b.pos.y <= rect.position.y + rect.size.y * 0.4 and b.vel.y > -1.0:
		# top-face hit: rebound angle from impact position
		var half := paddle_w * 0.5 + r * 0.6
		var off := clampf((b.pos.x - paddle_x) / half, -1.0, 1.0)
		var sp := target_speed()
		var ang := off * MAX_BOUNCE_ANGLE
		var v := Vector2(sin(ang), -cos(ang))
		v.x += clampf(paddle_vx / maxf(sp, 1.0), -1.2, 1.2) * paddle_influence
		v = v.normalized()
		if v.y > -0.25:
			v.y = -0.25
			v.x = signf(v.x if v.x != 0.0 else 1.0) * sqrt(1.0 - 0.0625)
		b.vel = v * sp
		b.pos.y = rect.position.y - r - 0.01
		b.idle = 0.0
		level_hits += 1
		combo = 0
		_emit(&"paddle", {"pos": Vector2(b.pos.x, rect.position.y), "off": off})
		if magnet_t > 0.0:
			b.stuck = true
			b.stuck_off = clampf(b.pos.x - paddle_x, -paddle_w * 0.45, paddle_w * 0.45)
			b.vel = Vector2.ZERO
			_emit(&"magnet", {"pos": b.pos})
	elif b.pos.y < rect.end.y + r:
		# side hit
		var sgn := signf(b.pos.x - paddle_x)
		if sgn == 0.0:
			sgn = 1.0
		b.vel.x = sgn * maxf(absf(b.vel.x), target_speed() * 0.25)
		b.pos.x = rect.position.x - r - 0.01 if sgn < 0.0 else rect.end.x + r + 0.01
		_emit(&"paddle_side", {"pos": b.pos})

func _closest_on_rect(p: Vector2, rect: Rect2) -> Vector2:
	return Vector2(clampf(p.x, rect.position.x, rect.end.x), clampf(p.y, rect.position.y, rect.end.y))

func _collide_bricks(b: Ball) -> void:
	var r := f.ball_r
	var bottom := f.top + rows * f.cell_h
	if b.pos.y + r < f.top or b.pos.y - r > bottom or rows == 0:
		if not b.inside.is_empty():
			b.inside.clear()
		return
	var c0 := clampi(int(floor((b.pos.x - r) / f.cell_w)), 0, cols - 1)
	var c1 := clampi(int(floor((b.pos.x + r) / f.cell_w)), 0, cols - 1)
	var r0 := clampi(int(floor((b.pos.y - r - f.top) / f.cell_h)), 0, rows - 1)
	var r1 := clampi(int(floor((b.pos.y + r - f.top) / f.cell_h)), 0, rows - 1)
	var cand: Array = []     # [pen, idx]
	var now_inside := {}
	for rr in range(r0, r1 + 1):
		for cc in range(c0, c1 + 1):
			var idx := rr * cols + cc
			var k := b_kind[idx]
			if k < 0:
				continue
			var rect := f.brick_rect(cc, rr)
			var cp := _closest_on_rect(b.pos, rect)
			var d2 := (b.pos - cp).length_squared()
			if d2 < r * r:
				now_inside[idx] = true
				cand.append([r - sqrt(d2), idx])
	cand.sort_custom(func(a, c): return a[0] > c[0])
	var reflected := false
	for cd in cand:
		var idx: int = cd[1]
		var k := b_kind[idx]
		if k < 0:
			continue
		var cc := idx % cols
		var rr := idx / cols
		var passes := (k == GLASS) or (pierce_t > 0.0 and k != UNBREAK and k != ARMOR)
		if passes:
			if not b.inside.has(idx):
				_hit_brick(idx, b, 1, true)
				b.idle = 0.0
				if k == GLASS:
					b.vel *= 0.995
			continue
		# solid: recompute against the (possibly already corrected) position
		var rect := f.brick_rect(cc, rr)
		var cp := _closest_on_rect(b.pos, rect)
		var dv := b.pos - cp
		var d2 := dv.length_squared()
		if d2 >= r * r:
			continue
		var n: Vector2
		var pen: float
		if d2 > 1e-9:
			var dl := sqrt(d2)
			n = dv / dl
			pen = r - dl
		else:
			# centre inside the brick: push out through the nearest face
			var dl := b.pos.x - rect.position.x
			var dr := rect.end.x - b.pos.x
			var dt := b.pos.y - rect.position.y
			var db := rect.end.y - b.pos.y
			var m := minf(minf(dl, dr), minf(dt, db))
			if m == dt:
				n = Vector2(0, -1)
			elif m == db:
				n = Vector2(0, 1)
			elif m == dl:
				n = Vector2(-1, 0)
			else:
				n = Vector2(1, 0)
			pen = m + r
		b.pos += n * (pen + 0.02)
		if b.vel.dot(n) < 0.0:
			b.vel -= 2.0 * b.vel.dot(n) * n
			reflected = true
		_hit_brick(idx, b, 1, false)
		b.idle = 0.0
	# keep only overlaps that remain pass-through candidates
	b.inside = now_inside
	if reflected:
		_after_bounce(b)

func _hit_brick(idx: int, b: Ball, dmg: int, pass_through: bool) -> void:
	var k := b_kind[idx]
	var c := idx % cols
	var r := idx / cols
	var center := f.brick_rect(c, r).get_center()
	if k == UNBREAK:
		_emit(&"hit_hard", {"pos": center, "color": b_color[idx]})
		b_flash[idx] = 0.15
		return
	var destroyed := _damage_brick(idx, dmg, true)
	if not destroyed:
		_emit(&"brick_hit", {"pos": center, "kind": k, "color": b_color[idx], "hp": b_hp[idx], "pass": pass_through})

func _damage_brick(idx: int, dmg: int, by_ball: bool) -> bool:
	var k := b_kind[idx]
	if k < 0 or k == UNBREAK:
		return false
	var c := idx % cols
	var r := idx / cols
	var center := f.brick_rect(c, r).get_center()
	b_hp[idx] -= dmg
	b_flash[idx] = 0.14
	if by_ball:
		combo += 1
		best_combo = maxi(best_combo, combo)
		if combo > 1 and combo % 5 == 0:
			_emit(&"combo", {"pos": center, "combo": combo})
	if b_hp[idx] > 0:
		return false
	# destroyed
	var color := b_color[idx]
	b_kind[idx] = EMPTY
	b_hp[idx] = 0
	remaining -= 1
	bricks_broken += 1
	since_progress = 0.0
	var mult := combo_multiplier()
	var pts: int = KIND_SCORE[k] * mult
	score += pts
	_emit(&"brick_break", {"pos": center, "kind": k, "color": color, "score": pts, "mult": mult, "combo": combo})
	match k:
		EXPLOSIVE:
			fuses.append([0.07, idx, &"blast"])
			_emit(&"explosion", {"pos": center, "radius": f.cell_w * 1.5})
		CRYSTAL:
			for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nc: int = c + off.x
				var nr: int = r + off.y
				if nc >= 0 and nc < cols and nr >= 0 and nr < rows:
					var ni := nr * cols + nc
					if b_kind[ni] == CRYSTAL or b_kind[ni] == GLASS:
						fuses.append([0.06, ni, &"chain"])
	if k == GIFT or rng.randf() < def.drop_rate:
		_spawn_pickup(center, k == GIFT)
	return true

func combo_multiplier() -> int:
	return 1 + mini(combo / 5, 9)

func _process_fuses(dt: float) -> void:
	if fuses.is_empty():
		return
	var i := fuses.size() - 1
	var due: Array = []
	while i >= 0:
		fuses[i][0] -= dt
		if fuses[i][0] <= 0.0:
			due.append(fuses[i])
			fuses.remove_at(i)
		i -= 1
	for fz in due:
		var idx: int = fz[1]
		if fz[2] == &"blast":
			var c := idx % cols
			var r := idx / cols
			for dr in range(-1, 2):
				for dc in range(-1, 2):
					if dr == 0 and dc == 0:
						continue
					var nc := c + dc
					var nr := r + dr
					if nc >= 0 and nc < cols and nr >= 0 and nr < rows:
						var ni := nr * cols + nc
						if b_kind[ni] >= 0:
							_damage_brick(ni, 2, true)
			var ctr := f.brick_rect(c, r).get_center()
			if boss_on and ctr.distance_to(boss_pos) < boss_r + f.cell_w * 1.8:
				_damage_boss(2.0, ctr)
		elif fz[2] == &"chain":
			if b_kind[idx] == CRYSTAL or b_kind[idx] == GLASS:
				_damage_brick(idx, 1, true)

# ---- obstacles -------------------------------------------------------------------------------------------------------------------
## Obstacle dict keys: kind ("slide"|"orbit"|"sweep"), cx (0..1 of width), cy (rows below top),
## ax (amplitude, fraction of width), speed (rad/s), phase, len (half length, fraction of width), th (thickness)
func _update_obstacles() -> void:
	for o in obstacles:
		var t := time * float(o.get("speed", 1.0)) + float(o.get("phase", 0.0))
		var cx: float = float(o.get("cx", 0.5)) * f.w
		var cy: float = f.top + float(o.get("cy", 10.0)) * f.cell_h
		var half: float = float(o.get("len", 0.08)) * f.w
		var th: float = float(o.get("th", 7.0))
		match String(o.get("kind", "slide")):
			"slide":
				var px := cx + sin(t) * float(o.get("ax", 0.25)) * f.w
				o["a"] = Vector2(px - half, cy)
				o["b"] = Vector2(px + half, cy)
			"orbit":
				var rad: float = float(o.get("ax", 0.09)) * f.w
				var p := Vector2(cx + cos(t) * rad, cy + sin(t) * rad * 0.5)
				o["a"] = p
				o["b"] = p
			"sweep":
				var dir := Vector2(cos(t), sin(t))
				o["a"] = Vector2(cx, cy) - dir * half
				o["b"] = Vector2(cx, cy) + dir * half
		o["r"] = th

func _closest_on_segment(p: Vector2, a: Vector2, b: Vector2) -> Vector2:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 1e-6:
		return a
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return a + ab * t

func _collide_obstacles(b: Ball) -> void:
	for o in obstacles:
		if not o.has("a"):
			continue
		var rr: float = float(o["r"]) + f.ball_r
		var cp := _closest_on_segment(b.pos, o["a"], o["b"])
		var dv := b.pos - cp
		var d2 := dv.length_squared()
		if d2 < rr * rr:
			var n := dv / sqrt(d2) if d2 > 1e-9 else Vector2(0, 1)
			b.pos = cp + n * (rr + 0.02)
			if b.vel.dot(n) < 0.0:
				b.vel -= 2.0 * b.vel.dot(n) * n
				_after_bounce(b)
				_emit(&"obstacle", {"pos": cp})
			b.idle = 0.0   # an obstacle bounce counts as activity

# ---- boss ---------------------------------------------------------------------------------------------------------------------------------
func _boss_pos_at(t: float) -> Vector2:
	var cy: float = float(boss_cfg.get("cy", 0.22))
	var amp: float = float(boss_cfg.get("amp", 0.28))
	var sp: float = float(boss_cfg.get("speed", 0.8))
	var x := 0.5
	var y := cy
	match int(boss_cfg.get("move", 0)):
		0:    # drift
			x = 0.5 + sin(t * sp) * amp
		1:    # orbit
			x = 0.5 + cos(t * sp) * amp
			y = cy + sin(t * sp) * 0.04
		2:    # figure eight
			x = 0.5 + sin(t * sp) * amp
			y = cy + sin(t * sp * 2.0) * 0.045
		3:    # dash: dwell then slide
			var ph := fmod(t * sp * 0.5, 2.0)
			var s := smoothstep(0.0, 1.0, clampf(ph, 0.0, 1.0)) if ph < 1.0 else smoothstep(0.0, 1.0, clampf(2.0 - ph, 0.0, 1.0))
			x = 0.5 - amp + s * 2.0 * amp
		4:    # sway + bob
			x = 0.5 + sin(t * sp) * amp * 0.6
			y = cy + absf(sin(t * sp * 0.7)) * 0.05
	return Vector2(x * f.w, maxf(y * f.h, f.top + boss_r + 8.0))

func _collide_boss(b: Ball) -> void:
	if boss_hp <= 0.0:
		return
	var rr := boss_r + f.ball_r
	var dv := b.pos - boss_pos
	var d2 := dv.length_squared()
	if d2 >= rr * rr:
		return
	var n := dv / sqrt(d2) if d2 > 1e-9 else Vector2(0, 1)
	b.pos = boss_pos + n * (rr + 0.02)
	if b.vel.dot(n) < 0.0:
		b.vel -= 2.0 * b.vel.dot(n) * n
		_after_bounce(b)
	b.idle = 0.0
	if boss_hit_cd <= 0.0:
		boss_hit_cd = 0.12
		var dmg := 3.0 if pierce_t > 0.0 else 1.0
		_damage_boss(dmg, b.pos)
		combo += 1
		best_combo = maxi(best_combo, combo)

func _damage_boss(dmg: float, at: Vector2) -> void:
	if boss_hp <= 0.0:
		return
	if boss_inv > 0.0:
		_emit(&"boss_block", {"pos": at})
		return
	boss_hp = maxf(0.0, boss_hp - dmg)
	since_progress = 0.0
	boss_flash = 0.18
	var pts: int = int(150 * dmg) * combo_multiplier()
	score += pts
	_emit(&"boss_hit", {"pos": at, "hp": boss_hp, "max": boss_max, "score": pts})
	var frac := boss_hp / boss_max
	var new_phase := 0 if frac > 0.66 else (1 if frac > 0.33 else 2)
	if new_phase != boss_phase and boss_hp > 0.0:
		boss_phase = new_phase
		boss_inv = 1.4
		_emit(&"boss_phase", {"pos": boss_pos, "phase": new_phase})
		_boss_attack(true)
	if boss_hp <= 0.0:
		_emit(&"boss_dead", {"pos": boss_pos})
		# shatter every remaining brick
		for idx in b_kind.size():
			if b_kind[idx] >= 0 and b_kind[idx] != UNBREAK:
				var c := idx % cols
				var r := idx / cols
				_emit(&"brick_break", {"pos": f.brick_rect(c, r).get_center(), "kind": b_kind[idx], "color": b_color[idx], "score": 0, "mult": 1, "combo": combo, "silent": true})
				b_kind[idx] = EMPTY
				remaining -= 1
		bullets.clear()
		score += 2500

func _boss_attack(burst: bool = false) -> void:
	var style := int(boss_cfg.get("attack", 0))
	var spd := (260.0 + 40.0 * boss_phase) * f.speed_scale()
	var origin := boss_pos + Vector2(0, boss_r * 0.7)
	var pad := Vector2(paddle_x, f.paddle_y)
	match style:
		0:    # bombs: straight down
			_add_bullet(origin, Vector2(0, spd))
			if boss_phase >= 1:
				_add_bullet(origin + Vector2(-boss_r * 0.6, 0), Vector2(0, spd))
				_add_bullet(origin + Vector2(boss_r * 0.6, 0), Vector2(0, spd))
		1:    # aimed
			var d := (pad - origin).normalized()
			_add_bullet(origin, d * spd * 1.15)
			if boss_phase >= 2 or burst:
				_add_bullet(origin, d.rotated(0.22) * spd * 1.15)
				_add_bullet(origin, d.rotated(-0.22) * spd * 1.15)
		2:    # fan
			var n := 3 + boss_phase * 2
			for i in n:
				var a := lerpf(-0.6, 0.6, float(i) / maxi(n - 1, 1))
				_add_bullet(origin, Vector2(sin(a), cos(a)) * spd)
		3:    # rain: random columns
			for i in 2 + boss_phase:
				_add_bullet(Vector2(rng.randf_range(0.05, 0.95) * f.w, 8.0), Vector2(0, spd * 0.9))
		4:    # ring burst
			var n2 := 6 + boss_phase * 3
			var ph := rng.randf() * TAU
			for i in n2:
				var a2 := ph + TAU * float(i) / n2
				var dir := Vector2(sin(a2), cos(a2))
				if dir.y > -0.3:
					_add_bullet(origin, dir * spd * 0.9)
	_emit(&"boss_fire", {"pos": origin})

func _add_bullet(p: Vector2, v: Vector2) -> void:
	var bu := Bullet.new()
	bu.pos = p
	bu.vel = v
	bu.r = 8.0
	bullets.append(bu)

# ---- world update (pickups, bolts, bullets, timers) ----------------------------------------------------------------------------
func _update_world(dt: float, active: bool) -> void:
	# power-up timers
	if active:
		if width_timer > 0.0:
			width_timer -= dt
			if width_timer <= 0.0:
				width_level = 0
		laser_t = maxf(0.0, laser_t - dt)
		pierce_t = maxf(0.0, pierce_t - dt)
		slow_t = maxf(0.0, slow_t - dt)
		fast_t = maxf(0.0, fast_t - dt)
		if magnet_t > 0.0:
			magnet_t -= dt
			if magnet_t <= 0.0:
				magnet_t = 0.0
				for b in balls:
					if b.stuck and phase == Phase.PLAYING:
						launch()
						break
		stun_t = maxf(0.0, stun_t - dt)
		boss_hit_cd = maxf(0.0, boss_hit_cd - dt)
		boss_inv = maxf(0.0, boss_inv - dt)
	# paddle width animation
	var tw := target_paddle_width()
	paddle_w = move_toward(paddle_w, tw, dt * f.paddle_w * 3.0)
	if active:
		paddle_x = clampf(paddle_x, paddle_w * 0.5, f.w - paddle_w * 0.5)
	# speed normalisation
	if active:
		var ts := target_speed()
		for b in balls:
			if b.stuck:
				continue
			var sp := b.vel.length()
			if sp > 0.001:
				var ns := move_toward(sp, ts, dt * ts * 2.0)
				b.vel = b.vel / sp * ns
			if b.idle > 20.0:
				b.vel.y += 140.0 * dt * (b.idle - 20.0) * 0.2
			if since_progress > 7.0 and b.vel.y < 0.0:
				_assist_steer(b, dt)
	# lasers
	if active and laser_t > 0.0:
		laser_cd -= dt
		if laser_cd <= 0.0 and phase == Phase.PLAYING:
			laser_cd = 0.27
			for sgn in [-1.0, 1.0]:
				var bo := Bolt.new()
				bo.pos = Vector2(paddle_x + sgn * paddle_w * 0.38, f.paddle_y - 4.0)
				bolts.append(bo)
			_emit(&"laser", {"pos": Vector2(paddle_x, f.paddle_y)})
	_update_bolts(dt)
	_update_pickups(dt)
	_update_bullets(dt)
	if boss_on and boss_hp > 0.0 and active:
		boss_t += dt
		boss_pos = _boss_pos_at(boss_t)
		if phase == Phase.PLAYING and boss_t > 1.8:
			boss_attack_cd -= dt
			if boss_attack_cd <= 0.0:
				var base := float(boss_cfg.get("rate", 1.6))
				boss_attack_cd = base * (1.0 - 0.18 * boss_phase)
				_boss_attack()

## Gentle end-game aim assist: when nothing has broken for a while, rising balls bend slightly toward the
## nearest remaining target so the last bricks never become a frustrating needle-in-a-haystack hunt.
func _assist_steer(b: Ball, dt: float) -> void:
	var tgt := Vector2.ZERO
	var found := false
	if boss_on and boss_hp > 0.0:
		tgt = boss_pos
		found = true
	else:
		# nearest few destroyable bricks with a clear line of sight (no solid brick in between)
		var cands: Array = []
		for idx in b_kind.size():
			var k := b_kind[idx]
			if k >= 0 and k != UNBREAK:
				var c := brick_center(idx)
				if c.y < b.pos.y:
					cands.append([c.distance_squared_to(b.pos), idx])
		cands.sort_custom(func(x, y): return x[0] < y[0])
		for i in mini(cands.size(), 8):
			var idx: int = cands[i][1]
			if _line_clear(b.pos, brick_center(idx), idx):
				tgt = brick_center(idx)
				found = true
				break
	if not found:
		return
	var want := (tgt - b.pos).angle()
	var cur := b.vel.angle()
	var delta := wrapf(want - cur, -PI, PI)
	var rate := minf(0.5 + (since_progress - 7.0) * 0.12, 1.6)
	b.vel = b.vel.rotated(clampf(delta, -rate * dt, rate * dt))

func _line_clear(a: Vector2, c: Vector2, target_idx: int) -> bool:
	var d := c - a
	var n := int(d.length() / 14.0) + 1
	for i in range(1, n):
		var p := a + d * (float(i) / n)
		var col := int(p.x / f.cell_w)
		var row := int(floor((p.y - f.top) / f.cell_h))
		if col < 0 or col >= cols or row < 0 or row >= rows:
			continue
		var idx := row * cols + col
		if idx != target_idx and b_kind[idx] >= 0:
			return false
	return true

func _update_bolts(dt: float) -> void:
	var i := bolts.size() - 1
	while i >= 0:
		var bo := bolts[i]
		var ny := bo.pos.y + bo.vy * dt
		var remove := false
		# bricks along the path (column lookup)
		var col := clampi(int(bo.pos.x / f.cell_w), 0, cols - 1)
		var rr0 := int(floor((bo.pos.y - f.top) / f.cell_h))
		var rr1 := int(floor((ny - f.top) / f.cell_h))
		var rs := mini(rr0, rows - 1)
		while rs >= maxi(rr1, 0):
			if rs >= 0:
				var idx := rs * cols + col
				if b_kind[idx] >= 0:
					if b_kind[idx] == UNBREAK:
						_emit(&"hit_hard", {"pos": Vector2(bo.pos.x, f.top + (rs + 1) * f.cell_h), "color": b_color[idx]})
					else:
						var ctr := f.brick_rect(col, rs).get_center()
						if not _damage_brick(idx, 1, false):
							_emit(&"brick_hit", {"pos": ctr, "kind": b_kind[idx], "color": b_color[idx], "hp": b_hp[idx], "pass": false})
					remove = true
					break
			rs -= 1
		if not remove and boss_on and boss_hp > 0.0 and Vector2(bo.pos.x, ny).distance_to(boss_pos) < boss_r:
			_damage_boss(0.5, Vector2(bo.pos.x, ny))
			remove = true
		if not remove:
			for o in obstacles:
				if o.has("a") and _closest_on_segment(Vector2(bo.pos.x, ny), o["a"], o["b"]).distance_to(Vector2(bo.pos.x, ny)) < float(o["r"]) + 3.0:
					remove = true
					_emit(&"obstacle", {"pos": Vector2(bo.pos.x, ny)})
					break
		if not remove:
			for j in range(bullets.size() - 1, -1, -1):
				if bullets[j].pos.distance_to(Vector2(bo.pos.x, ny)) < bullets[j].r + 5.0:
					_emit(&"bullet_pop", {"pos": bullets[j].pos})
					bullets.remove_at(j)
					remove = true
					score += 25
					break
		bo.pos.y = ny
		if remove or ny < -20.0:
			bolts.remove_at(i)
		i -= 1

func _update_pickups(dt: float) -> void:
	var rect := paddle_rect()
	var i := pickups.size() - 1
	while i >= 0:
		var p := pickups[i]
		p.t += dt
		p.pos.y += (150.0 + 25.0 * minf(p.t, 4.0)) * f.speed_scale() * dt
		var prect := Rect2(p.pos.x - 24.0, p.pos.y - 11.0, 48.0, 22.0)
		if prect.intersects(rect) and phase == Phase.PLAYING:
			_collect(p)
			pickups.remove_at(i)
		elif p.pos.y > f.h + 30.0:
			pickups.remove_at(i)
		i -= 1

func _update_bullets(dt: float) -> void:
	var rect := paddle_rect()
	var i := bullets.size() - 1
	while i >= 0:
		var bu := bullets[i]
		bu.pos += bu.vel * dt
		if Rect2(rect.position - Vector2(bu.r, bu.r), rect.size + Vector2(bu.r, bu.r) * 2.0).has_point(bu.pos) and phase == Phase.PLAYING:
			bullets.remove_at(i)
			_stun_paddle(bu.pos)
		elif bu.pos.y > f.h + 20.0 or bu.pos.x < -20.0 or bu.pos.x > f.w + 20.0:
			bullets.remove_at(i)
		i -= 1

func _stun_paddle(at: Vector2) -> void:
	width_level = -1
	width_timer = 6.0
	hit_flash = 0.4
	combo = 0
	_emit(&"paddle_hurt", {"pos": at})

func _spawn_pickup(at: Vector2, force_good: bool) -> void:
	if pickups.size() >= 5:
		return
	var total := 0.0
	for k in PU_WEIGHTS.size():
		if force_good and not PU_GOOD[k]:
			continue
		if k == Pu.LIFE and lives >= 5:
			continue
		total += PU_WEIGHTS[k]
	var roll := rng.randf() * total
	var kind := 0
	for k in PU_WEIGHTS.size():
		if force_good and not PU_GOOD[k]:
			continue
		if k == Pu.LIFE and lives >= 5:
			continue
		roll -= PU_WEIGHTS[k]
		if roll <= 0.0:
			kind = k
			break
	var p := Pickup.new()
	p.pos = at
	p.kind = kind
	pickups.append(p)
	_emit(&"pickup_spawn", {"pos": at, "kind": kind})

func spawn_pickup_for_test(at: Vector2, kind: int) -> void:
	var p := Pickup.new()
	p.pos = at
	p.kind = kind
	pickups.append(p)

func _collect(p: Pickup) -> void:
	_emit(&"pickup", {"pos": p.pos, "kind": p.kind, "good": PU_GOOD[p.kind]})
	apply_powerup(p.kind)

func apply_powerup(kind: int) -> void:
	if PU_GOOD[kind]:
		score += 100
	match kind:
		Pu.EXPAND:
			width_level = mini(width_level + 1, 2)
			width_timer = 22.0
		Pu.SHRINK:
			width_level = maxi(width_level - 1, -1)
			width_timer = 12.0
			score += 250   # risk bonus
		Pu.MULTI:
			_multiball()
		Pu.LASER:
			laser_t = 15.0
			laser_cd = 0.0
		Pu.MAGNET:
			magnet_t = 18.0
		Pu.PIERCE:
			pierce_t = 9.0
		Pu.SLOW:
			slow_t = 10.0
			fast_t = 0.0
		Pu.SHIELD:
			shield = mini(shield + 1, 2)
		Pu.LIFE:
			lives = mini(lives + 1, 5)
		Pu.FAST:
			fast_t = 8.0
			slow_t = 0.0

func _multiball() -> void:
	var src: Array[Ball] = []
	for b in balls:
		if not b.stuck:
			src.append(b)
	if src.is_empty():
		return
	var made := 0
	for b in src:
		for ang in [0.38, -0.38]:
			if balls.size() >= MAX_BALLS:
				break
			var nb := Ball.new()
			nb.id = next_ball_id
			next_ball_id += 1
			nb.pos = b.pos
			nb.vel = b.vel.rotated(ang)
			nb.idle = 0.0
			balls.append(nb)
			made += 1
	_emit(&"multiball", {"pos": src[0].pos, "count": made})

# ---- queries -----------------------------------------------------------------------------------------------------------------------------------
func alive_bricks() -> int:
	var n := 0
	for k in b_kind:
		if k >= 0:
			n += 1
	return n

## y of the bottom edge of the lowest alive destroyable brick (or the boss).
func lowest_target_y() -> float:
	if boss_on and boss_hp > 0.0:
		return boss_pos.y
	for r in range(rows - 1, -1, -1):
		for c in cols:
			var k := b_kind[r * cols + c]
			if k >= 0 and k != UNBREAK:
				return f.top + (r + 1) * f.cell_h
	return f.top

func brick_center(idx: int) -> Vector2:
	return f.brick_rect(idx % cols, idx / cols).get_center()

func active_powerups() -> Array:
	var out: Array = []
	if width_level > 0:
		out.append([Pu.EXPAND, width_timer, 22.0])
	if width_level < 0:
		out.append([Pu.SHRINK, width_timer, 12.0])
	if laser_t > 0.0:
		out.append([Pu.LASER, laser_t, 15.0])
	if magnet_t > 0.0:
		out.append([Pu.MAGNET, magnet_t, 18.0])
	if pierce_t > 0.0:
		out.append([Pu.PIERCE, pierce_t, 9.0])
	if slow_t > 0.0:
		out.append([Pu.SLOW, slow_t, 10.0])
	if fast_t > 0.0:
		out.append([Pu.FAST, fast_t, 8.0])
	if shield > 0:
		out.append([Pu.SHIELD, 1.0, 1.0])
	return out

# ---- save / restore -------------------------------------------------------------------------------------------------------------------------
func to_dict() -> Dictionary:
	var bl: Array = []
	for b in balls:
		bl.append([b.pos.x, b.pos.y, b.vel.x, b.vel.y, b.stuck, b.stuck_off, b.idle])
	var pk: Array = []
	for p in pickups:
		pk.append([p.pos.x, p.pos.y, p.kind, p.t])
	var bu: Array = []
	for u in bullets:
		bu.append([u.pos.x, u.pos.y, u.vel.x, u.vel.y])
	return {
		"v": 1, "level": def.index, "fw": f.w, "fh": f.h, "land": f.landscape,
		"rng_seed": str(rng.seed), "rng_state": str(rng.state),
		"phase": phase, "time": time,
		"kind": Array(b_kind), "hp": Array(b_hp), "remaining": remaining,
		"balls": bl, "pickups": pk, "bullets": bu,
		"paddle_x": paddle_x, "paddle_w": paddle_w, "wl": width_level, "wt": width_timer,
		"laser": laser_t, "magnet": magnet_t, "pierce": pierce_t, "slow": slow_t, "fast": fast_t, "shield": shield,
		"score": score, "combo": combo, "best_combo": best_combo, "lives": lives, "start_lives": start_lives,
		"since_progress": since_progress, "balls_lost": balls_lost, "level_hits": level_hits, "bricks_broken": bricks_broken,
		"boss_hp": boss_hp, "boss_t": boss_t, "boss_phase": boss_phase,
	}

## Restores a snapshot onto a freshly `start_level`-ed sim (same level definition).
func from_dict(d: Dictionary) -> bool:
	if int(d.get("v", 0)) != 1 or int(d.get("level", -1)) != def.index:
		return false
	var kinds: Array = d["kind"]
	var hps: Array = d["hp"]
	if kinds.size() != b_kind.size():
		return false
	# map snapshot field to current field
	var sx := f.w / float(d.get("fw", f.w))
	var sy := f.h / float(d.get("fh", f.h))
	for i in kinds.size():
		b_kind[i] = int(kinds[i])
		b_hp[i] = int(hps[i])
	remaining = int(d["remaining"])
	rng.seed = int(str(d["rng_seed"]))
	rng.state = int(str(d["rng_state"]))
	phase = int(d["phase"])
	time = float(d["time"])
	balls.clear()
	for e in d["balls"]:
		var b := Ball.new()
		b.id = next_ball_id
		next_ball_id += 1
		b.pos = Vector2(float(e[0]) * sx, float(e[1]) * sy)
		var v := Vector2(float(e[2]) * sx, float(e[3]) * sy)
		b.vel = v.normalized() * Vector2(float(e[2]), float(e[3])).length()
		b.stuck = bool(e[4])
		b.stuck_off = float(e[5])
		b.idle = float(e[6])
		balls.append(b)
	pickups.clear()
	for e in d["pickups"]:
		var p := Pickup.new()
		p.pos = Vector2(float(e[0]) * sx, float(e[1]) * sy)
		p.kind = int(e[2])
		p.t = float(e[3])
		pickups.append(p)
	bullets.clear()
	for e in d["bullets"]:
		var u := Bullet.new()
		u.pos = Vector2(float(e[0]) * sx, float(e[1]) * sy)
		u.vel = Vector2(float(e[2]), float(e[3]))
		bullets.append(u)
	bolts.clear()
	fuses.clear()
	paddle_x = float(d["paddle_x"]) * sx
	width_level = int(d["wl"])
	width_timer = float(d["wt"])
	laser_t = float(d["laser"])
	magnet_t = float(d["magnet"])
	pierce_t = float(d["pierce"])
	slow_t = float(d["slow"])
	fast_t = float(d["fast"])
	shield = int(d["shield"])
	score = int(d["score"])
	combo = int(d["combo"])
	best_combo = int(d["best_combo"])
	lives = int(d["lives"])
	start_lives = int(d["start_lives"])
	balls_lost = int(d["balls_lost"])
	since_progress = float(d.get("since_progress", 0.0))
	level_hits = int(d["level_hits"])
	bricks_broken = int(d["bricks_broken"])
	if boss_on:
		boss_hp = float(d["boss_hp"])
		boss_t = float(d["boss_t"])
		boss_phase = int(d["boss_phase"])
		boss_pos = _boss_pos_at(boss_t)
	_update_obstacles()
	paddle_w = target_paddle_width()
	paddle_x = clampf(paddle_x, paddle_w * 0.5, f.w - paddle_w * 0.5)
	for b in balls:
		if b.stuck:
			b.pos = Vector2(paddle_x + b.stuck_off, f.paddle_y - f.ball_r)
	return true
