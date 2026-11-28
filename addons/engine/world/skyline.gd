class_name Skyline
extends RefCounted
## Far stand-ins for the old town and the industrial zone, always loaded like the panel
## blocks' impostors: every house row as one plain box under its roof and every works
## building as a box, merged per CHUNK square and district, plus the stacks. They fade in
## where the streamed buildings fade out, so the city keeps its outline from Družba.

## Where the stand-ins take over; detail buildings fade out here too.
const FROM := BuildingBuilder.DETAIL_RANGE
## Stand-ins are merged per square this wide, so each mesh's visibility range is measured near its
## own buildings: one mesh for the whole city would stay drawn right beside the player.
const CHUNK := 128.0
## How far a stand-in sits inside the walls of the building it stands in for.
const SINK := 0.15


static func build(layout: EstateLayout) -> Node3D:
	var root := Node3D.new()
	root.name = "Skyline"
	## "Town" or "Works" -> chunk -> the MeshParts tools gathering its stand-ins.
	var parts: Dictionary = {"Town": {}, "Works": {}}
	for b: Dictionary in layout.buildings:
		var r: Rect2 = b.rect
		var chunk := Vector2i((r.get_center() / CHUNK).floor())
		var group := "Works" if b.kind in IndustryBuilder.KINDS else "Town"
		var tools: Dictionary = parts[group].get(chunk, {})
		parts[group][chunk] = tools
		if b.kind == &"town_row":
			_row(tools, b)
		elif b.kind in IndustryBuilder.KINDS:
			_works(tools, b)
		elif b.kind in ModernBuilder.KINDS:
			_modern(tools, b)
	for group: String in parts:
		for chunk: Vector2i in parts[group]:
			var tools: Dictionary = parts[group][chunk]
			if tools.is_empty():
				continue
			var mi := MeshInstance3D.new()
			mi.name = "%s_%d_%d" % [group, chunk.x, chunk.y]
			mi.mesh = TownBuilder.commit(tools)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			MeshKit.show_beyond(mi, FROM)
			root.add_child(mi)
	for p: Dictionary in layout.props:
		if p.kind == &"stack":
			var cyl := CylinderMesh.new()
			cyl.height = PropBuilder.STACK_HEIGHT
			cyl.bottom_radius = 2.4
			cyl.top_radius = 1.5
			cyl.radial_segments = 8
			cyl.rings = 1
			cyl.material = MeshKit.flat(Color("9a958c"))
			var mi := MeshInstance3D.new()
			mi.name = "Stack"
			mi.mesh = cyl
			mi.position = Vector3(p.pos.x, PropBuilder.STACK_HEIGHT / 2.0, p.pos.y)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			MeshKit.show_beyond(mi, PropBuilder.LARGE_PROP_RANGE)
			root.add_child(mi)
	return root


## A row as a box of its average height with lit-window facades all round, under a ridge.
static func _row(tools: Dictionary, spec: Dictionary) -> void:
	var r: Rect2 = spec.rect
	var height := 0.0
	var paint := Color.BLACK
	for h: Dictionary in spec.houses:
		height += TownBuilder.wall_height(h) / spec.houses.size()
		paint += TownBuilder.PAINTS[h.paint % TownBuilder.PAINTS.size()] / spec.houses.size()
	var facade := TownBuilder.tool_for(tools, TownBuilder.facade_material(2))
	var c := Vector3(r.get_center().x, 0, r.get_center().y)
	var hx := r.size.x / 2.0
	var hz := r.size.y / 2.0
	for w: Array in [[Vector3(0, 0, hz), Vector3.RIGHT, r.size.x], [Vector3(0, 0, -hz), Vector3.LEFT, r.size.x], [Vector3(hx, 0, 0), Vector3.FORWARD, r.size.y], [Vector3(-hx, 0, 0), Vector3.BACK, r.size.y]]:
		var centre: Vector3 = c + w[0]
		var right: Vector3 = w[1] * (w[2] / 2.0)
		var u: float = w[2] / TownBuilder.BAY / 2.0
		var v := height / TownBuilder.FLOOR / 2.0
		var lit := [Vector2(0, 0), Vector2(u * 2.0, 0), Vector2(u * 2.0, v * 2.0), Vector2(0, v * 2.0)].map(func(q: Vector2) -> Vector2: return q / TexGen.LIT_CELLS)
		TownBuilder.quad(facade, [centre - right + Vector3.UP * height, centre + right + Vector3.UP * height, centre + right, centre - right], right.cross(Vector3.UP).normalized(),
			[Vector2(0, 0), Vector2(u, 0), Vector2(u, v), Vector2(0, v)], paint, lit)
	var roof := TownBuilder.tool_for(tools, TownBuilder.material(&"roof"))
	var along_x := r.size.x >= r.size.y
	var depth := r.size.y if along_x else r.size.x
	var rise := depth * TownBuilder.ROOF_PITCH
	var a := c + Vector3(-hx, 0, 0) if along_x else c + Vector3(0, 0, -hz)
	var b := c + Vector3(hx, 0, 0) if along_x else c + Vector3(0, 0, hz)
	var across := Vector3(0, 0, hz) if along_x else Vector3(hx, 0, 0)
	for s: float in [1.0, -1.0]:
		var ridge_a := a + Vector3.UP * (height + rise)
		var ridge_b := b + Vector3.UP * (height + rise)
		var eave_a := a + across * s + Vector3.UP * height
		var eave_b := b + across * s + Vector3.UP * height
		var n := (across * s).normalized() + Vector3.UP
		# Wound so the slope faces out: top edge left to right as seen from outside.
		var corners := [ridge_a, ridge_b, eave_b, eave_a]
		if (ridge_b - ridge_a).cross(ridge_a - eave_a).dot(n) < 0.0:
			corners = [ridge_b, ridge_a, eave_a, eave_b]
		TownBuilder.quad(roof, corners, n.normalized(), [Vector2.ZERO, Vector2(4, 0), Vector2(4, 2), Vector2(0, 2)], Color.WHITE)


