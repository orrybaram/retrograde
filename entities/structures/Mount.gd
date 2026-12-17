extends Node2D
class_name Mount

const SEAT_RANGE := 40.0
const SEAT_ANGLE := deg_to_rad(30.0)
const SEAT_TIME := 0.5
const CLUNK_BURST := 2.0
const CLUNK_DENSITY := 3.0
const CLUNK_SHAKE_INTENSITY := 2.5
const CLUNK_SHAKE_DURATION := 0.4
const CLUNK_FELT_WITHIN := 1500.0
const CUT_LIP := 3.0
const BOLT_PITCH := 10.0
const BOLT_INSET := 6.0
const SLAG_EVERY := 3
const CUT_STEP := 2.0
const MIN_CUT := 8.0
const MIN_CUT_SHARE := 0.1
const COLLISION_CLEARANCE := 2.0
const BURIED_EXPOSED := 62.0
const ALARM_LAMP_SETBACK := 7.0

@export var section := Sections.FUEL_TANK
@export var part: NodePath
@export var collision: NodePath
@export var section_start_offset := Vector2(-460, 110)
@export var section_start_rotation := 0.25
@export var start_on_planet := false
@export var start_buried := false
@export var buried_pull_threshold := Freight.DEFAULT_PULL_THRESHOLD

var seated := false
var _minimap_target: SectionMinimapTarget = null
var _part: Polygon2D
var _collision: CollisionPolygon2D
var _gaps: Array[PackedVector2Array] = []
var _tracking: NodeTrackingTarget
var _seating: Tween
var alarm: CutAlarm
var _readout: Readout
var _calling := false
var _sonar: SonarSurface
var _glow: SonarGlow

const CALL_SPEED := 1100.0
const CALL_PAST := 600.0
const CALL_WIDTH := 3.0
const CALL_ALPHA := 0.6
const ANSWER_REACH := 1.6
const ANSWER_WIDTH := 5.0
const ANSWER_ALPHA := 0.8

func _ready() -> void:
	add_to_group("mounts")
	add_to_group("sonar_listeners")
	z_index = 1
	_readout = Readout.on(self)
	_part = get_node_or_null(part) as Polygon2D
	_collision = get_node_or_null(collision) as CollisionPolygon2D
	if _part:
		_gaps = exposed_regions(_part.polygon, _covers())
		_build_alarm()
		_build_sonar()
	EventBus.planets_restored.connect(refresh)
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	_show_seated(gs != null and gs.progress.holds(Progress.SEATED_SECTIONS, section))
	_register_with_minimap.call_deferred()

func _register_with_minimap() -> void:
	var minimap := Minimap.get_instance(get_tree())
	if minimap:
		_minimap_target = SectionMinimapTarget.new(self)
		minimap.register_target(_minimap_target)

func _exit_tree() -> void:
	if _minimap_target:
		var minimap := Minimap.get_instance(get_tree())
		if minimap:
			minimap.unregister_target(_minimap_target)
		_minimap_target = null

static func for_section(tree: SceneTree, id: String) -> Mount:
	for node in tree.get_nodes_in_group("mounts"):
		var m := node as Mount
		if m and m.section == id:
			return m
	return null

static func accepting(tree: SceneTree, f: Freight) -> Mount:
	if f == null or f.section == "":
		return null
	var m := for_section(tree, f.section)
	return m if m and m.fits(f) else null

func fits(f: Freight) -> bool:
	return not seated and f != null and f.section == section \
		and matching_seat(f.global_transform, seats()) >= 0

func seats() -> Array[Transform2D]:
	var out: Array[Transform2D] = [global_transform, global_transform * Transform2D(PI, Vector2.ZERO)]
	if _part == null:
		return out
	var to_me := global_transform.affine_inverse() * _part.global_transform
	for gap in _gaps:
		var at := to_me * Freight.bounds(gap).get_center()
		if at.length() < 1.0:
			continue
		out.append(global_transform * Transform2D(0.0, at))
		out.append(global_transform * Transform2D(PI, at))
	return out

static func matching_seat(piece: Transform2D, seat_poses: Array[Transform2D]) -> int:
	for i in seat_poses.size():
		if in_tolerance(piece, seat_poses[i]):
			return i
	return -1

