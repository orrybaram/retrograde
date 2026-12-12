extends RefCounted
class_name Progress

## The Progress ledger: every fact the player has earned, by kind, each one written through
## to a Store the moment it is marked. Nothing goes backwards: a fact, once marked, holds
## for the rest of the save, and play has no way to unmark one (`clear` is the dev panel's).
## A new game is a `fresh` ledger; a continue is `resumed` from the Store.
##
## GameState owns the ledger (`GameState.progress`). A bare ledger keeps its facts in
## memory; Main points the game's at the save file (`FileStore`).
##
## Adding a kind is one constant here, listed in KINDS.
##
## Ore regrowth and the Cradle are not kept here: a seam refills and a Component leaves the
## Cradle when it is fitted, and the ledger never takes anything back.

## Bodies the ship has flown into the inner orbit of, keyed by Planet.save_key(), in visit
## order. Each one holds a Record in the Log.
const VISITED_BODIES := "visited_bodies"
## Gates the Guide has named, keyed by Gate.save_key(). A Gate reads as `? ? ?` on the
## minimap until then (Unidentified).
const IDENTIFIED_GATES := "identified_gates"
## Wrecks UNIT-7 has named, keyed by HaulerWreck.save_key(). Unidentified until then, like
## a Gate.
const IDENTIFIED_WRECKS := "identified_wrecks"
## Automatons the player has met, keyed by NPCData.record_key() (e.g. "UNIT-7"). Meeting
## one earns its Record in the Log.
const MET_AUTOMATONS := "met_automatons"
## Gates the player has powered, keyed by Gate.save_key(). One powered Gate is one Module
## online, and a Module never goes back offline. Its `count` is the Titan Influence.
const POWERED_GATES := "powered_gates"
## Pieces of SRV-7 seated back in their Mounts, keyed by Sections id.
const SEATED_SECTIONS := "seated_sections"
## Components fitted to the ship from the Cradle, keyed by Components id.
const FITTED_COMPONENTS := "fitted_components"
## SRV-7's core has been cold-started: the station has power and
## UNIT-7 is awake. A single-key kind: `flag` it, and read it with `flagged`.
const CORE_STARTED := "core_started"
## Things the ship has read up close, keyed by Readout.key: each files a Record. Saved under its old name, from when a Sweep read them.
const READ_READOUTS := "swept_readouts"

## Sections of SRV-7 the ship has found, keyed by Sections id: one answered a Sweep up close,
## or answered its empty Mount's ping from far off (Mount.call_section). A found Section is
## on the minimap (SectionMinimapTarget) and has its line in the ship's log.
const FOUND_SECTIONS := "found_sections"

## Big derelicts the ship has boarded through their breach, keyed by BigDerelict.key. A
## boarded derelict stops pinging on the minimap.
const BOARDED_DERELICTS := "boarded_derelicts"
## Big derelicts the ship has been shown on its first flight up to them (DerelictApproach),
## keyed by BigDerelict.key.
const SEEN_DERELICTS := "seen_derelicts"
## Doors inside a derelict that have been opened, keyed by the door's id. An open door
## stays open.
const OPENED_DOORS := "opened_doors"
## Credit crates in a derelict's hold that have been opened and paid out, keyed
## `<derelict key>/crate_<x>_<y>` (Interior.crate_key). Each pays once.
const OPENED_CRATES := "opened_crates"
## Artifact containers towed out of a derelict through its breach (InteriorHost.leave), keyed
## by BigDerelict.key: from then on it is world Freight (ScrapBlock.tallow, saved with the
## rest), and the interior never puts it back in its hold.
const ARTIFACT_OUT := "artifact_out"
## Crates and cans towed out of a derelict through its breach (InteriorHost.leave), keyed as
## credit crates are (Interior.crate_key): out there they are scrap (ScrapBlock.make_crate),
## and the interior never puts them back in their hold.
const CRATES_OUT := "crates_out"
## Derelict computers whose logs have been read, keyed by BigDerelict.computer_key(). The
## first one's NAV LOG names the hauler down on Veld (HaulerWreck.heard).
const READ_COMPUTERS := "read_computers"

