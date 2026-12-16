extends Control
class_name RideHome

## The way home after the reserve runs out (Main.tow_home), as much of it as the pilot is awake
## for: three glimpses on a black screen. Each is a small hard-edged window in a place of its own.
## A sound comes first, in the dark; then the picture is there, and then it isn't.
##
## With the crew about, Dalla has the ship clamped on her nose the way she hauls a block, and
## brings it in over SRV-7. With them gone, UNIT-7 limps it home on its own charge.
##
## The first two windows look onto a little world of their own. The last looks at the real
## SRV-7, as the night left it, where the ship already sits in its berth, hidden (Session).
##
## Main builds it under the UI's glow, beside the day's beat, and holds it between two blacks.
## Its subtitle also speaks for UNIT-7 over the game, before the ride. Built in code; nothing
## here draws from RNG.rng.

## Where each window sits on the 1280x720 screen: a tight box, a long slot, a wider view.
const FRAMES: Array[Rect2] = [
	Rect2(180, 170, 400, 310),
	Rect2(200, 280, 880, 150),
	Rect2(560, 150, 560, 320),
]
const SCREEN := Vector2(1280, 720)
## How close each window looks (screen px per world px).
const ZOOMS: Array[float] = [3.8, 2.6, 1.6]
## One glimpse, in seconds from its start: the sound, the picture on, the words, the picture off,
## and the dark after it.
const SOUND_AT := 0.3
const ON_AT := 0.7
const SAY_AT := 1.0
const OFF_AT := 2.75
const LENGTH := 3.3
const SAY_FOR := 2.1
const SUBTITLE_Y := 608.0
## The windows are drawn at the world's own pixel size (PixelPass).
const PIXEL := 2.0
## ...and turned down a little: under the UI's glow they come up brighter than the world does.
const WINDOW_LIGHT := 0.75
## How far the light of a dead ship is turned down.
const DEAD := 0.45
## The ship is held by its flank, its nose out to the side, as a block is held by its Lug.
const HELD_BY := Vector2(-1.0, -7.5)
const HELD_FACING := Vector2.UP
## How far off the berth (out from the pad, then along it) the last window finds the ship, and
## how fast it is closing (px/s).
const APPROACH := Vector2(78.0, 96.0)
const CLOSING := 24.0
const STARS := preload("res://scenes/StarField.tscn")

const CREW_SOUNDS: Array[StringName] = [&"clamp", &"burn_ignite", &"dock_clamp"]
const CREW_LINES := [["DALLA", "Got you."], [], ["FOREMAN", "Put the kid on the pad. Easy."]]
const UNIT_SOUNDS: Array[StringName] = [&"cough", &"burn_dry", &"dock_clamp"]
const UNIT_LINES := [[Names.GUIDE, "Come on. Catch."], [], [Names.GUIDE, "Nearly... there."]]

var subtitle: Subtitle

var _ground: ColorRect
var _page: Control
var _window: TextureRect
## Which glimpse is in the window now, 0..2, or -1 in the dark (a playtest reads it).
var glimpse := -1

## The glimpse on screen: its viewport, the rig in it, its sky, its flames, and its age.
var _view: SubViewport
var _rig: Node2D
var _sky: ShaderMaterial
var _flames: Array[GPUParticles2D] = []
var _hull: Node2D
var _age := 0.0
var _crew := true
var _drift := Vector2.ZERO
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	name = "RideHome"
	add_to_group("ride_home")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	theme = TerminalScreen.terminal_theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ground = ColorRect.new()
	_ground.color = Color.BLACK  # nothing for the glow to catch
	_ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ground.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ground.visible = false
	add_child(_ground)
	# The 1280x720 page, in the middle of whatever the window is
	_page = Control.new()
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.set_anchors_preset(Control.PRESET_CENTER)
	_page.offset_left = -SCREEN.x / 2.0
	_page.offset_top = -SCREEN.y / 2.0
	_page.offset_right = SCREEN.x / 2.0
	_page.offset_bottom = SCREEN.y / 2.0
	add_child(_page)
	_window = TextureRect.new()
	_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_window.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_window.stretch_mode = TextureRect.STRETCH_SCALE
	_window.self_modulate = Color(WINDOW_LIGHT, WINDOW_LIGHT, WINDOW_LIGHT)
	_window.visible = false
	_page.add_child(_window)
	subtitle = Subtitle.new()
	_page.add_child(subtitle)
	subtitle.anchor_left = 0.5
	subtitle.anchor_right = 0.5
	subtitle.grow_horizontal = Control.GROW_DIRECTION_BOTH
	subtitle.offset_top = SUBTITLE_Y
	visible = false


