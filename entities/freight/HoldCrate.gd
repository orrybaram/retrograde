extends Freight
class_name HoldCrate

const GROUP := &"hold_crates"
# Duplicated: this class must not name the ship's states (cycle).
const INTERIOR_LAYER := 1 << 11

enum Kind { CRATE, CAN, CREDIT, ARTIFACT }

const FRICTION := 4.0
const CRATE_MASS := 1.0
const CAN_MASS := 2.2
const ARTIFACT_MASS := 3.0
const STONE := GateChunks.STONE_1
const GAP := 4.0
const LUG_SIDES: Array[Vector2] = [Vector2.LEFT, Vector2.UP, Vector2.RIGHT, Vector2.DOWN]

const CREDIT_RANGE := Vector2i(60, 180)
const CREDIT_STEP := 5
const TAG_HOLD := 1.2
const TAG_FADE := 0.8
const FIXED_GROUP := &"hold_fixtures"

const GLOW := Colors.PURPLE
const FIXED_SHADE := Color(0.71, 0.68, 0.65)
const RIM := Color(0.078, 0.071, 0.051)
const STONE_LIFT := Color(1.7, 1.7, 1.7)
const FIXED_TINT := Color(0.431, 0.404, 0.329)
const MOVABLE_TINT := Color(0.624, 0.518, 0.137)
const CREDIT_TINT := Color(0.247, 0.294, 0.235)
const SHADOW_OFFSET := Vector2(3.6, 6.0)
const SHADOW_ALPHA := 0.75
const BEVEL_LIGHT := 0.22
const BEVEL_DARK := 0.4
const MOVABLE_EDGE := Color(0.824, 0.780, 0.651)
const GLOW_RADIUS := 90.0
const GLOW_STRENGTH := 0.45

const LABELS := {
	Kind.CRATE: &"FREIGHT_CRATE", Kind.CAN: &"FREIGHT_CAN", Kind.CREDIT: &"FREIGHT_CREDIT_CRATE", Kind.ARTIFACT: &"FREIGHT_ARTIFACT",
}

var kind: Kind = Kind.CRATE
var size := Vector2(41, 41)
var hold: Node = null
var lamp: Material = null
var fixed := false
var paint := Color(0, 0, 0, 0)
var home_cell := Vector2i.ZERO
var revealed := false
var opened := false
var paid := 0
var _tag: Node2D = null
var _glow: CrateGlow = null
var _tear: ArtifactTear = null
var _shadow: Node2D = null
var _shadow_turn := 0.0

static func make(of_kind: Kind, tile: float) -> HoldCrate:
	var c := HoldCrate.new()
	c.kind = of_kind
	var cells := 2.0 if c.is_big() else 1.0
	c.size = Vector2(cells * tile - GAP, tile - GAP)
	var h := c.size * 0.5
	c.outline = PackedVector2Array([Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y), Vector2(-h.x, h.y)])
	if of_kind == Kind.ARTIFACT:
		c.outline = GateChunks.outline(STONE)
		c.size = Freight.bounds(c.outline).size
	c.lug_position = c.lug_at(0)
	c.lug_facing = LUG_SIDES[0]
	c.label = Loc.t(LABELS[of_kind])
	c.mass = c._own_mass()
	c.edge_color = ScrapArt.STONE_SEAM if of_kind == Kind.ARTIFACT else MOVABLE_EDGE
	return c

func _init() -> void:
	super._init()
	gravity_scale = 0.0
	linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	linear_damp = FRICTION
	angular_damp = FRICTION
	lock_rotation = true
	freeze_mode = RigidBody2D.FREEZE_MODE_STATIC

func _ready() -> void:
	if fixed:
		edge_color = Colors.HULL_MID
	super._ready()
	remove_from_group("freight")
	add_to_group(FIXED_GROUP if fixed else GROUP)
	if kind == Kind.ARTIFACT:
		add_to_group(ArtifactJam.GROUP)
	if hold == null:
		hold = get_parent()
	collision_layer = INTERIOR_LAYER
	collision_mask = INTERIOR_LAYER | PieceBody.bit(PieceBody.SHIP_LAYER)
	freeze = stands_fast()
	if kind == Kind.CREDIT:
		_tag = Node2D.new()
		_tag.name = "Contents"
		_tag.z_index = 2
		_tag.visible = false
		_tag.draw.connect(_draw_tag)
		add_child(_tag)
		_glow = CrateGlow.new()
		_glow.name = "Glow"
		_glow.size = size
		_glow.z_index = 1
		add_child(_glow)
	if kind == Kind.ARTIFACT:
		_tear = ArtifactTear.new()
		_tear.name = "Tear"
		_tear.size = size
		add_child(_tear)
	if kind == Kind.ARTIFACT:
		_visual.modulate = STONE_LIFT
	var shadow := Node2D.new()
	shadow.name = "Shadow"
	shadow.draw.connect(func() -> void: _draw_shadow(shadow))
	add_child(shadow)
	_shadow = shadow
	set_notify_transform(true)
	move_child(shadow, 0)
	if lamp:
		shadow.material = lamp
		_visual.material = lamp
		for child in _visual.get_children():
			if child != _reach_line:
				(child as CanvasItem).use_parent_material = true