## Search areas the scope has closed, keyed by MinimapTarget.search_key(): the first time
## the thing was in scope range it was placed, and its `? ? ?` area leaves the chart for good.
const PINPOINTED := "pinpointed"

## Bodies the chart holds by sight, keyed by Planet.save_key(): any of the body's disc was
## in the game camera's view (Sightings). The chart starts black and fills in from these.
const SIGHTED_BODIES := "sighted_bodies"
## The ship has been out in the Void: from then on the chart draws it. A single-key kind.
const VOID_CHARTED := "void_charted"
## The player has opened the Log on its star chart. Until then, once something is on it
## (a found Section), a cue says which key opens it (ChartCue). A single-key kind.
const CHART_OPENED := "chart_opened"

## The pilot topped the prologue's day-2 tally at roll call (RollCall). A single-key kind.
const TOPPED_TALLY := "topped_tally"
## The storm hit SRV-7 (OddReturn.storm_hits): the pilot woke the robot at the derelict's
## console, UNIT-7 is awake from then on, and the crew channel is silent for good. The stage
## stays where it was until the pilot leaves the derelict (the aftermath sets POST_STORM,
## StormAftermath). A single-key kind.
const STORM_HIT := "storm_hit"
## The storm is set to come (OddReturn.storm_on): the shower builds on the way out to the
## derelict, the crew's STORM lines play inside it, and its console offers WAKE UNIT. Nothing
## in play marks it yet (day 3 no longer has the storm; it moves later in the story): only
## the dev panel's STORY: DAY 3 + STORM warp. A single-key kind.
const STORM_ARMED := "storm_armed"
## DAY_3's job is done (end_day_3): the next rest plays roll call and moves the story on to
## DAY_4. A single-key kind.
const DAY_3_DONE := "day_3_done"
## Day 3: Sweep's unknown signal has come up (OddReturn): the pilot set out toward Rook.
const SIGNAL_FOUND := "signal_found"
## Day 3: the pilot set a waypoint on the unknown signal on the chart (OddReturn.on_signal).
## Dalla flies out with them from then on, and a resumed day 3 puts the tracker back on it.
## A single-key kind.
const SIGNAL_PINNED := "signal_pinned"
## The first rest after the storm played its empty roll call (RollCall.run_empty): the
## pilot checked in and nobody answered. Once a save. A single-key kind.
const EMPTY_ROLL_CALL := "empty_roll_call"

## A block of good scrap (not debris) went in at SRV-7's cargo bay on the prologue's DAY_2:
## that stage's whole job (outcome_met). A single-key kind, under the name older saves have.
const SCRAP_DELIVERED := "trophy_delivered"

## The buried artifact went in at the cargo bay (BuriedArtifact). It no longer counts toward
## DAY_2 (the artifact isn't spawned for now); kept because older saves have it. A single-key
## kind.
const ARTIFACT_DELIVERED := "artifact_delivered"

## SRV-7's crew the pilot has heard on the channel, by callsign: each one's Record in the Log.
const MET_CREW := "met_crew"

## Ship gear bought from MOSS (TraderStock), keyed by Gear id. Ask Gear.owns, not this:
## an old save past the day a piece was needed counts it owned without it being here.
const OWNED_GEAR := "owned_gear"
## This save keeps its gear in OWNED_GEAR alone (a new game since the store sold gear): the
## stage never stands in for a purchase (Gear.by_stage). A single-key kind.
const GEAR_KEPT := "gear_kept"
## Station goods bought from MOSS (StationGoods: plants, the bar, the lights), one key per good
## as "<id>@<calendar day bought>". Ask StationGoods.owns and day_bought, not this.
const STATION_GOODS := "station_goods"
## Supplies bought off MOSS's carrier, any number of times (TraderStock.SUPPLY): one key per
## purchase, "<id>@<day>#<n>" (TraderStock.record_supply).
const SUPPLIES := "supplies"