static func in_tolerance(piece: Transform2D, mount: Transform2D) -> bool:
	return piece.origin.distance_to(mount.origin) <= SEAT_RANGE \
		and absf(angle_difference(piece.get_rotation(), mount.get_rotation())) <= SEAT_ANGLE

func readout_rows() -> Array[ReadoutRow]:
	var out: Array[ReadoutRow] = [ReadoutRow.make(Loc.t(&"READOUT_STATE"), Loc.t(&"READOUT_SEATED") if seated else Loc.t(&"READOUT_EMPTY"))]
	if not seated:
		out.append(ReadoutRow.make(Loc.t(&"READOUT_SECTION"), Loc.t(&"READOUT_LOCATED") if marks_section() else Loc.t(&"READOUT_MISSING")))
	out.append(ReadoutRow.make(Loc.t(&"READOUT_EDGE"), Loc.t(&"READOUT_TORCH_CUT")))
	out.append(ReadoutRow.make(Loc.t(&"READOUT_FRACTURE"), Loc.t(&"READOUT_NONE")))
	return out

func readout_bounds() -> Rect2:
	if _part == null:
		return Rect2(global_position, Vector2.ZERO)
	var out := Rect2()
	var any := false
	var shapes: Array[PackedVector2Array] = _gaps
	if seated or _gaps.is_empty():
		shapes = [_part.polygon]
	for shape in shapes:
		for point in shape:
			var at := _part.global_transform * point
			out = out.expand(at) if any else Rect2(at, Vector2.ZERO)
			any = true
	return out

func marks_section() -> bool:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	return gs != null and gs.progress.holds(Progress.FOUND_SECTIONS, section)

func sonar_point() -> Vector2:
	return global_position

func on_sonar_touched(_strength := 1.0) -> void:
	pass

func on_swept() -> void:
	call_section()

func call_section() -> bool:
	if seated or _calling:
		return false
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs == null or gs.progress.holds(Progress.FOUND_SECTIONS, section):
		return false
	var f := _find_section()
	if f == null or not f.is_loose():
		return false
	_calling = true
	var gap := global_position.distance_to(f.global_position)
	SonarEcho.travel(self, Vector2.ZERO, Colors.HULL_LIGHT, gap + CALL_PAST, CALL_SPEED, CALL_WIDTH, CALL_ALPHA)
	get_tree().create_timer(gap / CALL_SPEED, false).timeout.connect(_section_answers.bind(f))
	return true

func is_calling() -> bool:
	return _calling

func _section_answers(f: Freight) -> void:
	if not is_instance_valid(f) or not is_inside_tree():
		_calling = false
		return
	var gap := global_position.distance_to(f.global_position)
	SonarEcho.travel(f, Vector2.ZERO, Colors.HULL_LIGHT, gap * ANSWER_REACH, CALL_SPEED, ANSWER_WIDTH, ANSWER_ALPHA)
	f.flash_released()
	get_tree().create_timer(gap / CALL_SPEED, false).timeout.connect(func() -> void:
		_calling = false
		Sfx.play(&"section_answer")
		var gs := get_tree().get_first_node_in_group("game_state") as GameState
		if gs:
			gs.find_section(section, Loc.t(&"READOUT_LOCATED")))

func tracking_target() -> NodeTrackingTarget:
	if _tracking == null:
		_tracking = NodeTrackingTarget.new(self, Loc.t(&"READOUT_MOUNT"), 60.0)
	return _tracking

func refresh() -> void:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	_show_seated(gs != null and gs.progress.holds(Progress.SEATED_SECTIONS, section))
	ensure_section()

func ensure_section() -> void:
	var piece := _find_section()
	if seated:
		if piece:
			piece.remove_from_group("freight")
			piece.queue_free()
		return
	var anchor := start_anchor()
	if piece == null:
		if anchor == null:
			return
		var world := get_tree().get_first_node_in_group("ship")
		world = world.get_parent() if world else get_parent()
		var offset := start_offset(anchor)
		var turn := section_start_rotation
		if start_buried and anchor is Planet:
			turn += offset.angle() + PI
		piece = Freight.spawn_section(world, section, anchor.to_global(offset), anchor.global_rotation + turn)
		piece.lodge_in(anchor, offset)
		if start_buried and anchor is Planet:
			piece.bury_in(anchor, buried_pull_threshold)
	elif piece.lodged and anchor:
		piece.lodge_in(anchor, piece.lodged_offset)
		piece.bury_in(anchor, buried_pull_threshold if piece.is_buried() else 0.0)

