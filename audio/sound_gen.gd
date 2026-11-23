class_name SoundGen
extends RefCounted
## Recipes for every sound in the game, built from Synth parts. make(name, seed) gives
## the same samples for the same seed; SoundBank caches the results as streams.

## Sounds made to loop seamlessly (engines, sirens, beds); the rest play once.
const LOOPS: Array[StringName] = [&"engine_four", &"engine_two", &"tyre_squeal", &"siren", &"traffic", &"rain", &"crickets"]
const NAMES: Array[StringName] = [
	&"shot_pistol", &"shot_shotgun", &"shot_vosa", &"shot_samopal", &"shot_sokol", &"shot_bolt_rifle",
	&"reload_pistol", &"reload_shotgun", &"reload_vosa", &"reload_samopal", &"reload_sokol", &"reload_bolt_rifle",
	&"swing_bat", &"swing_fists", &"swing_knife", &"hit_punch", &"hit_bat",
	&"impact_dust", &"impact_metal", &"impact_flesh",
	&"engine_four", &"engine_two", &"tyre_squeal", &"crash_light", &"crash_heavy",
	&"door_open", &"door_close", &"siren",
	&"step_asphalt", &"step_pavement", &"step_grass", &"step_dirt", &"step_rock", &"step_snow", &"step_metal", &"step_water",
	&"traffic", &"rain", &"crickets", &"bird", &"dog", &"tram_bell", &"train",
	&"explosion", &"glass_break",
	&"click", &"till", &"sting_title", &"sting_won", &"sting_failed", &"sting_killed", &"sting_caught",
]
## The engine loops' firing rates: one combustion pulse per period, and the crankshaft
## speed it stands for. Both divide RATE exactly, so the loop is a whole number of pulses.
const FOUR_FIRE_HZ := 50.0
const FOUR_BASE_RPM := 1500.0
const TWO_FIRE_HZ := 45.0
const TWO_BASE_RPM := 1350.0
## The siren's two tones: a fourth apart, half a second each.
const SIREN_LOW_HZ := 440.0
const SIREN_HIGH_HZ := 588.0
const SIREN_HALF_S := 0.5


