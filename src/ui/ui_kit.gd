class_name UiKit
extends RefCounted
## Tiny immediate-style UI toolkit built on touch events, the stroke font and the glass panel shader.

const BG_DARK := Color(0.05, 0.08, 0.16)

class W:
	extends RefCounted
	var kind: String = "button"       # button | toggle | slider | segment | tile | label | spacer
	var rect: Rect2 = Rect2()
	var label: String = ""
	var sub: String = ""
	var value: float = 0.0
	var vmin: float = 0.0
	var vmax: float = 1.0
	var options: Array = []
	var enabled: bool = true
	var primary: bool = false
	var pressed: bool = false
	var tint: Color = Color(0.1, 0.16, 0.3)
	var data: Variant = null
	var on_press: Callable = Callable()
	var on_change: Callable = Callable()
	var fmt: Callable = Callable()
	var text_size: float = 0.0
	var align: int = 1
	var color: Color = Color.WHITE
	var icon: String = ""

	func contains(p: Vector2) -> bool:
		return rect.has_point(p)

static func draw_star(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var rr := r if i % 2 == 0 else r * 0.45
		var a := -PI / 2.0 + TAU * i / 10.0
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	ci.draw_colored_polygon(pts, col)

static func draw_lock(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	ci.draw_rect(Rect2(c.x - s * 0.5, c.y - s * 0.05, s, s * 0.7), col)
	ci.draw_arc(Vector2(c.x, c.y - s * 0.05), s * 0.32, PI, TAU, 14, col, maxf(2.0, s * 0.14), true)

static func draw_ball_icon(ci: CanvasItem, c: Vector2, r: float, col: Color, filled: bool = true) -> void:
	if filled:
		Gfx.draw_glow(ci, c, r * 2.2, Color(col.r, col.g, col.b, 0.35))
		ci.draw_circle(c, r, col)
		ci.draw_circle(c + Vector2(-r * 0.3, -r * 0.3), r * 0.38, Color(1, 1, 1, 0.9))
	else:
		ci.draw_arc(c, r, 0, TAU, 20, Color(col.r, col.g, col.b, 0.35), 2.0, true)

static func draw_icon(ci: CanvasItem, name: String, c: Vector2, s: float, col: Color) -> void:
	match name:
		"pause":
			ci.draw_rect(Rect2(c.x - s * 0.34, c.y - s * 0.4, s * 0.24, s * 0.8), col)
			ci.draw_rect(Rect2(c.x + s * 0.10, c.y - s * 0.4, s * 0.24, s * 0.8), col)
		"play":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.3, -s * 0.42), c + Vector2(s * 0.42, 0), c + Vector2(-s * 0.3, s * 0.42)]), col)
		"back":
			ci.draw_polyline(PackedVector2Array([c + Vector2(s * 0.22, -s * 0.4), c + Vector2(-s * 0.26, 0), c + Vector2(s * 0.22, s * 0.4)]), col, maxf(3.0, s * 0.14), true)
		"retry":
			ci.draw_arc(c, s * 0.34, -PI * 0.2, PI * 1.5, 22, col, maxf(3.0, s * 0.14), true)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(s * 0.12, -s * 0.52), c + Vector2(s * 0.5, -s * 0.18), c + Vector2(s * 0.04, -s * 0.12)]), col)
		"menu":
			for i in 3:
				ci.draw_rect(Rect2(c.x - s * 0.4, c.y - s * 0.34 + i * s * 0.3, s * 0.8, s * 0.14), col)
		"next":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.36, -s * 0.4), c + Vector2(s * 0.06, 0), c + Vector2(-s * 0.36, s * 0.4)]), col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(s * 0.0, -s * 0.4), c + Vector2(s * 0.42, 0), c + Vector2(s * 0.0, s * 0.4)]), col)