## `who` says `what` over whatever is on screen, for `seconds`.
func say(who: String, what: String, seconds: float) -> void:
	visible = true
	subtitle.say(who, what, seconds)


## The three glimpses, start to finish, for `ship` docked at `station`. `crew`: they are there
## to fetch it. `talks`: UNIT-7 is awake to say its lines.
func play(ship: Ship, station: Node2D, crew: bool, talks: bool) -> void:
	_crew = crew
	visible = true
	_ground.visible = true
	var sounds := CREW_SOUNDS if crew else UNIT_SOUNDS
	var lines: Array = CREW_LINES if crew else UNIT_LINES
	for k in FRAMES.size():
		await _beat(SOUND_AT)
		Sfx.play(sounds[k])
		# Built in the dark, so it is drawn by the time it shows
		_build(k, ship, station)
		await _beat(ON_AT - SOUND_AT)
		_window.visible = true
		glimpse = k
		await _beat(SAY_AT - ON_AT)
		if not (lines[k] as Array).is_empty() and (crew or talks):
			say(lines[k][0], lines[k][1], SAY_FOR)
		await _beat(OFF_AT - SAY_AT)
		_window.visible = false
		glimpse = -1
		_clear()
		await _beat(LENGTH - OFF_AT)
	stop()


## Everything off at once.
func stop() -> void:
	_window.visible = false
	_ground.visible = false
	glimpse = -1
	hush()
	_clear()


## Nobody talking.
func hush() -> void:
	subtitle.hush()
	visible = _ground.visible


