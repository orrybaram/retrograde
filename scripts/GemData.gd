extends RefCounted
class_name GemData

enum Tier { SHARD, GEM, CRYSTAL, ARTIFACT }

const TIERS := {
	Tier.SHARD:    {"item_id": "shard",    "display_name": "Shard",    "value": 2,   "space": 1},
	Tier.GEM:      {"item_id": "gem",      "display_name": "Gem",      "value": 7,   "space": 1},
	Tier.CRYSTAL:  {"item_id": "crystal",  "display_name": "Crystal",  "value": 18,  "space": 2},
	Tier.ARTIFACT: {"item_id": "artifact", "display_name": "Artifact", "value": 40,  "space": 3},
}

const ROLL_WEIGHTS := {Tier.SHARD: 92, Tier.GEM: 6, Tier.CRYSTAL: 1, Tier.ARTIFACT: 1}
const PERFECT_ROLL_WEIGHTS := {Tier.SHARD: 87, Tier.GEM: 11, Tier.CRYSTAL: 1, Tier.ARTIFACT: 1}
const TROPHY_ROLL_WEIGHTS := {Tier.GEM: 60, Tier.CRYSTAL: 33, Tier.ARTIFACT: 7}
const TROPHY_PERFECT_ROLL_WEIGHTS := {Tier.GEM: 48, Tier.CRYSTAL: 43, Tier.ARTIFACT: 9}

const CHIP_MIN := 1
const CHIP_MAX := 2
const BREAK_MIN := 5
const BREAK_MAX := 6
const PERFECT_CHIP_BONUS := 1
const PERFECT_BREAK_BONUS := 1
const TROPHY_BREAK_BONUS := 2
const JUNK_BREAK_MIN := 2
const JUNK_BREAK_MAX := 4
const JUNK_PERFECT_BONUS := 1

const HULL_ROLL_WEIGHTS := {Tier.SHARD: 77, Tier.GEM: 21, Tier.CRYSTAL: 2}
const HULL_PERFECT_ROLL_WEIGHTS := {Tier.SHARD: 68, Tier.GEM: 28, Tier.CRYSTAL: 4}
const HULL_CHIP_MIN := 2
const HULL_CHIP_MAX := 3
const HULL_BREAK_MIN := 6
const HULL_BREAK_MAX := 8
const HULL_PERFECT_BONUS := 1

const ORE_ROLL_WEIGHTS := {Tier.SHARD: 25, Tier.GEM: 50, Tier.CRYSTAL: 23, Tier.ARTIFACT: 2}
const RICH_ROLL_WEIGHTS := {Tier.GEM: 45, Tier.CRYSTAL: 45, Tier.ARTIFACT: 10}
const ORE_CHIP_MIN := 2
const ORE_CHIP_MAX := 4
const ORE_BREAK_MIN := 6
const ORE_BREAK_MAX := 9
const ORE_PERFECT_CHIP_BONUS := 1
const ORE_PERFECT_BREAK_BONUS := 2

static func drops_for_hit(grade: HarvestTiming.Grade, final: bool, trophy: bool, rng: RandomNumberGenerator) -> Array[String]:
	var perfect := grade == HarvestTiming.Grade.PERFECT
	var count: int
	if final:
		count = rng.randi_range(BREAK_MIN, BREAK_MAX)
		if perfect:
			count += PERFECT_BREAK_BONUS
		if trophy:
			count += TROPHY_BREAK_BONUS
	else:
		count = rng.randi_range(CHIP_MIN, CHIP_MAX)
		if perfect:
			count += PERFECT_CHIP_BONUS
	var drops: Array[String] = []
	for i in count:
		drops.append(roll(grade, trophy, rng))
	return drops

static func junk_drops(grade: HarvestTiming.Grade, final: bool, rng: RandomNumberGenerator) -> Array[String]:
	var count := rng.randi_range(JUNK_BREAK_MIN, JUNK_BREAK_MAX) if final else 1
	if grade == HarvestTiming.Grade.PERFECT:
		count += JUNK_PERFECT_BONUS
	var drops: Array[String] = []
	for i in count:
		drops.append(item_id(Tier.SHARD))
	return drops

