extends Node

## Agent playtest driver. Inert unless the game is launched with a
## `--playtest=<target>` user arg (see tools/play.sh):
##   --playtest=res://playtests/foo.play   run a scenario file, then quit (exit 1 on failure)
##   --playtest=serve                      listen on 127.0.0.1:<port> for commands (tools/playctl)
##   --playtest-timeout=<sec>              real-time watchdog (default 300 for scenarios, off for serve)
##
## Both modes speak the same line-based command language. Every command
## replies with one JSON object. Input is injected as real InputEventKeys, so
## the game sees exactly what a player pressing keys would produce.
##
## Commands:
##   press <key|action> [n]        tap a key n times (default 1)
##   hold <key|action> <sec>       hold a key for game-time seconds
##   down <key|action> / up <...>  press / release without waiting
##   release_all                   release every held key
##   face <group> [tol_deg]        steer (with turn keys) until the nose points at the
##                                 nearest node in group, e.g. `face planets 5`
##   wait <sec>                    advance game time
##   frames <n>                    advance n process frames
##   wait_until <expr> [timeout]   wait until expression is truthy (default 10s)
##   assert <expr> [message]       record a failure if expression is falsy
##   eval <expr>                   evaluate an expression and return its value
##   state                         full JSON snapshot of the game
##   screen                        text currently visible on UI layers
##   screenshot <name>             save <out>/<name>.png (skipped under --headless)
##   burst <name> <n> <interval>   n screenshots <interval> game-seconds apart (<name>_00.png ...)
##   seek <Kind> [hops]            warp around deep space until something of that kind is streaming
##                                 nearby, and park there. The void is sparse by design, so a
##                                 scenario can't assume a given spot holds a container or a wreck.
##   stage_harvest [dist] [trophy|plain] [kind:<Kind>]
##                                 put the flying ship <dist>px (default 40; harvest radius 60) behind the nearest scrap,
##                                 `plain` forces an ordinary 3-hit node, `kind:Container` picks that sort only; debris (cuttable junk) only with `kind:Debris`.
##                                 nose on it, velocity matched — ready to hold `action`.
##                                 `trophy` forces the node to be a trophy. Sets pt.staged
##                                 (its HarvestTiming is pt.staged.timing once a harvest starts).
##   land <planet> [descent] [sec] throttle real `thrust` presses to fall onto the planet at
##                                 about <descent> px/s (default 15) until PlanetLandedState.
##                                 Start nose-up above a pad (pt.hover_over_site).
##   reload                        reload the game from the save and wait for it to finish
##   timescale <n>                 set Engine.time_scale
##   log <text>                    echo text into the transcript
##   quit                          end the session
##
## Expressions are Godot `Expression`s with these names bound:
##   ship, main, gs (GameState), bus (EventBus),
##   pt (this node: pt.state_name(), pt.blocks() (every ScrapBlock), pt.spawn_block(value, offset), pt.popup_stores(), pt.last_drops, pt.visible_ui(),
##       pt.screen_text(), pt.controls_ui(), pt.nearest(group), pt.node(group), pt.planet(name),
##       pt.park_near_planet(name, dist, [angle_deg]), pt.redock(),
##       pt.survey(planet) (surface its dormant seams), pt.ore(planet), pt.hover_over_ore(planet, height, [tilt_deg], [descent]), pt.altitude(planet), pt.rel_speed(planet), pt.seam(),
##       pt.stage_freight([gap]) (test Freight on the nose, ready to clamp), pt.spawn_freight(pos, [rot], [vel]),
##       pt.freight() (every piece), pt.test_freight() (every piece that is not a Section, Component, Veld Gate chunk or the seed drawer), pt.freight_near(pos, [radius]),
##       pt.chart_marks() (the ship's own marks on the Chart), pt.section(id) (a Section's Freight), pt.mount(id),
##       pt.aftermath_state(gs) (state JSON story.aftermath),
##       pt.callow_pod() (the CALLOW's stores pod over Veld), pt.seed_drawer() (its drawer, in it or out),
##       pt.seed_drawers() (how many there are), pt.seed_bumps() (the hard knocks it has taken, in the bay or out), pt.park_at_drawer([dist]) (still, nose on the drawer's Lug),
##       pt.stone_3() (the Veld Gate's stone MOSS trades for the seeds, off his berth or wherever it is), pt.park_at_stone_3([dist]),
##       pt.buried_artifact() (in Rook or out), pt.grant_gear(id) (store gear, free), pt.stage_id(name) (a Progress.Stage by name),
##       pt.whereabouts(), pt.refusal() (why it can't be saved here, or ""), pt.pilot(n) (that save's card, or {}), pt.save_hash(n), pt.drop_into_orbit(name, [radii]),
##       pt.carrier() (MOSS's carrier, MossCarrier: `present`, berth()),
##       pt.dock_at_carrier() (park it now, warp onto its berth and dock: MOSS's page opens),
##       pt.trader() (MOSS's page, TraderPage: `mode` 0 TALK / 1 STOCK / 2 LEAVING, talk()
##       (TalkLog: busy(), skip(), replies(), transcript(), last_said(callsign)), stock()
##       (StockList: labels(), row(i), selected(), detail())), pt.grant_good(id) (a station good, free),
##       pt.garden() (the plants in SRV-7's globe, Garden: StationGoods id -> "none", "sprout",
##       "grown" or "full", and "trellis" -> whether the trellis shows),
##       pt.station_goods() (SRV-7's observatory globe and string lights: {globe, lights},
##       each whether it shows on the station now),
##       pt.stage_at_mount(id, [offset], [turn_deg]) (the ship carrying the Section, placed at its Mount),
##       pt.stage_at_intake(value, [gap], [under]) (the ship carrying a new ScrapBlock, placed by SRV-7's intake, or its
##       underside bay with `under`), pt.intake(), pt.underside_intake(),
##       pt.stage_load_at_hole([gap], [hole_id]) (the ship's carried Veld Gate chunk `gap` px out from its own
##       hole, or chunk `hole_id`'s hole),
##       pt.caption(text) (on-screen caption for recorded videos),
##       pt.crew(callsign) (a prologue CrewShip), pt.crew_ships(), pt.tail_crew(callsign, [dist]) (warp
##       behind a crew ship, nose on it; true, so `wait_until` can follow with it),
##       pt.snapshot_bodies() (every planet, moon, station, port, Gate, resource node and encounter
##       contact's position), pt.bodies_moved_since(snap) ({count, kinds, moved, missing, sample}),
##       pt.engine_errors() (every engine or script ERROR since the driver started, as text: a
##       scenario can assert it is empty, so an error fails the run instead of only printing))
## and this node as `self`, so get_tree() etc. also work.
## e.g. `assert ship.drive.fuel < ship.drive.max_fuel "boosting burns fuel"`

const DEFAULT_PORT := 7777
## Per-run save file. Godot's user dir is keyed by project name, so parallel runs
## (and other worktrees of this project) would otherwise share one save and clobber
## each other's state mid-scenario.
const SAVE_DIR := "user://playtest"


var active := false
var out_dir := ""
var failures: Array[String] = []
var staged: ScrapNode = null  # last node picked by stage_harvest, for expressions: pt.staged
var last_drops: Array[String] = []  # gem ids from the most recent harvest hit: pt.last_drops
var notes: Dictionary = {}  # scratch values a scenario wants to compare later: pt.remember/pt.recall

var _held: Dictionary = {}  # keycode -> true
var _controls_file := ""
var _settings_file := ""
var _caption: Label = null
var _action_message := ""
var _credits_shown := 0
var _server: TCPServer
var _log_file: FileAccess
var _errors := _ErrorLog.new()
var _error_log_on := false

## Records every ERROR the engine or a script reports (warnings aside). Loggers are called
## from any thread, so the list is behind a mutex.
class _ErrorLog extends Logger:
	var _lines: Array[String] = []
	var _lock := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		var text := rationale if rationale != "" else code
		_lock.lock()
		_lines.append("%s (%s:%d %s)" % [text, file, line, function])
		_lock.unlock()

	func lines() -> Array[String]:
		_lock.lock()
		var copy := _lines.duplicate()
		_lock.unlock()
		return copy

func _ready() -> void:
	var target := _arg_value("--playtest")
	if target == "":
		if _under_tests():
			_use_own_saves("tests")
		return
	active = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.add_logger(_errors)
	_error_log_on = true
	out_dir = _arg_value("--playtest-out")
	if out_dir == "":
		out_dir = ProjectSettings.globalize_path("res://.playtest")
	DirAccess.make_dir_recursive_absolute(out_dir)
	_log_file = FileAccess.open(out_dir.path_join("transcript.jsonl"), FileAccess.WRITE)
	# Never touch the player's real save, and never share one with a parallel run.
	_use_own_saves("save")
	# Nor the player's rebinds: scenarios press default keys.
	_controls_file = "%s/controls_%d.cfg" % [SAVE_DIR, OS.get_process_id()]
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_controls_file))
	Controls.use_save_path(_controls_file)
	# Nor the player's settings
	_settings_file = "%s/settings_%d.cfg" % [SAVE_DIR, OS.get_process_id()]
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_settings_file))
	Settings.use_path(_settings_file)
	EventBus.action_message_changed.connect(func(msg: String): _action_message = msg)
	EventBus.harvest_hit.connect(func(_s, grade: HarvestTiming.Grade, gems: Array[String], final: bool):
		last_drops = gems
		_emit({"event": "harvest_hit", "grade": HarvestTiming.Grade.keys()[grade], "gems": gems, "final": final}))
	EventBus.credits_gained.connect(func(amount: int, _at: Vector2): _credits_shown += amount)
	EventBus.scrap_delivered.connect(func(st: int): _emit({"event": "scrap_delivered", "stores": st}))

	var pace_fps := float(_arg_value("--playtest-fps", "0"))
	if pace_fps > 0.0:
		_frame_usec = int(1_000_000.0 / pace_fps)

	# Watchdog: a stuck scenario must never hang the caller.
	var timeout := float(_arg_value("--playtest-timeout", "0" if target == "serve" else "300"))
	if timeout > 0:
		get_tree().create_timer(timeout, true, false, true).timeout.connect(func():
			failures.append("watchdog: exceeded %ss" % timeout)
			_finish())

	if target == "serve":
		_serve.call_deferred(int(_arg_value("--playtest-port", str(DEFAULT_PORT))))
	else:
		_run_file.call_deferred(target)

