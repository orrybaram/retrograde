class_name ManualPen
extends Control

const INK := Color(0.725, 0.69, 0.604)
const DOUBLE := &"PEN_DOUBLE"
const DOUBLE_AT := &"PEN_DOUBLE_AT"
const HOLD := &"PEN_HOLD"
const BRIGHT := Color(1.0, 0.98, 0.93)
const WIDTH := TerminalDrawing.WIDTH
const THIN := TerminalDrawing.THIN
const STRAY := 2.6
const OVERRUN := 4.0

const PING_AT := Vector2(310, 461)
const SHIP_SCALE := 3.2
const FOUND_AT := Vector2(202, 461)
const LAST_RING := 92.0
const RINGS: PackedFloat32Array = [22.0, 51.0]
const FOUND: PackedVector2Array = [Vector2(52.8, -44.6), Vector2(18.9, -3.7), Vector2(-30, -30), Vector2(-37.7, -18.6),
	Vector2(11.3, 7.4), Vector2(22.6, 18.6), Vector2(30.2, 26), Vector2(37.7, 18.6), Vector2(26.4, 3.7), Vector2(60.4, -40.9)]
const FOUND_MIDDLE := Vector2(16, -6)
const FOUND_TURN := 0.98
const FOUND_SCALE := 0.82
const GLINTS: Array[Array] = [[Vector2(18, -27), 17.0], [Vector2(-36, -20), 11.0], [Vector2(-30, 32), 9.0], [Vector2(26, 37), 7.0], [Vector2(40, -46), 6.0]]
const DIAMOND := 14.0
const MORE := 2

const WRITE_AFTER := 0.45
const WRITE_TIME := 1.3
const HEARD := 25.0
const FILL := 12.0
const ALL := 1e9
const TIP := Color(1.0, 0.965, 0.87)

signal written

class Sheet extends Control:
	var pen: ManualPen
	func _draw() -> void:
		pen._lines(self)

var _figure: ManualFigure
var _page := ""
var _from: RichTextLabel
var _view: SubViewport
var _sheet: Sheet
var _picture: TextureRect
var _drawn := []
var _writing := ""
var _since := 0.0
var _ink := ALL
var _asked := 0.0
var _starts := PackedFloat32Array()
var _heard := 0
var _tip := Vector2.INF


func _init(figure: ManualFigure) -> void:
	_figure = figure
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	material = ShaderMaterial.new()
	(material as ShaderMaterial).shader = preload("res://ui/log/ManualPen.gdshader")
	_view = SubViewport.new()
	_view.disable_3d = true
	_view.transparent_bg = true
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_sheet = Sheet.new()
	_sheet.pen = self
	_sheet.scale = Vector2.ONE / TerminalDrawing.PIXEL
	_view.add_child(_sheet)
	_picture = TextureRect.new()
	_picture.texture = _view.get_texture()
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.use_parent_material = true
	_picture.show_behind_parent = true
	add_child(_picture)
	visible = false


func mark(id: String, from: RichTextLabel, fresh := false) -> void:
	var was := _page
	_page = id if from else ""
	_from = from
	_drawn = []
	visible = _page != ""
	if _page == was:
		return
	_writing = _page if fresh else ""
	_since = 0.0
	_heard = 0
	_ink = 0.0 if fresh and _page != "" else ALL


func is_writing() -> bool:
	return _writing != ""


func finish() -> void:
	if not is_writing():
		return
	_writing = ""
	_ink = ALL
	_drawn = []
	written.emit()


func page_id() -> String:
	return _page


func _process(delta: float) -> void:
	if _page == "" or not is_visible_in_tree() or not is_instance_valid(_from):
		return
	if is_writing():
		_write_on(delta)
	var now := [_ink, _page, global_position, size, _figure.plate_on_screen(), _from.global_position, _from.size]
	if now == _drawn:
		return
	_drawn = now
	var half := (size / TerminalDrawing.PIXEL).ceil().max(Vector2(2, 2))
	_view.size = Vector2i(half)
	_picture.size = half * TerminalDrawing.PIXEL
	_sheet.size = size
	_sheet.queue_redraw()
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()


func _write_on(delta: float) -> void:
	_since += delta
	_starts.clear()
	_lines(null)
	_ink = _asked * clampf((_since - WRITE_AFTER) / WRITE_TIME, 0.0, 1.0)
	while _heard < _starts.size() and _ink > _starts[_heard]:
		Sfx.play("disk_pen", fposmod(_starts[_heard] * 0.37, 1.0))
		_heard += 1
	if _since >= WRITE_AFTER + WRITE_TIME:
		finish()


