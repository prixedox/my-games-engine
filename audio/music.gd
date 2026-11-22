class_name Music
extends Node
## The score: one cue at a time on the Music bus, cross-faded when the cue changes and
## ducked under cutscenes so the lines read. `choose` says which cue fits the moment.

const CROSSFADE_S := 1.5
const DUCK_S := 0.5
## Each cue's level: the theme carries the title, the mission cue sits under the action.
const CUE_DB := {&"theme": -6.0, &"tension": -14.0, &"radio_pop": -10.0, &"radio_brass": -10.0}
const DUCK_DB := -8.0

## Returns the cue that should be playing now, &"" for none; asked every frame.
var choose: Callable
var _players: Array[AudioStreamPlayer] = []
var _cues: Array[StringName] = [&"", &""]
var _gains: Array[float] = [0.0, 0.0]
## Which of the two players carries the current cue; the other fades out.
var _front := 0
var _ducked := false
var _duck := 0.0


## The theme behind the title; at the wheel, the car radio's station (`radio`, &"" when
## on foot or switched off) even in a mission; else the tense cue during a story mission
## and silence (the city ambience) in free roam.
static func cue_for(on_title: bool, in_mission: bool, radio := &"") -> StringName:
	if on_title:
		return &"theme"
	if radio != &"":
		return radio
	return &"tension" if in_mission else &""


func _init() -> void:
	name = "Music"
	# Plays on under the pause menu.
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = AudioBuses.MUSIC
		add_child(p)
		_players.append(p)


## The cue now playing or fading in, &"" for none.
func current() -> StringName:
	return _cues[_front]


## Cues whose player is running, fading ones included.
func audible() -> Array[StringName]:
	var out: Array[StringName] = []
	for i in 2:
		if _players[i].playing:
			out.append(_cues[i])
	return out


func duck(on: bool) -> void:
	_ducked = on


func is_ducked() -> bool:
	return _ducked


## Starts `cue` from its top on the free player and lets the other fade out.
func play(cue: StringName) -> void:
	if cue == _cues[_front]:
		return
	_front = 1 - _front
	_cues[_front] = cue
	_gains[_front] = 0.0
	var p := _players[_front]
	p.stop()
	if cue != &"":
		p.stream = SoundBank.music(cue)
		p.volume_db = -80.0
		p.play()


func _process(delta: float) -> void:
	if choose.is_valid():
		play(choose.call())
	_duck = move_toward(_duck, 1.0 if _ducked else 0.0, delta / DUCK_S)
	for i in 2:
		var want := 1.0 if i == _front and _cues[i] != &"" else 0.0
		_gains[i] = move_toward(_gains[i], want, delta / CROSSFADE_S)
		var p := _players[i]
		if not p.playing:
			continue
		if _gains[i] <= 0.0 and want == 0.0:
			p.stop()
		else:
			p.volume_db = CUE_DB[_cues[i]] + DUCK_DB * _duck + linear_to_db(maxf(_gains[i], 0.0001))
