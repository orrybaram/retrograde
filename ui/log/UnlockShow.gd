class_name UnlockShow
extends Control

## The moment the service key goes in (ServiceLock, ManualTab): the key lights letter by letter,
## the lock shuts to a line, and the page comes clean a word at a time, each on the same coin.
## Then the drawings open out from their middles, one after the other, and it all ends on the
## page's name, with a glint through its letters and a holographic film (UIGlow.film) that the
## name keeps for as long as the page stays up.
##
## It lies over the lock and the page, which are the real ones: the page is redrawn clean at
## `cleared`, and what hasn't come out yet is covered here. Everything drawn is worked out from
## the clock alone. Any key skips to the name (`skip`); after that it holds nothing up.
##
## Picked in the Manual unlock lab, v6: https://claude.ai/artifact/8tTeZEdunuWZmPw3VWLif7

## The lock is shut: the owner draws its page clean, under the covers.
signal cleared

const KEY_AT := 0.04
const KEY_GAP := 0.058
const SAID := "KEY ACCEPTED."
const SAID_AT := 0.62
const HUSH := 0.65
const SHUT := 0.75
const SHUT_TIME := 0.17
## When the lock is gone and the page starts to clear.
const HIT := 0.95
const WORDS_AT := HIT + 0.42
## Between two words: a little less each time, and a breath more at a new line.
const WORD_GAP := 0.135
const WORD_HURRY := 0.0035
const WORD_GAP_LEAST := 0.065
const LINE_GAP := 0.05
## A letter's turn after the one before it, and how long it scrambles.
const LETTER_GAP := 0.022
const LETTER_FLASH := 0.045
const SCRAMBLE := 0.17
const GLYPHS := "ABCDEFGHJKLMNPRSTUVWXYZ0123456789#%*+=/<>"
const FIGURE_GAP := 0.42
## The build-up, from the second drawing to the name.
const RISE := 0.75
## The film rests on the name alone by this long after it lights.
const SETTLED := 4.0

const WHITE := Color(1.0, 0.965, 0.87)
const STAR_PIXEL := 2.0
## The film over everything, and how fast its edge crosses the screen, px a second.
const FILM := 0.37
const SWEEP := 1500.0
## How much of the film the name keeps.
const KEPT := 0.5
## How far the rest of the page dims behind the name.
const DIM := 0.45

var _t := 0.0
var _playing := false
var _beats: Array[Dictionary] = []
var _next := 0
var _named_at := 0.0
var _figures_at: Array[float] = []
## Under the bars: {rect, label (its place among the page's texts), from, text, at}.
var _words: Array[Dictionary] = []

var _lock: ServiceLock
var _page: Control
var _figure: ManualFigure
var _cover: FigureCover
## Gives the name's label and the page's row in the list, as they are now.
var _marks: Callable


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	set_process(_playing)


## From the top. `page` holds the texts, still under their bars; `marks` gives [name, row].
func start(lock: ServiceLock, page: Control, figure: ManualFigure, marks: Callable) -> void:
	stop()
	_lock = lock
	_page = page
	_figure = figure
	_marks = marks
	_cover = FigureCover.new(figure)
	_words = _find_words()
	_t = 0.0
	_next = 0
	_playing = true
	_plan()
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(true)
	queue_redraw()


## Whether it still holds the keys: up to the name lighting.
func is_playing() -> bool:
	return _playing and _t < _named_at


## Whether the page is to stay under its bars for now.
func is_dark() -> bool:
	return _playing and _t < HIT


## On to the name.
func skip() -> void:
	if not is_playing():
		return
	var dark := is_dark()
	_t = _named_at
	_next = _beats.size() - 1
	if dark:
		_clear()
	_advance(0.0)


## Over and done, the film off the glass: the page was left, or the Log closed.
func stop() -> void:
	if not _playing:
		return
	var dark := is_dark()
	_playing = false
	if dark:
		_clear()
	_drop_cover()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	_film({"film": 0.0, "film_title": 0.0, "film_dim": 0.0})
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		accept_event()
		skip()


