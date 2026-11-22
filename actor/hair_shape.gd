class_name HairShape
extends RefCounted
## Hair as a shell over the skull, standing off it by the style's thickness and cut
## along a hairline; longer styles then fall straight down, flaring a little, and end
## in a lip that turns back toward the head so the cut edge shows some thickness.

const COLS := 28
const SKULL_ROWS := 10
const DROP_ROWS := 6

## Per style: hairline latitude at the forehead, the temples and the nape; thickness;
## curl (bumps); how far below the head centre the hair falls at the sides and the back
## (0: it does not fall); and whether the top of the head is bare (a balding horseshoe).
const STYLES := {
	&"short": {front = 0.8, side = 0.2, back = -0.5, thick = 0.011, curl = 0.0, fall_side = 0.0, fall_back = 0.0, bald = false},
	&"mullet": {front = 0.76, side = 0.18, back = -0.55, thick = 0.013, curl = 0.0, fall_side = 0.0, fall_back = 0.15, bald = false},
	&"perm": {front = 0.7, side = -0.15, back = -0.5, thick = 0.03, curl = 0.012, fall_side = 0.06, fall_back = 0.13, bald = false},
	&"bald": {front = 0.2, side = 0.1, back = -0.45, thick = 0.009, curl = 0.0, fall_side = 0.0, fall_back = 0.0, bald = true},
	&"bob": {front = 0.5, side = -0.3, back = -0.5, thick = 0.02, curl = 0.0, fall_side = 0.1, fall_back = 0.11, bald = false},
	&"long": {front = 0.74, side = -0.05, back = -0.35, thick = 0.016, curl = 0.0, fall_side = 0.3, fall_back = 0.34, bald = false},
}


static func add(b: SkinBuilder, style: StringName, female: bool) -> void:
	if not STYLES.has(style):
		push_error("HairShape.add: no hair style '%s', expected one of %s" % [style, STYLES.keys()])
		return
	var st: Dictionary = STYLES[style]
	var r := HeadShape.radii(female)
	var centre := BodyParts.HEAD_CENTRE + Vector3(0, 0.004, 0.004)
	var rows: Array[PackedVector3Array] = []
	var fall_rows := DROP_ROWS if st.fall_side > 0.0 or st.fall_back > 0.0 else 0
	for i in SKULL_ROWS + fall_rows + 1:
		var row := PackedVector3Array()
		row.resize(COLS)
		rows.append(row)
	for c in COLS:
		var az := TAU * c / COLS
		var back := (1.0 - cos(az)) / 2.0
		var cut: float = lerpf(st.front, st.side, smoothstep(0.0, 0.5, back)) + (st.back - st.side) * smoothstep(0.5, 1.0, back)
		# Ends in uneven tufts rather than a ruler-straight line.
		cut += 0.03 * sin(az * 11.0) * sin(az * 3.0 + 1.0)
		var top := PI / 2.0
		var thick: float = st.thick
		if st.bald:
			# A fringe round the back and sides only, sinking into the scalp at the front.
			top = 0.42
			thick = st.thick * smoothstep(0.25, 0.45, back) - 0.003
		var end := Vector3.ZERO
		for k in SKULL_ROWS:
			var t := float(k) / (SKULL_ROWS - 1)
			var lat := lerpf(top, cut, t)
			var p := HeadShape.base_at(az, lat, female)
			var n := (p / (r * r)).normalized()
			var bump: float = st.curl * sin(az * 9.0 + lat * 3.0) * sin(lat * 11.0 + az * 2.0)
			# Thinner toward a hairline over the face, so it does not end in a ledge.
			var taper := lerpf(1.0, 0.45, smoothstep(0.6, 1.0, t) * (1.0 - smoothstep(0.2, 0.5, back)))
			end = centre + p + n * (thick * taper + bump)
			rows[k][c] = end
		# Hair falls only beside and behind the face, blending in from the temples.
		var reach := smoothstep(0.12, 0.3, back) if st.fall_side > 0.0 else smoothstep(0.75, 0.95, back)
		var bottom := lerpf(end.y, minf(end.y, centre.y - lerpf(st.fall_side, st.fall_back, smoothstep(0.3, 0.9, back))), reach)
		for k in fall_rows:
			var t := float(k + 1) / fall_rows
			var y := lerpf(end.y, bottom, t)
			var flare := 1.0 + (0.12 if st.fall_side > 0.0 else 0.03) * t * smoothstep(0.0, 0.05, end.y - bottom)
			var off := (end - centre) * Vector3(flare, 0, flare)
			rows[SKULL_ROWS + k][c] = Vector3(centre.x + off.x, y, centre.z + off.z)
		var last := rows[SKULL_ROWS + fall_rows - 1][c]
		# The lip: back in toward the head by the hair's thickness.
		rows[SKULL_ROWS + fall_rows][c] = last + (Vector3(centre.x, last.y, centre.z) - last).normalized() * maxf(thick, 0.006) + Vector3(0, 0.004, 0)
	var weights := func(_r: int, _c: int, p: Vector3) -> Dictionary:
		var low := smoothstep(1.56, 1.4, p.y)
		if low <= 0.0:
			return {BodyParts.Bone.HEAD: 1.0}
		return {BodyParts.Bone.HEAD: 1.0 - low, BodyParts.Bone.NECK: low * 0.5, BodyParts.Bone.CHEST: low * 0.5}
	var uv := func(row: int, c: int, _p: Vector3) -> Vector2: return Vector2(7.0 * c / COLS, row * 0.2)
	# Darker deep in the hair and at the ends, where less light gets in.
	var color := func(row: int, _c: int, _p: Vector3) -> Color:
		var edge := float(row) / (rows.size() - 1)
		var v := lerpf(1.0, 0.7, smoothstep(0.75, 1.0, edge))
		return Color(v, v, v)
	b.grid(0, rows, true, uv, weights, color)
