class_name GameScreen
extends Node2D
## The playing screen: simulation + board view + Touch Paddle Engine + HUD + pause/results overlays.

signal go(action: String, arg: int)

enum State { PLAY, PAUSED, COMPLETE, FAILED }

var vp: Vector2 = Vector2(1080, 1920)
var lay: GameLayout
var sim: BreakerSim
var board: BoardView
var ctl: TouchPaddleController
var diag: TPEDiagnostics
var hud: Node2D
var overlay: GameOverlay
var dim: ColorRect
var state: int = State.PLAY
var level_index: int = 0
var demo: bool = false
var bot: Bot
var clock: float = 0.0
var shown_score: float = 0.0
var banner_t: float = 0.0
var time_scale: float = 1.0
var snap_timer: float = 0.0
var result_recorded: bool = false
var new_best: bool = false
var end_timer: float = 0.0
var _free_touch: Dictionary = {}
var _pause_press: int = -1
var hint_plays: int = 0
var demo_timer: float = 0.0
var bg_ref: BgView

func _ready() -> void:
	board = BoardView.new()
	add_child(board)
	ctl = TouchPaddleController.new()
	add_child(ctl)
	ctl.action.connect(_on_action)
	diag = TPEDiagnostics.new()
	diag.controller = ctl
	diag.visible = false
	diag.z_index = 100
	hud = HudLayer.new(self)
	hud.z_index = 50
	add_child(hud)
	add_child(diag)
	dim = ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.04, 0.72)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.visible = false
	dim.z_index = 60
	add_child(dim)
	overlay = GameOverlay.new()
	overlay.z_index = 70
	overlay.visible = false
	overlay.active = false
	add_child(overlay)
	overlay.go.connect(_on_overlay)
	get_tree().root.size_changed.connect(_on_resize)

# ---- start / layout --------------------------------------------------------------------------------------
func start_level(idx: int, resume: bool = false, as_demo: bool = false) -> void:
	level_index = clampi(idx, 0, LevelGen.LEVEL_COUNT - 1)
	demo = as_demo
	var def := LevelGen.get_level(level_index)
	sim = BreakerSim.new()
	_compute_layout()
	sim.start_level(def, lay.field, int(Time.get_ticks_usec() & 0x7fffffff) if not demo else level_index * 31 + 7, 3)
	var restored := false
	if resume and not demo:
		restored = sim.from_dict(Save.get_run())
	board.setup(sim, def.sector)
	apply_settings()
	state = State.PLAY
	result_recorded = false
	banner_t = 0.0
	time_scale = 1.0
	end_timer = 0.0
	shown_score = sim.score
	overlay.visible = false
	overlay.active = false
	dim.visible = false
	_free_touch.clear()
	bot = Bot.new(sim, level_index + 1) if demo else null
	ctl.enabled = not demo
	hud.visible = not demo
	if demo:
		bot.error_px = 14.0
		bot.max_speed_fields_per_s = 2.6
	_apply_layout()
	ctl.mapper.set_paddle(sim.paddle_x)
	if not demo:
		Save.progress["plays"] = int(Save.progress["plays"]) + 1
		hint_plays = int(Save.progress["plays"])
		AudioHub.play_music(def.sector)
		AudioHub.duck(false)
		if not restored:
			Save.clear_run()
	_on_resize_layout_only()

func apply_settings() -> void:
	var s: Dictionary = Save.settings
	ctl.configure(int(s["mode"]), float(s["sensitivity"]), float(s["smoothing"]), int(s["handed"]), bool(s["haptics"]))
	sim.paddle_influence = [0.0, 0.18, 0.34][clampi(int(s["spin"]), 0, 2)]
	board.fx.density = [0.35, 0.65, 1.0][clampi(int(s["quality"]), 0, 2)]
	board.fx.shake_enabled = bool(s["shake"]) and not demo
	board.show_trails = bool(s["trails"])
	board.ambient = [0.6, 0.85, 1.0][clampi(int(s["quality"]), 0, 2)]
	diag.visible = bool(s["diag"]) and not demo

