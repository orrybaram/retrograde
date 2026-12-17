extends ScrapNodeState
class_name ScrapIdleState


func enter() -> void:
	super.enter()
	if scrap_node.timing:
		scrap_node.timing.progress = 0.0
		scrap_node.sync_harvest_visual()
