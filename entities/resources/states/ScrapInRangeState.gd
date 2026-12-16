extends ScrapNodeState
class_name ScrapInRangeState

## Ship is within harvest cone. Owns the velocity check, can_harvest indicator,
## action prompt, and the decision to begin harvesting.

var _can_harvest: bool = false

## Whether a press right now would start a cut.
func can_harvest() -> bool:
	return _can_harvest

func exit() -> void:
	if _can_harvest:
		_can_harvest = false
		scrap_node.can_harvest_changed.emit(false)
	EventBus.action_message_changed.emit("")
	scrap_node.hold_lock(false)
	super.exit()

func process(delta: float) -> void:
	# Progress from an early release bleeds away while the beam is off.
	if scrap_node.timing and scrap_node.timing.progress > 0.0:
		scrap_node.timing.decay(delta)
		scrap_node.sync_harvest_visual()

	var ship := scrap_node._ship_in_range
	if not ship or not is_instance_valid(ship):
		scrap_node._state_machine.change_state("ScrapIdleState")
		return

	# If lock persisted through harvest but cone has since moved away, return to idle
	var cone: HarvestCone = ship.get_node_or_null("HarvestCone") as HarvestCone
	if cone and not cone.has_scrap(scrap_node):
		scrap_node._ship_in_range = null
		scrap_node._state_machine.change_state("ScrapIdleState")
		return

	var new_can_harvest := false
	# A wrecked, landed or carrying ship can't harvest (the action key belongs to the ground
	# it is parked on / lets go of its Freight). Any other ship can: the cut fells a block
	# to tow, so there is no hold to need. Loose cargo in the clamp's reach takes the key
	# too: attaching to it wins over cutting the scrap beside it.
	var current := ship.state_machine.current_state if ship.state_machine else null
	var disabled := current is DestroyedState or current is PlanetLandedState \
		or current is AdriftState or current is CarryingState or ship.clamp_claims_action()
	# Scrap no Sweep has found yet is still just debris
	if scrap_node.amount > 0 and not scrap_node._is_depleted and scrap_node.revealed and not disabled \
			and scrap_node.cut_explained():
		var relative_velocity := ship.linear_velocity - scrap_node.get_orbital_velocity()
		if relative_velocity.length() < 100.0:
			new_can_harvest = true

	if new_can_harvest != _can_harvest:
		_can_harvest = new_can_harvest
		scrap_node.can_harvest_changed.emit(_can_harvest)

	# Only the piece the press would cut is bracketed: a ring can put several in reach
	var is_target := _can_harvest and _is_primary_target(ship, cone)
	scrap_node.hold_lock(is_target)

	if is_target and Input.is_action_just_pressed("action"):
		_try_start_harvest()

## One extraction at a time. While the ship is focused on a live scrap, only that scrap
## answers the press; otherwise the nearest live scrap in the cone does.
func _is_primary_target(ship: Ship, cone: HarvestCone) -> bool:
	var harvesting := ship.state_machine.current_state as HarvestingState if ship.state_machine else null
	if harvesting and harvesting._focus_alive():
		return harvesting.focus == scrap_node
	if not cone:
		return true
	var best: ScrapNode = null
	var best_d := INF
	for s in cone.get_scraps_in_cone():
		if not is_instance_valid(s) or s._is_depleted or s.amount <= 0 or not s.revealed:
			continue
		var d := ship.global_position.distance_squared_to(s.global_position)
		if d < best_d:
			best_d = d
			best = s
	return best == null or best == scrap_node

func _try_start_harvest() -> void:
	var ship := scrap_node._ship_in_range
	if not ship or not is_instance_valid(ship):
		return
	# A full hold doesn't block harvesting: loose gems wait in space.
	scrap_node._state_machine.change_state("ScrapHarvestingState")
