extends OrbitalNode
class_name ScrapNode

## Harvestable scrap. Extends OrbitalNode with hits, trophy status, kind, and amount.
## Four-state machine: ScrapIdleState → ScrapInRangeState → ScrapHarvestingState → ScrapDepletedState.
## Each hit is a hold-and-release timing check (see HarvestTiming). A hit no longer knocks
## gems loose: what it would have knocked loose is added to `block_value`, and the last hit
## fells the scrap into one ScrapBlock worth that much, for the ship to tow home. HP mirrors
## hits left for visuals.
## Returns to pool via ResourceNodePool after the depletion animation completes.
##
## Scrap passes for debris until a Sweep finds it: dark, no sparkles, a plain debris echo on
## the minimap. It can be cut all the same, for the same pay: the torch lights it up too, only
## without the fanfare. A ring reaching it lights it up for the rest of its spawn and sends one
## cream ring back. It is not an answer - nothing purple - scrap is not part of the Titan,
## it only shows itself.
##
## Found, it can be read up close like a Mount (a discoverable Readout):
## every piece shares the key `scrap` (`scrap_trophy` for a trophy), so the first one read
## files the Log's Record for scrap and the rest only show their rows.

signal harvest_started
signal harvest_stopped
signal resource_depleted
signal can_harvest_changed(can_harvest: bool)

@export var kind: String = "Scrap"
@export var amount: int = 1
@export var max_amount: int = 1
@export var base_hp: float = 30.0

const NORMAL_HITS := 3
const TROPHY_HITS := 5
## How close the ship comes to read found scrap: tighter than a Mount's, since scrap sits
## among debris and only the nearest thing in reach reads.
const READOUT_REACH := 140.0

## What unfound scrap is tinted down to: the colour of the ring's debris.
const DORMANT_COLOR := Colors.HULL_MID
## The flash as a ring finds it (a brightness multiplier), and how long it takes to settle.
const REVEAL_FLASH := 1.8
const REVEAL_TIME := 0.6
## The ring it sends back when found: how far it reaches, how long it takes, how bright.
const REVEAL_ECHO_RADIUS := 90.0
const REVEAL_ECHO_TIME := 1.0
const REVEAL_ECHO_ALPHA := 0.9
const REVEAL_ECHO_WIDTH := 2.0
## The share of its gems' worth a trophy's cuts pay (cut_value): about twice plain scrap.
const TROPHY_VALUE_SHARE := 0.5
## How long a piece that was cut up waits before going back to the pool (s).
const DEPLETE_DELAY := 0.3
## Show-once flag (RobotRadio.has_seen): Dalla has told the pilot how to cut (CrewLesson).
const CUT_EXPLAINED := &"crew_cut_explained"

@export var is_trophy: bool = false:
	set(value):
		is_trophy = value
		_sync_readout()
		if is_node_ready() and is_trophy:
			_activate_trophy()

var _ship_in_range: Ship = null
var _is_depleted: bool = false
var sparkle_particles: SparkleParticles = null
var _trophy_pulse_tween: Tween = null
var _state_machine: StateMachine
var health_component: HealthComponent
var _shape_instance: Node2D = null
var timing: HarvestTiming = null  # created lazily when a harvest starts; null = untouched
var _readout: Readout = null
var hits_left: int = NORMAL_HITS
## Stores the cuts so far have earned: the value of the block the last cut fells.
var block_value := 0
## The grade of each cut so far (HarvestTiming.Grade): how its block looks.
var cut_grades: Array[int] = []
## Which of _shape_scenes() this piece was built from; its block takes the matching outline.
var shape_index := 0
## Found this spawn, by a Sweep ring or by cutting into it. Until then it looks like debris.
var revealed := false
var _reveal_tween: Tween = null
## Draws the piece from the first cut on (ScrapCutFx), its own polygons hidden. Null until then.
var cut_fx: ScrapCutFx = null
var _hidden_art: Array[Polygon2D] = []

