extends Node
## Autoload that binds the engine's default controls (InputBindings.KEY_ACTIONS and MOUSE_ACTIONS).
## A game with its own controls leaves it out and calls InputBindings.register instead.


func _enter_tree() -> void:
	InputBindings.bind_defaults()
