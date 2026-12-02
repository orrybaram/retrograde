extends Node2D
class_name BerthDecoration

## Something on the pilot's berth (bought, once there is a store; nothing gives one yet): string lights along SR-7's dock
## arm, the crew pennant on a mast at its head, or a fern dome on the boom. It sits on the
## boom's top edge by the port, where the pilot's ship docks (the node's origin is the boom's
## head, and the item is drawn to its left and up), clear of Dalla's and Bex's berths under
## the boom.
##
## It shows the kind the ledger holds (Progress.BERTH_GIFT) while the story is in its
## prologue: SR-7 is whole until the storm. While the pilot picks, `preview` shows each item
## as it comes up in the choice row, over whatever is kept.
##
## Pixel art: every mark is a block PIXEL world px square, in the game's palette. The bulbs
## blink, the flag waves and the fronds sway off the node's own clock (_time), never a random
## number.
##
## After the storm it is found as debris (`spawn_debris`): the same item drawn broken (dead
## bulbs, the flag torn to a strip, the dome cracked with grey leaves) on a piece that drifts
## and slowly tumbles. The storm calls it; nothing here does.

const GROUP := &"berth_decorations"
const DEBRIS_GROUP := &"berth_debris"

const LIGHTS := "lights"
const PENNANT := "pennant"
const FERN := "fern"
## Every kind, in the order the gift's choice row cycles them.
const KINDS: Array[String] = [LIGHTS, PENNANT, FERN]
## What the choice row calls each one.
const NAMES := {LIGHTS: "STRING LIGHTS", PENNANT: "CREW PENNANT", FERN: "FERN DOME"}

## One block of the pixel art, world px.
const PIXEL := 3.0
## The bulbs' colours, in turn along the string.
const BULBS: Array[Color] = [Colors.MUSTARD, Colors.RUST_RED, Colors.SAGE, Colors.BLUE]
## The string's posts, x from the boom's head (blocks); it swags between each pair.
const LIGHT_POSTS: Array[int] = [-62, -42, -22, -2]
## How tall a post stands over the boom, and how far the string swags under a post's top.
const POST_HEIGHT := 6
const SWAG := 4
## The pennant's mast: x from the head, and its height (blocks).
const MAST_X := -9
const MAST_HEIGHT := 18
const FLAG_LENGTH := 13
const FLAG_HEIGHT := 6
## The fern dome: its centre's x from the head, and its radius (blocks).
const DOME_X := -28
const DOME_RADIUS := 8
## Fronds from the dome's floor, [dx, dy] in blocks (from the mockup's drawing).
const FRONDS := [[0, -1], [0, -2], [0, -3], [-1, -4], [1, -4], [-2, -3], [2, -3], [-3, -2],
		[3, -2], [0, -5], [-1, -6], [1, -6], [-2, -5], [2, -5]]

## A debris piece's default drift (px/s) and tumble (rad/s).
const DEBRIS_DRIFT := Vector2(14.0, -6.0)
const DEBRIS_SPIN := 0.35

## The kind shown while the pilot picks, over the kept one; empty for none.
var _preview := ""
## The kind this node draws now; empty draws nothing.
var kind := ""
## A debris piece (spawn_debris): drawn broken, drifting by `velocity`, turning by `spin`.
var debris := false
var velocity := Vector2.ZERO
var spin := 0.0
## The kept item has gone off as debris: the berth shows nothing from then on.
var _shed := false
## The node's own clock for the animation, s.
var _time := 0.0


## The kind `progress` holds as gifted, or "" (an old save, a pilot who never topped day 2).
static func chosen(progress: Progress) -> String:
	if progress == null:
		return ""
	var kept := progress.list(Progress.BERTH_GIFT)
	return kept[0] if not kept.is_empty() and kept[0] in KINDS else ""


## A debris piece of `kind`, not yet in a tree: centred on its own origin, drifting by
## `drift` and tumbling at `turn`.
static func make_debris(of_kind: String, drift := DEBRIS_DRIFT, turn := DEBRIS_SPIN) -> BerthDecoration:
	var piece := BerthDecoration.new()
	piece.name = "BerthDebris"
	piece.debris = true
	piece.kind = of_kind
	piece.velocity = drift
	piece.spin = turn
	return piece


func _ready() -> void:
	if debris:
		add_to_group(DEBRIS_GROUP)
		return
	add_to_group(GROUP)
	EventBus.planets_restored.connect(_on_world_restored)
	EventBus.prologue_stage_changed.connect(func(_s: int) -> void: refresh())
	EventBus.progress_marked.connect(_on_progress_marked)
	refresh.call_deferred()


## Matches the ledger (and any preview): a load, a new game, a pick, the stage moving on.
func refresh() -> void:
	if debris or not is_inside_tree():
		return
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	var kept := ""
	if gs and gs.progress.in_prologue() and not _shed:
		kept = chosen(gs.progress)
	_set_kind(_preview if _preview != "" else kept)


## Shows `of_kind` while the pilot picks it; "" goes back to the kept one.
func preview(of_kind: String) -> void:
	_preview = of_kind if of_kind in KINDS else ""
	refresh()


func previewing() -> String:
	return _preview


## Whether anything shows on the berth now.
func is_showing() -> bool:
	return kind != "" and visible


## The storm takes the item off the berth: a debris piece of it, added to `parent` where the
## item hung (in world space), drifting by `drift` and tumbling at `turn`. The berth shows
## nothing after. Null when there was nothing on it.
func spawn_debris(parent: Node, drift := DEBRIS_DRIFT, turn := DEBRIS_SPIN) -> BerthDecoration:
	if kind == "" or parent == null:
		return null
	var piece := make_debris(kind, drift, turn)
	var at := to_global(anchor(kind))
	parent.add_child(piece)
	piece.global_position = at
	piece.global_rotation = global_rotation
	_shed = true
	_preview = ""
	_set_kind("")
	return piece


