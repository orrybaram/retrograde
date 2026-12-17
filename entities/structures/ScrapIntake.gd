extends Node2D
class_name ScrapIntake

const INTAKE_RANGE := 100.0
const CATCH_OFFSET := Vector2(0.0, -80.0)
const TRACK_ARRIVAL := INTAKE_RANGE + 80.0
const INTAKE_TIME := 2.4
const INTAKE_SCALE := 0.6
const OPEN_RANGE := 420.0
const HATCH_TIME := 0.7
const HATCH_HALF := 40.0
const LEAF_DEPTH := 8.0
const BEAM_HEIGHT := 190.0
const CREW_TOW := &"crew_tow"
const DELIVER_BIG_HAUL := 100.0
const TRACK_LABEL := &"NAV_CARGO_BAY"

@export var claw: NodePath
@export var underside := false

var _tracking: NodeTrackingTarget
var _claw: DorsalClaw
var _drop: Node2D
var _beams: Array[Tween] = []
var _taking: Array[Node2D] = []
var _owed: Dictionary = {}
var hatch := 0.0
var _clock := 0.0
var _well: Polygon2D

func _ready() -> void:
	add_to_group("scrap_intakes")
	z_index = 2
	_claw = get_node_or_null(claw) as DorsalClaw
	if _claw:
		_claw.takes_scrap = func(f: Freight) -> bool: return takes(f) and (f as ScrapBlock).is_big() and is_open()
	EventBus.planets_restored.connect(_let_go_all)
	_drop = Node2D.new()
	_drop.name = "Catch"
	add_child(_drop)
	_well = Polygon2D.new()
	_well.name = "Well"
	_well.polygon = PackedVector2Array([Vector2(-2000, -4000), Vector2(2000, -4000), Vector2(2000, 0), Vector2(-2000, 0)])
	_well.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_well.z_index = -1
	add_child(_well)

static func find(tree: SceneTree) -> ScrapIntake:
	var any: ScrapIntake = null
	for node in tree.get_nodes_in_group("scrap_intakes"):
		var intake := node as ScrapIntake
		if intake and not intake.underside:
			return intake
		if any == null:
			any = intake
	return any

static func nearest(tree: SceneTree, block: Node2D) -> ScrapIntake:
	var best: ScrapIntake = null
	var best_d := INF
	for node in tree.get_nodes_in_group("scrap_intakes"):
		var intake := node as ScrapIntake
		if intake == null or not intake.takes_here(block):
			continue
		var d := block.global_position.distance_squared_to(intake.catch_point())
		if d < best_d:
			best = intake
			best_d = d
	return best

static func accepting(tree: SceneTree, f: Freight) -> ScrapIntake:
	if not takes(f):
		return null
	var intake := nearest(tree, f)
	return intake if intake and intake.fits(f) else null

func fits(f: Freight) -> bool:
	if not takes_here(f) or not is_open():
		return false
	if (f as ScrapBlock).is_part():
		return _arm_reaches(f)
	return _arm_reaches(f) or f.global_position.distance_to(catch_point()) <= INTAKE_RANGE

static func takes(f: Node) -> bool:
	return f is ScrapBlock and not (f as ScrapBlock).is_chunk()

func takes_here(f: Node) -> bool:
	return takes(f) and not (underside and ((f as ScrapBlock).artifact or (f as ScrapBlock).is_part()))

func _arm_reaches(f: Freight) -> bool:
	return _claw != null and f is ScrapBlock and (f as ScrapBlock).is_big() and _claw.in_reach(f)

func has_arm() -> bool:
	return _claw != null and _claw.is_working()

func is_arm_busy() -> bool:
	return has_arm() and _claw.is_full()

func intake_point(block: ScrapBlock = null) -> Vector2:
	return _claw.drop_world() if has_arm() and block != null and block.is_big() else catch_point()

func catch_point() -> Vector2:
	return to_global(CATCH_OFFSET)

func hatch_point() -> Vector2:
	return global_position

func is_open() -> bool:
	var port := _port()
	return port == null or port.is_open()

func _port() -> SpacePort:
	var station := get_parent()
	if station == null:
		return null
	for node in get_tree().get_nodes_in_group("space_ports"):
		if node is SpacePort and station.is_ancestor_of(node):
			return node
	return null

func _physics_process(_dt: float) -> void:
	for node in get_tree().get_nodes_in_group("freight"):
		var block := node as ScrapBlock
		if block and block.is_loose() and not block in _taking and fits(block):
			seat(block)

func _process(delta: float) -> void:
	_clock += delta
	_drop.global_position = _bay_point(_carried())
	var want := 1.0 if wants_open() else 0.0
	var was := hatch
	hatch = move_toward(hatch, want, delta / HATCH_TIME)
	if hatch != was or hatch > 0.0:
		queue_redraw()

