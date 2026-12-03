extends Node2D
class_name HullDecal

## The ship's name in faded paint on the tower's side. It sits under the hull's seams and the
## storm's damage (HullDamage), which mark it like the rest of the plating.

const FONT := preload("res://assets/fonts/kongtext.ttf")
## How strong the paint is: worn, so it never outshines a lit window.
const PAINT := 0.75

## Each line: [words, text size, baseline y]. Centred on the node.
static func lines() -> Array[Array]:
	return [
		[Names.STATION, 24, -114],
		[Names.STATION_NAME, 20, -84],
		["SALVAGE AND", 8, -58],
		["RECOVERY VESSEL", 8, -46],
	]

func _draw() -> void:
	for line in lines():
		var size: int = line[1]
		var width := FONT.get_string_size(line[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		draw_string(FONT, Vector2(roundf(-width / 2.0), line[2]), line[0],
			HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(Colors.HULL_LIGHT, PAINT))
