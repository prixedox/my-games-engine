class_name BodyClips
extends RefCounted
## Hand-keyed poses for BodyMesh: one-shot moves and held stances as local bone
## rotations (radians, Euler YXZ). A bone missing from a key is at rest.
## Arm and leg sign conventions: +X swings a limb forward (a knee bends with -X),
## +Z swings the right arm or leg outward and the left one inward, +Y turns a bone
## to the body's left.
##
## Overlay clips (`bones`, `keys` of [time, pose], `length`, `fade_in`, `fade_out`)
## blend over the gait; body clips (`keys` of [time, pitch, pose, curve]) move the
## whole body, pitching it forward by `pitch` (negative leans forward).

const B := BodyParts.Bone

const ARM_BONES: Array[int] = [B.L_UPPER_ARM, B.L_FOREARM, B.L_HAND, B.R_UPPER_ARM, B.R_FOREARM, B.R_HAND]
const GUN_ARM_BONES: Array[int] = [B.R_UPPER_ARM, B.R_FOREARM, B.R_HAND]
const UPPER_BONES: Array[int] = [
	B.PELVIS, B.SPINE, B.CHEST, B.NECK, B.HEAD,
	B.L_UPPER_ARM, B.L_FOREARM, B.L_HAND, B.R_UPPER_ARM, B.R_FOREARM, B.R_HAND,
]

## Seconds from the start of a fall until the body lies still, and of a get-up until it stands.
const FALL_S := 0.95
const GET_UP_S := 1.25

## Fists up by the chin, left side leading.
const GUARD := {
	B.SPINE: Vector3(-0.06, -0.08, 0), B.CHEST: Vector3(0, -0.12, 0), B.NECK: Vector3(-0.08, 0.1, 0), B.HEAD: Vector3(0, 0.1, 0),
	B.L_UPPER_ARM: Vector3(0.35, -0.35, -0.3), B.L_FOREARM: Vector3(2.2, 0, 0),
	B.R_UPPER_ARM: Vector3(0.2, 0.4, 0.3), B.R_FOREARM: Vector3(2.35, 0, 0),
}

const JAB_COCK := {
	B.SPINE: Vector3(-0.06, -0.05, 0), B.CHEST: Vector3(0, 0.0, 0), B.NECK: Vector3(-0.08, 0.05, 0),
	B.L_UPPER_ARM: Vector3(0.2, -0.3, -0.35), B.L_FOREARM: Vector3(2.4, 0, 0),
	B.R_UPPER_ARM: Vector3(0.2, 0.4, 0.3), B.R_FOREARM: Vector3(2.35, 0, 0),
}

const JAB_OUT := {
	B.SPINE: Vector3(-0.1, -0.15, 0), B.CHEST: Vector3(0, -0.3, 0), B.NECK: Vector3(-0.08, 0.2, 0), B.HEAD: Vector3(0, 0.25, 0),
	B.L_UPPER_ARM: Vector3(1.5, -0.1, 0), B.L_FOREARM: Vector3(0.1, 0, 0),
	B.R_UPPER_ARM: Vector3(0.2, 0.45, 0.3), B.R_FOREARM: Vector3(2.4, 0, 0),
}

const CROSS_COCK := {
	B.PELVIS: Vector3(0, -0.1, 0), B.SPINE: Vector3(-0.06, -0.15, 0), B.CHEST: Vector3(0, -0.25, 0), B.NECK: Vector3(-0.08, 0.2, 0), B.HEAD: Vector3(0, 0.2, 0),
	B.L_UPPER_ARM: Vector3(0.35, -0.35, -0.3), B.L_FOREARM: Vector3(2.2, 0, 0),
	B.R_UPPER_ARM: Vector3(0.0, 0.35, 0.35), B.R_FOREARM: Vector3(2.5, 0, 0),
}

const CROSS_OUT := {
	B.PELVIS: Vector3(0, 0.15, 0), B.SPINE: Vector3(-0.14, 0.2, 0), B.CHEST: Vector3(0, 0.4, 0), B.NECK: Vector3(-0.05, -0.3, 0), B.HEAD: Vector3(0, -0.4, 0),
	B.L_UPPER_ARM: Vector3(0.3, -0.5, -0.25), B.L_FOREARM: Vector3(2.3, 0, 0),
	B.R_UPPER_ARM: Vector3(1.5, 0.05, 0), B.R_FOREARM: Vector3(0.1, 0, 0),
}

## A left jab: a short cock back, a fast straight arm, back to the guard.
const JAB := {
	bones = UPPER_BONES, length = 0.45, fade_in = 0.05, fade_out = 0.14, contact = 0.11,
	keys = [[0.0, GUARD], [0.04, JAB_COCK], [0.11, JAB_OUT], [0.17, JAB_OUT], [0.34, GUARD]],
}

## A right cross: the hips and shoulders turn through to put weight behind the fist.
const CROSS := {
	bones = UPPER_BONES, length = 0.45, fade_in = 0.05, fade_out = 0.14, contact = 0.13,
	keys = [[0.0, GUARD], [0.05, CROSS_COCK], [0.13, CROSS_OUT], [0.19, CROSS_OUT], [0.38, GUARD]],
}

const BAT_WIND := {
	B.PELVIS: Vector3(0, -0.15, 0), B.SPINE: Vector3(-0.05, -0.3, 0), B.CHEST: Vector3(0, -0.5, 0), B.NECK: Vector3(0, 0.35, 0), B.HEAD: Vector3(0, 0.35, 0),
	B.R_UPPER_ARM: Vector3(0.7, -0.2, 0.75), B.R_FOREARM: Vector3(2.0, 0, 0), B.R_HAND: Vector3(1.1, 0, 0),
	B.L_UPPER_ARM: Vector3(1.2, -1.15, 0), B.L_FOREARM: Vector3(1.5, 0, 0),
}

const BAT_HIT := {
	B.PELVIS: Vector3(0, 0.15, 0), B.SPINE: Vector3(-0.1, 0.15, 0), B.CHEST: Vector3(0, 0.2, 0), B.NECK: Vector3(0, -0.2, 0), B.HEAD: Vector3(0, -0.15, 0),
	B.R_UPPER_ARM: Vector3(1.35, 0.35, 0), B.R_FOREARM: Vector3(0.25, 0, 0), B.R_HAND: Vector3(0.15, 0, 0),
	B.L_UPPER_ARM: Vector3(1.3, -0.25, 0), B.L_FOREARM: Vector3(0.55, 0, 0), B.L_HAND: Vector3(0.1, 0, 0),
}

