extends CanvasGroup
class_name UIGlow

## Every UI panel, drawn into its own buffer so the UI gets a look the world doesn't: a
## soft bloom, the boot screen's rolling band on modal surfaces, now and then a torn row,
## and the curved glass of a full-screen terminal (`fit_tube`). A pass over the whole frame
## can't do this; by then UI and world are one image.
##
## Controls under a CanvasGroup have three quirks, handled here:
## - Anchors under a Node2D measure against nothing, so the panels hang off one Control
##   (UI) that this sizes to the screen by hand.
## - The group only renders the rects of what it draws, and the panels don't add up to
##   the screen, so it draws an invisible full-screen rect of its own.
## - clip_children can't nest inside: clipping is a canvas group of its own, and it draws
##   as a solid white shape. Mask in a shader instead (see ScopeDisc.gdshader).

## As long as a terminal takes to fade in (TerminalScreen.FADE_TIME).
const TUBE_FADE := 0.15

## The shader's own tube_scanlines, which SCANLINES (Settings) turns up and down.
const TUBE_SCANLINES := 0.3

const DEFAULTS := {"text_glow": 0.2, "hud_glow": 0.35, "scope_glow": 0.1, "text_glow_size": 3, "glitch": 0.2}

## Bloom on the terminals alone, apart from the CRT's.
var text_glow: float = DEFAULTS.text_glow:
	set(value):
		text_glow = clampf(value, 0.0, 4.0)
		_material.set_shader_parameter("strength", text_glow)
## Bloom on the flight display: its text reads as light thrown on the canopy.
var hud_glow: float = DEFAULTS.hud_glow:
	set(value):
		hud_glow = clampf(value, 0.0, 4.0)
		_material.set_shader_parameter("hud_strength", hud_glow)
## The same on the dial alone (the scope and its gauges), in place of `hud_glow`.
var scope_glow: float = DEFAULTS.scope_glow:
	set(value):
		scope_glow = clampf(value, 0.0, 4.0)
		_material.set_shader_parameter("scope_strength", scope_glow)
## Mip levels the bloom sums: each one reaches twice as far.
var text_glow_size: int = DEFAULTS.text_glow_size:
	set(value):
		text_glow_size = clampi(value, 1, 6)
		_material.set_shader_parameter("levels", text_glow_size)
## How often a strip of the UI slips sideways, red and blue apart.
var glitch: float = DEFAULTS.glitch:
	set(value):
		glitch = clampf(value, 0.0, 1.0)
		_material.set_shader_parameter("glitch", glitch)

var _material := ShaderMaterial.new()
var _tube := 0.0
var _tube_fade: Tween
## Whether the dock's terminal is up, and works the glass itself (`look_through`).
var _through := false


func _init() -> void:
	_material.shader = preload("res://ui/UIGlow.gdshader")
	var band := Colors.PRIMARY
	_material.set_shader_parameter("band_color", Vector3(band.r, band.g, band.b))
	_material.set_shader_parameter("phosphor", Vector3(Colors.TERM.r, Colors.TERM.g, Colors.TERM.b))
	_material.set_shader_parameter("band_min_alpha", Colors.MODAL_DIM.a + 0.03)
	material = _material
	use_mipmaps = true
	# Room for the bloom to spill past the panels' edges.
	fit_margin = 64.0
	clear_margin = 64.0


## Sized before any panel's _ready, so none of them lays out against a zero rect.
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
	fit_tube()  # the start menu was up before this was ready to be told


## Where the dial is, for `scope_glow`: `center` and `radius` in viewport px (HUD calls this).
func set_scope(center: Vector2, radius: float) -> void:
	_material.set_shader_parameter("scope_center", center)
	_material.set_shader_parameter("scope_radius", radius)


## The player's TUBE settings, over the look the UI was made with.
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


## The dock's terminal turned `amount` of the way up, 0..1, over a world that stays in sight
## behind its text (AmberView). It works the glass itself until it is back at 0.
func look_through(amount: float) -> void:
	_through = amount > 0.0
	if _through:
		if _tube_fade and _tube_fade.is_valid():
			_tube_fade.kill()
		_set_tube(amount)
	# The panels' dark grounds go early, so the world never dims half way
	_material.set_shader_parameter("through", minf(1.0, amount * 4.0))


## A full-screen terminal came up or went (TerminalScreen calls this on the "ui_glow" group):
## the glass goes over the picture while any is up, and never over the flight display.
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


## How far the glass is over the picture, 0..1.
func tube() -> float:
	return _tube


## How many places at once the film can lie over (`film`).
const FILM_SPOTS := 32


## The holographic film over the menus' light (the shader's `film_*`), for a moment worth it:
## the manual coming clean (UnlockShow). `film` 0 takes it off.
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