func _safe_insets() -> Vector4:
	var win := DisplayServer.window_get_size()
	var sa := DisplayServer.get_display_safe_area()
	if sa.size.x <= 0 or win.x <= 0:
		return Vector4.ZERO
	var l := maxf(0.0, float(sa.position.x))
	var t := maxf(0.0, float(sa.position.y))
	var r := maxf(0.0, float(win.x - sa.end.x))
	var b := maxf(0.0, float(win.y - sa.end.y))
	if l + r > win.x * 0.3 or t + b > win.y * 0.3:
		return Vector4.ZERO
	return Vector4(l, t, r, b)

func _compute_layout() -> void:
	vp = get_viewport().get_visible_rect().size
	lay = GameLayout.compute(vp, _safe_insets(), int(Save.settings["handed"]) == 1)

func _on_resize() -> void:
	if sim == null or not is_inside_tree():
		return
	_on_resize_layout_only()

func _on_resize_layout_only() -> void:
	_compute_layout()
	# new field geometry (orientation change / different aspect): remap the live game state
	var f := lay.field
	if absf(f.w - sim.f.w) > 0.5 or absf(f.h - sim.f.h) > 0.5 or f.landscape != sim.f.landscape:
		sim.set_field(f)
		board.mark_bricks()
		board.trails.clear()
	_apply_layout()
	overlay.set_viewport(vp)
	dim.size = vp
	if overlay.visible:
		overlay.rebuild()

func _apply_layout() -> void:
	board.set_layout(lay.origin, lay.scale)
	var tr := lay.travel_range()
	ctl.set_layout(lay.zone, lay.map_left, lay.map_right, tr.x, tr.y)
	diag.ui_scale = lay.u

# ---- input ---------------------------------------------------------------------------------------------------
func _on_action(_pos: Vector2, _src: StringName) -> void:
	if state == State.PLAY and sim != null:
		sim.launch()

func _input(ev: InputEvent) -> void:
	if demo or not visible:
		return
	if ev is InputEventScreenTouch:
		var pr := lay.pause_rect.grow(14.0 * lay.u)
		if ev.pressed:
			if state == State.PLAY and pr.has_point(ev.position):
				_pause_press = ev.index
			elif state == State.PLAY and not ctl.mapper.zone.has_point(ev.position):
				_free_touch[ev.index] = [Time.get_ticks_msec(), ev.position]
		else:
			if ev.index == _pause_press:
				_pause_press = -1
				if pr.has_point(ev.position) and state == State.PLAY:
					pause()
			elif _free_touch.has(ev.index):
				var d: Array = _free_touch[ev.index]
				_free_touch.erase(ev.index)
				if Time.get_ticks_msec() - int(d[0]) < 260 and (ev.position - d[1]).length() < 30.0 * lay.u and state == State.PLAY:
					sim.launch()

func _notification(what: int) -> void:
	if demo or sim == null:
		return
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if state == State.PLAY and visible:
			pause()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if visible:
			if state == State.PLAY:
				pause()
			elif state == State.PAUSED:
				resume()

func pause() -> void:
	if state != State.PLAY or sim.phase == BreakerSim.Phase.COMPLETE or sim.phase == BreakerSim.Phase.FAILED:
		return
	state = State.PAUSED
	ctl.mapper.cancel_all()
	_save_run()
	AudioHub.duck(true)
	_show_overlay("pause")

func resume() -> void:
	state = State.PLAY
	overlay.visible = false
	overlay.active = false
	dim.visible = false
	AudioHub.duck(false)
	ctl.mapper.cancel_all()

func _save_run() -> void:
	if sim.phase == BreakerSim.Phase.READY or sim.phase == BreakerSim.Phase.PLAYING:
		Save.set_run(sim.to_dict())

func _show_overlay(mode: String) -> void:
	overlay.mode = mode
	overlay.ctx = {
		"score": sim.score, "stars": sim.stars, "best": new_best, "level": level_index,
		"has_next": level_index < LevelGen.LEVEL_COUNT - 1, "boss": sim.def.is_boss(),
		"title": sim.def.title, "combo": sim.best_combo, "label": sim.def.label(),
	}
	overlay.accent = board.theme["a1"]
	overlay.visible = true
	overlay.active = true
	overlay.anim_t = 0.0
	overlay.set_viewport(vp)
	dim.size = vp
	dim.visible = true

