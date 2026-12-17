extends NodeTrackingTarget
class_name OreTrackingTarget

const LABEL := &"NAV_ORE"
const ARRIVAL_RADIUS := 60.0

func _init(ore: OreDeposit) -> void:
	super(ore, Loc.t(LABEL), ARRIVAL_RADIUS)

func get_velocity() -> Vector2:
	var ore := node as OreDeposit
	return ore.velocity() if is_valid() else Vector2.ZERO

func is_valid() -> bool:
	var ore := node as OreDeposit
	return super() and ore.is_revealed() and not ore.is_spent()
