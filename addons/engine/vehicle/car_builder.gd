class_name CarBuilder
extends RefCounted
## Builds a Car from its spec: a lofted, bevelled body and greenhouse, details and wheels.

const CLEARANCE := 0.3
const WHEEL_MOUNT_Y := 0.4
const COM_HEIGHT := 0.15
const FRICTION_SLIP := 1.2
const ROLL_INFLUENCE := 0.05
const GLASS := Color(0.03, 0.045, 0.06, 0.85)
const WHITE_ROOF := Color("e8e4d8")
## Greenhouse proportions: the roof is this fraction of the base's width, the screens'
## pillars stand this far in from the cabin's ends, and the pillars are this wide.
const TUMBLEHOME := 0.86
const SCREEN_INSET := 0.08
const PILLAR := 0.07
## A cabin longer than this (a bus) gets a pillar about every WINDOW_PITCH instead of one in the middle.
const LONG_CABIN := 4.0
const WINDOW_PITCH := 1.4
## The front door swings this far open (radians) and back while someone gets in or out.
const DOOR_OPEN := 1.05
## A motorbike's tyre is this much of a car tyre's width.
const BIKE_TYRE_SCALE := 0.5


## The car for `kind` with paint chosen by `seed`, or null after a CarSpecs error.
static func build(kind: StringName, seed: int) -> Car:
	var spec := CarSpecs.get_spec(kind)
	if spec.is_empty():
		return null
	var err := CarSpecs.validate(spec)
	if err != "":
		push_error("CarBuilder.build: %s" % err)
		return null
	var car := Car.new()
	car.name = spec.name
	car.kind = kind
	car.spec = spec
	car.mass = spec.mass
	car.collision_layer = Layers.VEHICLES
	car.collision_mask = Layers.WORLD | Layers.BODIES | Layers.VEHICLES
	car.continuous_cd = true
	car.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	# Below the wheel mounts so hard cornering slides the car instead of rolling it.
	car.center_of_mass = Vector3(0, COM_HEIGHT, 0)
	if CarSpecs.is_bike(spec):
		_add_bike(car, spec)
	else:
		_add_body(car, spec)
		_add_doors(car)
		_add_trim(car, seed)
	_add_wheels(car, spec)
	_add_smoke(car, spec)
	CarAudio.attach(car, CarFx.attach(car))
	apply_paint(car, _paint(spec.style.paint, seed))
	return car


## A police Lidovka: white-and-green livery, a blue light bar, meta "police".
static func build_police(seed: int) -> Car:
	var car := build(&"lidovka", seed)
	car.name = "Police"
	car.set_meta("police", true)
	var body: Vector3 = car.spec.body
	apply_paint(car, TexCache.material(&"police_paint", 0))
	var top: float = CLEARANCE + body.y + car.spec.cabin.y + 0.06
	MeshKit.add_box(car, "LightBar", Vector3(1.0, 0.1, 0.22), Vector3(0, top, car.spec.cabin_offset), MeshKit.flat(Color("202224")))
	for side: float in [-1.0, 1.0]:
		var light := MeshKit.add_box(car, "Light", Vector3(0.36, 0.12, 0.2), Vector3(side * 0.28, top + 0.1, car.spec.cabin_offset), WeaponMeshes.emissive(Color("3a6aff")))
		light.visible = false
		car.lights.append(light)
	return car


## Puts `mat` on every painted part of `car`: body, doors and (bar a white roof) the roof.
static func apply_paint(car: Car, mat: Material) -> void:
	car.body_mesh.set_surface_override_material(0, mat)
	if CarSpecs.is_bike(car.spec):
		return
	if car.has_node("Bumpers"):
		(car.get_node("Bumpers") as MeshInstance3D).material_override = mat
	for door in car.doors:
		door.set_surface_override_material(CarParts.DoorSurface.PAINT, mat)
	if not car.spec.style.white_roof:
		(car.get_node("Cabin") as MeshInstance3D).set_surface_override_material(1, mat)


## Gives `car` the paint chosen by `seed`, as the paint shop does.
static func repaint(car: Car, seed: int) -> void:
	apply_paint(car, _paint(car.spec.style.paint, seed))


static func _paint(kind: StringName, seed: int) -> StandardMaterial3D:
	var mat := TexCache.material(kind, seed)
	mat.roughness = 0.35
	mat.metallic_specular = 0.7
	return mat


static var _shared: Dictionary = {}


