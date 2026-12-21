extends RigidBody2D
class_name Freight

const MAGNET_RANGE := 25.0
const MAGNET_HOLD_RANGE := 50.0
const MAGNET_GAIN := 6.0
const MAGNET_SPEED := 160.0
const MAGNET_SPIN := 4.0
const SLIP_MARGIN := 4.0
const SEAT_DISTANCE := 3.0
const SEAT_ANGLE := 0.08
const DRAG := 0.001
const KNOCK_DAMAGE_SPEED := 250.0
const VOID_MARGIN := 8.0
const _VOID := preload("res://scripts/VoidZone.gd")
const VOID_STOP_RADIUS := _VOID.EDGE_RADIUS - VOID_MARGIN
const VOID_RETURN_DISTANCE := 1000.0
const VOID_RETURN_RADIUS := _VOID.EDGE_RADIUS - VOID_RETURN_DISTANCE

const TEST_OUTLINE := [
	Vector2(-40, -6), Vector2(30, -7), Vector2(40, -4),
	Vector2(40, 4), Vector2(30, 7), Vector2(-40, 6),
]

@export var label := Loc.t(&"FREIGHT_GENERIC")
@export var outline := PackedVector2Array(TEST_OUTLINE)
@export var lug_position := Vector2(-40, 0)
@export var lug_facing := Vector2.LEFT

const LUG_GLOW_TIME := 0.6
const LUG_ANSWER_TIME := 1.6
const REACH_PULSE_HZ := 2.5
const REACH_WIDTH := 5.0
const CLAMP_FLASH_TIME := 0.35

var handled := false

var section := ""
var art := ""
var edge_color := Colors.HULL_LIGHT
var grip_length := 0.0
var component := ""

var answer_range := 0.0
var answer_carries := false
var answers_needs_power := false
const FAINTEST_ANSWER := 0.2

var lodged := false
var lodged_offset := Vector2.ZERO
var lodged_in: Node2D = null
var lodged_spin := 0.0

var buried := false
const DEFAULT_PULL_THRESHOLD := 0.6
var pull_threshold := DEFAULT_PULL_THRESHOLD
const PULL_TIME := 1.3
const PULL_EASE := 0.6
var pull_time := PULL_TIME
var pull_progress := 0.0
const PULL_RISE := 18.0
var _risen := 0.0
const STRAIN_SHAKE := 2.5
const STRAIN_DUST_EVERY := 0.28
var _strain_dust := 0.0
const BREAK_SHAKE := 7.0

var _collider: CollisionPolygon2D
var _tracking: NodeTrackingTarget
var _visual: Node2D
var _lug_line: Line2D
var _body: Polygon2D
var _edge: Line2D
var _clamp_flash: Tween
var _lug_glow: Tween
var _reach_line: Line2D
var _scope_target: FreightMinimapTarget = null

func _init() -> void:
	mass = 3.0
	gravity_scale = 0.0
	linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	linear_damp = DRAG
	angular_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	angular_damp = 0.0
	can_sleep = false

func _ready() -> void:
	add_to_group("freight")
	add_to_group("sonar_listeners")
	z_index = 1
	PieceBody.let_bump(self)
	_collider = CollisionPolygon2D.new()
	_collider.name = "Collision"
	_collider.polygon = outline
	add_child(_collider)
	_visual = _build_visual()
	# Keeps running while carried, or effects freeze mid-way.
	_visual.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_visual)
	EventBus.day_started.connect(_on_day_started)
	_register_scope.call_deferred()

# Call deferred, so a subclass can leave the `freight` group in its _ready first.
func _register_scope() -> void:
	if not is_inside_tree() or not is_in_group("freight"):
		return
	var minimap := Minimap.get_instance(get_tree())
	if minimap == null:
		return
	if _scope_target == null:
		_scope_target = FreightMinimapTarget.new(self)
	minimap.register_target(_scope_target)

func _enter_tree() -> void:
	if _scope_target:
		_register_scope.call_deferred()

func _exit_tree() -> void:
	if _scope_target and is_inside_tree():
		var minimap := Minimap.get_instance(get_tree())
		if minimap:
			minimap.unregister_target(_scope_target)

func echoes_on_scope() -> bool:
	return is_loose() and not buried and not _far_hidden and section == ""

func own_radius() -> float:
	return bounds(outline).size.length() * 0.5

