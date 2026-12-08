extends Node
## Audio hub (autoload): synthesised SFX pool, procedural music with crossfade, independent
## music / SFX volume + mute, and politeness toward other apps' audio on Android.

const SFX_VOICES := 14

var sfx_streams: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _vi: int = 0
var _last_play: Dictionary = {}
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _cur_music: AudioStreamPlayer
var music_streams: Dictionary = {}
var _gen_thread: Thread
var _gen_track: int = -1
var _want_track: int = -1
var current_track: int = -1
var music_blocked_by_external: bool = false
var _sfx_thread: Thread
var sfx_ready: bool = false
var _sfx_pending: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus_name in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.get_bus_count() - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")
	var lim := AudioEffectLimiter.new()
	lim.ceiling_db = -1.0
	AudioServer.add_bus_effect(0, lim)
	for i in SFX_VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_voices.append(p)
	_music_a = AudioStreamPlayer.new()
	_music_b = AudioStreamPlayer.new()
	for m in [_music_a, _music_b]:
		m.bus = "Music"
		add_child(m)
	_cur_music = _music_a
	apply_settings()
	_sfx_thread = Thread.new()
	_sfx_thread.start(_gen_sfx)
	set_process(true)

func _gen_sfx() -> void:
	var out := {}
	for n in Synth.NAMES:
		out[n] = Synth.to_wav(Synth.sfx(n))
	call_deferred("_sfx_done", out)

func _sfx_done(out: Dictionary) -> void:
	sfx_streams = out
	sfx_ready = true
	_sfx_thread.wait_to_finish()

func apply_settings() -> void:
	var s: Dictionary = Save.settings if Save != null else {}
	var mv: float = float(s.get("music_vol", 0.7)) if bool(s.get("music_on", true)) else 0.0
	var sv: float = float(s.get("sfx_vol", 0.9)) if bool(s.get("sfx_on", true)) else 0.0
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(maxf(mv * 0.8, 0.0001)))
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), mv <= 0.001 or music_blocked_by_external)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), linear_to_db(maxf(sv, 0.0001)))
	AudioServer.set_bus_mute(AudioServer.get_bus_index("SFX"), sv <= 0.001)

func play(name: String, pitch: float = 1.0, vol_db: float = 0.0) -> void:
	if not sfx_ready or not sfx_streams.has(name):
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_play.get(name, -1000)) < 28:
		return
	_last_play[name] = now
	var p := _voices[_vi]
	_vi = (_vi + 1) % SFX_VOICES
	p.stream = sfx_streams[name]
	p.pitch_scale = pitch * randf_range(0.985, 1.015)
	p.volume_db = vol_db
	p.play()

## Distinct impact sound per brick material; pitch climbs with the combo.
func play_brick(kind: int, color: int, combo: int, destroyed: bool) -> void:
	var step := mini(combo / 3, 5)
	match kind:
		BreakerSim.NORMAL, BreakerSim.GIFT:
			play("brick_%d" % clampi((color + step) % 8, 0, 7), 1.0, -3.0)
		BreakerSim.TOUGH:
			play("tough" if not destroyed else "brick_%d" % ((color + step) % 8))
		BreakerSim.STEEL:
			play("steel", 1.0 + 0.03 * step, -2.0)
		BreakerSim.ARMOR:
			play("armor", 1.0 + 0.02 * step, -1.0)
		BreakerSim.UNBREAK:
			play("hard", 1.0, -2.0)
		BreakerSim.GLASS:
			play("glass_break" if destroyed else "glass", 1.0 + 0.04 * step, -4.0)
		BreakerSim.CRYSTAL:
			play("crystal", 1.0 + 0.05 * step, -5.0)
		BreakerSim.EXPLOSIVE:
			play("explode")

# ---- music ------------------------------------------------------------------------------------------
func play_music(track: int) -> void:
	_want_track = track
	if track == current_track and _cur_music.playing:
		return
	if music_streams.has(track):
		_start_music(track)
		return
	var path := "user://music_v%d_%d.res" % [Music.VERSION, track]
	if ResourceLoader.exists(path):
		var res = ResourceLoader.load(path)
		if res is AudioStreamWAV:
			music_streams[track] = res
			_start_music(track)
			return
	if _gen_thread == null:
		_gen_track = track
		_gen_thread = Thread.new()
		_gen_thread.start(_render_music.bind(track))

func _render_music(track: int) -> void:
	var pcm := Music.render(track)
	var wav := Synth.to_wav(pcm, true)
	call_deferred("_music_done", track, wav)

func _music_done(track: int, wav: AudioStreamWAV) -> void:
	_gen_thread.wait_to_finish()
	_gen_thread = null
	music_streams[track] = wav
	ResourceSaver.save(wav, "user://music_v%d_%d.res" % [Music.VERSION, track])
	if _want_track == track:
		_start_music(track)
	elif _want_track >= 0 and not music_streams.has(_want_track):
		play_music(_want_track)

func _start_music(track: int) -> void:
	if music_blocked_by_external:
		current_track = track
		return
	var incoming := _music_b if _cur_music == _music_a else _music_a
	var outgoing := _cur_music
	incoming.stream = music_streams[track]
	incoming.volume_db = -40.0
	incoming.play()
	_cur_music = incoming
	current_track = track
	var tw := create_tween().set_parallel(true)
	tw.tween_property(incoming, "volume_db", 0.0, 1.2)
	if outgoing.playing:
		tw.tween_property(outgoing, "volume_db", -40.0, 1.2)
		tw.chain().tween_callback(outgoing.stop)

func stop_music() -> void:
	_want_track = -1
	for m in [_music_a, _music_b]:
		m.stop()
	current_track = -1

## Ducks the music while an overlay (pause / results) is up.
func duck(on: bool) -> void:
	var tw := create_tween()
	tw.tween_property(_cur_music, "volume_db", -9.0 if on else 0.0, 0.25)

# ---- external audio politeness (Android) --------------------------------------------------------------
## True if another app is currently playing music. Uses AudioManager.isMusicActive() through JNI and
## fails safe (returns false) anywhere it is unavailable. Must be called while our own music is silent.
func other_audio_active() -> bool:
	if OS.get_name() != "Android" or not Engine.has_singleton("AndroidRuntime"):
		return false
	var rt = Engine.get_singleton("AndroidRuntime")
	if rt == null:
		return false
	var act = rt.getActivity()
	if act == null:
		return false
	var am = act.getSystemService("audio")
	if am == null:
		return false
	return bool(am.isMusicActive())

func refresh_external_policy() -> void:
	var yield_to_others: bool = bool(Save.settings.get("yield_music", true))
	music_blocked_by_external = yield_to_others and other_audio_active()
	apply_settings()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		for m in [_music_a, _music_b]:
			m.stream_paused = true
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		await get_tree().create_timer(0.35).timeout
		var was_blocked := music_blocked_by_external
		for m in [_music_a, _music_b]:
			m.stream_paused = false
		# our music was paused; ask Android whether someone else is playing
		_cur_music.stream_paused = true
		refresh_external_policy()
		_cur_music.stream_paused = music_blocked_by_external
		if was_blocked and not music_blocked_by_external and _want_track >= 0:
			play_music(_want_track)
