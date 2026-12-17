extends State
class_name ShipState

var ship: Ship:
	get:
		return entity as Ship

func is_ship_valid() -> bool:
	return ship != null and is_instance_valid(ship)

func allows_sonar() -> bool:
	return true
