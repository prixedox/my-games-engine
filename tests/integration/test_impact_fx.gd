extends GutTest


func test_kind_follows_what_was_hit() -> void:
	var car := CarBuilder.build(&"lidovka", 0)
	add_child_autofree(car)
	var ped := Pedestrian.new()
	add_child_autofree(ped)
	assert_eq(ImpactFx.kind_for(car), ImpactFx.Kind.SPARKS)
	assert_eq(ImpactFx.kind_for(ped), ImpactFx.Kind.BLOOD)
	assert_eq(ImpactFx.kind_for(null), ImpactFx.Kind.DUST)


func test_wall_hit_leaves_a_hole_facing_out_of_the_wall() -> void:
	var parent := Node3D.new()
	add_child_autofree(parent)
	ImpactFx.hit(parent, Vector3(0, 1, 0), Vector3.BACK, null)
	var holes := parent.find_children("*", "Decal", false, false)
	assert_eq(holes.size(), 1)
	# The decal's +Y is the wall normal, so it projects along -Y into the wall.
	assert_true((holes[0] as Decal).global_basis.y.is_equal_approx(Vector3.BACK))


func test_holes_are_capped() -> void:
	var parent := Node3D.new()
	add_child_autofree(parent)
	for i in ImpactFx.MAX_HOLES + 10:
		ImpactFx.hit(parent, Vector3(i * 0.1, 1, 0), Vector3.UP, null)
	await wait_frames(2)
	assert_eq(parent.find_children("*", "Decal", false, false).size(), ImpactFx.MAX_HOLES)


func test_effects_clean_up_after_themselves() -> void:
	var parent := Node3D.new()
	add_child_autofree(parent)
	ImpactFx.muzzle(parent, Vector3.ZERO, Vector3.FORWARD)
	ImpactFx.hit(parent, Vector3.ZERO, Vector3.UP, null)
	await wait_seconds(ImpactFx.LIFETIME + 0.5)
	assert_eq(parent.find_children("*", "GPUParticles3D", false, false).size(), 0)
	assert_null(parent.get_node_or_null("MuzzleFlash"))