## Frame pacing for recordings: Movie Maker renders as fast as it can, but docking
## animations, cooldowns, blinks and the deep-space encounter rings run on the wall clock
## (orbits don't: they move only when the day turns), so a recording would drift from how
## the game actually plays. With --playtest-fps=<n> each frame is held back to real time.
var _pace_usec := 0
var _frame_usec := 0

func _process(_delta: float) -> void:
	if _frame_usec <= 0:
		return
	var elapsed := Time.get_ticks_usec() - _pace_usec
	if _pace_usec > 0 and elapsed < _frame_usec:
		OS.delay_usec(_frame_usec - elapsed)
	_pace_usec = Time.get_ticks_usec()

## From here on this run's pilots are `user://playtest/<kind>_<pid>.cfg` and its neighbours
## (Pilots.save_file), all empty: never the player's, and never shared with a parallel run.
func _use_own_saves(kind: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVE_DIR))
	Pilots.save_file = "%s/%s_%d.cfg" % [SAVE_DIR, kind, OS.get_process_id()]
	_erase_pilots()

## Whether this is the unit test suite (gdUnit's runner). The driver stays inert for it, but
## code under test saves with no path given, and that has to land in a file of the run's own.
func _under_tests() -> bool:
	for arg in OS.get_cmdline_args():
		if arg.begins_with("res://addons/gdUnit4/"):
			return true
	return false

# --- Runners -----------------------------------------------------------------

func _run_file(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.READ)
	if not f:
		_emit({"ok": false, "error": "cannot open scenario %s" % path})
		get_tree().quit(2)
		return
	await _wait_for_main()
	var line_no := 0
	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		line_no += 1
		if line == "" or line.begins_with("#"):
			continue
		var reply: Dictionary = await execute(line)
		reply["line"] = line_no
		_emit(reply)
		if reply.get("quit", false):
			break
		if not reply.get("ok", false) and not line.begins_with("assert"):
			failures.append("line %d: %s -> %s" % [line_no, line, reply.get("error", "")])
			break
	_finish()

func _serve(port: int) -> void:
	await _wait_for_main()
	_server = TCPServer.new()
	var err := _server.listen(port, "127.0.0.1")
	if err != OK:
		push_error("Playtest: cannot listen on port %d" % port)
		get_tree().quit(2)
		return
	print("PLAYTEST READY port=%d" % port)
	while true:
		if not _server.is_connection_available():
			await get_tree().process_frame
			continue
		var peer := _server.take_connection()
		var line := await _read_line(peer)
		var reply: Dictionary = await execute(line)
		_emit(reply)
		peer.put_data((JSON.stringify(reply) + "\n").to_utf8_buffer())
		peer.disconnect_from_host()
		if reply.get("quit", false):
			break
	_finish()

func _read_line(peer: StreamPeerTCP) -> String:
	var buf := PackedByteArray()
	var deadline := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline:
		peer.poll()
		var n := peer.get_available_bytes()
		if n > 0:
			buf.append_array(peer.get_data(n)[1])
			if buf.has(10):
				break
		elif peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			break
		await get_tree().process_frame
	return buf.get_string_from_utf8().strip_edges()

## Clears this run's own pilots. The player's are never touched, whoever asks.
func _erase_pilots() -> void:
	if Pilots.save_file == Pilots.SAVE_FILE:
		return
	for pilot in range(1, Pilots.COUNT + 1):
		Pilots.erase(pilot)

func _finish() -> void:
	_release_all()
	_erase_pilots()
	if _controls_file != "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_controls_file))
	if _settings_file != "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_settings_file))
	var summary := {"done": true, "ok": failures.is_empty(), "failures": failures, "out_dir": out_dir}
	_emit(summary)
	print("PLAYTEST %s" % ("PASSED" if failures.is_empty() else "FAILED"))
	_stop_error_log()
	get_tree().quit(0 if failures.is_empty() else 1)

func _wait_for_main() -> void:
	while get_tree().get_first_node_in_group("main") == null:
		await get_tree().process_frame
	await get_tree().process_frame

# --- Command dispatch --------------------------------------------------------

func execute(line: String) -> Dictionary:
	var sp := line.find(" ")
	var cmd := line if sp == -1 else line.substr(0, sp)
	var rest := "" if sp == -1 else line.substr(sp + 1).strip_edges()
	var args := rest.split(" ", false)
	var reply := {"cmd": line, "ok": true}
	match cmd:
		"press":
			var n := int(args[1]) if args.size() > 1 else 1
			for i in n:
				if not _key(args[0], true, reply):
					return reply
				await _frames(2)
				_key(args[0], false, reply)
				await _frames(2)
		"hold":
			if not _key(args[0], true, reply):
				return reply
			await _game_seconds(float(args[1]))
			_key(args[0], false, reply)
			await _frames(1)
		"down", "up":
			_key(args[0], cmd == "down", reply)
			await _frames(1)
		"release_all":
			_release_all()
			await _frames(1)
		"wait":
			await _game_seconds(float(args[0]))
		"face":
			await _face(args[0], float(args[1]) if args.size() > 1 else 5.0, reply)
		"frames":
			await _frames(int(args[0]))
		"wait_until":
			var parsed := _split_trailing_number(rest, 10.0)
			var start := Time.get_ticks_msec()
			var met := false
			while (Time.get_ticks_msec() - start) / 1000.0 < parsed[1] / maxf(Engine.time_scale, 0.01):
				if _truthy(_eval(parsed[0], reply)):
					met = true
					break
				await get_tree().process_frame
			reply["waited"] = (Time.get_ticks_msec() - start) / 1000.0
			if not met:
				reply["ok"] = false
				reply["error"] = reply.get("error", "timeout: %s" % parsed[0])
		"assert":
			var parts := _split_assert(rest)
			var value = _eval(parts[0], reply)
			if not _truthy(value) or reply.has("error"):
				reply["ok"] = false
				var msg := "assert failed: %s (%s) got %s" % [parts[0], parts[1], var_to_str(value)]
				reply["error"] = reply.get("error", msg)
				failures.append(msg)
		"eval":
			reply["value"] = _jsonable(_eval(rest, reply))
			reply["ok"] = not reply.has("error")
		"state":
			reply["state"] = snapshot()
		"screen":
			reply["screen"] = screen_text()
		"screenshot":
			if DisplayServer.get_name() == "headless":
				reply["skipped"] = "headless: no rendered image"
				return reply
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			if img == null or img.is_empty():
				reply["ok"] = false
				reply["error"] = "no rendered image (running --headless?)"
			else:
				var p := out_dir.path_join((args[0] if args.size() > 0 else "shot") + ".png")
				img.save_png(p)
				reply["path"] = p
		"burst":
			if DisplayServer.get_name() == "headless":
				reply["skipped"] = "headless: no rendered image"
				return reply
			var paths := []
			for i in int(args[1]):
				await RenderingServer.frame_post_draw
				var p := out_dir.path_join("%s_%02d.png" % [args[0], i])
				get_viewport().get_texture().get_image().save_png(p)
				paths.append(p)
				await _game_seconds(float(args[2]))
			reply["paths"] = paths
		"seek":
			await _seek_kind(args[0] if args.size() > 0 else "Scrap",
				int(args[1]) if args.size() > 1 and args[1].is_valid_int() else 60, reply)
		"stage_harvest":
			var want_kind := ""
			for arg in args:
				if arg.begins_with("kind:"):
					want_kind = arg.substr(5)
			await _stage_harvest(float(args[0]) if args.size() > 0 and args[0].is_valid_float() else 40.0,
				args.has("trophy"), args.has("plain"), want_kind, reply)
		"land":
			await _land(args[0], float(args[1]) if args.size() > 1 else 15.0, float(args[2]) if args.size() > 2 else 15.0, reply)
		"reload":
			await _reload(reply)
		"timescale":
			Engine.time_scale = float(args[0])
		"log":
			reply["message"] = rest
		"quit":
			reply["quit"] = true
		_:
			reply["ok"] = false
			reply["error"] = "unknown command '%s'" % cmd
	return reply

# --- Input -------------------------------------------------------------------

func _key(name: String, pressed: bool, reply: Dictionary) -> bool:
	var keycode := _resolve_key(name)
	if keycode == KEY_NONE:
		reply["ok"] = false
		reply["error"] = "unknown key or action '%s'" % name
		return false
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = pressed
	Input.parse_input_event(ev)
	if pressed:
		_held[keycode] = true
	else:
		_held.erase(keycode)
	return true

func _resolve_key(name: String) -> Key:
	if InputMap.has_action(name):
		for ev in InputMap.action_get_events(name):
			if ev is InputEventKey:
				return ev.physical_keycode if ev.physical_keycode != KEY_NONE else ev.keycode
	var aliases := {"enter": "Enter", "esc": "Escape", "escape": "Escape", "space": "Space",
		"up": "Up", "down": "Down", "left": "Left", "right": "Right", "shift": "Shift", "tab": "Tab"}
	return OS.find_keycode_from_string(aliases.get(name.to_lower(), name))

## Unhooks the error log before the engine shuts down: a Logger still registered while the
## engine tears down script instances hangs the exit.
func _stop_error_log() -> void:
	if _error_log_on:
		OS.remove_logger(_errors)
		_error_log_on = false

func _exit_tree() -> void:
	_stop_error_log()
	if not active:
		_erase_pilots()  # the test suite's, which has no _finish

## Godot releases every pressed key when the window loses focus, which would silently
## end a `down`/`hold` mid-scenario. Re-press whatever we still hold, before game code runs.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		_stop_error_log()
	if active and what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_emit({"event": "focus_out", "held": _held.size()})
		_repress_held.call_deferred()

func _repress_held() -> void:
	for keycode in _held.keys():
		var ev := InputEventKey.new()
		ev.keycode = keycode
		ev.physical_keycode = keycode
		ev.pressed = true
		Input.parse_input_event(ev)
	Input.flush_buffered_events()

func _release_all() -> void:
	for keycode in _held.keys():
		var ev := InputEventKey.new()
		ev.keycode = keycode
		ev.physical_keycode = keycode
		ev.pressed = false
		Input.parse_input_event(ev)
	_held.clear()

func _face(group: String, tolerance: float, reply: Dictionary) -> void:
	var deadline := Time.get_ticks_msec() + 10000
	var held := ""
	while Time.get_ticks_msec() < deadline:
		var target = nearest(group)
		if target == null:
			reply["ok"] = false
			reply["error"] = "nothing visible in group '%s'" % group
			break
		var bearing: float = target["bearing_deg"]
		reply["bearing_deg"] = bearing
		var want := "" if absf(bearing) <= tolerance else ("turn_right" if bearing > 0 else "turn_left")
		if want != held:
			if held != "":
				_key(held, false, reply)
			if want != "":
				_key(want, true, reply)
			held = want
		if want == "":
			break
		await get_tree().physics_frame
	if held != "":
		_key(held, false, reply)
		reply["ok"] = false
		reply["error"] = "face timed out at bearing %s" % reply.get("bearing_deg")
	await _frames(1)

