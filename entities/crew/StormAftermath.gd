extends Node
class_name StormAftermath

const GROUP := &"storm_aftermath"
const MSG_EXIT := preload("res://entities/Robot/radio/messages/storm_exit.tres")

var runs := 0
var shower: MeteorShower = null


static func find(tree: SceneTree) -> StormAftermath:
	return tree.get_first_node_in_group(GROUP) as StormAftermath


static func due(progress: Progress) -> bool:
	return progress != null and progress.flagged(Progress.STORM_HIT) and progress.in_prologue()


func _ready() -> void:
	add_to_group(GROUP)
	EventBus.ship_respawned.connect(_on_respawned)
	_listen.call_deferred()


func _listen() -> void:
	var host := get_tree().get_first_node_in_group(InteriorHost.GROUP) as InteriorHost
	if host and not host.left.is_connected(_on_left):
		host.left.connect(_on_left)


func _on_left() -> void:
	if Session.is_launching():
		return
	run()


func _on_respawned() -> void:
	run()


func run() -> bool:
	var gs := GameState.of(self)
	if gs == null or not due(gs.progress):
		return false
	var host := get_tree().get_first_node_in_group(InteriorHost.GROUP) as InteriorHost
	if host and host.is_inside():
		return false
	runs += 1
	RobotRadio.mark_storm_seen()
	gs.wreck_station()
	SpaceStation.refresh_all(get_tree())
	gs.progress.set_stage(Progress.Stage.POST_STORM)
	gs.open_ship_log(true)
	NavSystem.track_home()
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	if is_instance_valid(shower):
		shower.queue_free()
	shower = MeteorShower.start(ship.get_parent() if ship else self)
	RobotRadio.request(MSG_EXIT)
	return true
