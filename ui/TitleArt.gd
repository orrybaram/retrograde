class_name TitleArt
extends Control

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
const CELL := Vector2(7, 14)
const TRAIL: Array[Color] = [Colors.TERM, Colors.TERM_DIM, Colors.TERM_FAINT]
const TRAIL_GAP := 3
const STRIPE := 4
const STRIPE_STEP := 7
const STRIPE_ROWS := 7
const COLUMNS := 130 + TRAIL_GAP + STRIPE_STEP * 2 + STRIPE + STRIPE_ROWS - 1
const SHADOW_GAP := Vector2(2, 4)


func _init() -> void:
	custom_minimum_size = Vector2(COLUMNS, ART.size()) * CELL
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var left := floorf((size.x - COLUMNS * CELL.x) / 2.0)
	var letters := ART[0].length()
	for y in STRIPE_ROWS:
		for i in TRAIL.size():
			var x := letters + TRAIL_GAP + i * STRIPE_STEP + STRIPE_ROWS - 1 - y
			draw_rect(Rect2(left + x * CELL.x, y * CELL.y, STRIPE * CELL.x, CELL.y), TRAIL[i])
	for y in ART.size():
		for x in ART[y].length():
			var at := Vector2(left + x * CELL.x, y * CELL.y)
			if ART[y][x] == "█":
				draw_rect(Rect2(at, CELL), Colors.TERM)
			elif ART[y][x] == "░":
				draw_rect(Rect2(at, CELL - SHADOW_GAP), Colors.TERM_FAINT)
