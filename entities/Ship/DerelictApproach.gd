extends Node
class_name DerelictApproach

## The first flight up to a big derelict, watched (issue #281). FlyingState takes the
## controls away and limits the ship to speed_limit(), which comes down to DRIFT over a set
## distance however fast it came in. Meanwhile the camera creeps back until the whole hull
## and the ship are in shot, then comes home.
##
## It starts with the ship closing on a hull between START_GAP and MIN_GAP off it (in_reach):
## a ship put down nearer than that (a load, coming back out of the breach) never sets it off.
## Once a save per derelict (Progress.SEEN_DERELICTS), and never for one already boarded.
##
## The action key (or ENTER / ESC) skips: the camera comes straight home. The braking always
## runs to its end. Nothing here draws from RNG.rng.

signal finished

## How far off the hull it starts, and the nearest it still can, px.
const START_GAP := 800.0
const MIN_GAP := 500.0
## The braking is done this far off the hull, px, and in no more than BRAKE_TIME_MAX s.
const BRAKED_GAP := 350.0
const BRAKE_TIME_MAX := 3.0
## The speed the ship is left with, px/s. A ship already slower keeps its own.
const DRIFT := 40.0
## The camera creeps out over OUT_TIME s and home over RETURN_TIME s (SKIP_RETURN_TIME
## when skipped).
const OUT_TIME := 4.2
const RETURN_TIME := 0.8
const SKIP_RETURN_TIME := 0.4
## The shot: the hull and the ship, with this border.
const FRAME_MARGIN := 1.1
## The left of the screen kept clear of the shot: the scope and its gauges are there, px.
const GAUGE_ROOM := 270.0
const ZOOM_MIN := 0.2
## A ship this far off the hull was jumped away (a warp, the dev panel): the scene is over.
const LOST_GAP := 1500.0
## No part of the hull is further than this from the derelict's middle, px.
const HULL_REACH := 1300.0
## A press this soon is a ping the pilot was already tapping, not a skip, s.
const SKIP_GRACE := 0.4

var skipped := false
## Seconds since it began.
var clock := 0.0

var _camera: ShipCamera
var _derelict: BigDerelict
var _home_offset := Vector2.ZERO
var _home_zoom := Vector2.ONE
var _from_speed := 0.0
var _decel := 0.0
var _brake_clock := 0.0
var _weight := 0.0
## The weight the camera comes home from, and how long it has been coming; -1 is not yet.
var _return_from := 1.0
var _return_clock := -1.0
var _done := false

## The derelict a ship at `at` moving at `velocity` should be shown now, or null.
static func due(tree: SceneTree, at: Vector2, velocity: Vector2) -> BigDerelict:
	var gs := tree.get_first_node_in_group("game_state") as GameState
	if gs == null:
		return null
	for node in tree.get_nodes_in_group("big_derelicts"):
		var d := node as BigDerelict
		if d and d.can_process() and not d.is_boarded() \
				and not gs.progress.holds(Progress.SEEN_DERELICTS, d.key) and in_reach(d, at, velocity):
			return d
	return null

## Whether a ship at `at` is closing on `d` and is between MIN_GAP and START_GAP off its hull.
static func in_reach(d: BigDerelict, at: Vector2, velocity: Vector2) -> bool:
	# Cheap first: nowhere near it
	if at.distance_to(d.global_position) > START_GAP + HULL_REACH:
		return false
	var near := nearest_on_hull(d, at)
	var gap := at.distance_to(near)
	return gap <= START_GAP and gap >= MIN_GAP and velocity.dot(near - at) > 0.0

## The point of `d`'s hull nearest `at`, global.
static func nearest_on_hull(d: BigDerelict, at: Vector2) -> Vector2:
	var local := d.to_local(at)
	var best := Vector2.ZERO
	var best_dist := INF
	for i in BigDerelict.HULL.size():
		var p := Geometry2D.get_closest_point_to_segment(local, BigDerelict.HULL[i],
			BigDerelict.HULL[(i + 1) % BigDerelict.HULL.size()])
		var dist := local.distance_squared_to(p)
		if dist < best_dist:
			best_dist = dist
			best = p
	return d.to_global(best)

## How hard a ship at `speed`, `gap` px off the hull, has to brake, px/s².
static func braking(speed: float, gap: float) -> float:
	if speed <= DRIFT:
		return 0.0
	var room := maxf(gap - BRAKED_GAP, 1.0)
	return maxf((speed * speed - DRIFT * DRIFT) / (2.0 * room), (speed - DRIFT) / BRAKE_TIME_MAX)

