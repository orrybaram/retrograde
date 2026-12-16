extends Node
class_name DiscoveryReveal

## The first time the ship crosses a body's outer gravity ring (Sightings) is an event: the camera pulls back to take in the whole
## thing and the ship beside it (or, for a body far below, small and near, frames its disc alone to fill the screen), the body's name decodes big across the top of the screen
## with ADDED TO CHART over its key under it. It stays there until the pilot presses a key (any
## key, once HOLD_TIME is up), and then the view settles back onto the ship.
##
## Sightings says what is new (`body_sighted`); Main wires the two together. A sighting
## waits in the queue until the ship is out flying with its own camera (not docked, not in
## a menu, not under the diagnostic or a wake's fade), then plays; two at once play one
## after the other. Time all but stops while it plays (`time_scale`): the pilot keeps the
## stick, but at SLOW_SCALE nothing gets far, so a ship coasting at a planet isn't flown into
## it while the camera is away. The reveal itself runs on real time. While a reveal runs Sightings looks away: a ring
## crossed during one waits its turn.
##
## The camera is its own Camera2D, made current for the reveal and handed back after, so
## the ship's states keep owning ShipCamera's zoom. It blends from wherever ShipCamera is
## looking now to the framing and back, both read live: the ship and the body move on.
##
## Every timing is a constant below. `timeline` reads them; nothing else does.

## The camera's pull out to the framing.
const PULL_TIME := 1.2
## How long it holds out there before a key can send it home: the clock stops at the
## end of this until one does.
const HOLD_TIME := 2.6
## The settle back onto the ship.
const RETURN_TIME := 1.1
const TOTAL_TIME := PULL_TIME + HOLD_TIME + RETURN_TIME

## The card's words come up on TitleDecode's timings (shared with DerelictApproach).
const KIND_DELAY := TitleDecode.KIND_DELAY
const NAME_DELAY := TitleDecode.NAME_DELAY
const NAME_RATE := TitleDecode.NAME_RATE
const SCRAMBLE_TIME := TitleDecode.SCRAMBLE_TIME
const SCRAMBLE_ROLL := TitleDecode.SCRAMBLE_ROLL
const SCRAMBLE_GLYPHS := TitleDecode.SCRAMBLE_GLYPHS
const CHART_DELAY := TitleDecode.CHART_DELAY
const TYPE_RATE := TitleDecode.TYPE_RATE
## The card fades over this long, starting as the camera turns for home.
const FADE_TIME := TitleDecode.FADE_TIME

## Game time while the reveal plays, as a fraction of real time: the world barely moves.
const SLOW_SCALE := 0.01
## Time slows down to SLOW_SCALE over this long at the start, and comes back up over the
## RETURN_TIME settle at the end.
const SLOW_IN_TIME := 0.4

## The framing's room around the body and the ship: 1.0 is edge to edge.
const FRAME_MARGIN := 1.4
## How far out the camera may go, whatever the body: the Sun is 18 000 across.
const MIN_ZOOM := 0.015
## A body far below (PlanetDescent) is framed on its own instead: its disc fills this share
## of the screen's short side, no closer in than MAX_ZOOM.
const FILL_SHARE := 0.85
const MAX_ZOOM := 4.0

const CHART_TEXT := "ADDED TO CHART"
const CONTINUE_TEXT := "CONTINUE"

## Planets waiting their turn, oldest first.
var _queue: Array[Planet] = []
## The body being revealed now (null when none is), and seconds into it.
var _body: Planet = null
var _t := 0.0
var _camera: Camera2D = null
## What is still being said over the view: it holds out there while this is true (linger),
## `_linger_left` seconds longer at most.
var _linger_while := Callable()
var _linger_left := 0.0
## The hold is up and only a key press is wanted now; and that press has come.
var _waiting := false
var _dismissed := false
## Its own RNG: the scramble's glyphs never move a gameplay roll (RNG.rng).
var _rng := RandomNumberGenerator.new()
var _glyph_state := []
## Engine.time_scale from before the reveal took it over (-1 when it hasn't).
var _base_time_scale := -1.0


func _ready() -> void:
	add_to_group("discovery_reveal")
	# Main.clear_screen_effects: a new game, a load or a quit drops any reveal at once
	add_to_group("screen_effects")
	_rng.randomize()
	_camera = Camera2D.new()
	_camera.name = "RevealCamera"
	_camera.enabled = false
	add_child(_camera)


# --- Queue ------------------------------------------------------------------

