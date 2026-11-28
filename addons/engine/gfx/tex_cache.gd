class_name TexCache
extends RefCounted
## Generates each (kind, seed) texture once; meshes share the result.

static var _textures: Dictionary = {}
static var _generated := 0
## A game's own kinds, beside TexGen's: kind -> Callable(seed: int) -> Image.
static var _recipes: Dictionary = {}


## Adds a game's own texture kind: `make` draws it from a seed. A kind TexGen already makes is replaced.
static func register(kind: StringName, make: Callable) -> void:
	_recipes[kind] = make
	for key: String in _textures.keys():
		if key.begins_with("%s:" % kind):
			_textures.erase(key)


static func texture(kind: StringName, seed: int) -> ImageTexture:
	var key := "%s:%d" % [kind, seed]
	if not _textures.has(key):
		var img: Image = _recipes[kind].call(seed) if _recipes.has(kind) else TexGen.make(kind, seed)
		if img == null:
			return null
		_textures[key] = ImageTexture.create_from_image(img)
		_generated += 1
	return _textures[key]


## A normal map for `kind`'s texture, reading its brightness as height (dark mortar and ribs sink).
static func normal(kind: StringName, seed: int, strength: float) -> ImageTexture:
	var key := "%s:%d:normal:%.2f" % [kind, seed, strength]
	if not _textures.has(key):
		var img: Image = texture(kind, seed).get_image()
		img.convert(Image.FORMAT_RGBA8)
		img.bump_map_to_normal_map(strength)
		img.generate_mipmaps()
		_textures[key] = ImageTexture.create_from_image(img)
		_generated += 1
	return _textures[key]


static func material(kind: StringName, seed: int, uv_scale: Vector3 = Vector3.ONE) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = texture(kind, seed)
	mat.uv1_scale = uv_scale
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return mat


static func generated_count() -> int:
	return _generated


static func clear() -> void:
	_textures.clear()
	_generated = 0
