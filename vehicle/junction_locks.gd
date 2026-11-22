class_name JunctionLocks
extends RefCounted
## Right of way: one traffic car at a time crosses each junction. Shared by all
## the drivers of one world; whoever claims a junction first holds it until release.

var _holders: Dictionary = {}


## True when `who` now holds `junction` (it was free, or `who` already held it).
func claim(junction: int, who: Object) -> bool:
	var holder: Object = _holders.get(junction)
	if holder == null or not is_instance_valid(holder):
		_holders[junction] = who
		return true
	return holder == who


func release(junction: int, who: Object) -> void:
	if _holders.get(junction) == who:
		_holders.erase(junction)
