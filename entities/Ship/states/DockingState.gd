extends ShipState
class_name DockingState

var _staged_dockable: Node2D = null
var _staged_instant := false

func stage(dockable: Node2D, instant: bool) -> void:
	_staged_dockable = dockable
	_staged_instant = instant

func _take_staged() -> Array:
	var staged := [_staged_dockable if Dockable.is_dockable(_staged_dockable) else null, _staged_instant]
	_staged_dockable = null
	_staged_instant = false
	return staged

func is_settled() -> bool:
	return true

func _exit_to_flying() -> void:
	var machine := ship.state_machine
	if machine and machine.has_state("FlyingState"):
		machine.change_state("FlyingState")
