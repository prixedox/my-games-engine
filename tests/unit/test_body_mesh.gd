extends GutTest

const DT := 1.0 / 60.0


func _body(seed := 0) -> BodyMesh:
	var body := BodyMesh.build(seed)
	add_child_autofree(body)
	return body


func _bone_at(body: BodyMesh, bone: int) -> Vector3:
	return body.skeleton.get_bone_global_pose(bone).origin


## Height of the lower of the two soles, in the body's own space.
func _lowest_sole(body: BodyMesh) -> float:
	var lowest := INF
	for foot: int in [BodyParts.Bone.L_FOOT, BodyParts.Bone.R_FOOT]:
		var pose := body.skeleton.get_bone_global_pose(foot)
		for p: Vector3 in [Vector3(0, -BodyParts.ANKLE_HEIGHT, 0.06), Vector3(0, -BodyParts.ANKLE_HEIGHT, -0.2)]:
			lowest = minf(lowest, (pose * p).y)
	return lowest


func _run(body: BodyMesh, seconds: float) -> void:
	for i in ceili(seconds / DT):
		body._process(DT)


## Angle between thigh and shin; Euler angles cap at 90 degrees, and a running knee bends further.
func _knee_bend(body: BodyMesh) -> float:
	return Vector3.DOWN.angle_to(body.skeleton.get_bone_pose_rotation(BodyParts.Bone.L_SHIN) * Vector3.DOWN)


func test_every_outfit_and_hair_builds() -> void:
	var outfits := {}
	var hairs := {}
	for seed in 41:
		var body := BodyMesh.build(seed)
		outfits[body.get_meta("outfit")] = true
		hairs[body.get_meta("hair")] = true
		assert_not_null(body.find_child("Body", true, false), "seed %d has a body mesh" % seed)
		assert_eq(body.skeleton.find_bone("Head"), BodyParts.Bone.HEAD, "seed %d has a head bone" % seed)
		body.free()
	for o: StringName in BodyMesh.OUTFITS:
		assert_true(outfits.has(o), "outfit %s appears" % o)
	for h: StringName in BodyMesh.HAIRS:
		assert_true(hairs.has(h), "hair %s appears" % h)


func test_same_seed_same_look() -> void:
	for seed in 10:
		assert_eq(BodyMesh.outfit_for(seed), BodyMesh.outfit_for(seed))
		assert_eq(BodyMesh.hair_for(seed), BodyMesh.hair_for(seed))


func test_coat_has_skirt() -> void:
	var seed := 0
	while BodyMesh.outfit_for(seed) != &"coat":
		seed += 1
	var body := BodyMesh.build(seed)
	assert_not_null(body.find_child("CoatSkirt", true, false))
	body.free()


func test_bald_has_no_hair_on_top() -> void:
	var seed := 0
	while BodyMesh.hair_for(seed) != &"bald":
		seed += 1
	var body := BodyMesh.build(seed)
	var hair: MeshInstance3D = body.find_child("Hair", true, false)
	var crown := BodyParts.HEAD_CENTRE.y + BodyParts.HEAD_RADII.y
	assert_lt(hair.mesh.get_aabb().end.y, crown - 0.04, "only a fringe round the back and sides")
	body.free()


func test_body_mesh_is_skinned_to_the_skeleton() -> void:
	var body := _body()
	var mesh: MeshInstance3D = body.find_child("Body", true, false)
	assert_eq(mesh.get_node(mesh.skeleton), body.skeleton)
	assert_eq(mesh.skin.get_bind_count(), BodyParts.BONE_NAMES.size() + BodyParts.FINGER_NAMES.size(), "core and finger bones")


func test_a_sole_stays_on_the_ground_standing_and_walking() -> void:
	for speed: float in [0.0, FootMotor.WALK_SPEED]:
		var body := _body()
		body.set_speed(speed)
		for i in 120:
			body._process(DT)
			assert_almost_eq(_lowest_sole(body), 0.0, 0.01, "speed %.1f frame %d" % [speed, i])


## A run has a flight phase: between footfalls both feet leave the floor and the body flies on
## rather than being pinned to the lowest foot, which jolted it at every handover.
func test_a_runner_lands_every_stride_flies_between_and_never_sinks() -> void:
	for speed: float in [FootMotor.RUN_SPEED, FootMotor.SPRINT_SPEED]:
		var body := _body()
		body.set_speed(speed)
		_run(body, 2.0)
		var highest := 0.0
		var landings := 0
		var was_down := false
		for i in 120:
			body._process(DT)
			var sole := _lowest_sole(body)
			assert_gt(sole, -0.01, "speed %.1f frame %d: no sole sinks into the floor" % [speed, i])
			highest = maxf(highest, sole)
			var down := sole < 0.01
			if down and not was_down:
				landings += 1
			was_down = down
		# 2 s at a run is about five steps.
		assert_gt(landings, 3, "speed %.1f: lands step after step" % speed)
		assert_between(highest, 0.02, 0.12, "speed %.1f: flies, but not floats" % speed)
		body.free()


func test_knees_bend_in_the_swing_and_more_when_running() -> void:
	var peaks := []
	for speed: float in [FootMotor.WALK_SPEED, FootMotor.RUN_SPEED]:
		var body := _body()
		body.set_speed(speed)
		var peak := 0.0
		for i in 120:
			body._process(DT)
			peak = maxf(peak, _knee_bend(body))
		peaks.append(peak)
	assert_gt(peaks[0], 0.8, "walking knee bends past 45 degrees")
	# Motion capture: about 71 degrees in a brisk walk, 119 running.
	assert_gt(peaks[1], peaks[0] + 0.6, "running bends the knee much further")


func test_feet_take_turns() -> void:
	var body := _body()
	body.set_speed(FootMotor.WALK_SPEED)
	var left_ahead := false
	var right_ahead := false
	for i in 90:
		body._process(DT)
		var dz := _bone_at(body, BodyParts.Bone.L_FOOT).z - _bone_at(body, BodyParts.Bone.R_FOOT).z
		left_ahead = left_ahead or dz < -0.3
		right_ahead = right_ahead or dz > 0.3
	assert_true(left_ahead and right_ahead, "each foot steps out in front, more than 30 cm")


func test_standing_still_still_breathes() -> void:
	var body := _body()
	body.set_speed(0.0)
	body._process(DT)
	var first := body.skeleton.get_bone_pose_rotation(BodyParts.Bone.CHEST)
	var moved := false
	for i in 120:
		body._process(DT)
		moved = moved or not body.skeleton.get_bone_pose_rotation(BodyParts.Bone.CHEST).is_equal_approx(first)
	assert_true(moved)


