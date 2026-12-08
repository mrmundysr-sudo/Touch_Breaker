extends TestCase
## Layout: every screen size / aspect ratio / orientation gives a playable, reachable layout.

const SIZES := [Vector2(720, 1280), Vector2(1080, 1920), Vector2(1080, 2400), Vector2(1440, 3200), Vector2(1200, 1920), Vector2(1536, 2048), Vector2(1280, 720), Vector2(1920, 1080), Vector2(2400, 1080), Vector2(3200, 1440), Vector2(2048, 1536), Vector2(2960, 1440)]

func test_layout_fits_every_screen() -> void:
	for vp in SIZES:
		for lh in [false, true]:
			var L := GameLayout.compute(vp, Vector4(0, 40, 0, 20), lh)
			var fr := Rect2(L.origin, Vector2(L.field.w, L.field.h) * L.scale)
			ok(fr.position.x >= -0.5 and fr.end.x <= vp.x + 0.5, "%s field inside horizontally" % str(vp))
			ok(fr.position.y >= 0.0 and fr.end.y <= vp.y + 0.5, "%s field inside vertically" % str(vp))
			ok(L.zone.size.y >= minf(vp.x, vp.y) * 0.17, "%s control region tall enough (%.0f)" % [str(vp), L.zone.size.y])
			ok(L.zone.position.y >= L.origin.y + L.field.paddle_y * L.scale, "%s control zone is below the paddle" % str(vp))
			ok(L.scale > 0.3, "%s scale sane" % str(vp))
			ok(L.pause_rect.position.x >= 0 and L.pause_rect.end.x <= vp.x, "%s pause button on screen" % str(vp))

func test_orientation_flip_keeps_paddle_position() -> void:
	var m := TPEMapper.new()
	var p := GameLayout.compute(Vector2(1080, 2400), Vector4.ZERO, false)
	var tr := p.travel_range()
	m.set_layout(p.zone, p.map_left, p.map_right, tr.x, tr.y)
	m.set_normalized(0.8)
	var l := GameLayout.compute(Vector2(2400, 1080), Vector4.ZERO, false)
	var tr2 := l.travel_range()
	m.set_layout(l.zone, l.map_left, l.map_right, tr2.x, tr2.y)
	near(m.get_normalized(), 0.8, 0.0001, "normalised paddle kept across rotation")

func test_edge_reachability_inside_screen_every_size() -> void:
	for vp in SIZES:
		var L := GameLayout.compute(vp, Vector4.ZERO, false)
		var tr := L.travel_range()
		var m := TPEMapper.new()
		m.mode = TPEMapper.Mode.ABSOLUTE
		m.set_layout(L.zone, L.map_left, L.map_right, tr.x, tr.y)
		var inset := (L.map_right - L.map_left) * 0.05
		m.touch_down(1, Vector2(L.map_right - inset + 1.0, L.zone.get_center().y), 0)
		near(m.paddle_x, tr.y, 0.01, "%s right edge" % str(vp))
		m.touch_move(1, Vector2(L.map_left + inset - 1.0, L.zone.get_center().y))
		near(m.paddle_x, tr.x, 0.01, "%s left edge" % str(vp))
		ok(L.map_right - inset <= vp.x and L.map_left + inset >= 0.0, "%s inside screen" % str(vp))