func _draw() -> void:
	if is_writing() and _tip.is_finite() and _ink > 0.0:
		TerminalDrawing.sparkle(self, _tip, 3.0, TIP)
	if _page == Manual.HARVESTING and not is_writing():
		var font := TerminalScreen.FONT
		var big := TerminalScreen.READ
		var double := Loc.t(DOUBLE)
		var double_at := Loc.t(DOUBLE_AT)
		var box := TerminalDrawing.word_box(_band() + Vector2(0, -68), double, TerminalDrawing.Side.CENTER, big)
		var foot := box.position.y + font.get_ascent(big)
		draw_string(font, Vector2(box.position.x, foot), double, HORIZONTAL_ALIGNMENT_LEFT, -1, big, BRIGHT)
		var where := double_at.length() * TerminalDrawing.LETTER.x
		draw_string(font, Vector2(box.position.x - where - 12.0, foot), double_at, HORIZONTAL_ALIGNMENT_LEFT, -1, TerminalDrawing.SMALL, BRIGHT)
		var hold := _plate() + PING_AT + Vector2(LAST_RING + 18.0, font.get_ascent(TerminalDrawing.SMALL) / 2.0)
		draw_string(font, hold, Loc.t(HOLD), HORIZONTAL_ALIGNMENT_LEFT, -1, TerminalDrawing.SMALL, BRIGHT)


func _lines(c: CanvasItem) -> void:
	_asked = 0.0
	if not is_instance_valid(_from):
		return
	match _page:
		Manual.HARVESTING:
			_mark_harvesting(c)
		Manual.TOWING:
			_mark_towing(c)


func _mark_harvesting(c: CanvasItem) -> void:
	var o := _plate()
	var ping := o + PING_AT
	var found := o + FOUND_AT
	var start := _text_end() + Vector2(8, 4)
	_sweep(c, start, Vector2(start.x + 126, found.y - 4), found + Vector2(-58, 0))
	var piece := Transform2D(FOUND_TURN, Vector2.ONE * FOUND_SCALE, 0.0, found) * (Transform2D(0.0, -FOUND_MIDDLE) * FOUND)
	_fill(c, piece)
	_line(c, piece, true)
	for glint in GLINTS:
		var at: Vector2 = found + glint[0]
		var reach: float = glint[1]
		_line(c, PackedVector2Array([at - Vector2(0, reach), at + Vector2(0, reach)]), false, THIN)
		_line(c, PackedVector2Array([at - Vector2(reach * 0.6, 0), at + Vector2(reach * 0.6, 0)]), false, THIN)
	for r in RINGS:
		_line(c, TerminalDrawing.circle(ping, r), true, THIN)
	var clear := 54.0 / LAST_RING
	_line(c, TerminalDrawing.circle(ping, LAST_RING, PI + clear, PI + TAU - clear), false, THIN)
	_ship_with_arm(c, ping)
	var at := _band() - Vector2(0, 18)
	var diamond := PackedVector2Array([at + Vector2(0, -DIAMOND), at + Vector2(DIAMOND, 0), at + Vector2(0, DIAMOND), at + Vector2(-DIAMOND, 0)])
	_fill(c, diamond, Colors.TERM_GLASS)
	_line(c, diamond, true)


func _ship_with_arm(c: CanvasItem, ping: Vector2) -> void:
	var put := Transform2D(PI, Vector2(SHIP_SCALE, SHIP_SCALE), 0.0, Vector2.ZERO)
	put.origin = ping - put * PingArm.OUT
	_line(c, put * PackedVector2Array([PingArm.STOWED, PingArm.ELBOW, PingArm.OUT]))
	_fill(c, put * PackedVector2Array(PingArm.HEAD.map(func(p: Vector2) -> Vector2: return p + PingArm.OUT)))
	_fill(c, put * TerminalDrawing.SHIP_HULL, Colors.TERM_GLASS)
	for part: Array in [[PackedVector2Array([Vector2(-9.6, 0), Vector2(3, 0)]), false], [PackedVector2Array([Vector2(3.84, -7), Vector2(3.84, 7)]), false],
			[TerminalDrawing.SHIP_WINDOW, true], [TerminalDrawing.SHIP_NOZZLE, true], [TerminalDrawing.SHIP_HULL, true]]:
		_line(c, put * PackedVector2Array(part[0]), part[1])


