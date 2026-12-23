extends RefCounted
class_name Progress

const VISITED_BODIES := "visited_bodies"
const IDENTIFIED_GATES := "identified_gates"
const IDENTIFIED_WRECKS := "identified_wrecks"
const MET_AUTOMATONS := "met_automatons"
const POWERED_GATES := "powered_gates"
const SEATED_SECTIONS := "seated_sections"
const FITTED_COMPONENTS := "fitted_components"
const CORE_STARTED := "core_started"
const READ_READOUTS := "swept_readouts"

const FOUND_SECTIONS := "found_sections"

const BOARDED_DERELICTS := "boarded_derelicts"
const SEEN_DERELICTS := "seen_derelicts"
const OPENED_DOORS := "opened_doors"
const OPENED_CRATES := "opened_crates"
const ARTIFACT_OUT := "artifact_out"
const CRATES_OUT := "crates_out"
const READ_COMPUTERS := "read_computers"

const PINPOINTED := "pinpointed"

const SIGHTED_BODIES := "sighted_bodies"
const VOID_CHARTED := "void_charted"
const BELT_CHARTED := "belt_charted"
const CHART_OPENED := "chart_opened"

const BEAT_DALLA := "topped_tally"
const STORM_HIT := "storm_hit"
const STORM_ARMED := "storm_armed"
const TALLOW_DONE := "day_3_done"
const JOB_TOLD := "job_told"
const SIGNAL_FOUND := "signal_found"
const TALLOW_EARLY := "tallow_early"
const SIGNAL_PINNED := "signal_pinned"
const EMPTY_ROLL_CALL := "empty_roll_call"

const SCRAP_DELIVERED := "trophy_delivered"

const ARTIFACT_DELIVERED := "artifact_delivered"

const MET_CREW := "met_crew"

const OWNED_GEAR := "owned_gear"
const GEAR_KEPT := "gear_kept"
const STATION_GOODS := "station_goods"
const SUPPLIES := "supplies"

const FITTED_STONES := "fitted_stones"

const SEEDS_FOUND := "seeds_found"
const SEEDS_HELD := "seeds_held"
const SEEDS_TRADED := "seeds_traded"
const CREW_HEARD := "crew_heard"
const CREW_OFFERED := "crew_offered"

const SERVICE_KEY := "manual_disc"

const BAY_LOOKED := "bay_looked"

const SALVAGE_TAUGHT := "salvage_taught"
const MANUAL_MARKED := "manual_marked"
const MARKS_SEEN := "marks_seen"

const MOSS_ASKED := "moss_asked"
const MOSS_MET := "moss_met"
const MOSS_HAILED := "moss_hailed"
const GLOBE_PARTS_IN := "globe_parts_in"
const GLOBE_PARTS_UP := "globe_parts_up"

const KINDS: Array[String] = [
	VISITED_BODIES, IDENTIFIED_GATES, IDENTIFIED_WRECKS, MET_AUTOMATONS, POWERED_GATES,
	SEATED_SECTIONS, FITTED_COMPONENTS, CORE_STARTED, READ_READOUTS, FOUND_SECTIONS,
	BOARDED_DERELICTS, OPENED_DOORS, READ_COMPUTERS,
	PINPOINTED, SIGHTED_BODIES, VOID_CHARTED, BELT_CHARTED, CHART_OPENED, BEAT_DALLA,
	STORM_HIT, EMPTY_ROLL_CALL, SCRAP_DELIVERED, ARTIFACT_DELIVERED,
	SIGNAL_FOUND, MET_CREW,
	SEEN_DERELICTS, STORM_ARMED, TALLOW_DONE, SIGNAL_PINNED, OPENED_CRATES,
	ARTIFACT_OUT, OWNED_GEAR, GEAR_KEPT, STATION_GOODS, SUPPLIES,
	FITTED_STONES, CRATES_OUT, SEEDS_FOUND, SEEDS_HELD,
	SEEDS_TRADED, JOB_TOLD,
	TALLOW_EARLY, CREW_HEARD, CREW_OFFERED,
	SERVICE_KEY, BAY_LOOKED, BUOYS_SEEN,
	SALVAGE_TAUGHT, MANUAL_MARKED, MOSS_ASKED, MOSS_MET, MOSS_HAILED,
	GLOBE_PARTS_IN, GLOBE_PARTS_UP,
	MARKS_SEEN,
]

