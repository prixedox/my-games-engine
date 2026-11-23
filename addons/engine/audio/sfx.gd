class_name Sfx
extends Node
## One-shot sounds: a fixed pool of positional players (the oldest is cut short when all
## are busy) plus a few flat ones for the UI. Anything can call the static helpers; with
## no Sfx in the tree (bare test scenes) they do nothing, as a world without SkidMarks
## gets no marks.

const VOICES := 24
const UI_VOICES := 3
## Per sound: audible out to `range` m, full volume within `unit` m, `db` trim and at
## most `limit` playing at once (a shotgun's eight pellets make three ticks, not eight).
const PROFILES := {
	&"shot_pistol": {range = 160.0, unit = 10.0, db = 0.0, limit = 6},
	&"shot_shotgun": {range = 180.0, unit = 12.0, db = 2.0, limit = 4},
	&"shot_vosa": {range = 150.0, unit = 9.0, db = -1.0, limit = 6},
	&"shot_samopal": {range = 200.0, unit = 12.0, db = 1.0, limit = 6},
	&"shot_sokol": {range = 170.0, unit = 11.0, db = 0.5, limit = 6},
	&"shot_bolt_rifle": {range = 260.0, unit = 14.0, db = 2.0, limit = 4},
	&"reload_sokol": {range = 15.0, unit = 1.5, db = -6.0, limit = 2},
	&"reload_bolt_rifle": {range = 15.0, unit = 1.5, db = -6.0, limit = 2},
	&"reload_pistol": {range = 15.0, unit = 1.5, db = -6.0, limit = 2},
	&"reload_shotgun": {range = 15.0, unit = 1.5, db = -6.0, limit = 2},
	&"reload_vosa": {range = 15.0, unit = 1.5, db = -6.0, limit = 2},
	&"reload_samopal": {range = 15.0, unit = 1.5, db = -6.0, limit = 2},
	&"swing_bat": {range = 15.0, unit = 1.5, db = -4.0, limit = 3},
	&"swing_fists": {range = 12.0, unit = 1.2, db = -8.0, limit = 3},
	&"explosion": {range = 300.0, unit = 18.0, db = 4.0, limit = 4},
	&"glass_break": {range = 40.0, unit = 4.0, db = -2.0, limit = 4},
	&"swing_knife": {range = 12.0, unit = 1.2, db = -8.0, limit = 3},
	&"hit_punch": {range = 25.0, unit = 2.0, db = -2.0, limit = 3},
	&"hit_bat": {range = 30.0, unit = 2.5, db = 0.0, limit = 3},
	&"impact_dust": {range = 35.0, unit = 2.0, db = -8.0, limit = 3},
	&"impact_metal": {range = 45.0, unit = 2.5, db = -6.0, limit = 3},
	&"impact_flesh": {range = 30.0, unit = 2.0, db = -4.0, limit = 3},
	&"crash_light": {range = 60.0, unit = 5.0, db = -2.0, limit = 3},
	&"crash_heavy": {range = 90.0, unit = 7.0, db = 0.0, limit = 3},
	&"door_open": {range = 20.0, unit = 2.0, db = -6.0, limit = 4},
	&"door_close": {range = 30.0, unit = 2.5, db = -3.0, limit = 4},
	&"step_asphalt": {range = 16.0, unit = 1.2, db = -10.0, limit = 8},
	&"step_pavement": {range = 16.0, unit = 1.2, db = -10.0, limit = 8},
	&"step_grass": {range = 12.0, unit = 1.0, db = -12.0, limit = 8},
	&"step_dirt": {range = 14.0, unit = 1.1, db = -11.0, limit = 8},
	&"step_rock": {range = 16.0, unit = 1.2, db = -10.0, limit = 8},
	&"step_snow": {range = 12.0, unit = 1.0, db = -11.0, limit = 8},
	&"step_metal": {range = 20.0, unit = 1.4, db = -8.0, limit = 8},
	&"step_water": {range = 16.0, unit = 1.2, db = -9.0, limit = 8},
}
const PROFILE_KEYS: Array[String] = ["range", "unit", "db", "limit"]
## Footstep sound for each kind of ground GroundBuilder.footing reports.
const STEPS := {
	&"asphalt": &"step_asphalt", &"pavement": &"step_pavement", &"grass": &"step_grass", &"dirt": &"step_dirt",
	&"rock": &"step_rock", &"snow": &"step_snow", &"metal": &"step_metal", &"water": &"step_water",
}
## Footsteps are looked up only within this reach (m) of the listener.
const STEP_REACH := 20.0
const UI_DB := {&"click": -10.0, &"till": -6.0}

static var _current: Sfx
## A game's own sounds and footings, beside PROFILES and STEPS (and winning over them).
static var _profiles: Dictionary = {}
static var _steps: Dictionary = {}

## Map point -> kind of ground (&"asphalt", &"pavement" or &"grass") under a foot.
var footing: Callable
var _voices: Array[AudioStreamPlayer3D] = []
var _playing: Array[StringName] = []
var _started: Array[int] = []
var _ui: Array[AudioStreamPlayer] = []
var _rng := RandomNumberGenerator.new()
var _time_scale := 1.0


