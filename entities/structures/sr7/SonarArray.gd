extends Node2D
class_name SonarArray

const PERIOD := 6.0

var _clock := 0.0
@onready var _bar := $Bar as Node2D

func _process(delta: float) -> void:
	var power := get_tree().get_first_node_in_group("station_power")
	if power == null or not power.get("powered"):
		return
	_clock += delta
	_bar.scale.x = cos(_clock * TAU / PERIOD)
