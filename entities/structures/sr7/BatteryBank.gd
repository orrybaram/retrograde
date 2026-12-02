extends Node2D
class_name BatteryBank

## The charge lamps on the power module's twelve battery cells: dark until SR-7's core runs
## (StationPower), then green, with the last of each row still topping up in amber.

const COLUMNS := 6
const FIRST := Vector2(15, -37)
const PITCH := 15.0
const ROW_GAP := 58.0
const LAMP := Vector2(4, 3)
## How many cells in each row are full; the rest are charging.
const FULL: Array[int] = [4, 5]

var _on := false

func _process(_delta: float) -> void:
	var on := is_on()
	if on != _on:
		_on = on
		queue_redraw()

func is_on() -> bool:
	var power := get_tree().get_first_node_in_group("station_power")
	return power != null and bool(power.get("powered"))

func _draw() -> void:
	for row in FULL.size():
		for i in COLUMNS:
			var c := Colors.SPACE_BG
			if _on:
				c = Colors.SAGE if i < FULL[row] else Colors.MUSTARD
			draw_rect(Rect2(FIRST + Vector2(i * PITCH, row * ROW_GAP), LAMP), c)
