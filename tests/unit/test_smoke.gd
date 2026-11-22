extends GutTest

const ACTIONS := [
	"move_forward", "move_back", "move_left", "move_right",
	"sprint", "walk", "jump", "pause",
]


func test_layers_are_distinct_bits() -> void:
	assert_eq([Layers.WORLD, Layers.BODIES, Layers.VEHICLES, Layers.HITBOXES], [1, 2, 4, 8])


func test_input_actions_exist() -> void:
	for action: String in ACTIONS:
		assert_true(InputMap.has_action(action), "missing input action '%s'" % action)