const BAT_FOLLOW := {
	B.PELVIS: Vector3(0, 0.3, 0), B.SPINE: Vector3(-0.08, 0.35, 0), B.CHEST: Vector3(0, 0.6, 0), B.NECK: Vector3(0, -0.45, 0), B.HEAD: Vector3(0, -0.4, 0),
	B.R_UPPER_ARM: Vector3(1.2, 1.0, 0), B.R_FOREARM: Vector3(0.6, 0, 0), B.R_HAND: Vector3(0, 0, -1.3),
	B.L_UPPER_ARM: Vector3(1.15, 0.75, 0), B.L_FOREARM: Vector3(0.9, 0, 0),
}

## A two-handed bat swing from over the right shoulder, across, round to the left.
const BAT_SWING := {
	bones = UPPER_BONES, length = 0.72, fade_in = 0.06, fade_out = 0.24, contact = 0.17,
	keys = [[0.0, BAT_WIND], [0.09, BAT_WIND], [0.17, BAT_HIT], [0.32, BAT_FOLLOW], [0.44, BAT_FOLLOW]],
}

## The tool cocked by the left shoulder, the body wound to the left, the free arm low.
const BACK_WIND := {
	B.PELVIS: Vector3(0, 0.15, 0), B.SPINE: Vector3(-0.08, 0.3, 0), B.CHEST: Vector3(0, 0.5, 0), B.NECK: Vector3(0, -0.4, 0), B.HEAD: Vector3(0, -0.35, 0),
	B.R_UPPER_ARM: Vector3(1.1, 1.1, 0), B.R_FOREARM: Vector3(1.6, 0, 0), B.R_HAND: Vector3(0.5, 0, -0.8),
	B.L_UPPER_ARM: Vector3(0.2, 0, -0.3), B.L_FOREARM: Vector3(0.5, 0, 0),
}

const BACK_HIT := {
	B.PELVIS: Vector3(0, -0.05, 0), B.SPINE: Vector3(-0.1, -0.1, 0), B.CHEST: Vector3(0, -0.2, 0), B.NECK: Vector3(0, 0.15, 0), B.HEAD: Vector3(0, 0.15, 0),
	B.R_UPPER_ARM: Vector3(1.4, -0.3, 0.1), B.R_FOREARM: Vector3(0.2, 0, 0), B.R_HAND: Vector3(0, 0, 0),
	B.L_UPPER_ARM: Vector3(-0.1, 0, -0.35), B.L_FOREARM: Vector3(0.6, 0, 0),
}

const BACK_FOLLOW := {
	B.PELVIS: Vector3(0, -0.2, 0), B.SPINE: Vector3(-0.08, -0.3, 0), B.CHEST: Vector3(0, -0.5, 0), B.NECK: Vector3(0, 0.4, 0), B.HEAD: Vector3(0, 0.35, 0),
	B.R_UPPER_ARM: Vector3(1.0, -0.9, 0.5), B.R_FOREARM: Vector3(0.4, 0, 0), B.R_HAND: Vector3(0, 0, 0.9),
	B.L_UPPER_ARM: Vector3(-0.25, 0, -0.4), B.L_FOREARM: Vector3(0.6, 0, 0),
}

## Combo step 1: a one-handed back-swing returning across the body from left to right.
const BACKHAND := {
	bones = UPPER_BONES, length = 0.55, fade_in = 0.06, fade_out = 0.2, contact = 0.18,
	keys = [[0.0, BACK_WIND], [0.08, BACK_WIND], [0.18, BACK_HIT], [0.3, BACK_FOLLOW], [0.38, BACK_FOLLOW]],
}

## The tool raised above and behind the head in the right hand, the left arm out in front.
const CHOP_WIND := {
	B.SPINE: Vector3(0.12, 0, 0), B.CHEST: Vector3(0.05, -0.1, 0), B.NECK: Vector3(-0.08, 0.05, 0),
	B.R_UPPER_ARM: Vector3(2.8, 0.2, 0.2), B.R_FOREARM: Vector3(1.3, 0, 0), B.R_HAND: Vector3(-0.2, 0, 0),
	B.L_UPPER_ARM: Vector3(1.0, -0.3, 0), B.L_FOREARM: Vector3(1.2, 0, 0),
}

const CHOP_HIT := {
	B.SPINE: Vector3(-0.35, 0, 0), B.CHEST: Vector3(-0.15, 0.1, 0), B.NECK: Vector3(0.25, 0, 0), B.HEAD: Vector3(0.1, 0, 0),
	B.R_UPPER_ARM: Vector3(1.3, 0.15, 0.05), B.R_FOREARM: Vector3(0.3, 0, 0), B.R_HAND: Vector3(0.2, 0, 0),
	B.L_UPPER_ARM: Vector3(0.2, 0, -0.3), B.L_FOREARM: Vector3(0.6, 0, 0),
}

const CHOP_FOLLOW := {
	B.SPINE: Vector3(-0.45, 0, 0), B.CHEST: Vector3(-0.15, 0.1, 0), B.NECK: Vector3(0.35, 0, 0), B.HEAD: Vector3(0.1, 0, 0),
	B.R_UPPER_ARM: Vector3(0.6, 0.15, 0.05), B.R_FOREARM: Vector3(0.3, 0, 0), B.R_HAND: Vector3(0.3, 0, 0),
	B.L_UPPER_ARM: Vector3(0.1, 0, -0.35), B.L_FOREARM: Vector3(0.6, 0, 0),
}

## Combo step 2: a one-handed overhead chop.
const CHOP := {
	bones = UPPER_BONES, length = 0.6, fade_in = 0.06, fade_out = 0.2, contact = 0.24,
	keys = [[0.0, CHOP_WIND], [0.14, CHOP_WIND], [0.24, CHOP_HIT], [0.34, CHOP_FOLLOW], [0.42, CHOP_FOLLOW]],
}

## A tool's swings in combo order: strike(weapon, step) plays step % 3.
const TOOL_COMBO: Array[Dictionary] = [BAT_SWING, BACKHAND, CHOP]

## Both hands on the tool, drawn up behind the head and leaning back: the heavy blow's hold.
const HEAVY_WIND := {
	B.SPINE: Vector3(0.2, 0, 0), B.CHEST: Vector3(0.1, 0, 0), B.NECK: Vector3(-0.15, 0, 0),
	B.R_UPPER_ARM: Vector3(2.7, 0.3, 0.1), B.R_FOREARM: Vector3(1.6, 0, 0), B.R_HAND: Vector3(-0.4, 0, 0),
	B.L_UPPER_ARM: Vector3(2.7, -0.3, -0.1), B.L_FOREARM: Vector3(1.6, 0, 0), B.L_HAND: Vector3(-0.4, 0, 0),
}