func _on_day_started(_day: int) -> void:
	if is_lost_cargo():
		queue_free()
		return
	if not lodged or not is_instance_valid(lodged_in):
		return
	var spot := Transform2D(global_rotation, lodged_spot())
	global_transform = spot
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, spot)
	linear_velocity = Vector2.ZERO

func _process(_delta: float) -> void:
	if _reach_line and _reach_line.visible:
		var t := Time.get_ticks_msec() / 1000.0
		_reach_line.modulate.a = 0.55 + 0.45 * absf(sin(t * PI * REACH_PULSE_HZ))
	if lodged and is_instance_valid(lodged_in) and HarvestJuice.is_hitstopped():
		global_position = lodged_spot()
	_sync_far()

var _far_hidden := false
var _far_layers := Vector2i.ZERO
var _deep := false

func _sync_far() -> void:
	var host: Node2D = lodged_in if lodged and is_instance_valid(lodged_in) else null
	var planet := host as Planet
	var far := planet != null and planet.size_scale < 0.999
	var was_deep := _deep
	_deep = host is CollisionObject2D and host.is_in_group(&"callow_pods")
	if _deep:
		modulate.a = host.modulate.a
		far = (host as CollisionObject2D).collision_layer == 0
	elif was_deep:
		modulate.a = 1.0
	if far == _far_hidden:
		return
	_far_hidden = far
	visible = _deep or not far
	if far:
		_far_layers = Vector2i(collision_layer, collision_mask)
		collision_layer = 0
		collision_mask = 0
	else:
		collision_layer = _far_layers.x
		collision_mask = _far_layers.y

func sonar_point() -> Vector2:
	return lug_global()

func on_sonar_touched(strength := 1.0, clarity := 1.0) -> void:
	if not _lug_line:
		return
	EventBus.freight_answered.emit()
	Sfx.play(&"echo", clarity)
	if section != "":
		var gs := get_tree().get_first_node_in_group("game_state") as GameState
		if gs:
			gs.find_section(section, Loc.t(&"FREIGHT_CONTACT"))
	if answer_carries and clarity < 1.0:
		SonarEcho.carry(_visual, lug_position, SonarPulse.END_RADIUS * strength * SonarEcho.ANSWER_REACH, Colors.PRIMARY, clarity)
	elif answer_range > 0.0:
		SonarEcho.answer_ping(_visual, lug_position, strength, Colors.PRIMARY, clarity)
	if _lug_glow:
		_lug_glow.kill()
	_lug_line.default_color = Color(Colors.HULL_LIGHT.lerp(Colors.PRIMARY, clarity), 1.0)
	_lug_line.width = 3.0 + 2.0 * clarity
	_lug_glow = _visual.create_tween().set_parallel().set_ease(Tween.EASE_IN)
	_lug_glow.tween_property(_lug_line, "default_color", Colors.HULL_LIGHT, LUG_ANSWER_TIME)
	_lug_glow.tween_property(_lug_line, "width", 3.0, LUG_ANSWER_TIME)

var reach_lit := false:
	set(value):
		reach_lit = value
		if _reach_line:
			_reach_line.visible = value

func answers_sweep() -> bool:
	if _deep and _far_hidden:
		return false
	if not answers_needs_power:
		return true
	return StationPower.is_powered(get_tree().get_first_node_in_group("game_state") as GameState)

func answer_clarity(distance: float, ring_reach: float) -> float:
	if not answers_sweep():
		return 0.0
	return long_answer_clarity(distance, ring_reach, answer_range)

static func long_answer_clarity(distance: float, ring_reach: float, answer_reach: float) -> float:
	if distance <= ring_reach:
		return 1.0
	if distance > answer_reach:
		return 0.0
	var t := (distance - ring_reach) / maxf(answer_reach - ring_reach, 0.001)
	return lerpf(1.0, FAINTEST_ANSWER, t)

func knocked(_velocity: Vector2) -> void:
	pass

func punch(amount := 0.08) -> void:
	if not _visual:
		return
	_visual.scale = Vector2.ONE * (1.0 + amount)
	_visual.create_tween().tween_property(_visual, "scale", Vector2.ONE, 0.18 + amount) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func flash_clamped() -> void:
	if not _body:
		return
	if _clamp_flash:
		_clamp_flash.kill()
	if _lug_glow:
		_lug_glow.kill()
	_body.color = body_tint().lerp(Colors.PRIMARY, 0.65)
	_edge.default_color = Colors.CREAM
	_edge.width = 2.0
	_lug_line.default_color = Colors.CREAM
	_lug_line.width = 5.5
	_clamp_flash = _visual.create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_clamp_flash.tween_property(_body, "color", body_tint(), CLAMP_FLASH_TIME)
	_clamp_flash.tween_property(_edge, "default_color", edge_color, CLAMP_FLASH_TIME)
	_clamp_flash.tween_property(_edge, "width", 1.0, CLAMP_FLASH_TIME)
	_clamp_flash.tween_property(_lug_line, "default_color", Colors.HULL_LIGHT, CLAMP_FLASH_TIME * 1.4)
	_clamp_flash.tween_property(_lug_line, "width", 3.0, CLAMP_FLASH_TIME * 1.4)

