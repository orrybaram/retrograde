extends Node2D
class_name StationLights

## SRV-7's running lights and windows. Dark glass and dead lenses while the station has no
## power; lit once the core is running (StationPower). Coming on while the player watches, they
## catch section by section both ways from the core in the power module - the crew modules
## and the near containers first, then the globe, the tower and bridge, and the drive - and
## the running lights last. Each light in a section catches a beat after the last, with a
## flicker, so the station wakes up rather than switching on. `woken` fires as the last one
## catches.
##
## In the prologue every window burns steady. After the storm (StormDamage) some burn dimmer,
## a handful stay dark even with the power on, and a few flicker. It comes from a fixed seed
## and never from the shared RNG, so it is the same station every run.

signal woken

const BEACON_SIZE := 3.0
## Beacons blink: a short flash, each light on its own period in this range (s), so they
## drift in and out of step with each other.
const BEACON_PERIODS := Vector2(1.7, 3.4)
const BEACON_FLASH := 0.35
## Powering up while watched: the first light catches WAKE_DELAY s after the power comes
## in. Within a section a light catches every WAKE_STEP s, nearest WAKE_ORIGIN first; the
## next section starts WAKE_SECTION_GAP s after the last one's final light. Each flickers
## for WAKE_FLICKER s before it holds.
const WAKE_DELAY := 0.4
const WAKE_STEP := 0.02
const WAKE_SECTION_GAP := 0.35
const WAKE_FLICKER := 0.3
const WAKE_ORIGIN := Vector2.ZERO  # the core (CoreHousing)
## The sections the lights wake in, by how far along the ship they are from the core: the
## power spreads both ways from it, so each section has an aft half and a forward half. A
## light joins the first section it is within; the beacons are one last section of their own.
const WAKE_REACH: Array[float] = [250.0, 420.0, 600.0, 1100.0]

const WINDOWS_SEED := 22
## A person-sized window, and a small one (stairs, portholes).
const WINDOW := Vector2(5, 6)
const PORTHOLE := Vector2(4, 5)
const LAMP := Vector2(3, 3)
## Where each piece sits (SpaceStation.tscn), for the window lists below.
const DRIVE_X := -947.0
const TOWER_X := -647.0
const GLOBE_X := 415.0
const BRIDGE_X := 555.0
## The crew modules: where each starts, and which of its seven windows it has.
const CREW_WINDOWS := {85.0: "oo.o.oo", 195.0: "ooo.ooo", 305.0: "o.ooo.o"}
## With the power on: one window in DEAD_EVERY never lights, one in FAULTY_EVERY flickers,
## and the rest burn somewhere between DIM and full.
const DEAD_EVERY := 9
const FAULTY_EVERY := 7
const DIM := 0.55

var windows := PackedVector2Array()
var beacons := PackedVector2Array()
var lit := false
## Per window: {size, glow (0 dead), faulty}. Built for whatever `windows` holds.
var _quirks: Array[Dictionary] = []

var _clock := 0.0
var _waking := false
## Seconds until each light (windows, then beacons) catches, while waking.
var _delays := PackedFloat32Array()

func _ready() -> void:
	if windows.is_empty():
		windows = default_windows()
	if beacons.is_empty():
		beacons = default_beacons()
	add_to_group(StormDamage.GROUP)
	EventBus.planets_restored.connect(refresh)
	refresh()

## Windows out and failing once the storm has hit (StormDamage).
func refresh() -> void:
	_quirks = window_quirks(windows.size(), StormDamage.shows(get_tree()))
	queue_redraw()

## Every window on the station: [where its middle is, its size].
static func window_list() -> Array:
	var out := []
	out.append([Vector2(DRIVE_X + 186, -24), WINDOW])  # the maintenance hatch
	for i in 16:  # the tower's work deck
		out.append([Vector2(TOWER_X - 55.5 + i * 9, -239), WINDOW])
	for i in 4:  # and its inner stair
		out.append([Vector2(TOWER_X + 48, -193.5 + i * 12), PORTHOLE])
	for x: float in CREW_WINDOWS:
		var row: String = CREW_WINDOWS[x]
		for i in row.length():
			if row[i] == "o":
				out.append([Vector2(x + 17.5 + i * 12, -18), WINDOW])
	for x: float in [30.0, 40.0, 70.0, 80.0]:  # under the globe's gallery
		out.append([Vector2(GLOBE_X + x, -13.5), LAMP])
	out.append([Vector2(GLOBE_X + 55, 0), Vector2(4, 4)])  # the lift car
	for i in 7:  # the bridge
		out.append([Vector2(BRIDGE_X + 116.5 + i * 8, -32), WINDOW])
	for i in 6:  # and the corridor aft of it
		out.append([Vector2(BRIDGE_X + 22 + i * 12, 11.5), PORTHOLE])
	return out

