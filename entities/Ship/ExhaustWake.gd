class_name ExhaustWake
extends Node2D

var twins: Dictionary[GPUParticles2D, GPUParticles2D] = {}
var origin := Vector2.ZERO
const DRAWN_WITHIN := 4000.0
const NOT_COPIED: Array[StringName] = [&"direction", &"emission_shape_offset",
	&"resource_local_to_scene", &"resource_name", &"resource_path", &"script"]
static var _copied: Array[StringName] = []


func follow(sources: Array) -> void:
	origin = get_parent().global_position if get_parent() is Node2D else Vector2.ZERO
	global_transform = Transform2D(0.0, origin)
	for p: GPUParticles2D in sources:
		if p == null:
			continue
		var twin := GPUParticles2D.new()
		twin.name = p.name
		twin.local_coords = true
		twin.texture = p.texture
		twin.material = p.material
		twin.process_material = (p.process_material as ParticleProcessMaterial).duplicate() \
			if p.process_material else null
		twin.amount = p.amount
		twin.lifetime = p.lifetime
		twin.emitting = false
		add_child(twin)
		twins[p] = twin
		p.amount_ratio = 0.0
	sync()


func carry(by: Vector2) -> void:
	origin += by
	global_transform = Transform2D(0.0, origin)


func _process(_dt: float) -> void:
	sync()


func sync() -> void:
	global_transform = Transform2D(0.0, origin)
	for p: GPUParticles2D in twins:
		var twin := twins[p]
		if twin.amount != p.amount:
			twin.amount = p.amount
		if twin.lifetime != p.lifetime:
			twin.lifetime = p.lifetime
		if twin.one_shot != p.one_shot:
			twin.one_shot = p.one_shot
		if twin.explosiveness != p.explosiveness:
			twin.explosiveness = p.explosiveness
		if twin.speed_scale != p.speed_scale:
			twin.speed_scale = p.speed_scale
		var src := p.process_material as ParticleProcessMaterial
		var dst := twin.process_material as ParticleProcessMaterial
		if src and dst:
			_copy(src, dst)
			var turn := p.global_rotation
			var dir := Vector2(src.direction.x, src.direction.y).rotated(turn)
			dst.direction = Vector3(dir.x, dir.y, 0.0)
			var at := to_local(p.global_position)
			dst.emission_shape_offset = Vector3(at.x, at.y, 0.0)
			twin.visibility_rect = Rect2(at - Vector2.ONE * DRAWN_WITHIN, Vector2.ONE * DRAWN_WITHIN * 2.0)
		twin.emitting = p.emitting and p.is_visible_in_tree()


static func _copy(src: ParticleProcessMaterial, dst: ParticleProcessMaterial) -> void:
	if _copied.is_empty():
		for prop in src.get_property_list():
			if prop["usage"] & PROPERTY_USAGE_STORAGE and not StringName(prop["name"]) in NOT_COPIED:
				_copied.append(StringName(prop["name"]))
	for key in _copied:
		var v: Variant = src.get(key)
		if dst.get(key) != v:
			dst.set(key, v)
