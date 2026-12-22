# Callers must return nodes, never free them.
extends Node

const RESOURCE_SCENES: Dictionary = {
	"Scrap": preload("res://entities/resources/Scrap.tscn"),
	"Scrap1": preload("res://entities/resources/Scrap1.tscn"),
	"Scrap2": preload("res://entities/resources/Scrap2.tscn"),
	"Scrap3": preload("res://entities/resources/Scrap3.tscn"),
	"Scrap4": preload("res://entities/resources/Scrap4.tscn"),
	"Scrap5": preload("res://entities/resources/Scrap5.tscn"),
	"Debris1": preload("res://entities/resources/Debris1.tscn"),
	"Debris2": preload("res://entities/resources/Debris2.tscn"),
	"Debris3": preload("res://entities/resources/Debris3.tscn"),
	"Debris4": preload("res://entities/resources/Debris4.tscn"),
	"Debris5": preload("res://entities/resources/Debris5.tscn"),
	"HullWindows": preload("res://entities/resources/HullWindows.tscn"),
	"HullBoat": preload("res://entities/resources/HullBoat.tscn"),
	"HullRib": preload("res://entities/resources/HullRib.tscn"),
	"HullNeck": preload("res://entities/resources/HullNeck.tscn"),
	"Container": preload("res://entities/resources/Container.tscn"),
}

@export var initial_pool_size: int = 0
@export var can_grow: bool = true

var _pools: Dictionary = {}

func _ready() -> void:
	for variant_name in RESOURCE_SCENES.keys():
		_pools[variant_name] = {
			"available": [] as Array[OrbitalNode],
			"in_use": [] as Array[OrbitalNode],
			"scene": RESOURCE_SCENES[variant_name]
		}
		_initialize_pool(variant_name)

func _initialize_pool(variant_name: String) -> void:
	for i in initial_pool_size:
		_create_instance(variant_name)

func _create_instance(variant_name: String) -> OrbitalNode:
	var pool_data = _pools[variant_name]
	var scene: PackedScene = pool_data["scene"]

	var instance := scene.instantiate() as OrbitalNode
	instance.process_mode = Node.PROCESS_MODE_DISABLED
	instance.visible = false

	instance.set_meta("pool_variant", variant_name)

	add_child(instance)

	instance.returned_to_pool.connect(_return_to_pool.bind(instance, variant_name))

	pool_data["available"].append(instance)
	return instance

func get_instance(variant_name: String, parent: Node) -> OrbitalNode:
	if not _pools.has(variant_name):
		push_error("ResourceNodePool: Unknown resource variant: %s" % variant_name)
		return null

	var pool_data = _pools[variant_name]
	var instance := _take_available(variant_name)

	if not instance:
		if can_grow:
			instance = _create_instance(variant_name)
			pool_data["available"].erase(instance)
		else:
			push_warning("ResourceNodePool: Pool exhausted for variant: %s" % variant_name)
			return null

	instance.reparent(parent)

	instance.process_mode = Node.PROCESS_MODE_INHERIT
	instance.visible = true

	pool_data["in_use"].append(instance)

	instance.on_spawn()

	return instance

func _take_available(variant_name: String) -> OrbitalNode:
	var available: Array = _pools[variant_name]["available"]
	while not available.is_empty():
		var candidate: Variant = available.pop_back()
		if is_instance_valid(candidate):
			return candidate
		push_error("ResourceNodePool: dropped a freed %s instance; something freed a pooled node instead of returning it" % variant_name)
	return null

func _return_to_pool(instance: OrbitalNode, variant_name: String) -> void:
	if not _pools.has(variant_name):
		return

	var pool_data = _pools[variant_name]

	if not instance in pool_data["in_use"]:
		return

	pool_data["in_use"].erase(instance)

	instance.on_despawn()

	instance.reparent(self)

	instance.process_mode = Node.PROCESS_MODE_DISABLED
	instance.visible = false

	pool_data["available"].append(instance)

func return_instance(instance: Variant) -> void:
	if typeof(instance) == TYPE_NIL:
		return
	if not is_instance_valid(instance):
		push_error("ResourceNodePool: a freed node was returned to the pool; pooled nodes must be returned, never freed")
		_prune_freed()
		return
	var variant_name = instance.get_meta("pool_variant", "") as String
	if variant_name != "" and _pools.has(variant_name):
		instance.returned_to_pool.emit()

func return_all() -> void:
	for variant_name in _pools.keys():
		var pool_data = _pools[variant_name]
		for instance in pool_data["in_use"].duplicate():
			if is_instance_valid(instance):
				instance.returned_to_pool.emit()
	_prune_freed()

# Freed instances must never be handed out.
func _prune_freed() -> void:
	for variant_name in _pools.keys():
		var pool_data = _pools[variant_name]
		for key in ["available", "in_use"]:
			pool_data[key] = pool_data[key].filter(func(i): return is_instance_valid(i))

func get_stats() -> Dictionary:
	var stats = {}
	for variant_name in _pools.keys():
		var pool_data = _pools[variant_name]
		stats[variant_name] = {
			"available": pool_data["available"].size(),
			"in_use": pool_data["in_use"].size()
		}
	return stats