func _on_overlay(action: String, arg: int) -> void:
	match action:
		"resume":
			resume()
		"restart", "retry":
			start_level(level_index)
		"next":
			start_level(level_index + 1)
			go.emit("started", level_index)
		"menu":
			Save.clear_run() if state != State.PAUSED else _save_run()
			AudioHub.duck(false)
			go.emit("title", 0)

# ---- frame -----------------------------------------------------------------------------------------------------
func _process(delta: float) -> void:
	if sim == null:
		return
	clock += delta
	var dt := minf(delta, 1.0 / 20.0)
	if demo:
		_process_demo(dt)
		return
	if state == State.PLAY:
		var sdt := dt * time_scale
		var phase_before := sim.phase
		sim.step(sdt, ctl.paddle_x())
		_handle_events(sim.drain_events())
		board.tick(sdt)
		banner_t += dt
		shown_score = move_toward(shown_score, float(sim.score), maxf(60.0, absf(sim.score - shown_score) * 8.0 * dt))
		snap_timer += dt
		if snap_timer > 8.0 and sim.phase == BreakerSim.Phase.PLAYING:
			snap_timer = 0.0
			_save_run()
		if sim.phase == BreakerSim.Phase.COMPLETE:
			time_scale = lerpf(time_scale, 0.45, 0.1)
			end_timer += dt
			if end_timer > 1.3 and not result_recorded:
				_finish(true)
		elif sim.phase == BreakerSim.Phase.FAILED:
			end_timer += dt
			if end_timer > 0.9 and not result_recorded:
				_finish(false)
	hud.queue_redraw()
	if diag.visible:
		diag.queue_redraw()

func _process_demo(dt: float) -> void:
	var tgt := bot.decide(dt)
	sim.step(dt, tgt)
	for e in sim.drain_events():
		_demo_event(e)
	board.tick(dt)
	demo_timer += dt
	if sim.phase == BreakerSim.Phase.COMPLETE or sim.phase == BreakerSim.Phase.FAILED or demo_timer > 70.0:
		end_timer += dt
		if end_timer > 1.5 or demo_timer > 70.0:
			demo_timer = 0.0
			var nxt := randi_range(0, 99)
			start_level(nxt, false, true)
			if bg_ref:
				bg_ref.set_sector(nxt / 10)
			go.emit("demo_level", nxt)

func _demo_event(e: Dictionary) -> void:
	var cols: Array = board.theme["bricks"]
	match e["t"]:
		&"brick_break":
			board.fx.brick_break(e["pos"], cols[e["color"]], e["kind"], Vector2(60, 28))
			board.mark_bricks()
		&"brick_hit", &"hit_hard":
			board.mark_bricks()
		&"explosion":
			board.fx.explosion(e["pos"], e["radius"])

func _finish(won: bool) -> void:
	result_recorded = true
	new_best = false
	if won:
		new_best = Save.store.record_result(level_index, sim.score, sim.stars)
		Save.store.data["progress"]["unlocked"] = maxi(int(Save.progress["unlocked"]), mini(level_index + 2, LevelGen.LEVEL_COUNT))
		AudioHub.play("complete")
	else:
		AudioHub.play("fail")
	Save.clear_run()
	Save.flush()
	state = State.COMPLETE if won else State.FAILED
	AudioHub.duck(true)
	_show_overlay("complete" if won else "failed")

# ---- event -> fx / audio / haptics ---------------------------------------------------------------------------
const PU_NAMES := ["WIDE", "NARROW", "MULTIBALL", "LASER", "MAGNET", "FIREBALL", "SLOW", "SHIELD", "EXTRA BALL", "FAST"]
const PU_COLORS := [Color("5df29a"), Color("ff5560"), Color("c07bff"), Color("ff7a45"), Color("52b6ff"), Color("ffb23c"), Color("5ff0ff"), Color("5ff0c8"), Color("ff7bb8"), Color("ff4040")]