func _process(delta: float) -> void:
	_advance(minf(delta, 0.1))


func _advance(delta: float) -> void:
	var dark := is_dark()
	_t += delta
	if dark and not is_dark():
		_clear()
	while _next < _beats.size() and _t >= _beats[_next]["at"]:
		_sound(_beats[_next])
		_next += 1
	if _t < HIT:
		var shut := clampf((_t - SHUT) / SHUT_TIME, 0.0, 1.0)
		_lock.shut(1.0 - pow(1.0 - shut, 3.0))
	elif _lock.visible:
		_lock.lift(_shade())
	if _cover:
		_cover.open(_t - _figures_at[0], _t - _figures_at[1])
		if _t >= _named_at:
			_drop_cover()
	if _t >= _named_at:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	_light()
	queue_redraw()


func _clear() -> void:
	cleared.emit()
	var texts := _texts()
	for w in _words:
		w["text"] = texts[w["label"]].get_parsed_text().substr(w["from"], w["text"].length())


func _drop_cover() -> void:
	if _cover:
		_cover.queue_free()
		_cover = null


# --- The clock ---------------------------------------------------------------

func _plan() -> void:
	_beats = [{"at": KEY_AT, "what": "keys"}, {"at": HUSH, "what": "hush"}, {"at": HIT, "what": "hit"}]
	var at := WORDS_AT
	for i in _words.size():
		_words[i]["at"] = at
		_beats.append({"at": at, "what": "word", "mod": float(i) / _words.size()})
		at += maxf(WORD_GAP - WORD_HURRY * i, WORD_GAP_LEAST)
		if i + 1 < _words.size() and _words[i + 1]["rect"].position.y != _words[i]["rect"].position.y:
			at += LINE_GAP
	_figures_at = [at + 0.08, at + 0.08 + FIGURE_GAP]
	var rise := _figures_at[1] + 0.1
	_named_at = rise + RISE
	_beats.append_array([{"at": _figures_at[0], "what": "figure"}, {"at": _figures_at[1], "what": "figure"},
		{"at": rise, "what": "rise"}, {"at": _named_at, "what": "name"}])


func _sound(beat: Dictionary) -> void:
	var mod: float = beat.get("mod", 0.5)
	match beat["what"]:
		"keys":
			Sfx.play("unlock_keys")
		"hush":
			Sfx.play("unlock_hush")
		"hit":
			Sfx.play("unlock_hit")
		"word":
			Sfx.play("unlock_word", mod)
		"figure":
			Sfx.play("unlock_figure")
		"rise":
			Sfx.play("unlock_rise")
		"name":
			Sfx.play("unlock_name")


# --- What is under the bars ----------------------------------------------------

func _texts() -> Array[RichTextLabel]:
	var out: Array[RichTextLabel] = []
	for node in _page.find_children("*", "RichTextLabel", true, false):
		out.append(node as RichTextLabel)
	return out


## Every run of bars on the page, where it is. The word under it is as long, letter for letter,
## so it comes out in the same place.
func _find_words() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var bars := RegEx.create_from_string(Manual.BAR + "+")
	var texts := _texts()
	for i in texts.size():
		var label := texts[i]
		var font_size := label.get_theme_font_size("normal_font_size")
		for run in bars.search_all(label.get_parsed_text()):
			var room := Vector2(run.get_string().length() * font_size / 2.0, font_size)
			out.append({"rect": Rect2(_letter_at(label, run.get_start()), room), "label": i, "from": run.get_start(),
				"text": run.get_string(), "size": font_size, "at": 0.0})
	return out


## Where a text's letter is on the screen, whichever line it wrapped to.
func _letter_at(label: RichTextLabel, index: int) -> Vector2:
	var line := label.get_character_line(index)
	var across := (index - label.get_line_range(line).x) * label.get_theme_font_size("normal_font_size") / 2.0
	return label.global_position + Vector2(across, label.get_line_offset(line))


