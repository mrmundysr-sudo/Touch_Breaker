class_name Gfx
extends RefCounted
## Shared procedural graphics resources (materials, gradient textures). Everything is built in code.

static var _glow: Texture2D
static var _soft: Texture2D
static var _brick_mat: ShaderMaterial
static var _panel_mat: ShaderMaterial
static var _add_mat: CanvasItemMaterial

static func glow() -> Texture2D:
	if _glow == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.18, 0.5, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.12), Color(1, 1, 1, 0.0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 96
		t.height = 96
		_glow = t
	return _glow

## A flatter, wider falloff for ambient light pools.
static func soft() -> Texture2D:
	if _soft == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0.0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_soft = t
	return _soft

static func brick_material() -> ShaderMaterial:
	if _brick_mat == null:
		_brick_mat = ShaderMaterial.new()
		_brick_mat.shader = load("res://shaders/brick.gdshader")
	return _brick_mat

static func panel_material() -> ShaderMaterial:
	if _panel_mat == null:
		_panel_mat = ShaderMaterial.new()
		_panel_mat.shader = load("res://shaders/panel.gdshader")
	return _panel_mat

static func new_panel_material(radius: float, glow_col: Color, glow_amount: float = 0.5) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/panel.gdshader")
	m.set_shader_parameter("radius", radius)
	m.set_shader_parameter("glow", glow_col)
	m.set_shader_parameter("glow_amount", glow_amount)
	return m

static func add_material() -> CanvasItemMaterial:
	if _add_mat == null:
		_add_mat = CanvasItemMaterial.new()
		_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _add_mat

## Encodes brick kind / damage / flash into the vertex colour alpha consumed by brick.gdshader.
static func brick_color(base: Color, kind: int, dmg: int, flash: int) -> Color:
	return Color(base.r, base.g, base.b, float(kind * 16 + clampi(dmg, 0, 3) * 4 + clampi(flash, 0, 3)) / 255.0)

static func draw_glow(ci: CanvasItem, pos: Vector2, radius: float, color: Color) -> void:
	ci.draw_texture_rect(glow(), Rect2(pos - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, color)

static func lighten(c: Color, a: float) -> Color:
	return c.lerp(Color.WHITE, a)