func test_aiming_holds_the_right_hand_out_in_front() -> void:
	var body := _body()
	body.held = &"pistol"
	body.aim_pose = true
	_run(body, 0.3)
	var shoulder := _bone_at(body, BodyParts.Bone.R_UPPER_ARM)
	var hand := _bone_at(body, BodyParts.Bone.R_HAND)
	assert_lt(hand.z, shoulder.z - 0.45, "hand reaches forward")
	assert_almost_eq(hand.y, shoulder.y, 0.1, "at shoulder height")


func test_right_hand_follows_the_hand_bone() -> void:
	var body := _body()
	body.aim_pose = true
	body._process(DT)
	await wait_process_frames(1)
	var bone := body.skeleton.global_transform * body.skeleton.get_bone_global_pose(BodyParts.Bone.R_HAND)
	assert_almost_eq(body.right_hand().global_position, bone.origin, Vector3.ONE * 0.01)


func test_fallen_body_lies_flat_and_stops_moving() -> void:
	var body := _body()
	body.fall()
	_run(body, BodyMesh.FALL_S + DT)
	var pose := body.skeleton.get_bone_pose_rotation(BodyParts.Bone.CHEST)
	for i in 30:
		body._process(DT)
	assert_true(body.skeleton.get_bone_pose_rotation(BodyParts.Bone.CHEST).is_equal_approx(pose), "no breathing on the ground")
	assert_lt(body.to_global(Vector3.UP).y - body.global_position.y, 0.5, "lying down")
	body.rise()
	assert_almost_eq(body.rotation.x, 0.0, 0.001)


## Bone position in world space, so a body tipped over by `fall` reads true heights.
func _world(body: BodyMesh, bone: int) -> Vector3:
	return body.skeleton.global_transform * body.skeleton.get_bone_global_pose(bone).origin


func test_punches_alternate_jab_and_cross() -> void:
	var body := _body()
	_run(body, 0.5)
	body.strike(&"fists")
	_run(body, 0.12)
	var chest := _bone_at(body, BodyParts.Bone.CHEST)
	assert_lt(_bone_at(body, BodyParts.Bone.L_HAND).z, chest.z - 0.4, "the jab throws the left fist out")
	assert_gt(_bone_at(body, BodyParts.Bone.R_HAND).z, chest.z - 0.3, "the right stays home")
	_run(body, 0.4)
	assert_false(body.is_striking(), "the jab is over by the fists' cooldown")
	body.strike(&"fists")
	_run(body, 0.14)
	chest = _bone_at(body, BodyParts.Bone.CHEST)
	assert_lt(_bone_at(body, BodyParts.Bone.R_HAND).z, chest.z - 0.4, "then the cross throws the right")


func test_bat_swing_winds_up_right_and_follows_through_left() -> void:
	var body := _body()
	_run(body, 0.5)
	body.strike(&"bat")
	_run(body, 0.09)
	assert_gt(_bone_at(body, BodyParts.Bone.R_HAND).x, 0.1, "wound up over the right shoulder")
	assert_gt(_bone_at(body, BodyParts.Bone.R_HAND).y, 1.4, "bat raised")
	_run(body, 0.25)
	assert_lt(_bone_at(body, BodyParts.Bone.R_HAND).x, -0.05, "followed through to the left")
	_run(body, 0.5)
	assert_false(body.is_striking())


func test_tool_combo_swings_back_across_then_chops_down() -> void:
	var body := _body()
	_run(body, 0.5)
	body.strike(&"bat", 1)
	_run(body, 0.08)
	assert_lt(_bone_at(body, BodyParts.Bone.R_HAND).x, -0.05, "the back-swing starts cocked by the left shoulder")
	_run(body, 0.26)
	assert_gt(_bone_at(body, BodyParts.Bone.R_HAND).x, 0.3, "and follows through out to the right")
	_run(body, 0.3)
	assert_false(body.is_striking())
	body.strike(&"bat", 2)
	_run(body, 0.12)
	var head := _bone_at(body, BodyParts.Bone.HEAD)
	assert_gt(_bone_at(body, BodyParts.Bone.R_HAND).y, head.y + 0.1, "the chop is raised above the head")
	_run(body, BodyClips.CHOP.contact - 0.12)
	var hand := _bone_at(body, BodyParts.Bone.R_HAND)
	assert_lt(hand.y, _bone_at(body, BodyParts.Bone.CHEST).y + 0.1, "and comes down to the chest or lower")
	assert_lt(hand.z, _bone_at(body, BodyParts.Bone.CHEST).z - 0.3, "in front")


func test_each_strike_says_when_it_lands() -> void:
	var body := _body()
	for step in BodyClips.TOOL_COMBO.size():
		body.strike(&"crowbar", step)
		assert_eq(body.strike_contact_s(), BodyClips.TOOL_COMBO[step].contact)
		assert_between(body.strike_contact_s(), 0.1, 0.3)
	body.strike(&"fists")
	assert_eq(body.strike_contact_s(), BodyClips.JAB.contact)


func test_a_combo_step_a_weapon_lacks_is_refused() -> void:
	var body := _body()
	body.strike(&"fists", 1)
	assert_push_error("'fists' has no combo step 1")
	assert_false(body.is_striking())
	body.strike(&"bat", 3)
	assert_push_error("'bat' has no combo step 3, expected 0 to 2")


func test_a_heavy_blow_holds_behind_the_head_until_released_then_chops() -> void:
	var body := _body()
	_run(body, 0.3)
	body.hold_heavy()
	_run(body, 2.0)
	assert_true(body.is_holding_heavy(), "held for as long as the game wants")
	assert_false(body.is_striking())
	var head := _bone_at(body, BodyParts.Bone.HEAD)
	for hand: int in [BodyParts.Bone.L_HAND, BodyParts.Bone.R_HAND]:
		assert_gt(_bone_at(body, hand).y, head.y, "both hands up above the head")
	body.release_heavy()
	assert_false(body.is_holding_heavy())
	assert_true(body.is_striking())
	assert_eq(body.strike_contact_s(), BodyClips.HEAVY_CHOP.contact)
	_run(body, BodyClips.HEAVY_CHOP.contact)
	var chest := _bone_at(body, BodyParts.Bone.CHEST)
	for hand: int in [BodyParts.Bone.L_HAND, BodyParts.Bone.R_HAND]:
		assert_lt(_bone_at(body, hand).y, chest.y, "both hands chopped down in front")
		assert_lt(_bone_at(body, hand).z, chest.z - 0.2)
	_run(body, 0.8)
	assert_false(body.is_striking())


func test_a_cancelled_heavy_eases_the_arms_down_without_a_strike() -> void:
	var body := _body()
	var calm := _body()
	_run(body, 0.3)
	_run(calm, 0.3)
	body.hold_heavy()
	_run(body, 1.0)
	_run(calm, 1.0)
	body.cancel_heavy()
	assert_false(body.is_holding_heavy())
	assert_false(body.is_striking())
	body.release_heavy()
	assert_false(body.is_striking(), "nothing left to release")
	_run(body, 0.6)
	_run(calm, 0.6)
	assert_almost_eq(_bone_at(body, BodyParts.Bone.R_HAND), _bone_at(calm, BodyParts.Bone.R_HAND), Vector3.ONE * 0.02, "arms back down")