const HEAVY_HIT := {
	B.SPINE: Vector3(-0.5, 0, 0), B.CHEST: Vector3(-0.2, 0, 0), B.NECK: Vector3(0.35, 0, 0), B.HEAD: Vector3(0.1, 0, 0),
	B.R_UPPER_ARM: Vector3(1.2, 0.3, 0), B.R_FOREARM: Vector3(0.25, 0, 0), B.R_HAND: Vector3(0.3, 0, 0),
	B.L_UPPER_ARM: Vector3(1.2, -0.3, 0), B.L_FOREARM: Vector3(0.25, 0, 0), B.L_HAND: Vector3(0.3, 0, 0),
}

const HEAVY_FOLLOW := {
	B.SPINE: Vector3(-0.6, 0, 0), B.CHEST: Vector3(-0.2, 0, 0), B.NECK: Vector3(0.45, 0, 0), B.HEAD: Vector3(0.1, 0, 0),
	B.R_UPPER_ARM: Vector3(0.5, 0.3, 0), B.R_FOREARM: Vector3(0.3, 0, 0), B.R_HAND: Vector3(0.3, 0, 0),
	B.L_UPPER_ARM: Vector3(0.5, -0.3, 0), B.L_FOREARM: Vector3(0.3, 0, 0), B.L_HAND: Vector3(0.3, 0, 0),
}

## The heavy blow let go: a two-handed chop straight down from HEAVY_WIND.
const HEAVY_CHOP := {
	bones = UPPER_BONES, length = 0.7, fade_in = 0.03, fade_out = 0.24, contact = 0.16,
	keys = [[0.0, HEAVY_WIND], [0.06, HEAVY_WIND], [0.16, HEAVY_HIT], [0.28, HEAVY_FOLLOW], [0.42, HEAVY_FOLLOW]],
}

## Guarding with a tool: held across the chest in both hands, a little crouched behind it.
const TOOL_GUARD := {
	B.SPINE: Vector3(-0.12, 0, 0), B.NECK: Vector3(0.08, 0, 0),
	B.R_UPPER_ARM: Vector3(0.75, 0.2, 0.3), B.R_FOREARM: Vector3(1.6, 0, 0), B.R_HAND: Vector3(0, 0, -1.2),
	B.L_UPPER_ARM: Vector3(0.75, -0.2, -0.3), B.L_FOREARM: Vector3(1.6, 0, 0),
}

## The guard punched out and up into the blow.
const TOOL_DEFLECT := {
	B.SPINE: Vector3(-0.02, 0.15, 0), B.CHEST: Vector3(0, 0.1, 0), B.NECK: Vector3(0, -0.1, 0),
	B.R_UPPER_ARM: Vector3(1.35, 0.2, 0.25), B.R_FOREARM: Vector3(0.9, 0, 0), B.R_HAND: Vector3(0, 0, -1.2),
	B.L_UPPER_ARM: Vector3(1.35, -0.2, -0.25), B.L_FOREARM: Vector3(0.9, 0, 0),
}

## A parry: the guard snaps out into the blow and comes back.
const DEFLECT := {
	bones = UPPER_BONES, length = 0.32, fade_in = 0.03, fade_out = 0.12, strike = false,
	keys = [[0.0, TOOL_GUARD], [0.06, TOOL_DEFLECT], [0.12, TOOL_DEFLECT], [0.24, TOOL_GUARD]],
}

## Pistol in both hands at shoulder height; the aim pitch is added on top.
const AIM_PISTOL := {
	B.L_UPPER_ARM: Vector3(PI / 2.0 - 0.05, -0.55, 0), B.L_FOREARM: Vector3(0.3, 0, 0),
	B.R_UPPER_ARM: Vector3(PI / 2.0, 0.15, 0),
}

## Bat cocked over the right shoulder, both hands on the handle.
const AIM_BAT := BAT_WIND

## The sawn-off shouldered: the right hand pulls the grip in, the left reaches along the
## fore-end; the gun's line (upper arm + forearm + wrist) stays level.
const AIM_SHOTGUN := {
	B.CHEST: Vector3(0, -0.12, 0), B.NECK: Vector3(-0.05, 0.08, 0), B.HEAD: Vector3(-0.05, 0.06, 0.05),
	B.R_UPPER_ARM: Vector3(PI / 2.0 - 0.45, 0.35, 0.05), B.R_FOREARM: Vector3(0.75, 0, 0), B.R_HAND: Vector3(-0.3, 0, 0),
	B.L_UPPER_ARM: Vector3(PI / 2.0 - 0.15, -0.42, 0), B.L_FOREARM: Vector3(0.25, 0, 0), B.L_HAND: Vector3(-0.1, 0, 0),
}

## Not aiming: the sawn-off held low across the body, muzzle to the ground ahead.
const CARRY_SHOTGUN := {
	B.R_UPPER_ARM: Vector3(0.35, 0.45, 0.1), B.R_FOREARM: Vector3(1.2, 0, 0), B.R_HAND: Vector3(-0.5, 0, 0),
	B.L_UPPER_ARM: Vector3(0.6, -0.55, 0), B.L_FOREARM: Vector3(0.9, 0, 0),
}

## How each gun kicks: when the kick peaks (s), how long it lasts, and how far the
## upper arm, forearm, wrist, chest and spine snap up and back (radians).
const RECOILS := {
	&"pistol": {peak = 0.035, length = 0.3, arm = 0.1, fore = 0.08, hand = 0.25, chest = 0.06, spine = 0.0},
	&"shotgun": {peak = 0.05, length = 0.5, arm = 0.16, fore = 0.08, hand = 0.12, chest = 0.12, spine = 0.07},
	&"vosa": {peak = 0.015, length = 0.12, arm = 0.035, fore = 0.03, hand = 0.09, chest = 0.02, spine = 0.0},
	&"samopal": {peak = 0.02, length = 0.16, arm = 0.06, fore = 0.04, hand = 0.06, chest = 0.05, spine = 0.02},
	&"sokol": {peak = 0.04, length = 0.34, arm = 0.13, fore = 0.1, hand = 0.3, chest = 0.07, spine = 0.0},
	&"bolt_rifle": {peak = 0.05, length = 0.55, arm = 0.14, fore = 0.07, hand = 0.08, chest = 0.12, spine = 0.08},
}

