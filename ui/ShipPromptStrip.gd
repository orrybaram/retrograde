class_name ShipPromptStrip
extends Control

## The ship computer's voice (RobotRadio.ship_prompt): one terse prompt in caps, dark on a
## mustard strip at the top centre of the screen. It stays until RobotRadio takes it down
## (clear_prompt, a newer prompt, or its timeout); it never garbles, as it comes from the
## pilot's own ship. Takes no input. Steps aside for a menu as RadioPanel does. Added to
## the HUD at runtime.

const TEXT_SIZE := 12
const TOP_MARGIN := 14.0
const FADE_TIME := 0.15

var _label: Label
var _fade: Tween

func _ready() -> void:
	name = "ShipPromptStrip"
	add_to_group("ship_prompt_strip")
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	visible = false
	modulate.a = 0.0
	RobotRadio.ship_prompt_changed.connect(_on_prompt)
	if RobotRadio.prompt_text() != "":
		_on_prompt(RobotRadio.prompt_text())

## The prompt as shown, or "" when the strip is down.
func prompt_text() -> String:
	return _label.text if RobotRadio.prompt_text() != "" else ""

func _build() -> void:
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	offset_top = TOP_MARGIN
	var strip := PanelContainer.new()
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Colors.PRIMARY
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	strip.add_theme_stylebox_override("panel", box)
	add_child(strip)
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", TEXT_SIZE)
	_label.add_theme_color_override("font_color", Colors.SPACE)
	strip.add_child(_label)
	strip.resized.connect(_center)

## Centred on the screen's top edge whatever the prompt's width.
func _center() -> void:
	var strip := get_child(0) as Control
	custom_minimum_size = strip.size
	size = strip.size
	offset_left = -strip.size.x / 2.0
	offset_right = strip.size.x / 2.0
	offset_bottom = offset_top + strip.size.y

func _on_prompt(prompt: String) -> void:
	if prompt != "":
		_label.text = prompt
		_center.call_deferred()
	_fade_to(1.0 if prompt != "" else 0.0)

func _fade_to(alpha: float) -> void:
	if _fade and _fade.is_valid():
		_fade.kill()
	if alpha > 0.0:
		visible = not _is_blocked()
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", alpha, FADE_TIME)
	if alpha <= 0.0:
		_fade.tween_callback(func() -> void:
			if RobotRadio.prompt_text() == "":
				visible = false)

func _process(_delta: float) -> void:
	if RobotRadio.prompt_text() == "":
		return
	visible = not _is_blocked()

## A menu (dock, store, map, pause, game over) is up: step aside, as RadioPanel does.
func _is_blocked() -> bool:
	var hud := get_parent()
	var layer := hud.get_parent() if hud else null
	if layer == null:
		return false
	for c in layer.get_children():
		if c != hud and c is CanvasItem and c.visible and not (c.name in RadioPanel.NON_BLOCKING) \
				and not c.is_in_group("hud_overlay"):
			return true
	return false