static func default_windows() -> PackedVector2Array:
	var out := PackedVector2Array()
	for w in window_list():
		out.append(w[0])
	return out

## How each of `count` windows looks: its size, how bright it burns lit (0: dead, it never
## comes on), and whether it flickers. Undamaged, they all burn full and steady.
static func window_quirks(count: int, damaged := true) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = WINDOWS_SEED + 1
	var sizes: Array = window_list().map(func(w: Array) -> Vector2: return w[1])
	var out: Array[Dictionary] = []
	for i in count:
		var roll := rng.randi_range(0, DEAD_EVERY * FAULTY_EVERY - 1)
		var dead := damaged and roll % DEAD_EVERY == 0
		out.append({
			"size": sizes[i] if i < sizes.size() else WINDOW,
			"glow": 0.0 if dead else rng.randf_range(DIM, 1.0) if damaged else 1.0,
			"faulty": damaged and not dead and roll % FAULTY_EVERY == 1,
			"phase": rng.randf() * 10.0,
		})
	return out

## The running lights, stern to bow: antenna tips, tower deck, modules, globe and nose.
static func default_beacons() -> PackedVector2Array:
	var out := PackedVector2Array()
	for b in beacon_list():
		out.append(b[0])
	return out

## Every running light: [where, colour]. Red above and to port, green below and to starboard.
static func beacon_list() -> Array:
	return [
		[Vector2(DRIVE_X + 110, -60), Colors.RUST_RED], [Vector2(DRIVE_X + 110, 60), Colors.SAGE],
		[Vector2(TOWER_X - 86, -284), Colors.MUSTARD], [Vector2(TOWER_X + 86, -284), Colors.MUSTARD],
		[Vector2(TOWER_X - 40, 150), Colors.RUST_RED], [Vector2(TOWER_X + 40, 150), Colors.SAGE],
		[Vector2(TOWER_X - 18, 284), Colors.RUST_RED], [Vector2(TOWER_X + 24, 224), Colors.MUSTARD],
		[Vector2(-35, -55), Colors.RUST_RED], [Vector2(-35, 55), Colors.SAGE],
		[Vector2(111, 70), Colors.RUST_RED], [Vector2(169, 70), Colors.SAGE],
		[Vector2(221, 70), Colors.RUST_RED], [Vector2(279, 70), Colors.SAGE],
		[Vector2(331, 70), Colors.RUST_RED], [Vector2(389, 70), Colors.SAGE],
		[Vector2(GLOBE_X + 55, -48), Colors.RUST_RED], [Vector2(GLOBE_X + 55, 48), Colors.SAGE],
		[Vector2(BRIDGE_X + 126, -120), Colors.RUST_RED], [Vector2(BRIDGE_X + 140, -90), Colors.MUSTARD],
		[Vector2(BRIDGE_X + 150, -55), Colors.RUST_RED], [Vector2(BRIDGE_X + 150, 55), Colors.SAGE],
	]

## How long beacon `i` takes to blink once, s. From a fixed spread, so it is the same light
## every run and no two share a period (the golden ratio never repeats).
static func beacon_period(i: int) -> float:
	return lerpf(BEACON_PERIODS.x, BEACON_PERIODS.y, fposmod((i + 1) * 0.618034, 1.0))

## Whether beacon `i` is in its flash at `clock` s. Each starts somewhere else in its blink.
static func beacon_flashing(i: int, clock: float) -> bool:
	var period := beacon_period(i)
	return fposmod(clock + fposmod((i + 1) * 0.754878, 1.0) * period, period) < BEACON_FLASH

## Lights on or off. `instant` (a load, a new game) skips the waking flicker.
func set_lit(on: bool, instant := true) -> void:
	lit = on
	_delays.clear()
	_waking = on and not instant
	if _waking:
		_delays = wake_order_delays(windows, beacons)
	queue_redraw()

