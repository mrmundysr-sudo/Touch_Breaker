class_name Music
extends RefCounted
## Procedural music: each sector gets its own generated loop (key, scale, tempo, groove, hook).
## Rendered once (background thread) from synthesized instrument notes, then cached on disk.

const VERSION := 3
const BARS := 8

# root midi, scale, bpm, chord degrees (per 2 bars), drum style (0 ambient, 1 four-floor, 2 break, 3 halftime), arp pattern id
const CFG: Array = [
	{"root": 57, "scale": [0, 2, 3, 5, 7, 8, 10], "bpm": 104, "prog": [0, 5, 3, 4], "drums": 3, "arp": 0},
	{"root": 52, "scale": [0, 1, 4, 5, 7, 8, 10], "bpm": 118, "prog": [0, 5, 6, 4], "drums": 2, "arp": 1},
	{"root": 55, "scale": [0, 2, 4, 6, 7, 9, 11], "bpm": 100, "prog": [0, 3, 4, 0], "drums": 0, "arp": 2},
	{"root": 50, "scale": [0, 2, 3, 5, 7, 9, 10], "bpm": 96, "prog": [0, 3, 6, 4], "drums": 3, "arp": 0},
	{"root": 53, "scale": [0, 2, 3, 5, 7, 8, 11], "bpm": 112, "prog": [0, 5, 3, 6], "drums": 2, "arp": 3},
	{"root": 60, "scale": [0, 2, 4, 6, 7, 9, 11], "bpm": 92, "prog": [0, 4, 5, 3], "drums": 0, "arp": 2},
	{"root": 49, "scale": [0, 2, 3, 5, 7, 8, 10], "bpm": 128, "prog": [0, 6, 5, 4], "drums": 1, "arp": 1},
	{"root": 51, "scale": [0, 2, 4, 5, 7, 9, 10], "bpm": 124, "prog": [0, 4, 5, 3], "drums": 1, "arp": 3},
	{"root": 54, "scale": [0, 2, 3, 5, 7, 8, 10], "bpm": 108, "prog": [0, 2, 5, 4], "drums": 2, "arp": 0},
	{"root": 55, "scale": [0, 2, 4, 5, 7, 9, 11], "bpm": 120, "prog": [0, 4, 5, 3], "drums": 1, "arp": 1},
	{"root": 57, "scale": [0, 2, 3, 5, 7, 8, 10], "bpm": 84, "prog": [0, 5, 3, 4], "drums": 0, "arp": 2},   # title
]
const ARP_PATTERNS: Array = [[0, 2, 1, 2, 0, 2, 1, 2], [0, 1, 2, 1, 2, 1, 2, 3], [0, 2, 3, 2, 1, 2, 3, 2], [0, 0, 2, 1, 0, 2, 3, 1]]

static var _note_cache: Dictionary = {}

static func _note(inst: int, midi: int) -> PackedFloat32Array:
	var key := inst * 1000 + midi
	if _note_cache.has(key):
		return _note_cache[key]
	var f := Synth.hz(midi)
	var b: PackedFloat32Array
	match inst:
		0:    # bass: saw + sub, pluck envelope
			b = Synth.combine([[Synth.tone(0.42, f, f, 2, 7.0, 0.3), 0.0, 1.0], [Synth.tone(0.42, f, f, 0, 5.0, 0.55), 0.0, 1.0]])
		1:    # pluck arp
			b = Synth.combine([[Synth.tone(0.26, f, f, 1, 11.0, 0.4), 0.0, 1.0], [Synth.fm(0.26, f, 3.0, 0.8, 18.0, 0.25), 0.0, 1.0]])
		2:    # pad: detuned soft saws, slow envelope
			b = Synth.buf(2.6)
			for dt in [0.994, 1.006]:
				var ph := 0.0
				for i in b.size():
					ph += f * dt / Synth.RATE
					var t := float(i) / Synth.RATE
					var env := minf(t / 0.5, 1.0) * exp(-0.9 * maxf(t - 0.8, 0.0))
					b[i] += (sin(ph * TAU) + 0.35 * sin(ph * TAU * 2.0) + 0.15 * sin(ph * TAU * 3.0)) * env * 0.11
		3:    # lead bell
			b = Synth.combine([[Synth.fm(0.7, f, 2.0, 1.6, 4.5, 0.4), 0.0, 1.0]])
		4:    # kick
			b = Synth.combine([[Synth.tone(0.28, 150.0, 42.0, 0, 11.0, 0.95), 0.0, 1.0], [Synth.highpass(Synth.noise(0.015, 100.0, 0.8, 0.5, 2)), 0.0, 0.5]])
		5:    # snare
			b = Synth.combine([[Synth.noise(0.2, 16.0, 0.55, 0.55, 3), 0.0, 1.0], [Synth.tone(0.12, 220.0, 150.0, 0, 22.0, 0.5), 0.0, 1.0]])
		_:    # hat
			b = Synth.highpass(Synth.noise(0.06, 55.0, 0.9, 0.35, 4), 0.97)
	_note_cache[key] = b
	return b