func flash_released() -> void:
	if not _lug_line:
		return
	if _lug_glow:
		_lug_glow.kill()
	_lug_line.default_color = Colors.CREAM
	_lug_line.width = 5.0
	_lug_glow = _visual.create_tween().set_parallel()
	_lug_glow.tween_property(_lug_line, "default_color", Colors.HULL_LIGHT, LUG_GLOW_TIME)
	_lug_glow.tween_property(_lug_line, "width", 3.0, LUG_GLOW_TIME)

static func spawn(world: Node, pos: Vector2, rot := 0.0, velocity := Vector2.ZERO) -> Freight:
	var f := Freight.new()
	world.add_child(f)
	f.global_position = pos
	f.global_rotation = rot
	f.linear_velocity = velocity
	return f

static func spawn_section(world: Node, id: String, pos: Vector2, rot := 0.0) -> Freight:
	var f := Freight.new()
	Sections.apply(f, id)
	world.add_child(f)
	f.global_position = pos
	f.global_rotation = rot
	return f

func lodged_spot() -> Vector2:
	return lodged_in.to_global(lodged_offset + _ground_rise())

func _ground_rise() -> Vector2:
	var planet := lodged_in as Planet
	if planet == null or is_equal_approx(planet.size_scale, 1.0):
		return Vector2.ZERO
	return lodged_offset.normalized() * Mount.authored_ground_radius(planet) * (planet.size_scale - 1.0)

func lodge_in(body: Node2D, offset: Vector2) -> void:
	lodged = true
	lodged_in = body
	lodged_offset = offset


func is_buried() -> bool:
	return buried

func bury_in(planet: Node2D, threshold := 0.0) -> void:
	if threshold > 0.0:
		buried = true
		pull_threshold = threshold
	if not is_buried():
		return
	z_index = 0
	var body := planet as PhysicsBody2D
	if body:
		add_collision_exception_with(body)

func ground_point() -> Vector2:
	var radius := ground_radius_of(lodged_in)
	if radius <= 0.0:
		return global_position
	var dir := (global_position - lodged_in.global_position).normalized()
	return lodged_in.global_position + dir * radius

static func ground_radius_of(host: Node2D) -> float:
	if not is_instance_valid(host):
		return 0.0
	if host is Planet:
		return Mount.ground_radius(host as Planet)
	if host.has_method("ground_radius"):
		return float(host.call("ground_radius"))
	return 0.0

func pull(force: float, dt: float) -> bool:
	if not is_buried():
		return true
	if force >= pull_threshold:
		pull_progress = minf(pull_progress + dt / pull_time, 1.0)
	else:
		pull_progress = maxf(pull_progress - dt / pull_time * PULL_EASE, 0.0)
	if pull_progress > _risen and lodged_in:
		var up := lodged_in.global_transform.basis_xform_inv(ground_point() - lodged_in.global_position).normalized()
		lodged_offset += up * (pull_progress - _risen) * PULL_RISE
		_risen = pull_progress
	return pull_progress >= 1.0

func strain_of(force: float) -> float:
	return clampf(force / maxf(pull_threshold, 0.001), 0.0, 1.0)

func strain(amount: float, dt := 0.0, ship: Ship = null) -> void:
	if not _visual:
		return
	if amount > 0.05:
		Sfx.hold(&"strain", amount)
	var k := amount * amount * 1.8
	var t := Time.get_ticks_msec() / 1000.0
	_visual.position = Vector2(sin(t * 91.0), cos(t * 77.0)) * k if amount > 0.05 else Vector2.ZERO
	if amount <= 0.15:
		_strain_dust = 0.0
		return
	if ship:
		_shake(ship, STRAIN_SHAKE * amount)
	_strain_dust -= dt
	if _strain_dust <= 0.0 and lodged_in:
		_strain_dust = STRAIN_DUST_EVERY * (1.6 - amount)
		var ground := ground_point()
		var outward := (ground - lodged_in.global_position).normalized()
		GroundBreakFX.strain.call_deferred(lodged_in, ground, outward, amount)