const _SHAPE_SCENES := [
	preload("res://entities/resources/ScrapShapes/ScrapShape0.tscn"),
	preload("res://entities/resources/ScrapShapes/ScrapShape1.tscn"),
	preload("res://entities/resources/ScrapShapes/ScrapShape2.tscn"),
	preload("res://entities/resources/ScrapShapes/ScrapShape3.tscn"),
	preload("res://entities/resources/ScrapShapes/ScrapShape4.tscn"),
	preload("res://entities/resources/ScrapShapes/ScrapShape5.tscn"),
]

func _ready() -> void:
	_uses_harvest_detection = true  # on_spawn turns monitorable back on for HarvestCone
	revealed = not _hides_until_pinged()
	monitoring = false  # HarvestCone detects us via area_entered; we don't body-detect the ship
	_load_shape()  # before super so OrbitalNode caches CollisionArea from the shape sub-scene
	super._ready()
	# Only scrap that hides is read this way; a container or a derelict says what it is by shape
	if _hides_until_pinged():
		_add_readout()

	health_component = HealthComponent.new()
	health_component.name = "HealthComponent"
	health_component.max_hp = base_hp
	add_child(health_component)

	add_to_group("resource_nodes")
	add_to_group("sonar_listeners")
	if not revealed:
		_go_dark()

	# Register with EventBus
	EventBus.register_resource_node(self)

	# Initialize max_amount if not set
	if max_amount == 0:
		max_amount = amount

	# Trophy roll for pre-placed (non-pooled) nodes. Pooled nodes roll in on_spawn().
	if not has_meta("pool_variant") and _rolls_trophy():
		is_trophy = RNG.rng.randi() % 10 == 0

	# Build state machine programmatically — no scene changes required
	var sm := StateMachine.new()
	sm.name = "StateMachine"
	sm.initial_state_name = "ScrapIdleState"
	var s_idle := ScrapIdleState.new()
	s_idle.name = "ScrapIdleState"
	var s_in_range := ScrapInRangeState.new()
	s_in_range.name = "ScrapInRangeState"
	var s_harvesting := ScrapHarvestingState.new()
	s_harvesting.name = "ScrapHarvestingState"
	var s_depleted := ScrapDepletedState.new()
	s_depleted.name = "ScrapDepletedState"
	sm.add_child(s_idle)
	sm.add_child(s_in_range)
	sm.add_child(s_harvesting)
	sm.add_child(s_depleted)
	add_child(sm)
	_state_machine = sm


## Denser salvage than the debris around it, and still under a third of the ship (3.0) at
## most: 0.2 to 0.9 (a container is held to the 0.9).
func _density() -> float:
	return 0.004

func _mass_range() -> Vector2:
	return Vector2(0.2, 0.9)

func _load_shape() -> void:
	# Remove old inline shape nodes (legacy Scrap1-5 scene structure)
	for node_name: String in ["Polygon2D", "CollisionArea"]:
		var old := get_node_or_null(node_name)
		if old:
			old.free()
	# Also handle Node2D wrapper pattern (some old scenes wrap CollisionArea in a Node2D)
	for child: Node in get_children():
		if child is Node2D and child.get_node_or_null("CollisionArea"):
			child.free()
			break

	var scenes := _shape_scenes()
	shape_index = RNG.rng.randi() % scenes.size()
	var packed: PackedScene = scenes[shape_index]
	_shape_instance = packed.instantiate() as Node2D
	if not _shape_instance:
		return
	add_child(_shape_instance)

	var cshape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if cshape and cshape.shape is CircleShape2D:
		(cshape.shape as CircleShape2D).radius = _shape_instance.get("collision_radius")


## Whether a trophy breathes to draw the eye. Off for anything whose shape is the point:
## a rare lump of scrap wants noticing, a sealed container wants to look sealed.
func _pulses_when_trophy() -> bool:
	return true

## Whether this hides as debris until a Sweep finds it. Off for anything whose shape already
## says what it is: a sealed container, a derelict hull.
func _hides_until_pinged() -> bool:
	return true

