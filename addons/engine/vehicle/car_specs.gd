class_name CarSpecs
extends RefCounted
## Stats, proportions and look of every car. The engine has the 1991 estate's cars built in (KINDS);
## a game adds its own with `register` and lists them all with `kinds`. All fictional designs.
## Car-local axes: -Z is forward, +Z the rear; body sizes are width, height, length.
##
## `engine` is &"four" (four-stroke) or &"two" (two-stroke). `shape`: how far the nose and tail drop
## (fraction of body height) and over what length, and how far the windscreen and rear window rake
## forward and back, in metres. `style`: bumper (&"chrome" or &"black"), headlamps (&"round" or
## &"rect"), rear doors drawn, wheel rim and hub colours and bolt holes, tail lamp lens size, grille
## (&"slats", &"bars" or &"badge" for a rear-engined nose), louvres on the rear deck, a rear wiper,
## a white roof left unpainted, the paint (a TexCache kind: &"car_paint" for 1991's, &"car_paint_modern")
## and the rim's radius inside the 0.3 m tyre (bigger: a thinner tyre wall). Bumpers can also be &"body"
## (painted, today's look) and headlamps &"slim". `shape.shoulder` rounds the body's top edge (m).

const KINDS: Array[StringName] = [&"lidovka", &"hranatka", &"dvoutaktka"]
## Built in but kept out of KINDS (so out of car parks and random traffic): a city bus, for
## TrafficDriver.attach_bus. Light for its size: the engine's wheels and suspension are tuned for
## cars of 400 to 2500 kg.
const BUS := &"autobus"
## Built in, kept out of KINDS too: a motorbike (a spec with `wheels = 2`).
const BIKE := &"motorka"
## A two-wheeler (`wheels = 2`) needs these instead: `body` is its frame (width at the bars, height,
## length), `cabin` the room its rider takes (the roof exit stands on it), `seat` the rider's hips
## (local), `track` the narrow footprint of its stabilised physics wheels; `style` only colours wheels
## and names the paint.
const BIKE_KEYS: Array[String] = [
	"name", "mass", "top_speed", "engine_force", "reverse_speed", "engine",
	"body", "cabin", "cabin_offset", "wheelbase", "track", "smoke_tint", "seat", "style",
]
const BIKE_STYLE_KEYS: Array[String] = ["rim", "hub", "holes", "rim_radius", "paint"]
const REQUIRED_KEYS: Array[String] = [
	"name", "mass", "top_speed", "engine_force", "reverse_speed", "drive", "engine",
	"body", "cabin", "cabin_offset", "wheelbase", "track", "smoke_tint", "shape", "style",
]
const SHAPE_KEYS: Array[String] = ["nose_drop", "nose_len", "tail_drop", "tail_len", "screen", "rear_screen", "shoulder"]
const STYLE_KEYS: Array[String] = [
	"bumper", "head", "rear_doors", "rim", "hub", "holes", "tail", "grille", "deck_louvres", "rear_wiper", "white_roof",
	"paint", "rim_radius",
]

