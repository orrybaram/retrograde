extends Control
class_name HudPowerFail

## The dashboard giving out with the ship's reserve (PowerFail), added by HUD.
##
## Over the last minute the cell's REST turns into a clock and the dial flickers as the engine
## coughs. Then it goes a piece at a time: the boost gauge at BOOST_OUT seconds, the scope
## folding to a line at SCOPE_OUT, the day and the credits at CORNER_OUT, with the last
## COUNT_FROM seconds counted aloud in the middle of the screen. At nothing (lights_out) the cell's blocks
## drop from the top and it all stays dark until `clear_now` (Main.clear_screen_effects).
##
## It works on the pieces themselves, not the dashboard they sit in: HudGlitch and the
## power-up (HUD) have the dashboard's own modulate.

const BOOST_OUT := 20.0
const SCOPE_OUT := 8.0
const CORNER_OUT := 3.0
const COUNT_FROM := 5
## The scope folded to a line: how tall it is left, and how fast it folds (share per second).
const SCOPE_LINE := 0.04
const FOLD_RATE := 2.6
const FADE_RATE := 5.0
## Lights out: how long the cell's blocks take to drop, and when the last of it is gone.
const DROP_TIME := 1.1
const GONE_AT := 1.3
## The dial's flicker in a cough: how dim it gets.
const FLICKER_MIN := 0.35
## How far down the screen the count sits.
const COUNT_TOP := 236.0

var hud: Control = null
## What else the HUD points with (the tracking arrow, the corner cues): away while it is dark.
var aids: Array[Control] = []

var _count: Label
var _dark := -1.0  # seconds since the power went; below 0 it has not
var _scope := 1.0
var _boost := 1.0
var _corner := 1.0
var _touched := false  # something is off its rest value
var _ticked := -1  # the last second counted aloud
var _held := {}  # the aids put away: each -> whether it was showing
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	name = "HudPowerFail"
	add_to_group("screen_effects")
	_rng.randomize()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_count = TerminalScreen.text("", Colors.DANGER, TerminalScreen.SMALL)
	_count.add_theme_constant_override("outline_size", 4)
	_count.add_theme_color_override("font_outline_color", Colors.HUD_RIM)
	_count.visible = false
	add_child(_count)


## What the middle of the screen says with `seconds` left, or "".
static func count_text(seconds: float) -> String:
	var n := ceili(seconds)
	return "RESERVE OUT IN %d" % n if n >= 1 and n <= COUNT_FROM else ""


func is_dark() -> bool:
	return _dark >= 0.0


func lights_out() -> void:
	if is_dark():
		return
	_dark = 0.0
	_held.clear()
	for aid in aids:
		if is_instance_valid(aid):
			_held[aid] = aid.visible
			aid.process_mode = Node.PROCESS_MODE_DISABLED
			aid.hide()


## Everything back as it was, at once.
func clear_now() -> void:
	_dark = -1.0
	for aid: Control in _held:
		aid.process_mode = Node.PROCESS_MODE_INHERIT
		aid.visible = _held[aid] and not aid is CornerCue  # a cue clears with the rest
	_held.clear()
	_settle()


func _process(dt: float) -> void:
	if hud == null or hud.get("gs") == null:
		return
	var gauge: CellGauge = hud.cell_gauge
	var seconds: float = hud.gs.reserve_seconds()
	gauge.countdown = seconds if seconds <= PowerFail.LAST_MINUTE else -1.0
	if is_dark():
		_dark += dt
		_go_dark(dt)
		return
	var ship: Ship = hud.ship
	var failing := is_instance_valid(ship) and ship.power.share > 0.0
	_say(seconds if failing else INF)
	if not failing:
		if _touched:
			_settle()
		return
	_touched = true
	_scope = move_toward(_scope, SCOPE_LINE if seconds <= SCOPE_OUT else 1.0, FOLD_RATE * dt)
	_boost = move_toward(_boost, 0.0 if seconds <= BOOST_OUT else 1.0, FADE_RATE * dt)
	_corner = move_toward(_corner, 0.0 if seconds <= CORNER_OUT else 1.0, FADE_RATE * dt)
	var flicker := 1.0
	if ship.power.is_cut() and not Settings.soft_flashes():
		flicker = _rng.randf_range(FLICKER_MIN, 1.0)
	_show(flicker)


func _go_dark(dt: float) -> void:
	_touched = true
	_say(INF)
	_scope = move_toward(_scope, 0.0 if _dark > DROP_TIME * 0.5 else SCOPE_LINE, FOLD_RATE * dt)
	_boost = move_toward(_boost, 0.0, FADE_RATE * dt)
	_corner = move_toward(_corner, 0.0, FADE_RATE * dt)
	hud.cell_gauge.blocks_left = ceili(CellGauge.SEGMENTS * clampf(1.0 - _dark / DROP_TIME, 0.0, 1.0))
	_show(1.0 if _dark < GONE_AT else 0.0)


func _show(dial: float) -> void:
	var scope: Control = hud.boost_gauge.get_parent().get_node("Minimap")
	scope.pivot_offset = scope.size / 2.0
	scope.scale.y = maxf(_scope, 0.01)
	scope.modulate.a = dial if _scope > 0.0 else 0.0
	hud.boost_gauge.modulate.a = _boost * dial
	hud.cell_gauge.modulate.a = dial
	hud.day_label.self_modulate.a = _corner
	hud.stores_label.self_modulate.a = _corner


func _settle() -> void:
	_touched = false
	_scope = 1.0
	_boost = 1.0
	_corner = 1.0
	if hud and hud.cell_gauge:
		hud.cell_gauge.blocks_left = CellGauge.SEGMENTS
		hud.cell_gauge.queue_redraw()
		_show(1.0)


func _say(seconds: float) -> void:
	var what := "" if is_inf(seconds) else count_text(seconds)
	_count.text = what
	_count.visible = what != ""
	if what == "":
		_ticked = -1
		return
	# In the middle of the screen, not of the HUD's own box
	_count.reset_size()
	_count.global_position = Vector2((get_viewport_rect().size.x - _count.size.x) / 2.0, COUNT_TOP).round()
	var n := ceili(seconds)
	if n != _ticked:
		_ticked = n
		Sfx.play(&"cell_low")
