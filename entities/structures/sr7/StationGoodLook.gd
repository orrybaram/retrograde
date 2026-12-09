extends Node2D
class_name StationGoodLook

## A look on SRV-7 that shows once a station good is bought off MOSS's carrier (StationGoods):
## the string lights along the crew modules (StringLights). Look only: nothing to fly into or
## dock at. (The observatory is bought too, but it is a module with a hull: Observatory.)
##
## It shows at once on the purchase (EventBus.station_goods_bought), after a load or a new
## game (planets_restored) and with the rest of the station (SpaceStation.refresh_all). The
## storm takes it: on the wrecked station (StormDamage) it is gone, though the good stays in
## the ledger.

## Every station good look joins this group (StationGoodLook.find).
const GROUP := &"station_good_looks"

## The StationGoods id this look shows for (StationGoods.LIGHTS).
var good := ""


## The look that shows station good `id` in `tree`, or null.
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


## Reads the ledger again and shows or hides: shown when the good is owned and the station
## isn't the wreck.
func refresh() -> void:
	var wrecked := not is_inside_tree() or StormDamage.shows(get_tree())
	visible = not wrecked and StationGoods.owns(_progress(), good)
	queue_redraw()


## Whether the look shows now.
func shown() -> bool:
	return visible


func _on_goods_bought(id: String) -> void:
	if id == good:
		refresh()


func _progress() -> Progress:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	return gs.progress if gs else null
