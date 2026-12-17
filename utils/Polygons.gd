extends Node
class_name Polygons


static func unsigned_area(points: PackedVector2Array) -> float:
	var sum := 0.0
	for i in points.size():
		var p := points[i]
		var q := points[(i + 1) % points.size()]
		sum += p.x * q.y - q.x * p.y
	return absf(sum) * 0.5
