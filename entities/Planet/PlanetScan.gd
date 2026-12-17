extends RefCounted
class_name PlanetScan

const LABEL_COLUMN := 13

static func deepest(pos: Vector2, planets: Array) -> Planet:
	var best: Planet = null
	var best_depth := INF
	for node in planets:
		var planet := node as Planet
		if not planet:
			continue
		var depth := pos.distance_to(planet.global_position) / planet.scan_radius()
		if depth <= 1.0 and depth < best_depth:
			best = planet
			best_depth = depth
	return best

static func identity_lines(designation: String, orbits: String) -> PackedStringArray:
	var lines := PackedStringArray([_row(Loc.t(&"SCAN_DESIGNATION"), designation)])
	if orbits != "":
		lines.append(_row(Loc.t(&"SCAN_ORBITS"), orbits))
	return lines

static func readout_lines(planet: Planet) -> PackedStringArray:
	var lines := identity_lines(planet.planet_name.to_upper(),
			planet.parent_planet.planet_name.to_upper() if planet.is_moon() else "")
	lines.append(_row(Loc.t(&"SCAN_CLASS"), type_name(planet.planet_type)))
	lines.append(_row(Loc.t(&"SCAN_HABITABLE"), "%d%%" % roundi(planet.habitability * 100.0)))
	lines.append(_row(Loc.t(&"SCAN_GRAVITY"), gravity(planet)))
	var seams := planet.get_ore_deposits().size()
	lines.append(_row(Loc.t(&"SCAN_ORE"), Loc.t(&"SCAN_SEAMS") % seams if seams > 0 else Loc.t(&"SCAN_NONE_FOUND")))
	return lines

static func type_name(type: Planet.PlanetType) -> String:
	return Loc.t("PLANET_TYPE_%s" % Planet.PlanetType.keys()[type])

static func gravity(planet: Planet) -> String:
	return "%.1f G" % planet.surface_gravity()

static func _row(label: String, value: String) -> String:
	return label.rpad(LABEL_COLUMN) + value
