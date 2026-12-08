class_name BoardView
extends Node2D
## Renders a BreakerSim in field coordinates. Layered Node2Ds: plate, bricks (GPU shader materials),
## actors, paddle (reflective shader), balls (glow + trails), additive FX and score popups.

var sim: BreakerSim
var fx := Fx.new()
var theme: Dictionary = Themes.get_theme(0)
var bricks_dirty: bool = true
var show_trails: bool = true
var clock: float = 0.0
var base_pos := Vector2.ZERO
var view_scale: float = 1.0
var trails: Dictionary = {}          # ball id -> PackedVector2Array
var paddle_mat: ShaderMaterial
var last_paddle_x: float = 0.0
var pulse: float = 0.0
var ambient: float = 1.0

var _plate: Node2D
var _bricks: Node2D
var _actors: Node2D
var _paddle: Node2D
var _balls_add: Node2D
var _balls: Node2D
var _fx_add: Node2D
var _pop: Node2D

func _ready() -> void:
	_plate = PlateLayer.new(self)
	_bricks = BrickLayer.new(self)
	_actors = ActorLayer.new(self)
	_paddle = PaddleLayer.new(self)
	_balls_add = BallGlowLayer.new(self)
	_balls = BallCoreLayer.new(self)
	_fx_add = FxAddLayer.new(self)
	_pop = PopupLayer.new(self)
	for n in [_plate, _bricks, _actors, _paddle, _balls_add, _balls, _fx_add, _pop]:
		add_child(n)

func setup(p_sim: BreakerSim, sector: int) -> void:
	sim = p_sim
	theme = Themes.get_theme(sector)
	bricks_dirty = true
	trails.clear()
	fx.clear()
	if paddle_mat:
		paddle_mat.set_shader_parameter("accent", theme["a1"])

func set_layout(origin: Vector2, s: float) -> void:
	base_pos = origin
	view_scale = s
	scale = Vector2(s, s)
	position = origin
	bricks_dirty = true

## Called once per rendered frame after the sim stepped.
func tick(dt: float) -> void:
	clock += dt
	if sim == null:
		return
	fx.update(dt)
	pulse = maxf(0.0, pulse - dt * 4.0)
	position = base_pos + fx.shake_offset(clock) * view_scale
	# trails
	if show_trails:
		for b in sim.balls:
			var tr: PackedVector2Array = trails.get(b.id, PackedVector2Array())
			tr.append(b.pos)
			if tr.size() > 14:
				tr = tr.slice(tr.size() - 14)
			trails[b.id] = tr
		if trails.size() > sim.balls.size():
			var alive := {}
			for b in sim.balls:
				alive[b.id] = true
			for k in trails.keys():
				if not alive.has(k):
					trails.erase(k)
	# brick flash animation requires redraws while flashing
	if not bricks_dirty:
		for v in sim.b_flash:
			if v > 0.0:
				bricks_dirty = true
				break
	if bricks_dirty:
		_bricks.queue_redraw()
		bricks_dirty = false
	_actors.queue_redraw()
	_paddle.queue_redraw()
	_balls_add.queue_redraw()
	_balls.queue_redraw()
	_fx_add.queue_redraw()
	_pop.queue_redraw()
	_plate.queue_redraw()

func mark_bricks() -> void:
	bricks_dirty = true

