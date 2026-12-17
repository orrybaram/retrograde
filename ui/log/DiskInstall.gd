class_name DiskInstall
extends Control

## MOSS's data disk going into the ship (TraderStock.MARKED_PAGES): a window over the manual's
## harvesting page, filled with the disk's sectors, which light out of order as the old drive
## clunks and grinds through them, over a bar and what it finds. Once, part way, it can't read a
## sector, knocks, and tries again. Then the window shuts to a line and the page under it is as
## it was: what's new on it is the pen's to draw (ManualPen), at `finished`.
##
## Everything drawn is worked out from the clock alone. Any key skips to the end (`skip`).
##
## Picked in the Data disk lab: https://claude.ai/artifact/Vy1ujzn3GArNh4wQAbHZy7

## The window has shut: the page is the pilot's again.
signal finished
## What the foot of the screen should say has changed.
signal said

const WINDOW := Vector2(680, 362)
const BAR := 34.0
## When the window has opened, the disk goes in, the motor starts, and the first sector is read.
const OPEN_TIME := 0.2
const IN_AT := 0.4
const MOTOR_AT := 0.7
const READ_AT := 1.15
## How long the reading takes, in how many steps, and the one that sticks.
const READ_TIME := 5.0
const STEPS := 40
const STICKS_AT := 25
const STUCK_TIME := 1.35
## After the last sector: the disk comes out, a breath, and the window shuts.
const OUT := 0.35
const HUSH := 0.75
const SHUT := 1.05
const SHUT_TIME := 0.2
## After the window has gone, the rows with something new on them light one after the other.
const ROWS_AT: PackedFloat32Array = [0.16, 0.3]
const ROW_SPARKLE := 0.8

const SECTORS := Vector2i(32, 7)
const SECTOR := Vector2(20, 22)
## Steps through the sectors, with nothing in common with how many there are: it meets each once.
const SCATTER := 89
const WHITE := Color(1.0, 0.965, 0.87)
## What the drive finds, and how much of the disk it has read by then.
const FACTS: Array[Array] = [[0.06, "LABEL: NONE"], [0.22, "FORMAT: DEBA MK 5"], [0.42, "OWNER: UNREADABLE"],
	[0.7, "FOUND: SECTION 5"], [0.9, "NEW NOTES: 6"]]

var _t := 0.0
var _on := false
var _done := false
## When each step has been read.
var _ticks := PackedFloat32Array()
var _stuck_at := 0.0
var _read := 0
var _beats: Array[Dictionary] = []
var _next := 0
var _message := ""
## Gives the list's rows with something new on them, where they are on the screen.
var _rows: Callable


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plan()


func _ready() -> void:
	set_process(_on)


func start(rows: Callable) -> void:
	_rows = rows
	_t = 0.0
	_next = 0
	_read = 0
	_done = false
	_on = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(true)
	_say()
	queue_redraw()


## Whether the disk is still being read: it holds the keys, and the page shows nothing new.
func is_running() -> bool:
	return _on and not _done


func message() -> String:
	return _message


func is_stuck() -> bool:
	return is_running() and _t > _stuck_at + 0.1 and _t < _stuck_at + STUCK_TIME


## How much of the disk is read, 0..1.
func progress() -> float:
	return float(_read) / STEPS


## On to the end, with the last sound of it.
func skip() -> void:
	if not is_running():
		return
	while _next < _beats.size() and _beats[_next]["at"] < end_time():
		_next += 1
	_t = end_time()
	_advance(0.0)


## Gone, wherever it had got to: the tab was left, or the Log closed.
func stop() -> void:
	_on = false
	_done = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	queue_redraw()


## When the window has shut.
func end_time() -> float:
	return _ticks[STEPS - 1] + SHUT


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		accept_event()
		skip()


func _process(delta: float) -> void:
	if not _on:
		return
	_advance(minf(delta, 0.1))


func _advance(delta: float) -> void:
	_t += delta
	while _next < _beats.size() and _t >= _beats[_next]["at"]:
		_sound(_beats[_next])
		_next += 1
	while _read < STEPS and _t >= _ticks[_read]:
		_read += 1
	if _t >= MOTOR_AT and _t < _ticks[STEPS - 1] + OUT:
		# Up to speed over half a second
		Sfx.hold("disk_motor", 0.5 * clampf((_t - MOTOR_AT) / 0.5, 0.0, 1.0))
	_say()
	if not _done and _t >= end_time():
		_done = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		finished.emit()
	if _t > end_time() + ROWS_AT[-1] + ROW_SPARKLE:
		stop()
	queue_redraw()


func _say() -> void:
	var now := "READING DISK"
	if _t < MOTOR_AT:
		now = "DISK IN DRIVE"
	elif is_stuck():
		now = "READ ERROR. RETRYING"
	elif _read == STEPS:
		now = "DISK READ"
	if now != _message:
		_message = now
		said.emit()


# --- The clock ---------------------------------------------------------------

## The steps are uneven, every seventh a long one, and sound by turns.
func _plan() -> void:
	var lengths := PackedFloat32Array()
	var sum := 0.0
	for i in STEPS:
		lengths.append((2.6 if i % 7 == 6 else 1.0) * (0.55 + 0.9 * _chance(i * 3 + 1)))
		sum += lengths[i]
	_beats = [{"at": IN_AT, "what": "in"}]
	var at := READ_AT
	for i in STEPS:
		if i == STICKS_AT:
			_stuck_at = at
			_beats.append({"at": at + 0.12, "what": "retry"})
			at += STUCK_TIME
		at += lengths[i] / sum * READ_TIME
		_ticks.append(at)
		_beats.append({"at": at, "what": "seek" if i % 4 == 3 else ("read" if i % 4 == 1 else "step"), "mod": _chance(i * 5)})
	_beats.append_array([{"at": at + OUT, "what": "out"}, {"at": at + HUSH, "what": "hush"}, {"at": at + SHUT, "what": "done"}])
	for after in ROWS_AT:
		_beats.append({"at": at + SHUT + after, "what": "row"})


