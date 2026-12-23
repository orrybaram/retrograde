extends Node2D
class_name BeltStrays

signal broke(at: Vector2)

const FIRST := 6.0
const EVERY := Vector2(18.0, 32.0)
const DEPTHS := Vector2(0.12, 0.92)
const SPEED := 210.0
const FROM := 950.0
const TARGET_REACH := 430.0
const TARGET_SIZE := 55.0
const SHIP_ROOM := 120.0
const WHOLE_ABOVE := 160.0
const STRAY_ARTS := [7, 8, 9]
const LIFE := 45.0
const OUT_OF_SIGHT := 1300.0
const MOST_LOOSE := 40
const MOTE := Color(0.58, 0.525, 0.42)

var stray: BeltRock = null
var loose: Array[BeltRock] = []
var _target := Vector3i.ZERO
var _wait := FIRST
var _age := 0.0
var _motes: Array[Dictionary] = []
var _owed := 0.0
# Its own dice: gameplay's RNG.rng decides drops
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	z_index = 2
	_rng.randomize()


func tick(delta: float, belt: Node2D, ship: Vector2) -> void:
	_move_motes(delta)
	_forget_far(ship)
	if stray != null:
		_age += delta
		_trail(delta)
		_look_for_target(belt)
		if stray != null and _age > FROM / SPEED + 4.0:
			_let_go()
		return
	var depth: float = belt.depth_of(ship)
	if depth < DEPTHS.x or depth > DEPTHS.y:
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = _rng.randf_range(EVERY.x, EVERY.y) if send(belt, ship) else 1.0


func light(sun: Vector2) -> void:
	for rock in loose:
		rock.light(sun)


func clear() -> void:
	for rock in loose:
		rock.queue_free()
	loose.clear()
	_motes.clear()
	stray = null
	_wait = FIRST
	queue_redraw()


# Throws one at a rock near the ship; false if none is in view
func send(belt: Node2D, ship: Vector2) -> bool:
	var near: Array = belt.rocks.values().filter(func(r: BeltRock) -> bool:
		var away := r.global_position.distance_to(ship)
		return r.art.reach() > TARGET_SIZE and away < TARGET_REACH + r.art.reach() and away > r.art.reach() + SHIP_ROOM)
	if near.is_empty():
		return false
	var aim: BeltRock = near[_rng.randi() % near.size()]
	var from := aim.global_position + ship.direction_to(aim.global_position).rotated(_rng.randf_range(-0.55, 0.55)) * FROM
	var velocity := (aim.global_position - from) / FROM * SPEED + aim.linear_velocity
	_target = aim.key
	_age = 0.0
	stray = _add(BeltLayout.arts()[STRAY_ARTS[_rng.randi() % STRAY_ARTS.size()]], from, velocity, _rng.randf_range(1.2, 2.4))
	stray.collision_mask = 0
	stray.z_as_relative = false
	stray.z_index = 0
	return true


func _add(art: AsteroidArt, at: Vector2, velocity: Vector2, spin: float) -> BeltRock:
	var rock := BeltRock.make(art)
	rock.come_loose()
	rock.transform = global_transform.affine_inverse() * Transform2D(_rng.randf() * TAU, at)
	rock.linear_velocity = velocity
	rock.angular_velocity = spin
	add_child(rock)
	loose.append(rock)
	return rock


# Checked by hand, not by contact: it passes behind every rock but the one it was thrown at
func _look_for_target(belt: Node2D) -> void:
	var aim: BeltRock = belt.rocks.get(_target)
	if aim == null:
		return
	var way := aim.global_position.direction_to(stray.global_position)
	var edge := aim.art.edge_toward(aim.global_transform.basis_xform_inv(way))
	if aim.global_position.distance_to(stray.global_position) < edge + stray.art.reach() * 0.7:
		_shatter(aim, belt)


func _shatter(hit: BeltRock, belt: Node2D) -> void:
	var at := stray.global_position
	var back := hit.global_position.direction_to(at)
	var drift := hit.linear_velocity
	var spent := stray
	_let_go()
	loose.erase(spent)
	spent.queue_free()
	_puff(at, 46, 150.0, drift)
	_scatter(at + back * 16.0, 5, drift, 12.0)
	if belt.rocks.get(hit.key) == hit and hit.art.reach() < WHOLE_ABOVE:
		var heart := hit.global_position
		belt.break_rock(hit.key)
		_puff(heart, 40, 110.0, drift)
		_scatter(heart, clampi(roundi(hit.art.reach() / 16.0), 4, 8), drift, hit.art.reach() * 0.4)
	Sfx.play_at(&"hard_land", at, 0.8)
	broke.emit(at)


func _scatter(at: Vector2, count: int, drift: Vector2, ring: float) -> void:
	for i in count:
		if loose.size() >= MOST_LOOSE:
			return
		var art := BeltLayout.arts()[BeltLayout.SMALL[1 + _rng.randi() % (BeltLayout.SMALL.size() - 1)]]
		var way := Vector2.from_angle(TAU * i / count + _rng.randf() * 0.5)
		_add(art, at + way * (ring + art.reach()), drift + way * _rng.randf_range(50.0, 140.0), _rng.randf_range(-1.0, 1.0)).set_meta(&"born", _now())


func _let_go() -> void:
	if stray != null:
		stray.set_meta(&"born", _now())
	stray = null


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _forget_far(ship: Vector2) -> void:
	for rock: BeltRock in loose.duplicate():
		if rock == stray or rock.global_position.distance_to(ship) < OUT_OF_SIGHT:
			continue
		if _now() - float(rock.get_meta(&"born", 0.0)) > LIFE or rock.global_position.distance_to(ship) > OUT_OF_SIGHT * 2.0:
			loose.erase(rock)
			rock.queue_free()


func _trail(delta: float) -> void:
	_owed += delta * 40.0
	while _owed >= 1.0:
		_owed -= 1.0
		_mote(stray.global_position, stray.linear_velocity * 0.12 + Vector2.from_angle(_rng.randf() * TAU) * 8.0, 2.6)


func _puff(at: Vector2, count: int, speed: float, drift: Vector2) -> void:
	for i in count:
		_mote(at, drift + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf() * speed, _rng.randf_range(0.8, 2.6))


func _mote(at: Vector2, velocity: Vector2, life: float) -> void:
	_motes.append({"at": to_local(at), "v": velocity, "t": 0.0, "life": life, "size": 2.0 * _rng.randi_range(1, 3)})


func _move_motes(delta: float) -> void:
	if _motes.is_empty():
		return
	for m in _motes:
		m.t += delta
		m.at += m.v * delta
		m.v *= 1.0 - 0.8 * delta
	_motes = _motes.filter(func(m: Dictionary) -> bool: return m.t < m.life)
	queue_redraw()


func _draw() -> void:
	for m in _motes:
		draw_rect(Rect2(m.at, Vector2.ONE * m.size), Color(MOTE, 0.75 * (1.0 - m.t / m.life)))
