extends Freight
class_name ScrapBlock

const LABEL := &"FREIGHT_SCRAP_BLOCK"
const TROPHY_LABEL := &"FREIGHT_TROPHY_BLOCK"
const MASS := 1.0
const TROPHY_MASS := 1.6
const TROPHY_SCALE := 1.4
const CUTS := 3
const TROPHY_CUTS := 5

const OUTLINE: Array[Vector2] = [Vector2(-15, -12), Vector2(16, -12), Vector2(17, 0), Vector2(16, 12), Vector2(-15, 12)]
const NO_BODY := Color(Colors.SPACE, 0.0)
const LUG := Vector2(-16, 0)
const LUG_SIDES: Array[Vector2] = [Vector2.LEFT, Vector2.UP, Vector2.RIGHT, Vector2.DOWN]
const BIG_LENGTH := 80.0
const ARTIFACT_LABEL := &"FREIGHT_ARTIFACT"
const TALLOW_MASS := 3.0
const TALLOW_LABEL := &"FREIGHT_ARTIFACT"
const TALLOW_GROUP := &"tallow_artifact"
const CHUNK_MASS := 3.0
const CHUNK_LABEL := Names.GATE_SHOWN
const REFUSED_KEY := &"crew_chunk_refused"
const SEEDS_SIZE := Vector2(60, 24)
const SEEDS_MASS := 1.4
const SEEDS_LABEL := &"FREIGHT_SEED_DRAWER"
const SEEDS_ANSWER_RANGE := 900.0
const KNOCK_GAP := 0.5
const PART_ANSWER_RANGE := 3000.0
const SEEDS_STEEL := Color(0.435, 0.424, 0.376)
var value := 0
var trophy := false
var junk := false
var old_plating := false
var artifact := false
var tallow := false
var chunk := -1
var crate_size := Vector2.ZERO
var seeds := false
var bumps := 0
var _knocked_at := -INF
var part := ""
var shape := 0
var cuts: Array[int] = []
var logs: Array[float] = []

var _cooled := ScrapArt.COOL_TIME

var _art_root: Node2D
var _crust: Node2D
var _art_flash: Tween
var _tear: ArtifactTear = null

static func make(v: int, is_trophy: bool, shape_index := 0) -> ScrapBlock:
	var b := ScrapBlock.new()
	b.value = v
	b.trophy = is_trophy
	b.shape = shape_index
	var k := TROPHY_SCALE if is_trophy else 1.0
	var points := PackedVector2Array()
	for p: Vector2 in OUTLINE:
		points.append(p * k)
	b.outline = points
	b.lug_position = LUG * k
	b.lug_facing = Vector2.LEFT
	b.mass = TROPHY_MASS if is_trophy else MASS
	b.label = Loc.t(TROPHY_LABEL) if is_trophy else Loc.t(LABEL)
	b.art = "scrap"
	b.edge_color = NO_BODY
	return b

static func make_artifact() -> ScrapBlock:
	var b := make(0, false)
	b.artifact = true
	b.outline = ScrapArt.third_outline()
	b.lug_position = ScrapArt.third_back()
	b.grip_length = ScrapArt.third_hollow().x
	b.edge_color = ScrapArt.STONE_SEAM
	b.mass = TROPHY_MASS
	b.label = Loc.t(ARTIFACT_LABEL)
	b.art = "artifact"
	return b

static func make_tallow_stone(lug_side := 0) -> ScrapBlock:
	var b := make_chunk(GateChunks.STONE_1)
	b.tallow = true
	b.mass = TALLOW_MASS
	b.label = Loc.t(TALLOW_LABEL)
	b.lug_position = b.lug_at(0)
	b.lug_facing = LUG_SIDES[0]
	b.take_lug(lug_side)
	return b

const CRATE_TINT := Color(0.624, 0.518, 0.137)
const CAN_MASS := 2.2
const CRATE_LABEL := &"FREIGHT_CRATE"
const CAN_LABEL := &"FREIGHT_CAN"

static func make_crate(size: Vector2, big: bool, v: int, lug_side := 0) -> ScrapBlock:
	var b := make(v, false)
	b.junk = true
	b.crate_size = size
	b.outline = _box_outline(size)
	b.mass = CAN_MASS if big else MASS
	b.label = Loc.t(CAN_LABEL) if big else Loc.t(CRATE_LABEL)
	b.art = ""
	b.lug_position = b.lug_at(0)
	b.lug_facing = LUG_SIDES[0]
	b.take_lug(lug_side)
	return b

