class_name PersonTex
extends RefCounted
## Textures for people: faces painted onto HeadShape's layout (eyes in the modelled
## sockets, lips on the modelled mouth), hair strands, and normal maps for cloth.
## Each is made once per look and shared.

const SIZE := 256
## Skin tones from pale to deeply tanned.
const SKINS: Array[Color] = [
	Color("e8c4a8"), Color("dfb391"), Color("d4a383"), Color("c48f6c"), Color("b07a58"), Color("8f5f44"),
]
const IRISES: Array[Color] = [Color("5a7898"), Color("6f7f86"), Color("6b6a3e"), Color("6a4a2c"), Color("3e2a1c")]
const LIPSTICK := Color("9a2232")

static var _faces: Dictionary = {}
static var _tables: Dictionary = {}
static var _speckle: Image
static var _hair: ImageTexture
static var _hair_normal: ImageTexture
static var _normals: Dictionary = {}


## A face. `age` is 0 (young) to 2 (old); `beard` 0 shaven, 1 stubble, 2 a short beard.
static func face(tone: int, female: bool, age: int, beard: int, hair: Color, iris: int, lipstick: bool) -> ImageTexture:
	var key := "%d:%s:%d:%d:%s:%d:%s" % [tone, female, age, beard, hair.to_html(), iris, lipstick]
	if _faces.has(key):
		return _faces[key]
	var img := face_image(tone, female, age, beard, hair, iris, lipstick)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_faces[key] = tex
	return tex


## The face as an image: skin, then shared layers (shading, eyes, brows, lips, beard,
## lines) cached per the few traits each depends on, so a new face is mostly blends.
static func face_image(tone: int, female: bool, age: int, beard: int, hair: Color, iris: int, lipstick: bool) -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(SKINS[tone])
	img.blend_rect(_speckle_image(), Rect2i(0, 0, SIZE, SIZE), Vector2i.ZERO)
	_blend(img, _layer("shade:%s" % female, func() -> Dictionary: return _shade(female)))
	if age > 0:
		_blend(img, _layer("lines:%s:%d" % [female, age], func() -> Dictionary: return _wrinkles(female, age)))
	if beard > 0:
		_tint(img, _layer("beard:%d" % beard, func() -> Dictionary: return _beard(beard)), hair.darkened(0.35))
	_tint(img, _layer("brows:%s" % female, func() -> Dictionary: return _brows(female)), hair.darkened(0.25))
	_blend(img, _layer("eyes:%s:%d:%d" % [female, iris, age], func() -> Dictionary: return _eyes(female, IRISES[iris], age)))
	_blend(img, _layer("lips:%s:%d:%s" % [female, tone, lipstick], func() -> Dictionary: return _lips(female, SKINS[tone], lipstick)))
	return img


## Strands running down the hair shell, grey so the material's colour tints them.
static func hair() -> ImageTexture:
	if _hair == null:
		var img := _strands()
		var bump := img.duplicate() as Image
		bump.bump_map_to_normal_map(1.2)
		bump.generate_mipmaps()
		img.generate_mipmaps()
		_hair = ImageTexture.create_from_image(img)
		_hair_normal = ImageTexture.create_from_image(bump)
	return _hair


static func hair_normal() -> ImageTexture:
	hair()
	return _hair_normal


## A normal map from a cloth texture's own weave and speckle.
static func cloth_normal(kind: StringName, seed: int, strength: float) -> ImageTexture:
	var key := "%s:%d" % [kind, seed]
	if not _normals.has(key):
		var img := TexGen.make(kind, seed)
		img.convert(Image.FORMAT_RGBA8)
		img.bump_map_to_normal_map(strength)
		img.generate_mipmaps()
		_normals[key] = ImageTexture.create_from_image(img)
	return _normals[key]


static var _layers: Dictionary = {}


static func _layer(key: String, make: Callable) -> Dictionary:
	if not _layers.has(key):
		_layers[key] = make.call()
	return _layers[key]