## Chunks of the Veld Gate's ring let go of beside their own holes and drawn back in
## (GateHole), keyed by GateChunks id as a string. All four power the Gate (Gate.broken).
const FITTED_STONES := "fitted_stones"

## The junk plating round stone 2's boulder has been put out (GateRock.ensure_plating): once
## a save, so plating taken away is never put back. A single-key kind.
const ROCK_PLATING := "rock_plating"

## The ship has had the CALLOW's seed drawer (ScrapBlock.make_seeds) on its nose: earns the
## Record on it (Records.HAULER_STORES). A single-key kind.
const SEEDS_FOUND := "seeds_found"
## The seed drawer is out of the world for good, put by in SRV-7's bay (hold_seeds): its pod
## (CallowPod) never puts another out, and frees any copy an older row brings back. A
## single-key kind.
const SEEDS_HELD := "seeds_held"
## MOSS has the seeds, and the stone that held his hatch is the pilot's (TraderPage): he trades
## once, and while it is in no hole the stone is never lost (MossCarrier.ensure_stone). SEEDS_HELD
## stays set. A single-key kind.
const SEEDS_TRADED := "seeds_traded"

## Every kind the ledger keeps, in the order a Store reads and writes them. New kinds go on
## the end.
const KINDS: Array[String] = [
	VISITED_BODIES, IDENTIFIED_GATES, IDENTIFIED_WRECKS, MET_AUTOMATONS, POWERED_GATES,
	SEATED_SECTIONS, FITTED_COMPONENTS, CORE_STARTED, READ_READOUTS, FOUND_SECTIONS,
	BOARDED_DERELICTS, OPENED_DOORS, READ_COMPUTERS,
	PINPOINTED, SIGHTED_BODIES, VOID_CHARTED, CHART_OPENED, TOPPED_TALLY,
	STORM_HIT, EMPTY_ROLL_CALL, SCRAP_DELIVERED, ARTIFACT_DELIVERED,
	SIGNAL_FOUND, MET_CREW,
	SEEN_DERELICTS, STORM_ARMED, DAY_3_DONE, SIGNAL_PINNED, OPENED_CRATES,
	ARTIFACT_OUT, OWNED_GEAR, GEAR_KEPT, STATION_GOODS, SUPPLIES,
	FITTED_STONES, CRATES_OUT, ROCK_PLATING, SEEDS_FOUND, SEEDS_HELD,
	SEEDS_TRADED,
]

## Where the story stands. A new game opens on the prologue (DAY_1, a whole SRV-7 and a
## crew); DAY_4 is a routine day with nothing scripted yet; the storm (moved later than day
## 3, not yet placed) leaves the game POST_STORM, the restore loop. Kept by name, so stages
## can be added in the middle and old saves still read. Not a
## fact like the KINDS: it moves on (set_stage), and is kept in the Store under STAGE as
## the stage's name. A ledger with none kept - a save from before the prologue, or a bare
## ledger (tests, labs) - is POST_STORM, the game as it was before the prologue.
enum Stage { DAY_1, DAY_2, DAY_3, DAY_4, POST_STORM }
## The Store key the stage is kept under ([progress] prologue_stage in the save file).
const STAGE := "prologue_stage"
## What the pilot delivered at SRV-7's cargo bay on each prologue day, for roll call's tally
## (RollCall). Not a fact either: it counts up (record_delivery). Kept in the Store under
## TALLY as one "STAGE:stores:blocks" entry per day delivered on ([progress] prologue_tally).
const TALLY := "prologue_tally"
## How many scrap blocks the pilot has ever brought in to SRV-7 (record_delivery): what its
## containers show (ContainerLamps). A count, kept in the Store as one number.
const BANKED := "blocks_banked"
## The hard knocks the seed drawer had taken when the bay took it (hold_seeds). A count, kept in
## the Store as one number. Until then the drawer keeps its own (ScrapBlock.bumps).
const SEED_BUMPS := "seed_bumps"

var _store: Store
## kind -> {key: true}, each in the order it was marked.
var _facts := {}
var _stage := Stage.POST_STORM
## Stage name -> [stores, blocks] delivered on that prologue day.
var _tally := {}
var _banked := 0
var _seed_bumps := 0