## A body the ship has just sighted for the first time (Sightings.body_sighted). Ignored
## under the playtest driver unless Main asks for it: a reveal would pull every scenario's
## camera out from under its screenshots. A body first seen from a port's berth goes on
## the chart without one: on a new game that is the home planet and whatever else the clone
## wakes in view of, and none of it is a discovery (nor should it all play the moment the
## ship first undocks).
func on_body_sighted(planet: Planet) -> void:
	var ship := _ship()
	if _enabled() and not at_berth(ship.state_machine.current_state if ship and ship.state_machine else null):
		queue_body(planet)


## Whether a ship in `state` is sitting in a port's berth (LandedState). A Gate is not a
## berth: a transit can bring the ship out in view of something new.
static func at_berth(state: Node) -> bool:
	return state is LandedState


## Puts `planet` in line for a reveal (the dev panel's REPLAY REVEAL comes straight here).
## A body already waiting or showing isn't queued twice.
func queue_body(planet: Planet) -> void:
	if planet == null or planet == _body or _queue.has(planet):
		return
	_queue.append(planet)


func pending() -> Array[Planet]:
	return _queue.duplicate()


## Whether a reveal is playing now (Sightings looks away while one is).
func is_revealing() -> bool:
	return _body != null


## The body being revealed now, or null.
func current() -> Planet:
	return _body


## Hold the framing while `wanted` returns true, `limit` seconds at most (Dalla welcoming the
## pilot to Rook, CrewShip).
func linger(wanted: Callable, limit: float) -> void:
	_linger_while = wanted
	_linger_left = limit


## Whether the view is held for a key press.
func is_waiting() -> bool:
	return _waiting


## Everything dropped at once, the view back on the ship.
func clear_now() -> void:
	_queue.clear()
	_finish()


# --- Timeline ---------------------------------------------------------------

## How far out the camera is `t` seconds in: 0 on the ship, 1 on the framing.
static func pull(t: float) -> float:
	if t <= 0.0 or t >= TOTAL_TIME:
		return 0.0
	if t < PULL_TIME:
		return _ease(t / PULL_TIME)
	if t < PULL_TIME + HOLD_TIME:
		return 1.0
	return 1.0 - _ease((t - PULL_TIME - HOLD_TIME) / RETURN_TIME)


## How fast game time runs `t` seconds in, as a fraction of real time: 1 before and after,
## SLOW_SCALE through the hold. The steps are by ratio (zoom_between), so the slow-down
## reads even rather than doing all its work in the last instant.
static func time_scale(t: float) -> float:
	if t <= 0.0 or t >= TOTAL_TIME:
		return 1.0
	var slowed := 1.0 - _ease((t - PULL_TIME - HOLD_TIME) / RETURN_TIME)
	if t < SLOW_IN_TIME:
		slowed = _ease(t / SLOW_IN_TIME)
	return zoom_between(1.0, SLOW_SCALE, slowed)


## How opaque the card is `t` seconds in.
static func card_alpha(t: float) -> float:
	if t < 0.0 or t >= TOTAL_TIME:
		return 0.0
	return clampf(1.0 - (t - PULL_TIME - HOLD_TIME) / FADE_TIME, 0.0, 1.0)


## Letters of the name that have begun to show `t` seconds in (settled or scrambling).
static func name_started(t: float, length: int) -> int:
	return TitleDecode.name_started(t, length)


## Letters of the name that have settled `t` seconds in.
static func name_settled(t: float, length: int) -> int:
	return TitleDecode.name_settled(t, length)


## The name as it reads `t` seconds in (TitleDecode.name_at).
static func name_at(text: String, t: float, rng: RandomNumberGenerator) -> String:
	return TitleDecode.name_at(text, t, rng)


## Characters of the chart line typed `t` seconds in.
static func chart_typed(t: float, length: int) -> int:
	return TitleDecode.chart_typed(t, length)


static func _ease(x: float) -> float:
	return smoothstep(0.0, 1.0, clampf(x, 0.0, 1.0))


# --- Framing ----------------------------------------------------------------

## The view for the reveal on a screen `view` pixels across. Out wide: centred on the box
## round the body's disc and the ship, zoomed to fit it with FRAME_MARGIN to spare, never
## closer in than `ship_zoom` nor further out than MIN_ZOOM. `close` (a body far below,
## PlanetDescent, already small and near): on its disc alone, filling FILL_SHARE of the
## screen's short side, no closer in than MAX_ZOOM. {center: Vector2, zoom: float}
static func framing(ship_pos: Vector2, body_pos: Vector2, radius: float, view: Vector2,
		ship_zoom: float, close := false) -> Dictionary:
	if close:
		var fill := minf(view.x, view.y) * FILL_SHARE / maxf(radius * 2.0, 1.0)
		return {"center": body_pos, "zoom": clampf(fill, MIN_ZOOM, MAX_ZOOM)}
	var box := Rect2(body_pos - Vector2.ONE * radius, Vector2.ONE * radius * 2.0).expand(ship_pos)
	var size := box.size * FRAME_MARGIN
	var fit := minf(view.x / maxf(size.x, 1.0), view.y / maxf(size.y, 1.0))
	return {"center": box.get_center(), "zoom": clampf(fit, MIN_ZOOM, ship_zoom)}


