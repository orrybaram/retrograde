extends Node
class_name Economy

## Global economy constants. Gem values live in GemData. What SRV-7's
## store sells is in DockStore.

## What SRV-7 charges to tow the ship home when the cell's reserve runs out (Session.tow).
const TOW_COST: int = 60


func _ready() -> void:
	add_to_group("economy")
