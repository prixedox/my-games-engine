class_name WeaponSpecs
extends RefCounted
## The player's weapons. Fictional names, no real manufacturer marks.
## A game adds its own with register(): each new kind is drawn, animated and heard as the
## built-in weapon its spec names in `looks`, and sits in the number-key slot `group`.

const ORDER: Array[StringName] = [
	&"fists", &"knife", &"bat", &"crowbar", &"pistol", &"sokol", &"shotgun", &"vosa",
	&"samopal", &"bolt_rifle", &"molotov", &"grenade",
]
## Number key k picks group k: pressing it again steps to the next owned weapon in it.
const GROUPS: Array[Array] = [
	[&"fists", &"knife", &"bat", &"crowbar"],
	[&"pistol", &"sokol"],
	[&"shotgun"],
	[&"vosa"],
	[&"samopal", &"bolt_rifle"],
	[&"molotov", &"grenade"],
]
const MELEE_KEYS: Array[String] = ["name", "kind", "damage", "cooldown", "reach"]
const THROWN_KEYS: Array[String] = ["name", "kind", "damage", "cooldown", "mag", "reload", "radius", "throw_speed", "pickup_ammo"]
const ADDED_KEYS: Array[String] = ["looks", "group"]
const HITSCAN_KEYS: Array[String] = ["name", "kind", "damage", "cooldown", "mag", "reload", "range", "spread_move", "spread_aim"]

const _SPECS := {
	&"fists": {name = "pěst", kind = &"melee", damage = 8.0, cooldown = 0.45, reach = 1.2},
	# Short and quick: closer than the bat, but it cuts deep.
	&"knife": {name = "nůž", kind = &"melee", damage = 30.0, cooldown = 0.4, reach = 1.1},
	&"bat": {name = "pálka", kind = &"melee", damage = 22.0, cooldown = 0.75, reach = 1.7},
	# Heavier and shorter than the bat: hits harder, swings slower. Sounds like the bat.
	&"crowbar": {name = "páčidlo", kind = &"melee", damage = 30.0, cooldown = 0.9, reach = 1.5, sounds = &"bat"},
	&"pistol": {
		name = "Pistole P91", kind = &"hitscan", damage = 25.0, cooldown = 0.25, mag = 12,
		reload = 1.6, range = 80.0, spread_move = 1.5, spread_aim = 0.4,
		pickup_ammo = 12, kick = 0.2,
		enemy = {damage = 7.0, every = 1.4, hit_chance = 0.35, burst = 1, keep = 9.0, range = 24.0},
	},
	# A heavy service pistol of the eastern pattern: eight rounds, each hitting harder
	# than the P91's, with more kick.
	&"sokol": {
		name = "Pistole Sokol", kind = &"hitscan", damage = 34.0, cooldown = 0.35, mag = 8,
		reload = 1.8, range = 70.0, spread_move = 2.0, spread_aim = 0.5,
		pickup_ammo = 16, kick = 0.3,
	},
	# Damage is per pellet; spread is the pellet cone, not the aim.
	&"shotgun": {
		name = "Upilovaná brokovnice", kind = &"hitscan", damage = 14.0, cooldown = 0.3, mag = 2,
		reload = 2.4, range = 30.0, spread_move = 6.0, spread_aim = 4.5,
		pellets = 8, falloff_from = 4.0, falloff_to = 22.0, knock_down = 6.0,
		pickup_ammo = 8, kick = 0.65, two_handed = true,
		enemy = {damage = 30.0, every = 1.9, hit_chance = 0.6, burst = 1, keep = 5.0, range = 14.0},
	},
	&"vosa": {
		name = "Vosa", kind = &"hitscan", damage = 9.0, cooldown = 0.07, mag = 20,
		reload = 1.4, range = 50.0, spread_move = 3.0, spread_aim = 1.0,
		auto = true, climb = 0.5, climb_max = 6.0, climb_recover = 10.0,
		pickup_ammo = 40, kick = 0.1,
		enemy = {damage = 5.0, every = 1.6, hit_chance = 0.3, burst = 5, keep = 8.0, range = 22.0},
	},
	# The army's rifle, sold off by the crate from barracks the Soviets left: hits hard, far,
	# and climbs on a long burst.
	&"samopal": {
		name = "Samopal 61", kind = &"hitscan", damage = 24.0, cooldown = 0.1, mag = 30,
		reload = 2.0, range = 120.0, spread_move = 3.5, spread_aim = 0.5,
		auto = true, climb = 0.8, climb_max = 7.0, climb_recover = 8.0,
		pickup_ammo = 30, kick = 0.25, two_handed = true,
		enemy = {damage = 9.0, every = 1.8, hit_chance = 0.35, burst = 3, keep = 12.0, range = 32.0},
	},
	# An old bolt-action army rifle: five rounds, slow to work, and dead on when aimed
	# standing still.
	&"bolt_rifle": {
		name = "Opakovačka", kind = &"hitscan", damage = 120.0, cooldown = 1.3, mag = 5,
		reload = 3.0, range = 220.0, spread_move = 4.0, spread_aim = 0.12,
		pickup_ammo = 10, kick = 0.5, two_handed = true,
	},
	# Thrown: one in the hand, the next taken from the pocket. Damage is per second for the fire.
	&"molotov": {
		name = "Zápalná láhev", kind = &"thrown", damage = 30.0, cooldown = 0.8, mag = 1,
		reload = 0.5, radius = 1.8, throw_speed = 15.0, burn_s = 8.0, pickup_ammo = 3,
	},
	&"grenade": {
		name = "Granát", kind = &"thrown", damage = 140.0, cooldown = 0.8, mag = 1,
		reload = 0.5, radius = 6.0, throw_speed = 17.0, fuse = 2.2, pickup_ammo = 3,
	},
}


