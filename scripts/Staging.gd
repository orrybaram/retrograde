extends Node


func node(group: String) -> Node:
	return get_tree().get_first_node_in_group(group)

func blocks() -> Array[ScrapBlock]:
	var out: Array[ScrapBlock] = []
	for node in get_tree().get_nodes_in_group("freight"):
		if node is ScrapBlock and not node.is_queued_for_deletion():
			out.append(node)
	return out

func count_kind(kind: String) -> int:
	var total := 0
	for node in get_tree().get_nodes_in_group("resource_nodes"):
		if node is ScrapNode and (node as ScrapNode).kind == kind:
			total += 1
	return total

func pieces_near(pos: Vector2, radius: float, skip: Node = null) -> int:
	var total := 0
	for node in get_tree().get_nodes_in_group("resource_nodes"):
		var piece := node as ScrapNode
		if piece == null or piece == skip or piece.harvest_spent() or SonarPulse.out_of_layer(piece):
			continue
		if piece.global_position.distance_to(pos) <= radius:
			total += 1
	return total

func nearest_kind(kind: String) -> ScrapNode:
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	if not ship:
		return null
	var best: ScrapNode = null
	var best_d := INF
	for node in get_tree().get_nodes_in_group("resource_nodes"):
		if not (node is ScrapNode) or (node as ScrapNode).kind != kind or SonarPulse.out_of_layer(node):
			continue
		var d: float = ship.global_position.distance_squared_to((node as Node2D).global_position)
		if d < best_d:
			best_d = d
			best = node
	return best

func dev_row(label: String) -> bool:
	var panel := get_tree().get_first_node_in_group("dev_panel") as DevPanel
	if panel == null:
		return false
	for i in panel._sections.size():
		panel._section_index = i
		panel._rebuild_rows()
		for r in panel._rows.size():
			if panel._rows[r]["label"] == label:
				panel._selected = r
				panel._refresh()
				return true
	return false

func explosion() -> ShipExplosion:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	for child in ship.get_parent().get_children():
		if child is ShipExplosion:
			return child
	return null

func planet(planet_name: String) -> Planet:
	for n in get_tree().get_nodes_in_group("planets"):
		if n.name == planet_name:
			return n
	return null

func altitude(planet_name: String) -> float:
	var p := planet(planet_name)
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	return ship.global_position.distance_to(p.global_position) - p.radius * p.collision_radius_ratio

func rel_speed(planet_name: String) -> float:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	return (ship.linear_velocity - planet(planet_name).linear_velocity).length()

func ore(planet_name: String) -> OreDeposit:
	return planet(planet_name).get_ore_deposits()[0]

func seam() -> OreDeposit:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if not ship or not ship.state_machine:
		return null
	var landed := ship.state_machine.current_state as PlanetLandedState
	return landed.ore if landed else null

func gate(planet_name: String) -> Gate:
	var p := planet(planet_name)
	if not p:
		return null
	return p.get_node_or_null("Gate") as Gate

func carrier() -> MossCarrier:
	return MossCarrier.find(get_tree())

func trader() -> TraderPage:
	var d := node("spaceport_dialogue") as SpacePortDialogue
	return d.trader_page() if d else null

func station() -> StationPage:
	var d := node("spaceport_dialogue") as SpacePortDialogue
	return d.station_page() if d else null

func garden() -> Dictionary:
	var g := Garden.find(get_tree())
	if not g:
		return {}
	var out := {"trellis": g.trellis_shown()}
	for id in StationGoods.PLANTS:
		out[id] = Garden.STAGE_NAMES[g.stage(id)]
	return out

func station_goods() -> Dictionary:
	var globe := Observatory.find(get_tree())
	var look := StationGoodLook.find(get_tree(), StationGoods.LIGHTS)
	return {"globe": globe != null and globe.built, "lights": look != null and look.shown()}

func crew(callsign: String) -> CrewShip:
	var fleet := CrewFleet.find(get_tree())
	return fleet.ship(callsign) if fleet else null

func crew_ships() -> Array[CrewShip]:
	var fleet := CrewFleet.find(get_tree())
	return fleet.ships() if fleet else ([] as Array[CrewShip])


