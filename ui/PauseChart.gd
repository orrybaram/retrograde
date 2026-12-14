class_name PauseChart
extends SystemMap

## The star chart as a picture of where the ship is, for the pause page: centred on the ship,
## nothing to steer, no mark and no readings beside it. What it draws is the Log's chart
## (SystemMap), so it only ever shows what the pilot has charted.

## Close enough to read what the ship is near, wide enough to see what that is part of.
const ZOOM := 22.0
const OFF_CHART := Vector2(1e9, 1e9)


func _ready() -> void:
	super._ready()
	# Whoever looks for the system map wants the Log's
	remove_from_group("system_map")


func open_map() -> void:
	zoom_level = ZOOM
	ship = null  # it may be another ship since
	_prime_charted()  # nothing draws itself in here
	super.open_map()


func _layout() -> void:
	super._layout()
	_chart.size = _chrome.size
	map_center = _chart.size / 2.0


func _poll_actions() -> void:
	pass


func _handle_panning(_delta: float) -> void:
	pass


func _handle_cursor(_delta: float) -> void:
	pass


func _clamp_cursor_to_view() -> void:
	pass


func _reset_cursor() -> void:
	cursor_world = OFF_CHART


func _draw_readings(_c: Control) -> void:
	pass