func _handle_events(evs: Array) -> void:
	var fx := board.fx
	var cols: Array = board.theme["bricks"]
	var cell := Vector2(sim.f.cell_w, sim.f.cell_h)
	for e in evs:
		match e["t"]:
			&"launch":
				AudioHub.play("launch")
				ctl.haptic(10, 0.3)
			&"wall":
				AudioHub.play("wall", 1.0, -9.0)
			&"paddle":
				AudioHub.play("paddle")
				board.pulse = 1.0
				ctl.haptic(12, 0.35)
				fx.burst(e["pos"], board.theme["a1"], 6, 160.0, 12.0, 0.3, 200.0)
			&"brick_hit":
				AudioHub.play_brick(e["kind"], e["color"], sim.combo, false)
				fx.burst(e["pos"], cols[e["color"]], 3, 140.0, 9.0, 0.3, 200.0)
				board.mark_bricks()
				ctl.haptic(5, 0.2)
			&"hit_hard":
				AudioHub.play("hard", 1.0, -3.0)
				board.mark_bricks()
				fx.burst(e["pos"], Color(0.8, 0.7, 1.0), 3, 120.0, 8.0, 0.25)
			&"brick_break":
				if not e.get("silent", false):
					AudioHub.play_brick(e["kind"], e["color"], e["combo"], true)
					ctl.haptic(7, 0.3)
					if e["score"] > 0:
						fx.popup(e["pos"] + Vector2(0, -6), "+%d" % e["score"], Color(1, 1, 1), 17.0, 0.7)
				fx.brick_break(e["pos"], cols[e["color"]], e["kind"], cell)
				board.mark_bricks()
			&"explosion":
				fx.explosion(e["pos"], e["radius"])
				AudioHub.play("explode")
				ctl.haptic(28, 0.7)
			&"combo":
				AudioHub.play("combo", 1.0 + 0.02 * minf(e["combo"], 40.0))
				fx.popup(e["pos"] + Vector2(0, -26), "COMBO %d" % e["combo"], board.theme["a2"], 24.0, 1.0)
			&"pickup":
				var k: int = e["kind"]
				AudioHub.play("pickup" if e["good"] else "bad")
				if k == BreakerSim.Pu.LIFE:
					AudioHub.play("life")
				fx.ring(e["pos"], 70.0, PU_COLORS[k], 0.5)
				fx.burst(e["pos"], PU_COLORS[k], 14, 300.0, 12.0, 0.5)
				fx.popup(e["pos"] + Vector2(0, -34), PU_NAMES[k], PU_COLORS[k], 26.0, 1.1)
				ctl.haptic(18, 0.5)
			&"multiball":
				AudioHub.play("multi")
				fx.ring(e["pos"], 110.0, Color("c07bff"), 0.5)
			&"laser":
				AudioHub.play("laser", 1.0, -9.0)
			&"magnet":
				AudioHub.play("magnet")
				fx.ring(e["pos"], 50.0, Color("52b6ff"), 0.35)
			&"shield":
				AudioHub.play("shield")
				fx.ring(e["pos"], 90.0, Color("5ff0c8"), 0.4)
				fx.burst(e["pos"], Color("5ff0c8"), 14, 260.0, 10.0, 0.4)
			&"ball_lost":
				fx.burst(e["pos"] - Vector2(0, 12), Color(1.0, 0.35, 0.35), 18, 300.0, 14.0, 0.6, -200.0)
			&"life_lost":
				AudioHub.play("lost")
				fx.add_shake(0.55)
				fx.flash = 1.0
				fx.flash_color = Color(1.0, 0.2, 0.2)
				ctl.haptic(55, 0.9)
				banner_t = 0.0
			&"paddle_hurt":
				AudioHub.play("hurt")
				fx.add_shake(0.5)
				fx.burst(e["pos"], Color(1.0, 0.4, 0.3), 16, 300.0, 14.0, 0.5)
				ctl.haptic(45, 0.9)
			&"boss_fire":
				AudioHub.play("boss_fire", 1.0, -8.0)
			&"boss_hit":
				AudioHub.play("boss_hit")
				fx.add_shake(0.3)
				fx.burst(e["pos"], Color(1.0, 0.85, 0.5), 10, 380.0, 12.0, 0.4)
				fx.popup(e["pos"] + Vector2(0, -30), "+%d" % e["score"], Color(1, 0.9, 0.6), 22.0, 0.8)
				ctl.haptic(20, 0.6)
			&"boss_phase":
				AudioHub.play("phase")
				fx.ring(e["pos"], sim.boss_r * 3.0, Color(1.0, 0.4, 0.3), 0.8)
				fx.popup(e["pos"] + Vector2(0, sim.boss_r + 40.0), "ENRAGED", Color(1.0, 0.45, 0.35), 34.0, 1.4)
				fx.add_shake(0.5)
			&"bullet_pop":
				fx.burst(e["pos"], Color(1.0, 0.6, 0.3), 6, 200.0, 9.0, 0.3)
			&"boss_dead":
				AudioHub.play("boss_dead")
				fx.add_shake(1.0)
				fx.flash = 1.0
				fx.flash_color = Color.WHITE
				for i in 5:
					fx.explosion(e["pos"] + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * sim.boss_r, sim.boss_r * 0.7)
				ctl.haptic(120, 1.0)
			&"level_complete":
				fx.flash = 0.8
				fx.flash_color = board.theme["a1"]
				fx.popup(Vector2(sim.f.w * 0.5, sim.f.h * 0.45), "CLEARED", Color.WHITE, 46.0, 1.6)