static func _blend(img: Image, layer: Dictionary) -> void:
	var src: Image = layer.img
	img.blend_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), layer.at)


## Blends `colour` through the layer's alpha.
static func _tint(img: Image, layer: Dictionary, colour: Color) -> void:
	var mask: Image = layer.img
	var solid := Image.create(mask.get_width(), mask.get_height(), false, Image.FORMAT_RGBA8)
	solid.fill(colour)
	img.blend_rect_mask(solid, mask, Rect2i(Vector2i.ZERO, mask.get_size()), layer.at)


## Face metres for the front texels: x per (row, column - SIZE / 4), y per row.
static func _table(female: bool) -> Dictionary:
	if _tables.has(female):
		return _tables[female]
	var cols := SIZE / 2
	var xs := PackedFloat32Array()
	xs.resize(SIZE * cols)
	var ys := PackedFloat32Array()
	ys.resize(SIZE)
	for row in SIZE:
		var lat := HeadShape.latitude((row + 0.5) / SIZE)
		for k in cols:
			var p := HeadShape.base_at(HeadShape.azimuth((k + SIZE / 4 + 0.5) / SIZE), lat, female)
			xs[row * cols + k] = p.x
			ys[row] = p.y
	_tables[female] = {x = xs, y = ys}
	return _tables[female]


## A layer: `paint(x, y)` -> Color (alpha = coverage) for each front texel whose face
## metres fall inside `box`, in an image just big enough, and where it goes.
static func _paint(female: bool, box: Rect2, paint: Callable) -> Dictionary:
	var t := _table(female)
	var xs: PackedFloat32Array = t.x
	var ys: PackedFloat32Array = t.y
	var cols := SIZE / 2
	var lo := Vector2i(SIZE, SIZE)
	var hi := Vector2i(-1, -1)
	for row in SIZE:
		if ys[row] > box.end.y or ys[row] < box.position.y:
			continue
		for k in cols:
			var x := xs[row * cols + k]
			if x >= box.position.x and x <= box.end.x:
				lo = Vector2i(mini(lo.x, k), mini(lo.y, row))
				hi = Vector2i(maxi(hi.x, k), maxi(hi.y, row))
	var img := Image.create(maxi(hi.x - lo.x + 1, 1), maxi(hi.y - lo.y + 1, 1), false, Image.FORMAT_RGBA8)
	for row in range(lo.y, hi.y + 1):
		for k in range(lo.x, hi.x + 1):
			var c: Color = paint.call(xs[row * cols + k], ys[row])
			if c.a > 0.0:
				img.set_pixel(k - lo.x, row - lo.y, c)
	return {img = img, at = Vector2i(lo.x + SIZE / 4, lo.y)}


## Shadows in the eye sockets, beside and under the nose, under the lip and jaw, and
## warmth in the cheeks; black so it darkens any skin tone alike.
static func _shade(female: bool) -> Dictionary:
	var warm := Color("c0605a")
	return _paint(female, Rect2(-0.09, -0.13, 0.18, 0.2), func(x: float, y: float) -> Color:
		var ax := absf(x)
		var a := 0.3 * _g(ax - HeadShape.EYE_X, 0.016) * _g(y - HeadShape.EYE_Y, 0.012)
		a += 0.22 * _g(ax - 0.013, 0.004) * _g(y + 0.015, 0.018)
		a += 0.3 * _g(x, 0.012) * _g(y + 0.051, 0.003)
		a += 0.3 * _g(x, 0.016) * _g(y - (HeadShape.MOUTH_Y - 0.016), 0.004)
		a += 0.35 * smoothstep(-0.105, -0.125, y)
		var blush := (0.2 if female else 0.12) * _g(ax - 0.046, 0.018) * _g(y + 0.025, 0.016)
		if blush > a * 0.45:
			return Color(warm, blush)
		return Color(0, 0, 0, minf(a, 0.6) * 0.7))


