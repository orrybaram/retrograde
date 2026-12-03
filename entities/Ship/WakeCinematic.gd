extends Node
class_name WakeCinematic

## The moment SRV-7 comes alive, watched (issue #226). REBOOT CORE on the dock's console
## (LandedState) takes the controls away and the ship's camera swings off the dock to frame
## the whole station: the core clunks and catches, the lights come on section by section,
## the station swells warm, the dish swings up and pings (StationPower). Once the ping is
## out the camera comes home and the controls are handed back - while the ring is still
## spreading and before UNIT-7 comes on the comms.
##
## The action key (or ENTER / ESC) skips: the camera comes straight home. The wake itself
## is the station's and plays out regardless. Nothing here draws from RNG.rng.

signal finished

## The camera eases out to frame the station over FRAME_TIME s, and home again over
## RETURN_TIME s (SKIP_RETURN_TIME when skipped). The station fills the screen less a
## FRAME_MARGIN border, never zoomed past FRAME_ZOOM_MIN..FRAME_ZOOM_MAX.
const FRAME_TIME := 1.6
const RETURN_TIME := 1.0
const SKIP_RETURN_TIME := 0.4
const FRAME_MARGIN := 1.3
const FRAME_ZOOM_MIN := 0.3
const FRAME_ZOOM_MAX := 1.2
## How long the camera stays on the station after the dish pings, s, so the ring is seen
## leaving it.
const PING_HOLD := 1.4
## Whatever happens, the controls come back after this long, s.
const MAX_TIME := 25.0
## The skip keys are the console's too (CoreTerminal skips its reboot log with them), so a
## press this soon after the start is the tail of mashing through that log, not a skip, s.
const SKIP_GRACE := 0.4

enum Phase { FRAMING, HOLDING, RETURNING, DONE }

var phase := Phase.FRAMING
var skipped := false
## 0 on the ship, 1 on the station (eased in _apply).
var weight := 0.0

var _camera: ShipCamera
var _station: Node2D
var _lights: StationLights
var _dish: CommDish
var _home_offset := Vector2.ZERO
var _from_zoom := Vector2.ONE
var _frame_zoom := Vector2.ONE
var _clock := 0.0
var _hold := 0.0
var _return_time := RETURN_TIME

## Take over `camera` and frame `power`'s station until its dish is on the air.
func start(camera: ShipCamera, power: StationPower, home_offset := Vector2.ZERO) -> void:
	_camera = camera
	_station = power.get_parent() as Node2D
	_lights = power.get_node_or_null(power.lights) as StationLights
	_dish = power.get_node_or_null(power.dish) as CommDish
	_home_offset = home_offset
	if _camera:
		if _camera.zoom_tween:
			_camera.zoom_tween.kill()
		_from_zoom = _camera.zoom
		var view := _camera.get_viewport_rect().size if _camera.is_inside_tree() else Vector2(1280, 720)
		_frame_zoom = frame_zoom(frame_rect(_frame_points()), view)
	power.on_air.connect(_on_air)
	power.woken.connect(_on_air)
	EventBus.action_message_changed.emit(EventBus.action_prompt("SKIP"))

func is_playing() -> bool:
	return phase != Phase.DONE

## Hand control back now: the camera comes straight home.
func skip() -> void:
	if phase == Phase.DONE or phase == Phase.RETURNING:
		return
	skipped = true
	_begin_return(SKIP_RETURN_TIME)

## The dish has pinged: hold on the ring a moment, then come home.
func _on_air() -> void:
	if phase == Phase.FRAMING:
		phase = Phase.HOLDING
		_hold = PING_HOLD

func _begin_return(time: float) -> void:
	phase = Phase.RETURNING
	_return_time = time
	# Home is the zoom the ship's camera rests at in the open (ShipCamera.original_zoom),
	# where the wake was watched from before there was a cinematic.
	_from_zoom = _camera.original_zoom if _camera else _from_zoom
	EventBus.action_message_changed.emit("")

## The controls back and the camera home, for good: a state leaving early, or the end.
func stop() -> void:
	if phase == Phase.DONE:
		return
	if phase != Phase.RETURNING:
		_begin_return(0.0)
	weight = 0.0
	_apply()
	phase = Phase.DONE
	finished.emit()

func _input(event: InputEvent) -> void:
	if phase == Phase.DONE or phase == Phase.RETURNING or event.is_echo() or _clock < SKIP_GRACE:
		return
	for a: StringName in [&"action", &"ui_accept", &"ui_cancel"]:
		if event.is_action_pressed(a):
			skip()
			get_viewport().set_input_as_handled()
			return

func _process(delta: float) -> void:
	if phase == Phase.DONE:
		return
	_clock += delta
	if _clock >= MAX_TIME and phase != Phase.RETURNING:
		_begin_return(RETURN_TIME)
	match phase:
		Phase.FRAMING, Phase.HOLDING:
			weight = minf(1.0, weight + delta / FRAME_TIME)
			if phase == Phase.HOLDING:
				_hold -= delta
				if _hold <= 0.0:
					_begin_return(RETURN_TIME)
		Phase.RETURNING:
			weight = 0.0 if _return_time <= 0.0 else maxf(0.0, weight - delta / _return_time)
	_apply()
	if phase == Phase.RETURNING and weight <= 0.0:
		phase = Phase.DONE
		finished.emit()

## Put the camera where `weight` says, between the ship and the station.
func _apply() -> void:
	if _camera == null or not is_instance_valid(_camera):
		return
	var e := smoothstep(0.0, 1.0, weight)
	var target := _home_offset
	if _station and is_instance_valid(_station):
		target = frame_rect(_frame_points()).get_center() - _camera.global_position
	_camera.offset = _home_offset.lerp(target, e)
	_camera.zoom = _from_zoom.lerp(_frame_zoom, e)

## What has to be in shot: every light on the station and the dish, in world space.
func _frame_points() -> PackedVector2Array:
	var out := PackedVector2Array()
	if _lights and is_instance_valid(_lights):
		var lights_xf := _lights.global_transform
		var w := _lights.windows if not _lights.windows.is_empty() else StationLights.default_windows()
		var b := _lights.beacons if not _lights.beacons.is_empty() else StationLights.default_beacons()
		for p in w + b:
			out.append(lights_xf * p)
	if _dish and is_instance_valid(_dish):
		out.append(_dish.global_position)
	if out.is_empty() and _station and is_instance_valid(_station):
		out.append(_station.global_position)
	return out

## The box round `points`.
static func frame_rect(points: PackedVector2Array) -> Rect2:
	if points.is_empty():
		return Rect2()
	var r := Rect2(points[0], Vector2.ZERO)
	for p in points:
		r = r.expand(p)
	return r

## The zoom that fits `rect` in a `view`-sized screen with a FRAME_MARGIN border.
static func frame_zoom(rect: Rect2, view: Vector2) -> Vector2:
	var size := rect.size * FRAME_MARGIN
	var z := FRAME_ZOOM_MAX
	if size.x > 0.0:
		z = minf(z, view.x / size.x)
	if size.y > 0.0:
		z = minf(z, view.y / size.y)
	z = clampf(z, FRAME_ZOOM_MIN, FRAME_ZOOM_MAX)
	return Vector2(z, z)