# ---------------------------------------------------------------------------------------------------------------
class PlateLayer extends Node2D:
	var b: BoardView
	func _init(p: BoardView) -> void:
		b = p
		z_index = -1
	func _draw() -> void:
		var s := b.sim
		if s == null:
			return
		var f := s.f
		var th := b.theme
		var a1: Color = th["a1"]
		# dark glass backdrop for readability
		draw_rect(Rect2(0, 0, f.w, f.h), Color(0.0, 0.0, 0.03, 0.34))
		# soft vertical gradient toward the bottom (danger zone tint)
		var steps := 10
		for i in steps:
			var y0 := f.h - 150.0 + i * 15.0
			draw_rect(Rect2(0, y0, f.w, 15.0), Color(1.0, 0.25, 0.3, 0.012 * (i + 1)))
		# faint cell grid inside the brick area
		var gcol := Color(a1.r, a1.g, a1.b, 0.05)
		for c in range(1, FieldSpec.COLS):
			draw_line(Vector2(c * f.cell_w, f.top), Vector2(c * f.cell_w, f.top + s.rows * f.cell_h), gcol, 1.0)
		# frame
		var fc := Color(a1.r, a1.g, a1.b, 0.55)
		draw_line(Vector2(0, 0), Vector2(f.w, 0), fc, 3.0, true)
		draw_line(Vector2(0, 0), Vector2(0, f.h), fc, 3.0, true)
		draw_line(Vector2(f.w, 0), Vector2(f.w, f.h), fc, 3.0, true)
		draw_line(Vector2(1, 0), Vector2(1, f.h), Color(a1.r, a1.g, a1.b, 0.12), 14.0, true)
		draw_line(Vector2(f.w - 1, 0), Vector2(f.w - 1, f.h), Color(a1.r, a1.g, a1.b, 0.12), 14.0, true)
		draw_line(Vector2(0, 1), Vector2(f.w, 1), Color(a1.r, a1.g, a1.b, 0.12), 14.0, true)
		# shield barrier
		if s.shield > 0:
			var y := f.h - 10.0
			var al := 0.6 + 0.3 * sin(b.clock * 12.0)
			draw_line(Vector2(0, y), Vector2(f.w, y), Color(0.4, 1.0, 0.9, al * 0.25), 16.0)
			draw_line(Vector2(0, y), Vector2(f.w, y), Color(0.7, 1.0, 0.95, al), 3.0, true)

class BrickLayer extends Node2D:
	var b: BoardView
	func _init(p: BoardView) -> void:
		b = p
		material = Gfx.brick_material()
	func _draw() -> void:
		var s := b.sim
		if s == null:
			return
		var cols: Array = b.theme["bricks"]
		var f := s.f
		for idx in s.b_kind.size():
			var k := s.b_kind[idx]
			if k < 0:
				continue
			var c := idx % FieldSpec.COLS
			var r := idx / FieldSpec.COLS
			var base: Color = cols[s.b_color[idx]]
			var maxhp := BreakerSim.KIND_HP[k]
			var dmg := clampi(maxhp - s.b_hp[idx], 0, 3) if maxhp > 1 else 0
			var fl := s.b_flash[idx]
			var fi := 3 if fl > 0.1 else (2 if fl > 0.05 else (1 if fl > 0.0 else 0))
			draw_rect(Rect2(c * f.cell_w, f.top + r * f.cell_h, f.cell_w, f.cell_h), Gfx.brick_color(base, k, dmg, fi))

