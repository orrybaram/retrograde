extends Node

## Global event bus for decoupled communication between systems.
## ScrapNodes register their harvest state here, and HUD listens for changes.

signal harvest_available_changed(can_harvest: bool)
## Emitted when any ScrapNode becomes harvestable or unharvestable.
## True if at least one ScrapNode can be harvested, false otherwise.

signal action_message_changed(message: String)
## Emitted when an action prompt should be displayed or cleared.
## Empty string clears it. IndicatorManager shows it under the ship.

signal ship_respawned()
## Emitted when the ship respawns after game over or reset.

signal planets_restored()
## Emitted when a new game or a load has put the world back (the day included).

signal harvest_began(scrap: ScrapNode)
## Emitted when the player starts (or resumes) holding the beam on a scrap node.
## Scrap only: an ore seam is worked from the ground and has no in-range phase, so it
## never announces a beginning - its first hit is the first the bus hears of it.
## (Keep the ScrapNode type. EventBus is the second autoload and its
## `radio_message_requested` pulls RadioConversation -> RadioLine -> RobotRadio, which
## is a later autoload and preloads the .tres conversations that RadioConversation itself
## scripts. Naming a gameplay class first resolves that graph before the cycle is
## reached; with every signal here typed as plain Node, the radio fails to load at boot.)

signal harvest_hit(node: Node, grade: HarvestTiming.Grade, gem_ids: Array[String], final: bool)
## Emitted when a timed release lands a hit and gems break off, on a ScrapNode or an
## OreDeposit alike. `final` is the hit that breaks the node open. EARLY releases are
## not hits and are not reported here.

signal sonar_pulsed(origin: Vector2)
## A sonar resonance ring left the ship at `origin` (global): one each time `action` is let
## go wherever the ship is free to act (held longer, it reaches further); puzzles listen here.

signal freight_answered()
## A Sweep's ring reached a piece of Freight and its Lug answered (the ship's manual check
## logs the contact, BootLog).

signal seeds_stored()
## The CALLOW's seed drawer has gone down into SRV-7's bay (ScrapIntake), put by and unpaid.

signal freight_clamped(freight: Node)
## A piece of Freight was taken onto the ship's nose (Ship._clamp_freight), a load put back
## there from a save included.

signal scrap_swept()
## A Sweep's ring reached a live chunk of scrap, found just now or long since: whether the
## ship can cut it is another matter (RobotRadio's no-hold call).

signal readout_read(readout: Node, rows: Array)
## The ship came close enough to read a Readout, showing `rows` (ReadoutRow). Nothing shows
## on screen: the read files its Record in the Log.

signal planet_scanned(planet: Planet)
## Emitted when the Planetary Scanner finishes mapping a planet (once per planet).

signal radio_message_requested(conversation: RadioConversation)
## Ask the guide robot to radio the player. RobotRadio queues it by priority.

signal scrap_delivered(value: int)
## An artifact has gone into its own container at SRV-7 (ScrapIntake): no pay. `tallow`:
## it was the TALLOW's artifact can (ScrapBlock.tallow), the second one, not Rook's.
signal artifact_stored(tallow: bool)
## A ScrapBlock let go of at SRV-7's cargo bay went in (ScrapIntake): `value` Stores, already
## added to GameState.stores. Fires as the block disappears into the port.

signal section_seated(id: String)

signal component_fitted(id: String)
## A Component in SRV-7's Cradle was fitted to the ship (Cradle.fit), with its Components id.

## Chunk `id` (GateChunks) has been drawn all the way into its hole in the Veld Gate
## (Gate.chunk_home). `powered`: that fit was the last, and powered the Gate.
signal stone_fitted(id: int, powered: bool)

## `gate` (a Gate) has been made out for the first time in a save (Gate.identify).
signal gate_identified(gate: Node2D)

## SRV-7's core has caught (CoreHousing): the power comes up from it (StationPower).
signal core_started()
## A piece of SRV-7 went home: a Section pulled into its Mount, or the hanging wing locked
## true. Fires once the clunk lands, with the Sections id.

signal ship_damaged(amount: float, severity: float)
## A hit landed on the ship (Ship.take_damage) — one the damage cooldown swallowed doesn't
## reach here. `amount` is the damage, `severity` it against Ship.FATAL_DAMAGE (0-1, 1 fatal).

signal ship_log_written(entry: Dictionary, cue: bool)
## A line was written to the ship's log (GameState.write_log). The HUD says so (LogCue)
## unless `cue` is false: a silent line is there for whoever opens the Log.

signal day_started(day: int)
## A day ended and `day` began (Calendar.end_day: a rest, or a lost clone's relaunch):
## every orbit has already been placed for it, and a docked or landed ship carried with
## its dock (Ship.ride_day). A load or a new game restores the count without this.

signal sky_event_began(event: int, day: int)
## A day started (day_started) on which Almanac.Event `event` happens in the sky (the Grand
## Alignment). Emitted after day_started, once per event that day. A load
## or a new game restores the day without it, so loading onto the alignment day is silent.

signal progress_marked(kind: String, key: String)
## A new fact went into a Progress ledger (Progress.mark): `kind` is one of Progress.KINDS.
## Only a fact marked for the first time; a load restores the ledger without it.

signal prologue_stage_changed(stage: int)
## The story moved to Progress.Stage `stage` (Progress.set_stage): a new game, a dev warp,
## a new day picking a different shift (Mornings.pick), and later the storm. A load
## restores the stage without it.

