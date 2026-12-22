extends ClawState
class_name ClawDelivering

var _from := Vector2.ZERO
var _from_rot := 0.0
var _wrist_from := Vector2.ZERO
var _angle_from := 0.0
var _lead := 0.0

const ON_IT := 12.0
const FULL_REACH := 200.0
const TURNED_BY := 0.85
const ARC := 170.0
const WIDE := 40.0

func enter() -> void:
	super.enter()
	var xf := claw.pose_of(claw.piece)
	# Always turns the same way, hanging down, whichever way round it came in.
	_from_rot = fposmod(xf.get_rotation() + PI * 1.5, TAU) - PI * 1.5
	_from = claw.grip_wrist(claw.piece, xf)
	_wrist_from = claw.wrist
	_angle_from = claw.claw_angle
	var gap := _wrist_from.distance_to(_from)
	_lead = claw.reach_time * clampf(gap / FULL_REACH, 0.2, 1.0) if gap > ON_IT else 0.0
	if _lead <= 0.0:
		claw.jaw = 1.0
		claw.wrist = _from

func is_pushing() -> bool:
	return t >= _lead + claw.swing_time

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
	var hi := claw.lined_up_wrist()
	var slot := claw.slot_wrist()
	var r := DorsalClaw.PUSH_TURN
	if at < claw.swing_time:
		var u := at / claw.swing_time
		var out := hi.x + WIDE
		claw.wrist = _from.bezier_interpolate(Vector2(out, minf(_from.y, claw.carry_height)), Vector2(out, hi.y - ARC), hi, ease_io(u))
		r = lerpf(_from_rot, r, ease_io(u / TURNED_BY))
	else:
		claw.wrist = hi.lerp(slot, ease_io((at - claw.swing_time) / claw.set_time))
	claw.claw_angle = claw.grip_angle(Transform2D(r, Vector2.ZERO))
	f.transform = claw.held_pose(f, claw.reachable(claw.wrist), r)
	if at >= claw.swing_time + claw.set_time:
		claw.state_machine.change_state("ClawStowing")
