extends Node
class_name WakeCinematic

signal finished

const FRAME_TIME := 1.6
const RETURN_TIME := 1.0
const SKIP_RETURN_TIME := 0.4
const FRAME_MARGIN := 1.3
const FRAME_ZOOM_MIN := 0.3
const FRAME_ZOOM_MAX := 1.2
const PING_HOLD := 1.4
const MAX_TIME := 25.0
const SKIP_GRACE := 0.4

enum Phase { FRAMING, HOLDING, RETURNING, DONE }

var phase := Phase.FRAMING
var skipped := false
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
	EventBus.action_message_changed.emit(EventBus.action_prompt(Loc.t(&"PROMPT_SKIP")))

func is_playing() -> bool:
	return phase != Phase.DONE

func skip() -> void:
	if phase == Phase.DONE or phase == Phase.RETURNING:
		return
	skipped = true
	_begin_return(SKIP_RETURN_TIME)

func _on_air() -> void:
	if phase == Phase.FRAMING:
		phase = Phase.HOLDING
		_hold = PING_HOLD

func _begin_return(time: float) -> void:
	phase = Phase.RETURNING
	_return_time = time
	_from_zoom = _camera.original_zoom if _camera else _from_zoom
	EventBus.action_message_changed.emit("")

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

func _apply() -> void:
	if _camera == null or not is_instance_valid(_camera):
		return
	var e := smoothstep(0.0, 1.0, weight)
	var target := _home_offset
	if _station and is_instance_valid(_station):
		target = frame_rect(_frame_points()).get_center() - _camera.global_position
	_camera.offset = _home_offset.lerp(target, e)
	_camera.zoom = _from_zoom.lerp(_frame_zoom, e)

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

static func frame_rect(points: PackedVector2Array) -> Rect2:
	if points.is_empty():
		return Rect2()
	var r := Rect2(points[0], Vector2.ZERO)
	for p in points:
		r = r.expand(p)
	return r

static func frame_zoom(rect: Rect2, view: Vector2) -> Vector2:
	var size := rect.size * FRAME_MARGIN
	var z := FRAME_ZOOM_MAX
	if size.x > 0.0:
		z = minf(z, view.x / size.x)
	if size.y > 0.0:
		z = minf(z, view.y / size.y)
	z = clampf(z, FRAME_ZOOM_MIN, FRAME_ZOOM_MAX)
	return Vector2(z, z)
