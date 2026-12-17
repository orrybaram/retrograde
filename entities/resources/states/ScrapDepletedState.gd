extends ScrapNodeState
class_name ScrapDepletedState


func enter() -> void:
	super.enter()

	if scrap_node._trophy_pulse_tween:
		scrap_node._trophy_pulse_tween.kill()
		scrap_node._trophy_pulse_tween = null

	scrap_node._pop_and_deplete()