## Autopilot for a vertical descent: hold `thrust` whenever the ship falls faster than
## `descent` px/s relative to the planet, release it otherwise.
func _land(planet_name: String, descent: float, timeout: float, reply: Dictionary) -> void:
	var p := planet(planet_name)
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if not p or not ship:
		reply["ok"] = false
		reply["error"] = "land: no planet '%s' or no ship" % planet_name
		return
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	var thrusting := false
	var fastest := 0.0
	while Time.get_ticks_msec() < deadline and state_name() == "FlyingState":
		var up := p.global_position.direction_to(ship.global_position)
		var falling := -(ship.linear_velocity - p.linear_velocity).dot(up)
		fastest = maxf(fastest, falling)
		var want := falling > descent
		if want != thrusting:
			_key("thrust", want, reply)
			thrusting = want
		await get_tree().physics_frame
	if thrusting:
		_key("thrust", false, reply)
	await _frames(2)
	reply["state"] = state_name()
	reply["max_descent"] = snappedf(fastest, 0.1)
	if state_name() != "PlanetLandedState":
		reply["ok"] = false
		reply["error"] = "land: ended in %s" % state_name()

## Skip the flight: park the ship just behind the nearest live scrap node, nose on it,
## Nodes of `kind` that the encounter field put there. A planet's own ring doesn't count:
## seeking is about finding a populated stretch of the void, and the station's ring would
## satisfy every search from the dock.
func _deep_count(kind: String) -> int:
	var total := 0
	for node in get_tree().get_nodes_in_group("resource_nodes"):
		if node is ScrapNode and (node as ScrapNode).kind == kind and (node as OrbitalNode).spawner_key != "":
			total += 1
	return total

## Hunt deep space for a node of `kind`, parking the ship where one is found. Hops follow
## a fixed sequence, so a scenario that finds one finds the same one every run.
## Planets sweep encounters out of their gravity fields as they orbit, so a stretch of
## void with one nearby quietly gains and loses nodes. Seek keeps well clear of that.
const SEEK_PLANET_CLEARANCE := 60000.0