func _sound(beat: Dictionary) -> void:
	var mod: float = beat.get("mod", 0.5)
	match beat["what"]:
		"in":
			Sfx.play("disk_in")
		"step":
			Sfx.play("disk_step", mod)
		"seek":
			Sfx.play("disk_seek", mod)
		"read":
			Sfx.play("disk_read")
		"retry":
			Sfx.play("disk_retry")
		"out":
			Sfx.play("disk_out")
		"hush":
			Sfx.play("unlock_hush")
		"done":
			Sfx.play("disk_done")
		"row":
			Sfx.play("unlock_word")


# --- What is drawn -------------------------------------------------------------

func _draw() -> void:
	if not _on:
		return
	var after := _t - end_time()
	var shade := Colors.MODAL_DIM
	shade.a *= exp(-after * 7.0) if after > 0.0 else clampf(_t / OPEN_TIME, 0.0, 1.0)
	draw_rect(Rect2(Vector2.ZERO, size), shade)
	if after >= 0.0:
		_draw_sparkles(after)
		return
	var middle := (size / 2.0).round()
	var shut := clampf((after + SHUT_TIME) / (SHUT_TIME - 0.03), 0.0, 1.0)
	if shut > 0.0:
		shut = 1.0 - pow(1.0 - shut, 3.0)
		var left := maxf(3.0, WINDOW.y * (1.0 - shut))
		var line := Rect2(middle - Vector2(WINDOW.x, left) / 2.0, Vector2(WINDOW.x, left))
		draw_rect(line, Colors.TERM_GLASS)
		draw_rect(line, Color(WHITE, shut))
		return
	var tall := WINDOW.y * clampf(_t / OPEN_TIME, 0.0, 1.0)
	var window := Rect2(middle - Vector2(WINDOW.x, tall) / 2.0, Vector2(WINDOW.x, tall))
	draw_rect(window, Colors.TERM_GLASS)
	if tall > 4.0:
		draw_rect(window.grow(-1), Colors.TERM, false, TerminalScreen.RULE)
	if _t >= OPEN_TIME:
		_draw_inside(window.position)


func _draw_inside(o: Vector2) -> void:
	draw_rect(Rect2(o + Vector2(2, 2), Vector2(WINDOW.x - 4, BAR - 2)), Colors.TERM_BAR)
	_write(TraderStock.item(TraderStock.MARKED_PAGES)["label"], o + Vector2(16, 3), TerminalScreen.READ, Colors.TERM_INK)
	var share := progress()
	var sectors := SECTORS.x * SECTORS.y
	for i in sectors:
		# Read out of order, the last few still bright
		var turn := float(i * SCATTER % sectors) / sectors
		var color := Colors.TERM_FAINT
		if turn < share:
			color = Colors.TERM_HIGH if turn > share - 0.04 and _read < STEPS else (Colors.TERM if _chance(i) > 0.25 else Colors.TERM_DIM)
		draw_rect(Rect2(o + Vector2(21, 53) + Vector2(i % SECTORS.x, i / SECTORS.x) * SECTOR, Vector2(16, 18)), color)
	for i in STEPS:
		var color := Colors.TERM_FAINT
		if i < _read:
			color = Colors.TERM_HIGH if i == _read - 1 else Colors.TERM
		elif i == _read and int(_t * (3.0 if is_stuck() else 9.0)) % 2 == 1:
			color = Colors.DANGER if is_stuck() else Colors.TERM_DIM
		draw_rect(Rect2(o + Vector2(21 + i * 16, 223), Vector2(12, 20)), color)
	_write("%d%%" % roundi(share * 100.0), o + Vector2(21, 255), TerminalScreen.READ, Colors.TERM_HIGH)
	var found := ""
	for fact in FACTS:
		if share >= fact[0]:
			found = fact[1]
	_write(found, o + Vector2(181, 255), TerminalScreen.READ, Colors.TERM)
	_write("SECTORS %03d / %d" % [int(share * sectors), sectors], o + Vector2(21, 311), TerminalScreen.SMALL, Colors.TERM_DIM)


func _write(what: String, at: Vector2, font_size: int, color: Color) -> void:
	var font := TerminalScreen.FONT
	draw_string(font, at + Vector2(0, font.get_ascent(font_size)), what, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## Round each row with something new on it, as it lights.
func _draw_sparkles(after: float) -> void:
	var rows: Array = _rows.call() if _rows.is_valid() else []
	for i in mini(rows.size(), ROWS_AT.size()):
		var u := after - ROWS_AT[i]
		if u <= 0.0 or u >= ROW_SPARKLE:
			continue
		var row: Rect2 = rows[i]
		for k in 3:
			var off := Vector2(60 + k * 55 + _chance(k + i * 5) * 20.0, row.size.y / 2.0 + (1.0 if k % 2 else -1.0) * (8.0 + u * 22.0))
			TerminalDrawing.sparkle(self, row.position - global_position + off, 3.5 - u * 4.0, Color(WHITE, 1.0 - u * 1.25))


## 0..1, the same for the same `n`: the drive's dice, off the game's own (RNG).
static func _chance(n: int) -> float:
	return fposmod(sin(n * 127.1 + 11.7) * 43758.5453, 1.0)
