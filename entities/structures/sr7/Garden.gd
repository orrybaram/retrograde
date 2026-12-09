extends Node2D
class_name Garden

## The garden in SRV-7's observatory globe (Observatory): a trellis up the middle on a deck
## across the globe's floor, and the plants bought off MOSS's carrier (StationGoods.PLANTS)
## in pots at its foot. The vine stands at the trellis's foot and climbs it, arching over the
## top once it is full; the fern stands to the left and the marigold to the right.
##
## The trellis comes with the globe (StationGoods.OBSERVATORY), empty until a plant is bought;
## before the globe is bought the garden isn't there at all (it hides with the glass). Each plant grows by
## the days since it was bought (`stage_for`): a sprout on the day, grown the next two days,
## full from the third. It is drawn inside the glass, over its dark fill and under its frame
## ribs (it sits first among the Glass polygon's children).
##
## The storm takes it all: on the wrecked station (StormDamage) none of it shows. The plants
## stay in the ledger; the station just doesn't show them.

## How far along a plant is. NONE is a plant that isn't owned (or the wreck, where none show).
enum Stage { NONE = -1, SPROUT, GROWN, FULL }

## Every garden joins this group (Garden.find).
const GROUP := &"garden"
## Each Stage's name, as pt.garden() reports it.
const STAGE_NAMES := {Stage.NONE: "none", Stage.SPROUT: "sprout", Stage.GROWN: "grown", Stage.FULL: "full"}
## The last day count a plant is still GROWN on; past it, FULL.
const GROWN_UNTIL := 2

## The globe's middle (Observatory.CENTRE), the trellis's foot and the floor it stands on
## (the deck's top, px below the middle), and how high the post reaches (px above the middle).
const CENTRE := Vector2(55, 0)
const FLOOR := 28.0
const POST_TOP := -36.0
## The deck's half width, a little inside the glass at the floor.
const DECK_HALF := 38.0
## How far out the fern's and the marigold's pots stand from the post.
const SIDE_POT := 22.0
## The pixels of vine climbing the post, by Stage (SPROUT, GROWN, FULL).
const VINE_CLIMB: Array[int] = [10, 34, 58]
## The angle between the fern's fronds (radians).
const FROND_SPREAD := 0.36
## How far the full vine arches out over the trellis's top, each way.
const VINE_ARCH := 22

## The frame, the pots and the plants: the game's palette.
const FRAME := Colors.HULL_LIGHT
const DECK := Colors.HULL_MID
const POT := Colors.ORANGE
const POT_FOOT := Colors.HULL_DARK
const LEAF := Color(0.42, 0.55, 0.33, 1.0)  # Colors.SAGE gone deep green: stems and old leaves
const LEAF_NEW := Colors.SIGNAL_GREEN
const BUD := Colors.SAGE
const PETAL := Colors.ORANGE
const PETAL_LATE := Colors.RUST_RED
const BLOOM_HEART := Colors.YELLOW
## The seed of the garden's own RandomNumberGenerator, re-set every draw so the leaves come out
## the same each time (never RNG.rng: the garden is only a look).
const LEAF_SEED := 3530

## Each plant's Stage as it shows now (StationGoods id -> Stage).
var stages := {}
## True on the wrecked station: nothing is drawn.
var wrecked := false
var _rng := RandomNumberGenerator.new()


## The Stage a plant is at after `days_owned` days on the station (StationGoods.days_owned):
## NONE when not owned (-1), a SPROUT on the day it was bought, GROWN for the next two days,
## then FULL.
static func stage_for(days_owned: int) -> Stage:
	if days_owned < 0:
		return Stage.NONE
	if days_owned == 0:
		return Stage.SPROUT
	return Stage.GROWN if days_owned <= GROWN_UNTIL else Stage.FULL


## The Stage plant `id` is at in `progress` on calendar day `today`.
static func stage_of(progress: Progress, id: String, today: int) -> Stage:
	return stage_for(StationGoods.days_owned(progress, id, today))


## The garden in `tree`, or null.
static func find(tree: SceneTree) -> Garden:
	return tree.get_first_node_in_group(GROUP) as Garden


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group(StormDamage.GROUP)
	EventBus.planets_restored.connect(refresh)
	EventBus.day_started.connect(_on_day_started)
	EventBus.station_goods_bought.connect(_on_goods_bought)
	refresh()


## Reads the ledger and the day again and redraws: on a load or a new game
## (planets_restored), a new day, a purchase, the storm (SpaceStation.refresh_all).
func refresh() -> void:
	wrecked = not is_inside_tree() or StormDamage.shows(get_tree())
	var progress := _progress()
	var globe := StationGoods.owns(progress, StationGoods.OBSERVATORY)
	for id in StationGoods.PLANTS:
		stages[id] = stage_of(progress, id, Calendar.day) if globe and not wrecked else Stage.NONE
	visible = globe and not wrecked
	queue_redraw()


## The Stage plant `id` shows at now.
func stage(id: String) -> Stage:
	return stages.get(id, Stage.NONE)


## Whether the trellis shows (everywhere but the wreck).
func trellis_shown() -> bool:
	return is_visible_in_tree() and not wrecked


func _on_day_started(_day: int) -> void:
	refresh()


func _on_goods_bought(id: String) -> void:
	if id in StationGoods.PLANTS or id == StationGoods.OBSERVATORY:
		refresh()


func _progress() -> Progress:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	return gs.progress if gs else null


# --- Drawing ------------------------------------------------------------------------------
# Pixel art at world scale, after the picked design (the trader lab's "Central trellis"):
# every mark is a whole-pixel rect off the globe's middle.

