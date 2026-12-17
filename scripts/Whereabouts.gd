extends RefCounted
class_name Whereabouts


static func of(ship: Ship) -> String:
	var state := _state(ship)
	if state is LandedState:
		var port := (state as LandedState).locked_dockable
		if port and port.is_in_group(MossCarrier.BERTH_GROUP):
			return Loc.t(&"WHERE_DOCKED_AT") % MossCarrier.CALLSIGN
		for station in ship.get_tree().get_nodes_in_group("space_stations"):
			if port and station.is_ancestor_of(port):
				return Loc.t(&"WHERE_DOCKED_AT") % Names.STATION
		return Loc.t(&"WHERE_DOCKED")
	if state is GateDockedState:
		return Loc.t(&"WHERE_DOCKED_AT") % Names.GATE_SHOWN
	if state is BoardedState:
		return Loc.t(&"WHERE_ABOARD_A_WRECK")
	if state is HarvestingState:
		return Loc.t(&"WHERE_CUTTING_A_WRECK")
	if VoidZone.is_inside():
		return Loc.t(&"WHERE_IN_THE_VOID")
	var body := _in_orbit(ship)
	if body != "":
		return (Loc.t(&"WHERE_ON") if state is PlanetLandedState else Loc.t(&"WHERE_IN_ORBIT")) % body
	return Loc.t(&"WHERE_OPEN_FLIGHT")


static func refusal(ship: Ship) -> String:
	if ship == null or not ship.is_inside_tree() or ship.is_gone():
		return Loc.t(&"WHERE_THE_SHIP_IS_LOST")
	var main := ship.get_tree().get_first_node_in_group("main")
	if main and main.is_game_over():
		return Loc.t(&"WHERE_NO_SAVING_UNDER_TOW")
	if Rest.is_resting():
		return Loc.t(&"WHERE_NO_SAVING_DURING_ROLL_CALL")
	if Session.is_launching() or (main and main.is_dark()):
		return Loc.t(&"WHERE_NO_SAVING_WHILE_THE_SHIP_COMES")
	var state := _state(ship)
	if state is DockingState:
		return "" if (state as DockingState).is_settled() else Loc.t(&"WHERE_NO_SAVING_WHILE_DOCKING")
	if state is BoardedState:
		return Loc.t(&"WHERE_NO_SAVING_ABOARD_A_WRECK")
	if VoidZone.is_inside():
		return Loc.t(&"WHERE_NO_SAVING_IN_THE_VOID")
	if state is HarvestingState:
		return Loc.t(&"WHERE_NO_SAVING_MID_CUT")
	var gs := ship.get_tree().get_first_node_in_group("game_state") as GameState
	if gs and (OddReturn.storm_on(gs.progress) or StormAftermath.due(gs.progress)):
		return Loc.t(&"WHERE_NO_SAVING_IN_THE_STORM")
	for d in _descents(ship):
		if d.layer == PlanetDescent.Layer.SINKING:
			return Loc.t(&"WHERE_NO_SAVING_ON_THE_WAY_DOWN")
		if d.layer == PlanetDescent.Layer.RISING:
			return Loc.t(&"WHERE_NO_SAVING_ON_THE_WAY_UP")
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
