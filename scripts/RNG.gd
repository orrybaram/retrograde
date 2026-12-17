# Gameplay rolls only: effects use their own generator, or they change what the game rolls.
extends Node

var rng: RandomNumberGenerator
@export var seed_value: int = 12345

func _ready() -> void:
	rng = RandomNumberGenerator.new()
	rng.seed = seed_value

func get_seeded_rng(seed_offset: int) -> RandomNumberGenerator:
	var seeded_rng = RandomNumberGenerator.new()
	seeded_rng.seed = seed_value + seed_offset
	return seeded_rng
