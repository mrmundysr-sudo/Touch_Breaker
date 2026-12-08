class_name GameLayout
extends RefCounted
## Maps the logical playfield onto the screen for any size / aspect ratio / orientation, and defines
## the dedicated touch-control region *below* the paddle.

var vp: Vector2
var u: float = 1.0                 # UI unit: shorter side / 720
var portrait: bool = true
var field: FieldSpec
var origin: Vector2                # screen position of the field's top-left
var scale: float = 1.0             # screen px per field unit
var zone: Rect2                    # control region (screen px)
var map_left: float
var map_right: float
var hud: Rect2                     # portrait top bar / landscape unused
var left_panel: Rect2
var right_panel: Rect2
var pause_rect: Rect2
var safe := Vector4.ZERO           # left, top, right, bottom insets

static func compute(p_vp: Vector2, p_safe: Vector4, left_handed: bool) -> GameLayout:
	var L := GameLayout.new()
	L.vp = p_vp
	L.safe = p_safe
	L.u = minf(p_vp.x, p_vp.y) / 720.0
	L.portrait = p_vp.y >= p_vp.x
	var u := L.u
	if L.portrait:
		var top := p_safe.y
		var hud_h := 124.0 * u
		var ctrl_min := maxf(0.17 * p_vp.y, 230.0 * u) + p_safe.w
		var avail := p_vp.y - top - hud_h - ctrl_min
		var s := p_vp.x / 720.0
		var fh := avail / s
		if fh < 860.0:
			s = avail / 860.0
			fh = 860.0
		fh = minf(fh, 1300.0)
		L.field = FieldSpec.portrait(fh)
		L.scale = s
		L.origin = Vector2((p_vp.x - 720.0 * s) * 0.5, top + hud_h)
		L.hud = Rect2(0, top, p_vp.x, hud_h)
		var pw := 66.0 * u
		var px := (p_safe.x + 14.0 * u) if not left_handed else (p_vp.x - p_safe.z - 14.0 * u - pw)
		L.pause_rect = Rect2(px, top + 14.0 * u, pw, pw)
	else:
		var ctrl_h := maxf(0.21 * p_vp.y, 120.0 * u) + p_safe.w
		var avail_h := p_vp.y - p_safe.y - ctrl_h - 6.0
		var s2 := avail_h / 640.0
		var side := 190.0 * u
		if 960.0 * s2 > p_vp.x - 2.0 * (side + maxf(p_safe.x, p_safe.z)):
			s2 = (p_vp.x - 2.0 * (side + maxf(p_safe.x, p_safe.z))) / 960.0
		L.field = FieldSpec.landscape_field()
		L.scale = s2
		L.origin = Vector2((p_vp.x - 960.0 * s2) * 0.5, p_safe.y + 4.0)
		L.left_panel = Rect2(p_safe.x, p_safe.y, L.origin.x - p_safe.x, avail_h)
		L.right_panel = Rect2(L.origin.x + 960.0 * s2, p_safe.y, p_vp.x - (L.origin.x + 960.0 * s2) - p_safe.z, avail_h)
		var pw2 := 66.0 * u
		var panel := L.left_panel if not left_handed else L.right_panel
		L.pause_rect = Rect2(panel.position.x + 14.0 * u, panel.position.y + 14.0 * u, pw2, pw2)
	var f := L.field
	var zone_top := L.origin.y + (f.paddle_y + f.paddle_h + 10.0) * L.scale
	L.zone = Rect2(0.0, zone_top, p_vp.x, p_vp.y - zone_top)
	L.map_left = L.origin.x
	L.map_right = L.origin.x + f.w * L.scale
	return L

func field_to_screen(p: Vector2) -> Vector2:
	return origin + p * scale

func travel_range() -> Vector2:
	var half := field.paddle_w * BreakerSim.WIDTH_FACTORS[0] * 0.5
	return Vector2(half, field.w - half)
