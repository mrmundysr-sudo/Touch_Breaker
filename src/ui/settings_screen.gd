class_name SettingsScreen
extends UiKit.Screen
## Settings: control mode (with the engine's evaluation notes), sensitivity, audio, quality...

signal changed

func build() -> void:
	var head := 110.0 * u
	view = Rect2(0, head, vp.x, vp.y - head)
	_clip.position = view.position
	_clip.size = view.size
	_panels.position = -view.position
	_texts.position = -view.position
	var colw := minf(vp.x * 0.94, 820.0 * u)
	var x0 := (vp.x - colw) * 0.5
	var rh := 92.0 * u
	var rh2 := 112.0 * u
	var gap := 10.0 * u
	var y := head + 8.0 * u
	var s: Dictionary = Save.settings
	_section("TOUCH CONTROLS", x0, y, colw)
	y += 44.0 * u
	var seg := _seg("Control mode", ["ABSOLUTE", "RELATIVE", "HYBRID"], int(s["mode"]), x0, y, colw, rh2, func(v): _put("mode", int(v)))
	y += rh2 + gap
	var desc := UiKit.W.new()
	desc.kind = "label"
	desc.rect = Rect2(x0, y, colw, 26.0 * u)
	desc.align = 0
	desc.text_size = 15.0 * u
	desc.color = Color(1, 1, 1, 0.55)
	desc.label = _mode_text(int(s["mode"]))
	add(desc)
	seg.data = desc
	seg.on_change = func(v): _put("mode", int(v)); desc.label = _mode_text(int(v))
	y += 40.0 * u
	_slider("Sensitivity", 0.5, 2.0, float(s["sensitivity"]), x0, y, colw, rh, func(v): _put("sensitivity", v), func(v): return "%.2fx" % v)
	y += rh + gap
	_slider("Smoothing", 0.0, 120.0, float(s["smoothing"]), x0, y, colw, rh, func(v): _put("smoothing", v), func(v): return "OFF" if v < 3.0 else "%d MS" % int(v))
	y += rh + gap
	_seg("Handedness", ["RIGHT", "LEFT"], int(s["handed"]), x0, y, colw, rh2, func(v): _put("handed", int(v)))
	y += rh2 + gap
	_seg("Paddle spin", ["OFF", "NORMAL", "HIGH"], int(s["spin"]), x0, y, colw, rh2, func(v): _put("spin", int(v)))
	y += rh2 + gap
	_toggle("Haptic feedback", bool(s["haptics"]), x0, y, colw, rh, func(v): _put("haptics", v); if v: Input.vibrate_handheld(30))
	y += rh + gap * 2.0
	_section("AUDIO", x0, y, colw)
	y += 44.0 * u
	_slider("Music volume", 0.0, 1.0, float(s["music_vol"]), x0, y, colw, rh, func(v): _put("music_vol", v), func(v): return "%d%%" % int(v * 100.0))
	y += rh + gap
	_slider("Effects volume", 0.0, 1.0, float(s["sfx_vol"]), x0, y, colw, rh, func(v): _put("sfx_vol", v), func(v): return "%d%%" % int(v * 100.0))
	y += rh + gap
	_toggle("Music", bool(s["music_on"]), x0, y, colw, rh, func(v): _put("music_on", v))
	y += rh + gap
	_toggle("Effects", bool(s["sfx_on"]), x0, y, colw, rh, func(v): _put("sfx_on", v))
	y += rh + gap
	_toggle("Yield to other apps' audio", bool(s["yield_music"]), x0, y, colw, rh, func(v): _put("yield_music", v))
	y += rh + gap * 2.0
	_section("DISPLAY", x0, y, colw)
	y += 44.0 * u
	_seg("Visual quality", ["LOW", "MEDIUM", "HIGH"], int(s["quality"]), x0, y, colw, rh2, func(v): _put("quality", int(v)))
	y += rh2 + gap
	_toggle("Screen shake", bool(s["shake"]), x0, y, colw, rh, func(v): _put("shake", v))
	y += rh + gap
	_toggle("Ball trails", bool(s["trails"]), x0, y, colw, rh, func(v): _put("trails", v))
	y += rh + gap
	_toggle("Touch diagnostics overlay", bool(s["diag"]), x0, y, colw, rh, func(v): _put("diag", v))
	y += rh + gap * 3.0
	content_h = y + 30.0 * u - head
	var back := button("", Rect2(18.0 * u, 18.0 * u, 74.0 * u, 74.0 * u), func(): go.emit("title", 0), false, "back")
	back.data = "fixed"
	var t := UiKit.W.new()
	t.kind = "label"
	t.label = "SETTINGS"
	t.rect = Rect2(vp.x * 0.5, 34.0 * u, 0, 0)
	t.text_size = 34.0 * u
	t.data = "fixed"
	add(t)

func _mode_text(m: int) -> String:
	return ["Paddle sits under your finger. Instant, edge to edge.", "Paddle follows finger movement. Never jumps on touch.", "No jump on touch, then glides under your finger. Recommended."][clampi(m, 0, 2)]

func _put(key: String, v: Variant) -> void:
	Save.settings[key] = v
	AudioHub.apply_settings()
	Save.flush()
	changed.emit()

func _section(text: String, x0: float, y: float, colw: float) -> void:
	var l := UiKit.W.new()
	l.kind = "label"
	l.label = text
	l.rect = Rect2(x0, y, colw, 30.0 * u)
	l.align = 0
	l.text_size = 24.0 * u
	l.color = accent
	add(l)

func _toggle(label: String, on: bool, x0: float, y: float, colw: float, h: float, cb: Callable) -> UiKit.W:
	var w := UiKit.W.new()
	w.kind = "toggle"
	w.label = label
	w.value = 1.0 if on else 0.0
	w.rect = Rect2(x0, y, colw, h)
	w.on_change = cb
	return add(w)

func _slider(label: String, lo: float, hi: float, v: float, x0: float, y: float, colw: float, h: float, cb: Callable, fmt: Callable) -> UiKit.W:
	var w := UiKit.W.new()
	w.kind = "slider"
	w.label = label
	w.vmin = lo
	w.vmax = hi
	w.value = v
	w.rect = Rect2(x0, y, colw, h)
	w.on_change = cb
	w.fmt = fmt
	return add(w)

func _seg(label: String, opts: Array, v: int, x0: float, y: float, colw: float, h: float, cb: Callable) -> UiKit.W:
	var w := UiKit.W.new()
	w.kind = "segment"
	w.label = label
	w.options = opts
	w.value = v
	w.rect = Rect2(x0, y, colw, h)
	w.on_change = cb
	return add(w)
