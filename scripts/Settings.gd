extends Node

## Every setting the player can turn, in one place: what there is (SECTIONS, which the settings
## pages are drawn from), what each is at, and the file they are kept in. They belong to the
## machine, not to a pilot. Whoever a setting touches asks for it (`share`, `choice`, `typing`)
## and, to follow it live, listens to `changed`; only the window is turned from here.
##
## A LEVEL goes from 0 to STEPS; an OPTION is one of a row's `options`, kept as its place in
## them. At its defaults the game looks and plays as it was made to.

signal changed(id: StringName)

enum Kind { LEVEL, OPTION }

const STEPS := 10
const DEFAULT_PATH := "user://settings.cfg"
## Where the one sound level was kept before there were settings: it comes over as MASTER.
const OLD_AUDIO_PATH := "user://audio.cfg"

const SECTIONS := [
	{"title": "SOUND", "rows": [
		{"id": &"master", "label": "MASTER", "kind": Kind.LEVEL, "default": 10, "help": "EVERYTHING YOU HEAR."},
		{"id": &"effects", "label": "EFFECTS", "kind": Kind.LEVEL, "default": 10, "help": "ENGINES, CUTTING, SONAR, MENUS."},
		{"id": &"voices", "label": "VOICES", "kind": Kind.LEVEL, "default": 10, "help": "THE BLIPS UNDER CREW AND RADIO LINES."},
		{"id": &"away", "label": "WHEN AWAY", "kind": Kind.OPTION, "default": 1, "options": ["MUTE", "KEEP ON"], "help": "WHEN ANOTHER WINDOW IS IN FRONT."},
	]},
	{"title": "DISPLAY", "rows": [
		{"id": &"screen", "label": "SCREEN", "kind": Kind.OPTION, "default": 0, "options": ["WINDOW", "FULL"], "help": "THE WHOLE SCREEN, OR A WINDOW."},
		{"id": &"vsync", "label": "VSYNC", "kind": Kind.OPTION, "default": 0, "options": ["ON", "OFF"], "help": "ON STOPS THE PICTURE TEARING."},
		{"id": &"fps", "label": "FRAME LIMIT", "kind": Kind.OPTION, "default": 0, "options": ["NONE", "60", "120", "144"], "help": "LOWER RUNS COOLER AND QUIETER."},
	]},
	{"title": "TUBE", "rows": [
		{"id": &"scanlines", "label": "SCANLINES", "kind": Kind.LEVEL, "default": 5, "help": "THE DARK LINES ACROSS THE PICTURE."},
		{"id": &"glow", "label": "GLOW", "kind": Kind.LEVEL, "default": 5, "help": "LIGHT SPILLING OFF BRIGHT THINGS."},
		{"id": &"glass", "label": "GLASS", "kind": Kind.OPTION, "default": 0, "options": ["CURVED", "FLAT"], "help": "THE BEND OF A FULL-SCREEN TERMINAL."},
		{"id": &"interference", "label": "INTERFERENCE", "kind": Kind.LEVEL, "default": 5, "help": "HOW OFTEN THE PICTURE SLIPS SIDEWAYS."},
	]},
	{"title": "COMFORT", "rows": [
		{"id": &"shake", "label": "SCREEN SHAKE", "kind": Kind.LEVEL, "default": 10, "help": "HITS, BOOST AND EXPLOSIONS."},
		{"id": &"flashes", "label": "FLASHES", "kind": Kind.OPTION, "default": 0, "options": ["FULL", "SOFT"], "help": "SOFT TAKES THE EDGE OFF HITS AND BLASTS."},
		{"id": &"crew_lines", "label": "CREW LINES", "kind": Kind.OPTION, "default": 1, "options": ["SHORT", "NORMAL", "LONG"], "help": "HOW LONG A SUBTITLE STAYS UP."},
	]},
	{"title": "TEXT", "rows": [
		{"id": &"text_speed", "label": "TEXT SPEED", "kind": Kind.OPTION, "default": 1, "options": ["SLOW", "NORMAL", "FAST", "INSTANT"], "help": "HOLDING ENTER HURRIES TEXT AT ANY SPEED."},
	]},
]

const FPS := [0, 60, 120, 144]
## What each TEXT SPEED does to how fast text types, and each CREW LINES to how long a line stays.
const TYPING := [0.5, 1.0, 4.0, 10000.0]
const CREW_STAY := [0.6, 1.0, 1.75]