## Take over `camera` (the ship's, so the ship is where it is) and mark `derelict` seen.
func start(camera: ShipCamera, derelict: BigDerelict, speed: float, home_offset := Vector2.ZERO) -> void:
	_camera = camera
	_derelict = derelict
	_home_offset = home_offset
	_from_speed = speed
	if _camera:
		# A zoom still easing (just undocked, a harvest just done) has its end as home
		if _camera.zoom_tween:
			_camera.zoom_tween.kill()
		_home_zoom = _camera.original_zoom if _camera.original_zoom != Vector2.ONE else _camera.zoom
		_decel = braking(speed, _camera.global_position.distance_to(nearest_on_hull(derelict, _camera.global_position)))
	var gs := derelict.get_tree().get_first_node_in_group("game_state") as GameState
	if gs:
		gs.progress.mark(Progress.SEEN_DERELICTS, derelict.key)
	EventBus.planets_restored.connect(stop)
	EventBus.action_message_changed.emit(EventBus.action_prompt("SKIP"))

func is_playing() -> bool:
	return not _done

func is_braking() -> bool:
	return speed_limit() > DRIFT

## The fastest the ship may go now, px/s.
func speed_limit() -> float:
	return maxf(DRIFT, _from_speed - _decel * _brake_clock)

## One physics step of braking.
func brake(dt: float) -> void:
	_brake_clock += dt

## Hand control back: the camera comes straight home, once the braking is done.
func skip() -> void:
	if _done or _return_clock >= 0.0:
		return
	skipped = true
	_begin_return()

func _begin_return() -> void:
	_return_from = _weight
	_return_clock = 0.0
	EventBus.action_message_changed.emit("")

## Over at once, the camera home: the ship's state leaving, a load, a jump away.
func stop() -> void:
	if _done:
		return
	if _return_clock < 0.0:
		EventBus.action_message_changed.emit("")
	_weight = 0.0
	_apply()
	_done = true
	finished.emit()

func _input(event: InputEvent) -> void:
	if _done or _return_clock >= 0.0 or event.is_echo() or clock < SKIP_GRACE:
		return
	for a: StringName in [&"action", &"ui_accept", &"ui_cancel"]:
		if event.is_action_pressed(a):
			skip()
			get_viewport().set_input_as_handled()
			return

func _process(delta: float) -> void:
	if _done:
		return
	if not is_instance_valid(_derelict) or not is_instance_valid(_camera) \
			or _camera.global_position.distance_to(nearest_on_hull(_derelict, _camera.global_position)) > LOST_GAP:
		stop()
		return
	clock += delta
	if _return_clock < 0.0:
		_weight = smoothstep(0.0, 1.0, minf(1.0, clock / OUT_TIME))
		if clock >= OUT_TIME:
			_begin_return()
	else:
		_return_clock += delta
		var time := SKIP_RETURN_TIME if skipped else RETURN_TIME
		_weight = _return_from * (1.0 - smoothstep(0.0, 1.0, minf(1.0, _return_clock / time)))
	_apply()
	if _return_clock >= 0.0 and _weight <= 0.0 and not is_braking():
		stop()

## Put the camera where `_weight` says, between the ship and the whole shot.
func _apply() -> void:
	if not is_instance_valid(_camera):
		return
	var offset := _home_offset
	var zoom := _home_zoom
	if _weight > 0.0 and is_instance_valid(_derelict):
		var rect := frame_rect(_derelict, _camera.global_position)
		var room := _camera.get_viewport_rect().size - Vector2(GAUGE_ROOM, 0.0)
		var framed := frame_zoom(rect, room, _home_zoom.x)
		# Half the gauges' room to the left puts the shot in the middle of what is left
		var middle := rect.get_center() - Vector2(GAUGE_ROOM * 0.5 / framed.x, 0.0)
		offset = _home_offset.lerp(middle - _camera.global_position, _weight)
		zoom = _home_zoom.lerp(framed, _weight)
	_camera.offset = offset
	_camera.zoom = zoom

## The box round `d`, its panels and antenna too, and a ship at `at`, global.
static func frame_rect(d: BigDerelict, at: Vector2) -> Rect2:
	var r := Rect2(at, Vector2.ZERO)
	var box := BigDerelict.LOOKS
	for p: Vector2 in [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]:
		r = r.expand(d.to_global(p))
	return r

## The zoom that fits `rect` in a `view`-sized screen with a FRAME_MARGIN border, never
## closer than `home`.
static func frame_zoom(rect: Rect2, view: Vector2, home: float) -> Vector2:
	var size := rect.size * FRAME_MARGIN
	var z := home
	if size.x > 0.0:
		z = minf(z, view.x / size.x)
	if size.y > 0.0:
		z = minf(z, view.y / size.y)
	z = clampf(z, minf(ZOOM_MIN, home), home)
	return Vector2(z, z)
