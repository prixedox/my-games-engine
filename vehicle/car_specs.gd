class_name CarSpecs
extends RefCounted
## Stats and proportions of the estate's everyday cars. All fictional designs.
## Car-local axes: -Z is forward, +Z the rear; body sizes are width, height, length.

const KINDS: Array[StringName] = [&"lidovka", &"hranatka", &"dvoutaktka"]
const REQUIRED_KEYS: Array[String] = [
	"name", "mass", "top_speed", "engine_force", "reverse_speed", "drive",
	"body", "cabin", "cabin_offset", "wheelbase", "track", "smoke_tint",
]

const _SPECS := {
	# Rear-engine four-door saloon, the most common car on the estate.
	&"lidovka": {
		name = "Lidovka", mass = 900.0, top_speed = 36.0, engine_force = 4200.0, reverse_speed = 6.0,
		drive = &"rear", body = Vector3(1.6, 0.75, 4.2), cabin = Vector3(1.45, 0.6, 2.0), cabin_offset = -0.1,
		wheelbase = 2.4, track = 1.3, smoke_tint = Color("8a8a8a"),
	},
	# Boxy front-drive hatchback, the new car everyone wanted.
	&"hranatka": {
		name = "Hranatka", mass = 920.0, top_speed = 40.0, engine_force = 4600.0, reverse_speed = 6.0,
		drive = &"front", body = Vector3(1.62, 0.75, 3.8), cabin = Vector3(1.5, 0.62, 2.2), cabin_offset = 0.35,
		wheelbase = 2.45, track = 1.4, smoke_tint = Color("8a8a8a"),
	},
	# Small two-stroke saloon with a blue-grey exhaust.
	&"dvoutaktka": {
		name = "Dvoutaktka", mass = 650.0, top_speed = 30.0, engine_force = 2600.0, reverse_speed = 5.0,
		drive = &"rear", body = Vector3(1.5, 0.7, 3.5), cabin = Vector3(1.38, 0.6, 1.8), cabin_offset = 0.05,
		wheelbase = 2.0, track = 1.2, smoke_tint = Color("7f8fa8"),
	},
}


## A copy of the spec for `kind`, or {} after a push_error for an unknown kind.
static func get_spec(kind: StringName) -> Dictionary:
	if not _SPECS.has(kind):
		push_error("CarSpecs.get_spec: unknown car '%s', expected one of %s" % [kind, KINDS])
		return {}
	return _SPECS[kind].duplicate()


## "" when the spec is usable, else what is wrong with it.
static func validate(spec: Dictionary) -> String:
	for key in REQUIRED_KEYS:
		if not spec.has(key):
			return "car spec %s is missing '%s'" % [spec.get("name", "?"), key]
	if spec.mass < 400.0 or spec.mass > 2000.0:
		return "car %s mass %.0f kg is outside 400..2000" % [spec.name, spec.mass]
	if spec.wheelbase >= spec.body.z:
		return "car %s wheelbase %.2f m must be shorter than its body (%.2f m)" % [spec.name, spec.wheelbase, spec.body.z]
	if spec.track >= spec.body.x:
		return "car %s track %.2f m must be narrower than its body (%.2f m)" % [spec.name, spec.track, spec.body.x]
	return ""