## Round the letters of the page's name, over as many lines as it takes.
func _name_rect(title: RichTextLabel) -> Rect2:
	var text := title.get_parsed_text()
	var out := Rect2(_letter_at(title, 0), TerminalScreen.CELL)
	for i in text.length():
		if text[i] != " ":
			out = out.merge(Rect2(_letter_at(title, i), TerminalScreen.CELL))
	return out


# --- The film ------------------------------------------------------------------

func _film(values: Dictionary) -> void:
	if is_inside_tree():
		get_tree().call_group("ui_glow", "film", values)


## What the glass lays the film over now: the lit words and drawings, the two sweeps, the name.
func _light() -> void:
	var u := _t - HIT
	var d := _t - _named_at
	var spots: Array[Vector4] = []
	var heat := PackedFloat32Array()
	var lit := func(r: Rect2, amount: float) -> void:
		if amount > 0.01 and spots.size() < UIGlow.FILM_SPOTS:
			spots.append(Vector4(r.position.x, r.position.y, r.end.x, r.end.y))
			heat.append(minf(amount, 1.0))
	var marks: Array = _marks.call()
	var row: Control = marks[1]
	if u < 0.0:
		var key := _lock.key_rect()
		var letters := clampi(ceili((_t - KEY_AT) / KEY_GAP), 0, _lock.typed().length())
		if _t < SHUT:
			key.size.x = letters * key.size.y / 2.0
			lit.call(key.grow(6), 1.0 if letters > 0 else 0.0)
		else:
			lit.call(_lock.window_rect().grow(10), clampf((_t - SHUT) / SHUT_TIME, 0.0, 1.0))
	else:
		for w in _words:
			var since: float = _t - w["at"]
			lit.call((w["rect"] as Rect2).grow(5), 1.1 * exp(-maxf(0.0, since - 0.25) * 0.9) if since > 0.0 else clampf(1.0 + since / 0.14, 0.0, 1.0))
		var plates := _figure.halves()
		for i in 2:
			var since := _t - _figures_at[i]
			if since > 0.0:
				lit.call(plates[i], exp(-maxf(0.0, since - 0.3) * 1.1))
		if d > 0.0:
			lit.call(row.get_global_rect(), clampf(d * 2.0, 0.0, 1.0) * 0.9)
	while spots.size() < UIGlow.FILM_SPOTS:
		spots.append(Vector4.ZERO)
		heat.append(0.0)
	var name_rect := _name_rect(marks[0])
	var first := maxf(0.3 * (1.0 if d < 0.0 else exp(-d)), exp(-maxf(0.0, u - 0.5) * 2.0)) if u > 0.0 else 0.0
	var second := 0.6 * exp(-maxf(0.0, d - 0.6) * 1.6) if d > 0.0 else 0.0
	var over := size / 2.0 + global_position
	var name_mid := name_rect.get_center()
	_film({
		"film": FILM,
		"film_time": _t,
		"film_spots": spots,
		"film_heat": heat,
		"film_sweeps": [Vector4(over.x, over.y, u * SWEEP, first), Vector4(name_mid.x, name_mid.y, d * SWEEP, second)],
		"film_name": Vector4(name_rect.position.x, name_rect.position.y, name_rect.end.x, name_rect.end.y),
		"film_title": clampf(d * 6.0, 0.0, 1.0) * maxf(0.95 * exp(-maxf(0.0, d - 1.3) * 0.9), KEPT) if d > 0.0 else 0.0,
		"film_dim": DIM * clampf((d + 0.35) / 0.35, 0.0, 1.0) * exp(-maxf(0.0, d - 0.9) * 2.2),
	})


# --- What is drawn ---------------------------------------------------------------

## How much of the lock's shade is left over the page, 0..1.
func _shade() -> float:
	return exp(-(_t - HIT) * 7.0)


