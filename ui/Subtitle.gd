extends PanelContainer
class_name Subtitle

## One line under the picture on the ride home (RideHome) and out of the dark before it: who,
## in their own colour, and what they say, typed out in their voice. It looks like the crew's
## chatter (CrewLog), but is no channel: it shows what it is told and nothing is logged.
##
## UNIT-7 has no name here and speaks its own script, in its own beeps, as on the radio (RadioPanel).

const CHARS_PER_SECOND := 40.0
const FADE := 0.4
const PAD := Vector2(14.0, 6.0)
const BACKING := 0.6
const UNIT_VOICE_EVERY := 0.05

var _label: RichTextLabel
var _who := ""
var _left := 0.0
var _shown := 0.0
var _voice := 0.0
var _script: Font
var _beeper: RobotBeeper
## Its own dice, for the lilt. Never RNG.rng.
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(Colors.SPACE, BACKING)
	box.content_margin_left = PAD.x
	box.content_margin_right = PAD.x
	box.content_margin_top = PAD.y
	box.content_margin_bottom = PAD.y
	add_theme_stylebox_override("panel", box)
	_label = TerminalScreen.prose(TerminalScreen.SMALL)
	_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	add_child(_label)
	_script = load(RadioPanel.ALIEN_FONT) as Font
	_beeper = RobotBeeper.new()
	add_child(_beeper)
	visible = false


## `who` says `what`, up for `seconds`.
func say(who: String, what: String, seconds: float) -> void:
	_who = who
	if _is_robot():
		_label.add_theme_font_override("normal_font", _script)
		_label.add_theme_font_size_override("normal_font_size", RadioPanel.ALIEN_SIZE)
		_label.text = "[color=#%s]%s[/color]" % [Colors.hex(Colors.PRIMARY), what]
		_shown = 0.0
	else:
		_label.remove_theme_font_override("normal_font")
		_label.add_theme_font_size_override("normal_font_size", TerminalScreen.SMALL)
		_label.text = "[color=#%s]%s[/color]  [color=#%s]%s[/color]" \
				% [Colors.hex(CrewChannel.callsign_color(who)), who, Colors.hex(Colors.CREAM_SOFT), what]
		_shown = who.length() + 2.0
	# Narrower or wider than the last line: grow again from the middle
	offset_left = 0.0
	offset_right = 0.0
	_label.visible_characters = int(_shown)
	_left = seconds
	_voice = 0.0
	modulate.a = 1.0
	visible = true


func _is_robot() -> bool:
	return _who == RobotRadio.SPEAKER_NAME


func text() -> String:
	return _label.get_parsed_text() if visible else ""


func hush() -> void:
	visible = false


func _process(dt: float) -> void:
	if not visible:
		return
	_left -= dt
	if _left <= 0.0:
		visible = false
		return
	modulate.a = clampf(_left / FADE, 0.0, 1.0)
	var total := _label.get_total_character_count()
	if _shown >= total:
		return
	_shown = minf(_shown + CHARS_PER_SECOND * dt, total)
	_label.visible_characters = int(_shown)
	_voice -= dt
	if _voice <= 0.0:
		_voice = CrewLog.VOICE_EVERY.get(_who, UNIT_VOICE_EVERY)
		if _is_robot():
			_beeper.blip(&"worried", false)
		else:
			CrewLog.speak(_who, _rng.randf())
