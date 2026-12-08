class_name FieldSpec
extends RefCounted
## Geometry of the playfield in logical units. The simulation is orientation-agnostic:
## it only knows a field size. The view maps the field to the screen.

const COLS := 12

var w: float = 720.0
var h: float = 960.0
var cell_w: float = 60.0
var cell_h: float = 28.0
var top: float = 40.0            ## y of the first brick row
var ball_r: float = 9.0
var paddle_w: float = 118.0      ## base paddle width
var paddle_h: float = 16.0
var paddle_y: float = 888.0      ## y of the paddle's top face
var landscape: bool = false

static func portrait(p_h: float = 960.0) -> FieldSpec:
	var f := FieldSpec.new()
	f.w = 720.0
	f.h = clampf(p_h, 860.0, 1300.0)
	f.cell_h = 28.0
	f.top = 44.0
	f.ball_r = 9.0
	f.paddle_w = 118.0
	f.paddle_y = f.h - 76.0
	f.cell_w = f.w / COLS
	return f

static func landscape_field() -> FieldSpec:
	var f := FieldSpec.new()
	f.landscape = true
	f.w = 960.0
	f.h = 640.0
	f.cell_h = 24.0
	f.top = 34.0
	f.ball_r = 10.0
	f.paddle_w = 150.0
	f.paddle_y = f.h - 62.0
	f.cell_w = f.w / COLS
	return f

func brick_rect(c: int, r: int) -> Rect2:
	return Rect2(c * cell_w, top + r * cell_h, cell_w, cell_h)

## Speed normalisation so different field sizes feel alike.
func speed_scale() -> float:
	return sqrt(w * h) / sqrt(720.0 * 960.0)

func duplicate_spec() -> FieldSpec:
	var f := FieldSpec.new()
	f.w = w
	f.h = h
	f.cell_w = cell_w
	f.cell_h = cell_h
	f.top = top
	f.ball_r = ball_r
	f.paddle_w = paddle_w
	f.paddle_h = paddle_h
	f.paddle_y = paddle_y
	f.landscape = landscape
	return f
