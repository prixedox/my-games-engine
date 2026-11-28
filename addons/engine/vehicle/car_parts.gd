class_name CarParts
extends RefCounted
## The fine detail of each car kind: trim (bumpers, grille, mirrors, wipers, plates, the
## interior seen through the glass), lamp lenses, wheels and the hinged front doors. Each is
## built once per kind straight into SurfaceTools, with vertex colours standing in for
## separate materials, and shared by every car of that kind. Car-local axes: -Z is forward.

## Trim surfaces, in mesh order. PLATE takes a per-car number plate material.
enum Trim { MATTE, CHROME, PLATE }
## Lamp surfaces, in mesh order; Car swaps each one's material as its lamps change.
enum Lamp { HEAD, TAIL, REVERSE }
## How a lamp looks: dark, lit (head and tail lamps only glow after dark), or braking.
enum Look { DARK, LIT, BRAKE }
## Door surfaces, in mesh order.
enum DoorSurface { PAINT, GLASS }

const TYRE_RADIUS := 0.3
const TYRE_WIDTH := 0.2
## The tyre's outer wall stands this far outside the flank, so the whole wheel shows over its arch.
const WHEEL_PROUD := 0.025
const ARCH_RADIUS := 0.38
## The door's outer skin stands this far off the flank; its edges read as the shut line.
const DOOR_SKIN := 0.012
const DOOR_THICKNESS := 0.04
const PLATE_SIZE := Vector2(0.44, 0.1)
## The headlight pool on the road: size (across, along), how far ahead its centre lies and
## how brightly it glows at full night.
const POOL_SIZE := Vector2(3.2, 7.0)
const POOL_AHEAD := 4.0
const POOL_ENERGY := 0.45
## Distinct number plates; a car's seed picks one.
const PLATE_VARIANTS := 16

const DARK := Color("141414")
const CHROME_GREY := Color("9a9c9e")
const RUBBER := Color("1c1c1c")
const PLASTIC := Color("2a2a2a")
const INTERIOR := Color("3a3632")
const SEAT := Color("4a3c32")
const HEADLINER := Color("8a8478")
const AMBER := Color("c87a1a")
const CHROME := Color("d0d2d4")
const TYRE_WALL := Color("2a2a2a")
const HEAD_LENS := Color("f2ecd0")
const TAIL_LENS := Color("9a1c18")
const REVERSE_LENS := Color("e8e8e0")


static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}


## Bumpers, grille, mirrors, wipers, arches, mud flaps, exhaust, shut lines, plates and the
## interior, as one mesh with a surface per Trim.
static func trim(kind: StringName) -> ArrayMesh:
	var key := "trim:%s" % kind
	if not _meshes.has(key):
		_meshes[key] = _build_trim(kind)
	return _meshes[key]


## Head, tail and reversing lamp lenses, a surface per Lamp.
static func lamps(kind: StringName) -> ArrayMesh:
	var key := "lamps:%s" % kind
	if not _meshes.has(key):
		_meshes[key] = _build_bike_lamps(kind) if CarSpecs.is_bike(CarSpecs.get_spec(kind)) else _build_lamps(kind)
	return _meshes[key]


## One wheel: tyre, rim with holes and hub cap, its outer face towards +X.
static func wheel(kind: StringName) -> ArrayMesh:
	var key := "wheel:%s" % kind
	if not _meshes.has(key):
		_meshes[key] = _build_wheel(kind)
	return _meshes[key]


## The front door on `side` (Car.LEFT or Car.RIGHT) with its window, around its hinge.
static func door(kind: StringName, side: int) -> ArrayMesh:
	var key := "door:%s:%d" % [kind, side]
	if not _meshes.has(key):
		_meshes[key] = _build_door(kind, side)
	return _meshes[key]


## Where the front door on `side` hinges, in car space.
static func door_hinge(kind: StringName, side: int) -> Vector3:
	var d := _dims(kind)
	return Vector3(side * (d.hw + DOOR_SKIN), d.y0, d.hinge_z)


## Vertex-coloured matte plastic, rubber and cloth.
static func matte() -> StandardMaterial3D:
	if not _materials.has(&"matte"):
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.75
		_materials[&"matte"] = mat
	return _materials[&"matte"]


static func chrome() -> StandardMaterial3D:
	if not _materials.has(&"chrome"):
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.metallic = 0.85
		mat.roughness = 0.22
		_materials[&"chrome"] = mat
	return _materials[&"chrome"]


## Painted steel wheels: rim and tyre share one surface, told apart by vertex colour.
static func wheel_material() -> StandardMaterial3D:
	if not _materials.has(&"wheel"):
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.5
		_materials[&"wheel"] = mat
	return _materials[&"wheel"]


static func plate(seed: int) -> StandardMaterial3D:
	var key := "plate:%d" % posmod(seed, PLATE_VARIANTS)
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = TexCache.texture(&"number_plate", posmod(seed, PLATE_VARIANTS))
		mat.roughness = 0.6
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_materials[key] = mat
	return _materials[key]


## The lens material for `lamp` in `look`. Lit head and tail lamps are NightLights materials:
## call register_lamps() whenever cars are built, so they are back after NightLights.clear().
static func lens(lamp: Lamp, look: Look) -> StandardMaterial3D:
	var key := "lens:%d:%d" % [lamp, look]
	if not _materials.has(key):
		var colour: Color = [HEAD_LENS, TAIL_LENS, REVERSE_LENS][lamp]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = colour
		mat.roughness = 0.2
		if look != Look.DARK:
			mat.emission_enabled = true
			mat.emission = [HEAD_LENS, Color("ff2a1a"), Color("fffbe8")][lamp]
			# Brake and reversing lamps outshine the sun; at night they sit above the tail lamps' 1.5.
			mat.emission_energy_multiplier = 3.0
		_materials[key] = mat
	return _materials[key]


