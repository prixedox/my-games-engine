class_name GroundCache
extends RefCounted
## GroundBuilder's work kept in a file and loaded back: a whole city's roads, pavements and paint
## take ~30 s of GDScript to build and under a second to load. The terrain's baked heights are kept
## beside it (every tile of the map), as reading them is most of what building the rest costs. The file is used only while its key
## still matches the layout, its terrain and the engine's world scripts; otherwise the ground is
## built again and the file rewritten. Set EstateLayout.ground_cache to use one.

## Bump when GroundBuilder builds something else from the same layout in a way the scripts' text
## would not show (an exported build cannot read its scripts).
const VERSION := 1
const SCRIPTS := "res://addons/engine/world/"


## The ground of `layout`: loaded from `path` when it holds this layout's, else built (and saved
## there when `path` is set).
static func ground(layout: EstateLayout, path: String) -> Node3D:
	if path.is_empty():
		return GroundBuilder.build(layout)
	var key := key_of(layout)
	var loaded := _load(path, key, layout)
	if loaded != null:
		return loaded
	if layout.terrain != null:
		# Everything after the ground reads heights too: bake the whole map's now, to keep with it.
		var last := WorldCells.cell_of(layout.size)
		for y in range(-1, last.y + 2):
			for x in range(-1, last.x + 2):
				layout.terrain.tile(Vector2i(x, y))
	var built := GroundBuilder.build(layout)
	_save(built, layout, path, key)
	return built


## What the ground of `layout` is built from, as one hex string.
static func key_of(layout: EstateLayout) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	ctx.update(var_to_bytes([VERSION, layout.size, layout.roads, layout.paths, layout.parking, layout.areas, layout.rails, layout.tram_track, layout.crossings]))
	if layout.terrain != null:
		var t := layout.terrain
		ctx.update(var_to_bytes([t._noise.seed, t.road_grade, t.ridges, t.pads, t.cuts, t.waters, t._roads]))
		if not t.elevation.is_empty():
			ctx.update(t.elevation.to_byte_array())
	for file in DirAccess.get_files_at(SCRIPTS):
		if file.ends_with(".gd"):
			ctx.update(FileAccess.get_md5(SCRIPTS + file).to_utf8_buffer())
	return ctx.finish().hex_encode()


static func _load(path: String, key: String, layout: EstateLayout) -> Node3D:
	if FileAccess.get_file_as_string(path + ".key") != key or not FileAccess.file_exists(path):
		return null
	if layout.terrain != null:
		var tiles := FileAccess.open(path + ".tiles", FileAccess.READ)
		if tiles == null:
			return null
		layout.terrain.restore_tiles(tiles.get_var())
	var scene := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if scene == null:
		return null
	var ground := scene.instantiate() as Node3D
	# A built ground has no owners; find_children (owned only by default) should see the same.
	_own(ground, null)
	_relink(ground)
	return ground


## Loaded materials are copies: the ones the builders registered for rain and night register again.
static func _relink(ground: Node) -> void:
	var seen := {}
	for mi: MeshInstance3D in ground.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if mat == null or seen.has(mat):
				continue
			seen[mat] = true
			if mat.has_meta(&"wetness"):
				Wetness.register(mat)
			if mat.has_meta(&"night_energy"):
				NightLights.register(mat, mat.get_meta(&"night_energy"))


static func _save(ground: Node3D, layout: EstateLayout, path: String, key: String) -> void:
	_own(ground, ground)
	var scene := PackedScene.new()
	var packed := scene.pack(ground)
	_own(ground, null)
	if packed != OK or ResourceSaver.save(scene, path, ResourceSaver.FLAG_COMPRESS) != OK:
		push_warning("GroundCache: could not save the ground to %s" % path)
		return
	if layout.terrain != null:
		var tiles := FileAccess.open(path + ".tiles", FileAccess.WRITE)
		if tiles == null:
			return
		tiles.store_var(layout.terrain.baked_tiles())
		tiles.close()
	# The key last: a run cut short leaves no key, so the next builds afresh.
	var f := FileAccess.open(path + ".key", FileAccess.WRITE)
	if f != null:
		f.store_string(key)


static func _own(node: Node, owner: Node) -> void:
	for child in node.get_children():
		child.owner = owner
		_own(child, owner)
