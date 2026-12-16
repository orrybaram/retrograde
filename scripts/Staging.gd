extends Node

## Puts the world where something needs it: the ship warped, parked or aboard, Freight on its
## nose, SRV-7 whole, a derelict as new - and finds the things in it by name. Used by the dev
## panel's warps (ui/DevPanel.gd keeps one of its own) and by the playtest driver, which extends
## this (scripts/Playtest.gd), so a scenario calls every helper here as `pt.<name>(...)`.
##
## It holds no state and works off the scene tree, so it has to be in it. Scripts get it by
## path, with no class_name: it names half the game, and nothing in the game should name it
## back. What only a scenario needs (input, text on screen, values to compare later) is the
## driver's. A helper no scenario uses yet is here for live sessions (tools/playctl).
##
## The sections, in order: looking things up, moving the ship, the story, the ring and wrecks
## adrift, Freight, the Veld Gate's stones and the seeds, the big derelict, aboard it, SRV-7's
## parts.

# --- Looking things up --------------------------------------------------------

## First node in a group, e.g. pt.node("pause_menu").visible
func node(group: String) -> Node:
	return get_tree().get_first_node_in_group(group)

## Every ScrapBlock in the world, loose or clamped.
func blocks() -> Array[ScrapBlock]:
	var out: Array[ScrapBlock] = []
	for node in get_tree().get_nodes_in_group("freight"):
		if node is ScrapBlock and not node.is_queued_for_deletion():
			out.append(node)
	return out

## Harvestable nodes of a given ScrapNode.kind ("Scrap", "Container", "Derelict").
func count_kind(kind: String) -> int:
	var total := 0
	for node in get_tree().get_nodes_in_group("resource_nodes"):
		if node is ScrapNode and (node as ScrapNode).kind == kind:
			total += 1
	return total

## How many uncut ring pieces (scrap or debris) lie within `radius` of `pos`, `skip` aside.
func pieces_near(pos: Vector2, radius: float, skip: Node = null) -> int:
	var total := 0
	for node in get_tree().get_nodes_in_group("resource_nodes"):
		var piece := node as ScrapNode
		if piece == null or piece == skip or piece.harvest_spent():
			continue
		if piece.global_position.distance_to(pos) <= radius:
			total += 1
	return total

## The closest harvestable node of `kind`, for warping to and salvaging.
func nearest_kind(kind: String) -> ScrapNode:
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	if not ship:
		return null
	var best: ScrapNode = null
	var best_d := INF
	for node in get_tree().get_nodes_in_group("resource_nodes"):
		if not (node is ScrapNode) or (node as ScrapNode).kind != kind:
			continue
		var d: float = ship.global_position.distance_squared_to((node as Node2D).global_position)
		if d < best_d:
			best_d = d
			best = node
	return best

## The live ship explosion, or null.
func explosion() -> ShipExplosion:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	for child in ship.get_parent().get_children():
		if child is ShipExplosion:
			return child
	return null

## A planet (or moon) by node name, e.g. pt.planet("Rook").
func planet(planet_name: String) -> Planet:
	for n in get_tree().get_nodes_in_group("planets"):
		if n.name == planet_name:
			return n
	return null

## Height of the ship's centre above a planet's surface.
func altitude(planet_name: String) -> float:
	var p := planet(planet_name)
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	return ship.global_position.distance_to(p.global_position) - p.radius * p.collision_radius_ratio

## Ship speed relative to a planet.
func rel_speed(planet_name: String) -> float:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	return (ship.linear_velocity - planet(planet_name).linear_velocity).length()

## The first ore seam on a planet.
func ore(planet_name: String) -> OreDeposit:
	return planet(planet_name).get_ore_deposits()[0]

## The seam the landed ship is parked on (pt.seam().timing, .hits_left), or null.
func seam() -> OreDeposit:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if not ship or not ship.state_machine:
		return null
	var landed := ship.state_machine.current_state as PlanetLandedState
	return landed.ore if landed else null

## A planet's Gate by planet node name, e.g. pt.gate("Veld").
func gate(planet_name: String) -> Gate:
	var p := planet(planet_name)
	if not p:
		return null
	return p.get_node_or_null("Gate") as Gate

## MOSS's carrier off SRV-7's container strip (MossCarrier), in today or not.
func carrier() -> MossCarrier:
	return MossCarrier.find(get_tree())

## MOSS's page in the dock's dialogue (TraderPage), up or not.
func trader() -> TraderPage:
	var d := node("spaceport_dialogue") as SpacePortDialogue
	return d.trader_page() if d else null

## A port's page in the dock's dialogue (StationPage), up or not.
func station() -> StationPage:
	var d := node("spaceport_dialogue") as SpacePortDialogue
	return d.station_page() if d else null

## The garden in SRV-7's observatory globe as it shows now: each plant's stage by name
## ("none", "sprout", "grown", "full"; Garden.STAGE_NAMES) and "trellis", whether the
## trellis shows. Empty with no garden.
func garden() -> Dictionary:
	var g := Garden.find(get_tree())
	if not g:
		return {}
	var out := {"trellis": g.trellis_shown()}
	for id in StationGoods.PLANTS:
		out[id] = Garden.STAGE_NAMES[g.stage(id)]
	return out