static func render(track: int) -> PackedFloat32Array:
	var c: Dictionary = CFG[clampi(track, 0, CFG.size() - 1)]
	var root: int = c["root"]
	var scale: Array = c["scale"]
	var bpm: float = c["bpm"]
	var sixteenth := 60.0 / bpm / 4.0
	var steps := BARS * 16
	var total := int(sixteenth * steps * Synth.RATE)
	var out := PackedFloat32Array()
	out.resize(total + Synth.RATE * 3)      # tail room; folded back for seamless looping
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234 + track * 77
	var prog: Array = c["prog"]
	var style: int = c["drums"]
	var arp: Array = ARP_PATTERNS[c["arp"]]
	# melody: a seeded pentatonic walk over bars 4-7 (and a lighter echo in 0-3)
	var melody: Array = []
	var deg := 4
	for i in 32:
		deg = clampi(deg + rng.randi_range(-2, 2), 0, 9)
		melody.append(deg)
	for s in steps:
		var bar := s / 16
		var st := s % 16
		var t_off := int(s * sixteenth * Synth.RATE)
		var chord_deg: int = prog[(bar / 2) % prog.size()]
		var chord := []
		for k in [0, 2, 4]:
			var d: int = chord_deg + k
			chord.append(root + scale[d % 7] + 12 * (d / 7))
		# pad on chord changes
		if st == 0 and bar % 2 == 0:
			for n in chord:
				Synth.mix_into(out, _note(2, n), t_off, 0.55)
		# bass
		var bass_note: int = chord[0] - 12
		if style == 0:
			if st == 0 or st == 8:
				Synth.mix_into(out, _note(0, bass_note), t_off, 0.55)
		else:
			if st % 4 == 0 or (style == 2 and st == 10):
				Synth.mix_into(out, _note(0, bass_note + (12 if st == 12 and bar % 2 == 1 else 0)), t_off, 0.55)
		# arp
		if (c["arp"] != 2 or st % 2 == 0):
			var ai: int = arp[st % 8]
			var an: int = chord[ai % 3] + 12 * (1 + (1 if (st / 8 == 1 and bar % 4 >= 2) else 0))
			var vel := 0.34 if st % 4 == 0 else 0.22
			if bar >= 2:
				Synth.mix_into(out, _note(1, an), t_off, vel)
		# lead hook
		if bar >= 4 and st % 4 == 0 and rng.randf() < 0.7:
			var md: int = melody[(bar * 4 + st / 4) % melody.size()]
			var mn: int = root + 12 + scale[md % 7] + 12 * (md / 7)
			Synth.mix_into(out, _note(3, mn), t_off, 0.3)
		elif bar < 4 and st == 0 and bar % 2 == 1:
			var md2: int = melody[bar]
			Synth.mix_into(out, _note(3, root + 12 + scale[md2 % 7] + 12 * (md2 / 7)), t_off, 0.2)
		# drums
		if style == 1:
			if st % 4 == 0:
				Synth.mix_into(out, _note(4, 0), t_off, 0.85)
			if st % 8 == 4:
				Synth.mix_into(out, _note(5, 0), t_off, 0.4)
			if st % 2 == 1:
				Synth.mix_into(out, _note(6, 0), t_off, 0.35)
		elif style == 2:
			if st == 0 or st == 6 or st == 10:
				Synth.mix_into(out, _note(4, 0), t_off, 0.8)
			if st == 4 or st == 12:
				Synth.mix_into(out, _note(5, 0), t_off, 0.42)
			if st % 2 == 0:
				Synth.mix_into(out, _note(6, 0), t_off, 0.28)
		elif style == 3:
			if st == 0:
				Synth.mix_into(out, _note(4, 0), t_off, 0.7)
			if st == 8:
				Synth.mix_into(out, _note(5, 0), t_off, 0.32)
			if st % 4 == 2 and bar >= 2:
				Synth.mix_into(out, _note(6, 0), t_off, 0.22)
	# fold the tail back over the start for a seamless loop
	var res := PackedFloat32Array()
	res.resize(total)
	for i in total:
		res[i] = out[i]
	for i in out.size() - total:
		if i < total:
			res[i] += out[total + i]
	# gentle saturation + normalise + short loop-edge fade-free
	var peak := 0.001
	for i in total:
		res[i] = tanh(res[i] * 1.2)
		peak = maxf(peak, absf(res[i]))
	var g := 0.82 / peak
	for i in total:
		res[i] *= g
	return res