func start_anchor() -> Node2D:
	var station := get_parent() as Node2D
	if start_on_planet and station and station.get_parent() is Planet:
		return station.get_parent() as Node2D
	return station

func start_offset(anchor: Node2D) -> Vector2:
	var planet := anchor as Planet
	if start_buried and planet:
		var sun_dir := (VoidZone.sun_position() - planet.global_position).normalized()
		var local_dir := planet.global_transform.basis_xform_inv(sun_dir).normalized()
		var half_length := Freight.bounds(PackedVector2Array(Sections.DATA[section]["outline"])).size.x * 0.5
		return local_dir * (authored_ground_radius(planet) + half_length - BURIED_EXPOSED)
	return section_start_offset

static func ground_radius(planet: Planet) -> float:
	return planet.radius * maxf(planet.collision_radius_ratio, 1.0)

static func authored_ground_radius(planet: Planet) -> float:
	return planet.authored_radius() * maxf(planet.collision_radius_ratio, 1.0)

func seat(f: Freight) -> void:
	if seated or f == null:
		return
	seated = true
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs:
		gs.progress.mark(Progress.SEATED_SECTIONS, section)
	f.remove_from_group("freight")
	f.remove_from_group("sonar_listeners")
	f.process_mode = Node.PROCESS_MODE_DISABLED
	var poses := seats()
	var home := poses[maxi(matching_seat(f.global_transform, poses), 0)]
	f.reparent(self, true)
	NavSystem.clear()
	_seating = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_seating.tween_property(f, "transform", global_transform.affine_inverse() * home, SEAT_TIME)
	_seating.tween_callback(func() -> void:
		Mount.clunk(self)
		f.queue_free()
		_show_seated(true)
		Sfx.play(&"section_seat")
		EventBus.section_seated.emit(section))

func is_seating() -> bool:
	return _seating != null and _seating.is_running()

func _show_seated(on: bool) -> void:
	var changed := on != seated
	seated = on
	if _part:
		_part.visible = on
	if alarm:
		alarm.active = not on
	if _sonar:
		_sonar.visible = not on
		if changed:
			_glow.clear()
	Mount.recut.call_deferred(_collision, get_tree())
	queue_redraw()

# Call deferred: shapes can't change during a physics step.
static func recut(collision: CollisionPolygon2D, tree: SceneTree) -> void:
	if collision == null or not is_instance_valid(collision) or tree == null:
		return
	for piece in collision.get_meta("cut_pieces", []):
		if is_instance_valid(piece):
			piece.queue_free()
	var holes: Array[PackedVector2Array] = []
	for node in tree.get_nodes_in_group("mounts"):
		var m := node as Mount
		if m and m._collision == collision and not m.seated and m._part:
			var to_collision := collision.transform.affine_inverse() * m._part_to_station()
			for gap in m._gaps:
				holes.append(to_collision * gap)
	collision.disabled = not holes.is_empty()
	var pieces: Array[CollisionPolygon2D] = []
	if not holes.is_empty():
		for poly in cut_polygon(collision.polygon, holes):
			var piece := CollisionPolygon2D.new()
			piece.name = "CutCollision"
			piece.polygon = poly
			piece.transform = collision.transform
			collision.get_parent().add_child(piece)
			pieces.append(piece)
	collision.set_meta("cut_pieces", pieces)

