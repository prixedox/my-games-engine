class_name CarPose
extends RefCounted
## Fixed sitting poses for a BodyMesh in a car seat, set straight on its skeleton by bone
## name so they hold while the body's own animation is switched off.

## Bone name -> Euler rotation. Positive X swings a limb forward and leans the spine back.
const LEGS := {
	"Spine": Vector3(0.12, 0, 0), "Neck": Vector3(-0.1, 0, 0),
	"L_Thigh": Vector3(1.45, 0, 0.06), "R_Thigh": Vector3(1.45, 0, -0.06),
	"L_Shin": Vector3(-1.3, 0, 0), "R_Shin": Vector3(-1.3, 0, 0),
}
## Hands at ten to two on the wheel.
const DRIVER_ARMS := {
	"L_UpperArm": Vector3(1.0, 0, 0.18), "R_UpperArm": Vector3(1.0, 0, -0.18),
	"L_Forearm": Vector3(0.55, 0, 0), "R_Forearm": Vector3(0.55, 0, 0),
}
const PASSENGER_ARMS := {
	"L_UpperArm": Vector3(0.25, 0, 0.1), "R_UpperArm": Vector3(0.25, 0, -0.1),
	"L_Forearm": Vector3(1.0, 0, 0), "R_Forearm": Vector3(1.0, 0, 0),
}


## Astride a motorbike: knees out round the tank, leaning forward to the bars.
const RIDER := {
	"Spine": Vector3(-0.25, 0, 0), "Chest": Vector3(-0.1, 0, 0), "Neck": Vector3(0.2, 0, 0), "Head": Vector3(0.1, 0, 0),
	"L_Thigh": Vector3(1.15, 0, 0.3), "R_Thigh": Vector3(1.15, 0, -0.3),
	"L_Shin": Vector3(-1.45, 0, 0), "R_Shin": Vector3(-1.45, 0, 0),
	"L_UpperArm": Vector3(1.05, 0, 0.32), "R_UpperArm": Vector3(1.05, 0, -0.32),
	"L_Forearm": Vector3(0.35, 0, 0), "R_Forearm": Vector3(0.35, 0, 0),
}


static func sit_driver(body: BodyMesh) -> void:
	_pose(body, LEGS)
	_pose(body, DRIVER_ARMS)


static func sit_passenger(body: BodyMesh) -> void:
	_pose(body, LEGS)
	_pose(body, PASSENGER_ARMS)


static func ride(body: BodyMesh) -> void:
	_pose(body, RIDER)


static func _pose(body: BodyMesh, rotations: Dictionary) -> void:
	var sk := body.skeleton
	for bone_name: String in rotations:
		var bone := sk.find_bone(bone_name)
		if bone < 0:
			push_error("CarPose: the body has no bone '%s'; the seated pose needs updating" % bone_name)
			continue
		sk.set_bone_pose_rotation(bone, Quaternion.from_euler(rotations[bone_name]))
