extends GutTest

const ACTION := "test_dodge"


func after_each() -> void:
	if InputMap.has_action(ACTION):
		InputMap.erase_action(ACTION)


func test_register_binds_keys_and_buttons() -> void:
	InputBindings.register({ACTION: [InputBindings.key(KEY_C), InputBindings.mouse(MOUSE_BUTTON_MIDDLE)]})
	var events := InputMap.action_get_events(ACTION)
	assert_eq(events.size(), 2)
	assert_eq((events[0] as InputEventKey).physical_keycode, KEY_C)
	assert_eq((events[1] as InputEventMouseButton).button_index, MOUSE_BUTTON_MIDDLE)


func test_the_games_list_replaces_earlier_bindings() -> void:
	InputBindings.register({ACTION: [InputBindings.key(KEY_C)]})
	InputBindings.register({ACTION: [InputBindings.key(KEY_X)]})
	var events := InputMap.action_get_events(ACTION)
	assert_eq(events.size(), 1)
	assert_eq((events[0] as InputEventKey).physical_keycode, KEY_X)


func test_the_autoload_bound_the_engine_defaults() -> void:
	for action: String in InputBindings.KEY_ACTIONS:
		assert_true(InputMap.has_action(action), action)
