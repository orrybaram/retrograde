extends Cradle
class_name DorsalClaw

signal delivered(component: String)

@export var mount: NodePath

@export_group("Arm")
@export var shoulder := Vector2(-647, -312)
@export var upper_length := 185.0
@export var fore_length := 163.0
@export var stow_wrist := Vector2(-676.5, -339)
@export var palm := 14.0
@export var standoff := 40.0
@export var carry_height := -420.0

@export_group("Drop point")
@export var drop_point := Vector2(-470, -420)
@export var catch_radius := 110.0
@export var warn_radius := 450.0
@export var slope_band := 30.0
@export var lamp_points: PackedVector2Array = [Vector2(-733, -324), Vector2(-733, -308)]
@export var show_tolerance := false

@export_group("Bay")
@export var deck_y := -74.0
@export var bay_left := -497.0
@export var bay_right := -417.0
@export var locker_x := -361.0
@export var sink_depth := 150.0

@export_group("Timing")
@export var reach_time := 3.5
@export var swing_time := 6.0
@export var set_time := 3.5
@export var open_time := 1.2
@export var stow_time := 4.5
@export var sink_time := 3.0
@export var reset_time := 3.0

const JAW_OPEN := 76.0
const JAW_SHUT := 62.0
const SERVO_SPEED := 8.0
const TRACK_LABEL := &"NAV_CRADLE"

var wrist := Vector2.ZERO
var jaw := 0.0
var claw_angle := 0.0
var pad_drop := 0.0
var beam := 0.0
var piece: Freight = null

var state_machine: StateMachine
var _mount: Mount
var _drop: Node2D
var _tracking: NodeTrackingTarget
var _well: Polygon2D
var _beam: _Painter
var _pad: _Painter
var _lamps: _Painter
var _arm_view: _Painter
var _bay_busy := false
var _to_locker := false
var _scrap_done := Callable()
var _scrap_quiet := false
var _sink: Tween
var takes_scrap := Callable()

class _Painter extends Node2D:
	var paint: Callable
	func _draw() -> void:
		paint.call(self)

func _ready() -> void:
	super._ready()
	z_index = 1
	wrist = stow_wrist
	_mount = get_node_or_null(mount) as Mount
	_drop = Node2D.new()
	_drop.name = "DropPoint"
	_drop.position = drop_point
	add_child(_drop)
	_beam = _painter("Beam", _draw_beam, self)
	_well = Polygon2D.new()
	_well.name = "Well"
	_well.polygon = PackedVector2Array([Vector2(-3000, -4000), Vector2(2000, -4000), Vector2(2000, deck_y), Vector2(-3000, deck_y)])
	_well.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	add_child(_well)
	_pad = _painter("Pad", _draw_pad, _well)
	_lamps = _painter("Lamps", _draw_lamps, self)
	_arm_view = _painter("Arm", _draw_arm, self)
	state_machine = StateMachine.new()
	state_machine.name = "StateMachine"
	state_machine.initial_state_name = "ClawStowed"
	for s: State in [ClawStowed.new(), ClawReaching.new(), ClawDelivering.new(), ClawStowing.new()]:
		s.name = s.get_script().get_global_name()
		state_machine.add_child(s)
	add_child(state_machine)
	EventBus.planets_restored.connect(refresh)

func _painter(n: String, f: Callable, parent: Node) -> _Painter:
	var p := _Painter.new()
	p.name = n
	p.paint = f
	parent.add_child(p)
	return p

func _process(delta: float) -> void:
	_aim(piece if piece and is_instance_valid(piece) else reachable_load())
	var s := state_machine.current_state
	var wrist_was := wrist
	if s:
		s.process(delta)
	if delta > 0.0 and wrist.distance_to(wrist_was) / delta > SERVO_SPEED:
		Sfx.hold(&"claw_servo")
	if piece and is_instance_valid(piece) and not state_machine.current_state is ClawDelivering:
		piece.position = _slot_pose().origin + Vector2(0, pad_drop)
	beam = move_toward(beam, 1.0 if beam_on() else 0.0, delta / 0.5)
	_beam.queue_redraw()
	_pad.queue_redraw()
	_lamps.queue_redraw()
	_arm_view.queue_redraw()


func arm_home() -> bool:
	return _mount == null or _mount.seated

