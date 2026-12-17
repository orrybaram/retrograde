extends Control
class_name CornerCue

const TYPE_RATE := BootChecklist.TYPE_RATE
const RIGHT_MARGIN := BootLog.LEFT_MARGIN
const GAP := 10.0

var radio: Control = null
var crew_log: Control = null
var dashboard: Control = null
var _prompt: KeyPrompt
var _age := -1.0


func _ready() -> void:
	add_to_group("screen_effects")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt = KeyPrompt.new(Control.SIZE_SHRINK_END)
	add_child(_prompt)
	visible = false


func clear_now() -> void:
	_age = -1.0
	visible = false


func text() -> String:
	return _prompt.text() if visible else ""


func _can_show() -> bool:
	if not Gameplay.is_playing(self):
		return false
	if get_tree().paused:
		return false
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	return ship != null and not ship.is_destroyed()


func _show(line: String) -> void:
	visible = true
	_prompt.set_text(line)
	_prompt.type(int(_age * TYPE_RATE))
	_place()


func _place() -> void:
	var box := _prompt.get_combined_minimum_size()
	_prompt.size = box
	size = box
	position = Vector2(get_parent_area_size().x - RIGHT_MARGIN - box.x, _bottom() - box.y)


func _bottom() -> float:
	if radio and radio.visible:
		return radio.position.y - GAP
	if crew_log and crew_log.visible:
		return crew_log.position.y - GAP
	return get_parent_area_size().y + (dashboard.offset_bottom if dashboard else 0.0)
