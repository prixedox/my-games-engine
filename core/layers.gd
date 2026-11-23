class_name Layers
extends RefCounted
## Collision layer bits the engine's own modules use. Names match [layer_names] in project.godot.
## WORLD is what cameras, feet and shots stop at. BODIES, VEHICLES and HITBOXES matter only to games
## using the engine's people, cars and combat; a game that doesn't may give those bits its own names in
## its own class (Outhold: 2 NODES, 4 CREATURES).

const WORLD := 1
const BODIES := 2
const VEHICLES := 4
const HITBOXES := 8