## When each light (windows, then beacons) catches, s from the power coming in: section by
## section (wake_section), and within one, one every WAKE_STEP, nearest WAKE_ORIGIN first.
static func wake_order_delays(w: PackedVector2Array, b: PackedVector2Array) -> PackedFloat32Array:
	var all := w + b
	var out := PackedFloat32Array()
	out.resize(all.size())
	var start := WAKE_DELAY
	for section in WAKE_REACH.size() + 1:
		var members := range(all.size()).filter(func(i: int) -> bool:
			return wake_section(all[i], i >= w.size()) == section)
		if members.is_empty():
			continue
		members.sort_custom(func(i: int, j: int) -> bool:
			return all[i].distance_to(WAKE_ORIGIN) < all[j].distance_to(WAKE_ORIGIN))
		for rank in members.size():
			out[members[rank]] = start + rank * WAKE_STEP
		start += (members.size() - 1) * WAKE_STEP + WAKE_SECTION_GAP
	return out

## Which section a light at `at` wakes with: the first of WAKE_REACH it is within, along the
## ship, or, for a beacon, the last one after them.
static func wake_section(at: Vector2, beacon := false) -> int:
	if beacon:
		return WAKE_REACH.size()
	for i in WAKE_REACH.size():
		if absf(at.x - WAKE_ORIGIN.x) <= WAKE_REACH[i]:
			return i
	return WAKE_REACH.size() - 1

## How long a full wake takes, s: until the last light catches.
func wake_time() -> float:
	var last := 0.0
	for d in wake_order_delays(windows, beacons):
		last = maxf(last, d)
	return last

func is_waking() -> bool:
	for d in _delays:
		if d > 0.0:
			return true
	return false

func _process(delta: float) -> void:
	_clock += delta
	for i in _delays.size():
		var was := _delays[i]
		_delays[i] -= delta
		if was > 0.0 and _delays[i] <= 0.0:
			Sfx.play(&"relay")
	if _waking and not is_waking():
		_waking = false
		woken.emit()
	if lit:
		queue_redraw()

## Whether light `i` is showing right now: out until it catches, stuttering just before.
func _showing(i: int) -> bool:
	if not lit:
		return false
	if i >= _delays.size():
		return true
	var d := _delays[i]
	if d <= 0.0:
		return true
	return d < WAKE_FLICKER and fmod(d, 0.1) < 0.05

## How brightly window `i` burns right now, 0-1: its power, then its own quirks.
func window_glow(i: int) -> float:
	if not _showing(i):
		return 0.0
	if _quirks.size() != windows.size():
		_quirks = window_quirks(windows.size(), StormDamage.shows(get_tree()))
	var q := _quirks[i]
	var g: float = q["glow"]
	if q["faulty"]:
		# a bad contact: mostly on, dropping out in short stutters
		var t: float = _clock + q["phase"]
		if fmod(t, 3.7) < 0.35 and fmod(t * 9.0, 1.0) < 0.5:
			return g * 0.15
	return g

## Whether a light at `at` (station space) is one of the observatory globe's: its gallery
## lamps, its lift car and its two running lights.
static func in_globe(at: Vector2) -> bool:
	return at.x > GLOBE_X and at.x < GLOBE_X + Observatory.CENTRE.x * 2.0 and absf(at.y) <= Observatory.RADIUS

## Whether the globe's lights are dark because there is no globe yet (Observatory.built).
## With no observatory in the tree (a test's bare lights) they all show.
func _globe_missing() -> bool:
	var globe := Observatory.find(get_tree()) if is_inside_tree() else null
	return globe != null and not globe.built

func _draw() -> void:
	if _quirks.size() != windows.size():
		_quirks = window_quirks(windows.size(), StormDamage.shows(get_tree()))
	var no_globe := _globe_missing()
	for i in windows.size():
		if no_globe and in_globe(windows[i]):
			continue
		var size: Vector2 = _quirks[i]["size"]
		var r := Rect2(windows[i] - size * 0.5, size)
		var g := window_glow(i)
		if g > 0.0:
			draw_rect(r.grow(4.0), Color(Colors.SUN, 0.08 * g))
			draw_rect(r.grow(1.5), Color(Colors.SUN, 0.2 * g))
			draw_rect(r, Color(Colors.SUN, 0.9 * g))
		else:
			draw_rect(r, Colors.SPACE_BG)
	var list := beacon_list()
	for j in beacons.size():
		var at := beacons[j]
		if no_globe and in_globe(at):
			continue
		var c: Color = list[j][1] if j < list.size() else Colors.SUN
		if _showing(windows.size() + j):
			if beacon_flashing(j, _clock):
				draw_circle(at, 14.0, Color(c, 0.1))
				draw_circle(at, 7.0, Color(c, 0.25))
			draw_circle(at, BEACON_SIZE, c)
		else:
			draw_circle(at, BEACON_SIZE, Colors.HULL_DARK)
