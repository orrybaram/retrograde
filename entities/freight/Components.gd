class_name Components

const DATA := {}

static func exists(id: String) -> bool:
	return DATA.has(id)

static func apply(f: Freight, id: String) -> void:
	if not DATA.has(id):
		return
	var d: Dictionary = DATA[id]
	f.component = id
	f.label = d["label"]
	f.mass = d["mass"]
	f.outline = PackedVector2Array(d["outline"])
	f.lug_position = d["lug_position"]
	f.lug_facing = d["lug_facing"]
	f.art = d["art"]
	f.pull_time = d.get("pull_time", Freight.PULL_TIME)
	f.answer_range = d.get("answer_range", 0.0)
	f.answers_needs_power = d.get("needs_power", false)

static func place(id: String) -> String:
	return str(DATA.get(id, {}).get("place", ""))

static func fitted_outline(id: String) -> PackedVector2Array:
	return PackedVector2Array(_fitted(id).get("outline", []))

static func fitted_mass(id: String) -> float:
	return float(_fitted(id).get("mass", 0.0))

static func fitted_bands(id: String) -> Array:
	return _fitted(id).get("bands", [])

static func fitted_fixtures(id: String) -> Array:
	return _fitted(id).get("fixtures", [])

static func fitted_tail(id: String) -> float:
	var tail := 0.0
	for p in fitted_outline(id):
		tail = minf(tail, p.x)
	for f in fitted_fixtures(id):
		tail = minf(tail, (f as Rect2).position.x)
	return tail

static func _fitted(id: String) -> Dictionary:
	return DATA.get(id, {}).get("fitted", {})

static func label(id: String) -> String:
	return str(DATA.get(id, {}).get("label", id.to_upper()))

static func pull_threshold(id: String) -> float:
	return DATA.get(id, {}).get("pull_threshold", Freight.DEFAULT_PULL_THRESHOLD)