static func _add_body(car: Car, spec: Dictionary) -> void:
	var body: Vector3 = spec.body
	var cabin: Vector3 = spec.cabin
	var kind := car.kind
	if not _shared.has(kind):
		var shape: Dictionary = spec.shape
		var roof: Material = MeshKit.flat(WHITE_ROOF) if spec.style.white_roof else null
		_shared[kind] = {body = _body_mesh(body, shape), cabin = _cabin_mesh(cabin, shape, glass(), roof)}
	car.body_mesh = MeshKit.add_mesh(car, "Body", _shared[kind].body, Vector3(0, CLEARANCE, 0))
	var cabin_pos := Vector3(0, CLEARANCE + body.y, spec.cabin_offset)
	MeshKit.add_mesh(car, "Cabin", _shared[kind].cabin, cabin_pos)
	# Collision rides higher than the paint so kerbs and the tram bed pass under it.
	MeshKit.add_box_shape(car, Vector3(body.x, body.y - 0.05, body.z), Vector3(0, CLEARANCE + 0.05, 0))
	MeshKit.add_box_shape(car, cabin, cabin_pos)


## A motorbike rides on four physics wheels a narrow `track` apart (two wheels alone fall over);
## its frame, lamps and rider sit on `car.lean`, which banks into turns.
static func _add_bike(car: Car, spec: Dictionary) -> void:
	car.lean = Node3D.new()
	car.lean.name = "Lean"
	car.add_child(car.lean)
	car.body_mesh = MeshKit.add_mesh(car.lean, "Body", CarParts.bike_frame(car.kind), Vector3.ZERO)
	CarParts.register_lamps()
	car.lamps = MeshKit.add_mesh(car.lean, "Lamps", CarParts.lamps(car.kind), Vector3.ZERO)
	car.lamps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	car.pool = MeshKit.add_mesh(car, "HeadlightPool", CarParts.pool_mesh(), Vector3(0, 0.09, -spec.body.z / 2.0 - CarParts.POOL_AHEAD))
	car.pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	car.pool.visible = false
	var body: Vector3 = spec.body
	# From above the wheels' tops up to the bars, so kerbs pass under it.
	var bottom := CLEARANCE + 0.05
	MeshKit.add_box_shape(car, Vector3(0.5, spec.seat.y - bottom, body.z * 0.9), Vector3(0, (bottom + spec.seat.y) / 2.0, 0))


## Both front doors, hinged at their front edges so Car.swing_door can open them.
static func _add_doors(car: Car) -> void:
	for side: int in [Car.LEFT, Car.RIGHT]:
		var door := MeshKit.add_mesh(car, "Door%s" % ("Left" if side == Car.LEFT else "Right"), CarParts.door(car.kind, side), CarParts.door_hinge(car.kind, side))
		car.doors.append(door)


static func _add_trim(car: Car, seed: int) -> void:
	var trim := MeshKit.add_mesh(car, "Trim", CarParts.trim(car.kind), Vector3.ZERO)
	if car.spec.style.bumper == &"body":
		MeshKit.add_mesh(car, "Bumpers", CarParts.body_bumpers(car.kind), Vector3.ZERO)
	trim.set_surface_override_material(CarParts.Trim.PLATE, CarParts.plate(seed))
	CarParts.register_lamps()
	car.lamps = MeshKit.add_mesh(car, "Lamps", CarParts.lamps(car.kind), Vector3.ZERO)
	car.lamps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Just above the road, which settles about 0.05 m above the car's origin.
	car.pool = MeshKit.add_mesh(car, "HeadlightPool", CarParts.pool_mesh(), Vector3(0, 0.09, -car.spec.body.z / 2.0 - CarParts.POOL_AHEAD))
	car.pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	car.pool.visible = false


static var _glass_mat: StandardMaterial3D


## Dark, glossy tinted glass that picks up the sky and shows who is inside.
static func glass() -> StandardMaterial3D:
	if _glass_mat == null:
		_glass_mat = StandardMaterial3D.new()
		_glass_mat.albedo_color = GLASS
		_glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass_mat.roughness = 0.1
		_glass_mat.metallic = 0.3
	return _glass_mat


## The lower body, lofted through cross-sections from nose to tail. Each section is
## an octagon: tucked-in sills, straight flanks, bevelled shoulders. Local y = 0 is the sill.
## Its one surface has no material: each car paints it with apply_paint.
static func _body_mesh(body: Vector3, shape: Dictionary) -> ArrayMesh:
	var half_l := body.z / 2.0
	# [z, width fraction, top height fraction]
	var stations := [
		[-half_l, 0.9, 1.0 - shape.nose_drop],
		[-half_l + shape.nose_len * 0.35, 0.97, 1.0 - shape.nose_drop * 0.35],
		[-half_l + shape.nose_len, 1.0, 1.0],
		[half_l - shape.tail_len, 1.0, 1.0],
		[half_l - shape.tail_len * 0.35, 0.97, 1.0 - shape.tail_drop * 0.35],
		[half_l, 0.92, 1.0 - shape.tail_drop],
	]
	var sections: Array = []
	for st: Array in stations:
		var w: float = body.x / 2.0 * st[1]
		var h: float = body.y * st[2]
		sections.append([st[0], [
			Vector2(-w * 0.9, h), Vector2(w * 0.9, h), Vector2(w, h - minf(shape.shoulder, h * 0.25)), Vector2(w, 0.18),
			Vector2(w * 0.92, 0.0), Vector2(-w * 0.92, 0.0), Vector2(-w, 0.18), Vector2(-w, h - minf(shape.shoulder, h * 0.25)),
		]])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	_loft(st, sections, body, func(_span: int, _edge: int) -> SurfaceTool: return st)
	st.generate_normals()
	return st.commit()


