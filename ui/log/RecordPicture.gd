class_name RecordPicture
extends Control

## The little drawing on a Record: a crew member's helmet in their colour, the robot, a ship's
## outline, or a Body's disc in its own colour. Drawn in a 200 x 150 space.

const PLATE := Vector2(240, 180)
const SMALL := Vector2(160, 120)
const SPACE := Vector2(200, 150)
const DISC := 54.0
const MOON_DISC := 34.0
const DIM := 0.35

var _record := {}
var _plate := PLATE


func _init(record: Dictionary, plate := PLATE) -> void:
	_record = record
	_plate = plate
	custom_minimum_size = plate
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, _plate), Color(Colors.HULL_DARK, 0.35))
	draw_rect(Rect2(Vector2.ONE, _plate - Vector2.ONE * 2.0), Colors.PRIMARY_DIM, false, 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, _plate / SPACE)
	match _record["section"]:
		Records.PEOPLE:
			if _record["key"] == Names.GUIDE:
				_robot()
			else:
				_helmet(CrewChannel.callsign_color(_record["key"]).lerp(Colors.SPACE_BG, DIM))
		Records.SHIPS:
			_ship()
		Records.BODIES:
			_body()


func _helmet(tint: Color) -> void:
	var shoulders := PackedVector2Array([Vector2(50, 140)])
	for i in 13:
		shoulders.append(Vector2(100, 140) + Vector2(-cos(PI * i / 12.0) * 50.0, -sin(PI * i / 12.0) * 40.0))
	draw_colored_polygon(shoulders, Colors.HULL_MID)
	draw_circle(Vector2(100, 68), 38.0, Colors.HULL_DARK)
	draw_arc(Vector2(100, 68), 38.0, 0.0, TAU, 48, tint, 4.0)
	draw_colored_polygon(_points([72, 58, 128, 58, 128, 74, 114, 83, 100, 86, 86, 83, 72, 74]), tint)
	draw_line(Vector2(78, 63), Vector2(96, 63), Colors.CREAM, 3.0)


func _robot() -> void:
	draw_colored_polygon(_points([76, 92, 124, 92, 134, 134, 66, 134]), Colors.HULL_MID)
	draw_rect(Rect2(66, 38, 68, 54), Colors.HULL_DARK)
	draw_rect(Rect2(66, 38, 68, 54), Colors.HULL_LIGHT, false, 3.0)
	for x in [86.0, 114.0]:
		draw_circle(Vector2(x, 64), 6.0, Colors.PRIMARY)


func _ship() -> void:
	match _record["key"]:
		Records.HOME_SHIP:
			for legs in [[30, 84, 30, 98, 54, 98, 54, 84], [70, 84, 70, 104, 100, 104, 100, 84],
					[120, 84, 120, 98, 150, 98, 150, 84]]:
				_hull(legs)
			_hull([14, 84, 186, 84, 186, 70, 152, 70, 152, 48, 138, 48, 138, 70, 98, 70, 98, 40, 82, 40, 82, 70, 30, 70])
		Records.OWN_SHIP:
			_hull([40, 60, 54, 60, 54, 92, 40, 92])
			_hull([54, 62, 124, 50, 152, 76, 124, 102, 54, 90])
		Records.CARRIER:
			_hull([16, 56, 136, 56, 170, 72, 156, 94, 16, 94])
			for x in [40, 64, 88, 112]:
				draw_line(Vector2(x, 56), Vector2(x, 94), Colors.HULL_LIGHT, 2.0)
		Records.HAULER:
			_hull([16, 98, 22, 62, 82, 54, 90, 98])
			_hull([112, 98, 118, 60, 170, 72, 184, 98])
			draw_line(Vector2(6, 98), Vector2(194, 98), Colors.HULL_LIGHT, 2.0)


func _hull(flat: Array) -> void:
	var points := _points(flat)
	draw_colored_polygon(points, Colors.HULL_DARK)
	points.append(points[0])
	draw_polyline(points, Colors.HULL_LIGHT, 2.5)


## The night side is a half disc with a curved edge, facing away from the upper left.
func _body() -> void:
	var body := Planet.find_by_key(get_tree(), _record["key"])
	# Dimmed: at full strength a disc this size blooms white under the glow.
	var tint := (body.color if body else Colors.PLANET_DEFAULT).lerp(Colors.SPACE_BG, DIM)
	var r := MOON_DISC if _record.has("moon_of") else DISC
	var centre := SPACE / 2.0
	draw_circle(centre, r, tint)
	if _record["key"] == "Sun":
		return
	var night := PackedVector2Array()
	for i in 25:
		night.append(Vector2.from_angle(-PI / 2.0 + PI * i / 24.0) * r)
	for i in range(1, 24):
		var edge := Vector2.from_angle(PI / 2.0 - PI * i / 24.0) * r
		night.append(Vector2(edge.x * 0.3, edge.y))
	for i in night.size():
		night[i] = centre + night[i].rotated(PI / 5.0)
	draw_colored_polygon(night, tint.lerp(Colors.SPACE_BG, 0.6))


static func _points(flat: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, flat.size(), 2):
		out.append(Vector2(flat[i], flat[i + 1]))
	return out
