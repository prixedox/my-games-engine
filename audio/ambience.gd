class_name Ambience
extends Node
## The city's background: a traffic hum, rain hiss and crickets as flat looping beds
## that follow the clock and the weather, and now and then a bird or a dog nearby, the
## tram's bell from its track or a train on the main line, heard from where they are.

## Seconds between chances of each event, and how far away the event sounds.
const BIRD_EVERY := Vector2(2.0, 7.0)
const DOG_EVERY := Vector2(15.0, 45.0)
const TRAM_EVERY := Vector2(40.0, 90.0)
const TRAIN_EVERY := Vector2(70.0, 160.0)
const NEAR := Vector2(12.0, 35.0)
## Tram bells and trains are only worth playing from this close to their track.
const TRAM_REACH := 260.0
const TRAIN_REACH := 450.0
## How fast the beds follow a change in the mix, per second.
const FADE := 0.5
## Each bed's level at a gain of 1.
const BED_DB := {&"traffic": -8.0, &"rain": -4.0, &"crickets": -14.0}

var _clock: GameClock
var _weather: Weather
var _tram: Array[Dictionary] = []
var _rails: Array[Dictionary] = []
var _beds: Dictionary = {}
var _gains: Dictionary = {}
var _near: AudioStreamPlayer3D
var _far: AudioStreamPlayer3D
var _wait: Dictionary = {}
var _rng := RandomNumberGenerator.new()


## Levels (0 to 1) of each bed and the chance of each kind of event for `night` (0 day,
## 1 night) and `rain` (0 dry, 1 steady rain).
static func mix(night: float, rain: float) -> Dictionary:
	return {
		traffic = lerpf(1.0, 0.35, night),
		rain = rain,
		crickets = night * (1.0 - rain),
		birds = (1.0 - night) * (1.0 - rain),
		dogs = night * (1.0 - 0.7 * rain),
	}


func setup(clock: GameClock, weather: Weather, layout: EstateLayout) -> void:
	name = "Ambience"
	_clock = clock
	_weather = weather
	if not layout.tram_track.is_empty():
		_tram.append(layout.tram_track)
	_rails = layout.rails
	_rng.seed = 1991
	for bed: StringName in BED_DB:
		var p := AudioStreamPlayer.new()
		p.stream = SoundBank.stream(bed)
		p.bus = AudioBuses.AMBIENCE
		add_child(p)
		_beds[bed] = p
		_gains[bed] = 0.0
	_near = _event_player(3.0, 60.0)
	_far = _event_player(40.0, TRAIN_REACH)
	for e: StringName in [&"birds", &"dogs", &"tram", &"train"]:
		_wait[e] = 0.0
	_wait[&"tram"] = _rng.randf_range(TRAM_EVERY.x, TRAM_EVERY.y)
	_wait[&"train"] = _rng.randf_range(TRAIN_EVERY.x, TRAIN_EVERY.y)


## A bed's current level, 0 to 1.
func gain(bed: StringName) -> float:
	return _gains[bed]


func _event_player(unit: float, reach: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = AudioBuses.AMBIENCE
	p.unit_size = unit
	p.max_distance = reach
	add_child(p)
	return p


func _physics_process(delta: float) -> void:
	var want := mix(_clock.night_factor(), _weather.rain)
	for bed: StringName in _beds:
		_gains[bed] = move_toward(_gains[bed], want[bed], FADE * delta)
		var p: AudioStreamPlayer = _beds[bed]
		var audible: bool = _gains[bed] > 0.01
		# A silent bed is stopped, not mixed at -80 dB.
		if audible != p.playing:
			if audible:
				p.play()
			else:
				p.stop()
		p.volume_db = BED_DB[bed] + linear_to_db(maxf(_gains[bed], 0.0001))
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var ear := cam.global_position
	for e: StringName in _wait:
		_wait[e] -= delta
	if _wait[&"birds"] <= 0.0:
		_wait[&"birds"] = _rng.randf_range(BIRD_EVERY.x, BIRD_EVERY.y)
		if _rng.randf() < want.birds:
			_play(_near, &"bird", _around(ear, 6.0), -8.0)
	if _wait[&"dogs"] <= 0.0:
		_wait[&"dogs"] = _rng.randf_range(DOG_EVERY.x, DOG_EVERY.y)
		if _rng.randf() < want.dogs:
			_play(_near, &"dog", _around(ear, 0.5), -10.0)
	if _wait[&"tram"] <= 0.0:
		_wait[&"tram"] = _rng.randf_range(TRAM_EVERY.x, TRAM_EVERY.y)
		_play_on_track(_tram, ear, TRAM_REACH, &"tram_bell", -6.0)
	if _wait[&"train"] <= 0.0:
		_wait[&"train"] = _rng.randf_range(TRAIN_EVERY.x, TRAIN_EVERY.y)
		_play_on_track(_rails, ear, TRAIN_REACH, &"train", 0.0)


## A point NEAR metres out in a random direction from `ear`, `up` metres above the ground.
func _around(ear: Vector3, up: float) -> Vector3:
	var d := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(NEAR.x, NEAR.y)
	return Vector3(ear.x + d.x, up, ear.z + d.y)


## Plays `sound` at the point of the nearest of `tracks` ({from, to} map segments) to
## `ear`, if that is within `reach`.
func _play_on_track(tracks: Array[Dictionary], ear: Vector3, reach: float, sound: StringName, volume_db: float) -> void:
	var at := Vector2(ear.x, ear.z)
	var best := Vector2.INF
	for t: Dictionary in tracks:
		var p := Geometry2D.get_closest_point_to_segment(at, t.from, t.to)
		if p.distance_to(at) < best.distance_to(at):
			best = p
	if best.distance_to(at) <= reach:
		_play(_far, sound, Vector3(best.x, 2.0, best.y), volume_db)


func _play(p: AudioStreamPlayer3D, sound: StringName, pos: Vector3, volume_db: float) -> void:
	p.stream = SoundBank.stream(sound, _rng.randi() % SoundBank.variants(sound))
	p.global_position = pos
	p.volume_db = volume_db
	p.play()

