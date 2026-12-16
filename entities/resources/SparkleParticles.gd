@tool
extends GPUParticles2D
class_name SparkleParticles

## The glints round a piece of scrap that make it catch the eye. A trophy's are bigger and
## yellow. A ScrapCutFx takes over the piece's looks, and hides these, once it is cut into.

const TROPHY_COLOR = Colors.YELLOW

@export var is_trophy: bool = false:
	set(value):
		is_trophy = value
		if is_node_ready():
			_apply()

var _original_mat: ParticleProcessMaterial = null
var _original_amount: int = 0

func _ready() -> void:
	_original_mat = process_material as ParticleProcessMaterial
	_original_amount = amount
	_apply()

func _apply() -> void:
	if _original_mat == null:
		return
	emitting = true
	if is_trophy:
		var mat = _original_mat.duplicate() as ParticleProcessMaterial
		mat.color = TROPHY_COLOR
		mat.scale_max = 15
		mat.scale_min = 10
		process_material = mat
	else:
		process_material = _original_mat
		amount = _original_amount