func warp_to(pos: Vector2) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(ship.rotation, pos))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, Vector2.ZERO)
	ship.global_position = pos

func redock() -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	var port := node("space_ports") as Node2D
	warp_to(port.get_dock_position())
	ship.dock_at(port)

func drop_into_orbit(planet_name: String, radii := 1.5) -> void:
	var p := planet(planet_name)
	PlanetDescent.set_orbits(get_tree(), PackedStringArray([p.save_key()]))
	park_near_planet(planet_name, p.radius * radii, 180.0, true)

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

static func orbital_speed(p: Planet, ship: Ship, dist: float) -> float:
	var pull := p.mass * p.gravitational_constant / maxf(dist * dist, 1.0)
	return sqrt(pull * dist / ship.mass)

func descend(planet_name: String) -> void:
	var p := planet(planet_name)
	var descent := p.get_node_or_null("Descent") if p else null
	if descent:
		descent._set_layer(1)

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

func dock_at_carrier() -> bool:
	var c := carrier()
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if not c or not ship or not c.present:
		return false
	var berth := c.berth()
	var rot := Dockable.ship_rotation(berth)
	ship.rotation = rot
	warp_to(berth.get_dock_position() + Vector2.from_angle(rot) * 30.0)
	return ship.dock_at(berth)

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

func tail_crew(callsign: String, dist := 160.0) -> bool:
	var c := crew(callsign)
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if c == null or ship == null:
		return true
	var at := c.global_position - Vector2.from_angle(c.rotation) * dist
	ship.rotation = (c.global_position - at).angle()
	warp_to(at)
	return true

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

func fly_on(to: Vector2, speed := 400.0) -> bool:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	var v := ship.global_position.direction_to(to) * speed
	PhysicsServer2D.body_set_state(ship.get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, v)
	return true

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
	ship.drive.fuel = ship.drive.max_fuel
	var port := node("space_ports") as Node2D
	warp_to(port.get_dock_position())
	ship.dock_at(port, true)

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

func stage_id(stage_name: String) -> int:
	assert(Progress.Stage.has(stage_name), "no stage " + stage_name)
	return Progress.Stage[stage_name]

func survey(planet_name: String) -> void:
	var p := planet(planet_name)
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	gs.mark_planet_scanned(p.save_key())
	EventBus.planet_scanned.emit(p)

func grant_gear(id: String) -> void:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	Gear.grant(gs.progress, id)

func owns_gear(id: String) -> bool:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	return Gear.owns(gs.progress, id)

func grant_good(id: String) -> void:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	StationGoods.record(gs.progress, id, Calendar.day)

func pin_signal() -> void:
	var d := big_derelict()
	if d:
		NavSystem.track(NodeTrackingTarget.new(d, Loc.t(OddReturn.TRACK_LABEL), 400.0))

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


func clear_around(keep: Node2D, radius := 500.0) -> int:
	var cleared := 0
	for group in ["resource_nodes", "debris_nodes"]:
		for n in get_tree().get_nodes_in_group(group):
			var o := n as OrbitalNode
			if o and o != keep and o.global_position.distance_to(keep.global_position) <= radius:
				ResourceNodePool.return_instance(o)
				cleared += 1
	return cleared

func ring_nodes(planet_name: String, ring := "OrbitalRingSpawner") -> Array:
	var p := planet(planet_name)
	if not p:
		return []
	for child in p.get_children():
		if child is OrbitalRingSpawner and child.name == ring:
			return (child as OrbitalRingSpawner).nodes()
	return []

func ring_snapshot(planet_name: String, ring := "OrbitalRingSpawner") -> Dictionary:
	var out := {}
	for n in ring_nodes(planet_name, ring):
		out[n.get_instance_id()] = (n as Node2D).global_position
	return out

func ring_moved(planet_name: String, snap: Dictionary, px := 1.0, ring := "OrbitalRingSpawner") -> int:
	var moved := 0
	for n in ring_nodes(planet_name, ring):
		var id: int = n.get_instance_id()
		if snap.has(id) and (n as Node2D).global_position.distance_to(snap[id]) > px:
			moved += 1
	return moved

