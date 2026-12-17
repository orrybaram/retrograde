extends RefCounted
class_name Touchdown

enum Result { NONE, LAND, HARD }

const LANDING_SPEED := 40.0
const NOSE_TOLERANCE := 0.61
const REACH_MARGIN := 1.15
const HARD_DAMAGE_MIN := 6.0
const BOUNCE := 0.6

static func ore_under(planet: Planet, pos: Vector2) -> OreDeposit:
	for ore in planet.get_ore_deposits():
		if ore.is_revealed() and in_reach(ore, pos):
			return ore
	return null

static func in_reach(ore: OreDeposit, pos: Vector2) -> bool:
	var bearing := (pos - ore.planet.global_position).angle()
	return absf(angle_difference(ore.global_rotation, bearing)) <= ore.reach_angle() * REACH_MARGIN

static func judge(rel_velocity: Vector2, rotation: float, up: Vector2) -> Result:
	if rel_velocity.length() >= LANDING_SPEED:
		return Result.HARD if rel_velocity.dot(up) < 0.0 else Result.NONE
	if absf(angle_difference(rotation, up.angle())) > NOSE_TOLERANCE:
		return Result.NONE
	return Result.LAND

static func hard_damage(speed: float, crash_damage_multiplier: float) -> float:
	return maxf(HARD_DAMAGE_MIN, (speed - LANDING_SPEED) * crash_damage_multiplier)

static func bounce_velocity(rel_velocity: Vector2, up: Vector2, planet_velocity: Vector2) -> Vector2:
	var into := rel_velocity.dot(up)
	var sideways := rel_velocity - up * into
	return planet_velocity + sideways * 0.5 + up * (-into * BOUNCE)
