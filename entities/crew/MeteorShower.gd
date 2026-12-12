extends Node2D
class_name MeteorShower

## The tail of the prologue's meteor shower, passing as the pilot comes out of the derelict
## after the storm (StormAftermath): streaks across the sky round the ship for DURATION,
## thick at first and thinning out, with a few far-off flashes. Set dressing only. Nothing
## here collides, damages or rolls gameplay: no bodies or areas, and every roll is on its own
## RandomNumberGenerator, never RNG.rng.
##
## It also comes ahead of the storm (OddReturn, the flight out to the TALLOW): a building shower
## (start_building) whose rate follows `level` (0..1 of BUILD_RATE) instead of its age, never
## done until it is freed, so the crew aren't talking about a sky with nothing in it.
##
## Drawn in world space (top_level) round wherever the ship is as each one is spawned, so the
## streaks sit in the sky the ship flies through. Every meteor falls the same way give or take
## SPREAD (the shower's radiant), most a thin streak with a bright head, one in ROCK_EVERY a
## small tumbling rock with a dim trail. Pauses with the game; a new game, a load, a
## relaunch or a tow takes it away (screen_effects: clear_now).

const GROUP := &"meteor_showers"
## How long meteors keep coming, s, and how many a second at the start: the rate falls off
## as (1 - t / DURATION)^2.
const DURATION := 45.0
const PEAK_RATE := 12.0
## A building shower's rate at full `level`: a few a second, well short of the storm's tail.
const BUILD_RATE := 7.0
## How far either side of the radiant a meteor's heading strays, rad.
const SPREAD := 0.18
## A meteor's speed (px/s), how far it travels before burning out (px), and its trail (px).
const SPEED_MIN := 700.0
const SPEED_MAX := 1500.0
const TRAVEL_MIN := 900.0
const TRAVEL_MAX := 2000.0
const TRAIL_MIN := 90.0
const TRAIL_MAX := 300.0
## Spawned across a box this big round the ship (px), so they cross the view.
const FIELD := Vector2(1500.0, 900.0)
## One in this many is a rock rather than a streak.
const ROCK_EVERY := 6
const ROCK_SIZE_MIN := 3.0
const ROCK_SIZE_MAX := 6.0
## Far-off flashes: how many a second at the start (thinning as the meteors do), how long
## each lasts (s) and how big it grows (px).
const FLASH_RATE := 0.35
## At most one streak sound (meteor) in this many seconds.
const STREAK_SOUND_GAP := 0.3
const FLASH_TIME := 0.5
const FLASH_RADIUS := 26.0
## Trail segments drawn per meteor, fading toward the tail.
const TRAIL_STEPS := 6
## The colours a head and its trail burn in, from the game's palette.
const HEADS: Array[Color] = [Colors.CREAM, Colors.MUSTARD, Colors.MUSTARD, Colors.ORANGE]
const TRAILS: Array[Color] = [Colors.MUSTARD, Colors.ORANGE, Colors.ORANGE, Colors.RUST_RED]

## The way the shower falls (unit, world).
var radiant := Vector2.RIGHT
## Seconds since it started.
var age := 0.0
## Each live meteor: {pos, vel, life, left, trail, head: Color, tail: Color, rock: bool,
## size, turn, spin}.
var meteors: Array[Dictionary] = []
## Each live flash: {pos, left, color}.
var flashes: Array[Dictionary] = []
## How many have been spawned in all.
var spawned := 0
## The shower's own generator. Never RNG.rng: that one rolls gameplay.
var _rng := RandomNumberGenerator.new()
var _owed := 0.0
var _flash_owed := 0.0
## Seconds until a streak may sound again: at the peak they come faster than they can be heard.
var _streak_sound_in := 0.0
## Where the shower centres when there is no ship (tests).
var _centre := Vector2.ZERO
## A building shower (start_building): its rate is `level` of BUILD_RATE, set by whoever
## started it, and it runs until freed.
var building := false
var level := 0.0


## A shower starting now round the ship, added to `parent`. `seed_value` 0 seeds it at random.
static func start(parent: Node, seed_value := 0) -> MeteorShower:
	var shower := MeteorShower.new()
	shower.name = "MeteorShower"
	if seed_value != 0:
		shower._rng.seed = seed_value
	else:
		shower._rng.randomize()
	shower.radiant = Vector2.from_angle(shower._rng.randf_range(-PI, PI))
	parent.add_child(shower)
	return shower


## A shower building ahead of the storm, round the ship, added to `parent`, starting at
## `start_level` (see `level`).
static func start_building(parent: Node, start_level := 0.1, seed_value := 0) -> MeteorShower:
	var shower := start(parent, seed_value)
	shower.building = true
	shower.level = start_level
	return shower


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group("screen_effects")
	top_level = true
	global_position = Vector2.ZERO
	z_index = 6  # over the world's bodies and the ship's art, under the HUD


## Gone at once (Main.clear_screen_effects).
func clear_now() -> void:
	queue_free()


## How many meteors a second it spawns at `t` seconds in.
static func rate_at(t: float) -> float:
	if t >= DURATION:
		return 0.0
	var left := 1.0 - t / DURATION
	return PEAK_RATE * left * left


## Whether it has run its course: no more coming and none left in the sky.
func is_done() -> bool:
	if building:
		return false
	return age >= DURATION and meteors.is_empty() and flashes.is_empty()


func _process(delta: float) -> void:
	step(delta)
	queue_redraw()
	if is_done():
		queue_free()


