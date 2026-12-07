extends Camera2D
class_name ShipCamera

## Camera2D extension with smooth zoom-in / zoom-out via tweens.
## States own the zoom level (e.g., LandedState calls zoom_camera_in on dock).

var original_zoom: Vector2 = Vector2.ONE
var zoom_tween: Tween = null

func zoom_camera_in(target_zoom: Vector2) -> void:
	if zoom_tween:
		zoom_tween.kill()
	if original_zoom == Vector2.ONE:
		original_zoom = self.zoom / _outlook
	_outlook = 1.0
	zoom_tween = create_tween()
	zoom_tween.tween_property(self, "zoom", target_zoom, 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)

func zoom_camera_out() -> void:
	if zoom_tween:
		zoom_tween.kill()
	_outlook = 1.0
	zoom_tween = create_tween()
	zoom_tween.tween_property(self, "zoom", original_zoom, 0.5).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)

## A pull-back on top of whatever zoom the states set, eased toward what was last asked for
## (request_outlook: PlanetDescent frames a descent planet's face this way). It only runs in
## free flight: while a zoom tween plays, or when anything else has set the zoom itself (a
## cinematic, a reveal), it is dropped at once so their zoom is never scaled; and it lets go
## on its own when the asking stops.
const OUTLOOK_RATE := 1.2
var _outlook := 1.0
var _outlook_target := 1.0
var _outlook_frame := -100
## The zoom as this last left it: anything else is someone else's write.
var _outlook_zoom := Vector2.ZERO

## Ask for the zoom to sit at `factor` of the flight zoom; ask every physics step to keep it.
func request_outlook(factor: float) -> void:
	_outlook_target = factor
	_outlook_frame = Engine.get_physics_frames()

## The zoom the states set, without the pull-back.
func flight_zoom() -> float:
	return zoom.x / _outlook

## Dev builds: 1 zooms out, 2 zooms in, a step at a time, on top of whatever the states set
## (the zoom they return to scales with it).
const DEV_ZOOM_STEP := 1.25

func _unhandled_key_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var step := 0.0
	match key.keycode:
		KEY_1:
			step = 1.0 / DEV_ZOOM_STEP
		KEY_2:
			step = DEV_ZOOM_STEP
		_:
			return
	dev_zoom(step)
	get_viewport().set_input_as_handled()

## Scale the zoom by `step` for good: now, and where zoom_camera_out returns to.
func dev_zoom(step: float) -> void:
	if zoom_tween and zoom_tween.is_running():
		zoom_tween.kill()
	zoom *= step
	if original_zoom != Vector2.ONE:
		original_zoom *= step
	_outlook_zoom = zoom

func _process(dt: float) -> void:
	if (zoom_tween and zoom_tween.is_running()) or (_outlook != 1.0 and zoom != _outlook_zoom):
		_outlook = 1.0
		return
	var target := _outlook_target if Engine.get_physics_frames() - _outlook_frame <= 2 else 1.0
	var next := lerpf(_outlook, target, 1.0 - exp(-OUTLOOK_RATE * dt))
	if absf(next - 1.0) < 0.001 and is_equal_approx(target, 1.0):
		next = 1.0
	if is_equal_approx(next, _outlook):
		return
	zoom = zoom / _outlook * next
	_outlook = next
	_outlook_zoom = zoom
