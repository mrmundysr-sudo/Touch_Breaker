class_name TPEMapper
extends RefCounted
## Touch Paddle Engine - core mapping logic (no scene-tree dependency).
##
## Pure, deterministic finger -> paddle mapping. Feed it touch-down / move / up
## events in SCREEN PIXELS and read `paddle_x` in GAME UNITS. Because it is a
## RefCounted with no engine singletons, it is fully unit-testable headless and
## reusable in any 2D touch game (or an on-screen emulator paddle controller).
##
## Three control modes:
##   ABSOLUTE - paddle centre follows the finger's horizontal position.
##   RELATIVE - paddle follows finger *displacement*; the first touch never jumps it.
##   HYBRID   - starts like RELATIVE (no jump) and converges toward ABSOLUTE as the
##              finger travels, so it re-engages comfortably yet always reaches edges.

enum Mode { ABSOLUTE, RELATIVE, HYBRID }
enum Handedness { RIGHT, LEFT }

signal engaged(finger_id: int)
signal released(finger_id: int)
## Fired for a short, nearly-stationary touch (tap) of the steering finger, or
## whenever an additional finger goes down while steering. The game decides what
## "action" means (launch ball, fire, ...).
signal action(pos: Vector2, source: StringName)

# ---- configuration -------------------------------------------------------
var mode: int = Mode.HYBRID
## Gain applied to relative / hybrid motion (1.0 = paddle travels exactly as far as the
## finger would in absolute mode). In ABSOLUTE mode only gains > 1 have an effect so
## that edge-to-edge reach is never lost.
var sensitivity: float = 1.0
## Optional exponential smoothing time-constant in milliseconds. 0 = off (default).
var smoothing_ms: float = 0.0
## Fraction of the mapping width, per side, that is "edge reach": a finger this close
## to the side of the control area already commands the extreme paddle position.
var edge_reach: float = 0.05
## HYBRID: how much of the engagement offset is removed per unit of finger travel.
var hybrid_catch_rate: float = 0.55
var tap_max_ms: int = 230
var tap_slop_px: float = 22.0
var handedness: int = Handedness.RIGHT

# ---- layout (screen pixels / game units) --------------------------------------
var zone: Rect2 = Rect2(0, 0, 100, 100)      ## new touches must begin inside this rect
var map_left: float = 0.0                    ## screen x that maps to travel_min
var map_right: float = 100.0                 ## screen x that maps to travel_max
var travel_min: float = 0.0                  ## paddle centre range (game units)
var travel_max: float = 100.0

# ---- output ---------------------------------------------------------------------
var paddle_x: float = 50.0      ## smoothed / final paddle centre (game units)
var target_x: float = 50.0      ## unsmoothed commanded position
var last_event_usec: int = 0

# ---- touch state -------------------------------------------------------------------
var primary: int = -1
var finger_pos: Vector2 = Vector2.ZERO
var _down_pos: Vector2 = Vector2.ZERO
var _down_msec: int = 0
var _path_len: float = 0.0
var _anchor_finger_x: float = 0.0
var _anchor_paddle: float = 0.0
var _offset: float = 0.0          # hybrid engagement offset (game units)
var _last_abs: float = 0.0
var _others: Dictionary = {}      # finger id -> Vector2 (extra fingers)
var _order: Array = []            # finger ids by arrival, for promotion

func is_engaged() -> bool:
	return primary != -1

func active_fingers() -> int:
	return (1 if primary != -1 else 0) + _others.size()

# ---- layout ---------------------------------------------------------------------------
## Sets the control layout. The paddle keeps its *normalised* position, so
## orientation / size changes never teleport it, and any active touch is re-anchored.
func set_layout(p_zone: Rect2, p_map_left: float, p_map_right: float, p_travel_min: float, p_travel_max: float) -> void:
	var norm := get_normalized()
	zone = p_zone
	map_left = p_map_left
	map_right = maxf(p_map_right, p_map_left + 1.0)
	travel_min = p_travel_min
	travel_max = maxf(p_travel_max, p_travel_min + 0.001)
	set_normalized(norm)
	if primary != -1:
		_rebase()

func get_normalized() -> float:
	return clampf((target_x - travel_min) / maxf(travel_max - travel_min, 0.0001), 0.0, 1.0)

func set_normalized(n: float) -> void:
	set_paddle(lerpf(travel_min, travel_max, clampf(n, 0.0, 1.0)))

## Game-side teleport (level start, resize). Re-anchors an active touch (no jump).
func set_paddle(x: float) -> void:
	target_x = clampf(x, travel_min, travel_max)
	paddle_x = target_x
	if primary != -1:
		_rebase()

# ---- mapping helpers -------------------------------------------------------------------
func _reach_px() -> float:
	return (map_right - map_left) * clampf(edge_reach, 0.0, 0.3)

## Pure absolute mapping of a screen x to game units (edge-reach and gain applied).
func absolute_from_screen(sx: float) -> float:
	var l := map_left + _reach_px()
	var r := map_right - _reach_px()
	var u := clampf((sx - l) / maxf(r - l, 1.0), 0.0, 1.0)
	var gain := maxf(sensitivity, 1.0)
	u = clampf(0.5 + (u - 0.5) * gain, 0.0, 1.0)
	return lerpf(travel_min, travel_max, u)

