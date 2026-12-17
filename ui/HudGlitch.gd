extends Node
class_name HudGlitch

const ROT_THRESHOLD := 0.35
const MAX_ROT := 0.7
const MAX_JITTER := 7.0
const MAX_CUTOUT := 0.9
const BLACKOUT := 0.88

const HIT_SEVERITY := 0.62
const HIT_DECAY := 3.2
const SOFT_HIT := 0.4

const NOD_STRENGTH := 0.5
const NOD_GAP_MIN := 3.0
const NOD_GAP_MAX := 7.0

var hud: Control = null
var dashboard: Control = null
var corner: Control = null

var _labels: Array[Label] = []
var _clean: Array[String] = []
var _written: Array[String] = []
var _home := Rect2()
var _corner_home := Vector2.ZERO
var _cut_left := 0.0
var _next_cut := 0.0
var _blink_left := 0.0
var _blinking := false
var _next_blink := 0.0
var _hit := 0.0
var _next_nod := 0.0
var _acute := false
var _gs: GameState = null
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	hud = get_parent() as Control
	add_to_group("screen_effects")
	EventBus.ship_respawned.connect(_on_respawned)
	EventBus.ship_damaged.connect(_on_ship_damaged)

func _on_ship_damaged(amount: float, severity: float) -> void:
	var weight := clampf(amount / Ship.DAMAGE_REFERENCE, 0.3, 1.0)
	var desperation := 1.0 + clampf(severity, 0.0, 1.0) * 0.5
	hit(HIT_SEVERITY * weight * desperation)

func hit(strength: float) -> void:
	_hit = maxf(_hit, clampf(strength * (SOFT_HIT if Settings.soft_flashes() else 1.0), 0.0, 1.0))

func severity() -> float:
	return maxf(maxf(VoidZone.shroud, _hit), baseline())

func baseline() -> float:
	return TitanInfluence.baseline_glitch(_influence())

func _influence() -> int:
	var gs := _game_state()
	return gs.titan_influence() if gs else 0

func _game_state() -> GameState:
	if not is_instance_valid(_gs):
		_gs = get_tree().get_first_node_in_group("game_state") as GameState
	return _gs

func pilot_exhausted() -> bool:
	var gs := _game_state()
	return gs != null and gs.cell.is_exhausted()

func _advance_nods(delta: float) -> void:
	if not pilot_exhausted():
		_next_nod = NOD_GAP_MIN * 0.5
		return
	_next_nod -= delta
	if _next_nod > 0.0:
		return
	hit(NOD_STRENGTH)
	_next_nod = _rng.randf_range(NOD_GAP_MIN, NOD_GAP_MAX)

func _process(delta: float) -> void:
	_bind()
	if dashboard == null:
		return

	_hit = maxf(_hit - HIT_DECAY * delta, 0.0)
	_advance_nods(delta)
	var acute := maxf(VoidZone.shroud, _hit) > 0.001
	var sev := severity()

	if not acute:
		if _acute or (sev <= 0.001 and not _pristine()):
			restore()
		if not _blinking:
			_home = _offsets()
	_acute = acute

	if sev <= 0.001:
		return

	if acute:
		_advance_cuts(delta, sev)
		_place(Vector2(_rng.randfn(0.0, 1.0), _rng.randfn(0.0, 1.0)) * MAX_JITTER * sev * sev)
	_advance_blink(delta)
	var titan := _blink_left > 0.0
	if _blinking and not titan and not acute:
		restore()
	_blinking = titan
	if _cut_left > 0.0:
		dashboard.modulate.a = 0.0
	elif titan:
		dashboard.modulate.a = _rng.randf_range(TitanInfluence.BLINK_FLICKER_MIN, 1.0)
	else:
		dashboard.modulate.a = lerpf(1.0, 0.55, sev)
	if titan and not acute:
		_place(Vector2(_rng.randf_range(-1.0, 1.0) * TitanInfluence.BLINK_TEAR_PX, 0.0))
	if corner:
		corner.modulate.a = dashboard.modulate.a
	_rot_labels(sev, titan)

