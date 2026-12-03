extends Node2D
class_name ContainerLamps

## The lamps and load tags on the strip's eight containers. They fill in order, top row then
## bottom, BLOCKS_EACH scrap blocks to a container, from every block the pilot has ever brought
## in (Progress.blocks_banked), all but LOCKER, which is the artifact's own: dark empty, amber filling, green full with a load tag. Looks
## only. SRV-7 never refuses scrap, and once all seven are full they stay full.

enum Fill { EMPTY, FILLING, FULL }

const BLOCKS_EACH := 3
const COUNT := 8
## The artifact's container: no scrap goes in it. A purple slit window, lit once it is in there.
const LOCKER := 1
const PER_ROW := 4
const FIRST_X := 22.0
const PITCH := 102.0
const TOP_Y := -74.0
const BOTTOM_Y := 18.0
const LAMP_RADIUS := 3.5

var _shown := -1
var _stored := false

func _ready() -> void:
	z_index = 3  # over the intake's hatch, which crosses the first lamp

func _process(_delta: float) -> void:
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

## The container is 88 x 56 (ContainerStrip): a heavy inner frame, and the window.
func _draw_locker(at: Vector2) -> void:
	draw_rect(Rect2(at + Vector2(8, 8), Vector2(72, 40)), Colors.HULL_DARK)
	draw_rect(Rect2(at + Vector2(8, 8), Vector2(72, 40)), Colors.HULL_LIGHT, false, 2.0)
	var window := Rect2(at + Vector2(20, 24), Vector2(48, 8))
	draw_rect(window, Colors.PURPLE if _stored else Colors.SPACE_BG)
	if _stored:
		draw_rect(window.grow(5.0), Color(Colors.PURPLE, 0.2))