func _seek_kind(kind: String, hops: int, reply: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	for i in hops:
		# Out past the sun's exclusion, inside Veld's orbit. Always hop first: starting
		# docked, the station's ring is right there.
		warp_to(Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(60000.0, 250000.0))
		for _f in 24:
			await get_tree().process_frame
		var planet: Variant = nearest("planets")
		if planet != null and float(planet["distance"]) < SEEK_PLANET_CLEARANCE:
			continue
		if _deep_count(kind) > 0:
			var found := nearest_kind(kind)
			if found:
				# Park on it rather than wherever the hop landed. Left at arm's length the
				# ring can carry it out of the loaded cells before the scenario gets to it.
				warp_to(found.global_position + Vector2(120, 0))
				# Long enough for the field to reconcile (it checks every 0.25s) and
				# release whatever the move dropped out of the window, so the caller
				# isn't handed a node that is about to go back to the pool - and for every
				# node marked far before the warp to have looked again and shown
				# (OrbitalNode.DISTANT_UPDATE_INTERVAL).
				for _s in OrbitalNode.DISTANT_UPDATE_INTERVAL + 2:
					await get_tree().physics_frame
				if not is_instance_valid(found) or _deep_count(kind) == 0:
					continue
				reply["at"] = [found.global_position.x, found.global_position.y]
			reply["hops"] = i + 1
			reply["found"] = kind
			return
	reply["ok"] = false
	reply["error"] = "seek: no %s found in %d hops" % [kind, hops]

## velocity matched, so the next `hold action` starts a harvest.
func _stage_harvest(dist: float, trophy: bool, plain: bool, want_kind: String, reply: Dictionary) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	var scrap: ScrapNode = null
	var best := INF
	for n in get_tree().get_nodes_in_group("resource_nodes"):
		# Live: out in the world, not parked in the pool (a far node is hidden, so not `visible`)
		if n is ScrapNode and n.get_parent() != ResourceNodePool and not n._is_depleted and n.amount > 0:
			if want_kind != "" and (n as ScrapNode).kind != want_kind:
				continue
			# Debris is cuttable junk now: only staged when asked for (kind:Debris)
			if want_kind == "" and n is DebrisNode:
				continue
			var d := ship.global_position.distance_squared_to(n.global_position)
			if d < best:
				best = d
				scrap = n
	if not ship or not scrap:
		reply["ok"] = false
		reply["error"] = "stage_harvest: no ship or no live %s node" % (want_kind if want_kind != "" else "scrap")
		return
	# As if Dalla had already explained cutting
	get_tree().root.get_node("RobotRadio").mark_seen(ScrapNode.CUT_EXPLAINED)
	# Found, as if a Sweep had already reached it
	if not scrap.revealed:
		scrap.reveal(false)
	if trophy and not scrap.is_trophy:
		scrap.is_trophy = true
	# A trophy roll would otherwise make the hit count vary run to run
	if plain and scrap.is_trophy:
		scrap.is_trophy = false
		scrap.hits_left = ScrapNode.NORMAL_HITS
		scrap.health_component.reset()
	if ship.state_machine.get_current_state_name() != "FlyingState":
		ship.state_machine.change_state("FlyingState")
	# A node out of range only looks for the ship every 60 frames; mark it in range so its
	# collision is live at once, then hold the pose until the cone's area_entered fires.
	scrap._cached_in_range = true
	for i in 120:
		if i > 3 and scrap._state_machine.get_current_state_name() == "ScrapInRangeState":
			break
		var vel := scrap.get_orbital_velocity()  # a derelict's drift; zero for ring scrap
		var approach := vel.normalized() if vel.length() > 1.0 else Vector2.RIGHT
		var pos := scrap.global_position - approach * dist
		var xform := Transform2D(approach.angle(), pos)
		PhysicsServer2D.body_set_state(ship.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, xform)
		PhysicsServer2D.body_set_state(ship.get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, vel)
		PhysicsServer2D.body_set_state(ship.get_rid(), PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
		await get_tree().physics_frame
	staged = scrap
	if not scrap.harvest_stopped.is_connected(_on_staged_event):
		for sig in ["harvest_started", "harvest_stopped", "resource_depleted"]:
			scrap.connect(sig, _on_staged_event.bind(sig, scrap))
	reply["scrap"] = str(scrap.name)
	reply["trophy"] = scrap.is_trophy
	reply["scrap_state"] = scrap._state_machine.get_current_state_name()
	if reply["scrap_state"] != "ScrapInRangeState":
		reply["ok"] = false
		reply["error"] = "stage_harvest: scrap is %s, expected ScrapInRangeState" % reply["scrap_state"]

func _on_staged_event(sig: String, scrap: ScrapNode) -> void:
	_emit({"event": sig, "t": Time.get_ticks_msec(), "hits_left": scrap.hits_left,
		"action_pressed": Input.is_action_pressed("action"),
		"dist": snappedf(scrap.global_position.distance_to(get_tree().get_first_node_in_group("ship").global_position), 0.1)})

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _game_seconds(sec: float) -> void:
	# Timer ignores pause so a wait never deadlocks on a paused menu.
	await get_tree().create_timer(sec, true, false, false).timeout

# --- Expressions -------------------------------------------------------------

## `Names` reads the station's and the Guide's names as code does (Names.STATION), so a
## playtest never spells them out.
const _EXPR_NAMES := ["ship", "main", "gs", "bus", "pt", "Names"]
const _NAMES := {"STATION": Names.STATION, "GUIDE": Names.GUIDE}

func _eval(src: String, reply: Dictionary) -> Variant:
	var expr := Expression.new()
	if expr.parse(src, PackedStringArray(_EXPR_NAMES)) != OK:
		reply["error"] = "parse error: %s" % expr.get_error_text()
		return null
	var tree := get_tree()
	var value = expr.execute([
		tree.get_first_node_in_group("ship"),
		tree.get_first_node_in_group("main"),
		tree.get_first_node_in_group("game_state"),
		EventBus, self, _NAMES,
	], self, false)
	if expr.has_execute_failed():
		reply["error"] = "eval error: %s" % expr.get_error_text()
		return null
	return value

func _truthy(v: Variant) -> bool:
	match typeof(v):
		TYPE_NIL:
			return false
		TYPE_BOOL, TYPE_INT, TYPE_FLOAT:
			return bool(v)
		TYPE_STRING, TYPE_STRING_NAME:
			return str(v) != ""
		TYPE_OBJECT:
			return is_instance_valid(v)
	return true

## "expr 3.5" -> ["expr", 3.5]; "expr" -> ["expr", default]
func _split_trailing_number(s: String, default: float) -> Array:
	var sp := s.rfind(" ")
	if sp != -1 and s.substr(sp + 1).is_valid_float():
		return [s.substr(0, sp).strip_edges(), float(s.substr(sp + 1))]
	return [s, default]

## `expr "message"` -> [expr, message]
func _split_assert(s: String) -> Array:
	if s.ends_with("\""):
		var q := s.rfind("\"", s.length() - 2)
		if q > 0:
			return [s.substr(0, q).strip_edges(), s.substr(q + 1, s.length() - q - 2)]
	return [s, s]

# --- Observation -------------------------------------------------------------

func snapshot() -> Dictionary:
	var tree := get_tree()
	var main := tree.get_first_node_in_group("main")
	var ship := tree.get_first_node_in_group("ship") as Ship
	var gs := tree.get_first_node_in_group("game_state") as GameState
	var s := {
		"time_ms": Time.get_ticks_msec(),
		"paused": tree.paused,
		"main_state": main.MainGameState.keys()[main.current_game_state] if main else null,
		"ui_open": visible_ui(),
		"action_message": _action_message,
		"stores": gs.stores if gs else null,
		"cell": {"left": snappedf(gs.cell.left, 0.1), "reserve": snappedf(gs.cell.reserve, 0.1),
				"level": gs.cell.level(), "ceiling": snappedf(gs.cell.aux_ceiling(), 0.001),
				"depleted": gs.cell.is_depleted()} if gs else null,
		"day": Calendar.day,
		"scrap_blocks": blocks().size(),
		"void": {
			"inside": VoidZone.is_inside(),
			"depth": snappedf(VoidZone.depth, 0.001),
			"shroud": snappedf(VoidZone.shroud, 0.001),
			"distance_left": snappedf(VoidZone.distance_left(), 1.0) if VoidZone.is_inside() else -1.0,
		},
	}
	if gs:
		var d := big_derelict()
		var inside := interior()
		s["story"] = {
			"stage": Progress.Stage.keys()[gs.progress.stage()],
			"storm_hit": gs.progress.flagged(Progress.STORM_HIT),
			"guide_awake": RobotRadio.guide_awake,
			"crew_off": RobotRadio.crew_off,
			"crew_signal": snappedf(RobotRadio.crew_signal, 0.001),
			"crew_ships": crew_ships().size(),
			"derelict": {
				"heard": d.heard, "boarded": d.is_boarded(),
				"computer_read": d.is_computer_read(),
				"pinned": d._minimap_target != null and d._minimap_target.is_minimap_visible(),
			} if d else null,
			"interior_depth": snappedf(inside.depth(), 0.001) if inside else -1.0,
			"aftermath": aftermath_state(gs),
		}
	if ship:
		s["ship"] = {
			"state": state_name(),
			"position": _jsonable(ship.global_position),
			"velocity": _jsonable(ship.linear_velocity),
			"speed": snappedf(ship.linear_velocity.length(), 0.1),
			"rotation_deg": snappedf(rad_to_deg(ship.global_rotation), 0.1),
			"fuel": snappedf(ship.drive.fuel, 0.1),
			"max_fuel": ship.drive.max_fuel,
			"carrying": ship.freight.label if ship.is_carrying() else "",
			"sonar": ship.sonar != null and ship.sonar.charging,
		}
		s["nearest"] = {
			"planet": nearest("planets"),
			"space_port": nearest("space_ports"),
			"space_station": nearest("space_stations"),
			"resource": nearest("resource_nodes"),
		}
		var target := NavSystem.get_target()
		if target:
			var sol := TrackingSolution.solve(ship.global_position, ship.linear_velocity, target.get_position(), target.get_velocity())
			s["tracking"] = {
				"label": target.get_label(),
				"distance": snappedf(sol.distance, 0.1),
				"closing_speed": snappedf(sol.closing_speed, 0.1),
				"drift_speed": snappedf(sol.drift_speed, 0.1),
				"eta": null if is_inf(sol.eta) else snappedf(sol.eta, 0.1),
			}
	return s

## First node in a group, e.g. pt.node("pause_menu").visible
## The storm's aftermath as the state JSON shows it (StormAftermath): SRV-7's ledger and
## Mounts, the shower passing, the empty roll call.
func aftermath_state(gs: GameState) -> Dictionary:
	var mounts := {}
	for node in get_tree().get_nodes_in_group("mounts"):
		var m := node as Mount
		if m:
			mounts[m.section] = {"seated": m.seated, "piece_out": m._find_section() != null}
	var nudge := get_tree().get_first_node_in_group("nudges")
	var shower := get_tree().get_first_node_in_group(MeteorShower.GROUP) as MeteorShower
	var aftermath := StormAftermath.find(get_tree())
	return {
		"runs": aftermath.runs if aftermath else 0,
		"seated_sections": gs.progress.list(Progress.SEATED_SECTIONS),
		"found_sections": gs.progress.list(Progress.FOUND_SECTIONS),
		"core_started": gs.progress.flagged(Progress.CORE_STARTED),
		"empty_roll_call": gs.progress.flagged(Progress.EMPTY_ROLL_CALL),
		"mounts": mounts,
		"wing_off_true": snappedf(nudge.off_true(), 0.001) if nudge and nudge.has_method("off_true") else null,
		"core_lit": pt_core_started(),
		"station_powered": get_tree().get_first_node_in_group("station_power").powered if get_tree().get_first_node_in_group("station_power") else null,
		"meteors": shower.meteors.size() if shower else 0,
		"shower_age": snappedf(shower.age, 0.1) if shower else -1.0,
		"goal": Objectives.current(gs.progress, gs.stores, {}).get("text", ""),
	}

func pt_core_started() -> Variant:
	var core := get_tree().get_first_node_in_group("core_housing") as CoreHousing
	return core.started if core else null

func node(group: String) -> Node:
	return get_tree().get_first_node_in_group(group)

## Every ScrapBlock in the world, loose or clamped.
func blocks() -> Array[ScrapBlock]:
	var out: Array[ScrapBlock] = []
	for node in get_tree().get_nodes_in_group("freight"):
		if node is ScrapBlock and not node.is_queued_for_deletion():
			out.append(node)
	return out

## A ScrapBlock worth `value` Stores, `offset` px from the ship, moving with it.
func spawn_block(value: int, offset: Vector2, trophy := false) -> ScrapBlock:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	return ScrapBlock.spawn_block(ship.get_parent(), value, trophy, 0, ship.global_position + offset,
		ship.global_rotation, ship.linear_velocity)

## The live ship explosion, or null.
func explosion() -> ShipExplosion:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	for child in ship.get_parent().get_children():
		if child is ShipExplosion:
			return child
	return null

## Teleport the ship to `pos`, at rest.
## Harvestable nodes of a given ScrapNode.kind ("Scrap", "Container", "Derelict").
func count_kind(kind: String) -> int:
	var total := 0
	for node in get_tree().get_nodes_in_group("resource_nodes"):
		if node is ScrapNode and (node as ScrapNode).kind == kind:
			total += 1
	return total

## How many uncut ring pieces (scrap or debris) lie within `radius` of `pos`, `skip` aside.
func pieces_near(pos: Vector2, radius: float, skip: Node = null) -> int:
	var total := 0
	for node in get_tree().get_nodes_in_group("resource_nodes"):
		var piece := node as ScrapNode
		if piece == null or piece == skip or piece.harvest_spent():
			continue
		if piece.global_position.distance_to(pos) <= radius:
			total += 1
	return total

## The closest harvestable node of `kind`, for warping to and salvaging.
func nearest_kind(kind: String) -> ScrapNode:
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	if not ship:
		return null
	var best: ScrapNode = null
	var best_d := INF
	for node in get_tree().get_nodes_in_group("resource_nodes"):
		if not (node is ScrapNode) or (node as ScrapNode).kind != kind:
			continue
		var d: float = ship.global_position.distance_squared_to((node as Node2D).global_position)
		if d < best_d:
			best_d = d
			best = node
	return best

## Write the save file now, without having to dock or die for it.
func save_now() -> void:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if gs and ship:
		Save.save(gs, ship)

## Park a value under `key` so a later assert can compare against it. Scenarios have no
## variables of their own, so this is how a run says "the same as before".
func remember(key: String, value: Variant) -> Variant:
	notes[key] = value
	return value

func recall(key: String, fallback: Variant = null) -> Variant:
	return notes.get(key, fallback)

## Engine.time_scale, which an Expression can't reach (`wait` and `hold` count game time).
func time_scale() -> float:
	return Engine.time_scale

## Where every fixed thing in the world is right now, `kind:id -> global_position`: planets,
## moons, stations, ports, Gates, resource nodes (ring and deep space) and the encounter
## field's contacts. Compare a later world with bodies_moved_since.
func snapshot_bodies() -> Dictionary:
	var out := {}
	for p in get_tree().get_nodes_in_group("planets"):
		var parent := (p as Node).get_parent() as Planet
		var moon := parent != null and parent.planet_type != Planet.PlanetType.SUN
		out["%s:%d" % ["moon" if moon else "planet", p.get_instance_id()]] = (p as Node2D).global_position
	for group in ["space_stations", "space_ports", "gates", "resource_nodes"]:
		for n in get_tree().get_nodes_in_group(group):
			if n is Node2D:
				out["%s:%d" % [group, n.get_instance_id()]] = (n as Node2D).global_position
	var field := EncounterField.get_instance(get_tree())
	if field:
		for c in field.contacts_in_range(Vector2.ZERO, INF):
			out["contact:%d" % c.get_instance_id()] = c.position()
	return out

## How a snapshot_bodies() has held up: `count` bodies in it, `kinds` (count per kind),
## `moved` (now more than 0.01 px from where they were), `missing` (gone from the world) and
## a few of the offenders' keys in `sample`.
func bodies_moved_since(snap: Dictionary) -> Dictionary:
	var now := snapshot_bodies()
	var kinds := {}
	var moved := 0
	var missing := 0
	var sample: Array[String] = []
	for key: String in snap:
		var kind := key.get_slice(":", 0)
		kinds[kind] = int(kinds.get(kind, 0)) + 1
		if not now.has(key):
			missing += 1
		elif (now[key] as Vector2).distance_to(snap[key]) > 0.01:
			moved += 1
		else:
			continue
		if sample.size() < 8:
			sample.append(key)
	return {"count": snap.size(), "kinds": kinds, "moved": moved, "missing": missing, "sample": sample}

func warp_to(pos: Vector2) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(ship.rotation, pos))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, Vector2.ZERO)
	ship.global_position = pos

## Where the ship is in a screen's words, and why it can't be saved there ("" when it can).
func whereabouts() -> String:
	return Whereabouts.of(get_tree().get_first_node_in_group("ship") as Ship)

func refusal() -> String:
	return Whereabouts.refusal(get_tree().get_first_node_in_group("ship") as Ship)

## What `pilot`'s save says (Pilots.card), {} for none.
func pilot(number: int) -> Dictionary:
	return Pilots.card(number)

## `pilot`'s save file as it stands, to tell whether something wrote to it.
func save_hash(number: int) -> String:
	return FileAccess.get_md5(Pilots.save_path(number))

## Put `planet_name` in its orbit layer with the ship `radii` out, going round it.
func drop_into_orbit(planet_name: String, radii := 1.5) -> void:
	var p := planet(planet_name)
	PlanetDescent.set_orbits(get_tree(), PackedStringArray([p.save_key()]))
	park_near_planet(planet_name, p.radius * radii, 180.0, true)

## The prologue's crew ship flown by `callsign` (DALLA, FOREMAN, BEX, OLLO), or null.
func crew(callsign: String) -> CrewShip:
	var fleet := CrewFleet.find(get_tree())
	return fleet.ship(callsign) if fleet else null

## Every crew ship out now (CrewFleet.ships).
func crew_ships() -> Array[CrewShip]:
	var fleet := CrewFleet.find(get_tree())
	return fleet.ships() if fleet else ([] as Array[CrewShip])