func _draw() -> void:
	if not _playing:
		return
	draw_set_transform(-global_position)
	if _t < HIT:
		_draw_lock()
		return
	var u := _t - HIT
	if u < 0.22:
		var wide := 920.0 + u / 0.22 * 900.0
		var mid := global_position + size / 2.0
		draw_rect(Rect2(mid.x - wide / 2.0, mid.y - 1.0, wide, 3.0), Color(WHITE, 1.0 - u / 0.22))
	if _t >= _named_at:
		_draw_name()
	elif _t < _figures_at[1] + SETTLED:
		for i in _words.size():
			_draw_word(i, _words[i])


func _draw_lock() -> void:
	var key := _lock.key_rect()
	var cell := Vector2(key.size.y / 2.0, key.size.y)
	if _t < SHUT:
		for i in _lock.typed().length():
			var u := _t - KEY_AT - i * KEY_GAP
			if u < 0.0:
				break
			_letter(_lock.typed()[i], Rect2(key.position + Vector2(i * cell.x, 0), cell), 1.0 + 0.1 * exp(-u * 13.0), -6.0 * exp(-u * 10.0),
				Colors.TERM_HIGH.lerp(WHITE, exp(-u * 8.0)))
		var said := SAID.substr(0, clampi(int((_t - SAID_AT) * 130.0), 0, SAID.length()))
		var small := TerminalScreen.SMALL
		draw_string(TerminalScreen.FONT, _lock.message_at() + Vector2(0, TerminalScreen.FONT.get_ascent(small)), said,
			HORIZONTAL_ALIGNMENT_LEFT, -1, small, Colors.TERM_HIGH)
	else:
		draw_rect(_lock.window_rect(), Color(WHITE, clampf((_t - SHUT) / SHUT_TIME, 0.0, 1.0)))


## A word as it comes out: its bar, brightening; a flash; then its letters, scrambling into place.
func _draw_word(index: int, word: Dictionary) -> void:
	var r: Rect2 = word["rect"]
	var u: float = _t - word["at"]
	if u < 0.0:
		var bar := ManualFigure.BAR_COLOR.lerp(Colors.TERM_HIGH, 0.6 * clampf(1.0 + u / 0.14, 0.0, 1.0))
		draw_rect(r, bar.lerp(Color.BLACK, Colors.MODAL_DIM.a * _shade()))
		return
	var text: String = word["text"]
	var cell := Vector2(r.size.x / text.length(), r.size.y)
	var settled := text.length() * LETTER_GAP + SCRAMBLE
	if u < settled + 0.5:
		var pop := 1.0 + 0.05 * exp(-maxf(0.0, u - settled * 0.6) * 11.0) * clampf(u * 20.0, 0.0, 1.0)
		draw_rect(r, Colors.TERM_GLASS)
		draw_set_transform(r.get_center() * (1.0 - pop) - global_position, 0.0, Vector2.ONE * pop)
		for i in text.length():
			var at := Rect2(r.position + Vector2(i * cell.x, 0), cell)
			var since := u - i * LETTER_GAP
			if since < 0.0:
				draw_rect(at, Colors.TERM_HIGH)
			elif since < LETTER_FLASH:
				draw_rect(at, WHITE)
			else:
				var glyph := text[i] if since > SCRAMBLE else GLYPHS[int(_chance(index * 31 + i * 7 + int(_t * 28.0)) * GLYPHS.length())]
				_glyph(glyph, at.position, int(cell.y), Colors.TERM_HIGH)
		draw_set_transform(-global_position)
	if u < 0.7:
		var a := _chance(index * 13) * TAU
		var out := (1.0 - exp(-u * 5.0)) * (34.0 + r.size.x * 0.35)
		_star(r.get_center() + Vector2(cos(a) * 1.3, sin(a) * 0.75) * out, 4.0 - u * 6.0, 1.0 - u * 1.5)