static func _eyes(female: bool, iris: Color, age: int) -> Dictionary:
	var white := Color("ece6dc")
	var lid := Color("3a2620")
	var cy := HeadShape.EYE_Y
	return _paint(female, Rect2(-HeadShape.EYE_X - 0.018, cy - 0.012, 2.0 * HeadShape.EYE_X + 0.036, 0.026), func(x: float, y: float) -> Color:
		var side := signf(x)
		var dx := x - side * HeadShape.EYE_X
		# The inner corner, toward the nose, sits a little lower.
		var dy := y - cy + 0.0012 * (dx * side) / 0.0125
		var a := 0.0138
		var k := 1.0 - (dx / a) * (dx / a)
		if k <= 0.0:
			return Color(0, 0, 0, 0)
		var top := 0.006 * pow(k, 0.75)
		var bottom := -0.0036 * pow(k, 0.9)
		var crease := 0.0052 * pow(k, 0.6) + (0.0035 if age < 2 else 0.0025)
		if dy > top + 0.0011:
			# Lid crease above the eye, and eye shadow for women.
			var shadow := 0.35 * _g(dy - crease, 0.0012)
			if female:
				shadow = maxf(shadow, 0.25 * smoothstep(crease + 0.004, crease - 0.002, dy))
			return Color(lid, shadow)
		if dy > top - 0.0004:
			return Color(lid, 0.95)
		if dy < bottom:
			return Color(lid, 0.25 * _g(dy - bottom, 0.0009))
		var r := Vector2(dx, dy + 0.0008).length()
		if r < 0.0024:
			return Color("100c0a")
		if r < 0.0058:
			return iris.darkened(0.15 + 0.35 * smoothstep(0.0039, 0.0058, r))
		var corner := smoothstep(0.6, 1.0, absf(dx) / a)
		return white.darkened(0.12 * corner + 0.15 * smoothstep(top - 0.0025, top, dy)))


## Coverage only; `_tint` gives brows the colour of the hair.
static func _brows(female: bool) -> Dictionary:
	var arch := 0.006 if female else 0.0035
	var thick := 0.0032 if female else 0.0048
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	return _paint(female, Rect2(-0.06, HeadShape.EYE_Y + 0.008, 0.12, 0.024), func(x: float, y: float) -> Color:
		var s := (absf(x) - 0.013) / 0.043
		if s < 0.0 or s > 1.0:
			return Color(0, 0, 0, 0)
		var mid := HeadShape.EYE_Y + 0.0155 + arch * sin(PI * minf(s * 1.25, 1.0)) + 0.001 * s
		var half := thick * lerpf(1.0, 0.45, s) * 0.5
		var a := smoothstep(half + 0.0012, half - 0.0004, absf(y - mid))
		return Color(1, 1, 1, a * rng.randf_range(0.6, 0.95)))


static func _lips(female: bool, skin: Color, lipstick: bool) -> Dictionary:
	# Far enough from the skin to read as lips at a distance, on any tone.
	var natural := skin.lerp(Color("b05a58"), 0.55)
	var upper := LIPSTICK if lipstick else natural.darkened(0.08)
	var lower := LIPSTICK.lightened(0.1) if lipstick else natural
	var half := 0.023 if female else 0.024
	var full := 1.25 if female else 1.0
	var m := HeadShape.MOUTH_Y
	return _paint(female, Rect2(-0.03, m - 0.016, 0.06, 0.028), func(x: float, y: float) -> Color:
		var k := 1.0 - (x / half) * (x / half)
		if k <= 0.0:
			return Color(0, 0, 0, 0)
		var dy := y - HeadShape.mouth_y(x)
		# Cupid's bow: the upper lip dips at the middle and peaks either side.
		var top := (0.0062 * full) * pow(k, 0.6) * (1.0 - 0.25 * _g(x, 0.003)) + 0.0006 * _g(absf(x) - 0.006, 0.003)
		var bottom := -(0.008 * full) * pow(k, 0.5)
		if absf(dy) < 0.0005 * pow(k, 0.3):
			return Color("5a2c26", 0.75)
		if dy > 0.0 and dy < top:
			return Color(upper, 0.85 * smoothstep(top, top - 0.0012, dy))
		if dy < 0.0 and dy > bottom:
			var shine := 0.15 * _g(dy - bottom * 0.45, 0.0015) * _g(x, 0.008)
			return Color(lower.lightened(shine), 0.85 * smoothstep(bottom, bottom + 0.0015, dy))
		return Color(0, 0, 0, 0))