# Saved by name: renaming one breaks old saves.
enum Stage { DAY_1, JOB, ORDINARY, HEADING, REMIND, STONE_OUT, OPEN, POST_STORM }
const STAGE := "prologue_stage"
const OLD_DAYS := {"DAY_2": Stage.ORDINARY, "DAY_3": Stage.HEADING, "DAY_4": Stage.OPEN}
const OLD_DAY_GEAR := {"DAY_3": ["boost_rig"], "DAY_4": ["boost_rig", "big_cell"]}
const TALLY := "prologue_tally"
const TODAY := "TODAY"
const BEFORE := "BEFORE"
const BANKED := "blocks_banked"
const SEED_BUMPS := "seed_bumps"
const BUOYS_SEEN := "buoys_seen"

var _store: Store
var _facts := {}
var _stage := Stage.POST_STORM
var _tally := {}
var _banked := 0
var _seed_bumps := 0


func _init(store: Store = null) -> void:
	_store = store if store else MemoryStore.new()
	for kind in KINDS:
		_facts[kind] = {}


func fresh() -> Progress:
	return Progress.new(_store)


func resumed() -> Progress:
	var ledger := Progress.new(_store)
	var held := _store.read()
	for kind in KINDS:
		for key in held.get(kind, PackedStringArray()):
			ledger._facts[kind][key] = true
	var at: PackedStringArray = held.get(STAGE, PackedStringArray())
	ledger._stage = stage_named(at)
	if not at.is_empty() and OLD_DAYS.has(at[0]):
		ledger._settle_old_day(at[0])
	ledger._tally = tally_named(held.get(TALLY, PackedStringArray()), at[0] if not at.is_empty() else "")
	var banked: PackedStringArray = held.get(BANKED, PackedStringArray())
	ledger._banked = banked[0].to_int() if not banked.is_empty() else 0
	var bumps: PackedStringArray = held.get(SEED_BUMPS, PackedStringArray())
	ledger._seed_bumps = bumps[0].to_int() if not bumps.is_empty() else 0
	return ledger


func _settle_old_day(day: String) -> void:
	if not flagged(GEAR_KEPT):
		for id in OLD_DAY_GEAR.get(day, []):
			_facts[OWNED_GEAR][id] = true
		_store.write(OWNED_GEAR, list(OWNED_GEAR))
	if day == "DAY_4":
		for kind in [SIGNAL_FOUND, TALLOW_DONE]:
			_facts[kind][kind] = true
			_store.write(kind, list(kind))
	elif day == "DAY_3" and flagged(SIGNAL_FOUND):
		_stage = Stage.STONE_OUT if count(ARTIFACT_OUT) > 0 else Stage.REMIND


func stage() -> Stage:
	return _stage


func in_prologue() -> bool:
	return _stage != Stage.POST_STORM


func crew_about() -> bool:
	return in_prologue() and not flagged(STORM_HIT)


func on_tallow_job() -> bool:
	return _stage in [Stage.HEADING, Stage.REMIND, Stage.STONE_OUT]


func set_stage(to: Stage) -> void:
	var changed := to != _stage
	_stage = to
	_store.write(STAGE, PackedStringArray([Stage.keys()[to]]))
	if changed:
		EventBus.prologue_stage_changed.emit(to)


func outcome_met() -> bool:
	if _stage == Stage.DAY_1:
		return blocks_today() > 0
	return on_tallow_job() and flagged(TALLOW_DONE)


func finish_tallow() -> bool:
	return in_prologue() and flag(TALLOW_DONE)


