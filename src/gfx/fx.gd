class_name Fx
extends RefCounted
## CPU particle / ring / popup effects, drawn additively. Pure data + draw helpers (SoA pools).

const MAX_P := 420

var density: float = 1.0           # quality scale (0.35 .. 1)
var shake_enabled: bool = true
var trauma: float = 0.0
var flash: float = 0.0
var flash_color: Color = Color.WHITE

var p_pos := PackedVector2Array()
var p_vel := PackedVector2Array()
var p_life := PackedFloat32Array()
var p_max := PackedFloat32Array()
var p_size := PackedFloat32Array()
var p_col := PackedColorArray()
var p_drag := PackedFloat32Array()
var p_grav := PackedFloat32Array()
var p_kind := PackedInt32Array()     # 0 glow dot, 1 spark streak

var r_pos := PackedVector2Array()
var r_life := PackedFloat32Array()
var r_max := PackedFloat32Array()
var r_rad := PackedFloat32Array()
var r_col := PackedColorArray()

var popups: Array = []               # {pos, text, life, max, col, size}
var rng := RandomNumberGenerator.new()

func clear() -> void:
	p_pos.clear(); p_vel.clear(); p_life.clear(); p_max.clear(); p_size.clear()
	p_col.clear(); p_drag.clear(); p_grav.clear(); p_kind.clear()
	r_pos.clear(); r_life.clear(); r_max.clear(); r_rad.clear(); r_col.clear()
	popups.clear()
	trauma = 0.0
	flash = 0.0

func _add(pos: Vector2, vel: Vector2, life: float, size: float, col: Color, drag: float, grav: float, kind: int) -> void:
	if p_pos.size() >= MAX_P:
		_remove(0)
	p_pos.append(pos); p_vel.append(vel); p_life.append(life); p_max.append(life)
	p_size.append(size); p_col.append(col); p_drag.append(drag); p_grav.append(grav); p_kind.append(kind)

func _remove(i: int) -> void:
	var last := p_pos.size() - 1
	if i != last:
		p_pos[i] = p_pos[last]; p_vel[i] = p_vel[last]; p_life[i] = p_life[last]; p_max[i] = p_max[last]
		p_size[i] = p_size[last]; p_col[i] = p_col[last]; p_drag[i] = p_drag[last]; p_grav[i] = p_grav[last]; p_kind[i] = p_kind[last]
	p_pos.remove_at(last); p_vel.remove_at(last); p_life.remove_at(last); p_max.remove_at(last)
	p_size.remove_at(last); p_col.remove_at(last); p_drag.remove_at(last); p_grav.remove_at(last); p_kind.remove_at(last)

func burst(pos: Vector2, col: Color, count: int, speed: float, size: float, life: float, grav: float = 0.0, kind: int = 0) -> void:
	var n := maxi(1, int(round(count * density)))
	for i in n:
		var a := rng.randf() * TAU
		var s := speed * rng.randf_range(0.25, 1.0)
		var c := col.lerp(Color.WHITE, rng.randf() * 0.35)
		_add(pos, Vector2(cos(a), sin(a)) * s, life * rng.randf_range(0.6, 1.1), size * rng.randf_range(0.6, 1.2), c, 2.2, grav, kind)

func ring(pos: Vector2, radius: float, col: Color, life: float = 0.45) -> void:
	r_pos.append(pos); r_life.append(life); r_max.append(life); r_rad.append(radius); r_col.append(col)

func popup(pos: Vector2, text: String, col: Color, size: float = 22.0, life: float = 0.9) -> void:
	if popups.size() > 14:
		popups.pop_front()
	popups.append({"pos": pos, "text": text, "life": life, "max": life, "col": col, "size": size})

func add_shake(amount: float) -> void:
	if shake_enabled:
		trauma = minf(1.0, trauma + amount)

func brick_break(pos: Vector2, col: Color, kind: int, cell: Vector2) -> void:
	burst(pos, col, 10, 260.0, 14.0, 0.55, 520.0)
	burst(pos, Color.WHITE, 4, 340.0, 8.0, 0.3, 0.0, 1)
	ring(pos, cell.x * 0.7, col.lerp(Color.WHITE, 0.4), 0.28)
	if kind == BreakerSim.GLASS or kind == BreakerSim.CRYSTAL:
		burst(pos, Color(0.85, 0.97, 1.0), 12, 380.0, 9.0, 0.7, 380.0, 1)

