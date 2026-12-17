extends Node
class_name VoidGlitch

var target: Control = null

var _anchor := Vector2.ZERO
var _clean := {}
var _written := {}
var _tint := {}
var _cut_left := 0.0
var _next_cut := 0.0
var _dirty := false
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	name = "VoidGlitch"
	_rng.randomize()
	target = get_parent() as Control
	add_to_group("screen_effects")
	if target:
		_anchor = target.position

func _process(delta: float) -> void:
	if target == null:
		return
	var sev := VoidZone.shroud
	if sev <= 0.001:
		if _dirty:
			clear_now()
		_anchor = target.position
		return
	_dirty = true
	_advance_cuts(delta, sev)
	target.position = _anchor + Vector2(_rng.randfn(0.0, 1.0), _rng.randfn(0.0, 1.0)) * HudGlitch.MAX_JITTER * sev * sev
	target.modulate.a = 0.0 if _cut_left > 0.0 else lerpf(1.0, 0.55, sev)
	_rot_labels(sev)

func clear_now() -> void:
	_cut_left = 0.0
	_next_cut = 0.0
	_dirty = false
	if target == null:
		return
	target.position = _anchor
	target.modulate.a = 1.0
	for label in _clean.keys():
		if not is_instance_valid(label):
			continue
		label.modulate = _tint.get(label, Color.WHITE)
		if label.text == _written.get(label, ""):
			label.text = _clean[label]
	_clean.clear()
	_written.clear()
	_tint.clear()

func _advance_cuts(delta: float, sev: float) -> void:
	if _cut_left > 0.0:
		_cut_left -= delta
		return
	_next_cut -= delta
	if _next_cut > 0.0:
		return
	var severity_curve := smoothstep(0.2, 1.0, sev)
	_cut_left = _rng.randf_range(0.04, HudGlitch.MAX_CUTOUT * severity_curve)
	_next_cut = _rng.randf_range(0.15, lerpf(4.0, 0.12, severity_curve))
	if sev >= HudGlitch.BLACKOUT:
		_cut_left = maxf(_cut_left, _next_cut)

func _rot_labels(sev: float) -> void:
	var rot := smoothstep(HudGlitch.ROT_THRESHOLD, 1.0, sev) * HudGlitch.MAX_ROT
	for node in target.find_children("*", "Label", true, false):
		var label := node as Label
		if not _tint.has(label):
			_tint[label] = label.modulate
		if label.text != _written.get(label, "\u0000"):
			_clean[label] = label.text
		if rot <= 0.0:
			continue
		var out := HudGlitch.corrupt(_clean[label], rot, _rng)
		label.text = out
		_written[label] = out
		label.modulate = _tint[label] * Colors.PRIMARY.lerp(Colors.DANGER, rot * _rng.randf())