func start_day(to: Stage) -> void:
	if _tally.has(TODAY):
		var was: Array = _tally.get(BEFORE, [0, 0])
		_tally[BEFORE] = [was[0] + _tally[TODAY][0], was[1] + _tally[TODAY][1]]
		_tally.erase(TODAY)
		_store.write(TALLY, tally_keys())
	set_stage(to)


func record_artifact() -> void:
	flag(ARTIFACT_DELIVERED)


func record_delivery(value: int) -> void:
	_banked += 1
	_store.write(BANKED, banked_keys())
	if not in_prologue():
		return
	var row: Array = _tally.get(TODAY, [0, 0])
	_tally[TODAY] = [int(row[0]) + maxi(value, 0), int(row[1]) + 1]
	_store.write(TALLY, tally_keys())


func blocks_banked() -> int:
	return _banked


func banked_keys() -> PackedStringArray:
	return PackedStringArray([str(_banked)])


func hold_seeds(bumps: int) -> void:
	_seed_bumps = maxi(bumps, 0)
	_store.write(SEED_BUMPS, seed_bump_keys())
	flag(SEEDS_HELD)


func seed_bumps() -> int:
	return _seed_bumps if flagged(SEEDS_HELD) else 0


func seed_bump_keys() -> PackedStringArray:
	return PackedStringArray([str(_seed_bumps)])


func delivered_today() -> int:
	return int(_tally.get(TODAY, [0, 0])[0])


func blocks_today() -> int:
	return int(_tally.get(TODAY, [0, 0])[1])


func delivered_total() -> int:
	var total := 0
	for row in _tally.values():
		total += int(row[0])
	return total


func tally_keys() -> PackedStringArray:
	var out := PackedStringArray()
	for key in [TODAY, BEFORE]:
		if _tally.has(key):
			out.append("%s:%d:%d" % [key, _tally[key][0], _tally[key][1]])
	return out


static func tally_named(keys: PackedStringArray, stage_name := "") -> Dictionary:
	var out := {}
	for entry in keys:
		var parts := entry.split(":")
		if parts.size() != 3 or not (parts[0] in [TODAY, BEFORE, "DAY_1"] or OLD_DAYS.has(parts[0])):
			continue
		var key := TODAY if parts[0] in [TODAY, stage_name] else BEFORE
		var row: Array = out.get(key, [0, 0])
		out[key] = [row[0] + parts[1].to_int(), row[1] + parts[2].to_int()]
	return out


static func stage_named(keys: PackedStringArray) -> Stage:
	if keys.is_empty():
		return Stage.POST_STORM
	if OLD_DAYS.has(keys[0]):
		return OLD_DAYS[keys[0]]
	var at := Stage.keys().find(keys[0])
	return Stage.POST_STORM if at < 0 else at as Stage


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


func list(kind: String) -> PackedStringArray:
	return PackedStringArray(_facts[kind].keys())


func count(kind: String) -> int:
	return _facts[kind].size()


func flag(kind: String) -> bool:
	return mark(kind, kind)


func flagged(kind: String) -> bool:
	return holds(kind, kind)


func unmark(kind: String, key: String) -> bool:
	var facts: Dictionary = _facts[kind]
	if not facts.has(key):
		return false
	facts.erase(key)
	_store.write(kind, list(kind))
	return true


func clear(kind: String) -> void:
	_facts[kind] = {}
	_store.write(kind, PackedStringArray())

class Store extends RefCounted:
	func read() -> Dictionary:
		return {}

	func write(_kind: String, _keys: PackedStringArray) -> void:
		pass

class MemoryStore extends Store:
	var _held := {}

	func read() -> Dictionary:
		return _held.duplicate(true)

	func write(kind: String, keys: PackedStringArray) -> void:
		_held[kind] = keys.duplicate()

class FileStore extends Store:
	# Save-file keys: changing one breaks old saves.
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
	const BOOLS: Array[String] = [CORE_STARTED]

	static func put(cfg: ConfigFile, kind: String, keys: PackedStringArray) -> void:
		var at := _where(kind)
		if kind in BOOLS:
			cfg.set_value(at[0], at[1], not keys.is_empty())
		else:
			cfg.set_value(at[0], at[1], keys)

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