## An empty ledger, as a new game starts, writing through to `store` (memory if none).
func _init(store: Store = null) -> void:
	_store = store if store else MemoryStore.new()
	for kind in KINDS:
		_facts[kind] = {}


## A new game's ledger: empty, writing to the same Store as this one. Its stage is
## POST_STORM until the new game sets it (Session.new_game).
func fresh() -> Progress:
	return Progress.new(_store)


## A continue's ledger: everything this one's Store holds, writing back to it.
func resumed() -> Progress:
	var ledger := Progress.new(_store)
	var held := _store.read()
	for kind in KINDS:
		for key in held.get(kind, PackedStringArray()):
			ledger._facts[kind][key] = true
	ledger._stage = stage_named(held.get(STAGE, PackedStringArray()))
	ledger._tally = tally_named(held.get(TALLY, PackedStringArray()))
	var banked: PackedStringArray = held.get(BANKED, PackedStringArray())
	ledger._banked = banked[0].to_int() if not banked.is_empty() else 0
	var bumps: PackedStringArray = held.get(SEED_BUMPS, PackedStringArray())
	ledger._seed_bumps = bumps[0].to_int() if not bumps.is_empty() else 0
	return ledger


## Where the story stands (Stage).
func stage() -> Stage:
	return _stage


## Whether the story is still in its prologue: any stage before POST_STORM (DAY_4 too).
func in_prologue() -> bool:
	return _stage != Stage.POST_STORM


## Moves the story to `to` and writes it through to the Store. A new game, the dev panel's
## warps, a rest (advance_after_rest) and the storm set it. Announced (EventBus.prologue_stage_changed)
## when it changes.
func set_stage(to: Stage) -> void:
	var changed := to != _stage
	_stage = to
	_store.write(STAGE, PackedStringArray([Stage.keys()[to]]))
	if changed:
		EventBus.prologue_stage_changed.emit(to)


## Whether the pilot has done what the stage they are on asks, so the story can move on:
## DAY_1 a block delivered, DAY_2 good scrap (a trophy)
## delivered, DAY_3 its salvage run ended (end_day_3). DAY_4 has no job yet. Days going by
## never do: the pilot can rest, die or be towed on any.
func outcome_met() -> bool:
	match _stage:
		Stage.DAY_1:
			return blocks_delivered(Stage.DAY_1) > 0
		Stage.DAY_2:
			return flagged(SCRAP_DELIVERED)
		Stage.DAY_3:
			return flagged(DAY_3_DONE)
	return false


## Day 3's job is done: the one hook that ends it. The next rest plays roll call and moves
## the story on to DAY_4 (advance_after_rest). The TALLOW's gate stone (chunk STONE_1) fitted
## back into the Veld Gate calls it (GateHole.seat); in older saves it was the stone going in
## at SRV-7's cargo bay. Only on DAY_3; returns whether this call is what marked it.
func end_day_3() -> bool:
	if _stage != Stage.DAY_3:
		return false
	return flag(DAY_3_DONE)


## The pilot rested (Rest): with the stage's job done (outcome_met) the story moves on to
## the next. Returns whether it moved. A death or a tow never calls this.
func advance_after_rest() -> bool:
	if not outcome_met():
		return false
	set_stage((_stage + 1) as Stage)
	return true


## A block is going in at SRV-7's cargo bay (ScrapIntake.seat): good scrap on DAY_2 is that
## stage's job done. An artifact is noted too (ARTIFACT_DELIVERED), though no day waits on it.
func record_block(scrap: bool, artifact := false) -> void:
	if artifact:
		flag(ARTIFACT_DELIVERED)
	if scrap and _stage == Stage.DAY_2:
		flag(SCRAP_DELIVERED)


## A ScrapBlock worth `value` was let go of into SRV-7's cargo bay (ScrapIntake.seat): in the
## prologue it counts toward today's tally, written through. After it, only the blocks are
## counted (blocks_banked).
func record_delivery(value: int) -> void:
	_banked += 1
	_store.write(BANKED, banked_keys())
	if not in_prologue():
		return
	var key: String = Stage.keys()[_stage]
	var row: Array = _tally.get(key, [0, 0])
	_tally[key] = [int(row[0]) + maxi(value, 0), int(row[1]) + 1]
	_store.write(TALLY, tally_keys())