func ring_node_at(planet_name: String, dist: float, angle_deg: float, ring := "OrbitalRingSpawner", kind := "") -> OrbitalNode:
	var p := planet(planet_name)
	if not p:
		return null
	var at := p.global_position + Vector2.from_angle(deg_to_rad(angle_deg)) * dist
	var best: OrbitalNode = null
	for n in ring_nodes(planet_name, ring):
		if kind != "" and (not n is ScrapNode or (n as ScrapNode).kind != kind):
			continue
		if best == null or (n as Node2D).global_position.distance_to(at) < best.global_position.distance_to(at):
			best = n
	return best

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

func derelict_count() -> int:
	var total := 0
	for node in get_tree().get_nodes_in_group("derelicts"):
		if node is DerelictShip and not (node as DerelictShip).transient:
			total += 1
	return total

func spawn_derelict(offset: Vector2) -> DerelictShip:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	var none: Array[String] = []
	return DerelictShip.spawn(ship.get_parent(), ship.ship_polygon, none, ship.global_position + offset,
		Vector2.ZERO, 0.0, 0.0, ScrapNode.NORMAL_HITS)

func abandoned_ship() -> DerelictShip:
	for node in get_tree().get_nodes_in_group("derelicts"):
		if node is DerelictShip and not (node as DerelictShip).transient:
			return node
	return null


func freight() -> Array:
	return get_tree().get_nodes_in_group("freight").filter(func(n): return not n.is_queued_for_deletion())

func test_freight() -> Array:
	return freight().filter(func(f): return f.section == "" and f.component == "" \
		and not (f is ScrapBlock and ((f as ScrapBlock).is_chunk() or (f as ScrapBlock).seeds \
			or (f as ScrapBlock).is_part())))

func freight_near(pos: Vector2, radius := 20.0) -> Array:
	return freight().filter(func(f): return f.global_position.distance_to(pos) < radius)

func chart_marks() -> Array:
	return SystemMap.freight_marks(get_tree())

func spawn_freight(pos: Vector2, rot := 0.0, velocity := Vector2.ZERO) -> Freight:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	return Freight.spawn(ship.get_parent(), pos, rot, velocity)

func stage_freight(gap := 6.0) -> Freight:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	return Freight.spawn_ahead_of(ship, gap)

func spawn_block(value: int, offset: Vector2, trophy := false) -> ScrapBlock:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	return ScrapBlock.spawn_block(ship.get_parent(), value, trophy, 0, ship.global_position + offset,
		ship.global_rotation, ship.linear_velocity)

func section(id: String) -> Freight:
	for f in freight():
		if f.section == id:
			return f
	return null

func mount(id: String) -> Mount:
	return Mount.for_section(get_tree(), id)

func component(id: String) -> Freight:
	for f in freight():
		if f.component == id:
			return f
	return null

func component_count(id: String) -> int:
	return freight().filter(func(f): return f.component == id).size()

func answers(f: Freight) -> int:
	return f._visual.get_children().filter(func(c): return c is SonarEcho).size()

func broken_answers(f: Freight) -> int:
	return f._visual.get_children().filter(func(c): return c is SonarEcho and not c.arcs.is_empty()).size()

func stage_at_mount(id: String, offset := Vector2.ZERO, turn_deg := 0.0) -> void:
	var m := mount(id)
	_stage_load(section(id), m.global_transform * Transform2D(deg_to_rad(turn_deg), offset), m.get_parent() as RigidBody2D)

func cradle() -> Cradle:
	return Cradle.find(get_tree())

func stage_at_cradle(id: String, offset := Vector2.ZERO, turn_deg := 0.0) -> void:
	var c := cradle()
	var f := component(id)
	f.buried = false
	f.lodged = false
	f.lodged_in = null
	var drop := c.drop_pose()
	var at := Transform2D(drop.get_rotation() + deg_to_rad(turn_deg), drop.origin + c.global_transform.basis_xform(offset))
	_stage_load(f, at, c.get_parent() as RigidBody2D)