## Puts the head and tail lamps' lit looks and the headlight pool under NightLights.
static func register_lamps() -> void:
	NightLights.register(lens(Lamp.HEAD, Look.LIT), 2.5)
	NightLights.register(lens(Lamp.TAIL, Look.LIT), 1.5)
	NightLights.register(pool_material(), POOL_ENERGY)


## The fake pool the headlights throw on the road: a soft ellipse added onto whatever is
## under it, so driven cars light their way without a real light each.
static func pool_mesh() -> PlaneMesh:
	var key := "pool"
	if not _meshes.has(key):
		var quad := PlaneMesh.new()
		quad.size = POOL_SIZE
		quad.material = pool_material()
		_meshes[key] = quad
	return _meshes[key]


static func pool_material() -> StandardMaterial3D:
	if not _materials.has(&"pool"):
		var falloff := Gradient.new()
		falloff.set_color(0, Color.WHITE)
		falloff.set_color(1, Color.BLACK)
		var tex := GradientTexture2D.new()
		tex.gradient = falloff
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(0.5, 0.0)
		tex.width = 64
		tex.height = 64
		var mat := StandardMaterial3D.new()
		# Black and unreflective, so only the emission (zero by day) adds anything.
		mat.albedo_color = Color.BLACK
		mat.metallic_specular = 0.0
		mat.roughness = 1.0
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.emission_enabled = true
		mat.emission = Color("ffe6b0")
		mat.emission_texture = tex
		mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		_materials[&"pool"] = mat
	return _materials[&"pool"]


## Dims of `kind` in car space that every part lines up on.
static func _dims(kind: StringName) -> Dictionary:
	var spec := CarSpecs.get_spec(kind)
	var shape: Dictionary = spec.shape
	var body: Vector3 = spec.body
	var cabin: Vector3 = spec.cabin
	var y0 := CarBuilder.CLEARANCE
	var hw := body.x / 2.0
	var half_c := cabin.z / 2.0
	var arch_y := CarBuilder.WHEEL_MOUNT_Y - 0.08
	var hinge_z: float = spec.cabin_offset - half_c + CarBuilder.SCREEN_INSET + CarBuilder.PILLAR
	return {
		spec = spec, shape = shape, body = body, cabin = cabin, y0 = y0, hw = hw, h = body.y,
		front = -body.z / 2.0, rear = body.z / 2.0,
		fw = hw * 0.9, rw = hw * 0.92,
		nose_top = y0 + body.y * (1.0 - shape.nose_drop), tail_top = y0 + body.y * (1.0 - shape.tail_drop),
		belt = y0 + body.y, shoulder = y0 + body.y - minf(0.12, body.y * 0.25),
		cz = spec.cabin_offset, half_c = half_c, wb = spec.wheelbase, arch_y = arch_y,
		hinge_z = hinge_z,
		# Behind the front wheel arch, so the lower door clears it.
		door_front = maxf(hinge_z, -spec.wheelbase / 2.0 + ARCH_RADIUS + 0.03),
		door_rear = spec.cabin_offset,
		window_rear = spec.cabin_offset - CarBuilder.PILLAR,
		# The rear door ends at its window or the rear wheel arch, whichever comes first.
		rear_door_end = minf(spec.cabin_offset + half_c - CarBuilder.SCREEN_INSET - CarBuilder.PILLAR * 2.0, spec.wheelbase / 2.0 - ARCH_RADIUS - 0.03),
		arch_top = arch_y + ARCH_RADIUS,
		roof_half = cabin.x / 2.0 * CarBuilder.TUMBLEHOME,
	}


static func _surfaces(count: int) -> Array[SurfaceTool]:
	var out: Array[SurfaceTool] = []
	for i in count:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		out.append(st)
	return out


