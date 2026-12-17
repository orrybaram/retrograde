extends ScrapNode
class_name ContainerNode

const _SHAPE := preload("res://entities/resources/ScrapShapes/ContainerShape.tscn")

func _shape_scenes() -> Array:
	return [_SHAPE]

func _pulses_when_trophy() -> bool:
	return false

func _hides_until_pinged() -> bool:
	return false