const RELOAD_HOLD := {
	B.R_UPPER_ARM: Vector3(0.55, 0.35, 0.05), B.R_FOREARM: Vector3(1.25, 0, 0), B.R_HAND: Vector3(-0.35, 0, 0),
	B.L_UPPER_ARM: Vector3(0.6, -0.65, 0), B.L_FOREARM: Vector3(1.45, 0, 0),
	B.HEAD: Vector3(-0.35, 0, 0), B.NECK: Vector3(-0.15, 0, 0),
}
const RELOAD_POCKET := {
	B.R_UPPER_ARM: Vector3(0.55, 0.35, 0.05), B.R_FOREARM: Vector3(1.25, 0, 0), B.R_HAND: Vector3(-0.35, 0, 0),
	B.L_UPPER_ARM: Vector3(-0.05, 0.1, -0.12), B.L_FOREARM: Vector3(0.9, 0, 0), B.L_HAND: Vector3(0.3, 0, 0),
	B.HEAD: Vector3(-0.3, 0, 0), B.NECK: Vector3(-0.1, 0, 0),
}
## The sawn-off broken open: muzzle tipped to the ground, the breech up by the chest.
const RELOAD_BROKEN := {
	B.R_UPPER_ARM: Vector3(0.45, 0.35, 0.05), B.R_FOREARM: Vector3(1.4, 0, 0), B.R_HAND: Vector3(-1.05, 0, 0),
	B.L_UPPER_ARM: Vector3(0.55, -0.6, 0), B.L_FOREARM: Vector3(1.55, 0, 0),
	B.HEAD: Vector3(-0.4, 0, 0), B.NECK: Vector3(-0.15, 0, 0),
}
const RELOAD_SHELLS := {
	B.R_UPPER_ARM: Vector3(0.45, 0.35, 0.05), B.R_FOREARM: Vector3(1.4, 0, 0), B.R_HAND: Vector3(-1.05, 0, 0),
	B.L_UPPER_ARM: Vector3(-0.05, 0.1, -0.12), B.L_FOREARM: Vector3(0.9, 0, 0), B.L_HAND: Vector3(0.3, 0, 0),
	B.HEAD: Vector3(-0.35, 0, 0), B.NECK: Vector3(-0.1, 0, 0),
}

## Break, two shells from the pocket, in, snap shut.
const RELOAD_SHOTGUN := {
	bones = UPPER_BONES, length = 2.4, fade_in = 0.15, fade_out = 0.3, strike = false, reload = true,
	keys = [[0.0, CARRY_SHOTGUN], [0.3, RELOAD_BROKEN], [0.7, RELOAD_SHELLS], [1.1, RELOAD_SHELLS],
		[1.5, RELOAD_BROKEN], [1.9, RELOAD_BROKEN], [2.1, RELOAD_HOLD]],
}
## Magazine out, a fresh one from the belt, in, and the bolt racked.
const RELOAD_MAG := {
	bones = UPPER_BONES, length = 1.4, fade_in = 0.12, fade_out = 0.25, strike = false, reload = true,
	keys = [[0.0, RELOAD_HOLD], [0.3, RELOAD_POCKET], [0.6, RELOAD_POCKET], [0.85, RELOAD_HOLD], [1.1, RELOAD_HOLD]],
}
const RELOAD_PISTOL := {
	bones = UPPER_BONES, length = 1.6, fade_in = 0.12, fade_out = 0.25, strike = false, reload = true,
	keys = [[0.0, RELOAD_HOLD], [0.35, RELOAD_POCKET], [0.7, RELOAD_POCKET], [0.95, RELOAD_HOLD], [1.3, RELOAD_HOLD]],
}

## Lying face down after a fall, limbs loose.
const LIE := {
	B.NECK: Vector3(0, 0.4, 0), B.HEAD: Vector3(0.1, 0.9, 0),
	B.L_UPPER_ARM: Vector3(0.15, 0, -2.3), B.L_FOREARM: Vector3(0.25, 0, 0),
	B.R_UPPER_ARM: Vector3(0.1, 0, 0.35), B.R_FOREARM: Vector3(0.15, 0, 0),
	B.L_THIGH: Vector3(0, 0, -0.12), B.L_FOOT: Vector3(-1.3, 0, 0),
	B.R_THIGH: Vector3(0.05, 0, 0.5), B.R_SHIN: Vector3(0, 0, -0.9), B.R_FOOT: Vector3(-1.2, 0, 0),
}

const BUCKLE := {
	B.PELVIS: Vector3(0.1, 0, 0), B.SPINE: Vector3(-0.3, 0, 0.05), B.CHEST: Vector3(-0.25, 0, 0), B.NECK: Vector3(-0.3, 0, 0), B.HEAD: Vector3(-0.15, 0.2, 0),
	B.L_UPPER_ARM: Vector3(0.15, 0, -0.2), B.L_FOREARM: Vector3(0.5, 0, 0),
	B.R_UPPER_ARM: Vector3(0.25, 0, 0.15), B.R_FOREARM: Vector3(0.4, 0, 0),
	B.L_THIGH: Vector3(0.85, 0, 0), B.L_SHIN: Vector3(-1.45, 0, 0), B.L_FOOT: Vector3(0.6, 0, 0),
	B.R_THIGH: Vector3(0.65, 0, 0), B.R_SHIN: Vector3(-1.25, 0, 0), B.R_FOOT: Vector3(0.6, 0, 0),
}

const TOPPLE := {
	B.SPINE: Vector3(-0.1, 0, 0), B.NECK: Vector3(0.35, 0, 0), B.HEAD: Vector3(0.1, 0.3, 0),
	B.L_UPPER_ARM: Vector3(1.6, 0, -0.5), B.L_FOREARM: Vector3(0.3, 0, 0),
	B.R_UPPER_ARM: Vector3(1.4, 0, 0.5), B.R_FOREARM: Vector3(0.3, 0, 0),
	B.L_THIGH: Vector3(0.5, 0, -0.05), B.L_SHIN: Vector3(-0.9, 0, 0), B.L_FOOT: Vector3(-0.5, 0, 0),
	B.R_THIGH: Vector3(0.35, 0, 0.2), B.R_SHIN: Vector3(-0.7, 0, 0), B.R_FOOT: Vector3(-0.5, 0, 0),
}

## Knees buckle, the body tips forward over them, faster and faster, and lands face down.
const FALL := {
	keys = [
		[0.0, 0.0, {}, -2.0],
		[0.24, 0.0, BUCKLE, -2.0],
		[0.6, -1.25, TOPPLE, 2.0],
		[0.66, -PI / 2.0, LIE, 1.0],
		[FALL_S, -PI / 2.0, LIE, -2.0],
	],
}

