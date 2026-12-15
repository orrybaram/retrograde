extends ScrapNode
class_name DebrisNode

## Dead plating in an orbital ring: cut it like scrap, for a block worth far less.
##
## It is scrap that never hides and never shines, until it is cut: then fragments fly to the
## ship as off any scrap. No Sweep needed to cut it (it was never
## passing for anything), no light-up, no sparkles, no readout and never a trophy
## (the lock brackets close on it like on any piece the ship can cut); and its
## cuts only crack off shards (GemData.junk_drops), so its block is worth a fraction of
## found scrap's. It keeps its own heavy-plating shape and mass, its "debris_nodes" group and
## its plain debris echo on the minimap. A crew beam never picks it (CrewShip.workable).

func _ready() -> void:
	kind = "Debris"
	# Nothing but the cut's own effects: with no material it never sparkles
	var cut_fx := SparkleParticles.new()
	cut_fx.name = "SparkleParticles"
	cut_fx.emitting = false
	add_child(cut_fx)
	super._ready()
	add_to_group("debris_nodes")

## Heavy dead plating: 0.08 to 11.25 against the ship's 3.0 (Debris1 at full size is the
## 11.25). Small chips still get shoved aside; a big slab barely moves and stops the ship.
const DENSITY := 0.0045
const MASS_CAP := 11.25
## The harvest cone's reach onto a slab, as a share of its drawn half-width.
const CONE_RADIUS_SHARE := 0.6

## Dev-only multiplier on debris density and cap, tuned from the dev panel's GRAVITY
## section. A real session never moves it off 1.0.
static var dev_mass_scale := 1.0

func _density() -> float:
	return DENSITY * dev_mass_scale

func _mass_range() -> Vector2:
	return Vector2(MASS_FLOOR, maxf(MASS_FLOOR, MASS_CAP * dev_mass_scale))

## Refit mass after `dev_mass_scale` moves.
func refresh_mass() -> void:
	if body != null:
		_fit_body_to_scale()

## Keep the scene's own slab (no shape is rolled, so nothing comes off RNG.rng), and give
## the root area a circle for the harvest cone to find, sized to the slab.
func _load_shape() -> void:
	shape_index = 0
	_shape_instance = get_node_or_null("Polygon2D") as Node2D
	if get_node_or_null("CollisionShape2D"):
		return
	var reach := 20.0
	var poly := _shape_instance as Polygon2D
	if poly:
		var r := 0.0
		for p in poly.polygon:
			r = maxf(r, (p * poly.scale).length())
		reach = maxf(reach, r * CONE_RADIUS_SHARE)
	var circle := CircleShape2D.new()
	circle.radius = reach
	var cshape := CollisionShape2D.new()
	cshape.name = "CollisionShape2D"
	cshape.shape = circle
	add_child(cshape)

func _hides_until_pinged() -> bool:
	return false

func _rolls_trophy() -> bool:
	return false

func _pulses_when_trophy() -> bool:
	return false

## Only shards, and few of them: debris is the floor of what a cut is worth.
func drops_for_hit(grade: HarvestTiming.Grade, final: bool) -> Array[String]:
	return GemData.junk_drops(grade, final, RNG.rng)

## Junk echoes as junk for as long as it is there.
func echoes_as_debris() -> bool:
	return not _is_depleted

## A Sweep over junk has found no scrap (the SHIP lesson waits for real scrap).
func on_swept() -> void:
	pass

func _register_with_minimap() -> void:
	_register_debris_echo()

func on_spawn() -> void:
	super.on_spawn()
	if not is_in_group("debris_nodes"):
		add_to_group("debris_nodes")

func on_despawn() -> void:
	if is_in_group("debris_nodes"):
		remove_from_group("debris_nodes")
	super.on_despawn()