func intake() -> ScrapIntake:
	return ScrapIntake.find(get_tree())

func underside_intake() -> ScrapIntake:
	for node in get_tree().get_nodes_in_group("scrap_intakes"):
		if (node as ScrapIntake).underside:
			return node
	return null

func stage_at_intake(value: int, gap := 30.0, under := false) -> ScrapBlock:
	var bay := underside_intake() if under else intake()
	var out := (bay.intake_point() - bay.hatch_point()).normalized()
	var block := spawn_block(value, Vector2(200, 0))
	_stage_load(block, Transform2D((-out).angle(), bay.intake_point() + out * gap), _station_body(bay))
	return block

func stage_load_at_intake(gap := 0.0) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if ship == null or not ship.is_carrying():
		return
	var block := ship.freight as ScrapBlock
	var out := (intake().intake_point() - intake().hatch_point()).normalized()
	var at := Transform2D(block.global_rotation, intake().intake_point(block) + out * gap)
	_stage_load(block, at, _station_body(intake()))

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

func _stage_load(f: Freight, at: Transform2D, station: RigidBody2D) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if not ship.is_carrying():
		ship.carry(f, true)
	var ship_xf := at * f.transform.affine_inverse()
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, ship_xf)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, station.linear_velocity)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	ship.global_transform = ship_xf
	ship.linear_velocity = station.linear_velocity


func chunk_count(id: int) -> int:
	var n := 0
	for node in get_tree().get_nodes_in_group("freight"):
		var block := node as ScrapBlock
		if block and block.chunk == id and not block.is_queued_for_deletion():
			n += 1
	return n

func world_artifact() -> ScrapBlock:
	for node in get_tree().get_nodes_in_group(&"freight"):
		if node is ScrapBlock and (node as ScrapBlock).tallow:
			return node
	return null

func stone_2() -> ScrapBlock:
	var g := gate("Veld")
	return g.find_chunk(GateChunks.STONE_2) if g else null

func gate_rock() -> GateRock:
	var g := gate("Veld")
	return g.rock if g else null

func park_at_rock(dist := 26.0) -> void:
	_park_at_lug(stone_2(), dist)

# `depth` runs from 0 at Veld's side of the belt to 1 at Crom's.
func park_in_belt(depth: float, bearing := INF) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	var belt := AsteroidBelt.find(get_tree())
	if ship == null or belt == null:
		return
	var sun := belt.global_position
	var angle := bearing if bearing != INF else (planet("Veld").global_position - sun).angle()
	var at := sun + Vector2.from_angle(angle) * lerpf(AsteroidBelt.OUTER, AsteroidBelt.INNER, depth)
	at = belt.clear_spot(at)
	var pose := Transform2D(at.direction_to(sun).angle(), at)
	PhysicsServer2D.body_set_state(ship.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, pose)
	PhysicsServer2D.body_set_state(ship.get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, Vector2.ZERO)
	ship.global_transform = pose

func stone_3() -> ScrapBlock:
	return MossCarrier.find_stone(get_tree())

func park_at_stone_3(dist := 20.0) -> void:
	_park_at_lug(stone_3(), dist)

func callow_pod() -> CallowPod:
	return CallowPod.find(get_tree())

func seed_drawer() -> ScrapBlock:
	return CallowPod.find_drawer(get_tree())

func seed_drawers() -> int:
	return blocks().filter(func(b: ScrapBlock) -> bool: return b.seeds).size()

func seed_bumps() -> int:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs and gs.progress.flagged(Progress.SEEDS_HELD):
		return gs.progress.seed_bumps()
	var drawer := seed_drawer()
	return drawer.bumps if drawer else 0

func park_at_drawer(dist := 20.0) -> void:
	_park_at_lug(seed_drawer(), dist)

func globe_part(id: String) -> ScrapBlock:
	return MallowParts.find_part(get_tree(), id)

func globe_part_count(id: String) -> int:
	return blocks().filter(func(b: ScrapBlock) -> bool: return b.part == id).size()

func globe_part_spot(id: String) -> Vector2:
	return MallowParts.find(get_tree()).place_of(id)

