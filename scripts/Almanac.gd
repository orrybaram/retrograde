extends Node

enum Event { GRAND_ALIGNMENT, METEOR_SHOWER }

const LINE_BODIES: Array[String] = [
	"Sun/TERRA-0", "Sun/Roke", "Sun/Sonder", "Sun/Crom", "Sun/Veld"]
const LINE_TOLERANCE := 0.05
const ALIGNMENT_DAY := 150
const PLANET_GROUP := &"planets"
const SHOWER_AHEAD := 2

var prologue_probe := Callable()


func _ready() -> void:
	EventBus.day_started.connect(_on_day_started)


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


func happens_on(event: Event, on_day: int = -1) -> bool:
	var d := Calendar.day if on_day < 0 else on_day
	if event == Event.METEOR_SHOWER:
		return _shower_on(d)
	return _happens(event, line_bodies(), d)


func events_on(on_day: int = -1) -> Array[Event]:
	var bodies := line_bodies()
	var d := Calendar.day if on_day < 0 else on_day
	var out: Array[Event] = []
	for event: Event in Event.values():
		var hit := _shower_on(d) if event == Event.METEOR_SHOWER else _happens(event, bodies, d)
		if hit:
			out.append(event)
	return out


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


func cycle_length() -> int:
	var bodies := line_bodies()
	if bodies.is_empty():
		return 0
	var cycle := Calendar.cycle_of(bodies)
	return 0 if cycle >= Calendar.MAX_LOOKAHEAD else cycle


static func event_name(event: Event) -> String:
	return Event.keys()[event]


func days_until_shower() -> int:
	var next := next_day(Event.METEOR_SHOWER)
	return next - Calendar.day if next > 0 else -1


func in_prologue() -> bool:
	if prologue_probe.is_valid():
		return prologue_probe.call()
	if not is_inside_tree():
		return false
	var gs := get_tree().get_first_node_in_group("game_state")
	return gs != null and gs.progress.in_prologue()


func _shower_on(on_day: int) -> bool:
	return on_day == _shower_day()


func _shower_day() -> int:
	return Calendar.day + SHOWER_AHEAD if in_prologue() else -1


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
