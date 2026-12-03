extends ClawState
class_name ClawDelivering

## The load has been let go: it is the claw's. The claw comes to it first if it was not on it
## yet (let go early, or pushed in loose: reach_time). Then it lifts it, swings it
## over the container, turning it on end, and sets it down on the pad.

var _from := Vector2.ZERO
var _from_rot := 0.0
## Where the wrist starts from when it has to come for the load, and how long that takes (0:
## it is already on it).
var _wrist_from := Vector2.ZERO
var _angle_from := 0.0
var _lead := 0.0

## The wrist is on the load within this, px.
const ON_IT := 12.0
## Further off than this it takes the whole reach_time to come for it; nearer, less.
const FULL_REACH := 200.0

func enter() -> void:
	super.enter()
	var xf := claw.pose_of(claw.piece)
	_from_rot = xf.get_rotation()
	_from = claw.grip_wrist(claw.piece, xf)
	_wrist_from = claw.wrist
	_angle_from = claw.claw_angle
	var gap := _wrist_from.distance_to(_from)
	_lead = claw.reach_time * clampf(gap / FULL_REACH, 0.2, 1.0) if gap > ON_IT else 0.0
	if _lead <= 0.0:
		claw.jaw = 1.0
		claw.wrist = _from

func process(delta: float) -> void:
	super.process(delta)
	var f := claw.piece
	if f == null or not is_instance_valid(f):
		claw.state_machine.change_state("ClawStowing")
		return
	if t < _lead:
		var u := ease_io(t / _lead)
		claw.wrist = _wrist_from.lerp(_from, u)
		claw.claw_angle = lerp_angle(_angle_from, claw.grip_angle(claw.pose_of(f)), u)
		claw.jaw = clampf((u - 0.8) / 0.2, 0.0, 1.0)
		return
	claw.jaw = 1.0
	var at := t - _lead
	var slot := claw.slot_wrist()
	var above := Vector2(slot.x, claw.carry_height)
	var turn := claw.slot_turn(f)
	var r := turn
	if at < claw.swing_time:
		var v := ease_io(at / claw.swing_time)
		claw.wrist = _from.bezier_interpolate(Vector2(_from.x, minf(_from.y, claw.carry_height) - 40.0), Vector2(above.x, claw.carry_height - 40.0), above, v)
		r = lerp_angle(_from_rot, turn, v)
		claw.claw_angle = claw.grip_angle(Transform2D(r, Vector2.ZERO))
	else:
		var v := ease_io((at - claw.swing_time) / claw.set_time)
		claw.wrist = above.lerp(slot, v)
		claw.claw_angle = claw.grip_angle(Transform2D(turn, Vector2.ZERO))
		if v >= 1.0:
			claw.wrist = slot
			f.transform = claw.held_pose(f, slot, turn)
			claw.state_machine.change_state("ClawStowing")
			return
	f.transform = claw.held_pose(f, claw.reachable(claw.wrist), r)