static func _commit(sts: Array[SurfaceTool], mats: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for i in sts.size():
		sts[i].commit(mesh)
		mesh.surface_set_material(i, mats[i])
	return mesh


static func _build_trim(kind: StringName) -> ArrayMesh:
	var d := _dims(kind)
	var style: Dictionary = CarSpecs.get_spec(kind).style
	var sts := _surfaces(3)
	_add_bumpers(sts, d, style)
	_add_front(sts, d, style)
	_add_rear(sts, d, style)
	_add_plates(sts, d, style)
	_add_mirrors(sts[Trim.MATTE], d)
	_add_wipers(sts[Trim.MATTE], d, CarSpecs.get_spec(kind).style)
	_add_arches(sts[Trim.MATTE], d)
	_add_mud_flaps(sts[Trim.MATTE], d)
	_add_exhaust(sts, d)
	_add_shut_lines(sts[Trim.MATTE], d, style)
	_add_interior(sts[Trim.MATTE], d)
	return _commit(sts, [matte(), chrome(), plate(0)])


static func _add_bumpers(sts: Array[SurfaceTool], d: Dictionary, style: Dictionary) -> void:
	if style.bumper == &"body":
		# Painted bumpers are their own mesh (body_bumpers); here only the black lip under each.
		var lip_half: float = d.hw * 0.9
		for end: float in [-1.0, 1.0]:
			var face: float = d.front if end < 0.0 else d.rear
			_box(sts[Trim.MATTE], _at(Vector3(0, d.y0 + 0.02, face + end * 0.05)), Vector3(lip_half * 2.0, 0.05, 0.06), PLASTIC)
		return
	var black: bool = style.bumper == &"black"
	var st := sts[Trim.MATTE] if black else sts[Trim.CHROME]
	var colour := PLASTIC if black else CHROME
	var tall := 0.17 if black else 0.09
	var depth := 0.1 if black else 0.06
	var y: float = d.y0 + (0.12 if black else 0.15)
	var half: float = d.hw * 0.97 + 0.03
	var wrap := 0.3
	for end: float in [-1.0, 1.0]:
		var face: float = d.front if end < 0.0 else d.rear
		var z := face + end * (depth / 2.0 + 0.005)
		_box(st, _at(Vector3(0, y, z)), Vector3(half * 2.0, tall, depth), colour)
		for side: float in [-1.0, 1.0]:
			_box(st, _at(Vector3(side * (half - depth / 2.0), y, face - end * (wrap / 2.0 - depth))), Vector3(depth, tall, wrap), colour)
		if black:
			# A ribbed band along the bar.
			_box(st, _at(Vector3(0, y + 0.03, z + end * depth / 2.0)), Vector3(half * 2.0 - 0.04, 0.025, 0.01), DARK)
		else:
			_box(sts[Trim.MATTE], _at(Vector3(0, y, z + end * depth / 2.0)), Vector3(half * 2.0 - 0.02, 0.03, 0.012), RUBBER)
			for side: float in [-1.0, 1.0]:
				_box(st, _at(Vector3(side * 0.36, y + 0.02, z + end * 0.015)), Vector3(0.06, 0.17, 0.07), colour)


static func _head_y(d: Dictionary, style: Dictionary) -> float:
	if style.head == &"slim":
		return maxf(d.nose_top - 0.08, d.y0 + 0.36)
	return maxf(d.nose_top - 0.15, d.y0 + 0.3)


static func _head_x(d: Dictionary, style: Dictionary) -> float:
	return d.fw - {&"rect": 0.22, &"slim": 0.26}.get(style.head, 0.19)


## Painted bumpers wrapping the lower front and rear, one mesh for the car's paint (vertex colour white).
static func body_bumpers(kind: StringName) -> ArrayMesh:
	var key := "bumpers:%s" % kind
	if not _meshes.has(key):
		var d := _dims(kind)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var half: float = d.hw * 0.98
		var tall := 0.24
		var depth := 0.07
		var wrap := 0.32
		var y: float = d.y0 + 0.05 + tall / 2.0
		for end: float in [-1.0, 1.0]:
			var face: float = d.front if end < 0.0 else d.rear
			_box(st, _at(Vector3(0, y, face + end * depth / 2.0)), Vector3(half * 2.0, tall, depth), Color.WHITE)
			for side: float in [-1.0, 1.0]:
				_box(st, _at(Vector3(side * (half - depth / 2.0), y, face - end * (wrap / 2.0 - depth))), Vector3(depth, tall, wrap), Color.WHITE)
		st.generate_normals()
		_meshes[key] = st.commit()
	return _meshes[key]


static func _tail_y(d: Dictionary) -> float:
	return maxf(d.tail_top - 0.16, d.y0 + 0.32)


static func _add_front(sts: Array[SurfaceTool], d: Dictionary, style: Dictionary) -> void:
	var matte_st := sts[Trim.MATTE]
	var chrome_st := sts[Trim.CHROME]
	var y := _head_y(d, style)
	var x := _head_x(d, style)
	var z: float = d.front
	for side: float in [-1.0, 1.0]:
		if style.head == &"slim":
			_box(matte_st, _at(Vector3(side * x, y, z - 0.008)), Vector3(0.48, 0.1, 0.02), DARK)
		elif style.head == &"round":
			# Chrome bezel round the lens.
			_lathe(chrome_st, _facing_forward(Vector3(side * x, y, z)), [Vector2(-0.01, 0.1), Vector2(0.014, 0.1), Vector2(0.014, 0.084)], 16, CHROME)
			_box(matte_st, _at(Vector3(side * (d.fw - 0.05), y - 0.1, z - 0.01)), Vector3(0.08, 0.05, 0.03), AMBER)
		else:
			_box(matte_st, _at(Vector3(side * x, y, z - 0.008)), Vector3(0.34, 0.18, 0.02), DARK)
			_box(matte_st, _at(Vector3(side * (d.fw - 0.03), y, z - 0.01)), Vector3(0.05, 0.15, 0.03), AMBER)
	match style.grille:
		&"slats":
			var w := (x - 0.17) * 2.0 - 0.04
			_box(matte_st, _at(Vector3(0, y, z - 0.01)), Vector3(w, 0.15, 0.02), DARK)
			for i in 3:
				_box(matte_st, _at(Vector3(0, y - 0.045 + i * 0.045, z - 0.022)), Vector3(w - 0.02, 0.014, 0.008), PLASTIC)
			_box(chrome_st, _at(Vector3(0, y, z - 0.03)), Vector3(0.07, 0.05, 0.01), CHROME)
		&"bars":
			var w := (x - 0.11) * 2.0 - 0.04
			_box(matte_st, _at(Vector3(0, y - 0.01, z - 0.008)), Vector3(w, 0.11, 0.02), DARK)
			for i in 4:
				_box(chrome_st, _at(Vector3(0, y - 0.05 + i * 0.027, z - 0.02)), Vector3(w - 0.02, 0.008, 0.006), CHROME)
		&"badge":
			# No radiator up front on a rear-engined car: a chrome strip and a badge.
			_box(chrome_st, _at(Vector3(0, y - 0.03, z - 0.008)), Vector3((x - 0.11) * 2.0, 0.018, 0.012), CHROME)
			_box(chrome_st, _at(Vector3(0, y + 0.04, z - 0.008)), Vector3(0.12, 0.035, 0.012), CHROME)


static func _add_rear(sts: Array[SurfaceTool], d: Dictionary, style: Dictionary) -> void:
	var matte_st := sts[Trim.MATTE]
	var size: Vector2 = style.tail
	var y := _tail_y(d)
	var z: float = d.rear
	for side: float in [-1.0, 1.0]:
		var x: float = d.rw - 0.06 - size.x / 2.0
		# A black housing round the lenses, with the amber indicator on its outer end.
		_box(matte_st, _at(Vector3(side * (x - 0.04), y, z + 0.008)), Vector3(size.x + 0.17, size.y + 0.04, 0.016), DARK)
		_box(matte_st, _at(Vector3(side * (x + size.x / 2.0 + 0.025), y, z + 0.012)), Vector3(0.04, size.y, 0.02), AMBER)
	if style.deck_louvres:
		# Engine louvres on the rear deck.
		for i in 4:
			var lz: float = d.rear - 0.3 - i * 0.14
			_box(matte_st, _at(Vector3(0, d.belt + 0.006, lz)), Vector3(d.body.x - 0.5, 0.012, 0.06), RUBBER)


static func _add_plates(sts: Array[SurfaceTool], d: Dictionary, style: Dictionary) -> void:
	var front_y: float = {&"black": d.y0 + 0.12, &"body": d.y0 + 0.17}.get(style.bumper, d.y0 + 0.04)
	var front_z: float = d.front - {&"black": 0.112, &"body": 0.082}.get(style.bumper, 0.03)
	var rear_y: float = d.y0 + 0.31
	var rear_z: float = d.rear + 0.012
	_box(sts[Trim.MATTE], _at(Vector3(0, front_y, front_z + 0.006)), Vector3(PLATE_SIZE.x + 0.02, PLATE_SIZE.y + 0.02, 0.01), DARK)
	_box(sts[Trim.MATTE], _at(Vector3(0, rear_y, rear_z - 0.006)), Vector3(PLATE_SIZE.x + 0.02, PLATE_SIZE.y + 0.02, 0.01), DARK)
	_plate_quad(sts[Trim.PLATE], Vector3(0, front_y, front_z), Vector3.LEFT)
	_plate_quad(sts[Trim.PLATE], Vector3(0, rear_y, rear_z + 0.001), Vector3.RIGHT)


## A plate facing away from the car; `right` is the reader's right.
static func _plate_quad(st: SurfaceTool, centre: Vector3, right: Vector3) -> void:
	var r := right * PLATE_SIZE.x / 2.0
	var u := Vector3.UP * PLATE_SIZE.y / 2.0
	_poly(st, [centre - r + u, centre + r + u, centre + r - u, centre - r - u], right.cross(Vector3.UP), Color.WHITE,
		[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])


static func _add_mirrors(st: SurfaceTool, d: Dictionary) -> void:
	var z: float = d.hinge_z - 0.07
	for side: float in [-1.0, 1.0]:
		var base: float = d.hw * 0.92
		_box(st, _at(Vector3(side * (base + 0.05), d.belt + 0.02, z)), Vector3(0.1, 0.025, 0.03), DARK)
		_box(st, _at(Vector3(side * (base + 0.14), d.belt + 0.06, z)), Vector3(0.13, 0.085, 0.045), PLASTIC)
		_box(st, _at(Vector3(side * (base + 0.14), d.belt + 0.06, z + 0.024)), Vector3(0.11, 0.065, 0.004), Color("5a6670"))


## Point on the windscreen (`rear` false) or rear window, `t` of the way up from its base,
## with the glass's outward normal.
static func _screen_point(d: Dictionary, t: float, rear: bool) -> Array:
	var shape: Dictionary = d.shape
	var base := Vector3(0, d.belt + 0.02, d.cz - d.half_c - shape.screen)
	var top := Vector3(0, d.belt + d.cabin.y, d.cz - d.half_c + CarBuilder.SCREEN_INSET)
	if rear:
		base = Vector3(0, d.belt + 0.02, d.cz + d.half_c + shape.rear_screen)
		top = Vector3(0, d.belt + d.cabin.y, d.cz + d.half_c - CarBuilder.SCREEN_INSET)
	var up := (top - base).normalized()
	var out := Vector3(0, absf(up.z), -up.y * signf(up.z))
	return [base.lerp(top, t), out]


static func _add_wipers(st: SurfaceTool, d: Dictionary, style: Dictionary) -> void:
	var at: Array = _screen_point(d, 0.1, false)
	var n: Vector3 = at[1]
	for x: float in [-0.14, 0.36]:
		var across := (Basis(n, 0.12) * Vector3.RIGHT).normalized()
		var basis := Basis(across, n, across.cross(n))
		_box(st, Transform3D(basis, at[0] + Vector3(x, 0, 0) + n * 0.012), Vector3(0.44, 0.012, 0.02), DARK)
	if style.rear_wiper:
		var back: Array = _screen_point(d, 0.2, true)
		var bn: Vector3 = back[1]
		var across := (Basis(bn, 0.35) * Vector3.RIGHT).normalized()
		_box(st, Transform3D(Basis(across, bn, across.cross(bn)), back[0] + bn * 0.012), Vector3(0.36, 0.012, 0.02), DARK)


## The dark wheel wells round each tyre, drawn on the flank above the sill.
static func _add_arches(st: SurfaceTool, d: Dictionary) -> void:
	var cy: float = d.arch_y
	var floor_y: float = d.y0 + 0.004
	var start := asin(clampf((floor_y - cy) / ARCH_RADIUS, -1.0, 1.0))
	for zs: float in [-1.0, 1.0]:
		var cz: float = zs * d.wb / 2.0
		for side: float in [-1.0, 1.0]:
			var pts := []
			for i in 17:
				var a := lerpf(start, PI - start, i / 16.0)
				pts.append(Vector3(side * (d.hw + 0.003), cy + sin(a) * ARCH_RADIUS, cz + cos(a) * ARCH_RADIUS))
			_poly(st, pts, Vector3(side, 0, 0), DARK)


static func _add_mud_flaps(st: SurfaceTool, d: Dictionary) -> void:
	for zs: float in [-1.0, 1.0]:
		for side: float in [-1.0, 1.0]:
			_box(st, _at(Vector3(side * (d.hw - 0.09), d.y0 - 0.06, zs * d.wb / 2.0 + ARCH_RADIUS - 0.04)), Vector3(0.18, 0.16, 0.012), RUBBER)


static func _add_exhaust(sts: Array[SurfaceTool], d: Dictionary) -> void:
	var tip := exhaust_tip(d)
	_lathe(sts[Trim.CHROME], _facing_back(tip), [Vector2(-0.25, 0.032), Vector2(0.0, 0.032), Vector2(0.0, 0.024)], 10, CHROME)
	_lathe(sts[Trim.MATTE], _facing_back(tip + Vector3(0, 0, -0.01)), [Vector2(0.0, 0.026), Vector2(0.0, 0.0)], 10, DARK)


## Where exhaust leaves the tailpipe, in car space.
static func exhaust_tip(d: Dictionary) -> Vector3:
	return Vector3(d.hw * 0.5, d.y0 + 0.05, d.rear + 0.08)


## Where `kind`'s exhaust leaves the tailpipe, in car space.
static func exhaust_point(kind: StringName) -> Vector3:
	if CarSpecs.is_bike(CarSpecs.get_spec(kind)):
		# The end of the pipe bike_frame runs along the right side.
		return Vector3(0.17, 0.36, 0.72)
	return exhaust_tip(_dims(kind))


## The rear doors' shut lines and handles; the front doors are separate meshes.
static func _add_shut_lines(st: SurfaceTool, d: Dictionary, style: Dictionary) -> void:
	if not style.rear_doors:
		return
	var x: float = d.hw + 0.003
	var bottom: float = d.y0 + 0.2
	var line := 0.008
	for side: float in [-1.0, 1.0]:
		for z: float in [d.door_rear + DOOR_SKIN, d.rear_door_end]:
			_box(st, _at(Vector3(side * x, (bottom + d.shoulder) / 2.0, z)), Vector3(0.006, d.shoulder - bottom, line), DARK)
			var bevel := Vector3(side * (d.hw * 0.95 + 0.004), (d.shoulder + d.belt) / 2.0, z)
			var tilt := Basis(Vector3.BACK, side * atan2(d.hw * 0.1, d.belt - d.shoulder))
			_box(st, Transform3D(tilt, bevel), Vector3(0.006, Vector2(d.hw * 0.1, d.belt - d.shoulder).length(), line), DARK)
		_box(st, _at(Vector3(side * x, bottom, (d.door_rear + d.rear_door_end) / 2.0)), Vector3(0.006, line, d.rear_door_end - d.door_rear), DARK)
		_box(st, _at(Vector3(side * (x + 0.008), d.shoulder - 0.06, d.door_rear + 0.12)), Vector3(0.016, 0.025, 0.1), DARK)


## Seats, dashboard, wheel and headlining: just enough to read through the tinted glass.
static func _add_interior(st: SurfaceTool, d: Dictionary) -> void:
	var cabin: Vector3 = d.cabin
	var shape: Dictionary = d.shape
	var belt: float = d.belt
	var front: float = d.cz - d.half_c - shape.screen + 0.1
	var back: float = d.cz + d.half_c + shape.rear_screen - 0.08
	# A floor at the window line hides the painted body top inside.
	_box(st, _at(Vector3(0, belt + 0.004, (front + back) / 2.0)), Vector3(cabin.x - 0.06, 0.006, back - front), INTERIOR)
	var wheel_z := hip_point(d, Car.LEFT).z - 0.42
	_box(st, _at(Vector3(0, belt + 0.06, (front + wheel_z - 0.08) / 2.0)), Vector3(cabin.x - 0.12, 0.11, wheel_z - 0.08 - front), DARK)
	# The steering wheel's axis leans back and up towards the driver.
	var axis := Vector3(0, 0.55, 0.835).normalized()
	var wheel_at := Transform3D(Basis(axis, Vector3.RIGHT, axis.cross(Vector3.RIGHT)), Vector3(driver_x(d), belt + 0.15, wheel_z))
	_lathe(st, wheel_at, [Vector2(-0.012, 0.18), Vector2(0.012, 0.18), Vector2(0.012, 0.155), Vector2(-0.012, 0.155), Vector2(-0.012, 0.18)], 14, DARK)
	_box(st, wheel_at, Vector3(0.02, 0.32, 0.03), DARK)
	for side: float in [-1.0, 1.0]:
		var seat := Transform3D(Basis(Vector3.RIGHT, -0.18), Vector3(side * absf(driver_x(d)), belt + 0.06, seat_z(d)))
		_box(st, seat, Vector3(0.44, 0.52, 0.1), SEAT)
		_box(st, seat.translated_local(Vector3(0, 0.34, 0)), Vector3(0.24, 0.15, 0.08), SEAT)
	var bench_z: float = d.cz + d.half_c - 0.12
	_box(st, Transform3D(Basis(Vector3.RIGHT, -0.25), Vector3(0, belt, bench_z)), Vector3(cabin.x - 0.25, 0.4, 0.12), SEAT)
	_box(st, _at(Vector3(0, belt + cabin.y - 0.025, d.cz)), Vector3(d.roof_half * 2.0 - 0.06, 0.012, cabin.z - 0.12), HEADLINER)


## The driver's seat centre across the car (on the left: the estate drives on the right).
static func driver_x(d: Dictionary) -> float:
	return -d.cabin.x * 0.22


## The front seat backs, just ahead of the B pillar so heads show in the door windows.
static func seat_z(d: Dictionary) -> float:
	return d.cz - 0.12


static func hip_point(d: Dictionary, side: int) -> Vector3:
	return Vector3(side * absf(driver_x(d)), d.belt - 0.4, seat_z(d) - 0.18)


## Where a seated driver's (or passenger's) hips go in `kind` on `side`, in car space.
static func seat_point(kind: StringName, side: int) -> Vector3:
	var spec := CarSpecs.get_spec(kind)
	if CarSpecs.is_bike(spec):
		# The pillion sits behind the rider, a little higher.
		return spec.seat + (Vector3.ZERO if side == Car.LEFT else Vector3(0, 0.05, 0.42))
	return hip_point(_dims(kind), side)


static func _build_lamps(kind: StringName) -> ArrayMesh:
	var d := _dims(kind)
	var style: Dictionary = CarSpecs.get_spec(kind).style
	var sts := _surfaces(3)
	var y := _head_y(d, style)
	var x := _head_x(d, style)
	var tail: Vector2 = style.tail
	var ty := _tail_y(d)
	for side: float in [-1.0, 1.0]:
		if style.head == &"slim":
			_box(sts[Lamp.HEAD], _at(Vector3(side * x, y, d.front - 0.02)), Vector3(0.42, 0.06, 0.02), Color.WHITE)
		elif style.head == &"round":
			_lathe(sts[Lamp.HEAD], _facing_forward(Vector3(side * x, y, d.front)), [Vector2(0.0, 0.086), Vector2(0.016, 0.07), Vector2(0.024, 0.0)], 16, Color.WHITE)
		else:
			_box(sts[Lamp.HEAD], _at(Vector3(side * x, y, d.front - 0.02)), Vector3(0.3, 0.15, 0.02), Color.WHITE)
		var tx: float = d.rw - 0.06 - tail.x / 2.0
		_box(sts[Lamp.TAIL], _at(Vector3(side * tx, ty, d.rear + 0.02)), Vector3(tail.x, tail.y, 0.02), Color.WHITE)
		_box(sts[Lamp.REVERSE], _at(Vector3(side * (tx - tail.x / 2.0 - 0.05), ty, d.rear + 0.02)), Vector3(0.07, minf(tail.y, 0.08), 0.02), Color.WHITE)
	return _commit(sts, [lens(Lamp.HEAD, Look.DARK), lens(Lamp.TAIL, Look.DARK), lens(Lamp.REVERSE, Look.DARK)])


static func _build_wheel(kind: StringName) -> ArrayMesh:
	var style: Dictionary = CarSpecs.get_spec(kind).style
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := TYRE_RADIUS
	var w := TYRE_WIDTH / 2.0
	var at := Transform3D.IDENTITY
	_lathe(st, at, [Vector2(-w, 0.0), Vector2(-w, r - 0.03), Vector2(-w + 0.02, r), Vector2(w - 0.02, r), Vector2(w, r - 0.03)], 20, RUBBER)
	var rr: float = style.rim_radius
	_lathe(st, at, [Vector2(w, r - 0.03), Vector2(w, rr)], 20, TYRE_WALL)
	var rim: Color = style.rim
	_lathe(st, at, [Vector2(w, rr), Vector2(w - 0.012, rr - 0.01), Vector2(w - 0.015, rr - 0.015), Vector2(w - 0.015, 0.09)], 20, rim)
	_lathe(st, at, [Vector2(w - 0.015, 0.09), Vector2(w + 0.004, 0.08), Vector2(w + 0.014, 0.0)], 12, style.hub)
	# Holes round the rim, so the eye catches the wheel turning.
	var holes: int = style.holes
	for i in holes:
		var a := TAU * i / holes
		var hole := Transform3D(Basis.IDENTITY, Vector3(w - 0.0145, 0.14 * rr / 0.205 * cos(a), 0.14 * rr / 0.205 * sin(a)))
		_lathe(st, hole, [Vector2(0.0, 0.026), Vector2(0.0, 0.0)], 8, DARK)
	var mesh := st.commit()
	mesh.surface_set_material(0, wheel_material())
	return mesh


static func _build_door(kind: StringName, side: int) -> ArrayMesh:
	var d := _dims(kind)
	var sts := _surfaces(2)
	var paint := sts[DoorSurface.PAINT]
	var hinge := door_hinge(kind, side)
	var bottom: float = d.y0 + 0.2
	var skin := [Vector2(d.hw, bottom), Vector2(d.hw, d.shoulder), Vector2(d.hw * 0.9, d.belt)]
	_door_slab(paint, d, skin, d.door_front, d.door_rear, side, hinge)
	if d.door_front - d.hinge_z > 0.01:
		# Above the wheel arch the door reaches forward to the windscreen pillar.
		var upper := [Vector2(d.hw, d.arch_top + 0.03), Vector2(d.hw, d.shoulder), Vector2(d.hw * 0.9, d.belt)]
		_door_slab(paint, d, upper, d.hinge_z, d.door_front, side, hinge)
	# The handle, near the rear edge under the window.
	var handle := Vector3(side * (d.hw + DOOR_SKIN + 0.01), d.shoulder - 0.06, d.door_rear - 0.14) - hinge
	_box(paint, _at(handle), Vector3(0.02, 0.025, 0.1), DARK)
	# The window, matching the hole the cabin leaves for it.
	var cabin: Vector3 = d.cabin
	var bw := cabin.x / 2.0
	var tw: float = d.roof_half
	var z0: float = d.hinge_z
	var z1: float = d.window_rear
	var top: float = d.belt + cabin.y
	var glass := [Vector3(side * bw, d.belt, z0), Vector3(side * tw, top, z0), Vector3(side * tw, top, z1), Vector3(side * bw, d.belt, z1)]
	for i in glass.size():
		glass[i] -= hinge
	_poly(sts[DoorSurface.GLASS], glass, Vector3(side * cabin.y, bw - tw, 0).normalized(), Color.WHITE)
	return _commit(sts, [null, CarBuilder.glass()])


## One stretch of door skin: the flank profile `pts` (distance out from the centre line,
## height), thickened inwards and run from z0 to z1. UVs match the body's, so liveries line up.
static func _door_slab(st: SurfaceTool, d: Dictionary, pts: Array, z0: float, z1: float, side: int, hinge: Vector3) -> void:
	var body: Vector3 = d.body
	var y0: float = d.y0
	var place := func(p: Vector2, z: float, inset: float) -> Vector3:
		return Vector3(side * (p.x + DOOR_SKIN - inset), p.y, z) - hinge
	var uv := func(p: Vector2, z: float) -> Vector2:
		return Vector2(z / body.z + 0.5, 1.0 - (p.y - y0) / body.y)
	for k in pts.size() - 1:
		var a: Vector2 = pts[k]
		var b: Vector2 = pts[k + 1]
		var along := (b - a).normalized()
		var out := Vector3(side * along.y, -along.x, 0)
		_poly(st, [place.call(a, z0, 0.0), place.call(b, z0, 0.0), place.call(b, z1, 0.0), place.call(a, z1, 0.0)], out, Color.WHITE,
			[uv.call(a, z0), uv.call(b, z0), uv.call(b, z1), uv.call(a, z1)])
		_poly(st, [place.call(a, z0, DOOR_THICKNESS), place.call(b, z0, DOOR_THICKNESS), place.call(b, z1, DOOR_THICKNESS), place.call(a, z1, DOOR_THICKNESS)], -out, INTERIOR)
		for end: Array in [[z0, Vector3.FORWARD], [z1, Vector3.BACK]]:
			_poly(st, [place.call(a, end[0], 0.0), place.call(b, end[0], 0.0), place.call(b, end[0], DOOR_THICKNESS), place.call(a, end[0], DOOR_THICKNESS)], end[1], DARK)
	for edge: Array in [[pts[0], pts[1]], [pts[pts.size() - 1], pts[pts.size() - 2]]]:
		var p: Vector2 = edge[0]
		var dir := (p - (edge[1] as Vector2)).normalized()
		var n := Vector3(side * dir.x, dir.y, 0)
		_poly(st, [place.call(p, z0, 0.0), place.call(p, z1, 0.0), place.call(p, z1, DOOR_THICKNESS), place.call(p, z0, DOOR_THICKNESS)], n, DARK)


static func _at(pos: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY, pos)


## A transform whose local +X points forward (-Z), for lathed lamps.
static func _facing_forward(pos: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI / 2.0), pos)