# ---- HUD ------------------------------------------------------------------------------------------------------------
class HudLayer:
	extends Node2D
	var g: GameScreen
	func _init(p: GameScreen) -> void:
		g = p
	func _draw() -> void:
		if g.sim == null or g.lay == null:
			return
		g._draw_hud(self)

func _draw_hud(ci: Node2D) -> void:
	var L := lay
	var u := L.u
	var th := board.theme
	var a1: Color = th["a1"]
	var white := Color(1, 1, 1, 0.95)
	# control region: a calm pad that never overlaps the playfield
	var z := L.zone
	var pad := Rect2(z.position.x + 10.0 * u, z.position.y + 4.0 * u, z.size.x - 20.0 * u, z.size.y - 14.0 * u - L.safe.w)
	if pad.size.y > 20.0:
		ci.draw_rect(Rect2(pad.position.x, pad.position.y, pad.size.x, 2.0), Color(a1.r, a1.g, a1.b, 0.35))
		var eng := ctl.mapper.is_engaged()
		for i in 24:
			var k := float(i) / 23.0
			ci.draw_rect(Rect2(pad.position.x + pad.size.x * k - 1.0, pad.position.y + 2.0, 2.0, pad.size.y * 0.22 * (1.0 - absf(k - 0.5) * 1.2)), Color(a1.r, a1.g, a1.b, 0.05 if not eng else 0.09))
		if not eng and hint_plays <= 4:
			var al := 0.35 + 0.15 * sin(clock * 3.0)
			StrokeFont.draw(ci, "< DRAG HERE >", Vector2(pad.get_center().x, pad.position.y + pad.size.y * 0.35), 26.0 * u, Color(1, 1, 1, al), 1, 0.0, 0.0, 1.2)
		if eng:
			var fp := ctl.mapper.finger_pos
			Gfx.draw_glow(ci, fp, 70.0 * u, Color(a1.r, a1.g, a1.b, 0.35))
			ci.draw_circle(fp, 20.0 * u, Color(1, 1, 1, 0.16))
			ci.draw_arc(fp, 20.0 * u, 0, TAU, 28, Color(1, 1, 1, 0.6), 2.5, true)
	# ready hint
	if sim.phase == BreakerSim.Phase.READY and sim.has_stuck_ball() and state == State.PLAY:
		var al2 := 0.55 + 0.45 * sin(clock * 5.0)
		var hp := L.field_to_screen(Vector2(sim.f.w * 0.5, sim.f.paddle_y - 100.0))
		StrokeFont.draw_glow(ci, "TAP TO LAUNCH", hp + Vector2(0, -20.0 * u), 26.0 * u, Color(1, 1, 1, al2), 1, 0.0, 1.2)
	# level banner
	if banner_t < 2.4 and sim.time < 3.0:
		var a := clampf(minf(banner_t * 4.0, (2.4 - banner_t) * 2.0), 0.0, 1.0)
		var c := L.field_to_screen(Vector2(sim.f.w * 0.5, sim.f.h * 0.5))
		StrokeFont.draw_glow(ci, "LEVEL %s" % sim.def.label(), c + Vector2(0, -60.0 * u), 30.0 * u, Color(a1.r, a1.g, a1.b, a), 1, 0.0, 1.4)
		StrokeFont.draw_glow(ci, sim.def.title.to_upper(), c + Vector2(0, -8.0 * u), 52.0 * u, Color(1, 1, 1, a), 1, 0.1, 1.2)
		if sim.def.is_boss():
			StrokeFont.draw(ci, "BOSS", c + Vector2(0, 66.0 * u), 30.0 * u, Color(1.0, 0.45, 0.4, a), 1, 0.0, 0.0, 1.5)
	# pause button
	var pr := L.pause_rect
	ci.draw_rect(pr, Color(0.08, 0.12, 0.22, 0.85))
	ci.draw_rect(pr, Color(a1.r, a1.g, a1.b, 0.7), false, 2.0)
	UiKit.draw_icon(ci, "pause", pr.get_center(), pr.size.x * 0.5, white)
	# score / level / lives
	var mult := sim.combo_multiplier()
	var lives_x: float
	if L.portrait:
		var top := L.hud.position.y
		var sx := pr.end.x + 16.0 * u if pr.position.x < L.vp.x * 0.5 else L.safe.x + 16.0 * u
		StrokeFont.draw(ci, "SCORE", Vector2(sx, top + 14.0 * u), 15.0 * u, Color(1, 1, 1, 0.55), 0, 0.0, 0.0, 1.3)
		StrokeFont.draw(ci, str(int(shown_score)), Vector2(sx, top + 36.0 * u), 36.0 * u, white, 0)
		var rx := L.vp.x - L.safe.z - 16.0 * u if pr.position.x < L.vp.x * 0.5 else pr.position.x - 16.0 * u
		_draw_lives(ci, Vector2(rx, top + 36.0 * u), u, 2)
		if mult > 1:
			StrokeFont.draw_glow(ci, "x%d" % mult, Vector2(L.vp.x * 0.5 + (60.0 * u if pr.position.x < L.vp.x * 0.5 else -60.0 * u), top + 34.0 * u), 36.0 * u, th["a2"], 1, 0.1)
		StrokeFont.draw(ci, "%s  %s" % [sim.def.label(), sim.def.title.to_upper()], Vector2(L.vp.x * 0.5, top + 84.0 * u), 17.0 * u, Color(1, 1, 1, 0.5), 1, 0.0, 0.0, 1.2)
		_draw_chips(ci, Vector2(L.vp.x - L.safe.z - 14.0 * u, top + 76.0 * u), u, true)
		if sim.boss_on:
			_draw_boss_bar(ci, Rect2(L.origin.x, L.origin.y - 14.0 * u, 720.0 * L.scale, 8.0 * u))
	else:
		var panel := L.left_panel if pr.position.x < L.vp.x * 0.5 else L.right_panel
		var other := L.right_panel if panel == L.left_panel else L.left_panel
		var px := panel.position.x + 16.0 * u
		var y := pr.end.y + 22.0 * u
		StrokeFont.draw(ci, "SCORE", Vector2(px, y), 15.0 * u, Color(1, 1, 1, 0.55), 0, 0.0, 0.0, 1.3)
		StrokeFont.draw(ci, str(int(shown_score)), Vector2(px, y + 22.0 * u), 34.0 * u, white, 0)
		StrokeFont.draw(ci, "LEVEL %s" % sim.def.label(), Vector2(px, y + 84.0 * u), 17.0 * u, Color(1, 1, 1, 0.6), 0, 0.0, 0.0, 1.2)
		StrokeFont.draw(ci, sim.def.title.to_upper(), Vector2(px, y + 110.0 * u), 14.0 * u, Color(1, 1, 1, 0.4), 0, 0.0, 0.0, 1.1)
		if mult > 1:
			StrokeFont.draw_glow(ci, "x%d" % mult, Vector2(px, y + 150.0 * u), 44.0 * u, th["a2"], 0, 0.1)
		var ox := other.position.x + 16.0 * u
		_draw_lives_at(ci, Vector2(ox, other.position.y + 70.0 * u), u)
		_draw_chips(ci, Vector2(other.end.x - 10.0 * u, other.position.y + 120.0 * u), u, false)
		if sim.boss_on:
			StrokeFont.draw(ci, "BOSS", Vector2(ox, other.end.y - 70.0 * u), 15.0 * u, Color(1.0, 0.5, 0.45, 0.8), 0, 0.0, 0.0, 1.3)
			_draw_boss_bar(ci, Rect2(ox, other.end.y - 44.0 * u, other.size.x - 32.0 * u, 12.0 * u))

