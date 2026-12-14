extends CanvasLayer
class_name HullAlarm

## Full-screen overlay for a hit: the tear across the picture when something hits the
## ship. (The rust vignette that breathed at the rim while the hull was low went with the
## hull: the Aux cell pays for hits now, and its own gauge says how low it is.)
##
## Sits above the HUD so the tear is never hidden behind a readout, but below the
## Void's shroud (40). It pulls out of the way entirely while a full-screen panel is
## open, so the chart and the store stay readable, and it goes quiet the moment the ship
## is gone.
##
## Driven off the bus (EventBus.ship_damaged) rather than by holding a ship, so it
## survives a respawn swapping the ship out from under it.

## Above the HUD's CanvasLayer (0), below VoidShroud (40).
const LAYER := 35
## How fast a hit's tear bleeds off.
const HIT_DECAY := 2.6
## How much of the tear survives over something the player has to read.
const UI_RELIEF := 0.0

var _rect: ColorRect
var _material: ShaderMaterial
var _hit: float = 0.0

func _ready() -> void:
	add_to_group("hull_alarm")
	add_to_group("screen_effects")
	layer = LAYER
	# Menus pause the tree; the overlay still has to ease itself out of the way.
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	_material = ShaderMaterial.new()
	_material.shader = load("res://scenes/HullAlarm.gdshader")
	_material.set_shader_parameter("alarm_color", Colors.DANGER)
	_material.set_shader_parameter("hit_color", Colors.CREAM)

	_rect = ColorRect.new()
	_rect.color = Color(1, 1, 1, 1)  # the shader supplies the color; this is just the canvas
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

## `severity` is the hit against Ship.FATAL_DAMAGE (0-1): the closer to the line, the harder.
func _on_ship_damaged(amount: float, severity: float) -> void:
	# The same weighting the dashboard glitch uses, so one hit reads as one event.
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

## Gone at once, not eased out: a relaunch or a load boots onto a clean screen.
func clear_now() -> void:
	_hit = 0.0
	visible = false

## Something the player has to be able to read: the chart, a menu, or a
## transmission holding the game.
func _something_to_read() -> bool:
	if RobotRadio.is_pausing():
		return true
	for group in ["system_map", "pause_menu", "log_ui"]:
		var panel := get_tree().get_first_node_in_group(group) as CanvasItem
		if panel and panel.visible:
			return true
	return false