## Where the camera looks `p` of the way between `from` (at `from_zoom`) and `to` (at
## `to_zoom`): as far along as the view has widened (zoom_between), so the pan never runs
## ahead of the pull. The visible half-width is linear in 1/zoom, and so is this, which
## keeps the ship (in view at both ends) in view the whole way. With no widening to speak
## of, it slides along with `p`.
static func center_between(from: Vector2, to: Vector2, from_zoom: float, to_zoom: float,
		p: float) -> Vector2:
	var span := 1.0 / to_zoom - 1.0 / from_zoom
	if absf(span) < 1e-6:
		return from.lerp(to, p)
	var zoom := zoom_between(from_zoom, to_zoom, p)
	return from.lerp(to, clampf((1.0 / zoom - 1.0 / from_zoom) / span, 0.0, 1.0))


## Partway between two zooms, `p` of the way along: in steps of ratio, not of distance, so
## the pull reads as steady all the way out rather than lurching at the start.
static func zoom_between(from: float, to: float, p: float) -> float:
	return exp(lerpf(log(from), log(to), p))


## The kind line for `planet`: STAR, PLANET, or MOON OF its parent.
static func kind_text(planet: Planet) -> String:
	if planet.planet_type == Planet.PlanetType.SUN:
		return "STAR"
	if planet.is_moon():
		return "MOON OF %s" % planet.parent_planet.planet_name.to_upper()
	return "PLANET"


## The chart line, with the chart's key named for the device in hand.
static func chart_line() -> String:
	return "%s\n[%s]" % [CHART_TEXT, Controls.label(&"open_map")]


## What sends the view home, named for the device in hand.
static func continue_line() -> String:
	return "%s\n[%s]" % [CONTINUE_TEXT, "ANY BUTTON" if Controls.using_pad else "ANY KEY"]


# --- Running ----------------------------------------------------------------

func _process(dt: float) -> void:
	if _body == null:
		_try_start()
		return
	var ship := _ship()
	if not _still_on(ship):
		_finish()
		return
	# dt comes in slowed by our own time scale: the reveal keeps real time
	_advance_clock(dt / Engine.time_scale if Engine.time_scale > 0.0 else dt)
	if _t >= TOTAL_TIME:
		_finish()
		return
	_frame(ship)
	_draw_card()
	_apply_time_scale()


## `real_dt` seconds on, held at the end of the hold while something is still being said, and
## then until a key is pressed (_input).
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


## Any fresh press sends the view home once it is waiting for one; a key held since before
## then (the thrust) doesn't. The press does nothing else, so ESC doesn't pause and `action`
## doesn't ping, but the Log's and the chart's keys still open them: the card names the
## chart's. Main adds this node last, so it hears a key before any menu does.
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
	# Drop any queued body freed under us (a scene swap)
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


## The ship out flying on its own camera, nothing else holding the screen (nor a harvest's
## hitstop holding time: it would hand time back to its own scale under us).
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
	# The first sight of a derelict (DerelictApproach) has the camera and the card
	for approach in tree.get_nodes_in_group("derelict_approach"):
		if approach.call("is_playing"):
			return false
	var ship := _ship()
	if ship == null or ship.is_destroyed() or ship.camera == null or not ship.camera.is_current():
		return false
	return ship.state_machine != null and ship.state_machine.current_state is FlyingState \
		and not ship.is_aboard()


## Whether a running reveal can carry on: the body and ship still there, the game still on,
## the ship not gone inside a derelict, and the screen still ours.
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
	# A new glyph draw ticks while any letter is still scrambling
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
		card_alpha(_t),
		continue_line() if _waiting or _dismissed else "")


## Game time at the reveal's pace, scaled off whatever it ran at before.
func _apply_time_scale() -> void:
	if _base_time_scale >= 0.0:
		Engine.time_scale = _base_time_scale * time_scale(_t)


## Game time handed back as it was before the reveal.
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
	# Freed mid-reveal (a scene swap): time doesn't stay slowed behind us
	if what == NOTIFICATION_PREDELETE or what == NOTIFICATION_EXIT_TREE:
		_release_time_scale()
		return
	# A menu over the reveal runs at full speed, and the slow comes back with play
	if _body != null and _base_time_scale >= 0.0:
		if what == NOTIFICATION_PAUSED:
			Engine.time_scale = _base_time_scale
		elif what == NOTIFICATION_UNPAUSED:
			_apply_time_scale()
	# A menu over the reveal: the card steps aside until play comes back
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