func is_working() -> bool:
	if not arm_home():
		return false
	var gs := GameState.of(self)
	return gs == null or gs.progress.flagged(Progress.CORE_STARTED)

func is_full() -> bool:
	return (piece != null and is_instance_valid(piece)) or _bay_busy

func drop_pose() -> Transform2D:
	return global_transform * Transform2D(PI, drop_point)

func fits(f: Freight) -> bool:
	return f != null and f.component != "" and in_reach(f)

func in_reach(f: Freight) -> bool:
	if not is_working() or is_full() or f == null:
		return false
	var xf := pose_of(f)
	if xf.origin.distance_to(drop_point) > catch_radius:
		return false
	return grip_wrist(f, xf).distance_to(shoulder) <= upper_length + fore_length

func drop_world() -> Vector2:
	return to_global(drop_point)

func seat(f: Freight) -> void:
	if f == null or is_full():
		return
	_hold(f)
	_record(f.component)
	_grab(f)
	NavSystem.clear()

func take_scrap(f: Freight, done: Callable, quiet := false) -> void:
	if f == null or is_full():
		return
	_scrap_done = done
	_scrap_quiet = quiet
	_grab(f)

func _grab(f: Freight) -> void:
	piece = f
	Sfx.play_at(&"claw_grip", f.global_position)
	_aim(f)
	f.reparent(_well, true)
	# Freight._ready raises it, which lifts it out of the well's clip.
	f.z_index = 0
	state_machine.change_state("ClawDelivering")

func tracking_target() -> NodeTrackingTarget:
	if _tracking == null:
		_tracking = NodeTrackingTarget.new(_drop, Loc.t(TRACK_LABEL), 60.0)
	return _tracking

func refresh() -> void:
	if piece and is_instance_valid(piece):
		piece.queue_free()
	piece = null
	_scrap_done = Callable()
	_scrap_quiet = false
	if _sink:
		_sink.kill()
	pad_drop = 0.0
	_bay_busy = false
	jaw = 0.0
	wrist = stow_wrist
	claw_angle = 0.0
	if state_machine and state_machine.current_state:
		state_machine.change_state("ClawStowed")


func reachable_load() -> Freight:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if ship == null or not ship.is_carrying():
		return null
	var f := ship.freight
	if fits(f):
		return f
	return f if takes_scrap.is_valid() and takes_scrap.call(f) and in_reach(f) else null

func pose_of(f: Freight) -> Transform2D:
	return global_transform.affine_inverse() * f.global_transform

func grip_wrist(f: Freight, xf: Transform2D) -> Vector2:
	var along := xf.x.normalized()
	return xf.origin + along * (half_length(f) + palm)

func grip_angle(xf: Transform2D) -> float:
	return wrapf(xf.get_rotation() + PI, -PI, PI)

func _aim(f: Freight) -> void:
	if f:
		_to_locker = f is ScrapBlock and (f as ScrapBlock).artifact

func bay_x() -> float:
	return locker_x if _to_locker else (bay_left + bay_right) * 0.5

func _left() -> float:
	return bay_x() - (bay_right - bay_left) * 0.5

func _right() -> float:
	return bay_x() + (bay_right - bay_left) * 0.5

func held_pose(f: Freight, w: Vector2, r: float) -> Transform2D:
	return Transform2D(r, w - Vector2.from_angle(r) * (half_length(f) + palm))

const SLOT_TURN := -PI * 0.5
const UPRIGHT_TURN := -PI

func slot_turn(f: Freight) -> float:
	return UPRIGHT_TURN if _goes_upright(f) else SLOT_TURN

func _goes_upright(f: Freight) -> bool:
	return f != null and is_instance_valid(f) and Freight.bounds(f.outline).size.y > bay_right - bay_left

func _slot_pose() -> Transform2D:
	var below := lug_length(piece)
	if _goes_upright(piece):
		below = -Freight.bounds(piece.outline).position.y
	return Transform2D(slot_turn(piece), Vector2(bay_x(), deck_y - below))

func slot_wrist() -> Vector2:
	var xf := _slot_pose()
	return xf.origin + xf.x.normalized() * (half_length(piece) + palm)

