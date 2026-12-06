extends Node2D
class_name ContainerLamps

## The lamps and load tags on the strip's eight containers. They fill in order, top row then
## bottom, BLOCKS_EACH scrap blocks to a container, from every block the pilot has ever brought
## in (Progress.blocks_banked), all but LOCKER, which is the artifact's own: dark empty, amber filling, green full with a load tag. Looks
## only. SRV-7 never refuses scrap, and once all seven are full they stay full.
##
## The locker keeps the artifact dark. Once it is in there, a ping reaching the locker makes it
## answer as the can did in the TALLOW's hold (ArtifactTear: it tears like a bad signal, with
## faint static round it) and it glows purple, fading with the tear. At rest it looks like the rest.

enum Fill { EMPTY, FILLING, FULL }

const BLOCKS_EACH := 3
const COUNT := 8
## The artifact's container: no scrap goes in it, so its lamp stays unlit. It glows purple only
## as a ping makes the artifact inside tear.
const LOCKER := 1
## A container's size (ContainerStrip).
const CONTAINER := Vector2(88, 56)
const PER_ROW := 4
const FIRST_X := 22.0
const PITCH := 102.0
const TOP_Y := -74.0
const BOTTOM_Y := 18.0
const LAMP_RADIUS := 3.5
## The locker's glow as a ping makes it tear: this many rings round the window, this far
## apart (px), this strong at the ping.
const GLOW_RINGS := 10
const GLOW_STEP := 2.0
const GLOW_ALPHA := 0.35

var _shown := -1
var _stored := false
var _tear: ArtifactTear = null
var _was_tearing := false

func _ready() -> void:
	z_index = 3  # over the intake's hatch, which crosses the first lamp
	add_to_group("sonar_listeners")
	_tear = ArtifactTear.new()
	_tear.name = "Tear"
	_tear.size = CONTAINER
	_tear.position = locker_at() + CONTAINER * 0.5
	add_child(_tear)

## The locker's top-left corner, local.
static func locker_at() -> Vector2:
	return Vector2(FIRST_X + (LOCKER % PER_ROW) * PITCH, TOP_Y if LOCKER < PER_ROW else BOTTOM_Y)

## A Sweep reaches the middle of the locker.
func sonar_point() -> Vector2:
	return to_global(locker_at() + CONTAINER * 0.5)

## A ring reached the locker: with the artifact in there, it tears and glows.
func on_sonar_touched(_strength := 1.0) -> void:
	if _stored:
		_tear.tear()

## The artifact answering a ping now (ArtifactTear).
func is_tearing() -> bool:
	return _tear != null and _tear.is_tearing()

func _process(_delta: float) -> void:
	if is_tearing() or _was_tearing:
		_was_tearing = is_tearing()
		queue_redraw()
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	var blocks := gs.progress.blocks_banked() if gs else 0
	var stored := gs != null and gs.progress.flagged(Progress.ARTIFACT_DELIVERED)
	if blocks != _shown or stored != _stored:
		_stored = stored
		_shown = blocks
		queue_redraw()

## How full scrap container `i` (0-6) is with `blocks` brought in. The one being filled is amber
## even before its first block, until all seven are full.
static func fill(i: int, blocks: int) -> Fill:
	var at := floori(float(maxi(blocks, 0)) / BLOCKS_EACH)
	if i < at:
		return Fill.FULL
	return Fill.FILLING if i == at else Fill.EMPTY

func _draw() -> void:
	for i in COUNT:
		var top := i < PER_ROW
		var at := Vector2(FIRST_X + (i % PER_ROW) * PITCH, TOP_Y if top else BOTTOM_Y)
		if i == LOCKER:
			_draw_locker(at)
			continue
		var state := fill(i if i < LOCKER else i - 1, _shown)
		if state == Fill.FULL:
			draw_rect(Rect2(at + Vector2(66, 40 if top else 8), Vector2(14, 8)), Colors.ORANGE)
		var c: Color = [Colors.HULL_DARK, Colors.MUSTARD, Colors.SAGE][state]
		var lamp := at + Vector2(8, 8 if top else 48)
		draw_circle(lamp, LAMP_RADIUS + 1.0, Colors.HULL_LIGHT)
		draw_circle(lamp, LAMP_RADIUS, c)

## Looks like the other containers (ContainerStrip draws them all), with an unlit lamp. Only as
## a ping makes the artifact tear does it glow: a purple wash and a soft halo round it.
func _draw_locker(at: Vector2) -> void:
	var lamp := at + Vector2(8, 8 if LOCKER < PER_ROW else 48)
	draw_circle(lamp, LAMP_RADIUS + 1.0, Colors.HULL_LIGHT)
	draw_circle(lamp, LAMP_RADIUS, Colors.HULL_DARK)
	if not is_tearing():
		return
	var k := sqrt(_tear.amount())
	var box := Rect2(at, CONTAINER)
	draw_rect(box, Color(Colors.PURPLE, 0.45 * k))
	for i in GLOW_RINGS:
		var fall := 1.0 - float(i) / GLOW_RINGS
		draw_rect(box.grow(GLOW_STEP * (i + 1)), Color(Colors.PURPLE, GLOW_ALPHA * k * fall * fall), false, GLOW_STEP)
