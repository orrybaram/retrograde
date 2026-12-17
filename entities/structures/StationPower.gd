extends Node
class_name StationPower

signal on_air
signal woken

const PING_WATCH := 4.0
const PULSE_TINT := Color(1.35, 1.25, 1.05)
const PULSE_RISE := 0.25
const PULSE_FALL := 0.9

@export var lights: NodePath
@export var dish: NodePath

var powered := false

func _ready() -> void:
	add_to_group("station_power")
	EventBus.planets_restored.connect(refresh)
	EventBus.core_started.connect(func() -> void: refresh(false))
	refresh.call_deferred()

static func is_powered(gs: GameState) -> bool:
	return gs != null and gs.progress.flagged(Progress.CORE_STARTED)

func refresh(instant := true) -> void:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	_apply(is_powered(gs), instant)

func _apply(on: bool, instant: bool) -> void:
	var changed := on != powered
	powered = on
	var l := get_node_or_null(lights) as StationLights
	var d := get_node_or_null(dish) as CommDish
	if on and changed and not instant and l:
		_wake(l, d)
		return
	if l and (changed or instant):
		l.set_lit(on)
	if d:
		d.limp = not on
		if instant:
			d.cancel_wake()

func _wake(l: StationLights, d: CommDish) -> void:
	l.set_lit(true, false)
	await l.woken
	if not powered:
		return
	_pulse()
	if d:
		d.limp = false
		await d.settled
		Sfx.play(&"on_air")
		on_air.emit()
		await get_tree().create_timer(PING_WATCH, false).timeout
		if not powered:
			return
	woken.emit()

func _pulse() -> void:
	var station := get_parent() as CanvasItem
	if station == null:
		return
	var t := station.create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	t.tween_property(station, "modulate", PULSE_TINT, PULSE_RISE)
	t.tween_property(station, "modulate", Color.WHITE, PULSE_FALL)