## SRV-7's observatory globe (Observatory) and string lights (StationGoodLook) as they show
## now: {"globe": bool, "lights": bool}, each true when bought and up on the station (the
## lights never on the wreck; the globe there as its smashed rim).
func station_goods() -> Dictionary:
	var globe := Observatory.find(get_tree())
	var look := StationGoodLook.find(get_tree(), StationGoods.LIGHTS)
	return {"globe": globe != null and globe.built, "lights": look != null and look.shown()}

## The prologue's crew ship flown by `callsign` (DALLA, FOREMAN, BEX, OLLO), or null.
func crew(callsign: String) -> CrewShip:
	var fleet := CrewFleet.find(get_tree())
	return fleet.ship(callsign) if fleet else null

## Every crew ship out now (CrewFleet.ships).
func crew_ships() -> Array[CrewShip]:
	var fleet := CrewFleet.find(get_tree())
	return fleet.ships() if fleet else ([] as Array[CrewShip])

# --- Moving the ship ----------------------------------------------------------

## Teleport the ship to `pos`, at rest.
func warp_to(pos: Vector2) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(ship.rotation, pos))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, Vector2.ZERO)
	ship.global_position = pos

## Warp back to the home port and dock (as if the player had flown in).
func redock() -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	var port := node("space_ports") as Node2D
	warp_to(port.get_dock_position())
	ship.dock_at(port)

## Put `planet_name` in its orbit layer with the ship `radii` out, going round it.
func drop_into_orbit(planet_name: String, radii := 1.5) -> void:
	var p := planet(planet_name)
	PlanetDescent.set_orbits(get_tree(), PackedStringArray([p.save_key()]))
	park_near_planet(planet_name, p.radius * radii, 180.0, true)

## Park the ship `dist` px from a planet's centre at `angle_deg` (0 = +x), riding along
## with the planet, nose pointing away from it. With `orbit`, the ship also gets the
## circular-orbit velocity for that distance, so it holds station instead of falling -
## needed by anything that has to sit in the gravity well for a while (a planet scan).
func park_near_planet(planet_name: String, dist: float, angle_deg := 180.0, orbit := false) -> void:
	var p := planet(planet_name)
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if not p or not ship:
		return
	var dir := Vector2.from_angle(deg_to_rad(angle_deg))
	var pos := p.global_position + dir * dist
	var velocity := p.linear_velocity
	if orbit:
		velocity += dir.orthogonal() * orbital_speed(p, ship, dist)
	# A descent body far below moves at its parallax: place the ship in its layer's own space
	var descent := p.get_node_or_null("Descent")
	if descent:
		descent.put_ship(ship, dir * dist, velocity - p.linear_velocity, dir.angle())
		PhysicsServer2D.body_set_state(ship.get_rid(), PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
		return
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(dir.angle(), pos))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, velocity)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	ship.global_position = pos
	ship.rotation = dir.angle()

## Speed of a circular orbit `dist` px out: PlanetGravityField pulls with
## mass * G / dist^2, so v = sqrt(pull * dist / ship mass).
static func orbital_speed(p: Planet, ship: Ship, dist: float) -> float:
	var pull := p.mass * p.gravitational_constant / maxf(dist * dist, 1.0)
	return sqrt(pull * dist / ship.mass)

## Put a Body straight into orbit (PlanetDescent: grown, solid, landable), for scenarios about
## what happens there rather than the descent itself. It stays so while the ship is in its field.
func descend(planet_name: String) -> void:
	var p := planet(planet_name)
	var descent := p.get_node_or_null("Descent") if p else null
	if descent:
		descent._set_layer(1)

## Park the ship on the approach to a Gate's berth: `dist` px off it, lined up on the
## dock and matched to its orbit, which is where a player flying in ends up.
func park_at_gate(planet_name: String, dist := 30.0) -> void:
	var g := gate(planet_name)
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if not g or not ship:
		return
	var rot := g.get_dock_rotation() + PI / -2.0
	var pos := g.get_dock_position() + Vector2.from_angle(rot) * dist
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(rot, pos))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, g.get_dock_velocity())
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	ship.global_position = pos
	ship.rotation = rot

## Dock at MOSS's carrier as a pilot flying in would: the ship put on
## its berth and docked (not instantly, so his menu opens). False with no carrier in.
func dock_at_carrier() -> bool:
	var c := carrier()
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if not c or not ship or not c.present:
		return false
	var berth := c.berth()
	var rot := Dockable.ship_rotation(berth)
	# Clear of the pod's hull, out along the berth, as park_at_gate stands off a Gate's
	ship.rotation = rot
	warp_to(berth.get_dock_position() + Vector2.from_angle(rot) * 30.0)
	return ship.dock_at(berth)

## Hover `height` px above a planet's first ore seam (from its surface), nose tilted
## `tilt_deg` off straight up, falling toward it at `descent` px/s relative to the planet.
func hover_over_ore(planet_name: String, height: float, tilt_deg := 0.0, descent := 0.0) -> void:
	var p := planet(planet_name)
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	var seam := p.get_ore_deposits()[0]
	var up := seam.normal()
	var pos := seam.global_position + up * (PlanetLandedState.LANDED_HEIGHT + ship.aft_overhang + height)
	var rid := ship.get_rid()
	var rot := up.angle() + deg_to_rad(tilt_deg)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(rot, pos))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, p.linear_velocity - up * descent)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	ship.global_position = pos
	ship.rotation = rot

## Warp the ship `dist` px behind `callsign`'s crew ship (off its tail), at rest, nose on it:
## a pilot keeping station on an escort. True, so a `wait_until` can call it every poll.
func tail_crew(callsign: String, dist := 160.0) -> bool:
	var c := crew(callsign)
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if c == null or ship == null:
		return true
	var at := c.global_position - Vector2.from_angle(c.rotation) * dist
	ship.rotation = (c.global_position - at).angle()
	warp_to(at)
	return true

