extends Node
class_name Economy

## Global economy constants. Gem values live in GemData. What SRV-7's
## store sells is in DockStore.

## Service costs. A full hold of ordinary gems (about 300 ST, see
## EconomyTest) buys about a full tank from empty: 150 fuel at 2 ST.
const REFUEL_COST_PER_POINT: float = 2.0  # Stores per fuel point
## What SRV-7 charges to tow the ship home when the cell's reserve runs out (Session.tow).
const TOW_COST: int = 60


func _ready() -> void:
	add_to_group("economy")
