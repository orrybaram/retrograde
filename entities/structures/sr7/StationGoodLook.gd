extends Node2D
class_name StationGoodLook

const GROUP := &"station_good_looks"

var good := ""


static func find(tree: SceneTree, id: String) -> StationGoodLook:
	for node in tree.get_nodes_in_group(GROUP):
		var look := node as StationGoodLook
		if look and look.good == id:
			return look
	return null


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group(StormDamage.GROUP)
	EventBus.planets_restored.connect(refresh)
	EventBus.station_goods_bought.connect(_on_goods_bought)
	refresh()


func refresh() -> void:
	var wrecked := not is_inside_tree() or StormDamage.shows(get_tree())
	visible = not wrecked and StationGoods.owns(_progress(), good)
	queue_redraw()


func shown() -> bool:
	return visible


func _on_goods_bought(id: String) -> void:
	if id == good:
		refresh()


func _progress() -> Progress:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	return gs.progress if gs else null
