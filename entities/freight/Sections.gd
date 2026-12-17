class_name Sections

const FUEL_TANK := "fuel_tank"
const SOLAR_ARRAY := "solar_array"
const DORSAL_ARM := "dorsal_arm"
const SOLAR_ARRAY_2 := "solar_array_2"

const DATA := {
	FUEL_TANK: {
		"label": &"FREIGHT_FUEL_TANK",
		"mass": 3.0,
		"art": "tank",
		"outline": [
			Vector2(-45, -23), Vector2(45, -23), Vector2(63, -5), Vector2(63, 5),
			Vector2(45, 23), Vector2(-45, 23), Vector2(-63, 5), Vector2(-63, -5),
		],
		"lug_position": Vector2(0, -23),
		"lug_facing": Vector2.UP,
	},
	SOLAR_ARRAY: {
		"label": &"FREIGHT_SOLAR_ARRAY",
		"mass": 1.0,
		"art": "array",
		"outline": [Vector2(-73, -23), Vector2(73, -23), Vector2(73, 23), Vector2(-73, 23)],
		"lug_position": Vector2(-73, 0),
		"lug_facing": Vector2.LEFT,
	},
	DORSAL_ARM: {
		"label": &"FREIGHT_DORSAL_ARM",
		"mass": 2.0,
		"art": "claw",
		"outline": [
			Vector2(104, 29), Vector2(104, -18), Vector2(-97, -28), Vector2(-104, -23),
			Vector2(-104, -8), Vector2(25, 15), Vector2(25, 29),
		],
		"lug_position": Vector2(-104, -15),
		"lug_facing": Vector2.LEFT,
	},
}

static func label(id: String) -> String:
	if id == SOLAR_ARRAY_2:
		return Loc.t(&"FREIGHT_LOWER_WING")
	return Loc.t(DATA[id]["label"]) if DATA.has(id) else id.to_upper()

static func exists(id: String) -> bool:
	return DATA.has(id)

static func apply(f: Freight, id: String) -> void:
	if not DATA.has(id):
		return
	var d: Dictionary = DATA[id]
	f.section = id
	f.label = Loc.t(d["label"])
	f.mass = d["mass"]
	f.outline = PackedVector2Array(d["outline"])
	f.lug_position = d["lug_position"]
	f.lug_facing = d["lug_facing"]
	f.art = d["art"]

static func detail(art: String, outline: PackedVector2Array) -> Array[Line2D]:
	var box := Freight.bounds(outline)
	var out: Array[Line2D] = []
	match art:
		"tank":
			for f: float in [0.2, 0.5, 0.8]:
				var x := box.position.x + box.size.x * f
				out.append(_line(Vector2(x, box.position.y + 3), Vector2(x, box.end.y - 3), Colors.HULL_DARK, 2.0))
			out.append(_line(Vector2(box.position.x + 10, -6), Vector2(box.end.x - 10, -6), Color(Colors.HULL_LIGHT, 0.35), 2.0))
		"array":
			var cols := 10
			for i in range(1, cols):
				var x := box.position.x + box.size.x * i / cols
				out.append(_line(Vector2(x, box.position.y), Vector2(x, box.end.y), Colors.HULL_MID, 1.0))
			out.append(_line(Vector2(box.position.x, 0), Vector2(box.end.x, 0), Color(Colors.HULL_LIGHT, 0.5), 1.5))
		"claw":
			out.append(_line(Vector2(89, 7), Vector2(-95, -20), Colors.HULL_DARK, 3.0))
			out.append(_line(Vector2(-95, -20), Vector2(66, 23), Colors.HULL_DARK, 2.5))
			for x: float in [33.0, 99.0]:
				out.append(_line(Vector2(x, 16), Vector2(x, -16), Color(Colors.HULL_LIGHT, 0.7), 2.0))
	return out

static func _line(a: Vector2, b: Vector2, color: Color, width: float) -> Line2D:
	var l := Line2D.new()
	l.points = PackedVector2Array([a, b])
	l.width = width
	l.default_color = color
	return l

static func body_color(art: String) -> Color:
	match art:
		"array": return Colors.SOLAR_CELL
		"scrap": return ScrapArt.SHADE
		"artifact": return ScrapArt.STONE_SEAM
	return Colors.HULL_MID
