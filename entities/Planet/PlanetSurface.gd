extends Resource
class_name PlanetSurface

const MAX_CRATERS := 32

@export var map: Texture2D
@export var craters: PackedVector4Array = PackedVector4Array()
@export var tilt := 0.0
@export var dust := 0.0