func _add_readout() -> void:
	Readout.register_kind("scrap", "SCRAP", "", "SALVAGE", [
		ReadoutRow.make("HITS", "%d TO BREAK" % NORMAL_HITS), ReadoutRow.make("YIELD", "MOSTLY SHARDS")])
	Readout.register_kind("scrap_trophy", "SCRAP", "TROPHY", "SALVAGE", [
		ReadoutRow.make("HITS", "%d TO BREAK" % TROPHY_HITS), ReadoutRow.make("YIELD", "GEM OR BETTER")])
	_readout = Readout.new()
	_readout.name = "Readout"
	_readout.heading = "SCRAP"
	_readout.category = "SALVAGE"
	_readout.reach = READOUT_REACH
	_readout.discoverable = true
	add_child(_readout)
	_sync_readout()

## A trophy is filed as its own kind.
func _sync_readout() -> void:
	if _readout:
		_readout.key = "scrap_trophy" if is_trophy else "scrap"
		_readout.title = "TROPHY" if is_trophy else ""

## Whether the minimap shows this as a plain debris smudge: until a Sweep finds it.
func echoes_as_debris() -> bool:
	return not (revealed or _is_depleted)

## Readable (Readout.discoverable) once a Sweep has found it, until it is cut apart.
func is_found() -> bool:
	return revealed and not _is_depleted and is_in_group("resource_nodes")

## What found scrap reads as up close: whether it has been cut into, how many hits are left,
## and what it tends to give (GemData.roll: a trophy rolls no shards on a clean hit).
func readout_rows() -> Array[ReadoutRow]:
	var full := TROPHY_HITS if is_trophy else NORMAL_HITS
	return [ReadoutRow.make("STATE", "INTACT" if hits_left >= full else "CUT"),
		ReadoutRow.make("HITS", "%d TO BREAK" % hits_left),
		ReadoutRow.make("YIELD", "GEM OR BETTER" if is_trophy else "MOSTLY SHARDS")]

## A ring has to reach the scrap itself.
func sonar_point() -> Vector2:
	return global_position

func on_sonar_touched(_strength := 1.0) -> void:
	# Pooled nodes keep the group but drop out of resource_nodes
	if revealed or _is_depleted or not is_in_group("resource_nodes"):
		return
	reveal()

## A Sweep (the ship's own ring, not SRV-7's dish) got here: found just now or long since,
## the ship has been shown a live chunk of scrap, whether or not it can cut it.
func on_swept() -> void:
	if not _is_depleted and is_in_group("resource_nodes"):
		EventBus.scrap_swept.emit()

## Light up: flash bright and settle to its own colour, sparkles fading in, and one cream ring
## goes back out to say it was found (animated reveals only). From here on it
## is on the minimap as scrap. `animate` false snaps straight to lit.
func reveal(animate := true) -> void:
	# No trophies on the first day: one lit then turns out plain
	if is_trophy and _hides_until_pinged() and _on_first_day():
		_make_plain()
	revealed = true
	if _reveal_tween:
		_reveal_tween.kill()
		_reveal_tween = null
	var sparkles := get_node_or_null("SparkleParticles") as CanvasItem
	if animate:
		Sfx.play(&"scrap_reveal")
		var echo := SonarEcho.answer(self, Vector2.ZERO, Colors.CREAM, 1)
		echo.end_radius = REVEAL_ECHO_RADIUS
		echo.lifetime = REVEAL_ECHO_TIME
		echo.max_alpha = REVEAL_ECHO_ALPHA
		echo.width = REVEAL_ECHO_WIDTH
		_reveal_tween = create_tween().set_parallel()
		if _shape_instance:
			_shape_instance.modulate = Color(REVEAL_FLASH, REVEAL_FLASH, REVEAL_FLASH)
			_reveal_tween.tween_property(_shape_instance, "modulate", Color.WHITE, REVEAL_TIME) \
				.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		if sparkles:
			_reveal_tween.tween_property(sparkles, "modulate:a", 1.0, REVEAL_TIME)
	else:
		if _shape_instance:
			_shape_instance.modulate = Color.WHITE
		if sparkles:
			sparkles.modulate.a = 1.0
	if is_trophy:
		_start_trophy_pulse()