func _draw_lives(ci: Node2D, right_mid: Vector2, u: float, align: int) -> void:
	var r := 11.0 * u
	var a1: Color = board.theme["a1"]
	var n: int = maxi(sim.lives, 0)
	for i in n:
		UiKit.draw_ball_icon(ci, right_mid + Vector2(-(i * 30.0 * u) - r, 0), r, a1.lerp(Color.WHITE, 0.3))

func _draw_lives_at(ci: Node2D, left_mid: Vector2, u: float) -> void:
	var r := 11.0 * u
	var a1: Color = board.theme["a1"]
	StrokeFont.draw(ci, "BALLS", left_mid + Vector2(0, -34.0 * u), 15.0 * u, Color(1, 1, 1, 0.55), 0, 0.0, 0.0, 1.3)
	for i in maxi(sim.lives, 0):
		UiKit.draw_ball_icon(ci, left_mid + Vector2(r + i * 30.0 * u, 0), r, a1.lerp(Color.WHITE, 0.3))

func _draw_chips(ci: Node2D, anchor: Vector2, u: float, row: bool) -> void:
	var chips := sim.active_powerups()
	var x := anchor.x
	var y := anchor.y
	const LET := ["E", "-", "M", "L", "G", "P", "S", "B", "+", "F"]
	for ch in chips:
		var k: int = ch[0]
		var col: Color = PU_COLORS[k]
		var w := 54.0 * u
		var h := 26.0 * u
		var r := Rect2(x - w, y, w, h) if row else Rect2(x - w, y, w, h)
		ci.draw_rect(r, Color(0.05, 0.08, 0.16, 0.8))
		var frac := clampf(float(ch[1]) / float(ch[2]), 0.0, 1.0)
		ci.draw_rect(Rect2(r.position.x, r.end.y - 4.0 * u, r.size.x * frac, 4.0 * u), col)
		StrokeFont.draw(ci, LET[k], Vector2(r.get_center().x, r.position.y + 3.0 * u), 17.0 * u, col, 1)
		if row:
			x -= w + 6.0 * u
		else:
			y += h + 6.0 * u