const PUSH_PREP := {
	B.NECK: Vector3(0.5, 0, 0), B.HEAD: Vector3(0.1, 0, 0),
	B.L_UPPER_ARM: Vector3(1.3, 0, -0.3), B.L_FOREARM: Vector3(1.3, 0, 0),
	B.R_UPPER_ARM: Vector3(1.3, 0, 0.3), B.R_FOREARM: Vector3(1.3, 0, 0),
	B.L_FOOT: Vector3(-1.2, 0, 0), B.R_FOOT: Vector3(-1.2, 0, 0),
}

const PUSH_UP := {
	B.SPINE: Vector3(-0.2, 0, 0), B.NECK: Vector3(0.4, 0, 0),
	B.L_UPPER_ARM: Vector3(1.35, 0, -0.15), B.L_FOREARM: Vector3(0.15, 0, 0),
	B.R_UPPER_ARM: Vector3(1.35, 0, 0.15), B.R_FOREARM: Vector3(0.15, 0, 0),
	B.L_THIGH: Vector3(1.3, 0, 0), B.L_SHIN: Vector3(-1.9, 0, 0), B.L_FOOT: Vector3(-0.3, 0, 0),
	B.R_THIGH: Vector3(0.9, 0, 0), B.R_SHIN: Vector3(-1.6, 0, 0), B.R_FOOT: Vector3(-1.0, 0, 0),
}

const KNEEL := {
	B.SPINE: Vector3(-0.15, 0, 0), B.NECK: Vector3(0.25, 0, 0),
	B.L_UPPER_ARM: Vector3(0.8, 0, -0.1), B.L_FOREARM: Vector3(0.5, 0, 0),
	B.R_UPPER_ARM: Vector3(0.9, 0.2, 0.1), B.R_FOREARM: Vector3(0.6, 0, 0),
	B.L_THIGH: Vector3(1.85, 0, 0), B.L_SHIN: Vector3(-1.9, 0, 0), B.L_FOOT: Vector3(0.45, 0, 0),
	B.R_THIGH: Vector3(0.4, 0, 0), B.R_SHIN: Vector3(-1.57, 0, 0), B.R_FOOT: Vector3(-0.5, 0, 0),
}

const STAND := {
	B.L_UPPER_ARM: Vector3(0, 0, -0.09), B.L_FOREARM: Vector3(0.18, 0, 0),
	B.R_UPPER_ARM: Vector3(0, 0, 0.09), B.R_FOREARM: Vector3(0.18, 0, 0),
}

## From face down: hands under the shoulders, push up, one knee forward, stand.
const GET_UP := {
	keys = [
		[0.0, -PI / 2.0, {}, -2.0],
		[0.3, -PI / 2.0 + 0.05, PUSH_PREP, -2.0],
		[0.6, -1.0, PUSH_UP, -2.0],
		[0.9, -0.45, KNEEL, -2.0],
		[GET_UP_S, 0.0, STAND, -2.0],
	],
}


## Idle habits, worn while standing still.
## Solved for joint targets on a MakeHuman man: crossed, each wrist just past the midline so
## the fingers end under the other arm (left on top); in pockets, the wrists at the front
## trouser pockets with the elbows out behind.
const HABIT_CROSSED := {
	B.L_UPPER_ARM: Vector3(0.12, -1.2, -0.41), B.L_FOREARM: Vector3(1.7, 0, 0), B.L_HAND: Vector3(0, 0, 0),
	B.R_UPPER_ARM: Vector3(0.02, 1.17, 0.33), B.R_FOREARM: Vector3(1.68, 0, 0),
}
const HABIT_POCKETS := {
	B.L_UPPER_ARM: Vector3(-0.48, -1.05, 0.1), B.L_FOREARM: Vector3(1.2, 0, -0.28), B.L_HAND: Vector3(0.3, 0, 0),
	B.R_UPPER_ARM: Vector3(-0.48, 1.05, -0.1), B.R_FOREARM: Vector3(1.2, 0, 0.28), B.R_HAND: Vector3(0.3, 0, 0),
}
const HABIT_SMOKE := {
	B.L_UPPER_ARM: Vector3(0.15, -0.6, -0.1), B.L_FOREARM: Vector3(1.5, 0, 0),
	B.R_UPPER_ARM: Vector3(0.1, 0.2, 0.15), B.R_FOREARM: Vector3(1.55, 0, 0),
}
const HABIT_PUFF := {
	B.L_UPPER_ARM: Vector3(0.15, -0.6, -0.1), B.L_FOREARM: Vector3(1.5, 0, 0),
	B.R_UPPER_ARM: Vector3(0.6, 0.95, 0.2), B.R_FOREARM: Vector3(2.45, 0, 0), B.R_HAND: Vector3(0.2, 0, 0),
}
## Thumbing a phone held at the chest in the right hand, the head bowed over it; on the phone, its
## hand at the right ear.
const HABIT_TEXT := {
	B.L_UPPER_ARM: Vector3(0.05, -0.15, -0.05), B.L_FOREARM: Vector3(0.25, 0, 0),
	B.R_UPPER_ARM: Vector3(0.2, 0.45, -0.1), B.R_FOREARM: Vector3(1.95, 0, 0), B.R_HAND: Vector3(-0.5, 0, 0),
}
const TEXT_NECK := Vector3(-0.55, 0, 0)
const TEXT_HEAD := Vector3(-0.45, 0, 0)
const HABIT_CALL := {
	B.L_UPPER_ARM: Vector3(0.05, -0.15, -0.05), B.L_FOREARM: Vector3(0.25, 0, 0),
	B.R_UPPER_ARM: Vector3(0.55, 1.15, 0.35), B.R_FOREARM: Vector3(2.65, 0, 0), B.R_HAND: Vector3(0.1, 0, 0),
}
const HABIT_WATCH := {
	B.L_UPPER_ARM: Vector3(0.35, -0.5, -0.2), B.L_FOREARM: Vector3(1.85, 0, 0), B.L_HAND: Vector3(0, 0.9, 0),
	B.R_UPPER_ARM: Vector3(0, 0, 0.09), B.R_FOREARM: Vector3(0.18, 0, 0),
}