static func half_length(f: Freight) -> float:
	if f and is_instance_valid(f) and f.grip_length > 0.0:
		return f.grip_length
	var m := 0.0
	if f and is_instance_valid(f):
		for p in f.outline:
			m = maxf(m, p.x)
	return m if m > 0.0 else 58.0

static func lug_length(f: Freight) -> float:
	var m := 0.0
	if f and is_instance_valid(f):
		for p in f.outline:
			m = maxf(m, -p.x)
	return m if m > 0.0 else 58.0

func elbow_for(w: Vector2) -> Vector2:
	var to := w - shoulder
	var d := clampf(to.length(), absf(upper_length - fore_length) + 1.0, upper_length + fore_length - 0.5)
	var a := to.angle()
	var off := acos(clampf((upper_length * upper_length + d * d - fore_length * fore_length) / (2.0 * upper_length * d), -1.0, 1.0))
	var k := clampf(to.x / 30.0, -1.0, 1.0)
	return shoulder + Vector2.from_angle(a - off * k) * upper_length

func reachable(w: Vector2) -> Vector2:
	var to := w - shoulder
	var d := clampf(to.length(), absf(upper_length - fore_length) + 1.0, upper_length + fore_length - 0.5)
	return shoulder + to.normalized() * d

func slope_lamps() -> Array[Color]:
	var dark := Colors.MUSTARD_DARK
	if not is_working() or is_full() or state_machine.current_state is ClawDelivering:
		return [dark, dark]
	var f := laden_near()
	if f == null:
		return [dark, dark]
	var high := drop_point.y - pose_of(f).origin.y
	var top := Colors.RUST_RED if high > slope_band else Colors.SAGE
	var bottom := Colors.RUST_RED if high < -slope_band else Colors.SAGE
	return [top, bottom]

func laden_near() -> Freight:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if ship == null or not ship.is_carrying() or ship.freight == null or ship.freight.component == "":
		return null
	var f := ship.freight
	return f if pose_of(f).origin.distance_to(drop_point) <= warn_radius else null

func is_open() -> bool:
	return is_working() and not is_full()

func beam_on() -> bool:
	if not is_working() or _bay_busy:
		return false
	var s := state_machine.current_state
	if s is ClawReaching or s is ClawDelivering:
		return true
	if s is ClawStowing:
		return false
	return laden_near() != null

func sink() -> void:
	if piece == null or not is_instance_valid(piece):
		return
	_bay_busy = true
	var t := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_sink = t
	t.tween_property(self, "pad_drop", sink_depth, sink_time)
	t.tween_callback(func() -> void:
		if piece == null or not is_instance_valid(piece):
			return
		var id := piece.component
		var done := _scrap_done
		_scrap_done = Callable()
		piece.queue_free()
		piece = null
		Mount.clunk(self, Vector2(bay_x(), deck_y), not _scrap_quiet)
		_scrap_quiet = false
		if id != "":
			delivered.emit(id)
		if done.is_valid():
			done.call())
	t.tween_interval(reset_time)
	t.tween_callback(func() -> void:
		pad_drop = 0.0
		_bay_busy = false)


func _slab(c: CanvasItem, r: Rect2, tone: Color, ch := 4.0) -> void:
	var a := r.position
	var b := r.end
	ch = minf(ch, minf(r.size.x, r.size.y) * 0.5)
	c.draw_colored_polygon(PackedVector2Array([
		Vector2(a.x + ch, a.y), Vector2(b.x - ch, a.y), Vector2(b.x, a.y + ch), Vector2(b.x, b.y - ch),
		Vector2(b.x - ch, b.y), Vector2(a.x + ch, b.y), Vector2(a.x, b.y - ch), Vector2(a.x, a.y + ch),
	]), tone)
	c.draw_rect(Rect2(a.x + ch, a.y, r.size.x - ch * 2.0, 2.0), Colors.HULL_LIGHT * Color(1, 1, 1, 0.75))

func _draw_pad(c: CanvasItem) -> void:
	var y := deck_y + pad_drop
	_slab(c, Rect2(_left() + 2.0, y, _right() - _left() - 4.0, 8.0), Colors.HULL_MID, 2.0)
	c.draw_rect(Rect2(bay_x() - 4.0, y + 8.0, 8.0, 200.0), Colors.HULL_DARK)

