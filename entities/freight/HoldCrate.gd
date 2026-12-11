extends Freight
class_name HoldCrate

## A container in a derelict's hold (Interior.add_container, place_containers): a small crate
## one cell square, or a big can two cells long. Each has four Lugs, one mid-side per side,
## and the ship clamps it by whichever is nearest its nose with the same magnet as any
## Freight outside (FlyingState), except that aboard the magnet draws the ship onto the Lug
## (draws_ship_in) and the container holds still.
##
## Loose, no container moves at all, small crate or big can: only a clamp moves it
## (stands_fast: it is frozen while loose, so ramming it does nothing). Clamped, it goes only
## straight along the Lug it is held by, pushed or pulled (BoardedState), so it stays square
## to the grid: to move it the other way, let go and take another Lug.
##
## It lives on the interior's own physics layer (INTERIOR_LAYER, which an aboard ship meets)
## and meets the ship, the interior's walls, doors, other containers and the cargo floor's lip
## (LIP_LAYER, Interior.add_cargo), which stops containers but not the ship. Clamped, it is
## part of the ship's body, so BoardedState keeps it off the lip and refuses turns into
## anything solid.
##
## A container placed on ship-only floor (Interior.place_containers) is decoration: `fixed`,
## frozen for good, and out of the magnet's GROUP, so it never moves.
##
## A credit crate (CREDIT) answers a ping like any container, and from then on it is marked
## `revealed`; each ping washes the whole crate a faint yellow through the dark that fades
## over a few seconds (CrateGlow), until it is opened. Parked by one, the confirm key opens it
## (Interior.open_credit_crate) and it pays a roll in CREDIT_RANGE into Stores, once (`opened`,
## `paid`); an OPEN tag shows over it for TAG_HOLD, then fades in TAG_FADE. The artifact (ARTIFACT) is in
## ArtifactJam.GROUP, which is what scrambles the crew channel near it. It is no container
## but a chunk of the Veld Gate's ring (GateChunks.STONE_1), stowed loose in the hold on end:
## its own jagged outline in the chunk's own frame (as it will be on the nose outside), its
## size that outline's box, a Lug on each of its faces (GateChunks.face_point), drawn with
## the chunk's carving (ScrapArt.draw_gate_chunk). Towed out whole, like any load. A ring
## reaching it makes it tear like a bad signal, with faint static round it and a soft GLOW
## pool on the deck (ArtifactTear; glow_light, which the interior's lamp reads).
##
## Containers that can be moved are a shade lighter than decoration (body_tint), so the
## pilot can tell them apart in the dark.
##
## It is not in the `freight` group: it is the interior's, not the world's, so the world's
## saves and the Chart never see it. Aboard, the magnet looks for GROUP instead.

const GROUP := &"hold_crates"
## The interior's layer (FlyingState.INTERIOR_LAYER) and the cargo floor's lip
## (FlyingState.LIP_LAYER). Copied, not named: this class must not name the ship's states.
const INTERIOR_LAYER := 1 << 11
const LIP_LAYER := 1 << 12

enum Kind { CRATE, CAN, CREDIT, ARTIFACT }

## Damping on a container's own motion (per second). It is frozen whenever it is loose, so
## this only settles it in the moment it is let go.
const FRICTION := 4.0
## Masses: the ship is 3.
const CRATE_MASS := 1.0
const CAN_MASS := 2.2
const ARTIFACT_MASS := 3.0
## Which chunk of the Veld Gate the artifact is (GateChunks.STONE_1).
const STONE := GateChunks.STONE_1
## A container is this much (px) shorter and narrower than its cells, so it slides down a
## lane exactly its width without scraping.
const GAP := 4.0
## Which way each Lug faces, one to a side (as ScrapBlock.LUG_SIDES).
const LUG_SIDES: Array[Vector2] = [Vector2.LEFT, Vector2.UP, Vector2.RIGHT, Vector2.DOWN]

## What a credit crate pays into Stores, opened: a roll between these (inclusive), in steps
## of CREDIT_STEP (about one trophy block's worth on average).
const CREDIT_RANGE := Vector2i(60, 180)
const CREDIT_STEP := 5
## How long the OPEN tag stays over a crate just opened, then how long it takes to fade (s).
const TAG_HOLD := 1.2
const TAG_FADE := 0.8
## Decoration, and a credit crate's tag, by group.
const FIXED_GROUP := &"hold_fixtures"