## A jump, in three phases by vertical speed: the push-off, the top and the reach for the
## ground. From standing it is a two-footed hop, arms driven overhead and both knees tucked;
## from a run it is a leaning split leap that lands on the lead heel, arms in opposition.
const JUMP_STAND_CROUCH := {
	B.SPINE: Vector3(-0.35, 0, 0), B.NECK: Vector3(0.15, 0, 0),
	B.L_THIGH: Vector3(0.75, 0, 0), B.L_SHIN: Vector3(-1.3, 0, 0), B.L_FOOT: Vector3(0.55, 0, 0),
	B.R_THIGH: Vector3(0.75, 0, 0), B.R_SHIN: Vector3(-1.3, 0, 0), B.R_FOOT: Vector3(0.55, 0, 0),
	B.L_UPPER_ARM: Vector3(-0.7, 0, -0.1), B.L_FOREARM: Vector3(0.3, 0, 0),
	B.R_UPPER_ARM: Vector3(-0.7, 0, 0.1), B.R_FOREARM: Vector3(0.3, 0, 0),
}
const JUMP_STAND_PUSH := {
	B.SPINE: Vector3(0.05, 0, 0), B.NECK: Vector3(-0.05, 0, 0),
	B.L_THIGH: Vector3(-0.05, 0, 0), B.L_SHIN: Vector3(-0.05, 0, 0), B.L_FOOT: Vector3(-0.6, 0, 0),
	B.R_THIGH: Vector3(-0.05, 0, 0), B.R_SHIN: Vector3(-0.05, 0, 0), B.R_FOOT: Vector3(-0.6, 0, 0),
	B.L_UPPER_ARM: Vector3(1.9, 0, -0.2), B.L_FOREARM: Vector3(0.35, 0, 0),
	B.R_UPPER_ARM: Vector3(1.9, 0, 0.2), B.R_FOREARM: Vector3(0.35, 0, 0),
}
const JUMP_STAND_TUCK := {
	B.SPINE: Vector3(-0.1, 0, 0), B.NECK: Vector3(0.05, 0, 0),
	B.L_THIGH: Vector3(0.85, 0, -0.08), B.L_SHIN: Vector3(-1.25, 0, 0), B.L_FOOT: Vector3(-0.1, 0, 0),
	B.R_THIGH: Vector3(0.85, 0, 0.08), B.R_SHIN: Vector3(-1.25, 0, 0), B.R_FOOT: Vector3(-0.1, 0, 0),
	B.L_UPPER_ARM: Vector3(0.9, 0, -0.35), B.L_FOREARM: Vector3(1.0, 0, 0),
	B.R_UPPER_ARM: Vector3(0.9, 0, 0.35), B.R_FOREARM: Vector3(1.0, 0, 0),
}
const JUMP_STAND_REACH := {
	B.SPINE: Vector3(-0.1, 0, 0), B.NECK: Vector3(0.05, 0, 0),
	B.L_THIGH: Vector3(0.3, 0, -0.05), B.L_SHIN: Vector3(-0.4, 0, 0), B.L_FOOT: Vector3(0.1, 0, 0),
	B.R_THIGH: Vector3(0.3, 0, 0.05), B.R_SHIN: Vector3(-0.4, 0, 0), B.R_FOOT: Vector3(0.1, 0, 0),
	B.L_UPPER_ARM: Vector3(0.6, 0, -0.8), B.L_FOREARM: Vector3(0.35, 0, 0),
	B.R_UPPER_ARM: Vector3(0.6, 0, 0.8), B.R_FOREARM: Vector3(0.35, 0, 0),
}
const JUMP_RUN_PUSH := {
	B.SPINE: Vector3(-0.25, 0, 0), B.NECK: Vector3(0.15, 0, 0),
	B.L_THIGH: Vector3(0.95, 0, 0), B.L_SHIN: Vector3(-1.4, 0, 0), B.L_FOOT: Vector3(0.1, 0, 0),
	B.R_THIGH: Vector3(-0.6, 0, 0), B.R_SHIN: Vector3(-0.15, 0, 0), B.R_FOOT: Vector3(-0.7, 0, 0),
	B.L_UPPER_ARM: Vector3(-0.75, 0, -0.15), B.L_FOREARM: Vector3(0.4, 0, 0),
	B.R_UPPER_ARM: Vector3(1.2, 0, 0.1), B.R_FOREARM: Vector3(1.2, 0, 0),
}
const JUMP_RUN_TUCK := {
	B.SPINE: Vector3(-0.22, 0, 0), B.NECK: Vector3(0.15, 0, 0),
	B.L_THIGH: Vector3(1.15, 0, 0), B.L_SHIN: Vector3(-0.55, 0, 0), B.L_FOOT: Vector3(0.05, 0, 0),
	B.R_THIGH: Vector3(-0.55, 0, 0), B.R_SHIN: Vector3(-1.2, 0, 0), B.R_FOOT: Vector3(-0.5, 0, 0),
	B.L_UPPER_ARM: Vector3(-0.5, 0, -0.35), B.L_FOREARM: Vector3(0.6, 0, 0),
	B.R_UPPER_ARM: Vector3(1.0, 0, 0.3), B.R_FOREARM: Vector3(1.0, 0, 0),
}
const JUMP_RUN_REACH := {
	B.SPINE: Vector3(-0.15, 0, 0), B.NECK: Vector3(0.1, 0, 0),
	B.L_THIGH: Vector3(0.8, 0, 0), B.L_SHIN: Vector3(-0.25, 0, 0), B.L_FOOT: Vector3(0.25, 0, 0),
	B.R_THIGH: Vector3(-0.15, 0, 0), B.R_SHIN: Vector3(-0.9, 0, 0), B.R_FOOT: Vector3(-0.3, 0, 0),
	B.L_UPPER_ARM: Vector3(0.1, 0, -0.55), B.L_FOREARM: Vector3(0.5, 0, 0),
	B.R_UPPER_ARM: Vector3(0.6, 0, 0.5), B.R_FOREARM: Vector3(0.7, 0, 0),
}

