extends Node
class_name Economy

## Global economy constants. Gem values live in GemData. What MOSS sells
## off his carrier is in TraderStock.

## What SRV-7 charges to tow the ship home when the cell's reserve runs out (Session.tow).
const TOW_COST: int = 60


func _ready() -> void:
	add_to_group("economy")
