extends GutTest
## An officer on foot goes round to where the player can be seen, not to the walk point nearest
## them that a wall hides.


func _box(size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child_autofree(body)
	body.global_position = at
	return body


func test_an_officer_goes_round_a_wall_to_see_the_player() -> void:
	_box(Vector3(200, 1, 200), Vector3(0, -0.5, 0))
	# A wall between the player (north of it) and the pavement just south of it; the pavement
	# runs on east to a gap where the wall ends.
	_box(Vector3(30, 4, 0.5), Vector3(0, 2, 0))
	var walk := WalkGraph.new()
	for x in range(-10, 31, 5):
		walk.points.append(Vector2(x, 4))
	for i in walk.points.size():
		var n := PackedInt32Array()
		if i > 0:
			n.append(i - 1)
		if i < walk.points.size() - 1:
			n.append(i + 1)
		walk.neighbours.append(n)
	var player := Player.new()
	add_child_autofree(player)
	player.global_position = Vector3(0, 0.1, -6)
	var wanted := Wanted.new()
	wanted.report(Wanted.Crime.ASSAULT)
	var officer := Officer.spawn(3, null, wanted)
	officer.walk = walk
	add_child_autofree(officer)
	officer.chase(player)
	officer.get_out(Vector3(-10, 0.1, 4))
	var closest := INF
	for k in 20 * 60:
		await get_tree().physics_frame
		closest = minf(closest, officer.global_position.distance_to(player.global_position))
	assert_lt(closest, 5.0, "came round the wall's end to the player, closest %.1f m" % closest)
