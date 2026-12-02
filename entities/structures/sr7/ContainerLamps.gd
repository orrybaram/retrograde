extends Node2D
class_name ContainerLamps

## The lamps and load tags on the strip's eight containers. They fill in order, top row then
## bottom, BLOCKS_EACH scrap blocks to a container, from every block the pilot has ever brought
## in (Progress.blocks_banked): dark empty, amber filling, green full with a load tag. Looks
## only. SR-7 never refuses scrap, and once all eight are full they stay full.

enum Fill { EMPTY, FILLING, FULL }

const BLOCKS_EACH := 3
const COUNT := 8
const PER_ROW := 4
const FIRST_X := 22.0
const PITCH := 102.0
const TOP_Y := -74.0
const BOTTOM_Y := 18.0
const LAMP_RADIUS := 3.5

var _shown := -1

func _ready() -> void:
	z_index = 3  # over the intake's hatch, which crosses the first lamp

func _process(_delta: float) -> void:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	var blocks := gs.progress.blocks_banked() if gs else 0
	if blocks != _shown:
		_shown = blocks
		queue_redraw()

## How full container `i` (0-7) is with `blocks` brought in. The one being filled is amber
## even before its first block, until all eight are full.
static func fill(i: int, blocks: int) -> Fill:
	var at := floori(float(maxi(blocks, 0)) / BLOCKS_EACH)
	if i < at:
		return Fill.FULL
	return Fill.FILLING if i == at else Fill.EMPTY

func _draw() -> void:
	for i in COUNT:
		var top := i < PER_ROW
		var at := Vector2(FIRST_X + (i % PER_ROW) * PITCH, TOP_Y if top else BOTTOM_Y)
		var state := fill(i, _shown)
		if state == Fill.FULL:
			draw_rect(Rect2(at + Vector2(66, 40 if top else 8), Vector2(14, 8)), Colors.ORANGE)
		var c: Color = [Colors.HULL_DARK, Colors.MUSTARD, Colors.SAGE][state]
		var lamp := at + Vector2(8, 8 if top else 48)
		draw_circle(lamp, LAMP_RADIUS + 1.0, Colors.HULL_LIGHT)
		draw_circle(lamp, LAMP_RADIUS, c)
