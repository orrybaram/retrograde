extends Node2D
class_name InteriorHost

const GROUP := &"interior_host"
const FADE_OUT := 0.22
const FADE_IN := 0.35
const CAMERA_PUNCH := 1.15
const CAMERA_EASE := 0.6
const CARRY := 0.35
const CARRY_MAX := 90.0
const LEAVE_DRIFT := 20.0

signal boarded(interior: Interior)
signal left

var interior: Interior = null
var derelict: BigDerelict = null
var _freeze: WorldFreeze = null
var _transit: Tween = null
var _fade_in: Tween = null
var _fade: ColorRect = null
var _camera_tween: Tween = null
var _camera_base := Vector2.ZERO
var _switching := false
var _ghosted: BigDerelict = null

func _ready() -> void:
	add_to_group(GROUP)
	_build_fade()
	_listen.call_deferred()

func _listen() -> void:
	for node in get_tree().get_nodes_in_group("big_derelicts"):
		var d := node as BigDerelict
		if d and not d.breach_entered.is_connected(_on_breach_entered):
			d.breach_entered.connect(_on_breach_entered.bind(d))

func is_inside() -> bool:
	return interior != null

func is_transiting() -> bool:
	return _transit != null and _transit.is_valid() and _transit.is_running()

func _on_breach_entered(_ship: Node2D, d: BigDerelict) -> void:
	fly_in(d)


static func carry_into(v: Vector2, d: BigDerelict, inward := Vector2.RIGHT) -> Vector2:
	var into := (-d.breach_outward()).angle()
	var c := (v * CARRY).rotated(-into).limit_length(CARRY_MAX)
	c.x = maxf(c.x, 0.0)
	return c.rotated(inward.angle())

static func carry_out(v: Vector2, d: BigDerelict, inward := Vector2.RIGHT) -> Vector2:
	var out := d.breach_outward()
	var c := (v * CARRY).rotated(out.angle() - PI - inward.angle()).limit_length(CARRY_MAX)
	var along := c.dot(out)
	if along < LEAVE_DRIFT:
		c += out * (LEAVE_DRIFT - along)
	return c

static func turn_into(rotation: float, d: BigDerelict, inward := Vector2.RIGHT) -> float:
	return wrapf(rotation - (-d.breach_outward()).angle() + inward.angle(), -PI, PI)

static func turn_out(rotation: float, d: BigDerelict, inward := Vector2.RIGHT) -> float:
	return wrapf(rotation + d.breach_outward().angle() - PI - inward.angle(), -PI, PI)

func fly_in(d: BigDerelict) -> bool:
	if interior != null or is_transiting() or d == null or not is_instance_valid(d):
		return false
	var ship := _ship()
	if ship == null or not _can_board(ship):
		return false
	Sfx.play(&"board")
	_stop_fade_in()
	_ghost(d)
	_transit = _fade_to(1.0, FADE_OUT)
	_transit.tween_callback(func() -> void:
		_ghost(null)
		_switching = true
		var went := board(d)
		_switching = false
		if not went and is_instance_valid(ship) and not ship.is_gone() and is_instance_valid(d):
			BoardedState.place_ship(ship, d.breach_park(), carry_out(Vector2(-ship.linear_velocity.length(), 0.0), d))
		_arrive())
	return true

func fly_out() -> bool:
	if interior == null or is_transiting():
		return false
	var ship := _ship()
	if ship:
		ship.collision_mask &= ~FlyingState.INTERIOR_LAYER
	_stop_fade_in()
	_transit = _fade_to(1.0, FADE_OUT)
	_transit.tween_callback(func() -> void:
		_switching = true
		leave(true)
		_switching = false
		_arrive())
	return true

func _ghost(d: BigDerelict) -> void:
	var ship := _ship()
	if _ghosted and is_instance_valid(_ghosted) and ship:
		ship.remove_collision_exception_with(_ghosted)
	_ghosted = d
	if d and ship:
		ship.add_collision_exception_with(d)

func _arrive() -> void:
	_stop_fade_in()
	_fade_in = _fade_to(0.0, FADE_IN)
	var ship := _ship()
	if ship == null or ship.camera == null:
		return
	if _camera_tween and _camera_tween.is_valid():
		_camera_tween.kill()
	else:
		_camera_base = ship.camera.rest_zoom()
	ship.camera.drop_look()
	ship.camera.zoom = _camera_base * CAMERA_PUNCH
	_camera_tween = create_tween()
	_camera_tween.tween_property(ship.camera, "zoom", _camera_base, CAMERA_EASE) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	ship.camera.zoom_tween = _camera_tween

func _stop_fade_in() -> void:
	if _fade_in and _fade_in.is_valid():
		_fade_in.kill()
	_fade_in = null

func _fade_to(alpha: float, seconds: float) -> Tween:
	var t := create_tween()
	t.tween_property(_fade, "color:a", alpha, seconds).set_trans(Tween.TRANS_SINE)
	return t

func _build_fade() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Fade"
	layer.layer = 90
	add_child(layer)
	_fade = ColorRect.new()
	_fade.name = "Black"
	_fade.color = Color(Colors.SPACE, 0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_fade)

func _clear_fade() -> void:
	if _transit and _transit.is_valid():
		_transit.kill()
	_transit = null
	_stop_fade_in()
	_ghost(null)
	if _fade:
		_fade.color.a = 0.0

func _can_board(ship: Ship) -> bool:
	if ship.state_machine == null or not ship.state_machine.has_state("BoardedState"):
		return false
	var current := ship.state_machine.current_state
	return current is FlyingState and not current is BoardedState and not current is CarryingState

