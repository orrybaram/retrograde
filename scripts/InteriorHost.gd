extends Node2D
class_name InteriorHost

## Boarding a big derelict, and coming back out (one in Main, group GROUP).
##
## Flying the ship into a derelict's armed breach (BigDerelict.breach_entered) boards it:
## the boarding is marked (BigDerelict.mark_boarded), the world outside is frozen and hidden
## (WorldFreeze: every node of it but the ship stops processing and leaves the physics
## space, so no orbit, fuel, cell, ring piece, encounter or Void clock moves), and the
## derelict's `interior_scene` (an Interior) is loaded under this node. The ship itself goes
## in: it flies on in BoardedState (free flight, its body meeting the interior's walls),
## its Sweep rings in the interior's realm (SonarPulse.enter_realm), and it is put at the
## interior's start. The HUD keeps its dashboard (the minimap's beam finds the interior's
## walls, Interior.sweep_edges) but puts the tracking arrow away, and the prompt panel shows
## only the interior's; the radio and the goal line stay.
##
## The Interior is a realm of its own for the Sweep (SonarSurface.REALM_GROUP), so it can sit
## at this node's origin, the same coordinates as the frozen world, without a ring inside
## meeting anything outside or the other way round; and its walls are on their own physics
## layer (FlyingState.INTERIOR_LAYER), which only an aboard ship's body meets.
##
## Flying the ship back into the breach (Interior.left_through_breach) leaves: the
## interior is freed, the world thawed exactly as it was, and the ship handed back to
## flight at breach_park(), nose out (breach_outward). Anything that brings a clone up
## (Session.run: a new game, a load, a relaunch, a tow) leaves first, the same way.
##
## Any container still clamped on the way out goes back into its hold (BoardedState.exit),
## except the artifact can (ArtifactJam.GROUP) towed out through the breach: it comes out
## into the world on the ship's nose as Freight (ScrapBlock.make_tallow_stone: chunk STONE_1
## of the Veld Gate, by the same Lug), the ship parked nose straight out so the load clears the hull, and the ship flies
## on laden (CarryingState) to tow it home like any large load. From then it is the world's
## (saved with the rest of the Freight), and Progress ARTIFACT_OUT keeps the interior from
## putting it back in its hold.
##
## A crate or can towed out the same way (HoldCrate.leaves_as_scrap) comes out as junk scrap
## (ScrapBlock.make_crate), worth what a debris block is (roll_crate_value, a can twice that),
## to sell at SRV-7's bay like any block; Progress CRATES_OUT keeps it out of its hold.
##
## The way in and out is smooth (fly_in, fly_out): the screen fades to black over FADE_OUT
## while the ship flies on (it passes through the hull or the walls meanwhile, so the cut
## never lands on a crash), the switch happens in the dark, and it fades back over FADE_IN
## with the camera easing out from CAMERA_PUNCH. The ship keeps CARRY of its velocity across
## (no more than CARRY_MAX), turned with it from one side's frame to the other's
## (carry_into, carry_out): what flew in through the breach moves on into the interior, and
## what flew out drifts away from the derelict, never less than LEAVE_DRIFT outward.
## board() and leave() themselves switch at once, with the same carry; dev warps, tests and
## Session.run use them directly.
##
## Nothing here is saved: a save made aboard records the ship parked outside (Save, through
## BoardedState), and a load never starts inside.

const GROUP := &"interior_host"
## The fade to black before the switch, and back after it (s).
const FADE_OUT := 0.22
const FADE_IN := 0.35
## The camera starts this much closer after the switch and eases back out over CAMERA_EASE.
const CAMERA_PUNCH := 1.15
const CAMERA_EASE := 0.6
## Share of the ship's velocity carried through the breach, and the most it can be (px/s).
const CARRY := 0.35
const CARRY_MAX := 90.0
## Coming out, the ship drifts away from the breach at least this fast (px/s), so it never
## falls straight back in.
const LEAVE_DRIFT := 20.0

signal boarded(interior: Interior)
signal left

## The interior the ship is in, or null.
var interior: Interior = null
## The derelict it is the inside of.
var derelict: BigDerelict = null
var _freeze: WorldFreeze = null
## A fade is running (fly_in, fly_out): no other starts until it is done.
var _transit: Tween = null
## The fade back up after a switch, cut short by the next fade or a jump.
var _fade_in: Tween = null
var _fade: ColorRect = null
var _camera_tween: Tween = null
var _camera_base := Vector2.ZERO
## The switch at the bottom of a fade is running: board() and leave() leave the fade be.
var _switching := false
## The derelict the ship passes through while the screen fades in (fly_in), or null.
var _ghosted: BigDerelict = null

