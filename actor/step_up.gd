class_name StepUp
extends RefCounted
## Lifts a walking CharacterBody3D over a kerb or step it walks into; floor snap
## then settles it on top. A bare capsule only rides over edges up to ~0.12 m,
## and only with momentum.


static func apply(body: CharacterBody3D, delta: float, radius: float, height: float) -> void:
	if not body.is_on_floor():
		return
	var motion := Vector3(body.velocity.x, 0, body.velocity.z) * delta
	if motion.length() < 0.001:
		return
	# Probe a little further ahead so a slow walk still detects the edge.
	motion = motion.normalized() * maxf(motion.length(), radius * 0.5)
	if not body.test_move(body.global_transform, motion):
		return
	var raised := body.global_transform.translated(Vector3.UP * height)
	if body.test_move(body.global_transform, Vector3.UP * height) or body.test_move(raised, motion):
		return
	body.global_position.y += height