## A game's own weapons (and built-ins it replaced), beside _SPECS.
static var _added: Dictionary = {}


## Adds a game's weapon, or replaces a built-in one (to rename or retune it), after checking it;
## false after a push_error naming what is wrong. A new kind needs `looks` (a built-in id it is
## drawn and heard as) and `group` (its number-key slot, an index into GROUPS); a replaced
## built-in keeps its own look and slot.
static func register(id: StringName, spec: Dictionary) -> bool:
	var err := validate(spec)
	if err == "" and not _SPECS.has(id):
		for key in ADDED_KEYS:
			if not spec.has(key):
				err = "a new weapon needs '%s'" % key
				break
	if err == "" and spec.has("group") and not (spec.group is int and spec.group >= 0 and spec.group < GROUPS.size()):
		err = "group %s is not a slot, expected 0 to %d" % [spec.group, GROUPS.size() - 1]
	if err == "" and _SPECS.has(id) and (spec.has("looks") or spec.has("group")):
		err = "a built-in weapon keeps its own look and slot; leave out 'looks' and 'group'"
	if err != "":
		push_error("WeaponSpecs.register: '%s': %s" % [id, err])
		return false
	_added[id] = spec.duplicate(true)
	return true


## Every weapon in the order the arsenal lists them: the built-in ORDER, then the registered ones.
static func order() -> Array[StringName]:
	var out: Array[StringName] = ORDER.duplicate()
	for id: StringName in _added:
		if not id in out:
			out.append(id)
	return out


## GROUPS with each registered weapon added to its slot.
static func groups() -> Array[Array]:
	var out: Array[Array] = []
	for group in GROUPS:
		out.append(group.duplicate())
	for id: StringName in _added:
		if _added[id].has("group"):
			out[_added[id].group].append(id)
	return out


## The group `id` belongs to, as an index into groups().
static func group_of(id: StringName) -> int:
	var all := groups()
	for g in all.size():
		if id in all[g]:
			return g
	push_error("WeaponSpecs.group_of: '%s' is in no group of %s" % [id, all])
	return 0


## The built-in weapon `id` is drawn and animated as: its own id unless registered with `looks`.
## Unknown ids (fists, pickups) come back as they are.
static func look_of(id: StringName) -> StringName:
	return _raw(id).get("looks", id)


## The name the weapon's sounds go by: its own id unless it borrows another's (`sounds`), or,
## for a registered weapon, the one it looks like.
static func sound_id(id: StringName) -> StringName:
	var spec := _raw(id)
	return spec.get("sounds", sound_id(spec.looks) if spec.has("looks") else id)


## True for guns held in both hands (the sawn-off, the rifle).
static func is_two_handed(id: StringName) -> bool:
	return _raw(id).get("two_handed", false)


## Share of a pellet's (or round's) damage left after `distance` metres: all of it up
## to `falloff_from`, then down in a straight line to a fifth at `falloff_to`.
static func falloff(spec: Dictionary, distance: float) -> float:
	if not spec.has("falloff_from"):
		return 1.0
	return lerpf(1.0, 0.2, clampf(inverse_lerp(spec.falloff_from, spec.falloff_to, distance), 0.0, 1.0))


## A copy of the spec, or {} after a push_error for an unknown id.
static func get_spec(id: StringName) -> Dictionary:
	if not _added.has(id) and not _SPECS.has(id):
		push_error("WeaponSpecs.get_spec: unknown weapon '%s', expected one of %s" % [id, order()])
		return {}
	var spec: Dictionary = _raw(id).duplicate(true)
	spec.id = id
	return spec


## The stored spec (not a copy), {} for an unknown id.
static func _raw(id: StringName) -> Dictionary:
	return _added.get(id, _SPECS.get(id, {}))


static func validate(spec: Dictionary) -> String:
	if not spec.has("kind"):
		return "weapon spec %s has no kind" % spec
	var keys: Array[String] = {&"melee": MELEE_KEYS, &"thrown": THROWN_KEYS}.get(spec.kind, HITSCAN_KEYS)
	for key in keys:
		if not spec.has(key):
			return "weapon %s is missing '%s'" % [spec.get("name", "?"), key]
	if spec.damage <= 0.0 or spec.cooldown <= 0.0:
		return "weapon %s needs positive damage and cooldown" % spec.name
	if spec.has("enemy"):
		for key: String in ["damage", "every", "hit_chance", "burst", "keep", "range"]:
			if not spec.enemy.has(key):
				return "weapon %s's enemy use is missing '%s'" % [spec.name, key]
	if spec.has("looks"):
		if not _SPECS.has(spec.looks):
			return "weapon %s looks like '%s', which is not a built-in weapon of %s" % [spec.name, spec.looks, ORDER]
		if _SPECS[spec.looks].kind != spec.kind:
			return "weapon %s is %s but looks like '%s', which is %s" % [spec.name, spec.kind, spec.looks, _SPECS[spec.looks].kind]
	return ""