func _offsets() -> Rect2:
	return Rect2(dashboard.offset_left, dashboard.offset_top,
			dashboard.offset_right - dashboard.offset_left, dashboard.offset_bottom - dashboard.offset_top)

func _place(shift: Vector2) -> void:
	var at := Rect2(_home.position + shift, _home.size)
	dashboard.offset_left = at.position.x
	dashboard.offset_top = at.position.y
	dashboard.offset_right = at.end.x
	dashboard.offset_bottom = at.end.y
	if corner:
		corner.position = _corner_home + shift

func is_titan_glitching() -> bool:
	return _blink_left > 0.0

func _pristine() -> bool:
	return _cut_left <= 0.0 and _blink_left <= 0.0 \
			and is_equal_approx(dashboard.modulate.a, 1.0) \
			and _offsets() == _home

# Deferred until the dashboard is laid out, or it snaps back to the wrong spot.
func _bind() -> void:
	if dashboard != null:
		return
	dashboard = hud.get_node_or_null("DashboardAnchor") as Control if hud else null
	if dashboard == null:
		return
	_home = _offsets()
	corner = hud.get_node_or_null("Corner") as Control
	var labels := dashboard.find_children("*", "Label", true, false)
	if corner:
		_corner_home = corner.position
		labels.append_array([hud.get("day_label"), hud.get("stores_label")])
	for node in labels:
		_labels.append(node as Label)
		_clean.append((node as Label).text)
		_written.append("")

func _advance_cuts(delta: float, sev: float) -> void:
	if _cut_left > 0.0:
		_cut_left -= delta
		return
	_next_cut -= delta
	if _next_cut > 0.0:
		return
	var severity_curve := smoothstep(0.2, 1.0, sev)
	_cut_left = _rng.randf_range(0.04, MAX_CUTOUT * severity_curve)
	_next_cut = _rng.randf_range(0.15, lerpf(4.0, 0.12, severity_curve))
	if sev >= BLACKOUT:
		_cut_left = maxf(_cut_left, _next_cut)

func _advance_blink(delta: float) -> void:
	if _blink_left > 0.0:
		_blink_left -= delta
		return
	var gap := TitanInfluence.blink_gap(_influence())
	if is_inf(gap):
		return
	_next_blink -= delta
	if _next_blink > 0.0:
		return
	_blink_left = TitanInfluence.BLINK_SEC
	var spread := TitanInfluence.BLINK_GAP_SPREAD
	_next_blink = gap * _rng.randf_range(1.0 - spread, 1.0 + spread)

func _rot_labels(sev: float, titan := false) -> void:
	var rot := smoothstep(ROT_THRESHOLD, 1.0, sev) * MAX_ROT
	if titan:
		rot = maxf(rot, TitanInfluence.BLINK_ROT)
	for i in _labels.size():
		var label := _labels[i]
		if not is_instance_valid(label):
			continue
		if label.text != _written[i]:
			_clean[i] = label.text
		if rot <= 0.0:
			continue
		var out := corrupt(_clean[i], rot, _rng)
		label.text = out
		_written[i] = out
		label.modulate = Color.WHITE.lerp(Colors.TITAN if titan else Colors.DANGER, rot * _rng.randf())

static func corrupt(text: String, amount: float, rng: RandomNumberGenerator) -> String:
	var out := ""
	for i in text.length():
		var c := text[i]
		if c != " " and rng.randf() < amount:
			out += RobotFaces.GLITCH_CHARS[rng.randi() % RobotFaces.GLITCH_CHARS.length()]
		else:
			out += c
	return out

func clear_now() -> void:
	_hit = 0.0
	restore()

func _on_respawned() -> void:
	_hit = 0.0
	restore()

func restore() -> void:
	_cut_left = 0.0
	_next_cut = 0.0
	_blink_left = 0.0
	_blinking = false
	if dashboard:
		_place(Vector2.ZERO)
		dashboard.modulate.a = 1.0
		if corner:
			corner.modulate.a = 1.0
	for i in _labels.size():
		var label := _labels[i]
		if not is_instance_valid(label):
			continue
		label.modulate = Color.WHITE
		if label.text == _written[i]:
			label.text = _clean[i]
		_written[i] = ""