## The middle of `of_kind`'s drawing, local px: a debris piece turns about it.
static func anchor(of_kind: String) -> Vector2:
	match of_kind:
		LIGHTS:
			return Vector2((LIGHT_POSTS[0] + LIGHT_POSTS[-1]) * 0.5, -POST_HEIGHT * 0.5) * PIXEL
		PENNANT:
			return Vector2(MAST_X + FLAG_LENGTH * 0.5, -MAST_HEIGHT * 0.6) * PIXEL
		FERN:
			return Vector2(DOME_X, -DOME_RADIUS * 0.5) * PIXEL
	return Vector2.ZERO


func _set_kind(to: String) -> void:
	kind = to
	visible = kind != ""
	queue_redraw()


## A new game or a load puts the world back: nothing has gone off the berth yet.
func _on_world_restored() -> void:
	_shed = false
	_preview = ""
	refresh()


func _on_progress_marked(of_kind: String, _key: String) -> void:
	if of_kind == Progress.BERTH_GIFT:
		refresh()


func _process(delta: float) -> void:
	if debris:
		position += velocity * delta
		rotation += spin * delta
	if kind == "":
		return
	_time += delta
	queue_redraw()


func _draw() -> void:
	if debris:
		draw_set_transform(-anchor(kind))
	match kind:
		LIGHTS:
			_draw_lights(debris)
		PENNANT:
			_draw_pennant(debris)
		FERN:
			_draw_fern(debris)


## One block at (x, y) blocks, `w` by `h` blocks.
func _px(x: float, y: float, c: Color, w := 1.0, h := 1.0) -> void:
	draw_rect(Rect2(Vector2(roundf(x), roundf(y)) * PIXEL, Vector2(w, h) * PIXEL), c)


func _draw_lights(broken: bool) -> void:
	var wire := Colors.HULL_MID if broken else Colors.HULL_LIGHT
	var bulb := 0
	for p in LIGHT_POSTS.size():
		var x: int = LIGHT_POSTS[p]
		for y in POST_HEIGHT:
			_px(x, -1 - y, wire)
		if p == LIGHT_POSTS.size() - 1:
			break
		# The string swags from this post's top to the next one's
		var to: int = LIGHT_POSTS[p + 1]
		var top := -POST_HEIGHT
		for i in range(1, to - x):
			var f := float(i) / (to - x)
			var y := top + sin(f * PI) * SWAG
			if broken and p == 1 and f > 0.4 and f < 0.7:
				continue  # snapped
			_px(x + i, y, wire)
			if i % 3 == 0:
				bulb += 1
				var c: Color = BULBS[bulb % BULBS.size()]
				var on := not broken and (int(floor(_time * 3.0)) + bulb) % 4 != 0
				if on:
					draw_circle((Vector2(x + i, y + 1.5) + Vector2(0.5, 0.0)) * PIXEL, PIXEL * 1.8, Color(c, 0.18))
				_px(x + i, y + 1, c if on else (Colors.HULL_DARK if broken else Colors.HULL_MID))


func _draw_pennant(broken: bool) -> void:
	var pole := Colors.HULL_MID if broken else Colors.CREAM_SOFT
	_px(MAST_X - 1, -1, Colors.HULL_MID if broken else Colors.HULL_LIGHT, 3, 1)
	var height := MAST_HEIGHT if not broken else MAST_HEIGHT - 4
	for y in height:
		_px(MAST_X, -2 - y, pole)
	var top := -1 - height
	var length := FLAG_LENGTH if not broken else 5
	for i in length:
		var h := maxi(1, roundi(FLAG_HEIGHT * (1.0 - float(i) / length)))
		var wave := 0.0
		if not broken:
			wave = roundf(sin(_time * 4.0 - i * 0.45) * 1.4 * float(i) / length)
		var c := Colors.HULL_DARK if broken else (Colors.MUSTARD if i % 5 == 2 else Colors.RUST_RED)
		_px(MAST_X + 1 + i, top + (FLAG_HEIGHT - h) / 2.0 + wave, c, 1, h)


func _draw_fern(broken: bool) -> void:
	var cx := DOME_X
	# The glass, then the plate it sits on
	if not broken:
		var glass := PackedVector2Array()
		for a in 25:
			var r := float(a) / 24.0 * PI
			glass.append(Vector2(cx + 0.5 + cos(r) * DOME_RADIUS, -1 - sin(r) * DOME_RADIUS) * PIXEL)
		draw_colored_polygon(glass, Color(Colors.BLUE_DARK, 0.35))
	_px(cx - 8, -1, Colors.HULL_MID if broken else Colors.HULL_LIGHT, 17, 1)
	_px(cx - 7, -2, Colors.HULL_DARK if broken else Colors.HULL_MID, 15, 1)
	var rim := Colors.HULL_MID if broken else Colors.BLUE
	for a in 41:
		var r := float(a) / 40.0 * PI
		if broken and a > 13 and a < 22:
			continue  # cracked open
		_px(cx + cos(r) * DOME_RADIUS, -2 - sin(r) * DOME_RADIUS, rim)
	var leaf := Colors.HULL_MID if broken else Colors.SAGE
	var sway := 0.0 if broken else roundf(sin(_time * 1.5))
	for f in FRONDS:
		var dx: int = f[0]
		var dy: int = f[1]
		_px(cx + dx + (sway if dy < -3 else 0.0), -2 + dy, leaf)
