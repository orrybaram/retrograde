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
		original_zoom = self.zoom
	zoom_tween = create_tween()
	zoom_tween.tween_property(self, "zoom", target_zoom, 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)

func zoom_camera_out() -> void:
	if zoom_tween:
		zoom_tween.kill()
	zoom_tween = create_tween()
	zoom_tween.tween_property(self, "zoom", original_zoom, 0.5).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)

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