func body_tint() -> Color:
	if kind == Kind.ARTIFACT:
		return ScrapArt.GATE_STONE
	if kind == Kind.CREDIT:
		return CREDIT_TINT * FIXED_SHADE
	if fixed:
		return (paint if paint.a > 0.0 else FIXED_TINT) * FIXED_SHADE
	return MOVABLE_TINT

func set_paint(color: Color) -> void:
	paint = color
	if _body:
		_body.color = body_tint()
	for child in _visual.get_children() if _visual else []:
		if child.name == "Bevel":
			(child as CanvasItem).queue_redraw()

func footprint() -> Rect2:
	var s := size.rotated(global_rotation).abs() if is_inside_tree() else size
	return Rect2(global_position - s * 0.5, s)

func glow_light() -> Vector4:
	if _tear == null or not _tear.is_tearing() or not is_inside_tree():
		return Vector4.ZERO
	var at := global_position
	return Vector4(at.x, at.y, GLOW_RADIUS, GLOW_STRENGTH * sqrt(_tear.amount()))

func tear() -> ArtifactTear:
	return _tear

func leaves_as_scrap() -> bool:
	if fixed:
		return false
	return kind == Kind.CRATE or kind == Kind.CAN or (kind == Kind.CREDIT and opened)

func is_big() -> bool:
	return kind == Kind.CAN or kind == Kind.ARTIFACT

func _own_mass() -> float:
	match kind:
		Kind.CAN:
			return CAN_MASS
		Kind.ARTIFACT:
			return ARTIFACT_MASS
	return CRATE_MASS

func stands_fast() -> bool:
	return true

func stays_square() -> bool:
	return kind != Kind.ARTIFACT

func can_open() -> bool:
	return kind == Kind.CREDIT and not opened

func on_sonar_touched(strength := 1.0, clarity := 1.0) -> void:
	super.on_sonar_touched(strength, clarity)
	if _tear:
		_tear.tear()
	if kind == Kind.ARTIFACT:
		revealed = true
	if kind == Kind.CREDIT and not opened:
		if _glow:
			_glow.flash()
		if not revealed:
			revealed = true
			_redraw_contents()

static func roll_credits(rng: RandomNumberGenerator) -> int:
	var steps := (CREDIT_RANGE.y - CREDIT_RANGE.x) / CREDIT_STEP
	return CREDIT_RANGE.x + rng.randi_range(0, steps) * CREDIT_STEP

func set_opened(value := true, announce := false) -> void:
	opened = value
	if _tag:
		_tag.visible = opened and announce
		_tag.modulate.a = 1.0
		if _tag.visible and is_inside_tree():
			var fade := create_tween()
			fade.tween_interval(TAG_HOLD)
			fade.tween_property(_tag, "modulate:a", 0.0, TAG_FADE)
			fade.tween_callback(_tag.hide)
	_redraw_contents()

func tag_showing() -> bool:
	return _tag != null and _tag.visible and _tag.modulate.a > 0.0

func _redraw_contents() -> void:
	if _glow and opened:
		_glow.put_out()
	if _tag:
		_tag.queue_redraw()
	for child in _visual.get_children() if _visual else []:
		(child as CanvasItem).queue_redraw()

const _TAG_FONT := preload("res://assets/fonts/kongtext.ttf")

func _draw_tag() -> void:
	if not opened:
		return
	var words := Loc.t(&"FREIGHT_OPEN")
	var font_size := 8
	var width := _TAG_FONT.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var at := Vector2(-width * 0.5, -size.y * 0.5 - 5.0)
	_tag.draw_string(_TAG_FONT, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Colors.HULL_LIGHT)

func draws_ship_in() -> bool:
	return true

func release_parent(fallback: Node) -> Node:
	return hold if hold != null and is_instance_valid(hold) else fallback

func _integrate_forces(_state: PhysicsDirectBodyState2D) -> void:
	pass

func lug_at(i: int) -> Vector2:
	if kind == Kind.ARTIFACT:
		return GateChunks.face_point(STONE, LUG_SIDES[i])
	return LUG_SIDES[i] * size * 0.5