## Coverage only: stubble (1) or a short beard (2) round the jaw and upper lip.
static func _beard(beard: int) -> Dictionary:
	var density := 0.35 if beard == 1 else 0.8
	var rng := RandomNumberGenerator.new()
	rng.seed = beard
	var m := HeadShape.MOUTH_Y
	return _paint(false, Rect2(-0.1, -0.135, 0.2, 0.1), func(x: float, y: float) -> Color:
		var ax := absf(x)
		var on := smoothstep(-0.043, -0.05, y)
		# Not on the lips, nor high on the cheeks.
		on *= 1.0 - _g(x / 0.026, 1.0) * _g((y - m + 0.001) / 0.009, 1.0)
		on *= 1.0 - smoothstep(-0.07, -0.045, y) * smoothstep(0.035, 0.06, ax)
		# Fade out before the jaw turns away, where the face layers stop.
		on *= smoothstep(0.074, 0.052, ax)
		if on <= 0.0 or rng.randf() > density:
			return Color(0, 0, 0, 0)
		return Color(1, 1, 1, on * rng.randf_range(0.35, 0.7) * (1.0 if beard == 2 else 0.6)))


## Lines in black, so they darken any skin alike.
static func _wrinkles(female: bool, age: int) -> Dictionary:
	var depth := (0.22 if age == 1 else 0.4) * 0.35
	return _paint(female, Rect2(-0.08, -0.09, 0.16, 0.17), func(x: float, y: float) -> Color:
		var ax := absf(x)
		var a := 0.0
		# Lines from the nose's wings to the corners of the mouth.
		var fold_x := lerpf(0.017, 0.03, inverse_lerp(-0.042, -0.075, y))
		if y < -0.04 and y > -0.08:
			a = maxf(a, _g(ax - fold_x, 0.0013))
		# Bags under the eyes.
		a = maxf(a, 0.6 * _g(ax - HeadShape.EYE_X, 0.01) * _g(y - (HeadShape.EYE_Y - 0.009), 0.0014))
		if age == 2:
			for k in 3:
				a = maxf(a, 0.7 * _g(y - (0.043 + 0.009 * k), 0.0009) * (1.0 - smoothstep(0.03, 0.05, ax)))
			for k in 3:
				var cy := HeadShape.EYE_Y + 0.004 * (k - 1)
				a = maxf(a, 0.7 * _g(y - cy - (ax - 0.05) * (k - 1) * 0.4, 0.0008) * _g(ax - 0.053, 0.005))
		return Color(0, 0, 0, a * depth))


static func _speckle_image() -> Image:
	if _speckle == null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 91
		_speckle = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
		for y in SIZE:
			for x in SIZE:
				var v := rng.randf()
				_speckle.set_pixel(x, y, Color(v, v * 0.92, v * 0.88, rng.randf_range(0.0, 0.07)))
	return _speckle


static func _strands() -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1991
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var lane := PackedFloat32Array()
	for x in size:
		lane.append(rng.randf_range(0.55, 1.0))
	for y in size:
		for x in size:
			# Strands wander sideways a little as they run down.
			var sway := int(2.0 * sin(y * 0.11 + x * 0.7))
			var v := lane[posmod(x + sway, size)] * rng.randf_range(0.88, 1.0)
			img.set_pixel(x, y, Color(v, v, v))
	return img


static func _g(x: float, width: float) -> float:
	return exp(-(x * x) / (width * width))
