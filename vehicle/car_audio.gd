class_name CarAudio
extends Node3D
## A car's sounds: the engine (its pitch from a simulated four-speed gearbox), tyres
## squealing as they slide, the police siren, and a thump for every crash. Only the
## MAX_ENGINES nearest running engines sound; the rest of the traffic is the ambience's hum.

## Engines by car kind: the loop, the crank speed it was made at, idle and redline.
const FOUR_STROKE := {sound = &"engine_four", base_rpm = SoundGen.FOUR_BASE_RPM, idle = 850.0, redline = 6000.0}
const TWO_STROKE := {sound = &"engine_two", base_rpm = SoundGen.TWO_BASE_RPM, idle = 950.0, redline = 4800.0}
## Top of each gear as a share of the car's top speed.
const GEAR_TOPS: Array[float] = [0.25, 0.48, 0.74, 1.0]
## After an upshift the revs fall to this share of the redline.
const SHIFT_DROP := 0.62
## Revs a held throttle reaches with the clutch slipping at a standstill, as a share of the redline.
const FREE_REV := 0.5
const MAX_ENGINES := 6
const ENGINE_RANGE := 70.0
const SIREN_RANGE := 250.0
const SKID_RANGE := 50.0
## How fast the heard pitch follows the revs, per second: gear changes glide, not jump.
const PITCH_EASE := 8.0
## Contact keeps reporting hits for a few ticks; one thump per knock.
const CRASH_GAP_S := 0.3
## Above this sudden change in speed (m/s) a crash sounds heavy.
const HEAVY_CRASH := 9.0

static var _running: Array[CarAudio] = []

var car: Car
var fx: CarFx
var engine: Dictionary
var _engine: AudioStreamPlayer3D
var _siren: AudioStreamPlayer3D
var _skid: AudioStreamPlayer3D
var _pitch := 1.0
var _distance := INF
var _crash_s := 0.0


static func attach(target: Car, car_fx: CarFx) -> CarAudio:
	var audio := CarAudio.new()
	audio.name = "Audio"
	audio.car = target
	audio.fx = car_fx
	audio.engine = TWO_STROKE if target.kind == &"dvoutaktka" else FOUR_STROKE
	target.crashed.connect(audio._on_crashed)
	target.add_child(audio)
	return audio


## Engine speed for `engine` at `speed_share` of top speed (either way) with `throttle`
## held: each gear climbs to near the redline, then the next starts lower.
static func rpm(engine_spec: Dictionary, speed_share: float, throttle: float) -> float:
	var v := clampf(absf(speed_share), 0.0, 1.0)
	var low := 0.0
	for g in GEAR_TOPS.size():
		var high := GEAR_TOPS[g]
		if v <= high or g == GEAR_TOPS.size() - 1:
			var from: float = engine_spec.idle if g == 0 else engine_spec.redline * SHIFT_DROP
			var r := lerpf(from, engine_spec.redline * 0.92, (v - low) / (high - low))
			if g == 0:
				r = maxf(r, lerpf(engine_spec.idle, engine_spec.redline * FREE_REV, throttle))
			return r
		low = high
	return engine_spec.idle


## Playback speed of the engine loop for those revs.
static func pitch_for(engine_spec: Dictionary, speed_share: float, throttle: float) -> float:
	return rpm(engine_spec, speed_share, throttle) / engine_spec.base_rpm


## Engines sounding right now, across all cars.
static func running_count() -> int:
	return _running.size()


func is_engine_on() -> bool:
	return _engine != null and _engine.playing


func is_siren_on() -> bool:
	return _siren != null and _siren.playing


func _physics_process(delta: float) -> void:
	_crash_s = maxf(_crash_s - delta, 0.0)
	var driven := car.occupied and not car.is_wrecked()
	# Parked, silent and still: most cars, every tick.
	if not driven and not car.siren and fx.slip == 0.0 and not _sounding():
		return
	var cam := get_viewport().get_camera_3d()
	_distance = global_position.distance_to(cam.global_position) if cam else INF
	_update_engine(driven and _distance < ENGINE_RANGE, delta)
	_siren = _toggle(_siren, car.siren and _distance < SIREN_RANGE, &"siren", 25.0, SIREN_RANGE)
	_update_skid()


func _sounding() -> bool:
	return _running.has(self) or is_siren_on() or (_skid != null and _skid.playing)


func _update_engine(want: bool, delta: float) -> void:
	var on := _running.has(self)
	if want and not on:
		if _running.size() >= MAX_ENGINES:
			var far := _farthest()
			if far._distance <= _distance:
				return
			far._stop_engine()
		_start_engine()
	elif not want and on:
		_stop_engine()
	if not _running.has(self):
		return
	var throttle := car.throttle_input()
	var target := pitch_for(engine, car.forward_speed() / car.spec.top_speed, throttle)
	_pitch = lerpf(_pitch, target, 1.0 - exp(-PITCH_EASE * delta))
	_engine.pitch_scale = _pitch
	# Louder on the throttle, and a little with the revs.
	_engine.volume_db = lerpf(-11.0, -3.0, throttle) + 2.0 * minf(_pitch / 3.0, 1.0)


func _start_engine() -> void:
	if _engine == null:
		_engine = _loop_player(engine.sound, 5.0, ENGINE_RANGE)
	_pitch = pitch_for(engine, car.forward_speed() / car.spec.top_speed, 0.0)
	_engine.pitch_scale = _pitch
	_engine.play()
	_running.append(self)


func _stop_engine() -> void:
	_running.erase(self)
	if _engine:
		_engine.stop()


func _farthest() -> CarAudio:
	var far: CarAudio = _running[0]
	for a in _running:
		if a._distance > far._distance:
			far = a
	return far


func _update_skid() -> void:
	var want := fx.slip > 0.0 and _distance < SKID_RANGE
	_skid = _toggle(_skid, want, &"tyre_squeal", 4.0, SKID_RANGE)
	if want:
		_skid.volume_db = linear_to_db(clampf(fx.slip * 1.5, 0.05, 1.0)) - 4.0
		_skid.pitch_scale = 0.9 + 0.2 * clampf(car.linear_velocity.length() / 25.0, 0.0, 1.0)


## Starts or stops looping player `p` (made on first use); returns it.
func _toggle(p: AudioStreamPlayer3D, want: bool, sound: StringName, unit: float, reach: float) -> AudioStreamPlayer3D:
	if want and p == null:
		p = _loop_player(sound, unit, reach)
	if p != null and p.playing != want:
		if want:
			p.play()
		else:
			p.stop()
	return p


func _loop_player(sound: StringName, unit: float, reach: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = SoundBank.stream(sound)
	p.bus = AudioBuses.SFX
	p.unit_size = unit
	p.max_distance = reach
	add_child(p)
	return p


func _on_crashed(delta_v: float) -> void:
	if _crash_s > 0.0:
		return
	_crash_s = CRASH_GAP_S
	var heavy := delta_v > HEAVY_CRASH
	var loud := clampf((delta_v - CarDamage.THRESHOLD) / 12.0, 0.0, 1.0)
	Sfx.at(&"crash_heavy" if heavy else &"crash_light", global_position, lerpf(-8.0, 2.0, loud))


func _exit_tree() -> void:
	_running.erase(self)