func wants_open() -> bool:
	for block in _taking:
		if not _bound_for_locker(block):
			return true
	if not is_open():
		return false
	if _claw and _claw.piece and is_instance_valid(_claw.piece) and not _bound_for_locker(_claw.piece):
		return true
	var over := catch_point()
	var drop := intake_point(_carried())
	for group in [&"freight", CREW_TOW]:
		for node in get_tree().get_nodes_in_group(group):
			if not takes(node) or _bound_for_locker(node) or nearest(get_tree(), node) != self:
				continue
			var at := (node as Node2D).global_position
			if minf(at.distance_to(over), at.distance_to(drop)) <= OPEN_RANGE:
				return true
	return false

func _bound_for_locker(block: Node) -> bool:
	return has_arm() and block is ScrapBlock and (block as ScrapBlock).artifact

func seat(f: Freight, wait := 0.0) -> void:
	var block := f as ScrapBlock
	if block == null or not takes(block) or block in _taking:
		return
	if block.seeds:
		_seat_seeds(block, wait)
		return
	if block.is_part():
		_seat_part(block, wait)
		return
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs:
		if block.artifact:
			gs.progress.record_artifact()
			gs.write_log(ShipLog.SYS, Loc.t(&"NAV_ARTIFACT"), Loc.t(&"SHIPLOG_STORED"), ShipLog.INFO, false)
		else:
			gs.stores += block.value
			gs.progress_delivery(block.value)
			_owed[block] = block.value
	_take(block, true, wait)
	if gs:
		Save.save_delivery(gs.stores, get_tree())
	NavSystem.clear()

func _seat_seeds(drawer: ScrapBlock, wait: float) -> void:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs:
		gs.progress.hold_seeds(drawer.bumps)
	_take(drawer, false, wait)
	if gs:
		Save.save_delivery(gs.stores, get_tree())
	NavSystem.clear()

func _seat_part(piece: ScrapBlock, wait: float) -> void:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs:
		gs.progress.mark(Progress.GLOBE_PARTS_IN, piece.part)
		gs.write_log(ShipLog.SYS, piece.label, Loc.t(&"SHIPLOG_STORED"), ShipLog.INFO, false)
	_take(piece, false, wait)
	if gs:
		Save.save_delivery(gs.stores, get_tree())
	NavSystem.clear()

func seat_all(blocks: Array) -> void:
	var wait := 0.0
	for f in blocks:
		if f is ScrapBlock and is_instance_valid(f) and not f in _taking:
			seat(f, wait)
			wait += STACK_GAP

const STACK_GAP := 0.8

func take_crew(block: ScrapBlock, wait := 0.0) -> void:
	if block == null or block in _taking:
		return
	_take(block, false, wait, true)

func _take(block: ScrapBlock, paid: bool, wait := 0.0, crew := false) -> void:
	var value := block.value
	var artifact := block.artifact
	var tallow := block.tallow
	block.handled = false
	block.remove_from_group("freight")
	block.remove_from_group("sonar_listeners")
	block.remove_from_group(CREW_TOW)
	block.process_mode = Node.PROCESS_MODE_DISABLED
	_taking.append(block)
	if _arm_reaches(block):
		_claw.take_scrap(block, _swallowed.bind(block, value, paid, artifact, false, tallow), crew)
		return
	block.reparent(_well, true)
	# Freight._ready raises it, which lifts it out of the well's clip.
	block.z_index = 0
	var from := block.global_position
	var turn := block.global_rotation
	var level := global_rotation + (PI if underside else 0.0)
	var size := block.scale
	var draw_in := func(t: float) -> void:
		if not is_instance_valid(block):
			return
		Sfx.hold_at(&"tractor", self, t)
		var e := t * t * (3.0 - 2.0 * t)
		block.global_position = from.lerp(hatch_point(), e)
		block.global_rotation = lerp_angle(turn, level, minf(t * 1.6, 1.0))
		var below := clampf((t - 0.75) / 0.25, 0.0, 1.0)
		block.scale = size.lerp(size * INTAKE_SCALE, below)
		block.modulate = Color(1, 1, 1, 1.0 - below).lerp(Color(Colors.PRIMARY, 1.0 - below), t * 0.5)
	var tween := create_tween()
	_beams.append(tween)
	tween.finished.connect(func() -> void: _beams.erase(tween))
	if wait > 0.0:
		tween.tween_interval(wait)
	tween.tween_method(draw_in, 0.0, 1.0, INTAKE_TIME)
	tween.tween_callback(_swallowed.bind(block, value, paid, artifact, true, tallow, crew))

