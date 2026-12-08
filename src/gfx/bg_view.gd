class_name BgView
extends Control
## Animated procedural background. Rendered into a reduced-resolution SubViewport (and optionally
## at a reduced frame rate) and scaled up: the backdrops are soft by design, so this saves a lot of
## GPU time and battery on high-DPI phones.

var _vp: SubViewport
var _rect: ColorRect
var _tex: TextureRect
var _mat: ShaderMaterial
var _t: float = 0.0
var _acc: float = 0.0
var quality: int = 2           # 0 low, 1 medium, 2 high
var energy: float = 1.0
var sector: int = 0

const SCALES := [0.22, 0.32, 0.45]
const INTERVALS := [1.0 / 15.0, 1.0 / 30.0, 0.0]

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp = SubViewport.new()
	_vp.disable_3d = true
	_vp.transparent_bg = false
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.size = Vector2i(256, 456)
	add_child(_vp)
	_rect = ColorRect.new()
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/bg.gdshader")
	_rect.material = _mat
	_rect.size = Vector2(256, 456)
	_vp.add_child(_rect)
	_tex = TextureRect.new()
	_tex.texture = _vp.get_texture()
	_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex.stretch_mode = TextureRect.STRETCH_SCALE
	_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tex)
	set_sector(sector)

func set_sector(s: int) -> void:
	sector = s
	if _mat == null:
		return
	var th := Themes.get_theme(s)
	_mat.set_shader_parameter("c_top", th["top"])
	_mat.set_shader_parameter("c_bot", th["bot"])
	_mat.set_shader_parameter("a1", th["a1"])
	_mat.set_shader_parameter("a2", th["a2"])
	_mat.set_shader_parameter("style", th["style"])

func layout(size_px: Vector2) -> void:
	size = size_px
	if _vp == null:
		return
	var sc: float = SCALES[quality]
	var vs := Vector2i(maxi(64, int(size_px.x * sc)), maxi(64, int(size_px.y * sc)))
	_vp.size = vs
	_rect.size = Vector2(vs)
	_tex.size = size_px
	_mat.set_shader_parameter("res", Vector2(size_px))

func set_quality(q: int) -> void:
	quality = clampi(q, 0, 2)
	layout(size)

func _process(delta: float) -> void:
	_t += delta
	if _mat == null:
		return
	var iv: float = INTERVALS[quality]
	if iv <= 0.0:
		_mat.set_shader_parameter("t", _t)
		_mat.set_shader_parameter("energy", energy)
		return
	_acc += delta
	if _acc >= iv:
		_acc = 0.0
		_mat.set_shader_parameter("t", _t)
		_mat.set_shader_parameter("energy", energy)
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