signal storm_hit
## The storm hit SRV-7 the moment the pilot woke the robot at the derelict's console on
## a TALLOW day (OddReturn.storm_hits): Progress.STORM_HIT is marked, UNIT-7 is awake and the crew
## channel is cut for good. The pilot is still inside the derelict (InteriorHost), parked at
## the console; the aftermath waits for them to leave it (InteriorHost.left).

signal tally_read(stage: int, topped: bool)
## The Foreman has read roll call's tally for prologue Stage `stage` (RollCall): `topped`
## when the pilot led it. Roll call waits, before the forecast, for anything that holds it
## from here (RollCall.hold / RollCall.release).

signal cell_level_changed(level: int)

## The Aux cell stepped to Cell.Level `level` in flight (LOW, RESERVE) or back on a refill
## (GameState). The radio warns on the way down. A load says nothing.

## Credits came into GameState.stores from something in the world (a block gone into SRV-7's
## cargo bay, ScrapIntake._swallowed; a credit crate opened, Interior.open_credit_crate): `amount`,
## already added, from `screen_from` in canvas coordinates. The HUD flies it in as CreditChips.
## A load, a new game or the dev panel changes the Stores without it.
signal credits_gained(amount: int, screen_from: Vector2)

## Gear `id` (Gear) was bought from MOSS (TraderStock), or granted by the dev panel
## (Gear.grant). A load, or a stage that counts it owned, says nothing.
signal gear_fitted(id: String)

## Station good `id` (StationGoods: a plant, the bar, the lights) was bought from MOSS and is
## SRV-7's from today (StationGoods.record). A load says nothing.
signal station_goods_bought(id: String)

var _harvestable_nodes: Dictionary = {}  # Track ScrapNodes that can be harvested
var _registered_nodes: Dictionary = {}  # Track registered ScrapNodes and their callables

func register_resource_node(resource_node: ScrapNode) -> void:
	if not resource_node:
		return

	if _registered_nodes.has(resource_node):
		return

	var callable = func(can_harvest: bool):
		_on_resource_can_harvest_changed(resource_node, can_harvest)

	resource_node.can_harvest_changed.connect(callable)

	_registered_nodes[resource_node] = callable

	_cleanup_invalid_nodes()

func unregister_resource_node(resource_node: ScrapNode) -> void:
	if not resource_node:
		return

	if _registered_nodes.has(resource_node):
		var callable = _registered_nodes[resource_node]
		if resource_node.can_harvest_changed.is_connected(callable):
			resource_node.can_harvest_changed.disconnect(callable)

	_registered_nodes.erase(resource_node)
	_harvestable_nodes.erase(resource_node)
	_check_harvest_state()

func _on_resource_can_harvest_changed(resource_node: ScrapNode, can_harvest: bool) -> void:
	if can_harvest:
		_harvestable_nodes[resource_node] = true
	else:
		_harvestable_nodes.erase(resource_node)

	_check_harvest_state()


func _check_harvest_state() -> void:
	_cleanup_invalid_nodes()
	var can_harvest = not _harvestable_nodes.is_empty()
	harvest_available_changed.emit(can_harvest)

	action_message_changed.emit(harvest_prompt() if can_harvest else "")

## Prompt shown while scrap is harvestable. A full hold doesn't block harvesting
## (gems wait in space); the scrap callout says the hold is full.
func harvest_prompt() -> String:
	return action_prompt("HARVEST")

## "HARVEST" over "[SPACE]": what it does, then the bound action key on the line below.
## The prompt label centres each line, so the key sits under the middle of the word.
func action_prompt(verb: String) -> String:
	return key_prompt("action", verb)

## The same for any other action: "LIFT OFF" over "[UP]".
func key_prompt(action: String, verb: String) -> String:
	return "%s\n[%s]" % [verb, _key_label(action)]

## One line, for a terminal window's footer hint: "[SPACE] SKIP".
func inline_key_prompt(action: String, verb: String) -> String:
	return "[%s] %s" % [_key_label(action), verb]

## Several prompts side by side, each still word over key, centred in its own column.
## The prompt font is monospace, so padding with spaces lines the columns up.
func prompt_row(prompts: Array[String], gap := 3) -> String:
	var cols: Array = []
	var rows := 0
	for p in prompts:
		var lines := p.split("\n")
		var width := 0
		for line in lines:
			width = maxi(width, line.length())
		cols.append({"lines": lines, "width": width})
		rows = maxi(rows, lines.size())
	var out: PackedStringArray = []
	for r in rows:
		var cells: PackedStringArray = []
		for c in cols:
			var line: String = c["lines"][r] if r < c["lines"].size() else ""
			var pad: int = c["width"] - line.length()
			cells.append(" ".repeat(pad / 2) + line + " ".repeat(pad - pad / 2))
		out.append(" ".repeat(gap).join(cells))
	return "\n".join(out)

func _key_label(action: String) -> String:
	return Controls.label(action)

func _cleanup_invalid_nodes() -> void:
	for node in _harvestable_nodes.keys():
		if not is_instance_valid(node):
			_harvestable_nodes.erase(node)

	for node in _registered_nodes.keys():
		if not is_instance_valid(node):
			_registered_nodes.erase(node)

func is_harvest_available() -> bool:
	_cleanup_invalid_nodes()
	return not _harvestable_nodes.is_empty()
