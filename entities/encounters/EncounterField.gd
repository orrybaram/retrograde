extends Node2D
class_name EncounterField

const BAND_WIDTH := 8000.0
const WINDOW_RADIUS := 1
const CELL_CHECK_INTERVAL := 0.25

const DRIFT_REFERENCE_RADIUS := 112500.0
const DRIFT_REFERENCE_STEP := 14400.0
const MAX_DRIFT_STEP := 36000.0

const SUN_EXCLUSION := 20000.0
const VOID_EXCLUSION := VoidZone.EDGE_RADIUS
const PLANET_CLEARANCE := 4000.0
const CELL_MARGIN := 1500.0

@export var table: EncounterTable
@export var enabled: bool = true

var _cells: Dictionary = {}
var _consumed: Dictionary = {}
var _claimed: Dictionary = {}
var _handlers: Dictionary = {}
var _ship: Node2D = null
var _sun: Planet = null
var _current_cell := Vector2i.ZERO
var _streaming := false
var _awaiting_ship := false
var _check_timer := 0.0

static func get_instance(tree: SceneTree) -> EncounterField:
	return tree.get_first_node_in_group("encounter_field") as EncounterField

func _ready() -> void:
	add_to_group("encounter_field")
	EventBus.planets_restored.connect(_on_planets_restored)
	EventBus.ship_respawned.connect(_on_ship_respawned)
	EventBus.day_started.connect(_on_day_started)


func reset() -> void:
	_release_all()
	_consumed.clear()
	_claimed.clear()
	_streaming = false
	_awaiting_ship = false

func snapshot() -> Dictionary:
	var claims := PackedStringArray()
	for slot in _claimed:
		claims.append("%s=%s" % [slot, _claimed[slot]])
	return {"consumed": consumed_keys(), "claimed": claims}

func restore(data: Dictionary) -> void:
	load_consumed(PackedStringArray(data.get("consumed", PackedStringArray())))
	_claimed.clear()
	for claim in PackedStringArray(data.get("claimed", PackedStringArray())):
		var parts := claim.split("=", true, 1)
		if parts.size() == 2:
			_claimed[parts[0]] = parts[1]

func load_consumed(keys: PackedStringArray) -> void:
	_consumed.clear()
	for key in keys:
		_consumed[key] = true

func consumed_keys() -> PackedStringArray:
	return PackedStringArray(_consumed.keys())

func node_count() -> int:
	var total := 0
	for cell in _cells:
		for contact in _cells[cell]:
			total += contact.remaining()
	return total

func contacts_in_range(origin: Vector2, radius: float) -> Array[EncounterContact]:
	var found: Array[EncounterContact] = []
	for cell in _cells:
		for contact in _cells[cell]:
			if contact.is_alive() and contact.position().distance_to(origin) <= radius:
				found.append(contact)
	found.sort_custom(func(a, b):
		return a.position().distance_squared_to(origin) < b.position().distance_squared_to(origin))
	return found

func claimed_count(def_id: StringName) -> int:
	var total := 0
	for slot in _claimed:
		if _claimed[slot] == String(def_id):
			total += 1
	return total

func _on_planets_restored() -> void:
	if not enabled:
		return
	_release_all()
	_streaming = false
	_awaiting_ship = true
	_ship = null
	_sun = null

func _on_ship_respawned() -> void:
	if not enabled or not _awaiting_ship:
		return
	_awaiting_ship = false
	_streaming = true
	_check_timer = CELL_CHECK_INTERVAL
	_reconcile(true)

func _on_day_started(_day: int) -> void:
	if not enabled or not _streaming:
		return
	_release_all()
	_reconcile(true)

func _process(delta: float) -> void:
	if not _streaming:
		return
	_check_timer -= delta
	if _check_timer > 0.0:
		return
	_check_timer = CELL_CHECK_INTERVAL
	_reconcile(false)


func centre() -> Vector2:
	if _sun and is_instance_valid(_sun):
		return _sun.global_position
	for node in get_tree().get_nodes_in_group("planets"):
		var planet := node as Planet
		if planet and planet.planet_type == Planet.PlanetType.SUN:
			_sun = planet
			return planet.global_position
	return Vector2.ZERO

func band_of(radius: float) -> int:
	return floori(radius / BAND_WIDTH)

func band_mid(band: int) -> float:
	return (band + 0.5) * BAND_WIDTH

func sectors(band: int) -> int:
	return maxi(1, roundi(TAU * band_mid(band) / BAND_WIDTH))

func angle_step(band: int) -> float:
	return TAU / sectors(band)

func band_step(band: int) -> float:
	var radius := maxf(band_mid(band), BAND_WIDTH * 0.5)
	var step := (DRIFT_REFERENCE_STEP / DRIFT_REFERENCE_RADIUS) \
			* pow(DRIFT_REFERENCE_RADIUS / radius, 1.5)
	return minf(step, MAX_DRIFT_STEP / radius)

func band_rotation(band: int) -> float:
	return band_rotation_on(band, Calendar.day)

func band_rotation_on(band: int, day: int) -> float:
	return fposmod(band_step(band) * day, TAU)

func cell_of(world_position: Vector2) -> Vector2i:
	var offset := world_position - centre()
	var band := band_of(offset.length())
	return Vector2i(band, sector_of(band, offset.angle()))

func sector_of(band: int, world_angle: float) -> int:
	var local := fposmod(world_angle - band_rotation(band), TAU)
	return posmod(floori(local / angle_step(band)), sectors(band))

func cell_centre(cell: Vector2i) -> Vector2:
	var angle := (cell.y + 0.5) * angle_step(cell.x) + band_rotation(cell.x)
	return centre() + Vector2.RIGHT.rotated(angle) * band_mid(cell.x)

