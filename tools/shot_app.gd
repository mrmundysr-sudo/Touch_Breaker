extends Node
## Full-app screenshot: godot --path . --rendering-driver opengl3 res://tools/shot_app.tscn -- <screen> <portrait|landscape> <out.png> [frames] [level]
## screens: title levels settings game pause complete failed boss
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var screen := a[0] if a.size() > 0 else "title"
	var land := a.size() > 1 and a[1] == "landscape"
	var out := a[2] if a.size() > 2 else "/tmp/app.png"
	var frames := int(a[3]) if a.size() > 3 else 60
	var level := int(a[4]) if a.size() > 4 else 0
	var vp := Vector2i(1080, 2340) if not land else Vector2i(2340, 1080)
	get_window().size = vp
	var m: Node = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	await get_tree().process_frame
	match screen:
		"levels": m._show(m.View.LEVELS)
		"settings": m._show(m.View.SETTINGS)
		"game", "pause", "complete", "failed", "boss":
			if screen == "boss": level = 9
			m._play(level, false)
			await get_tree().process_frame
			m.game.sim.launch()
	for i in frames:
		await get_tree().process_frame
	if screen == "pause":
		m.game.pause()
	elif screen == "complete":
		m.game.sim.score = 12840; m.game.sim.stars = 3
		m.game.new_best = true
		m.game._finish(true)
	elif screen == "failed":
		m.game._finish(false)
	if screen in ["pause", "complete", "failed"]:
		for i in 90:
			await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out)
	print("saved ", out)
	get_tree().quit()