## The page's name: a glint through it, a letter at a time, and a line of sparkles over and under.
func _draw_name() -> void:
	var title: RichTextLabel = _marks.call()[0]
	var text := title.get_parsed_text()
	var cell := TerminalScreen.CELL
	var d := _t - _named_at
	for i in text.length():
		var u := d - i * 0.035
		if u >= 0.0 and u <= 0.5 and text[i] != " ":
			var e := exp(-u * 8.0)
			_letter(text[i], Rect2(_letter_at(title, i), cell), 1.0 + 0.16 * e, -3.0 * e, Colors.TERM_HIGH.lerp(WHITE, e))
	var sparkles := 14
	var room := _name_rect(title)
	var step := room.size.x / sparkles
	for k in sparkles:
		var u := d - 0.05 - k * 0.05
		var q := u / 0.75
		if q > 0.0 and q < 1.0:
			var side := 1.0 if k % 2 else -1.0
			var off := (room.size.y - cell.y) / 2.0 + 16.0 + 26.0 * (1.0 - exp(-u * 4.0)) * (0.5 + _chance(k * 5))
			_star(room.position + Vector2(8.0 + k * step + _chance(k) * 10.0, room.size.y / 2.0 + side * off),
				sin(q * PI) * (2.0 + _chance(k * 3) * 2.5), sin(q * PI))


## One letter over its own cell, grown about its middle and lifted.
func _letter(what: String, cell: Rect2, grown: float, lift: float, color: Color) -> void:
	draw_rect(cell, Colors.TERM_GLASS)
	draw_set_transform(cell.get_center() * (1.0 - grown) + Vector2(0, lift) - global_position, 0.0, Vector2.ONE * grown)
	_glyph(what, cell.position, int(cell.size.y), color)
	draw_set_transform(-global_position)


func _glyph(what: String, at: Vector2, font_size: int, color: Color) -> void:
	draw_char(TerminalScreen.FONT, at + Vector2(0, TerminalScreen.FONT.get_ascent(font_size)), what, font_size, color)


## A four-pointed sparkle in the font's own pixels, `reach` of them a side.
func _star(at: Vector2, reach: float, alpha: float) -> void:
	var r := roundi(reach)
	if r < 1 or alpha <= 0.0:
		return
	var color := Color(WHITE, minf(alpha, 1.0))
	var p := STAR_PIXEL
	at = (at / p).round() * p
	draw_rect(Rect2(at.x - r * p, at.y, (2 * r + 1) * p, p), color)
	draw_rect(Rect2(at.x, at.y - r * p, p, (2 * r + 1) * p), color)
	if r > 2:
		draw_rect(Rect2(at - Vector2.ONE * p, Vector2.ONE * 3.0 * p), color)


## 0..1, the same for the same `n`: the show's dice, off the game's own (RNG).
static func _chance(n: int) -> float:
	return fposmod(sin(n * 127.1 + 11.7) * 43758.5453, 1.0)


## The drawing as it was under its bars, over the clean one, coming away in cells from the middle
## of each half outwards.
class FigureCover extends ManualFigure:
	func _init(over: ManualFigure) -> void:
		super()
		custom_minimum_size = Vector2.ZERO
		over.add_child(self)
		size = over.size
		var look := ShaderMaterial.new()
		look.shader = preload("res://ui/log/FigureCover.gdshader")
		look.set_shader_parameter("room", over.size)
		var origins := over.middles()
		look.set_shader_parameter("middle_top", origins[0])
		look.set_shader_parameter("middle_foot", origins[1])
		look.set_shader_parameter("split", over.split())
		look.set_shader_parameter("lit", Vector3(Colors.TERM_HIGH.r, Colors.TERM_HIGH.g, Colors.TERM_HIGH.b))
		_picture.material = look
		show_page(over.page_id(), true)
		open(-1.0, -1.0)

	## Seconds since each half started to open; before that, negative.
	func open(top: float, foot: float) -> void:
		(_picture.material as ShaderMaterial).set_shader_parameter("since", Vector2(top, foot))