## Whether the story is on the prologue's first day.
func _on_first_day() -> bool:
	var gs := get_tree().get_first_node_in_group(&"game_state") if is_inside_tree() else null
	return gs != null and gs.get("progress") != null and gs.get("progress").stage() == Progress.Stage.DAY_1

## Whether the pilot knows how to cut: on the prologue's first day, not until Dalla has
## explained it (or a block has gone in all the same). Nothing offers a cut before that.
func cut_explained() -> bool:
	if not _on_first_day() or RobotRadio.has_seen(CUT_EXPLAINED):
		return true
	var progress: Progress = get_tree().get_first_node_in_group(&"game_state").get("progress")
	return progress.blocks_today() > 0

## A trophy made ordinary scrap.
func _make_plain() -> void:
	is_trophy = false
	if _trophy_pulse_tween:
		_trophy_pulse_tween.kill()
		_trophy_pulse_tween = null
	timing = null
	hits_left = NORMAL_HITS
	if health_component:
		health_component.reset()
	if sparkle_particles:
		sparkle_particles.is_trophy = false
		sparkle_particles = null

## Pass for debris: tinted down to DORMANT_COLOR, sparkles hidden. (Sparkles go by alpha,
## not `visible`: _find_visual_node() turns every Node2D child visible.)
func _go_dark() -> void:
	revealed = false
	if _reveal_tween:
		_reveal_tween.kill()
		_reveal_tween = null
	if _shape_instance:
		_shape_instance.modulate = _dormant_tint()
	var sparkles := get_node_or_null("SparkleParticles") as CanvasItem
	if sparkles:
		sparkles.modulate.a = 0.0

## The modulate that takes this shape's main colour to DORMANT_COLOR.
func _dormant_tint() -> Color:
	for child in _shape_instance.get_children():
		if child is Polygon2D:
			var c := (child as Polygon2D).color
			return Color(
				minf(DORMANT_COLOR.r / maxf(c.r, 0.01), 1.0),
				minf(DORMANT_COLOR.g / maxf(c.g, 0.01), 1.0),
				minf(DORMANT_COLOR.b / maxf(c.b, 0.01), 1.0))
	return DORMANT_COLOR

## The shapes this node can be built from, one picked at random. Subclasses override it
## to look like something in particular rather than like generic wreckage.
func _shape_scenes() -> Array:
	return _SHAPE_SCENES

func _register_with_minimap() -> void:
	if skip_minimap_registration:
		return
	var minimap = Minimap.get_instance(get_tree())
	if minimap:
		# Unregister any existing target first to prevent orphaned targets
		if minimap_target:
			minimap.unregister_target(minimap_target)
		minimap_target = ResourceMinimapTarget.new(self)
		minimap.register_target(minimap_target)
	# Until a Sweep finds it, it echoes as debris
	_register_debris_echo()

func _process(delta: float) -> void:
	if _state_machine and _state_machine.current_state:
		_state_machine.current_state.process(delta)

func is_harvesting() -> bool:
	return _state_machine != null and _state_machine.current_state is ScrapHarvestingState

## The sweep the meter draws, or null before the first press. (An ore seam answers the
## same three, so HarvestMeter follows either one.)
func harvest_timing() -> HarvestTiming:
	return timing

## True once there is nothing left to take and the meter should stop following it.
func harvest_spent() -> bool:
	return _is_depleted or amount <= 0

## True while the ship is cutting this scrap or could cut it again right now: the meter
## stays up between cuts instead of handing back to the prompt.
func harvest_engaged() -> bool:
	var state := _state_machine.current_state if _state_machine else null
	if state is ScrapHarvestingState:
		return true
	var in_range := state as ScrapInRangeState
	return in_range != null and in_range.can_harvest()