## The ship `clear` px out from SR-7 on the straight line to `to` (round the hull, as a pilot
## goes), nose and velocity (`speed` px/s) straight at it: deep space pulls nothing, so it coasts
## the whole way.
func set_out_for(to: Vector2, speed := 400.0, clear := 1300.0) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	var home := (get_tree().get_first_node_in_group("space_stations") as Node2D).global_position
	var dir := home.direction_to(to)
	var pos := home + dir * clear
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(dir.angle(), pos))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, dir * speed)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	ship.global_position = pos
	ship.linear_velocity = dir * speed

## Hold the ship on its way to `to` at `speed`, whatever it has bumped off since. True, so a
## `wait_until` can call it every poll; with `ship.dev_invulnerable` set, a drifting rock on the
## way can't end the run.
func fly_on(to: Vector2, speed := 400.0) -> bool:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	var v := ship.global_position.direction_to(to) * speed
	PhysicsServer2D.body_set_state(ship.get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, v)
	return true

## Put the flying ship `dist` px short of `target` (a point), nose on it, closing at
## `speed` px/s, coming from `from_dir` (a unit vector from the target back to the ship).
func stage_ram(target: Vector2, dist: float, speed: float, from_dir := Vector2.LEFT) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if not ship:
		return
	var dir := -from_dir.normalized()
	var start := target - dir * dist
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(dir.angle(), start))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, dir * speed)
	ship.global_transform = Transform2D(dir.angle(), start)
	ship.linear_velocity = dir * speed

# --- The story ----------------------------------------------------------------

## Skip Act 1 for a scenario that is not about it: the story past the prologue (POST_STORM),
## SRV-7's core already running - so its port open and the station lit - and the ship docked
## there, instantly, the way new games started before they opened adrift. The Sections
## are out where the post-storm opening leaves them, the wing hanging (GameState.wreck_station),
## whichever stage the new game opened on.
func skip_opening() -> void:
	get_tree().call_group("boot_log", "forget")
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs.progress.in_prologue():
		gs.progress.set_stage(Progress.Stage.POST_STORM)
		gs.wreck_station()
		SpaceStation.refresh_all(get_tree())
		gs.open_ship_log()
	gs.progress.flag(Progress.CORE_STARTED)
	for group in ["pilot_pads", "core_housing", "station_power"]:
		get_tree().call_group(group, "refresh")
	for station in get_tree().get_nodes_in_group("space_stations"):
		for child in station.get_children():
			if child is WakeDrift:
				child.queue_free()
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	# Scenarios past the opening start with a full tank
	ship.drive.fuel = ship.drive.max_fuel
	var port := node("space_ports") as Node2D
	warp_to(port.get_dock_position())
	ship.dock_at(port, true)

## Every piece of SRV-7 home at once - the three Sections and the nudged wing - without
## flying them: the station whole and still dark, its core on standby (CoreHousing) and its
## dock's lamps lit (PilotPad). `live` plays it as the last piece going home would - the bay's
## aux strips catch and then the dock's lamps while you watch - instead of snapping it.
func seat_sr7(live := false) -> void:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	var last := ""
	for id in GameState.station_pieces():
		gs.progress.mark(Progress.SEATED_SECTIONS, id)
		var f := section(id)
		if f:
			f.queue_free()
		last = id
	for m in get_tree().get_nodes_in_group("mounts"):
		m.refresh()
	if nudge():
		nudge().refresh()
	if live:
		EventBus.section_seated.emit(last)
		return
	core().refresh()
	get_tree().call_group("pilot_pads", "refresh")

## The Progress.Stage called `stage_name`, for expressions: a number in a scenario goes stale when
## a stage is added.
func stage_id(stage_name: String) -> int:
	assert(Progress.Stage.has(stage_name), "no stage " + stage_name)
	return Progress.Stage[stage_name]

## Survey a planet by hand, surfacing its ore seams. Nothing surveys in play now (the
## planetary scan is gone until `ECHO`), so scenarios about the
## dormant seams wake them this way.
func survey(planet_name: String) -> void:
	var p := planet(planet_name)
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	gs.mark_planet_scanned(p.save_key())
	EventBus.planet_scanned.emit(p)

## Store gear `id` (Gear.BOOST "boost_rig", Gear.CELL "big_cell") granted free, as the dev
## panel's toggle does: owned, and announced.
func grant_gear(id: String) -> void:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	Gear.grant(gs.progress, id)

## Whether the save owns gear `id` (Gear.owns: bought, or come with the story's stage).
func owns_gear(id: String) -> bool:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	return Gear.owns(gs.progress, id)

## Station good `id` (StationGoods: "observatory", "string_lights", a plant) granted free
## on today's date, as the dev panel's STATION rows do.
func grant_good(id: String) -> void:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	StationGoods.record(gs.progress, id, Calendar.day)

## A waypoint on the unknown signal, as setting one on the chart's derelict does
## (OddReturn.on_signal pins it).
func pin_signal() -> void:
	var d := big_derelict()
	if d:
		NavSystem.track(NodeTrackingTarget.new(d, "UNKNOWN SIGNAL", 400.0))