func test_release_without_a_hold_does_nothing() -> void:
	var body := _body()
	body.release_heavy()
	assert_false(body.is_striking())


func test_guard_holds_the_tool_across_the_chest_and_a_deflect_pushes_it_out() -> void:
	var body := _body()
	body.set_guard(true)
	_run(body, 0.5)
	assert_true(body.is_guarding())
	var chest := _bone_at(body, BodyParts.Bone.CHEST)
	var r := _bone_at(body, BodyParts.Bone.R_HAND)
	var l := _bone_at(body, BodyParts.Bone.L_HAND)
	assert_lt(r.z, chest.z - 0.2, "hands in front of the chest")
	assert_lt(l.z, chest.z - 0.2)
	assert_gt(r.y, chest.y - 0.4, "up at chest height, not hanging")
	body.deflect()
	_run(body, 0.09)
	assert_lt(_bone_at(body, BodyParts.Bone.R_HAND).z, r.z - 0.1, "the parry pushes the guard out")
	assert_false(body.is_striking(), "a parry is not a strike")
	assert_false(body.is_reloading())
	_run(body, 0.4)
	assert_almost_eq(_bone_at(body, BodyParts.Bone.R_HAND), r, Vector3.ONE * 0.02, "and back into the guard")
	body.set_guard(false)
	_run(body, 0.5)
	assert_gt(_bone_at(body, BodyParts.Bone.R_HAND).z, chest.z - 0.15, "guard down")


func test_a_guard_break_drops_the_guard_and_stumbles_back() -> void:
	var body := _body()
	var calm := _body()
	body.set_guard(true)
	_run(body, 0.5)
	_run(calm, 0.5)
	body.guard_break()
	assert_false(body.is_guarding())
	assert_true(body.is_staggered())
	_run(body, 0.35)
	_run(calm, 0.35)
	assert_gt(_bone_at(body, BodyParts.Bone.HEAD).z, _bone_at(calm, BodyParts.Bone.HEAD).z + 0.05, "thrown back")
	assert_gt(_bone_at(body, BodyParts.Bone.R_FOOT).z, _bone_at(body, BodyParts.Bone.L_FOOT).z + 0.1, "a foot steps back")
	_run(body, BodyMesh.GUARD_BREAK_S)
	assert_false(body.is_staggered())


func test_a_stagger_sways_dazed_cuts_a_strike_short_and_ends() -> void:
	var body := _body()
	_run(body, 0.3)
	body.strike(&"bat", 0)
	body.stagger()
	assert_false(body.is_striking(), "the blow is lost")
	var xs: Array[float] = []
	for i in 12:
		_run(body, 4 * DT)
		xs.append(_bone_at(body, BodyParts.Bone.HEAD).x)
	assert_gt(xs.max() - xs.min(), 0.06, "the head sways from side to side")
	assert_true(body.is_staggered())
	_run(body, 0.3)
	assert_false(body.is_staggered())


func test_a_fall_clears_guard_hold_and_stagger() -> void:
	var body := _body()
	body.set_guard(true)
	body.hold_heavy()
	body.stagger()
	body.fall()
	assert_false(body.is_guarding())
	assert_false(body.is_holding_heavy())
	assert_false(body.is_staggered())


func test_aim_follows_the_pitch() -> void:
	var heights := []
	for pitch: float in [-0.4, 0.0, 0.5]:
		var body := _body()
		body.held = &"pistol"
		body.aim_pose = true
		body.aim_pitch = pitch
		_run(body, 0.3)
		heights.append(_bone_at(body, BodyParts.Bone.R_HAND).y - _bone_at(body, BodyParts.Bone.R_UPPER_ARM).y)
	assert_lt(heights[0], heights[1] - 0.15, "aiming down lowers the gun")
	assert_gt(heights[2], heights[1] + 0.15, "aiming up raises it")


func test_recoil_kicks_the_gun_up_and_settles() -> void:
	var body := _body()
	body.held = &"pistol"
	body.aim_pose = true
	_run(body, 0.5)
	var rest := _bone_at(body, BodyParts.Bone.R_HAND)
	var rest_tip := body.skeleton.get_bone_global_pose(BodyParts.Bone.R_HAND) * Vector3(0, -0.15, 0)
	body.shot()
	_run(body, 0.04)
	var tip := body.skeleton.get_bone_global_pose(BodyParts.Bone.R_HAND) * Vector3(0, -0.15, 0)
	assert_gt(tip.y, rest_tip.y + 0.04, "the barrel flips up")
	_run(body, BodyMesh.RECOIL_S)
	assert_almost_eq(_bone_at(body, BodyParts.Bone.R_HAND), rest, Vector3.ONE * 0.01, "back on target")


func test_a_shot_without_aiming_raises_the_gun_arm_for_a_moment() -> void:
	var body := _body()
	body.held = &"pistol"
	_run(body, 0.3)
	body.shot()
	_run(body, 0.3)
	assert_lt(_bone_at(body, BodyParts.Bone.R_HAND).z, _bone_at(body, BodyParts.Bone.R_UPPER_ARM).z - 0.4, "arm up")
	_run(body, BodyMesh.SHOT_RAISE_S + 0.3)
	assert_gt(_bone_at(body, BodyParts.Bone.R_HAND).y, 0.0)
	assert_lt(_bone_at(body, BodyParts.Bone.R_HAND).y, 1.0, "and down again")


func test_flinch_jolts_away_from_the_hit_and_recovers() -> void:
	var hit := _body()
	var calm := _body()
	_run(hit, 0.2)
	_run(calm, 0.2)
	hit.flinch(hit.to_global(Vector3(0, 1.4, -2)))
	_run(hit, 0.08)
	_run(calm, 0.08)
	assert_gt(_bone_at(hit, BodyParts.Bone.HEAD).z, _bone_at(calm, BodyParts.Bone.HEAD).z + 0.04, "a blow from the front rocks the head back")
	_run(hit, BodyMesh.FLINCH_S)
	_run(calm, BodyMesh.FLINCH_S)
	assert_almost_eq(_bone_at(hit, BodyParts.Bone.HEAD), _bone_at(calm, BodyParts.Bone.HEAD), Vector3.ONE * 0.005, "then recovers")