func take_lug(i: int) -> void:
	if i < 0 or i >= LUG_SIDES.size() or lug_facing == LUG_SIDES[i]:
		return
	lug_position = lug_at(i)
	lug_facing = LUG_SIDES[i]
	_redraw_lug()

func offer_lug(nose: Vector2) -> void:
	take_lug(nearest_lug(nose))

func nearest_lug(nose: Vector2) -> int:
	var best := 0
	for i in LUG_SIDES.size():
		if to_global(lug_at(i)).distance_squared_to(nose) < to_global(lug_at(best)).distance_squared_to(nose):
			best = i
	return best

func _lug_shape() -> PackedVector2Array:
	return _bracket(maxi(LUG_SIDES.find(lug_facing), 0))

func _bracket(i: int) -> PackedVector2Array:
	var side := LUG_SIDES[i]
	var at := lug_at(i)
	var across := side.orthogonal() * 7.0
	var back := -side * 4.0
	return PackedVector2Array([at + across + back, at + across, at - across, at - across + back])

# Not _process: a clamped load's processing is off.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and _shadow and not is_equal_approx(global_rotation, _shadow_turn):
		_shadow_turn = global_rotation
		_shadow.queue_redraw()

func _draw_shadow(on: Node2D) -> void:
	var offset := SHADOW_OFFSET.rotated(-global_rotation)
	var pts := PackedVector2Array()
	for p in outline:
		pts.append(p + offset)
	on.draw_colored_polygon(pts, Color(0, 0, 0, SHADOW_ALPHA))

func _draw_bevel(on: Node2D) -> void:
	var h := size * 0.5 - Vector2(2, 2)
	var light := body_tint().lerp(Color.WHITE, BEVEL_LIGHT)
	var dark := body_tint().darkened(BEVEL_DARK)
	var corners := [Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y), Vector2(-h.x, h.y)]
	for i in 4:
		var facing := (Vector2.UP.rotated(i * PI * 0.5)).rotated(global_rotation)
		var lit := facing.y < -0.5 or facing.x < -0.5
		on.draw_line(corners[i], corners[(i + 1) % 4], light if lit else dark, 2.0)

func _draw_credit_paint(on: Node2D) -> void:
	var at := size * 0.5 - Vector2(5, 5)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var tip := at * corner
		on.draw_polyline(PackedVector2Array([tip - Vector2(6.0 * corner.x, 0), tip, tip - Vector2(0, 6.0 * corner.y)]),
				Colors.MUSTARD, 1.5)
	var plate := Rect2(Vector2(-11, -6), Vector2(22, 12))
	on.draw_rect(plate, Colors.MUSTARD_DARK)
	on.draw_rect(plate, Colors.MUSTARD, false, 1.0)
	var words := Loc.t(&"COMMON_CR")
	var wide := _TAG_FONT.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
	on.draw_string(_TAG_FONT, Vector2(-wide * 0.5, 4), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Colors.PRIMARY)

func _details() -> Array[Node2D]:
	var out: Array[Node2D] = []
	var h := size * 0.5
	if kind != Kind.ARTIFACT:
		var bevel := Node2D.new()
		bevel.name = "Bevel"
		bevel.draw.connect(func() -> void: _draw_bevel(bevel))
		out.append(bevel)
	var ribs := Node2D.new()
	ribs.name = "Ribs"
	ribs.draw.connect(func() -> void:
		if kind == Kind.ARTIFACT:
			ScrapArt.draw_gate_chunk(ribs, STONE, ScrapArt.GATE_STONE)
			ribs.draw_polyline(outline + PackedVector2Array([outline[0]]), RIM, 2.0)
		else:
			ScrapArt.draw_can(ribs, size, 4 if is_big() else 2, false)
			if fixed:
				ribs.draw_rect(Rect2(-h, size), RIM, false, 2.5)
		if kind == Kind.CREDIT and opened:
			ribs.draw_rect(Rect2(-h + Vector2(6, 6), size - Vector2(12, 12)), Colors.SPACE)
			ribs.draw_line(Vector2(-h.x + 3, h.y - 3), Vector2(h.x - 8, -h.y + 3), Colors.HULL_LIGHT, 1.5)
		elif kind == Kind.CREDIT:
			_draw_credit_paint(ribs))
	out.append(ribs)
	for i in LUG_SIDES.size():
		var bracket := Line2D.new()
		bracket.points = _bracket(i)
		bracket.width = 2.0
		bracket.default_color = Colors.HULL_MID
		out.append(bracket)
	return out
