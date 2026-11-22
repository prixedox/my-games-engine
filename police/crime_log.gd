class_name CrimeLog
extends Node
## Where crimes are reported; the wanted level listens.

signal crime(kind: Wanted.Crime, at: Vector3)


func _init() -> void:
	name = "CrimeLog"


func report(kind: Wanted.Crime, at: Vector3) -> void:
	crime.emit(kind, at)
