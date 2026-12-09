extends Node2D
class_name Observatory

## The glass globe forward of the crew modules: a room you can see into, with the garden
## (Garden: a trellis and the plants bought off MOSS's carrier) standing inside the glass, and
## once bought, the bar's ring (BarRing) on its aft collar, where the med bay meets it.
## The storm smashes it (StormDamage): the glass is gone but for a jagged rim at the foot, and
## the frame shows through. The garden and the bar go with the glass.

## The globe's middle and radius (the Glass polygon's).
const CENTRE := Vector2(55, 0)
const RADIUS := 48.0
## What is left of the glass, from this angle round to the other (radians, down is PI / 2),
## and how deep each shard stands in from the rim (px).
const RIM_FROM := 0.45
const RIM_TO := PI - 0.2
const SHARDS: Array[float] = [4.0, 15.0, 6.0, 20.0, 9.0, 13.0, 5.0, 22.0, 8.0, 12.0, 3.0]

var smashed := false

func _ready() -> void:
	add_to_group(StormDamage.GROUP)
	EventBus.planets_restored.connect(refresh)
	refresh()

func refresh() -> void:
	smashed = StormDamage.shows(get_tree())
	($Glass as CanvasItem).visible = not smashed
	queue_redraw()

func _draw() -> void:
	if not smashed:
		return
	for rx in [17.0, 33.0, RADIUS]:
		var frame := PackedVector2Array()
		for i in 25:
			# the frame stands on the aft side and has gone on the other
			var a := PI * 0.5 + PI * i / 24.0
			frame.append(CENTRE + Vector2(cos(a) * rx, sin(a) * RADIUS))
		draw_polyline(frame, Color(Colors.HULL_LIGHT, 0.6), 1.2)
	var n := SHARDS.size()
	for i in n:
		var a := lerpf(RIM_FROM, RIM_TO, float(i) / n)
		var b := lerpf(RIM_FROM, RIM_TO, float(i + 1) / n)
		var rim := [CENTRE + Vector2.from_angle(a) * RADIUS, CENTRE + Vector2.from_angle(b) * RADIUS]
		var tip := CENTRE + Vector2.from_angle((a + b) * 0.5) * (RADIUS - SHARDS[i])
		draw_colored_polygon(PackedVector2Array([rim[0], rim[1], tip]), Color(Colors.BLUE_DARK, 0.6))
		draw_polyline(PackedVector2Array([rim[0], tip, rim[1]]), Color(Colors.HULL_LIGHT, 0.8), 1.0)
