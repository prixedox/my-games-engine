class_name Pickup
extends Area3D
## Something lying on the estate to grab by walking over it. Comes back a minute later.

const RADIUS := 0.8
const RESPAWN_S := 60.0
const SPIN_RATE := 2.0
const ARMOUR := 50.0

var kind: StringName
var _available := true


func _init() -> void:
	collision_layer = 0
	collision_mask = Layers.BODIES
	monitorable = false
	body_entered.connect(_on_body_entered)


func is_available() -> bool:
	return _available


## Gives the pickup to `player`; false when gone, when they are dead, or when it is of no use.
func take(player: Player, arsenal: Arsenal) -> bool:
	if not _available or player.health.is_dead():
		return false
	match kind:
		&"ammo":
			var gun := ammo_for(arsenal)
			if gun == &"":
				return false
			# Two magazines' worth, or a box of shells.
			arsenal.give(gun, WeaponSpecs.get_spec(gun).pickup_ammo * 2)
		&"armour":
			if player.health.armour >= Health.MAX_ARMOUR:
				return false
			player.health.add_armour(ARMOUR)
		_:
			# Any weapon WeaponSpecs knows, a game's registered ones too; a melee weapon has no ammo.
			var spec := WeaponSpecs.get_spec(kind)
			if spec.has("pickup_ammo"):
				arsenal.give(kind, spec.pickup_ammo)
			else:
				arsenal.give(kind)
	_available = false
	visible = false
	get_tree().create_timer(RESPAWN_S, false, true).timeout.connect(_respawn)
	return true


## The gun an ammo box feeds: the one in hand, else the first owned gun; &"" if none.
static func ammo_for(arsenal: Arsenal) -> StringName:
	if arsenal.states[arsenal.current].is_gun():
		return arsenal.current
	for id in arsenal.owned():
		if arsenal.states[id].is_gun():
			return id
	return &""


func _respawn() -> void:
	_available = true
	visible = true


func _on_body_entered(body: Node3D) -> void:
	var player := body as Player
	if player:
		var arsenal: Arsenal = player.get_node_or_null("Arsenal")
		if arsenal:
			take(player, arsenal)


func _process(delta: float) -> void:
	get_node("Spinner").rotate_y(SPIN_RATE * delta)
