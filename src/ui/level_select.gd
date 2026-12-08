class_name LevelSelect
extends UiKit.Screen

func build() -> void:
	var landscape := vp.x > vp.y
	var head := 110.0 * u
	set_view(head)
	var colw := minf(vp.x * 0.94, 900.0 * u)
	var x0 := (vp.x - colw) * 0.5
	var cols := 5
	var gap := 12.0 * u
	var tile := (colw - gap * (cols - 1)) / cols
	var tile_h := tile * (0.92 if not landscape else 0.7)
	var y := head + 10.0 * u
	var unlocked: int = int(Save.progress["unlocked"])
	for s in 10:
		var th := Themes.get_theme(s)
		var stars := 0
		for i in 10:
			stars += int(Save.progress["stars"][s * 10 + i])
		var hdr := UiKit.W.new()
		hdr.kind = "label"
		hdr.label = "%d  %s" % [s + 1, String(th["name"]).to_upper()]
		hdr.rect = Rect2(x0, y, colw * 0.7, 30.0 * u)
		hdr.align = 0
		hdr.text_size = 24.0 * u
		hdr.color = th["a1"]
		add(hdr)
		var sc := UiKit.W.new()
		sc.kind = "label"
		sc.label = "* %d/30" % stars
		sc.rect = Rect2(x0, y, colw, 30.0 * u)
		sc.align = 2
		sc.text_size = 20.0 * u
		sc.color = Color(1.0, 0.85, 0.3)
		add(sc)
		y += 48.0 * u
		for i in 10:
			var idx := s * 10 + i
			var w := UiKit.W.new()
			w.kind = "tile"
			var cx := i % cols
			var cy := i / cols
			w.rect = Rect2(x0 + cx * (tile + gap), y + cy * (tile_h + gap), tile, tile_h)
			var locked := idx >= unlocked
			w.enabled = not locked
			w.tint = (th["bot"] as Color).lerp(Color(0.05, 0.07, 0.14), 0.4) if not locked else Color(0.06, 0.07, 0.1)
			w.data = {"num": str(i + 1), "locked": locked, "stars": int(Save.progress["stars"][idx]), "boss": i == 9}
			w.on_press = func(): go.emit("play", idx)
			add(w)
		y += 2.0 * (tile_h + gap) + 26.0 * u
	content_h = y + 40.0 * u - head
	# scroll to the current sector
	var cur := clampi(int(Save.progress["unlocked"]) - 1, 0, 99) / 10
	scroll = clampf(cur * (48.0 * u + 2.0 * (tile_h + gap) + 26.0 * u), 0.0, max_scroll())
	var back := button("", Rect2(18.0 * u, 18.0 * u, 74.0 * u, 74.0 * u), func(): go.emit("title", 0), false, "back")
	back.data = "fixed"
	var t := UiKit.W.new()
	t.kind = "label"
	t.label = "SELECT LEVEL"
	t.rect = Rect2(vp.x * 0.5, 34.0 * u, 0, 0)
	t.text_size = 34.0 * u
	t.data = "fixed"
	add(t)

func set_view(head: float) -> void:
	view = Rect2(0, head, vp.x, vp.y - head)
	_clip.position = view.position
	_clip.size = view.size
	_panels.position = -view.position
	_texts.position = -view.position