func _ready() -> void:
	add_to_group(GROUP)
	_build_fade()
	_listen.call_deferred()

## Hear every big derelict's breach.
func _listen() -> void:
	for node in get_tree().get_nodes_in_group("big_derelicts"):
		var d := node as BigDerelict
		if d and not d.breach_entered.is_connected(_on_breach_entered):
			d.breach_entered.connect(_on_breach_entered.bind(d))

func is_inside() -> bool:
	return interior != null

## Whether a fade in or out is running.
func is_transiting() -> bool:
	return _transit != null and _transit.is_valid() and _transit.is_running()

func _on_breach_entered(_ship: Node2D, d: BigDerelict) -> void:
	fly_in(d)

# --- The way through -----------------------------------------------------------

## `v` (px/s, world) carried in through `d`'s breach: CARRY of it, turned so that straight in
## through the breach is `inward` inside (Interior.inward), and held to CARRY_MAX. Never back out.
static func carry_into(v: Vector2, d: BigDerelict, inward := Vector2.RIGHT) -> Vector2:
	var into := (-d.breach_outward()).angle()
	var c := (v * CARRY).rotated(-into).limit_length(CARRY_MAX)
	c.x = maxf(c.x, 0.0)
	return c.rotated(inward.angle())

## `v` (px/s, interior space) carried out through `d`'s breach: CARRY of it, turned so that
## against `inward` is straight out of the breach, held to CARRY_MAX, and drifting outward
## at LEAVE_DRIFT at the least.
static func carry_out(v: Vector2, d: BigDerelict, inward := Vector2.RIGHT) -> Vector2:
	var out := d.breach_outward()
	var c := (v * CARRY).rotated(out.angle() - PI - inward.angle()).limit_length(CARRY_MAX)
	var along := c.dot(out)
	if along < LEAVE_DRIFT:
		c += out * (LEAVE_DRIFT - along)
	return c

## The ship's heading carried in (in) or out the same way as its velocity.
static func turn_into(rotation: float, d: BigDerelict, inward := Vector2.RIGHT) -> float:
	return wrapf(rotation - (-d.breach_outward()).angle() + inward.angle(), -PI, PI)

static func turn_out(rotation: float, d: BigDerelict, inward := Vector2.RIGHT) -> float:
	return wrapf(rotation + d.breach_outward().angle() - PI - inward.angle(), -PI, PI)

## Into `d` smoothly: the screen fades as the ship flies on into the breach, it boards in the
## dark, and the inside fades up. Returns whether it started.
func fly_in(d: BigDerelict) -> bool:
	if interior != null or is_transiting() or d == null or not is_instance_valid(d):
		return false
	var ship := _ship()
	if ship == null or not _can_board(ship):
		return false
	Sfx.play(&"board")
	# Through the hull while the screen goes: the cut never lands on a scrape
	_stop_fade_in()
	_ghost(d)
	_transit = _fade_to(1.0, FADE_OUT)
	_transit.tween_callback(func() -> void:
		_ghost(null)
		_switching = true
		var went := board(d)
		_switching = false
		if not went and is_instance_valid(ship) and not ship.is_gone() and is_instance_valid(d):
			# Not let in after all: back out of the hull it was passing through
			BoardedState.place_ship(ship, d.breach_park(), carry_out(Vector2(-ship.linear_velocity.length(), 0.0), d))
		_arrive())
	return true

## Out through the breach smoothly: the screen fades as the ship flies on, it leaves in the
## dark, and the world fades up round it. Returns whether it started.
func fly_out() -> bool:
	if interior == null or is_transiting():
		return false
	var ship := _ship()
	if ship:
		# Through the breach's back wall while the screen goes
		ship.collision_mask &= ~FlyingState.INTERIOR_LAYER
	_stop_fade_in()
	_transit = _fade_to(1.0, FADE_OUT)
	_transit.tween_callback(func() -> void:
		_switching = true
		leave(true)
		_switching = false
		_arrive())
	return true

## The ship passes through `d`'s hull (null: through nothing again).
func _ghost(d: BigDerelict) -> void:
	var ship := _ship()
	if _ghosted and is_instance_valid(_ghosted) and ship:
		ship.remove_collision_exception_with(_ghosted)
	_ghosted = d
	if d and ship:
		ship.add_collision_exception_with(d)