func _draw() -> void:
	if wrecked:
		return
	_rng.seed = LEAF_SEED
	_draw_trellis()
	_draw_vine(stage(StationGoods.VINE))
	_draw_fern(stage(StationGoods.FERN))
	_draw_marigold(stage(StationGoods.MARIGOLD))


## A pixel (or a w by h block) at `at` off the globe's middle.
func _px(at: Vector2, color: Color, w := 1.0, h := 1.0) -> void:
	draw_rect(Rect2(CENTRE + at.round(), Vector2(w, h)), color)


## A leaf pixel: mostly the stage's colour, now and then the other shade (the garden's own RNG).
func _leaf(at: Vector2, color: Color) -> void:
	var other := LEAF_NEW if color == LEAF else LEAF
	_px(at, other if _rng.randf() < 0.12 else color)


## The deck across the floor, the post up the middle and its crossbars.
func _draw_trellis() -> void:
	_px(Vector2(-DECK_HALF, FLOOR), DECK, DECK_HALF * 2.0, 2.0)
	_px(Vector2(-DECK_HALF, FLOOR), Color(FRAME, 0.6), DECK_HALF * 2.0, 1.0)
	_px(Vector2(-1, POST_TOP), FRAME, 2.0, FLOOR - POST_TOP)
	var y := POST_TOP + 4.0
	while y < FLOOR - 2.0:
		_px(Vector2(-4, y), FRAME, 9.0, 1.0)
		y += 8.0


## A pot on the deck, centred on `x`, `w` px wide.
func _draw_pot(x: float, w: float) -> void:
	_px(Vector2(x - w * 0.5, FLOOR - 3.0), POT, w, 3.0)
	_px(Vector2(x - w * 0.5 + 1.0, FLOOR - 1.0), POT_FOOT, w - 2.0, 1.0)


## The vine in its pot at the post's foot, climbing it; full, it arches over the top.
func _draw_vine(at: Stage) -> void:
	if at == Stage.NONE:
		return
	_draw_pot(0.0, 8.0)
	var foot := FLOOR - 4.0
	for t in VINE_CLIMB[at]:
		var x := roundf(sin(t * 0.5) * 3.0)
		_leaf(Vector2(x, foot - t), LEAF)
		if t % 3 == 0:
			_leaf(Vector2(x + (1.0 if t % 6 else -1.0), foot - t), LEAF_NEW)
	if at != Stage.FULL:
		return
	var top := foot - VINE_CLIMB[Stage.FULL]
	for t in VINE_ARCH:
		var y := top + roundf(t * t * 0.04)
		_leaf(Vector2(t, y), LEAF)
		_leaf(Vector2(-t, y), LEAF if t % 3 else LEAF_NEW)
		if t % 4 == 2:
			_leaf(Vector2(t, y + 1), LEAF_NEW)
			_leaf(Vector2(-t, y + 1), LEAF_NEW)
	_px(Vector2(VINE_ARCH, top + roundf(VINE_ARCH * VINE_ARCH * 0.04)), BUD, 2.0, 2.0)
	_px(Vector2(-VINE_ARCH - 1, top + roundf(VINE_ARCH * VINE_ARCH * 0.04)), BUD, 2.0, 2.0)


## The fern in its pot to the left: fronds fanning up and out, more and longer as it grows.
func _draw_fern(at: Stage) -> void:
	if at == Stage.NONE:
		return
	var x0 := -SIDE_POT
	_draw_pot(x0, 6.0)
	var fronds: int = [2, 4, 6][at]
	var length: int = [5, 9, 13][at]
	var foot := Vector2(x0, FLOOR - 4.0)
	for i in fronds:
		var a := -PI * 0.5 + (i - (fronds - 1) * 0.5) * FROND_SPREAD
		for t in range(1, length + 1):
			var p := foot + Vector2(cos(a) * t + signf(cos(a)) * t * t * 0.03, sin(a) * t + t * t * 0.025)
			_leaf(p, LEAF_NEW if t > length - 2 else LEAF)
			if t % 3 == 0 and t < length - 1:
				_leaf(p + Vector2.LEFT, LEAF_NEW)
				_leaf(p + Vector2.RIGHT, LEAF_NEW)


## The marigold in its pot to the right: a leafy stem, an orange bloom with a yellow heart
## once grown, and a second, rust-red bloom on a side shoot when full.
func _draw_marigold(at: Stage) -> void:
	if at == Stage.NONE:
		return
	var x0 := SIDE_POT
	_draw_pot(x0, 6.0)
	var foot := FLOOR - 4.0
	var length: int = [4, 10, 15][at]
	_px(Vector2(x0, foot - length + 1), LEAF, 1.0, length)
	_leaf(Vector2(x0 - 1, foot - floorf(length / 2.0)), LEAF_NEW)
	_leaf(Vector2(x0 + 1, foot - floorf(length / 3.0)), LEAF_NEW)
	if at == Stage.SPROUT:
		_px(Vector2(x0 - 1, foot - length), LEAF_NEW, 3.0, 1.0)
		return
	_leaf(Vector2(x0 - 2, foot - floorf(length / 2.0) - 1), LEAF)
	_draw_bloom(Vector2(x0, foot - length - 1), PETAL)
	if at != Stage.FULL:
		return
	var shoot := foot - 6.0
	for i in 3:
		_px(Vector2(x0 + 1 + i, shoot - 1 - i), LEAF)
	_draw_bloom(Vector2(x0 + 4, shoot - 5), PETAL_LATE)


## One bloom centred on `at`: a ring of petals round a yellow heart.
func _draw_bloom(at: Vector2, petal: Color) -> void:
	_px(at + Vector2(-1, -1), petal, 3.0, 3.0)
	_px(at + Vector2(-2, 0), petal)
	_px(at + Vector2(2, 0), petal)
	_px(at + Vector2(0, -2), petal)
	_px(at, BLOOM_HEART)
