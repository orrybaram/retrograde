extends ScrapNode
class_name DerelictShip

const HITS := 5
const COLLISION_RADIUS := 12.0
const DRIFT_DAMPING := 0.6
const RESIDUAL_DRIFT := 6.0
const MAX_SPIN := 0.35
const HULL_TINT := Color(0.62, 0.6, 0.55, 1.0)
const GRADE_KEEP := {
	HarvestTiming.Grade.PERFECT: 1.0,
	HarvestTiming.Grade.GOOD: 0.8,
	HarvestTiming.Grade.LATE: 0.5,
	HarvestTiming.Grade.OVERLOAD: 0.5,
}

const _SPARKLES := preload("res://entities/resources/SparkleParticles.tscn")

var loot: Array[String] = []
var drift := Vector2.ZERO
var spin := 0.0
var hull_source: Node2D = null
var wears_fitted := true
var hull_only := false
var _armed := false
# True for wrecks the field respawns: saving them too duplicates them on load.
var transient := false
var freight: Freight = null
var _tracking: NodeTrackingTarget

static func spawn(world: Node, hull: Node2D, gems: Array[String], pos: Vector2, velocity: Vector2,
		rot: float, spin_speed: float, hits: int, armed := true, bare := false) -> DerelictShip:
	var derelict := DerelictShip.new()
	derelict.wears_fitted = not bare
	derelict.hull_only = gems.is_empty()
	derelict._armed = armed
	derelict.monitorable = armed
	derelict.hull_source = hull
	derelict.loot = gems.duplicate()
	derelict.drift = velocity
	derelict.spin = spin_speed
	derelict.kind = "Derelict"
	world.add_child(derelict)
	derelict.hits_left = clampi(hits, 1, HITS)
	derelict.global_position = pos
	derelict.rotation = rot
	return derelict

static func clear_all(tree: SceneTree) -> void:
	for node in tree.get_nodes_in_group("derelicts"):
		node.remove_from_group("derelicts")
		node.queue_free()

static func snapshot_all(tree: SceneTree) -> Array:
	var rows := []
	for d in tree.get_nodes_in_group("derelicts"):
		if d is DerelictShip and not d._is_depleted and not d.transient:
			rows.append({
				"x": d.global_position.x, "y": d.global_position.y,
				"vx": d.drift.x, "vy": d.drift.y,
				"rot": d.rotation, "spin": d.spin,
				"hits": d.hits_left, "loot": Array(d.loot), "hull_only": d.hull_only,
				"freight": d.freight.to_row() if d.is_holding_freight() else {},
			})
	return rows

static func restore_all(world: Node, hull: Node2D, rows: Array) -> void:
	for row in rows:
		if not row is Dictionary:
			continue
		var gems: Array[String] = []
		for id in row.get("loot", []):
			if GemData.is_gem(str(id)):
				gems.append(str(id))
		var d := spawn(world, hull, gems, Vector2(row.get("x", 0.0), row.get("y", 0.0)),
			Vector2(row.get("vx", 0.0), row.get("vy", 0.0)), row.get("rot", 0.0),
			row.get("spin", 0.0), int(row.get("hits", HITS)))
		d.hull_only = bool(row.get("hull_only", false))
		var load_row = row.get("freight", {})
		if load_row is Dictionary and not load_row.is_empty():
			var f := Freight.from_row(world, load_row)
			f.process_mode = Node.PROCESS_MODE_DISABLED
			d.hold_freight(f, false)

func is_holding_freight() -> bool:
	return freight != null and is_instance_valid(freight) and freight.get_parent() == self

func hold_freight(f: Freight, track := true) -> void:
	if f == null:
		return
	freight = f
	f.handled = true
	if f.get_parent() != self:
		f.reparent(self, true)
	if track:
		NavSystem.track(tracking_target())

func chart_label() -> String:
	return Loc.t(&"NAV_HULL_CARRYING") % freight.label if is_holding_freight() else Loc.t(&"NAV_HULL")

func tracking_target() -> NodeTrackingTarget:
	if _tracking == null:
		_tracking = NodeTrackingTarget.new(self, chart_label(), 80.0)
	return _tracking

func free_freight() -> Freight:
	if not is_holding_freight():
		return null
	var f := freight
	freight = null
	f.reparent(get_parent(), true)
	f.process_mode = Node.PROCESS_MODE_INHERIT
	f.linear_velocity = Vector2.ZERO
	f.angular_velocity = 0.0
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if ship:
		f.part_from(ship, 1.0)
	NavSystem.track(f.tracking_target())
	return f