func _update_visual() -> void:
	if _is_depleted or cut_fx:
		return

	var visual = _find_visual_node()
	if not visual:
		return

	var depletion_ratio = health_component.get_hp_ratio() if health_component else 1.0

	if visual is ColorRect:
		var color_rect = visual as ColorRect
		var base_size = color_rect.custom_minimum_size if color_rect.custom_minimum_size != Vector2.ZERO else Vector2(30, 30)
		var new_size = base_size * depletion_ratio
		color_rect.size = new_size
		color_rect.offset_left = -new_size.x / 2.0
		color_rect.offset_top = -new_size.y / 2.0
		color_rect.offset_right = new_size.x / 2.0
		color_rect.offset_bottom = new_size.y / 2.0
		var alpha = lerp(0.3, 1.0, depletion_ratio)
		color_rect.modulate = Color(color.r, color.g, color.b, alpha)
		return

	if visual is Polygon2D:
		var polygon = visual as Polygon2D
		if not polygon.has_meta("original_scale"):
			polygon.set_meta("original_scale", polygon.scale)

		var original_scale = polygon.get_meta("original_scale") as Vector2
		var scale_factor = max(depletion_ratio, min_scale)
		polygon.scale = original_scale * scale_factor

		var original_color = polygon.color
		var alpha = lerp(0.3, 1.0, depletion_ratio)
		polygon.color = Color(original_color.r, original_color.g, original_color.b, alpha)
		return

	if "scale" in visual:
		if not visual.has_meta("original_scale"):
			visual.set_meta("original_scale", visual.scale)

		var original_scale = visual.get_meta("original_scale") as Vector2
		visual.scale = original_scale * depletion_ratio

	if "modulate" in visual:
		var alpha = lerp(0.3, 1.0, depletion_ratio)
		visual.modulate = Color(color.r, color.g, color.b, alpha)

func _deplete_resource() -> void:
	if _is_depleted:
		return

	_is_depleted = true
	resource_depleted.emit()
	hold_lock(false)

	# Disable all collision so ship can't interact.
	# Also disconnect body_shape_entered — Godot can fire it during reparent even with monitoring=false,
	# which would trigger the bounce code and kick the ship.
	monitoring = false
	monitorable = false
	if _collision_area_cached:
		_collision_area_cached.monitoring = false
		_collision_area_cached.monitorable = false
		if _collision_area_cached.body_shape_entered.is_connected(_on_collision_area_entered):
			_collision_area_cached.body_shape_entered.disconnect(_on_collision_area_entered)

	EventBus.unregister_resource_node(self)

	_unregister_from_minimap()

	# Visual is already hidden by the pop animation — return to pool immediately
	returned_to_pool.emit()


func on_spawn() -> void:
	super.on_spawn()  # OrbitalNode.on_spawn() restores monitorable = true

	# Reconnect collision handler (disconnected on depletion to prevent reparent physics artifacts)
	if _collision_area_cached and not _collision_area_cached.body_shape_entered.is_connected(_on_collision_area_entered):
		_collision_area_cached.body_shape_entered.connect(_on_collision_area_entered)

	if not is_in_group("resource_nodes"):
		add_to_group("resource_nodes")

	EventBus.register_resource_node(self)

	timing = null
	hits_left = NORMAL_HITS
	block_value = 0
	cut_grades.clear()
	if _hides_until_pinged():
		_go_dark()

	# Trophy roll for pooled nodes (junk never rolls one)
	is_trophy = _rolls_trophy() and RNG.rng.randi() % 10 == 0

	# Reset state machine for new spawn cycle
	if _state_machine:
		_state_machine.change_state("ScrapIdleState")

