class_name StrokeFont
extends RefCounted
## Fully procedural vector "stroke" font. No font files: every glyph is a handful of polylines on a
## 4x6 grid with chamfered corners (it suits the crystalline look of the game). All text is upper case.

const G := {
	"A": "0,6 0,2 1,0 3,0 4,2 4,6|0,3.6 4,3.6",
	"B": "0,6 0,0 3,0 4,1 4,2 3,3 0,3|3,3 4,4 4,5 3,6 0,6",
	"C": "4,1 3,0 1,0 0,1 0,5 1,6 3,6 4,5",
	"D": "0,0 0,6 2.6,6 4,4.6 4,1.4 2.6,0 0,0",
	"E": "4,0 0,0 0,6 4,6|0,3 3,3",
	"F": "4,0 0,0 0,6|0,3 3,3",
	"G": "4,1 3,0 1,0 0,1 0,5 1,6 3,6 4,5 4,3 2,3",
	"H": "0,0 0,6|4,0 4,6|0,3 4,3",
	"I": "1,0 3,0|2,0 2,6|1,6 3,6",
	"J": "4,0 4,5 3,6 1,6 0,5",
	"K": "0,0 0,6|4,0 0,3.2 4,6",
	"L": "0,0 0,6 4,6",
	"M": "0,6 0,0 2,3 4,0 4,6",
	"N": "0,6 0,0 4,6 4,0",
	"O": "1,0 3,0 4,1 4,5 3,6 1,6 0,5 0,1 1,0",
	"P": "0,6 0,0 3,0 4,1 4,2 3,3 0,3",
	"Q": "1,0 3,0 4,1 4,5 3,6 1,6 0,5 0,1 1,0|2.4,4 4.2,6.4",
	"R": "0,6 0,0 3,0 4,1 4,2 3,3 0,3|2,3 4,6",
	"S": "4,1 3,0 1,0 0,1 0,2 1,3 3,3 4,4 4,5 3,6 1,6 0,5",
	"T": "0,0 4,0|2,0 2,6",
	"U": "0,0 0,5 1,6 3,6 4,5 4,0",
	"V": "0,0 2,6 4,0",
	"W": "0,0 1,6 2,3 3,6 4,0",
	"X": "0,0 4,6|4,0 0,6",
	"Y": "0,0 2,3 4,0|2,3 2,6",
	"Z": "0,0 4,0 0,6 4,6",
	"0": "1,0 3,0 4,1 4,5 3,6 1,6 0,5 0,1 1,0|0.8,4.8 3.2,1.2",
	"1": "0.6,1.4 2,0 2,6|0.6,6 3.4,6",
	"2": "0,1 1,0 3,0 4,1 4,2 0,6 4,6",
	"3": "0,0.6 1,0 3,0 4,1 4,2 3,3 1.6,3|3,3 4,4 4,5 3,6 1,6 0,5.4",
	"4": "3,6 3,0 0,4.2 4,4.2",
	"5": "4,0 0,0 0,3 3,3 4,4 4,5 3,6 1,6 0,5",
	"6": "4,1 3,0 1,0 0,1 0,5 1,6 3,6 4,5 4,4 3,3 0,3",
	"7": "0,0 4,0 1.6,6",
	"8": "1,0 3,0 4,1 4,2 3,3 1,3 0,2 0,1 1,0|1,3 0,4 0,5 1,6 3,6 4,5 4,4 3,3",
	"9": "0,5 1,6 3,6 4,5 4,1 3,0 1,0 0,1 0,2 1,3 4,3",
	".": "1,5.5 1,6",
	",": "1,5.4 0.4,6.8",
	":": "1,1.8 1,2.2|1,4.8 1,5.2",
	"!": "1,0 1,4|1,5.5 1,6",
	"?": "0,1 1,0 3,0 4,1 4,2 2,3.4 2,4.2|2,5.5 2,6",
	"-": "0.4,3 3.6,3",
	"+": "2,1.4 2,4.6|0.4,3 3.6,3",
	"/": "0,6 3,0",
	"'": "1,0 1,1.8",
	"(": "2.6,0 0.8,2 0.8,4 2.6,6",
	")": "0.8,0 2.6,2 2.6,4 0.8,6",
	"#": "1.2,0 1.2,6|2.8,0 2.8,6|0,2 4,2|0,4 4,4",
	"*": "0.4,1.6 3.6,4.4|3.6,1.6 0.4,4.4|2,1 2,5",
	"<": "3,0 0.6,3 3,6",
	">": "1,0 3.4,3 1,6",
	"=": "0.4,2.2 3.6,2.2|0.4,3.8 3.6,3.8",
	"%": "0,6 4,0|0.4,0.4 1.6,0.4 1.6,1.8 0.4,1.8 0.4,0.4|2.4,4.2 3.6,4.2 3.6,5.6 2.4,5.6 2.4,4.2",
	"x": "0.6,1.6 3.4,4.4|3.4,1.6 0.6,4.4",
}