## The greenhouse on the body's top, centred on its own origin: raked glass screens
## and side windows, with the roof and the pillars between the windows in `roof` (null:
## painted per car). The front side windows are left open: they ride on the doors.
static func _cabin_mesh(cabin: Vector3, shape: Dictionary, glass_mat: Material, roof: Material) -> ArrayMesh:
	var half_l := cabin.z / 2.0
	var bw := cabin.x / 2.0
	var tw := bw * TUMBLEHOME
	var sections: Array = []
	var pillars: Array = [[-PILLAR, cabin.y, 1.0], [PILLAR, cabin.y, 1.0]]
	if cabin.z > LONG_CABIN:
		pillars.clear()
		var from := -half_l + SCREEN_INSET + PILLAR
		var to := half_l - SCREEN_INSET - PILLAR * 2.0
		var n := maxi(roundi((to - from) / WINDOW_PITCH) - 1, 1)
		for i in range(1, n + 1):
			var z := lerpf(from, to, float(i) / (n + 1))
			pillars.append_array([[z - PILLAR, cabin.y, 1.0], [z + PILLAR, cabin.y, 1.0]])
	for st: Array in [
		[-half_l - shape.screen, 0.02, 0.98], [-half_l + SCREEN_INSET, cabin.y, 1.0], [-half_l + SCREEN_INSET + PILLAR, cabin.y, 1.0],
	] + pillars + [
		[half_l - SCREEN_INSET - PILLAR * 2.0, cabin.y, 1.0], [half_l - SCREEN_INSET, cabin.y, 1.0], [half_l + shape.rear_screen, 0.02, 0.98],
	]:
		var h: float = st[1]
		var k: float = st[2]
		var top := lerpf(bw, tw, h / cabin.y) * k
		sections.append([st[0], [Vector2(-top, h), Vector2(top, h), Vector2(bw * k, 0.0), Vector2(-bw * k, 0.0)]])
	var last := sections.size() - 2
	var glass_st := SurfaceTool.new()
	glass_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	glass_st.set_smooth_group(-1)
	var roof_st := SurfaceTool.new()
	roof_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	roof_st.set_smooth_group(-1)
	# Edge 0 runs along the top; edges 1 and 3 are the flanks. Spans 0 and `last` are the
	# screens, 2 the front side window (on the door), and from there on even spans are side
	# windows and odd ones pillars. The
	# screens' flanks are glass too: painted, they read as solid wedges, not quarter-lights.
	var target := func(span: int, edge: int) -> SurfaceTool:
		if span == 0 or span == last:
			return glass_st if edge != 2 else roof_st
		if edge == 0:
			return roof_st
		if span == 2:
			return null
		return glass_st if span % 2 == 0 else roof_st
	_loft(glass_st, sections, cabin, target)
	glass_st.generate_normals()
	roof_st.generate_normals()
	var mesh := glass_st.commit()
	mesh.surface_set_material(0, glass_mat)
	roof_st.commit(mesh)
	mesh.surface_set_material(1, roof)
	return mesh