func explosion(pos: Vector2, radius: float) -> void:
	burst(pos, Color(1.0, 0.55, 0.15), 26, 520.0, 26.0, 0.7, 120.0)
	burst(pos, Color(1.0, 0.9, 0.5), 12, 700.0, 10.0, 0.4, 0.0, 1)
	ring(pos, radius * 1.4, Color(1.0, 0.65, 0.25), 0.4)
	ring(pos, radius * 0.8, Color(1.0, 0.95, 0.7), 0.25)
	add_shake(0.35)

func update(dt: float) -> void:
	var i := p_pos.size() - 1
	while i >= 0:
		p_life[i] -= dt
		if p_life[i] <= 0.0:
			_remove(i)
		else:
			var v := p_vel[i]
			v *= maxf(0.0, 1.0 - p_drag[i] * dt)
			v.y += p_grav[i] * dt
			p_vel[i] = v
			p_pos[i] += v * dt
		i -= 1
	i = r_pos.size() - 1
	while i >= 0:
		r_life[i] -= dt
		if r_life[i] <= 0.0:
			r_pos.remove_at(i); r_life.remove_at(i); r_max.remove_at(i); r_rad.remove_at(i); r_col.remove_at(i)
		i -= 1
	i = popups.size() - 1
	while i >= 0:
		popups[i]["life"] -= dt
		popups[i]["pos"] += Vector2(0, -42.0 * dt)
		if popups[i]["life"] <= 0.0:
			popups.remove_at(i)
		i -= 1
	trauma = maxf(0.0, trauma - dt * 1.9)
	flash = maxf(0.0, flash - dt * 2.4)

func shake_offset(t: float) -> Vector2:
	if trauma <= 0.0:
		return Vector2.ZERO
	var s := trauma * trauma * 9.0
	return Vector2(sin(t * 83.0) + sin(t * 51.0 + 1.3), sin(t * 71.0 + 2.1) + sin(t * 47.0)) * 0.5 * s

## Additive pass (call from a node with an ADD material).
func draw_additive(ci: CanvasItem) -> void:
	var g := Gfx.glow()
	for i in p_pos.size():
		var k := 1.0 - p_life[i] / p_max[i]
		var c := p_col[i]
		var a := (1.0 - k) * (1.0 - k)
		var col := Color(c.r, c.g, c.b, c.a * a)
		var sz := p_size[i] * (1.0 - 0.5 * k)
		if p_kind[i] == 1:
			var v := p_vel[i]
			var l := v.length()
			if l > 1.0:
				var tail := v / l * minf(l * 0.045, 26.0)
				ci.draw_line(p_pos[i], p_pos[i] - tail, col, maxf(1.5, sz * 0.22), true)
			ci.draw_texture_rect(g, Rect2(p_pos[i] - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), false, col)
		else:
			ci.draw_texture_rect(g, Rect2(p_pos[i] - Vector2(sz, sz), Vector2(sz, sz) * 2.0), false, col)
	for i in r_pos.size():
		var k := 1.0 - r_life[i] / r_max[i]
		var c := r_col[i]
		c.a = (1.0 - k) * 0.9
		var rad: float = r_rad[i] * (0.25 + 0.75 * sqrt(k))
		ci.draw_arc(r_pos[i], rad, 0.0, TAU, 40, c, maxf(2.0, 7.0 * (1.0 - k)), true)

func draw_popups(ci: CanvasItem) -> void:
	for pu in popups:
		var k: float = 1.0 - float(pu["life"]) / float(pu["max"])
		var c: Color = pu["col"]
		c.a = clampf(1.6 * (1.0 - k), 0.0, 1.0)
		var sz: float = float(pu["size"]) * (1.0 + 0.25 * (1.0 - clampf(k * 6.0, 0.0, 1.0)))
		StrokeFont.draw(ci, str(pu["text"]), pu["pos"], sz, Color(0, 0, 0, c.a * 0.5), 1, sz * 0.2)
		StrokeFont.draw(ci, str(pu["text"]), pu["pos"], sz, c, 1)