## The gate stone's soft glow as it tears: its colour, and its pool on the deck (px, how
## bright at the ping).
const GLOW := Colors.PURPLE
## Every container stands above both floors (Interior's value ladder) with a bevel and a drop
## shadow, so it reads as a thing in the way. Movable ones are faded yellow with a pale rim
## (MOVABLE_EDGE), what can be towed; fixed ones are painted by the interior
## (Interior.paint_fixed), FIXED_TINT until then; credit crates are their own green-grey.
const FIXED_TINT := Color(0.431, 0.404, 0.329)   # #6E6754
const MOVABLE_TINT := Color(0.624, 0.518, 0.137) # #9F8423
const CREDIT_TINT := Color(0.247, 0.294, 0.235)  # #3F4B3C
## The drop shadow: how far down and right (global px), and how dark.
const SHADOW_OFFSET := Vector2(3.6, 6.0)
const SHADOW_ALPHA := 0.75
## The bevel: a light strip on the top and left sides, a dark one on the bottom and right.
const BEVEL_LIGHT := 0.22
const BEVEL_DARK := 0.4
const MOVABLE_EDGE := Color(0.824, 0.780, 0.651) # #D2C7A6
const GLOW_RADIUS := 90.0
const GLOW_STRENGTH := 0.45

const LABELS := {
	Kind.CRATE: "CRATE", Kind.CAN: "CAN", Kind.CREDIT: "CREDIT CRATE", Kind.ARTIFACT: "ARTIFACT",
}

var kind: Kind = Kind.CRATE
## Its size, px, long side along local x.
var size := Vector2(41, 41)
## Where a released container goes back to (the interior it was in): set as it first
## enters the tree.
var hold: Node = null
## The dark the interior is drawn through (Interior's lamp), or null to draw lit.
var lamp: Material = null
## Decoration on ship-only floor: never moves, and the magnet never takes it.
var fixed := false
## A fixed container's colour, from the interior (Interior.paint_fixed); unset (alpha 0) for
## the rest.
var paint := Color(0, 0, 0, 0)
## Its top-left cell where the hold placed it (Interior.add_container): the key a credit
## crate's opening is saved under.
var home_cell := Vector2i.ZERO
## A credit crate pinged: its contents show. The gate stone pinged: Dalla has seen it.
var revealed := false
## A credit crate opened and paid out.
var opened := false
## What it paid out when it was opened (Interior.open_credit_crate): 0 until then, and after
## a reload (not saved).
var paid := 0
var _tag: Node2D = null
var _glow: CrateGlow = null
var _tear: ArtifactTear = null

## A container of `kind` for cells `tile` px square, not yet in the tree. A big can is two
## cells long along its local x; the artifact is chunk STONE_1, standing on end (its long
## side along local y), whatever the tile.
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
	c.label = LABELS[of_kind]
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
	collision_mask = INTERIOR_LAYER | LIP_LAYER | PieceBody.bit(PieceBody.SHIP_LAYER)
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
	var shadow := Node2D.new()
	shadow.name = "Shadow"
	shadow.draw.connect(func() -> void: _draw_shadow(shadow))
	add_child(shadow)
	move_child(shadow, 0)
	if lamp:
		shadow.material = lamp
		_visual.material = lamp
		for child in _visual.get_children():
			if child != _reach_line:
				(child as CanvasItem).use_parent_material = true

## Movable containers a shade lighter than decoration; the gate stone its own stone.
func body_tint() -> Color:
	if kind == Kind.ARTIFACT:
		return ScrapArt.GATE_STONE
	if kind == Kind.CREDIT:
		return CREDIT_TINT
	if fixed:
		return paint if paint.a > 0.0 else FIXED_TINT
	return MOVABLE_TINT

## Paint a fixed container `color` (Interior.paint_fixed), now if it is already drawn.
func set_paint(color: Color) -> void:
	paint = color
	if _body:
		_body.color = body_tint()
	for child in _visual.get_children() if _visual else []:
		if child.name == "Bevel":
			(child as CanvasItem).queue_redraw()

## Its box, global px: the outline's bounds round where it stands (it only ever turns by a
## quarter, so the bounds are exact).
func footprint() -> Rect2:
	var s := size.rotated(global_rotation).abs() if is_inside_tree() else size
	return Rect2(global_position - s * 0.5, s)

## The gate stone's soft glow on the deck for the interior's lamp while it tears: global
## x, y, radius and how bright (fading with the tear), or zero otherwise.
func glow_light() -> Vector4:
	if _tear == null or not _tear.is_tearing() or not is_inside_tree():
		return Vector4.ZERO
	var at := global_position
	return Vector4(at.x, at.y, GLOW_RADIUS, GLOW_STRENGTH * sqrt(_tear.amount()))

## Its answer to a ping (ArtifactTear), or null for any other container.
func tear() -> ArtifactTear:
	return _tear

## Whether it comes out through the breach on the ship's nose as scrap (InteriorHost.leave):
## a movable crate or can, or a credit crate once it has paid out. The artifact comes out
## its own way; an unopened credit crate stays in its hold.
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

## No container budges unless it is clamped.
func stands_fast() -> bool:
	return true

## A credit crate, still shut: what the confirm key beside it would open.
func can_open() -> bool:
	return kind == Kind.CREDIT and not opened

