extends CornerCue
class_name LogCue

const TEXT := &"HUD_LOG_UPDATED"
const HOLD := 4.5
const FADE_TIME := 0.8

var _pending := false


func _ready() -> void:
	super()
	name = "LogCue"
	add_to_group("log_cue")
	EventBus.ship_log_written.connect(func(_entry: Dictionary, cue: bool) -> void:
		if cue:
			_pending = true)


func clear_now() -> void:
	super()
	_pending = false


func is_showing() -> bool:
	return _age >= 0.0


func is_pending() -> bool:
	return _pending


static func full_text() -> String:
	return "%s\n[%s]" % [Loc.t(TEXT), Controls.label(&"open_log")]


func _process(dt: float) -> void:
	var log_ui := get_tree().get_first_node_in_group("log_ui") as Control
	if log_ui and log_ui.visible:
		clear_now()
		return
	if not _can_show():
		visible = false
		return
	if _pending:
		_pending = false
		_age = 0.0
		Sfx.play("log_cue")
	if _age < 0.0:
		visible = false
		return
	_age += dt
	var line := full_text()
	var typed_for := KeyPrompt.length_of(line) / TYPE_RATE
	var gone_at := typed_for + HOLD + FADE_TIME
	if _age >= gone_at:
		_age = -1.0
		visible = false
		return
	modulate.a = clampf((gone_at - _age) / FADE_TIME, 0.0, 1.0)
	_show(line)