## A works building as a sheeted box of its height.
static func _works(tools: Dictionary, spec: Dictionary) -> void:
	var r: Rect2 = spec.rect
	var tint: Color = IndustryBuilder.SHEETING[posmod(spec.seed, IndustryBuilder.SHEETING.size())]
	var st := TownBuilder.tool_for(tools, IndustryBuilder.material(&"sheet"))
	TownBuilder.cbox(st, Vector3(r.size.x, spec.height, r.size.y), Vector3(r.get_center().x, 0, r.get_center().y), tint)


## A modern building as a box of its height: a block or tower lit-window facades all round under a flat roof,
## the small businesses plain in their paint.
static func _modern(tools: Dictionary, spec: Dictionary) -> void:
	var r: Rect2 = spec.rect
	var height := ModernBuilder.height_of(spec)
	var c := Vector3(r.get_center().x, 0, r.get_center().y)
	if spec.kind in [&"house", &"semi_house"]:
		# The house alone, behind its garden, to the eaves; a hair inside its walls so the two never
		# flicker against each other while one fades into the other.
		var house: Rect2 = ModernBuilder.solid_rects(spec)[0].grow(-SINK)
		TownBuilder.cbox(TownBuilder.tool_for(tools, TownBuilder.material(&"trim")), Vector3(house.size.x, ModernBuilder.HOUSE_EAVES, house.size.y), Vector3(house.get_center().x, 0, house.get_center().y), ModernBuilder.paint_of(spec.seed))
		return
	if not spec.kind in [&"modern_block", &"office_tower"]:
		TownBuilder.cbox(TownBuilder.tool_for(tools, TownBuilder.material(&"trim")), Vector3(r.size.x, height, r.size.y), c, ModernBuilder.paint_of(spec.seed))
		return
	var facade := ModernBuilder.tool_for(tools, &"facade")
	var paint := ModernBuilder.tower_paint(spec.seed) if spec.kind == &"office_tower" else ModernBuilder.paint_of(spec.seed)
	var hx := r.size.x / 2.0
	var hz := r.size.y / 2.0
	for w: Array in [[Vector3(0, 0, hz), Vector3.RIGHT, r.size.x], [Vector3(0, 0, -hz), Vector3.LEFT, r.size.x], [Vector3(hx, 0, 0), Vector3.FORWARD, r.size.y], [Vector3(-hx, 0, 0), Vector3.BACK, r.size.y]]:
		var centre: Vector3 = c + w[0]
		var right: Vector3 = w[1] * (w[2] / 2.0)
		var u: float = w[2] / ModernBuilder.BAY / 2.0
		var v := height / ModernBuilder.FLOOR / 2.0
		var lit := [Vector2(0, 0), Vector2(u * 2.0, 0), Vector2(u * 2.0, v * 2.0), Vector2(0, v * 2.0)].map(func(q: Vector2) -> Vector2: return q / TexGen.LIT_CELLS)
		TownBuilder.quad(facade, [centre - right + Vector3.UP * height, centre + right + Vector3.UP * height, centre + right, centre - right], right.cross(Vector3.UP).normalized(),
			[Vector2(0, 0), Vector2(u, 0), Vector2(u, v), Vector2(0, v)], paint, lit)
	var roof := ModernBuilder.tool_for(tools, &"roof")
	TownBuilder.quad(roof, [c + Vector3(-hx, height, -hz), c + Vector3(hx, height, -hz), c + Vector3(hx, height, hz), c + Vector3(-hx, height, hz)], Vector3.UP,
		[Vector2.ZERO, Vector2(4, 0), Vector2(4, 4), Vector2(0, 4)], Color.WHITE)