static func _facing_back(pos: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -PI / 2.0), pos)


## Appends the triangle `p` (three points with normals `n`) wound to face `facing`.
static func _tri(st: SurfaceTool, p: Array, n: Array, colour: Color, uv: Array, facing: Vector3) -> void:
	# Godot culls counter-clockwise faces: a front face's (b - a) x (c - a) points away from the viewer.
	var order := [0, 1, 2] if (p[1] - p[0]).cross(p[2] - p[0]).dot(facing) <= 0.0 else [0, 2, 1]
	for i: int in order:
		st.set_color(colour)
		st.set_normal(n[i])
		st.set_uv(uv[i])
		st.add_vertex(p[i])


## A flat convex polygon facing `n`, with optional per-corner UVs.
static func _poly(st: SurfaceTool, pts: Array, n: Vector3, colour: Color, uvs: Array = []) -> void:
	for k in range(1, pts.size() - 1):
		var uv := [uvs[0], uvs[k], uvs[k + 1]] if not uvs.is_empty() else [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
		_tri(st, [pts[0], pts[k], pts[k + 1]], [n, n, n], colour, uv, n)


## A box of `size` centred on `xf`'s origin and turned by its basis.
static func _box(st: SurfaceTool, xf: Transform3D, size: Vector3, colour: Color) -> void:
	var h := size / 2.0
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for s: float in [-1.0, 1.0]:
			var corners := []
			for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var p := Vector3.ZERO
				p[axis] = s * h[axis]
				p[u] = q.x * h[u]
				p[v] = q.y * h[v]
				corners.append(xf * p)
			var n := Vector3.ZERO
			n[axis] = s
			_poly(st, corners, (xf.basis * n).normalized(), colour)


## Spins `profile` (x along the axis, r out from it) round `xf`'s local X axis. Walk the
## profile so the surface faces right of the walk: out of a cylinder going +x, towards +x
## across a disc going inwards. Smooth round the axis, flat along the profile.
static func _lathe(st: SurfaceTool, xf: Transform3D, profile: Array, segments: int, colour: Color) -> void:
	var zero := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	for i in profile.size() - 1:
		var a: Vector2 = profile[i]
		var b: Vector2 = profile[i + 1]
		var step := b - a
		for j in segments:
			var pts := []
			var ns := []
			for corner: Array in [[a, j], [b, j], [b, j + 1], [a, j + 1]]:
				var pr: Vector2 = corner[0]
				var ang := TAU * float(corner[1]) / segments
				var radial := Vector3(0, cos(ang), sin(ang))
				pts.append(xf * (Vector3(pr.x, 0, 0) + radial * pr.y))
				ns.append((xf.basis * (radial * step.x - Vector3.RIGHT * step.y)).normalized())
			var face: Vector3 = ns[0] + ns[1] + ns[2] + ns[3]
			_tri(st, [pts[0], pts[1], pts[2]], [ns[0], ns[1], ns[2]], colour, zero, face)
			_tri(st, [pts[0], pts[2], pts[3]], [ns[0], ns[2], ns[3]], colour, zero, face)


## A motorbike's frame, feet at the origin, facing -Z: surface 0 painted per bike (tank, side panels,
## mudguards), surface 1 vertex-coloured (engine, forks, bars, seat, exhaust).
static func bike_frame(kind: StringName) -> ArrayMesh:
	var key := "bike:%s" % kind
	if _meshes.has(key):
		return _meshes[key]
	var spec := CarSpecs.get_spec(kind)
	var half_wb: float = spec.wheelbase / 2.0
	var hip: Vector3 = spec.seat
	var bars: float = spec.body.x
	var sts := _surfaces(2)
	var paint := sts[0]
	var parts := sts[1]
	_box(paint, _at(Vector3(0, hip.y + 0.02, hip.z - 0.45)), Vector3(0.3, 0.2, 0.46), Color.WHITE)
	_box(paint, _at(Vector3(0, hip.y - 0.16, hip.z + 0.05)), Vector3(0.3, 0.18, 0.36), Color.WHITE)
	_box(paint, _at(Vector3(0, TYRE_RADIUS * 2.0 + 0.08, -half_wb)), Vector3(0.14, 0.04, 0.5), Color.WHITE)
	_box(paint, _at(Vector3(0, TYRE_RADIUS * 2.0 + 0.1, half_wb + 0.05)), Vector3(0.14, 0.04, 0.55), Color.WHITE)
	_box(parts, _at(Vector3(0, 0.48, 0.0)), Vector3(0.3, 0.32, 0.42), PLASTIC)
	_box(parts, _at(Vector3(0, hip.y - 0.03, hip.z + 0.05)), Vector3(0.28, 0.08, 0.62), DARK)
	for x: float in [-0.08, 0.08]:
		var fork := Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3(x, 0.72, -half_wb + 0.12))
		_box(parts, fork, Vector3(0.04, 0.75, 0.04), CHROME_GREY)
	_box(parts, _at(Vector3(0, hip.y + 0.2, -half_wb + 0.28)), Vector3(bars, 0.035, 0.035), DARK)
	_box(parts, _at(Vector3(0.17, 0.36, 0.35)), Vector3(0.08, 0.08, 0.75), CHROME_GREY)
	_meshes[key] = _commit(sts, [null, matte()])
	return _meshes[key]


static func _build_bike_lamps(kind: StringName) -> ArrayMesh:
	var spec := CarSpecs.get_spec(kind)
	var half_wb: float = spec.wheelbase / 2.0
	var hip: Vector3 = spec.seat
	var sts := _surfaces(3)
	_box(sts[Lamp.HEAD], _at(Vector3(0, hip.y + 0.06, -half_wb + 0.2)), Vector3(0.16, 0.16, 0.06), Color.WHITE)
	_box(sts[Lamp.TAIL], _at(Vector3(0, hip.y - 0.06, half_wb + 0.32)), Vector3(0.12, 0.06, 0.04), Color.WHITE)
	_box(sts[Lamp.REVERSE], _at(Vector3(0, hip.y - 0.12, half_wb + 0.3)), Vector3(0.04, 0.03, 0.03), Color.WHITE)
	return _commit(sts, [lens(Lamp.HEAD, Look.DARK), lens(Lamp.TAIL, Look.DARK), lens(Lamp.REVERSE, Look.DARK)])