func globe_parts_up() -> PackedStringArray:
	return Observatory.find(get_tree()).up

func park_at_part(id: String, dist := 20.0) -> void:
	_park_at_lug(globe_part(id), dist)

func look_at_point(pos: Vector2, zoom: float) -> void:
	var camera := get_viewport().get_camera_2d()
	camera.top_level = true
	camera.position_smoothing_enabled = false
	camera.set_process(false)
	camera.set_physics_process(false)
	camera.global_position = pos
	camera.offset = Vector2.ZERO
	camera.zoom = Vector2.ONE * zoom

func buried_artifact() -> ScrapBlock:
	return BuriedArtifact.find(get_tree())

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


func big_derelict() -> BigDerelict:
	return BigDerelict.find(get_tree())

func derelict() -> BigDerelict:
	return big_derelict()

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

func approaching() -> bool:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	return ship != null and ship.has_node("DerelictApproach")

func derelict_gap() -> float:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	return ship.global_position.distance_to(DerelictApproach.nearest_on_hull(big_derelict(), ship.global_position))

func hauler() -> HaulerWreck:
	return HaulerWreck.find(get_tree())

func derelict_terminal() -> DerelictTerminal:
	return get_tree().get_first_node_in_group("derelict_terminal") as DerelictTerminal


func interior_host() -> InteriorHost:
	return get_tree().get_first_node_in_group(InteriorHost.GROUP) as InteriorHost

func board_derelict() -> bool:
	var host := interior_host()
	var d := big_derelict()
	if host == null or d == null:
		return false
	park_at_derelict(40.0)
	return host.board(d)

func in_interior() -> bool:
	var host := interior_host()
	return host != null and host.is_inside()

func interior() -> Interior:
	var host := interior_host()
	return host.interior if host else null

func interior_position() -> Vector2:
	var inside := interior()
	return inside.ship_position() if inside else Vector2.ZERO

func leave_interior() -> void:
	var host := interior_host()
	if host:
		host.leave()

func ship_to(cell: Vector2i, turn_deg := 0.0) -> void:
	var inside := interior()
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if inside == null or ship == null:
		return
	BoardedState.place_ship(ship, inside.global_transform * Transform2D(deg_to_rad(turn_deg), inside.cell_center(cell)))

func hold_crate(cell: Vector2i) -> HoldCrate:
	var inside := interior()
	if inside == null:
		return null
	for c in inside.containers():
		if c.home_cell == cell:
			return c
	return null

func credit_crates() -> Dictionary:
	var out := {"revealed": 0, "opened": 0}
	var inside := interior()
	for c in inside.containers() if inside else ([] as Array[HoldCrate]):
		if c.kind == HoldCrate.Kind.CREDIT:
			out["revealed"] += 1 if c.revealed else 0
			out["opened"] += 1 if c.opened else 0
	return out

func door_open(n: int) -> bool:
	var inside := interior()
	return inside != null and inside.is_door_open(n)

func port_unlocked() -> bool:
	var inside := interior()
	return inside != null and inside.port != null and inside.port.is_unlocked()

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
		turn = snappedf(can.global_rotation, PI / 2.0)
		for i in HoldCrate.LUG_SIDES.size():
			if HoldCrate.LUG_SIDES[i].rotated(can.global_rotation).dot(Vector2.DOWN) > 0.9:
				can.take_lug(i)
		ship.carry(can, true)
	else:
		turn = snappedf(ship.freight.global_rotation, PI / 2.0)
	can = ship.freight as HoldCrate
	var mid := inside.to_global((inside.cell_center(Vector2i(10, row - 1)) + inside.cell_center(Vector2i(11, row))) * 0.5)
	var at := Transform2D(turn, mid)
	BoardedState.place_ship(ship, at * can.transform.affine_inverse())
	return can


func arm() -> PilotPad:
	return get_tree().get_first_node_in_group("pilot_pads") as PilotPad

func core() -> CoreHousing:
	return get_tree().get_first_node_in_group("core_housing") as CoreHousing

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

func nudge() -> ArrayNudge:
	return get_tree().get_first_node_in_group("nudges") as ArrayNudge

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