func _draw_beam(c: CanvasItem) -> void:
	if beam <= 0.01:
		return
	var glow := Colors.PRIMARY
	var base := glow * Color(1, 1, 1, 0.07 * beam)
	var gone := glow * Color(1, 1, 1, 0.0)
	var h := 110.0
	c.draw_polygon(PackedVector2Array([
		Vector2(_left() + 4.0, deck_y), Vector2(_right() - 4.0, deck_y),
		Vector2(_right() + 18.0, deck_y - h), Vector2(_left() - 18.0, deck_y - h),
	]), PackedColorArray([base, base, gone, gone]))
	var core := glow * Color(1, 1, 1, 0.04 * beam)
	var mid := bay_x()
	c.draw_polygon(PackedVector2Array([
		Vector2(mid - 26.0, deck_y), Vector2(mid + 26.0, deck_y),
		Vector2(mid + 34.0, deck_y - h * 0.8), Vector2(mid - 34.0, deck_y - h * 0.8),
	]), PackedColorArray([core, core, gone, gone]))

func _draw_lamps(c: CanvasItem) -> void:
	c.draw_rect(Rect2(_left(), deck_y, _right() - _left(), 2.0), Colors.HULL_DARK.lerp(Colors.PRIMARY, beam * 0.45))
	var lamps := slope_lamps()
	for i in lamp_points.size():
		var at := lamp_points[i]
		var lit: Color = lamps[mini(i, 1)]
		c.draw_rect(Rect2(at.x - 7.0, at.y - 4.0, 7.0, 8.0), Colors.HULL_DARK)
		if lit != Colors.MUSTARD_DARK:
			c.draw_circle(at, 7.0, lit * Color(1, 1, 1, 0.18))
		c.draw_circle(at, 3.2, lit)
	if show_tolerance:
		for i in 28:
			if i % 2 == 0:
				c.draw_arc(drop_point, catch_radius, TAU * i / 28, TAU * (i + 1) / 28, 3, Colors.PRIMARY_FADED, 1.0)

func _draw_arm(c: CanvasItem) -> void:
	if not arm_home():
		return
	var w := reachable(wrist)
	var e := elbow_for(w)
	var up := e - shoulder
	var side := Vector2(up.y, -up.x).normalized() * 9.0
	c.draw_line(shoulder + Vector2(16, 10), shoulder.lerp(e, 0.5), Colors.HULL_LIGHT, 4.0)
	c.draw_line(shoulder, e, Colors.HULL_MID, 18.0)
	c.draw_line(shoulder, e, Colors.HULL_DARK, 3.0)
	c.draw_line(shoulder.lerp(e, 0.7) + side, e.lerp(w, 0.35), Colors.HULL_LIGHT, 3.0)
	c.draw_line(e, w, Colors.HULL_MID, 14.0)
	c.draw_line(e, w, Colors.HULL_DARK, 2.5)
	c.draw_circle(e, 11.0, Colors.HULL_DARK)
	c.draw_circle(e, 4.0, Colors.HULL_LIGHT)
	c.draw_circle(shoulder, 13.0, Colors.HULL_DARK)
	c.draw_circle(shoulder, 5.0, Colors.HULL_LIGHT)
	var busy := not state_machine.current_state is ClawStowed
	var blink := busy and int(Time.get_ticks_msec() / 350) % 2 == 0
	c.draw_circle(shoulder + Vector2(0, 16), 2.6, Colors.PRIMARY if blink else Colors.MUSTARD_DARK)
	c.draw_set_transform(w, claw_angle)
	_slab(c, Rect2(-10, -14, 18, 28), Colors.HULL_MID, 3.0)
	var s := lerpf(JAW_OPEN, JAW_SHUT, jaw)
	c.draw_rect(Rect2(8, -s * 0.5 - 6.0, 6, s + 12.0), Colors.HULL_DARK)
	for sd in [-1.0, 1.0]:
		var yi: float = sd * s * 0.5
		c.draw_rect(Rect2(8, minf(yi, yi + sd * 7.0), 36, 7), Colors.HULL_MID)
		c.draw_rect(Rect2(36, minf(yi, yi - sd * 2.0), 8, 2), Colors.HULL_LIGHT)
	c.draw_circle(Vector2(-1, 0), 2.2, Colors.PRIMARY if jaw > 0.95 else Colors.MUSTARD_DARK)
	c.draw_set_transform(Vector2.ZERO)