## Every block the pilot has ever brought in.
func blocks_banked() -> int:
	return _banked


func banked_keys() -> PackedStringArray:
	return PackedStringArray([str(_banked)])


## The seed drawer is in SRV-7's bay (ScrapIntake), having taken `bumps` hard knocks on the way.
## The count first: a drawer held always has its own.
func hold_seeds(bumps: int) -> void:
	_seed_bumps = maxi(bumps, 0)
	_store.write(SEED_BUMPS, seed_bump_keys())
	flag(SEEDS_HELD)


## How many hard knocks the seed drawer in the bay took on its way there (SEEDS_HELD); 0 while
## it isn't there.
func seed_bumps() -> int:
	return _seed_bumps if flagged(SEEDS_HELD) else 0


func seed_bump_keys() -> PackedStringArray:
	return PackedStringArray([str(_seed_bumps)])


## Stores the pilot delivered on prologue day `on` (Stage).
func delivered(on: Stage) -> int:
	return int(_tally.get(Stage.keys()[on], [0, 0])[0])


## Blocks the pilot delivered on prologue day `on` (Stage).
func blocks_delivered(on: Stage) -> int:
	return int(_tally.get(Stage.keys()[on], [0, 0])[1])


## Stores the pilot delivered over the whole prologue.
func delivered_total() -> int:
	var total := 0
	for row in _tally.values():
		total += int(row[0])
	return total


## The tally as the Store keeps it: "DAY_1:stores:blocks", one per day, in Stage order.
func tally_keys() -> PackedStringArray:
	var out := PackedStringArray()
	for key in Stage.keys():
		if _tally.has(key):
			out.append("%s:%d:%d" % [key, _tally[key][0], _tally[key][1]])
	return out


## The tally a Store's `keys` hold (tally_keys); entries it can't read are skipped.
static func tally_named(keys: PackedStringArray) -> Dictionary:
	var out := {}
	for entry in keys:
		var parts := entry.split(":")
		if parts.size() != 3 or not parts[0] in Stage.keys():
			continue
		out[parts[0]] = [parts[1].to_int(), parts[2].to_int()]
	return out


## The Stage a Store's `keys` name: POST_STORM when they name none (a save from before the
## prologue).
static func stage_named(keys: PackedStringArray) -> Stage:
	if keys.is_empty():
		return Stage.POST_STORM
	var at := Stage.keys().find(keys[0])
	return Stage.POST_STORM if at < 0 else at as Stage


## Marks `key` as holding for `kind` and writes the kind through to the Store. Returns
## true when this call is what marked it; a fact already held is left as it is. A new fact
## is announced (EventBus.progress_marked).
func mark(kind: String, key: String) -> bool:
	var facts: Dictionary = _facts[kind]
	if key == "" or facts.has(key):
		return false
	facts[key] = true
	_store.write(kind, list(kind))
	EventBus.progress_marked.emit(kind, key)
	return true


func holds(kind: String, key: String) -> bool:
	return _facts[kind].has(key)


## Every key marked for `kind`, oldest first. A copy: changing it changes nothing here.
func list(kind: String) -> PackedStringArray:
	return PackedStringArray(_facts[kind].keys())


## How many keys `kind` holds, without copying them: the Titan Influence reads it often.
func count(kind: String) -> int:
	return _facts[kind].size()


## Marks a single-key kind (a fact with nothing to key it by, like CORE_STARTED): its one
## key is the kind's own name. Returns true when this call is what marked it.
func flag(kind: String) -> bool:
	return mark(kind, kind)


## Whether a single-key kind has been marked (`flag`).
func flagged(kind: String) -> bool:
	return holds(kind, kind)