## Warp the ship `dist` px behind `callsign`'s crew ship (off its tail), at rest, nose on it:
## a pilot keeping station on an escort. True, so a `wait_until` can call it every poll.
func tail_crew(callsign: String, dist := 160.0) -> bool:
	var c := crew(callsign)
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if c == null or ship == null:
		return true
	var at := c.global_position - Vector2.from_angle(c.rotation) * dist
	ship.rotation = (c.global_position - at).angle()
	warp_to(at)
	return true

## A planet (or moon) by node name, e.g. pt.planet("Rook").
func planet(planet_name: String) -> Planet:
	for n in get_tree().get_nodes_in_group("planets"):
		if n.name == planet_name:
			return n
	return null

## Park the ship `dist` px from a planet's centre at `angle_deg` (0 = +x), riding along
## with the planet, nose pointing away from it. With `orbit`, the ship also gets the
## circular-orbit velocity for that distance, so it holds station instead of falling -
## needed by anything that has to sit in the gravity well for a while (a planet scan).
func park_near_planet(planet_name: String, dist: float, angle_deg := 180.0, orbit := false) -> void:
	var p := planet(planet_name)
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if not p or not ship:
		return
	var dir := Vector2.from_angle(deg_to_rad(angle_deg))
	var pos := p.global_position + dir * dist
	var velocity := p.linear_velocity
	if orbit:
		velocity += dir.orthogonal() * orbital_speed(p, ship, dist)
	# A descent body far below moves at its parallax: place the ship in its layer's own space
	var descent := p.get_node_or_null("Descent")
	if descent:
		descent.put_ship(ship, dir * dist, velocity - p.linear_velocity, dir.angle())
		PhysicsServer2D.body_set_state(ship.get_rid(), PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
		return
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(dir.angle(), pos))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, velocity)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	ship.global_position = pos
	ship.rotation = dir.angle()

## Put a Body straight into orbit (PlanetDescent: grown, solid, landable), for scenarios about
## what happens there rather than the descent itself. It stays so while the ship is in its field.
func descend(planet_name: String) -> void:
	var p := planet(planet_name)
	var descent := p.get_node_or_null("Descent") if p else null
	if descent:
		descent._set_layer(1)

## A planet's Gate by planet node name, e.g. pt.gate("Veld").
func gate(planet_name: String) -> Gate:
	var p := planet(planet_name)
	if not p:
		return null
	return p.get_node_or_null("Gate") as Gate

## MOSS's carrier off SRV-7's container strip (MossCarrier), in today or not.
func carrier() -> MossCarrier:
	return MossCarrier.find(get_tree())

## The garden in SRV-7's observatory globe as it shows now: each plant's stage by name
## ("none", "sprout", "grown", "full"; Garden.STAGE_NAMES) and "trellis", whether the
## trellis shows. Empty with no garden.
func garden() -> Dictionary:
	var g := Garden.find(get_tree())
	if not g:
		return {}
	var out := {"trellis": g.trellis_shown()}
	for id in StationGoods.PLANTS:
		out[id] = Garden.STAGE_NAMES[g.stage(id)]
	return out

## SRV-7's observatory globe (Observatory) and string lights (StationGoodLook) as they show
## now: {"globe": bool, "lights": bool}, each true when bought and up on the station (the
## lights never on the wreck; the globe there as its smashed rim).
func station_goods() -> Dictionary:
	var globe := Observatory.find(get_tree())
	var look := StationGoodLook.find(get_tree(), StationGoods.LIGHTS)
	return {"globe": globe != null and globe.built, "lights": look != null and look.shown()}

## Dock at MOSS's carrier as a pilot flying in would: the ship put on
## its berth and docked (not instantly, so his menu opens). False with no carrier in.
func dock_at_carrier() -> bool:
	var c := carrier()
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if not c or not ship or not c.present:
		return false
	var berth := c.berth()
	var rot := Dockable.ship_rotation(berth)
	# Clear of the pod's hull, out along the berth, as park_at_gate stands off a Gate's
	ship.rotation = rot
	warp_to(berth.get_dock_position() + Vector2.from_angle(rot) * 30.0)
	return ship.dock_at(berth)

## MOSS's page in the dock's dialogue (TraderPage), up or not.
func trader() -> TraderPage:
	var d := node("spaceport_dialogue") as SpacePortDialogue
	return d.trader_page() if d else null

## A port's page in the dock's dialogue (StationPage), up or not.
func station() -> StationPage:
	var d := node("spaceport_dialogue") as SpacePortDialogue
	return d.station_page() if d else null

## Park the ship on the approach to a Gate's berth: `dist` px off it, lined up on the
## dock and matched to its orbit, which is where a player flying in ends up.
func park_at_gate(planet_name: String, dist := 30.0) -> void:
	var g := gate(planet_name)
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if not g or not ship:
		return
	var rot := g.get_dock_rotation() + PI / -2.0
	var pos := g.get_dock_position() + Vector2.from_angle(rot) * dist
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(rot, pos))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, g.get_dock_velocity())
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	ship.global_position = pos
	ship.rotation = rot

## Speed of a circular orbit `dist` px out: PlanetGravityField pulls with
## mass * G / dist^2, so v = sqrt(pull * dist / ship mass).
static func orbital_speed(p: Planet, ship: Ship, dist: float) -> float:
	var pull := p.mass * p.gravitational_constant / maxf(dist * dist, 1.0)
	return sqrt(pull * dist / ship.mass)

## Hover `height` px above a planet's first ore seam (from its surface), nose tilted
## `tilt_deg` off straight up, falling toward it at `descent` px/s relative to the planet.
func hover_over_ore(planet_name: String, height: float, tilt_deg := 0.0, descent := 0.0) -> void:
	var p := planet(planet_name)
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	var seam := p.get_ore_deposits()[0]
	var up := seam.normal()
	var pos := seam.global_position + up * (PlanetLandedState.LANDED_HEIGHT + ship.aft_overhang + height)
	var rid := ship.get_rid()
	var rot := up.angle() + deg_to_rad(tilt_deg)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(rot, pos))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, p.linear_velocity - up * descent)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	ship.global_position = pos
	ship.rotation = rot

## Reload from the save (as CONTINUE does) and wait for the load to finish, so the next
## command sees the loaded world. Fails when there is no save to load.
func _reload(reply: Dictionary) -> void:
	if not Save.save_exists():
		reply["ok"] = false
		reply["error"] = "reload: no save file yet"
		return
	var main := get_tree().get_first_node_in_group("main")
	await main.load_game()
	await _frames(2)
	reply["state"] = state_name()

## True when a save file exists (scenarios that reload should check this first).
func save_exists() -> bool:
	return Save.save_exists()

## The seam the landed ship is parked on (pt.seam().timing, .hits_left), or null.
func seam() -> OreDeposit:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if not ship or not ship.state_machine:
		return null
	var landed := ship.state_machine.current_state as PlanetLandedState
	return landed.ore if landed else null

## Survey a planet by hand, surfacing its ore seams. Nothing surveys in play now (the
## planetary scan is gone until `ECHO`), so scenarios about the
## dormant seams wake them this way.
func survey(planet_name: String) -> void:
	var p := planet(planet_name)
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	gs.mark_planet_scanned(p.save_key())
	EventBus.planet_scanned.emit(p)

## The first ore seam on a planet.
func ore(planet_name: String) -> OreDeposit:
	return planet(planet_name).get_ore_deposits()[0]

## Height of the ship's centre above a planet's surface.
func altitude(planet_name: String) -> float:
	var p := planet(planet_name)
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	return ship.global_position.distance_to(p.global_position) - p.radius * p.collision_radius_ratio

## Ship speed relative to a planet.
func rel_speed(planet_name: String) -> float:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	return (ship.linear_velocity - planet(planet_name).linear_velocity).length()

## Warp back to the home port and dock (as if the player had flown in).
## Skip Act 1 for a scenario that is not about it: the story past the prologue (POST_STORM),
## SRV-7's core already running - so its port open and the station lit - and the ship docked
## there, instantly, the way new games started before they opened adrift. The Sections
## are out where the post-storm opening leaves them, the wing hanging (GameState.wreck_station),
## whichever stage the new game opened on.
func skip_opening() -> void:
	get_tree().call_group("boot_log", "forget")
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs.progress.in_prologue():
		gs.progress.set_stage(Progress.Stage.POST_STORM)
		gs.wreck_station()
		SpaceStation.refresh_all(get_tree())
		gs.open_ship_log()
	gs.progress.flag(Progress.CORE_STARTED)
	for group in ["pilot_pads", "core_housing", "station_power"]:
		get_tree().call_group(group, "refresh")
	for station in get_tree().get_nodes_in_group("space_stations"):
		for child in station.get_children():
			if child is WakeDrift:
				child.queue_free()
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	# Scenarios past the opening start with a full tank
	ship.drive.fuel = ship.drive.max_fuel
	var port := node("space_ports") as Node2D
	warp_to(port.get_dock_position())
	ship.dock_at(port, true)

func redock() -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	var port := node("space_ports") as Node2D
	warp_to(port.get_dock_position())
	ship.dock_at(port)

## Show `text` as a caption at the top of the screen (for recorded videos); "" hides it.
func caption(text: String) -> void:
	var label := _caption
	if not is_instance_valid(label):
		var layer := CanvasLayer.new()
		layer.layer = 100
		layer.name = "CaptionLayer"
		add_child(layer)
		label = Label.new()
		label.name = "Caption"
		# Top left: the scan panel owns the top right, the minimap the bottom left
		label.set_anchors_preset(Control.PRESET_TOP_LEFT)
		label.offset_left = 16
		label.offset_top = 16
		label.add_theme_font_size_override("font_size", 16)
		label.add_theme_color_override("font_color", Colors.PRIMARY)
		var box := StyleBoxFlat.new()
		box.bg_color = Colors.UI_BACKGROUND
		box.border_color = Colors.UI_BORDER
		box.set_border_width_all(2)
		box.set_content_margin_all(10)
		label.add_theme_stylebox_override("normal", box)
		layer.add_child(label)
		_caption = label
	label.text = text
	label.visible = text != ""

## Abandoned ships in the world.
## Ships the player abandoned. Wrecks the encounter field put in deep space share the
## group but are not the player's, so they don't count here.
func derelict_count() -> int:
	var total := 0
	for node in get_tree().get_nodes_in_group("derelicts"):
		if node is DerelictShip and not (node as DerelictShip).transient:
			total += 1
	return total

## The ship the player abandoned, ignoring any deep-space wreck that happens to be loaded.
## Leave an empty, armed derelict hull `offset` px from the ship, at rest.
func spawn_derelict(offset: Vector2) -> DerelictShip:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	var none: Array[String] = []
	return DerelictShip.spawn(ship.get_parent(), ship.ship_polygon, none, ship.global_position + offset,
		Vector2.ZERO, 0.0, 0.0, ScrapNode.NORMAL_HITS)