func test_fall_crumples_over_time_without_sinking_into_the_ground() -> void:
	var body := _body()
	body.set_speed(FootMotor.WALK_SPEED)
	_run(body, 0.5)
	body.fall()
	assert_true(body.is_down())
	var t := 0.0
	var lowest := INF
	var head_at_tenth := 0.0
	while t < BodyMesh.FALL_S + 0.1:
		body._process(DT)
		t += DT
		for bone in BodyParts.BONE_NAMES.size():
			lowest = minf(lowest, _world(body, bone).y)
		if head_at_tenth == 0.0 and t >= 0.1:
			head_at_tenth = _world(body, BodyParts.Bone.HEAD).y
	assert_gt(head_at_tenth, 1.2, "no snap: still mostly upright a tenth of a second in")
	assert_lt(_world(body, BodyParts.Bone.HEAD).y, 0.3, "lying with the head on the ground")
	assert_lt(_world(body, BodyParts.Bone.PELVIS).y, 0.3, "and the hips")
	assert_gt(lowest, -0.01, "no joint ever goes below the floor")


func test_get_up_climbs_back_to_standing() -> void:
	var body := _body()
	body.fall()
	_run(body, BodyMesh.FALL_S + 0.2)
	body.get_up()
	_run(body, BodyMesh.GET_UP_S * 0.6)
	assert_true(body.is_down(), "still getting up")
	var head := _world(body, BodyParts.Bone.HEAD).y
	assert_between(head, 0.4, 1.5, "partway up")
	_run(body, BodyMesh.GET_UP_S * 0.4 + 2.0 * DT)
	assert_false(body.is_down())
	assert_almost_eq(body.rotation.x, 0.0, 0.001)
	assert_almost_eq(body.position, Vector3.ZERO, Vector3.ONE * 0.001)
	assert_gt(_world(body, BodyParts.Bone.HEAD).y, 1.5, "standing tall")
	assert_almost_eq(_lowest_sole(body), 0.0, 0.01, "on its feet")


func test_get_up_does_nothing_when_standing() -> void:
	var body := _body()
	body.get_up()
	assert_false(body.is_down())


func _pitch(body: BodyMesh, bone: int) -> float:
	return body.skeleton.get_bone_pose_rotation(bone).get_euler().x


func test_standing_jump_pushes_off_tucks_reaches_and_lands_with_a_dip() -> void:
	var b := BodyParts.Bone
	var body := _body()
	_run(body, 0.3)
	var standing_pelvis := _bone_at(body, b.PELVIS).y
	body.airborne = true
	body.vertical_speed = FootMotor.JUMP_SPEED
	_run(body, 0.12)
	assert_lt(_pitch(body, b.L_FOOT), -0.3, "push-off points the toes")
	# The arms swing on a spring, so they reach the top a moment after the legs.
	_run(body, 0.13)
	assert_gt(_bone_at(body, b.L_HAND).y, _bone_at(body, b.L_UPPER_ARM).y, "the arms swing up past the shoulders")
	body.vertical_speed = 0.0
	_run(body, 0.15)
	for thigh: int in [b.L_THIGH, b.R_THIGH]:
		assert_gt(_pitch(body, thigh), 0.5, "both knees come up at the top")
	assert_gt(_bone_at(body, b.L_FOOT).y, 0.15, "the feet are tucked off the ground")
	body.vertical_speed = -FootMotor.JUMP_SPEED
	_run(body, 0.2)
	assert_between(_pitch(body, b.L_THIGH), 0.1, 0.5, "the legs reach down for the ground")
	assert_lt(_pitch(body, b.L_SHIN), -0.2, "with soft knees")
	body.airborne = false
	body.vertical_speed = 0.0
	_run(body, 0.08)
	assert_lt(_bone_at(body, b.PELVIS).y, standing_pelvis - 0.08, "the knees soak up the landing")
	assert_almost_eq(_lowest_sole(body), 0.0, 0.01, "feet on the ground")
	_run(body, BodyMesh.LAND_S + 0.3)
	assert_almost_eq(_bone_at(body, b.PELVIS).y, standing_pelvis, 0.03, "stands tall again")


func test_jump_clears_about_half_a_metre() -> void:
	var v := Vector3.ZERO
	var y := 0.0
	var top := 0.0
	v = FootMotor.step(v, Vector3.ZERO, FootMotor.Gait.RUN, true, true, DT)
	y += v.y * DT
	while y > 0.0:
		v = FootMotor.step(v, Vector3.ZERO, FootMotor.Gait.RUN, false, false, DT)
		y += v.y * DT
		top = maxf(top, y)
	assert_between(top, 0.45, 0.7, "a person's jump, not a superhero's")


func test_a_hop_off_a_kerb_keeps_walking() -> void:
	var body := _body()
	body.set_speed(FootMotor.WALK_SPEED)
	_run(body, 0.5)
	body.airborne = true
	body.vertical_speed = -1.0
	_run(body, 0.08)
	assert_lt(body._air_w, 0.05, "no tuck for a short drop")


func test_every_idle_habit_appears_and_a_smoker_has_a_lit_cigarette() -> void:
	var seen := {}
	for seed in 60:
		seen[BodyMesh.idle_for(seed)] = true
	assert_eq(seen.size(), BodyMesh.Idle.size())
	var body := _body()
	body.set_idle(BodyMesh.Idle.SMOKING)
	var cig := body.right_hand().get_node_or_null("Cigarette")
	assert_not_null(cig)
	var ember: MeshInstance3D = cig.get_node("Ember")
	assert_true((ember.mesh.surface_get_material(0) as StandardMaterial3D).emission_enabled, "the tip glows")
	body.set_idle(BodyMesh.Idle.POCKETS)
	assert_null(body.right_hand().get_node_or_null("Cigarette"), "put out when the habit changes")


func test_crossed_arms_fold_both_hands_in_front() -> void:
	var body := _body()
	body.set_idle(BodyMesh.Idle.ARMS_CROSSED)
	_run(body, 0.5)
	var chest := _bone_at(body, BodyParts.Bone.CHEST)
	for hand: int in [BodyParts.Bone.L_HAND, BodyParts.Bone.R_HAND]:
		var at := _bone_at(body, hand)
		assert_lt(at.z, chest.z - 0.1, "hand in front of the chest")
		assert_lt(absf(at.x), 0.2, "near the middle")
		assert_between(at.y, 0.95, chest.y + 0.1, "at belly height")


func test_head_turns_to_watch_but_not_behind() -> void:
	var body := _body()
	body.looking = true
	body.look_at_point = Vector3(3, BodyMesh.EYE_HEIGHT, -1)
	_run(body, 1.5)
	var face := -body.skeleton.get_bone_global_pose(BodyParts.Bone.HEAD).basis.z
	assert_gt(face.x, 0.6, "faces right, toward the point")
	body.look_at_point = Vector3(0, BodyMesh.EYE_HEIGHT, 3)
	_run(body, 1.5)
	face = -body.skeleton.get_bone_global_pose(BodyParts.Bone.HEAD).basis.z
	assert_lt(face.z, -0.6, "does not wrench round to look behind")