## The same bone on the other side of the body (itself for the spine and head).
## Dodging to the right: low on the bent right leg, the left one stretched out behind the move,
## the body leaning into it and the arms out for balance. Mirrored for the left.
const DODGE_RIGHT := {
	B.PELVIS: Vector3(0, 0, -0.1), B.SPINE: Vector3(-0.2, 0, -0.3), B.CHEST: Vector3(0, 0, -0.15),
	B.NECK: Vector3(0.1, 0, 0.25), B.HEAD: Vector3(0, 0, 0.15),
	B.R_THIGH: Vector3(0.75, 0, 0.45), B.R_SHIN: Vector3(-1.2, 0, 0), B.R_FOOT: Vector3(0.4, 0, -0.3),
	B.L_THIGH: Vector3(0.15, 0, -0.45), B.L_SHIN: Vector3(-0.15, 0, 0), B.L_FOOT: Vector3(0, 0, 0.3),
	B.L_UPPER_ARM: Vector3(0.3, 0, -0.7), B.L_FOREARM: Vector3(0.6, 0, 0),
	B.R_UPPER_ARM: Vector3(0.4, 0, 0.4), B.R_FOREARM: Vector3(0.7, 0, 0),
}
## Dodging ahead: a long low lunge onto the right leg, the chest over the knee.
const DODGE_AHEAD := {
	B.SPINE: Vector3(-0.4, 0, 0), B.NECK: Vector3(0.3, 0, 0),
	B.R_THIGH: Vector3(1.1, 0, 0.05), B.R_SHIN: Vector3(-1.5, 0, 0), B.R_FOOT: Vector3(0.4, 0, 0),
	B.L_THIGH: Vector3(-0.6, 0, -0.05), B.L_SHIN: Vector3(-0.7, 0, 0), B.L_FOOT: Vector3(-0.2, 0, 0),
	B.L_UPPER_ARM: Vector3(0.7, 0, -0.3), B.L_FOREARM: Vector3(0.6, 0, 0),
	B.R_UPPER_ARM: Vector3(-0.4, 0, 0.3), B.R_FOREARM: Vector3(0.5, 0, 0),
}
## Dodging back: sitting back over the bent left leg, the right reaching behind, the chest upright.
const DODGE_BACK := {
	B.SPINE: Vector3(-0.15, 0, 0), B.NECK: Vector3(0.15, 0, 0),
	B.L_THIGH: Vector3(0.9, 0, -0.05), B.L_SHIN: Vector3(-1.3, 0, 0), B.L_FOOT: Vector3(0.4, 0, 0),
	B.R_THIGH: Vector3(-0.45, 0, 0.05), B.R_SHIN: Vector3(-0.5, 0, 0), B.R_FOOT: Vector3(-0.2, 0, 0),
	B.L_UPPER_ARM: Vector3(0.8, 0, -0.35), B.L_FOREARM: Vector3(0.7, 0, 0),
	B.R_UPPER_ARM: Vector3(0.8, 0, 0.35), B.R_FOREARM: Vector3(0.7, 0, 0),
}
## Patching: both hands on the left forearm held across the chest, head bowed to watch them.
const PATCH := {
	B.NECK: Vector3(-0.35, 0, 0), B.HEAD: Vector3(-0.35, 0, 0), B.SPINE: Vector3(-0.08, 0, 0),
	B.L_UPPER_ARM: Vector3(0.25, -0.5, 0.1), B.L_FOREARM: Vector3(1.4, 0, 0), B.L_HAND: Vector3(0, 0, 0),
	B.R_UPPER_ARM: Vector3(0.45, 0.6, -0.1), B.R_FOREARM: Vector3(1.5, 0, 0), B.R_HAND: Vector3(0.2, 0, 0),
}

## Eating and drinking: the right hand holds the food or cup at the chest (BITE_DOWN) and brings it
## up to the mouth (BITE_UP), or higher with the head tipped back for a drink (SIP_UP).
const BITE_DOWN := {
	B.NECK: Vector3(-0.15, 0, 0),
	B.R_UPPER_ARM: Vector3(0.35, 0.3, -0.05), B.R_FOREARM: Vector3(1.5, 0, 0), B.R_HAND: Vector3(0.2, 0, 0),
}
const BITE_UP := {
	B.NECK: Vector3(-0.1, 0, 0), B.HEAD: Vector3(-0.05, 0, 0),
	B.R_UPPER_ARM: Vector3(0.9, 0.7, -0.2), B.R_FOREARM: Vector3(2.1, 0, 0), B.R_HAND: Vector3(0.3, 0, 0),
}
const SIP_UP := {
	B.NECK: Vector3(0.2, 0, 0), B.HEAD: Vector3(0.25, 0, 0),
	B.R_UPPER_ARM: Vector3(1.3, 0.7, -0.3), B.R_FOREARM: Vector3(2.0, 0, 0), B.R_HAND: Vector3(-0.3, 0, 0),
}
## Working at a bench: both hands in front between waist and chest, the head bowed over them.
const WORK := {
	B.NECK: Vector3(-0.3, 0, 0), B.HEAD: Vector3(-0.25, 0, 0), B.SPINE: Vector3(-0.1, 0, 0),
	B.L_UPPER_ARM: Vector3(0.35, -0.35, 0.05), B.L_FOREARM: Vector3(1.2, 0, 0),
	B.R_UPPER_ARM: Vector3(0.35, 0.35, -0.05), B.R_FOREARM: Vector3(1.2, 0, 0),
}
## Down on the right knee, the left foot planted ahead, bent over with the right hand at the ground.
const KNEEL_DOWN := {
	B.SPINE: Vector3(-0.85, 0, 0), B.CHEST: Vector3(-0.45, 0, 0), B.NECK: Vector3(0.6, 0, 0), B.HEAD: Vector3(0.2, 0, 0),
	B.L_UPPER_ARM: Vector3(0.6, 0, -0.1), B.L_FOREARM: Vector3(0.9, 0, 0),
	B.R_UPPER_ARM: Vector3(1.3, 0, 0.05), B.R_FOREARM: Vector3(0.1, 0, 0),
	B.L_THIGH: Vector3(1.9, 0, -0.1), B.L_SHIN: Vector3(-2.1, 0, 0), B.L_FOOT: Vector3(0.2, 0, 0),
	B.R_THIGH: Vector3(-0.6, 0, 0.05), B.R_SHIN: Vector3(-0.97, 0, 0), B.R_FOOT: Vector3(-0.6, 0, 0),
}
## Seated upright, thighs level, shins straight down and hands resting on the thighs.
const SIT := {
	B.L_THIGH: Vector3(1.57, 0, -0.05), B.L_SHIN: Vector3(-1.57, 0, 0),
	B.R_THIGH: Vector3(1.57, 0, 0.05), B.R_SHIN: Vector3(-1.57, 0, 0),
	B.L_UPPER_ARM: Vector3(0.35, 0, -0.1), B.L_FOREARM: Vector3(1.0, 0, 0),
	B.R_UPPER_ARM: Vector3(0.35, 0, 0.1), B.R_FOREARM: Vector3(1.0, 0, 0),
}
## Lying on the back, straight, arms at the sides and the head raised a little on a pillow;
## BodyMesh tips the whole body onto its back.
const LIE_BACK := {
	B.NECK: Vector3(-0.2, 0, 0),
	B.L_UPPER_ARM: Vector3(0, 0, -0.15), B.L_FOREARM: Vector3(0.2, 0, 0),
	B.R_UPPER_ARM: Vector3(0, 0, 0.15), B.R_FOREARM: Vector3(0.2, 0, 0),
	B.L_FOOT: Vector3(-0.4, 0, 0), B.R_FOOT: Vector3(-0.4, 0, 0),
}

