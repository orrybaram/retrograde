extends Node2D
class_name BerthDecoration

## What the pilot has put up on their berth (bought at SR-7's store, DockStore): string lights
## along SR-7's dock arm, the crew pennant on a mast at its head, a fern dome and a neon sign
## on the boom. All of them can be up at once. They sit on the boom's top edge by the port,
## where the pilot's ship docks (the node's origin is the boom's head, and the items are drawn
## to its left and up), clear of Dalla's and Bex's berths under the boom.
##
## It shows every kind the ledger holds (Progress.BERTH_GIFT) while the story is in its
## prologue: SR-7 is whole until the storm.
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
const SIGN := "sign"
## Every kind, in the order they are drawn.
const KINDS: Array[String] = [LIGHTS, PENNANT, FERN, SIGN]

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
## The neon sign: its left edge's x from the head, its size (blocks), and its letters.
const SIGN_X := -56
const SIGN_SIZE := Vector2(20, 9)
const SIGN_ROWS: Array[String] = ["### ### ### #  #", "# # # # #   ## #", "# # ### ##  # ##", "# # #   #   #  #", "### #   ### #  #"]
## Fronds from the dome's floor, [dx, dy] in blocks (from the mockup's drawing).
const FRONDS := [[0, -1], [0, -2], [0, -3], [-1, -4], [1, -4], [-2, -3], [2, -3], [-3, -2],
		[3, -2], [0, -5], [-1, -6], [1, -6], [-2, -5], [2, -5]]

## A debris piece's default drift (px/s) and tumble (rad/s).
const DEBRIS_DRIFT := Vector2(14.0, -6.0)
const DEBRIS_SPIN := 0.35

## The kinds this node draws now.
var kinds: Array[String] = []
## A debris piece's kind.
var kind := ""
## A store sample (make_sample): drawn on its own in the store's window.
var sample := false
## A debris piece (spawn_debris): drawn broken, drifting by `velocity`, turning by `spin`.
var debris := false
var velocity := Vector2.ZERO
var spin := 0.0
## The kept item has gone off as debris: the berth shows nothing from then on.
var _shed := false
## The node's own clock for the animation, s.
var _time := 0.0


## The kinds `progress` holds as bought, in KINDS order.
static func owned(progress: Progress) -> Array[String]:
	var out: Array[String] = []
	if progress:
		for k in KINDS:
			if progress.holds(Progress.BERTH_GIFT, k):
				out.append(k)
	return out


## One for the store's window, showing nothing yet (show_sample).
static func make_sample() -> BerthDecoration:
	var d := BerthDecoration.new()
	d.name = "Sample"
	d.sample = true
	return d


## Shows `of_kind` alone; anything that is no decoration shows nothing.
func show_sample(of_kind: String) -> void:
	var one: Array[String] = []
	if of_kind in KINDS:
		one.append(of_kind)
	_set_kinds(one)


## A debris piece of `kind`, not yet in a tree: centred on its own origin, drifting by
## `drift` and tumbling at `turn`.
static func make_debris(of_kind: String, drift := DEBRIS_DRIFT, turn := DEBRIS_SPIN) -> BerthDecoration:
	var piece := BerthDecoration.new()
	piece.name = "BerthDebris"
	piece.debris = true
	piece.kind = of_kind
	piece.kinds = [of_kind]
	piece.velocity = drift
	piece.spin = turn
	return piece


func _ready() -> void:
	if debris:
		add_to_group(DEBRIS_GROUP)
		return
	if sample:
		return
	add_to_group(GROUP)
	EventBus.planets_restored.connect(_on_world_restored)
	EventBus.prologue_stage_changed.connect(func(_s: int) -> void: refresh())
	EventBus.progress_marked.connect(_on_progress_marked)
	refresh.call_deferred()


## Matches the ledger: a load, a new game, a purchase, the stage moving on.
func refresh() -> void:
	if debris or sample or not is_inside_tree():
		return
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	var up: Array[String] = []
	if gs and gs.progress.in_prologue() and not _shed:
		up = owned(gs.progress)
	_set_kinds(up)


## Whether anything shows on the berth now.
func is_showing() -> bool:
	return not kinds.is_empty() and visible


## The storm takes everything off the berth: a debris piece of each, added to `parent` where
## it hung (in world space), drifting by `drift` (each a little apart) and tumbling at `turn`.
## The berth shows nothing after.
func spawn_debris(parent: Node, drift := DEBRIS_DRIFT, turn := DEBRIS_SPIN) -> Array[BerthDecoration]:
	var out: Array[BerthDecoration] = []
	if parent == null:
		return out
	for i in kinds.size():
		var piece := make_debris(kinds[i], drift.rotated(0.35 * i), turn * (1.0 - 0.3 * i))
		var at := to_global(anchor(kinds[i]))
		parent.add_child(piece)
		piece.global_position = at
		piece.global_rotation = global_rotation
		out.append(piece)
	if not out.is_empty():
		_shed = true
		_set_kinds([])
	return out


## The middle of `of_kind`'s drawing, local px: a debris piece turns about it.
static func anchor(of_kind: String) -> Vector2:
	match of_kind:
		LIGHTS:
			return Vector2((LIGHT_POSTS[0] + LIGHT_POSTS[-1]) * 0.5, -POST_HEIGHT * 0.5) * PIXEL
		PENNANT:
			return Vector2(MAST_X + FLAG_LENGTH * 0.5, -MAST_HEIGHT * 0.6) * PIXEL
		FERN:
			return Vector2(DOME_X, -DOME_RADIUS * 0.5) * PIXEL
		SIGN:
			return Vector2(SIGN_X + SIGN_SIZE.x * 0.5, -SIGN_SIZE.y * 0.5 - 4.0) * PIXEL
	return Vector2.ZERO


func _set_kinds(to: Array[String]) -> void:
	kinds = to
	visible = not kinds.is_empty()
	queue_redraw()


## A new game or a load puts the world back: nothing has gone off the berth yet.
func _on_world_restored() -> void:
	_shed = false
	refresh()


func _on_progress_marked(of_kind: String, _key: String) -> void:
	if of_kind == Progress.BERTH_GIFT:
		refresh()


func _process(delta: float) -> void:
	if debris:
		position += velocity * delta
		rotation += spin * delta
	if kinds.is_empty():
		return
	_time += delta
	queue_redraw()


func _draw() -> void:
	if debris:
		draw_set_transform(-anchor(kind))
	for k in kinds:
		match k:
			LIGHTS:
				_draw_lights(debris)
			PENNANT:
				_draw_pennant(debris)
			FERN:
				_draw_fern(debris)
			SIGN:
				_draw_sign(debris)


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


func _draw_sign(broken: bool) -> void:
	var w := int(SIGN_SIZE.x)
	var h := int(SIGN_SIZE.y)
	# Two legs over the string lights, the board, the letters
	for x in [SIGN_X + 4, SIGN_X + w - 6]:
		_px(x, -8, Colors.HULL_MID, 2, 8)
	_px(SIGN_X, -8 - h, Colors.HULL_DARK, w, h)
	var on := not broken and fmod(_time, 4.0) > 0.15
	var c := Colors.RUST_RED if on else Colors.HULL_MID
	for y in SIGN_ROWS.size():
		for x in SIGN_ROWS[y].length():
			if SIGN_ROWS[y][x] == "#" and not (broken and x > 8 and x < 12):
				_px(SIGN_X + 2 + x, -6 - h + y, c)