func test_panic_throws_the_hands_up() -> void:
	for seed: int in [1, 2]:
		var body := _body(seed)
		body.set_speed(FootMotor.RUN_SPEED)
		body.panic = true
		var highest := -INF
		for i in 90:
			body._process(DT)
			highest = maxf(highest, _bone_at(body, BodyParts.Bone.L_HAND).y - _bone_at(body, BodyParts.Bone.L_UPPER_ARM).y)
		assert_gt(highest, 0.0, "seed %d: hands above the shoulders" % seed)


## Drives the body's own physics and process ticks while moving it with `move` (time -> position).
func _drive(body: BodyMesh, move: Callable, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		t += DT
		body.global_position = move.call(t)
		body._physics_process(DT)
		body._process(DT)


func test_leans_into_a_right_turn_and_forward_when_speeding_up() -> void:
	var turning := _body()
	# Running a right-hand circle (clockwise from above), facing along the path.
	_drive(turning, func(t: float) -> Vector3:
		var a := t * 1.0
		turning.rotation.y = -a
		return Vector3(4.0 * (1.0 - cos(a)), 0, -4.0 * sin(a)), 1.5)
	assert_lt(turning._rot[BodyParts.Bone.SPINE].z, -0.01, "spine rolls to the right, into the turn")
	# Same speed at the end (4 m/s), one speeding up and one steady: only the first should tip.
	var starting := _body(1)
	var steady := _body(1)
	_drive(starting, func(t: float) -> Vector3: return Vector3(0, 0, -4.0 * t * t), 0.5)
	_drive(steady, func(t: float) -> Vector3: return Vector3(0, 0, -4.0 * t), 0.5)
	var extra := starting._rot[BodyParts.Bone.SPINE].x - steady._rot[BodyParts.Bone.SPINE].x
	assert_lt(extra, -0.02, "tips forward speeding up")


func test_a_teleport_does_not_throw_the_body_over() -> void:
	var body := _body()
	_drive(body, func(_t: float) -> Vector3: return Vector3.ZERO, 0.2)
	_drive(body, func(_t: float) -> Vector3: return Vector3(500, 0, 0), 0.2)
	assert_almost_eq(body._lean_accel.length(), 0.0, 0.001)


## How far the hips rise and fall over a few strides at a steady `speed`.
func _hip_bob(speed: float) -> float:
	var body := _body(3)
	body.set_speed(speed)
	var lo := INF
	var hi := -INF
	for i in 240:
		body._process(DT)
		if i > 90:
			var y := body.skeleton.get_bone_global_pose(BodyParts.Bone.PELVIS).origin.y * body.skeleton.scale.y
			lo = minf(lo, y)
			hi = maxf(hi, y)
	return hi - lo


func test_hips_stay_level_instead_of_bouncing() -> void:
	# A real walk bobs about 4-5 cm and a jog 8-10 cm; the old gait bounced 9 and 32.
	assert_lt(_hip_bob(1.6), 0.06, "walk")
	assert_lt(_hip_bob(FootMotor.RUN_SPEED), 0.16, "run")


func test_gait_clips_load_with_human_strides() -> void:
	for path: String in [GaitClip.WALK, GaitClip.JOG, GaitClip.RUN, GaitClip.SPRINT]:
		var clip := GaitClip.get_clip(path)
		assert_not_null(clip, path)
		# A stride is two steps: about 1.3 m walking up to 3.5 m running fast.
		assert_between(clip.stride, 1.0, 4.0, "%s stride" % path)
		assert_between(clip.speed, 0.8, 5.0, "%s speed" % path)


func test_head_stays_level_while_running() -> void:
	var body := _body(0)
	body.set_speed(FootMotor.RUN_SPEED)
	var worst := 0.0
	for i in 180:
		body._process(DT)
		if i > 60:
			worst = maxf(worst, body.skeleton.get_bone_global_pose(BodyParts.Bone.HEAD).basis.y.angle_to(Vector3.UP))
	assert_lt(rad_to_deg(worst), 5.0)


func test_moving_body_does_not_lean_to_one_side() -> void:
	for speed: float in [1.4, FootMotor.RUN_SPEED]:
		var body := _body(0)
		body.set_speed(speed)
		var roll := 0.0
		var n := 0
		for i in 240:
			body._process(DT)
			if i > 60:
				var up := body.skeleton.get_bone_global_pose(BodyParts.Bone.CHEST).basis.y
				roll += atan2(up.x, up.y)
				n += 1
		assert_almost_eq(rad_to_deg(roll / n), 0.0, 1.0, "average chest tilt at %.1f m/s" % speed)


## A stand-in for a made person: the engine skeleton with taller hips and one mesh on it.
func _person_scene(bone_names: PackedStringArray) -> PackedScene:
	var root := Node3D.new()
	var sk := Skeleton3D.new()
	root.add_child(sk)
	sk.owner = root
	var parts := BodyParts.skeleton()
	for i in bone_names.size():
		sk.add_bone(bone_names[i])
		sk.set_bone_parent(i, parts.get_bone_parent(i))
		var rest := parts.get_bone_rest(i)
		if i == BodyParts.Bone.PELVIS:
			rest.origin.y += 0.1
		sk.set_bone_rest(i, rest)
	parts.free()
	var mi := MeshInstance3D.new()
	mi.name = "Suit"
	mi.mesh = BoxMesh.new()
	sk.add_child(mi)
	mi.owner = root
	var scene := PackedScene.new()
	scene.pack(root)
	root.free()
	return scene


func test_a_game_can_swap_in_ready_made_people() -> void:
	BodyMesh.use_people([_person_scene(BodyParts.BONE_NAMES)])
	var body := _body(5)
	BodyMesh.use_people([])
	assert_not_null(body.skeleton.get_node_or_null("Suit"), "the person's mesh rides its skeleton")
	assert_eq(body.right_hand().get_parent(), body.skeleton, "the hand mount is on the person's skeleton")
	body.set_speed(FootMotor.WALK_SPEED)
	_run(body, 1.0)
	assert_almost_eq(_lowest_sole(body), 0.0, 0.01, "taller hips still put a sole on the ground")
	assert_false(_body(5).has_meta("person"), "an empty list brings back the built-in bodies")


func test_a_person_with_other_bones_is_refused() -> void:
	var names := BodyParts.BONE_NAMES.duplicate()
	names[BodyParts.Bone.HEAD] = "head"
	BodyMesh.use_people([_person_scene(names)])
	var body := BodyMesh.build(5)
	BodyMesh.use_people([])
	assert_null(body)
	assert_push_error("is not Head")


func test_hinge_euler_keeps_a_deep_bend_on_one_axis_and_points_the_bone_the_same_way() -> void:
	for bend: float in [0.4, 1.4, 1.6, 2.2, -2.0]:
		for lean: float in [0.0, 0.2]:
			var q := Quaternion.from_euler(Vector3(bend, 0, lean))
			var e := BodyMesh._hinge_euler(q)
			assert_almost_eq(e, Vector3(bend, 0, lean), Vector3.ONE * 1e-4, "bend %.1f lean %.1f" % [bend, lean])
			var d := Quaternion.from_euler(e) * Vector3.DOWN
			assert_almost_eq(d, q * Vector3.DOWN, Vector3.ONE * 1e-4)


func test_running_arms_bend_at_the_elbow_without_twisting() -> void:
	var body := _body()
	body.set_speed(FootMotor.RUN_SPEED)
	for i in 90:
		body._process(DT)
		for fore: int in [BodyParts.Bone.L_FOREARM, BodyParts.Bone.R_FOREARM]:
			var r: Vector3 = body._rot[fore]
			assert_lt(absf(r.y) + absf(r.z), 0.6, "frame %d forearm %d bends, not spins: %s" % [i, fore, r])


func test_a_leap_leads_with_the_leg_swinging_through() -> void:
	var b := BodyParts.Bone
	for start in [0.0, 0.2, 0.4, 0.6]:
		var body := _body()
		body.set_speed(FootMotor.RUN_SPEED)
		_run(body, 1.0 + start)
		var left_forward := _pitch(body, b.L_THIGH) > _pitch(body, b.R_THIGH)
		var lead := b.L_THIGH if left_forward else b.R_THIGH
		var trail := b.R_THIGH if left_forward else b.L_THIGH
		body.airborne = true
		body.vertical_speed = FootMotor.JUMP_SPEED
		_run(body, 0.15)
		assert_gt(_pitch(body, lead), 0.6, "start %.1f: the swinging knee drives on to lead" % start)
		assert_lt(_pitch(body, trail), -0.2, "start %.1f: the planted leg pushes off behind" % start)
		# The player reports no ground speed in the air; the leap must not turn into a hop.
		body.set_speed(0.0)
		body.vertical_speed = 0.0
		_run(body, 0.2)
		assert_lt(_pitch(body, trail), -0.2, "start %.1f: still a stride at the top" % start)
		assert_lt(_pitch(body, b.SPINE), -0.15, "start %.1f: leaning into the leap" % start)
		body.free()


func test_standing_jump_springs_out_of_a_crouch_in_the_air() -> void:
	var b := BodyParts.Bone
	var body := _body()
	_run(body, 0.3)
	body.airborne = true
	body.vertical_speed = FootMotor.JUMP_SPEED
	_run(body, 2 * DT)
	assert_gt(_pitch(body, b.L_THIGH), 0.4, "leaves the ground crouched")
	_run(body, BodyMesh.CROUCH_HOLD_S + BodyMesh.SPRING_S)
	assert_lt(_pitch(body, b.L_FOOT), -0.3, "and has sprung straight off the toes")



func test_arms_morph_from_walk_to_run_instead_of_snapping() -> void:
	var body := _body()
	body.set_speed(FootMotor.WALK_SPEED)
	_run(body, 2.0)
	body.set_speed(FootMotor.RUN_SPEED)
	var worst := 0.0
	for i in 60:
		var before := body.skeleton.get_bone_pose_rotation(BodyParts.Bone.R_FOREARM)
		body._process(DT)
		worst = maxf(worst, before.angle_to(body.skeleton.get_bone_pose_rotation(BodyParts.Bone.R_FOREARM)))
	# The walking elbow hangs and the running one bends past 90 degrees; blending that in a
	# few frames turned the forearm 0.7 rad (40 degrees) in a single frame.
	assert_lt(worst, 0.35, "largest forearm turn in one frame")


func test_arms_swing_through_a_jump_and_its_landing_without_jumping_between_poses() -> void:
	for speed: float in [0.0, FootMotor.RUN_SPEED]:
		var body := _body()
		body.set_speed(speed)
		_run(body, 1.0)
		var vy := FootMotor.JUMP_SPEED
		var y := 0.0
		var worst := 0.0
		for i in 70:
			var before := body.skeleton.get_bone_pose_rotation(BodyParts.Bone.R_UPPER_ARM)
			if vy != 0.0:
				vy -= FootMotor.GRAVITY * DT
				y += vy * DT
				if y <= 0.0:
					vy = 0.0
			body.airborne = vy != 0.0
			body.vertical_speed = vy
			body.set_speed(0.0 if body.airborne else speed)
			body._process(DT)
			worst = maxf(worst, before.angle_to(body.skeleton.get_bone_pose_rotation(BodyParts.Bone.R_UPPER_ARM)))
		# Snapping between poses turned the upper arm over 1 rad in one frame on landing.
		assert_lt(worst, 0.2, "speed %.1f: largest upper-arm turn in one frame" % speed)
		body.free()


func test_running_hands_pump_beside_the_body_not_across_it() -> void:
	for speed: float in [FootMotor.WALK_SPEED, FootMotor.RUN_SPEED, FootMotor.SPRINT_SPEED]:
		var body := _body()
		body.set_speed(speed)
		_run(body, 2.0)
		var closest := INF
		for i in 60:
			body._process(DT)
			for hand: int in [BodyParts.Bone.L_HAND, BodyParts.Bone.R_HAND]:
				closest = minf(closest, absf(_bone_at(body, hand).x))
		# The captured runner's wrists came within 5 cm of the midline, through a real torso.
		assert_gt(closest, 0.12, "speed %.1f: wrists stay off the midline" % speed)
		body.free()


func test_hands_in_pockets_rest_at_the_hips_not_in_front_of_the_crotch() -> void:
	var body := _body()
	body.set_idle(BodyMesh.Idle.POCKETS)
	_run(body, 1.0)
	for hand: int in [BodyParts.Bone.L_HAND, BodyParts.Bone.R_HAND]:
		var at := _bone_at(body, hand)
		assert_gt(absf(at.x), 0.13, "%s wrist out at the hip" % BodyParts.BONE_NAMES[hand])
		# The old pose held the wrists 19 cm out in front, hands hovering before the crotch.
		assert_gt(at.z, -0.1, "%s wrist against the hip, not held out in front" % BodyParts.BONE_NAMES[hand])
		assert_between(at.y, 0.85, 1.05, "%s wrist at pocket height" % BodyParts.BONE_NAMES[hand])


func test_idle_hands_hang_beside_the_thighs_not_out_in_front() -> void:
	var body := _body()
	body.set_idle(BodyMesh.Idle.PLAIN)
	for i in 8:
		_run(body, 0.5)
		for side: Array in [[BodyParts.Bone.L_HAND, BodyParts.Bone.L_THIGH], [BodyParts.Bone.R_HAND, BodyParts.Bone.R_THIGH]]:
			var hand := _bone_at(body, side[0])
			var hip := _bone_at(body, side[1])
			# The old pose held the wrists 10-13 cm in front of the hip joints, as if carrying something.
			assert_gt(hand.z - hip.z, -0.06, "%s wrist beside the thigh" % BodyParts.BONE_NAMES[side[0]])
			assert_gt(absf(hand.x), absf(hip.x) + 0.05, "%s hand clear of the hip" % BodyParts.BONE_NAMES[side[0]])


func test_starting_to_run_from_a_stand_eases_the_arms_into_the_stride() -> void:
	var body := _body()
	_run(body, 1.5)
	body.set_speed(FootMotor.RUN_SPEED)
	var path: Array[Vector3] = []
	for i in 30:
		body._process(DT)
		var chest := body.skeleton.get_bone_global_pose(BodyParts.Bone.CHEST)
		path.append(chest.affine_inverse() * _bone_at(body, BodyParts.Bone.R_HAND))
	var worst := 0.0
	for i in range(1, path.size() - 1):
		worst = maxf(worst, ((path[i + 1] - 2.0 * path[i] + path[i - 1]) / (DT * DT)).length())
	# The first eased step of the speed swung the arm half into the stride in one frame:
	# about 90 m/s2 at this body's hand (250 on a made person); eased, under 30.
	assert_lt(worst, 60.0, "peak hand acceleration against the chest, m/s2")


func test_a_walking_body_animates_in_well_under_a_millisecond() -> void:
	var body := _body()
	body.set_speed(1.4)
	_run(body, 0.2)
	var t := Time.get_ticks_usec()
	_run(body, 1.0)
	# Re-loading the gait clips every frame once cost 12 ms a body, and a street of
	# pedestrians brought the game to a crawl. Loose bound: CI machines vary.
	assert_lt((Time.get_ticks_usec() - t) / 60.0, 1000.0, "microseconds per frame")


## Moves `body` at `velocity` for `seconds`, measured and posed each frame as in the game.
func _move(body: BodyMesh, velocity: Vector3, seconds: float) -> void:
	body.set_speed(Vector3(velocity.x, 0, velocity.z).length())
	for i in ceili(seconds / DT):
		body.position += velocity * DT
		body._physics_process(DT)
		body._process(DT)


func _pelvis_yaw(body: BodyMesh) -> float:
	return body.skeleton.get_bone_pose_rotation(BodyParts.Bone.PELVIS).get_euler().y


func test_strafing_turns_the_hips_toward_the_move_and_keeps_the_chest_ahead() -> void:
	var body := _body()
	_move(body, Vector3(FootMotor.RUN_SPEED, 0, 0), 1.5)
	assert_lt(_pelvis_yaw(body), -0.8, "moving right, the hips turn right")
	assert_false(body.is_backpedalling())
	var chest := body.skeleton.get_bone_global_pose(BodyParts.Bone.CHEST).basis * Vector3.FORWARD
	assert_almost_eq(Vector3(chest.x, 0, chest.z).normalized().dot(Vector3.FORWARD), 1.0, 0.05, "shoulders still face ahead")


func test_moving_backwards_runs_the_stride_in_reverse() -> void:
	var body := _body()
	_move(body, Vector3(0, 0, FootMotor.WALK_SPEED), 1.0)
	assert_true(body.is_backpedalling())
	assert_almost_eq(body._hip_twist, 0.0, 0.05, "straight back: no twist on top of the stride's own hip sway")
	var was: float = body._phase
	_move(body, Vector3(0, 0, FootMotor.WALK_SPEED), 0.1)
	assert_lt(angle_difference(was, body._phase), 0.0, "phase runs backwards")


func test_moving_forward_keeps_hips_square_and_stride_forward() -> void:
	var body := _body()
	_move(body, Vector3(0, 0, -FootMotor.RUN_SPEED), 1.0)
	assert_false(body.is_backpedalling())
	assert_almost_eq(body._hip_twist, 0.0, 0.05)


func _chest_lean_x(body: BodyMesh) -> float:
	var sk := body.skeleton
	return (sk.get_bone_global_pose(BodyParts.Bone.NECK).origin - sk.get_bone_global_pose(BodyParts.Bone.PELVIS).origin).x


func test_a_dodge_leans_into_its_direction_and_then_ends() -> void:
	var right := _body()
	var left := _body(0)
	right.dodge(Vector3.RIGHT, 0.4)
	left.dodge(Vector3.LEFT, 0.4)
	_run(right, 0.2)
	_run(left, 0.2)
	assert_gt(_chest_lean_x(right), 0.05, "leans right")
	assert_lt(_chest_lean_x(left), -0.05, "leans left")
	assert_true(right.is_dodging())
	_run(right, 0.3)
	assert_false(right.is_dodging())
	_run(right, 0.3)
	assert_almost_eq(_chest_lean_x(right), 0.0, 0.03, "upright again")


func test_a_dodge_goes_low() -> void:
	var body := _body()
	_run(body, 0.5)
	var standing := _bone_at(body, BodyParts.Bone.PELVIS).y
	body.dodge(Vector3.FORWARD, 0.6)
	_run(body, 0.3)
	assert_lt(_bone_at(body, BodyParts.Bone.PELVIS).y, standing - 0.1, "hips drop into the lunge")


func test_patching_brings_both_hands_to_the_left_forearm_in_front() -> void:
	var body := _body()
	body.patch(1.5)
	_run(body, 0.7)
	var l_forearm := _bone_at(body, BodyParts.Bone.L_FOREARM).lerp(_bone_at(body, BodyParts.Bone.L_HAND), 0.5)
	var r_hand := _bone_at(body, BodyParts.Bone.R_HAND)
	assert_lt(r_hand.distance_to(l_forearm), 0.2, "right wrist within a hand's length of the left forearm")
	assert_lt(l_forearm.z, _bone_at(body, BodyParts.Bone.CHEST).z - 0.1, "in front of the chest")
	assert_true(body.is_patching())
	_run(body, 1.0)
	assert_false(body.is_patching())


## Where the tip of a finger is: the fingertip bone's origin plus half the remaining finger.
func _fingertip(body: BodyMesh, side: int) -> Vector3:
	var tips: int = BodyParts.Finger.L_TIPS if side < 0 else BodyParts.Finger.R_TIPS
	return body.skeleton.get_bone_global_pose(tips) * Vector3(0, -0.04, 0)


func test_a_gripping_hand_curls_its_fingers_toward_the_palm() -> void:
	var body := _body()
	assert_true(body.has_fingers())
	_run(body, 0.1)
	for side: int in [-1, 1]:
		var open := _fingertip(body, side)
		body.set_grip(side, 1.0)
		var closed := _fingertip(body, side)
		var wrist := body.skeleton.get_bone_global_pose(BodyParts.Bone.R_HAND if side > 0 else BodyParts.Bone.L_HAND).origin
		assert_lt(closed.distance_to(wrist), open.distance_to(wrist) - 0.03, "side %d: tips come back toward the wrist" % side)
		assert_lt((closed - open).x * side, -0.01, "side %d: and in toward the palm, which faces the body" % side)


func test_holding_a_weapon_closes_the_right_hand_only() -> void:
	var body := _body()
	body.held = &"pistol"
	_run(body, 0.5)
	assert_almost_eq(body._grip[1], 1.0, 0.02)
	assert_almost_eq(body._grip[0], BodyMesh.GRIP_RELAXED, 0.02)
	body.held = &"fists"
	_run(body, 0.5)
	assert_almost_eq(body._grip[1], BodyMesh.GRIP_RELAXED, 0.02, "an empty hand hangs loose")


## Where the mouth is: a little below the head's centre and at the front of the face.
func _mouth(body: BodyMesh) -> Vector3:
	var head_rest := body.skeleton.get_bone_global_rest(BodyParts.Bone.HEAD).origin
	return body.skeleton.get_bone_global_pose(BodyParts.Bone.HEAD) * (BodyParts.HEAD_CENTRE + Vector3(0, -0.05, -0.09) - head_rest)


func test_eating_brings_the_right_hand_to_the_mouth_and_down_again() -> void:
	var body := _body()
	body.eat(BodyMesh.BITE_S * 2.0)
	_run(body, BodyMesh.BITE_S / 2.0)
	var near := _bone_at(body, BodyParts.Bone.R_HAND).distance_to(_mouth(body))
	gut.p("bite: hand %.2f m from the mouth" % near)
	assert_lt(near, 0.15, "food at the mouth")
	_run(body, BodyMesh.BITE_S / 2.0)
	assert_gt(_bone_at(body, BodyParts.Bone.R_HAND).distance_to(_mouth(body)), near + 0.15, "and back down between bites")
	assert_eq(body.action(), &"eat")
	_run(body, BodyMesh.BITE_S * 1.1)
	assert_eq(body.action(), &"")


func test_drinking_raises_the_cup_higher_with_the_head_back() -> void:
	var body := _body()
	body.eat(BodyMesh.BITE_S)
	_run(body, BodyMesh.BITE_S / 2.0)
	var bite := _bone_at(body, BodyParts.Bone.R_HAND).y
	body.drink(BodyMesh.BITE_S)
	_run(body, BodyMesh.BITE_S / 2.0)
	var sip := _bone_at(body, BodyParts.Bone.R_HAND)
	gut.p("sip: hand %.2f m from the mouth, %.2f m above the bite" % [sip.distance_to(_mouth(body)), sip.y - bite])
	assert_gt(sip.y, bite + 0.03)
	assert_lt(sip.distance_to(_mouth(body)), 0.18, "cup at the lips")


func test_bench_work_keeps_both_hands_in_front_between_waist_and_chest() -> void:
	var body := _body()
	body.work(2.0)
	_run(body, 0.6)
	var waist := _bone_at(body, BodyParts.Bone.PELVIS).y
	var chest := _bone_at(body, BodyParts.Bone.CHEST).y + 0.15
	for hand: int in [BodyParts.Bone.L_HAND, BodyParts.Bone.R_HAND]:
		var at := _bone_at(body, hand)
		gut.p("work: hand at %s, waist %.2f, chest %.2f" % [at, waist, chest])
		assert_between(at.y, waist, chest, "hand between waist and chest")
		assert_lt(at.z, _bone_at(body, BodyParts.Bone.CHEST).z - 0.2, "in front of the body")
		assert_lt(absf(at.x), 0.25, "near the middle")


func test_kneeling_puts_the_right_knee_and_hand_at_the_ground() -> void:
	var body := _body()
	body.kneel(3.0)
	_run(body, 1.0)
	var knee := body.skeleton.get_bone_global_pose(BodyParts.Bone.R_SHIN).origin.y
	var hand := (body.skeleton.get_bone_global_pose(BodyParts.Bone.R_HAND) * Vector3(0, -0.06, 0)).y
	gut.p("kneel: knee %.2f, hand %.2f, sole %.2f" % [knee, hand, _lowest_sole(body)])
	assert_almost_eq(_lowest_sole(body), 0.0, 0.02, "the soles stay on the floor")
	assert_lt(knee, 0.15, "knee down")
	assert_lt(hand, 0.2, "hand at the ground")
	assert_lt(_bone_at(body, BodyParts.Bone.R_HAND).z, -0.2, "in front")
	assert_eq(body.action(), &"kneel")


func test_sitting_rests_the_seat_at_chair_height_until_standing() -> void:
	var body := _body()
	body.sit()
	_run(body, 1.5)
	var seat := _bone_at(body, BodyParts.Bone.PELVIS).y - 0.11
	gut.p("sit: seat %.2f, sole %.2f" % [seat, _lowest_sole(body)])
	assert_almost_eq(seat, 0.45, 0.06, "on a 0.45 m seat")
	assert_almost_eq(_lowest_sole(body), 0.0, 0.02, "feet on the floor")
	assert_eq(body.resting(), &"sit")
	body.stand()
	_run(body, 1.5)
	assert_eq(body.resting(), &"")
	assert_gt(_bone_at(body, BodyParts.Bone.PELVIS).y, 0.9, "standing again")


func test_lying_puts_the_back_on_the_bed_over_the_body_position_until_standing() -> void:
	var body := _body()
	body.lie()
	_run(body, 1.5)
	var chest := body.skeleton.global_transform * body.skeleton.get_bone_global_pose(BodyParts.Bone.CHEST).origin
	var hips := body.skeleton.global_transform * body.skeleton.get_bone_global_pose(BodyParts.Bone.PELVIS).origin
	var face := body.skeleton.global_basis * (body.skeleton.get_bone_global_pose(BodyParts.Bone.HEAD).basis * Vector3.FORWARD)
	gut.p("lie: hips %s, chest %s, face %s" % [hips, chest, face])
	assert_almost_eq(hips.y, BodyMesh.LIE_HEIGHT + 0.11, 0.06, "hips on the bed")
	assert_almost_eq(chest.y, hips.y, 0.06, "lying flat")
	assert_lt(Vector2(hips.x, hips.z).length(), 0.05, "hips over the body's position")
	assert_gt(face.y, 0.8, "face up")
	body.stand()
	_run(body, 1.5)
	assert_eq(body.resting(), &"")
	assert_eq(body.rotation, Vector3.ZERO)
	assert_eq(body.position, Vector3.ZERO)


func test_switching_from_the_seat_to_the_bed_gets_up_first() -> void:
	var body := _body()
	body.sit()
	_run(body, 1.0)
	body.lie()
	_run(body, 0.1)
	assert_eq(body.resting(), &"sit", "still easing out of the seat")
	_run(body, 1.5)
	assert_eq(body.resting(), &"lie")


func test_a_fall_ends_sitting_and_actions() -> void:
	var body := _body()
	body.sit()
	body.work(5.0)
	_run(body, 0.5)
	body.fall()
	assert_eq(body.resting(), &"")
	assert_eq(body.action(), &"")
