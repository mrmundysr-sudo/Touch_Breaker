extends SceneTree
## Generates icon.png (512x512) and the adaptive-icon layers procedurally. Run:
## godot --headless --path . -s tools/make_icon.gd
const N := 512

func _init() -> void:
	_write("res://icon.png", _render(true, 1.0))
	_write("res://icon_fg.png", _render(false, 0.66))
	_write("res://icon_bg.png", _bg())
	quit()

func _write(p: String, img: Image) -> void:
	img.save_png(ProjectSettings.globalize_path(p))
	print("wrote ", p)

func _bg() -> Image:
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	for y in N:
		var t := float(y) / N
		var c := Color("0a1030").lerp(Color("2b1250"), t)
		for x in N:
			var d := Vector2(x - N * 0.5, y - N * 0.35).length() / N
			img.set_pixel(x, y, c.lerp(Color("2fd6ff"), clampf(0.28 - d * 0.5, 0.0, 0.3)))
	return img

func _rrect(img: Image, r: Rect2, rad: float, top: Color, bot: Color) -> void:
	for y in range(int(r.position.y), int(r.end.y)):
		var t := (y - r.position.y) / r.size.y
		var col := top.lerp(bot, t)
		for x in range(int(r.position.x), int(r.end.x)):
			var px := Vector2(x + 0.5, y + 0.5)
			var q := (px - r.get_center()).abs() - (r.size * 0.5 - Vector2(rad, rad))
			var d := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() - rad
			var a := clampf(0.5 - d, 0.0, 1.0)
			if a <= 0.0 or x < 0 or y < 0 or x >= N or y >= N:
				continue
			var gloss := 1.0 + (0.35 if t < 0.28 else 0.0)
			var cc := Color(minf(col.r * gloss, 1.0), minf(col.g * gloss, 1.0), minf(col.b * gloss, 1.0), 1.0)
			var old := img.get_pixel(x, y)
			img.set_pixel(x, y, old.lerp(cc, a))

func _render(with_bg: bool, scale: float) -> Image:
	var img := _bg() if with_bg else Image.create(N, N, false, Image.FORMAT_RGBA8)
	var cols := [Color("ff4f7b"), Color("ffb23c"), Color("5df29a"), Color("52b6ff")]
	var s := scale
	var ox := N * (1.0 - s) * 0.5
	var bw := 96.0 * s
	var bh := 44.0 * s
	var gap := 10.0 * s
	var total := 4.0 * bw + 3.0 * gap
	var x0 := ox + (N * s - total) * 0.5
	for row in 4:
		for c in 4:
			if row == 1 and c == 2:
				continue
			var cc: Color = cols[(row + c) % 4]
			_rrect(img, Rect2(x0 + c * (bw + gap), ox + 90.0 * s + row * (bh + gap), bw, bh), 9.0 * s, cc.lightened(0.25), cc.darkened(0.25))
	# paddle
	_rrect(img, Rect2(N * 0.5 - 100.0 * s, ox + 400.0 * s, 200.0 * s, 28.0 * s), 14.0 * s, Color("e8f6ff"), Color("5a7a98"))
	# ball + glow
	var bc := Vector2(N * 0.5 + 20.0 * s, ox + 330.0 * s)
	for y in range(int(bc.y - 60), int(bc.y + 60)):
		for x in range(int(bc.x - 60), int(bc.x + 60)):
			var d := Vector2(x, y).distance_to(bc)
			var g := clampf(1.0 - d / (60.0 * s), 0.0, 1.0)
			var col := Color(0.4, 0.9, 1.0, g * g * 0.55)
			var old := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(old.r + (col.r - old.r) * col.a, old.g + (col.g - old.g) * col.a, old.b + (col.b - old.b) * col.a, maxf(old.a, col.a)))
			if d < 17.0 * s:
				img.set_pixel(x, y, Color.WHITE.lerp(Color("9fe8ff"), d / (17.0 * s)))
	return img
