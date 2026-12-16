class_name ManualPen
extends Control

## Another pilot's marks over the manual's salvage pages (Manual.is_marked), on the copy MOSS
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
## Picked in the Scrapper's guide lab: https://claude.ai/artifact/7T4ctuYo7cVCDph3XaDprQ

## Dim enough that the film's colours show and don't bloom to white.
const INK := Color(0.725, 0.69, 0.604)
const DOUBLE := "2xCR"
const WIDTH := TerminalDrawing.WIDTH
const THIN := TerminalDrawing.THIN
## How far a drawn line strays, and runs past its ends, px.
const STRAY := 2.6
const OVERRUN := 4.0

## The ping, on the figure's plate: where it leaves from, the head of the ship's arm (PingArm). The
## ship is drawn round that.
const PING_AT := Vector2(310, 461)
const SHIP_SCALE := 3.2
const FOUND_AT := Vector2(218, 461)
const RINGS: PackedFloat32Array = [34.0, 63.0]
const FOUND: PackedVector2Array = [Vector2(-21, 1), Vector2(-9, -15), Vector2(0, -18), Vector2(17, -14),
	Vector2(16, 9), Vector2(9, 19), Vector2(-6, 21)]
const RAYS := 8
const DIAMOND := 14.0
## Blocks drawn in behind the first.
const MORE := 2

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


## Marks for page `id`, starting from the text `from`; none with "".
func mark(id: String, from: RichTextLabel) -> void:
	_page = id if from else ""
	_from = from
	_drawn = []
	visible = _page != ""


## The page it is on now, "" with none. For tests and playtests.
func page_id() -> String:
	return _page


## The text is laid out a frame after it is made, and scrolls: drawn again whenever it has moved.
func _process(_delta: float) -> void:
	if _page == "" or not is_visible_in_tree() or not is_instance_valid(_from):
		return
	var now := [_page, global_position, size, _figure.plate_on_screen(), _from.global_position, _from.size]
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


func _draw() -> void:
	if _page == Manual.HARVESTING:
		var at := _band() + Vector2(0, -60)
		var box := TerminalDrawing.word_box(at, DOUBLE, TerminalDrawing.Side.CENTER)
		draw_string(TerminalScreen.FONT, box.position + Vector2(0, TerminalScreen.FONT.get_ascent(TerminalDrawing.SMALL)),
			DOUBLE, HORIZONTAL_ALIGNMENT_LEFT, -1, TerminalDrawing.SMALL, INK)


func _lines(c: CanvasItem) -> void:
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
	for r in RINGS:
		TerminalDrawing.path(c, TerminalDrawing.circle(ping, r), INK, true, THIN)
	# The ring that has got there breaks round what it lit
	var reach := ping.distance_to(found)
	var clear := 36.0 / reach
	TerminalDrawing.path(c, TerminalDrawing.circle(ping, reach, PI + clear, PI + TAU - clear), INK, false, THIN)
	_ship_with_arm(c, ping)
	TerminalDrawing.solid(c, TerminalDrawing.placed(FOUND, found, 1.0), INK)
	for i in RAYS:
		var way := Vector2.from_angle((i + 0.5) * TAU / RAYS)
		TerminalDrawing.path(c, PackedVector2Array([found + way * 28.0, found + way * 38.0]), INK)
	var start := _text_end() + Vector2(8, 4)
	_sweep(c, start, Vector2(start.x + 126, found.y - 4), found + Vector2(-56, 0))
	# The middle of the band
	var at := _band() - Vector2(0, 18)
	var diamond := PackedVector2Array([at + Vector2(0, -DIAMOND), at + Vector2(DIAMOND, 0), at + Vector2(0, DIAMOND), at + Vector2(-DIAMOND, 0)])
	TerminalDrawing.solid(c, diamond, Colors.TERM_GLASS)
	TerminalDrawing.path(c, diamond, INK, true)


## The ship, nose to the left, with its arm all the way out and the head at `ping`. It hides the
## rings behind it.
func _ship_with_arm(c: CanvasItem, ping: Vector2) -> void:
	var put := Transform2D(PI, Vector2(SHIP_SCALE, SHIP_SCALE), 0.0, Vector2.ZERO)
	put.origin = ping - put * PingArm.OUT
	TerminalDrawing.path(c, put * PackedVector2Array([PingArm.STOWED, PingArm.ELBOW, PingArm.OUT]), INK)
	TerminalDrawing.solid(c, put * PackedVector2Array(PingArm.HEAD.map(func(p: Vector2) -> Vector2: return p + PingArm.OUT)), INK)
	TerminalDrawing.solid(c, put * TerminalDrawing.SHIP_HULL, Colors.TERM_GLASS)
	TerminalDrawing.ship(c, put.origin, SHIP_SCALE, PI, INK, INK)


func _mark_towing(c: CanvasItem) -> void:
	var o := _plate()
	var said := Rect2(_from.global_position - global_position, _from.size)
	var mid := said.get_center()
	var wide := said.size.x / 2.0 + 6.0
	_stroke(c, PackedVector2Array([mid + Vector2(-wide, 11), mid + Vector2(wide, -12)]))
	_stroke(c, PackedVector2Array([mid + Vector2(-wide + 6, -11), mid + Vector2(wide - 2, 12)]))
	var block := o + ManualFigure.BLOCK_AT
	var s := ManualFigure.BLOCK_SCALE
	TerminalDrawing.solid(c, TerminalDrawing.placed(TerminalDrawing.box(Rect2(14, -4, 3, 8)), block, s), INK)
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
		TerminalDrawing.solid(c, TerminalDrawing.placed(TerminalDrawing.box(Rect2(x, -4, 3, 8)), at, s), INK)


## An arrow swung from `a` to `b`, pulled towards `by`.
func _sweep(c: CanvasItem, a: Vector2, by: Vector2, b: Vector2) -> void:
	var points := PackedVector2Array()
	for i in 25:
		points.append(a.lerp(by, i / 24.0).lerp(by.lerp(b, i / 24.0), i / 24.0))
	TerminalDrawing.path(c, points, INK)
	var back := by.direction_to(b).angle() + PI
	for side: float in [-0.54, 0.54]:
		TerminalDrawing.path(c, PackedVector2Array([b, b + Vector2.from_angle(back + side) * 18.0]), INK)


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
		TerminalDrawing.path(c, run, INK)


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
