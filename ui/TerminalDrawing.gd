class_name TerminalDrawing
extends Control

const PIXEL := 2.0
const WIDTH := 4.0
const THIN := 2.0
const DASH := Vector2(12, 8)
const DOT := Vector2(4, 6)
const GRID := 40.0
const GRID_INSET := Vector2(14, 10)
const SMALL := TerminalScreen.SMALL
const LETTER := Vector2(10, 20)
const HATCH_GAP := 14.0
const READING_GAP := 12.0
const TAG_GAP := 6.0
const NIGHT_EDGE := 0.15

enum Side { LEFT, CENTER, RIGHT }

class Sheet extends Control:
	var drawing: TerminalDrawing
	func _draw() -> void:
		drawing._words.clear()
		drawing._lines(self)

class Words extends Control:
	var drawing: TerminalDrawing
	func _draw() -> void:
		for w in drawing._words:
			if w.has("ground"):
				draw_rect(w["ground"], Colors.TERM_GLASS)
			draw_string(TerminalScreen.FONT, w["at"], w["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, w["size"], w["color"])

static var _checker: ImageTexture

var _view: SubViewport
var _sheet: Sheet
var _picture: TextureRect
var _over: Words
var _words: Array[Dictionary] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view = SubViewport.new()
	_view.disable_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_view.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_view.canvas_item_default_texture_repeat = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_REPEAT_ENABLED
	add_child(_view)
	var ground := ColorRect.new()
	ground.color = Colors.TERM_GLASS
	ground.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.add_child(ground)
	_sheet = Sheet.new()
	_sheet.drawing = self
	_sheet.scale = Vector2.ONE / PIXEL
	_view.add_child(_sheet)
	_picture = TextureRect.new()
	_picture.texture = _view.get_texture()
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(_picture)
	_over = Words.new()
	_over.drawing = self
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.clip_contents = true
	add_child(_over)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED or what == NOTIFICATION_READY:
		_fit()
	elif what == NOTIFICATION_VISIBILITY_CHANGED and is_visible_in_tree():
		redraw()


func redraw() -> void:
	_sheet.queue_redraw()
	_over.queue_redraw()
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _fit() -> void:
	var half := (size / PIXEL).ceil().max(Vector2(2, 2))
	_view.size = Vector2i(half)
	_picture.size = half * PIXEL
	_sheet.size = size
	_over.size = size
	redraw()


func _lines(_c: CanvasItem) -> void:
	pass


func word(at: Vector2, what: String, color: Color, side := Side.LEFT, ground := false, font_size := SMALL) -> Rect2:
	var box := word_box(at, what, side, font_size)
	var w := {"at": box.position + Vector2(0, TerminalScreen.FONT.get_ascent(font_size)), "text": what, "size": font_size, "color": color}
	if ground:
		w["ground"] = box.grow_individual(4, 0, 4, 0)
	_words.append(w)
	return box


static func word_box(at: Vector2, what: String, side := Side.LEFT, font_size := SMALL) -> Rect2:
	var room := Vector2(what.length() * LETTER.x, LETTER.y) * font_size / SMALL
	return Rect2((at - Vector2(room.x * 0.5 * side, 0)).round(), room)


func written() -> PackedStringArray:
	var out := PackedStringArray()
	for w in _words:
		out.append(w["text"])
	return out


func tag(c: CanvasItem, part: Vector2, to: Vector2, what: String, color: Color, side := Side.LEFT) -> void:
	var points := PackedVector2Array([part, to])
	if side != Side.CENTER:
		points.append(to + Vector2(14 if side == Side.LEFT else -14, 0))
	path(c, points, color)
	if side == Side.CENTER:
		word(to + Vector2(0, TAG_GAP if to.y > part.y else -LETTER.y - TAG_GAP), what, color, side)
	else:
		word(points[2] + Vector2(TAG_GAP if side == Side.LEFT else -TAG_GAP, -LETTER.y / 2.0), what, color, side)


static func readings(c: CanvasItem, at: Vector2, room: float, rows: Array[Array]) -> void:
	var font := TerminalScreen.FONT
	var y := at.y
	for row in rows:
		var ink: Color = row[2] if row.size() > 2 else Colors.TERM_HIGH
		c.draw_string(font, Vector2(at.x, y + font.get_ascent(SMALL)), row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, Colors.TERM_DIM)
		y += SMALL + WIDTH
		var wide: float = row[1].length() * TerminalScreen.CELL.x
		var type_size := TerminalScreen.LARGE if wide <= room else SMALL
		if row.size() > 3 and row[3]:
			c.draw_rect(Rect2(at.x - 6, y + 2, minf(wide, room) + 12, type_size - 2), ink, false, WIDTH)
		c.draw_string(font, Vector2(at.x, y + font.get_ascent(type_size)), row[1], HORIZONTAL_ALIGNMENT_LEFT, room, type_size, ink)
		y += TerminalScreen.LARGE + READING_GAP


static func faded(color: Color, amount: float) -> Color:
	return Color(Colors.TERM_GLASS.lerp(color, clampf(amount, 0.0, 1.0)), 1.0)


static func path(c: CanvasItem, points: PackedVector2Array, color: Color, closed := false, width := WIDTH) -> void:
	if points.size() < 2:
		return
	var run := points
	if closed:
		run = points.duplicate()
		run.append(points[0])
		run.append(points[0].lerp(points[1], 0.5))
	c.draw_polyline(run, color, width)


static func dashes(c: CanvasItem, points: PackedVector2Array, color: Color, kind := DASH, closed := false, width := WIDTH) -> void:
	var out := dash_legs(points, kind, closed)
	if not out.is_empty():
		c.draw_multiline(out, color, width)


static func dash_legs(points: PackedVector2Array, kind: Vector2, closed := false) -> PackedVector2Array:
	var out := PackedVector2Array()
	var period := kind.x + kind.y
	var gone := 0.0
	for i in points.size() - (0 if closed else 1):
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		var length := a.distance_to(b)
		if length <= 0.0:
			continue
		var along := (b - a) / length
		var at := -fposmod(gone, period)
		while at < length:
			var from := maxf(at, 0.0)
			var to := minf(at + kind.x, length)
			if to > from:
				out.append(a + along * from)
				out.append(a + along * to)
			at += period
		gone += length
	return out


static func solid(c: CanvasItem, points: PackedVector2Array, color: Color) -> void:
	c.draw_colored_polygon(points, color)


static func dotted(c: CanvasItem, points: PackedVector2Array, color: Color) -> void:
	if _checker == null:
		var image := Image.create(2, 2, false, Image.FORMAT_RGBA8)
		image.set_pixel(0, 0, Color.WHITE)
		image.set_pixel(1, 1, Color.WHITE)
		_checker = ImageTexture.create_from_image(image)
	var uvs := PackedVector2Array()
	for p in points:
		uvs.append(p / (PIXEL * 2.0))
	c.draw_colored_polygon(points, color, uvs, _checker)


static func arrow(c: CanvasItem, from: Vector2, to: Vector2, color: Color) -> void:
	var along := from.direction_to(to)
	path(c, PackedVector2Array([from, to - along * 14.0]), color)
	solid(c, placed(PackedVector2Array([Vector2.ZERO, Vector2(-21, -10), Vector2(-21, 10)]), to, 1.0, along.angle()), color)


static func circle(at: Vector2, radius: float, from := 0.0, to := TAU) -> PackedVector2Array:
	var n := clampi(int(radius * absf(to - from) / 8.0), 12, 256)
	var out := PackedVector2Array()
	for i in n + 1:
		out.append(at + Vector2.from_angle(lerpf(from, to, float(i) / n)) * radius)
	return out


static func sparkle(c: CanvasItem, at: Vector2, reach: float, color: Color) -> void:
	var r := roundi(reach)
	if r < 1 or color.a <= 0.0:
		return
	color.a = minf(color.a, 1.0)
	var p := PIXEL
	at = (at / p).round() * p
	c.draw_rect(Rect2(at.x - r * p, at.y, (2 * r + 1) * p, p), color)
	c.draw_rect(Rect2(at.x, at.y - r * p, p, (2 * r + 1) * p), color)
	if r > 2:
		c.draw_rect(Rect2(at - Vector2.ONE * p, Vector2.ONE * 3.0 * p), color)


static func hatched(c: CanvasItem, r: Rect2, color: Color) -> void:
	var x := HATCH_GAP - r.size.y
	while x < r.size.x:
		var from := maxf(x, 0.0)
		var to := minf(x + r.size.y, r.size.x)
		path(c, PackedVector2Array([Vector2(r.position.x + from, r.end.y - (from - x)),
				Vector2(r.position.x + to, r.end.y - (to - x))]), color, false, THIN)
		x += HATCH_GAP
	path(c, box(r), color, true)


static func box(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


static func placed(points: PackedVector2Array, at: Vector2, scale_by: float, turn := 0.0) -> PackedVector2Array:
	return Transform2D(turn, Vector2(scale_by, scale_by), 0.0, at) * points


static func world(c: CanvasItem, at: Vector2, radius: float, color: Color, sun: Vector2, shade := Colors.TERM_DIM) -> void:
	var rim := circle(at, radius)
	rim.resize(rim.size() - 1)
	solid(c, rim, Colors.TERM_GLASS)
	if radius > 6.0 and not at.is_equal_approx(sun):
		dotted(c, night(at, radius, sun), shade)
	path(c, rim, color, true)


static func night(at: Vector2, radius: float, sun: Vector2) -> PackedVector2Array:
	var away := sun.direction_to(at)
	var across := away.orthogonal()
	var n := clampi(int(radius / 4.0), 8, 96)
	var out := PackedVector2Array()
	for i in n + 1:
		var a := lerpf(-PI / 2.0, PI / 2.0, float(i) / n)
		out.append(at + (away * cos(a) + across * sin(a)) * radius)
	for i in range(n - 1, 0, -1):
		var a := lerpf(-PI / 2.0, PI / 2.0, float(i) / n)
		out.append(at + (away * cos(a) * NIGHT_EDGE + across * sin(a)) * radius)
	return out


func grid(c: CanvasItem, area := Rect2(Vector2.ZERO, size)) -> void:
	var room := area.grow_individual(-GRID_INSET.x, -GRID_INSET.y, -GRID_INSET.x, -GRID_INSET.y)
	if room.size.x < GRID or room.size.y < GRID:
		return
	var whole := (room.size / GRID).floor() * GRID
	var from := ((room.get_center() - whole / 2.0) / PIXEL).round() * PIXEL
	var points := PackedVector2Array()
	for i in int(whole.x / GRID) + 1:
		points.append(from + Vector2(i * GRID, 0))
		points.append(from + Vector2(i * GRID, whole.y))
	for i in int(whole.y / GRID) + 1:
		points.append(from + Vector2(0, i * GRID))
		points.append(from + Vector2(whole.x, i * GRID))
	c.draw_multiline(points, Colors.TERM_GRID, THIN)

const SHIP_HULL: PackedVector2Array = [Vector2(11.52, 0), Vector2(7.68, 5), Vector2(3.84, 7), Vector2(-9.6, 8),
	Vector2(-9.6, -8), Vector2(3.84, -7), Vector2(7.68, -5)]
const SHIP_WINDOW: PackedVector2Array = [Vector2(4.6, -2.6), Vector2(8.6, -1.6), Vector2(8.6, 1.6), Vector2(4.6, 2.6)]
const SHIP_NOZZLE: PackedVector2Array = [Vector2(-9.6, -2.6), Vector2(-12.6, -4), Vector2(-12.6, 4), Vector2(-9.6, 2.6)]
const JET: PackedVector2Array = [Vector2(0, -1.3), Vector2(-1.6, -2.1), Vector2(-1.6, 2.1), Vector2(0, 1.3)]
const FLAME: PackedVector2Array = [Vector2(-1.6, -2.1), Vector2(-4.5, -1.9), Vector2(-11, 0), Vector2(-4.5, 1.9), Vector2(-1.6, 2.1)]

static func ship(c: CanvasItem, at: Vector2, scale_by: float, turn: float, color: Color, inside := Colors.TERM_DIM) -> void:
	var put := Transform2D(turn, Vector2(scale_by, scale_by), 0.0, at)
	path(c, put * PackedVector2Array([Vector2(-9.6, 0), Vector2(3, 0)]), inside)
	path(c, put * PackedVector2Array([Vector2(3.84, -7), Vector2(3.84, 7)]), inside)
	path(c, put * SHIP_WINDOW, inside, true)
	path(c, put * SHIP_NOZZLE, color, true)
	path(c, put * SHIP_HULL, color, true)


static func jet(c: CanvasItem, at: Vector2, scale_by: float, turn: float, picked := false, lit := false) -> void:
	var nozzle := placed(JET, at, scale_by, turn)
	if lit:
		solid(c, placed(FLAME, at, scale_by, turn), Colors.TERM_HIGH)
	solid(c, nozzle, Colors.TERM_HIGH if picked else Colors.TERM_GLASS)
	path(c, nozzle, Colors.TERM_HIGH if picked or lit else Colors.TERM, true)
