class_name Components

## The Components that turn up as Freight: each one's
## name, shape, Lug and mass, and how it lies in the world until it is found. A Component
## is ordinary Freight with a `component` id; it is delivered to SRV-7's Cradle, not to a
## Mount, and fitted there from SHIP.
##
## Like a Section, each outline is laid along its own x axis with the Lug on one end.
##
## Fitted, a Component is part of the ship: drawn on the hull, solid and
## heavy, in its one `place`. Its `fitted` form is cut down from the Freight one and laid
## out in the ship's own space (nose +x). A part that reaches aft of the hull's tail carries
## the engines back with it (Ship.aft_overhang).

## None yet: the Cargo Bay was the only one, and it went when towing replaced the hold
## (#257). The framework stays for the next - SRV-7's Cradle, the dock's FIT and STOW rows,
## the hull's fitted parts. A save naming an id not here loads as if it never had it.
const DATA := {}

static func exists(id: String) -> bool:
	return DATA.has(id)

## Make `f` into Component `id`. Call before it enters the tree (its shape is built then).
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

## Where Component `id` goes on the hull; each place takes one Component at a time.
static func place(id: String) -> String:
	return str(DATA.get(id, {}).get("place", ""))

## `id`'s outline once fitted, in the ship's space; empty for one that cannot be fitted.
static func fitted_outline(id: String) -> PackedVector2Array:
	return PackedVector2Array(_fitted(id).get("outline", []))

## What fitting `id` adds to the ship's own mass.
static func fitted_mass(id: String) -> float:
	return float(_fitted(id).get("mass", 0.0))

## The strap bands drawn across `id` once fitted, in the ship's space.
static func fitted_bands(id: String) -> Array:
	return _fitted(id).get("bands", [])

## The solid pieces drawn off `id`'s outline once fitted (a coupling, an engine block), in
## the ship's space. Not part of the collider.
static func fitted_fixtures(id: String) -> Array:
	return _fitted(id).get("fixtures", [])

## The furthest aft `id` reaches once fitted, outline and fixtures both (ship x); 0 for one
## that cannot be fitted.
static func fitted_tail(id: String) -> float:
	var tail := 0.0
	for p in fitted_outline(id):
		tail = minf(tail, p.x)
	for f in fitted_fixtures(id):
		tail = minf(tail, (f as Rect2).position.x)
	return tail

static func _fitted(id: String) -> Dictionary:
	return DATA.get(id, {}).get("fitted", {})

## `id`'s name as the station's menus show it.
static func label(id: String) -> String:
	return str(DATA.get(id, {}).get("label", id.to_upper()))

## How hard Component `id` holds when it is buried (Freight.pull_threshold).
static func pull_threshold(id: String) -> float:
	return DATA.get(id, {}).get("pull_threshold", Freight.DEFAULT_PULL_THRESHOLD)