static func cut_polygon(poly: PackedVector2Array, holes: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	var pieces: Array[PackedVector2Array] = [poly]
	for hole in holes:
		var grown := Geometry2D.offset_polygon(hole, COLLISION_CLEARANCE)
		var cutter: PackedVector2Array = grown[0] if not grown.is_empty() else hole
		var next: Array[PackedVector2Array] = []
		for p in pieces:
			# Drop clockwise results: a collision polygon can't hold a hole.
			next.append_array(Geometry2D.clip_polygons(p, cutter).filter(
				func(q: PackedVector2Array) -> bool: return not Geometry2D.is_polygon_clockwise(q)))
		pieces = next
	return pieces

static func exposed_regions(part_poly: PackedVector2Array, covers: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	var regions: Array[PackedVector2Array] = [part_poly]
	for cover in covers:
		var next: Array[PackedVector2Array] = []
		for r in regions:
			next.append_array(Geometry2D.clip_polygons(r, cover))
		regions = next
	var out: Array[PackedVector2Array] = []
	for r in regions:
		if Polygons.unsigned_area(r) > 1.0:
			out.append(r)
	return out

func _covers() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for sibling in _part.get_parent().get_children():
		var p := sibling as Polygon2D
		if p and p != _part:
			out.append(_part.transform.affine_inverse() * p.transform * p.polygon)
	return out

func _part_to_station() -> Transform2D:
	var station := get_parent() as Node2D
	return station.global_transform.affine_inverse() * _part.global_transform

func _find_section() -> Freight:
	for node in get_tree().get_nodes_in_group("freight"):
		var f := node as Freight
		if f and f.section == section and not f.is_queued_for_deletion():
			return f
	return null

static func clunk(at: Node2D, offset := Vector2.ZERO, felt := true) -> void:
	var ship := at.get_tree().get_first_node_in_group("ship") as Ship
	var parent := ship.get_parent() if ship else at.get_parent()
	var station := at.get_parent() as RigidBody2D
	var velocity := station.linear_velocity if station else Vector2.ZERO
	var point := at.to_global(offset)
	if felt:
		Sfx.play_at(&"mount_clunk", point)
	ClampFX.burst(parent, point, velocity, CLUNK_BURST, CLUNK_DENSITY)
	HarvestJuice.ring(parent, point, Color(Colors.CREAM, Ship.CLAMP_RING_ALPHA), 70.0, velocity)
	HarvestJuice.ring(parent, point, Color(Colors.PRIMARY, Ship.CLAMP_RING_ALPHA), 120.0, velocity)
	if felt and ship and ship.global_position.distance_to(point) <= CLUNK_FELT_WITHIN:
		ship.damage_shake_time = CLUNK_SHAKE_DURATION
		ship.damage_shake_current_intensity = CLUNK_SHAKE_INTENSITY


func _build_alarm() -> void:
	alarm = CutAlarm.new()
	alarm.name = "Alarm"
	var to_me := global_transform.affine_inverse() * _part.global_transform
	var covers := _covers()
	for gap in _gaps:
		var longest: Array = []
		for edge in cut_edges(Freight.bounds(gap), covers):
			var from: Vector2 = to_me * edge[0]
			var to: Vector2 = to_me * edge[1]
			var inward := to_me.basis_xform(edge[2]).normalized()
			alarm.segments.append([from + inward * CUT_LIP, to + inward * CUT_LIP, inward])
			if longest.is_empty() or from.distance_to(to) > longest[0].distance_to(longest[1]):
				longest = [from, to, inward]
		if not longest.is_empty():
			alarm.lamps.append((longest[0] + longest[1]) * 0.5 - longest[2] * ALARM_LAMP_SETBACK)
	add_child(alarm)

func _build_sonar() -> void:
	var mat := SonarMaterial.make(0.0, 1.0, false)
	mat.reactive = true
	mat.discoverable = true
	_sonar = SonarSurface.new()
	_sonar.name = "CutSonar"
	_sonar.sonar_material = mat
	add_child(_sonar)
	_sonar.set_polylines(cut_lines(), true)
	_glow = SonarGlow.on(_sonar)
	var to_me := global_transform.affine_inverse() * _part.global_transform
	for gap in _gaps:
		_glow.fill_polygons.append(to_me * gap)

func cut_lines() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if _part == null:
		return out
	var to_me := global_transform.affine_inverse() * _part.global_transform
	var covers := _covers()
	for gap in _gaps:
		for line in join_edges(cut_edges(Freight.bounds(gap), covers), CUT_LIP):
			out.append(to_me * line)
	return out

static func join_edges(edges: Array, inset := 0.0) -> Array[PackedVector2Array]:
	var left := edges.duplicate()
	var out: Array[PackedVector2Array] = []
	while not left.is_empty():
		var first: Array = left.pop_front()
		var pts: Array[Vector2] = [first[0], first[1]]
		var shifts: Array[Vector2] = [first[2], first[2]]
		var grew := true
		while grew:
			grew = false
			for e in left:
				var a: Vector2 = e[0]
				var b: Vector2 = e[1]
				var inward: Vector2 = e[2]
				if a.is_equal_approx(pts[-1]) or b.is_equal_approx(pts[-1]):
					pts.append(b if a.is_equal_approx(pts[-1]) else a)
					shifts[-1] += inward
					shifts.append(inward)
				elif a.is_equal_approx(pts[0]) or b.is_equal_approx(pts[0]):
					pts.push_front(b if a.is_equal_approx(pts[0]) else a)
					shifts[0] += inward
					shifts.push_front(inward)
				else:
					continue
				left.erase(e)
				grew = true
				break
		var line := PackedVector2Array()
		for i in pts.size():
			line.append(pts[i] + shifts[i] * inset)
		if (pts[1] - pts[0]).orthogonal().dot(shifts[0]) < 0.0:
			line.reverse()
		out.append(line)
	return out

func _draw() -> void:
	if seated or _part == null:
		return
	var to_me := global_transform.affine_inverse() * _part.global_transform
	var covers := _covers()
	for gap in _gaps:
		var box := Freight.bounds(gap)
		for edge in cut_edges(box, covers):
			_draw_cut_edge(to_me, edge[0], edge[1], edge[2])

static func cut_edges(box: Rect2, covers: Array[PackedVector2Array]) -> Array:
	var tl := box.position
	var br := box.end
	var tr := Vector2(br.x, tl.y)
	var bl := Vector2(tl.x, br.y)
	var candidates := [
		[tl, tr, Vector2.DOWN], [bl, br, Vector2.UP],
		[tl, bl, Vector2.RIGHT], [tr, br, Vector2.LEFT],
	]
	var out := []
	for e in candidates:
		out.append_array(_held_stretches(e, covers))
	return out

static func _held_stretches(e: Array, covers: Array[PackedVector2Array]) -> Array:
	var from: Vector2 = e[0]
	var to: Vector2 = e[1]
	var length := from.distance_to(to)
	var steps := maxi(1, ceili(length / CUT_STEP))
	var out := []
	var start := -1
	for i in steps + 1:
		var held := false
		if i < steps:
			var probe := from.lerp(to, (i + 0.5) / steps) - (e[2] as Vector2) * 2.0
			for cover in covers:
				if Geometry2D.is_point_in_polygon(probe, cover):
					held = true
					break
		if held and start < 0:
			start = i
		elif not held and start >= 0:
			var a := from.lerp(to, float(start) / steps)
			var b := from.lerp(to, float(i) / steps)
			if a.distance_to(b) >= minf(maxf(MIN_CUT, length * MIN_CUT_SHARE), length):
				out.append([a, b, e[2]])
			start = -1
	return out

static func bolt_stations(length: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var count := int(floor(length / BOLT_PITCH))
	if count < 1:
		return out
	var start := (length - (count - 1) * BOLT_PITCH) * 0.5
	for i in count:
		out.append(start + i * BOLT_PITCH)
	return out

func _draw_cut_edge(to_me: Transform2D, from: Vector2, to: Vector2, inward: Vector2) -> void:
	var along := (to - from).normalized()
	var length := from.distance_to(to)
	var lip := PackedVector2Array([from, to, to + inward * CUT_LIP, from + inward * CUT_LIP])
	draw_colored_polygon(to_me * lip, Colors.HULL_DARK)
	draw_line(to_me * (from + inward * CUT_LIP), to_me * (to + inward * CUT_LIP), Colors.HULL_LIGHT, 1.0)
	var stations := bolt_stations(length)
	for i in stations.size():
		var at := from + along * stations[i] - inward * (BOLT_INSET - CUT_LIP)
		draw_circle(to_me * at, 1.8, Colors.SPACE_BG)
		draw_arc(to_me * at, 1.8, 0.0, TAU, 8, Colors.HULL_LIGHT, 1.0)
		if i % SLAG_EVERY == 1:
			draw_circle(to_me * (from + along * (stations[i] + 3.0) + inward * (CUT_LIP + 1.5)), 1.4, Color(Colors.CREAM, 0.55))
	for f: float in [0.25, 0.75]:
		var base := from + along * length * f + inward * CUT_LIP
		var stub := PackedVector2Array([
			base - along * 2.5, base + along * 2.5,
			base + along * 2.5 + inward * 7.0, base - along * 2.5 + inward * 7.0,
		])
		draw_colored_polygon(to_me * stub, Colors.HULL_MID)
		draw_line(to_me * (base - along * 2.5 + inward * 7.0), to_me * (base + along * 2.5 + inward * 7.0), Colors.HULL_LIGHT, 1.0)
