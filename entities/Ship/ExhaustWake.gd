class_name ExhaustWake
extends Node2D

## Where the ship's exhaust trails are drawn. The ship's own GPUParticles2D (thruster, boost,
## side) stay what the flight code steers, but never draw; each has a twin here that does.
##
## The twins live in this node's frame, which never turns and never follows the ship's flight:
## it stands still in the world, so a trail is left behind where it was blown, as world-space
## particles would be. It moves only when a planet's layer carries the ship (PlanetDescent
## puts it somewhere new as the layer grows or shrinks): the frame is shifted the same way,
## so the trail stays behind the ship instead of being overtaken, and it doesn't swing round
## when the ship spins.

## Each of the ship's exhausts and its twin here.
var twins: Dictionary[GPUParticles2D, GPUParticles2D] = {}
## Where the frame sits in the world.
var origin := Vector2.ZERO
## Half the size of the box round the nozzle a trail is drawn within (it is culled outside it):
## the frame can be far off, so the box is kept on the ship rather than on this node.
const DRAWN_WITHIN := 4000.0


## Take over drawing `sources` (children of the ship this is a child of).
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
		p.amount_ratio = 0.0  # it is steered, but never draws
	sync()


## The ship was carried `by` with a layer: so is the trail.
func carry(by: Vector2) -> void:
	origin += by
	global_transform = Transform2D(0.0, origin)


func _process(_dt: float) -> void:
	sync()


## Copy how each exhaust is steered onto its twin: where its nozzle is and which way it blows,
## now in this frame, and everything else as it is.
func sync() -> void:
	# The ship moves this node with it; put it back where the frame is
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


## Every stored setting of `src` onto `dst` that differs (direction and offset are this frame's).
static func _copy(src: ParticleProcessMaterial, dst: ParticleProcessMaterial) -> void:
	for prop in src.get_property_list():
		if not (prop["usage"] & PROPERTY_USAGE_STORAGE):
			continue
		var key: StringName = prop["name"]
		if key == &"direction" or key == &"emission_shape_offset" or key == &"resource_local_to_scene" \
				or key == &"resource_name" or key == &"resource_path" or key == &"script":
			continue
		var v: Variant = src.get(key)
		if dst.get(key) != v:
			dst.set(key, v)
