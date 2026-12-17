extends Node2D
class_name Cradle


func _ready() -> void:
	add_to_group("cradles")

static func find(tree: SceneTree) -> Cradle:
	return tree.get_first_node_in_group("cradles") as Cradle

static func accepting(tree: SceneTree, f: Freight) -> Cradle:
	if f == null or f.component == "":
		return null
	var c := find(tree)
	return c if c and c.fits(f) else null

func fits(_f: Freight) -> bool:
	return false

func seat(_f: Freight) -> void:
	pass

func is_full() -> bool:
	return false

func drop_pose() -> Transform2D:
	return global_transform

func tracking_target() -> NodeTrackingTarget:
	return null

func refresh() -> void:
	pass

func serves(port: Node) -> bool:
	return port != null and get_parent() != null and get_parent().is_ancestor_of(port)

func waiting() -> PackedStringArray:
	var gs := GameState.of(self)
	return gs.cradled if gs else PackedStringArray()

func fit(id := "") -> String:
	var gs := GameState.of(self)
	if gs == null or gs.cradled.is_empty():
		return ""
	if id == "":
		id = gs.cradled[0]
	var at := gs.cradled.find(id)
	if at < 0:
		return ""
	var displaced := displaces(id)
	var left := gs.cradled
	left.remove_at(at)
	if displaced != "":
		left.append(displaced)
	gs.cradled = left
	gs.progress.mark(Progress.FITTED_COMPONENTS, id)
	_refit(gs)
	return id

func displaces(id: String) -> String:
	var gs := GameState.of(self)
	if gs == null:
		return ""
	var place := Components.place(id)
	for on in gs.fitted():
		if on != id and Components.place(on) == place:
			return on
	return ""

func stow(id: String) -> bool:
	var gs := GameState.of(self)
	if gs == null or not id in gs.fitted():
		return false
	var waiting_now := gs.cradled
	waiting_now.append(id)
	gs.cradled = waiting_now
	_refit(gs)
	return true

func _refit(gs: GameState) -> void:
	Save.save_cradled(gs.cradled)
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if ship:
		ship.refit(gs)

func _record(id: String) -> void:
	var gs := GameState.of(self)
	if gs == null:
		return
	var waiting_now := gs.cradled
	waiting_now.append(id)
	gs.cradled = waiting_now
	Save.save_cradled(gs.cradled)

func _hold(f: Freight) -> void:
	f.handled = false
	f.lodged = false
	f.lodged_in = null
	f.remove_from_group("freight")
	f.remove_from_group("sonar_listeners")
	f.process_mode = Node.PROCESS_MODE_DISABLED
