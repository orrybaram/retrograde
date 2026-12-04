extends Node
class_name StationPower

## SRV-7's power. The station is dead until its core is
## cold-started (CoreHousing) - and the core is only rebooted once every piece is home and
## the ship has docked, so the wings are pieces like the others, not a switch. Until then
## every light is out and the comm dish hangs limp on its post. Power coming in while the
## player watches wakes it in order: the lights catch one by one outward from the core, and
## only then does the dish swing up, find the Sun and ping - and `woken` fires. The dock's
## lamps are not on this circuit: they run off the core's battery (PilotPad). The emergency alarms at the cuts run on their own (CutAlarm) and stop one
## by one as each piece goes home.

signal on_air  ## A live wake's dish has found the Sun and sent its ping (WakeCinematic lets go here).
signal woken  ## A live wake has run to the end: the dish is on the Sun and its ping is well out.

## How long the dish's ping is left to spread before the wake is over, s. Whatever comes next
## (UNIT-7 on the comms) holds the game, and a ping it freezes mid-screen never goes out.
const PING_WATCH := 4.0
## As the last light catches, the whole station swells warm (PULSE_TINT) over PULSE_RISE s
## and settles back over PULSE_FALL s: the power is through every section at once.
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

## Whether `gs` has the core running.
static func is_powered(gs: GameState) -> bool:
	return gs != null and gs.progress.flagged(Progress.CORE_STARTED)

## Match the game's state. `instant` (a load, a new game) snaps; a live repair wakes.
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

## The power comes in: lights one by one, then the dish comes up.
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

## The glow pulse as the last light catches: the station's own colours, warmed and let go.
func _pulse() -> void:
	var station := get_parent() as CanvasItem
	if station == null:
		return
	var t := station.create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	t.tween_property(station, "modulate", PULSE_TINT, PULSE_RISE)
	t.tween_property(station, "modulate", Color.WHITE, PULSE_FALL)
