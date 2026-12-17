extends Node
class_name StateMachine

signal state_changed(from_state: State, to_state: State)

var current_state: State = null

var states: Dictionary = {}

var entity: Node = null

@export var initial_state_name: String = ""

func _ready() -> void:
	entity = get_parent()

	_discover_states()

	for state in states.values():
		if state is State:
			state.entity = entity

	if not states.is_empty():
		if initial_state_name != "" and states.has(initial_state_name):
			change_state(initial_state_name)
		elif states.has("FlyingState"):
			change_state("FlyingState")
		else:
			var first_state_name = states.keys()[0]
			change_state(first_state_name)

func _discover_states() -> void:
	states.clear()

	for child in get_children():
		if child is State:
			states[child.name] = child

func change_state(state_name: String) -> void:
	if not states.has(state_name):
		push_error("StateMachine: State '%s' not found" % state_name)
		return

	var new_state: State = states[state_name]

	if current_state:
		current_state.exit()

	var old_state = current_state

	current_state = new_state
	current_state.enter()

	state_changed.emit(old_state, current_state)

func get_current_state_name() -> String:
	if current_state:
		return current_state.name
	return ""

func has_state(state_name: String) -> bool:
	return states.has(state_name)
