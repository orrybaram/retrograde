extends RefCounted
class_name Rest

## Resting in a berth: the one way a day ends in play while the clone lives. Offered as
## REST on the port's dialogue, SRV-7's core console and a Gate's terminal; the docked
## state runs it. The pilot sleeps where the ship sits:
##
##   (prologue DAY_1 to DAY_3: roll call on the crew channel, and on the night before
##    MOSS's carrier comes, word that it is due: RollCall) ->
##   fade to black -> the prologue moves on if its job is done (Progress.advance_after_rest) ->
##     Calendar.end_day() (bodies placed, the ship carried with its dock,
##     then day_started) -> save -> `DAY NNN` typed in the dark -> wake from black
##
## The ship never leaves its berth: Calendar carries it with whatever it is docked to
## before the new day is announced (Ship.ride_day), so the encounter field rebuilds round
## where it now is. The save comes after the day has started, so it holds the new day and
## everything that ticked with it. Nothing here draws from RNG.rng.
##
## Main supplies the dark and the beat (`_fade_to_black`, `play_day_beat`,
## `_wake_from_black`); without it (tests) the day still ends and nothing is shown.

## How long the screen takes to go dark, and how long it holds before the day turns.
const FADE_OUT := 0.45
const DARK_HOLD := 0.3

## A rest is already under way: the day ends once, however many times REST is pressed.
static var _resting := false


static func is_resting() -> bool:
	return _resting


## A new game or a load starts awake. A rest cut off mid-way (its screen freed before the
## fade finished) never reaches its end, and would otherwise hold REST and lift-off shut.
static func clear() -> void:
	_resting = false


## Sleep in the berth and wake on the next day. `screen` shows it (Main, found by its
## group, when null); `save` is (gs, ship) -> void, Save.save by default, when there is a
## GameState to save.
static func run(ship: Ship, screen: Object = null, save := Callable()) -> void:
	if _resting or ship == null or not ship.is_inside_tree():
		return
	_resting = true
	var tree := ship.get_tree()
	# Roll call plays in the berth, before the dark, so the chatter log can be read
	await RollCall.run(tree, func() -> bool: return _resting)
	if not _resting or not is_instance_valid(ship) or not ship.is_inside_tree():
		_resting = false
		return  # a new game or a load cut it off
	var main: Object = screen if screen else tree.get_first_node_in_group("main")
	if main and main.has_method("_fade_to_black"):
		await main._fade_to_black(FADE_OUT)
	if main:
		await tree.create_timer(DARK_HOLD, true, false, true).timeout
	# Before the day turns, so the new day starts on the new stage
	var gs := tree.get_first_node_in_group("game_state") as GameState
	if gs:
		gs.progress.advance_after_rest()
	Calendar.end_day()
	if is_instance_valid(ship):
		ship.drive.fill()  # a night is long enough for a full recharge
	_persist(ship, save)
	if main and main.has_method("play_day_beat"):
		await main.play_day_beat(Calendar.day)
	if main and main.has_method("_wake_from_black"):
		await main._wake_from_black()
	_resting = false


static func _persist(ship: Ship, save: Callable) -> void:
	if not is_instance_valid(ship) or not ship.is_inside_tree():
		return
	var gs := ship.get_tree().get_first_node_in_group("game_state") as GameState
	if gs == null:
		return
	if save.is_valid():
		save.call(gs, ship)
	else:
		Save.save(gs, ship)