func _beat(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _clear() -> void:
	_show_own_dalla(true)
	if _rig:
		_rig.queue_free()
	if _view:
		_view.queue_free()
	_view = null
	_rig = null
	_hull = null
	_sky = null
	_flames.clear()


func _build(k: int, ship: Ship, station: Node2D) -> void:
	_clear()
	_age = 0.0
	var frame := FRAMES[k]
	_view = SubViewport.new()
	_view.size = Vector2i(frame.size / PIXEL)
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_view.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	var real := k == 2 and station != null and ship != null
	_view.world_2d = get_viewport().world_2d if real else World2D.new()
	add_child(_view)
	_view.add_child(_make_sky())
	var camera := Camera2D.new()
	camera.zoom = Vector2.ONE * ZOOMS[k] / PIXEL
	camera.ignore_rotation = true
	_view.add_child(camera)
	camera.make_current()
	_rig = _make_rig(ship, k)
	_view.add_child(_rig)
	match k:
		0:
			_rig.rotation = 0.5 if _crew else -1.2
			_rig.position = Vector2(-9.0, 4.0) if _crew else Vector2.ZERO
			_drift = Vector2(5.0, 2.0)
		1:
			_rig.rotation = PI
			_drift = Vector2.ZERO
		2:
			var pad := ship.global_position if real else Vector2.ZERO
			var out := Vector2.from_angle(ship.global_rotation) if real else Vector2.UP
			var along := out.orthogonal()
			var from := pad + out * APPROACH.x + along * APPROACH.y
			_rig.position = from
			_rig.rotation = (pad - from).angle()
			_rig.z_index = 5  # over SRV-7's art
			_drift = from.direction_to(pad) * CLOSING
			camera.position = pad.lerp(from, 0.55)
			_show_own_dalla(false)
	_window.position = frame.position
	_window.size = frame.size
	_window.texture = _view.get_texture()


## The sky the game flies under, without the node that slides it with the ship.
func _make_sky() -> CanvasLayer:
	var sky := STARS.instantiate()
	sky.set_script(null)
	var rect := sky.get_node("ColorRect") as ColorRect
	_sky = rect.material.duplicate() as ShaderMaterial
	_sky.set_shader_parameter("space_color", Colors.SPACE_BG)
	_sky.set_shader_parameter("nebula_color", Colors.NEBULA)
	_sky.set_shader_parameter("star_color_warm", Colors.STAR)
	_sky.set_shader_parameter("star_color_cool", Colors.NAV)
	rect.material = _sky
	return sky as CanvasLayer


## The ships, pointed along +X: Dalla with the pilot's on her nose, or the pilot's alone.
func _make_rig(ship: Ship, k: int) -> Node2D:
	var rig := Node2D.new()
	_hull = _make_hull(ship)
	if not _crew:
		rig.add_child(_flame(k > 0))
		rig.add_child(_hull)
		return rig
	var dalla := DallaHull.new()
	var flame := _flame(k > 0)
	rig.add_child(flame)
	_hull.transform = held_pose()
	rig.add_child(_hull)
	rig.add_child(dalla)
	if k == 0:
		ClampFX.burst(rig, CrewShip.NOSE * CrewShip.HULL_SCALE)
	return rig


## Where the pilot's ship sits on Dalla's nose, in her space: what her own blocks use.
static func held_pose() -> Transform2D:
	return Freight.clamped_pose(HELD_BY, HELD_FACING, CrewShip.NOSE * CrewShip.HULL_SCALE)


func _flame(lit: bool) -> GPUParticles2D:
	var p := CrewShip.make_exhaust()
	p.emitting = lit
	if lit:
		p.preprocess = CrewShip.EXHAUST_LIFE
	_flames.append(p)
	return p


## The pilot's hull as it is now, whatever is fitted on it, and dark.
func _make_hull(ship: Ship) -> Node2D:
	var holder := Node2D.new()
	holder.modulate = Color(DEAD, DEAD, DEAD)
	if ship and ship.ship_polygon:
		var copy := ship.ship_polygon.duplicate(Node.DUPLICATE_SCRIPTS) as Node2D
		copy.visible = true
		copy.modulate = Color.WHITE
		holder.add_child(copy)
	return holder


## Dalla's own ship is in her berth by morning; she can't be seen there while she is out here.
func _show_own_dalla(on: bool) -> void:
	if not is_inside_tree():
		return
	for node in get_tree().get_nodes_in_group(&"crew_ships"):
		var c := node as CrewShip
		if c and c.route and c.route.callsign == "DALLA":
			c.visible = on


func _process(dt: float) -> void:
	# Up only while there is something on it: a screen left up counts as a menu (RadioPanel)
	visible = _ground.visible or subtitle.visible
	if _rig == null:
		return
	_age += dt
	_rig.position += _drift * dt
	match glimpse:
		1:
			_rig.position.y = sin(_age * 2.0) * 2.0
			_sky.set_shader_parameter("speed_x", -_age * 0.04)
			Sfx.hold(&"thrust", 0.2)
		0 when _crew:
			_rig.rotation += 0.03 * dt  # the knock of the clamp, still turning them
	if _crew:
		return
	# UNIT-7's own charge: the engine catches and drops out, and the hull lights with it
	var lit := _rng.randf() < 0.7 and (glimpse != 0 or _age > 1.1)
	if fmod(_age, 0.12) < dt:
		for f in _flames:
			f.emitting = lit
		var l := DEAD + (0.3 if lit else 0.0)
		_hull.modulate = Color(l, l, l)


## Dalla's ship, as her crew ship draws it.
class DallaHull extends Node2D:
	func _draw() -> void:
		CrewShip.draw_hull(self, CrewChannel.callsign_color("DALLA"), true)
