class_name Pigeons
extends Node3D
## Keeps pigeon flocks only at the spots near the camera: a flock appears within
## ACTIVE_RANGE and is freed beyond FREE_RANGE, so far away they cost nothing.

const ACTIVE_RANGE := 70.0
const FREE_RANGE := 90.0
const BIRDS := Vector2i(5, 9)
const CHECK_INTERVAL := 0.5
## Where pigeons gather: crumbs by benches, stops and the kiosk, scraps by shops and bins.
const HAUNTS: Array[StringName] = [&"bench", &"tram_stop", &"kiosk", &"container_bay"]

var _spots: Array[Vector3] = []
var _flocks: Dictionary = {}
var _timer := 0.0


## The ground points in `layout` where a flock lives, a few metres off each haunt.
static func spots(layout: EstateLayout) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for p: Dictionary in layout.props:
		if p.kind in HAUNTS:
			var at: Vector2 = p.pos + Vector2(0, 3.5).rotated(-p.rot)
			out.append(Vector3(at.x, GroundDetail.surface_height(layout, at), at.y))
	for b: Dictionary in layout.buildings:
		if b.kind in [&"shop", &"pub"]:
			var at := Vector2(b.rect.get_center().x, b.rect.end.y + 4.0)
			out.append(Vector3(at.x, GroundDetail.surface_height(layout, at), at.y))
	return out


func setup(layout: EstateLayout) -> void:
	name = "Pigeons"
	_spots = spots(layout)


func _process(delta: float) -> void:
	_timer -= delta
	var camera := get_viewport().get_camera_3d()
	if _timer > 0.0 or camera == null:
		return
	_timer = CHECK_INTERVAL
	update_flocks(camera.global_position)


## Spawns the flocks within ACTIVE_RANGE of `viewer` and frees those beyond FREE_RANGE.
func update_flocks(viewer: Vector3) -> void:
	for i in _spots.size():
		var d := _spots[i].distance_to(viewer)
		if d < ACTIVE_RANGE and not _flocks.has(i):
			var flock := PigeonFlock.new()
			flock.name = "Flock%d" % i
			flock.position = _spots[i]
			add_child(flock)
			flock.setup(BIRDS.x + i % (BIRDS.y - BIRDS.x + 1), 1991 + i)
			_flocks[i] = flock
		elif d > FREE_RANGE and _flocks.has(i):
			_flocks[i].queue_free()
			_flocks.erase(i)


func flock_count() -> int:
	return _flocks.size()