## A ping reached it: an unopened credit crate is marked `revealed` (not saved: a reload
## shows them again at the next ping) and glows up, fading over a few seconds.
func on_sonar_touched(strength := 1.0, clarity := 1.0) -> void:
	super.on_sonar_touched(strength, clarity)
	if _tear:
		_tear.tear()
	if kind == Kind.ARTIFACT:
		revealed = true  # Dalla sees it on her board (OddReturn.stone_tick)
	if kind == Kind.CREDIT and not opened:
		if _glow:
			_glow.flash()
		if not revealed:
			revealed = true
			_redraw_contents()

## What a credit crate pays: a roll in CREDIT_RANGE, in steps of CREDIT_STEP.
static func roll_credits(rng: RandomNumberGenerator) -> int:
	var steps := (CREDIT_RANGE.y - CREDIT_RANGE.x) / CREDIT_STEP
	return CREDIT_RANGE.x + rng.randi_range(0, steps) * CREDIT_STEP

## Open (a credit crate): its lid off, empty. `opened` is all; paying is the interior's.
## `announce` (it was just opened, not loaded open) shows the OPEN tag over it for a moment.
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

## Whether the OPEN tag is showing over it.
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

## Over the lamp, at full strength: OPEN as a credit crate is paid out (set_opened fades it).
func _draw_tag() -> void:
	if not opened:
		return
	var words := "OPEN"
	var font_size := 8
	var width := _TAG_FONT.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var at := Vector2(-width * 0.5, -size.y * 0.5 - 5.0)
	_tag.draw_string(_TAG_FONT, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Colors.HULL_LIGHT)

## Aboard, the magnet draws the ship onto the Lug: the container holds still.
func draws_ship_in() -> bool:
	return true

## Let go, it goes back into its hold, not out into the frozen world.
func release_parent(fallback: Node) -> Node:
	return hold if hold != null and is_instance_valid(hold) else fallback

## No Void in a hold.
func _integrate_forces(_state: PhysicsDirectBodyState2D) -> void:
	pass

## Where the Lug on side `i` (LUG_SIDES) sits: mid-side, or on the artifact's jagged face.
func lug_at(i: int) -> Vector2:
	if kind == Kind.ARTIFACT:
		return GateChunks.face_point(STONE, LUG_SIDES[i])
	return LUG_SIDES[i] * size * 0.5

## The Lug on side `i` is the one the ship takes hold of.
func take_lug(i: int) -> void:
	if i < 0 or i >= LUG_SIDES.size() or lug_facing == LUG_SIDES[i]:
		return
	lug_position = lug_at(i)
	lug_facing = LUG_SIDES[i]
	_redraw_lug()

## Any of its four sides will do: the Lug nearest `nose`.
func offer_lug(nose: Vector2) -> void:
	take_lug(nearest_lug(nose))

## The side (LUG_SIDES) whose Lug is nearest `nose` (global).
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

## Its drop shadow on the deck, down and right whichever way it lies, behind its body.
func _draw_shadow(on: Node2D) -> void:
	var offset := SHADOW_OFFSET.rotated(-global_rotation)
	var pts := PackedVector2Array()
	for p in outline:
		pts.append(p + offset)
	on.draw_colored_polygon(pts, Color(0, 0, 0, SHADOW_ALPHA))

## The bevel: a light strip along the sides that face up or left (as it lies), a dark one
## along those facing down or right.
func _draw_bevel(on: Node2D) -> void:
	var h := size * 0.5 - Vector2(2, 2)
	var light := body_tint().lerp(Color.WHITE, BEVEL_LIGHT)
	var dark := body_tint().darkened(BEVEL_DARK)
	var corners := [Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y), Vector2(-h.x, h.y)]
	# Each side as two corners, with the way it faces: top, right, bottom, left
	for i in 4:
		var facing := (Vector2.UP.rotated(i * PI * 0.5)).rotated(global_rotation)
		var lit := facing.y < -0.5 or facing.x < -0.5
		on.draw_line(corners[i], corners[(i + 1) % 4], light if lit else dark, 2.0)

## Ribs across it, the other Lugs' brackets, and a credit crate's stencil or the artifact
## stone's runes. Under them all, a box's bevel.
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
		else:
			ScrapArt.draw_can(ribs, size, 4 if is_big() else 2, false)
		if kind == Kind.CREDIT and opened:
			# Lid off: the dark inside, the lid leant on its edge
			ribs.draw_rect(Rect2(-h + Vector2(6, 6), size - Vector2(12, 12)), Colors.SPACE)
			ribs.draw_line(Vector2(-h.x + 3, h.y - 3), Vector2(h.x - 8, -h.y + 3), Colors.HULL_LIGHT, 1.5)
		elif kind == Kind.CREDIT:
			ribs.draw_rect(Rect2(Vector2(-9, -4), Vector2(18, 8)), Colors.MUSTARD_DARK)
			ribs.draw_rect(Rect2(Vector2(-9, -4), Vector2(18, 8)), Colors.MUSTARD, false, 1.0))
	out.append(ribs)
	for i in LUG_SIDES.size():
		var bracket := Line2D.new()
		bracket.points = _bracket(i)
		bracket.width = 2.0
		bracket.default_color = Colors.HULL_MID
		out.append(bracket)
	return out