static func make(name: StringName, seed: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	match name:
		&"shot_pistol": return _gunshot(rng, 0.6, 3000.0, Vector2(190, 60), 0.045, 0.6, 0.12, 0.11)
		&"shot_shotgun": return _gunshot(rng, 1.1, 1300.0, Vector2(120, 38), 0.12, 1.2, 0.3, 0.15)
		&"shot_vosa": return _vosa(rng)
		&"explosion": return _explosion(rng)
		&"glass_break": return _glass_break(rng)
		# A rifle round: a harder crack and a longer, lower boom than the pistol's.
		&"shot_samopal": return _gunshot(rng, 0.9, 2400.0, Vector2(150, 45), 0.07, 1.0, 0.2, 0.18)
		# A heavier pistol round than the P91's: a little lower and longer.
		&"shot_sokol": return _gunshot(rng, 0.7, 2600.0, Vector2(170, 52), 0.055, 0.75, 0.15, 0.13)
		# A full-power rifle round: the hardest crack and the longest tail of all.
		&"shot_bolt_rifle": return _gunshot(rng, 1.3, 2200.0, Vector2(130, 40), 0.09, 1.3, 0.28, 0.22)
		&"reload_sokol": return _reload(rng, 1.8, [[0.15, 3000.0], [1.0, 2200.0], [1.4, 2600.0], [1.55, 2400.0]], [0.35])
		# Five rounds pressed in one by one, then the bolt run home.
		&"reload_bolt_rifle": return _reload(rng, 3.0, [[0.3, 1800.0], [0.8, 2900.0], [1.2, 2900.0], [1.6, 2900.0], [2.0, 2900.0], [2.4, 2900.0], [2.8, 1700.0]], [0.4])
		&"reload_pistol": return _reload(rng, 1.6, [[0.15, 3200.0], [0.9, 2300.0], [1.25, 2700.0], [1.38, 2500.0]], [0.3])
		&"reload_shotgun": return _reload(rng, 2.4, [[0.2, 2000.0], [1.1, 2600.0], [1.55, 2600.0], [2.1, 1700.0]], [0.5])
		&"reload_samopal": return _reload(rng, 2.0, [[0.25, 2200.0], [1.0, 1900.0], [1.45, 2500.0], [1.7, 2300.0]], [0.4, 1.6])
		&"reload_vosa": return _reload(rng, 1.4, [[0.2, 2800.0], [0.8, 2100.0], [1.1, 3000.0], [1.2, 2400.0]], [0.35])
		&"swing_bat": return Synth.normalize(Synth.bell(Synth.bandpass(Synth.noise(0.35, rng), 300.0, 1100.0, 380.0, 2.5)), 0.6)
		&"swing_knife": return Synth.normalize(Synth.bell(Synth.bandpass(Synth.noise(0.15, rng), 1500.0, 3500.0, 2000.0, 2.0)), 0.35)
		&"swing_fists": return Synth.normalize(Synth.bell(Synth.bandpass(Synth.noise(0.2, rng), 600.0, 1600.0, 700.0, 2.0)), 0.4)
		&"hit_punch": return _hit(rng, Vector2(140, 55), 0.035, [], 0.9)
		&"hit_bat": return _hit(rng, Vector2(110, 45), 0.05, [620.0, 1010.0, 1830.0], 0.95)
		&"impact_dust": return _impact_dust(rng)
		&"impact_metal": return _impact_metal(rng)
		&"impact_flesh": return _impact_flesh(rng)
		&"engine_four": return _engine(rng, FOUR_FIRE_HZ, [1.0, 0.82, 0.94, 0.78], 120.0, 0.004, 0.35, 900.0, 1.6)
		&"engine_two": return _engine(rng, TWO_FIRE_HZ, [1.0, 0.68], 260.0, 0.0025, 1.0, 2400.0, 2.8)
		&"tyre_squeal": return _squeal(rng)
		&"crash_light": return _crash(rng, 0.45, Vector2(120, 60), 0.05, 0.08, 0)
		&"crash_heavy": return _crash(rng, 0.9, Vector2(90, 35), 0.12, 0.25, 7)
		&"door_open": return _door_open(rng)
		&"door_close": return _door_close(rng)
		&"siren": return _siren()
		&"step_asphalt": return _step(rng, 1900.0, 0.0)
		&"step_pavement": return _step(rng, 1500.0, 0.3)
		&"step_grass": return _step_grass(rng)
		&"step_dirt": return _step(rng, 1100.0, 0.7)
		&"step_rock": return _step(rng, 2500.0, 0.15)
		&"step_snow": return _step_snow(rng)
		&"step_metal": return _step_metal(rng)
		&"step_water": return _step_water(rng)
		&"traffic": return _traffic(rng)
		&"rain": return _rain(rng)
		&"crickets": return _crickets()
		&"bird": return _bird(rng)
		&"dog": return _dog(rng)
		&"tram_bell": return _tram_bell()
		&"train": return _train(rng)
		&"click": return _ui_click(rng)
		&"till": return _till(rng)
		&"sting_title": return _sting_title()
		&"sting_won": return _sting_won()
		&"sting_failed": return _sting_failed()
		&"sting_killed": return _sting_killed(rng)
		&"sting_caught": return _sting_caught(rng)
	push_error("SoundGen.make: unknown sound '%s', expected one of %s" % [name, NAMES])
	return PackedFloat32Array()


## A sharp click with a short metallic ring at `hz`: triggers, latches, magazines.
static func _click(rng: RandomNumberGenerator, hz: float) -> PackedFloat32Array:
	var snap := Synth.envelope(Synth.highpass(Synth.noise(0.04, rng), 2000.0), 0.0003, 0.002)
	var ring := Synth.envelope(Synth.partials(0.04, [hz, hz * 1.53], [1.0, 0.5]), 0.0005, 0.007)
	return Synth.mix(snap, ring, 0.6)


## A thump: a sine falling from `pitch.x` to `pitch.y` Hz that dies away over `tau`.
static func _thump(seconds: float, pitch: Vector2, tau: float) -> PackedFloat32Array:
	return Synth.envelope(Synth.sine(Synth.glide(seconds, pitch.x, pitch.y, tau * 2.0)), 0.001, tau)


## A gun's report: a supersonic crack, the muzzle blast (noise below `body_hz` plus a
## falling `thump` at `thump_gain`), a low tail and a slap back off the nearest wall.
static func _gunshot(rng: RandomNumberGenerator, seconds: float, body_hz: float, thump: Vector2, thump_tau: float, thump_gain: float, tail_tau: float, echo_s: float) -> PackedFloat32Array:
	var crack := Synth.envelope(Synth.highpass(Synth.noise(0.03, rng), 1800.0), 0.0002, 0.004)
	var blast := Synth.envelope(Synth.lowpass(Synth.noise(seconds * 0.5, rng), body_hz), 0.0005, thump_tau * 0.6)
	var tail := Synth.envelope(Synth.lowpass(Synth.noise(seconds, rng), body_hz * 0.25), 0.015, tail_tau)
	var out := Synth.mix(blast, crack, 0.9)
	out = Synth.mix(out, _thump(seconds * 0.5, thump, thump_tau), thump_gain)
	out = Synth.mix(out, tail, 0.35)
	out = Synth.echo(out, echo_s, 0.3, 0.35)
	return Synth.normalize(Synth.drive(out, 2.5), 0.95)


## A grenade: a sharp crack over a deep boom that rolls off the buildings for a second.
static func _explosion(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var crack := Synth.envelope(Synth.highpass(Synth.noise(0.05, rng), 1800.0), 0.0005, 0.01)
	var boom := Synth.envelope(Synth.lowpass(Synth.noise(1.8, rng), 260.0), 0.004, 0.45)
	var out := Synth.mix(boom, crack, 0.6)
	out = Synth.mix(out, _thump(0.9, Vector2(70, 28), 0.25), 1.2)
	out = Synth.echo(out, 0.18, 0.35, 0.35)
	return Synth.normalize(Synth.drive(out, 1.8), 0.95)


## A bottle bursting: a bright shatter of glass and the soft whump of petrol catching.
static func _glass_break(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var shatter := Synth.envelope(Synth.bandpass(Synth.noise(0.4, rng), 2500.0, 5200.0, 9000.0, 1.5), 0.001, 0.08)
	var whump := Synth.envelope(Synth.lowpass(Synth.noise(1.0, rng), 400.0), 0.05, 0.3)
	var out := Synth.mix(shatter, whump, 0.7, 0.05)
	for k in 5:
		out = Synth.mix(out, _click(rng, rng.randf_range(4000.0, 7000.0)), 0.4, rng.randf_range(0.02, 0.2))
	return Synth.normalize(out, 0.8)


## The Vosa's short, bright report with the bolt slapping home right after.
static func _vosa(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var crack := Synth.envelope(Synth.highpass(Synth.noise(0.02, rng), 2500.0), 0.0002, 0.003)
	var blast := Synth.envelope(Synth.bandpass(Synth.noise(0.12, rng), 1900.0, 1700.0, 1500.0, 1.4), 0.0005, 0.018)
	var tail := Synth.envelope(Synth.lowpass(Synth.noise(0.3, rng), 500.0), 0.01, 0.05)
	var out := Synth.mix(blast, crack, 0.8)
	out = Synth.mix(out, _thump(0.12, Vector2(230, 90), 0.022), 0.9)
	out = Synth.mix(out, tail, 0.3)
	out = Synth.mix(out, _click(rng, 3100.0), 0.35, 0.035)
	out = Synth.echo(out, 0.07, 0.2, 0.2)
	return Synth.normalize(Synth.drive(out, 2.2), 0.9)


## A reload `seconds` long: `clicks` ([time, ring Hz]) for catches, magazines and the
## slide, and a scrape of metal on metal at each of `slides` (times).
static func _reload(rng: RandomNumberGenerator, seconds: float, clicks: Array, slides: Array) -> PackedFloat32Array:
	var out := Synth.silence(seconds)
	for c: Array in clicks:
		out = Synth.mix(out, _click(rng, c[1]), rng.randf_range(0.7, 1.0), c[0])
	for at: float in slides:
		var scrape := Synth.bell(Synth.bandpass(Synth.noise(0.12, rng), 1400.0, 2200.0, 1800.0, 3.0))
		out = Synth.mix(out, scrape, 0.3, at)
	return Synth.normalize(out, 0.6)


## A blow landing: a body thump, a slap of skin or cloth, and for a bat a wooden knock
## ringing at `knock` (Hz partials).
static func _hit(rng: RandomNumberGenerator, pitch: Vector2, tau: float, knock: Array, peak: float) -> PackedFloat32Array:
	var out := _thump(0.25, pitch, tau)
	out = Synth.mix(out, Synth.envelope(Synth.lowpass(Synth.noise(0.1, rng), 900.0), 0.0005, 0.015), 0.7)
	out = Synth.mix(out, Synth.envelope(Synth.highpass(Synth.noise(0.03, rng), 1200.0), 0.0002, 0.004), 0.4)
	if not knock.is_empty():
		out = Synth.mix(out, Synth.envelope(Synth.partials(0.2, knock, [1.0, 0.6, 0.3]), 0.0005, 0.035), 0.5)
	return Synth.normalize(Synth.drive(out, 2.0), peak)


## A round hitting concrete or a wall: a gritty tick.
static func _impact_dust(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var grit := Synth.envelope(Synth.bandpass(Synth.noise(0.12, rng), 2600.0, 2200.0, 1600.0, 1.5), 0.0003, 0.012)
	var tick := Synth.envelope(Synth.partials(0.05, [1750.0], [1.0]), 0.0003, 0.004)
	return Synth.normalize(Synth.mix(grit, tick, 0.5), 0.6)


## A round hitting a car: a bright clang and, now and then audible, a ricochet whine.
static func _impact_metal(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var clang := Synth.envelope(Synth.partials(0.3, [2150.0, 3370.0, 5120.0, 7010.0], [1.0, 0.7, 0.5, 0.3]), 0.0003, 0.05)
	var whine := Synth.envelope(Synth.sine(Synth.glide(0.35, 3200.0, 1700.0, 0.3)), 0.02, 0.09)
	var out := Synth.mix(clang, _click(rng, 4200.0), 0.6)
	out = Synth.mix(out, whine, 0.25, 0.02)
	return Synth.normalize(out, 0.6)


## A round hitting a person: a short, wet thud.
static func _impact_flesh(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var thud := Synth.envelope(Synth.lowpass(Synth.noise(0.12, rng), 500.0), 0.0005, 0.025)
	return Synth.normalize(Synth.mix(thud, _thump(0.1, Vector2(110, 70), 0.03), 0.8), 0.6)


## One second of an engine at its base speed: a combustion pulse every 1/`fire_hz` s,
## each a burst of `res_hz` exhaust resonance and `grit` of noise dying over `tau` s.
## Cylinders fire at slightly different strengths (`cylinders`), which gives the beat
## of a real engine below the firing rate; `drive_amount` makes it rasp.
static func _engine(rng: RandomNumberGenerator, fire_hz: float, cylinders: Array, res_hz: float, tau: float, grit: float, cutoff: float, drive_amount: float) -> PackedFloat32Array:
	var period := int(Synth.RATE / fire_hz)
	var pulses := int(fire_hz)
	var out := PackedFloat32Array()
	out.resize(period * pulses)
	var k := exp(-1.0 / (tau * Synth.RATE))
	var step := TAU * res_hz / Synth.RATE
	for p in pulses:
		var amp: float = cylinders[p % cylinders.size()] * rng.randf_range(0.9, 1.1)
		var level := amp
		var start := p * period
		for j in period:
			out[start + j] = level * (sin(step * j) + grit * (rng.randf() * 2.0 - 1.0))
			level *= k
	# A deep hum at the firing rate under the pulses: the block and intake.
	var hum := Synth.partials(1.0, [fire_hz, fire_hz * 2.0], [0.35, 0.15])
	out = Synth.drive(Synth.mix(Synth.lowpass(out, cutoff), hum.slice(0, out.size()), 0.6), drive_amount)
	# Filtered after the rasp too: played up to four times faster, anything high would alias.
	return Synth.normalize(Synth.lowpass(Synth.lowpass(out, cutoff * 1.5), cutoff * 1.5), 0.8)


## Rubber sliding on asphalt: three whining tones with a slow wobble over a hiss.
## The tones and wobbles are whole-Hz, so they repeat exactly every second.
static func _squeal(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := Synth.silence(1.0)
	var tones := [[940.0, 7.0, 25.0], [1013.0, 5.0, 30.0], [1187.0, 3.0, 20.0]]
	for i in out.size():
		var t := float(i) / Synth.RATE
		var v := 0.0
		for tone: Array in tones:
			v += sin(TAU * tone[0] * t + tone[2] / tone[1] * sin(TAU * tone[1] * t))
		out[i] = v / 3.0
	var hiss := Synth.loop_seam(Synth.bandpass(Synth.noise(1.1, rng), 1600.0, 1600.0, 1600.0, 2.0), 0.1)
	return Synth.normalize(Synth.mix(out, hiss, 0.5), 0.7)


## A car hitting something: a body thump, crunching panels, ringing sheet metal and,
## for the heavy one, `glass` pieces of glass tinkling down.
static func _crash(rng: RandomNumberGenerator, seconds: float, pitch: Vector2, thump_tau: float, metal_tau: float, glass: int) -> PackedFloat32Array:
	var out := _thump(seconds, pitch, thump_tau)
	out = Synth.mix(out, Synth.drive(Synth.envelope(Synth.lowpass(Synth.noise(seconds * 0.6, rng), 2500.0), 0.001, thump_tau * 0.7), 3.0), 0.9)
	out = Synth.mix(out, Synth.envelope(Synth.partials(seconds * 0.7, [310.0, 487.0, 733.0, 1290.0, 2210.0], [1.0, 0.8, 0.6, 0.4, 0.3]), 0.002, metal_tau), 0.3)
	for i in glass:
		var ping := Synth.envelope(Synth.partials(0.08, [rng.randf_range(3000.0, 6000.0)], [1.0]), 0.0002, 0.02)
		out = Synth.mix(out, ping, rng.randf_range(0.08, 0.2), rng.randf_range(0.06, seconds * 0.6))
	return Synth.normalize(Synth.drive(out, 1.8), 0.95)


## The handle and the latch letting go.
static func _door_open(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := Synth.mix(_click(rng, 1900.0), _click(rng, 1400.0), 0.8, 0.05)
	var creak := Synth.bell(Synth.bandpass(Synth.noise(0.15, rng), 700.0, 900.0, 650.0, 6.0))
	return Synth.normalize(Synth.mix(out, creak, 0.15, 0.06), 0.5)


## A thin steel door slamming: a hollow thunk, a tinny ring and the latch.
static func _door_close(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := _thump(0.35, Vector2(130, 70), 0.05)
	out = Synth.mix(out, Synth.envelope(Synth.lowpass(Synth.noise(0.15, rng), 800.0), 0.0005, 0.03), 0.6)
	out = Synth.mix(out, Synth.envelope(Synth.partials(0.3, [420.0, 690.0, 1150.0], [1.0, 0.6, 0.3]), 0.001, 0.06), 0.25)
	out = Synth.mix(out, _click(rng, 2100.0), 0.4, 0.008)
	return Synth.normalize(Synth.drive(out, 1.5), 0.8)


## Pitch of the two-tone siren at `t` seconds into its one-second cycle: low for the first
## half, high for the second, with a 15 ms glide each way as an electronic horn has.
static func siren_hz(t: float) -> float:
	var glide_s := 0.015
	var cycle := SIREN_HALF_S * 2.0
	var u := fposmod(t, cycle)
	# Distance to the nearest change of tone, signed so that it rises past the middle.
	var d := u - SIREN_HALF_S if u > SIREN_HALF_S / 2.0 and u < SIREN_HALF_S * 1.5 else -(u if u <= SIREN_HALF_S / 2.0 else u - cycle)
	return lerpf(SIREN_LOW_HZ, SIREN_HIGH_HZ, clampf(0.5 + d / glide_s, 0.0, 1.0))


## One cycle of the two-tone siren. The ramps are symmetric, so the cycle holds a whole
## number of waves (220 + 294) and loops without a click.
static func _siren() -> PackedFloat32Array:
	var curve := Synth.silence(SIREN_HALF_S * 2.0)
	for i in curve.size():
		curve[i] = siren_hz(float(i) / Synth.RATE)
	var out := Synth.lowpass(Synth.saw(curve), 2500.0)
	return Synth.normalize(Synth.drive(out, 1.6), 0.8)


## A shoe on hard ground: the heel's click and thud, then the toe. `grit` adds the
## scratch of sand on concrete slabs.
static func _step(rng: RandomNumberGenerator, click_hz: float, grit: float) -> PackedFloat32Array:
	var hz := click_hz * rng.randf_range(0.85, 1.15)
	var heel := Synth.envelope(Synth.bandpass(Synth.noise(0.06, rng), hz, hz, hz * 0.8, 1.2), 0.0004, 0.008)
	heel = Synth.mix(heel, _thump(0.06, Vector2(150, 90), 0.012), 0.6)
	var out := Synth.mix(heel, heel, rng.randf_range(0.3, 0.45), rng.randf_range(0.04, 0.06))
	if grit > 0.0:
		out = Synth.mix(out, Synth.envelope(Synth.highpass(Synth.noise(0.1, rng), 3000.0), 0.002, 0.025), grit)
	return Synth.normalize(out, 0.5)


## A foot in grass: a soft swish and a muffled thud, no click.
static func _step_grass(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var swish := Synth.envelope(Synth.bandpass(Synth.noise(0.15, rng), 2800.0, 2200.0, 1700.0, 0.8), 0.008, 0.04)
	var thud := Synth.envelope(Synth.lowpass(Synth.noise(0.08, rng), 300.0), 0.002, 0.02)
	return Synth.normalize(Synth.mix(swish, thud, 1.2), 0.4)


## A foot in snow or on ice crust: a dry squeaking crunch, no click.
static func _step_snow(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var crunch := Synth.envelope(Synth.bandpass(Synth.noise(0.2, rng), 1800.0, 3200.0, 2400.0, 1.4), 0.012, 0.06)
	var grain := Synth.envelope(Synth.highpass(Synth.noise(0.12, rng), 4500.0), 0.004, 0.03)
	var thud := Synth.envelope(Synth.lowpass(Synth.noise(0.08, rng), 250.0), 0.003, 0.02)
	return Synth.normalize(Synth.mix(Synth.mix(crunch, grain, 0.5, 0.02), thud, 0.8), 0.45)


## A boot on a metal deck or plate: the heel's click and a short hollow ring.
static func _step_metal(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var f := rng.randf_range(0.92, 1.08)
	var ring := Synth.envelope(Synth.partials(0.25, [430.0 * f, 1120.0 * f, 2310.0 * f], [1.0, 0.5, 0.25]), 0.0005, 0.04)
	return Synth.normalize(Synth.mix(_step(rng, 2600.0, 0.0), ring, 0.35), 0.5)


## A foot in shallow water: a splash and the slosh after it.
static func _step_water(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var splash := Synth.envelope(Synth.bandpass(Synth.noise(0.3, rng), 500.0, 1300.0, 900.0, 0.7), 0.006, 0.07)
	var slosh := Synth.envelope(Synth.lowpass(Synth.noise(0.3, rng), 600.0), 0.03, 0.1)
	return Synth.normalize(Synth.mix(splash, slosh, 0.6, 0.05), 0.45)


## Far-off traffic: a low rumble with a slower wash of tyres over it.
static func _traffic(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var rumble := Synth.normalize(Synth.lowpass(Synth.noise(3.4, rng), 130.0), 1.0)
	var wash := Synth.normalize(Synth.bandpass(Synth.noise(3.4, rng), 500.0, 800.0, 450.0, 0.7), 1.0)
	var out := Synth.silence(3.4)
	for i in out.size():
		out[i] = rumble[i] + wash[i] * (0.35 + 0.2 * sin(TAU * 0.5 * i / Synth.RATE))
	return Synth.normalize(Synth.loop_seam(out, 0.4), 0.5)


## Steady rain: a bright hiss and drops ticking on sills and car roofs.
static func _rain(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := Synth.lowpass(Synth.highpass(Synth.noise(3.3, rng), 900.0), 6000.0)
	for i in 240:
		var drop := Synth.envelope(Synth.partials(0.02, [rng.randf_range(2500.0, 5000.0)], [1.0]), 0.0002, 0.003)
		out = Synth.mix(out, drop, rng.randf_range(0.2, 0.6), rng.randf_range(0.0, 3.2))
	return Synth.normalize(Synth.loop_seam(out, 0.3), 0.5)


## Two crickets three seconds long: three quick pulses per chirp, one every 0.6 s at
## 4.3 kHz and one every 0.75 s at 4.7 kHz, so both fit the loop exactly.
static func _crickets() -> PackedFloat32Array:
	var out := Synth.silence(3.0)
	for c: Array in [[4300.0, 0.6, 1.0, 0.0], [4700.0, 0.75, 0.6, 0.21]]:
		var pulse := Synth.bell(Synth.partials(0.018, [c[0]], [1.0]))
		var at: float = c[3]
		while at < 3.0 - 0.1:
			for k in 3:
				out = Synth.mix(out, pulse, c[2], at + k * 0.03)
			at += c[1]
	return Synth.normalize(out, 0.4)


## A songbird: a few quick whistles sweeping up or down, some of them trilled.
static func _bird(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := Synth.silence(0.9)
	var at := 0.0
	for k in rng.randi_range(3, 7):
		var length := rng.randf_range(0.04, 0.09)
		var curve := Synth.glide(length, rng.randf_range(2800.0, 5200.0), rng.randf_range(2600.0, 5600.0), length)
		if rng.randf() < 0.4:
			for i in curve.size():
				curve[i] *= 1.0 + 0.06 * sin(TAU * 60.0 * i / Synth.RATE)
		out = Synth.mix(out, Synth.bell(Synth.sine(curve)), rng.randf_range(0.5, 1.0), at)
		at += length + rng.randf_range(0.02, 0.08)
	return Synth.normalize(out, 0.5)


## A dog a few yards away barking twice or three times.
static func _dog(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := Synth.silence(1.2)
	var at := 0.0
	for k in rng.randi_range(2, 3):
		var voice := Synth.saw(Synth.glide(0.16, rng.randf_range(480.0, 560.0), 360.0, 0.12))
		voice = Synth.mix(voice, Synth.noise(0.16, rng), 0.3)
		var bark := Synth.envelope(Synth.bandpass(voice, 1000.0, 900.0, 800.0, 1.6), 0.005, 0.05)
		out = Synth.mix(out, bark, 1.0, at)
		at += rng.randf_range(0.3, 0.45)
	return Synth.normalize(Synth.lowpass(out, 1800.0), 0.5)


## A tram's bell struck twice, a street or two away.
static func _tram_bell() -> PackedFloat32Array:
	var strike := Synth.silence(0.9)
	for p: Array in [[1250.0, 1.0, 0.4], [2510.0, 0.5, 0.25], [3450.0, 0.35, 0.15], [5100.0, 0.2, 0.08]]:
		strike = Synth.mix(strike, Synth.envelope(Synth.partials(0.9, [p[0]], [1.0]), 0.001, p[2]), p[1])
	var out := Synth.mix(strike, strike, 0.9, 0.32)
	return Synth.normalize(Synth.lowpass(out, 3500.0), 0.5)


## A train on the main line: its two-note horn and the clack of wheels over rail joints,
## heard from a distance.
static func _train(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var horn := Synth.mix(Synth.saw(Synth.steady(1.6, 330.0)), Synth.saw(Synth.steady(1.6, 392.0)), 0.9)
	horn = Synth.envelope(horn, 0.15, 1.2)
	var rumble := Synth.bell(Synth.normalize(Synth.lowpass(Synth.noise(3.5, rng), 100.0), 1.0))
	var out := Synth.mix(rumble, horn, 0.35, 0.4)
	var at := 0.6
	while at < 3.2:
		var clack := _thump(0.08, Vector2(180, 110), 0.015)
		out = Synth.mix(out, clack, 0.35, at)
		out = Synth.mix(out, clack, 0.3, at + 0.12)
		at += 0.85
	out = Synth.echo(Synth.lowpass(out, 1500.0), 0.25, 0.3, 0.3)
	return Synth.normalize(out, 0.6)


## A soft tick for the next subtitle.
static func _ui_click(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var tick := Synth.envelope(Synth.partials(0.06, [1900.0], [1.0]), 0.0005, 0.006)
	return Synth.normalize(Synth.mix(tick, Synth.envelope(Synth.lowpass(Synth.noise(0.02, rng), 3000.0), 0.0002, 0.002), 0.3), 0.35)


## A cash register: the drawer's clunk under two bright bell strikes, a third apart.
static func _till(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var clunk := Synth.envelope(Synth.lowpass(Synth.noise(0.6, rng), 900.0), 0.001, 0.03)
	var ding := Synth.envelope(Synth.partials(0.6, [2093.0, 4186.0, 6279.0], [1.0, 0.35, 0.12]), 0.002, 0.18)
	var dong := Synth.envelope(Synth.partials(0.6, [2637.0, 5274.0], [1.0, 0.3]), 0.002, 0.22)
	return Synth.normalize(Synth.mix(Synth.mix(clunk, ding, 0.6), dong, 0.5, 0.09), 0.5)


## A chord of sawtooth `notes` (Hz) starting at `at`, swelling over `attack` s and dying
## over `tau` s, mellowed below `cutoff`.
static func _chord(seconds: float, notes: Array, attack: float, tau: float, cutoff: float) -> PackedFloat32Array:
	var out := Synth.silence(seconds)
	for hz: float in notes:
		out = Synth.mix(out, Synth.saw(Synth.steady(seconds, hz)), 1.0 / notes.size())
	return Synth.lowpass(Synth.envelope(out, attack, tau), cutoff)


## A chapter title: a low hit under a dark D minor chord.
static func _sting_title() -> PackedFloat32Array:
	var out := _thump(1.8, Vector2(90, 45), 0.25)
	out = Synth.mix(out, _chord(1.8, [73.4, 146.8, 174.6, 220.0], 0.04, 0.8, 1400.0), 0.9)
	return Synth.normalize(Synth.echo(out, 0.18, 0.35, 0.3), 0.7)


## Mission passed: a quick rising D major arpeggio landing on a bright chord.
static func _sting_won() -> PackedFloat32Array:
	var out := Synth.silence(1.8)
	var notes := [293.7, 370.0, 440.0]
	for k in notes.size():
		out = Synth.mix(out, _chord(0.4, [notes[k]], 0.005, 0.15, 4000.0), 0.6, k * 0.11)
	out = Synth.mix(out, _chord(1.45, [293.7, 370.0, 440.0, 587.3], 0.01, 0.6, 3500.0), 1.0, 0.33)
	return Synth.normalize(Synth.echo(out, 0.16, 0.3, 0.3), 0.7)


## Mission failed: three falling notes over a low thud.
static func _sting_failed() -> PackedFloat32Array:
	var out := _thump(1.8, Vector2(70, 40), 0.2)
	var notes := [220.0, 174.6, 146.8]
	for k in notes.size():
		out = Synth.mix(out, _chord(1.3 - k * 0.25, [notes[k], notes[k] * 1.006], 0.02, 0.45 + k * 0.2, 1200.0), 0.7, k * 0.25)
	return Synth.normalize(Synth.echo(out, 0.2, 0.3, 0.25), 0.7)


## Killed: a deep boom and a slow, sour drone that hangs over the slowed world.
static func _sting_killed(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := _thump(2.2, Vector2(70, 28), 0.6)
	out = Synth.mix(out, Synth.envelope(Synth.lowpass(Synth.noise(1.0, rng), 200.0), 0.002, 0.3), 1.2)
	out = Synth.mix(out, _chord(2.2, [110.0, 116.5], 0.4, 1.0, 600.0), 0.8)
	return Synth.normalize(out, 0.75)


## Caught: two clanks of handcuffs and a cell door over a low drone.
static func _sting_caught(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var clank := Synth.envelope(Synth.partials(0.7, [180.0, 413.0, 727.0, 1130.0], [1.0, 0.7, 0.5, 0.3]), 0.001, 0.25)
	clank = Synth.mix(clank, _click(rng, 2400.0), 0.7)
	var out := Synth.mix(_chord(1.6, [98.0, 103.8], 0.3, 0.9, 500.0), clank, 0.9, 0.0)
	out = Synth.mix(out, clank, 0.7, 0.35)
	return Synth.normalize(out, 0.7)