func _draw_boss_bar(ci: Node2D, r: Rect2) -> void:
	ci.draw_rect(r, Color(0, 0, 0, 0.55))
	var frac := sim.boss_hp / sim.boss_max
	var c := Color(1.0, 0.35 + 0.4 * frac, 0.3)
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x * frac, r.size.y)), c)
	ci.draw_rect(r, Color(1, 1, 1, 0.5), false, 1.5)

# ---- overlay screen --------------------------------------------------------------------------------------------------
class GameOverlay:
	extends UiKit.Screen
	var mode: String = "pause"
	var ctx: Dictionary = {}
	var anim_t: float = 0.0

	func _process(delta: float) -> void:
		anim_t += delta
		super._process(delta)

	func build() -> void:
		var landscape := vp.x > vp.y
		var colw := minf(vp.x * 0.84, 600.0 * u)
		var x0 := (vp.x - colw) * 0.5
		var bh := (92.0 if not landscape else 72.0) * u
		var y := vp.y * (0.50 if not landscape else 0.44)
		match mode:
			"pause":
				button("RESUME", Rect2(x0, y, colw, bh), func(): go.emit("resume", 0), true, "play")
				button("RESTART", Rect2(x0, y + bh + 14.0 * u, colw, bh), func(): go.emit("restart", 0), false, "retry")
				button("MENU", Rect2(x0, y + 2.0 * (bh + 14.0 * u), colw, bh), func(): go.emit("menu", 0), false, "menu")
			"complete":
				var by := vp.y * (0.60 if not landscape else 0.56)
				if ctx.get("has_next", false):
					button("NEXT LEVEL", Rect2(x0, by, colw, bh), func(): go.emit("next", 0), true, "next")
					button("RETRY", Rect2(x0, by + bh + 14.0 * u, colw * 0.485, bh), func(): go.emit("retry", 0), false, "retry")
					button("MENU", Rect2(x0 + colw * 0.515, by + bh + 14.0 * u, colw * 0.485, bh), func(): go.emit("menu", 0), false, "menu")
				else:
					button("RETRY", Rect2(x0, by, colw * 0.485, bh), func(): go.emit("retry", 0), true, "retry")
					button("MENU", Rect2(x0 + colw * 0.515, by, colw * 0.485, bh), func(): go.emit("menu", 0), false, "menu")
			"failed":
				var fy := vp.y * (0.56 if not landscape else 0.52)
				button("TRY AGAIN", Rect2(x0, fy, colw, bh), func(): go.emit("retry", 0), true, "retry")
				button("MENU", Rect2(x0, fy + bh + 14.0 * u, colw, bh), func(): go.emit("menu", 0), false, "menu")

	func draw_extra(ci: Node2D) -> void:
		var landscape := vp.x > vp.y
		var cx := vp.x * 0.5
		match mode:
			"pause":
				StrokeFont.draw_glow(ci, "PAUSED", Vector2(cx, vp.y * (0.26 if not landscape else 0.14)), 70.0 * u, Color.WHITE, 1, 0.1, 1.3)
				StrokeFont.draw(ci, "LEVEL %s  %s" % [ctx.get("label", ""), String(ctx.get("title", "")).to_upper()], Vector2(cx, vp.y * (0.26 if not landscape else 0.14) + 90.0 * u), 20.0 * u, Color(1, 1, 1, 0.6), 1)
			"complete":
				var top := vp.y * (0.14 if not landscape else 0.06)
				StrokeFont.draw_glow(ci, "BOSS DEFEATED" if ctx.get("boss", false) else "LEVEL CLEAR", Vector2(cx, top), 56.0 * u, accent.lerp(Color.WHITE, 0.4), 1, 0.1, 1.2)
				var stars := int(ctx.get("stars", 0))
				for i in 3:
					var appear := clampf((anim_t - 0.3 - i * 0.35) * 4.0, 0.0, 1.0)
					var c := Vector2(cx + (i - 1) * 120.0 * u, top + 150.0 * u - (20.0 * u if i == 1 else 0.0))
					UiKit.draw_star(ci, c, 50.0 * u, Color(1, 1, 1, 0.12))
					if i < stars and appear > 0.0:
						var s := 50.0 * u * (1.0 + 0.5 * (1.0 - appear))
						Gfx.draw_glow(ci, c, s * 2.0, Color(1.0, 0.85, 0.3, 0.4 * appear))
						UiKit.draw_star(ci, c, s, Color(1.0, 0.86, 0.3, appear))
				var sc := int(float(ctx.get("score", 0)) * clampf(anim_t / 1.0, 0.0, 1.0))
				StrokeFont.draw(ci, "SCORE", Vector2(cx, top + 250.0 * u), 18.0 * u, Color(1, 1, 1, 0.55), 1, 0.0, 0.0, 1.4)
				StrokeFont.draw_glow(ci, str(sc), Vector2(cx, top + 276.0 * u), 54.0 * u, Color.WHITE, 1)
				if ctx.get("best", false) and anim_t > 1.0:
					StrokeFont.draw_glow(ci, "NEW BEST", Vector2(cx, top + 346.0 * u), 26.0 * u, Color(1.0, 0.85, 0.3, 0.6 + 0.4 * sin(anim_t * 6.0)), 1, 0.0, 1.4)
				StrokeFont.draw(ci, "BEST COMBO %d" % int(ctx.get("combo", 0)), Vector2(cx, top + 386.0 * u), 17.0 * u, Color(1, 1, 1, 0.5), 1)
			"failed":
				var t2 := vp.y * (0.26 if not landscape else 0.14)
				StrokeFont.draw_glow(ci, "GAME OVER", Vector2(cx, t2), 64.0 * u, Color(1.0, 0.45, 0.4), 1, 0.1, 1.3)
				StrokeFont.draw(ci, "SCORE %d" % int(ctx.get("score", 0)), Vector2(cx, t2 + 100.0 * u), 28.0 * u, Color.WHITE, 1)
				StrokeFont.draw(ci, "LEVEL %s  %s" % [ctx.get("label", ""), String(ctx.get("title", "")).to_upper()], Vector2(cx, t2 + 150.0 * u), 18.0 * u, Color(1, 1, 1, 0.55), 1)