static func make_seeds(lug_side := 0) -> ScrapBlock:
	var b := make(0, false)
	b.seeds = true
	b.outline = _box_outline(SEEDS_SIZE)
	b.mass = SEEDS_MASS
	b.label = Loc.t(SEEDS_LABEL)
	b.art = ""
	b.answer_range = SEEDS_ANSWER_RANGE
	b.lug_position = b.lug_at(0)
	b.lug_facing = LUG_SIDES[0]
	b.take_lug(lug_side)
	return b

static func make_part(id: String) -> ScrapBlock:
	var b := make(0, false)
	b.part = id
	b.outline = GlobeParts.outline(id)
	b.lug_position = GlobeParts.lug(id)
	b.lug_facing = Vector2.LEFT
	b.mass = GlobeParts.MASSES[id]
	b.label = Loc.t(GlobeParts.LABELS[id])
	b.art = ""
	b.answer_range = PART_ANSWER_RANGE
	b.answer_carries = true
	return b

static func _box_outline(size: Vector2) -> PackedVector2Array:
	var h := size * 0.5
	return PackedVector2Array([Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y), Vector2(-h.x, h.y)])

func is_crate() -> bool:
	return crate_size != Vector2.ZERO

static func make_chunk(id: int) -> ScrapBlock:
	var b := make(0, false)
	b.artifact = true
	b.chunk = id
	b.outline = GateChunks.outline(id)
	b.lug_position = Vector2(Freight.bounds(b.outline).position.x, 0.0)
	b.lug_facing = Vector2.LEFT
	b.edge_color = ScrapArt.STONE_SEAM
	b.mass = CHUNK_MASS
	b.label = CHUNK_LABEL
	b.art = ""
	return b

func is_chunk() -> bool:
	return chunk >= 0

func is_part() -> bool:
	return part != ""

func is_essential() -> bool:
	return super() or artifact or tallow or is_chunk() or seeds or is_part()

func _ready() -> void:
	super._ready()
	if tallow:
		add_to_group(TALLOW_GROUP)
	elif is_chunk():
		label = CHUNK_LABEL
	if artifact:
		var box := Freight.bounds(outline)
		_tear = ArtifactTear.new()
		_tear.name = "Tear"
		_tear.size = box.size
		_tear.position = box.get_center()
		# Or it freezes while carried.
		_tear.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(_tear)

func tear() -> ArtifactTear:
	return _tear

func on_sonar_touched(strength := 1.0, clarity := 1.0) -> void:
	super(strength, clarity)
	if _tear:
		_tear.tear()

static func spawn_block(world: Node, v: int, is_trophy: bool, shape_index: int, pos: Vector2,
		rot := 0.0, velocity := Vector2.ZERO, cut_grades: Array[int] = []) -> ScrapBlock:
	var b := make(v, is_trophy, shape_index)
	b.cuts = cut_grades.duplicate()
	world.add_child(b)
	b.global_position = pos
	b.global_rotation = rot
	b.linear_velocity = velocity
	return b

static func blank_from_row(row: Dictionary) -> ScrapBlock:
	var id := int(row.get("scrap_chunk", -1))
	if bool(row.get("scrap_tallow", false)):
		return make_tallow_stone(int(row.get("scrap_lug", 0)))
	if GateChunks.exists(id):
		return make_chunk(id)
	if bool(row.get("scrap_seeds", false)):
		var drawer := make_seeds(int(row.get("scrap_lug", 0)))
		drawer.bumps = maxi(int(row.get("scrap_bumps", 0)), 0)
		return drawer
	if GlobeParts.exists(str(row.get("scrap_part", ""))):
		return make_part(str(row["scrap_part"]))
	if bool(row.get("scrap_artifact", false)):
		return make_artifact()
	if row.has("scrap_crate_w"):
		var size := Vector2(float(row["scrap_crate_w"]), float(row.get("scrap_crate_h", 0.0)))
		return make_crate(size, bool(row.get("scrap_can", str(row.get("label", "")) == "CAN")), int(row.get("scrap_value", 0)),
			int(row.get("scrap_lug", 0)))
	var b := make(int(row.get("scrap_value", 0)), bool(row.get("scrap_trophy", false)),
		int(row.get("scrap_shape", 0)))
	b.junk = bool(row.get("scrap_junk", false))
	b.old_plating = bool(row.get("scrap_plating", false))
	b.take_lug(int(row.get("scrap_lug", 0)))
	for grade in row.get("scrap_cuts", []):
		b.cuts.append(int(grade))
	for length in row.get("scrap_logs", []):
		b.logs.append(float(length))
	return b

