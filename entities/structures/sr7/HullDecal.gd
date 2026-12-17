extends Node2D
class_name HullDecal

const FONT := preload("res://assets/fonts/kongtext.ttf")
const PAINT := 0.75

static func lines() -> Array[Array]:
	return [
		[Names.STATION, 10, -104],
		[Names.STATION_NAME, 8, -90],
	]

func _draw() -> void:
	for line in lines():
		var size: int = line[1]
		var width := FONT.get_string_size(line[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		draw_string(FONT, Vector2(roundf(-width / 2.0), line[2]), line[0],
			HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(Colors.HULL_LIGHT, PAINT))
