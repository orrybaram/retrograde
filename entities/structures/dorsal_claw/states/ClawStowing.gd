extends ClawState
class_name ClawStowing

var _from := Vector2.ZERO
var _from_angle := 0.0
var _back := Vector2.ZERO
var _shut := false

const BACK := 0.2
const LIFT := 0.45

func enter() -> void:
	super.enter()
	_from = claw.wrist
	_from_angle = claw.claw_angle
	_shut = false
	_back = _from + (Vector2(claw.back_off, 0) if claw.is_full() else Vector2.ZERO)

func process(delta: float) -> void:
	super.process(delta)
	var open := claw.open_time
	claw.jaw = clampf(1.0 - t / open, 0.0, minf(claw.jaw, 1.0))
	if t < open:
		return
	var u := (t - open) / claw.stow_time
	var back := _back
	var lift := Vector2(back.x, minf(back.y, claw.carry_height) - 10.0)
	if u < BACK:
		claw.wrist = _from.lerp(back, ease_io(u / BACK))
	else:
		if not _shut:
			_shut = true
			claw.shut_bay()
		if u < LIFT:
			claw.wrist = back.lerp(lift, ease_io((u - BACK) / (LIFT - BACK)))
		else:
			claw.wrist = lift.lerp(claw.stow_wrist, ease_io((u - LIFT) / (1.0 - LIFT)))
	claw.claw_angle = lerp_angle(_from_angle, 0.0, ease_io((u - BACK) / (1.0 - BACK)))
	if u >= 1.0:
		claw.wrist = claw.stow_wrist
		claw.state_machine.change_state("ClawStowed")
