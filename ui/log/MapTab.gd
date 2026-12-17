class_name MapTab
extends LogTab

const SYSTEM_MAP_SCENE := preload("res://ui/system_map/SystemMap.tscn")

var map: SystemMap


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	map = SYSTEM_MAP_SCENE.instantiate() as SystemMap
	map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(map)


func tab_title() -> String:
	return Loc.t(&"LOG_MAP")


func message() -> String:
	var target := NavSystem.get_target()
	return Loc.t(&"LOG_TRACKING") % target.get_label().to_upper() if target and target.is_valid() else ""


func hint() -> String:
	return map.hint_text() + "   " + shell_keys()


func handle_action(action: StringName) -> bool:
	return map.handle_action(action)


func on_opened() -> void:
	map.reset_zoom()


func on_shown() -> void:
	map.open_map()


func on_hidden() -> void:
	map.close_map()