## One step of `delta` seconds: new meteors and flashes as the rate says, the rest moved on.
func step(delta: float) -> void:
	age += delta
	_streak_sound_in -= delta
	var centre := _ship_position()
	var rate := BUILD_RATE * clampf(level, 0.0, 1.0) if building else rate_at(age)
	_owed += rate * delta
	while _owed >= 1.0:
		_owed -= 1.0
		_spawn_meteor(centre)
	_flash_owed += FLASH_RATE * (rate / PEAK_RATE) * delta
	while _flash_owed >= 1.0:
		_flash_owed -= 1.0
		_spawn_flash(centre)
	for m in meteors:
		m["pos"] += m["vel"] * delta
		m["left"] -= delta
		m["turn"] += m["spin"] * delta
	meteors = meteors.filter(func(m: Dictionary) -> bool: return m["left"] > 0.0)
	for f in flashes:
		f["left"] -= delta
	flashes = flashes.filter(func(f: Dictionary) -> bool: return f["left"] > 0.0)


func _spawn_meteor(centre: Vector2) -> void:
	var heading := radiant.rotated(_rng.randf_range(-SPREAD, SPREAD))
	var speed := _rng.randf_range(SPEED_MIN, SPEED_MAX)
	var travel := _rng.randf_range(TRAVEL_MIN, TRAVEL_MAX)
	# A point in the field it passes through; it starts half its run upstream of there
	var through := centre + Vector2(_rng.randf_range(-0.5, 0.5) * FIELD.x, _rng.randf_range(-0.5, 0.5) * FIELD.y)
	var rock := spawned % ROCK_EVERY == ROCK_EVERY - 1
	var pick := _rng.randi() % HEADS.size()
	spawned += 1
	if _streak_sound_in <= 0.0:
		_streak_sound_in = STREAK_SOUND_GAP
		Sfx.play_at(&"meteor", to_global(through))
	meteors.append({
		"pos": through - heading * travel * 0.5,
		"vel": heading * speed * (0.6 if rock else 1.0),
		"life": travel / speed,
		"left": travel / speed,
		"trail": _rng.randf_range(TRAIL_MIN, TRAIL_MAX) * (0.5 if rock else 1.0),
		"head": HEADS[pick],
		"tail": TRAILS[pick],
		"rock": rock,
		"size": _rng.randf_range(ROCK_SIZE_MIN, ROCK_SIZE_MAX) if rock else _rng.randf_range(2.0, 3.0),
		"turn": _rng.randf() * TAU,
		"spin": _rng.randf_range(-4.0, 4.0),
	})


func _spawn_flash(centre: Vector2) -> void:
	var at := centre + Vector2(_rng.randf_range(-0.5, 0.5) * FIELD.x, _rng.randf_range(-0.5, 0.5) * FIELD.y)
	flashes.append({"pos": at, "left": FLASH_TIME, "color": HEADS[_rng.randi() % HEADS.size()]})
	Sfx.play_at(&"far_flash", to_global(at))


func _ship_position() -> Vector2:
	if not is_inside_tree():
		return _centre
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	return ship.global_position if ship else _centre


func _draw() -> void:
	for f in flashes:
		var t: float = 1.0 - f["left"] / FLASH_TIME
		var c: Color = f["color"]
		draw_circle(f["pos"], FLASH_RADIUS * (0.3 + 0.7 * t), Color(c, 0.18 * (1.0 - t)))
		draw_circle(f["pos"], 3.0 * (1.0 - t) + 1.0, Color(c, 0.7 * (1.0 - t)))
	for m in meteors:
		_draw_meteor(m)


func _draw_meteor(m: Dictionary) -> void:
	var pos: Vector2 = m["pos"]
	var dir: Vector2 = (m["vel"] as Vector2).normalized()
	# Fades in over its first tenth and out over its last third
	var life: float = m["life"]
	var done: float = 1.0 - m["left"] / life
	var a := clampf(done / 0.1, 0.0, 1.0) * clampf(m["left"] / (life * 0.33), 0.0, 1.0)
	var trail: float = m["trail"]
	var tail: Color = m["tail"]
	for i in TRAIL_STEPS:
		var from := pos - dir * trail * float(i) / TRAIL_STEPS
		var to := pos - dir * trail * float(i + 1) / TRAIL_STEPS
		var k := 1.0 - float(i) / TRAIL_STEPS
		var width: float = (m["size"] * 0.8 if m["rock"] else 3.0) * k
		draw_line(from, to, Color(tail, a * k * (0.55 if m["rock"] else 0.95)), maxf(width, 1.0))
	if m["rock"]:
		var s: float = m["size"]
		# Built round the origin and drawn through a transform: a few-pixel polygon at world
		# coordinates in the hundreds of thousands loses its precision and fails to
		# triangulate. The radii keep it convex (0.85 > cos 36deg).
		var pts := PackedVector2Array()
		for j in 5:
			pts.append(Vector2.from_angle(m["turn"] + j * TAU / 5.0) * s * (0.85 + 0.15 * (j % 2)))
		draw_set_transform(pos)
		draw_colored_polygon(pts, Color(Colors.TEXT_SECONDARY, a))
		draw_set_transform(Vector2.ZERO)
		draw_circle(pos - dir * s, s * 0.5, Color(tail, a * 0.6))
	else:
		var head: Color = m["head"]
		draw_rect(Rect2(pos - Vector2.ONE * m["size"], Vector2.ONE * m["size"] * 2.0), Color(head, a))