func abandoned_ship() -> DerelictShip:
	for node in get_tree().get_nodes_in_group("derelicts"):
		if node is DerelictShip and not (node as DerelictShip).transient:
			return node
	return null

## A test piece of Freight with its Lug `gap` px ahead of the nose, lined up and moving
## with the ship: one press of `action` from clamped.
## Hand every ring node (scrap and debris) within `radius` px of `keep` back to the pool,
## `keep` excepted: a scenario that rams one piece of scrap mustn't clip whatever else
## the ring happened to leave beside it.
func clear_around(keep: Node2D, radius := 500.0) -> int:
	var cleared := 0
	for group in ["resource_nodes", "debris_nodes"]:
		for n in get_tree().get_nodes_in_group(group):
			var o := n as OrbitalNode
			if o and o != keep and o.global_position.distance_to(keep.global_position) <= radius:
				ResourceNodePool.return_instance(o)
				cleared += 1
	return cleared

## The live nodes of `planet_name`'s debris ring (OrbitalRingSpawner).
func ring_nodes(planet_name: String) -> Array:
	var p := planet(planet_name)
	if not p:
		return []
	for child in p.get_children():
		if child is OrbitalRingSpawner:
			return (child as OrbitalRingSpawner).nodes()
	return []

## Where every node of a ring is now, `instance id -> global_position` (see ring_moved).
func ring_snapshot(planet_name: String) -> Dictionary:
	var out := {}
	for n in ring_nodes(planet_name):
		out[n.get_instance_id()] = (n as Node2D).global_position
	return out

## How many of a ring_snapshot's nodes are now more than `px` from where they were.
func ring_moved(planet_name: String, snap: Dictionary, px := 1.0) -> int:
	var moved := 0
	for n in ring_nodes(planet_name):
		var id: int = n.get_instance_id()
		if snap.has(id) and (n as Node2D).global_position.distance_to(snap[id]) > px:
			moved += 1
	return moved

## The ring node nearest the point `dist` px from the planet's centre at `angle_deg`.
func ring_node_at(planet_name: String, dist: float, angle_deg: float) -> OrbitalNode:
	var p := planet(planet_name)
	if not p:
		return null
	var at := p.global_position + Vector2.from_angle(deg_to_rad(angle_deg)) * dist
	var best: OrbitalNode = null
	for n in ring_nodes(planet_name):
		if best == null or (n as Node2D).global_position.distance_to(at) < best.global_position.distance_to(at):
			best = n
	return best

## The middle of a ring piece's collision outline (its origin can sit off the shape).
func piece_centre(node: OrbitalNode) -> Vector2:
	if not node:
		return Vector2.ZERO
	var sum := Vector2.ZERO
	var count := 0
	for pair in node._body_shapes:
		var xform := node.global_transform * (pair[1] as Transform2D)
		for point in (pair[0] as CollisionPolygon2D).polygon:
			sum += xform * point
			count += 1
	return sum / count if count > 0 else node.global_position

## Put the flying ship `dist` px short of `target` (a point), nose on it, closing at
## `speed` px/s, coming from `from_dir` (a unit vector from the target back to the ship).
func stage_ram(target: Vector2, dist: float, speed: float, from_dir := Vector2.LEFT) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if not ship:
		return
	var dir := -from_dir.normalized()
	var start := target - dir * dist
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(dir.angle(), start))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, dir * speed)
	ship.global_transform = Transform2D(dir.angle(), start)
	ship.linear_velocity = dir * speed

func stage_freight(gap := 6.0) -> Freight:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	return Freight.spawn_ahead_of(ship, gap)

## Every piece of Freight in the world: loose, clamped, or aboard a derelict.
func freight() -> Array:
	return get_tree().get_nodes_in_group("freight").filter(func(n): return not n.is_queued_for_deletion())

## How many loose copies of Veld Gate chunk `id` are in the world (Freight, not seated):
## a reload must never make a second one.
func chunk_count(id: int) -> int:
	var n := 0
	for node in get_tree().get_nodes_in_group("freight"):
		var block := node as ScrapBlock
		if block and block.chunk == id and not block.is_queued_for_deletion():
			n += 1
	return n

## Every piece that is not a Section of SRV-7, a Component, a chunk of the Veld Gate or the
## CALLOW's seed drawer (a new game already has those out there).
func test_freight() -> Array:
	return freight().filter(func(f): return f.section == "" and f.component == "" \
		and not (f is ScrapBlock and ((f as ScrapBlock).is_chunk() or (f as ScrapBlock).seeds)))

## Section `id`'s Freight, wherever it is (Sections.FUEL_TANK is "fuel_tank"); null once seated.
func section(id: String) -> Freight:
	for f in freight():
		if f.section == id:
			return f
	return null

func mount(id: String) -> Mount:
	return Mount.for_section(get_tree(), id)

## Component `id`'s Freight, wherever it is.
func component(id: String) -> Freight:
	for f in freight():
		if f.component == id:
			return f
	return null

## How many pieces of Component `id` there are in the world (only ever one).
func component_count(id: String) -> int:
	return freight().filter(func(f): return f.component == id).size()

## The crashed hauler on Veld.
func hauler() -> HaulerWreck:
	return HaulerWreck.find(get_tree())

## The big derelict just short of Veld that answers SRV-7's dish (BigDerelict).
func big_derelict() -> BigDerelict:
	return BigDerelict.find(get_tree())

## The same: `pt.derelict()`. (A small drifting DerelictShip is `abandoned_ship()`.)
func derelict() -> BigDerelict:
	return big_derelict()

## Park the ship `dist` px off the big derelict's breach, still, nose pointed into it.
func park_at_derelict(dist := 160.0) -> void:
	var d := big_derelict()
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if not d or not ship:
		return
	var out := d.breach_outward()
	var pos := d.breach_position() + out * dist
	var rot := (-out).angle()
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(rot, pos))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, Vector2.ZERO)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	ship.global_position = pos
	ship.rotation = rot
	ship.linear_velocity = Vector2.ZERO
	ship.angular_velocity = 0.0

## The big derelict as it was before anyone boarded it, and the ship parked off its breach,
## still, nose in, flying: out of it first if aboard; its doors shut, and its boarding, first-sight
## (DerelictApproach) and computer marks taken back (Progress.unmark), so the goal, the minimap ping and the
## hauler's pin go back to before. The dev panel's DERELICT (RESET).
func reset_derelict() -> void:
	var d := big_derelict()
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if d == null or ship == null:
		return
	leave_interior()
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs:
		for key in gs.progress.list(Progress.OPENED_DOORS):
			if key.begins_with(d.key + "/"):
				gs.progress.unmark(Progress.OPENED_DOORS, key)
		for kind in [Progress.OPENED_CRATES, Progress.CRATES_OUT]:
			for key in gs.progress.list(kind):
				if key.begins_with(d.key + "/"):
					gs.progress.unmark(kind, key)
		gs.progress.unmark(Progress.BOARDED_DERELICTS, d.key)
		gs.progress.unmark(Progress.SEEN_DERELICTS, d.key)
		gs.progress.unmark(Progress.ARTIFACT_OUT, d.key)
		gs.progress.unmark(Progress.READ_COMPUTERS, d.computer_key())
	get_tree().call_group("hauler_wrecks", "_restore_heard")
	d.heard = true
	if not ship.is_gone() and ship.state_machine.get_current_state_name() != "FlyingState":
		ship.state_machine.change_state("FlyingState")
	park_at_derelict()

## Put the ship `dist` px from the big derelict's middle, out along `degrees` (0 is off the
## bow), heading straight at it at `speed` px/s.
func fly_at_derelict(degrees: float, dist := 1700.0, speed := 300.0) -> void:
	var d := big_derelict()
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if d == null or ship == null:
		return
	var out := Vector2.RIGHT.rotated(d.global_rotation + deg_to_rad(degrees))
	var pos := d.global_position + out * dist
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D((-out).angle(), pos))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, -out * speed)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	ship.global_position = pos
	ship.linear_velocity = -out * speed

## The ship `clear` px out from SR-7 on the straight line to `to` (round the hull, as a pilot
## goes), nose and velocity (`speed` px/s) straight at it: deep space pulls nothing, so it coasts
## the whole way.
func set_out_for(to: Vector2, speed := 400.0, clear := 1300.0) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	var home := (get_tree().get_first_node_in_group("space_stations") as Node2D).global_position
	var dir := home.direction_to(to)
	var pos := home + dir * clear
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(dir.angle(), pos))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, dir * speed)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	ship.global_position = pos
	ship.linear_velocity = dir * speed

## Hold the ship on its way to `to` at `speed`, whatever it has bumped off since. True, so a
## `wait_until` can call it every poll; with `ship.dev_invulnerable` set, a drifting rock on the
## way can't end the run.
func fly_on(to: Vector2, speed := 400.0) -> bool:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	var v := ship.global_position.direction_to(to) * speed
	PhysicsServer2D.body_set_state(ship.get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, v)
	return true

## The way from SR-7 to the TALLOW today, px: its length, how far the Veld Gate lies off the
## straight line, and how far from the TALLOW's middle the Gate, stone 2's boulder, the CALLOW
## pod and Rook are.
func tallow_route() -> Dictionary:
	var d := big_derelict().global_position
	var home := (get_tree().get_first_node_in_group("space_stations") as Node2D).global_position
	var ring := gate("Veld").global_position
	var rock := get_tree().get_first_node_in_group("gate_rocks") as Node2D
	return {
		"day": Calendar.day, "length": home.distance_to(d),
		"ring_off": ring.distance_to(Geometry2D.get_closest_point_to_segment(ring, home, d)),
		"ring": ring.distance_to(d), "rock": rock.global_position.distance_to(d) if rock else -1.0,
		"pod": callow_pod().global_position.distance_to(d), "rook": planet("Rook").global_position.distance_to(d),
	}

## Whether the first sight of a derelict (DerelictApproach) is playing.
func approaching() -> bool:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	return ship != null and ship.has_node("DerelictApproach")

## How far the ship is off the big derelict's hull, px.
func derelict_gap() -> float:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	return ship.global_position.distance_to(DerelictApproach.nearest_on_hull(big_derelict(), ship.global_position))

## The InteriorHost (boarding derelicts), or null.
func interior_host() -> InteriorHost:
	return get_tree().get_first_node_in_group(InteriorHost.GROUP) as InteriorHost