## Game units travelled per screen pixel at gain 1.
func units_per_px() -> float:
	var l := map_left + _reach_px()
	var r := map_right - _reach_px()
	return (travel_max - travel_min) / maxf(r - l, 1.0)

func _rebase() -> void:
	_anchor_finger_x = finger_pos.x
	_anchor_paddle = target_x
	_last_abs = absolute_from_screen(finger_pos.x)
	_offset = target_x - _last_abs

func _apply_target(x: float) -> void:
	target_x = clampf(x, travel_min, travel_max)
	if smoothing_ms <= 0.0:
		paddle_x = target_x

# ---- events ----------------------------------------------------------------------------------
## Returns true if the touch is consumed as the steering finger or an action finger.
func touch_down(id: int, pos: Vector2, now_msec: int = -1) -> bool:
	if now_msec < 0:
		now_msec = Time.get_ticks_msec()
	last_event_usec = Time.get_ticks_usec()
	if id == primary or _others.has(id):
		return true
	if primary == -1:
		if not zone.has_point(pos):
			return false
		_begin_primary(id, pos, now_msec)
		return true
	# Additional finger while steering: an action trigger, never a steering input.
	_others[id] = pos
	_order.append(id)
	action.emit(pos, &"second_finger")
	return true

func _begin_primary(id: int, pos: Vector2, now_msec: int) -> void:
	primary = id
	finger_pos = pos
	_down_pos = pos
	_down_msec = now_msec
	_path_len = 0.0
	_order.erase(id)
	_order.push_front(id)
	if mode == Mode.ABSOLUTE:
		_apply_target(absolute_from_screen(pos.x))
		_rebase()
	else:
		_rebase()   # relative / hybrid: NO jump on engagement
	engaged.emit(id)

func touch_move(id: int, pos: Vector2) -> void:
	last_event_usec = Time.get_ticks_usec()
	if id != primary:
		if _others.has(id):
			_others[id] = pos
		return
	_path_len += absf(pos.x - finger_pos.x) + absf(pos.y - finger_pos.y)
	finger_pos = pos
	match mode:
		Mode.ABSOLUTE:
			_apply_target(absolute_from_screen(pos.x))
		Mode.RELATIVE:
			var k := units_per_px() * sensitivity
			var raw := _anchor_paddle + (pos.x - _anchor_finger_x) * k
			var clamped := clampf(raw, travel_min, travel_max)
			# Clutch: motion beyond an edge is discarded so reversing responds instantly.
			_anchor_paddle += clamped - raw
			_apply_target(clamped)
		Mode.HYBRID:
			var a := absolute_from_screen(pos.x)
			var d := absf(a - _last_abs)
			_last_abs = a
			if _offset != 0.0:
				var u := clampf((a - travel_min) / (travel_max - travel_min), 0.0, 1.0)
				var edge := minf(u, 1.0 - u)
				var rate := hybrid_catch_rate
				if edge < 0.12:
					rate = maxf(rate, 2.0)   # converge quickly near the edges: guaranteed reach
				var reduce := minf(absf(_offset), d * rate)
				_offset -= signf(_offset) * reduce
			_apply_target(a + _offset)

func touch_up(id: int, pos: Vector2 = Vector2.ZERO, now_msec: int = -1) -> void:
	if now_msec < 0:
		now_msec = Time.get_ticks_msec()
	last_event_usec = Time.get_ticks_usec()
	if _others.has(id):
		_others.erase(id)
		_order.erase(id)
		return
	if id != primary:
		return
	var dur := now_msec - _down_msec
	var was_tap := dur <= tap_max_ms and _path_len <= tap_slop_px
	var tap_pos := finger_pos
	var fid := primary
	primary = -1
	_order.erase(fid)
	released.emit(fid)
	if was_tap:
		action.emit(tap_pos, &"tap")
	# Promote a remaining finger (inside the zone) to the steering finger, without a jump.
	for oid in _order:
		if _others.has(oid) and zone.has_point(_others[oid]):
			var p: Vector2 = _others[oid]
			_others.erase(oid)
			_begin_primary(oid, p, now_msec)
			break

## Interruption (focus loss, system gesture, incoming call, cancelled touch): drop all
## fingers without producing a tap. The paddle simply stays where it is.
func cancel_all() -> void:
	var fid := primary
	primary = -1
	_others.clear()
	_order.clear()
	_path_len = 0.0
	if fid != -1:
		released.emit(fid)

## Advance smoothing. Returns the paddle position (game units).
func update(dt: float) -> float:
	if smoothing_ms <= 0.0:
		paddle_x = target_x
	else:
		var a := 1.0 - exp(-dt / (smoothing_ms * 0.001))
		paddle_x += (target_x - paddle_x) * a
		if absf(target_x - paddle_x) < 0.01:
			paddle_x = target_x
	return paddle_x

## Offset between the paddle and the pure absolute mapping of the finger (game units).
func tracking_error() -> float:
	if primary == -1:
		return 0.0
	return paddle_x - absolute_from_screen(finger_pos.x)

func mode_name() -> String:
	return ["Absolute", "Relative", "Hybrid"][clampi(mode, 0, 2)]