## The way from SR-7 to the TALLOW today, px: its length, how far the Veld Gate lies off the
## straight line, and how far from the TALLOW's middle the Gate, stone 2's boulder, the CALLOW
## pod and Rook are.
func tallow_route() -> Dictionary:
	var d := big_derelict().global_position
	var home := (get_tree().get_first_node_in_group("space_stations") as Node2D).global_position
	var ring := gate("Veld").global_position
	var rock := get_tree().get_first_node_in_group("gate_rocks") as Node2D
	return {
		"day": Calendar.day, "length": home.distance_to(d),
		"ring_off": ring.distance_to(Geometry2D.get_closest_point_to_segment(ring, home, d)),
		"ring": ring.distance_to(d), "rock": rock.global_position.distance_to(d) if rock else -1.0,
		"pod": callow_pod().global_position.distance_to(d), "rook": planet("Rook").global_position.distance_to(d),
	}

# --- The ring, and wrecks adrift ----------------------------------------------

## Hand every ring node (scrap and debris) within `radius` px of `keep` back to the pool,
## `keep` excepted: a scenario that rams one piece of scrap mustn't clip whatever else
## the ring happened to leave beside it.
func clear_around(keep: Node2D, radius := 500.0) -> int:
	var cleared := 0
	for group in ["resource_nodes", "debris_nodes"]:
		for n in get_tree().get_nodes_in_group(group):
			var o := n as OrbitalNode
			if o and o != keep and o.global_position.distance_to(keep.global_position) <= radius:
				ResourceNodePool.return_instance(o)
				cleared += 1
	return cleared

## The live nodes of `planet_name`'s debris ring (OrbitalRingSpawner).
func ring_nodes(planet_name: String) -> Array:
	var p := planet(planet_name)
	if not p:
		return []
	for child in p.get_children():
		if child is OrbitalRingSpawner:
			return (child as OrbitalRingSpawner).nodes()
	return []

## Where every node of a ring is now, `instance id -> global_position` (see ring_moved).
func ring_snapshot(planet_name: String) -> Dictionary:
	var out := {}
	for n in ring_nodes(planet_name):
		out[n.get_instance_id()] = (n as Node2D).global_position
	return out

## How many of a ring_snapshot's nodes are now more than `px` from where they were.
func ring_moved(planet_name: String, snap: Dictionary, px := 1.0) -> int:
	var moved := 0
	for n in ring_nodes(planet_name):
		var id: int = n.get_instance_id()
		if snap.has(id) and (n as Node2D).global_position.distance_to(snap[id]) > px:
			moved += 1
	return moved

## The ring node nearest the point `dist` px from the planet's centre at `angle_deg`.
func ring_node_at(planet_name: String, dist: float, angle_deg: float) -> OrbitalNode:
	var p := planet(planet_name)
	if not p:
		return null
	var at := p.global_position + Vector2.from_angle(deg_to_rad(angle_deg)) * dist
	var best: OrbitalNode = null
	for n in ring_nodes(planet_name):
		if best == null or (n as Node2D).global_position.distance_to(at) < best.global_position.distance_to(at):
			best = n
	return best

## The middle of a ring piece's collision outline (its origin can sit off the shape).
func piece_centre(node: OrbitalNode) -> Vector2:
	if not node:
		return Vector2.ZERO
	var sum := Vector2.ZERO
	var count := 0
	for pair in node._body_shapes:
		var xform := node.global_transform * (pair[1] as Transform2D)
		for point in (pair[0] as CollisionPolygon2D).polygon:
			sum += xform * point
			count += 1
	return sum / count if count > 0 else node.global_position

## Ships the player abandoned. Wrecks the encounter field put in deep space share the
## group but are not the player's, so they don't count here.
func derelict_count() -> int:
	var total := 0
	for node in get_tree().get_nodes_in_group("derelicts"):
		if node is DerelictShip and not (node as DerelictShip).transient:
			total += 1
	return total

## Leave an empty, armed derelict hull `offset` px from the ship, at rest.
func spawn_derelict(offset: Vector2) -> DerelictShip:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	var none: Array[String] = []
	return DerelictShip.spawn(ship.get_parent(), ship.ship_polygon, none, ship.global_position + offset,
		Vector2.ZERO, 0.0, 0.0, ScrapNode.NORMAL_HITS)

## The ship the player abandoned, ignoring any deep-space wreck that happens to be loaded.
func abandoned_ship() -> DerelictShip:
	for node in get_tree().get_nodes_in_group("derelicts"):
		if node is DerelictShip and not (node as DerelictShip).transient:
			return node
	return null

# --- Freight ------------------------------------------------------------------

## Every piece of Freight in the world: loose, clamped, or aboard a derelict.
func freight() -> Array:
	return get_tree().get_nodes_in_group("freight").filter(func(n): return not n.is_queued_for_deletion())

## Every piece that is not a Section of SRV-7, a Component, a chunk of the Veld Gate, the CALLOW's
## seed drawer or a part of the MALLOW's deck (a new game already has those out there).
func test_freight() -> Array:
	return freight().filter(func(f): return f.section == "" and f.component == "" \
		and not (f is ScrapBlock and ((f as ScrapBlock).is_chunk() or (f as ScrapBlock).seeds \
			or (f as ScrapBlock).is_part())))

## The pieces within `radius` px of `pos` (scenario expressions can't hold a lambda).
func freight_near(pos: Vector2, radius := 20.0) -> Array:
	return freight().filter(func(f): return f.global_position.distance_to(pos) < radius)