## Warp to the big derelict's breach and board it at once (InteriorHost.board): the world
## frozen, the ship flying inside. Returns whether it boarded.
func board_derelict() -> bool:
	var host := interior_host()
	var d := big_derelict()
	if host == null or d == null:
		return false
	park_at_derelict(40.0)
	return host.board(d)

## Whether the ship is inside a derelict.
func in_interior() -> bool:
	var host := interior_host()
	return host != null and host.is_inside()

## The interior the ship is in, or null.
func interior() -> Interior:
	var host := interior_host()
	return host.interior if host else null

## The ship's position in the interior's space (Vector2.ZERO when not aboard).
func interior_position() -> Vector2:
	var inside := interior()
	return inside.ship_position() if inside else Vector2.ZERO

## Out of the derelict, as flying the ship into the breach does.
func leave_interior() -> void:
	var host := interior_host()
	if host:
		host.leave()

## Put the ship at `cell` of the interior (centre), at rest, turned to `turn_deg`.
func ship_to(cell: Vector2i, turn_deg := 0.0) -> void:
	var inside := interior()
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if inside == null or ship == null:
		return
	BoardedState.place_ship(ship, inside.global_transform * Transform2D(deg_to_rad(turn_deg), inside.cell_center(cell)))

## The container of the interior the ship is in that was placed with its top-left on `cell`,
## or null.
func hold_crate(cell: Vector2i) -> HoldCrate:
	var inside := interior()
	if inside == null:
		return null
	for c in inside.containers():
		if c.home_cell == cell:
			return c
	return null

## How many credit crates in the interior the ship is in are pinged (`revealed`) or
## `opened`, as {revealed, opened}.
func credit_crates() -> Dictionary:
	var out := {"revealed": 0, "opened": 0}
	var inside := interior()
	for c in inside.containers() if inside else ([] as Array[HoldCrate]):
		if c.kind == HoldCrate.Kind.CREDIT:
			out["revealed"] += 1 if c.revealed else 0
			out["opened"] += 1 if c.opened else 0
	return out

## Whether door `n` of the interior the ship is in is open (slid up and passable).
func door_open(n: int) -> bool:
	var inside := interior()
	return inside != null and inside.is_door_open(n)

## Whether door `n`'s lock has heard a ring (its door opens GrateLock.OPEN_DELAY later).
func lock_heard(n: int) -> bool:
	var inside := interior()
	var l := inside.lock(n) if inside else null
	return l != null and l.is_heard()

## The cell of door `n`'s lock in the interior the ship is in (Vector2i(-1, -1) if none).
func lock_cell(n: int) -> Vector2i:
	var inside := interior()
	if inside == null or n < 1 or n > Interior.LOCKS.length():
		return Vector2i(-1, -1)
	var cells := inside.cells_of(Interior.LOCKS[n - 1])
	return cells[0] if not cells.is_empty() else Vector2i(-1, -1)

## The console's cell in the interior the ship is in (Vector2i(-1, -1) if none).
func console_cell() -> Vector2i:
	var inside := interior()
	var cells := inside.cells_of(Interior.CONSOLE) if inside else ([] as Array[Vector2i])
	return cells[0] if not cells.is_empty() else Vector2i(-1, -1)

## The derelict's computer (DerelictTerminal), open or not.
func derelict_terminal() -> DerelictTerminal:
	return get_tree().get_first_node_in_group("derelict_terminal") as DerelictTerminal

## The goal the ladder gives right now (Objectives.current), as its text: what the goal
## line would say.
func goal() -> String:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs == null:
		return ""
	return Objectives.current(gs.progress, gs.stores,
			Objectives.next_gate(get_tree().get_nodes_in_group("gates")))["text"]

## How many answers (SonarEcho) are on `f` right now, and how many of those are broken.
func answers(f: Freight) -> int:
	return f._visual.get_children().filter(func(c): return c is SonarEcho).size()

func broken_answers(f: Freight) -> int:
	return f._visual.get_children().filter(func(c): return c is SonarEcho and not c.arcs.is_empty()).size()

## Put the ship, carrying Section `id` (clamped first if it isn't), where the Section
## sits `offset` px from its Mount (in the Mount's frame) turned `turn_deg` off its
## heading, moving with the station: the last moment of an approach.
func stage_at_mount(id: String, offset := Vector2.ZERO, turn_deg := 0.0) -> void:
	var m := mount(id)
	_stage_load(section(id), m.global_transform * Transform2D(deg_to_rad(turn_deg), offset), m.get_parent() as RigidBody2D)

## SRV-7's Cradle, where a Component is released.
func cradle() -> Cradle:
	return Cradle.find(get_tree())

## Put the ship, carrying Component `id` (clamped first if it isn't, dug out if it is
## buried), where the piece sits `offset` px from the Cradle's drop point (in the station's
## frame, +x right, away from the hull) Lug outboard, turned `turn_deg`, moving with the
## station.
func stage_at_cradle(id: String, offset := Vector2.ZERO, turn_deg := 0.0) -> void:
	var c := cradle()
	var f := component(id)
	f.buried = false
	f.lodged = false
	f.lodged_in = null
	var drop := c.drop_pose()
	var at := Transform2D(drop.get_rotation() + deg_to_rad(turn_deg), drop.origin + c.global_transform.basis_xform(offset))
	_stage_load(f, at, c.get_parent() as RigidBody2D)

## SRV-7's scrap intake, where a ScrapBlock is let go of for Stores.
func intake() -> ScrapIntake:
	return ScrapIntake.find(get_tree())

## SRV-7's second bay, on the strip's underside, or null.
func underside_intake() -> ScrapIntake:
	for node in get_tree().get_nodes_in_group("scrap_intakes"):
		if (node as ScrapIntake).underside:
			return node
	return null

## A waypoint on the unknown signal, as setting one on the chart's derelict does
## (OddReturn.on_signal pins it).
func pin_signal() -> void:
	var d := big_derelict()
	if d:
		NavSystem.track(NodeTrackingTarget.new(d, "UNKNOWN SIGNAL", 400.0))

## Aboard the TALLOW: the artifact can clamped by its bottom Lug (clamping it first, at rest,
## if it isn't), carried on end down the middle hold's lane above the breach (column 10, its
## lower cell on `row`), the ship below it still inside the hold, nose north. A laden ship
## moves only along the Lug it holds, so reverse thrust backs it out the breach with the can.
## What the tow from the left hold along the band and the second clamp (TallowHoldsTest) end
## in, without flying them. Returns the can.
func artifact_in_lane(row := 7) -> HoldCrate:
	var inside := interior()
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	var can := ArtifactJam.find_aboard(get_tree()) as HoldCrate
	if inside == null or ship == null:
		return null
	var turn := 0.0
	if not ArtifactJam.carried_by(ship):
		if can == null or ship.is_carrying():
			return null
		# It stands on end as it lies; the clamp turns it to the ship's nose, so keep its turn
		turn = snappedf(can.global_rotation, PI / 2.0)
		for i in HoldCrate.LUG_SIDES.size():
			if HoldCrate.LUG_SIDES[i].rotated(can.global_rotation).dot(Vector2.DOWN) > 0.9:
				can.take_lug(i)
		ship.carry(can, true)
	else:
		turn = snappedf(ship.freight.global_rotation, PI / 2.0)
	can = ship.freight as HoldCrate
	# The middle of the two-cell lane (columns 10 and 11): the stone is wider than one cell
	var mid := inside.to_global((inside.cell_center(Vector2i(10, row - 1)) + inside.cell_center(Vector2i(11, row))) * 0.5)
	var at := Transform2D(turn, mid)
	BoardedState.place_ship(ship, at * can.transform.affine_inverse())
	return can

## The TALLOW's artifact can out in the world (ScrapBlock.tallow), or null.
func world_artifact() -> ScrapBlock:
	for node in get_tree().get_nodes_in_group(&"freight"):
		if node is ScrapBlock and (node as ScrapBlock).tallow:
			return node
	return null

## Stone 2 (GateChunks.STONE_2), in its boulder (GateRock) or out of it, or null.
func stone_2() -> ScrapBlock:
	var g := gate("Veld")
	return g.find_chunk(GateChunks.STONE_2) if g else null

## The boulder past the Veld Gate stone 2 is buried in, or null.
func gate_rock() -> GateRock:
	var g := gate("Veld")
	return g.rock if g else null

## Park the ship still, `dist` px straight out from stone 2's Lug, nose on it: off the rock,
## where a hold of action couples on (FlyingState). The dev panel's GATE ROCK (STONE 2).
func park_at_rock(dist := 26.0) -> void:
	_park_at_lug(stone_2(), dist)

## The CALLOW's stores pod circling Veld (CallowPod), or null.
func callow_pod() -> CallowPod:
	return CallowPod.find(get_tree())

## The CALLOW's seed drawer (ScrapBlock.make_seeds), in the pod or out of it, or null.
func seed_drawer() -> ScrapBlock:
	return CallowPod.find_drawer(get_tree())

## The hard knocks the seed drawer has taken: the ledger's count once the bay has it
## (Progress.seed_bumps), its own until then (ScrapBlock.bumps).
func seed_bumps() -> int:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs and gs.progress.flagged(Progress.SEEDS_HELD):
		return gs.progress.seed_bumps()
	var drawer := seed_drawer()
	return drawer.bumps if drawer else 0

## How many seed drawers are in the world: a reload must never make a second one.
func seed_drawers() -> int:
	return blocks().filter(func(b: ScrapBlock) -> bool: return b.seeds).size()

## Park the ship still, `dist` px straight out from the seed drawer's Lug, nose on it, where a
## hold of action pulls it out of the pod. The dev panel's CALLOW POD (SEED DRAWER).
func park_at_drawer(dist := 20.0) -> void:
	_park_at_lug(seed_drawer(), dist)

## Chunk STONE_3 of the Veld Gate in the world (MossCarrier.ensure_stone puts it off MOSS's
## berth once traded), or null.
func stone_3() -> ScrapBlock:
	return MossCarrier.find_stone(get_tree())

## Park the ship still, `dist` px straight out from stone 3's Lug, nose on it.
func park_at_stone_3(dist := 20.0) -> void:
	_park_at_lug(stone_3(), dist)

## Park the ship still, `dist` px straight out from `piece`'s Lug, nose on it.
func _park_at_lug(piece: Freight, dist: float) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if piece == null or ship == null:
		return
	var out := piece.lug_facing_global()
	var rot := (-out).angle()
	var pos := piece.lug_global() + out * dist - Vector2.from_angle(rot) * Ship.NOSE.x
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(rot, pos))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, Vector2.ZERO)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	ship.global_position = pos
	ship.rotation = rot
	ship.linear_velocity = Vector2.ZERO
	ship.angular_velocity = 0.0

