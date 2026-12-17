extends Camera2D
class_name ShipCamera

const LOOK_OUT := 0.5
const LOOK_TIME := 0.35

var original_zoom: Vector2 = Vector2.ONE
var zoom_tween: Tween = null
var looking := false
var look_held := false
var _look := 0.0

func _process(delta: float) -> void:
	if look_held or (zoom_tween and zoom_tween.is_running()):
		return
	var to := 1.0 if looking else 0.0
	if _look == to:
		return
	if original_zoom == Vector2.ONE:
		original_zoom = zoom
	_look = move_toward(_look, to, delta / LOOK_TIME)
	zoom = original_zoom * look_factor()

func look_factor() -> float:
	return pow(LOOK_OUT, smoothstep(0.0, 1.0, _look))

func rest_zoom() -> Vector2:
	return original_zoom if original_zoom != Vector2.ONE else zoom

func drop_look() -> void:
	_look = 0.0

func zoom_camera_in(target_zoom: Vector2) -> void:
	drop_look()
	if zoom_tween:
		zoom_tween.kill()
	if original_zoom == Vector2.ONE:
		original_zoom = self.zoom
	zoom_tween = create_tween()
	zoom_tween.tween_property(self, "zoom", target_zoom, 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)

func zoom_camera_out() -> void:
	drop_look()
	if zoom_tween:
		zoom_tween.kill()
	zoom_tween = create_tween()
	zoom_tween.tween_property(self, "zoom", original_zoom, 0.5).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)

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

func dev_zoom(step: float) -> void:
	if zoom_tween and zoom_tween.is_running():
		zoom_tween.kill()
	zoom *= step
	if original_zoom != Vector2.ONE:
		original_zoom *= step