## Joins consecutive cross-sections (front to back, each a clockwise-from-the-front
## polygon at its z) and caps both ends into `caps`. Each face goes to
## `target_for(span, edge)`, or nowhere when that returns null; span i joins sections i and i + 1.
## UVs run along the length and down from the top, so the paint's dirty band sits low.
static func _loft(caps: SurfaceTool, sections: Array, size: Vector3, target_for: Callable) -> void:
	var uv := func(p: Vector3) -> Vector2: return Vector2(p.z / size.z + 0.5, 1.0 - p.y / size.y)
	var tri := func(target: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
		for p: Vector3 in [a, b, c]:
			target.set_color(Color.WHITE)
			target.set_uv(uv.call(p))
			target.add_vertex(p)
	for i in sections.size() - 1:
		var za: float = sections[i][0]
		var zb: float = sections[i + 1][0]
		var pa: Array = sections[i][1]
		var pb: Array = sections[i + 1][1]
		for e in pa.size():
			var target: SurfaceTool = target_for.call(i, e)
			if target == null:
				continue
			var n := (e + 1) % pa.size()
			var a0 := Vector3(pa[e].x, pa[e].y, za)
			var a1 := Vector3(pa[n].x, pa[n].y, za)
			var b0 := Vector3(pb[e].x, pb[e].y, zb)
			var b1 := Vector3(pb[n].x, pb[n].y, zb)
			tri.call(target, a0, b1, b0)
			tri.call(target, a0, a1, b1)
	for end: int in [0, sections.size() - 1]:
		var poly: Array = sections[end][1]
		var z: float = sections[end][0]
		for k in range(1, poly.size() - 1):
			var a := Vector3(poly[0].x, poly[0].y, z)
			var b := Vector3(poly[k].x, poly[k].y, z)
			var c := Vector3(poly[k + 1].x, poly[k + 1].y, z)
			if end == 0:
				tri.call(caps, a, c, b)
			else:
				tri.call(caps, a, b, c)


static func _add_wheels(car: Car, spec: Dictionary) -> void:
	var rear_drive: bool = spec.get("drive", &"rear") == &"rear"
	var bike := CarSpecs.is_bike(spec)
	var mesh := CarParts.wheel(car.kind)
	# Pushes the tyre's outer wall just proud of the flank; physics keeps the spec's track.
	var proud: float = spec.body.x / 2.0 + CarParts.WHEEL_PROUD - (spec.track / 2.0 + CarParts.TYRE_WIDTH / 2.0)
	for z_sign: float in [-1.0, 1.0]:
		for x_sign: float in [-1.0, 1.0]:
			var front := z_sign < 0.0
			var w := VehicleWheel3D.new()
			w.name = "%s%s" % ["Front" if front else "Rear", "Left" if x_sign < 0.0 else "Right"]
			w.position = Vector3(x_sign * spec.track / 2.0, WHEEL_MOUNT_Y, z_sign * spec.wheelbase / 2.0)
			w.use_as_steering = front
			w.use_as_traction = front != rear_drive
			w.wheel_radius = CarParts.TYRE_RADIUS
			w.wheel_rest_length = 0.15
			w.suspension_travel = 0.2
			w.suspension_stiffness = 40.0
			w.suspension_max_force = 12000.0
			w.damping_compression = 1.5
			w.damping_relaxation = 2.5
			w.wheel_friction_slip = FRICTION_SLIP
			# A bike's footprint is too narrow to take any roll from cornering; its lean is drawn instead.
			w.wheel_roll_influence = 0.0 if bike else ROLL_INFLUENCE
			if bike and x_sign > 0.0:
				car.add_child(w)
				car.wheels.append(w)
				continue
			var mi := MeshInstance3D.new()
			mi.name = "Wheel"
			mi.mesh = mesh
			mi.position.x = x_sign * proud
			# The mesh's outer face is +X; turn it round on the left.
			mi.rotation.y = PI if x_sign < 0.0 else 0.0
			if bike:
				# One thin wheel on the centre line for each pair.
				mi.position.x = spec.track / 2.0
				mi.scale.x = BIKE_TYRE_SCALE
			w.add_child(mi)
			car.add_child(w)
			car.wheels.append(w)


static var _puff: QuadMesh


## The soft round sprite every smoke and exhaust particle is drawn with, shared by all cars.
static func puff_mesh() -> QuadMesh:
	if _puff == null:
		var falloff := Gradient.new()
		falloff.set_color(0, Color.WHITE)
		falloff.set_color(1, Color(1, 1, 1, 0))
		var tex := GradientTexture2D.new()
		tex.gradient = falloff
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(0.5, 0.0)
		tex.width = 32
		tex.height = 32
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = tex
		mat.vertex_color_use_as_albedo = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.roughness = 1.0
		_puff = QuadMesh.new()
		_puff.size = Vector2(0.5, 0.5)
		_puff.material = mat
	return _puff


static func _add_smoke(car: Car, spec: Dictionary) -> void:
	var body: Vector3 = spec.body
	var smoke := CPUParticles3D.new()
	smoke.name = "Smoke"
	smoke.emitting = false
	smoke.amount = 24
	smoke.lifetime = 1.6
	smoke.direction = Vector3.UP
	smoke.spread = 20.0
	smoke.initial_velocity_min = 1.0
	smoke.initial_velocity_max = 2.0
	smoke.gravity = Vector3(0, 0.6, 0)
	smoke.scale_amount_min = 0.4
	smoke.scale_amount_max = 0.9
	smoke.color = spec.smoke_tint
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.7))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	smoke.color_ramp = fade
	smoke.mesh = puff_mesh()
	var engine_z: float = body.z / 2.0 - 0.6 if spec.get("drive", &"rear") == &"rear" else -body.z / 2.0 + 0.6
	smoke.position = Vector3(0, CLEARANCE + body.y + 0.1, engine_z)
	car.add_child(smoke)
	car.smoke = smoke