## The file they are kept in; "" keeps them in memory (headless: tests and the smoke run).
var path := ""

var _rows := {}
var _at := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for section in SECTIONS:
		for row in section["rows"]:
			_rows[row["id"]] = row
			_at[row["id"]] = row["default"]
	if not _quiet():
		use_path(DEFAULT_PATH)


## Keep them in another file, and take what it holds.
func use_path(where: String) -> void:
	path = where
	var cfg := ConfigFile.new()
	var kept := path != "" and cfg.load(path) == OK
	for id in _rows:
		_at[id] = _clean(id, cfg.get_value("settings", id, _rows[id]["default"]))
	if not kept and path == DEFAULT_PATH:
		_at[&"master"] = _old_volume()
	for id in _rows:
		_tell(id)


func row(id: StringName) -> Dictionary:
	return _rows[id]


## A LEVEL's steps, or which of its options an OPTION is on.
func choice(id: StringName) -> int:
	return _at[id]


## A LEVEL as a share of the most it can be, 0 to 1.
func share(id: StringName) -> float:
	return float(_at[id]) / STEPS


## A LEVEL against where it starts: 1 at its default, 0 off.
func times(id: StringName) -> float:
	return float(_at[id]) / float(_rows[id]["default"])


## How it reads: "80%", "OFF", "CURVED".
func shown(id: StringName) -> String:
	var r: Dictionary = _rows[id]
	if r["kind"] == Kind.OPTION:
		return r["options"][_at[id]]
	return "OFF" if _at[id] == 0 else "%d%%" % roundi(share(id) * 100.0)


func put(id: StringName, value: int) -> void:
	var next := _clean(id, value)
	if next == _at[id]:
		return
	_at[id] = next
	_keep()
	_tell(id)


## One step along: a level stops at its ends, an option comes round.
func step(id: StringName, dir: int) -> void:
	var r: Dictionary = _rows[id]
	if r["kind"] == Kind.OPTION:
		put(id, posmod(_at[id] + dir, r["options"].size()))
	else:
		put(id, _at[id] + dir)


## A section (its place in SECTIONS) back as it came.
func reset(section: int) -> void:
	for r in SECTIONS[section]["rows"]:
		put(r["id"], r["default"])


## How fast text made to type at `chars_per_sec` goes.
func typing(chars_per_sec: float) -> float:
	return chars_per_sec * TYPING[_at[&"text_speed"]]


func crew_stay() -> float:
	return CREW_STAY[_at[&"crew_lines"]]


func soft_flashes() -> bool:
	return _at[&"flashes"] == 1


func _clean(id: StringName, value: Variant) -> int:
	var r: Dictionary = _rows[id]
	if not (value is int or value is float):
		return r["default"]
	var most: int = STEPS if r["kind"] == Kind.LEVEL else r["options"].size() - 1
	return clampi(int(value), 0, most)


func _keep() -> void:
	if path == "":
		return
	var cfg := ConfigFile.new()
	for id in _at:
		cfg.set_value("settings", id, _at[id])
	cfg.save(path)


func _old_volume() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(OLD_AUDIO_PATH) != OK:
		return STEPS
	var was: Variant = cfg.get_value("sfx", "volume", 1.0)
	return clampi(roundi(float(was) * STEPS), 0, STEPS) if was is float or was is int else STEPS


func _tell(id: StringName) -> void:
	if not _quiet():
		_fit_window(id)
	changed.emit(id)


## No window to turn and no file of the player's to touch: headless, or a playtest (which picks
## its own file).
static func _quiet() -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	return Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--playtest"))


## Only what is different is turned, so a window the player has maximised stays so.
func _fit_window(id: StringName) -> void:
	match id:
		&"screen":
			var full := choice(id) == 1
			var mode := DisplayServer.window_get_mode()
			var is_full := mode in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
			if full != is_full:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if full else DisplayServer.WINDOW_MODE_WINDOWED)
		&"vsync":
			var mode := DisplayServer.VSYNC_ENABLED if choice(id) == 0 else DisplayServer.VSYNC_DISABLED
			if DisplayServer.window_get_vsync_mode() != mode:
				DisplayServer.window_set_vsync_mode(mode)
		&"fps":
			Engine.max_fps = FPS[choice(id)]