static var _cache: Dictionary = {}     # char -> {strokes: Array[PackedVector2Array], w: float}

static func _glyph(ch: String) -> Dictionary:
	if _cache.has(ch):
		return _cache[ch]
	var out := {"strokes": [], "w": 3.0}
	if ch == " ":
		out["w"] = 2.4
		_cache[ch] = out
		return out
	var key := ch if G.has(ch) else ch.to_upper()
	if not G.has(key):
		key = "?"
	var minx := 99.0
	var maxx := -99.0
	var strokes: Array = []
	for st in String(G[key]).split("|"):
		var pts := PackedVector2Array()
		for pr in st.split(" "):
			var xy := pr.split(",")
			var v := Vector2(float(xy[0]), float(xy[1]))
			pts.append(v)
			minx = minf(minx, v.x)
			maxx = maxf(maxx, v.x)
		strokes.append(pts)
	out["strokes"] = strokes
	out["w"] = maxf(maxx, 0.8)
	out["minx"] = minx
	_cache[ch] = out
	return out

const GAP := 1.5

## Width in pixels of `text` when drawn with cap-height `h`.
static func measure(text: String, h: float, spacing: float = 1.0) -> float:
	var u := h / 6.0
	var w := 0.0
	for i in text.length():
		var g := _glyph(text[i])
		w += (float(g["w"]) + GAP * spacing) * u
	return maxf(w - GAP * spacing * u, 0.0)

## Draws text. `pos` is the top-left (align left), top-centre (align 1) or top-right (align 2).
static func draw(ci: CanvasItem, text: String, pos: Vector2, h: float, color: Color, align: int = 0, thick: float = 0.0, slant: float = 0.0, spacing: float = 1.0) -> void:
	var u := h / 6.0
	var wd := thick if thick > 0.0 else maxf(1.6, h * 0.13)
	var x := pos.x
	if align == 1:
		x -= measure(text, h, spacing) * 0.5
	elif align == 2:
		x -= measure(text, h, spacing)
	for i in text.length():
		var g := _glyph(text[i])
		for st: PackedVector2Array in g["strokes"]:
			var pts := PackedVector2Array()
			for v in st:
				pts.append(Vector2(x + (v.x + (6.0 - v.y) * slant) * u, pos.y + v.y * u))
			if pts.size() == 1:
				ci.draw_circle(pts[0], wd * 0.5, color)
			else:
				ci.draw_polyline(pts, color, wd, true)
				# round joins/caps for a soft, glassy stroke
				ci.draw_circle(pts[0], wd * 0.5, color)
				ci.draw_circle(pts[pts.size() - 1], wd * 0.5, color)
		x += (float(g["w"]) + GAP * spacing) * u

## Text with a soft glow (two extra faint wide passes).
static func draw_glow(ci: CanvasItem, text: String, pos: Vector2, h: float, color: Color, align: int = 0, slant: float = 0.0, spacing: float = 1.0) -> void:
	var gc := color
	gc.a *= 0.16
	draw(ci, text, pos, h, gc, align, maxf(5.0, h * 0.34), slant, spacing)
	gc.a = color.a * 0.22
	draw(ci, text, pos, h, gc, align, maxf(3.4, h * 0.22), slant, spacing)
	draw(ci, text, pos, h, color, align, 0.0, slant, spacing)