## The buried artifact (BuriedArtifact; not spawned for now), in the ground or out of it, or null.
func buried_artifact() -> ScrapBlock:
	return BuriedArtifact.find(get_tree())

## Store gear `id` (Gear.BOOST "boost_rig", Gear.CELL "big_cell") granted free, as the dev
## panel's toggle does: owned, and announced.
func grant_gear(id: String) -> void:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	Gear.grant(gs.progress, id)

## The Progress.Stage called `stage_name`, for expressions: a number in a scenario goes stale when
## a stage is added.
func stage_id(stage_name: String) -> int:
	assert(Progress.Stage.has(stage_name), "no stage " + stage_name)
	return Progress.Stage[stage_name]


## Whether the save owns gear `id` (Gear.owns: bought, or come with the story's stage).
func owns_gear(id: String) -> bool:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	return Gear.owns(gs.progress, id)

## Station good `id` (StationGoods: "observatory", "string_lights", a plant) granted free
## on today's date, as the dev panel's STATION rows do.
func grant_good(id: String) -> void:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	StationGoods.record(gs.progress, id, Calendar.day)

## The ship, carrying whatever it carries, put where its load sits `gap` px up off the place
## the cargo bay takes it (the arm's drop point for a big load), moving with the station.
func stage_load_at_intake(gap := 0.0) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if ship == null or not ship.is_carrying():
		return
	var block := ship.freight as ScrapBlock
	var out := (intake().intake_point() - intake().hatch_point()).normalized()
	var at := Transform2D(block.global_rotation, intake().intake_point(block) + out * gap)
	_stage_load(block, at, _station_body(intake()))

## The ship, carrying a chunk of the Veld Gate (the TALLOW's stone too), put where the chunk's
## centre sits `gap` px straight out from the middle of its own hole, its Lug (and the ship)
## outboard, moving with the Gate: within GateHole.FIT_RANGE for a gap under it. `hole_id`
## (a GateChunks id) puts it at that chunk's hole instead: a wrong one, for a chunk not its.
func stage_load_at_hole(gap := 40.0, hole_id := -1) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if ship == null or not ship.is_carrying() or not ship.freight is ScrapBlock:
		return
	var block := ship.freight as ScrapBlock
	var hole := GateHole.for_chunk(get_tree(), block.chunk if hole_id < 0 else hole_id)
	if hole == null:
		return
	var gate := hole.get_parent() as RigidBody2D
	var out := (hole.global_position - gate.global_position).normalized()
	var at := Transform2D(out.angle() - block.lug_facing.angle(), hole.global_position + out * gap)
	_stage_load(block, at, gate)

## Put the ship, carrying a fresh ScrapBlock worth `value`, where the block's centre sits
## `gap` px straight up off the cargo bay's catch point (the intake's point), the ship above
## it pointing down into the bay, moving with the station. Returns the block.
func stage_at_intake(value: int, gap := 30.0, under := false) -> ScrapBlock:
	var bay := underside_intake() if under else intake()
	var out := (bay.intake_point() - bay.hatch_point()).normalized()
	var block := spawn_block(value, Vector2(200, 0))
	_stage_load(block, Transform2D((-out).angle(), bay.intake_point() + out * gap), _station_body(bay))
	return block

func _station_body(node: Node) -> RigidBody2D:
	while node and not node is RigidBody2D:
		node = node.get_parent()
	return node as RigidBody2D

## Carrying `f` (clamped first if it isn't), put the ship where `f` sits at `at`, moving
## with `station`.
func _stage_load(f: Freight, at: Transform2D, station: RigidBody2D) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if not ship.is_carrying():
		ship.carry(f, true)
	# The ship's transform that puts its load exactly there
	var ship_xf := at * f.transform.affine_inverse()
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, ship_xf)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, station.linear_velocity)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	ship.global_transform = ship_xf
	ship.linear_velocity = station.linear_velocity

## Every piece of SRV-7 home at once - the three Sections and the nudged wing - without
## flying them: the station whole and still dark, its core on standby (CoreHousing) and its
## dock's lamps lit (PilotPad). `live` plays it as the last piece going home would - the bay's
## aux strips catch and then the dock's lamps while you watch - instead of snapping it.
func seat_sr7(live := false) -> void:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	var last := ""
	for id in GameState.station_pieces():
		gs.progress.mark(Progress.SEATED_SECTIONS, id)
		var f := section(id)
		if f:
			f.queue_free()
		last = id
	for m in get_tree().get_nodes_in_group("mounts"):
		m.refresh()
	if nudge():
		nudge().refresh()
	if live:
		EventBus.section_seated.emit(last)
		return
	core().refresh()
	get_tree().call_group("pilot_pads", "refresh")

## SRV-7's pilot pad (PilotPad).
func arm() -> PilotPad:
	return get_tree().get_first_node_in_group("pilot_pads") as PilotPad

## SRV-7's core (CoreHousing).
func core() -> CoreHousing:
	return get_tree().get_first_node_in_group("core_housing") as CoreHousing

## Put the ship `offset` px from SRV-7's core, in open space above the power module, still and
## moving with the station: in reach of it.
func park_by_core(offset := Vector2(60, -120)) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	var c := core()
	var station := c.get_parent() as RigidBody2D
	var xf := Transform2D(-PI * 0.5, c.global_position + offset)
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, xf)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, station.linear_velocity)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	ship.global_transform = xf
	ship.linear_velocity = station.linear_velocity

## SRV-7's hanging solar wing (ArrayNudge).
func nudge() -> ArrayNudge:
	return get_tree().get_first_node_in_group("nudges") as ArrayNudge

## Put the ship `gap` px off the underside of the hanging wing, `along` px out from its
## hinge, nose up against it the way that turns it back true, moving with the station:
## ready to thrust into it.
func stage_nudge(along := 125.0, gap := 18.0) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	var wing := nudge()
	var station := wing.get_parent() as RigidBody2D
	var pos := wing.to_global(Vector2(along, 25.0 + gap))
	var up := wing.global_transform.basis_xform(Vector2.UP).angle()
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(up, pos))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, station.linear_velocity)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	ship.global_transform = Transform2D(up, pos)
	ship.linear_velocity = station.linear_velocity

## The pieces within `radius` px of `pos` (scenario expressions can't hold a lambda).
func freight_near(pos: Vector2, radius := 20.0) -> Array:
	return freight().filter(func(f): return f.global_position.distance_to(pos) < radius)

## The ship's own marks on the Chart (SystemMap.freight_marks): [{position, label, hull}].
func chart_marks() -> Array:
	return SystemMap.freight_marks(get_tree())

## A test piece of Freight at `pos`, turned to `rot`, moving at `velocity`.
func spawn_freight(pos: Vector2, rot := 0.0, velocity := Vector2.ZERO) -> Freight:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	return Freight.spawn(ship.get_parent(), pos, rot, velocity)

## Credits shown flying into the HUD so far (EventBus.credits_gained: a scrap block gone in at
## the port, a credit crate opened), summed.
func popup_stores() -> int:
	return _credits_shown

func state_name() -> String:
	var ship := get_tree().get_first_node_in_group("ship")
	return ship.state_machine.get_current_state_name() if ship and ship.state_machine else ""

## Names of CanvasLayer UI panels currently visible (HUD excluded).
func visible_ui() -> Array:
	var names := []
	for c in _ui_panels():
		if c.visible and c.name != "HUD" and c.name != "IndicatorManager":
			names.append(str(c.name))
	return names

## The CONTROLS screen that is up, or null. The start menu and the pause menu each own one.
func controls_ui() -> ControlsUI:
	for n in get_tree().get_nodes_in_group("controls_ui"):
		if n.visible:
			return n
	return null

## All text a player could read on visible UI panels, top to bottom.
func screen_text() -> Dictionary:
	var out := {}
	for c in _ui_panels():
		if not c.visible:
			continue
		var lines := []
		_collect_text(c, lines)
		if not lines.is_empty():
			out[str(c.name)] = lines
	return out

## Nearest node in group to the ship: {name, distance, bearing_deg (relative to ship nose)}.
func nearest(group: String) -> Variant:
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	if not ship:
		return null
	var best: Node2D = null
	var best_d := INF
	for n in get_tree().get_nodes_in_group(group):
		if n is Node2D and n.is_visible_in_tree():
			var d := ship.global_position.distance_to(n.global_position)
			if d < best_d:
				best_d = d
				best = n
	if not best:
		return null
	# Ship nose points along +X (thrust direction). Positive bearing = turn right.
	var to := best.global_position - ship.global_position
	var nose := Vector2.RIGHT.rotated(ship.global_rotation)
	return {
		"name": str(best.name),
		"distance": snappedf(best_d, 0.1),
		"bearing_deg": snappedf(rad_to_deg(nose.angle_to(to)), 0.1),
	}

func _ui_panels() -> Array:
	var main := get_tree().get_first_node_in_group("main")
	var layer := main.get_node_or_null("%UI") if main else null
	return layer.get_children().filter(func(c): return c is CanvasItem) if layer else []

func _collect_text(node: Node, lines: Array) -> void:
	if (node is CanvasItem or node is CanvasLayer) and not node.visible:
		return
	var text := ""
	if node is RichTextLabel:
		text = node.get_parsed_text()
	elif node is Label or node is Button:
		text = node.text
	text = text.strip_edges()
	var hidden: bool = node is CanvasItem and node.modulate.a < 0.05
	# Skip ASCII-art banners; they are noise to a reader.
	if text != "" and not hidden and not text.contains("█"):
		lines.append(text)
	for c in node.get_children():
		_collect_text(c, lines)

func _jsonable(v: Variant) -> Variant:
	match typeof(v):
		TYPE_VECTOR2, TYPE_VECTOR2I:
			return [snappedf(v.x, 0.1), snappedf(v.y, 0.1)]
		TYPE_OBJECT:
			return str(v)
		TYPE_DICTIONARY, TYPE_ARRAY, TYPE_STRING, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_NIL:
			return v
	return var_to_str(v)

func _emit(reply: Dictionary) -> void:
	var line := JSON.stringify(reply)
	print("PT ", line)
	if _log_file:
		_log_file.store_line(line)
		_log_file.flush()

func _arg_value(key: String, default := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a == key:
			return "1"
		if a.begins_with(key + "="):
			return a.substr(key.length() + 1)
	return default

## Every engine or script ERROR reported since the driver started (see _ErrorLog).
func engine_errors() -> Array[String]:
	return _errors.lines()
