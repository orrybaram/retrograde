extends Node2D
class_name MeteorShower

const GROUP := &"meteor_showers"
const DURATION := 45.0
const PEAK_RATE := 12.0
const BUILD_RATE := 7.0
const SPREAD := 0.18
const SPEED_MIN := 700.0
const SPEED_MAX := 1500.0
const TRAVEL_MIN := 900.0
const TRAVEL_MAX := 2000.0
const TRAIL_MIN := 90.0
const TRAIL_MAX := 300.0
const FIELD := Vector2(1500.0, 900.0)
const ROCK_EVERY := 6
const ROCK_SIZE_MIN := 3.0
const ROCK_SIZE_MAX := 6.0
const FLASH_RATE := 0.35
const STREAK_SOUND_GAP := 0.3
const FLASH_TIME := 0.5
const FLASH_RADIUS := 26.0
const TRAIL_STEPS := 6
const HEADS: Array[Color] = [Colors.CREAM, Colors.MUSTARD, Colors.MUSTARD, Colors.ORANGE]
const TRAILS: Array[Color] = [Colors.MUSTARD, Colors.ORANGE, Colors.ORANGE, Colors.RUST_RED]

var radiant := Vector2.RIGHT
var age := 0.0
var meteors: Array[Dictionary] = []
var flashes: Array[Dictionary] = []
var spawned := 0
var _rng := RandomNumberGenerator.new()
var _owed := 0.0
var _flash_owed := 0.0
var _streak_sound_in := 0.0
var _centre := Vector2.ZERO
var building := false
var level := 0.0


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
	z_index = 6


func clear_now() -> void:
	queue_free()


static func rate_at(t: float) -> float:
	if t >= DURATION:
		return 0.0
	var left := 1.0 - t / DURATION
	return PEAK_RATE * left * left


func is_done() -> bool:
	if building:
		return false
	return age >= DURATION and meteors.is_empty() and flashes.is_empty()


func _process(delta: float) -> void:
	step(delta)
	queue_redraw()
	if is_done():
		queue_free()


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
