class_name CarFx
extends Node3D
## A car's running effects: exhaust puffs while it is driven (thicker on the throttle),
## and tyre smoke and skid marks wherever a wheel slides.

## A wheel on the ground with less grip than this (VehicleWheel3D.get_skidinfo: 1 is full
## grip) is sliding.
const SKID_GRIP := 0.6
const SKID_MIN_SPEED := 3.0
## Distance a sliding wheel travels between skid strips.
const MARK_STEP := 0.3

var car: Car
## How hard the worst wheel slides: 0 gripping, 1 no grip at all. CarAudio squeals with it.
var slip := 0.0
var exhaust: CPUParticles3D
var tyre_smoke: CPUParticles3D
var _exhaust_tint: Color
## Per wheel: where its current skid strip started, or null while it grips.
var _mark_from: Array = []
var _marks: SkidMarks


static func attach(target: Car) -> CarFx:
	var fx := CarFx.new()
	fx.name = "Fx"
	fx.car = target
	fx._exhaust_tint = (target.spec.smoke_tint as Color).lightened(0.35)
	fx.exhaust = _emitter("Exhaust", 10, 0.9)
	fx.exhaust.position = CarParts.exhaust_point(target.kind)
	fx.exhaust.direction = Vector3.BACK
	fx.exhaust.spread = 12.0
	fx.exhaust.gravity = Vector3(0, 0.5, 0)
	fx.add_child(fx.exhaust)
	fx.tyre_smoke = _emitter("TyreSmoke", 24, 1.4)
	fx.tyre_smoke.direction = Vector3.UP
	fx.tyre_smoke.spread = 60.0
	fx.tyre_smoke.initial_velocity_min = 0.4
	fx.tyre_smoke.initial_velocity_max = 1.2
	fx.tyre_smoke.gravity = Vector3(0, 0.3, 0)
	fx.tyre_smoke.scale_amount_min = 0.8
	fx.tyre_smoke.scale_amount_max = 1.8
	fx.tyre_smoke.color = Color(0.85, 0.85, 0.85, 0.3)
	fx.add_child(fx.tyre_smoke)
	fx._mark_from.resize(target.wheels.size())
	target.add_child(fx)
	return fx


## Puffs left behind in the world (not dragged along with the car), fading as they rise.
static func _emitter(node_name: String, amount: int, lifetime: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = node_name
	p.emitting = false
	p.amount = amount
	p.lifetime = lifetime
	p.local_coords = false
	p.mesh = CarBuilder.puff_mesh()
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.8))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	p.color_ramp = fade
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


func _physics_process(_delta: float) -> void:
	var driving := car.occupied and not car.is_wrecked()
	var fast := car.linear_velocity.length() > SKID_MIN_SPEED
	exhaust.emitting = driving
	if not driving and not fast:
		# Parked: nothing to do, and most cars are parked.
		if tyre_smoke.emitting:
			tyre_smoke.emitting = false
			_mark_from.fill(null)
		slip = 0.0
		return
	if driving:
		var t := car.throttle_input()
		exhaust.color = Color(_exhaust_tint, lerpf(0.15, 0.45, t))
		exhaust.scale_amount_min = lerpf(0.12, 0.25, t)
		exhaust.scale_amount_max = lerpf(0.25, 0.5, t)
		exhaust.initial_velocity_min = lerpf(0.4, 1.2, t)
		exhaust.initial_velocity_max = lerpf(0.8, 2.0, t)
	var worst := -1
	var worst_grip := SKID_GRIP
	for i in car.wheels.size():
		var w := car.wheels[i]
		if not (fast and w.is_in_contact() and w.get_skidinfo() < SKID_GRIP):
			_mark_from[i] = null
			continue
		_lay_mark(i, w)
		if w.get_skidinfo() < worst_grip:
			worst = i
			worst_grip = w.get_skidinfo()
	tyre_smoke.emitting = worst >= 0
	slip = 1.0 - worst_grip / SKID_GRIP if worst >= 0 else 0.0
	if worst >= 0:
		tyre_smoke.global_position = car.wheels[worst].get_contact_point()


func _lay_mark(i: int, w: VehicleWheel3D) -> void:
	var at := w.get_contact_point()
	if _mark_from[i] == null:
		_mark_from[i] = at
		return
	if at.distance_to(_mark_from[i]) < MARK_STEP:
		return
	if _marks == null:
		_marks = get_tree().get_first_node_in_group(SkidMarks.GROUP) as SkidMarks
	# A world without a SkidMarks node (a bare test scene) just gets no marks.
	if _marks:
		_marks.add(_mark_from[i], at, w.get_contact_normal())
	_mark_from[i] = at