func _init() -> void:
	name = "Sfx"
	# Keeps tracking Engine.time_scale (and the UI keeps playing) while paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in VOICES:
		var v := AudioStreamPlayer3D.new()
		v.bus = AudioBuses.SFX
		v.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(v)
		_voices.append(v)
		_playing.append(&"")
		_started.append(0)
	for i in UI_VOICES:
		var u := AudioStreamPlayer.new()
		u.bus = AudioBuses.UI
		add_child(u)
		_ui.append(u)


## `footing_at` tells what ground a foot lands on, for the right footstep.
func setup(footing_at: Callable) -> void:
	footing = footing_at


func _enter_tree() -> void:
	AudioBuses.ensure()
	_current = self


func _exit_tree() -> void:
	if _current == self:
		_current = null
	AudioBuses.follow_time_scale(1.0)


func _process(_delta: float) -> void:
	if Engine.time_scale != _time_scale:
		_time_scale = Engine.time_scale
		AudioBuses.follow_time_scale(_time_scale)


## How a game's own `sound` (made by SoundBank.register) carries: {range, unit, db, limit} as in PROFILES.
static func register(sound: StringName, profile: Dictionary) -> void:
	for key in PROFILE_KEYS:
		if not profile.has(key):
			push_error("Sfx.register: profile for '%s' lacks '%s'; it needs %s" % [sound, key, PROFILE_KEYS])
			return
	_profiles[sound] = profile


## The footstep `sound` for ground the footing callable reports as `surface`.
static func register_footing(surface: StringName, sound: StringName) -> void:
	_steps[surface] = sound


## Plays `sound` at `pos`, `volume_db` louder or quieter than usual.
static func at(sound: StringName, pos: Vector3, volume_db := 0.0) -> void:
	if _current:
		_current.play(sound, pos, volume_db)


## Silences every voice playing `sound`, e.g. a reload cut short by a weapon switch.
static func stop(sound: StringName) -> void:
	if _current:
		_current.cut(sound)


## A footstep at `pos` (feet), on whatever ground lies there.
static func footstep(pos: Vector3, volume_db: float) -> void:
	if _current:
		_current.step(pos, volume_db)


## A flat (non-positional) sound on the UI bus: clicks and stings.
static func ui(sound: StringName) -> void:
	if _current:
		_current.play_ui(sound)


## The player now sounding `sound`, or null when nobody is near enough to hear it or
## too many of the same are already playing.
func play(sound: StringName, pos: Vector3, volume_db := 0.0) -> AudioStreamPlayer3D:
	var p: Dictionary = _profiles.get(sound, PROFILES.get(sound, {}))
	if p.is_empty():
		push_error("Sfx.play: no profile for '%s'; add one to PROFILES or Sfx.register it" % sound)
		return null
	if not _in_earshot(pos, p.range) or _count(sound) >= p.limit:
		return null
	var i := _free_voice()
	var v := _voices[i]
	v.stream = SoundBank.stream(sound, _rng.randi() % SoundBank.variants(sound))
	v.unit_size = p.unit
	v.max_distance = p.range
	v.volume_db = p.db + volume_db
	# A few percent either way, so a burst or a walk never repeats exactly.
	v.pitch_scale = _rng.randf_range(0.94, 1.06)
	v.global_position = pos
	v.play()
	_playing[i] = sound
	_started[i] = Time.get_ticks_msec()
	return v


func cut(sound: StringName) -> void:
	for i in VOICES:
		if _playing[i] == sound:
			_voices[i].stop()


func step(pos: Vector3, volume_db: float) -> AudioStreamPlayer3D:
	# Checked before the ground lookup: most people walk out of earshot.
	if not _in_earshot(pos, STEP_REACH):
		return null
	var surface: StringName = footing.call(pos)
	var sound: StringName = _steps.get(surface, STEPS.get(surface, &""))
	if sound == &"":
		push_error("Sfx.step: no footstep for surface '%s'; add it to STEPS or Sfx.register_footing it" % surface)
		return null
	return play(sound, pos, volume_db)


func play_ui(sound: StringName) -> void:
	for u in _ui:
		if not u.playing:
			u.stream = SoundBank.stream(sound)
			u.volume_db = UI_DB.get(sound, 0.0)
			u.play()
			return


## How many voices are busy now.
func busy() -> int:
	return sounding().size()


## The sounds playing now, one entry per busy voice.
func sounding() -> Array[StringName]:
	var out: Array[StringName] = []
	for i in VOICES:
		if _voices[i].playing:
			out.append(_playing[i])
	return out


func voice_count() -> int:
	return _voices.size()


func _in_earshot(pos: Vector3, reach: float) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.global_position.distance_to(pos) <= reach


func _count(sound: StringName) -> int:
	var n := 0
	for i in VOICES:
		if _playing[i] == sound and _voices[i].playing:
			n += 1
	return n


## A voice that is free, else the one that has played longest.
func _free_voice() -> int:
	var oldest := 0
	for i in VOICES:
		if not _voices[i].playing:
			return i
		if _started[i] < _started[oldest]:
			oldest = i
	return oldest