class ActorLayer extends Node2D:
	var b: BoardView
	func _init(p: BoardView) -> void:
		b = p
	func _draw() -> void:
		var s := b.sim
		if s == null:
			return
		var th := b.theme
		var a1: Color = th["a1"]
		var a2: Color = th["a2"]
		var t := b.clock
		# explosive brick glow pulses (cheap additive halos)
		# obstacles
		for o in s.obstacles:
			if not o.has("a"):
				continue
			var pa: Vector2 = o["a"]
			var pb: Vector2 = o["b"]
			var rr: float = float(o["r"])
			if String(o["kind"]) == "orbit":
				Gfx.draw_glow(self, pa, rr * 3.2, Color(a2.r, a2.g, a2.b, 0.45))
				draw_circle(pa, rr, Color(0.07, 0.08, 0.14))
				draw_arc(pa, rr, 0, TAU, 28, a2, 3.0, true)
				for i in 6:
					var ang := t * 3.0 * signf(float(o.get("speed", 1.0))) + TAU * i / 6.0
					var tip := pa + Vector2(cos(ang), sin(ang)) * (rr + 7.0)
					draw_line(pa + Vector2(cos(ang), sin(ang)) * rr, tip, a1, 3.0, true)
				draw_circle(pa, rr * 0.35, a1.lerp(Color.WHITE, 0.5))
			else:
				draw_line(pa, pb, Color(a2.r, a2.g, a2.b, 0.22), rr * 4.0, true)
				draw_line(pa, pb, Color(0.06, 0.07, 0.12), rr * 2.0 + 2.0, true)
				draw_line(pa, pb, a2.lerp(Color.WHITE, 0.2), rr * 2.0 - 2.0, true)
				draw_line(pa, pb, Color(1, 1, 1, 0.8), 2.0, true)
				draw_circle(pa, rr, a1)
				draw_circle(pb, rr, a1)
				draw_circle(pa, rr * 0.45, Color.WHITE)
				draw_circle(pb, rr * 0.45, Color.WHITE)
		# boss
		if s.boss_on and s.boss_hp > 0.0:
			_draw_boss(s, th, t)
		# pickups
		for p in s.pickups:
			_draw_pickup(p, t)
		# bullets
		for bu in s.bullets:
			Gfx.draw_glow(self, bu.pos, bu.r * 3.4, Color(1.0, 0.3, 0.2, 0.55))
			draw_circle(bu.pos, bu.r, Color(1.0, 0.45, 0.25))
			draw_circle(bu.pos, bu.r * 0.55, Color(1.0, 0.95, 0.8))
		# bolts
		for bo in s.bolts:
			draw_line(bo.pos, bo.pos + Vector2(0, 26), Color(1.0, 0.35, 0.3, 0.35), 9.0, true)
			draw_line(bo.pos, bo.pos + Vector2(0, 22), Color(1.0, 0.85, 0.6), 3.0, true)

	func _draw_pickup(p: BreakerSim.Pickup, t: float) -> void:
		const COL := [Color("5df29a"), Color("ff5560"), Color("c07bff"), Color("ff7a45"), Color("52b6ff"), Color("ffb23c"), Color("5ff0ff"), Color("5ff0c8"), Color("ff7bb8"), Color("ff4040")]
		const LET := ["E", "-", "M", "L", "G", "P", "S", "B", "+", "F"]
		var c: Color = COL[p.kind]
		var rect := Rect2(p.pos.x - 24, p.pos.y - 11, 48, 22)
		Gfx.draw_glow(self, p.pos, 38.0, Color(c.r, c.g, c.b, 0.45))
		draw_circle(p.pos + Vector2(-13, 0), 11.0, c.darkened(0.35))
		draw_circle(p.pos + Vector2(13, 0), 11.0, c.darkened(0.35))
		draw_rect(Rect2(p.pos.x - 13, p.pos.y - 11, 26, 22), c.darkened(0.35))
		draw_circle(p.pos + Vector2(-13, 0), 9.5, c)
		draw_circle(p.pos + Vector2(13, 0), 9.5, c)
		draw_rect(Rect2(p.pos.x - 13, p.pos.y - 9.5, 26, 19), c)
		draw_rect(Rect2(p.pos.x - 15, p.pos.y - 8.5, 30, 6), Color(1, 1, 1, 0.28))
		var sh := 0.5 + 0.5 * sin(t * 8.0 + p.pos.x)
		draw_arc(p.pos, 17.0 + 3.0 * sh, 0, TAU, 24, Color(1, 1, 1, 0.18 * sh), 2.0, true)
		StrokeFont.draw(self, LET[p.kind], p.pos + Vector2(0, -7.0), 14.0, Color(0.04, 0.05, 0.1), 1, 2.6)

	func _draw_boss(s: BreakerSim, th: Dictionary, t: float) -> void:
		var a1: Color = th["a1"]
		var a2: Color = th["a2"]
		var pos := s.boss_pos
		var r := s.boss_r
		var variant := int(s.boss_cfg.get("variant", 0))
		var flash := clampf(s.boss_flash * 5.0, 0.0, 1.0)
		var enrage := float(s.boss_phase) / 2.0
		var main := a1.lerp(Color(1.0, 0.3, 0.25), enrage * 0.5)
		Gfx.draw_glow(self, pos, r * 2.6, Color(main.r, main.g, main.b, 0.30 + 0.1 * sin(t * 3.0)))
		# rotating armour fins
		var fins := 3 + variant % 5
		for i in fins:
			var ang := t * (0.6 + 0.1 * enrage) * (1.0 if variant % 2 == 0 else -1.0) + TAU * i / fins
			var d := Vector2(cos(ang), sin(ang))
			var n := Vector2(-d.y, d.x)
			var tip := pos + d * r * 1.42
			var base1 := pos + d * r * 0.85 + n * r * 0.26
			var base2 := pos + d * r * 0.85 - n * r * 0.26
			draw_colored_polygon(PackedVector2Array([base1, tip, base2]), a2.darkened(0.15).lerp(Color.WHITE, flash))
			draw_polyline(PackedVector2Array([base1, tip, base2]), Color(1, 1, 1, 0.55), 2.0, true)
		# body: layered discs for a metallic feel
		draw_circle(pos, r, Color(0.05, 0.06, 0.1))
		draw_circle(pos, r * 0.96, main.darkened(0.55).lerp(Color.WHITE, flash * 0.6))
		draw_circle(pos, r * 0.82, main.darkened(0.25).lerp(Color.WHITE, flash * 0.6))
		draw_arc(pos, r * 0.9, 0.0, TAU, 40, Color(1, 1, 1, 0.5), 2.5, true)
		draw_arc(pos, r * 0.68, t * 1.1, t * 1.1 + TAU * 0.72, 28, main.lerp(Color.WHITE, 0.5), 4.0, true)
		draw_arc(pos, r * 0.55, -t * 1.5, -t * 1.5 + TAU * 0.6, 24, a2, 3.0, true)
		# gloss
		draw_arc(pos, r * 0.92, PI * 1.12, PI * 1.62, 16, Color(1, 1, 1, 0.5), 3.0, true)
		# eye tracks the paddle
		var look := Vector2(s.paddle_x - pos.x, s.f.paddle_y - pos.y).normalized() * r * 0.14
		var eye := pos + look
		var eye_c := Color(1.0, 0.25 + 0.5 * (1.0 - enrage), 0.2).lerp(Color.WHITE, flash)
		Gfx.draw_glow(self, eye, r * 0.6, Color(eye_c.r, eye_c.g, eye_c.b, 0.6))
		draw_circle(eye, r * 0.3, Color(0.03, 0.03, 0.05))
		draw_circle(eye, r * 0.22, eye_c)
		draw_circle(eye + look * 0.6, r * 0.09, Color.WHITE)
		if s.boss_inv > 0.0:
			draw_arc(pos, r * 1.55, 0, TAU, 48, Color(0.6, 0.95, 1.0, 0.5 + 0.3 * sin(t * 20.0)), 4.0, true)