func break_free(ship: Ship) -> void:
	if not is_buried():
		return
	buried = false
	pull_progress = 0.0
	Sfx.play(&"tear_free")
	if _visual:
		_visual.position = Vector2.ZERO
	var planet := lodged_in
	var ground := ground_point()
	var outward := (ground - planet.global_position).normalized() if planet else Vector2.UP
	if planet:
		GroundBreakFX.break_free(planet, ground, outward)
	z_index = 1
	punch(0.15)
	if ship:
		_shake(ship, BREAK_SHAKE)
	var body := planet as PhysicsBody2D
	if body:
		part_from(body, 2.5)

static func _shake(ship: Ship, intensity: float) -> void:
	ship.damage_shake_time = 0.35
	ship.damage_shake_current_intensity = intensity

static func spawn_ahead_of(ship: Ship, gap := 6.0) -> Freight:
	var f := Freight.new()
	ship.get_parent().add_child(f)
	f.place_ahead_of(ship, gap)
	return f

func place_ahead_of(ship: Ship, gap := 6.0) -> void:
	lodged = false
	lodged_in = null
	var heading := Vector2.RIGHT.rotated(ship.global_rotation)
	var rot := (-heading).angle() - lug_facing.angle()
	var at := Transform2D(rot, ship.to_global(Ship.NOSE) + heading * gap - lug_position.rotated(rot))
	global_transform = at
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, at)
	linear_velocity = ship.linear_velocity
	angular_velocity = 0.0

func is_clamped() -> bool:
	return get_parent() is Ship

func is_aboard_derelict() -> bool:
	return get_parent() is DerelictShip

func is_loose() -> bool:
	return not is_clamped() and not is_aboard_derelict()

func is_essential() -> bool:
	return section != "" or component != "" or lodged or buried

func is_lost_cargo() -> bool:
	return is_in_group("freight") and is_loose() and not is_essential()

func is_marked() -> bool:
	return handled and is_loose()

func tracking_target() -> NodeTrackingTarget:
	if _tracking == null:
		_tracking = NodeTrackingTarget.new(self, label, 60.0)
	return _tracking

func destination() -> TrackingTarget:
	if section != "":
		var mount := Mount.for_section(get_tree(), section)
		if mount:
			return mount.tracking_target()
	elif component != "":
		var cradle := Cradle.find(get_tree())
		if cradle:
			return cradle.tracking_target()
	return NavSystem.home_target()

func part_from(body: PhysicsBody2D, seconds := 0.6) -> void:
	add_collision_exception_with(body)
	get_tree().create_timer(seconds).timeout.connect(func() -> void:
		if is_instance_valid(self) and is_instance_valid(body):
			remove_collision_exception_with(body))

func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	if lodged and is_instance_valid(lodged_in):
		var spot := lodged_spot()
		state.linear_velocity = (spot - state.transform.origin) / maxf(state.step, 0.0001)
		state.angular_velocity = lodged_spin
		return
	var held := held_at_edge(state.transform.origin, state.linear_velocity, VoidZone.sun_position())
	if held.is_empty():
		return
	var t := state.transform
	t.origin = held[0]
	state.transform = t
	state.linear_velocity = Vector2.ZERO
	state.angular_velocity = 0.0

static func held_at_edge(pos: Vector2, velocity: Vector2, sun: Vector2) -> Array:
	var out := pos - sun
	var d := out.length()
	if d < VOID_STOP_RADIUS or velocity.dot(out) <= 0.0:
		return []
	if d > _VOID.EDGE_RADIUS:
		return [pos]
	return [sun + out / d * VOID_STOP_RADIUS]

static func void_return_point(pos: Vector2, sun: Vector2) -> Vector2:
	var out := pos - sun
	return sun + (out.normalized() if out.length() > 0.0 else Vector2.RIGHT) * VOID_RETURN_RADIUS


func to_row() -> Dictionary:
	var v := linear_velocity
	var ship := get_parent() as Ship
	if ship:
		v = ship.linear_velocity
	return {
		"x": global_position.x, "y": global_position.y, "rot": global_rotation,
		"vx": v.x, "vy": v.y, "spin": angular_velocity if is_loose() else 0.0,
		"label": label, "handled": handled, "clamped": is_clamped(),
		"section": section, "lodged": lodged, "lodged_x": lodged_offset.x, "lodged_y": lodged_offset.y,
		"buried": buried, "component": component,
		"stacked": ship.stack.find(self) + 1 if ship else 0,
	}

