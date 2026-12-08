class_name TouchPaddleController
extends Node
## Touch Paddle Engine - scene-tree wrapper around TPEMapper.
##
## Add as a child of any node. It listens to raw screen-touch input, updates the
## mapper IMMEDIATELY inside `_input` (no waiting for the next frame), exposes the
## paddle position, drives optional haptics and records software latency stats.
##
## Positions are in *viewport* coordinates (equal to physical pixels when the
## project stretch mode is "disabled", as in Touch Breaker).

signal paddle_moved(x: float)
signal action(pos: Vector2, source: StringName)
signal engaged(finger_id: int)
signal released(finger_id: int)

const MODE_ABSOLUTE := TPEMapper.Mode.ABSOLUTE
const MODE_RELATIVE := TPEMapper.Mode.RELATIVE
const MODE_HYBRID := TPEMapper.Mode.HYBRID

var mapper := TPEMapper.new()
var enabled: bool = true
var haptics_enabled: bool = false

# --- diagnostics -------------------------------------------------------------------------
var latency_avg_ms: float = 0.0
var latency_max_ms: float = 0.0
var fps_avg: float = 0.0
var _lat_samples: Array[float] = []
var _pending_usec: int = 0
var _last_haptic_msec: int = 0
var _prev_paddle: float = 0.0
var _frame_dts: Array[float] = []

func _init() -> void:
	process_priority = -1000
	mapper.engaged.connect(func(id): _on_engaged(id))
	mapper.released.connect(func(id): released.emit(id))
	mapper.action.connect(func(p, s): action.emit(p, s))

func _ready() -> void:
	# Deliver every touch event as it arrives (no per-frame accumulation / coalescing).
	Input.use_accumulated_input = false
	_prev_paddle = mapper.paddle_x
	RenderingServer.frame_post_draw.connect(_on_frame_post_draw)

func _on_engaged(id: int) -> void:
	engaged.emit(id)
	haptic(8, 0.25)

func configure(p_mode: int, p_sensitivity: float, p_smoothing_ms: float, p_handedness: int, p_haptics: bool) -> void:
	if mapper.mode != p_mode:
		mapper.mode = p_mode
		if mapper.primary != -1:
			mapper.set_paddle(mapper.target_x)   # re-anchor: switching mode mid-touch never jumps
	mapper.sensitivity = p_sensitivity
	mapper.smoothing_ms = p_smoothing_ms
	mapper.handedness = p_handedness
	haptics_enabled = p_haptics

func set_layout(zone: Rect2, map_left: float, map_right: float, travel_min: float, travel_max: float) -> void:
	mapper.set_layout(zone, map_left, map_right, travel_min, travel_max)
	_prev_paddle = mapper.paddle_x

func paddle_x() -> float:
	return mapper.paddle_x

func _input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventScreenTouch:
		if event.canceled:
			mapper.cancel_all()
			return
		_mark_input()
		if event.pressed:
			mapper.touch_down(event.index, event.position)
		else:
			mapper.touch_up(event.index, event.position)
		_emit_if_moved()
	elif event is InputEventScreenDrag:
		_mark_input()
		mapper.touch_move(event.index, event.position)
		_emit_if_moved()

func _mark_input() -> void:
	if _pending_usec == 0:
		_pending_usec = Time.get_ticks_usec()

func _emit_if_moved() -> void:
	if mapper.paddle_x != _prev_paddle:
		var edge_hit := (mapper.paddle_x <= mapper.travel_min or mapper.paddle_x >= mapper.travel_max) \
			and (_prev_paddle > mapper.travel_min and _prev_paddle < mapper.travel_max)
		_prev_paddle = mapper.paddle_x
		paddle_moved.emit(mapper.paddle_x)
		if edge_hit:
			haptic(6, 0.2)

func _process(delta: float) -> void:
	if mapper.smoothing_ms > 0.0:
		mapper.update(delta)
		_emit_if_moved()
	_frame_dts.append(delta)
	if _frame_dts.size() > 60:
		_frame_dts.pop_front()
	var s := 0.0
	for d in _frame_dts:
		s += d
	fps_avg = float(_frame_dts.size()) / maxf(s, 0.0001)

func _on_frame_post_draw() -> void:
	if _pending_usec != 0:
		var ms := float(Time.get_ticks_usec() - _pending_usec) / 1000.0
		_pending_usec = 0
		_lat_samples.append(ms)
		if _lat_samples.size() > 90:
			_lat_samples.pop_front()
		var s := 0.0
		var m := 0.0
		for v in _lat_samples:
			s += v
			m = maxf(m, v)
		latency_avg_ms = s / _lat_samples.size()
		latency_max_ms = m

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			mapper.cancel_all()

## Short vibration, rate-limited. No-op unless haptics are enabled.
func haptic(ms: int, amplitude: float = 0.5) -> void:
	if not haptics_enabled:
		return
	var now := Time.get_ticks_msec()
	if now - _last_haptic_msec < 35:
		return
	_last_haptic_msec = now
	Input.vibrate_handheld(ms, amplitude)
