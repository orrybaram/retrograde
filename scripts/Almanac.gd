extends Node

## What the sky does on which day (autoload). Every orbit is a pure function of the day
## (Calendar), so a sky event is a question about a day, never something to wait for: ask
## `happens_on(event, day)` for any day, past or future, and `next_day(event)` for a
## forecast.
##
## The five planets that orbit the Sun follow Kepler's third law (period squared goes with
## distance cubed): HomeSystem.tscn periods 8, 15, 27, 50, 91 at 50000, 76028, 112500,
## 169651, 252893, each run OrbitalMotion.DAY_SLOWDOWN = 12 times slower. Their angles are
## solved so all five stand on one exact line on ALIGNMENT_DAY, with Veld still where it
## always started on day 1. The periods share almost nothing, so the exact layout only
## comes round again after 5,896,800 days: the alignment happens once in a game.
## - GRAND_ALIGNMENT: all five on one line out from the Sun, on ALIGNMENT_DAY. A line out
##   from the Sun is each outer planet's closest pass by each inner one, so that day is the
##   middle of a retrograde for every pair (Calendar.is_retrograde). The longest is Crom and
##   Veld, each seen from the other: about four months, days 91 to 206.
## - METEOR_SHOWER: the shower that ends the prologue, due SHOWER_STAGE stages in (two past
##   DAY_4: day 6 if the pilot does each stage's job in a day), whatever the calendar says, and
##   only while the story is still in its prologue: not made of the planets, and it never comes
##   round again. Roll call reads it as the forecast (RollCall). The storm left day 3 (#290)
##   and has no stage of its own yet, so it is a later, unplaced day: while the story sits on
##   DAY_4 it stays two days off.
##
## A new game starts on day 1 by restoring the count (Calendar.restore), and a load does the
## same, so neither starts a day: `sky_event_began` is only emitted for an event a day turns
## into (a rest). Anything that has to look right on a loaded event day asks `happens_on`
## when it loads.
##
## Names no class, like Calendar: it finds the planets through the "planets" group.

enum Event { GRAND_ALIGNMENT, METEOR_SHOWER }

## The bodies in the line, by Planet.save_key() (the Sun is a Planet, so it leads each key).
const LINE_BODIES: Array[String] = [
	"Sun/TERRA-0", "Sun/Roke", "Sun/Sonder", "Sun/Crom", "Sun/Veld"]
## How far off one line, in radians, still counts. The lines are exact by construction; this
## only absorbs the rounding in the scene's angles, and is far too tight for any other day.
const LINE_TOLERANCE := 0.05
## The one day the five stand in line: HomeSystem.tscn's angles are solved for it.
const ALIGNMENT_DAY := 150
const PLANET_GROUP := &"planets"
## The prologue stage the meteor shower is due on, by its number (this names no class): two
## past Progress.Stage.DAY_4 (3), a stage not written yet.
const SHOWER_STAGE := 5

## Test seam: when set, answers whether the story is in its prologue instead of the
## GameState's ledger (found by group: this autoload names no class).
var prologue_probe := Callable()


func _ready() -> void:
	EventBus.day_started.connect(_on_day_started)


## The five planets of the line, or an empty array when any is missing (no HomeSystem).
func line_bodies() -> Array:
	if not is_inside_tree():
		return []
	var by_key := {}
	for planet in get_tree().get_nodes_in_group(PLANET_GROUP):
		if planet.has_method("save_key"):
			by_key[planet.save_key()] = planet
	var bodies := []
	for key in LINE_BODIES:
		if not by_key.has(key):
			return []
		bodies.append(by_key[key])
	return bodies


## True when `event` happens on `on_day` (today by default).
func happens_on(event: Event, on_day: int = -1) -> bool:
	var d := Calendar.day if on_day < 0 else on_day
	if event == Event.METEOR_SHOWER:
		return _shower_on(d)
	return _happens(event, line_bodies(), d)


## Every event on `on_day` (today by default), in Event order.
func events_on(on_day: int = -1) -> Array[Event]:
	var bodies := line_bodies()
	var d := Calendar.day if on_day < 0 else on_day
	var out: Array[Event] = []
	for event: Event in Event.values():
		var hit := _shower_on(d) if event == Event.METEOR_SHOWER else _happens(event, bodies, d)
		if hit:
			out.append(event)
	return out


## The first day, `from_day` or later (today by default), that `event` happens on. -1
## without the planets.
func next_day(event: Event, from_day: int = -1) -> int:
	var start := Calendar.day if from_day < 0 else from_day
	if event == Event.METEOR_SHOWER:
		var due := _shower_day()
		return due if due >= start else -1
	var bodies := line_bodies()
	if bodies.is_empty():
		return -1
	for d in range(start, start + Calendar.cycle_of(bodies)):
		if _happens(event, bodies, d):
			return d
	return -1


## Days until the sky over HomeSystem repeats exactly (Calendar.cycle_of the line planets).
## 0 without the planets, or when it doesn't repeat within Calendar.MAX_LOOKAHEAD: the
## Kepler periods only come round together after millions of days.
func cycle_length() -> int:
	var bodies := line_bodies()
	if bodies.is_empty():
		return 0
	var cycle := Calendar.cycle_of(bodies)
	return 0 if cycle >= Calendar.MAX_LOOKAHEAD else cycle


## The name the dev panel and logs use for `event`.
static func event_name(event: Event) -> String:
	return Event.keys()[event]


## Days from today until the prologue's shower (0 on the day), or -1 when none is due.
func days_until_shower() -> int:
	var next := next_day(Event.METEOR_SHOWER)
	return next - Calendar.day if next > 0 else -1


## Whether the story is still in its prologue (the GameState's ledger), when the shower is due.
func in_prologue() -> bool:
	if prologue_probe.is_valid():
		return prologue_probe.call()
	if not is_inside_tree():
		return false
	var gs := get_tree().get_first_node_in_group("game_state")
	return gs != null and gs.progress.in_prologue()


func _shower_on(on_day: int) -> bool:
	return on_day == _shower_day()


## The day the shower falls on if the pilot does each stage's job in a day: today on
## SHOWER_STAGE. -1 out of the prologue.
func _shower_day() -> int:
	if not in_prologue():
		return -1
	var gs := get_tree().get_first_node_in_group("game_state") if is_inside_tree() else null
	return Calendar.day + SHOWER_STAGE - int(gs.progress.stage()) if gs else -1


func _happens(event: Event, bodies: Array, on_day: int) -> bool:
	if bodies.is_empty():
		return false
	match event:
		Event.GRAND_ALIGNMENT:
			return Calendar.all_aligned_on(bodies, LINE_TOLERANCE, on_day)
	return false


func _on_day_started(day: int) -> void:
	for event in events_on(day):
		EventBus.sky_event_began.emit(event, day)