static func from_row(world: Node, row: Dictionary) -> Freight:
	var f := _blank_for(row)
	Sections.apply(f, str(row.get("section", "")))
	Components.apply(f, str(row.get("component", "")))
	f.label = str(row.get("label", f.label))
	f.lodged = bool(row.get("lodged", false))
	f.lodged_offset = Vector2(float(row.get("lodged_x", 0.0)), float(row.get("lodged_y", 0.0)))
	f.buried = bool(row.get("buried", false))
	f.handled = bool(row.get("handled", false))
	world.add_child(f)
	f.global_position = Vector2(float(row.get("x", 0.0)), float(row.get("y", 0.0)))
	f.global_rotation = float(row.get("rot", 0.0))
	f.linear_velocity = Vector2(float(row.get("vx", 0.0)), float(row.get("vy", 0.0)))
	f.angular_velocity = float(row.get("spin", 0.0))
	return f

# ScrapBlock is loaded by path: naming a subclass closes a cycle.
static func _blank_for(row: Dictionary) -> Freight:
	if row.has("scrap_value"):
		return load("res://entities/freight/ScrapBlock.gd").blank_from_row(row)
	return Freight.new()

static func snapshot_all(tree: SceneTree) -> Array:
	var rows := []
	for node in tree.get_nodes_in_group("freight"):
		var f := node as Freight
		if f and not f.is_aboard_derelict() and not f.is_queued_for_deletion():
			rows.append(f.to_row())
	return rows

static func restore_all(world: Node, rows: Array, progress: Progress = null) -> Freight:
	var clamped: Freight = null
	var stacked := {}
	for row in rows:
		if not row is Dictionary:
			continue
		var id := str(row.get("section", ""))
		if id != "" and not Sections.exists(id):
			continue
		if id != "" and progress and progress.holds(Progress.SEATED_SECTIONS, id):
			continue
		var part := str(row.get("component", ""))
		if part != "" and not Components.exists(part):
			continue
		var f := from_row(world, row)
		var place := int(row.get("stacked", 0))
		if place > 0:
			stacked[place] = f
		elif bool(row.get("clamped", false)) and clamped == null:
			clamped = f
			f.process_mode = Node.PROCESS_MODE_DISABLED
	if clamped and not stacked.is_empty():
		var places := stacked.keys()
		places.sort()
		var kept: Array = []
		for place in places:
			var piece: Freight = stacked[place]
			piece.process_mode = Node.PROCESS_MODE_DISABLED
			kept.append(piece)
		clamped.set_meta(STACK_META, kept)
	return clamped

static func clear_all(tree: SceneTree) -> void:
	for node in tree.get_nodes_in_group("freight"):
		var f := node as Freight
		if f == null:
			continue
		var ship := f.get_parent() as Ship
		if ship:
			ship.discard_freight()
		f.remove_from_group("freight")
		f.queue_free()

const STACK_META := &"stack_rest"

static func unpack_stack(f: Freight) -> void:
	if f == null or not is_instance_valid(f) or not f.has_meta(STACK_META):
		return
	for piece in f.get_meta(STACK_META):
		if piece is Freight and is_instance_valid(piece):
			(piece as Freight).process_mode = Node.PROCESS_MODE_INHERIT
	f.remove_meta(STACK_META)

func draws_ship_in() -> bool:
	return false

func stands_fast() -> bool:
	return false

func release_parent(fallback: Node) -> Node:
	return fallback

func stacks() -> bool:
	return false

func stays_square() -> bool:
	return true

func front_lug() -> Vector2:
	return lug_position

func offer_lug(_nose: Vector2) -> void:
	pass

func _redraw_lug() -> void:
	if _lug_line:
		_lug_line.points = _lug_shape()
	if _reach_line:
		_reach_line.points = _lug_shape()

func lug_global() -> Vector2:
	return to_global(lug_position)

func lug_facing_global() -> Vector2:
	return lug_facing.rotated(global_rotation).normalized()

static func in_reach(nose: Vector2, lug: Vector2, reach := MAGNET_RANGE) -> bool:
	return nose.distance_to(lug) <= reach