static func cell_seed(cell: Vector2i) -> int:
	return cell.x * 73856093 + cell.y * 19349663


func _reconcile(force: bool) -> void:
	if not _ship or not is_instance_valid(_ship):
		_ship = get_tree().get_first_node_in_group("ship") as Node2D
		if not _ship:
			return
		force = true

	var offset := _ship.global_position - centre()
	var cell := Vector2i(band_of(offset.length()), 0)
	cell.y = sector_of(cell.x, offset.angle())
	if not force and cell == _current_cell:
		return
	_current_cell = cell

	var wanted: Dictionary = {}
	for band in range(maxi(cell.x - WINDOW_RADIUS, 0), cell.x + WINDOW_RADIUS + 1):
		var here := sector_of(band, offset.angle())
		var divisions := sectors(band)
		for step in range(-WINDOW_RADIUS, WINDOW_RADIUS + 1):
			wanted[Vector2i(band, posmod(here + step, divisions))] = true

	for loaded in _cells.keys():
		if not wanted.has(loaded):
			_release_cell(loaded)

	for target in wanted.keys():
		if not _cells.has(target):
			_cells[target] = _generate(target)

func _release_cell(cell: Vector2i) -> void:
	for contact in _cells.get(cell, []):
		for node in contact.nodes:
			_detach(node)
	_cells.erase(cell)

func _release_all() -> void:
	for cell in _cells.keys():
		for contact in _cells[cell]:
			for node in contact.nodes:
				_detach(node)
	_cells.clear()
	_handlers.clear()

func _detach(node: Node) -> void:
	if not is_instance_valid(node):
		return
	_unhook(node)
	var def := node.get_meta("encounter_def", null) as EncounterDef
	node.remove_meta("encounter_def")
	if def:
		def.release(node)
	elif node is OrbitalNode:
		ResourceNodePool.return_instance(node)
	else:
		node.queue_free()

# Pooled nodes are reused: a leftover connection fires for the next spawner.
func _unhook(node: Node) -> void:
	var handler = _handlers.get(node)
	_handlers.erase(node)
	if handler is Callable and node.has_signal("resource_depleted") \
			and node.resource_depleted.is_connected(handler):
		node.resource_depleted.disconnect(handler)


func _generate(cell: Vector2i) -> Array[EncounterContact]:
	var contacts: Array[EncounterContact] = []
	var radius := band_mid(cell.x)
	if not table or radius < SUN_EXCLUSION or radius >= VOID_EXCLUSION:
		return contacts

	var rng := RNG.get_seeded_rng(cell_seed(cell))
	var count := table.roll_count(rng)
	var index := 0

	for i in count:
		var def := table.pick(rng, radius)
		var origin := _point_in_cell(cell, rng)
		if not def:
			continue
		var contact := EncounterContact.new(Loc.t(def.contact_label))
		for entry in def.plan(rng, origin):
			var slot := "%d:%d:%d" % [cell.x, cell.y, index]
			index += 1
			if _consumed.has(slot):
				continue
			if not _is_clear(entry.get("pos", origin)):
				continue
			if def.budget > 0 and not _claimed.has(slot) \
					and claimed_count(def.id) >= def.budget:
				continue
			var node := def.build(self, entry)
			if not node:
				continue
			if def.budget > 0:
				_claimed[slot] = String(def.id)
			node.set_meta("encounter_def", def)
			if node is OrbitalNode:
				var orbital := node as OrbitalNode
				orbital.spawner_key = slot
				_set_adrift(orbital, cell.x)
			if node is ScrapNode:
				var handler := _on_node_depleted.bind(node)
				_handlers[node] = handler
				(node as ScrapNode).resource_depleted.connect(handler)
			contact.add(node)
		if contact.is_alive():
			contacts.append(contact)

	return contacts

func _set_adrift(node: OrbitalNode, _band: int) -> void:
	var sun_position := centre()
	var motion = node._orbital_motion
	if not motion or not _sun or not is_instance_valid(_sun):
		return
	var offset := node.global_position - sun_position
	motion.orbital_distance = offset.length()
	motion.initial_angle = offset.angle()
	motion.initialize(_sun)

func _point_in_cell(cell: Vector2i, rng: RandomNumberGenerator) -> Vector2:
	var step := angle_step(cell.x)
	var radius := band_mid(cell.x)
	var angle_margin := minf(CELL_MARGIN / maxf(radius, 1.0), step * 0.4)
	var angle := (cell.y + 0.5) * step \
			+ rng.randf_range(-1.0, 1.0) * (step * 0.5 - angle_margin) \
			+ band_rotation(cell.x)
	var reach := maxf(BAND_WIDTH * 0.5 - CELL_MARGIN, 0.0)
	return centre() + Vector2.RIGHT.rotated(angle) * (radius + rng.randf_range(-reach, reach))

func _is_clear(world_position: Vector2) -> bool:
	for node in get_tree().get_nodes_in_group("planets"):
		var planet := node as Planet
		if not planet:
			continue
		var keep_out := planet.radius * planet.gravity_radius_multiplier + PLANET_CLEARANCE
		if world_position.distance_to(planet.global_position) < keep_out:
			return false
	return true


func _on_node_depleted(node: OrbitalNode) -> void:
	if not is_instance_valid(node):
		return
	_unhook(node)
	node.remove_meta("encounter_def")
	var slot := node.spawner_key
	if slot == "":
		return
	_consumed[slot] = true
	var parts := slot.split(":")
	if parts.size() < 3:
		return
	var cell := Vector2i(int(parts[0]), int(parts[1]))
	if not _cells.has(cell):
		return
	for contact in _cells[cell]:
		if node in contact.nodes:
			contact.drop(node)
			if not contact.is_alive():
				_cells[cell].erase(contact)
			return
