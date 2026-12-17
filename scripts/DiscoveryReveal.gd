extends Node
class_name DiscoveryReveal

const PULL_TIME := 1.2
const HOLD_TIME := 2.6
const RETURN_TIME := 1.1
const TOTAL_TIME := PULL_TIME + HOLD_TIME + RETURN_TIME

const KIND_DELAY := TitleDecode.KIND_DELAY
const NAME_DELAY := TitleDecode.NAME_DELAY
const NAME_RATE := TitleDecode.NAME_RATE
const SCRAMBLE_TIME := TitleDecode.SCRAMBLE_TIME
const SCRAMBLE_ROLL := TitleDecode.SCRAMBLE_ROLL
const SCRAMBLE_GLYPHS := TitleDecode.SCRAMBLE_GLYPHS
const CHART_DELAY := TitleDecode.CHART_DELAY
const TYPE_RATE := TitleDecode.TYPE_RATE
const FADE_TIME := TitleDecode.FADE_TIME

const SLOW_SCALE := 0.01
const SLOW_IN_TIME := 0.4

const FRAME_MARGIN := 1.4
const MIN_ZOOM := 0.015
const FILL_SHARE := 0.85
const MAX_ZOOM := 4.0

const CHART_TEXT := &"CARD_ADDED_TO_CHART"

var _queue: Array[Planet] = []
var _body: Planet = null
var _t := 0.0
var _camera: Camera2D = null
var _linger_while := Callable()
var _linger_left := 0.0
var _waiting := false
var _dismissed := false
var _rng := RandomNumberGenerator.new()
var _glyph_state := []
var _base_time_scale := -1.0


func _ready() -> void:
	add_to_group("discovery_reveal")
	add_to_group("screen_effects")
	_rng.randomize()
	_camera = Camera2D.new()
	_camera.name = "RevealCamera"
	_camera.enabled = false
	add_child(_camera)


func on_body_sighted(planet: Planet) -> void:
	var ship := _ship()
	if _enabled() and not at_berth(ship.state_machine.current_state if ship and ship.state_machine else null):
		queue_body(planet)


static func at_berth(state: Node) -> bool:
	return state is LandedState


func queue_body(planet: Planet) -> void:
	if planet == null or planet == _body or _queue.has(planet):
		return
	_queue.append(planet)


func pending() -> Array[Planet]:
	return _queue.duplicate()


func is_revealing() -> bool:
	return _body != null


func current() -> Planet:
	return _body


func linger(wanted: Callable, limit: float) -> void:
	_linger_while = wanted
	_linger_left = limit


func is_waiting() -> bool:
	return _waiting


func clear_now() -> void:
	_queue.clear()
	_finish()


static func pull(t: float) -> float:
	if t <= 0.0 or t >= TOTAL_TIME:
		return 0.0
	if t < PULL_TIME:
		return _ease(t / PULL_TIME)
	if t < PULL_TIME + HOLD_TIME:
		return 1.0
	return 1.0 - _ease((t - PULL_TIME - HOLD_TIME) / RETURN_TIME)


static func time_scale(t: float) -> float:
	if t <= 0.0 or t >= TOTAL_TIME:
		return 1.0
	var slowed := 1.0 - _ease((t - PULL_TIME - HOLD_TIME) / RETURN_TIME)
	if t < SLOW_IN_TIME:
		slowed = _ease(t / SLOW_IN_TIME)
	return zoom_between(1.0, SLOW_SCALE, slowed)


static func card_alpha(t: float) -> float:
	if t < 0.0 or t >= TOTAL_TIME:
		return 0.0
	return clampf(1.0 - (t - PULL_TIME - HOLD_TIME) / FADE_TIME, 0.0, 1.0)


static func name_started(t: float, length: int) -> int:
	return TitleDecode.name_started(t, length)


static func name_settled(t: float, length: int) -> int:
	return TitleDecode.name_settled(t, length)


static func name_at(text: String, t: float, rng: RandomNumberGenerator) -> String:
	return TitleDecode.name_at(text, t, rng)