## A broken guard: thrown back onto the right foot, the chest tipped back, arms flung wide.
const STUMBLE := {
	B.SPINE: Vector3(0.3, 0, 0), B.CHEST: Vector3(0.15, 0, 0), B.NECK: Vector3(-0.15, 0, 0), B.HEAD: Vector3(-0.1, 0, 0),
	B.L_UPPER_ARM: Vector3(0.6, 0, -0.9), B.L_FOREARM: Vector3(0.5, 0, 0),
	B.R_UPPER_ARM: Vector3(0.6, 0, 0.9), B.R_FOREARM: Vector3(0.5, 0, 0),
	B.R_THIGH: Vector3(-0.3, 0, 0.05), B.R_SHIN: Vector3(-0.1, 0, 0), B.R_FOOT: Vector3(0.3, 0, 0),
	B.L_THIGH: Vector3(0.3, 0, -0.05), B.L_SHIN: Vector3(-0.55, 0, 0), B.L_FOOT: Vector3(0.25, 0, 0),
}
## Dazed: knees soft, arms hanging loose and the head down; BodyMesh sways it from side to side.
const DAZED := {
	B.SPINE: Vector3(-0.08, 0, 0), B.NECK: Vector3(-0.2, 0, 0), B.HEAD: Vector3(-0.15, 0, 0),
	B.L_UPPER_ARM: Vector3(0.15, 0, -0.25), B.L_FOREARM: Vector3(0.3, 0, 0),
	B.R_UPPER_ARM: Vector3(0.15, 0, 0.25), B.R_FOREARM: Vector3(0.3, 0, 0),
	B.L_THIGH: Vector3(0.2, 0, -0.05), B.L_SHIN: Vector3(-0.4, 0, 0), B.L_FOOT: Vector3(0.2, 0, 0),
	B.R_THIGH: Vector3(0.2, 0, 0.05), B.R_SHIN: Vector3(-0.4, 0, 0), B.R_FOOT: Vector3(0.2, 0, 0),
}


## `pose` for the other side: bones swap with their twins and turns about Y and Z flip.
static func mirrored(pose: Dictionary) -> Dictionary:
	var out := {}
	for bone: int in pose:
		var e: Vector3 = pose[bone]
		out[twin(bone)] = Vector3(e.x, -e.y, -e.z)
	return out


static func twin(bone: int) -> int:
	var name: String = BodyParts.BONE_NAMES[bone]
	if name.begins_with("L_"):
		return BodyParts.BONE_NAMES.find("R_" + name.substr(2))
	if name.begins_with("R_"):
		return BodyParts.BONE_NAMES.find("L_" + name.substr(2))
	return bone


## Stepping or falling off an edge without jumping: rising (one knee up) and dropping.
const AIR_RISE := {
	B.SPINE: Vector3(-0.12, 0, 0), B.NECK: Vector3(0.1, 0, 0),
	B.L_THIGH: Vector3(1.15, 0, 0), B.L_SHIN: Vector3(-1.5, 0, 0), B.L_FOOT: Vector3(0.2, 0, 0),
	B.R_THIGH: Vector3(-0.15, 0, 0), B.R_SHIN: Vector3(-0.95, 0, 0), B.R_FOOT: Vector3(-0.35, 0, 0),
	B.L_UPPER_ARM: Vector3(-0.45, 0, -0.35), B.L_FOREARM: Vector3(0.7, 0, 0),
	B.R_UPPER_ARM: Vector3(0.7, 0, 0.3), B.R_FOREARM: Vector3(1.1, 0, 0),
}
const AIR_DROP := {
	B.SPINE: Vector3(-0.05, 0, 0), B.NECK: Vector3(0.05, 0, 0),
	B.L_THIGH: Vector3(0.35, 0, -0.05), B.L_SHIN: Vector3(-0.45, 0, 0), B.L_FOOT: Vector3(-0.15, 0, 0),
	B.R_THIGH: Vector3(0.1, 0, 0.05), B.R_SHIN: Vector3(-0.3, 0, 0), B.R_FOOT: Vector3(-0.2, 0, 0),
	B.L_UPPER_ARM: Vector3(0.3, 0, -0.75), B.L_FOREARM: Vector3(0.5, 0, 0),
	B.R_UPPER_ARM: Vector3(0.3, 0, 0.75), B.R_FOREARM: Vector3(0.5, 0, 0),
}

## Blends `clip` at `t` seconds over `rot`, fading in and out at its ends.
static func blend_overlay(clip: Dictionary, t: float, rot: Array[Vector3]) -> void:
	var w := smoothstep(0.0, clip.fade_in, t) * (1.0 - smoothstep(clip.length - clip.fade_out, clip.length, t))
	if w <= 0.0:
		return
	var keys: Array = clip.keys
	var k := 0
	while k < keys.size() - 1 and keys[k + 1][0] <= t:
		k += 1
	var a: Dictionary = keys[k][1]
	var b: Dictionary = a
	var u := 0.0
	if k < keys.size() - 1:
		b = keys[k + 1][1]
		u = smoothstep(keys[k][0], keys[k + 1][0], t)
	for bone: int in clip.bones:
		var pose: Vector3 = a.get(bone, Vector3.ZERO).lerp(b.get(bone, Vector3.ZERO), u)
		rot[bone] = rot[bone].lerp(pose, w)


## Writes the pose of body `clip` at `t` into `rot` and returns the body's pitch.
## The first key's pose is `from`, the pose the body was in when the clip began.
static func sample_body(clip: Dictionary, t: float, from: Array[Vector3], rot: Array[Vector3]) -> float:
	var keys: Array = clip.keys
	var k := 0
	while k < keys.size() - 2 and keys[k + 1][0] <= t:
		k += 1
	var u := ease(clampf(inverse_lerp(keys[k][0], keys[k + 1][0], t), 0.0, 1.0), keys[k + 1][3])
	var a: Dictionary = keys[k][2]
	var b: Dictionary = keys[k + 1][2]
	for bone in rot.size():
		var start: Vector3 = from[bone] if k == 0 else a.get(bone, Vector3.ZERO)
		rot[bone] = start.lerp(b.get(bone, Vector3.ZERO), u)
	return lerpf(keys[k][1], keys[k + 1][1], u)
