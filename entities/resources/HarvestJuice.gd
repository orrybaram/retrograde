extends RefCounted
class_name HarvestJuice

## The weight of a harvest hit, scaled by the best gem dropped, timing grade, and whether the
## hit was the last: cut() for scrap, play_at() for an ore seam.

## hitstop: seconds of near-frozen time. shake: camera multiplier.
const TIER_JUICE := {
	"shard":    {"hitstop": 0.0,  "shake": 0.5},
	"gem":      {"hitstop": 0.03, "shake": 0.9},
	"crystal":  {"hitstop": 0.07, "shake": 1.6},
	"artifact": {"hitstop": 0.14, "shake": 3.0},
}
const PERFECT_HITSTOP_BONUS := 0.05
const FINAL_HITSTOP_BONUS := 0.04
const HITSTOP_TIME_SCALE := 0.05

static var _hitstop_restore := -1.0

## A cut on scrap. The piece itself does most of the showing (ScrapCutFx), so this is only the
## weight: a short freeze on every cut, one nudge of the camera the way the cut went, and a
## small ring on a PERFECT.
const CUT_HITSTOP := {
	HarvestTiming.Grade.GOOD: 0.035, HarvestTiming.Grade.PERFECT: 0.06,
	HarvestTiming.Grade.LATE: 0.02, HarvestTiming.Grade.OVERLOAD: 0.02,
}
const LAST_CUT_HITSTOP := 0.08
const CUT_KICK := 60.0
const LAST_CUT_KICK := 85.0
const CUT_RING := 26.0

static func cut(ship: Ship, scrap: ScrapNode, grade: HarvestTiming.Grade, gem_id: String, final: bool) -> void:
	if ship and is_instance_valid(ship):
		var way := (scrap.global_position - ship.global_position).normalized()
		ship.kick_camera(way * (LAST_CUT_KICK if final else CUT_KICK))
	if grade == HarvestTiming.Grade.PERFECT and not final:
		# Scrap keeps orbiting, so the ring drifts with it to stay centred
		ring(scrap.get_parent(), scrap.global_position, Colors.YELLOW, CUT_RING, scrap.get_orbital_velocity())
	var stop: float = LAST_CUT_HITSTOP if final else CUT_HITSTOP.get(grade, 0.0)
	# A crystal or an artifact still stops the clock for longer
	hitstop(scrap.get_tree(), maxf(stop, TIER_JUICE.get(gem_id, TIER_JUICE["shard"])["hitstop"]))

## Shake, shockwave ring and hitstop for a hit on a seam worked from the ground, at `pos`
## moving at `drift`.
static func play_at(ship: Ship, tree: SceneTree, pos: Vector2, drift: Vector2, grade: HarvestTiming.Grade, gem_id: String, final: bool) -> void:
	var juice: Dictionary = TIER_JUICE.get(gem_id, TIER_JUICE["shard"])
	var perfect := grade == HarvestTiming.Grade.PERFECT
	var botched := grade == HarvestTiming.Grade.LATE or grade == HarvestTiming.Grade.OVERLOAD
	var color := GemData.color_of(gem_id)

	if ship and is_instance_valid(ship):
		var mult: float = juice["shake"]
		if botched:
			mult = 0.6
		elif perfect:
			mult *= 1.3
		if final:
			mult *= 1.4
		ship.damage_shake_time = ship.harvest_shake_duration
		ship.damage_shake_current_intensity = ship.harvest_shake_intensity * mult

		var world := ship.get_parent()
		if botched:
			ring(world, pos, Colors.DANGER, 30.0, drift)
		elif perfect or final:
			ring(world, pos, color, 90.0 if final else 70.0, drift)

	var stop: float = juice["hitstop"] + (PERFECT_HITSTOP_BONUS if perfect else 0.0) + (FINAL_HITSTOP_BONUS if final else 0.0)
	if stop > 0.0:
		hitstop(tree, stop)

static func is_hitstopped() -> bool:
	return _hitstop_restore >= 0.0

## Distance a body at `velocity` misses over `real_dt` wall-clock seconds while time is
## slowed. Orbits run on wall-clock time, so the ship makes this up to stay with them.
static func hitstop_catch_up(velocity: Vector2, real_dt: float) -> Vector2:
	if not is_hitstopped():
		return Vector2.ZERO
	return velocity * real_dt * (_hitstop_restore - Engine.time_scale)

## Briefly slow the whole game. Overlapping calls extend rather than stack. Not under a
## discovery reveal: time is already all but stopped, and the reveal owns the scale.
static func hitstop(tree: SceneTree, seconds: float) -> void:
	# Reached untyped through its group: naming DiscoveryReveal here would close a class cycle
	var reveal = tree.get_first_node_in_group("discovery_reveal")
	if reveal != null and reveal.is_revealing():
		return
	if _hitstop_restore < 0.0:
		_hitstop_restore = Engine.time_scale
	Engine.time_scale = _hitstop_restore * HITSTOP_TIME_SCALE
	tree.create_timer(seconds, true, false, true).timeout.connect(func():
		if _hitstop_restore >= 0.0:
			Engine.time_scale = _hitstop_restore
			_hitstop_restore = -1.0)

## Expanding shockwave circle at a world position, moving at `velocity` (px/s).
static func ring(parent: Node, world_pos: Vector2, color: Color, radius: float, velocity := Vector2.ZERO) -> void:
	if not parent:
		return
	var line := Line2D.new()
	var points := PackedVector2Array()
	for i in 33:
		points.append(Vector2.RIGHT.rotated(TAU * i / 32.0) * 10.0)
	line.points = points
	line.width = 0.6
	line.default_color = color
	line.z_index = 5
	parent.add_child(line)
	line.global_position = world_pos
	var tween := line.create_tween().set_parallel(true)
	var s := radius / 10.0
	tween.tween_property(line, "scale", Vector2(s, s), 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(line, "width", 0.15, 0.45)
	tween.tween_property(line, "modulate:a", 0.0, 0.45).set_ease(Tween.EASE_IN)
	tween.tween_method(func(t: float): line.global_position = world_pos + velocity * t, 0.0, 0.45, 0.45)
	tween.chain().tween_callback(line.queue_free)