func knocked(velocity: Vector2) -> void:
	if not seeds:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var fresh := now - _knocked_at >= KNOCK_GAP
	_knocked_at = now
	if not fresh:
		return
	bumps += 1
	Sfx.play(&"seed_rattle")
	var ship := get_parent()
	if is_inside_tree() and ship.get_parent():
		SeedSpecks.puff(ship.get_parent(), global_transform, SEEDS_SIZE, velocity)

func is_big() -> bool:
	var size := Freight.bounds(outline).size
	return maxf(size.x, size.y) >= BIG_LENGTH

func _art_scale() -> float:
	return TROPHY_SCALE if trophy else 1.0

func _log_count() -> int:
	return logs.size() if not logs.is_empty() else (TROPHY_CUTS if trophy else CUTS) + 1

func _is_logs() -> bool:
	return not (artifact or is_chunk() or is_crate() or seeds or is_part())

func body_tint() -> Color:
	if is_crate():
		return CRATE_TINT
	if seeds:
		return SEEDS_STEEL
	if _is_logs() or is_part():
		return NO_BODY
	return ScrapArt.CHUNK_STONE if is_chunk() else super.body_tint()

func _details() -> Array[Node2D]:
	var out: Array[Node2D] = []
	if is_chunk():
		var carving := Node2D.new()
		carving.name = "Carving"
		var id := chunk
		carving.draw.connect(func() -> void: ScrapArt.draw_gate_chunk(carving, id))
		out.append(carving)
		if tallow:
			out.append_array(_brackets(2.0, Colors.HULL_MID))
		return out
	if seeds:
		var cells := Node2D.new()
		cells.name = "Cells"
		cells.draw.connect(func() -> void: ScrapArt.draw_seed_drawer(cells, SEEDS_SIZE))
		out.append(cells)
		out.append_array(_brackets(2.0, Colors.HULL_MID))
		return out
	if is_part():
		_art_root = Node2D.new()
		_art_root.name = "Part"
		_art_root.rotation = GlobeParts.turn(part)
		_art_root.position = GlobeParts.middle(part)
		_art_root.draw.connect(func() -> void: GlobeParts.draw(_art_root, part, true))
		out.append(_art_root)
		return out
	if is_crate():
		var ribs := Node2D.new()
		ribs.name = "Ribs"
		var size := crate_size
		ribs.draw.connect(func() -> void: ScrapArt.draw_can(ribs, size, 4 if size.x > size.y * 1.5 else 2, false))
		out.append(ribs)
		out.append_array(_brackets(2.0, Colors.HULL_MID))
		return out
	if artifact:
		_art_root = ScrapArt.third()
		out.append(_art_root)
		if not handled:
			_crust = ScrapArt.crust()
			out.append(_crust)
		return out
	_art_root = Node2D.new()
	_art_root.name = "Logs"
	_art_root.draw.connect(func() -> void:
		ScrapArt.draw_logs(_art_root, ScrapArt.log_parts(_log_count(), logs, cuts, _art_scale()), 2, _art_scale(), _cooled))
	out.append(_art_root)
	return out

func _brackets(width: float, color: Color) -> Array[Node2D]:
	var out: Array[Node2D] = []
	for i in LUG_SIDES.size():
		var bracket := Line2D.new()
		bracket.points = _bracket(i)
		bracket.width = width
		bracket.default_color = color
		out.append(bracket)
	return out

func _lug_shape() -> PackedVector2Array:
	return super._lug_shape() if _one_lug() else _bracket(maxi(LUG_SIDES.find(lug_facing), 0))

func _one_lug() -> bool:
	return (artifact and not tallow) or is_part()