func board(d: BigDerelict) -> bool:
	if interior != null or d == null or not is_instance_valid(d):
		return false
	if not _switching:
		_clear_fade()
	var ship := _ship()
	if ship == null or not _can_board(ship):
		return false
	var scene := load(d.interior_scene) as PackedScene
	if scene == null:
		push_error("InteriorHost: no interior at %s" % d.interior_scene)
		return false
	var aboard := ship.state_machine.states["BoardedState"] as BoardedState
	aboard.stage(d)
	ship.state_machine.change_state("BoardedState")
	d.mark_boarded()
	derelict = d
	_freeze = WorldFreeze.new()
	_freeze.freeze(WorldFreeze.world_nodes(get_parent(), [self, ship]))
	interior = scene.instantiate() as Interior
	interior.left_through_breach.connect(fly_out, CONNECT_DEFERRED)
	add_child(interior)
	interior.ship = ship
	if ship.sonar:
		ship.sonar.enter_realm(interior)
	ship.hold_ping_until_released()
	var heading := turn_into(ship.rotation, d, interior.inward())
	var velocity := carry_into(ship.linear_velocity, d, interior.inward())
	BoardedState.place_ship(ship, interior.global_transform * Transform2D(heading, interior.spawn_position()), velocity)
	_settle_camera(ship)
	_put_away_hud(true)
	boarded.emit(interior)
	return true

func leave(through_breach := false) -> void:
	if not _switching:
		_clear_fade()
	if interior == null:
		return
	var d := derelict
	var inside := interior
	var inward := inside.inward()
	interior = null
	derelict = null
	inside.visible = false
	inside.process_mode = Node.PROCESS_MODE_DISABLED
	inside.queue_free()
	if _freeze:
		_freeze.thaw()
	_freeze = null
	var ship := _ship()
	if ship:
		var heading := ship.rotation
		var velocity := ship.linear_velocity
		var lug := _take_artifact(ship) if through_breach and d and is_instance_valid(d) else -1
		var crate := _take_crate(ship, inside) if through_breach and lug < 0 and d and is_instance_valid(d) else {}
		if ship.sonar:
			ship.sonar.enter_realm(null)
		if ship.state_machine and ship.state_machine.current_state is BoardedState:
			ship.state_machine.change_state("FlyingState")
			ship.hold_ping_until_released()
			if d and is_instance_valid(d):
				var park := d.breach_park()
				var straight := lug >= 0 or not crate.is_empty()
				var turn := park.get_rotation() if straight else turn_out(heading, d, inward)
				BoardedState.place_ship(ship, Transform2D(turn, park.origin), carry_out(velocity, d, inward))
				if lug >= 0:
					bring_out_artifact(ship, d, lug)
				elif not crate.is_empty():
					bring_out_crate(ship, crate)
		_settle_camera(ship)
	_put_away_hud(false)
	left.emit()

func _take_artifact(ship: Ship) -> int:
	if not ArtifactJam.carried_by(ship) or not ship.freight is HoldCrate:
		return -1
	var can := ship.freight as HoldCrate
	var lug := maxi(HoldCrate.LUG_SIDES.find(can.lug_facing), 0)
	ship.discard_freight()
	can.remove_from_group(ArtifactJam.GROUP)
	can.queue_free()
	return lug

func _take_crate(ship: Ship, inside: Interior) -> Dictionary:
	var can := ship.freight as HoldCrate
	if can == null or not can.leaves_as_scrap():
		return {}
	var out := {"size": can.size, "big": can.is_big(), "lug": maxi(HoldCrate.LUG_SIDES.find(can.lug_facing), 0)}
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs:
		gs.progress.mark(Progress.CRATES_OUT, inside.crate_key(can))
	ship.discard_freight()
	can.queue_free()
	return out

func bring_out_crate(ship: Ship, crate: Dictionary) -> ScrapBlock:
	var big: bool = crate["big"]
	var block := ScrapBlock.make_crate(crate["size"], big, roll_crate_value(big, RNG.rng), crate["lug"])
	ship.get_parent().add_child(block)
	block.global_transform = ship.global_transform * Freight.clamped_pose(block.lug_position, block.lug_facing, Ship.NOSE)
	block.linear_velocity = ship.linear_velocity
	ship.carry(block, true)
	return block

static func roll_crate_value(big: bool, rng: RandomNumberGenerator) -> int:
	var v := 0
	for block in 2 if big else 1:
		for cut in ScrapBlock.CUTS:
			v += GemData.ids_value(GemData.junk_drops(HarvestTiming.Grade.GOOD, cut == ScrapBlock.CUTS - 1, rng))
	return v

func bring_out_artifact(ship: Ship, d: BigDerelict, lug := 0) -> ScrapBlock:
	var can := ScrapBlock.make_tallow_stone(lug)
	ship.get_parent().add_child(can)
	can.global_transform = ship.global_transform * Freight.clamped_pose(can.lug_position, can.lug_facing, Ship.NOSE)
	can.linear_velocity = ship.linear_velocity
	ship.carry(can, true)
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs and d:
		gs.progress.mark(Progress.ARTIFACT_OUT, d.key)
	return can

func _settle_camera(ship: Ship) -> void:
	if ship.camera:
		ship.camera.make_current()
		ship.camera.reset_smoothing()

func _put_away_hud(away: bool) -> void:
	get_tree().call_group("hud", "set_aboard", away)

func _ship() -> Ship:
	return get_tree().get_first_node_in_group("ship") as Ship