func _swallowed(block: Node2D, value: int, paid := true, artifact := false, clunk := true, tallow := false, crew := false) -> void:
	_taking.erase(block)
	var owed: int = _owed.get(block, 0)
	_owed.erase(block)
	if clunk:
		Mount.clunk(self, Vector2.ZERO, not crew)
	var gone_at := get_global_transform_with_canvas().origin
	if is_instance_valid(block):
		gone_at = block.get_global_transform_with_canvas().origin
		if block is ScrapBlock and (block as ScrapBlock).seeds:
			EventBus.seeds_stored.emit()
		elif block is ScrapBlock and (block as ScrapBlock).is_part():
			EventBus.globe_part_stored.emit((block as ScrapBlock).part)
		block.queue_free()
	if owed > 0:
		EventBus.credits_gained.emit(owed, gone_at)
	if artifact:
		Sfx.play(&"artifact")
		EventBus.artifact_stored.emit(tallow)
	elif paid:
		Sfx.play(&"deliver", clampf(value / DELIVER_BIG_HAUL, 0.0, 1.0))
		EventBus.scrap_delivered.emit(value)

func _exit_tree() -> void:
	_let_go_all()

func _let_go_all() -> void:
	for tween in _beams:
		tween.kill()
	_beams.clear()
	for block in _taking:
		if is_instance_valid(block):
			block.queue_free()
	_taking.clear()
	_owed.clear()

func _carried() -> ScrapBlock:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if ship == null or not is_instance_valid(ship.freight):
		return null
	return ship.freight as ScrapBlock

static func owed_in(tree: SceneTree) -> int:
	var sum := 0
	for node in tree.get_nodes_in_group("scrap_intakes"):
		for v in (node as ScrapIntake)._owed.values():
			sum += int(v)
	return sum

func is_taking() -> bool:
	return not _taking.is_empty()

func tracking_target(block: ScrapBlock = null) -> NodeTrackingTarget:
	var main := find(get_tree()) if underside and is_inside_tree() else null
	if main and main != self:
		return main.tracking_target(block)
	if _tracking == null:
		_tracking = NodeTrackingTarget.new(_drop, Loc.t(TRACK_LABEL), TRACK_ARRIVAL)
	_drop.global_position = _bay_point(block)
	return _tracking

func _bay_point(block: ScrapBlock) -> Vector2:
	var bay := nearest(get_tree(), block) if block and is_inside_tree() else null
	return bay.intake_point(block) if bay and bay != self else intake_point(block)


func _draw() -> void:
	var open := hatch * hatch * (3.0 - 2.0 * hatch)
	if open > 0.0 and not (_claw and _claw.piece and is_instance_valid(_claw.piece)):
		_draw_beam(open)
	var leaf := HATCH_HALF * (1.0 - open)
	if leaf <= 0.5:
		return
	for side in [-1.0, 1.0]:
		var outer: float = side * HATCH_HALF
		var inner: float = outer - side * leaf
		var r := Rect2(minf(outer, inner), 0.0, absf(outer - inner), LEAF_DEPTH)
		draw_rect(r, Colors.HULL_MID)
		draw_rect(Rect2(r.position, Vector2(r.size.x, 2.0)), Colors.HULL_LIGHT)
		var edge: float = inner - side * minf(10.0, leaf)
		var ticks := Rect2(minf(edge, inner), 2.0, absf(inner - edge), LEAF_DEPTH - 2.0)
		draw_rect(ticks, Colors.PRIMARY * Color(1, 1, 1, 0.55))
		for i in 3:
			var x := ticks.position.x + ticks.size.x * (i + 0.5) / 3.0
			draw_line(Vector2(x - 1.5, 2.0), Vector2(x + 1.5, LEAF_DEPTH), Colors.HULL_DARK, 1.0)

func _draw_beam(open: float) -> void:
	var glow := Colors.PRIMARY
	var pulling := 1.0 if not _taking.is_empty() else 0.6
	var half := HATCH_HALF * open
	var base := glow * Color(1, 1, 1, 0.16 * open * pulling)
	var gone := glow * Color(1, 1, 1, 0.0)
	draw_polygon(PackedVector2Array([
		Vector2(-half, 0.0), Vector2(half, 0.0),
		Vector2(half + 14.0, -BEAM_HEIGHT), Vector2(-half - 14.0, -BEAM_HEIGHT),
	]), PackedColorArray([base, base, gone, gone]))
	var bands := 5
	for i in bands:
		var f := fposmod(float(i) / bands + _clock * 0.45, 1.0)
		var y := -BEAM_HEIGHT * (1.0 - f)
		var w := lerpf(half, half + 14.0, 1.0 - f)
		var a := 0.22 * open * pulling * (1.0 - f) * f * 4.0
		draw_line(Vector2(-w, y), Vector2(w, y), glow * Color(1, 1, 1, a), 2.0)
