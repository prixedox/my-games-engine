class_name SkinBuilder
extends RefCounted
## Builds indexed, skinned surfaces from grids of points: a grid shares each vertex
## between its four quads, smooths its normals across the whole grid (seam included),
## and the finished mesh carries automatic distance LODs.
##
## A grid's rows run top to bottom and its columns run round to the right as seen from
## outside (for a loft: front, then +X, back, -X), so its quads face outwards.

var _tools: Array[SurfaceTool] = []
var _counts := PackedInt32Array()


func _init(surfaces: int) -> void:
	for i in surfaces:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools.append(st)
		_counts.append(0)


## Adds a grid of `rows` (each a PackedVector3Array of equal size) to `surface`.
## `wrap` closes the columns into a ring. `uv`, `weights` and `color` are called per
## vertex as (row, column, point) and return a Vector2, a {bone: weight} Dictionary
## (up to four bones) and a Color.
func grid(surface: int, rows: Array[PackedVector3Array], wrap: bool, uv: Callable, weights: Callable, color: Callable) -> void:
	var st := _tools[surface]
	var base := _counts[surface]
	var n_rows := rows.size()
	var n_cols := rows[0].size()
	# A wrapped grid repeats its first column at the end so the texture can run 0..1.
	var out_cols := n_cols + 1 if wrap else n_cols
	for r in n_rows:
		for c in out_cols:
			var col := c % n_cols
			var p := rows[r][col]
			st.set_normal(_normal(rows, r, col, wrap))
			st.set_uv(uv.call(r, c, p))
			st.set_color(color.call(r, col, p))
			_set_weights(st, weights.call(r, col, p))
			st.add_vertex(p)
	for r in n_rows - 1:
		for c in out_cols - 1:
			var a := base + r * out_cols + c
			var b := a + 1
			var d := a + out_cols
			var e := d + 1
			for i: int in [a, e, b, a, d, e]:
				st.add_index(i)
	_counts[surface] = base + n_rows * out_cols


## Commits every surface into one mesh with LODs for the distance.
func finish() -> ArrayMesh:
	var im := ImporterMesh.new()
	for st in _tools:
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays())
	im.generate_lods(25.0, 60.0, [])
	var mesh := im.get_mesh()
	for i in mesh.get_surface_count():
		# Every person overrides these; a surface without any material makes the renderer complain.
		mesh.surface_set_material(i, MeshKit.flat(Color.WHITE))
	return mesh


## Points of a loft: each ring is [y, rx, front, back, squareness, z, x] at height y,
## `rx` to either side, reaching `front` forward (-Z) and `back` backward of its
## centre, which sits at (`x`, `z`). Squareness 2 is an ellipse; higher is boxier.
## `xf` places the loft; `bulge` (column, ring) -> metres pushes points outward, for
## creases and ridges.
static func loft(rings: Array, cols: int, xf: Transform3D, bulge := Callable()) -> Array[PackedVector3Array]:
	var rows: Array[PackedVector3Array] = []
	for ring: Array in rings:
		var row := PackedVector3Array()
		row.resize(cols)
		var square: float = ring[4] if ring.size() > 4 else 2.0
		var z0: float = ring[5] if ring.size() > 5 else 0.0
		var x0: float = ring[6] if ring.size() > 6 else 0.0
		for c in cols:
			var az := TAU * c / cols
			var s := sin(az)
			var k := cos(az)
			var e := 2.0 / square
			var x: float = ring[1] * signf(s) * pow(absf(s), e)
			var depth: float = ring[2] if k > 0.0 else ring[3]
			var z: float = -depth * signf(k) * pow(absf(k), e)
			if bulge.is_valid():
				var push: float = bulge.call(c, ring)
				x += push * s
				z -= push * k
			row[c] = xf * Vector3(x + x0, ring[0], z + z0)
		rows.append(row)
	return rows


## Per-ring helpers for `grid`: weights and colours listed beside each ring.
static func ring_weights(list: Array) -> Callable:
	return func(r: int, _c: int, _p: Vector3) -> Dictionary: return list[r]


static func ring_colors(list: Array) -> Callable:
	return func(r: int, _c: int, _p: Vector3) -> Color: return list[r]


static func flat_color(color: Color) -> Callable:
	return func(_r: int, _c: int, _p: Vector3) -> Color: return color


static func one_bone(bone: int) -> Callable:
	var w := {bone: 1.0}
	return func(_r: int, _c: int, _p: Vector3) -> Dictionary: return w


## Texture wraps once around a loft; v follows height so cloth patterns stay upright.
static func loft_uv(cols: int, u_shift: float) -> Callable:
	return func(_r: int, c: int, p: Vector3) -> Vector2: return Vector2(float(c) / cols + u_shift, -p.y)


static func _normal(rows: Array[PackedVector3Array], r: int, c: int, wrap: bool) -> Vector3:
	var n_rows := rows.size()
	var n_cols := rows[0].size()
	var left := c - 1
	var right := c + 1
	if wrap:
		left = posmod(left, n_cols)
		right = posmod(right, n_cols)
	else:
		left = maxi(left, 0)
		right = mini(right, n_cols - 1)
	var across := rows[r][right] - rows[r][left]
	var up := rows[maxi(r - 1, 0)][c]
	var down := rows[mini(r + 1, n_rows - 1)][c]
	var n := across.cross(down - up)
	if n.length_squared() < 1e-12:
		# A ring shrunk to a point: borrow the next ring's normal.
		var near := r + 1 if r + 1 < n_rows else r - 1
		var a2 := rows[near][right] - rows[near][left]
		n = a2.cross(rows[mini(near + 1, n_rows - 1)][c] - rows[maxi(near - 1, 0)][c])
	return n.normalized()


static func _set_weights(st: SurfaceTool, weights: Dictionary) -> void:
	var bones := PackedInt32Array([0, 0, 0, 0])
	var w := PackedFloat32Array([0, 0, 0, 0])
	var i := 0
	for bone: int in weights:
		bones[i] = bone
		w[i] = weights[bone]
		i += 1
	st.set_bones(bones)
	st.set_weights(w)
