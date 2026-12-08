class_name TitleScreen
extends UiKit.Screen
## Main menu drawn over the live attract-mode demo.

func build() -> void:
	var landscape := vp.x > vp.y
	var colw := minf(vp.x * 0.86, 640.0 * u)
	var bh := 96.0 * u
	var x0 := (vp.x - colw) * 0.5
	var y0 := vp.y * (0.48 if not landscape else 0.30)
	if landscape:
		x0 = vp.x * 0.5 - colw * 0.5
		y0 = vp.y * 0.46
		bh = 76.0 * u
	var prog: Dictionary = Save.progress
	var has_run := not Save.get_run().is_empty()
	var next_level := clampi(int(prog["unlocked"]) - 1, 0, LevelGen.LEVEL_COUNT - 1)
	if has_run:
		next_level = int(Save.get_run().get("level", next_level))
	var play_label := "CONTINUE" if has_run else "PLAY"
	var b := button(play_label, Rect2(x0, y0, colw, bh * 1.2), func(): go.emit("play_run" if has_run else "play", next_level), true, "play")
	b.sub = "LEVEL %s  %s" % [LevelGen.get_level(next_level).label(), LevelGen.get_level(next_level).title.to_upper()]
	b.text_size = bh * 0.42
	button("LEVELS", Rect2(x0, y0 + bh * 1.2 + 18.0 * u, colw * 0.485, bh), func(): go.emit("levels", 0), false, "menu")
	button("SETTINGS", Rect2(x0 + colw * 0.515, y0 + bh * 1.2 + 18.0 * u, colw * 0.485, bh), func(): go.emit("settings", 0))

func draw_extra(ci: Node2D) -> void:
	var landscape := vp.x > vp.y
	var h := (vp.y * 0.10 if not landscape else vp.y * 0.115)
	var fit := vp.x * 0.8 / (StrokeFont.measure("BREAKER", 1.0, 1.2) * 0.95 + 0.001)
	h = minf(h, fit)
	var cy := vp.y * (0.17 if not landscape else 0.07)
	var pulse := 0.5 + 0.5 * sin(clock * 1.6)
	var a1 := accent
	StrokeFont.draw_glow(ci, "TOUCH", Vector2(vp.x * 0.5, cy), h, Color(1, 1, 1), 1, 0.12, 1.3)
	var c2 := a1.lerp(Color.WHITE, 0.25 + 0.15 * pulse)
	StrokeFont.draw_glow(ci, "BREAKER", Vector2(vp.x * 0.5, cy + h * 1.25), h * 0.95, c2, 1, 0.12, 1.2)
	var st := "STARS %d / %d    HIGH SCORE %d" % [_stars(), LevelGen.LEVEL_COUNT * 3, int(Save.progress["high_score"])]
	StrokeFont.draw(ci, st, Vector2(vp.x * 0.5, vp.y - 118.0 * u), 17.0 * u, Color(1, 1, 1, 0.72), 1)
	StrokeFont.draw(ci, "MUNDY MORNING STUDIOS", Vector2(vp.x * 0.5, vp.y - 80.0 * u), 15.0 * u, Color(1, 1, 1, 0.42), 1, 0.0, 0.0, 1.4)

func _stars() -> int:
	var n := 0
	for v in Save.progress["stars"]:
		n += int(v)
	return n
