extends ClawState
class_name ClawStowed


func process(delta: float) -> void:
	super.process(delta)
	claw.jaw = move_toward(claw.jaw, 0.0, delta / claw.open_time)
	if claw.reachable_load():
		claw.state_machine.change_state("ClawReaching")