func magnet_step(target: Transform2D, carrier_velocity: Vector2) -> bool:
	lodged = false
	lodged_in = null
	var gap := target.origin - global_position
	var turn := wrapf(target.get_rotation() - global_rotation, -PI, PI)
	if is_seated(gap, turn):
		end_slip()
		return true
	var pull := magnet_motion(gap, turn)
	linear_velocity = carrier_velocity + pull[0]
	angular_velocity = pull[1]
	_slip_past_loose(pull[0])
	return false

var _slipped: Array[PhysicsBody2D] = []

# Without this, a body caught between load and nose accelerates the ship backwards forever.
func _slip_past_loose(pull: Vector2) -> void:
	if not is_inside_tree():
		return
	var rid := get_rid()
	var q := PhysicsShapeQueryParameters2D.new()
	q.collision_mask = collision_mask
	q.exclude = [rid]
	q.margin = SLIP_MARGIN
	q.motion = pull * get_physics_process_delta_time()
	var space := get_world_2d().direct_space_state
	var excepted := get_collision_exceptions()
	for i in PhysicsServer2D.body_get_shape_count(rid):
		q.shape_rid = PhysicsServer2D.body_get_shape(rid, i)
		q.transform = global_transform * PhysicsServer2D.body_get_shape_transform(rid, i)
		for hit in space.intersect_shape(q, 16):
			var body := hit.collider as RigidBody2D
			if body == null or body.freeze or body in excepted or body in _slipped:
				continue
			_slipped.append(body)
			add_collision_exception_with(body)

func end_slip(seconds := 0.6) -> void:
	for body in _slipped:
		if is_instance_valid(body):
			part_from(body, seconds)
	_slipped.clear()

func magnet_shortfall(target: Transform2D) -> Vector2:
	var gap := target.origin - global_position
	return Vector2(gap.length(), wrapf(target.get_rotation() - global_rotation, -PI, PI))

static func magnet_motion(gap: Vector2, turn: float) -> Array:
	var v := (gap * MAGNET_GAIN).limit_length(MAGNET_SPEED)
	if v.length() < 20.0 and gap.length() > 0.0:
		v = gap.normalized() * minf(20.0, gap.length() * 60.0)
	var w := clampf(turn * MAGNET_GAIN, -MAGNET_SPIN, MAGNET_SPIN)
	return [v, w]

static func is_seated(gap: Vector2, turn: float) -> bool:
	return gap.length() <= SEAT_DISTANCE and absf(turn) <= SEAT_ANGLE

static func clamped_pose(lug_pos: Vector2, facing: Vector2, nose: Vector2) -> Transform2D:
	var rot := Vector2.LEFT.angle() - facing.angle()
	return Transform2D(rot, nose - lug_pos.rotated(rot))

static func box_inertia(points: PackedVector2Array, m: float) -> float:
	if points.is_empty():
		return 0.0
	var box := bounds(points)
	return m * (box.size.x * box.size.x + box.size.y * box.size.y) / 12.0 \
		+ m * box.get_center().length_squared()

func own_center() -> Vector2:
	return bounds(outline).get_center()

static func bounds(points: PackedVector2Array) -> Rect2:
	var box := Rect2(points[0], Vector2.ZERO)
	for p in points:
		box = box.expand(p)
	return box

func _details() -> Array[Node2D]:
	var out: Array[Node2D] = []
	out.assign(Sections.detail(art, outline))
	return out

func _lug_shape() -> PackedVector2Array:
	var across := lug_facing.orthogonal().normalized()
	return PackedVector2Array([lug_position + across * 8.0, lug_position - across * 8.0])

func body_tint() -> Color:
	return Sections.body_color(art)

func _build_visual() -> Node2D:
	var root := Node2D.new()
	root.name = "Visual"
	var body := Polygon2D.new()
	body.polygon = outline
	body.color = body_tint()
	root.add_child(body)
	_body = body
	for detail in _details():
		root.add_child(detail)
	var edge := Line2D.new()
	edge.points = outline
	edge.closed = true
	edge.width = 1.0
	edge.default_color = edge_color
	root.add_child(edge)
	_edge = edge
	var lug := Line2D.new()
	lug.points = _lug_shape()
	lug.width = 3.0
	lug.default_color = Colors.HULL_LIGHT
	root.add_child(lug)
	_lug_line = lug
	var reach := Line2D.new()
	reach.points = lug.points
	reach.width = REACH_WIDTH
	reach.default_color = Colors.SUCCESS
	reach.visible = reach_lit
	root.add_child(reach)
	_reach_line = reach
	return root