func on_despawn() -> void:
	# Reset state machine first — triggers state cleanup (beam stop, lock, ship state, etc.)
	if _state_machine and not (_state_machine.current_state is ScrapIdleState):
		_state_machine.change_state("ScrapIdleState")

	# Unregister from EventBus
	EventBus.unregister_resource_node(self)

	hold_lock(false)

	# Remove from group
	if is_in_group("resource_nodes"):
		remove_from_group("resource_nodes")

	_drop_cut_fx()

	# Reset state variables
	_is_depleted = false
	_ship_in_range = null

	if _reveal_tween:
		_reveal_tween.kill()
		_reveal_tween = null

	# Reset trophy state
	if _trophy_pulse_tween:
		_trophy_pulse_tween.kill()
		_trophy_pulse_tween = null
	if sparkle_particles:
		sparkle_particles.is_trophy = false
		sparkle_particles = null
	is_trophy = false

	# Reset resource amounts and HP
	amount = 0
	max_amount = 0
	timing = null
	hits_left = NORMAL_HITS
	block_value = 0
	cut_grades.clear()
	health_component.max_hp = base_hp
	health_component.reset()

	super.on_despawn()

## Hold the lock brackets (ReadoutLock) on this piece while `on`, so the player sees which
## piece a harvest press will cut.
func hold_lock(on: bool) -> void:
	if is_inside_tree():
		get_tree().call_group("readout_lock", "hold", self, on)

## What the lock brackets close around.
func world_bounds() -> Rect2:
	return cut_fx.bounds() if cut_fx else Readout.drawn_bounds(self)

func max_hits() -> int:
	return TROPHY_HITS if is_trophy else NORMAL_HITS

func _rolls_trophy() -> bool:
	return true

## Gem ids knocked loose by a hit (called after hits_left is decremented).
func drops_for_hit(grade: HarvestTiming.Grade, final: bool) -> Array[String]:
	return GemData.drops_for_hit(grade, final, is_trophy, RNG.rng)

## What a hit's `drops` add to the block. Found trophy scrap rolls far richer gems over more
## hits, so it pays only a share of them; a container or a derelict pays in full.
func cut_value(drops: Array[String]) -> int:
	var worth := GemData.ids_value(drops)
	return roundi(worth * TROPHY_VALUE_SHARE) if is_trophy and _hides_until_pinged() else worth

## Fell what is left of this scrap into `world` as one ScrapBlock worth `block_value`, in its
## place and moving as it moved. It is put clear of `ship` (and of this piece's own body,
## about to go back to the pool) for a moment, so it doesn't spring off what it overlaps.
func fell(world: Node, ship: Ship = null) -> ScrapBlock:
	var block := ScrapBlock.spawn_block(world, block_value, is_trophy, shape_index,
		global_position, global_rotation, get_orbital_velocity(), cut_grades)
	block.junk = is_in_group("debris_nodes")
	if cut_fx:
		block.build_from(cut_fx)
		cut_fx = null  # the block's now
	else:
		block.glow_fresh()
	# A crew ship fells scrap too, so it is heard from where it breaks
	Sfx.play_at(&"felled", global_position, 1.0 if is_trophy else clampf(block_value / 100.0, 0.0, 1.0))
	if ship and is_instance_valid(ship):
		block.part_from(ship, 1.0)
	if body:
		block.part_from(body, 1.0)
	return block

## A cut lands: the part it took comes away (ScrapCutFx).
func land_cut(grade: HarvestTiming.Grade) -> void:
	cut_grades.append(grade)
	if _engage_cut_fx():
		cut_fx.hit(grade)

## One of a crew ship's hits (CrewLesson), as clean as the pilot's best, with no hitstop or
## kick: it isn't their hit. Returns whether that was the last. Drops and pays nothing.
func crew_hit() -> bool:
	hits_left = maxi(hits_left - 1, 0)
	land_cut(HarvestTiming.Grade.PERFECT)
	return hits_left <= 0

## A crew ship's cut has felled this piece (CrewLesson): its block into `world`,
## and the piece spent, as the pilot's last cut leaves it.
func fell_by_crew(world: Node) -> ScrapBlock:
	var block := fell(world)
	amount = 0
	_state_machine.change_state("ScrapDepletedState")
	return block