## The ship's own marks on the Chart (SystemMap.freight_marks): [{position, label, hull}].
func chart_marks() -> Array:
	return SystemMap.freight_marks(get_tree())

## A test piece of Freight at `pos`, turned to `rot`, moving at `velocity`.
func spawn_freight(pos: Vector2, rot := 0.0, velocity := Vector2.ZERO) -> Freight:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	return Freight.spawn(ship.get_parent(), pos, rot, velocity)

## A test piece of Freight with its Lug `gap` px ahead of the nose, lined up and moving
## with the ship: one press of `action` from clamped.
func stage_freight(gap := 6.0) -> Freight:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	return Freight.spawn_ahead_of(ship, gap)

## A ScrapBlock worth `value` Stores, `offset` px from the ship, moving with it.
func spawn_block(value: int, offset: Vector2, trophy := false) -> ScrapBlock:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	return ScrapBlock.spawn_block(ship.get_parent(), value, trophy, 0, ship.global_position + offset,
		ship.global_rotation, ship.linear_velocity)

## Section `id`'s Freight, wherever it is (Sections.FUEL_TANK is "fuel_tank"); null once seated.
func section(id: String) -> Freight:
	for f in freight():
		if f.section == id:
			return f
	return null

func mount(id: String) -> Mount:
	return Mount.for_section(get_tree(), id)

## Component `id`'s Freight, wherever it is.
func component(id: String) -> Freight:
	for f in freight():
		if f.component == id:
			return f
	return null

## How many pieces of Component `id` there are in the world (only ever one).
func component_count(id: String) -> int:
	return freight().filter(func(f): return f.component == id).size()

## How many answers (SonarEcho) are on `f` right now, and how many of those are broken.
func answers(f: Freight) -> int:
	return f._visual.get_children().filter(func(c): return c is SonarEcho).size()

func broken_answers(f: Freight) -> int:
	return f._visual.get_children().filter(func(c): return c is SonarEcho and not c.arcs.is_empty()).size()

## Put the ship, carrying Section `id` (clamped first if it isn't), where the Section
## sits `offset` px from its Mount (in the Mount's frame) turned `turn_deg` off its
## heading, moving with the station: the last moment of an approach.
func stage_at_mount(id: String, offset := Vector2.ZERO, turn_deg := 0.0) -> void:
	var m := mount(id)
	_stage_load(section(id), m.global_transform * Transform2D(deg_to_rad(turn_deg), offset), m.get_parent() as RigidBody2D)

## SRV-7's Cradle, where a Component is released.
func cradle() -> Cradle:
	return Cradle.find(get_tree())

## Put the ship, carrying Component `id` (clamped first if it isn't, dug out if it is
## buried), where the piece sits `offset` px from the Cradle's drop point (in the station's
## frame, +x right, away from the hull) Lug outboard, turned `turn_deg`, moving with the
## station.
func stage_at_cradle(id: String, offset := Vector2.ZERO, turn_deg := 0.0) -> void:
	var c := cradle()
	var f := component(id)
	f.buried = false
	f.lodged = false
	f.lodged_in = null
	var drop := c.drop_pose()
	var at := Transform2D(drop.get_rotation() + deg_to_rad(turn_deg), drop.origin + c.global_transform.basis_xform(offset))
	_stage_load(f, at, c.get_parent() as RigidBody2D)

## SRV-7's scrap intake, where a ScrapBlock is let go of for Stores.
func intake() -> ScrapIntake:
	return ScrapIntake.find(get_tree())

## SRV-7's second bay, on the strip's underside, or null.
func underside_intake() -> ScrapIntake:
	for node in get_tree().get_nodes_in_group("scrap_intakes"):
		if (node as ScrapIntake).underside:
			return node
	return null

## Put the ship, carrying a fresh ScrapBlock worth `value`, where the block's centre sits
## `gap` px straight up off the cargo bay's catch point (the intake's point), the ship above
## it pointing down into the bay, moving with the station. Returns the block.
func stage_at_intake(value: int, gap := 30.0, under := false) -> ScrapBlock:
	var bay := underside_intake() if under else intake()
	var out := (bay.intake_point() - bay.hatch_point()).normalized()
	var block := spawn_block(value, Vector2(200, 0))
	_stage_load(block, Transform2D((-out).angle(), bay.intake_point() + out * gap), _station_body(bay))
	return block

## The ship, carrying whatever it carries, put where its load sits `gap` px up off the place
## the cargo bay takes it (the arm's drop point for a big load), moving with the station.
func stage_load_at_intake(gap := 0.0) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if ship == null or not ship.is_carrying():
		return
	var block := ship.freight as ScrapBlock
	var out := (intake().intake_point() - intake().hatch_point()).normalized()
	var at := Transform2D(block.global_rotation, intake().intake_point(block) + out * gap)
	_stage_load(block, at, _station_body(intake()))

## The ship, carrying a chunk of the Veld Gate (the TALLOW's stone too), put where the chunk's
## centre sits `gap` px straight out from the middle of its own hole, its Lug (and the ship)
## outboard, moving with the Gate: within GateHole.FIT_RANGE for a gap under it. `hole_id`
## (a GateChunks id) puts it at that chunk's hole instead: a wrong one, for a chunk not its.
func stage_load_at_hole(gap := 40.0, hole_id := -1) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if ship == null or not ship.is_carrying() or not ship.freight is ScrapBlock:
		return
	var block := ship.freight as ScrapBlock
	var hole := GateHole.for_chunk(get_tree(), block.chunk if hole_id < 0 else hole_id)
	if hole == null:
		return
	var gate := hole.get_parent() as RigidBody2D
	var out := (hole.global_position - gate.global_position).normalized()
	var at := Transform2D(out.angle() - block.lug_facing.angle(), hole.global_position + out * gap)
	_stage_load(block, at, gate)

