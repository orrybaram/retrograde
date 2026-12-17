extends Node
class_name State

signal state_entered
signal state_exited

var entity: Node = null

func enter() -> void:
	state_entered.emit()

func exit() -> void:
	state_exited.emit()

func physics_process(_delta: float) -> void:
	pass

func integrate_forces(_state: PhysicsDirectBodyState2D) -> void:
	pass

func process(_delta: float) -> void:
	pass
