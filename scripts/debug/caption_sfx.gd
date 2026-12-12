class_name CaptionSfx
extends RefCounted
## Synthesised trailer sound design for captions: a swoop (band-passed noise
## sweeping up in pitch and across the stereo field) as text flies in, and a
## thud (sub-bass drop with a hard transient and a short dark tail) as it
## lands. Every call makes a slightly different take. Plays on the SFX bus.

const RATE := 48000

## A whoosh `dur` seconds long that peaks at its end (the landing).
static func swoop(dur: float, weight: float = 1.0, take: int = 0) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = take
	var n := int(dur * RATE) + int(0.12 * RATE)
	var data := PackedByteArray()
	data.resize(n * 4)
	# State-variable band-pass, one per channel (decorrelated noise).
	var lp := [0.0, 0.0]
	var bp := [0.0, 0.0]
	var f_lo := rng.randf_range(260.0, 380.0)
	var f_hi := rng.randf_range(2600.0, 3600.0) / sqrt(maxf(0.6, weight))
	var pan_from := rng.randf_range(-0.8, -0.4) * (1.0 if rng.randf() < 0.5 else -1.0)
	for i in n:
		var t := float(i) / RATE
		var k := clampf(t / dur, 0.0, 1.0)
		# Rises like something rushing toward you, cut sharply at the landing.
		var env := pow(k, 2.2) * (1.0 if t <= dur else exp(-(t - dur) * 60.0))
		var f := lerpf(f_lo, f_hi, pow(k, 1.6))
		var fc := 2.0 * sin(PI * f / RATE)
		var q := 0.55
		var pan := lerpf(pan_from, 0.0, pow(k, 0.7))
		var out := [0.0, 0.0]
		for ch in 2:
			var x := rng.randf_range(-1.0, 1.0)
			var hp: float = x - lp[ch] - q * bp[ch]
			bp[ch] = bp[ch] + fc * hp
			lp[ch] = lp[ch] + fc * bp[ch]
			out[ch] = bp[ch] * 0.9 + lp[ch] * 0.25 * weight
		var l: float = out[0] * env * (1.0 - maxf(0.0, pan)) * 0.55
		var r: float = out[1] * env * (1.0 + minf(0.0, pan)) * 0.55
		data.encode_s16(i * 4, int(clampf(l, -1.0, 1.0) * 32767.0))
		data.encode_s16(i * 4 + 2, int(clampf(r, -1.0, 1.0) * 32767.0))
	return _wav(data)

## A heavy landing. `weight` 0.5 (word stamp) .. 1.5 (title slam).
static func thud(weight: float = 1.0, take: int = 0) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = take + 7
	var dur := 0.55 + 0.5 * weight
	var n := int(dur * RATE)
	var data := PackedByteArray()
	data.resize(n * 4)
	var f0 := rng.randf_range(78.0, 92.0) / sqrt(weight)
	var f1 := f0 * 0.42
	var phase := 0.0
	var lp := 0.0
	var tail := [0.0, 0.0]
	for i in n:
		var t := float(i) / RATE
		# Body: a sine that drops in pitch, with a little harmonic grit.
		var f := f1 + (f0 - f1) * exp(-t * 18.0)
		phase += TAU * f / RATE
		var body := (sin(phase) + 0.25 * sin(phase * 2.0) + 0.1 * sin(phase * 3.0)) * exp(-t * (5.5 / weight))
		# Transient: a short burst of low-passed noise (the impact).
		var x := rng.randf_range(-1.0, 1.0)
		lp += (x - lp) * 0.18
		var hit := lp * exp(-t * 90.0) * 2.2
		# Click on the very first milliseconds for definition.
		var click := x * exp(-t * 900.0) * 0.5
		var mono := (body * 0.9 + hit + click) * minf(1.0, t * 2000.0)
		var out := [0.0, 0.0]
		for ch in 2:
			# Dark rumble tail, slightly different per side for width.
			var y := rng.randf_range(-1.0, 1.0)
			tail[ch] = tail[ch] + (y - tail[ch]) * 0.02
			out[ch] = mono + tail[ch] * exp(-t * 4.0) * 1.6 * weight
		data.encode_s16(i * 4, int(clampf(out[0] * 0.8, -1.0, 1.0) * 32767.0))
		data.encode_s16(i * 4 + 2, int(clampf(out[1] * 0.8, -1.0, 1.0) * 32767.0))
	return _wav(data)

static func _wav(data: PackedByteArray) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.stereo = true
	w.mix_rate = RATE
	w.data = data
	return w

## Plays a stream once on the SFX bus (the node frees itself).
static func play(parent: Node, stream: AudioStream, db: float = 0.0) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = "SFX"
	p.volume_db = db
	parent.add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
