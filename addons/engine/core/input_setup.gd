extends Node
## Registers input actions in code so all bindings live in one readable
## place instead of serialized InputEvent blobs in project.godot.

const KEY_ACTIONS := {
	"move_forward": KEY_W,
	"move_back": KEY_S,
	"move_left": KEY_A,
	"move_right": KEY_D,
	"sprint": KEY_SHIFT,
	"walk": KEY_ALT,
	"jump": KEY_SPACE,
	"use": KEY_E,
	"handbrake": KEY_SPACE,
	"pause": KEY_ESCAPE,
	"screenshot": KEY_F12,
	"reload": KEY_R,
	"radio": KEY_Q,
	"toggle_view": KEY_V,
	"slot_1": KEY_1,
	"slot_2": KEY_2,
	"slot_3": KEY_3,
	"slot_4": KEY_4,
	"slot_5": KEY_5,
	"slot_6": KEY_6,
	"slot_7": KEY_7,
	"slot_8": KEY_8,
	"slot_9": KEY_9,
}

const MOUSE_ACTIONS := {
	"fire": MOUSE_BUTTON_LEFT,
	"aim": MOUSE_BUTTON_RIGHT,
	"next_weapon": MOUSE_BUTTON_WHEEL_DOWN,
	"prev_weapon": MOUSE_BUTTON_WHEEL_UP,
}


func _enter_tree() -> void:
	for action: String in KEY_ACTIONS:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_ACTIONS[action]
		_bind(action, event)
	for action: String in MOUSE_ACTIONS:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_ACTIONS[action]
		_bind(action, event)


func _bind(action: String, event: InputEvent) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	InputMap.action_add_event(action, event)
