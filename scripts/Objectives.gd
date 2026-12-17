extends RefCounted
class_name Objectives

const NONE := {"text": "", "detail": ""}

const RETURN_SECTIONS := &"GOAL_RETURN_SECTIONS"
const PUSH_WING := &"GOAL_PUSH_THE_LOWER_WING_HOME"
const WAKE_CORE := &"GOAL_WAKE_CORE"
const FIND_DISH := &"GOAL_FIND_WHAT_ANSWERS_THE_DISH"
const FIND_DISH_WHERE := &"GOAL_TOWARD_VELD"
const READ_COMPUTER := &"GOAL_READ_THE_DERELICTS_COMPUTER"
const FIND_HAULER := &"GOAL_FIND_THE_HAULER"
const FIND_HAULER_WHERE := "VELD"
const POWER_A_GATE := &"GOAL_POWER_A_GATE"
const POWER_NAMED_GATE := &"GOAL_POWER_NAMED_GATE"
const MODULES_ONLINE := &"GOAL_ALL_FIVE_MODULES_ONLINE"
const MODULES_ONLINE_DETAIL := &"GOAL_THE_CORE_IS_WAITING"
const OLD_SAVE_BAY := "cargo_bay"


static func current(progress: Progress, stores: int,
		next_gate: Dictionary) -> Dictionary:
	if progress.in_prologue():
		return NONE
	var seated := 0
	for id in Sections.DATA:
		if progress.holds(Progress.SEATED_SECTIONS, id):
			seated += 1
	if seated < Sections.DATA.size():
		return _goal(Loc.t(RETURN_SECTIONS), "%d/%d" % [seated, Sections.DATA.size()])
	if not progress.holds(Progress.SEATED_SECTIONS, Sections.SOLAR_ARRAY_2):
		return _goal(Loc.t(PUSH_WING))
	if not progress.flagged(Progress.CORE_STARTED):
		return _goal(Loc.t(WAKE_CORE))
	var old_bay_home := progress.holds(Progress.FITTED_COMPONENTS, OLD_SAVE_BAY)
	if not old_bay_home and progress.count(Progress.IDENTIFIED_WRECKS) == 0:
		if not progress.holds(Progress.BOARDED_DERELICTS, BigDerelict.FIRST):
			return _goal(Loc.t(FIND_DISH), Loc.t(FIND_DISH_WHERE))
		if not progress.holds(Progress.READ_COMPUTERS, BigDerelict.FIRST):
			return _goal(Loc.t(READ_COMPUTER))
		return _goal(Loc.t(FIND_HAULER), FIND_HAULER_WHERE)
	if not next_gate.is_empty():
		var cost: int = next_gate.get("cost", 0)
		var gate_name: String = next_gate.get("name", "")
		var text := Loc.t(POWER_A_GATE) if gate_name == "" else Loc.t(POWER_NAMED_GATE) % gate_name.to_upper()
		return _goal(text, Loc.t(&"GOAL_GATE_COST") % [mini(stores, cost), cost])
	if progress.count(Progress.POWERED_GATES) >= Gate.MODULE_COUNT:
		return _goal(Loc.t(MODULES_ONLINE), Loc.t(MODULES_ONLINE_DETAIL))
	return NONE


static func next_gate(gates: Array) -> Dictionary:
	var best: Gate = null
	for node in gates:
		var g := node as Gate
		if g == null or g.is_core or g.is_powered():
			continue
		if best == null or g.power_cost < best.power_cost:
			best = g
	if best == null:
		return {}
	var gate_name := ""
	if best.is_identified() and best.parent_planet:
		gate_name = best.parent_planet.planet_name
	return {"name": gate_name, "cost": best.power_cost}


static func _goal(text: String, detail := "") -> Dictionary:
	return {"text": text, "detail": detail}