static func chart_typed(t: float, length: int) -> int:
	return TitleDecode.chart_typed(t, length)


static func _ease(x: float) -> float:
	return smoothstep(0.0, 1.0, clampf(x, 0.0, 1.0))


static func framing(ship_pos: Vector2, body_pos: Vector2, radius: float, view: Vector2,
		ship_zoom: float, close := false) -> Dictionary:
	if close:
		var fill := minf(view.x, view.y) * FILL_SHARE / maxf(radius * 2.0, 1.0)
		return {"center": body_pos, "zoom": clampf(fill, MIN_ZOOM, MAX_ZOOM)}
	var box := Rect2(body_pos - Vector2.ONE * radius, Vector2.ONE * radius * 2.0).expand(ship_pos)
	var size := box.size * FRAME_MARGIN
	var fit := minf(view.x / maxf(size.x, 1.0), view.y / maxf(size.y, 1.0))
	return {"center": box.get_center(), "zoom": clampf(fit, MIN_ZOOM, ship_zoom)}


static func center_between(from: Vector2, to: Vector2, from_zoom: float, to_zoom: float,
		p: float) -> Vector2:
	var span := 1.0 / to_zoom - 1.0 / from_zoom
	if absf(span) < 1e-6:
		return from.lerp(to, p)
	var zoom := zoom_between(from_zoom, to_zoom, p)
	return from.lerp(to, clampf((1.0 / zoom - 1.0 / from_zoom) / span, 0.0, 1.0))


static func zoom_between(from: float, to: float, p: float) -> float:
	return exp(lerpf(log(from), log(to), p))


static func kind_text(planet: Planet) -> String:
	if planet.planet_type == Planet.PlanetType.SUN:
		return Loc.t(&"CARD_STAR")
	if planet.is_moon():
		return Loc.t(&"CARD_MOON_OF") % planet.parent_planet.planet_name.to_upper()
	return Loc.t(&"CARD_PLANET")


static func chart_line() -> String:
	return "%s\n[%s]" % [Loc.t(CHART_TEXT), Controls.label(&"open_map")]


func _process(dt: float) -> void:
	if _body == null:
		_try_start()
		return
	var ship := _ship()
	if not _still_on(ship):
		_finish()
		return
	_advance_clock(dt / Engine.time_scale if Engine.time_scale > 0.0 else dt)
	if _t >= TOTAL_TIME:
		_finish()
		return
	_frame(ship)
	_draw_card()
	_apply_time_scale()


func _advance_clock(real_dt: float) -> void:
	var held_at := PULL_TIME + HOLD_TIME
	var holding := _t <= held_at
	_t += real_dt
	_linger_left -= real_dt
	if not holding or _t <= held_at or _dismissed:
		return
	_t = held_at
	if not (_linger_left > 0.0 and _linger_while.is_valid() and _linger_while.call()):
		_waiting = true


func _input(event: InputEvent) -> void:
	if not _waiting or not (event is InputEventKey or event is InputEventJoypadButton) \
			or not event.is_pressed() or event.is_echo():
		return
	_waiting = false
	_dismissed = true
	if event.is_action_pressed(&"open_map") or event.is_action_pressed(&"open_log"):
		return
	if event.is_action_pressed(&"action"):
		var ship := _ship()
		if ship:
			ship.swallow_action()
	get_viewport().set_input_as_handled()


func _try_start() -> void:
	_queue = _queue.filter(func(p: Planet) -> bool: return is_instance_valid(p))
	if _queue.is_empty() or not _can_start():
		return
	_body = _queue.pop_front()
	_t = 0.0
	_waiting = false
	_dismissed = false
	_glyph_state.clear()
	Sfx.play("discovery")
	var ship := _ship()
	_camera.enabled = true
	_frame(ship)
	_camera.make_current()
	_draw_card()
	_base_time_scale = Engine.time_scale
	_apply_time_scale()


