extends Node

signal changed(id: StringName)

enum Kind { LEVEL, OPTION }

const STEPS := 10
const DEFAULT_PATH := "user://settings.cfg"
const OLD_AUDIO_PATH := "user://audio.cfg"

const SECTIONS := [
	{"title": &"SET_TITLE_SOUND", "rows": [
		{"id": &"master", "label": &"SET_MASTER", "kind": Kind.LEVEL, "default": 10, "help": &"SET_HELP_EVERYTHING_YOU_HEAR"},
		{"id": &"effects", "label": &"SET_EFFECTS", "kind": Kind.LEVEL, "default": 10, "help": &"SET_HELP_ENGINES_CUTTING_SONAR_MENUS"},
		{"id": &"voices", "label": &"SET_VOICES", "kind": Kind.LEVEL, "default": 10, "help": &"SET_HELP_THE_BLIPS_UNDER_CREW_AND_RADIO"},
		{"id": &"away", "label": &"SET_WHEN_AWAY", "kind": Kind.OPTION, "default": 1, "options": [&"SET_OPT_MUTE", &"SET_OPT_KEEP_ON"], "help": &"SET_HELP_WHEN_ANOTHER_WINDOW_IS_IN_FRONT"},
	]},
	{"title": &"SET_TITLE_DISPLAY", "rows": [
		{"id": &"screen", "label": &"SET_SCREEN", "kind": Kind.OPTION, "default": 0, "options": [&"SET_OPT_WINDOW", &"SET_OPT_FULL"], "help": &"SET_HELP_THE_WHOLE_SCREEN_OR_A_WINDOW"},
		{"id": &"vsync", "label": &"SET_VSYNC", "kind": Kind.OPTION, "default": 0, "options": [&"SET_OPT_ON", &"SET_OPT_OFF"], "help": &"SET_HELP_ON_STOPS_THE_PICTURE_TEARING"},
		{"id": &"fps", "label": &"SET_FRAME_LIMIT", "kind": Kind.OPTION, "default": 0, "options": [&"SET_OPT_NONE", "60", "120", "144"], "help": &"SET_HELP_LOWER_RUNS_COOLER_AND_QUIETER"},
	]},
	{"title": &"SET_TITLE_TUBE", "rows": [
		{"id": &"scanlines", "label": &"SET_SCANLINES", "kind": Kind.LEVEL, "default": 5, "help": &"SET_HELP_THE_DARK_LINES_ACROSS_THE_PICTURE"},
		{"id": &"glow", "label": &"SET_GLOW", "kind": Kind.LEVEL, "default": 5, "help": &"SET_HELP_LIGHT_SPILLING_OFF_BRIGHT_THINGS"},
		{"id": &"glass", "label": &"SET_GLASS", "kind": Kind.OPTION, "default": 0, "options": [&"SET_OPT_CURVED", &"SET_OPT_FLAT"], "help": &"SET_HELP_THE_BEND_OF_A_FULL_SCREEN"},
		{"id": &"interference", "label": &"SET_INTERFERENCE", "kind": Kind.LEVEL, "default": 5, "help": &"SET_HELP_HOW_OFTEN_THE_PICTURE_SLIPS_SIDEWAYS"},
	]},
	{"title": &"SET_TITLE_COMFORT", "rows": [
		{"id": &"shake", "label": &"SET_SCREEN_SHAKE", "kind": Kind.LEVEL, "default": 10, "help": &"SET_HELP_HITS_BOOST_AND_EXPLOSIONS"},
		{"id": &"flashes", "label": &"SET_FLASHES", "kind": Kind.OPTION, "default": 0, "options": [&"SET_OPT_FULL", &"SET_OPT_SOFT"], "help": &"SET_HELP_SOFT_TAKES_THE_EDGE_OFF_HITS"},
		{"id": &"crew_lines", "label": &"SET_CREW_LINES", "kind": Kind.OPTION, "default": 1, "options": [&"SET_OPT_SHORT", &"SET_OPT_NORMAL", &"SET_OPT_LONG"], "help": &"SET_HELP_HOW_LONG_A_SUBTITLE_STAYS_UP"},
	]},
	{"title": &"SET_TITLE_TEXT", "sample": true, "rows": [
		{"id": &"text_speed", "label": &"SET_TEXT_SPEED", "kind": Kind.OPTION, "default": 1, "options": [&"SET_OPT_SLOW", &"SET_OPT_NORMAL", &"SET_OPT_FAST", &"SET_OPT_INSTANT"], "help": &"SET_HELP_HOLDING_ENTER_HURRIES_TEXT_AT_ANY"},
	]},
]

const FPS := [0, 60, 120, 144]
const TYPING := [0.5, 1.0, 4.0, 10000.0]
const CREW_STAY := [0.6, 1.0, 1.75]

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


func choice(id: StringName) -> int:
	return _at[id]


func share(id: StringName) -> float:
	return float(_at[id]) / STEPS


func times(id: StringName) -> float:
	return float(_at[id]) / float(_rows[id]["default"])


func shown(id: StringName) -> String:
	var r: Dictionary = _rows[id]
	if r["kind"] == Kind.OPTION:
		return Loc.t(r["options"][_at[id]])
	return Loc.t(&"SET_OFF") if _at[id] == 0 else "%d%%" % roundi(share(id) * 100.0)


func put(id: StringName, value: int) -> void:
	var next := _clean(id, value)
	if next == _at[id]:
		return
	_at[id] = next
	_keep()
	_tell(id)


func step(id: StringName, dir: int) -> void:
	var r: Dictionary = _rows[id]
	if r["kind"] == Kind.OPTION:
		put(id, posmod(_at[id] + dir, r["options"].size()))
	else:
		put(id, _at[id] + dir)


func reset(section: int) -> void:
	for r in SECTIONS[section]["rows"]:
		put(r["id"], r["default"])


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


static func _quiet() -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	return Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--playtest"))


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