func _station_body(node: Node) -> RigidBody2D:
	while node and not node is RigidBody2D:
		node = node.get_parent()
	return node as RigidBody2D

## Carrying `f` (clamped first if it isn't), put the ship where `f` sits at `at`, moving
## with `station`.
func _stage_load(f: Freight, at: Transform2D, station: RigidBody2D) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if not ship.is_carrying():
		ship.carry(f, true)
	# The ship's transform that puts its load exactly there
	var ship_xf := at * f.transform.affine_inverse()
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, ship_xf)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, station.linear_velocity)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	ship.global_transform = ship_xf
	ship.linear_velocity = station.linear_velocity

# --- The Veld Gate's stones, and the seeds ------------------------------------

## How many loose copies of Veld Gate chunk `id` are in the world (Freight, not seated):
## a reload must never make a second one.
func chunk_count(id: int) -> int:
	var n := 0
	for node in get_tree().get_nodes_in_group("freight"):
		var block := node as ScrapBlock
		if block and block.chunk == id and not block.is_queued_for_deletion():
			n += 1
	return n

## The TALLOW's artifact can out in the world (ScrapBlock.tallow), or null.
func world_artifact() -> ScrapBlock:
	for node in get_tree().get_nodes_in_group(&"freight"):
		if node is ScrapBlock and (node as ScrapBlock).tallow:
			return node
	return null

## Stone 2 (GateChunks.STONE_2), in its boulder (GateRock) or out of it, or null.
func stone_2() -> ScrapBlock:
	var g := gate("Veld")
	return g.find_chunk(GateChunks.STONE_2) if g else null

## The boulder past the Veld Gate stone 2 is buried in, or null.
func gate_rock() -> GateRock:
	var g := gate("Veld")
	return g.rock if g else null

## Park the ship still, `dist` px straight out from stone 2's Lug, nose on it: off the rock,
## where a hold of action couples on (FlyingState). The dev panel's GATE ROCK (STONE 2).
func park_at_rock(dist := 26.0) -> void:
	_park_at_lug(stone_2(), dist)

## Chunk STONE_3 of the Veld Gate in the world (MossCarrier.ensure_stone puts it off MOSS's
## berth once traded), or null.
func stone_3() -> ScrapBlock:
	return MossCarrier.find_stone(get_tree())

## Park the ship still, `dist` px straight out from stone 3's Lug, nose on it.
func park_at_stone_3(dist := 20.0) -> void:
	_park_at_lug(stone_3(), dist)

## The CALLOW's stores pod circling Veld (CallowPod), or null.
func callow_pod() -> CallowPod:
	return CallowPod.find(get_tree())

## The CALLOW's seed drawer (ScrapBlock.make_seeds), in the pod or out of it, or null.
func seed_drawer() -> ScrapBlock:
	return CallowPod.find_drawer(get_tree())

## How many seed drawers are in the world: a reload must never make a second one.
func seed_drawers() -> int:
	return blocks().filter(func(b: ScrapBlock) -> bool: return b.seeds).size()

## The hard knocks the seed drawer has taken: the ledger's count once the bay has it
## (Progress.seed_bumps), its own until then (ScrapBlock.bumps).
func seed_bumps() -> int:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs and gs.progress.flagged(Progress.SEEDS_HELD):
		return gs.progress.seed_bumps()
	var drawer := seed_drawer()
	return drawer.bumps if drawer else 0

## Park the ship still, `dist` px straight out from the seed drawer's Lug, nose on it, where a
## hold of action pulls it out of the pod. The dev panel's CALLOW POD (SEED DRAWER).
func park_at_drawer(dist := 20.0) -> void:
	_park_at_lug(seed_drawer(), dist)

## Part `id` (GlobeParts) of the MALLOW's observation deck in the world, or null.
func globe_part(id: String) -> ScrapBlock:
	return MallowParts.find_part(get_tree(), id)

## How many copies of part `id` are in the world: never more than one.
func globe_part_count(id: String) -> int:
	return blocks().filter(func(b: ScrapBlock) -> bool: return b.part == id).size()

## Where part `id` drifts until it is found (MallowParts), world space.
func globe_part_spot(id: String) -> Vector2:
	return MallowParts.find(get_tree()).place_of(id)

## The parts up in the observatory's frame while it isn't whole (Observatory.up).
func globe_parts_up() -> PackedStringArray:
	return Observatory.find(get_tree()).up

## Park the ship still, `dist` px straight out from part `id`'s Lug, nose on it.
func park_at_part(id: String, dist := 20.0) -> void:
	_park_at_lug(globe_part(id), dist)

## The camera on `pos` at `zoom`, the ship left where it is, until look_back.
func look_at_point(pos: Vector2, zoom: float) -> void:
	var camera := get_viewport().get_camera_2d()
	camera.top_level = true
	camera.position_smoothing_enabled = false
	camera.set_process(false)
	camera.set_physics_process(false)
	camera.global_position = pos
	camera.offset = Vector2.ZERO
	camera.zoom = Vector2.ONE * zoom

## The buried artifact (BuriedArtifact; not spawned for now), in the ground or out of it, or null.
func buried_artifact() -> ScrapBlock:
	return BuriedArtifact.find(get_tree())

