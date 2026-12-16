class_name ManualPen
extends Control

## Another pilot's marks over the manual's salvage pages (Manual.is_marked), off the data disk MOSS
## sells: next to no words, drawn by hand across both the text and the figure.
## - Harvesting: the note that scrap pays more, with an arrow to how it is found, a ping out of the
##   ball on the ship's arm (PingArm) and the one piece it lights; and the middle of the band, which pays double.
## - Towing: the capacity crossed out; the Lug the print leaves off the far end of a block, with
##   an arrow to where the next one goes on; and the bay's beam with two more behind the first.
##
## Drawn as the figure is (TerminalDrawing): lines on a sheet half the size, shown doubled, words
## over them at full size. The sheet is clear, and all of it is under the film (ManualPen.gdshader).
## The hand's wobble comes off the points themselves, so a mark is the same every time.
##
## On a page the pilot hasn't seen it on (Manual.is_new) it is drawn in front of them, a stroke
## after the other, in the order `_lines` draws them (`_line`, `_fill`).
##
## Picked in the Scrapper's guide lab: https://claude.ai/artifact/7T4ctuYo7cVCDph3XaDprQ

## Dim enough that the film's colours show and don't bloom to white.
const INK := Color(0.725, 0.69, 0.604)
const DOUBLE := "2xCR"
const DOUBLE_AT := "DEAD CENTER"
## For the words that matter most: lighter, so the film on them is nearly white.
const BRIGHT := Color(1.0, 0.98, 0.93)
const WIDTH := TerminalDrawing.WIDTH
const THIN := TerminalDrawing.THIN
## How far a drawn line strays, and runs past its ends, px.
const STRAY := 2.6
const OVERRUN := 4.0

## The ping, on the figure's plate: where it leaves from, the head of the ship's arm (PingArm). The
## ship is drawn round that.
const PING_AT := Vector2(310, 461)
const SHIP_SCALE := 3.2
const FOUND_AT := Vector2(202, 461)
## The ring that got there, which stops short of it on both sides.
const LAST_RING := 92.0
## Close together where the ping leaves and wider apart as it goes; LAST_RING is next.
const RINGS: PackedFloat32Array = [14.0, 22.0, 34.0, 51.0]
## The piece it lights: one of the game's own (ScrapShape4), turned to stand as an L.
const FOUND: PackedVector2Array = [Vector2(52.8, -44.6), Vector2(18.9, -3.7), Vector2(-30, -30), Vector2(-37.7, -18.6),
	Vector2(11.3, 7.4), Vector2(22.6, 18.6), Vector2(30.2, 26), Vector2(37.7, 18.6), Vector2(26.4, 3.7), Vector2(60.4, -40.9)]
const FOUND_MIDDLE := Vector2(16, -6)
const FOUND_TURN := 0.98
const FOUND_SCALE := 0.82
## The glints round it: where, and how far their long lines reach.
const GLINTS: Array[Array] = [[Vector2(18, -27), 17.0], [Vector2(-36, -20), 11.0], [Vector2(-30, 32), 9.0], [Vector2(26, 37), 7.0], [Vector2(40, -46), 6.0]]
const DIAMOND := 14.0
## Blocks drawn in behind the first.
const MORE := 2

## Drawn in front of the pilot: the wait before it starts, how long it takes, and the stroke long
## enough to be heard.
const WRITE_AFTER := 0.45
const WRITE_TIME := 1.3
const HEARD := 25.0
## What a filled shape costs the pen, px of line.
const FILL := 12.0
const ALL := 1e9
const TIP := Color(1.0, 0.965, 0.87)

## All of it is on the page.
signal written

class Sheet extends Control:
	var pen: ManualPen
	func _draw() -> void:
		pen._lines(self)

var _figure: ManualFigure
var _page := ""
## The text the pen starts from: the note, or what the ship can carry.
var _from: RichTextLabel
var _view: SubViewport
var _sheet: Sheet
var _picture: TextureRect
## Where everything was when last drawn.
var _drawn := []
## The page being drawn in front of the pilot, and for how long it has been.
var _writing := ""
var _since := 0.0
## How much line has left the pen: what `_line` may draw. And how much it has been asked for.
var _ink := ALL
var _asked := 0.0
## Where each stroke starts along it, as last measured, and how many have been heard.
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


## Marks for page `id`, starting from the text `from`; none with "". `fresh`: the pilot hasn't
## seen them, so they are drawn one stroke at a time, once.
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


## Whether the marks are still being drawn.
func is_writing() -> bool:
	return _writing != ""


## The rest of them at once.
func finish() -> void:
	if not is_writing():
		return
	_writing = ""
	_ink = ALL
	_drawn = []
	written.emit()


## The page it is on now, "" with none. For tests and playtests.
func page_id() -> String:
	return _page


## The text is laid out a frame after it is made, and scrolls: drawn again whenever it has moved.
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


