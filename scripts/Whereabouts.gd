extends RefCounted
class_name Whereabouts

## Where the ship is, in the words a screen uses, and whether the game can be saved there.


static func of(ship: Ship) -> String:
	var state := _state(ship)
	if state is LandedState:
		var port := (state as LandedState).locked_dockable
		if port and port.is_in_group(MossCarrier.BERTH_GROUP):
			return "DOCKED AT MOSS"
		for station in ship.get_tree().get_nodes_in_group("space_stations"):
			if port and station.is_ancestor_of(port):
				return "DOCKED AT " + Names.STATION
		return "DOCKED"
	if state is GateDockedState:
		return "DOCKED AT " + Names.GATE_SHOWN
	if state is BoardedState:
		return "ABOARD A WRECK"
	if state is HarvestingState:
		return "CUTTING A WRECK"
	if VoidZone.is_inside():
		return "IN THE VOID"
	var body := _in_orbit(ship)
	if body != "":
		return ("ON " if state is PlanetLandedState else "IN ORBIT, ") + body
	return "OPEN FLIGHT"


## Why the game can't be saved right now, as a line to show, or "" when it can: anywhere calm,
## docked or flying.
static func refusal(ship: Ship) -> String:
	if ship == null or not ship.is_inside_tree() or ship.is_gone():
		return "THE SHIP IS LOST."
	var main := ship.get_tree().get_first_node_in_group("main")
	if main and main.is_game_over():
		return "NO SAVING UNDER TOW."
	if Rest.is_resting():
		return "NO SAVING DURING ROLL CALL."
	if Session.is_launching() or (main and main.is_dark()):
		return "NO SAVING WHILE THE SHIP COMES UP."
	var state := _state(ship)
	if state is DockingState:
		return "" if (state as DockingState).is_settled() else "NO SAVING WHILE DOCKING."
	if state is BoardedState:
		return "NO SAVING ABOARD A WRECK."
	if VoidZone.is_inside():
		return "NO SAVING IN THE VOID."
	if state is HarvestingState:
		return "NO SAVING MID-CUT."
	var gs := ship.get_tree().get_first_node_in_group("game_state") as GameState
	if gs and (OddReturn.storm_on(gs.progress) or StormAftermath.due(gs.progress)):
		return "NO SAVING IN THE STORM."
	for d in _descents(ship):
		if d.layer == PlanetDescent.Layer.SINKING:
			return "NO SAVING ON THE WAY DOWN."
		if d.layer == PlanetDescent.Layer.RISING:
			return "NO SAVING ON THE WAY UP."
	return ""


static func _state(ship: Ship) -> Node:
	var machine := ship.get_node_or_null("StateMachine") as StateMachine if ship else null
	return machine.current_state if machine else null


static func _in_orbit(ship: Ship) -> String:
	for d in _descents(ship):
		if d.leading and d.layer == PlanetDescent.Layer.ORBIT:
			return d.planet.planet_name.to_upper()
	return ""


static func _descents(ship: Ship) -> Array[PlanetDescent]:
	var out: Array[PlanetDescent] = []
	if ship and ship.is_inside_tree():
		for n in ship.get_tree().get_nodes_in_group(&"planet_descents"):
			out.append(n as PlanetDescent)
	return out
