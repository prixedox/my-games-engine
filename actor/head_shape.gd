class_name HeadShape
extends RefCounted
## The head as a function of its texture coordinates, shared by the mesh (BodyParts)
## and the face painter (PersonTex) so a painted eye lands in the modelled socket.
##
## u runs once round the head with the nose at 0.5, v runs crown (0) to under the jaw
## (1). Columns crowd the face and rows crowd the band from brow to chin, so the face
## gets most of the vertices and texels. Features are placed in "face metres": x to the
## head's right, y up from the head centre, measured on the unsculpted head.

const COLS := 36
const ROWS := 32
## Share of the turn spent evenly; the rest is a cubic that bunches columns at the front.
const EVEN_SHARE := 0.3
## v -> latitude knots: crown, brow, under the chin, under the jaw.
const V_KNOTS: Array[float] = [0.0, 0.2, 0.84, 1.0]
const LAT_KNOTS: Array[float] = [PI / 2.0, 0.38, -1.2, -PI / 2.0]
const RADII := Vector3(0.093, 0.118, 0.106)
const FEMALE_SCALE := Vector3(0.95, 0.96, 0.95)
## Eye centres sit this far either side of the nose, at this height.
const EYE_X := 0.033
const EYE_Y := 0.004
const MOUTH_Y := -0.067
## The corners of the mouth turn up this much: a resting face, not a frown.
const MOUTH_LIFT := 0.0016


static func azimuth(u: float) -> float:
	var t := 2.0 * u - 1.0
	return PI * (EVEN_SHARE * t + (1.0 - EVEN_SHARE) * t * t * t)


static func latitude(v: float) -> float:
	for k in V_KNOTS.size() - 1:
		if v <= V_KNOTS[k + 1]:
			return lerpf(LAT_KNOTS[k], LAT_KNOTS[k + 1], inverse_lerp(V_KNOTS[k], V_KNOTS[k + 1], v))
	return LAT_KNOTS[-1]


static func radii(female: bool) -> Vector3:
	return RADII * FEMALE_SCALE if female else RADII


## The unsculpted head at (u, v), relative to the head centre: an egg with a jaw that
## narrows, a flattened face and a fuller back.
static func base(u: float, v: float, female: bool) -> Vector3:
	return base_at(azimuth(u), latitude(v), female)


static func base_at(az: float, lat: float, female: bool) -> Vector3:
	var r := radii(female)
	var ex := cos(lat) * sin(az)
	var ey := sin(lat)
	var ez := -cos(lat) * cos(az)
	if lat < 0.0:
		ex *= lerpf(1.0, 0.8 if female else 0.86, pow(-lat / (PI / 2.0), 1.7))
		# A man's jaw squares off at its angle, below the ears.
		if not female:
			ex *= 1.0 + 0.07 * exp(-pow((lat + 0.8) / 0.28, 2.0)) * smoothstep(0.2, 0.7, absf(sin(az)))
	if ez < 0.0:
		ez = -pow(-ez, 0.8)
	elif lat > -0.3:
		ez *= 1.05
	return Vector3(ex * r.x, ey * r.y, ez * r.z)


## How much of the face's relief applies at `p` (a `base` point): none at the sides.
static func frontness(p: Vector3, female: bool) -> float:
	return smoothstep(0.25, 0.75, -p.z / radii(female).z)


## Sculpted surface point at (u, v), relative to the head centre.
static func point(u: float, v: float, female: bool) -> Vector3:
	var p := base(u, v, female)
	var r := radii(female)
	var n := (p / (r * r)).normalized()
	return p + n * relief(p.x, p.y, frontness(p, female), female)


## The sculpted surface point in front of face metres (x, y), relative to the head centre.
static func surface_at(x: float, y: float, female: bool) -> Vector3:
	var r := radii(female)
	var lat := asin(clampf(y / r.y, -1.0, 1.0))
	var v := V_KNOTS[-1]
	for k in V_KNOTS.size() - 1:
		if lat >= LAT_KNOTS[k + 1]:
			v = lerpf(V_KNOTS[k], V_KNOTS[k + 1], inverse_lerp(LAT_KNOTS[k], LAT_KNOTS[k + 1], lat))
			break
	# x grows with u across the face; halve the interval until it pins the column.
	var lo := 0.25
	var hi := 0.75
	for i in 30:
		var mid := (lo + hi) / 2.0
		if base(mid, v, female).x < x:
			lo = mid
		else:
			hi = mid
	return point((lo + hi) / 2.0, v, female)


## Outward displacement of the face in metres at face metres (x, y).
static func relief(x: float, y: float, front: float, female: bool) -> float:
	if front <= 0.0:
		return 0.0
	var ax := absf(x)
	var soft := 0.7 if female else 1.0
	var d := 0.0
	# Brow ridge over both eyes, a hollow socket under it.
	d += 0.006 * soft * _g(y - 0.026, 0.009) * (1.0 - smoothstep(0.04, 0.066, ax))
	d -= 0.009 * _g(ax - EYE_X, 0.015) * _g(y - EYE_Y, 0.011)
	# Nose: a narrow bridge rising to the tip, undercut to the lip, with flared wings.
	var rise := smoothstep(0.022, -0.03, y)
	var under := smoothstep(-0.05, -0.034, y)
	var width := lerpf(0.006, 0.011, rise)
	var bridge := 1.0 - smoothstep(0.02, 0.035, y)
	d += (0.004 + (0.019 if not female else 0.016) * rise) * under * bridge * _g(x, width)
	d += 0.005 * _g(ax - 0.014, 0.006) * _g(y + 0.04, 0.007)
	# Cheekbones, lips and chin.
	d += 0.005 * _g(ax - 0.047, 0.018) * _g(y + 0.012, 0.018)
	var my := mouth_y(x)
	d += 0.004 * _g(x, 0.022) * _g(y - (my + 0.006), 0.005)
	d += 0.0045 * _g(x, 0.02) * _g(y - (my - 0.007), 0.005)
	d -= 0.0015 * _g(x, 0.024) * _g(y - my, 0.0018)
	d += 0.007 * soft * _g(x, 0.02) * _g(y + 0.098, 0.012)
	return d * front


## Height of the line between the lips at face metre x.
static func mouth_y(x: float) -> float:
	return MOUTH_Y + MOUTH_LIFT * (x / 0.022) * (x / 0.022)


static func _g(x: float, width: float) -> float:
	return exp(-(x * x) / (width * width))
