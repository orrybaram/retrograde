extends Node2D

## The berth on MOSS's carrier (MossCarrier, its parent, which builds it): a Dockable
## (entities/structures/Dockable.gd) under the middle pod, turned so a docked ship lies nose
## out, away from SRV-7. It takes a ship only while the carrier is in and parked. Docked
## here the ship is aboard the trader (LandedState, MossCarrier.BERTH_GROUP).
##
## Names no class: the carrier names nothing of this, and this asks it by method.


## Whether a ship can dock here now: only with the carrier parked off the strip.
func accepts_docking() -> bool:
	var carrier := get_parent()
	return carrier != null and carrier.has_method("is_parked") and carrier.is_parked()


## Just off the pad's face, as SRV-7's port has it (SpacePort.dock_offset, from the pad's middle).
func get_dock_position() -> Vector2:
	return to_global(Vector2(0.0, -1.0))


func get_dock_rotation() -> float:
	return global_rotation


## How close counts as docked: a port's reach (SpacePort.landing_lock_distance).
func get_dock_distance() -> float:
	return 60.0


## How the berth moves: with the body it is built on (SRV-7), spin and all, as a port's does
## (SpacePort.get_dock_velocity).
func get_dock_velocity() -> Vector2:
	var node := get_parent()
	while node and not node is RigidBody2D:
		node = node.get_parent()
	var body := node as RigidBody2D
	if body == null:
		return Vector2.ZERO
	var r := get_dock_position() - body.global_position
	return body.linear_velocity + body.angular_velocity * Vector2(-r.y, r.x)