static func take_share(gems: Array[String], hits_left_after: int, grade: HarvestTiming.Grade, rng: RandomNumberGenerator) -> Array[String]:
	var count := gems.size() if hits_left_after <= 0 else ceili(gems.size() / float(hits_left_after + 1))
	var share: Array[String] = []
	for i in count:
		share.append(gems.pop_at(rng.randi_range(0, gems.size() - 1)))
	var keep := roundi(count * float(GRADE_KEEP.get(grade, 0.5)))
	return share.slice(0, keep)

func _ready() -> void:
	add_to_group("derelicts")
	super._ready()
	amount = 1
	max_amount = 1
	returned_to_pool.connect(queue_free)
	resource_depleted.connect(free_freight)
	if not EventBus.ship_respawned.is_connected(_arm):
		EventBus.ship_respawned.connect(_arm)

func _exit_tree() -> void:
	super._exit_tree()
	EventBus.unregister_resource_node(self)
	hold_lock(false)
	if minimap_target:
		var minimap = Minimap.get_instance(get_tree())
		if minimap:
			minimap.unregister_target(minimap_target)
		minimap_target = null

func _register_with_minimap() -> void:
	var minimap = Minimap.get_instance(get_tree())
	if minimap and not minimap_target:
		minimap_target = DerelictMinimapTarget.new(self)
		minimap.register_target(minimap_target)

func _arm() -> void:
	_armed = true
	monitorable = true

func _wants_body() -> bool:
	return false

func _hides_until_pinged() -> bool:
	return false

func _rolls_trophy() -> bool:
	return false

func max_hits() -> int:
	return ScrapNode.NORMAL_HITS if hull_only else HITS

func drops_for_hit(grade: HarvestTiming.Grade, final: bool) -> Array[String]:
	if hull_only:
		return super.drops_for_hit(grade, final)
	var drops := take_share(loot, 0 if final else hits_left, grade, RNG.rng)
	if final:
		loot.clear()
		drops.append_array(super.drops_for_hit(grade, true))
	return drops

func get_orbital_velocity() -> Vector2:
	return drift + super.get_orbital_velocity()

func _physics_process(delta: float) -> void:
	drift = damped_drift(drift, delta, is_holding_freight())
	if is_holding_freight():
		spin *= exp(-DRIFT_DAMPING * delta)
	global_position += drift * delta
	rotation += spin * delta
	if not _armed:
		monitorable = false
	super._physics_process(delta)

static func damped_drift(v: Vector2, delta: float, holding: bool) -> Vector2:
	var slow := v.limit_length(0.0 if holding else RESIDUAL_DRIFT)
	var out := slow + (v - slow) * exp(-DRIFT_DAMPING * delta)
	if holding and out.length() < 0.5:
		return Vector2.ZERO
	return out

func _load_shape() -> void:
	var circle := CircleShape2D.new()
	circle.radius = COLLISION_RADIUS
	var cshape := CollisionShape2D.new()
	cshape.name = "CollisionShape2D"
	cshape.shape = circle
	add_child(cshape)

	var visual := Node2D.new()
	visual.name = "DerelictVisual"
	visual.modulate = HULL_TINT
	add_child(visual)
	var area := Area2D.new()
	area.name = "CollisionArea"
	add_child(area)
	if hull_source:
		var to_local := hull_source.global_transform.affine_inverse()
		var fitted_art := hull_source.get_node_or_null(FittedParts.ART)
		var gear_art := hull_source.get_node_or_null(HullGear.ART)
		for poly in hull_source.find_children("*", "Polygon2D", true, false):
			if fitted_art and not wears_fitted and fitted_art.is_ancestor_of(poly):
				continue
			if gear_art and not wears_fitted and gear_art.is_ancestor_of(poly):
				continue
			var copy := Polygon2D.new()
			copy.polygon = poly.polygon
			copy.color = poly.color
			copy.transform = to_local * poly.global_transform
			visual.add_child(copy)
		var body := hull_source.get_node_or_null("Polygon2D") as Polygon2D
		if body:
			var hit := CollisionPolygon2D.new()
			hit.polygon = body.polygon
			hit.transform = body.transform
			area.add_child(hit)
	var sparkles := _SPARKLES.instantiate()
	sparkles.name = "SparkleParticles"
	add_child(sparkles)

func _update_visual() -> void:
	if _is_depleted or not health_component:
		return
	var visual := get_node_or_null("DerelictVisual") as Node2D
	if visual:
		visual.scale = Vector2.ONE * lerpf(0.7, 1.0, health_component.get_hp_ratio())