func _pop_and_deplete() -> void:
	if not _hidden_art.is_empty():
		# Cut up: the pieces are on their way into the block, and nothing is left here to pop
		create_tween().tween_callback(_finish_depletion).set_delay(DEPLETE_DELAY)
		return
	Sfx.play_at(&"deplete", global_position)
	var visual = _find_visual_node()
	if visual:
		var pop_tween = create_tween()
		pop_tween.tween_property(visual, "scale", visual.scale * 1.2, 0.1).set_ease(Tween.EASE_OUT)
		pop_tween.tween_property(visual, "scale", Vector2.ZERO, 0.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BACK)
		pop_tween.tween_callback(_finish_depletion)
	else:
		_finish_depletion()

func _finish_depletion() -> void:
	if not _is_depleted:
		_deplete_resource()

## Show how far the cut in hand has got, and mirror it into HP. The seam burns while a ship is
## on it and cools once it lets go. A crew ship's cut is `crew`'s, on its own `crew_timing`.
func sync_harvest_visual(crew_timing: HarvestTiming = null, crew: Node2D = null) -> void:
	var now := crew_timing if crew_timing else timing
	var progress := now.progress if now else 0.0
	health_component.current_hp = health_component.max_hp * (hits_left - progress) / max_hits()
	var cutter := crew if crew else (_ship_in_range as Node2D if is_harvesting() else null)
	if cutter and is_instance_valid(cutter) and now:
		if _engage_cut_fx():
			cut_fx.hold(cutter, now)
	elif cut_fx:
		cut_fx.cool(progress)

## Hand the drawing of this piece to a ScrapCutFx, the first time a torch touches it.
func _engage_cut_fx() -> bool:
	if cut_fx:
		return true
	var art := Readout.drawn_polygons(self)
	if art.is_empty() or get_parent() == null:
		return false
	# The pulse would go on scaling art nobody sees
	if _trophy_pulse_tween:
		_trophy_pulse_tween.kill()
		_trophy_pulse_tween = null
	cut_fx = ScrapCutFx.new()
	get_parent().add_child(cut_fx)
	# What is left to take, counting a cut that has just landed
	cut_fx.take(self, art, max_hits() - maxi(cut_grades.size() - 1, 0))
	_hidden_art = art
	for poly in art:
		poly.visible = false
	var sparkles := get_node_or_null("SparkleParticles") as CanvasItem
	if sparkles:
		sparkles.visible = false
	return true

## Back to drawing itself, for the next spawn.
func _drop_cut_fx() -> void:
	if cut_fx and is_instance_valid(cut_fx):
		cut_fx.queue_free()
	cut_fx = null
	for poly in _hidden_art:
		if is_instance_valid(poly):
			poly.visible = true
	_hidden_art.clear()
	var sparkles := get_node_or_null("SparkleParticles") as CanvasItem
	if sparkles:
		sparkles.visible = true

## Freed rather than pooled: the fx is its sibling, not its child.
func _exit_tree() -> void:
	_drop_cut_fx()

func _activate_trophy() -> void:
	timing = null
	sparkle_particles = get_node_or_null("SparkleParticles") as SparkleParticles
	if not sparkle_particles:
		return

	sparkle_particles.is_trophy = true

	# Trophies take more hits (and drop more gems)
	hits_left = TROPHY_HITS
	health_component.reset()

	# Hidden scrap doesn't give itself away; reveal() starts the pulse
	if revealed:
		_start_trophy_pulse()

## Subtle scale pulse to catch the eye.
func _start_trophy_pulse() -> void:
	if _trophy_pulse_tween:
		return
	var visual = _find_visual_node() if _pulses_when_trophy() else null
	if visual:
		_trophy_pulse_tween = create_tween().set_loops()
		_trophy_pulse_tween.tween_property(visual, "scale", visual.scale * 1.15, 0.8).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
		_trophy_pulse_tween.tween_property(visual, "scale", visual.scale, 0.8).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
