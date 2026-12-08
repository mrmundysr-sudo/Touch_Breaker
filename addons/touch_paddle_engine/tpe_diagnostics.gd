class_name TPEDiagnostics
extends Node2D
## Optional diagnostic overlay for the Touch Paddle Engine: touch position, paddle
## position, FPS, tracking error and estimated *software* input latency
## (event receipt -> frame submitted; excludes touch-panel and display latency).

var controller: TouchPaddleController
## Optional: Callable(canvas: CanvasItem, text: String, pos: Vector2, size: int, color: Color)
var text_fn: Callable = Callable()
## Converts game units to screen px for the paddle marker; default is the mapper's own mapping.
var ui_scale: float = 1.0

func _process(_d: float) -> void:
	if visible:
		queue_redraw()

func _txt(text: String, pos: Vector2, size: int, col: Color) -> void:
	if text_fn.is_valid():
		text_fn.call(self, text, pos, size, col)
	else:
		draw_string(ThemeDB.fallback_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

func _draw() -> void:
	if controller == null:
		return
	var m := controller.mapper
	var s := ui_scale
	var vp := get_viewport_rect().size
	# Control zone + mapping extents
	draw_rect(m.zone, Color(0.2, 0.9, 1.0, 0.07), true)
	draw_rect(m.zone, Color(0.2, 0.9, 1.0, 0.35), false, 1.5)
	var ytop := m.zone.position.y
	draw_line(Vector2(m.map_left, ytop), Vector2(m.map_left, ytop + 40), Color(1, 1, 0, 0.6), 2)
	draw_line(Vector2(m.map_right, ytop), Vector2(m.map_right, ytop + 40), Color(1, 1, 0, 0.6), 2)
	if m.is_engaged():
		var fp := m.finger_pos
		draw_circle(fp, 26.0 * s, Color(1, 1, 1, 0.15))
		draw_arc(fp, 26.0 * s, 0, TAU, 28, Color(1, 1, 1, 0.8), 2.0)
		var px := lerpf(m.map_left, m.map_right, (m.paddle_x - m.travel_min) / (m.travel_max - m.travel_min))
		draw_line(Vector2(fp.x, ytop), Vector2(px, ytop - 28 * s), Color(1, 0.4, 0.3, 0.9), 2.0)
		draw_circle(Vector2(px, ytop - 28 * s), 5.0 * s, Color(1, 0.4, 0.3))
	var lines: Array[String] = [
		"TPE  mode=%s  sens=%.2f  smooth=%dms" % [m.mode_name(), m.sensitivity, int(m.smoothing_ms)],
		"touch  %s" % (("(%.0f, %.0f)" % [m.finger_pos.x, m.finger_pos.y]) if m.is_engaged() else "-"),
		"paddle %.1f  [%.0f..%.0f]  fingers=%d" % [m.paddle_x, m.travel_min, m.travel_max, m.active_fingers()],
		"fps %.0f   frame %.1f ms" % [controller.fps_avg, 1000.0 / maxf(controller.fps_avg, 1.0)],
		"error  offset=%.1f  lag=%.1f" % [m.tracking_error(), m.target_x - m.paddle_x],
		"latency(sw) avg %.2f ms  max %.2f ms" % [controller.latency_avg_ms, controller.latency_max_ms],
	]
	var y := 24.0 + maxf(get_viewport_rect().position.y, 0.0)
	var sz := int(16 * maxf(s, 1.0))
	draw_rect(Rect2(8, 8, minf(vp.x - 16, 400 * maxf(s, 1.0)), lines.size() * (sz + 6) + 14), Color(0, 0, 0, 0.55), true)
	for l in lines:
		_txt(l, Vector2(16, y + sz * 0.5), sz, Color(0.8, 1.0, 0.9))
		y += sz + 6