## Takes one fact back (`key` of `kind`) and writes the kind through. Returns whether it was
## held. Only for the dev panel (resetting the derelict, taking a station good back off SRV-7)
## and the storm wrecking SRV-7 (GameState.wreck_station): nothing else in play calls it.
func unmark(kind: String, key: String) -> bool:
	var facts: Dictionary = _facts[kind]
	if not facts.has(key):
		return false
	facts.erase(key)
	_store.write(kind, list(kind))
	return true


## Takes every fact of `kind` back and writes the empty kind through. The one way
## backwards, and only for the dev panel (unmapping the chart): play never calls it.
func clear(kind: String) -> void:
	_facts[kind] = {}
	_store.write(kind, PackedStringArray())


## Where a ledger's facts are kept between sessions. `read` gives kind -> keys for every
## kind it holds; `write` replaces one kind's keys.
class Store extends RefCounted:
	func read() -> Dictionary:
		return {}

	func write(_kind: String, _keys: PackedStringArray) -> void:
		pass


## Keeps the facts in memory: a ledger for tests, and for anything that must never touch
## the player's save.
class MemoryStore extends Store:
	var _held := {}

	func read() -> Dictionary:
		return _held.duplicate(true)

	func write(kind: String, keys: PackedStringArray) -> void:
		_held[kind] = keys.duplicate()


## Keeps the facts in the save file at `path`, each kind where saves before the ledger
## already kept it, so an old save loads with its facts intact. Like the old
## per-kind writes, a write with no save yet does nothing: a facts-only file would enable
## CONTINUE, and the next full Save.save() writes the ledger (`put`).
class FileStore extends Store:
	## kind -> [section, key] in the save file, for the kinds saves kept before the ledger.
	## Any other kind is kept under [progress] by its own name.
	const WHERE := {
		VISITED_BODIES: ["visited", "planets"],
		IDENTIFIED_GATES: ["gates", "identified"],
		IDENTIFIED_WRECKS: ["finds", "identified_wrecks"],
		MET_AUTOMATONS: ["automatons", "met"],
		POWERED_GATES: ["gates", "powered"],
		SEATED_SECTIONS: ["sections", "seated"],
		FITTED_COMPONENTS: ["sections", "fitted"],
		CORE_STARTED: ["sections", "core_started"],
	}
	## Single-key kinds that saves before the ledger kept as a bool rather than a list.
	const BOOLS: Array[String] = [CORE_STARTED]

	## Writes `keys` for `kind` into `cfg`, for Save.save() to carry the ledger over.
	static func put(cfg: ConfigFile, kind: String, keys: PackedStringArray) -> void:
		var at := _where(kind)
		if kind in BOOLS:
			cfg.set_value(at[0], at[1], not keys.is_empty())
		else:
			cfg.set_value(at[0], at[1], keys)

	## The keys `cfg` holds for `kind`: none when it keeps nothing there (an older save).
	static func take(cfg: ConfigFile, kind: String) -> PackedStringArray:
		var at := _where(kind)
		var v: Variant = cfg.get_value(at[0], at[1], PackedStringArray())
		if kind in BOOLS:
			return PackedStringArray([kind]) if v is bool and v else PackedStringArray()
		if v is PackedStringArray or v is Array:
			return PackedStringArray(v)
		return PackedStringArray()

	static func _where(kind: String) -> Array:
		return WHERE.get(kind, ["progress", kind])

	var _path: String

	## `path` is the save file: Main hands it Playtest.save_path().
	func _init(path: String) -> void:
		_path = path

	func read() -> Dictionary:
		var cfg := ConfigFile.new()
		if cfg.load(_path) != OK:
			return {}
		var held := {}
		for kind in KINDS:
			held[kind] = take(cfg, kind)
		held[STAGE] = take(cfg, STAGE)
		held[TALLY] = take(cfg, TALLY)
		held[BANKED] = take(cfg, BANKED)
		held[SEED_BUMPS] = take(cfg, SEED_BUMPS)
		return held

	func write(kind: String, keys: PackedStringArray) -> void:
		var cfg := ConfigFile.new()
		if cfg.load(_path) != OK:
			return
		put(cfg, kind, keys)
		cfg.save(_path)