## The fade back up, and the camera easing out from close in.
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
	ship.camera.zoom_tween = _camera_tween  # so a look out waits for it

func _stop_fade_in() -> void:
	if _fade_in and _fade_in.is_valid():
		_fade_in.kill()
	_fade_in = null

func _fade_to(alpha: float, seconds: float) -> Tween:
	var t := create_tween()
	t.tween_property(_fade, "color:a", alpha, seconds).set_trans(Tween.TRANS_SINE)
	return t

## Black over the whole screen, clear until a fade.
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

## Any fade cut short and the screen clear: a jump (Session.run, a dev warp) doesn't wait.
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

## Board `d`: freeze the world, load the inside, fly the ship in. Only a ship out flying
## free boards (not carrying, not gone, not already aboard); returns whether it did.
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

## Out through the breach at once: the inside freed, the world back as it was, the ship
## flying on outside the breach (carry_out, turn_out). Nothing happens when not aboard.
## `through_breach`: the ship flew out (fly_out), so the artifact can on its nose comes
## out with it (bring_out_artifact); any other way out (a load, a warp) leaves it aboard.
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
	# Gone from sight and from the step now; freed at the end of the frame. Its walls are in
	# a realm of their own, so no ring outside meets them meanwhile.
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

## The artifact can on `ship`'s nose aboard (ArtifactJam.GROUP), taken off it and freed
## (it stays in the hold that is going): which Lug it was held by (HoldCrate.LUG_SIDES), or
## -1 with no artifact on the nose.
func _take_artifact(ship: Ship) -> int:
	if not ArtifactJam.carried_by(ship) or not ship.freight is HoldCrate:
		return -1
	var can := ship.freight as HoldCrate
	var lug := maxi(HoldCrate.LUG_SIDES.find(can.lug_facing), 0)
	ship.discard_freight()
	can.remove_from_group(ArtifactJam.GROUP)
	can.queue_free()
	return lug

## The crate or can on `ship`'s nose aboard `inside` that comes out as scrap
## (HoldCrate.leaves_as_scrap), taken off it, freed and marked out of its hold for good
## (Progress.CRATES_OUT): {size, big, lug}, or empty with none on the nose.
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

## A crate taken off the ship aboard (`crate`, from _take_crate) out in the world as scrap
## (ScrapBlock.make_crate) clamped on `ship`'s nose by the same Lug, the ship laden. Returns
## the block.
func bring_out_crate(ship: Ship, crate: Dictionary) -> ScrapBlock:
	var big: bool = crate["big"]
	var block := ScrapBlock.make_crate(crate["size"], big, roll_crate_value(big, RNG.rng), crate["lug"])
	ship.get_parent().add_child(block)
	block.global_transform = ship.global_transform * Freight.clamped_pose(block.lug_position, block.lug_facing, Ship.NOSE)
	block.linear_velocity = ship.linear_velocity
	ship.carry(block, true)
	return block

## What a crate out of a hold sells for: a debris block's worth (its cuts' shards, cleanly
## cut: GemData.junk_drops), a can two of them.
static func roll_crate_value(big: bool, rng: RandomNumberGenerator) -> int:
	var v := 0
	for block in 2 if big else 1:
		for cut in ScrapBlock.CUTS:
			v += GemData.ids_value(GemData.junk_drops(HarvestTiming.Grade.GOOD, cut == ScrapBlock.CUTS - 1, rng))
	return v

## The artifact out of `d` with `ship`: world Freight (ScrapBlock.make_tallow_stone, held by
## Lug `lug`) clamped on its nose, the ship laden (CarryingState) and the tracker on its hole
## in the Veld Gate (GateHole); marked out of the derelict for good (Progress.ARTIFACT_OUT).
## Returns the stone.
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

## The ship's camera on the ship at once, not panning across from where it was.
func _settle_camera(ship: Ship) -> void:
	if ship.camera:
		ship.camera.make_current()
		ship.camera.reset_smoothing()

## The tracking arrow away while aboard (HUD.set_aboard). The world's
## prompts go by themselves: aboard, the prompt panel shows only the interior's
## (IndicatorManager).
func _put_away_hud(away: bool) -> void:
	get_tree().call_group("hud", "set_aboard", away)

func _ship() -> Ship:
	return get_tree().get_first_node_in_group("ship") as Ship
