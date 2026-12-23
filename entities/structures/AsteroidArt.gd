extends Resource
class_name AsteroidArt

@export var atlas: Texture2D
@export var size := 0.0
@export var outline := PackedVector2Array()


func edge_toward(dir: Vector2) -> float:
	var far := dir.normalized() * size
	var best := 0.0
	for i in outline.size():
		var hit: Variant = Geometry2D.segment_intersects_segment(Vector2.ZERO, far, outline[i], outline[(i + 1) % outline.size()])
		if hit != null:
			best = maxf(best, (hit as Vector2).length())
	return best


var _reach := 0.0


func reach() -> float:
	if _reach <= 0.0:
		for p in outline:
			_reach = maxf(_reach, p.length())
	return _reach
