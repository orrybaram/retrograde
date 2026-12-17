extends CanvasLayer
class_name CRT

const DEFAULTS := {
	"enabled": true, "scanlines": 0.05, "line_height": 6.0,
	"glow": true, "glow_strength": 0.6, "glow_threshold": 0.4,
}

var enabled: bool = DEFAULTS.enabled:
	set(value):
		enabled = value
		visible = value
var scanlines: float = DEFAULTS.scanlines:
	set(value):
		scanlines = clampf(value, 0.0, 1.0)
		_material.set_shader_parameter("scanlines", scanlines)
var line_height: float = DEFAULTS.line_height:
	set(value):
		line_height = clampf(value, 2.0, 16.0)
		_material.set_shader_parameter("line_height", line_height)
var glow: bool = DEFAULTS.glow:
	set(value):
		glow = value
		_material.set_shader_parameter("glow", value)
var glow_strength: float = DEFAULTS.glow_strength:
	set(value):
		glow_strength = clampf(value, 0.0, 3.0)
		_material.set_shader_parameter("glow_strength", glow_strength)
var glow_threshold: float = DEFAULTS.glow_threshold:
	set(value):
		glow_threshold = clampf(value, 0.0, 1.0)
		_material.set_shader_parameter("glow_threshold", glow_threshold)

@onready var _material: ShaderMaterial = $Pass.material


func _ready() -> void:
	add_to_group("crt")
	visible = enabled
	scanlines = scanlines
	line_height = line_height
	glow = glow
	glow_strength = glow_strength
	glow_threshold = glow_threshold
	_on_setting(&"scanlines")
	_on_setting(&"glow")
	Settings.changed.connect(_on_setting)


func _on_setting(id: StringName) -> void:
	match id:
		&"scanlines":
			scanlines = DEFAULTS.scanlines * Settings.times(id)
		&"glow":
			glow_strength = DEFAULTS.glow_strength * Settings.times(id)