## The pen moves on, at the same pace from its first stroke to its last.
func _write_on(delta: float) -> void:
	_since += delta
	_starts.clear()
	_lines(null)  # measures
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
		# Over the diamond, what it pays; beside that, in smaller letters, where it is
		var font := TerminalScreen.FONT
		var big := TerminalScreen.READ
		var box := TerminalDrawing.word_box(_band() + Vector2(0, -68), DOUBLE, TerminalDrawing.Side.CENTER, big)
		var foot := box.position.y + font.get_ascent(big)
		draw_string(font, Vector2(box.position.x, foot), DOUBLE, HORIZONTAL_ALIGNMENT_LEFT, -1, big, BRIGHT)
		var where := DOUBLE_AT.length() * TerminalDrawing.LETTER.x
		draw_string(font, Vector2(box.position.x - where - 12.0, foot), DOUBLE_AT, HORIZONTAL_ALIGNMENT_LEFT, -1, TerminalDrawing.SMALL, BRIGHT)


## Every stroke on the page, in the order the pen draws them, as far as it has got. With no
## canvas, only measured.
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
	_line(c, piece, true)  # a pen's width stouter
	for glint in GLINTS:
		var at: Vector2 = found + glint[0]
		var reach: float = glint[1]
		_line(c, PackedVector2Array([at - Vector2(0, reach), at + Vector2(0, reach)]), false, THIN)
		_line(c, PackedVector2Array([at - Vector2(reach * 0.6, 0), at + Vector2(reach * 0.6, 0)]), false, THIN)
	for r in RINGS:
		_line(c, TerminalDrawing.circle(ping, r), true, THIN)
	# The ring that has got there breaks round what it lit
	var clear := 54.0 / LAST_RING
	_line(c, TerminalDrawing.circle(ping, LAST_RING, PI + clear, PI + TAU - clear), false, THIN)
	_ship_with_arm(c, ping)
	# The middle of the band
	var at := _band() - Vector2(0, 18)
	var diamond := PackedVector2Array([at + Vector2(0, -DIAMOND), at + Vector2(DIAMOND, 0), at + Vector2(0, DIAMOND), at + Vector2(-DIAMOND, 0)])
	_fill(c, diamond, Colors.TERM_GLASS)
	_line(c, diamond, true)


## The ship, nose to the left, with its arm all the way out and the head at `ping`. It hides the
## rings behind it.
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
	for i in range(1, MORE + 1):
		_block(c, o + ManualFigure.BEAM_BLOCK + step * i, small)
	_sweep(c, block + Vector2(20 * s, 8), o + Vector2(520, 250), o + ManualFigure.BEAM_BLOCK + step + Vector2(14, -44))


func _block(c: CanvasItem, at: Vector2, s: float) -> void:
	for x in ManualFigure.STRAPS:
		_stroke(c, TerminalDrawing.placed(PackedVector2Array([Vector2(x, -12), Vector2(x, 12)]), at, s))
	var edge := TerminalDrawing.placed(ManualFigure.BLOCK, at, s)
	edge.append(edge[0])
	_stroke(c, edge)
	for x: float in [-15, 14]:
		_fill(c, TerminalDrawing.placed(TerminalDrawing.box(Rect2(x, -4, 3, 8)), at, s))


## An arrow swung from `a` to `b`, pulled towards `by`.
func _sweep(c: CanvasItem, a: Vector2, by: Vector2, b: Vector2) -> void:
	var points := PackedVector2Array()
	for i in 25:
		points.append(a.lerp(by, i / 24.0).lerp(by.lerp(b, i / 24.0), i / 24.0))
	_line(c, points)
	var back := by.direction_to(b).angle() + PI
	for side: float in [-0.54, 0.54]:
		_line(c, PackedVector2Array([b, b + Vector2.from_angle(back + side) * 18.0]))


## Straight lines as a hand draws them.
func _stroke(c: CanvasItem, points: PackedVector2Array) -> void:
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var length := a.distance_to(b)
		if length < 1.0:
			continue
		var along := (b - a) / length
		# Off the plate, not the screen, so a scroll doesn't redraw it another way
		var seed_at := (a - _plate()).round().dot(Vector2(3, 7)) + i * 13.0
		var over := OVERRUN if length > 30.0 else 0.0
		var run := PackedVector2Array()
		var n := maxi(2, int(length / 9.0))
		for k in n + 1:
			var d := lerpf(-over, length + over, float(k) / n)
			var off := (sin(d * 0.11 + seed_at) + sin(d * 0.047 + seed_at * 1.7)) * 0.5 * STRAY * minf(1.0, length / 60.0)
			run.append(a + along * d + along.orthogonal() * off)
		_line(c, run)


## A stroke, as much of it as the pen has ink for.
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


## A filled shape, there as soon as the pen gets to it.
func _fill(c: CanvasItem, points: PackedVector2Array, color := INK) -> void:
	if c and _ink > _asked:
		TerminalDrawing.solid(c, points, color)
	_asked += FILL


func _plate() -> Vector2:
	return _figure.plate_on_screen() - global_position


func _band() -> Vector2:
	return _figure.band_middle() + _figure.global_position - global_position


## Just after the last letter of the text the pen starts from, half way up it.
func _text_end() -> Vector2:
	var last := _from.get_total_character_count() - 1
	var line := _from.get_character_line(last)
	var font_size := _from.get_theme_font_size("normal_font_size")
	var across := (last + 1 - _from.get_line_range(line).x) * font_size / 2.0
	return _from.global_position - global_position + Vector2(across, _from.get_line_offset(line) + font_size / 2.0)
