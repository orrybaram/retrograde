extends Node2D
class_name CoreHousing

const SEAT_TIME := 0.5
const CYCLE_DELAY := 0.9
const CATCH_TIME := 1.4

const AUX_DELAY := 0.8
const AUX_FLICKER := 0.45
const STRIP_INSET := Vector2(6.0, 3.5)
const STRIP_HEIGHT := 1.6
const STRIP_SPILL := 7.0
const BAY_WASH := 0.05
const SPILL_ALPHA := 0.09

const BAY := Rect2(-97.0, -20.0, 194.0, 40.0)
const SLOT_SIZE := Vector2(20.0, 12.0)
const WIDE_SIZE := Vector2(30.0, 12.0)
const SLOT_X: Array[float] = [-75.0, -43.0, -11.0, 21.0, 70.0]
const SLOT_KINK: Array[Vector2] = [
	Vector2(-3.2, -4.0), Vector2(-1.6, 7.0), Vector2(0.0, -4.0),
	Vector2(1.6, 7.0), Vector2(3.2, -4.0),
]

var started := false
var _starting := false
var _whole := false
var _lit := 0.0
var _clock := 0.0
var _aux_time := 0.0

func _ready() -> void:
	z_index = 2
	add_to_group("core_housing")
	add_to_group("sonar_listeners")
	EventBus.planets_restored.connect(refresh)
	EventBus.section_seated.connect(_on_section_seated)
	refresh.call_deferred()

func _on_section_seated(_id: String) -> void:
	var was_whole := _whole
	refresh()
	if _whole and not was_whole:
		_aux_time = AUX_DELAY

static func is_whole(gs: GameState) -> bool:
	return gs != null and gs.station_whole()

static func missing_pieces(gs: GameState) -> PackedStringArray:
	var out := PackedStringArray()
	if gs == null:
		return out
	for id in GameState.station_pieces():
		if not gs.progress.holds(Progress.SEATED_SECTIONS, id):
			out.append(Sections.label(id))
	return out

func refresh() -> void:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	_whole = is_whole(gs)
	if _starting:
		return
	started = gs != null and gs.progress.flagged(Progress.CORE_STARTED)
	_lit = 1.0 if started else 0.0
	_aux_time = 0.0
	queue_redraw()

func listens() -> bool:
	return _whole and not started and not _starting

func sonar_point() -> Vector2:
	return global_position

func on_sonar_touched(_strength := 1.0) -> void:
	if listens():
		_ring()

func is_starting() -> bool:
	return _starting

func _ring() -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	var station := get_parent() as RigidBody2D
	var velocity := station.linear_velocity if station else Vector2.ZERO
	HarvestJuice.ring(ship.get_parent() if ship else get_parent(), global_position, Color(Colors.PRIMARY_DIM, 0.8), 90.0, velocity)

func reboot() -> bool:
	if not listens():
		return false
	cold_start()
	return true

func cold_start() -> void:
	_starting = true
	await get_tree().create_timer(SEAT_TIME, false).timeout
	Mount.clunk(self)
	await get_tree().create_timer(CYCLE_DELAY, false).timeout
	Sfx.play(&"core_start")
	var catch := create_tween()
	catch.tween_property(self, "_lit", 1.0, CATCH_TIME)
	await catch.finished
	started = true
	_starting = false
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs:
		gs.progress.flag(Progress.CORE_STARTED)
	EventBus.core_started.emit()
	var power := get_parent().get_node_or_null("StationPower") as StationPower
	if power:
		await power.woken
	if wakes_guide(gs):
		RobotRadio.wake_guide()
	else:
		RobotRadio.guide_awake = true
		RobotRadio.request(RobotRadio.MSG_CORE_RESTORED)

static func wakes_guide(gs: GameState) -> bool:
	if RobotRadio.guide_awake:
		return false
	return gs == null or not gs.progress.flagged(Progress.STORM_HIT)

func _process(delta: float) -> void:
	_clock += delta
	if _aux_time > 0.0:
		_aux_time = maxf(0.0, _aux_time - delta)
	if _whole or _lit > 0.0:
		queue_redraw()

func aux_level() -> float:
	if not _whole:
		return 0.0
	if _aux_time <= 0.0:
		return 1.0
	if _aux_time < AUX_FLICKER:
		return 1.0 if fmod(_aux_time, 0.1) < 0.05 else 0.12
	return 0.0

func _slot_light() -> Array[float]:
	var out: Array[float] = []
	out.resize(SLOT_X.size())
	out.fill(0.0)
	if _lit <= 0.0:
		return out
	for i in out.size():
		var t := clampf((_lit - i * 0.09) * 2.2, 0.0, 1.0)
		var steady := t >= 1.0 or fmod(_clock * 7.0 + i, 1.0) > 0.45
		out[i] = t * (0.85 + 0.15 * sin(_clock * 1.7)) if steady else t * 0.3
	return out

func _draw() -> void:
	draw_rect(BAY, Colors.HULL_DARK)
	draw_rect(BAY.grow(-2.0), Colors.SPACE_BG)
	if _lit > 0.0:
		draw_rect(BAY.grow(8.0), Color(Colors.SUN, 0.05 * _lit))
	_draw_aux(aux_level())
	var light := _slot_light()
	for i in SLOT_X.size():
		var size := WIDE_SIZE if i == SLOT_X.size() - 1 else SLOT_SIZE
		var at := Vector2(SLOT_X[i], 0.0) + SLOT_KINK[i]
		_draw_slot(Rect2(at - size * 0.5, size), light[i])

func _draw_aux(a: float) -> void:
	if a <= 0.0:
		return
	var inner := BAY.grow(-2.0)
	draw_rect(inner, Color(Colors.SUN, BAY_WASH * a))
	var x := BAY.position.x + STRIP_INSET.x
	var w := BAY.size.x - STRIP_INSET.x * 2.0
	var top := BAY.position.y + STRIP_INSET.y
	var bottom := BAY.end.y - STRIP_INSET.y - STRIP_HEIGHT
	draw_rect(Rect2(x, top, w, STRIP_SPILL), Color(Colors.SUN, SPILL_ALPHA * a))
	draw_rect(Rect2(x, bottom + STRIP_HEIGHT - STRIP_SPILL, w, STRIP_SPILL), Color(Colors.SUN, SPILL_ALPHA * a))
	draw_rect(Rect2(x, top, w, STRIP_HEIGHT), Color(Colors.SUN, 0.9 * a))
	draw_rect(Rect2(x, bottom, w, STRIP_HEIGHT), Color(Colors.SUN, 0.9 * a))

func _draw_slot(r: Rect2, a: float) -> void:
	if a <= 0.0:
		draw_rect(r, Colors.SPACE_BG)
		return
	draw_rect(r.grow(4.0), Color(Colors.SUN, 0.08 * a))
	draw_rect(r.grow(1.5), Color(Colors.SUN, 0.2 * a))
	draw_rect(r, Color(Colors.SUN, 0.9 * a))