func _mark_towing(c: CanvasItem) -> void:
	var o := _plate()
	var said := Rect2(_from.global_position - global_position, _from.size)
	var mid := said.get_center()
	var wide := said.size.x / 2.0 + 6.0
	_stroke(c, PackedVector2Array([mid + Vector2(-wide, 11), mid + Vector2(wide, -12)]))
	_stroke(c, PackedVector2Array([mid + Vector2(-wide + 6, -11), mid + Vector2(wide - 2, 12)]))
	var block := o + ManualFigure.BLOCK_AT
	var s := ManualFigure.BLOCK_SCALE
	_fill(c, TerminalDrawing.placed(TerminalDrawing.box(Rect2(14, -4, 3, 8)), block, s))
	var small := ManualFigure.BEAM_SCALE
	var step := Vector2(ManualFigure.BLOCK_STEP * small, 0)
	var second := block + Vector2(ManualFigure.BLOCK_STEP * s, 0)
	var outline := TerminalDrawing.placed(ManualFigure.BLOCK, second, s)
	outline.append(outline[0])
	var dots := TerminalDrawing.dash_legs(outline, TerminalDrawing.DOT)
	for i in range(0, dots.size(), 2):
		_line(c, PackedVector2Array([dots[i], dots[i + 1]]))
	for i in range(1, MORE + 1):
		_block(c, o + ManualFigure.BEAM_BLOCK + step * i, small)
	_sweep(c, second + Vector2(0, 12 * s + 8), o + Vector2(530, 320), o + ManualFigure.BEAM_BLOCK + step + Vector2(14, -44))


func _block(c: CanvasItem, at: Vector2, s: float) -> void:
	for x in ManualFigure.STRAPS:
		_stroke(c, TerminalDrawing.placed(PackedVector2Array([Vector2(x, -12), Vector2(x, 12)]), at, s))
	var edge := TerminalDrawing.placed(ManualFigure.BLOCK, at, s)
	edge.append(edge[0])
	_stroke(c, edge)
	for x: float in [-15, 14]:
		_fill(c, TerminalDrawing.placed(TerminalDrawing.box(Rect2(x, -4, 3, 8)), at, s))


func _sweep(c: CanvasItem, a: Vector2, by: Vector2, b: Vector2) -> void:
	var points := PackedVector2Array()
	for i in 25:
		points.append(a.lerp(by, i / 24.0).lerp(by.lerp(b, i / 24.0), i / 24.0))
	_line(c, points)
	var back := by.direction_to(b).angle() + PI
	for side: float in [-0.54, 0.54]:
		_line(c, PackedVector2Array([b, b + Vector2.from_angle(back + side) * 18.0]))


func _stroke(c: CanvasItem, points: PackedVector2Array) -> void:
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var length := a.distance_to(b)
		if length < 1.0:
			continue
		var along := (b - a) / length
		var seed_at := (a - _plate()).round().dot(Vector2(3, 7)) + i * 13.0
		var over := OVERRUN if length > 30.0 else 0.0
		var run := PackedVector2Array()
		var n := maxi(2, int(length / 9.0))
		for k in n + 1:
			var d := lerpf(-over, length + over, float(k) / n)
			var off := (sin(d * 0.11 + seed_at) + sin(d * 0.047 + seed_at * 1.7)) * 0.5 * STRAY * minf(1.0, length / 60.0)
			run.append(a + along * d + along.orthogonal() * off)
		_line(c, run)


func _line(c: CanvasItem, points: PackedVector2Array, closed := false, width := WIDTH) -> void:
	var run := points.duplicate()
	if closed:
		run.append(points[0])
	var length := 0.0
	for i in run.size() - 1:
		length += run[i].distance_to(run[i + 1])
	var left := _ink - _asked
	if c == null and length > HEARD:
		_starts.append(_asked)
	_asked += length
	if c == null or left <= 0.0:
		return
	if left >= length:
		TerminalDrawing.path(c, points, INK, closed, width)
		return
	var some := PackedVector2Array([run[0]])
	for i in run.size() - 1:
		var leg := run[i].distance_to(run[i + 1])
		if left < leg:
			some.append(run[i].lerp(run[i + 1], left / leg))
			break
		some.append(run[i + 1])
		left -= leg
	_tip = some[-1]
	TerminalDrawing.path(c, some, INK, false, width)


func _fill(c: CanvasItem, points: PackedVector2Array, color := INK) -> void:
	if c and _ink > _asked:
		TerminalDrawing.solid(c, points, color)
	_asked += FILL


func _plate() -> Vector2:
	return _figure.plate_on_screen() - global_position


func _band() -> Vector2:
	return _figure.band_middle() + _figure.global_position - global_position


func _text_end() -> Vector2:
	var last := _from.get_total_character_count() - 1
	var line := _from.get_character_line(last)
	var font_size := _from.get_theme_font_size("normal_font_size")
	var across := (last + 1 - _from.get_line_range(line).x) * font_size / 2.0
	return _from.global_position - global_position + Vector2(across, _from.get_line_offset(line) + font_size / 2.0)
