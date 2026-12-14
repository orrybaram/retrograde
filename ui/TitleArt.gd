class_name TitleArt
extends Control

## RETROGRADE, as the block letters it has always been, but drawn rather than typed, a cell at
## a time on whole pixels: solid for the letters, hatched for their shadow. Centred in the
## width it is given.

const ART: Array[String] = [
	" ███████████   ██████████ ███████████ ███████████      ███████      █████████  ███████████     █████████   ██████████   ██████████",
	"░░███░░░░░███ ░░███░░░░░█░█░░░███░░░█░░███░░░░░███   ███░░░░░███   ███░░░░░███░░███░░░░░███   ███░░░░░███ ░░███░░░░███ ░░███░░░░░█",
	" ░███    ░███  ░███  █ ░ ░   ░███  ░  ░███    ░███  ███     ░░███ ███     ░░░  ░███    ░███  ░███    ░███  ░███   ░░███ ░███  █ ░",
	" ░██████████   ░██████       ░███     ░██████████  ░███      ░███░███          ░██████████   ░███████████  ░███    ░███ ░██████",
	" ░███░░░░░███  ░███░░█       ░███     ░███░░░░░███ ░███      ░███░███    █████ ░███░░░░░███  ░███░░░░░███  ░███    ░███ ░███░░█",
	" ░███    ░███  ░███ ░   █    ░███     ░███    ░███ ░░███     ███ ░░███  ░░███  ░███    ░███  ░███    ░███  ░███    ███  ░███ ░   █",
	" █████   █████ ██████████    █████    █████   █████ ░░░███████░   ░░█████████  █████   █████ █████   █████ ██████████   ██████████",
	"░░░░░   ░░░░░ ░░░░░░░░░░    ░░░░░    ░░░░░   ░░░░░    ░░░░░░░      ░░░░░░░░░  ░░░░░   ░░░░░ ░░░░░   ░░░░░ ░░░░░░░░░░   ░░░░░░░░░░ ",
]
const CELL := Vector2(8, 16)
const SHADOW_GAP := Vector2(2, 4)


func _init() -> void:
	custom_minimum_size = Vector2(ART[0].length(), ART.size()) * CELL
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var columns := 0
	for line in ART:
		columns = maxi(columns, line.length())
	var left := floorf((size.x - columns * CELL.x) / 2.0)
	for y in ART.size():
		for x in ART[y].length():
			var at := Vector2(left + x * CELL.x, y * CELL.y)
			if ART[y][x] == "█":
				draw_rect(Rect2(at, CELL), Colors.TERM)
			elif ART[y][x] == "░":
				draw_rect(Rect2(at, CELL - SHADOW_GAP), Colors.TERM_FAINT)