static func hull_drops(grade: HarvestTiming.Grade, final: bool, rng: RandomNumberGenerator) -> Array[String]:
	var perfect := grade == HarvestTiming.Grade.PERFECT
	var count := rng.randi_range(HULL_BREAK_MIN, HULL_BREAK_MAX) if final else rng.randi_range(HULL_CHIP_MIN, HULL_CHIP_MAX)
	if perfect:
		count += HULL_PERFECT_BONUS
	var drops: Array[String] = []
	for i in count:
		if perfect or grade == HarvestTiming.Grade.GOOD:
			drops.append(item_id(_weighted(HULL_PERFECT_ROLL_WEIGHTS if perfect else HULL_ROLL_WEIGHTS, rng)))
		else:
			drops.append(item_id(Tier.SHARD))
	return drops

static func roll(grade: HarvestTiming.Grade, trophy: bool, rng: RandomNumberGenerator) -> String:
	match grade:
		HarvestTiming.Grade.PERFECT:
			return item_id(_weighted(TROPHY_PERFECT_ROLL_WEIGHTS if trophy else PERFECT_ROLL_WEIGHTS, rng))
		HarvestTiming.Grade.GOOD:
			return item_id(_weighted(TROPHY_ROLL_WEIGHTS if trophy else ROLL_WEIGHTS, rng))
	return item_id(Tier.SHARD)

static func ore_drops(grade: HarvestTiming.Grade, final: bool, rich: bool, rng: RandomNumberGenerator) -> Array[String]:
	var perfect := grade == HarvestTiming.Grade.PERFECT
	var count: int
	if final:
		count = rng.randi_range(ORE_BREAK_MIN, ORE_BREAK_MAX) + (ORE_PERFECT_BREAK_BONUS if perfect else 0)
	else:
		count = rng.randi_range(ORE_CHIP_MIN, ORE_CHIP_MAX) + (ORE_PERFECT_CHIP_BONUS if perfect else 0)
	var drops: Array[String] = []
	for i in count:
		drops.append(ore_roll(grade, rich, rng))
	return bump_best(drops) if perfect else drops

static func ore_roll(grade: HarvestTiming.Grade, rich: bool, rng: RandomNumberGenerator) -> String:
	if grade == HarvestTiming.Grade.LATE or grade == HarvestTiming.Grade.OVERLOAD:
		return item_id(Tier.SHARD)
	var weights := RICH_ROLL_WEIGHTS if rich else ORE_ROLL_WEIGHTS
	if grade == HarvestTiming.Grade.PERFECT and rich:
		return item_id(maxi(_weighted(weights, rng), _weighted(weights, rng)))
	return item_id(_weighted(weights, rng))

static func bump_best(ids: Array[String]) -> Array[String]:
	if ids.is_empty():
		return ids
	var best := 0
	for i in ids.size():
		if tier_of(ids[i]) > tier_of(ids[best]):
			best = i
	ids[best] = item_id(mini(tier_of(ids[best]) + 1, Tier.ARTIFACT) as Tier)
	return ids

static func _weighted(weights: Dictionary, rng: RandomNumberGenerator) -> Tier:
	var total := 0
	for w in weights.values():
		total += w
	var pick := rng.randi_range(1, total)
	for tier in weights:
		pick -= weights[tier]
		if pick <= 0:
			return tier
	return Tier.SHARD

static func item_id(tier: Tier) -> String:
	return TIERS[tier]["item_id"]

static func tier_of(id: String) -> int:
	for tier in TIERS:
		if TIERS[tier]["item_id"] == id:
			return tier
	return -1

static func is_gem(id: String) -> bool:
	return tier_of(id) >= 0

static func _field(id: String, key: String, fallback: Variant) -> Variant:
	var tier := tier_of(id)
	return TIERS[tier][key] if tier >= 0 else fallback

static func value_of(id: String) -> int:
	return _field(id, "value", 0)

static func space_of(id: String) -> int:
	return _field(id, "space", 1)

static func display_name(id: String) -> String:
	return _field(id, "display_name", id.capitalize())

static func color_of(id: String) -> Color:
	match tier_of(id):
		Tier.SHARD: return Colors.GEM_SHARD
		Tier.GEM: return Colors.GEM_GEM
		Tier.CRYSTAL: return Colors.GEM_CRYSTAL
		Tier.ARTIFACT: return Colors.GEM_ARTIFACT
	return Colors.PRIMARY

static func best_of(ids: Array) -> String:
	var best := ""
	for id in ids:
		if tier_of(id) > tier_of(best):
			best = id
	return best

static func ids_value(ids: Array) -> int:
	var total := 0
	for id in ids:
		total += value_of(str(id))
	return total

static func hold_value(items: Dictionary) -> int:
	var total := 0
	for id in items:
		total += value_of(id) * int(items[id])
	return total
