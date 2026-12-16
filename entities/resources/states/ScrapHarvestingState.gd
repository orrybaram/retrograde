extends ScrapNodeState
class_name ScrapHarvestingState

## Active extraction: beam fires while `action` is held and HarvestTiming sweeps.
## Releasing grades the attempt: EARLY returns to ScrapInRangeState with progress kept;
## anything else is a hit, which adds what its gems are worth to the scrap's block value
## (none go to the hold). The last hit fells the scrap into a ScrapBlock and moves to
## ScrapDepletedState; earlier hits arm a fresh timing and return to InRange.
## Ship's HarvestingState stays focused on this scrap between hits and manages its own exit.

func enter() -> void:
	super.enter()
	# Cut without a Sweep: it shows what it is now, before the timing (a day 1 trophy turns
	# plain) and before ScrapCutFx copies its colours
	if not scrap_node.revealed:
		scrap_node.reveal(false)
	if not scrap_node.timing:
		scrap_node.timing = HarvestTiming.new(null, scrap_node.is_trophy)
	scrap_node.harvest_started.emit()

	var ship := scrap_node._ship_in_range
	if ship and is_instance_valid(ship):
		var ship_sm: StateMachine = ship.get_node_or_null("StateMachine") as StateMachine
		if ship_sm and ship_sm.has_state("HarvestingState"):
			var harvesting_state: HarvestingState = ship_sm.states.get("HarvestingState") as HarvestingState
			if harvesting_state:
				harvesting_state.focus_on(scrap_node)
				if not ship_sm.current_state is HarvestingState:
					ship_sm.change_state("HarvestingState")
	EventBus.harvest_began.emit(scrap_node)

func exit() -> void:
	scrap_node.harvest_stopped.emit()
	# Ship's HarvestingState polls its own locked_resource_nodes and exits when all done.
	super.exit()

func process(delta: float) -> void:
	var timing := scrap_node.timing
	if Input.is_action_pressed("action"):
		var grade := timing.hold(delta)
		Sfx.hold(&"beam", timing.progress)
		scrap_node.sync_harvest_visual()
		if grade == HarvestTiming.Grade.OVERLOAD:
			_hit(grade)
		return

	var grade := timing.release()
	if grade == HarvestTiming.Grade.EARLY:
		Sfx.play(&"early")
		scrap_node._state_machine.change_state("ScrapInRangeState")
	else:
		_hit(grade)

func _hit(grade: HarvestTiming.Grade) -> void:
	var ship := scrap_node._ship_in_range
	scrap_node.hits_left -= 1
	var final := scrap_node.hits_left <= 0
	var drops := scrap_node.drops_for_hit(grade, final)

	scrap_node.block_value += scrap_node.cut_value(drops)

	EventBus.harvest_hit.emit(scrap_node, grade, drops, final)
	scrap_node.land_cut(grade)
	_hit_sound(grade, GemData.best_of(drops), scrap_node.cut_grades.size() - 1)
	HarvestJuice.cut(ship, scrap_node, grade, GemData.best_of(drops), final)

	if final:
		var world: Node = ship.get_parent() if ship and is_instance_valid(ship) else scrap_node.get_tree().current_scene
		scrap_node.fell(world, ship)
		scrap_node.amount = 0
		scrap_node._state_machine.change_state("ScrapDepletedState")
		return
	# A fresh sweep (new zone) for the next hit; hold the key again to swing.
	scrap_node.timing = HarvestTiming.new(null, scrap_node.is_trophy)
	scrap_node._state_machine.change_state("ScrapInRangeState")
	scrap_node.sync_harvest_visual()  # out of this state first: the torch is off

## The grade's own sound (`cuts_before` this one on the same piece), and the tier sting over it when a gem, crystal or artifact drops.
static func _hit_sound(grade: HarvestTiming.Grade, best: String, cuts_before := 0) -> void:
	# Never quite the same twice, and climbing a little cut by cut
	var pitch := 0.5 + 0.1 * cuts_before + randf_range(-0.12, 0.12)
	match grade:
		HarvestTiming.Grade.GOOD:
			Sfx.play(&"hit_good", pitch)
		HarvestTiming.Grade.PERFECT:
			Sfx.play(&"hit_perfect", pitch)
		HarvestTiming.Grade.LATE:
			Sfx.play(&"hit_late", pitch)
		HarvestTiming.Grade.OVERLOAD:
			Sfx.play(&"overload")
	var tier := GemData.tier_of(best)
	if tier > GemData.Tier.SHARD:
		Sfx.play(&"tier", float(tier) / GemData.Tier.ARTIFACT)
