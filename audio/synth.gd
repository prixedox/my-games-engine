class_name Synth
extends RefCounted
## Building blocks for sounds made in code: noise, oscillators, envelopes and filters on
## mono sample buffers (floats, -1 to 1, at RATE). Every function returns a new buffer.

## Low enough to keep boot-time synthesis cheap; the game's sounds sit well below 11 kHz.
const RATE := 22050


static func frames(seconds: float) -> int:
	return int(seconds * RATE)


static func silence(seconds: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(frames(seconds))
	return out


## White noise from `rng`, so the same seed always gives the same samples.
static func noise(seconds: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := silence(seconds)
	for i in out.size():
		out[i] = rng.randf() * 2.0 - 1.0
	return out


## A sum of sines at `partials` (Hz) with `gains`: bells, rings and tones.
static func partials(seconds: float, freqs: Array, gains: Array) -> PackedFloat32Array:
	var out := silence(seconds)
	for k in freqs.size():
		var step: float = TAU * freqs[k] / RATE
		var g: float = gains[k]
		for i in out.size():
			out[i] += sin(step * i) * g
	return out


## A pitch curve (Hz per sample) gliding exponentially from `from_hz` to `to_hz` over
## `glide_s`, then holding: the input to `sine` and `saw`.
static func glide(seconds: float, from_hz: float, to_hz: float, glide_s: float) -> PackedFloat32Array:
	var out := silence(seconds)
	var g := maxi(frames(glide_s), 1)
	var ratio := pow(to_hz / from_hz, 1.0 / g)
	var hz := from_hz
	for i in out.size():
		out[i] = hz
		if i < g:
			hz *= ratio
	return out


## A sine following the pitch curve `hz` (Hz per sample).
static func sine(hz: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(hz.size())
	var phase := 0.0
	for i in hz.size():
		out[i] = sin(phase)
		phase = fmod(phase + TAU * hz[i] / RATE, TAU)
	return out


## A sawtooth following the pitch curve `hz`, with its jumps smoothed (polyBLEP) so the
## harmonics above RATE / 2 do not fold back as a whistle: horns, sirens, chords, barks.
static func saw(hz: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(hz.size())
	var t := 0.0
	for i in hz.size():
		var dt := hz[i] / RATE
		var v := 2.0 * t - 1.0
		if t < dt:
			var x := t / dt
			v -= x + x - x * x - 1.0
		elif t > 1.0 - dt:
			var x := (t - 1.0) / dt
			v -= x * x + x + x + 1.0
		out[i] = v
		t += dt
		if t >= 1.0:
			t -= 1.0
	return out


## A pitch curve holding `hz` for `seconds`.
static func steady(seconds: float, hz: float) -> PackedFloat32Array:
	var out := silence(seconds)
	out.fill(hz)
	return out


## Multiplies by an envelope that rises over `attack_s` and then decays with time
## constant `tau_s` (the level falls to 37 % every `tau_s`).
static func envelope(src: PackedFloat32Array, attack_s: float, tau_s: float) -> PackedFloat32Array:
	var out := src.duplicate()
	var a := maxi(frames(attack_s), 1)
	var k := exp(-1.0 / maxf(tau_s * RATE, 1.0))
	var level := 1.0
	for i in out.size():
		if i < a:
			out[i] *= float(i) / a
		else:
			out[i] *= level
			level *= k
	return out


## Multiplies by a smooth bell (sin^2) over the whole buffer: swells and whooshes.
static func bell(src: PackedFloat32Array) -> PackedFloat32Array:
	var out := src.duplicate()
	var n := out.size()
	for i in n:
		var s := sin(PI * i / n)
		out[i] *= s * s
	return out


## One-pole lowpass: gentle 6 dB per octave above `cutoff_hz`.
static func lowpass(src: PackedFloat32Array, cutoff_hz: float) -> PackedFloat32Array:
	var out := src.duplicate()
	var a := 1.0 - exp(-TAU * cutoff_hz / RATE)
	var y := 0.0
	for i in out.size():
		y += a * (out[i] - y)
		out[i] = y
	return out


## One-pole highpass: the input minus its lowpass.
static func highpass(src: PackedFloat32Array, cutoff_hz: float) -> PackedFloat32Array:
	var out := src.duplicate()
	var a := 1.0 - exp(-TAU * cutoff_hz / RATE)
	var y := 0.0
	for i in out.size():
		y += a * (out[i] - y)
		out[i] -= y
	return out


## Resonant band-pass (state-variable filter) whose centre moves from `from_hz` through
## `peak_hz` (halfway) to `to_hz`: wind past a swung bat, tyre whine, a dog's bark.
static func bandpass(src: PackedFloat32Array, from_hz: float, peak_hz: float, to_hz: float, q: float) -> PackedFloat32Array:
	var out := src.duplicate()
	var n := out.size()
	var low := 0.0
	var band := 0.0
	var damp := 1.0 / q
	var f := 0.0
	for i in n:
		# The coefficient only needs to move every 32 samples.
		if i % 32 == 0:
			var t := float(i) / n
			var hz := lerpf(from_hz, peak_hz, t * 2.0) if t < 0.5 else lerpf(peak_hz, to_hz, t * 2.0 - 1.0)
			f = 2.0 * sin(PI * minf(hz, RATE / 6.0) / RATE)
		low += f * band
		var high := out[i] - low - damp * band
		band += f * high
		out[i] = band
	return out


## Feedback echo: what a gunshot does between panel blocks.
static func echo(src: PackedFloat32Array, delay_s: float, feedback: float, wet: float) -> PackedFloat32Array:
	var d := maxi(frames(delay_s), 1)
	var line := src.duplicate()
	for i in range(d, line.size()):
		line[i] += line[i - d] * feedback
	var out := src.duplicate()
	for i in range(d, out.size()):
		out[i] += line[i - d] * wet
	return out


## `b` scaled by `gain` added into a copy of `a` from `at_s` on; grows to fit.
static func mix(a: PackedFloat32Array, b: PackedFloat32Array, gain := 1.0, at_s := 0.0) -> PackedFloat32Array:
	var out := a.duplicate()
	var start := frames(at_s)
	if out.size() < start + b.size():
		out.resize(start + b.size())
	for i in b.size():
		out[start + i] += b[i] * gain
	return out


## Soft saturation: rounds off peaks the way an overdriven speaker or exhaust does.
static func drive(src: PackedFloat32Array, amount: float) -> PackedFloat32Array:
	var out := src.duplicate()
	var norm := 1.0 / tanh(amount)
	for i in out.size():
		out[i] = tanh(out[i] * amount) * norm
	return out


## Scaled so the loudest sample is `peak` (silence stays silence).
static func normalize(src: PackedFloat32Array, peak: float) -> PackedFloat32Array:
	var top := 0.0
	for v in src:
		top = maxf(top, absf(v))
	var out := src.duplicate()
	if top == 0.0:
		return out
	var g := peak / top
	for i in out.size():
		out[i] *= g
	return out


## A seamless loop: the last `fade_s` is cross-faded into the start and dropped, so the
## wrap has no click. The result is `fade_s` shorter.
static func loop_seam(src: PackedFloat32Array, fade_s: float) -> PackedFloat32Array:
	var f := frames(fade_s)
	var n := src.size() - f
	var out := src.slice(0, n)
	for i in f:
		var t := float(i) / f
		out[i] = src[i] * t + src[n + i] * (1.0 - t)
	return out


## 16-bit mono PCM at RATE; loops forward over the whole buffer when `loop` is set.
static func to_stream(src: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var pcm := PackedByteArray()
	pcm.resize(src.size() * 2)
	for i in src.size():
		pcm.encode_s16(i * 2, int(clampf(src[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = pcm
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = src.size()
	return wav