## Park the ship still, `dist` px straight out from `piece`'s Lug, nose on it.
func _park_at_lug(piece: Freight, dist: float) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if piece == null or ship == null:
		return
	var out := piece.lug_facing_global()
	var rot := (-out).angle()
	var pos := piece.lug_global() + out * dist - Vector2.from_angle(rot) * Ship.NOSE.x
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(rot, pos))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, Vector2.ZERO)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	ship.global_position = pos
	ship.rotation = rot
	ship.linear_velocity = Vector2.ZERO
	ship.angular_velocity = 0.0

# --- The big derelict ---------------------------------------------------------

## The big derelict just short of Veld that answers SRV-7's dish (BigDerelict).
func big_derelict() -> BigDerelict:
	return BigDerelict.find(get_tree())

## The same: `pt.derelict()`. (A small drifting DerelictShip is `abandoned_ship()`.)
func derelict() -> BigDerelict:
	return big_derelict()

## Park the ship `dist` px off the big derelict's breach, still, nose pointed into it.
func park_at_derelict(dist := 160.0) -> void:
	var d := big_derelict()
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if not d or not ship:
		return
	var out := d.breach_outward()
	var pos := d.breach_position() + out * dist
	var rot := (-out).angle()
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(rot, pos))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, Vector2.ZERO)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	ship.global_position = pos
	ship.rotation = rot
	ship.linear_velocity = Vector2.ZERO
	ship.angular_velocity = 0.0

## The big derelict as it was before anyone boarded it, and the ship parked off its breach,
## still, nose in, flying: out of it first if aboard; its doors shut, and its boarding, first-sight
## (DerelictApproach) and computer marks taken back (Progress.unmark), so the goal, the minimap ping and the
## hauler's pin go back to before. The dev panel's DERELICT (RESET).
func reset_derelict() -> void:
	var d := big_derelict()
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if d == null or ship == null:
		return
	leave_interior()
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs:
		for key in gs.progress.list(Progress.OPENED_DOORS):
			if key.begins_with(d.key + "/"):
				gs.progress.unmark(Progress.OPENED_DOORS, key)
		for kind in [Progress.OPENED_CRATES, Progress.CRATES_OUT]:
			for key in gs.progress.list(kind):
				if key.begins_with(d.key + "/"):
					gs.progress.unmark(kind, key)
		gs.progress.unmark(Progress.BOARDED_DERELICTS, d.key)
		gs.progress.unmark(Progress.SEEN_DERELICTS, d.key)
		gs.progress.unmark(Progress.ARTIFACT_OUT, d.key)
		gs.progress.unmark(Progress.READ_COMPUTERS, d.computer_key())
	get_tree().call_group("hauler_wrecks", "_restore_heard")
	d.heard = true
	if not ship.is_gone() and ship.state_machine.get_current_state_name() != "FlyingState":
		ship.state_machine.change_state("FlyingState")
	park_at_derelict()

## Put the ship `dist` px from the big derelict's middle, out along `degrees` (0 is off the
## bow), heading straight at it at `speed` px/s.
func fly_at_derelict(degrees: float, dist := 1700.0, speed := 300.0) -> void:
	var d := big_derelict()
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if d == null or ship == null:
		return
	var out := Vector2.RIGHT.rotated(d.global_rotation + deg_to_rad(degrees))
	var pos := d.global_position + out * dist
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D((-out).angle(), pos))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, -out * speed)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	ship.global_position = pos
	ship.linear_velocity = -out * speed

## Whether the first sight of a derelict (DerelictApproach) is playing.
func approaching() -> bool:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	return ship != null and ship.has_node("DerelictApproach")

## How far the ship is off the big derelict's hull, px.
func derelict_gap() -> float:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	return ship.global_position.distance_to(DerelictApproach.nearest_on_hull(big_derelict(), ship.global_position))

## The crashed hauler on Veld.
func hauler() -> HaulerWreck:
	return HaulerWreck.find(get_tree())

## The derelict's computer (DerelictTerminal), open or not.
func derelict_terminal() -> DerelictTerminal:
	return get_tree().get_first_node_in_group("derelict_terminal") as DerelictTerminal

# --- Aboard it ----------------------------------------------------------------

## The InteriorHost (boarding derelicts), or null.
func interior_host() -> InteriorHost:
	return get_tree().get_first_node_in_group(InteriorHost.GROUP) as InteriorHost

## Warp to the big derelict's breach and board it at once (InteriorHost.board): the world
## frozen, the ship flying inside. Returns whether it boarded.
func board_derelict() -> bool:
	var host := interior_host()
	var d := big_derelict()
	if host == null or d == null:
		return false
	park_at_derelict(40.0)
	return host.board(d)

## Whether the ship is inside a derelict.
func in_interior() -> bool:
	var host := interior_host()
	return host != null and host.is_inside()

## The interior the ship is in, or null.
func interior() -> Interior:
	var host := interior_host()
	return host.interior if host else null

## The ship's position in the interior's space (Vector2.ZERO when not aboard).
func interior_position() -> Vector2:
	var inside := interior()
	return inside.ship_position() if inside else Vector2.ZERO

## Out of the derelict, as flying the ship into the breach does.
func leave_interior() -> void:
	var host := interior_host()
	if host:
		host.leave()

