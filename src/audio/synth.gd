class_name Synth
extends RefCounted
## Procedural audio synthesis. Every sound effect and music instrument is computed from maths here:
## no audio files exist in this project. Output is mono 22.05 kHz.

const RATE := 22050

static func hz(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)

static func to_wav(s: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(s.size() * 2)
	for i in s.size():
		bytes.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = s.size()
	return w

static func buf(dur: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(maxi(1, int(dur * RATE)))
	return b

static func mix_into(dst: PackedFloat32Array, src: PackedFloat32Array, offset: int, gain: float) -> void:
	var n := mini(src.size(), dst.size() - offset)
	for i in n:
		dst[offset + i] += src[i] * gain

static func _osc(shape: int, ph: float) -> float:
	match shape:
		0: return sin(ph * TAU)
		1: return 4.0 * absf(fposmod(ph, 1.0) - 0.5) - 1.0
		2: return 2.0 * fposmod(ph, 1.0) - 1.0
		_: return 1.0 if fposmod(ph, 1.0) < 0.5 else -1.0

## Swept oscillator with exponential decay.
static func tone(dur: float, f0: float, f1: float, shape: int = 0, decay: float = 6.0, vol: float = 0.6, attack: float = 0.004) -> PackedFloat32Array:
	var b := buf(dur)
	var n := b.size()
	var ph := 0.0
	for i in n:
		var t := float(i) / n
		var f := lerpf(f0, f1, t)
		ph += f / RATE
		var env := exp(-decay * t * dur) * minf(1.0, float(i) / (attack * RATE + 1.0))
		b[i] = _osc(shape, ph) * env * vol
	return b

static func partials(dur: float, base: float, ratios: Array, amps: Array, decay: float, vol: float = 0.5) -> PackedFloat32Array:
	var b := buf(dur)
	var n := b.size()
	for k in ratios.size():
		var f: float = base * float(ratios[k])
		if f > RATE * 0.45:
			continue
		var a: float = float(amps[k])
		var d := decay * (1.0 + 0.6 * k)
		for i in n:
			var t := float(i) / RATE
			b[i] += sin(TAU * f * t) * a * exp(-d * t) * vol
	for i in mini(n, 40):
		b[i] *= float(i) / 40.0
	return b

static func fm(dur: float, fc: float, ratio: float, index: float, decay: float, vol: float = 0.5) -> PackedFloat32Array:
	var b := buf(dur)
	for i in b.size():
		var t := float(i) / RATE
		var env := exp(-decay * t)
		b[i] = sin(TAU * fc * t + index * env * sin(TAU * fc * ratio * t)) * env * vol * minf(1.0, float(i) / 30.0)
	return b

static func noise(dur: float, decay: float, lp: float = 1.0, vol: float = 0.5, seed_v: int = 1) -> PackedFloat32Array:
	var b := buf(dur)
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	var y := 0.0
	for i in b.size():
		var t := float(i) / RATE
		y += (r.randf_range(-1.0, 1.0) - y) * lp
		b[i] = y * exp(-decay * t) * vol
	return b

static func highpass(s: PackedFloat32Array, a: float = 0.9) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(s.size())
	var px := 0.0
	var py := 0.0
	for i in s.size():
		py = a * (py + s[i] - px)
		px = s[i]
		o[i] = py
	return o

static func combine(parts: Array) -> PackedFloat32Array:
	var n := 0
	for p in parts:
		n = maxi(n, (p[0] as PackedFloat32Array).size() + int(p[1] * RATE))
	var b := PackedFloat32Array()
	b.resize(n)
	for p in parts:
		mix_into(b, p[0], int(p[1] * RATE), p[2])
	return b

# pentatonic notes used for brick chimes (C major pentatonic across two octaves)
const PENTA := [72, 74, 76, 79, 81, 84, 86, 88]

static func sfx(name: String) -> PackedFloat32Array:
	match name:
		"paddle":
			return combine([[tone(0.11, 210.0, 80.0, 0, 18.0, 0.8), 0.0, 1.0], [highpass(noise(0.02, 120.0, 0.7, 0.4, 2)), 0.0, 0.5]])
		"wall":
			return tone(0.05, 760.0, 600.0, 1, 40.0, 0.35)
		"hard":
			return combine([[tone(0.09, 140.0, 90.0, 0, 30.0, 0.7), 0.0, 1.0], [partials(0.2, 310.0, [1.0, 2.4], [0.4, 0.3], 14.0), 0.0, 0.5]])
		"tough":
			return combine([[tone(0.1, 190.0, 120.0, 0, 26.0, 0.8), 0.0, 1.0], [partials(0.25, 520.0, [1.0, 2.76, 5.4], [0.5, 0.35, 0.2], 14.0), 0.0, 0.6]])
		"steel":
			return partials(0.5, 410.0, [1.0, 2.76, 5.4, 8.93], [0.6, 0.45, 0.3, 0.2], 7.0, 0.55)
		"armor":
			return combine([[partials(0.6, 280.0, [1.0, 2.76, 5.4, 8.93], [0.6, 0.5, 0.35, 0.2], 6.0), 0.0, 0.8], [tone(0.1, 120.0, 70.0, 0, 24.0, 0.7), 0.0, 1.0]])
		"glass":
			return partials(0.45, 2300.0, [1.0, 1.51, 2.09, 2.7], [0.5, 0.4, 0.3, 0.2], 12.0, 0.4)
		"glass_break":
			return combine([[highpass(noise(0.35, 9.0, 0.9, 0.55, 5), 0.96), 0.0, 1.0], [partials(0.5, 3100.0, [1.0, 1.33, 1.8, 2.4], [0.4, 0.35, 0.3, 0.25], 9.0, 0.5), 0.0, 0.8]])
		"crystal":
			return combine([[fm(0.8, 880.0, 1.41, 3.0, 4.5, 0.5), 0.0, 1.0], [fm(0.6, 1320.0, 2.0, 2.0, 7.0, 0.3), 0.03, 0.7]])
		"explode":
			return combine([[noise(0.7, 5.5, 0.18, 0.9, 7), 0.0, 1.0], [tone(0.7, 110.0, 38.0, 0, 5.0, 0.9), 0.0, 1.0], [highpass(noise(0.15, 22.0, 0.8, 0.5, 9)), 0.0, 0.6]])
		"pickup":
			return combine([[fm(0.2, 660.0, 2.0, 1.2, 9.0, 0.5), 0.0, 1.0], [fm(0.2, 880.0, 2.0, 1.2, 9.0, 0.5), 0.07, 1.0], [fm(0.35, 1320.0, 2.0, 1.2, 7.0, 0.5), 0.14, 1.0]])
		"bad":
			return combine([[tone(0.18, 300.0, 200.0, 2, 8.0, 0.4), 0.0, 1.0], [tone(0.3, 200.0, 110.0, 2, 6.0, 0.4), 0.1, 1.0]])
		"laser":
			return tone(0.14, 2000.0, 380.0, 2, 14.0, 0.28, 0.001)
		"multi":
			return combine([[tone(0.4, 200.0, 900.0, 1, 4.0, 0.3), 0.0, 1.0], [fm(0.5, 523.0, 2.0, 1.5, 5.0, 0.4), 0.15, 1.0], [fm(0.5, 784.0, 2.0, 1.5, 5.0, 0.4), 0.2, 1.0]])
		"launch":
			return tone(0.2, 280.0, 760.0, 1, 7.0, 0.45)
		"lost":
			return combine([[tone(0.7, 420.0, 90.0, 1, 3.5, 0.5), 0.0, 1.0], [noise(0.4, 7.0, 0.1, 0.3, 4), 0.0, 1.0]])
		"complete":
			var parts := []
			for i in 6:
				parts.append([fm(0.5, hz(72 + [0, 4, 7, 12, 16, 19][i]), 2.0, 1.4, 4.0, 0.45), 0.09 * i, 1.0])
			parts.append([fm(1.2, hz(84), 2.0, 1.2, 2.5, 0.5), 0.55, 1.0])
			return combine(parts)
		"fail":
			return combine([[fm(0.9, hz(57), 1.0, 2.0, 2.5, 0.6), 0.0, 1.0], [fm(1.0, hz(53), 1.0, 2.0, 2.2, 0.6), 0.35, 1.0], [fm(1.4, hz(48), 1.0, 2.0, 1.8, 0.6), 0.7, 1.0]])
		"boss_hit":
			return combine([[tone(0.25, 150.0, 55.0, 0, 9.0, 0.9), 0.0, 1.0], [partials(0.4, 220.0, [1.0, 2.5, 4.1], [0.5, 0.4, 0.3], 8.0), 0.0, 0.7], [noise(0.12, 25.0, 0.4, 0.5, 3), 0.0, 1.0]])
		"boss_dead":
			return combine([[noise(1.6, 2.2, 0.12, 0.9, 11), 0.0, 1.0], [tone(1.6, 90.0, 30.0, 0, 1.8, 0.9), 0.0, 1.0], [tone(0.8, 600.0, 100.0, 2, 3.0, 0.3), 0.0, 1.0]])
		"boss_fire":
			return tone(0.16, 380.0, 150.0, 3, 12.0, 0.25)
		"click":
			return combine([[tone(0.05, 900.0, 700.0, 0, 40.0, 0.4), 0.0, 1.0], [tone(0.07, 1350.0, 1200.0, 0, 35.0, 0.25), 0.02, 1.0]])
		"back":
			return tone(0.08, 600.0, 380.0, 0, 30.0, 0.4)
		"combo":
			return fm(0.5, 1568.0, 2.0, 1.4, 6.0, 0.4)
		"magnet":
			return tone(0.25, 300.0, 600.0, 0, 8.0, 0.4)
		"shield":
			return combine([[tone(0.25, 900.0, 300.0, 2, 10.0, 0.3), 0.0, 1.0], [highpass(noise(0.12, 20.0, 0.8, 0.3, 6)), 0.0, 1.0]])
		"life":
			return combine([[fm(0.3, hz(79), 2.0, 1.0, 6.0, 0.5), 0.0, 1.0], [fm(0.3, hz(84), 2.0, 1.0, 6.0, 0.5), 0.1, 1.0], [fm(0.5, hz(91), 2.0, 1.0, 5.0, 0.5), 0.2, 1.0]])
		"hurt":
			return combine([[noise(0.25, 10.0, 0.25, 0.7, 8), 0.0, 1.0], [tone(0.3, 160.0, 60.0, 2, 9.0, 0.5), 0.0, 1.0]])
		"phase":
			return combine([[tone(0.6, 100.0, 400.0, 2, 3.0, 0.4), 0.0, 1.0], [noise(0.5, 4.0, 0.3, 0.4, 13), 0.0, 1.0]])
	if name.begins_with("brick_"):
		var i := int(name.substr(6))
		var m: int = PENTA[clampi(i, 0, 7)]
		return combine([[fm(0.28, hz(m), 2.0, 1.0, 11.0, 0.5), 0.0, 1.0], [tone(0.04, 1800.0, 900.0, 1, 60.0, 0.15), 0.0, 1.0]])
	return tone(0.05, 440.0, 440.0)

const NAMES: Array[String] = ["paddle", "wall", "hard", "tough", "steel", "armor", "glass", "glass_break", "crystal", "explode", "pickup", "bad", "laser", "multi", "launch", "lost", "complete", "fail", "boss_hit", "boss_dead", "boss_fire", "click", "back", "combo", "magnet", "shield", "life", "hurt", "phase", "brick_0", "brick_1", "brick_2", "brick_3", "brick_4", "brick_5", "brick_6", "brick_7"]