## Base class for menu-style screens: widgets, touch routing, scrolling and drawing.
class Screen:
	extends Node2D
	signal go(action: String, arg: int)
	var widgets: Array = []
	var accent: Color = Color(0.3, 0.9, 1.0)
	var vp: Vector2 = Vector2(1080, 1920)
	var u: float = 1.5
	var view: Rect2 = Rect2(0, 0, 1080, 1920)       # scrolling viewport (screen px)
	var scroll: float = 0.0
	var content_h: float = 0.0
	var active: bool = true
	var clock: float = 0.0
	var _clip: Control
	var _panels: Node2D
	var _texts: Node2D
	var _fpanels: Node2D
	var _ftexts: Node2D
	var _cap: W = null
	var _cap_id: int = -1
	var _down_pos: Vector2 = Vector2.ZERO
	var _scrolling: bool = false
	var _scroll_start: float = 0.0
	var _vel: float = 0.0

	func _init() -> void:
		_clip = Control.new()
		_clip.clip_contents = true
		_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_clip)
		_panels = UiLayer.new(self, true)
		_texts = UiLayer.new(self, false)
		_clip.add_child(_panels)
		_clip.add_child(_texts)
		_fpanels = UiLayer.new(self, true, true)
		_ftexts = UiLayer.new(self, false, true)
		add_child(_fpanels)
		add_child(_ftexts)

	func set_viewport(p_vp: Vector2, p_view: Rect2 = Rect2()) -> void:
		vp = p_vp
		u = minf(vp.x, vp.y) / 720.0
		view = p_view if p_view.size.x > 0.0 else Rect2(Vector2.ZERO, vp)
		_clip.position = view.position
		_clip.size = view.size
		_panels.position = -view.position
		_texts.position = -view.position
		rebuild()

	func rebuild() -> void:
		widgets.clear()
		build()
		queue_redraw_all()

	func build() -> void:
		pass

	func add(w: W) -> W:
		widgets.append(w)
		return w

	func button(label: String, rect: Rect2, cb: Callable, primary: bool = false, icon: String = "") -> W:
		var w := W.new()
		w.kind = "button"
		w.label = label
		w.rect = rect
		w.on_press = cb
		w.primary = primary
		w.icon = icon
		return add(w)

	func queue_redraw_all() -> void:
		_panels.queue_redraw()
		_texts.queue_redraw()
		_fpanels.queue_redraw()
		_ftexts.queue_redraw()

	func max_scroll() -> float:
		return maxf(0.0, content_h - view.size.y)

	func _process(delta: float) -> void:
		clock += delta
		if not active:
			return
		if not _scrolling and absf(_vel) > 1.0:
			scroll = clampf(scroll - _vel * delta, 0.0, max_scroll())
			_vel *= pow(0.02, delta)
		queue_redraw_all()

	func widget_screen_rect(w: W) -> Rect2:
		var r := w.rect
		if w.data is String and w.data == "fixed":
			return r
		return Rect2(r.position - Vector2(0, scroll), r.size)

	func _hit(p: Vector2) -> W:
		for i in range(widgets.size() - 1, -1, -1):
			var w: W = widgets[i]
			if w.kind == "label" or w.kind == "spacer" or not w.enabled:
				continue
			if not _is_fixed(w) and not view.has_point(p):
				continue
			if widget_screen_rect(w).grow(4.0 * u).has_point(p):
				return w
		return null

	func _input(ev: InputEvent) -> void:
		if not active or not visible:
			return
		if ev is InputEventScreenTouch:
			if ev.pressed:
				if _cap != null:
					return
				var w := _hit(ev.position)
				_down_pos = ev.position
				_scrolling = false
				_vel = 0.0
				_scroll_start = scroll
				_cap_id = ev.index
				_cap = w
				if w != null:
					w.pressed = true
					if w.kind == "slider":
						_slider_set(w, ev.position.x)
					elif w.kind == "segment":
						_segment_pick(w, ev.position.x)
			elif ev.index == _cap_id:
				var w := _cap
				_cap = null
				_cap_id = -1
				if w != null:
					w.pressed = false
					if (w.kind == "button" or w.kind == "tile") and widget_screen_rect(w).grow(10.0 * u).has_point(ev.position) and not _scrolling:
						AudioHub.play("click")
						if w.on_press.is_valid():
							w.on_press.call()
					elif w.kind == "toggle" and not _scrolling and widget_screen_rect(w).has_point(ev.position):
						w.value = 0.0 if w.value > 0.5 else 1.0
						AudioHub.play("click")
						if w.on_change.is_valid():
							w.on_change.call(w.value > 0.5)
				_scrolling = false
		elif ev is InputEventScreenDrag and ev.index == _cap_id:
			var d: Vector2 = ev.position - _down_pos
			if _cap != null and _cap.kind == "slider":
				_slider_set(_cap, ev.position.x)
				return
			if _cap != null and _cap.kind == "segment":
				return
			if max_scroll() > 0.0 and (absf(d.y) > 14.0 * u or _scrolling):
				_scrolling = true
				if _cap != null:
					_cap.pressed = false
				scroll = clampf(_scroll_start - d.y, 0.0, max_scroll())
				_vel = ev.velocity.y

	func _slider_set(w: W, x: float) -> void:
		var tr := slider_track(w)
		var t := clampf((x - tr.position.x) / tr.size.x, 0.0, 1.0)
		var v := lerpf(w.vmin, w.vmax, t)
		if absf(v - w.value) > 0.0001:
			w.value = v
			if w.on_change.is_valid():
				w.on_change.call(v)

	func slider_track(w: W) -> Rect2:
		return Rect2(w.rect.position.x + w.rect.size.x * 0.06, w.rect.end.y - w.rect.size.y * 0.3, w.rect.size.x * 0.88, 4.0)

	func segment_rects(w: W) -> Array:
		var out: Array = []
		var n := w.options.size()
		var inner := Rect2(w.rect.position.x + w.rect.size.x * 0.04, w.rect.end.y - w.rect.size.y * 0.56, w.rect.size.x * 0.92, w.rect.size.y * 0.46)
		for i in n:
			out.append(Rect2(inner.position.x + inner.size.x * i / n, inner.position.y, inner.size.x / n, inner.size.y))
		return out

	func _segment_pick(w: W, x: float) -> void:
		var rs := segment_rects(w)
		for i in rs.size():
			if x >= rs[i].position.x and x <= rs[i].end.x:
				if int(w.value) != i:
					w.value = i
					AudioHub.play("click")
					if w.on_change.is_valid():
						w.on_change.call(i)
				return

	# ---- drawing --------------------------------------------------------------------------------------
	func _is_fixed(w: W) -> bool:
		return w.data is String and w.data == "fixed"

	func draw_layer(ci: Node2D, panels: bool, fixed: bool = false) -> void:
		for w: W in widgets:
			if _is_fixed(w) != fixed:
				continue
			var r := widget_screen_rect(w)
			if not fixed and (r.end.y < view.position.y - 10.0 or r.position.y > view.end.y + 10.0):
				continue
			if panels:
				_draw_panel(ci, w, r)
			else:
				_draw_text(ci, w, r)
		if not panels and fixed:
			draw_extra(ci)

	func draw_extra(ci: Node2D) -> void:
		pass

	func _panel(ci: Node2D, r: Rect2, tint: Color, a: float = 0.85) -> void:
		ci.draw_rect(r, Color(tint.r, tint.g, tint.b, a))

	func _draw_panel(ci: Node2D, w: W, r: Rect2) -> void:
		match w.kind:
			"button":
				var t := w.tint
				if w.primary:
					t = accent.darkened(0.55)
				if w.pressed:
					t = t.lightened(0.25)
					r = r.grow(-2.0 * u)
				if not w.enabled:
					t = t.darkened(0.4)
				_panel(ci, r, t, 0.92)
			"toggle", "slider", "segment":
				_panel(ci, r, Color(0.07, 0.1, 0.19), 0.7)
			"tile":
				var t2 := w.tint
				if w.pressed:
					t2 = t2.lightened(0.25)
				_panel(ci, r, t2, 0.9)

	func _draw_text(ci: Node2D, w: W, r: Rect2) -> void:
		var col := w.color
		match w.kind:
			"label":
				var h := w.text_size if w.text_size > 0.0 else 22.0 * u
				var x := r.position.x if w.align == 0 else (r.get_center().x if w.align == 1 else r.end.x)
				StrokeFont.draw(ci, w.label, Vector2(x, r.position.y), h, col, w.align)
			"button":
				var h2 := w.text_size if w.text_size > 0.0 else minf(r.size.y * 0.34, 30.0 * u)
				var c := col if w.enabled else Color(1, 1, 1, 0.4)
				if w.pressed:
					r = r.grow(-2.0 * u)
				var tw := StrokeFont.measure(w.label, h2)
				var iconw := h2 * 1.1 if w.icon != "" else 0.0
				var total := tw + iconw + (h2 * 0.5 if w.icon != "" and w.label != "" else 0.0)
				var cx := r.get_center().x - total * 0.5
				if w.icon != "":
					UiKit.draw_icon(ci, w.icon, Vector2(cx + iconw * 0.5, r.get_center().y), h2 * 1.1, c)
					cx += iconw + (h2 * 0.5 if w.label != "" else 0.0)
				if w.label != "":
					StrokeFont.draw(ci, w.label, Vector2(cx, r.get_center().y - h2 * (0.95 if w.sub != "" else 0.5)), h2, c, 0)
				if w.sub != "":
					StrokeFont.draw(ci, w.sub, Vector2(r.get_center().x, r.end.y - h2 * 1.05), h2 * 0.5, Color(1, 1, 1, 0.6), 1)
			"toggle":
				var h3 := minf(r.size.y * 0.32, 24.0 * u)
				StrokeFont.draw(ci, w.label, Vector2(r.position.x + r.size.x * 0.05, r.get_center().y - h3 * 0.5), h3, Color(0.92, 0.96, 1.0), 0)
				var sw := Rect2(r.end.x - r.size.x * 0.05 - h3 * 2.5, r.get_center().y - h3 * 0.62, h3 * 2.5, h3 * 1.24)
				var on := w.value > 0.5
				ci.draw_rect(sw, Color(0.02, 0.04, 0.09, 0.9))
				ci.draw_rect(sw.grow(-2.0), accent.darkened(0.2) if on else Color(0.18, 0.22, 0.32))
				var kx := sw.end.x - h3 * 0.62 if on else sw.position.x + h3 * 0.62
				ci.draw_circle(Vector2(kx, sw.get_center().y), h3 * 0.46, Color.WHITE)
			"slider":
				var h4 := minf(r.size.y * 0.3, 22.0 * u)
				StrokeFont.draw(ci, w.label, Vector2(r.position.x + r.size.x * 0.05, r.position.y + r.size.y * 0.14), h4, Color(0.92, 0.96, 1.0), 0)
				var vtxt: String = w.fmt.call(w.value) if w.fmt.is_valid() else "%.2f" % w.value
				StrokeFont.draw(ci, vtxt, Vector2(r.end.x - r.size.x * 0.05, r.position.y + r.size.y * 0.14), h4, accent, 2)
				var tr := Rect2(r.position.x + r.size.x * 0.06, r.end.y - r.size.y * 0.3, r.size.x * 0.88, 4.0)
				var t := (w.value - w.vmin) / (w.vmax - w.vmin)
				ci.draw_line(tr.position, tr.position + Vector2(tr.size.x, 0), Color(1, 1, 1, 0.18), 6.0, true)
				ci.draw_line(tr.position, tr.position + Vector2(tr.size.x * t, 0), accent, 6.0, true)
				var kp := tr.position + Vector2(tr.size.x * t, 0)
				Gfx.draw_glow(ci, kp, 22.0 * u, Color(accent.r, accent.g, accent.b, 0.4))
				ci.draw_circle(kp, 11.0 * u, Color.WHITE)
				ci.draw_circle(kp, 7.0 * u, accent)
			"segment":
				var h5 := minf(r.size.y * 0.24, 20.0 * u)
				StrokeFont.draw(ci, w.label, Vector2(r.position.x + r.size.x * 0.05, r.position.y + r.size.y * 0.1), h5, Color(0.92, 0.96, 1.0), 0)
				var rs := segment_rects(w)
				for i in rs.size():
					var sr: Rect2 = rs[i]
					var sel := int(w.value) == i
					ci.draw_rect(sr.grow(-2.0), accent.darkened(0.25) if sel else Color(0.14, 0.18, 0.28))
					var hh := minf(sr.size.y * 0.5, 18.0 * u)
					StrokeFont.draw(ci, str(w.options[i]), Vector2(sr.get_center().x, sr.get_center().y - hh * 0.5), hh, Color.WHITE if sel else Color(1, 1, 1, 0.6), 1)
			"tile":
				_draw_tile(ci, w, r)

	func _draw_tile(ci: Node2D, w: W, r: Rect2) -> void:
		var d: Dictionary = w.data if w.data is Dictionary else {}
		var locked := bool(d.get("locked", false))
		var stars := int(d.get("stars", 0))
		var boss := bool(d.get("boss", false))
		var col := Color(1, 1, 1, 0.35) if locked else Color.WHITE
		var h := r.size.y * 0.36
		StrokeFont.draw(ci, str(d.get("num", "")), Vector2(r.get_center().x, r.position.y + r.size.y * 0.16), h, col, 1)
		if locked:
			UiKit.draw_lock(ci, Vector2(r.get_center().x, r.end.y - r.size.y * 0.3), r.size.y * 0.26, Color(1, 1, 1, 0.35))
		elif boss and stars == 0:
			StrokeFont.draw(ci, "BOSS", Vector2(r.get_center().x, r.end.y - r.size.y * 0.34), r.size.y * 0.18, Color(1.0, 0.45, 0.4), 1)
		else:
			for i in 3:
				UiKit.draw_star(ci, Vector2(r.get_center().x + (i - 1) * r.size.x * 0.27, r.end.y - r.size.y * 0.26), r.size.y * 0.13, Color(1.0, 0.85, 0.3) if i < stars else Color(1, 1, 1, 0.15))

class UiLayer:
	extends Node2D
	var screen: Screen
	var panels: bool
	var fixed: bool
	func _init(s: Screen, p: bool, f: bool = false) -> void:
		screen = s
		panels = p
		fixed = f
		if p:
			material = Gfx.new_panel_material(16.0, Color(0.3, 0.9, 1.0), 0.45)
	func _draw() -> void:
		if panels:
			(material as ShaderMaterial).set_shader_parameter("glow", screen.accent)
		screen.draw_layer(self, panels, fixed)
