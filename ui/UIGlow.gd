extends CanvasGroup
# clip_children inside CanvasGroup renders as solid white; mask via shader instead.
class_name UIGlow

const TUBE_FADE := 0.15

const TUBE_SCANLINES := 0.3

const DEFAULTS := {"text_glow": 0.2, "hud_glow": 0.35, "scope_glow": 0.1, "text_glow_size": 3, "glitch": 0.2}

var text_glow: float = DEFAULTS.text_glow:
	set(value):
		text_glow = clampf(value, 0.0, 4.0)
		_material.set_shader_parameter("strength", text_glow)
var hud_glow: float = DEFAULTS.hud_glow:
	set(value):
		hud_glow = clampf(value, 0.0, 4.0)
		_material.set_shader_parameter("hud_strength", hud_glow)
var scope_glow: float = DEFAULTS.scope_glow:
	set(value):
		scope_glow = clampf(value, 0.0, 4.0)
		_material.set_shader_parameter("scope_strength", scope_glow)
var text_glow_size: int = DEFAULTS.text_glow_size:
	set(value):
		text_glow_size = clampi(value, 1, 6)
		_material.set_shader_parameter("levels", text_glow_size)
var glitch: float = DEFAULTS.glitch:
	set(value):
		glitch = clampf(value, 0.0, 1.0)
		_material.set_shader_parameter("glitch", glitch)

var _material := ShaderMaterial.new()
var _tube := 0.0
var _tube_fade: Tween
var _through := false


func _init() -> void:
	_material.shader = preload("res://ui/UIGlow.gdshader")
	var band := Colors.PRIMARY
	_material.set_shader_parameter("band_color", Vector3(band.r, band.g, band.b))
	_material.set_shader_parameter("phosphor", Vector3(Colors.TERM.r, Colors.TERM.g, Colors.TERM.b))
	_material.set_shader_parameter("band_min_alpha", Colors.MODAL_DIM.a + 0.03)
	material = _material
	use_mipmaps = true
	fit_margin = 64.0
	clear_margin = 64.0


func _enter_tree() -> void:
	_fit()


func _ready() -> void:
	add_to_group("ui_glow")
	text_glow = text_glow
	hud_glow = hud_glow
	scope_glow = scope_glow
	text_glow_size = text_glow_size
	glitch = glitch
	for id in [&"scanlines", &"glow", &"glass", &"interference"]:
		_on_setting(id)
	Settings.changed.connect(_on_setting)
	get_viewport().size_changed.connect(_fit)
	fit_tube()


func set_scope(center: Vector2, radius: float) -> void:
	_material.set_shader_parameter("scope_center", center)
	_material.set_shader_parameter("scope_radius", radius)


func _on_setting(id: StringName) -> void:
	match id:
		&"scanlines":
			_material.set_shader_parameter("tube_scanlines", TUBE_SCANLINES * Settings.times(id))
		&"glow":
			text_glow = DEFAULTS.text_glow * Settings.times(id)
			hud_glow = DEFAULTS.hud_glow * Settings.times(id)
			scope_glow = DEFAULTS.scope_glow * Settings.times(id)
		&"glass":
			_material.set_shader_parameter("bend", 1.0 if Settings.choice(id) == 0 else 0.0)
		&"interference":
			glitch = DEFAULTS.glitch * Settings.times(id)


func look_through(amount: float) -> void:
	_through = amount > 0.0
	if _through:
		if _tube_fade and _tube_fade.is_valid():
			_tube_fade.kill()
		_set_tube(amount)
	_material.set_shader_parameter("through", minf(1.0, amount * 4.0))


func fit_tube() -> void:
	if _through:
		return
	var up := get_tree().get_nodes_in_group("terminal_screen").any(
		func(n: Node) -> bool: return (n as CanvasItem).is_visible_in_tree())
	if _tube_fade and _tube_fade.is_valid():
		_tube_fade.kill()
	if not up:
		_set_tube(0.0)
		return
	_tube_fade = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tube_fade.tween_method(_set_tube, _tube, 1.0, TUBE_FADE)


func tube() -> float:
	return _tube

const FILM_SPOTS := 32


func film(values: Dictionary) -> void:
	for id in values:
		_material.set_shader_parameter(id, values[id])


func _set_tube(amount: float) -> void:
	_tube = amount
	_material.set_shader_parameter("tube", amount)


func _draw() -> void:
	draw_rect(get_viewport_rect(), Color.TRANSPARENT)


func _fit() -> void:
	var ui := get_node("UI") as Control
	ui.position = Vector2.ZERO
	ui.size = get_viewport_rect().size
	_material.set_shader_parameter("view_height", ui.size.y)
	queue_redraw()