class PaddleLayer extends Node2D:
	var b: BoardView
	func _init(p: BoardView) -> void:
		b = p
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/paddle.gdshader")
		material = m
		b.paddle_mat = m
	func _draw() -> void:
		var s := b.sim
		if s == null:
			return
		var f := s.f
		var m := b.paddle_mat
		var a1: Color = b.theme["a1"]
		m.set_shader_parameter("accent", a1)
		m.set_shader_parameter("shift", s.paddle_x / f.w)
		m.set_shader_parameter("laser", 1.0 if s.laser_t > 0.0 else 0.0)
		m.set_shader_parameter("magnet", 1.0 if s.magnet_t > 0.0 else 0.0)
		m.set_shader_parameter("hurt", clampf(s.hit_flash * 2.5, 0.0, 1.0))
		m.set_shader_parameter("pulse", b.pulse)
		var r := s.paddle_rect()
		draw_rect(Rect2(r.position.x, r.position.y - 1.0, r.size.x, r.size.y + 3.0), Color.WHITE)

class BallGlowLayer extends Node2D:
	var b: BoardView
	func _init(p: BoardView) -> void:
		b = p
		material = Gfx.add_material()
	func _draw() -> void:
		var s := b.sim
		if s == null:
			return
		var a1: Color = b.theme["a1"]
		var f := s.f
		# paddle under-glow + magnet / laser auras
		var pr := s.paddle_rect()
		var pc := pr.get_center()
		draw_texture_rect(Gfx.soft(), Rect2(pc.x - pr.size.x * 0.9, pc.y - 14.0, pr.size.x * 1.8, 60.0), false, Color(a1.r, a1.g, a1.b, 0.45))
		if s.magnet_t > 0.0:
			draw_texture_rect(Gfx.soft(), Rect2(pc.x - pr.size.x * 0.8, pc.y - 70.0, pr.size.x * 1.6, 90.0), false, Color(0.35, 0.65, 1.0, 0.35))
		# ambient light pools around balls (dynamic lighting on the bricks)
		for ball in s.balls:
			var col := _ball_color(s, a1)
			draw_texture_rect(Gfx.soft(), Rect2(ball.pos - Vector2(130, 130), Vector2(260, 260)), false, Color(col.r, col.g, col.b, 0.34 * b.ambient))
			# trail
			if b.show_trails and b.trails.has(ball.id):
				var tr: PackedVector2Array = b.trails[ball.id]
				var n := tr.size()
				for i in n:
					var k := float(i + 1) / n
					var rad := f.ball_r * (0.4 + 1.5 * k)
					draw_texture_rect(Gfx.glow(), Rect2(tr[i] - Vector2(rad, rad) * 1.6, Vector2(rad, rad) * 3.2), false, Color(col.r, col.g, col.b, 0.22 * k * k))
			draw_texture_rect(Gfx.glow(), Rect2(ball.pos - Vector2(1, 1) * f.ball_r * 3.6, Vector2(1, 1) * f.ball_r * 7.2), false, Color(col.r, col.g, col.b, 0.55))
		# pickups glow handled in actors
		# boss attack telegraph glow
		if s.boss_on and s.boss_hp > 0.0:
			var c := a1
			draw_texture_rect(Gfx.soft(), Rect2(s.boss_pos - Vector2(1, 1) * s.boss_r * 3.0, Vector2(1, 1) * s.boss_r * 6.0), false, Color(c.r, c.g, c.b, 0.18))
		# laser cannon flare
		if s.laser_t > 0.0:
			for sg in [-1.0, 1.0]:
				var p := Vector2(s.paddle_x + sg * s.paddle_w * 0.38, s.f.paddle_y - 2.0)
				draw_texture_rect(Gfx.glow(), Rect2(p - Vector2(16, 16), Vector2(32, 32)), false, Color(1.0, 0.4, 0.25, 0.6))

	static func _ball_color(s: BreakerSim, a1: Color) -> Color:
		if s.pierce_t > 0.0:
			return Color(1.0, 0.5, 0.2)
		if s.fast_t > 0.0:
			return Color(1.0, 0.3, 0.3)
		if s.slow_t > 0.0:
			return Color(0.4, 0.8, 1.0)
		return a1.lerp(Color.WHITE, 0.25)