func lug_at(i: int) -> Vector2:
	if tallow:
		return GateChunks.face_point(chunk, LUG_SIDES[i])
	if is_crate():
		return LUG_SIDES[i] * crate_size * 0.5
	if seeds:
		return LUG_SIDES[i] * SEEDS_SIZE * 0.5
	if i == 0:
		return LUG * _art_scale()
	var box := Freight.bounds(outline)
	var side := LUG_SIDES[i]
	if side.x > 0.0:
		return Vector2(box.end.x, 0.0)
	return Vector2(0.0, box.end.y if side.y > 0.0 else box.position.y)

func _bracket(i: int) -> PackedVector2Array:
	var k := _art_scale()
	var side := LUG_SIDES[i]
	var at := lug_at(i)
	var across := side.orthogonal() * 8.0 * k
	var back := -side * 4.0 * k
	return PackedVector2Array([at + across + back, at + across, at - across, at - across + back])

func take_lug(i: int) -> void:
	if _one_lug() or i < 0 or i >= LUG_SIDES.size() or lug_facing == LUG_SIDES[i]:
		return
	lug_position = lug_at(i)
	lug_facing = LUG_SIDES[i]
	_redraw_lug()

func stacks() -> bool:
	return not artifact and not seeds and not is_chunk() and not is_big() and not is_buried()

func front_lug() -> Vector2:
	if _one_lug():
		return lug_position
	return lug_at(posmod(maxi(LUG_SIDES.find(lug_facing), 0) + 2, LUG_SIDES.size()))

func offer_lug(nose: Vector2) -> void:
	if _one_lug() or (seeds and lodged):
		return
	var best := 0
	for i in LUG_SIDES.size():
		if to_global(lug_at(i)).distance_squared_to(nose) < to_global(lug_at(best)).distance_squared_to(nose):
			best = i
	take_lug(best)

func build_from(fx: ScrapCutFx) -> void:
	logs = fx.lengths.duplicate()
	_visual.visible = false
	fx.built.connect(func() -> void:
		_visual.visible = true
		glow_fresh())
	fx.build_into(self, _art_scale())

func glow_fresh() -> void:
	if _art_root == null or not _is_logs():
		return
	var cool := func(t: float) -> void:
		_cooled = t
		_art_root.queue_redraw()
	_art_root.create_tween().tween_method(cool, 0.0, ScrapArt.COOL_TIME, ScrapArt.COOL_TIME)

func flash_clamped() -> void:
	super.flash_clamped()
	if _art_root:
		if _art_flash:
			_art_flash.kill()
		_art_root.modulate = Color(1.5, 1.4, 1.1)
		_art_flash = _visual.create_tween()
		_art_flash.tween_property(_art_root, "modulate", Color.WHITE, CLAMP_FLASH_TIME)
	if _crust:
		ScrapArt.shed(_crust)
		_crust = null

func destination() -> TrackingTarget:
	if is_chunk():
		var told := chunk != GateChunks.STONE_1 or RobotRadio.has_seen(REFUSED_KEY)
		var hole := _own_hole() if told else null
		return hole.call("tracking_target") if hole else super.destination()
	var intake := get_tree().get_first_node_in_group("scrap_intakes") if is_inside_tree() else null
	if intake:
		return intake.call("tracking_target", self)
	return super.destination()

func _own_hole() -> Node:
	if not is_inside_tree():
		return null
	for node in get_tree().get_nodes_in_group(&"gate_holes"):
		if int(node.get("chunk_id")) == chunk:
			return node
	return null

func to_row() -> Dictionary:
	var row := super.to_row()
	row["scrap_chunk"] = chunk
	row["scrap_value"] = value
	row["scrap_trophy"] = trophy
	if is_part():
		row["scrap_part"] = part
	if artifact:
		row["scrap_artifact"] = true
	if tallow:
		row["scrap_tallow"] = true
	row["scrap_shape"] = shape
	row["scrap_junk"] = junk
	row["scrap_lug"] = LUG_SIDES.find(lug_facing)
	row["scrap_cuts"] = cuts.duplicate()
	row["scrap_logs"] = logs.duplicate()
	if is_crate():
		row["scrap_crate_w"] = crate_size.x
		row["scrap_can"] = is_equal_approx(mass, CAN_MASS)
		row["scrap_crate_h"] = crate_size.y
	if seeds:
		row["scrap_seeds"] = true
		row["scrap_bumps"] = bumps
	return row
