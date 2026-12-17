extends RefCounted
class_name Objectives

const NONE := {"text": "", "detail": ""}

const RETURN_SECTIONS := "RETURN " + Names.STATION + "'S SECTIONS"
const PUSH_WING := "PUSH THE LOWER WING HOME"
const WAKE_CORE := "WAKE " + Names.STATION + "'S CORE"
const FIND_DISH := "FIND WHAT ANSWERS THE DISH"
const FIND_DISH_WHERE := "TOWARD VELD"
const READ_COMPUTER := "READ THE DERELICT'S COMPUTER"
const FIND_HAULER := "FIND THE HAULER"
const FIND_HAULER_WHERE := "VELD"
const POWER_A_GATE := "POWER A GATE"
const POWER_NAMED_GATE := "POWER %s'S GATE"
const MODULES_ONLINE := "ALL FIVE MODULES ONLINE"
const MODULES_ONLINE_DETAIL := "THE CORE IS WAITING"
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
		return _goal(RETURN_SECTIONS, "%d/%d" % [seated, Sections.DATA.size()])
	if not progress.holds(Progress.SEATED_SECTIONS, Sections.SOLAR_ARRAY_2):
		return _goal(PUSH_WING)
	if not progress.flagged(Progress.CORE_STARTED):
		return _goal(WAKE_CORE)
	var old_bay_home := progress.holds(Progress.FITTED_COMPONENTS, OLD_SAVE_BAY)
	if not old_bay_home and progress.count(Progress.IDENTIFIED_WRECKS) == 0:
		if not progress.holds(Progress.BOARDED_DERELICTS, BigDerelict.FIRST):
			return _goal(FIND_DISH, FIND_DISH_WHERE)
		if not progress.holds(Progress.READ_COMPUTERS, BigDerelict.FIRST):
			return _goal(READ_COMPUTER)
		return _goal(FIND_HAULER, FIND_HAULER_WHERE)
	if not next_gate.is_empty():
		var cost: int = next_gate.get("cost", 0)
		var gate_name: String = next_gate.get("name", "")
		var text := POWER_A_GATE if gate_name == "" else POWER_NAMED_GATE % gate_name.to_upper()
		return _goal(text, "%d/%d CR" % [mini(stores, cost), cost])
	if progress.count(Progress.POWERED_GATES) >= Gate.MODULE_COUNT:
		return _goal(MODULES_ONLINE, MODULES_ONLINE_DETAIL)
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
