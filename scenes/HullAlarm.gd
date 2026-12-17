extends CanvasLayer
class_name HullAlarm

const LAYER := 35
const HIT_DECAY := 2.6
const UI_RELIEF := 0.0

var _rect: ColorRect
var _material: ShaderMaterial
var _hit: float = 0.0

func _ready() -> void:
	add_to_group("hull_alarm")
	add_to_group("screen_effects")
	layer = LAYER
	# Must still ease out while a menu pauses the tree.
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	_material = ShaderMaterial.new()
	_material.shader = load("res://scenes/HullAlarm.gdshader")
	_material.set_shader_parameter("alarm_color", Colors.DANGER)
	_material.set_shader_parameter("hit_color", Colors.CREAM)

	_rect = ColorRect.new()
	_rect.color = Color(1, 1, 1, 1)
	_rect.material = _material
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_rect)

	EventBus.ship_damaged.connect(_on_ship_damaged)
	EventBus.ship_respawned.connect(_on_respawned)

	get_viewport().size_changed.connect(_fit)
	_fit()

func _fit() -> void:
	var size := get_viewport().get_visible_rect().size
	if size.y <= 0.0:
		return
	_material.set_shader_parameter("half_extent", Vector2(0.5 * size.x / size.y, 0.5))

func _on_ship_damaged(amount: float, severity: float) -> void:
	var weight := clampf(amount / Ship.DAMAGE_REFERENCE, 0.3, 1.0)
	var desperation := 1.0 + clampf(severity, 0.0, 1.0) * 0.5
	_hit = maxf(_hit, clampf(weight * desperation, 0.0, 1.0))

func _on_respawned() -> void:
	_hit = 0.0

func _process(delta: float) -> void:
	var relief := UI_RELIEF if _something_to_read() else 1.0
	_hit = maxf(_hit - HIT_DECAY * delta, 0.0) * relief

	visible = _hit > 0.002
	if not visible:
		return
	_material.set_shader_parameter("hit", _hit)
	_material.set_shader_parameter("tearing", 0.0 if Settings.soft_flashes() else 1.0)

func clear_now() -> void:
	_hit = 0.0
	visible = false

func _something_to_read() -> bool:
	if RobotRadio.is_pausing():
		return true
	for group in ["system_map", "pause_menu", "log_ui"]:
		var panel := get_tree().get_first_node_in_group(group) as CanvasItem
		if panel and panel.visible:
			return true
	return false
