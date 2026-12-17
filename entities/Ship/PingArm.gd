extends Node2D
class_name PingArm

const STOWED := Vector2(-1.0, 3.0)
const ELBOW := Vector2(-1.0, 13.0)
const OUT := Vector2(9.0, 13.0)
const ARM_WIDTH := 2.0
const HEAD := [Vector2(-1, -3), Vector2(2, -3), Vector2(3, -2), Vector2(3, 2), Vector2(2, 3),
		Vector2(-1, 3), Vector2(-2, 2), Vector2(-2, -2)]
const BLINK := 0.12
const FLASH := 0.12

var pulse: SonarPulse = null
var extended := 0.0
var _flash := 0.0

static func fit(ship_body: Node2D, sonar: SonarPulse) -> PingArm:
	var arm := PingArm.new()
	arm.name = "PingArm"
	arm.pulse = sonar
	sonar.sender = arm.head_at
	ship_body.add_child(arm)
	ship_body.move_child(arm, 0)
	sonar.pulsed.connect(func(_origin: Vector2) -> void: arm._flash = FLASH)
	return arm

func _process(delta: float) -> void:
	if pulse == null:
		return
	var was := extended
	_flash = maxf(_flash - delta, 0.0)
	var stowing := SonarPulse.RECHARGE_TIME - FLASH
	if pulse.is_recharging():
		extended = minf(extended, pulse.recharge_left() / stowing)
	else:
		extended = maxf(extended - delta / stowing, 0.0)
	if pulse.charging:
		extended = maxf(extended, pulse.charge_progress())
	if extended > 0.0 or was > 0.0:
		queue_redraw()

func tip() -> Vector2:
	var side := STOWED.distance_to(ELBOW)
	var went := extended * (side + ELBOW.distance_to(OUT))
	return STOWED.move_toward(ELBOW, went) if went <= side else ELBOW.move_toward(OUT, went - side)

func head_at() -> Vector2:
	return to_global(tip() + Vector2(0.5, 0.0))

func head_color() -> Color:
	var lit := Colors.HULL_LIGHT
	if _flash > 0.0:
		lit = Colors.CREAM
	elif pulse.charging and pulse.is_charged():
		var past := pulse.held() - SonarPulse.MIN_CHARGE
		var blinking := past >= SonarPulse.CHARGE_TIME and fmod(past, SonarPulse.CHARGE_TIME) < BLINK
		lit = Colors.CREAM if blinking else Colors.PRIMARY
	return Colors.HULL_LIGHT.lerp(lit, pulse.modulate.a)

func _draw() -> void:
	if extended <= 0.0 or pulse == null:
		return
	var at := tip()
	var half := ARM_WIDTH / 2.0
	var elbow := Vector2(STOWED.x, at.y)
	draw_rect(Rect2(STOWED.x - half, STOWED.y, ARM_WIDTH, at.y - STOWED.y + half), Colors.HULL_LIGHT)
	if at.x > elbow.x:
		draw_rect(Rect2(elbow.x - half, at.y - half, at.x - elbow.x + half, ARM_WIDTH), Colors.HULL_LIGHT)
	draw_set_transform(at)
	draw_colored_polygon(PackedVector2Array(HEAD), head_color())
