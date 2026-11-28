class_name InputBindings
extends RefCounted
## Input actions bound in code, so all bindings live in one readable place instead of serialized
## InputEvent blobs in project.godot. `bind_defaults` binds the engine's set (on foot, driving,
## weapons), which the InputSetup autoload does for games that want it; a game with its own
## controls skips that autoload and calls `register` with its own list.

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

## The gamepad's right stick turns the view (FollowCamera reads these): action -> [axis, direction].
const STICK_ACTIONS := {
	"look_left": [JOY_AXIS_RIGHT_X, -1.0],
	"look_right": [JOY_AXIS_RIGHT_X, 1.0],
	"look_up": [JOY_AXIS_RIGHT_Y, -1.0],
	"look_down": [JOY_AXIS_RIGHT_Y, 1.0],
}
## Stick travel ignored around the centre, where worn sticks rest off zero.
const STICK_DEADZONE := 0.2


## Binds the engine's set: KEY_ACTIONS, MOUSE_ACTIONS and STICK_ACTIONS.
static func bind_defaults() -> void:
	for action: String in KEY_ACTIONS:
		_add(action, key(KEY_ACTIONS[action]))
	for action: String in MOUSE_ACTIONS:
		_add(action, mouse(MOUSE_ACTIONS[action]))
	for action: String in STICK_ACTIONS:
		_add(action, stick(STICK_ACTIONS[action][0], STICK_ACTIONS[action][1]))
		InputMap.action_set_deadzone(action, STICK_DEADZONE)


## Binds a game's own actions, `{"dodge": [key(KEY_C)], "lock_on": [key(KEY_Q), mouse(MOUSE_BUTTON_MIDDLE)]}`.
## Each listed action keeps exactly the events given, replacing any it had: the game's list wins.
static func register(actions: Dictionary) -> void:
	for action: String in actions:
		var events: Array = actions[action]
		if events.is_empty():
			push_error("InputBindings.register: action '%s' has no events; give at least one key or button" % action)
			continue
		if InputMap.has_action(action):
			InputMap.action_erase_events(action)
		for event: InputEvent in events:
			_add(action, event)


## A physical key, so the layout (QWERTZ, AZERTY) does not move it.
static func key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	return event


static func mouse(button: MouseButton) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button
	return event


## One direction of a gamepad axis.
static func stick(axis: JoyAxis, direction: float) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = direction
	return event


static func _add(action: String, event: InputEvent) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	InputMap.action_add_event(action, event)