const _SPECS := {
	# A two-stroke road bike, the estate's commuter.
	&"motorka": {
		name = "Motorka", wheels = 2, mass = 160.0, top_speed = 30.0, engine_force = 900.0, reverse_speed = 2.0,
		engine = &"two", body = Vector3(0.7, 0.55, 2.0), cabin = Vector3(0.5, 0.9, 0.7), cabin_offset = 0.15,
		wheelbase = 1.35, track = 0.36, smoke_tint = Color("7f8fa8"), seat = Vector3(0, 0.82, 0.15),
		style = {rim = Color("b4b6b8"), hub = Color("c8cacc"), holes = 0, rim_radius = 0.24, paint = &"car_paint"},
	},
	# A long city bus: flat front and back, windows the whole length.
	&"autobus": {
		name = "Autobus", mass = 2500.0, top_speed = 22.0, engine_force = 4500.0, reverse_speed = 4.0,
		drive = &"rear", body = Vector3(2.5, 1.05, 11.0), cabin = Vector3(2.45, 1.55, 10.4), cabin_offset = 0.0,
		wheelbase = 6.0, track = 2.05, smoke_tint = Color("5a5a5a"), engine = &"four",
		shape = {nose_drop = 0.04, nose_len = 0.2, tail_drop = 0.04, tail_len = 0.2, screen = 0.12, rear_screen = 0.05, shoulder = 0.1},
		style = {
			bumper = &"black", head = &"rect", rear_doors = false, rim = Color("8e9092"), hub = Color("2a2a2a"), holes = 8,
			tail = Vector2(0.2, 0.3), grille = &"slats", deck_louvres = false, rear_wiper = false, white_roof = true,
			paint = &"car_paint", rim_radius = 0.22,
		},
	},
	# Rear-engine four-door saloon, the most common car on the estate.
	&"lidovka": {
		name = "Lidovka", mass = 900.0, top_speed = 36.0, engine_force = 4200.0, reverse_speed = 6.0,
		drive = &"rear", body = Vector3(1.6, 0.75, 4.2), cabin = Vector3(1.45, 0.6, 2.0), cabin_offset = -0.1,
		wheelbase = 2.4, track = 1.3, smoke_tint = Color("8a8a8a"), engine = &"four",
		shape = {nose_drop = 0.3, nose_len = 0.55, tail_drop = 0.25, tail_len = 0.5, screen = 0.45, rear_screen = 0.4, shoulder = 0.12},
		style = {
			bumper = &"chrome", head = &"round", rear_doors = true, rim = Color("b4b6b8"), hub = Color("e0e2e4"), holes = 6,
			tail = Vector2(0.12, 0.2), grille = &"badge", deck_louvres = true, rear_wiper = false, white_roof = false,
			paint = &"car_paint", rim_radius = 0.205,
		},
	},
	# Boxy front-drive hatchback, the new car everyone wanted.
	&"hranatka": {
		name = "Hranatka", mass = 920.0, top_speed = 40.0, engine_force = 4600.0, reverse_speed = 6.0,
		drive = &"front", body = Vector3(1.62, 0.75, 3.8), cabin = Vector3(1.5, 0.62, 2.2), cabin_offset = 0.35,
		wheelbase = 2.45, track = 1.4, smoke_tint = Color("8a8a8a"), engine = &"four",
		shape = {nose_drop = 0.22, nose_len = 0.3, tail_drop = 0.12, tail_len = 0.2, screen = 0.5, rear_screen = 0.12, shoulder = 0.12},
		style = {
			bumper = &"black", head = &"rect", rear_doors = true, rim = Color("8e9092"), hub = Color("1e1e1e"), holes = 4,
			tail = Vector2(0.32, 0.12), grille = &"slats", deck_louvres = false, rear_wiper = true, white_roof = false,
			paint = &"car_paint", rim_radius = 0.205,
		},
	},
	# Small two-stroke saloon with a blue-grey exhaust.
	&"dvoutaktka": {
		name = "Dvoutaktka", mass = 650.0, top_speed = 30.0, engine_force = 2600.0, reverse_speed = 5.0,
		drive = &"rear", body = Vector3(1.5, 0.7, 3.5), cabin = Vector3(1.38, 0.6, 1.8), cabin_offset = 0.05,
		wheelbase = 2.0, track = 1.2, smoke_tint = Color("7f8fa8"), engine = &"two",
		shape = {nose_drop = 0.35, nose_len = 0.6, tail_drop = 0.3, tail_len = 0.45, screen = 0.4, rear_screen = 0.3, shoulder = 0.12},
		style = {
			bumper = &"chrome", head = &"round", rear_doors = false, rim = Color("d6cfb8"), hub = Color("c8cacc"), holes = 4,
			tail = Vector2(0.17, 0.1), grille = &"bars", deck_louvres = false, rear_wiper = false, white_roof = true,
			paint = &"car_paint", rim_radius = 0.205,
		},
	},
}


## A game's own cars, beside _SPECS.
static var _added: Dictionary = {}


## Adds a game's car (or replaces a built-in one) after checking it; false after a push_error naming
## what is wrong.
static func register(kind: StringName, spec: Dictionary) -> bool:
	var err := validate(spec)
	if err != "":
		push_error("CarSpecs.register: '%s': %s" % [kind, err])
		return false
	_added[kind] = spec.duplicate(true)
	return true


## Every car a game can build: the built-in KINDS, then the registered ones.
static func kinds() -> Array[StringName]:
	var out: Array[StringName] = KINDS.duplicate()
	for kind: StringName in _added:
		if not kind in out:
			out.append(kind)
	return out