## Put the ship at `cell` of the interior (centre), at rest, turned to `turn_deg`.
func ship_to(cell: Vector2i, turn_deg := 0.0) -> void:
	var inside := interior()
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if inside == null or ship == null:
		return
	BoardedState.place_ship(ship, inside.global_transform * Transform2D(deg_to_rad(turn_deg), inside.cell_center(cell)))

## The container of the interior the ship is in that was placed with its top-left on `cell`,
## or null.
func hold_crate(cell: Vector2i) -> HoldCrate:
	var inside := interior()
	if inside == null:
		return null
	for c in inside.containers():
		if c.home_cell == cell:
			return c
	return null

## How many credit crates in the interior the ship is in are pinged (`revealed`) or
## `opened`, as {revealed, opened}.
func credit_crates() -> Dictionary:
	var out := {"revealed": 0, "opened": 0}
	var inside := interior()
	for c in inside.containers() if inside else ([] as Array[HoldCrate]):
		if c.kind == HoldCrate.Kind.CREDIT:
			out["revealed"] += 1 if c.revealed else 0
			out["opened"] += 1 if c.opened else 0
	return out

## Whether door `n` of the interior the ship is in is open (slid up and passable).
func door_open(n: int) -> bool:
	var inside := interior()
	return inside != null and inside.is_door_open(n)

## Whether door `n`'s lock has heard a ring (its door opens GrateLock.OPEN_DELAY later).
func lock_heard(n: int) -> bool:
	var inside := interior()
	var l := inside.lock(n) if inside else null
	return l != null and l.is_heard()

## The cell of door `n`'s lock in the interior the ship is in (Vector2i(-1, -1) if none).
func lock_cell(n: int) -> Vector2i:
	var inside := interior()
	if inside == null or n < 1 or n > Interior.LOCKS.length():
		return Vector2i(-1, -1)
	var cells := inside.cells_of(Interior.LOCKS[n - 1])
	return cells[0] if not cells.is_empty() else Vector2i(-1, -1)

## The console's cell in the interior the ship is in (Vector2i(-1, -1) if none).
func console_cell() -> Vector2i:
	var inside := interior()
	var cells := inside.cells_of(Interior.CONSOLE) if inside else ([] as Array[Vector2i])
	return cells[0] if not cells.is_empty() else Vector2i(-1, -1)

## Aboard the TALLOW: the artifact can clamped by its bottom Lug (clamping it first, at rest,
## if it isn't), carried on end down the middle hold's lane above the breach (column 10, its
## lower cell on `row`), the ship below it still inside the hold, nose north. A laden ship
## moves only along the Lug it holds, so reverse thrust backs it out the breach with the can.
## What the tow from the left hold along the band and the second clamp (TallowHoldsTest) end
## in, without flying them. Returns the can.
func artifact_in_lane(row := 7) -> HoldCrate:
	var inside := interior()
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	var can := ArtifactJam.find_aboard(get_tree()) as HoldCrate
	if inside == null or ship == null:
		return null
	var turn := 0.0
	if not ArtifactJam.carried_by(ship):
		if can == null or ship.is_carrying():
			return null
		# It stands on end as it lies; the clamp turns it to the ship's nose, so keep its turn
		turn = snappedf(can.global_rotation, PI / 2.0)
		for i in HoldCrate.LUG_SIDES.size():
			if HoldCrate.LUG_SIDES[i].rotated(can.global_rotation).dot(Vector2.DOWN) > 0.9:
				can.take_lug(i)
		ship.carry(can, true)
	else:
		turn = snappedf(ship.freight.global_rotation, PI / 2.0)
	can = ship.freight as HoldCrate
	# The middle of the two-cell lane (columns 10 and 11): the stone is wider than one cell
	var mid := inside.to_global((inside.cell_center(Vector2i(10, row - 1)) + inside.cell_center(Vector2i(11, row))) * 0.5)
	var at := Transform2D(turn, mid)
	BoardedState.place_ship(ship, at * can.transform.affine_inverse())
	return can

# --- SRV-7's parts ------------------------------------------------------------

## SRV-7's pilot pad (PilotPad).
func arm() -> PilotPad:
	return get_tree().get_first_node_in_group("pilot_pads") as PilotPad

## SRV-7's core (CoreHousing).
func core() -> CoreHousing:
	return get_tree().get_first_node_in_group("core_housing") as CoreHousing

## Put the ship `offset` px from SRV-7's core, in open space above the power module, still and
## moving with the station: in reach of it.
func park_by_core(offset := Vector2(60, -120)) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	var c := core()
	var station := c.get_parent() as RigidBody2D
	var xf := Transform2D(-PI * 0.5, c.global_position + offset)
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, xf)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, station.linear_velocity)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	ship.global_transform = xf
	ship.linear_velocity = station.linear_velocity

## SRV-7's hanging solar wing (ArrayNudge).
func nudge() -> ArrayNudge:
	return get_tree().get_first_node_in_group("nudges") as ArrayNudge

## Put the ship `gap` px off the underside of the hanging wing, `along` px out from its
## hinge, nose up against it the way that turns it back true, moving with the station:
## ready to thrust into it.
func stage_nudge(along := 125.0, gap := 18.0) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	var wing := nudge()
	var station := wing.get_parent() as RigidBody2D
	var pos := wing.to_global(Vector2(along, 25.0 + gap))
	var up := wing.global_transform.basis_xform(Vector2.UP).angle()
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(up, pos))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, station.linear_velocity)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	ship.global_transform = Transform2D(up, pos)
	ship.linear_velocity = station.linear_velocity