class BallCoreLayer extends Node2D:
	var b: BoardView
	func _init(p: BoardView) -> void:
		b = p
	func _draw() -> void:
		var s := b.sim
		if s == null:
			return
		var r := s.f.ball_r
		var a1: Color = b.theme["a1"]
		for ball in s.balls:
			var col := BallGlowLayer._ball_color(s, a1)
			draw_circle(ball.pos, r + 1.6, Color(col.r, col.g, col.b, 0.9))
			draw_circle(ball.pos, r, Color(0.96, 0.98, 1.0))
			draw_circle(ball.pos + Vector2(-r * 0.28, -r * 0.3), r * 0.42, Color(1, 1, 1))
			draw_arc(ball.pos, r * 0.78, PI * 0.15, PI * 0.85, 10, col.darkened(0.2), 1.6, true)
			if ball.stuck:
				pass
		# launch hint arrow above a held ball
		if s.phase == BreakerSim.Phase.READY and s.has_stuck_ball():
			var bp := s.balls[0].pos
			var al := 0.45 + 0.35 * sin(b.clock * 6.0)
			for i in 3:
				var y := bp.y - 34.0 - i * 16.0 - fmod(b.clock * 24.0, 16.0)
				draw_polyline(PackedVector2Array([Vector2(bp.x - 8, y + 6), Vector2(bp.x, y - 2), Vector2(bp.x + 8, y + 6)]), Color(1, 1, 1, al * (1.0 - i * 0.28)), 3.0, true)

class FxAddLayer extends Node2D:
	var b: BoardView
	func _init(p: BoardView) -> void:
		b = p
		material = Gfx.add_material()
	func _draw() -> void:
		b.fx.draw_additive(self)
		var s := b.sim
		if s == null:
			return
		# explosive bricks: pulsing halo
		var f := s.f
		for idx in s.b_kind.size():
			if s.b_kind[idx] == BreakerSim.EXPLOSIVE:
				var c := s.brick_center(idx)
				var pu := 0.5 + 0.5 * sin(b.clock * 6.0 + idx * 0.7)
				draw_texture_rect(Gfx.glow(), Rect2(c - Vector2(34, 34), Vector2(68, 68)), false, Color(1.0, 0.35, 0.1, 0.10 + 0.12 * pu))
			elif s.b_kind[idx] == BreakerSim.GIFT:
				var c2 := s.brick_center(idx)
				var pu2 := 0.5 + 0.5 * sin(b.clock * 4.0 + idx)
				draw_texture_rect(Gfx.glow(), Rect2(c2 - Vector2(36, 36), Vector2(72, 72)), false, Color(1.0, 0.85, 0.35, 0.08 + 0.1 * pu2))
		if b.fx.flash > 0.0:
			var fc := b.fx.flash_color
			draw_rect(Rect2(0, 0, f.w, f.h), Color(fc.r, fc.g, fc.b, 0.14 * b.fx.flash))

class PopupLayer extends Node2D:
	var b: BoardView
	func _init(p: BoardView) -> void:
		b = p
	func _draw() -> void:
		b.fx.draw_popups(self)