## A copy of the spec for `kind`, or {} after a push_error for an unknown kind.
static func get_spec(kind: StringName) -> Dictionary:
	if _added.has(kind):
		return _added[kind].duplicate(true)
	if not _SPECS.has(kind):
		push_error("CarSpecs.get_spec: unknown car '%s', expected one of %s" % [kind, kinds()])
		return {}
	return _SPECS[kind].duplicate(true)


## True for a two-wheeler: built, seated and ridden as a motorbike.
static func is_bike(spec: Dictionary) -> bool:
	return spec.get("wheels", 4) == 2


## "" when the spec is usable, else what is wrong with it.
static func validate(spec: Dictionary) -> String:
	if not spec.get("wheels", 4) in [2, 4]:
		return "car spec %s has %s wheels, expected 2 or 4" % [spec.get("name", "?"), spec.wheels]
	if is_bike(spec):
		return _validate_bike(spec)
	for key in REQUIRED_KEYS:
		if not spec.has(key):
			return "car spec %s is missing '%s'" % [spec.get("name", "?"), key]
	for key in SHAPE_KEYS:
		if not spec.shape.has(key):
			return "car spec %s shape is missing '%s'" % [spec.name, key]
	for key in STYLE_KEYS:
		if not spec.style.has(key):
			return "car spec %s style is missing '%s'" % [spec.name, key]
	if not spec.engine in [&"four", &"two"]:
		return "car %s engine '%s' is not &\"four\" or &\"two\"" % [spec.name, spec.engine]
	if not spec.style.bumper in [&"chrome", &"black", &"body"]:
		return "car %s bumper '%s' is not &\"chrome\", &\"black\" or &\"body\"" % [spec.name, spec.style.bumper]
	if not spec.style.head in [&"round", &"rect", &"slim"]:
		return "car %s headlamps '%s' are not &\"round\", &\"rect\" or &\"slim\"" % [spec.name, spec.style.head]
	if spec.style.rim_radius < 0.15 or spec.style.rim_radius > 0.26:
		return "car %s rim radius %.3f m is outside 0.15..0.26 (the tyre is 0.3)" % [spec.name, spec.style.rim_radius]
	if not spec.style.grille in [&"slats", &"bars", &"badge"]:
		return "car %s grille '%s' is not &\"slats\", &\"bars\" or &\"badge\"" % [spec.name, spec.style.grille]
	if spec.mass < 400.0 or spec.mass > 2500.0:
		return "car %s mass %.0f kg is outside 400..2500" % [spec.name, spec.mass]
	if spec.wheelbase >= spec.body.z:
		return "car %s wheelbase %.2f m must be shorter than its body (%.2f m)" % [spec.name, spec.wheelbase, spec.body.z]
	if spec.track >= spec.body.x:
		return "car %s track %.2f m must be narrower than its body (%.2f m)" % [spec.name, spec.track, spec.body.x]
	return ""


static func _validate_bike(spec: Dictionary) -> String:
	for key in BIKE_KEYS:
		if not spec.has(key):
			return "bike spec %s is missing '%s'" % [spec.get("name", "?"), key]
	for key in BIKE_STYLE_KEYS:
		if not spec.style.has(key):
			return "bike spec %s style is missing '%s'" % [spec.name, key]
	if not spec.engine in [&"four", &"two"]:
		return "bike %s engine '%s' is not &\"four\" or &\"two\"" % [spec.name, spec.engine]
	if spec.style.rim_radius < 0.15 or spec.style.rim_radius > 0.26:
		return "bike %s rim radius %.3f m is outside 0.15..0.26 (the tyre is 0.3)" % [spec.name, spec.style.rim_radius]
	if spec.mass < 100.0 or spec.mass > 600.0:
		return "bike %s mass %.0f kg is outside 100..600" % [spec.name, spec.mass]
	if spec.wheelbase >= spec.body.z:
		return "bike %s wheelbase %.2f m must be shorter than its frame (%.2f m)" % [spec.name, spec.wheelbase, spec.body.z]
	if spec.track >= spec.body.x:
		return "bike %s track %.2f m must be narrower than its bars (%.2f m)" % [spec.name, spec.track, spec.body.x]
	return ""