func _can_start() -> bool:
	var tree := get_tree()
	if tree.paused or ControlLock.any() or HarvestJuice.is_hitstopped():
		return false
	var main := tree.get_first_node_in_group("main")
	if main:
		if main.has_method("is_playing") and not main.is_playing():
			return false
		if main.has_method("is_waking") and main.is_waking():
			return false
	for approach in tree.get_nodes_in_group("derelict_approach"):
		if approach.call("is_playing"):
			return false
	var ship := _ship()
	if ship == null or ship.is_destroyed() or ship.camera == null or not ship.camera.is_current():
		return false
	return ship.state_machine != null and ship.state_machine.current_state is FlyingState \
		and not ship.is_aboard()


func _still_on(ship: Ship) -> bool:
	if not is_instance_valid(_body) or ship == null or ship.is_destroyed() or ship.camera == null:
		return false
	if ship.is_aboard():
		return false
	var main := get_tree().get_first_node_in_group("main")
	if main and main.has_method("is_playing") and not main.is_playing():
		return false
	return _camera.is_current()


func _frame(ship: Ship) -> void:
	var from := ship.camera.get_screen_center_position()
	var from_zoom := ship.camera.zoom.x
	var wide := framing(ship.global_position, _body.global_position, _body.radius,
			get_viewport().get_visible_rect().size, from_zoom, _body.ghost)
	var p := pull(_t)
	_camera.global_position = center_between(from, wide["center"], from_zoom, wide["zoom"], p)
	_camera.zoom = Vector2.ONE * zoom_between(from_zoom, wide["zoom"], p)


func _draw_card() -> void:
	var card := _card()
	if card == null:
		return
	var rolled: Variant = _glyph_state[0] if not _glyph_state.is_empty() else null
	var glyphs := TitleDecode.glyphs(_t, _rng, _glyph_state)
	if _glyph_state[0] != rolled:
		var length := TerminalWindow.spaced(_body.planet_name).length()
		if name_started(_t, length) > name_settled(_t, length):
			Sfx.play("glyph")
	var title := TerminalWindow.spaced(_body.planet_name)
	var chart := chart_line()
	card.show_card(
		kind_text(_body) if _t >= KIND_DELAY else "",
		name_at(title, _t, glyphs),
		chart,
		chart_typed(_t, chart.length()),
		card_alpha(_t))


func _apply_time_scale() -> void:
	if _base_time_scale >= 0.0:
		Engine.time_scale = _base_time_scale * time_scale(_t)


func _release_time_scale() -> void:
	if _base_time_scale >= 0.0:
		Engine.time_scale = _base_time_scale
		_base_time_scale = -1.0


func _finish() -> void:
	_body = null
	_t = 0.0
	_waiting = false
	_dismissed = false
	_linger_while = Callable()
	_release_time_scale()
	if _camera and _camera.is_current():
		var ship := _ship()
		if ship and ship.camera:
			ship.camera.make_current()
	if _camera:
		_camera.enabled = false
	var card := _card()
	if card:
		card.hide_card()


func _notification(what: int) -> void:
	# Freed mid-reveal: restore time_scale or the game stays slow.
	if what == NOTIFICATION_PREDELETE or what == NOTIFICATION_EXIT_TREE:
		_release_time_scale()
		return
	if _body != null and _base_time_scale >= 0.0:
		if what == NOTIFICATION_PAUSED:
			Engine.time_scale = _base_time_scale
		elif what == NOTIFICATION_UNPAUSED:
			_apply_time_scale()
	var card := _card() if is_inside_tree() and _body != null else null
	if card == null:
		return
	if what == NOTIFICATION_PAUSED:
		card.hide_card()
	elif what == NOTIFICATION_UNPAUSED:
		_draw_card()


func _enabled() -> bool:
	if not Playtest.active:
		return true
	var main := get_tree().get_first_node_in_group("main")
	return main != null and main.get("force_discovery_reveal") == true


func _ship() -> Ship:
	return get_tree().get_first_node_in_group("ship") as Ship


func _card() -> RevealCard:
	return get_tree().get_first_node_in_group("reveal_card") as RevealCard
