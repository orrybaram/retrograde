extends Resource
class_name EncounterTable

@export var entries: Array[EncounterDef] = []

@export_range(0.0, 1.0) var chance_per_cell: float = 1.0

@export var min_per_cell: int = 0
@export var max_per_cell: int = 2

func roll_count(rng: RandomNumberGenerator) -> int:
	if rng.randf() >= chance_per_cell:
		return 0
	return rng.randi_range(min_per_cell, max_per_cell)

func eligible(radius: float) -> Array[EncounterDef]:
	var out: Array[EncounterDef] = []
	for def in entries:
		if def and def.weight > 0.0 and def.fits(radius):
			out.append(def)
	return out

# Always draws exactly one number, or the rest of the cell shifts.
func pick(rng: RandomNumberGenerator, radius: float) -> EncounterDef:
	var choices := eligible(radius)
	var total := 0.0
	for def in choices:
		total += def.weight
	var roll := rng.randf() * total
	for def in choices:
		roll -= def.weight
		if roll <= 0.0:
			return def
	return null
